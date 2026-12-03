-- ============================================================================
-- MIGRATION - E6.7.2-B3.1.3: RPC DE REFERENCIAS DO PROCESSAMENTO
-- ============================================================================
-- FINALIDADE:
--   Corrigir a lacuna identificada na E6.7.2-B3.1.2: a Edge Function
--   `processar-documento` leva `fundos`, `rubricas`, `rubrica_aliases` e
--   `competencias` com o client `service_role`, porem as migrations de grants
--   (20261129000200, E6.6.2) concederam SELECT apenas em fontes_importacao,
--   config_documentos_esperados, contas_origem, pendencias,
--   processamento_documentos, processamento_itens e v_processamento_documentos.
--   O default privilege do `postgres` para relacoes publicas nao inclui o
--   privilégio de SELECT, por isso tabelas novas nascem sem SELECT para
--   service_role — inclusive as de referencia.
--
--   Este RPC centraliza a leitura de referencias do condominio (e, opcionalmente,
--   da fonte) com filtro de tenant e checagem de papel, no padrao das RPCs
--   privilegiadas (SECURITY DEFINER, owner app_owner, search_path fixo, revoke
--   triplo, grant execute apenas para authenticated).
--
-- IDEMPOTENTE: create or replace function + grants/revokes repetiveis.
-- ============================================================================

create or replace function public.fn_referencias_processamento(
    p_condominio_id uuid,
    p_fonte_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'extensions', 'pg_temp'
as $function$
declare
    v_cond uuid := p_condominio_id;
    v_fonte_id uuid := p_fonte_id;
    v_status text := 'ok';
    v_contas jsonb := '[]'::jsonb;
    v_fundos jsonb := '[]'::jsonb;
    v_rubricas jsonb := '[]'::jsonb;
    v_aliases jsonb := '[]'::jsonb;
    v_competencia_id uuid;
    v_ano smallint;
    v_mes smallint;
    v_fonte_cond uuid;
begin
    perform set_config('app.rpc_nome', 'fn_referencias_processamento', true);

    -- Contexto de backend (service_role sem claim de usuario) segue operando:
    -- o filtro de tenant e aplicado nas proprias consultas abaixo.
    if public.fn_usuario_atual() is not null
       and not public.fn_e_membro(v_cond, 'auditor') then
        return jsonb_build_object(
            'status', 'sem_permissao',
            'condominio_id', v_cond,
            'competencia_id', null,
            'competencia_ano', null,
            'competencia_mes', null,
            'contas', '[]'::jsonb,
            'fundos', '[]'::jsonb,
            'rubricas', '[]'::jsonb,
            'aliases', '[]'::jsonb,
            'aplicacao_padrao_id', null
        );
    end if;

    -- Vinculo opcional fonte -> condominio, para resolver a competencia.
    if v_fonte_id is not null then
        select f.condominio_id into v_fonte_cond
          from public.fontes_importacao f
         where f.id = v_fonte_id
           and f.condominio_id = v_cond;
        if v_fonte_cond is null then
            return jsonb_build_object(
                'status', 'sem_permissao',
                'condominio_id', v_cond,
                'competencia_id', null,
                'competencia_ano', null,
                'competencia_mes', null,
                'contas', '[]'::jsonb,
                'fundos', '[]'::jsonb,
                'rubricas', '[]'::jsonb,
                'aliases', '[]'::jsonb,
                'aplicacao_padrao_id', null
            );
        end if;
        select c.id, c.ano, c.mes
          into v_competencia_id, v_ano, v_mes
          from public.fontes_importacao f
          join public.competencias c on c.id = f.competencia_id
         where f.id = v_fonte_id
           and f.condominio_id = v_cond;
    end if;

    select coalesce(jsonb_agg(jsonb_build_object(
               'id', c.id,
               'codigo', c.codigo,
               'descricao_origem', c.descricao_origem,
               'fundo_id', c.fundo_id,
               'rubrica_id', c.rubrica_id,
               'ativo', c.ativo
           ) order by c.id), '[]'::jsonb)
      into v_contas
      from public.contas_origem c
     where c.condominio_id = v_cond;

    select coalesce(jsonb_agg(jsonb_build_object(
               'id', f.id,
               'codigo', f.codigo,
               'nome', f.nome,
               'natureza', f.natureza,
               'ativo', f.ativo
           ) order by f.id), '[]'::jsonb)
      into v_fundos
      from public.fundos f
     where f.condominio_id = v_cond;

    select coalesce(jsonb_agg(jsonb_build_object(
               'id', r.id,
               'codigo', r.codigo,
               'nome', r.nome,
               'natureza', r.natureza,
               'fundo_padrao', r.fundo_padrao,
               'ativo', r.ativo
           ) order by r.id), '[]'::jsonb)
      into v_rubricas
      from public.rubricas r
     where r.condominio_id = v_cond;

    select coalesce(jsonb_agg(jsonb_build_object(
               'rubrica_id', a.rubrica_id,
               'fonte', a.fonte,
               'alias', a.alias,
               'contexto', a.contexto,
               'ativo', a.ativo
           ) order by a.rubrica_id, a.fonte, a.alias), '[]'::jsonb)
      into v_aliases
      from public.rubrica_aliases a
      join public.rubricas r on r.id = a.rubrica_id
     where r.condominio_id = v_cond
       and a.ativo;

    return jsonb_build_object(
        'status', v_status,
        'condominio_id', v_cond,
        'competencia_id', v_competencia_id,
        'competencia_ano', v_ano,
        'competencia_mes', v_mes,
        'contas', v_contas,
        'fundos', v_fundos,
        'rubricas', v_rubricas,
        'aliases', v_aliases,
        'aplicacao_padrao_id', null
    );
end;
$function$;

grant create on schema public to app_owner;
alter function public.fn_referencias_processamento(uuid, uuid) owner to app_owner;
revoke create on schema public from app_owner;

revoke all on function public.fn_referencias_processamento(uuid, uuid) from public;
revoke all on function public.fn_referencias_processamento(uuid, uuid) from anon;
revoke all on function public.fn_referencias_processamento(uuid, uuid) from authenticated;
grant execute on function public.fn_referencias_processamento(uuid, uuid) to authenticated;
