-- ============================================================================
-- TESTES DE SEGURANÇA — PRIVILÉGIOS DO app_owner (FASE 1.2)
-- ============================================================================
-- D4 (granularidade_ordem), D5 (CREATE permanente), N9 (owners), D7
-- (importador sem privilégio antecipado).
-- ============================================================================

begin;
select extensions.plan(11);

-- ----------------------------------------------------------------------------
-- D5: app_owner NÃO tem CREATE permanente no schema public
-- ----------------------------------------------------------------------------
select extensions.is(
    has_schema_privilege('app_owner', 'public', 'CREATE'),
    false,
    'D5 app_owner sem CREATE permanente no schema public'
);

-- ----------------------------------------------------------------------------
-- D4: granularidade_ordem — grant de authenticated removido
-- ----------------------------------------------------------------------------
select extensions.is(
    has_table_privilege('authenticated', 'public.granularidade_ordem', 'SELECT'),
    false,
    'D4 authenticated sem SELECT em granularidade_ordem'
);

select extensions.is(
    public.test_lista_tem('granularidade_ordem'),
    false,
    'D4 granularidade_ordem fora da lista permitida'
);

-- ----------------------------------------------------------------------------
-- N9: as funções utilitárias passaram para o app_owner
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int
       from pg_proc p
       join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public'
        and p.proname in (
            'fn_usuario_atual', 'fn_log_escrita',
            'fn_purgar_acesso_log', 'fn_purgar_acesso_log_global',
            'fn_revogar_tabelas_publicas', 'fn_revogar_sequencias_publicas',
            'fn_revogar_funcoes_publicas', 'fn_revogar_objetos_futuros')
        and pg_get_userbyid(p.proowner) = 'app_owner'),
    8,
    'N9 as 8 funcoes utilitarias tem owner app_owner'
);

-- ----------------------------------------------------------------------------
-- ACL da purga: authenticated NÃO executa; postgres executa
-- ----------------------------------------------------------------------------
select extensions.is(
    has_function_privilege('authenticated',
        'public.fn_purgar_acesso_log(uuid)', 'EXECUTE'),
    false,
    'purga do log: authenticated NAO executa'
);

select extensions.is(
    has_function_privilege('postgres',
        'public.fn_purgar_acesso_log(uuid)', 'EXECUTE'),
    true,
    'purga do log: postgres executa (manutencao)'
);

select extensions.is(
    has_function_privilege('authenticated',
        'public.fn_purgar_acesso_log_global()', 'EXECUTE'),
    false,
    'purga global: authenticated NAO executa'
);

-- ----------------------------------------------------------------------------
-- D7: app_importador NÃO tem privilégio em NENHUMA tabela public
--     (papel NOLOGIN, sem grants — RPCs de produção não escrevem nele)
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int
       from pg_class c
       join pg_namespace n on n.oid = c.relnamespace
      where n.nspname = 'public'
        and c.relkind in ('r', 'v', 'm', 'f', 'S')
        and (has_table_privilege('app_importador', c.oid, 'SELECT')
          or has_table_privilege('app_importador', c.oid, 'INSERT')
          or has_table_privilege('app_importador', c.oid, 'UPDATE')
          or has_table_privilege('app_importador', c.oid, 'DELETE'))),
    0,
    'D7 app_importador sem NENHUM privilegio de tabela/view no schema public'
);

select extensions.is(
    (select count(*)::int
       from pg_policies
      where roles::text like '%app_importador%'),
    0,
    'D7 app_importador sem policy para ele'
);

-- ----------------------------------------------------------------------------
-- Regressão: authenticated continua executando as 16 RPCs
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int
       from pg_proc p
       join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public'
        and p.prokind = 'f'
        and p.proname in (
            'fn_resumo', 'fn_lancamentos', 'fn_aprovar_staging',
            'fn_classificar_lancamento', 'fn_decidir_duplicata',
            'fn_confirmar_transferencia', 'fn_reconciliar_competencia',
            'fn_contestar_lancamento', 'fn_responder_contestacao',
            'fn_liberar_anexo_para_leitor', 'fn_anexo_acessivel',
            'fn_gerar_url_anexo', 'fn_registrar_pendencia',
            'fn_atualizar_visibilidade', 'fn_auditoria_log', 'fn_acesso_log')
        and has_function_privilege('authenticated', p.oid, 'EXECUTE')),
    16,
    'authenticated continua executando as 16 RPCs'
);

-- ----------------------------------------------------------------------------
-- Regressão: app_owner continua dono das 20 funções de produção originais
--            (16 RPCs + fn_acessa_condominio + fn_condominios_do_usuario
--             + fn_e_membro + fn_papeis_do_usuario)
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int
       from pg_proc p
       join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public'
        and p.prokind = 'f'
        and p.proname in (
            'fn_resumo', 'fn_lancamentos', 'fn_aprovar_staging',
            'fn_classificar_lancamento', 'fn_decidir_duplicata',
            'fn_confirmar_transferencia', 'fn_reconciliar_competencia',
            'fn_contestar_lancamento', 'fn_responder_contestacao',
            'fn_liberar_anexo_para_leitor', 'fn_anexo_acessivel',
            'fn_gerar_url_anexo', 'fn_registrar_pendencia',
            'fn_atualizar_visibilidade', 'fn_auditoria_log', 'fn_acesso_log',
            'fn_acessa_condominio', 'fn_condominios_do_usuario',
            'fn_e_membro', 'fn_papeis_do_usuario')
        and pg_get_userbyid(p.proowner) = 'app_owner'),
    20,
    'app_owner continua dono das 20 funcoes de producao'
);

select * from extensions.finish();
rollback;
