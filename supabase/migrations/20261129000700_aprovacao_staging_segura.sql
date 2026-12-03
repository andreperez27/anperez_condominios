-- ============================================================================
-- MIGRATION - E6.6.4.4: APROVACAO HUMANA SEGURA DE STAGING
-- ============================================================================
-- FINALIDADE:
--   1) `fn_aprovar_staging` nao filtrava `fundo_sugerido_id`. Um unico
--      staging sem fundo estourava o NOT NULL de `lancamentos.fundo_id` e
--      abortava o lote inteiro. Agora esses registros ficam pendentes e
--      NAO sao aprovados.
--   2) `p_decisoes` era parametro morto. Itens `classificacao_origem =
--      'inferido'` agora exigem decisao humana explicita:
--      `p_decisoes[id] = 'aprovar'` ou
--      `p_decisoes[id] = {'decisao': 'aprovar'}`.
--   3) O update para 'aprovado' passa a usar a MESMA elegibilidade do insert,
--      para nao marcar como aprovado o que nao virou lancamento.
--   4) Nova RPC `fn_rejeitar_staging` para a rejeicao explicita, com o mesmo
--      rigor de papel, tenant, pertencimento e auditoria.
--
-- NENHUMA aprovacao e' automatica: a RPC e' sempre uma acao explicita de
-- usuario com papel `auditor` no condominio da FONTE da importacao.
-- Nenhum dado existente e' reescrito. Nenhum lancamento e' criado por esta
-- migration (apenas a funcao e' atualizada).
--
-- SEGURANCA: SECURITY DEFINER, owner app_owner, search_path fixo, filtro de
-- tenant via fn_e_membro, ids obrigatoriamente da propria importacao,
-- revoke triplo e grant somente a authenticated, auditoria em ambas.
--
-- IDEMPOTENTE: create or replace function + grants/revokes repetiveis.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.fn_aprovar_staging(p_importacao_id uuid, p_staging_ids uuid[], p_decisoes jsonb DEFAULT '{}'::jsonb)
 RETURNS TABLE(lancamentos_criados integer, lancamentos_atualizados integer, duplicatas_criadas integer, pendencias_criadas integer, transferencias_criadas integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'extensions', 'pg_temp'
AS $function$
declare
    v_cond        uuid;
    v_comp        uuid;
    v_fonte_status public.status_fonte_arquivo;
    v_criados     int := 0;
    v_atual       int := 0;
    v_dup         int := 0;
    v_pend        int := 0;
    v_transf      int := 0;
    v_lanc_ids    uuid[] := '{}';
    v_novas_pend  int := 0;
    v_ids_vistos  int;
    v_ids_lidos   int;
begin
    -- Marca a RPC corrente: a auditoria técnica (migration 02650) grava
    -- `app.rpc_nome` na trilha de escrita.
    perform set_config('app.rpc_nome', 'fn_aprovar_staging', true);

    -- O papel é avaliado ANTES da existência do registro (anti-enumeração):
    -- erro uniforme 42501, nunca P0002.
    select f.condominio_id, f.competencia_id, f.status
      into v_cond, v_comp, v_fonte_status
      from public.importacoes i
      join public.fontes_importacao f on f.id = i.fonte_id
     where i.id = p_importacao_id
     for update of i;

    if v_cond is null or not public.fn_e_membro(v_cond, 'auditor') then
        raise exception 'somente auditor pode aprovar importacao'
            using errcode = '42501';
    end if;

    -- Fonte em estado importável (erro não é aprovável).
    if v_fonte_status = 'erro' then
        raise exception 'fonte de importacao com erro nao pode ser aprovada'
            using errcode = '42501';
    end if;

    -- TODOS os ids da lista pertencem a p_importacao_id — um id alheio
    -- recusa a chamada inteira (nunca um filtro silencioso).
    if p_staging_ids is not null and array_length(p_staging_ids, 1) is not null then
        select count(distinct s.id)
          into v_ids_vistos
          from public.staging_lancamentos s
         where s.importacao_id = p_importacao_id
           and s.id = any(p_staging_ids);

        select count(distinct x)
          into v_ids_lidos
          from unnest(p_staging_ids) as x;

        if v_ids_vistos is distinct from v_ids_lidos then
            raise exception
                'ids de staging de outra importacao ou inexistentes (% de %)',
                v_ids_vistos, v_ids_lidos
                using errcode = '42501';
        end if;
    end if;

    -- 1. Lançamentos (idempotente pela chave natural)
    --    Tenant: o condomínio DA FONTE (v_cond), nunca a coluna
    --    desnormalizada do staging.
    with ins as (
        insert into public.lancamentos (
            condominio_id, competencia_id, fundo_id, unidade_id,
            data_lancamento, data_vencimento, data_documento,
            valor, tipo_movimento, historico, documento, codigo_conta,
            descricao_conta, fonte_id, hash_arquivo, arquivo_nome, aba,
            pagina, linha_origem, coluna_origem, texto_origem,
            status_classificacao, origem_classificacao,
            chave_natural, numero_ocorrencia, criado_por
        )
        select
            v_cond, v_comp, s.fundo_sugerido_id, u.id,
            s.data_lancamento, s.data_vencimento, s.data_vencimento,
            s.valor, s.tipo_movimento, s.historico, s.documento,
            s.codigo_conta, s.descricao_conta,
            s.fonte_id, f.hash_sha256, f.nome_arquivo, s.aba,
            s.pagina, s.linha_origem, null, s.texto_origem,
            'sugerida', 'importacao',
            s.chave_natural, s.numero_ocorrencia, public.fn_usuario_atual()
        from public.staging_lancamentos s
        join public.fontes_importacao f on f.id = s.fonte_id
        left join public.unidades u
               on u.condominio_id = v_cond
              and u.numero = s.unidade_numero
        where s.importacao_id = p_importacao_id
          and s.id = any(p_staging_ids)
          and s.status in ('novo', 'duplicado_candidato')
          and s.valor is not null
          and s.tipo_movimento is not null
          and s.data_lancamento is not null
          and s.codigo_conta is not null
          and s.fundo_sugerido_id is not null
          and (
                s.classificacao_origem is distinct from 'inferido'
                or coalesce(
                       p_decisoes ->> s.id::text,
                       p_decisoes -> s.id::text ->> 'decisao'
                   ) = 'aprovar'
          )
        on conflict (condominio_id, chave_natural) do update
            set atualizado_em = now()
        returning (xmax = 0) as inseriu, id
    )
    select count(*) filter (where inseriu),
           count(*) filter (where not inseriu),
           coalesce(array_agg(id) filter (where id is not null), '{}'::uuid[])
      into v_criados, v_atual, v_lanc_ids
    from ins;

    -- 2. Classificação (sugerida) — SÓ para os lançamentos desta aprovação
    insert into public.lancamento_rubrica (
        lancamento_id, rubrica_id, fundo_id, status, origem, confianca
    )
    select l.id, co.rubrica_id, l.fundo_id,
           'sugerida'::public.status_classificacao,
           'conta'::public.origem_classificacao,
           null
    from public.lancamentos l
    join public.contas_origem co
      on co.condominio_id = l.condominio_id
     and co.codigo = l.codigo_conta
    where l.id = any(v_lanc_ids)
      and co.rubrica_id is not null
    on conflict (lancamento_id) do nothing;

    -- 3. Duplicatas candidatas — comparação pela TUPLA, nunca pela chave.
    --    Par canônico (least/greatest). Só os lançamentos desta aprovação
    --    contra o próprio lote e o histórico do condomínio.
    with candidatos as (
        select distinct
            l.condominio_id,
            encode(extensions.digest(
                l.data_lancamento::text || '|'
                || coalesce(l.codigo_conta, '') || '|'
                || coalesce(l.valor::text, '') || '|'
                || coalesce(l.tipo_movimento::text, '') || '|'
                || coalesce(l.documento, '') || '|'
                || coalesce(l.historico, '') || '|'
                || l2.data_lancamento::text || '|'
                || coalesce(l2.codigo_conta, '') || '|'
                || coalesce(l2.valor::text, '') || '|'
                || coalesce(l2.tipo_movimento::text, '') || '|'
                || coalesce(l2.documento, '') || '|'
                || coalesce(l2.historico, ''),
                'sha256'), 'hex') as chave_candidata,
            encode(extensions.digest(
                l.data_lancamento::text || '|'
                || coalesce(l.codigo_conta, '') || '|'
                || coalesce(l.valor::text, '') || '|'
                || coalesce(l.tipo_movimento::text, '') || '|'
                || coalesce(l.documento, '') || '|'
                || coalesce(l.historico, ''),
                'sha256'), 'hex') as tupla_comum,
            least(l.id, l2.id)    as lancamento_a_id,
            greatest(l.id, l2.id) as lancamento_b_id
        from public.lancamentos l
        join public.lancamentos l2
          on l2.condominio_id = l.condominio_id
         and l2.id <> l.id
         and l2.competencia_id = l.competencia_id
         and l2.data_lancamento = l.data_lancamento
         and l2.codigo_conta   = l.codigo_conta
         and l2.valor          = l.valor
         and l2.tipo_movimento = l.tipo_movimento
         and coalesce(l2.documento, '') = coalesce(l.documento, '')
         and coalesce(l2.historico, '') = coalesce(l.historico, '')
        where l.condominio_id = v_cond
          and l.id = any(v_lanc_ids)
    )
    insert into public.duplicatas_candidatas (
        condominio_id, chave_candidata, tupla_comum, criterio,
        lancamento_a_id, lancamento_b_id, status
    )
    select distinct
        c.condominio_id,
        c.chave_candidata,
        c.tupla_comum,
        'mesma_tupla_no_arquivo'::public.criterio_duplicata,
        c.lancamento_a_id,
        c.lancamento_b_id,
        'pendente'::public.status_duplicata
    from candidatos c
    on conflict (lancamento_a_id, lancamento_b_id) do nothing;

    get diagnostics v_dup = row_count;

    -- 4. Pendência para lançamentos do lote sem rubrica — SÓ o lote
    insert into public.pendencias (
        condominio_id, tipo, origem, gravidade, titulo, descricao,
        lancamento_id, competencia_id, fundo_id, status
    )
    select
        l.condominio_id,
        'classificacao'::public.tipo_pendencia,
        'importacao'::public.origem_pendencia,
        'media'::public.gravidade_pendencia,
        'Lançamento sem rubrica',
        'Lançamento ' || l.codigo_conta || ' — ' || l.descricao_conta
            || ' (arquivo ' || l.arquivo_nome || ', linha ' || l.linha_origem || ')',
        l.id, l.competencia_id, l.fundo_id,
        'aberta'::public.status_pendencia
    from public.lancamentos l
    where l.id = any(v_lanc_ids)
      and not exists (
            select 1 from public.lancamento_rubrica lr
             where lr.lancamento_id = l.id
          );

    get diagnostics v_pend = row_count;

    -- 4b. O que NAO pode ser aprovado continua pendente (nunca e' silencioso).
    insert into public.pendencias (
        condominio_id, tipo, origem, gravidade, titulo, descricao,
        competencia_id, fundo_id, status, fonte_id
    )
    select
        v_cond,
        'classificacao'::public.tipo_pendencia,
        'importacao'::public.origem_pendencia,
        'media'::public.gravidade_pendencia,
        case
            when s.fundo_sugerido_id is null
                then 'Staging sem fundo identificavel'
            else 'Classificacao inferida sem decisao humana'
        end,
        'Staging ' || s.id::text || ' (linha ' || s.linha_origem::text || ')',
        v_comp, s.fundo_sugerido_id,
        'aberta'::public.status_pendencia,
        s.fonte_id
    from public.staging_lancamentos s
    where s.importacao_id = p_importacao_id
      and s.id = any(p_staging_ids)
      and s.status in ('novo', 'duplicado_candidato')
      and (
            s.fundo_sugerido_id is null
            or (
                s.classificacao_origem = 'inferido'
                and coalesce(
                        p_decisoes ->> s.id::text,
                        p_decisoes -> s.id::text ->> 'decisao'
                    ) is distinct from 'aprovar'
            )
      )
      and not exists (
            select 1 from public.pendencias p
             where p.condominio_id = v_cond
               and p.descricao like '%' || s.id::text || '%'
      );
    get diagnostics v_novas_pend = row_count;
    v_pend := v_pend + v_novas_pend;

    -- 5. Status da competência: importado (idempotente)
    insert into public.status_competencia (
        competencia_id, fonte, status, atualizado_por
    )
    values (v_comp,
            'extrato'::public.fonte_contabil,
            'importado'::public.status_fonte,
            public.fn_usuario_atual())
    on conflict (competencia_id, fonte) do update
        set status = 'importado'::public.status_fonte,
            atualizado_em = now(),
            atualizado_por = public.fn_usuario_atual();

    -- 6. Marca o staging como aprovado — SÓ os elegíveis desta execução
    update public.staging_lancamentos
       set status = 'aprovado'::public.status_staging,
           aprovado_em = now(),
           aprovado_por = public.fn_usuario_atual()
     where importacao_id = p_importacao_id
       and id = any(p_staging_ids)
       and status in ('novo', 'duplicado_candidato')
       and valor is not null
       and tipo_movimento is not null
       and data_lancamento is not null
       and codigo_conta is not null
       and fundo_sugerido_id is not null
       and (
            classificacao_origem is distinct from 'inferido'
            or coalesce(
                   p_decisoes ->> id::text,
                   p_decisoes -> id::text ->> 'decisao'
               ) = 'aprovar'
       );

    -- 7. Auditoria semântica (a técnica vem na migration 02650, por trigger)
    insert into public.auditoria_log (
        condominio_id, entidade, entidade_id, acao, depois, usuario_id
    )
    values (
        v_cond, 'importacao', p_importacao_id::text, 'aprovar',
        jsonb_build_object(
            'criados', v_criados,
            'atualizados', v_atual,
            'duplicatas', v_dup,
            'pendencias', v_pend
        ),
        public.fn_usuario_atual()
    );

    return query select v_criados, v_atual, v_dup, v_pend, v_transf;
end;
$function$;



-- ----------------------------------------------------------------------------
-- Rejeicao explicita de staging (operacao humana, nunca automatica)
-- ----------------------------------------------------------------------------
grant create on schema public to app_owner;

create or replace function public.fn_rejeitar_staging(
    p_importacao_id uuid,
    p_staging_ids   uuid[],
    p_motivo        text
)
returns int
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $fn$
declare
    v_cond  uuid;
    v_n     int;
begin
    perform set_config('app.rpc_nome', 'fn_rejeitar_staging', true);

    select f.condominio_id
      into v_cond
      from public.importacoes i
      join public.fontes_importacao f on f.id = i.fonte_id
     where i.id = p_importacao_id
     for update of i;

    if v_cond is null or not public.fn_e_membro(v_cond, 'auditor') then
        raise exception 'somente auditor pode rejeitar staging'
            using errcode = '42501';
    end if;

    if p_staging_ids is null or array_length(p_staging_ids, 1) is null then
        raise exception 'lista de ids de staging vazia' using errcode = '22023';
    end if;

    if (
        select count(distinct s.id)
          from public.staging_lancamentos s
         where s.importacao_id = p_importacao_id
           and s.id = any(p_staging_ids)
    ) is distinct from (
        select count(distinct x) from unnest(p_staging_ids) as x
    ) then
        raise exception 'ids de staging de outra importacao ou inexistentes'
            using errcode = '42501';
    end if;

    update public.staging_lancamentos
       set status = 'rejeitado'::public.status_staging,
           mensagem = left(coalesce(p_motivo, ''), 500),
           aprovado_em = null,
           aprovado_por = null
     where importacao_id = p_importacao_id
       and id = any(p_staging_ids)
       and status in ('novo', 'duplicado_candidato');

    get diagnostics v_n = row_count;

    insert into public.auditoria_log (
        condominio_id, entidade, entidade_id, acao, depois, usuario_id
    )
    values (
        v_cond, 'importacao', p_importacao_id::text, 'rejeitar_staging',
        jsonb_build_object(
            'quantidade', v_n,
            'motivo', left(coalesce(p_motivo, ''), 500)
        ),
        public.fn_usuario_atual()
    );

    return v_n;
end;
$fn$;

alter function public.fn_rejeitar_staging(uuid, uuid[], text) owner to app_owner;
revoke create on schema public from app_owner;

revoke all on function public.fn_rejeitar_staging(uuid, uuid[], text) from public;
revoke all on function public.fn_rejeitar_staging(uuid, uuid[], text) from anon;
revoke all on function public.fn_rejeitar_staging(uuid, uuid[], text) from authenticated;
grant execute on function public.fn_rejeitar_staging(uuid, uuid[], text) to authenticated;
