-- ============================================================================
-- TESTES DE SEGURANÇA — INTEGRIDADE DE TENANT NAS RPCs (FASE 1.2)
-- ============================================================================
-- Garante que fn_aprovar_staging (e as rotas corrigidas na Fase 1.2) nunca
-- toquem em linhas fora do escopo da aprovação, nem escrevam no tenant
-- errado.
--
-- Pré-condição: o runner executa, antes deste arquivo, test_limpar_dados()
-- + test_criar_fixture_cond_b() + test_criar_lancamentos_fixture() +
-- test_criar_fixture_matriz().
-- ============================================================================

begin;
select extensions.plan(15);

-- ----------------------------------------------------------------------------
-- Staging da execução A: 2 linhas elegíveis, 1 desnormalizado (B), 1
-- rejeitado, 1 duplicata por tupla (outra ocorrência) e 1 para o teste de
-- rollback — via helpers (o importador de produção ainda não existe).
-- ----------------------------------------------------------------------------
select public.test_criar_staging_lancamento(
    public.test_id_importacao('ficticio-2026-10'),
    '11111111-1111-1111-1111-111111111111',
    901, 100.00, '1002', 'RC.CTA1 RB.LOTE', 'DOC.LOTE1');

select public.test_criar_staging_lancamento(
    public.test_id_importacao('ficticio-2026-10'),
    '11111111-1111-1111-1111-111111111111',
    902, 101.00, '1098', 'RC.CTA2 RB.LOTE', 'DOC.LOTE2');

-- Staging de condomínio DESNORMALIZADO como B, mas ligado à importação do A
-- (o tenant do lançamento tem de ser o DA FONTE, nunca este).
select public.test_criar_staging_lancamento(
    public.test_id_importacao('ficticio-2026-10'),
    '99999999-9999-9999-9999-999999999999',
    903, 102.00, '1002', 'RC.CTA3 RB.LOTE', 'DOC.LOTE3');

-- Staging REJEITADO (não elegível)
select public.test_criar_staging_lancamento(
    public.test_id_importacao('ficticio-2026-10'),
    '11111111-1111-1111-1111-111111111111',
    904, 103.00, '1002', 'RC.CTA4 RB.REJEITADO', 'DOC.LOTE4',
    null, 'rejeitado', 1);

-- Staging com a mesma TUPLA do id 901 mas outra ocorrência — duplicata real
select public.test_criar_staging_lancamento(
    public.test_id_importacao('ficticio-2026-10'),
    '11111111-1111-1111-1111-111111111111',
    905, 100.00, '1002', 'RC.CTA1 RB.LOTE', 'DOC.LOTE1',
    null, 'novo', 2);

-- Staging fresco exclusivo do teste de ROLLBACK (906)
select public.test_criar_staging_lancamento(
    public.test_id_importacao('ficticio-2026-10'),
    '11111111-1111-1111-1111-111111111111',
    906, 104.00, '1002', 'RC.CTA6 RB.ROLLBACK', 'DOC.ROLLBACK');

-- ----------------------------------------------------------------------------
-- Auditor do condomínio A
-- ----------------------------------------------------------------------------
set local role authenticated;
select public.test_set_usuario('auditor@condA.test');

-- T61: aprovação do lote elegível (901, 902, 905) cria 3 lançamentos
select extensions.is(
    (select lancamentos_criados
       from public.fn_aprovar_staging(
           public.test_id_importacao('ficticio-2026-10'),
           array[
               public.test_id_staging(public.test_id_importacao('ficticio-2026-10'), 901),
               public.test_id_staging(public.test_id_importacao('ficticio-2026-10'), 902),
               public.test_id_staging(public.test_id_importacao('ficticio-2026-10'), 905)],
           '{}'::jsonb)),
    3,
    'T61 aprovacao do lote cria 3 lancamentos'
);

-- T62: os 3 lançamentos ficaram no condomínio A (nunca no tenant do staging)
select extensions.is(
    public.test_contar_lancamentos(
        '11111111-1111-1111-1111-111111111111',
        public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)),
    17::bigint,
    'T62 condominio A ganhou 3 lancamentos (14 da fixture + 3)'
);

-- T63: a competência usada é a DA FONTE (a do condomínio A)
select extensions.is(
    public.test_contar_lancamentos_lote(
        '11111111-1111-1111-1111-111111111111',
        array[901, 902, 905]),
    3::bigint,
    'T63 lancamentos na competencia da fonte'
);

-- T64: o staging desnormalizado 903 (condominio do staging = B) ainda
--      não foi aprovado → nenhum lançamento dele
select extensions.is(
    public.test_contar_lancamentos_lote(
        '11111111-1111-1111-1111-111111111111',
        array[903]),
    0::bigint,
    'T64 staging 903 (condominio do staging = B) NAO virou lancamento antes da aprovacao'
);

