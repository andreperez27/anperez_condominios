-- ============================================================================
-- TESTES DE SEGURANÇA — PURGA DO LOG DE ACESSO (FASE 1.2)
-- ============================================================================
-- CONTRATO NOVO de fn_purgar_acesso_log:
--   • p_condominio_id OBRIGATÓRIO (NULL → 42501; nunca apaga tudo por omissão)
--   • apaga SÓ as linhas do condomínio, com a retenção DELE
--   • registra a execução em acesso_log (depois do DELETE)
--   • purga global em função separada (postgres), condomínio a condomínio,
--     com a retenção individual de cada um
-- ============================================================================

begin;
select extensions.plan(8);

-- Fixture: A tem 2 linhas (13 e 5 meses); B tem 1 linha (13 meses)
select public.test_criar_acesso_log(
    '11111111-1111-1111-1111-111111111111',
    now() - interval '13 months',
    'teste_purga');
select public.test_criar_acesso_log(
    '11111111-1111-1111-1111-111111111111',
    now() - interval '5 months',
    'teste_purga');
select public.test_criar_acesso_log(
    '99999999-9999-9999-9999-999999999999',
    now() - interval '13 months',
    'teste_purga');

-- B com retenção de 1 mês (a menor); A mantém o padrão de 12 meses
select public.test_set_retencao('99999999-9999-9999-9999-999999999999', 1);

-- ----------------------------------------------------------------------------
-- 1. NULL → 42501 (nunca purga tudo por omissão)
-- ----------------------------------------------------------------------------
select extensions.throws_ok(
    $fn$select public.fn_purgar_acesso_log(null)$fn$,
    '42501', null,
    'purga com condomínio NULL é recusada'
);

-- ----------------------------------------------------------------------------
-- 2. Sanidade: as 3 linhas de fixture existem
-- ----------------------------------------------------------------------------
select extensions.is(
    public.test_contar_acesso_log_dest(
        '11111111-1111-1111-1111-111111111111', 'teste_purga'),
    2::bigint,
    'fixture: A tem 2 linhas'
);

-- ----------------------------------------------------------------------------
-- 3. Purga do A apaga só a de 13 meses (retenção default 12)
-- ----------------------------------------------------------------------------
select extensions.is(
    public.fn_purgar_acesso_log('11111111-1111-1111-1111-111111111111'),
    1::bigint,
    'purga do A remove 1 linha (a de 13 meses)'
);

select extensions.is(
    public.test_contar_acesso_log_dest(
        '11111111-1111-1111-1111-111111111111', 'teste_purga'),
    1::bigint,
    'A mantém a linha de 5 meses'
);

-- ----------------------------------------------------------------------------
-- 4. O B não é afetado pela purga do A
-- ----------------------------------------------------------------------------
select extensions.is(
    public.test_contar_acesso_log_dest(
        '99999999-9999-9999-9999-999999999999', 'teste_purga'),
    1::bigint,
    'B não perde linhas na purga do A'
);

-- ----------------------------------------------------------------------------
-- 5. A execução fica registrada (depois do DELETE)
-- ----------------------------------------------------------------------------
select extensions.is(
    public.test_contar_acesso_log_dest(
        '11111111-1111-1111-1111-111111111111', 'fn_purgar_acesso_log'),
    1::bigint,
    'purga registra o evento em acesso_log'
);

-- ----------------------------------------------------------------------------
-- 6. Purga GLOBAL respeita a retenção individual de cada condomínio:
--    o B (1 mês) zera; o A (12 meses) mantém a linha de 5 meses
-- ----------------------------------------------------------------------------
select public.fn_purgar_acesso_log_global();

select extensions.is(
    public.test_contar_acesso_log_dest(
        '99999999-9999-9999-9999-999999999999', 'teste_purga'),
    0::bigint,
    'purga global: B com retenção de 1 mês apaga a linha de 13 meses'
);

select extensions.is(
    public.test_contar_acesso_log_dest(
        '11111111-1111-1111-1111-111111111111', 'teste_purga'),
    1::bigint,
    'purga global: A com retenção de 12 meses mantém a linha de 5 meses'
);

select * from extensions.finish();
rollback;
