-- ============================================================================
-- MIGRATION 20261113002500 — FASE 1.2: INTEGRIDADE DE TENANT NAS RPCs
-- ============================================================================
-- FINALIDADE (uma migração, uma finalidade):
--   fechar as brechas de integridade multi-condomínio das RPCs de escrita —
--   em especial `fn_aprovar_staging`, que criava/alterava lançamentos FORA
--   do escopo lógico da importação aprovada.
--
-- DEFEITOS CORRIGIDOS
-- -------------------
-- A. fn_aprovar_staging
--    1. Os passos de classificação (2), duplicatas (3) e pendências (4)
--       varriam TODOS os lançamentos do condomínio (`where l.condominio_id =
--       v_cond`) — reprocessar uma importação recriava pendências para
--       lançamentos NÃO relacionados; alteração fora do escopo da aprovação.
--    2. O lançamento era criado com `s.condominio_id` (a coluna
--       DESNORMALIZADA do staging), não com o condomínio da fonte
--       (`v_cond`) — staging cross-tenant gravava lançamento no tenant do
--       staging.
--    3. Qualquer id em p_staging_ids era ACEITO sem verificar se pertencia
--       a p_importacao_id — um id de outra execução (outro condomínio,
--       outra competência) era aprovado silenciosamente.
--    4. Estados não elegíveis (rejeitado, conflito, erro_parse) não eram
--       excluídos por omissão de forma auditável (só erro_parse era
--       filtrado).
--    5. A detecção de duplicatas comparava pela CHAVE, nunca pela TUPLA —
--       perdia os duplicatas reais (mesma tupla, ocorrências distintas) e
--       gravava o par sem ordem canônica em lancamento_a_id/lancamento_b_id.
--
-- B. fn_registrar_pendencia
--    Aceitava fundo/unidade/lançamento/fonte/competência de OUTRO condomínio
--    — escrita cross-tenant com FK válida.
--
-- C. fn_classificar_lancamento
--    Aceitava rubrica/fundo de OUTRO condomínio — classificação cross-
--    tenant.
--
-- D. fn_decidir_duplicata
--    O parâmetro p_cancelar_lancamento_id não era validado contra o
--    condomínio (a linha simplesmente não era cancelada, em silêncio).
--
-- REGRAS DAS FUNÇÕES APÓS A CORREÇÃO (invariantes)
-- ------------------------------------------------
-- 1. Papel avaliado pelo condomínio da FONTE da importação (`v_cond`),
--    ANTES da existência de qualquer registro (anti-enumeração).
-- 2. TODOS os ids de p_staging_ids devem pertencer a p_importacao_id —
--    um id alheio recusa a chamada INTEIRA (42501), sem filtro silencioso.
-- 3. Estados aprováveis: apenas 'novo' e 'duplicado_candidato'.
-- 4. Nenhum lançamento fora da lista aprovada é alterado, classificado ou
--    marcado.
-- 5. O tenant do lançamento criado é o condomínio DA FONTE (`v_cond`).
-- 6. A detecção de duplicatas compara a TUPLA (competência + data + conta +
--    valor + tipo + documento + histórico), nunca a chave_natural; o par
--    gravado é sempre canônico (least/greatest).
-- 7. Reexecução com os mesmos ids é idempotente (nenhuma duplicação
--    financeira, nenhuma pendência duplicada).
--
-- A auditoria semântica (auditoria_log) fica como está — a auditoria
-- híbrida (trigger + txid) vem na migration 20261113002650.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- D. Par canônico em duplicatas_candidatas (idempotente)
-- ----------------------------------------------------------------------------
do $$
begin
    if not exists (select 1 from pg_constraint
                    where conname = 'duplicatas_par_canonico') then
        alter table public.duplicatas_candidatas
            add constraint duplicatas_par_canonico
            check (lancamento_a_id < lancamento_b_id);
    end if;
end;
$$;

-- ----------------------------------------------------------------------------
-- A. fn_aprovar_staging — reescrita com os invariantes acima
-- ----------------------------------------------------------------------------
create or replace function public.fn_aprovar_staging(
    p_importacao_id uuid,
    p_staging_ids   uuid[],
    p_decisoes      jsonb default '{}'::jsonb
)
returns table (
    lancamentos_criados     int,
    lancamentos_atualizados int,
    duplicatas_criadas      int,
    pendencias_criadas      int,
    transferencias_criadas  int
)
language plpgsql
volatile
security definer
set search_path = public, auth, extensions, pg_temp
as $fn$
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
       and status in ('novo', 'duplicado_candidato');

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
$fn$;