-- T64b: aprovar o 903 (staging desnormalizado B ligado à fonte do A) →
--        o lançamento nasce no tenant DA FONTE (A)
select extensions.is(
    (select lancamentos_criados
       from public.fn_aprovar_staging(
           public.test_id_importacao('ficticio-2026-10'),
           array[public.test_id_staging(public.test_id_importacao('ficticio-2026-10'), 903)],
           '{}'::jsonb)),
    1,
    'T64b staging desnormalizado B aprovado virou 1 lancamento'
);

select extensions.is(
    public.test_contar_lancamentos_lote(
        '11111111-1111-1111-1111-111111111111',
        array[903]),
    1::bigint,
    'T64c o lancamento do staging desnormalizado B nasceu no condominio A (tenant da FONTE)'
);

-- T65: re-aprovação com os MESMOS ids é idempotente — 0 criados, 3 atualizados
select extensions.is(
    (select lancamentos_criados
       from public.fn_aprovar_staging(
           public.test_id_importacao('ficticio-2026-10'),
           array[
               public.test_id_staging(public.test_id_importacao('ficticio-2026-10'), 901),
               public.test_id_staging(public.test_id_importacao('ficticio-2026-10'), 902),
               public.test_id_staging(public.test_id_importacao('ficticio-2026-10'), 905)],
           '{}'::jsonb)),
    0,
    'T65 re-aprovacao nao duplica (0 criados)'
);

select extensions.is(
    (select lancamentos_atualizados
       from public.fn_aprovar_staging(
           public.test_id_importacao('ficticio-2026-10'),
           array[
               public.test_id_staging(public.test_id_importacao('ficticio-2026-10'), 901),
               public.test_id_staging(public.test_id_importacao('ficticio-2026-10'), 902),
               public.test_id_staging(public.test_id_importacao('ficticio-2026-10'), 905)],
           '{}'::jsonb)),
    0,
    'T65b re-aprovacao de lote ja aprovado e no-op total (0 atualizados)'
);

select extensions.is(
    public.test_contar_lancamentos(
        '11111111-1111-1111-1111-111111111111',
        public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)),
    18::bigint,
    'T65c re-aprovacao nao alterou a contagem de lancamentos (14 da fixture + 4 aprovados)'
);

-- T66: staging REJEITADO não é aprovado silenciosamente (criados = 0)
select extensions.is(
    (select lancamentos_criados
       from public.fn_aprovar_staging(
           public.test_id_importacao('ficticio-2026-10'),
           array[public.test_id_staging(public.test_id_importacao('ficticio-2026-10'), 904)],
           '{}'::jsonb)),
    0,
    'T66 staging 904 (rejeitado) nao e aprovado'
);

-- T67: rollback integral — lista com 1 id válido + 1 id ALHEIO → 42501 e
--      NENHUM lançamento criado por esta chamada
select extensions.throws_ok(
    $fn$select public.fn_aprovar_staging(
            public.test_id_importacao('ficticio-2026-10'),
            array[
                public.test_id_staging(public.test_id_importacao('ficticio-2026-10'), 906),
                gen_random_uuid()],
            '{}'::jsonb)$fn$,
    '42501', null,
    'T67 id alheio recusa a chamada inteira'
);

-- T68: ... e o staging 906 continua 'novo' (nada foi aprovado pela chamada abortada)
select extensions.is(
    public.test_status_staging(public.test_id_importacao('ficticio-2026-10'), 906),
    'novo',
    'T68 staging intacto apos rollback'
);

-- T69: o par de duplicatas candidatas (901 x 905, mesma tupla) é canônico
select extensions.is(
    public.test_duplicatas_nao_canonicas(),
    0::bigint,
    'T69 nenhuma duplicata com par nao canonico'
);

-- T70: constraint de par canônico existe
select extensions.ok(
    exists (select 1 from pg_constraint where conname = 'duplicatas_par_canonico'),
    'T70 constraint duplicatas_par_canonico presente'
);

-- T71: o auditor do B NÃO aprova a importação do A
set local role authenticated;
select public.test_set_usuario('auditor@condB.test');

select extensions.throws_ok(
    $fn$select public.fn_aprovar_staging(
            public.test_id_importacao('ficticio-2026-10'),
            array[public.test_id_staging(public.test_id_importacao('ficticio-2026-10'), 901)],
            '{}'::jsonb)$fn$,
    '42501', null,
    'T71 auditor do B nao aprova importacao do A'
);

reset role;

select * from extensions.finish();
rollback;
