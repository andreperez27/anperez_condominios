-- ============================================================================
-- TESTES DE SEGURANÇA — SUPERFÍCIES DE LEITURA DA CONCILIAÇÃO (Fase 1.3D)
-- ============================================================================
-- As views `v_conciliacao_historico` e `v_pendencias` são a superfície de
-- leitura do módulo de Conciliação. Elas precisam:
--   • devolver o histórico e as pendências do condomínio do usuário;
--   • NÃO vazar o condomínio alheio;
--   • NÃO expor colunas de identificação (unidade, lançamento, documento);
--   • esconder `observacao`/`titulo`/`responsavel` do leitor (só papel
--     nominal), como já acontece em `v_conciliacao`;
--   • esconder as pendências do LEITOR (a policy da tabela nega);
--   • não ser lidas pelo `anon`.
-- ============================================================================

begin;
select extensions.plan(11);

-- ----------------------------------------------------------------------------
-- FIXTURE: balancete do condomínio A (2026-10) espelhando o extrato
-- ----------------------------------------------------------------------------
select public.test_criar_balancete_fixture(
    '11111111-1111-1111-1111-111111111111',
    public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10),
    2026, 10, public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'CC'),
    1000.00, 0, 1000.00, 'COTA_CONDOMINIAL', 'COTA_CONDOMINIAL');

select public.test_criar_balancete_fixture(
    '11111111-1111-1111-1111-111111111111',
    public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10),
    2026, 10, public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'CC'),
    30.00, 0, 30.00, 'MULTAS', 'MULTAS');

select public.test_criar_balancete_fixture(
    '11111111-1111-1111-1111-111111111111',
    public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10),
    2026, 10, public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'CC'),
    0, 50, -50.00, 'TRANSFERENCIA_CONTAS', 'TRANSFERENCIA_CONTAS');

select public.test_criar_balancete_fixture(
    '11111111-1111-1111-1111-111111111111',
    public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10),
    2026, 10, public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'BENF'),
    50.00, 0, 50.00, 'TRANSFERENCIA_CONTAS_BENF', 'TRANSFERENCIA_CONTAS');

-- a reconciliacao escreve o historico append-only
set local role authenticated;
select public.test_set_usuario('auditor@condA.test');

select public.fn_reconciliar_competencia(
    public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10));

-- ----------------------------------------------------------------------------
-- T1: o auditor do A ve o historico da conciliacao
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int from public.v_conciliacao_historico
      where condominio_id = public.test_cond_a()),
    public.test_contar_fundos('11111111-1111-1111-1111-111111111111')::int,
    'T1 o auditor ve o historico (uma linha por fundo da execucao)'
);

-- ----------------------------------------------------------------------------
-- T2: o historico traz os dois lados comparados e a tolerancia
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int from public.v_conciliacao_historico
      where condominio_id = public.test_cond_a()
        and creditos_extrato is not null
        and creditos_balancete is not null
        and tolerancia is not null),
    public.test_contar_fundos('11111111-1111-1111-1111-111111111111')::int,
    'T2 o historico traz os dois lados e a tolerancia aplicada'
);

-- ----------------------------------------------------------------------------
-- T3: o historico carrega a correlacao (txid)
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int from public.v_conciliacao_historico
      where condominio_id = public.test_cond_a() and txid is null),
    0,
    'T3 toda linha do historico carrega o txid'
);

-- ----------------------------------------------------------------------------
-- T4: o auditor ve as pendencias (com id)
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int from public.v_pendencias
      where condominio_id = public.test_cond_a()),
    public.test_contar_pendencias(public.test_cond_a())::int,
    'T4 o auditor ve as pendencias do proprio condominio'
);

-- ----------------------------------------------------------------------------
-- T5: o LEITOR nao ve pendencia nenhuma (a policy da tabela nega)
-- ----------------------------------------------------------------------------
select public.test_set_usuario('leitor@condA.test');

select extensions.is(
    (select count(*)::int from public.v_pendencias),
    0,
    'T5 o leitor nao ve pendencias'
);

-- ----------------------------------------------------------------------------
-- T6: o LEITOR ve o historico, mas SEM observacao nem responsavel
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int from public.v_conciliacao_historico
      where condominio_id = public.test_cond_a()),
    public.test_contar_fundos('11111111-1111-1111-1111-111111111111')::int,
    'T6 o leitor ve o historico do proprio condominio'
);

select extensions.is(
    (select count(*)::int from public.v_conciliacao_historico
      where condominio_id = public.test_cond_a()
        and (observacao is not null or responsavel is not null)),
    0,
    'T7 o leitor nao ve observacao nem responsavel do historico'
);

-- ----------------------------------------------------------------------------
-- T8: ISOLAMENTO — o leitor do B nao ve o historico do A
-- ----------------------------------------------------------------------------
select public.test_set_usuario('leitor@condB.test');

select extensions.is(
    (select count(*)::int from public.v_conciliacao_historico
      where condominio_id = public.test_cond_a()),
    0,
    'T8 o leitor do B nao ve o historico do condominio A'
);

select extensions.is(
    (select count(*)::int from public.v_pendencias
      where condominio_id = public.test_cond_a()),
    0,
    'T9 o leitor do B nao ve as pendencias do condominio A'
);

reset role;

-- ----------------------------------------------------------------------------
-- T10: nenhuma coluna de identificacao nas duas views
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int
       from information_schema.columns
      where table_schema = 'public'
        and table_name in ('v_conciliacao_historico', 'v_pendencias')
        and column_name in ('unidade_id', 'unidade_numero', 'numero', 'documento_id',
                            'lancamento_id', 'duplicata_id', 'importacao_id',
                            'staging_referencia', 'descricao', 'hash_sha256',
                            'caminho_relativo')),
    0,
    'T10 as views nao expoem coluna de identificacao'
);

-- ----------------------------------------------------------------------------
-- T11: o anon nao le nenhuma das duas views
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int
       from pg_class c
      where c.oid in ('public.v_conciliacao_historico'::regclass,
                       'public.v_pendencias'::regclass)
        and (has_table_privilege('anon', c.oid, 'SELECT')
          or has_table_privilege('public', c.oid, 'SELECT'))),
    0,
    'T11 nem o anon nem o PUBLIC leem as views'
);

reset role;
select * from extensions.finish();
rollback;
