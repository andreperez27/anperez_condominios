-- ============================================================================
-- MIGRATION - E6.7.2-B3.1.3: RPC DE REGISTRO DE IMPORTACAO DO PROCESSAMENTO
-- ============================================================================
-- FINALIDADE:
--   Corrigir a lacuna de contrato entre o fluxo B3 (Edge Function
--   `processar-documento` -> processamento_documentos/processamento_itens) e o
--   fluxo B2.3 (RPC `fn_promover_processamento_staging`, que exige registro em
--   `importacoes` para a (fonte, competencia) canonica e devolve status
--   'erro' sem ele).
--
--   Este RPC registra a importacao vigente de um processamento concluido
--   (status 'processado' ou 'processado_com_pendencias'), de forma idempotente:
--   se ja existir importacao nao-erro para o par (fonte, competencia), devolve o
--   id existente sem duplicar.
--
--   O indice unico parcial `uq_importacoes_fonte_competencia` trava o par
--   (fonte_id, competencia_id) com competencia preenchida — ausencia de duplicatas
--   confirmada na E6.7.2-B3.1.2.
--
-- IDEMPOTENTE: create or replace function + grants/revokes repetiveis; create
-- unique index if not exists.
-- ============================================================================

create or replace function public.fn_registrar_importacao_processamento(
    p_processamento_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'extensions', 'pg_temp'
as $function$
declare
    v_processamento_id uuid := p_processamento_id;
    v_cond uuid;
    v_fonte_id uuid;
    v_competencia_id uuid;
    v_status_proc text;
    v_importacao_id uuid;
    v_existente uuid;
    v_usuario uuid;
    v_status text := 'erro';
begin
    perform set_config('app.rpc_nome', 'fn_registrar_importacao_processamento', true);

    select d.condominio_id, d.fonte_id, d.competencia_id, d.status
      into v_cond, v_fonte_id, v_competencia_id, v_status_proc
      from public.processamento_documentos d
     where d.id = p_processamento_id;

    -- Erro uniforme (anti-enumeração): processamento inexistente.
    if v_cond is null then
        return jsonb_build_object(
            'status', 'nao_autorizado',
            'processamento_id', p_processamento_id,
            'condominio_id', null,
            'competencia_id', null,
            'importacao_id', null
        );
    end if;

    -- Contexto de backend (service_role sem claim de usuario) segue operando;
    -- o filtro de tenant e aplicado nas proprias consultas abaixo.
    if public.fn_usuario_atual() is not null
       and not (public.fn_e_membro(v_cond, 'auditor')
               or public.fn_e_membro(v_cond, 'sindico')) then
        return jsonb_build_object(
            'status', 'nao_autorizado',
            'processamento_id', p_processamento_id,
            'condominio_id', v_cond,
            'competencia_id', v_competencia_id,
            'importacao_id', null
        );
    end if;

    -- Somente processamentos finalizados corretamente podem gerar importacao.
    if v_status_proc is null
       or (v_status_proc <> 'processado' and v_status_proc <> 'processado_com_pendencias') then
        return jsonb_build_object(
            'status', 'processamento_invalido',
            'processamento_id', p_processamento_id,
            'condominio_id', v_cond,
            'competencia_id', v_competencia_id,
            'importacao_id', null
        );
    end if;

    v_competencia_id := coalesce(
        v_competencia_id,
        (select f.competencia_id from public.fontes_importacao f where f.id = v_fonte_id)
    );

    -- Serializa registros concorrentes do MESMO par (fonte, competencia).
    perform pg_advisory_xact_lock(
        hashtextextended(coalesce(v_fonte_id::text, '') || '|' || coalesce(v_competencia_id::text, ''), 0)
    );

    -- Idempotencia: reaproveita importacao nao-erro do mesmo par.
    select i.id
      into v_existente
      from public.importacoes i
      join public.fontes_importacao f on f.id = i.fonte_id
     where f.condominio_id = v_cond
       and f.competencia_id = v_competencia_id
       and i.status <> 'erro'
     order by i.concluida_em desc nulls last, i.id desc
     limit 1;

    if v_existente is not null then
        return jsonb_build_object(
            'status', 'ok',
            'processamento_id', p_processamento_id,
            'condominio_id', v_cond,
            'competencia_id', v_competencia_id,
            'importacao_id', v_existente
        );
    end if;

    v_usuario := public.fn_usuario_atual();
    insert into public.importacoes (
        fonte_id, competencia_id, status, iniciada_em, concluida_em,
        linhas_lidas, linhas_novas, executado_por
    )
    values (
        v_fonte_id, v_competencia_id, 'concluida', now(), now(),
        coalesce((select d.registros_extraidos from public.processamento_documentos d
                   where d.id = p_processamento_id), 0),
        0, v_usuario
    )
    returning id into v_importacao_id;

    return jsonb_build_object(
        'status', 'ok',
        'processamento_id', p_processamento_id,
        'condominio_id', v_cond,
        'competencia_id', v_competencia_id,
        'importacao_id', v_importacao_id
    );

exception when others then
    return jsonb_build_object(
        'status', 'erro',
        'processamento_id', p_processamento_id,
        'condominio_id', v_cond,
        'competencia_id', v_competencia_id,
        'importacao_id', null
    );
end;
$function$;

grant create on schema public to app_owner;
alter function public.fn_registrar_importacao_processamento(uuid) owner to app_owner;
revoke create on schema public from app_owner;

revoke all on function public.fn_registrar_importacao_processamento(uuid) from public;
revoke all on function public.fn_registrar_importacao_processamento(uuid) from anon;
revoke all on function public.fn_registrar_importacao_processamento(uuid) from authenticated;
grant execute on function public.fn_registrar_importacao_processamento(uuid) to authenticated;

-- Trava de idempotencia do par (fonte, competencia) nas importacoes do fluxo B3.
-- Importacoes historicas com competencia_id nulo ficam fora do indice parcial.
create unique index if not exists uq_importacoes_fonte_competencia
    on public.importacoes (fonte_id, competencia_id)
    where competencia_id is not null;
