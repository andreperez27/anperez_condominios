-- ============================================================================
-- TESTES DE SEGURANÇA — AUDITORIA HÍBRIDA (FASE 1.2)
-- ============================================================================
-- Trilha técnica por trigger (camada 1) + evento semântico por RPC
-- (camada 2) = correlação por transação (txid). Campos sensíveis/financeiros
-- ficam FORA da camada 1 (lista positiva por tabela).
--
-- IMPORTANTE (limitação declarada): a trilha técnica NÃO é proteção contra
-- administradores privilegiados do banco — é integridade no nível da
-- aplicação + auditabilidade.
-- ============================================================================

begin;
select extensions.plan(12);

set local role authenticated;
select public.test_set_usuario('auditor@condA.test');

-- ----------------------------------------------------------------------------
-- Ação semântica: classificar um lançamento
-- ----------------------------------------------------------------------------
select extensions.lives_ok(
    $fn$select public.fn_classificar_lancamento(
            public.test_id_lancamento('11111111-1111-1111-1111-111111111111', '1002'),
            public.test_id_rubrica('11111111-1111-1111-1111-111111111111', 'COTA_CONDOMINIAL'))$fn$,
    'classificar lancamento executa sem erro'
);

-- As contagens são filtradas por origem='rpc': as fixtures da bateria
-- também escrevem nas tabelas de negócio (origem='sistema').
select extensions.is(
    public.test_contar_trilha_rpc_tabela('lancamento_rubrica'),
    1::bigint,
    'camada 1: lancamento_rubrica registra a escrita da RPC'
);

select extensions.is(
    public.test_contar_trilha_rpc_tabela('lancamentos'),
    1::bigint,
    'camada 1: lancamentos registra a escrita da RPC'
);

select extensions.is(
    public.test_trilha_rpc_qualquer('lancamento_rubrica') ->> 'origem',
    'rpc',
    'camada 1: origem = rpc (GUC app.rpc_nome instrumentado)'
);

select extensions.is(
    public.test_trilha_rpc_qualquer('lancamento_rubrica') ->> 'rpc_nome',
    'fn_classificar_lancamento',
    'camada 1: rpc_nome = fn_classificar_lancamento'
);

select extensions.ok(
    public.test_correlacao_auditoria('classificar'),
    'camada 1 e camada 2 correlacionam pela MESMA transacao (txid)'
);

select extensions.is(
    public.test_trilha_rpc_qualquer('lancamentos') -> 'depois' ->> 'valor',
    null,
    'camada 1: depois NAO contem valor (lista positiva)'
);

select extensions.is(
    public.test_trilha_rpc_qualquer('lancamentos') -> 'depois' ->> 'historico',
    null,
    'camada 1: depois NAO contem historico (lista positiva)'
);

select extensions.is(
    public.test_trilha_rpc_qualquer('lancamentos') -> 'depois' ->> 'documento',
    null,
    'camada 1: depois NAO contem documento (lista positiva)'
);

-- ----------------------------------------------------------------------------
-- Rollback desfaz a mudança E a trilha (mesma transação)
-- ----------------------------------------------------------------------------
savepoint sp_trilha;

select public.fn_classificar_lancamento(
    public.test_id_lancamento('11111111-1111-1111-1111-111111111111', '1002'),
    public.test_id_rubrica('11111111-1111-1111-1111-111111111111', 'MULTAS'));

-- a segunda classificacao (mesmo lancamento) produz um UPDATE na trilha
select extensions.is(
    public.test_contar_trilha_rpc_tabela('lancamento_rubrica'),
    2::bigint,
    'segunda classificacao registrada na trilha'
);

rollback to savepoint sp_trilha;

select extensions.is(
    public.test_contar_trilha_rpc_tabela('lancamento_rubrica'),
    1::bigint,
    'rollback desfaz a trilha junto com a mudanca'
);

-- ----------------------------------------------------------------------------
-- Anti-recursão: 12 triggers, exatamente nas tabelas de negócio
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int
       from pg_trigger t
       join pg_class c on c.oid = t.tgrelid
       join pg_namespace n on n.oid = c.relnamespace
      where n.nspname = 'public'
        and t.tgname = 'trg_auditoria_tecnica'),
    12,
    'exatamente 12 triggers de auditoria tecnica (nenhuma em tabela de log)'
);

reset role;
select * from extensions.finish();
rollback;
