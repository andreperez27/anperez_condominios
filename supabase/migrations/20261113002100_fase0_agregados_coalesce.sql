-- ============================================================================
-- MIGRATION 021 — FASE 1: AGREGACOES QUE RETORNAM NULL
-- ============================================================================
-- ACHADO A5 (auditoria de 13/11/2026): nas 5 views financeiras, as somas de
-- credito e debito usavam `sum(l.valor) filter (where tipo_movimento = ...)`
-- SEM `coalesce`. O `sum` de um filtro que nao casa nenhuma linha devolve
-- NULL (e nao 0), e `creditos - NULL` = NULL: o `saldo_movimento` (e o
-- `resultado`) saiam NULL sempre que a celula nao tinha debito (ou nao tinha
-- credito).
--
-- MEDICAO NO FIXTURE (condominio A, 2026-10): o fundo BENFEITORIAS (so
-- credito) tinha `saldo_movimento = NULL`; e a SOMA dos saldos por fundo
-- dava 980 contra um consolidado de 1.030 — uma divergencia silenciosa de
-- R$ 50 no painel, sem nenhum erro em lugar nenhum.
--
-- O QUE MUDA: apenas as duas somas passam a devolver 0 quando nao ha linhas.
-- A regra de supressao por limiar (que devolve NULL + `suprimido = true`)
-- permanece INTACTA: uma celula suprimida continua NULL, e continua
-- distinguivel de uma celula que vale zero.
--
-- As definicoes abaixo foram geradas a partir da migration 01800 (que esta
-- aplicada) com a unica alteracao sendo o `coalesce` — a lista de colunas,
-- a ordem e os tipos sao IDENTICOS, exigencia do `create or replace view`.
--
-- ROLLBACK: `create or replace view` com as definicoes anteriores (a
-- migration 01800 esta no historico do repositorio).
--
-- Documento de referencia: docs/AUDITORIA_TECNICA_ANPEREZ_CONDOMINIOS.md (A5)
-- Idempotente: `create or replace view` nao muda nada se ja estiver igual.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- v_resumo_competencia_fundo: somas com coalesce (celula sem debito/credito deixa de ser NULL)
-- ----------------------------------------------------------------------------
create or replace view public.v_resumo_competencia_fundo
with (security_barrier = true) as
with cells as (
    select
        l.condominio_id,
        c.ano,
        c.mes,
        l.fundo_id,
        f.nome                                          as fundo_nome,
        f.natureza                                      as fundo_natureza,
        count(*)                                        as qtd_lancamentos,
        coalesce(sum(l.valor) filter (where l.tipo_movimento = 'credito'), 0) as creditos,
        coalesce(sum(l.valor) filter (where l.tipo_movimento = 'debito'), 0)  as debitos,
        count(distinct l.unidade_id) filter (where l.unidade_id is not null) as qtd_unidades
    from public.lancamentos l
    join public.competencias c on c.id = l.competencia_id
    join public.fundos f       on f.id = l.fundo_id
    where l.status = 'ativo'
      and l.condominio_id in (select condominio_id from public.fn_condominios_do_usuario())
    group by l.condominio_id, c.ano, c.mes, l.fundo_id, f.nome, f.natureza
),
pol as (
    select c.condominio_id,
           coalesce(max(cv.limiar_minimo_unidades), 5) as limiar
      from (select distinct condominio_id from cells) c
      left join (
            select cv.condominio_id, cv.limiar_minimo_unidades
              from public.config_visibilidade cv
              join public.fn_papeis_do_usuario(cv.condominio_id) pu
                on pu.papel = cv.papel
      ) cv on cv.condominio_id = c.condominio_id
     group by c.condominio_id
)
select
    s.condominio_id,
    s.ano,
    s.mes,
    s.fundo_id,
    s.fundo_nome,
    s.fundo_natureza,
    s.qtd_lancamentos,
    case when s.qtd_unidades > 0 and s.qtd_unidades < p.limiar then null else s.creditos end,
    case when s.qtd_unidades > 0 and s.qtd_unidades < p.limiar then null else s.debitos  end,
    case when s.qtd_unidades > 0 and s.qtd_unidades < p.limiar then null
         else s.creditos - s.debitos end                     as saldo_movimento,
    s.qtd_unidades,
    (s.qtd_unidades > 0 and s.qtd_unidades < p.limiar)       as suprimido
