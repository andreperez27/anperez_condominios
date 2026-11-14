-- ============================================================================
-- TESTES DE SEGURANÇA — CONCILIAÇÃO COM ESTADOS PRECISOS (FASE 1.2)
-- ============================================================================
-- Garante a semântica dos 4 status, a tolerância DO CONDOMÍNIO, o histórico
-- append-only e a regra do erro compensado (item > fundo). Fundo com
-- pendência de divergência ABERTA nunca é promovido a conciliado.
--
-- Dados do condomínio A:
--   CC   — extrato: créditos 1030, débitos 50
--            (10 cota x 100 = 1000; 2 multas = 30; TRF debito 50)
--   BENF — extrato: créditos 50; balancete TRANSF 50,25 (dif 0,25)
--   RESERVA (criado aqui) — sem movimentação nenhuma
-- ============================================================================

begin;
select extensions.plan(14);

set local role authenticated;
select public.test_set_usuario('auditor@condA.test');

-- ----------------------------------------------------------------------------
-- ETAPA 1 — sem fonte de balancete: todos os fundos ficam sem_fonte.
--   (cada chamada de fn_reconciliar_competencia grava 1 linha de histórico
--    por fundo: 2 fundos → 2 linhas por chamada)
-- ----------------------------------------------------------------------------
select extensions.is(
    (select c.status::text
       from public.fn_reconciliar_competencia(
           public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)) c
      where fundo_id = public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'CC')),
    'sem_fonte',
    'ETAPA 1: CC sem balancete fica sem_fonte'
);

select extensions.is(
    (select c.status::text
       from public.fn_reconciliar_competencia(
           public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)) c
      where fundo_id = public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'BENF')),
    'sem_fonte',
    'ETAPA 1: BENF sem balancete fica sem_fonte'
);

select extensions.is(
    public.test_contar_historico(
        public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)),
    public.test_contar_fundos('11111111-1111-1111-1111-111111111111') * 2,
    'ETAPA 1: historico append-only acumula 1 linha por fundo por execucao'
);

-- ----------------------------------------------------------------------------
-- ETAPA 2 — balancete presente: erro compensado (agregação ok, itens falham)
--   CC   — COTA 1030/saldo 1003, MULTAS 0/0, TRANSF 0/50 saldo -50
--          agregados: cred 1030 x 1030 (dif 0), deb 50 x 50 (dif 0)
--          itens: COTA |1000-1003| = 3 > tol; MULTAS |30-0| = 30 > tol
--   BENF — TRANSF 50/50 saldo 50 (tudo dentro da tolerância)
-- ----------------------------------------------------------------------------
select public.test_criar_balancete_fixture(
    '11111111-1111-1111-1111-111111111111',
    public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10),
    2026, 10,
    public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'CC'),
    1030, 0, 1003, 'COTA_CONDOMINIAL', 'COTA_CONDOMINIAL');

select public.test_criar_balancete_fixture(
    '11111111-1111-1111-1111-111111111111',
    public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10),
    2026, 10,
    public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'CC'),
    0, 0, 0, 'MULTAS', 'MULTAS');

select public.test_criar_balancete_fixture(
    '11111111-1111-1111-1111-111111111111',
    public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10),
    2026, 10,
    public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'CC'),
    0, 50, -50, 'TRANSFERENCIA_CONTAS', 'TRANSFERENCIA_CONTAS');

select public.test_criar_balancete_fixture(
    '11111111-1111-1111-1111-111111111111',
    public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10),
    2026, 10,
    public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'BENF'),
    50.25, 0, 50.25, 'TRANSFERENCIA_CONTAS_BENF', 'TRANSFERENCIA_CONTAS');

select extensions.is(
    (select c.status::text
       from public.fn_reconciliar_competencia(
           public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)) c
      where fundo_id = public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'CC')),
    'divergente',
    'ETAPA 2: CC com erro compensado fica divergente (item > fundo)'
);

select extensions.is(
    (select c.status::text
       from public.fn_reconciliar_competencia(
           public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)) c
      where fundo_id = public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'BENF')),
    'conciliado',
    'ETAPA 2: BENF dentro da tolerancia fica conciliado'
);

select extensions.is(
    public.test_contar_pendencias_divergencia(
        public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10),
        public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'CC')),
    1::bigint,
    'ETAPA 2: divergencia gera UMA pendencia para o CC'
);

select extensions.ok(
    not public.test_competencia_promovida(
        public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)),
    'ETAPA 2: competencia NAO e promovida a conciliado com CC divergente'
);

select extensions.is(
    public.test_contar_historico(
        public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)),
    public.test_contar_fundos('11111111-1111-1111-1111-111111111111') * 4,
    'ETAPA 2: historico append-only acumula (4 chamadas × fundos)'
);

-- ----------------------------------------------------------------------------
-- ETAPA 3 — reprocessamento: não duplica pendência; competência não sobe
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int
       from public.fn_reconciliar_competencia(
           public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10))),
    public.test_contar_fundos('11111111-1111-1111-1111-111111111111')::int,
    'ETAPA 3: reprocessamento devolve 1 linha por fundo'
);

select extensions.is(
    public.test_contar_pendencias_divergencia(
        public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)),
    1::bigint,
    'ETAPA 3: reprocessamento NAO duplica a pendencia de divergencia'
);

-- ----------------------------------------------------------------------------
-- ETAPA 4 — tolerância DO CONDOMÍNIO: com 0,20 a diferença de BENF (0,25)
--           passa a divergir; antes, com 0,50, conciliava.
-- ----------------------------------------------------------------------------
select public.test_set_tolerancia('11111111-1111-1111-1111-111111111111', 0.20);

select extensions.is(
    (select c.status::text
       from public.fn_reconciliar_competencia(
           public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)) c
      where fundo_id = public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'BENF')),
    'divergente',
    'ETAPA 4: BENF diverge com tolerancia 0,20 (a fonte segue a politica do condominio)'
);

select extensions.is(
    public.test_contar_pendencias_divergencia(
        public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)),
    2::bigint,
    'ETAPA 4: pendencias de divergencia abertas = 2 (CC e BENF)'
);

-- ----------------------------------------------------------------------------
-- ETAPA 5 — fundo sem movimentação em NENHUMA fonte fica nao_aplicavel
-- ----------------------------------------------------------------------------
select public.test_criar_fundo_vazio(
    '11111111-1111-1111-1111-111111111111',
    'RESERVA', 'FUNDO DE RESERVA');

select extensions.is(
    (select c.status::text
       from public.fn_reconciliar_competencia(
           public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)) c
      where fundo_id = public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'RESERVA')),
    'nao_aplicavel',
    'ETAPA 5: RESERVA sem movimentacao fica nao_aplicavel'
);

-- ----------------------------------------------------------------------------
-- ETAPA 5b — o registro da fonte comparada fica gravado na conciliação
-- ----------------------------------------------------------------------------
select extensions.ok(
    public.test_conciliacao_com_fontes(
        public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)),
    'ETAPA 5b: conciliacao registra as DUAS fontes comparadas'
);

reset role;

select * from extensions.finish();
rollback;
