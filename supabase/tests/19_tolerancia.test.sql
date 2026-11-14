-- ============================================================================
-- TESTES DE SEGURANÇA — UNIDADE DA TOLERÂNCIA DE CONCILIAÇÃO (Fase 1.4, F2)
-- ============================================================================
-- O achado C-01 (auditoria de prontidão) provou que a coluna se chamava
-- `tolerancia_centavos` mas era comparada com valores MONETÁRIOS EM REAIS —
-- um erro por fator 100 no momento de configurar.
--
-- A Fase 1.4 padronizou a unidade em REAIS (`tolerancia_reais`). Este
-- arquivo TRAVA a semântica:
--
--   • dentro da tolerância            → conciliado
--   • EXATAMENTE no limite             → conciliado (a comparação é `<=`)
--   • fora da tolerância               → divergente (+ pendência)
--   • 10x fora                         → divergente
--   • tolerância zero                  → divergente
--   • tolerância grande                → conciliado (se não houver pendência)
--   • pendência ABERTA mantém divergente (a resolução humana é exigida)
--   • a coluna gravada é a nova        → unidade
--   • a política é DO condomínio       → isolamento
--
-- Dados usados (condomínio A, competência 2026-10):
--   BENF — extrato: créditos 50,00 | balancete: créditos 50,25 → diferença R$ 0,25
--   CC   — agregados batem; os ITENS não (COTA |1000-1003| = 3,00;
--          MULTAS |30-0| = 30,00) → permanece divergente mesmo com
--          tolerância de R$ 10,00
-- ============================================================================

begin;
select extensions.plan(12);

set local role authenticated;
select public.test_set_usuario('auditor@condA.test');

-- ----------------------------------------------------------------------------
-- FIXTURE: balancete do condomínio A (2026-10)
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

-- BENF: balancete com 50,25 contra 50,00 do extrato → diferença R$ 0,25
select public.test_criar_balancete_fixture(
    '11111111-1111-1111-1111-111111111111',
    public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10),
    2026, 10,
    public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'BENF'),
    50.25, 0, 50.25, 'TRANSFERENCIA_CONTAS_BENF', 'TRANSFERENCIA_CONTAS');

-- ----------------------------------------------------------------------------
-- T1 — DENTRO da tolerância: default R$ 0,50 > diferença R$ 0,25
-- ----------------------------------------------------------------------------
select extensions.is(
    (select c.status::text
       from public.fn_reconciliar_competencia(
           public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)) c
      where c.fundo_id = public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'BENF')),
    'conciliado',
    'T1 dentro da tolerancia (dif R$ 0,25 < R$ 0,50) fica conciliado'
);

-- ----------------------------------------------------------------------------
-- T2 — EXATAMENTE no limite: tolerância R$ 0,25 = diferença R$ 0,25
--      (a comparação é `<=`: o limite é INCLUSIVO)
-- ----------------------------------------------------------------------------
select public.test_set_tolerancia('11111111-1111-1111-1111-111111111111', 0.25);

select extensions.is(
    (select c.status::text
       from public.fn_reconciliar_competencia(
           public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)) c
      where c.fundo_id = public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'BENF')),
    'conciliado',
    'T2 exatamente no limite (dif R$ 0,25 = tol R$ 0,25) fica conciliado'
);

-- ----------------------------------------------------------------------------
-- T3 — FORA da tolerância: R$ 0,24 < diferença R$ 0,25 → divergente
-- ----------------------------------------------------------------------------
select public.test_set_tolerancia('11111111-1111-1111-1111-111111111111', 0.24);

select extensions.is(
    (select c.status::text
       from public.fn_reconciliar_competencia(
           public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)) c
      where c.fundo_id = public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'BENF')),
    'divergente',
    'T3 fora da tolerancia (dif R$ 0,25 > tol R$ 0,24) fica divergente'
);

-- ----------------------------------------------------------------------------
-- T4 — 10x FORA: tolerância R$ 0,02 → divergente
-- ----------------------------------------------------------------------------
select public.test_set_tolerancia('11111111-1111-1111-1111-111111111111', 0.02);

select extensions.is(
    (select c.status::text
       from public.fn_reconciliar_competencia(
           public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)) c
      where c.fundo_id = public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'BENF')),
    'divergente',
    'T4 10x fora da tolerancia (dif R$ 0,25 > tol R$ 0,02) fica divergente'
);

-- ----------------------------------------------------------------------------
-- T5 — tolerância ZERO: qualquer diferença é divergência
-- ----------------------------------------------------------------------------
select public.test_set_tolerancia('11111111-1111-1111-1111-111111111111', 0.00);

