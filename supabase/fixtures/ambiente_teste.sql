-- ============================================================================
-- FIXTURE — AMBIENTE DE TESTE DO "RESIDENCIAL QUINTA DA NIAGARA" (ETAPA C)
-- ============================================================================
-- ⚠️ NAO É UMA MIGRATION. Fica em `supabase/fixtures/`, e' carregada a
--    mao (ou dentro de uma transacao de teste) e NAO entra no `db push`.
--
-- TUDO AQUI E' FICTICIO: valores, nomes de categoria e numeros de linha nao
-- vem de nenhum documento real. Nenhum e-mail, CPF, CNPJ ou nome de pessoa.
--
-- O QUE A FIXTURE MONTA
-- ---------------------
-- 4 competencias (2024-01, 2024-02, 2024-03 e 2024-04) com:
--   • as 5 linhas de fundo do RESUMO FINANCEIRO do balancete + a linha
--     'SALDO FINAL' (o TOTAL do balancete, que serve de COMPARACAO e nunca e'
--     somado junto dos fundos) — nos 3 meses que tem balancete;
--   • a COMPOSICAO do balancete (receitas/despesas ordinarias e
--     extraordinarias, por categoria);
--   • a CONTA DE DESPESAS LOCAIS (caixa local), com um mes em que ha
--     adiantamento em aberto ("a comprovar" > 0);
--   • a APLICACAO FINANCEIRA (a conta de investimento administrada pelo
--     sindico): posicao por competencia, com a transferencia do Fundo de
--     Reserva para a aplicacao e uma entrada que volta da aplicacao;
--   • as FONTES (os documentos que chegaram e os que nao chegaram);
--   • o status de cada competencia por fonte.
--
-- COERENCIA (os numeros fecham entre si — e' o que a bateria verifica):
--   • saldo anterior + creditos - debitos = saldo final, em cada fundo;
--   • a cadeia de saldos atravessa as competencias (o saldo final de um mes e'
--     o saldo anterior do seguinte);
--   • a soma de todos os fundos (a CC, os 4 de negocio e a Porta
--     Automatica, exibidos ou ocultos) = a linha 'SALDO FINAL' do balancete;
--   • creditos da Conta Condominio = total de receitas ordinarias;
--   • debitos da Conta Condominio = total de despesas ordinarias;
--   • total de receitas extraordinarias = soma dos creditos dos 4 fundos que
--     nao sao a Conta Condominio, MENOS os resgates da aplicacao (a entrada
--     que volta da aplicacao NAO e' receita: e' mudanca de lugar);
--   • total de despesas extraordinarias = soma dos debitos dos 4 fundos que
--     nao sao a Conta Condominio, MENOS os aportes para a aplicacao (a
--     saida para a aplicacao NAO e' despesa: e' mudanca de lugar);
--   • a categoria 'CAIXA LOCAL' das despesas ordinarias = os debitos do
--     caixa local do mes (as despesas locais SAO PARTE das despesas do mes);
--   • na aplicacao: saldo anterior + aportes + rendimentos - resgates
--     - impostos/tarifas = saldo final.
--
-- OS DOCUMENTOS (o checklist de cobertura)
-- -----------------------------------------
--   competencia   extrato   balancete   despesas locais   extrato da aplicacao
--   2024-01      recebido  recebido    recebido          recebido
--   2024-02      recebido  recebido    recebido          (nao recebido)
--   2024-03      recebido  recebido    recebido          recebido
--   2024-04      recebido  (nao)       recebido          (nao recebido)
--
-- A SEGUNDA APLICACAO (do Fundo de Pintura) NUNCA recebeu extrato: a
-- posicao dela e' DESCONHECIDA (nunca zero).
--
-- IDEMPOTENCIA: ids fixos nas linhas proprias + `on conflict do nothing` —
-- pode ser carregada varias vezes sem duplicar nada.
--
-- Como carregar:
--   psql -U postgres -d postgres -v ON_ERROR_STOP=1 -f fixtures/ambiente_teste.sql
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 0. COMPETENCIAS
-- ----------------------------------------------------------------------------
insert into public.competencias (condominio_id, ano, mes, data_inicio, data_fim)
values
    ('11111111-1111-1111-1111-111111111111', 2024, 1, date '2024-01-01', date '2024-01-31'),
    ('11111111-1111-1111-1111-111111111111', 2024, 2, date '2024-02-01', date '2024-02-29'),
    ('11111111-1111-1111-1111-111111111111', 2024, 3, date '2024-03-01', date '2024-03-31'),
    ('11111111-1111-1111-1111-111111111111', 2024, 4, date '2024-04-01', date '2024-04-30')
on conflict (condominio_id, ano, mes) do update
    set data_inicio = excluded.data_inicio,
        data_fim    = excluded.data_fim;

-- ----------------------------------------------------------------------------
-- 1. CATALOGO DE DOCUMENTOS ESPERADOS
-- ----------------------------------------------------------------------------
-- O catalogo e' CONFIGURACAO do condominio (o bootstrap tambem o cria).
insert into public.config_documentos_esperados (
    condominio_id, tipo, nome, fonte, layouts_aceitos, ordem, pendencia_auditor
)
values
    ('11111111-1111-1111-1111-111111111111', 'extrato',           'Extrato da conta corrente',       'extrato',     array['extrato_v1','extrato_v2','extrato_v3','extrato_xlsx_v1'], 10, false),
    ('11111111-1111-1111-1111-111111111111', 'balancete',         'Balancete mensal',                'balancete',   array['balancete_v1'],                                   20, false),
    ('11111111-1111-1111-1111-111111111111', 'despesas_locais',   'Conta de despesas locais',        'caixa_local', array['caixa_local_v1'],                                 30, false),
    ('11111111-1111-1111-1111-111111111111', 'extrato_aplicacao', 'Extrato da conta de investimento', 'extrato',     array['extrato_aplicacao_v1'],                             40, true)
on conflict (condominio_id, tipo) do update
    set nome             = excluded.nome,
        fonte            = excluded.fonte,
        layouts_aceitos   = excluded.layouts_aceitos,
        ordem             = excluded.ordem,
        pendencia_auditor = excluded.pendencia_auditor,
        ativo             = true;

-- ----------------------------------------------------------------------------
-- 2. A SEGUNDA APLICACAO (do Fundo de Pintura) — nunca recebeu extrato
-- ----------------------------------------------------------------------------
insert into public.fundos (id, condominio_id, codigo, nome, natureza, prefixo_conta, ativo, fundo_origem_id)
select '21111111-1111-1111-1111-111111111108',
       '11111111-1111-1111-1111-111111111111',
       'APL2',
       'Aplicação Reserva de Pintura',
       'aplicacao_financeira',
       null,
       true,
       (select id from public.fundos
         where condominio_id = '11111111-1111-1111-1111-111111111111' and codigo = 'PINT')
on conflict do nothing;

-- ----------------------------------------------------------------------------
-- 3. FONTES (os documentos que chegaram — e os que nao chegaram)
-- ----------------------------------------------------------------------------
insert into public.fontes_importacao (
    id, condominio_id, fonte, nome_arquivo, caminho_relativo, hash_sha256,
    tamanho_bytes, layout, competencia_id, status
)
select v.id::uuid,
       '11111111-1111-1111-1111-111111111111'::uuid,
       v.fonte::public.fonte_contabil,
       v.nome_arquivo,
       v.caminho_relativo,
       v.hash_sha256,
       v.tamanho_bytes,
       v.layout,
       (select c.id from public.competencias c
         where c.condominio_id = '11111111-1111-1111-1111-111111111111'
           and c.ano = v.ano and c.mes = v.mes),
       v.status::public.status_fonte_arquivo
  from (values
    -- balancetes (recebidos e importados)
    ('22222222-3333-4444-8555-000000000001', 2024, 1, 'balancete',   'balancete_2024-01.pdf',         'ficticio/balancete_2024-01.pdf',         'b1c7a8d2e3f400000000000000000000000000000000000000000000000000001', 21000,   'balancete_v1',         'importado'),
    ('22222222-3333-4444-8555-000000000002', 2024, 2, 'balancete',   'balancete_2024-02.pdf',         'ficticio/balancete_2024-02.pdf',         'b1c7a8d2e3f400000000000000000000000000000000000000000000000002', 21000,   'balancete_v1',         'importado'),
    ('22222222-3333-4444-8555-000000000003', 2024, 3, 'balancete',   'balancete_2024-03.pdf',         'ficticio/balancete_2024-03.pdf',         'b1c7a8d2e3f400000000000000000000000000000000000000000000000003', 21000,   'balancete_v1',         'importado'),
    -- contas de despesas locais
    ('22222222-3333-4444-8555-000000000011', 2024, 1, 'caixa_local', 'despesas_locais_2024-01.pdf',  'ficticio/despesas_locais_2024-01.pdf',  'a2d8b9c3e4f500000000000000000000000000000000000000000000000000011', 3400000, 'caixa_local_v1',       'importado'),
    ('22222222-3333-4444-8555-000000000012', 2024, 2, 'caixa_local', 'despesas_locais_2024-02.pdf',  'ficticio/despesas_locais_2024-02.pdf',  'a2d8b9c3e4f500000000000000000000000000000000000000000000000012', 3400000, 'caixa_local_v1',       'importado'),
    ('22222222-3333-4444-8555-000000000013', 2024, 3, 'caixa_local', 'despesas_locais_2024-03.pdf',  'ficticio/despesas_locais_2024-03.pdf',  'a2d8b9c3e4f500000000000000000000000000000000000000000000000013', 3400000, 'caixa_local_v1',       'importado'),
    ('22222222-3333-4444-8555-000000000014', 2024, 4, 'caixa_local', 'despesas_locais_2024-04.pdf',  'ficticio/despesas_locais_2024-04.pdf',  'a2d8b9c3e4f500000000000000000000000000000000000000000000000014', 3400000, 'caixa_local_v1',       'detectado'),
    -- extratos da conta corrente (recebidos, ainda nao importados: a Etapa B
    -- traz so o lado balancete, sem lancamentos de extrato)
    ('22222222-3333-4444-8555-000000000021', 2024, 1, 'extrato',    'extrato_2024-01.xls',          'ficticio/extrato_2024-01.xls',          'c3d9e0b4f5a600000000000000000000000000000000000000000000000000000021', 75000,  'extrato_v1',           'detectado'),
    ('22222222-3333-4444-8555-000000000022', 2024, 2, 'extrato',    'extrato_2024-02.xls',          'ficticio/extrato_2024-02.xls',          'c3d9e0b4f5a600000000000000000000000000000000000000000000000000022', 75000,  'extrato_v1',           'detectado'),
    ('22222222-3333-4444-8555-000000000023', 2024, 3, 'extrato',    'extrato_2024-03.xls',          'ficticio/extrato_2024-03.xls',          'c3d9e0b4f5a600000000000000000000000000000000000000000000000023', 75000,  'extrato_v1',           'detectado'),
    ('22222222-3333-4444-8555-000000000024', 2024, 4, 'extrato',    'extrato_2024-04.xls',          'ficticio/extrato_2024-04.xls',          'c3d9e0b4f5a600000000000000000000000000000000000000000000000024', 75000,  'extrato_v1',           'detectado'),
    -- extratos da conta de investimento (administrada pelo sindico):
    -- chegaram em 08 e 10; em 09 e 11 NAO chegaram
    ('22222222-3333-4444-8555-000000000031', 2024, 1, 'extrato',    'extrato_aplicacao_2024-01.pdf', 'ficticio/extrato_aplicacao_2024-01.pdf', 'd4e0f1c5a6b700000000000000000000000000000000000000000000000000000031', 42000,  'extrato_aplicacao_v1', 'importado'),
    ('22222222-3333-4444-8555-000000000033', 2024, 3, 'extrato',    'extrato_aplicacao_2024-03.pdf', 'ficticio/extrato_aplicacao_2024-03.pdf', 'd4e0f1c5a6b700000000000000000000000000000000000000000000000000000033', 42000,  'extrato_aplicacao_v1', 'importado')
  ) as v(id, ano, mes, fonte, nome_arquivo, caminho_relativo, hash_sha256, tamanho_bytes, layout, status)
on conflict do nothing;

-- ----------------------------------------------------------------------------
-- 4. STATUS DE COMPETENCIA POR FONTE
-- ----------------------------------------------------------------------------
-- O EXTRATO fica 'sem_fonte' de proposito: o arquivo CHEGOU (esta em
-- `fontes_importacao` com status 'detectado'), mas ainda nao foi importado —
-- a Etapa B traz so o lado balancete (nao ha lancamentos de extrato).
insert into public.status_competencia (id, competencia_id, fonte, status)
select v.id::uuid,
       (select c.id from public.competencias c
         where c.condominio_id = '11111111-1111-1111-1111-111111111111'
           and c.ano = v.ano and c.mes = v.mes),
       v.fonte::public.fonte_contabil,
       v.status::public.status_fonte
  from (values
    ('33333333-4444-4555-8666-000000000001', 2024, 1, 'extrato',     'sem_fonte'),
    ('33333333-4444-4555-8666-000000000002', 2024, 1, 'balancete',   'importado'),
    ('33333333-4444-4555-8666-000000000003', 2024, 1, 'caixa_local', 'importado'),
    ('33333333-4444-4555-8666-000000000004', 2024, 2, 'extrato',     'sem_fonte'),
    ('33333333-4444-4555-8666-000000000005', 2024, 2, 'balancete',   'importado'),
    ('33333333-4444-4555-8666-000000000006', 2024, 2, 'caixa_local', 'importado'),
    ('33333333-4444-4555-8666-000000000007', 2024, 3, 'extrato',     'sem_fonte'),
    ('33333333-4444-4555-8666-000000000008', 2024, 3, 'balancete',   'importado'),
    ('33333333-4444-4555-8666-000000000009', 2024, 3, 'caixa_local', 'importado'),
    ('33333333-4444-4555-8666-000000000010', 2024, 4, 'extrato',     'sem_fonte'),
    ('33333333-4444-4555-8666-000000000011', 2024, 4, 'balancete',   'sem_fonte'),
    ('33333333-4444-4555-8666-000000000012', 2024, 4, 'caixa_local', 'sem_fonte')
  ) as v(id, ano, mes, fonte, status)
on conflict do nothing;

-- ----------------------------------------------------------------------------
-- 5. RESUMO FINANCEIRO DO BALANCETE (5 fundos + Porta Automatica + 'SALDO FINAL')
-- ----------------------------------------------------------------------------
-- A linha 'SALDO FINAL' e' o TOTAL do balancete. A view de saldos NUNCA a
-- soma com os fundos: ela serve de COMPARACAO.
--
-- Em 2024-03 o Fundo de Reserva teve um DEBITO de R$ 5.000,00 que NAO e'
-- despesa: e' a "TRANSFERENCIA PARA CONTA INVESTIMENTO" (o dinheiro do fundo
-- que foi para a aplicacao). O balancete ve a saida da conta da administradora; a
-- aplicacao ve o aporte. Do ponto de vista do CONDOMINIO, o patrimonio nao
-- mudou — e' mudanca de lugar do mesmo dinheiro.
insert into public.serie_historica_resumo (
    id, condominio_id, ano, mes, bloco, rubrica_alias, rubrica_id, fundo_id,
    saldo_anterior, creditos, debitos, saldo, fonte_id, linha_origem
)
select v.id::uuid,
       '11111111-1111-1111-1111-111111111111'::uuid,
       v.ano,
       v.mes,
       'conta'::text,
       v.alias,
       (select r.id from public.rubricas r
         where r.condominio_id = '11111111-1111-1111-1111-111111111111'
           and r.codigo = v.rubrica),
       (select f.id from public.fundos f
         where f.condominio_id = '11111111-1111-1111-1111-111111111111'
           and f.codigo = v.fundo),
       v.saldo_anterior,
       v.creditos,
       v.debitos,
       v.saldo,
       (select fi.id from public.fontes_importacao fi where fi.id = v.fonte),
       v.linha
  from (values
    -- ============================ 2024-01 =============================
    -- CC:   45.000 + 18.500 - 12.300 = 51.200
    ('44444444-5555-4666-8777-000000000001', 2024, 1, 'CONTA CONDOMINIO',      'COTA_CONDOMINIAL', 'CC',   45000.00, 18500.00, 12300.00, 51200.00, '22222222-3333-4444-8555-000000000001'::uuid, 10),
    ('44444444-5555-4666-8777-000000000002', 2024, 1, 'CONTA BENFEITORIAS',    'BENFEITORIAS',     'BENF',  3000.00,  1200.00,   800.00,  3400.00, '22222222-3333-4444-8555-000000000001'::uuid, 11),
    ('44444444-5555-4666-8777-000000000003', 2024, 1, 'FUNDO DE RESERVA',      'FUNDO_RESERVA',    'FR',   12000.00,  2500.00,  1000.00, 13500.00, '22222222-3333-4444-8555-000000000001'::uuid, 12),
    ('44444444-5555-4666-8777-000000000004', 2024, 1, 'MANUTENCAO DE PINTURA', 'MANUT_PINTURA',    'PINT',  5000.00,     0.00,  1500.00,  3500.00, '22222222-3333-4444-8555-000000000001'::uuid, 13),
    ('44444444-5555-4666-8777-000000000005', 2024, 1, 'SALAO DE FESTAS',       'SALAO_FESTAS',     'SAL',   2000.00,   600.00,   200.00,  2400.00, '22222222-3333-4444-8555-000000000001'::uuid, 14),
    -- PORTA AUTOMATICA: o debito de 250 e' a saida que o balancete mostra, e
    -- o fundo fica com SALDO NEGATIVO (achado de auditoria; causa a
    -- verificar no extrato).
    ('44444444-5555-4666-8777-000000000007', 2024, 1, 'PORTA AUTOMATICA',      NULL,               'PA',      0.00,     0.00,   250.00,  -250.00, '22222222-3333-4444-8555-000000000001'::uuid, 16),
    -- SALDO FINAL do balancete: 67.000 + 22.800 - 16.050 = 73.750
    -- (15.800 de despesas dos 5 fundos + 250 da Porta Automatica)
    ('44444444-5555-4666-8777-000000000006', 2024, 1, 'SALDO FINAL',          NULL,               NULL,  67000.00, 22800.00, 16050.00, 73750.00, '22222222-3333-4444-8555-000000000001'::uuid, 15),
    -- ============================ 2024-02 =============================
    -- CC:   51.200 + 17.900 - 13.100 = 56.000
    ('44444444-5555-4666-8777-000000000011', 2024, 2, 'CONTA CONDOMINIO',      'COTA_CONDOMINIAL', 'CC',   51200.00, 17900.00, 13100.00, 56000.00, '22222222-3333-4444-8555-000000000002'::uuid, 10),
    ('44444444-5555-4666-8777-000000000012', 2024, 2, 'CONTA BENFEITORIAS',    'BENFEITORIAS',     'BENF',  3400.00,   900.00,  1100.00,  3200.00, '22222222-3333-4444-8555-000000000002'::uuid, 11),
    ('44444444-5555-4666-8777-000000000013', 2024, 2, 'FUNDO DE RESERVA',      'FUNDO_RESERVA',    'FR',   13500.00,  2400.00,  1200.00, 14700.00, '22222222-3333-4444-8555-000000000002'::uuid, 12),
    ('44444444-5555-4666-8777-000000000014', 2024, 2, 'MANUTENCAO DE PINTURA', 'MANUT_PINTURA',    'PINT',  3500.00,     0.00,   900.00,  2600.00, '22222222-3333-4444-8555-000000000002'::uuid, 13),
    ('44444444-5555-4666-8777-000000000015', 2024, 2, 'SALAO DE FESTAS',       'SALAO_FESTAS',     'SAL',   2400.00,   450.00,   150.00,  2700.00, '22222222-3333-4444-8555-000000000002'::uuid, 14),
    -- PORTA AUTOMATICA: volta a zerar (o credito de 250 regulariza o saldo
    -- negativo do mes anterior) — o card deve mostrar a nota "regularizado
    -- no mes".
    ('44444444-5555-4666-8777-000000000017', 2024, 2, 'PORTA AUTOMATICA',      NULL,               'PA',   -250.00,   250.00,     0.00,     0.00, '22222222-3333-4444-8555-000000000002'::uuid, 16),
    -- SALDO FINAL: 73.750 + 21.900 - 16.450 = 79.200
    -- (73.750 de anterior inclui a PA negativa; 21.900 inclui o credito de 250)
    ('44444444-5555-4666-8777-000000000016', 2024, 2, 'SALDO FINAL',          NULL,               NULL,  73750.00, 21900.00, 16450.00, 79200.00, '22222222-3333-4444-8555-000000000002'::uuid, 15),
    -- ============================ 2024-03 =============================
    -- CC:   56.000 + 19.200 - 12.900 = 62.300
    ('44444444-5555-4666-8777-000000000021', 2024, 3, 'CONTA CONDOMINIO',      'COTA_CONDOMINIAL', 'CC',   56000.00, 19200.00, 12900.00, 62300.00, '22222222-3333-4444-8555-000000000003'::uuid, 10),
    ('44444444-5555-4666-8777-000000000022', 2024, 3, 'CONTA BENFEITORIAS',    'BENFEITORIAS',     'BENF',  3200.00,  1500.00,   700.00,  4000.00, '22222222-3333-4444-8555-000000000003'::uuid, 11),
    -- FR:  14.700 + 0 - 6.400 = 8.300   (1.400 de despesas + 5.000 de
    --     TRANSFERENCIA PARA A CONTA DE INVESTIMENTO: nao e' despesa)
    ('44444444-5555-4666-8777-000000000023', 2024, 3, 'FUNDO DE RESERVA',      'FUNDO_RESERVA',    'FR',   14700.00,     0.00,  6400.00,  8300.00, '22222222-3333-4444-8555-000000000003'::uuid, 12),
    -- PINT: 2.600 + 1.200 - 1.200 = 2.600  (o credito de 1.200 e' a entrada
    --     que VEIO DA CONTA DE INVESTIMENTO: o balancete a trata como
    --     outras receitas, mas nao e' receita do condominio)
    ('44444444-5555-4666-8777-000000000024', 2024, 3, 'MANUTENCAO DE PINTURA', 'MANUT_PINTURA',    'PINT',  2600.00,  1200.00,  1200.00,  2600.00, '22222222-3333-4444-8555-000000000003'::uuid, 13),
    ('44444444-5555-4666-8777-000000000025', 2024, 3, 'SALAO DE FESTAS',       'SALAO_FESTAS',     'SAL',   2700.00,   700.00,   300.00,  3100.00, '22222222-3333-4444-8555-000000000003'::uuid, 14),
    -- PORTA AUTOMATICA: o documento traz a linha, mas TODA ZERADA — o fundo
    -- aparece no banco, mas o card fica OCULTO (nenhum campo diferente de zero).
    ('44444444-5555-4666-8777-000000000027', 2024, 3, 'PORTA AUTOMATICA',      NULL,               'PA',      0.00,     0.00,     0.00,     0.00, '22222222-3333-4444-8555-000000000003'::uuid, 16),
    -- SALDO FINAL: 79.200 + 22.600 - 21.500 = 80.300
    ('44444444-5555-4666-8777-000000000026', 2024, 3, 'SALDO FINAL',          NULL,               NULL,  79200.00, 22600.00, 21500.00, 80300.00, '22222222-3333-4444-8555-000000000003'::uuid, 15)
  ) as v(id, ano, mes, alias, rubrica, fundo, saldo_anterior, creditos, debitos, saldo, fonte, linha)
on conflict do nothing;

-- ----------------------------------------------------------------------------
-- 6. COMPOSICAO DO BALANCETE (paginas 1 e 2)
-- ----------------------------------------------------------------------------
-- RECEITAS ORDINARIAS  = creditos da Conta Condominio
-- DESPESAS  ORDINARIAS  = debitos da Conta Condominio (inclui CAIXA LOCAL)
-- RECEITAS EXTRAORDINARIAS = creditos dos fundos que nao sao a CC (inclui a
--                             Porta Automatica), MENOS os resgates da
--                             aplicacao (a entrada que volta da aplicacao
--                             nao e' receita)
-- DESPESAS EXTRAORDINARIAS = debitos dos fundos que nao sao a CC (inclui a
--                             Porta Automatica), MENOS os aportes para a aplicacao (a saida para a
--                             aplicacao nao e' despesa)
insert into public.balancete_composicao (
    id, condominio_id, competencia_id, ano, mes, secao, categoria, rubrica_id,
    natureza, valor, fundo_id, fonte_id, linha_origem
)
select v.id::uuid,
       '11111111-1111-1111-1111-111111111111'::uuid,
       (select c.id from public.competencias c
         where c.condominio_id = '11111111-1111-1111-1111-111111111111'
           and c.ano = v.ano and c.mes = v.mes),
       v.ano,
       v.mes,
       v.secao,
       v.categoria,
       (select r.id from public.rubricas r
         where r.condominio_id = '11111111-1111-1111-1111-111111111111'
           and r.codigo = v.rubrica),
       v.natureza::public.tipo_movimento,
       v.valor,
       (select f.id from public.fundos f
         where f.condominio_id = '11111111-1111-1111-1111-111111111111'
           and f.codigo = v.fundo),
       (select fi.id from public.fontes_importacao fi where fi.id = v.fonte),
       v.linha
  from (values
    -- ============================ 2024-01 =============================
    -- receitas ordinarias: 15.000 + 1.800 + 700 + 1.000 = 18.500
    ('55555555-6666-4777-8888-000000000001', 2024, 1, 'receitas_ordinarias',     'COTAS CONDOMINIAIS',          'COTA_CONDOMINIAL',   'credito', 15000.00, 'CC',   '22222222-3333-4444-8555-000000000001'::uuid, 5),
    ('55555555-6666-4777-8888-000000000002', 2024, 1, 'receitas_ordinarias',     'CONSUMO DE AGUA',             'AGUA',               'credito',  1800.00, 'CC',   '22222222-3333-4444-8555-000000000001'::uuid, 6),
    ('55555555-6666-4777-8888-000000000003', 2024, 1, 'receitas_ordinarias',     'CONSUMO DE GAS',              'GAS',                'credito',   700.00, 'CC',   '22222222-3333-4444-8555-000000000001'::uuid, 7),
    ('55555555-6666-4777-8888-000000000004', 2024, 1, 'receitas_ordinarias',     'TAXA DE ADMINISTRACAO',       'TAXA_ADMINISTRACAO', 'credito',  1000.00, 'CC',   '22222222-3333-4444-8555-000000000001'::uuid, 8),
    -- despesas ordinarias: 6.000 + 1.800 + 2.100 + 900 + 1.500 = 12.300
    ('55555555-6666-4777-8888-000000000005', 2024, 1, 'despesas_ordinarias',     'DESPESAS COM PESSOAL',        'DESPESA_PESSOAL',    'debito',  6000.00, 'CC',   '22222222-3333-4444-8555-000000000001'::uuid, 20),
    ('55555555-6666-4777-8888-000000000006', 2024, 1, 'despesas_ordinarias',     'ENCARGOS SOCIAIS',            'DESPESA_PESSOAL',    'debito',  1800.00, 'CC',   '22222222-3333-4444-8555-000000000001'::uuid, 21),
    ('55555555-6666-4777-8888-000000000007', 2024, 1, 'despesas_ordinarias',     'CONCESSAO DE SERVICOS',       'CONCESSAO_SERVICOS', 'debito',  2100.00, 'CC',   '22222222-3333-4444-8555-000000000001'::uuid, 22),
    ('55555555-6666-4777-8888-000000000008', 2024, 1, 'despesas_ordinarias',     'DIVERSOS',                    'DIVERSOS',           'debito',   900.00, 'CC',   '22222222-3333-4444-8555-000000000001'::uuid, 23),
    ('55555555-6666-4777-8888-000000000009', 2024, 1, 'despesas_ordinarias',     'CAIXA LOCAL',                 'CAIXA_LOCAL',        'debito',  1500.00, 'CC',   '22222222-3333-4444-8555-000000000001'::uuid, 24),
    -- receitas extraordinarias: 1.200 + 2.500 + 600 = 4.300
    ('55555555-6666-4777-8888-000000000010', 2024, 1, 'receitas_extraordinarias', 'COTAS DE BENFEITORIAS',       'BENFEITORIAS',       'credito',  1200.00, 'BENF', '22222222-3333-4444-8555-000000000001'::uuid, 35),
    ('55555555-6666-4777-8888-000000000011', 2024, 1, 'receitas_extraordinarias', 'COTAS DO FUNDO DE RESERVA',   'FUNDO_RESERVA',      'credito',  2500.00, 'FR',   '22222222-3333-4444-8555-000000000001'::uuid, 36),
    ('55555555-6666-4777-8888-000000000012', 2024, 1, 'receitas_extraordinarias', 'COTAS DO SALAO DE FESTAS',    'SALAO_FESTAS',       'credito',   600.00, 'SAL',  '22222222-3333-4444-8555-000000000001'::uuid, 37),
    -- despesas extraordinarias: 1.500 + 800 + 1.000 + 200 + 250 (PA) = 3.750
    ('55555555-6666-4777-8888-000000000013', 2024, 1, 'despesas_extraordinarias', 'MANUTENCAO DE PINTURA',       'MANUT_PINTURA',      'debito',  1500.00, 'PINT', '22222222-3333-4444-8555-000000000001'::uuid, 40),
    ('55555555-6666-4777-8888-000000000014', 2024, 1, 'despesas_extraordinarias', 'MATERIAIS P/CONSERV. E MANUT.','CONCESSAO_SERVICOS', 'debito',   800.00, 'BENF', '22222222-3333-4444-8555-000000000001'::uuid, 41),
    ('55555555-6666-4777-8888-000000000015', 2024, 1, 'despesas_extraordinarias', 'RESERVA PARA OBRAS',          'DIVERSOS',           'debito',  1000.00, 'FR',   '22222222-3333-4444-8555-000000000001'::uuid, 42),
    ('55555555-6666-4777-8888-000000000016', 2024, 1, 'despesas_extraordinarias', 'SERVICOS DO SALAO DE FESTAS', 'DIVERSOS',           'debito',   200.00, 'SAL',  '22222222-3333-4444-8555-000000000001'::uuid, 43),
    ('55555555-6666-4777-8888-000000000017', 2024, 1, 'despesas_extraordinarias', 'PORTA AUTOMATICA',            'DIVERSOS',           'debito',   250.00, 'PA',   '22222222-3333-4444-8555-000000000001'::uuid, 44),
    -- ============================ 2024-02 =============================
    -- receitas ordinarias: 14.500 + 1.750 + 750 + 900 = 17.900
    ('55555555-6666-4777-8888-000000000021', 2024, 2, 'receitas_ordinarias',     'COTAS CONDOMINIAIS',          'COTA_CONDOMINIAL',   'credito', 14500.00, 'CC',   '22222222-3333-4444-8555-000000000002'::uuid, 5),
    ('55555555-6666-4777-8888-000000000022', 2024, 2, 'receitas_ordinarias',     'CONSUMO DE AGUA',             'AGUA',               'credito',  1750.00, 'CC',   '22222222-3333-4444-8555-000000000002'::uuid, 6),
    ('55555555-6666-4777-8888-000000000023', 2024, 2, 'receitas_ordinarias',     'CONSUMO DE GAS',              'GAS',                'credito',   750.00, 'CC',   '22222222-3333-4444-8555-000000000002'::uuid, 7),
    ('55555555-6666-4777-8888-000000000024', 2024, 2, 'receitas_ordinarias',     'TAXA DE ADMINISTRACAO',       'TAXA_ADMINISTRACAO', 'credito',   900.00, 'CC',   '22222222-3333-4444-8555-000000000002'::uuid, 8),
    -- despesas ordinarias: 7.000 + 1.850 + 2.150 + 900 + 1.200 = 13.100
    ('55555555-6666-4777-8888-000000000025', 2024, 2, 'despesas_ordinarias',     'DESPESAS COM PESSOAL',        'DESPESA_PESSOAL',    'debito',  7000.00, 'CC',   '22222222-3333-4444-8555-000000000002'::uuid, 20),
    ('55555555-6666-4777-8888-000000000026', 2024, 2, 'despesas_ordinarias',     'ENCARGOS SOCIAIS',            'DESPESA_PESSOAL',    'debito',  1850.00, 'CC',   '22222222-3333-4444-8555-000000000002'::uuid, 21),
    ('55555555-6666-4777-8888-000000000027', 2024, 2, 'despesas_ordinarias',     'CONCESSAO DE SERVICOS',       'CONCESSAO_SERVICOS', 'debito',  2150.00, 'CC',   '22222222-3333-4444-8555-000000000002'::uuid, 22),
    ('55555555-6666-4777-8888-000000000028', 2024, 2, 'despesas_ordinarias',     'DIVERSOS',                    'DIVERSOS',           'debito',   900.00, 'CC',   '22222222-3333-4444-8555-000000000002'::uuid, 23),
    ('55555555-6666-4777-8888-000000000029', 2024, 2, 'despesas_ordinarias',     'CAIXA LOCAL',                 'CAIXA_LOCAL',        'debito',  1200.00, 'CC',   '22222222-3333-4444-8555-000000000002'::uuid, 24),
    -- receitas extraordinarias: 900 + 2.400 + 450 = 3.750
    ('55555555-6666-4777-8888-000000000030', 2024, 2, 'receitas_extraordinarias', 'COTAS DE BENFEITORIAS',       'BENFEITORIAS',       'credito',   900.00, 'BENF', '22222222-3333-4444-8555-000000000002'::uuid, 35),
    ('55555555-6666-4777-8888-000000000031', 2024, 2, 'receitas_extraordinarias', 'COTAS DO FUNDO DE RESERVA',   'FUNDO_RESERVA',      'credito',  2400.00, 'FR',   '22222222-3333-4444-8555-000000000002'::uuid, 36),
    ('55555555-6666-4777-8888-000000000032', 2024, 2, 'receitas_extraordinarias', 'COTAS DO SALAO DE FESTAS',    'SALAO_FESTAS',       'credito',   450.00, 'SAL',  '22222222-3333-4444-8555-000000000002'::uuid, 37),
    ('55555555-6666-4777-8888-000000000037', 2024, 2, 'receitas_extraordinarias', 'PORTA AUTOMATICA',            'DIVERSOS',           'credito',   250.00, 'PA',   '22222222-3333-4444-8555-000000000002'::uuid, 38),
    -- despesas extraordinarias: 900 + 1.100 + 1.200 + 150 = 3.350
    ('55555555-6666-4777-8888-000000000033', 2024, 2, 'despesas_extraordinarias', 'MANUTENCAO DE PINTURA',       'MANUT_PINTURA',      'debito',   900.00, 'PINT', '22222222-3333-4444-8555-000000000002'::uuid, 40),
    ('55555555-6666-4777-8888-000000000034', 2024, 2, 'despesas_extraordinarias', 'MATERIAIS P/CONSERV. E MANUT.','CONCESSAO_SERVICOS', 'debito',  1100.00, 'BENF', '22222222-3333-4444-8555-000000000002'::uuid, 41),
    ('55555555-6666-4777-8888-000000000035', 2024, 2, 'despesas_extraordinarias', 'RESERVA PARA OBRAS',          'DIVERSOS',           'debito',  1200.00, 'FR',   '22222222-3333-4444-8555-000000000002'::uuid, 42),
    ('55555555-6666-4777-8888-000000000036', 2024, 2, 'despesas_extraordinarias', 'SERVICOS DO SALAO DE FESTAS', 'DIVERSOS',           'debito',   150.00, 'SAL',  '22222222-3333-4444-8555-000000000002'::uuid, 43),
    -- ============================ 2024-03 =============================
    -- receitas ordinarias: 15.800 + 1.900 + 600 + 900 = 19.200
    ('55555555-6666-4777-8888-000000000041', 2024, 3, 'receitas_ordinarias',     'COTAS CONDOMINIAIS',          'COTA_CONDOMINIAL',   'credito', 15800.00, 'CC',   '22222222-3333-4444-8555-000000000003'::uuid, 5),
    ('55555555-6666-4777-8888-000000000042', 2024, 3, 'receitas_ordinarias',     'CONSUMO DE AGUA',             'AGUA',               'credito',  1900.00, 'CC',   '22222222-3333-4444-8555-000000000003'::uuid, 6),
    ('55555555-6666-4777-8888-000000000043', 2024, 3, 'receitas_ordinarias',     'CONSUMO DE GAS',              'GAS',                'credito',   600.00, 'CC',   '22222222-3333-4444-8555-000000000003'::uuid, 7),
    ('55555555-6666-4777-8888-000000000044', 2024, 3, 'receitas_ordinarias',     'TAXA DE ADMINISTRACAO',       'TAXA_ADMINISTRACAO', 'credito',   900.00, 'CC',   '22222222-3333-4444-8555-000000000003'::uuid, 8),
    -- despesas ordinarias: 7.700 + 1.900 + 2.100 + 900 + 300 = 12.900
    ('55555555-6666-4777-8888-000000000045', 2024, 3, 'despesas_ordinarias',     'DESPESAS COM PESSOAL',        'DESPESA_PESSOAL',    'debito',  7700.00, 'CC',   '22222222-3333-4444-8555-000000000003'::uuid, 20),
    ('55555555-6666-4777-8888-000000000046', 2024, 3, 'despesas_ordinarias',     'ENCARGOS SOCIAIS',            'DESPESA_PESSOAL',    'debito',  1900.00, 'CC',   '22222222-3333-4444-8555-000000000003'::uuid, 21),
    ('55555555-6666-4777-8888-000000000047', 2024, 3, 'despesas_ordinarias',     'CONCESSAO DE SERVICOS',       'CONCESSAO_SERVICOS', 'debito',  2100.00, 'CC',   '22222222-3333-4444-8555-000000000003'::uuid, 22),
    ('55555555-6666-4777-8888-000000000048', 2024, 3, 'despesas_ordinarias',     'DIVERSOS',                    'DIVERSOS',           'debito',   900.00, 'CC',   '22222222-3333-4444-8555-000000000003'::uuid, 23),
    ('55555555-6666-4777-8888-000000000049', 2024, 3, 'despesas_ordinarias',     'CAIXA LOCAL',                 'CAIXA_LOCAL',        'debito',   300.00, 'CC',   '22222222-3333-4444-8555-000000000003'::uuid, 24),
    -- receitas extraordinarias: 1.500 (BENF) + 700 (SAL) = 2.200
    -- (o credito de 1.200 da PINT e' o RESGATE que veio da aplicacao: nao
    --  e' receita do condominio, e' mudanca de lugar)
    ('55555555-6666-4777-8888-000000000050', 2024, 3, 'receitas_extraordinarias', 'COTAS DE BENFEITORIAS',       'BENFEITORIAS',       'credito',  1500.00, 'BENF', '22222222-3333-4444-8555-000000000003'::uuid, 35),
    ('55555555-6666-4777-8888-000000000051', 2024, 3, 'receitas_extraordinarias', 'COTAS DO SALAO DE FESTAS',    'SALAO_FESTAS',       'credito',   700.00, 'SAL',  '22222222-3333-4444-8555-000000000003'::uuid, 37),
    -- despesas extraordinarias: 1.200 (PINT) + 700 (BENF) + 1.400 (FR) + 300 (SAL)
    -- = 3.600 (os 5.000 do FR sao o APORTE para a aplicacao: nao e' despesa)
    ('55555555-6666-4777-8888-000000000052', 2024, 3, 'despesas_extraordinarias', 'MANUTENCAO DE PINTURA',       'MANUT_PINTURA',      'debito',  1200.00, 'PINT', '22222222-3333-4444-8555-000000000003'::uuid, 40),
    ('55555555-6666-4777-8888-000000000053', 2024, 3, 'despesas_extraordinarias', 'MATERIAIS P/CONSERV. E MANUT.','CONCESSAO_SERVICOS', 'debito',   700.00, 'BENF', '22222222-3333-4444-8555-000000000003'::uuid, 41),
    ('55555555-6666-4777-8888-000000000054', 2024, 3, 'despesas_extraordinarias', 'RESERVA PARA OBRAS',          'DIVERSOS',           'debito',  1400.00, 'FR',   '22222222-3333-4444-8555-000000000003'::uuid, 42),
    ('55555555-6666-4777-8888-000000000055', 2024, 3, 'despesas_extraordinarias', 'SERVICOS DO SALAO DE FESTAS', 'DIVERSOS',           'debito',   300.00, 'SAL',  '22222222-3333-4444-8555-000000000003'::uuid, 43)
  ) as v(id, ano, mes, secao, categoria, rubrica, natureza, valor, fundo, fonte, linha)
on conflict do nothing;

-- ----------------------------------------------------------------------------
-- 7. CAIXA LOCAL (a "Conta Despesas Locais")
-- ----------------------------------------------------------------------------
-- Convencao: saldo_final = saldo_anterior + creditos_remessas - debitos_despesas
--   • 2024-01: 0 + 2.000 - 1.500 = 500  (500 em aberto -> "a comprovar")
--   • 2024-02: 500 + 1.000 - 1.200 = 300 (300 em aberto; a remessa mais antiga
--              nao coberta e' a de 05/08/2024 -> idade de 1 mes)
--   • 2024-03: 300 + 0 - 300 = 0        (nada em aberto)
-- A data do adiantamento e' DERIVADA (a remessa mais antiga nao coberta) —
-- aqui ela e' a data que o importador vai derivar.
insert into public.caixa_local_competencia (
    id, condominio_id, competencia_id, saldo_anterior, creditos_remessas,
    debitos_despesas, saldo_final, saldo_balancete,
    data_adiantamento_aberto_mais_antigo, fonte_id, linha_origem
)
select v.id::uuid,
       '11111111-1111-1111-1111-111111111111'::uuid,
       (select c.id from public.competencias c
         where c.condominio_id = '11111111-1111-1111-1111-111111111111'
           and c.ano = v.ano and c.mes = v.mes),
       v.saldo_anterior,
       v.creditos_remessas,
       v.debitos_despesas,
       v.saldo_final,
       v.saldo_balancete,
       v.data_abertura,
       (select fi.id from public.fontes_importacao fi where fi.id = v.fonte),
       1
  from (values
    ('66666666-7777-4888-8999-000000000001', 2024, 1,     0.00, 2000.00, 1500.00, 500.00, 500.00, date '2024-01-05', '22222222-3333-4444-8555-000000000011'::uuid),
    ('66666666-7777-4888-8999-000000000002', 2024, 2,   500.00, 1000.00, 1200.00, 300.00, 300.00, date '2024-01-05', '22222222-3333-4444-8555-000000000012'::uuid),
    ('66666666-7777-4888-8999-000000000003', 2024, 3,   300.00,    0.00,  300.00,   0.00,   0.00, null,               '22222222-3333-4444-8555-000000000013'::uuid)
  ) as v(id, ano, mes, saldo_anterior, creditos_remessas, debitos_despesas,
         saldo_final, saldo_balancete, data_abertura, fonte)
on conflict do nothing;

-- ----------------------------------------------------------------------------
-- 8. A APLICACAO FINANCEIRA (a conta de investimento do sindico)
-- ----------------------------------------------------------------------------
-- Posicao por competencia (espelho do extrato da aplicacao). So ha linha da
-- competencia cujo extrato CHEGOU:
--   • 2024-01: extrato recebido — 0 + 0 + 250 - 0 - 45 = 205
--   • 2024-02: extrato NAO recebido (sem linha) -> a ultima posicao e' a de
--     agosto (205), desatualizada
--   • 2024-03: extrato recebido — 205 + 5.000 + 310 - 1.200 - 60 = 4.255
--     (5.000 de APORTE = a transferencia do Fundo de Reserva para a conta de
--      investimento; 1.200 de RESGATE = o que voltou para a Manutencao de
--      Pintura)
--   • 2024-04: extrato NAO recebido -> a ultima posicao e' a de outubro
--
-- A SEGUNDA APLICACAO (APL2, do Fundo de Pintura) NUNCA recebeu extrato:
-- a posicao dela e' DESCONHECIDA (nunca zero).
insert into public.aplicacao_financeira_competencia (
    id, condominio_id, competencia_id, aplicacao_id,
    saldo_anterior, aportes, rendimentos, resgates, impostos_tarifas, saldo_final,
    fonte_id, linha_origem
)
select v.id::uuid,
       '11111111-1111-1111-1111-111111111111'::uuid,
       (select c.id from public.competencias c
         where c.condominio_id = '11111111-1111-1111-1111-111111111111'
           and c.ano = v.ano and c.mes = v.mes),
       (select f.id from public.fundos f
         where f.condominio_id = '11111111-1111-1111-1111-111111111111'
           and f.codigo = v.aplicacao),
       v.saldo_anterior,
       v.aportes,
       v.rendimentos,
       v.resgates,
       v.impostos_tarifas,
       v.saldo_final,
       (select fi.id from public.fontes_importacao fi where fi.id = v.fonte),
       1
  from (values
    ('77777777-8888-4999-8000-000000000001', 2024, 1, 'APL',     0.00,    0.00, 250.00,    0.00,  45.00,   205.00, '22222222-3333-4444-8555-000000000031'::uuid),
    ('77777777-8888-4999-8000-000000000002', 2024, 3, 'APL',   205.00, 5000.00, 310.00, 1200.00,  60.00,  4255.00, '22222222-3333-4444-8555-000000000033'::uuid)
  ) as v(id, ano, mes, aplicacao, saldo_anterior, aportes, rendimentos,
         resgates, impostos_tarifas, saldo_final, fonte)
on conflict do nothing;

-- ============================================================================
-- FIM DA FIXTURE
-- ============================================================================
-- Para o AMBIENTE DE USO (fora da transacao de teste), carregue com:
--   psql -U postgres -d postgres -v ON_ERROR_STOP=1 -f fixtures/ambiente_teste.sql
-- A fixture e' idempotente: pode recarregar sem duplicar nada.
-- ============================================================================
