-- ============================================================================
-- TESTE 21 — ETAPA B: SALDO POR FUNDO, COMPOSICAO DO BALANCETE E CAIXA LOCAL
-- ============================================================================
-- O que este teste prova:
--
--   1. INVARIANTE DO SALDO TOTAL: a soma dos saldos finais dos fundos (os 6
--      exibidos e o oculto) e' igual ao "saldo total" da view, E igual a
--      linha 'SALDO FINAL' do RESUMO FINANCEIRO do balancete (a fixture
--      carrega esse total).
--   2. A LINHA 'SALDO FINAL' NUNCA e' somada junto com os fundos (se fosse,
--      o total seria o dobro).
--   3. O CAIXA LOCAL fica fora do saldo total.
--   4. A COMPOSICAO do balancete fecha com os saldos por fundo:
--        creditos da Conta Condominio   = total de receitas ordinarias
--        debitos da Conta Condominio    = total de despesas ordinarias
--        receitas extraordinarias      = creditos dos 4 fundos que nao sao a CC
--        despesas extras (extraordinarias) = debitos dos 4 fundos que nao sao a CC--        categoria 'CAIXA LOCAL'        = debitos do caixa local do mes
--   5. ISOLAMENTO: o leitor ve os totais (por fundo) mas NAO ve a composicao
--      por categoria; o auditor ve; o condominio alheio ve ZERO linhas.
--   6. GRANTS e RLS das tabelas e views novas.
--   7. Um teste MARCADO (pendente): a convencao de sinal do caixa local so
--      pode ser confirmada com o primeiro mes REAL que tenha adiantamento.
--
-- A FIXTURE (100% ficticia) e' carregada dentro da transacao do teste e
-- revertida no fim (rollback): nada sobra no banco.
-- ============================================================================

begin;
select extensions.plan(45);

-- A fixture ficticia (3 competencias: 2024-01, 2024-02, 2024-03).
\i supabase/fixtures/ambiente_teste.sql

-- A SESSAO simulada do auditor do condominio A: as views filtram por tenant a
-- partir do JWT da sessao (o `fn_condominios_do_usuario`), entao, sem sessao,
-- elas devolveriam ZERO linhas.
select public.test_set_usuario('auditor@condA.test');

-- ===========================================================================
-- 1. A VIEW DE SALDOS — estrutura
-- ===========================================================================
select extensions.is(
    (select count(*)::int from public.v_saldos_fundos_competencia
      where escopo = 'fundo'),
    18,
    'S1 a view traz 6 fundos em cada uma das 3 competencias (18 linhas)');

select extensions.is(
    (select count(*)::int from public.v_saldos_fundos_competencia
      where escopo = 'total'),
    3,
    'S2 a view traz uma linha de total por competencia (3 linhas)');

select extensions.is(
    (select count(*)::int from public.v_saldos_fundos_competencia
      where escopo = 'fundo' and fundo_codigo not in ('CC','BENF','FR','PINT','SAL','PA')),
    0,
    'S3 so os 6 fundos de negocio aparecem (nenhum fundo inativo)');

-- ===========================================================================
-- 2. INVARIANTE DO SALDO TOTAL
-- ===========================================================================
-- A soma das linhas de fundo tem de ser igual a linha de total.
select extensions.is(
    (select sum(saldo_final)::numeric from public.v_saldos_fundos_competencia
      where escopo = 'fundo' and ano = 2024 and mes = 1),
    (select saldo_final from public.v_saldos_fundos_competencia
      where escopo = 'total' and ano = 2024 and mes = 1),
    'S4 (2024-01) a soma dos saldos finais dos fundos = o saldo total da view');

-- A linha de total tem de ser igual ao 'SALDO FINAL' do balancete.
select extensions.is(
    (select saldo_final from public.v_saldos_fundos_competencia
      where escopo = 'total' and ano = 2024 and mes = 1),
    73750.00,
    'S5 (2024-01) o saldo total = a linha SALDO FINAL do resumo do balancete');

select extensions.is(
    (select saldo_final from public.v_saldos_fundos_competencia
      where escopo = 'total' and ano = 2024 and mes = 2),
    79200.00,
    'S6 (2024-02) o saldo total = a linha SALDO FINAL do resumo do balancete');

select extensions.is(
    (select saldo_final from public.v_saldos_fundos_competencia
      where escopo = 'total' and ano = 2024 and mes = 3),
    80300.00,
    'S7 (2024-03) o saldo total = a linha SALDO FINAL do resumo do balancete');