from cells s
join pol p on p.condominio_id = s.condominio_id;

-- ----------------------------------------------------------------------------
-- v_resumo_competencia_rubrica: somas com coalesce (celula sem debito/credito deixa de ser NULL)
-- ----------------------------------------------------------------------------
create or replace view public.v_resumo_competencia_rubrica
with (security_barrier = true) as
with cells as (
    select
        l.condominio_id,
        c.ano,
        c.mes,
        r.id                                            as rubrica_id,
        r.nome                                          as rubrica_nome,
        r.natureza                                      as rubrica_natureza,
        count(*)                                        as qtd_lancamentos,
        coalesce(sum(l.valor) filter (where l.tipo_movimento = 'credito'), 0) as creditos,
        coalesce(sum(l.valor) filter (where l.tipo_movimento = 'debito'), 0)  as debitos,
        count(distinct l.unidade_id) filter (where l.unidade_id is not null) as qtd_unidades
    from public.lancamentos l
    join public.competencias c      on c.id = l.competencia_id
    join public.lancamento_rubrica lr on lr.lancamento_id = l.id
    join public.rubricas r          on r.id = lr.rubrica_id
    where l.status = 'ativo'
      and l.condominio_id in (select condominio_id from public.fn_condominios_do_usuario())
    group by l.condominio_id, c.ano, c.mes, r.id, r.nome, r.natureza
),
pol as (
    select c.condominio_id,
           coalesce(max(cv.limiar_minimo_unidades), 5) as limiar,
           coalesce(max(cv.rank), 0)                   as rank_max
      from (select distinct condominio_id from cells) c
      left join (
            select cv.condominio_id, cv.limiar_minimo_unidades, o.rank
              from public.config_visibilidade cv
              join public.fn_papeis_do_usuario(cv.condominio_id) pu
                on pu.papel = cv.papel
              join public.granularidade_ordem o
                on o.granularidade = cv.granularidade_max
      ) cv on cv.condominio_id = c.condominio_id
     group by c.condominio_id
)
select
    s.condominio_id,
    s.ano,
    s.mes,
    s.rubrica_id,
    s.rubrica_nome,
    s.rubrica_natureza,
    s.qtd_lancamentos,
    case when s.qtd_unidades > 0 and s.qtd_unidades < p.limiar then null else s.creditos end,
    case when s.qtd_unidades > 0 and s.qtd_unidades < p.limiar then null else s.debitos  end,
    s.qtd_unidades,
    (s.qtd_unidades > 0 and s.qtd_unidades < p.limiar)       as suprimido
from cells s
join pol p on p.condominio_id = s.condominio_id
where p.rank_max >= (select rank from public.granularidade_ordem
                      where granularidade = 'rubrica');

-- ----------------------------------------------------------------------------
-- v_resultado_bruto: somas com coalesce (celula sem debito/credito deixa de ser NULL)
-- ----------------------------------------------------------------------------
create or replace view public.v_resultado_bruto
with (security_barrier = true) as
with cells as (
    select
        l.condominio_id,
        c.ano,
        c.mes,
        count(*)                                        as qtd_lancamentos,
        coalesce(sum(l.valor) filter (where l.tipo_movimento = 'credito'), 0) as creditos,
        coalesce(sum(l.valor) filter (where l.tipo_movimento = 'debito'), 0)  as debitos,
        count(distinct l.unidade_id) filter (where l.unidade_id is not null) as qtd_unidades
    from public.lancamentos l
    join public.competencias c on c.id = l.competencia_id
    where l.status = 'ativo'
      and l.condominio_id in (select condominio_id from public.fn_condominios_do_usuario())
    group by l.condominio_id, c.ano, c.mes
),
pol as (
    select c.condominio_id,
           coalesce(max(cv.limiar_minimo_unidades), 5) as limiar
      from (select distinct condominio_id from cells) c
      left join (
            select cv.condominio_id, cv.limiar_minimo_unidades
              from public.config_visibilidade cv
              join public.fn_papeis_do_usuario(cv.condominio_id) pu
                on pu.papel = cv.papel
      ) cv on cv.condominio_id = c.condominio_id
     group by c.condominio_id
)
select
    s.condominio_id,
    s.ano,
    s.mes,
    s.qtd_lancamentos,
    case when s.qtd_unidades > 0 and s.qtd_unidades < p.limiar then null else s.creditos end,
    case when s.qtd_unidades > 0 and s.qtd_unidades < p.limiar then null else s.debitos  end,
    case when s.qtd_unidades > 0 and s.qtd_unidades < p.limiar then null
         else s.creditos - s.debitos end                     as resultado,
    s.qtd_unidades,
    (s.qtd_unidades > 0 and s.qtd_unidades < p.limiar)       as suprimido
