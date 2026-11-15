-- ============================================================================
-- MIGRATION 20261115003100 — ETAPA B: SALDO POR FUNDO E COMPETENCIA
-- ============================================================================
-- FINALIDADE (uma migration, uma finalidade):
--   dar ao painel a superficie de leitura do SALDO POR FUNDO E POR COMPETENCIA
--   (saldo anterior, creditos, debitos e saldo final), tirado do BALANCETE.
--
-- POR QUE UMA VIEW NOVA (o que ja existia NAO atendia)
-- ---------------------------------------------------
-- A avaliacao das superficies existentes (Fase 1.4, achado da Etapa B):
--
--   • `v_conciliacao` — tem creditos/debitos/diferencas, mas NAO expoe o
--     SALDO ANTERIOR nem o SALDO FINAL. Nao serve.
--   • `v_conciliacao_historico` — expoe os saldos, mas e' o HISTORICO
--     APPEND-ONLY (uma linha por EXECUCAO da conciliacao): sao varias linhas
--     por (competencia, fundo) e nao existe "o saldo atual". Nao serve.
--   • `v_serie_historica` — expoe os saldos, mas tem GATE DE GRANULARIDADE
--     'rubrica': o LEITOR (granularidade 'fundo') recebe ZERO linhas. Para o
--     painel do leitor, nao serve.
--
-- ONDE O BALANCETE VIVE
-- ----------------------
-- O RESUMO FINANCEIRO do balancete (pagina 3: DESCRICAO | SALDO ANT. |
-- CREDITOS | DEBITOS | SALDO FINAL, uma linha por fundo) ja e' gravado em
-- `serie_historica_resumo` (ano, mes, bloco, rubrica_alias, fundo_id,
-- saldo_anterior, creditos, debitos, saldo), ligado a `fontes_importacao`
-- pela coluna `fonte_id` — e e' de la que a RPC `fn_reconciliar_competencia`
-- le o lado BALANCETE. Esta view le a MESMA fonte (nada de dado novo).
--
-- A REGRA QUE PROTEGE O SALDO TOTAL (decisao do usuario, 15/11/2026)
-- --------------------------------------------------------------------
-- A linha 'SALDO FINAL' do RESUMO FINANCEIRO e' o TOTAL DO BALANCETE. Ela
-- NUNCA pode ser somada junto com as linhas dos fundos: o saldo total do
-- painel e' a SOMA DOS 5 FUNDOS, e o 'SALDO FINAL' serve para COMPARACAO
-- (a conferencia). Por isso esta view:
--   • so le linhas COM `fundo_id` (a linha 'SALDO FINAL' do resumo, a linha
--     'SALDO CAIXA LOCAL' e a linha 'SALDO EM CONTAS BANCARIAS' do balancete
--     nao tem fundo);
--   • nunca soma a linha 'SALDO FINAL' junto dos fundos;
--   • o "saldo total" e' uma LINHA propria (`escopo = 'total'`), calculada
--     como a soma das linhas `escopo = 'fundo'`.
--
-- ⚠️ ACHADO (risco real, ver relatorio da Etapa B): a view existente
-- `v_serie_historica` expoe TODAS as linhas de `serie_historica_resumo` —
-- incluindo a linha 'SALDO FINAL'. O front (antes desta etapa) somava
-- `saldo` de todas as linhas do ultimo mes (`saldoAcumulado` em
-- `front/src/lib/painel.js`), o que contaria o total DUAS vezes. Com a
-- fixture da Etapa B esse bug sairia do sono. A correcao do front e' da
-- Etapa C (o indicador passa a ler esta view).
--
-- CAIXA LOCAL
-- -----------
-- O caixa local NAO entra no saldo total: ele nao e' uma conta, e' o
-- rastreio do adiantamento/reembolso do sindico (rubrica CAIXA_LOCAL, conta
-- 1723, dentro da Conta Condominio). Ele tem tabela e view proprias
-- (migration 03200) e aparece no painel apenas no cartao "A comprovar".
--
-- ACESSO
-- ------
-- • `security_barrier = true` + filtro de TENANT explicito DENTRO da view
--   (o RLS do dono nao se aplica a view);
-- • owner `app_owner` (BYPASSRLS) — padrao D5;
-- • revoke triplo (public, anon, authenticated) + grant de SELECT ao
--   `authenticated` + entrada na lista de grants permitidos (fonte unica do
--   drift T42);
-- • O LEITOR pode ler: a granularidade da view e' FUNDO (a mais grossa que
--   existe), nao ha coluna de unidade e nao ha celula pequena (o limiar de
--   agregacao protege agregado por UNIDADE — nao se aplica aqui).
--
-- Idempotencia: `create or replace view` + revoke/grant + `on conflict do
-- nothing` na lista de grants. A view pode ser reaplicada sem mudar nada.
-- ============================================================================