select extensions.is(
    (select c.status::text
       from public.fn_reconciliar_competencia(
           public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)) c
      where c.fundo_id = public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'BENF')),
    'divergente',
    'T5 tolerancia zero (dif R$ 0,25 > R$ 0,00) fica divergente'
);

-- ----------------------------------------------------------------------------
-- T6 — PENDÊNCIA ABERTA mantém DIVERGENTE, mesmo com tolerância que
--       aceitaria a diferença (a resolução humana é exigida — F-03)
-- ----------------------------------------------------------------------------
select public.test_set_tolerancia('11111111-1111-1111-1111-111111111111', 10.00);

select extensions.is(
    (select c.status::text
       from public.fn_reconciliar_competencia(
           public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)) c
      where c.fundo_id = public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'BENF')),
    'divergente',
    'T6 pendencia de divergencia ABERTA mantem o fundo divergente (resolucao humana exigida)'
);

-- ----------------------------------------------------------------------------
-- T7 — RESOLUÇÃO HUMANA (auditor) + nova avaliação → conciliado
--       (é a "nova avaliação após a resolução" do F-03)
-- ----------------------------------------------------------------------------
select public.fn_transicionar_pendencia(
    public.test_id_pendencia_divergencia(
        public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10),
        public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'BENF')),
    'resolvida'::public.status_pendencia,
    'Conferencia manual: divergencia de R$ 0,25 dentro da tolerancia do condominio.');

select extensions.is(
    (select c.status::text
       from public.fn_reconciliar_competencia(
           public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)) c
      where c.fundo_id = public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'BENF')),
    'conciliado',
    'T7 resolvida a pendencia e reavaliado, o BENF fica conciliado (tol R$ 10,00)'
);

-- ----------------------------------------------------------------------------
-- T8 — tolerância GRANDE não concilia o CC (item MULTAS dif R$ 30,00):
--       a tolerância vale para TODOS os itens e TODOS os fundos
-- ----------------------------------------------------------------------------
select extensions.is(
    (select c.status::text
       from public.fn_reconciliar_competencia(
           public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)) c
      where c.fundo_id = public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'CC')),
    'divergente',
    'T8 tolerancia grande (R$ 10,00) NAO concilia o CC (item MULTAS dif R$ 30,00)'
);

-- ----------------------------------------------------------------------------
-- T9 — UNIDADE: a coluna gravada é `tolerancia_reais` e vale em REAIS;
--       a coluna antiga (`tolerancia_centavos`) NÃO existe mais
-- ----------------------------------------------------------------------------
select public.test_set_tolerancia('11111111-1111-1111-1111-111111111111', 0.50);

select extensions.is(
    public.test_tolerancia_do_condominio('11111111-1111-1111-1111-111111111111'),
    0.50::numeric,
    'T9 a tolerancia gravada em reais e 0.50 (R$ 0,50)'
);

select extensions.is(
    (select count(*)::int
       from information_schema.columns
      where table_schema = 'public'
        and table_name = 'config_conciliacao'
        and column_name = 'tolerancia_centavos'),
    0,
    'T9 a coluna antiga (centavos) nao existe mais'
);

-- ----------------------------------------------------------------------------
-- T10 — ISOLAMENTO: a tolerância do condomínio B não afeta o A
--       (o histórico do A NUNCA registra a tolerância do B)
-- ----------------------------------------------------------------------------
select public.test_set_tolerancia('99999999-9999-9999-9999-999999999999', 99.00);
select public.test_set_tolerancia('11111111-1111-1111-1111-111111111111', 0.50);

select public.fn_reconciliar_competencia(
    public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10));

select extensions.is(
    (select count(*)::int
       from public.v_conciliacao_historico h
      where h.condominio_id = '11111111-1111-1111-1111-111111111111'
        and h.tolerancia = 99.00),
    0,
    'T10 a tolerancia do condominio B (R$ 99,00) nunca entra no historico do A'
);

-- ----------------------------------------------------------------------------
-- T11 — o histórico guarda a tolerância APLICADA em cada execução
--       (append-only: as execuções com tolerâncias diferentes ficam
--        registradas com o valor que cada uma usou)
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(distinct h.tolerancia) > 1
       from public.v_conciliacao_historico h
      where h.condominio_id = '11111111-1111-1111-1111-111111111111'),
    true,
    'T11 o historico registra a tolerancia aplicada em cada execucao (append-only)'
);

reset role;
select * from extensions.finish();
rollback;