from cells s
join pol p on p.condominio_id = s.condominio_id;

-- ----------------------------------------------------------------------------
-- v_resultado_liquido: somas com coalesce (celula sem debito/credito deixa de ser NULL)
-- ----------------------------------------------------------------------------
create or replace view public.v_resultado_liquido
with (security_barrier = true) as
with cells as (
    select
        l.condominio_id,
        c.ano,
        c.mes,
        count(*)                                        as qtd_lancamentos,
        coalesce(sum(l.valor) filter (where l.tipo_movimento = 'credito'), 0) as creditos,
        coalesce(sum(l.valor) filter (where l.tipo_movimento = 'debito'), 0)  as debitos,
        count(distinct l.unidade_id) filter (where l.unidade_id is not null) as qtd_unidades
    from public.lancamentos l
    join public.competencias c on c.id = l.competencia_id
    where l.status = 'ativo'
      and l.condominio_id in (select condominio_id from public.fn_condominios_do_usuario())
    group by l.condominio_id, c.ano, c.mes
),
pol as (
    select c.condominio_id,
           coalesce(max(cv.limiar_minimo_unidades), 5) as limiar
      from (select distinct condominio_id from cells) c
      left join (
            select cv.condominio_id, cv.limiar_minimo_unidades
              from public.config_visibilidade cv
              join public.fn_papeis_do_usuario(cv.condominio_id) pu
                on pu.papel = cv.papel
      ) cv on cv.condominio_id = c.condominio_id
     group by c.condominio_id
)
select
    s.condominio_id,
    s.ano,
    s.mes,
    s.qtd_lancamentos,
    case when s.qtd_unidades > 0 and s.qtd_unidades < p.limiar then null else s.creditos end,
    case when s.qtd_unidades > 0 and s.qtd_unidades < p.limiar then null else s.debitos  end,
    case when s.qtd_unidades > 0 and s.qtd_unidades < p.limiar then null
         else s.creditos - s.debitos end                     as resultado,
    -- Transferências ainda em análise: valores que o líquido NÃO desconta.
    case when s.qtd_unidades > 0 and s.qtd_unidades < p.limiar then null
         else coalesce((
             select sum(t.valor)
             from public.transferencias_internas t
             join public.competencias ct on ct.id = t.competencia_id
             where t.condominio_id = s.condominio_id
               and ct.ano = s.ano
               and ct.mes = s.mes
               and t.status = 'sugerida'
         ), 0) end                                           as transferencias_pendentes,
    case when s.qtd_unidades > 0 and s.qtd_unidades < p.limiar then null
         else coalesce((
             select sum(t.valor)
             from public.transferencias_internas t
             join public.competencias ct on ct.id = t.competencia_id
             where t.condominio_id = s.condominio_id
               and ct.ano = s.ano
               and ct.mes = s.mes
               and t.status = 'confirmada'
         ), 0) end                                           as transferencias_confirmadas,
    s.qtd_unidades,
    (s.qtd_unidades > 0 and s.qtd_unidades < p.limiar)       as suprimido
from cells s
join pol p on p.condominio_id = s.condominio_id;