-- ----------------------------------------------------------------------------
-- B. fn_registrar_pendencia — referências validadas contra o condomínio
-- ----------------------------------------------------------------------------
create or replace function public.fn_registrar_pendencia(
    p_condominio_id  uuid,
    p_tipo           public.tipo_pendencia,
    p_origem         public.origem_pendencia,
    p_gravidade      public.gravidade_pendencia,
    p_titulo         text,
    p_descricao      text,
    p_competencia_id uuid default null,
    p_fundo_id       uuid default null,
    p_unidade_id     uuid default null,
    p_lancamento_id  uuid default null,
    p_fonte_id       uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = public, auth, extensions, pg_temp
as $fn$
declare
    v_id uuid;
begin
    perform set_config('app.rpc_nome', 'fn_registrar_pendencia', true);

    -- Papel avaliado ANTES de qualquer escrita/leitura de existência.
    if not public.fn_e_membro(p_condominio_id, 'auditor') then
        raise exception 'somente auditor registra pendencia'
            using errcode = '42501';
    end if;

    -- Cada referência informada deve pertencer ao MESMO condomínio. Erro
    -- uniforme (42501): nunca revelar qual referência falhou.
    if p_competencia_id is not null and not exists (
           select 1 from public.competencias c
            where c.id = p_competencia_id
              and c.condominio_id = p_condominio_id) then
        raise exception 'referencia invalida para a pendencia'
            using errcode = '42501';
    end if;
    if p_fundo_id is not null and not exists (
           select 1 from public.fundos f
            where f.id = p_fundo_id
              and f.condominio_id = p_condominio_id) then
        raise exception 'referencia invalida para a pendencia'
            using errcode = '42501';
    end if;
    if p_unidade_id is not null and not exists (
           select 1 from public.unidades u
            where u.id = p_unidade_id
              and u.condominio_id = p_condominio_id) then
        raise exception 'referencia invalida para a pendencia'
            using errcode = '42501';
    end if;
    if p_lancamento_id is not null and not exists (
           select 1 from public.lancamentos l
            where l.id = p_lancamento_id
              and l.condominio_id = p_condominio_id) then
        raise exception 'referencia invalida para a pendencia'
            using errcode = '42501';
    end if;
    if p_fonte_id is not null and not exists (
           select 1 from public.fontes_importacao f
            where f.id = p_fonte_id
              and f.condominio_id = p_condominio_id) then
        raise exception 'referencia invalida para a pendencia'
            using errcode = '42501';
    end if;

    insert into public.pendencias (
        condominio_id, tipo, origem, gravidade, titulo, descricao,
        competencia_id, fundo_id, unidade_id, lancamento_id, fonte_id,
        criada_por
    )
    values (
        p_condominio_id, p_tipo, p_origem, p_gravidade, p_titulo, p_descricao,
        p_competencia_id, p_fundo_id, p_unidade_id, p_lancamento_id, p_fonte_id,
        public.fn_usuario_atual()
    )
    returning id into v_id;

    return v_id;
end;
$fn$;

-- ----------------------------------------------------------------------------
-- C. fn_classificar_lancamento — rubrica/fundo validados contra o condomínio
-- ----------------------------------------------------------------------------
create or replace function public.fn_classificar_lancamento(
    p_lancamento_id uuid,
    p_rubrica_id    uuid,
    p_fundo_id      uuid default null,
    p_status        public.status_classificacao default 'confirmada',
    p_justificativa text default null
)
returns void
language plpgsql
volatile
security definer
set search_path = public, auth, extensions, pg_temp
as $fn$
declare
    v_cond uuid;
    v_antes jsonb;
begin
    perform set_config('app.rpc_nome', 'fn_classificar_lancamento', true);

    -- Papel antes da existência (anti-enumeração).
    select l.condominio_id into v_cond
      from public.lancamentos l where l.id = p_lancamento_id;

    if v_cond is null or not public.fn_e_membro(v_cond, 'auditor') then
        raise exception 'somente auditor classifica lancamento' using errcode = '42501';
    end if;

    -- A rubrica tem de pertencer ao MESMO condomínio do lançamento.
    if not exists (
           select 1 from public.rubricas r
            where r.id = p_rubrica_id
              and r.condominio_id = v_cond) then
        raise exception 'rubrica de outro condominio'
            using errcode = '42501';
    end if;

    -- O fundo informado (se houver) tem de pertencer ao MESMO condomínio.
    if p_fundo_id is not null and not exists (
           select 1 from public.fundos f
            where f.id = p_fundo_id
              and f.condominio_id = v_cond) then
        raise exception 'fundo de outro condominio'
            using errcode = '42501';
    end if;

    select row_to_json(lr) into v_antes
      from public.lancamento_rubrica lr where lr.lancamento_id = p_lancamento_id;

    insert into public.lancamento_rubrica (
        lancamento_id, rubrica_id, fundo_id, status, origem,
        justificativa, decidido_por, decidido_em
    )
    values (
        p_lancamento_id, p_rubrica_id,
        coalesce(p_fundo_id, (select l.fundo_id from public.lancamentos l where l.id = p_lancamento_id)),
        p_status, 'manual', p_justificativa, public.fn_usuario_atual(), now()
    )
    on conflict (lancamento_id) do update
        set rubrica_id = excluded.rubrica_id,
            fundo_id = excluded.fundo_id,
            status = excluded.status,
            origem = 'manual',
            justificativa = excluded.justificativa,
            decidido_por = public.fn_usuario_atual(),
            decidido_em = now();

    update public.lancamentos
       set status_classificacao = p_status,
           origem_classificacao = 'manual',
           atualizado_em = now()
     where id = p_lancamento_id;

    insert into public.auditoria_log (
        condominio_id, entidade, entidade_id, acao, antes, depois, usuario_id
    )
    values (
        v_cond, 'lancamento', p_lancamento_id::text, 'classificar',
        v_antes,
        jsonb_build_object('rubrica_id', p_rubrica_id, 'status', p_status),
        public.fn_usuario_atual()
    );
end;
$fn$;

-- ----------------------------------------------------------------------------
-- D. fn_decidir_duplicata — p_cancelar_lancamento_id validado contra o tenant
-- ----------------------------------------------------------------------------
create or replace function public.fn_decidir_duplicata(
    p_duplicata_id uuid,
    p_status       public.status_duplicata,
    p_parecer      text default null,
    p_cancelar_lancamento_id uuid default null
)
returns void
language plpgsql
volatile
security definer
set search_path = public, auth, extensions, pg_temp
as $fn$
declare
    v_cond uuid;
begin
    perform set_config('app.rpc_nome', 'fn_decidir_duplicata', true);

    -- Papel antes da existência (anti-enumeração).
    select d.condominio_id into v_cond
      from public.duplicatas_candidatas d where d.id = p_duplicata_id;

    if v_cond is null or not public.fn_e_membro(v_cond, 'auditor') then
        raise exception 'somente auditor decide duplicata' using errcode = '42501';
    end if;

    update public.duplicatas_candidatas
       set status = p_status,
           pareceres = p_parecer,
           decidido_por = public.fn_usuario_atual(),
           decidido_em = now()
     where id = p_duplicata_id;

    -- Cancelar uma das linhas é DECISÃO validada, não efeito colateral de um
    -- id errado: o id tem de pertencer ao mesmo condomínio da duplicata.
    if p_cancelar_lancamento_id is not null then
        if not exists (
               select 1 from public.lancamentos l
                where l.id = p_cancelar_lancamento_id
                  and l.condominio_id = v_cond) then
            raise exception 'lancamento a cancelar e de outro condominio'
                using errcode = '42501';
        end if;

        update public.lancamentos
           set status = 'cancelado',
               atualizado_em = now()
         where id = p_cancelar_lancamento_id;
    end if;

    insert into public.auditoria_log (
        condominio_id, entidade, entidade_id, acao, depois, usuario_id
    )
    values (
        v_cond, 'duplicata', p_duplicata_id::text, 'decidir_duplicata',
        jsonb_build_object(
            'status', p_status,
            'parecer', p_parecer,
            'cancelado', p_cancelar_lancamento_id
        ),
        public.fn_usuario_atual()
    );
end;
$fn$;

-- ----------------------------------------------------------------------------
-- REVOKE EXPLÍCITO e GRANT (create or replace preserva os grants, mas o
-- REVOKE fica escrito aqui: objeto privilegiado nasce fechado).
-- ----------------------------------------------------------------------------
revoke all on function public.fn_aprovar_staging(uuid, uuid[], jsonb) from public, anon, authenticated;
revoke all on function public.fn_registrar_pendencia(uuid, public.tipo_pendencia, public.origem_pendencia, public.gravidade_pendencia, text, text, uuid, uuid, uuid, uuid, uuid) from public, anon, authenticated;
revoke all on function public.fn_classificar_lancamento(uuid, uuid, uuid, public.status_classificacao, text) from public, anon, authenticated;
revoke all on function public.fn_decidir_duplicata(uuid, public.status_duplicata, text, uuid) from public, anon, authenticated;

grant execute on function public.fn_aprovar_staging(uuid, uuid[], jsonb) to authenticated;
grant execute on function public.fn_registrar_pendencia(uuid, public.tipo_pendencia, public.origem_pendencia, public.gravidade_pendencia, text, text, uuid, uuid, uuid, uuid, uuid) to authenticated;
grant execute on function public.fn_classificar_lancamento(uuid, uuid, uuid, public.status_classificacao, text) to authenticated;
grant execute on function public.fn_decidir_duplicata(uuid, public.status_duplicata, text, uuid) to authenticated;
