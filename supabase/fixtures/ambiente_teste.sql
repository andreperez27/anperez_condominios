-- ============================================================================
-- FIXTURE — AMBIENTE DE TESTE DO "RESIDENCIAL QUINTA DA NIAGARA" (ETAPA B)
-- ============================================================================
-- ⚠️ NAO É UMA MIGRATION. Fica em `supabase/fixtures/`, e' carregada a
--    mao (ou dentro de uma transacao de teste) e NAO entra no `db push`.
--
-- TUDO AQUI E' FICTICIO: valores, nomes de categoria e numeros de linha nao
-- vem de nenhum documento real. Nenhum e-mail, CPF, CNPJ ou nome de pessoa.
--
-- O QUE A FIXTURE MONTA
-- ---------------------
-- 3 competencias (2026-08, 2026-09, 2026-10) com:
--   • as 5 linhas de fundo do RESUMO FINANCEIRO do balancete + a linha
--     'SALDO FINAL' (o TOTAL do balancete, que serve de COMPARACAO e nunca e'
--     somado junto dos fundos);
--   • a COMPOSICAO do balancete (receitas/despesas ordinarias e
--     extraordinarias, por categoria);
--   • a CONTA DE DESPESAS LOCAIS (caixa local), com um mes em que ha
--     adiantamento em aberto ("a comprovar" > 0);
--   • o status de cada competencia por fonte.
--
-- COERENCIA (os numeros fecham entre si — e' o que a bateria verifica):
--   • saldo anterior + creditos - debitos = saldo final, em cada fundo;
--   • a cadeia de saldos atravessa as competencias (o saldo final de um mes
--     e' o saldo anterior do seguinte);
--   • a soma dos 5 fundos = a linha 'SALDO FINAL' do balancete;
--   • creditos da Conta Condominio = total de receitas ordinarias;
--   • debitos da Conta Condominio = total de despesas ordinarias;
--   • total de receitas extraordinarias = soma dos creditos dos 4 fundos que
--     nao sao a Conta Condominio (o mesmo para as despesas extraordinarias);
--   • a categoria 'CAIXA LOCAL' das despesas ordinarias = os debitos do
--     caixa local do mes (as despesas locais SAO PARTE das despesas do mes).
--
-- CONVENCAO DO CAIXA LOCAL (a mesma da migration 03200):
--     saldo_final = saldo_anterior + creditos_remessas - debitos_despesas
--
-- ROBUSTEZ
-- --------
-- As competencias sao resolvidas por (condominio, ano, mes) e NAO por id
-- fixo: os helpers da propria bateria criam competencias (cond A, 2026, 10)
-- com id aleatorio, e a fixture tem de conviver com isso sem quebrar a
-- chave estrangeira das fontes.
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
    ('11111111-1111-1111-1111-111111111111', 2026,  8, date '2026-08-01', date '2026-08-31'),
    ('11111111-1111-1111-1111-111111111111', 2026,  9, date '2026-09-01', date '2026-09-30'),
    ('11111111-1111-1111-1111-111111111111', 2026, 10, date '2026-10-01', date '2026-10-31')
on conflict (condominio_id, ano, mes) do update
    set data_inicio = excluded.data_inicio,
        data_fim    = excluded.data_fim;

-- ----------------------------------------------------------------------------
-- 1. FONTES (o PDF do balancete e o PDF das despesas locais, de cada mes)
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
       'importado'::public.status_fonte_arquivo
  from (values
    ('22222222-3333-4444-8555-000000000001', 2026,  8, 'balancete',   'balancete_2026-08.pdf',        'ficticio/balancete_2026-08.pdf',        'f1c7a8b2d3e400000000000000000000000000000000000000000000000000001', 21000,   'balancete_v1'),
    ('22222222-3333-4444-8555-000000000002', 2026,  9, 'balancete',   'balancete_2026-09.pdf',        'ficticio/balancete_2026-09.pdf',        'f1c7a8b2d3e400000000000000000000000000000000000000000000000002', 21000,   'balancete_v1'),
    ('22222222-3333-4444-8555-000000000003', 2026, 10, 'balancete',   'balancete_2026-10.pdf',        'ficticio/balancete_2026-10.pdf',        'f1c7a8b2d3e400000000000000000000000000000000000000000000000003', 21000,   'balancete_v1'),
    ('22222222-3333-4444-8555-000000000011', 2026,  8, 'caixa_local', 'despesas_locais_2026-08.pdf',   'ficticio/despesas_locais_2026-08.pdf',   'a2d8b9c3e4f500000000000000000000000000000000000000000000000000011', 3400000, 'caixa_local_v1'),
    ('22222222-3333-4444-8555-000000000012', 2026,  9, 'caixa_local', 'despesas_locais_2026-09.pdf',   'ficticio/despesas_locais_2026-09.pdf',   'a2d8b9c3e4f500000000000000000000000000000000000000000000000012', 3400000, 'caixa_local_v1'),
    ('22222222-3333-4444-8555-000000000013', 2026, 10, 'caixa_local', 'despesas_locais_2026-10.pdf',   'ficticio/despesas_locais_2026-10.pdf',   'a2d8b9c3e4f500000000000000000000000000000000000000000000000013', 3400000, 'caixa_local_v1')
  ) as v(id, ano, mes, fonte, nome_arquivo, caminho_relativo, hash_sha256, tamanho_bytes, layout)
on conflict do nothing;

-- ----------------------------------------------------------------------------
-- 2. STATUS DE COMPETENCIA POR FONTE
-- ----------------------------------------------------------------------------
-- O EXTRATO fica 'sem_fonte' de proposito: a Etapa B traz so o lado
-- BALANCETE (e o caixa local) — nao ha lancamentos de extrato na fixture.
-- Isso deixa a pendencia de cobertura do extrato visivel no painel.
insert into public.status_competencia (id, competencia_id, fonte, status)
select v.id::uuid,
       (select c.id from public.competencias c
         where c.condominio_id = '11111111-1111-1111-1111-111111111111'
           and c.ano = v.ano and c.mes = v.mes),
       v.fonte::public.fonte_contabil,
       v.status::public.status_fonte
  from (values
    ('33333333-4444-4555-8666-000000000001', 2026,  8, 'extrato',     'sem_fonte'),
    ('33333333-4444-4555-8666-000000000002', 2026,  8, 'balancete',   'importado'),
    ('33333333-4444-4555-8666-000000000003', 2026,  8, 'caixa_local', 'importado'),
    ('33333333-4444-4555-8666-000000000004', 2026,  9, 'extrato',     'sem_fonte'),
    ('33333333-4444-4555-8666-000000000005', 2026,  9, 'balancete',   'importado'),
    ('33333333-4444-4555-8666-000000000006', 2026,  9, 'caixa_local', 'importado'),
    ('33333333-4444-4555-8666-000000000007', 2026, 10, 'extrato',     'sem_fonte'),
    ('33333333-4444-4555-8666-000000000008', 2026, 10, 'balancete',   'importado'),
    ('33333333-4444-4555-8666-000000000009', 2026, 10, 'caixa_local', 'importado')
  ) as v(id, ano, mes, fonte, status)
on conflict do nothing;

-- ----------------------------------------------------------------------------
-- 3. RESUMO FINANCEIRO DO BALANCETE (5 fundos + a linha 'SALDO FINAL')
-- ----------------------------------------------------------------------------
-- A linha 'SALDO FINAL' e' o TOTAL do balancete. A view de saldos NUNCA a
-- soma com os fundos: ela serve de COMPARACAO.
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
       (select fi.id from public.fontes_importacao fi
         where fi.id = v.fonte),
       v.linha
  from (values
    -- ============================ 2026-08 =============================
    -- CC:   45.000 + 18.500 - 12.300 = 51.200
    ('44444444-5555-4666-8777-000000000001', 2026,  8, 'CONTA CONDOMINIO',      'COTA_CONDOMINIAL', 'CC',   45000.00, 18500.00, 12300.00, 51200.00, '22222222-3333-4444-8555-000000000001'::uuid, 10),
    ('44444444-5555-4666-8777-000000000002', 2026,  8, 'CONTA BENFEITORIAS',    'BENFEITORIAS',     'BENF',  3000.00,  1200.00,   800.00,  3400.00, '22222222-3333-4444-8555-000000000001'::uuid, 11),
    ('44444444-5555-4666-8777-000000000003', 2026,  8, 'FUNDO DE RESERVA',      'FUNDO_RESERVA',    'FR',   12000.00,  2500.00,  1000.00, 13500.00, '22222222-3333-4444-8555-000000000001'::uuid, 12),
    ('44444444-5555-4666-8777-000000000004', 2026,  8, 'MANUTENCAO DE PINTURA', 'MANUT_PINTURA',    'PINT',  5000.00,     0.00,  1500.00,  3500.00, '22222222-3333-4444-8555-000000000001'::uuid, 13),
    ('44444444-5555-4666-8777-000000000005', 2026,  8, 'SALAO DE FESTAS',       'SALAO_FESTAS',     'SAL',   2000.00,   600.00,   200.00,  2400.00, '22222222-3333-4444-8555-000000000001'::uuid, 14),
    -- SALDO FINAL do balancete: 67.000 + 22.800 - 15.800 = 74.000
    ('44444444-5555-4666-8777-000000000006', 2026,  8, 'SALDO FINAL',          NULL,               NULL,  67000.00, 22800.00, 15800.00, 74000.00, '22222222-3333-4444-8555-000000000001'::uuid, 15),
    -- ============================ 2026-09 =============================
    -- CC:   51.200 + 17.900 - 13.100 = 56.000
    ('44444444-5555-4666-8777-000000000011', 2026,  9, 'CONTA CONDOMINIO',      'COTA_CONDOMINIAL', 'CC',   51200.00, 17900.00, 13100.00, 56000.00, '22222222-3333-4444-8555-000000000002'::uuid, 10),
    ('44444444-5555-4666-8777-000000000012', 2026,  9, 'CONTA BENFEITORIAS',    'BENFEITORIAS',     'BENF',  3400.00,   900.00,  1100.00,  3200.00, '22222222-3333-4444-8555-000000000002'::uuid, 11),
    ('44444444-5555-4666-8777-000000000013', 2026,  9, 'FUNDO DE RESERVA',      'FUNDO_RESERVA',    'FR',   13500.00,  2400.00,  1200.00, 14700.00, '22222222-3333-4444-8555-000000000002'::uuid, 12),
    ('44444444-5555-4666-8777-000000000014', 2026,  9, 'MANUTENCAO DE PINTURA', 'MANUT_PINTURA',    'PINT',  3500.00,     0.00,   900.00,  2600.00, '22222222-3333-4444-8555-000000000002'::uuid, 13),
    ('44444444-5555-4666-8777-000000000015', 2026,  9, 'SALAO DE FESTAS',       'SALAO_FESTAS',     'SAL',   2400.00,   450.00,   150.00,  2700.00, '22222222-3333-4444-8555-000000000002'::uuid, 14),
    -- SALDO FINAL: 74.000 + 21.650 - 16.450 = 79.200
    ('44444444-5555-4666-8777-000000000016', 2026,  9, 'SALDO FINAL',          NULL,               NULL,  74000.00, 21650.00, 16450.00, 79200.00, '22222222-3333-4444-8555-000000000002'::uuid, 15),
    -- ============================ 2026-10 =============================
    -- CC:   56.000 + 19.200 - 12.900 = 62.300
    ('44444444-5555-4666-8777-000000000021', 2026, 10, 'CONTA CONDOMINIO',      'COTA_CONDOMINIAL', 'CC',   56000.00, 19200.00, 12900.00, 62300.00, '22222222-3333-4444-8555-000000000003'::uuid, 10),
    ('44444444-5555-4666-8777-000000000022', 2026, 10, 'CONTA BENFEITORIAS',    'BENFEITORIAS',     'BENF',  3200.00,  1500.00,   700.00,  4000.00, '22222222-3333-4444-8555-000000000003'::uuid, 11),
    ('44444444-5555-4666-8777-000000000023', 2026, 10, 'FUNDO DE RESERVA',      'FUNDO_RESERVA',    'FR',   14700.00,  2600.00,  1400.00, 15900.00, '22222222-3333-4444-8555-000000000003'::uuid, 12),
    ('44444444-5555-4666-8777-000000000024', 2026, 10, 'MANUTENCAO DE PINTURA', 'MANUT_PINTURA',    'PINT',  2600.00,     0.00,  1200.00,  1400.00, '22222222-3333-4444-8555-000000000003'::uuid, 13),
    ('44444444-5555-4666-8777-000000000025', 2026, 10, 'SALAO DE FESTAS',       'SALAO_FESTAS',     'SAL',   2700.00,   700.00,   300.00,  3100.00, '22222222-3333-4444-8555-000000000003'::uuid, 14),
    -- SALDO FINAL: 79.200 + 24.000 - 16.500 = 86.700
    ('44444444-5555-4666-8777-000000000026', 2026, 10, 'SALDO FINAL',          NULL,               NULL,  79200.00, 24000.00, 16500.00, 86700.00, '22222222-3333-4444-8555-000000000003'::uuid, 15)
  ) as v(id, ano, mes, alias, rubrica, fundo, saldo_anterior, creditos, debitos, saldo, fonte, linha)
on conflict do nothing;

-- ----------------------------------------------------------------------------
-- 4. COMPOSICAO DO BALANCETE (paginas 1 e 2)
-- ----------------------------------------------------------------------------
-- RECEITAS ORDINARIAS = creditos da Conta Condominio
-- DESPESAS  ORDINARIAS = debitos da Conta Condominio (inclui CAIXA LOCAL)
-- RECEITAS EXTRAORDINARIAS = creditos dos 4 fundos que nao sao a CC
-- DESPESAS  EXTRAORDINARIAS = debitos dos 4 fundos que nao sao a CC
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
    -- ============================ 2026-08 =============================
    -- receitas ordinarias: 15.000 + 1.800 + 700 + 1.000 = 18.500
    ('55555555-6666-4777-8888-000000000001', 2026,  8, 'receitas_ordinarias',     'COTAS CONDOMINIAIS',          'COTA_CONDOMINIAL',   'credito', 15000.00, 'CC',   '22222222-3333-4444-8555-000000000001'::uuid, 5),
    ('55555555-6666-4777-8888-000000000002', 2026,  8, 'receitas_ordinarias',     'CONSUMO DE AGUA',             'AGUA',               'credito',  1800.00, 'CC',   '22222222-3333-4444-8555-000000000001'::uuid, 6),
    ('55555555-6666-4777-8888-000000000003', 2026,  8, 'receitas_ordinarias',     'CONSUMO DE GAS',              'GAS',                'credito',   700.00, 'CC',   '22222222-3333-4444-8555-000000000001'::uuid, 7),
    ('55555555-6666-4777-8888-000000000004', 2026,  8, 'receitas_ordinarias',     'TAXA DE ADMINISTRACAO',       'TAXA_ADMINISTRACAO', 'credito',  1000.00, 'CC',   '22222222-3333-4444-8555-000000000001'::uuid, 8),
    -- despesas ordinarias: 6.000 + 1.800 + 2.100 + 900 + 1.500 = 12.300
    ('55555555-6666-4777-8888-000000000005', 2026,  8, 'despesas_ordinarias',     'DESPESAS COM PESSOAL',        'DESPESA_PESSOAL',    'debito',  6000.00, 'CC',   '22222222-3333-4444-8555-000000000001'::uuid, 20),
    ('55555555-6666-4777-8888-000000000006', 2026,  8, 'despesas_ordinarias',     'ENCARGOS SOCIAIS',            'DESPESA_PESSOAL',    'debito',  1800.00, 'CC',   '22222222-3333-4444-8555-000000000001'::uuid, 21),
    ('55555555-6666-4777-8888-000000000007', 2026,  8, 'despesas_ordinarias',     'CONCESSAO DE SERVICOS',       'CONCESSAO_SERVICOS', 'debito',  2100.00, 'CC',   '22222222-3333-4444-8555-000000000001'::uuid, 22),
    ('55555555-6666-4777-8888-000000000008', 2026,  8, 'despesas_ordinarias',     'DIVERSOS',                    'DIVERSOS',           'debito',   900.00, 'CC',   '22222222-3333-4444-8555-000000000001'::uuid, 23),
    ('55555555-6666-4777-8888-000000000009', 2026,  8, 'despesas_ordinarias',     'CAIXA LOCAL',                 'CAIXA_LOCAL',        'debito',  1500.00, 'CC',   '22222222-3333-4444-8555-000000000001'::uuid, 24),
    -- receitas extraordinarias: 1.200 + 2.500 + 600 = 4.300
    ('55555555-6666-4777-8888-000000000010', 2026,  8, 'receitas_extraordinarias', 'COTAS DE BENFEITORIAS',       'BENFEITORIAS',       'credito',  1200.00, 'BENF', '22222222-3333-4444-8555-000000000001'::uuid, 35),
    ('55555555-6666-4777-8888-000000000011', 2026,  8, 'receitas_extraordinarias', 'COTAS DO FUNDO DE RESERVA',   'FUNDO_RESERVA',      'credito',  2500.00, 'FR',   '22222222-3333-4444-8555-000000000001'::uuid, 36),
    ('55555555-6666-4777-8888-000000000012', 2026,  8, 'receitas_extraordinarias', 'COTAS DO SALAO DE FESTAS',    'SALAO_FESTAS',       'credito',   600.00, 'SAL',  '22222222-3333-4444-8555-000000000001'::uuid, 37),
    -- despesas extraordinarias: 1.500 + 800 + 1.000 + 200 = 3.500
    ('55555555-6666-4777-8888-000000000013', 2026,  8, 'despesas_extraordinarias', 'MANUTENCAO DE PINTURA',       'MANUT_PINTURA',      'debito',  1500.00, 'PINT', '22222222-3333-4444-8555-000000000001'::uuid, 40),
    ('55555555-6666-4777-8888-000000000014', 2026,  8, 'despesas_extraordinarias', 'MATERIAIS P/CONSERV. E MANUT.','CONCESSAO_SERVICOS', 'debito',   800.00, 'BENF', '22222222-3333-4444-8555-000000000001'::uuid, 41),
    ('55555555-6666-4777-8888-000000000015', 2026,  8, 'despesas_extraordinarias', 'RESERVA PARA OBRAS',          'DIVERSOS',           'debito',  1000.00, 'FR',   '22222222-3333-4444-8555-000000000001'::uuid, 42),
    ('55555555-6666-4777-8888-000000000016', 2026,  8, 'despesas_extraordinarias', 'SERVICOS DO SALAO DE FESTAS', 'DIVERSOS',           'debito',   200.00, 'SAL',  '22222222-3333-4444-8555-000000000001'::uuid, 43),
    -- ============================ 2026-09 =============================
    -- receitas ordinarias: 14.500 + 1.750 + 750 + 900 = 17.900
    ('55555555-6666-4777-8888-000000000021', 2026,  9, 'receitas_ordinarias',     'COTAS CONDOMINIAIS',          'COTA_CONDOMINIAL',   'credito', 14500.00, 'CC',   '22222222-3333-4444-8555-000000000002'::uuid, 5),
    ('55555555-6666-4777-8888-000000000022', 2026,  9, 'receitas_ordinarias',     'CONSUMO DE AGUA',             'AGUA',               'credito',  1750.00, 'CC',   '22222222-3333-4444-8555-000000000002'::uuid, 6),
    ('55555555-6666-4777-8888-000000000023', 2026,  9, 'receitas_ordinarias',     'CONSUMO DE GAS',              'GAS',                'credito',   750.00, 'CC',   '22222222-3333-4444-8555-000000000002'::uuid, 7),
    ('55555555-6666-4777-8888-000000000024', 2026,  9, 'receitas_ordinarias',     'TAXA DE ADMINISTRACAO',       'TAXA_ADMINISTRACAO', 'credito',   900.00, 'CC',   '22222222-3333-4444-8555-000000000002'::uuid, 8),
    -- despesas ordinarias: 7.000 + 1.850 + 2.150 + 900 + 1.200 = 13.100
    ('55555555-6666-4777-8888-000000000025', 2026,  9, 'despesas_ordinarias',     'DESPESAS COM PESSOAL',        'DESPESA_PESSOAL',    'debito',  7000.00, 'CC',   '22222222-3333-4444-8555-000000000002'::uuid, 20),
    ('55555555-6666-4777-8888-000000000026', 2026,  9, 'despesas_ordinarias',     'ENCARGOS SOCIAIS',            'DESPESA_PESSOAL',    'debito',  1850.00, 'CC',   '22222222-3333-4444-8555-000000000002'::uuid, 21),
    ('55555555-6666-4777-8888-000000000027', 2026,  9, 'despesas_ordinarias',     'CONCESSAO DE SERVICOS',       'CONCESSAO_SERVICOS', 'debito',  2150.00, 'CC',   '22222222-3333-4444-8555-000000000002'::uuid, 22),
    ('55555555-6666-4777-8888-000000000028', 2026,  9, 'despesas_ordinarias',     'DIVERSOS',                    'DIVERSOS',           'debito',   900.00, 'CC',   '22222222-3333-4444-8555-000000000002'::uuid, 23),
    ('55555555-6666-4777-8888-000000000029', 2026,  9, 'despesas_ordinarias',     'CAIXA LOCAL',                 'CAIXA_LOCAL',        'debito',  1200.00, 'CC',   '22222222-3333-4444-8555-000000000002'::uuid, 24),
    -- receitas extraordinarias: 900 + 2.400 + 450 = 3.750
    ('55555555-6666-4777-8888-000000000030', 2026,  9, 'receitas_extraordinarias', 'COTAS DE BENFEITORIAS',       'BENFEITORIAS',       'credito',   900.00, 'BENF', '22222222-3333-4444-8555-000000000002'::uuid, 35),
    ('55555555-6666-4777-8888-000000000031', 2026,  9, 'receitas_extraordinarias', 'COTAS DO FUNDO DE RESERVA',   'FUNDO_RESERVA',      'credito',  2400.00, 'FR',   '22222222-3333-4444-8555-000000000002'::uuid, 36),
    ('55555555-6666-4777-8888-000000000032', 2026,  9, 'receitas_extraordinarias', 'COTAS DO SALAO DE FESTAS',    'SALAO_FESTAS',       'credito',   450.00, 'SAL',  '22222222-3333-4444-8555-000000000002'::uuid, 37),
    -- despesas extraordinarias: 900 + 1.100 + 1.200 + 150 = 3.350
    ('55555555-6666-4777-8888-000000000033', 2026,  9, 'despesas_extraordinarias', 'MANUTENCAO DE PINTURA',       'MANUT_PINTURA',      'debito',   900.00, 'PINT', '22222222-3333-4444-8555-000000000002'::uuid, 40),
    ('55555555-6666-4777-8888-000000000034', 2026,  9, 'despesas_extraordinarias', 'MATERIAIS P/CONSERV. E MANUT.','CONCESSAO_SERVICOS', 'debito',  1100.00, 'BENF', '22222222-3333-4444-8555-000000000002'::uuid, 41),
    ('55555555-6666-4777-8888-000000000035', 2026,  9, 'despesas_extraordinarias', 'RESERVA PARA OBRAS',          'DIVERSOS',           'debito',  1200.00, 'FR',   '22222222-3333-4444-8555-000000000002'::uuid, 42),
    ('55555555-6666-4777-8888-000000000036', 2026,  9, 'despesas_extraordinarias', 'SERVICOS DO SALAO DE FESTAS', 'DIVERSOS',           'debito',   150.00, 'SAL',  '22222222-3333-4444-8555-000000000002'::uuid, 43),
    -- ============================ 2026-10 =============================
    -- receitas ordinarias: 15.800 + 1.900 + 600 + 900 = 19.200
    ('55555555-6666-4777-8888-000000000041', 2026, 10, 'receitas_ordinarias',     'COTAS CONDOMINIAIS',          'COTA_CONDOMINIAL',   'credito', 15800.00, 'CC',   '22222222-3333-4444-8555-000000000003'::uuid, 5),
    ('55555555-6666-4777-8888-000000000042', 2026, 10, 'receitas_ordinarias',     'CONSUMO DE AGUA',             'AGUA',               'credito',  1900.00, 'CC',   '22222222-3333-4444-8555-000000000003'::uuid, 6),
    ('55555555-6666-4777-8888-000000000043', 2026, 10, 'receitas_ordinarias',     'CONSUMO DE GAS',              'GAS',                'credito',   600.00, 'CC',   '22222222-3333-4444-8555-000000000003'::uuid, 7),
    ('55555555-6666-4777-8888-000000000044', 2026, 10, 'receitas_ordinarias',     'TAXA DE ADMINISTRACAO',       'TAXA_ADMINISTRACAO', 'credito',   900.00, 'CC',   '22222222-3333-4444-8555-000000000003'::uuid, 8),
    -- despesas ordinarias: 7.700 + 1.900 + 2.100 + 900 + 300 = 12.900
    ('55555555-6666-4777-8888-000000000045', 2026, 10, 'despesas_ordinarias',     'DESPESAS COM PESSOAL',        'DESPESA_PESSOAL',    'debito',  7700.00, 'CC',   '22222222-3333-4444-8555-000000000003'::uuid, 20),
    ('55555555-6666-4777-8888-000000000046', 2026, 10, 'despesas_ordinarias',     'ENCARGOS SOCIAIS',            'DESPESA_PESSOAL',    'debito',  1900.00, 'CC',   '22222222-3333-4444-8555-000000000003'::uuid, 21),
    ('55555555-6666-4777-8888-000000000047', 2026, 10, 'despesas_ordinarias',     'CONCESSAO DE SERVICOS',       'CONCESSAO_SERVICOS', 'debito',  2100.00, 'CC',   '22222222-3333-4444-8555-000000000003'::uuid, 22),
    ('55555555-6666-4777-8888-000000000048', 2026, 10, 'despesas_ordinarias',     'DIVERSOS',                    'DIVERSOS',           'debito',   900.00, 'CC',   '22222222-3333-4444-8555-000000000003'::uuid, 23),
    ('55555555-6666-4777-8888-000000000049', 2026, 10, 'despesas_ordinarias',     'CAIXA LOCAL',                 'CAIXA_LOCAL',        'debito',   300.00, 'CC',   '22222222-3333-4444-8555-000000000003'::uuid, 24),
    -- receitas extraordinarias: 1.500 + 2.600 + 700 = 4.800
    ('55555555-6666-4777-8888-000000000050', 2026, 10, 'receitas_extraordinarias', 'COTAS DE BENFEITORIAS',       'BENFEITORIAS',       'credito',  1500.00, 'BENF', '22222222-3333-4444-8555-000000000003'::uuid, 35),
    ('55555555-6666-4777-8888-000000000051', 2026, 10, 'receitas_extraordinarias', 'COTAS DO FUNDO DE RESERVA',   'FUNDO_RESERVA',      'credito',  2600.00, 'FR',   '22222222-3333-4444-8555-000000000003'::uuid, 36),
    ('55555555-6666-4777-8888-000000000052', 2026, 10, 'receitas_extraordinarias', 'COTAS DO SALAO DE FESTAS',    'SALAO_FESTAS',       'credito',   700.00, 'SAL',  '22222222-3333-4444-8555-000000000003'::uuid, 37),
    -- despesas extraordinarias: 1.200 + 700 + 1.400 + 300 = 3.600
    ('55555555-6666-4777-8888-000000000053', 2026, 10, 'despesas_extraordinarias', 'MANUTENCAO DE PINTURA',       'MANUT_PINTURA',      'debito',  1200.00, 'PINT', '22222222-3333-4444-8555-000000000003'::uuid, 40),
    ('55555555-6666-4777-8888-000000000054', 2026, 10, 'despesas_extraordinarias', 'MATERIAIS P/CONSERV. E MANUT.','CONCESSAO_SERVICOS', 'debito',   700.00, 'BENF', '22222222-3333-4444-8555-000000000003'::uuid, 41),
    ('55555555-6666-4777-8888-000000000055', 2026, 10, 'despesas_extraordinarias', 'RESERVA PARA OBRAS',          'DIVERSOS',           'debito',  1400.00, 'FR',   '22222222-3333-4444-8555-000000000003'::uuid, 42),
    ('55555555-6666-4777-8888-000000000056', 2026, 10, 'despesas_extraordinarias', 'SERVICOS DO SALAO DE FESTAS', 'DIVERSOS',           'debito',   300.00, 'SAL',  '22222222-3333-4444-8555-000000000003'::uuid, 43)
  ) as v(id, ano, mes, secao, categoria, rubrica, natureza, valor, fundo, fonte, linha)
on conflict do nothing;

-- ----------------------------------------------------------------------------
-- 5. CAIXA LOCAL (a "Conta Despesas Locais")
-- ----------------------------------------------------------------------------
-- Convencao: saldo_final = saldo_anterior + creditos_remessas - debitos_despesas
--   • 2026-08: 0 + 2.000 - 1.500 = 500  (500 em aberto -> "a comprovar")
--   • 2026-09: 500 + 1.000 - 1.200 = 300 (300 em aberto; a remessa mais antiga
--              nao coberta e' a de 05/08/2026 -> idade de 1 mes)
--   • 2026-10: 300 + 0 - 300 = 0        (nada em aberto)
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
    ('66666666-7777-4888-8999-000000000001', 2026,  8,     0.00, 2000.00, 1500.00, 500.00, 500.00, date '2026-08-05', '22222222-3333-4444-8555-000000000011'::uuid),
    ('66666666-7777-4888-8999-000000000002', 2026,  9,   500.00, 1000.00, 1200.00, 300.00, 300.00, date '2026-08-05', '22222222-3333-4444-8555-000000000012'::uuid),
    ('66666666-7777-4888-8999-000000000003', 2026, 10,   300.00,    0.00,  300.00,   0.00,   0.00, null,               '22222222-3333-4444-8555-000000000013'::uuid)
  ) as v(id, ano, mes, saldo_anterior, creditos_remessas, debitos_despesas,
         saldo_final, saldo_balancete, data_abertura, fonte)
on conflict do nothing;

-- ============================================================================
-- FIM DA FIXTURE
-- ============================================================================
-- Para o AMBIENTE DE USO (fora da transacao de teste), carregue com:
--   psql -U postgres -d postgres -v ON_ERROR_STOP=1 -f fixtures/ambiente_teste.sql
-- A fixture e' idempotente: pode recarregar sem duplicar nada.
-- ============================================================================