-- ----------------------------------------------------------------------------
-- v_resultado_liquido_por_fundo: somas com coalesce (celula sem debito/credito deixa de ser NULL)
-- ----------------------------------------------------------------------------
create or replace view public.v_resultado_liquido_por_fundo
with (security_barrier = true) as
with cells as (
    select
        l.condominio_id,
        c.ano,
        c.mes,
        l.fundo_id,
        f.nome                                          as fundo_nome,
        count(*)                                        as qtd_lancamentos,
        coalesce(sum(l.valor) filter (where l.tipo_movimento = 'credito'), 0) as creditos,
        coalesce(sum(l.valor) filter (where l.tipo_movimento = 'debito'), 0)  as debitos,
        count(distinct l.unidade_id) filter (where l.unidade_id is not null) as qtd_unidades
    from public.lancamentos l
    join public.competencias c on c.id = l.competencia_id
    join public.fundos f       on f.id = l.fundo_id
    where l.status = 'ativo'
      and l.condominio_id in (select condominio_id from public.fn_condominios_do_usuario())
      -- desconta a ponta de destino das transferências confirmadas
      and not exists (
            select 1
            from public.transferencias_internas t
            where t.lancamento_destino_id = l.id
              and t.status = 'confirmada'
      )
    group by l.condominio_id, c.ano, c.mes, l.fundo_id, f.nome
),
pol as (
    select c.condominio_id,
           coalesce(max(cv.limiar_minimo_unidades), 5) as limiar
      from (select distinct condominio_id from cells) c
      left join (
            select cv.condominio_id, cv.limiar_minimo_unidades
              from public.config_visibilidade cv
              join public.fn_papeis_do_usuario(cv.condominio_id) pu
                on pu.papel = cv.papel
      ) cv on cv.condominio_id = c.condominio_id
     group by c.condominio_id
)
select
    s.condominio_id,
    s.ano,
    s.mes,
    s.fundo_id,
    s.fundo_nome,
    s.qtd_lancamentos,
    case when s.qtd_unidades > 0 and s.qtd_unidades < p.limiar then null else s.creditos end,
    case when s.qtd_unidades > 0 and s.qtd_unidades < p.limiar then null else s.debitos  end,
    case when s.qtd_unidades > 0 and s.qtd_unidades < p.limiar then null
         else s.creditos - s.debitos end                     as resultado,
    s.qtd_unidades,
    (s.qtd_unidades > 0 and s.qtd_unidades < p.limiar)       as suprimido
from cells s
join pol p on p.condominio_id = s.condominio_id;

-- ----------------------------------------------------------------------------
-- REVOKE / GRANT EXPLICITOS (defesa em profundidade)
-- ----------------------------------------------------------------------------
-- O `create or replace view` preserva os privilegios, mas a regra do projeto
-- (e o auditor estatico do build) e: todo objeto redefinido numa migration
-- recebe, NELA PROPRIA, o revoke explicito de `public`/`anon`/`authenticated`
-- e o grant do que e permitido. Assim o objeto nasce fechado, sem depender do
-- que veio antes.
revoke all on public.v_resumo_competencia_fundo     from public, anon, authenticated;
revoke all on public.v_resumo_competencia_rubrica   from public, anon, authenticated;
revoke all on public.v_resultado_bruto             from public, anon, authenticated;
revoke all on public.v_resultado_liquido           from public, anon, authenticated;
revoke all on public.v_resultado_liquido_por_fundo from public, anon, authenticated;

grant select on public.v_resumo_competencia_fundo     to authenticated;
grant select on public.v_resumo_competencia_rubrica   to authenticated;
grant select on public.v_resultado_bruto             to authenticated;
grant select on public.v_resultado_liquido           to authenticated;
grant select on public.v_resultado_liquido_por_fundo to authenticated;

-- ----------------------------------------------------------------------------
-- CONFERENCIA (o resultado esperado e 0 celulas com NULL):
--
--   select count(*)::int
--     from public.v_resumo_competencia_fundo
--    where saldo_movimento is null;
--
--   select count(*)::int
--     from public.v_resumo_competencia_fundo f
--    join public.v_resultado_bruto b
--      on b.condominio_id = f.condominio_id
--     and b.ano = f.ano and b.mes = f.mes
--   where f.saldo_movimento is not distinct from b.resultado
--     and (select sum(c.creditos) - sum(c.debitos)
--             from public.v_resumo_competencia_fundo c
--            where c.condominio_id = f.condominio_id
--              and c.ano = f.ano and c.mes = f.mes)
--       is distinct from b.resultado;
-- ============================================================================
