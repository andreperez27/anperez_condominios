-- ============================================================================
-- MIGRATION 20261115003500 — ETAPA C: SALDO DAS APLICAÇÕES FINANCEIRAS
-- ============================================================================
-- FINALIDADE (uma migration, uma finalidade):
--   registrar a posição de cada APLICAÇÃO FINANCEIRA por competência (a
--   conta de investimento administrada pelo síndico) e expor o saldo para o
--   painel — com a última posição disponível quando o extrato do mês não
--   chegou.
--
-- O QUE A APLICAÇÃO É (e o que ela NÃO é)
-- -----------------------------------------
-- A aplicação (o BTG do Fundo de Reserva) NÃO é uma conta da administradora: ela não
-- aparece no extrato nem no balancete da administradora. É o dinheiro do
-- recurso, guardado em outro lugar.
--
-- Por isso:
--   • ela NÃO entra no saldo do balancete (a soma dos 5 fundos da administradora
--     continua igual à linha 'SALDO FINAL' do balancete — comparação, nunca
--     soma);
--   • ela APARECE SEPARADA no painel ("Aplicações (extrato do síndico)"); e
--   • o "Fundo de Reserva total" é a conta da administradora + a aplicação.
--
-- A POSIÇÃO (espelha o extrato da aplicação)
-- -------------------------------------------
-- A tabela e' o espelho do EXTRATO DA APLICAÇÃO, na mesma forma do caixa
-- local: os valores sao de ORIGEM e um CHECK garante o fechamento:
--
--     saldo_final = saldo_anterior + aportes + rendimentos
--                    - resgates - impostos_tarifas
--
--   • `aportes`         — dinheiro que ENTRA na aplicacao (a transferencia do
--                          fundo de origem para o BTG): nao e' despesa;
--   • `rendimentos`      — rendimento do investimento;
--   • `resgates`         — dinheiro que SAI da aplicacao (volta para uma conta
--                          do condominio): nao e' receita;
--   • `impostos_tarifas` — IR, IOF e tarifas do investimento.
--
-- A EQUACAO ESPELHA O EXTRATO e o banco RECUSA a linha que nao fecha.
--
-- "SO EXISTE LINHA PARA A COMPETENCIA COM EXTRATO RECEBIDO"
-- --------------------------------------------------------
-- A tabela guarda o que foi RECEBIDO: a competencia sem extrato nao tem
-- linha (nao ha zero, nao ha palpite). A VIEW e' quem responde "qual e' a
-- ultima posicao conhecida ate esta competencia":
--   • `saldo_atual`             — a posicao do PROPRIO mes (NULL se nao ha);
--   • `saldo_ultima_posicao`    — a ultima posicao conhecida (NULL se nunca
--                                 houve extrato: posicao desconhecida, nunca 0);
--   • `competencia_posicao_*`  — de que mes e' essa posicao;
--   • `desatualizada`           — a posicao nao e' do mes;
--   • `meses_atraso`            — quantos meses estao em atraso.
--
-- ⚠️ Uma posicao DESATUALIZADA NUNCA entra no saldo total como se fosse do
-- mes: ela aparece separada, com alerta (e a pendencia de auditoria diz
-- "sem extrato desde AAAA-MM" e quantos meses estao em atraso).
--
-- ACESSO
-- ------
-- • Tabela: RLS ligada e forcada, revoke triplo, SEM grant de leitura para o
--   `authenticated` (o caminho de leitura do app e' a VIEW); `grant select`
--   ao `app_owner` (a view precisa atravessar o RLS da tabela);
-- • View: `security_barrier = true`, filtro de tenant explicito, owner
--   `app_owner`, revoke triplo + grant ao `authenticated` + entrada na
--   lista de grants permitidos;
-- • O LEITOR pode ler a view: e' agregado por competencia, sem coluna de
--   unidade e sem celula pequena.
--
-- Idempotencia: `create table if not exists` + `drop policy if exists` +
-- `create policy` + `create or replace view` + revoke/grant + `on conflict
-- do nothing` na lista de grants.
-- ============================================================================

-- ============================================================================
-- TABELA
-- ============================================================================
create table if not exists public.aplicacao_financeira_competencia (
    id              uuid primary key default gen_random_uuid(),
    condominio_id   uuid not null references public.condominios(id) on delete cascade,
    competencia_id  uuid not null references public.competencias(id) on delete cascade,
    -- A aplicacao (um `fundo` de natureza 'aplicacao_financeira').
    aplicacao_id    uuid not null references public.fundos(id) on delete cascade,

    -- ===== ESPELHO DO EXTRATO DA APLICACAO (dado de ORIGEM) =====
    saldo_anterior  numeric(14,2) not null default 0 check (saldo_anterior >= 0),
    aportes          numeric(14,2) not null default 0 check (aportes >= 0),
    rendimentos      numeric(14,2) not null default 0 check (rendimentos >= 0),
    resgates         numeric(14,2) not null default 0 check (resgates >= 0),
    impostos_tarifas numeric(14,2) not null default 0 check (impostos_tarifas >= 0),
    -- O SALDO DO EXTRATO (nao e' calculado: o CHECK abaixo e' que garante o
    -- fechamento com as colunas acima).
    saldo_final      numeric(14,2) not null,

    -- RASTREABILIDADE DA FONTE (o extrato da aplicacao, quando ele chega)
    fonte_id        uuid null references public.fontes_importacao(id),
    linha_origem    int null,

    criado_em        timestamptz not null default now(),

    constraint aplicacao_financeira_competencia_unica unique (competencia_id, aplicacao_id),

    -- O extrato tem de fechar: saldo anterior + aportes + rendimentos
    -- - resgates - impostos = saldo.
    constraint aplicacao_financeira_equacao check (
        saldo_final = saldo_anterior + aportes + rendimentos - resgates - impostos_tarifas
    )
);

comment on table public.aplicacao_financeira_competencia is
    'Posicao de cada aplicacao financeira por competencia (espelho do extrato da aplicacao, administrada pelo sindico). A tabela so tem linha da competencia cujo extrato foi RECEBIDO: competencia sem extrato nao tem linha (posicao desconhecida, nunca zero).';

comment on column public.aplicacao_financeira_competencia.aportes is
    'Dinheiro que entra na aplicacao (transferencia do fundo de origem). Na administradora e'' um DEBITO do fundo, mas nao e'' despesa: e'' mudanca de lugar do mesmo dinheiro.';

comment on column public.aplicacao_financeira_competencia.resgates is
    'Dinheiro que sai da aplicacao (volta para uma conta do condominio). Na administradora e'' um CREDITO, mas nao e'' receita: e'' mudanca de lugar do mesmo dinheiro.';

comment on column public.aplicacao_financeira_competencia.impostos_tarifas is
    'Impostos e tarifas do investimento (IR, IOF, tarifas). Ficam dentro da aplicacao: nao mexem nas contas da administradora.';

-- ============================================================================
-- RLS
-- ============================================================================
alter table public.aplicacao_financeira_competencia enable row level security;
alter table public.aplicacao_financeira_competencia force  row level security;

-- ============================================================================
-- POLICIES
-- ============================================================================
drop policy if exists aplicacao_financeira_competencia_leitura
    on public.aplicacao_financeira_competencia;
create policy aplicacao_financeira_competencia_leitura
    on public.aplicacao_financeira_competencia
    for select
    to authenticated
    using (public.fn_acessa_condominio(condominio_id));

drop policy if exists aplicacao_financeira_competencia_escrita
    on public.aplicacao_financeira_competencia;
create policy aplicacao_financeira_competencia_escrita
    on public.aplicacao_financeira_competencia
    for all
    to authenticated
    using (public.fn_e_membro(condominio_id, 'auditor'))
    with check (public.fn_e_membro(condominio_id, 'auditor'));

-- ============================================================================
-- GRANTS — revoke triplo
-- ============================================================================
revoke all on public.aplicacao_financeira_competencia from public, anon, authenticated;

-- A VIEW que expoe esta tabela e' do `app_owner` (BYPASSRLS) e o acesso
-- dela NAO passa pelo RLS da tabela: o `app_owner` precisa do privilegio de
-- leitura (mesmo padrao de `serie_historica_resumo`).
grant select on public.aplicacao_financeira_competencia to app_owner;

-- ============================================================================
-- v_saldos_aplicacoes — a posicao por competencia (e a ultima posicao)
-- ============================================================================
-- A ETAPA 36 (20261117010000) acrescenta colunas NO FIM desta view
-- (movimentacao_liquida, posicao_origem, data_ultima_atualizacao). O
-- `create or replace` recusa substituir uma view que tem mais colunas do
-- que a nova definicao produz, entao a reaplicacao idempotente precisa do
-- drop antes (a migration da Etapa 36, que vem DEPOIS, recria a view com
-- as colunas novas; o `drop if exists` nao faz nada no banco novo).
drop view if exists public.v_saldos_aplicacoes;

create or replace view public.v_saldos_aplicacoes
with (security_barrier = true) as
with aplicacoes as (
    select f.id,
           f.condominio_id,
           f.codigo,
           f.nome,
           f.fundo_origem_id
      from public.fundos f
     where f.natureza = 'aplicacao_financeira'
       and f.ativo
       and f.condominio_id in (
               select condominio_id from public.fn_condominios_do_usuario())
),
posicoes as (
    select ac.aplicacao_id,
           ac.condominio_id,
           ac.competencia_id,
           ac.saldo_anterior,
           ac.aportes,
           ac.rendimentos,
           ac.resgates,
           ac.impostos_tarifas,
           ac.saldo_final,
           ac.fonte_id,
           c.ano,
           c.mes
      from public.aplicacao_financeira_competencia ac
      join public.competencias c on c.id = ac.competencia_id
     where ac.condominio_id in (
               select condominio_id from public.fn_condominios_do_usuario())
),
-- A ULTIMA posicao conhecida ate cada competencia (por aplicacao).
ultima as (
    select distinct on (c.condominio_id, c.id, p.aplicacao_id)
           c.condominio_id,
           c.id                    as competencia_id,
           p.aplicacao_id,
           p.saldo_final,
           p.saldo_anterior,
           p.aportes,
           p.rendimentos,
           p.resgates,
           p.impostos_tarifas,
           p.fonte_id,
           p.ano,
           p.mes
      from public.competencias c
      join posicoes p
        on p.condominio_id = c.condominio_id
       and (p.ano < c.ano or (p.ano = c.ano and p.mes <= c.mes))
     where c.condominio_id in (
               select condominio_id from public.fn_condominios_do_usuario())
     order by c.condominio_id, c.id, p.aplicacao_id, p.ano desc, p.mes desc
)
select
    a.condominio_id,
    c.id                                       as competencia_id,
    c.ano,
    c.mes,
    a.id                                       as aplicacao_id,
    a.codigo                                   as aplicacao_codigo,
    a.nome                                     as aplicacao_nome,
    a.fundo_origem_id,
    -- A posicao do PROPRIO mes (NULL quando o extrato do mes nao chegou).
    case when u.ano = c.ano and u.mes = c.mes then u.saldo_final end as saldo_atual,
    -- A ULTIMA posicao conhecida (NULL se nunca houve extrato).
    u.saldo_final                              as saldo_ultima_posicao,
    u.ano                                      as competencia_posicao_ano,
    u.mes                                      as competencia_posicao_mes,
    -- A posicao e' de OUTRO mes? (a do mes, ou nenhuma).
    (u.saldo_final is not null and (u.ano <> c.ano or u.mes <> c.mes)) as desatualizada,
    -- Quantos meses estao em atraso (NULL se nunca houve extrato).
    case when u.saldo_final is null then null
         else (extract(year from age(make_date(c.ano, c.mes, 1),
                                     make_date(u.ano, u.mes, 1)))::int * 12
             + extract(month from age(make_date(c.ano, c.mes, 1),
                                      make_date(u.ano, u.mes, 1)))::int)
    end                                        as meses_atraso,
    u.saldo_anterior,
    u.aportes,
    u.rendimentos,
    u.resgates,
    u.impostos_tarifas
from public.competencias c
join aplicacoes a
  on a.condominio_id = c.condominio_id
left join ultima u
  on u.condominio_id = c.condominio_id
 and u.competencia_id = c.id
 and u.aplicacao_id = a.id
where c.condominio_id in (
          select condominio_id from public.fn_condominios_do_usuario());

comment on view public.v_saldos_aplicacoes is
    'Posicao das aplicacoes financeiras por competencia: saldo do mes, ultima posicao conhecida (com a competencia dela), indicador de desatualizada e meses em atraso. Uma posicao desatualizada NUNCA entra no saldo total como se fosse do mes.';

grant create on schema public to app_owner;

alter view public.v_saldos_aplicacoes owner to app_owner;

revoke create on schema public from app_owner;

revoke all on public.v_saldos_aplicacoes from public, anon, authenticated;

grant select on public.v_saldos_aplicacoes to authenticated;

insert into public.config_grants_permitidos (
    schema_nome, objeto_nome, papel, privilegios, justificativa
)
values ('public', 'v_saldos_aplicacoes', 'authenticated', 'SELECT',
        'Saldo das aplicacoes financeiras por competencia e a ultima posicao conhecida, para o painel.')
on conflict (schema_nome, objeto_nome, papel, privilegios) do nothing;

-- ============================================================================
-- v_saldos_fundos_competencia — a NATUREZA passa a ser explicita
-- ============================================================================
-- Com a aplicacao reativada (ela e' um `fundo` de natureza
-- 'aplicacao_financeira'), o filtro `f.ativo` sozinho deixaria a aplicacao
-- entrar na soma dos fundos da administradora. Os 5 fundos do balancete sao os de
-- natureza 'principal' (a conta do condominio) e 'fundo' (os recursos).
create or replace view public.v_saldos_fundos_competencia
with (security_barrier = true) as
select
    s.condominio_id,
    s.ano,
    s.mes,
    c.id                                       as competencia_id,
    'fundo'::text                              as escopo,
    s.fundo_id,
    f.codigo                                   as fundo_codigo,
    f.nome                                     as fundo_nome,
    max(s.saldo_anterior)                      as saldo_anterior,
    sum(coalesce(s.creditos, 0))               as creditos,
    sum(coalesce(s.debitos, 0))                as debitos,
    max(s.saldo)                               as saldo_final
from public.serie_historica_resumo s
join public.fontes_importacao ff
  on ff.id = s.fonte_id
 and ff.fonte = 'balancete'
 and ff.status <> 'erro'
join public.competencias c
  on c.condominio_id = s.condominio_id
 and c.ano = s.ano
 and c.mes = s.mes
join public.fundos f
  on f.id = s.fundo_id
 and f.ativo
 and f.natureza in ('principal', 'fundo')
where s.bloco = 'conta'
  and s.fundo_id is not null
  and s.condominio_id in (select condominio_id from public.fn_condominios_do_usuario())
group by s.condominio_id, s.ano, s.mes, c.id, s.fundo_id, f.codigo, f.nome

union all

select
    s.condominio_id,
    s.ano,
    s.mes,
    c.id                                       as competencia_id,
    'total'::text                              as escopo,
    null::uuid                                 as fundo_id,
    'TOTAL'::text                              as fundo_codigo,
    'Saldo total'::text                        as fundo_nome,
    sum(coalesce(s.saldo_anterior, 0))         as saldo_anterior,
    sum(coalesce(s.creditos, 0))               as creditos,
    sum(coalesce(s.debitos, 0))                as debitos,
    sum(coalesce(s.saldo, 0))                  as saldo_final
from public.serie_historica_resumo s
join public.fontes_importacao ff
  on ff.id = s.fonte_id
 and ff.fonte = 'balancete'
 and ff.status <> 'erro'
join public.competencias c
  on c.condominio_id = s.condominio_id
 and c.ano = s.ano
 and c.mes = s.mes
join public.fundos f
  on f.id = s.fundo_id
 and f.ativo
 and f.natureza in ('principal', 'fundo')
where s.bloco = 'conta'
  and s.fundo_id is not null
  and s.condominio_id in (select condominio_id from public.fn_condominios_do_usuario())
group by s.condominio_id, s.ano, s.mes, c.id;

comment on view public.v_saldos_fundos_competencia is
    'Saldo por fundo e competencia (lado BALANCETE): saldo anterior, creditos, debitos e saldo final. Uma linha por fundo ATIVO de natureza ''principal''/''fundo'' (as contas da administradora) e uma linha de total (escopo=''total'') que e'' a SOMA dessas contas. A linha ''SALDO FINAL'' do balancete NAO e'' somada aqui. As aplicacoes financeiras NAO entram (natureza ''aplicacao_financeira''): tem view propria.';

grant create on schema public to app_owner;

alter view public.v_saldos_fundos_competencia owner to app_owner;

revoke create on schema public from app_owner;

-- A view foi recriada NESTA migration: o revoke explicito (triplo) e o grant
-- ficam aqui tambem (a auditoria estatica exige o revoke na propria migration
-- que recria o objeto).
revoke all on public.v_saldos_fundos_competencia from public, anon, authenticated;

grant select on public.v_saldos_fundos_competencia to authenticated;