-- A INVARIANTE pedida: nos tres meses, a soma dos fundos (exibidos e
-- ocultos) bate com a linha 'SALDO FINAL' da fixture.
select extensions.is(
    (select count(*)::int
       from (select ano, mes, sum(saldo_final) as soma
               from public.v_saldos_fundos_competencia
              where escopo = 'fundo'
              group by ano, mes) s
       join (select ano, mes, saldo as saldo_final
               from public.serie_historica_resumo
              where rubrica_alias = 'SALDO FINAL') r
         on r.ano = s.ano and r.mes = s.mes
      where s.soma = r.saldo_final),
    3,
    'S8 nos 3 meses: soma dos fundos (exibidos e ocultos) = SALDO FINAL do resumo (a invariante)');

-- ===========================================================================
-- 2b. A PORTA AUTOMATICA (saldo negativo, regularizado e oculto)
-- ===========================================================================
-- A PA fica ATIVA: onde o documento traz a linha dela, ela entra no total.
select extensions.is(
    (select saldo_final from public.v_saldos_fundos_competencia
      where escopo = 'fundo' and fundo_codigo = 'PA'
        and ano = 2024 and mes = 1),
    -250.00,
    'P1 (2024-01) a Porta Automatica fica com SALDO NEGATIVO (alerta no painel)');

select extensions.is(
    (select saldo_final from public.v_saldos_fundos_competencia
      where escopo = 'fundo' and fundo_codigo = 'PA'
        and ano = 2024 and mes = 2),
    0.00,
    'P2 (2024-02) a Porta Automatica volta a zero (nota "regularizado no mes")');

select extensions.is(
    (select coalesce(creditos, 0) from public.v_saldos_fundos_competencia
      where escopo = 'fundo' and fundo_codigo = 'PA'
        and ano = 2024 and mes = 2),
    250.00,
    'P2b (2024-02) o credito de 250,00 e o que regulariza a Porta Automatica');

select extensions.is(
    (select count(*)::int from public.v_saldos_fundos_competencia
      where escopo = 'fundo' and fundo_codigo = 'PA'
        and ano = 2024 and mes = 3
        and coalesce(saldo_anterior, 0) = 0 and coalesce(creditos, 0) = 0
        and coalesce(debitos, 0) = 0 and coalesce(saldo_final, 0) = 0),
    1,
    'P3 (2024-03) a Porta Automatica existe no banco mas TODA ZERADA (card oculto no painel)');

-- ===========================================================================
-- 3. A LINHA 'SALDO FINAL' NAO E' SOMADA COM OS FUNDOS
-- ===========================================================================
-- Se a view somasse a linha 'SALDO FINAL' junto dos fundos, o total de
-- 2024-01 seria 147.500 (73.750 + 73.750). Tem de ser 73.750.
select extensions.is(
    (select saldo_final from public.v_saldos_fundos_competencia
      where escopo = 'total' and ano = 2024 and mes = 1),
    73750.00,
    'S9 a linha SALDO FINAL do resumo NAO entra na soma do saldo total');

select extensions.is(
    (select count(*)::int from public.v_saldos_fundos_competencia
      where escopo = 'fundo' and ano = 2024 and mes = 1)
    + (select count(*)::int from public.v_saldos_fundos_competencia
         where escopo = 'total' and ano = 2024 and mes = 1),
    7,
    'S10 a view tem exatamente 7 linhas por competencia (6 fundos + 1 total)');

-- ===========================================================================
-- 4. O CAIXA LOCAL FICA FORA DO SALDO TOTAL
-- ===========================================================================
select extensions.is(
    (select count(*)::int from public.v_saldos_fundos_competencia
      where ano = 2024 and mes = 1
        and saldo_final = (select cc.saldo_final
                             from public.caixa_local_competencia cc
                             join public.competencias c on c.id = cc.competencia_id
                            where c.ano = 2024 and c.mes = 1)),
    0,
    'S11 o saldo do caixa local nao aparece na view de saldos');

select extensions.is(
    (select saldo_final from public.v_saldos_fundos_competencia
      where escopo = 'total' and ano = 2024 and mes = 1),
    (select sum(saldo_final)::numeric from public.v_saldos_fundos_competencia
      where escopo = 'fundo' and ano = 2024 and mes = 1),
    'S12 o saldo total nao soma o caixa local (500,00)');

-- ===========================================================================
-- 5. COERENCIA DA FIXTURE (a base dos testes de cima)
-- ===========================================================================
-- Em cada linha do resumo: saldo anterior + creditos - debitos = saldo.
select extensions.is(
    (select count(*)::int from public.serie_historica_resumo
      where condominio_id = '11111111-1111-1111-1111-111111111111'
        and coalesce(saldo, 0) <> coalesce(saldo_anterior, 0)
                              + coalesce(creditos, 0) - coalesce(debitos, 0)),
    0,
    'S13 a fixture fecha em todas as linhas do resumo (anterior + creditos - debitos = saldo)');

