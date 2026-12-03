-- ============================================================================
-- TESTE 22 — ETAPA C: APLICAÇÕES FINANCEIRAS E COBERTURA DOS DOCUMENTOS
-- ============================================================================
-- O que este teste prova:
--
--   1. A APLICACAO (a conta de investimento administrada pelo sindico) NAO
--      entra no saldo dos fundos da administradora — ela e' dinheiro de um recurso
--      guardado fora da administradora.
--   2. A aplicacao tem FUNDO DE ORIGEM (o Fundo de Reserva).
--   3. A posicao por competencia espelha o extrato (e o banco recusa a linha
--      que nao fecha).
--   4. A competencia SEM extrato mostra a ULTIMA POSICAO conhecida, com a
--      competencia dela e quantos meses estao em atraso — e NUNCA entra no
--      saldo do mes como se fosse dele.
--   5. A aplicacao que NUNCA recebeu extrato tem posicao DESCONHECIDA (nunca
--      zero).
--   6. A TRANSFERENCIA entre contas (o aporte para a aplicacao e o resgate
--      que volta) NAO entra em receita nem em despesa.
--   7. A COBERTURA: o checklist tem 4 documentos por competencia; o que nao
--      chegou aparece como "nao recebido" (nunca um status inventado); a
--      falta do extrato da aplicacao e' pendencia de auditoria.
--   8. ISOLAMENTO: o leitor ve os totais mas so o STATUS dos documentos; o
--      condomio alheio ve ZERO linhas.
--   9. GRANTS e RLS das tabelas e views novas.
--
-- A FIXTURE (100% ficticia) e' carregada dentro da transacao do teste e
-- revertida no fim (rollback): nada sobra no banco.
-- ============================================================================

begin;
select extensions.plan(35);

-- A fixture ficticia (4 competencias: 2024-01 a 2024-04).
\i supabase/fixtures/ambiente_teste.sql

-- A SESSAO simulada do auditor do condominio A (as views filtram por tenant
-- a partir do JWT da sessao).
select public.test_set_usuario('auditor@condA.test');

-- ===========================================================================
-- 1. A APLICACAO NAO ENTRA NO SALDO DOS FUNDOS DA ADMINISTRADORA
-- ===========================================================================
select extensions.is(
    (select count(*)::int from public.v_saldos_fundos_competencia
      where escopo = 'fundo' and ano = 2024 and mes = 3),
    6,
    'P1 a view de saldos traz so os fundos da administradora (6: os 5 de negocio + a Porta Automatica; a aplicacao nao entra)');

select extensions.is(
    (select count(*)::int from public.v_saldos_fundos_competencia
      where escopo = 'total' and ano = 2024 and mes = 3
        and saldo_final = 80300.00),
    1,
    'P2 o saldo total eh a soma dos fundos (80.300,00 em 2024-03)');

select extensions.is(
    (select count(*)::int from public.v_saldos_fundos_competencia
      where escopo = 'fundo' and fundo_codigo = 'APL'),
    0,
    'P3 nenhuma linha da aplicacao aparece na view de saldos');

-- ===========================================================================
-- 2. A APLICACAO TEM FUNDO DE ORIGEM
-- ===========================================================================
select extensions.is(
    (select count(*)::int from public.fundos f
      join public.fundos o on o.id = f.fundo_origem_id
     where f.codigo = 'APL' and o.codigo = 'FR' and f.natureza = 'aplicacao_financeira'),
    1,
    'P4 a aplicacao APL tem como fundo de origem o Fundo de Reserva');

select extensions.is(
    (select count(*)::int from public.fundos f
     where f.natureza = 'aplicacao_financeira'
       and f.fundo_origem_id is not null
       and f.fundo_origem_id = f.id),
    0,
    'P5 nenhuma aplicacao eh o proprio fundo de origem');

-- ===========================================================================
-- 3. A POSICAO POR COMPETENCIA
-- ===========================================================================
select extensions.is(
    (select saldo_atual from public.v_saldos_aplicacoes
      where ano = 2024 and mes = 1 and aplicacao_codigo = 'APL'),
    205.00,
    'P6 (2024-01) a posicao da aplicacao = 205,00 (0 + 250 - 45 de tarifas)');

