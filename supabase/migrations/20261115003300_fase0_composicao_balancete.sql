-- ============================================================================
-- MIGRATION 20261115003300 — ETAPA B: COMPOSICAO DO BALANCETE
-- ============================================================================
-- FINALIDADE (uma migration, uma finalidade):
--   registrar a COMPOSICAO do balancete (as paginas 1 e 2: composicao de
--   receitas ordinarias, despesas ordinarias, recebimentos e despesas
--   extraordinarias, por CATEGORIA e por competencia) e expor essa leitura
--   apenas para quem tem granularidade nominal.
--
-- POR QUE UMA TABELA NOVA (a `serie_historica_resumo` NAO comporta)
-- ---------------------------------------------------------------
-- A `serie_historica_resumo` guarda a SERIE DE SALDOS por rubrica/alias
-- (saldo_anterior, creditos, debitos, saldo) — a forma do RESUMO FINANCEIRO
-- (pagina 3, uma linha por fundo). A composicao e' um formato diferente:
--
--   • e' por SECAO (receitas ordinarias, despesas ordinarias, receitas
--     extraordinarias, despesas extraordinarias) e por CATEGORIA;
--   • nao tem saldo anterior nem saldo final (sao movimentos do mes);
--   • a constraint de bloco da serie so aceita 'conta' e 'aplicacao_btg';
--   • a chave unica da serie e' (condominio, ano, mes, bloco, rubrica_alias)
--     — a mesma categoria pode aparecer em secoes diferentes, o que
--     colidiria.
--
-- Portanto: tabela minima nova, com a forma da composicao.
--
-- QUEM VE O QUE
-- -------------
-- • A COMPOSICAO por categoria e' lida pelo AUDITOR (o mesmo gate de
--   granularidade 'rubrica' da `v_serie_historica`: quem tem granularidade
--   'rubrica' ou 'unidade'). Com a politica de visibilidade atual, o auditor
--   (granularidade 'unidade') ve; o leitor (granularidade 'fundo') recebe
--   ZERO linhas.
-- • O LEITOR ve APENAS os totais, derivados da view por fundo
--   (`v_saldos_fundos_competencia`: creditos e debitos da Conta Condominio).
--
-- ACESSO
-- ------
-- • Tabela: RLS ligada e forcada, revoke triplo, sem grant de leitura para
--   `authenticated` (o caminho de leitura do app e' a VIEW);
-- • View: `security_barrier = true`, filtro de tenant explicito, owner
--   `app_owner`, revoke triplo + grant ao `authenticated` + entrada na
--   lista de grants permitidos.
--
-- Idempotencia: `create table if not exists` + `drop policy if exists` +
-- `create policy` + `create or replace view` + revoke/grant + `on conflict
-- do nothing` na lista de grants.
-- ============================================================================

-- ============================================================================
-- TABELA
-- ============================================================================
create table if not exists public.balancete_composicao (
    id              uuid primary key default gen_random_uuid(),
    condominio_id   uuid not null references public.condominios(id) on delete cascade,
    competencia_id  uuid not null references public.competencias(id) on delete cascade,
    ano             smallint not null check (ano between 2000 and 2100),
    mes             smallint not null check (mes between 1 and 12),

    -- As secoes das paginas 1 e 2 do balancete.
    secao           text not null check (secao in (
                        'arrecadacao',
                        'receitas_ordinarias',
                        'despesas_ordinarias',
                        'receitas_extraordinarias',
                        'despesas_extraordinarias'
                    )),

    -- Rotulo EXATO como vem no balancete (ex.: 'DESPESAS COM PESSOAL').
    categoria       text not null,

    -- A rubrica canonica correspondente (quando o alias resolve).
    rubrica_id      uuid null references public.rubricas(id),

    -- credito = entrada da categoria; debito = saida.
    natureza        public.tipo_movimento not null,

    -- Valor sempre POSITIVO: o sentido vem de `natureza`.
    valor           numeric(14,2) not null check (valor >= 0),

    -- O fundo a que a categoria pertence (o que permite conferir a
    -- composicao com os saldos por fundo do RESUMO FINANCEIRO).
    fundo_id        uuid null references public.fundos(id),

    -- RASTREABILIDADE DA FONTE (o PDF do balancete)
    fonte_id        uuid not null references public.fontes_importacao(id),
    linha_origem    int not null,

    criado_em        timestamptz not null default now(),

    constraint balancete_composicao_unica unique (competencia_id, secao, categoria)
);

comment on table public.balancete_composicao is
    'Composicao do balancete (paginas 1 e 2) por secao e categoria, por competencia. Complementa o RESUMO FINANCEIRO (que fica em serie_historica_resumo): aqui esta o detalhe por categoria, lido so por quem tem granularidade nominal.';

comment on column public.balancete_composicao.secao is
    'Secao da composicao do balancete:receitas_ordinarias, despesas_ordinarias, receitas_extraordinarias ou despesas_extraordinarias.';

comment on column public.balancete_composicao.categoria is
    'Rotulo EXATO da categoria no balancete (ex.: ''DESPESAS COM PESSOAL'').';

create index if not exists ix_balancete_composicao_competencia
    on public.balancete_composicao (condominio_id, ano, mes, secao);

-- ============================================================================
-- RLS
-- ============================================================================
alter table public.balancete_composicao enable row level security;
alter table public.balancete_composicao force  row level security;

-- ============================================================================
-- POLICIES
-- ============================================================================
drop policy if exists balancete_composicao_leitura on public.balancete_composicao;
create policy balancete_composicao_leitura
    on public.balancete_composicao
    for select
    to authenticated
    using (public.fn_acessa_condominio(condominio_id));

drop policy if exists balancete_composicao_escrita on public.balancete_composicao;
create policy balancete_composicao_escrita
    on public.balancete_composicao
    for all
    to authenticated
    using (public.fn_e_membro(condominio_id, 'auditor'))
    with check (public.fn_e_membro(condominio_id, 'auditor'));

-- ============================================================================
-- GRANTS — revoke triplo
-- ============================================================================
revoke all on public.balancete_composicao from public, anon, authenticated;

-- A VIEW que expoe esta tabela e' do `app_owner` (BYPASSRLS) e o acesso
-- dela NAO passa pelo RLS da tabela: o `app_owner` precisa do privilegio
-- de leitura (mesmo padrao de `serie_historica_resumo`).
grant select on public.balancete_composicao to app_owner;

-- (as tabelas novas usam `gen_random_uuid()`: nao ha sequencia nova
--  para revogar — e a revogacao de sequencias e' do bootstrap.)

-- ============================================================================
-- v_balancete_composicao — gate de granularidade (so auditor)
-- ============================================================================
-- O gate e' o MESMO da `v_serie_historica`: o usuario ve a composicao
-- quando o maior nivel de granularidade que ele tem no condominio e' 'rubrica'
-- ou 'unidade'. O leitor (granularidade 'fundo') recebe ZERO linhas.
create or replace view public.v_balancete_composicao
with (security_barrier = true) as
with pol as (
    select c.condominio_id,
           coalesce(max(cv.rank)::integer, 0) as rank_max
      from (select distinct b.condominio_id
              from public.balancete_composicao b
             where b.condominio_id in (
                     select condominio_id from public.fn_condominios_do_usuario())) c
      left join (
            select cv.condominio_id, o.rank
              from public.config_visibilidade cv
              join lateral public.fn_papeis_do_usuario(cv.condominio_id) pu(papel)
                on pu.papel = cv.papel
              join public.granularidade_ordem o
                on o.granularidade = cv.granularidade_max
           ) cv on cv.condominio_id = c.condominio_id
     group by c.condominio_id
)
select
    b.condominio_id,
    b.ano,
    b.mes,
    b.competencia_id,
    b.secao,
    b.categoria,
    b.rubrica_id,
    b.natureza,
    b.valor,
    b.fundo_id,
    b.fonte_id,
    b.linha_origem
from public.balancete_composicao b
join pol p on p.condominio_id = b.condominio_id
where p.rank_max >= (
        select rank from public.granularidade_ordem where granularidade = 'rubrica')
  and b.condominio_id in (select condominio_id from public.fn_condominios_do_usuario());

comment on view public.v_balancete_composicao is
    'Composicao do balancete por categoria e competencia. Gate de granularidade igual ao da v_serie_historica: so quem tem granularidade rubrica/unidade (o auditor) ve; o leitor recebe zero linhas e ve apenas os totais derivados da view por fundo.';

grant create on schema public to app_owner;

alter view public.v_balancete_composicao owner to app_owner;

revoke create on schema public from app_owner;

revoke all on public.v_balancete_composicao from public, anon, authenticated;

grant select on public.v_balancete_composicao to authenticated;

-- A lista permitida (fonte unica do drift T42) acompanha o grant novo.
insert into public.config_grants_permitidos (
    schema_nome, objeto_nome, papel, privilegios, justificativa
)
values ('public', 'v_balancete_composicao', 'authenticated', 'SELECT',
        'Composicao do balancete por categoria (gate de granularidade: so o auditor).')
on conflict (schema_nome, objeto_nome, papel, privilegios) do nothing;