-- A cadeia de saldos atravessa as competencias (o saldo final de um mes e' o
-- saldo anterior do seguinte), por fundo.
select extensions.is(
    (select count(*)::int
       from public.serie_historica_resumo a
       join public.serie_historica_resumo b
         on b.fundo_id = a.fundo_id and b.ano = a.ano and b.mes = a.mes + 1
      where a.condominio_id = '11111111-1111-1111-1111-111111111111'
        and a.rubrica_alias <> 'SALDO FINAL'
        and coalesce(a.saldo, 0) <> coalesce(b.saldo_anterior, 0)),
    0,
    'S14 a cadeia de saldos atravessa as competencias (saldo final = saldo anterior seguinte)');

-- ===========================================================================
-- 6. COMPOSICAO DO BALANCETE (o auditor le; ver o gate na secao de acesso)
-- ===========================================================================
-- Creditos da Conta Condominio = total de receitas ordinarias.
select extensions.is(
    (select count(*)::int
       from (select ano, mes,
                    (select coalesce(sum(v.creditos), 0)
                       from public.v_saldos_fundos_competencia v
                      where v.escopo = 'fundo' and v.fundo_codigo = 'CC'
                        and v.ano = c.ano and v.mes = c.mes) as creditos_cc,
                    (select coalesce(sum(valor), 0)
                       from public.balancete_composicao b
                      where b.secao = 'receitas_ordinarias'
                        and b.ano = c.ano and b.mes = c.mes) as receitas_ord
                  from public.competencias c
                 where c.condominio_id = '11111111-1111-1111-1111-111111111111'
                   and c.mes in (8, 9, 10)) x
      where creditos_cc <> receitas_ord),
    0,
    'C1 creditos da Conta Condominio = total de receitas ordinarias (nos 3 meses)');

-- Debitos da Conta Condominio = total de despesas ordinarias.
select extensions.is(
    (select count(*)::int
       from (select ano, mes,
                    (select coalesce(sum(v.debitos), 0)
                       from public.v_saldos_fundos_competencia v
                      where v.escopo = 'fundo' and v.fundo_codigo = 'CC'
                        and v.ano = c.ano and v.mes = c.mes) as debitos_cc,
                    (select coalesce(sum(valor), 0)
                       from public.balancete_composicao b
                      where b.secao = 'despesas_ordinarias'
                        and b.ano = c.ano and b.mes = c.mes) as despesas_ord
                  from public.competencias c
                 where c.condominio_id = '11111111-1111-1111-1111-111111111111'
                   and c.mes in (8, 9, 10)) x
      where debitos_cc <> despesas_ord),
    0,
    'C2 debitos da Conta Condominio = total de despesas ordinarias (nos 3 meses)');