-- ============================================================================
-- v_saldos_fundos_competencia
-- ============================================================================
-- Uma linha por fundo ativo (os 5 fundos de negocio) e uma linha de total
-- (`escopo = 'total'`) por competencia.
--
-- As colunas vem do lado BALANCETE do RESUMO FINANCEIRO:
--   saldo_anterior <- sh.saldo_anterior
--   creditos       <- sh.creditos
--   debitos        <- sh.debitos
--   saldo_final    <- sh.saldo
--
-- `f.ativo` limita aos fundos de negocio (Porta Automatica e Aplicacao
-- Financeira ficam inativos e NAO entram no saldo total).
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
where s.bloco = 'conta'
  -- a linha 'SALDO FINAL' do resumo (e as linhas de saldo do caixa local e
  -- das contas bancarias) nao tem fundo: nunca entra na conta.
  and s.fundo_id is not null
  and s.condominio_id in (select condominio_id from public.fn_condominios_do_usuario())
group by s.condominio_id, s.ano, s.mes, c.id, s.fundo_id, f.codigo, f.nome

union all

-- A LINHA DO TOTAL: soma das linhas de fundo (NUNCA inclui a linha
-- 'SALDO FINAL' do balancete — essa e' a comparacao, nao a soma).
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
where s.bloco = 'conta'
  and s.fundo_id is not null
  and s.condominio_id in (select condominio_id from public.fn_condominios_do_usuario())
group by s.condominio_id, s.ano, s.mes, c.id;

comment on view public.v_saldos_fundos_competencia is
    'Saldo por fundo e competencia (lado BALANCETE): saldo anterior, creditos, debitos e saldo final. Uma linha por fundo ativo (escopo=''fundo'') e uma linha de total (escopo=''total'') que e'' a SOMA dos fundos. A linha ''SALDO FINAL'' do balancete NAO e'' somada aqui — ela serve de comparacao. O caixa local nao entra (tem view propria).';

-- O padrao D5: a view e' do `app_owner` (BYPASSRLS), que e' quem consegue
-- ler `serie_historica_resumo` (RLS forcada) atravessando o filtro de tenant
-- que a view faz por conta propria.
-- O padrao D5+N9: o app_owner precisa de CREATE no schema para poder
-- RECEBER a propriedade (o bootstrap local ja tirou o CREATE do
-- postgres). A concessao e' temporaria e revogada na mesma transacao.
grant create on schema public to app_owner;

alter view public.v_saldos_fundos_competencia owner to app_owner;

revoke create on schema public from app_owner;

revoke all on public.v_saldos_fundos_competencia from public, anon, authenticated;

grant select on public.v_saldos_fundos_competencia to authenticated;

-- A lista permitida (fonte unica do drift T42) acompanha o grant novo.
insert into public.config_grants_permitidos (
    schema_nome, objeto_nome, papel, privilegios, justificativa
)
values ('public', 'v_saldos_fundos_competencia', 'authenticated', 'SELECT',
        'Saldo por fundo e competencia (balancete) e o total dos fundos, para o painel.')
on conflict (schema_nome, objeto_nome, papel, privilegios) do nothing;