select extensions.is(
    (select saldo_atual from public.v_saldos_aplicacoes
      where ano = 2024 and mes = 3 and aplicacao_codigo = 'APL'),
    4255.00,
    'P7 (2024-03) a posicao da aplicacao = 4.255,00 (205 + 5.000 + 310 - 1.200 - 60)');

-- O banco recusa a linha que nao fecha (CHECK da equacao).
select extensions.throws_ok(
    $sql$insert into public.aplicacao_financeira_competencia (
            condominio_id, competencia_id, aplicacao_id,
            saldo_anterior, aportes, rendimentos, resgates, impostos_tarifas, saldo_final)
        select '11111111-1111-1111-1111-111111111111', c.id,
               (select id from public.fundos where codigo = 'APL'),
               0.00, 100.00, 0.00, 0.00, 0.00, 999.00
          from public.competencias c
         where c.condominio_id = '11111111-1111-1111-1111-111111111111'
           and c.ano = 2024 and c.mes = 4$sql$,
    '23514', null,
    'P8 o banco recusa uma posicao de aplicacao que nao fecha (CHECK da equacao)');

-- ===========================================================================
-- 4. COMPETENCIA SEM EXTRATO: ULTIMA POSICAO + ALERTA
-- ===========================================================================
select extensions.is(
    (select saldo_atual from public.v_saldos_aplicacoes
      where ano = 2024 and mes = 2 and aplicacao_codigo = 'APL'),
    null::numeric,
    'P9 (2024-02, sem extrato) o saldo do mes eh desconhecido (nunca zero)');

select extensions.is(
    (select saldo_ultima_posicao from public.v_saldos_aplicacoes
      where ano = 2024 and mes = 2 and aplicacao_codigo = 'APL'),
    205.00,
    'P10 (2024-02) a ultima posicao conhecida eh a de janeiro (205,00)');

select extensions.is(
    (select competencia_posicao_mes::int from public.v_saldos_aplicacoes
      where ano = 2024 and mes = 2 and aplicacao_codigo = 'APL'),
    1,
    'P11 (2024-02) a view informa de que mes eh a posicao (janeiro)');

select extensions.is(
    (select desatualizada from public.v_saldos_aplicacoes
      where ano = 2024 and mes = 2 and aplicacao_codigo = 'APL'),
    true,
    'P12 (2024-02) a posicao esta DESATUALIZADA (nao eh do mes)');

select extensions.is(
    (select meses_atraso from public.v_saldos_aplicacoes
      where ano = 2024 and mes = 2 and aplicacao_codigo = 'APL'),
    1,
    'P13 (2024-02) a view informa quantos meses estao em atraso (1)');

-- A aplicacao que NUNCA recebeu extrato: posicao desconhecida.
select extensions.is(
    (select count(*)::int from public.v_saldos_aplicacoes
      where aplicacao_codigo = 'APL2' and saldo_ultima_posicao is not null),
    0,
    'P14 a aplicacao que nunca recebeu extrato tem posicao DESCONHECIDA (nunca zero)');

-- A posicao desatualizada NAO entra no saldo do mes.
select extensions.is(
    (select count(*)::int from public.v_saldos_aplicacoes
      where aplicacao_codigo = 'APL' and ano = 2024 and mes = 2
        and saldo_atual is not null),
    0,
    'P15 a posicao desatualizada nao entra como saldo do mes');