-- Total de receitas extraordinarias = soma dos creditos dos fundos que nao
-- sao a Conta Condominio (inclui a Porta Automatica), MENOS os resgates da
-- aplicacao (o dinheiro que VOLTA da conta de investimento e' mudanca de
-- lugar, nao e' receita).
select extensions.is(
    (select count(*)::int
       from (select ano, mes,
                    (select coalesce(sum(v.creditos), 0)
                       from public.v_saldos_fundos_competencia v
                      where v.escopo = 'fundo' and v.fundo_codigo <> 'CC'
                        and v.ano = c.ano and v.mes = c.mes) as creditos_4,
                    (select coalesce(sum(valor), 0)
                       from public.balancete_composicao b
                      where b.secao = 'receitas_extraordinarias'
                        and b.ano = c.ano and b.mes = c.mes) as receitas_extra,
                    (select coalesce(sum(a.resgates), 0)
                       from public.aplicacao_financeira_competencia a
                       join public.competencias c2 on c2.id = a.competencia_id
                      where c2.ano = c.ano and c2.mes = c.mes) as resgates
                  from public.competencias c
                 where c.condominio_id = '11111111-1111-1111-1111-111111111111'
                   and c.mes in (8, 9, 10)) x
      where creditos_4 - resgates <> receitas_extra),
    0,
    'C3 receitas extraordinarias = creditos dos 4 fundos MENOS os resgates da aplicacao');

-- Total de despesas extraordinarias = soma dos debitos dos fundos que nao
-- sao a Conta Condominio (inclui a Porta Automatica), MENOS os aportes para
-- a aplicacao (o dinheiro que SAI para a conta de investimento e' mudanca
-- de lugar, nao e' despesa).
select extensions.is(
    (select count(*)::int
       from (select ano, mes,
                    (select coalesce(sum(v.debitos), 0)
                       from public.v_saldos_fundos_competencia v
                      where v.escopo = 'fundo' and v.fundo_codigo <> 'CC'
                        and v.ano = c.ano and v.mes = c.mes) as debitos_4,
                    (select coalesce(sum(valor), 0)
                       from public.balancete_composicao b
                      where b.secao = 'despesas_extraordinarias'
                        and b.ano = c.ano and b.mes = c.mes) as despesas_extra,
                    (select coalesce(sum(a.aportes), 0)
                       from public.aplicacao_financeira_competencia a
                       join public.competencias c2 on c2.id = a.competencia_id
                      where c2.ano = c.ano and c2.mes = c.mes) as aportes
                  from public.competencias c
                 where c.condominio_id = '11111111-1111-1111-1111-111111111111'
                   and c.mes in (8, 9, 10)) x
      where debitos_4 - aportes <> despesas_extra),
    0,
    'C4 despesas extraordinarias = debitos dos 4 fundos MENOS os aportes da aplicacao');

-- A categoria 'CAIXA LOCAL' das despesas ordinarias = os debitos do caixa
-- local do mes (as despesas locais SAO PARTE das despesas do mes).
select extensions.is(
    (select count(*)::int
       from (select ano, mes,
                    (select coalesce(sum(valor), 0)
                       from public.balancete_composicao b
                      where b.secao = 'despesas_ordinarias'
                        and b.categoria = 'CAIXA LOCAL'
                        and b.ano = c.ano and b.mes = c.mes) as categoria_caixa,
                    (select coalesce(sum(cc.debitos_despesas), 0)
                       from public.caixa_local_competencia cc
                       join public.competencias c2
                         on c2.id = cc.competencia_id
                      where c2.ano = c.ano and c2.mes = c.mes) as caixa_debitos
                  from public.competencias c
                 where c.condominio_id = '11111111-1111-1111-1111-111111111111'
                   and c.mes in (8, 9, 10)) x
      where categoria_caixa <> caixa_debitos),
    0,
    'C5 a categoria CAIXA LOCAL das despesas ordinarias = os debitos do caixa local');

-- ===========================================================================
-- 7. CAIXA LOCAL (a comprovar e a idade do adiantamento)
-- ===========================================================================
select extensions.is(
    (select count(*)::int from public.v_caixa_local where a_comprovar > 0),
    2,
    'X1 ha dois meses com adiantamento em aberto (a comprovar > 0)');

select extensions.is(
    (select a_comprovar from public.v_caixa_local where ano = 2024 and mes = 1),
    500.00,
    'X2 (2024-01) a comprovar = 500,00');

select extensions.is(
    (select a_comprovar from public.v_caixa_local where ano = 2024 and mes = 3),
    0.00,
    'X3 (2024-03) a comprovar = 0 (tudo comprovado)');

select extensions.is(
    (select data_adiantamento_aberto_mais_antigo from public.v_caixa_local
      where ano = 2024 and mes = 2),
    date '2024-01-05',
    'X4 (2024-02) o adiantamento em aberto mais antigo e a remessa de 05/08/2024');

select extensions.is(
    (select idade_adiantamento_meses from public.v_caixa_local
      where ano = 2024 and mes = 2),
    1,
    'X5 (2024-02) a idade do adiantamento mais antigo = 1 mes');

select extensions.is(
    (select idade_adiantamento_dias from public.v_caixa_local
      where ano = 2024 and mes = 1),
    26,
    'X6 (2024-01) a idade do adiantamento mais antigo = 26 dias');

-- A equacao do PDF e' garantida por CHECK: uma linha que nao fecha e'
-- recusada pelo banco.
-- Uma competencia nova (nao esta na fixture) para o INSERT que vai falhar:
-- se fosse uma competencia ja usada, o UNIQUE estouraria antes do CHECK.
insert into public.competencias (condominio_id, ano, mes, data_inicio, data_fim)
values ('11111111-1111-1111-1111-111111111111', 2024, 5,
        date '2024-05-01', date '2024-05-31')
on conflict (condominio_id, ano, mes) do nothing;

select extensions.throws_ok(
    $sql$insert into public.caixa_local_competencia (
            condominio_id, competencia_id, saldo_anterior, creditos_remessas,
            debitos_despesas, saldo_final)
        select '11111111-1111-1111-1111-111111111111', c.id, 0.00, 100.00, 50.00, 999.00
          from public.competencias c
         where c.condominio_id = '11111111-1111-1111-1111-111111111111'
           and c.ano = 2024 and c.mes = 5$sql$,
    '23514', null,
    'X7 o banco recusa uma linha de caixa local que nao fecha (CHECK da equacao)');

-- ===========================================================================
-- 8. ISOLAMENTO E ACESSO
-- ===========================================================================
reset role;

-- O LEITOR: ve os totais por fundo e o caixa local, mas NAO ve a composicao.
set local role authenticated;
select public.test_set_usuario('leitor@condA.test');

select extensions.is(
    (select count(*)::int from public.v_saldos_fundos_competencia),
    21,
    'A1 o leitor ve a view de saldos (21 linhas: 18 fundos + 3 totais)');

select extensions.is(
    (select count(*)::int from public.v_caixa_local),
    3,
    'A2 o leitor ve a view do caixa local (3 competencias)');

select extensions.is(
    (select count(*)::int from public.v_balancete_composicao),
    0,
    'A3 o leitor NAO ve a composicao por categoria (gate de granularidade)');

select extensions.throws_ok(
    'select count(*) from public.caixa_local_competencia',
    '42501', null,
    'A4 o leitor nao faz SELECT na tabela de caixa local (so pela view)');

select extensions.throws_ok(
    'select count(*) from public.balancete_composicao',
    '42501', null,
    'A5 o leitor nao faz SELECT na tabela de composicao (so pela view)');

reset role;

-- O AUDITOR: ve a composicao.
set local role authenticated;
select public.test_set_usuario('auditor@condA.test');

select extensions.is(
    (select count(*)::int from public.v_balancete_composicao),
    49,
    'A6 o auditor ve a composicao por categoria (49 linhas: 17 + 17 + 15)');

select extensions.is(
    (select count(*)::int from public.v_saldos_fundos_competencia),
    21,
    'A7 o auditor ve a view de saldos');

reset role;

-- O CONDOMINIO ALHEIO ve ZERO linhas.
set local role authenticated;
select public.test_set_usuario('leitor@condB.test');

select extensions.is(
    (select count(*)::int from public.v_saldos_fundos_competencia),
    0,
    'A8 o leitor de outro condominio ve 0 linhas na view de saldos');

select extensions.is(
    (select count(*)::int from public.v_caixa_local),
    0,
    'A9 o leitor de outro condominio ve 0 linhas no caixa local');

select extensions.is(
    (select count(*)::int from public.v_balancete_composicao),
    0,
    'A10 o leitor de outro condominio ve 0 linhas na composicao');

reset role;

-- ===========================================================================
-- 9. GRANTS E RLS (das tabelas e views novas)
-- ===========================================================================
select extensions.is(
    (select count(*)::int
       from information_schema.role_table_grants
      where grantee = 'authenticated'
        and table_name in ('v_saldos_fundos_competencia', 'v_caixa_local', 'v_balancete_composicao')
        and privilege_type = 'SELECT'),
    3,
    'G1 as 3 views novas tem SELECT para o autenticado');

select extensions.is(
    (select count(*)::int
       from information_schema.role_table_grants
      where grantee in ('public', 'anon', 'authenticated')
        and table_name in ('caixa_local_competencia', 'balancete_composicao')),
    0,
    'G2 as 2 tabelas novas nao tem nenhum privilegio para public/anon/authenticated');

select extensions.is(
    (select count(*)::int
       from pg_class c
      where c.relname in ('caixa_local_competencia', 'balancete_composicao')
        and c.relrowsecurity and c.relforcerowsecurity),
    2,
    'G3 as 2 tabelas novas tem RLS ligada E forcada');

select extensions.is(
    (select count(*)::int
       from public.config_grants_permitidos
      where objeto_nome in ('v_saldos_fundos_competencia', 'v_caixa_local', 'v_balancete_composicao')
        and papel = 'authenticated' and privilegios = 'SELECT'),
    3,
    'G4 as 3 views novas estao na lista de grants permitidos (fonte do drift)');

-- ===========================================================================
-- 10. TESTE MARCADO (PENDENTE) — a convencao de sinal do caixa local
-- ===========================================================================
-- O sinal do saldo do caixa local (positivo = dinheiro em maos do sindico,
-- aguardando NF) so pode ser CONFIRMADO com um mes REAL que tenha
-- adiantamento. Ate la, este teste fica MARCADO (nao falha: e' um "skip"
-- do pgTAP), e a convencao esta documentada na migration 03200.
select extensions.skip(
    'T-PENDENTE-01: validar a convencao de sinal do caixa local com o primeiro mes real que tenha adiantamento',
    1);

rollback;