-- ===========================================================================
-- 5. A TRANSFERENCIA ENTRE CONTAS NAO E' RECEITA NEM DESPESA
-- ===========================================================================
-- Em 2024-03 o Fundo de Reserva teve 6.400,00 de debitos, dos quais
-- 5.000,00 sao a transferencia para a conta de investimento (nao e' despesa):
-- a composicao do balancete so tem 1.400,00 de despesas extraordinarias do
-- fundo.
select extensions.is(
    (select debitos from public.v_saldos_fundos_competencia
      where escopo = 'fundo' and ano = 2024 and mes = 3 and fundo_codigo = 'FR'),
    6400.00,
    'P16 (2024-03) o debito do Fundo de Reserva (6.400,00) inclui a transferencia');

select extensions.is(
    (select coalesce(sum(valor), 0) from public.balancete_composicao b
      join public.fundos f on f.id = b.fundo_id
     where b.secao = 'despesas_extraordinarias'
       and b.ano = 2024 and b.mes = 3 and f.codigo = 'FR'),
    1400.00,
    'P17 a transferencia para a aplicacao NAO entra nas despesas extraordinarias (1.400,00)');

select extensions.is(
    (select coalesce(sum(valor), 0) from public.balancete_composicao b
      join public.fundos f on f.id = b.fundo_id
     where b.secao = 'receitas_extraordinarias'
       and b.ano = 2024 and mes = 3 and f.codigo = 'PINT'),
    0.00,
    'P18 a entrada que veio da aplicacao NAO entra nas receitas extraordinarias (0,00)');

-- ===========================================================================
-- 6. A COBERTURA DOS DOCUMENTOS
-- ===========================================================================
select extensions.is(
    (select count(*)::int from public.v_documentos_competencia
      where ano = 2024 and mes = 3),
    4,
    'D1 o checklist tem 4 documentos por competencia');

select extensions.is(
    (select status from public.v_documentos_competencia
      where ano = 2024 and mes = 3 and tipo_documento = 'balancete'),
    'recebido',
    'D2 (2024-03) o balancete foi recebido');

select extensions.is(
    (select status from public.v_documentos_competencia
      where ano = 2024 and mes = 3 and tipo_documento = 'extrato'),
    'recebido_nao_importado',
    'D3 (2024-03) o extrato chegou mas ainda nao foi importado');

select extensions.is(
    (select status from public.v_documentos_competencia
      where ano = 2024 and mes = 4 and tipo_documento = 'balancete'),
    'nao_recebido',
    'D4 (2024-04) o balancete que nao chegou aparece como NAO RECEBIDO (nenhum status inventado)');

select extensions.is(
    (select status from public.v_documentos_competencia
      where ano = 2024 and mes = 2 and tipo_documento = 'extrato_aplicacao'),
    'nao_recebido',
    'D5 (2024-02) o extrato da conta de investimento nao chegou');

select extensions.is(
    (select count(*)::int from public.v_documentos_competencia
      where tipo_documento = 'extrato_aplicacao' and pendencia_auditor
        and ano = 2024),
    4,
    'D6 a falta do extrato da conta de investimento eh pendencia de auditoria');

-- ===========================================================================
-- 6b. ETAPA 36: O HISTORICO DA PLANILHA E A REGRA DO SALDO REPETIDO
-- ===========================================================================
-- A carga historica do BTG (a planilha do app antigo) grava as posicoes com
-- `origem = 'planilha_historica'` e a DATA do dado; quando o mes NAO tem
-- extrato, o consolidador grava a linha `origem = 'repetido'` (o saldo da
-- ultima competencia real) — e a view IGNORA a repeticao: ela e' computada
-- POR ELA, nunca contada como dado real.

-- O rendimento NEGATIVO (a perda real do fundo, ex.: -422,49 em 04/2025)
-- passa no CHECK — a equacao fecha na forma "sem movimento".
select extensions.lives_ok(
    $sql$insert into public.aplicacao_financeira_competencia (
            condominio_id, competencia_id, aplicacao_id,
            saldo_anterior, aportes, resgates, rendimentos, impostos_tarifas,
            saldo_final, origem, data_ultima_atualizacao)
        select '11111111-1111-1111-1111-111111111111', c.id,
               (select id from public.fundos where codigo = 'APL'),
               205.00, null, null, -100.00, 0,
               105.00, 'planilha_historica', c.data_fim
          from public.competencias c
         where c.condominio_id = '11111111-1111-1111-1111-111111111111'
           and c.ano = 2024 and c.mes = 2$sql$,
    'R1 o rendimento negativo (a perda do fundo) e aceito');

-- A posicao do historico entra como saldo do mes (a view expoe a origem e
-- a data do dado que gerou a posicao).
select extensions.is(
    (select saldo_atual from public.v_saldos_aplicacoes
      where ano = 2024 and mes = 2 and aplicacao_codigo = 'APL'),
    105.00,
    'R2 a posicao do historico e o saldo do mes');

select extensions.is(
    (select posicao_origem from public.v_saldos_aplicacoes
      where ano = 2024 and mes = 2 and aplicacao_codigo = 'APL'),
    'planilha_historica',
    'R3 a view expoe a ORIGEM da posicao');

select extensions.is(
    (select data_ultima_atualizacao from public.v_saldos_aplicacoes
      where ano = 2024 and mes = 2 and aplicacao_codigo = 'APL'),
    '2024-02-29'::date,
    'R4 a view expoe a DATA DA ULTIMA ATUALIZACAO (o ultimo dia do mes)');

-- O movimento SEM composicao: a equacao fecha na forma da movimentacao
-- liquida (aportes/resgates NULL — nunca zero inventado).
select extensions.lives_ok(
    $sql$insert into public.aplicacao_financeira_competencia (
            condominio_id, competencia_id, aplicacao_id,
            saldo_anterior, aportes, resgates, movimentacao_liquida,
            rendimentos, impostos_tarifas, saldo_final, origem)
        select '11111111-1111-1111-1111-111111111111', c.id,
               (select id from public.fundos where codigo = 'APL2'),
               0.00, null, null, -100.00, 10.00, 0,
               -90.00, 'planilha_historica'
          from public.competencias c
         where c.condominio_id = '11111111-1111-1111-1111-111111111111'
           and c.ano = 2024 and c.mes = 2$sql$,
    'R5 a equacao fecha com a MOVIMENTACAO LIQUIDA (a composicao desconhecida)');

select extensions.is(
    (select movimentacao_liquida from public.v_saldos_aplicacoes
      where ano = 2024 and mes = 2 and aplicacao_codigo = 'APL2'),
    -100.00,
    'R6 a view expoe a movimentacao liquida');

-- A linha 'repetido' E GRAVADA (o consolidador mensal) mas a view IGNORA:
-- ela nunca vira saldo do mes, nem ultima posicao, nem origem.
select extensions.lives_ok(
    $sql$insert into public.aplicacao_financeira_competencia (
            condominio_id, competencia_id, aplicacao_id,
            saldo_anterior, saldo_final, origem, data_ultima_atualizacao)
        select '11111111-1111-1111-1111-111111111111', c.id,
               (select id from public.fundos where codigo = 'APL'),
               4255.00, 4255.00, 'repetido', (select data_fim from public.competencias
                                              where condominio_id = '11111111-1111-1111-1111-111111111111'
                                                and ano = 2024 and mes = 3)
          from public.competencias c
         where c.condominio_id = '11111111-1111-1111-1111-111111111111'
           and c.ano = 2024 and c.mes = 4$sql$,
    'R7 a linha repetida e gravada (a regra a partir de 2026-11)');

select extensions.is(
    (select saldo_atual from public.v_saldos_aplicacoes
      where ano = 2024 and mes = 4 and aplicacao_codigo = 'APL'),
    null::numeric,
    'R8 a repeticao NUNCA vira saldo do mes (a view ignora a linha repetida)');

select extensions.is(
    (select saldo_ultima_posicao from public.v_saldos_aplicacoes
      where ano = 2024 and mes = 4 and aplicacao_codigo = 'APL'),
    4255.00,
    'R9 a ultima posicao conhecida continua a do extrato (marco)');

select extensions.is(
    (select competencia_posicao_mes::int from public.v_saldos_aplicacoes
      where ano = 2024 and mes = 4 and aplicacao_codigo = 'APL'),
    3,
    'R10 a competencia da posicao continua a do extrato (a repeticao nao conta)');

select extensions.is(
    (select posicao_origem from public.v_saldos_aplicacoes
      where ano = 2024 and mes = 4 and aplicacao_codigo = 'APL'),
    'extrato',
    'R11 a origem da posicao continua a do extrato (nunca "repetido")');

select extensions.is(
    (select desatualizada from public.v_saldos_aplicacoes
      where ano = 2024 and mes = 4 and aplicacao_codigo = 'APL'),
    true,
    'R12 sem dado real do mes, a posicao continua DESATUALIZADA');

-- A equacao recusa a linha repetida que declara movimento (a linha
-- repetida NAO declara movimento nenhum: se declara, esta errada).
select extensions.throws_ok(
    $sql$insert into public.aplicacao_financeira_competencia (
            condominio_id, competencia_id, aplicacao_id,
            saldo_anterior, aportes, resgates, rendimentos, impostos_tarifas,
            movimentacao_liquida, saldo_final, origem)
        select '11111111-1111-1111-1111-111111111111', c.id,
               (select id from public.fundos where codigo = 'APL2'),
               0.00, null, null, 50.00, 0,
               null, 4305.00, 'repetido'
          from public.competencias c
         where c.condominio_id = '11111111-1111-1111-1111-111111111111'
           and c.ano = 2024 and c.mes = 1$sql$,
    '23514', null,
    'R13 a linha repetida com movimento nao fecha a equacao da forma repetida');

reset role;

-- ===========================================================================
-- 7. ISOLAMENTO E ACESSO
-- ===========================================================================
reset role;

set local role authenticated;
select public.test_set_usuario('leitor@condA.test');

select extensions.is(
    (select count(*)::int from public.v_saldos_aplicacoes where ano = 2024),
    8,
    'A1 o leitor ve a view das aplicacoes (4 competencias x 2 aplicacoes)');

select extensions.is(
    (select count(*)::int from public.v_documentos_competencia where ano = 2024),
    16,
    'A2 o leitor ve o checklist de documentos (4 competencias x 4 documentos)');

-- O leitor ve SO O STATUS: a data de recebimento e a origem ficam no papel nominal.
select extensions.is(
    (select count(*)::int from public.v_documentos_competencia
      where data_recebimento is not null),
    0,
    'A3 o leitor ve so o status (a data de recebimento fica no papel nominal)');

select extensions.throws_ok(
    'select count(*) from public.aplicacao_financeira_competencia',
    '42501', null,
    'A4 o leitor nao faz SELECT na tabela de aplicacoes (so pela view)');

select extensions.throws_ok(
    'select count(*) from public.config_documentos_esperados',
    '42501', null,
    'A5 o leitor nao faz SELECT no catalogo de documentos (so pela view)');

reset role;

-- O condominio alheio ve ZERO linhas.
set local role authenticated;
select public.test_set_usuario('leitor@condB.test');

select extensions.is(
    (select count(*)::int from public.v_saldos_aplicacoes where ano = 2024),
    0,
    'A6 o leitor de outro condominio ve 0 linhas nas aplicacoes');

select extensions.is(
    (select count(*)::int from public.v_documentos_competencia where ano = 2024),
    0,
    'A7 o leitor de outro condominio ve 0 linhas na cobertura');

reset role;

-- ===========================================================================
-- 8. GRANTS E RLS
-- ===========================================================================
select extensions.is(
    (select count(*)::int
       from information_schema.role_table_grants
      where grantee = 'authenticated'
        and table_name in ('v_saldos_aplicacoes', 'v_documentos_competencia')
        and privilege_type = 'SELECT'),
    2,
    'G1 as 2 views novas tem SELECT para o autenticado');

select extensions.is(
    (select count(*)::int
       from information_schema.role_table_grants
      where grantee in ('public', 'anon', 'authenticated')
        and table_name in ('aplicacao_financeira_competencia', 'config_documentos_esperados')),
    0,
    'G2 as 2 tabelas novas nao tem nenhum privilegio para public/anon/authenticated');

select extensions.is(
    (select count(*)::int
       from pg_class c
      where c.relname in ('aplicacao_financeira_competencia', 'config_documentos_esperados')
        and c.relrowsecurity and c.relforcerowsecurity),
    2,
    'G3 as 2 tabelas novas tem RLS ligada E forcada');

select extensions.is(
    (select count(*)::int
       from public.config_grants_permitidos
      where objeto_nome in ('v_saldos_aplicacoes', 'v_documentos_competencia')
        and papel = 'authenticated' and privilegios = 'SELECT'),
    2,
    'G4 as 2 views novas estao na lista de grants permitidos (fonte do drift)');

rollback;
