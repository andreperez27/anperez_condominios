-- ============================================================================
-- TESTES DE SEGURANÇA — T-WINDOW-1..5: FECHA DA JANELA DE EXECUTE DE PUBLIC
-- ============================================================================
-- Prova que, após a migration 02450, nenhuma função nova em `public` nasce
-- executável por PUBLIC — e que as permissões legítimas continuam de pé.
-- ============================================================================

begin;
select extensions.plan(7);

-- ----------------------------------------------------------------------------
-- T-WINDOW-1 — NENHUMA função de produção é executável por PUBLIC
-- ----------------------------------------------------------------------------
-- ACHADO (medido em 13/11/2026): o `ALTER DEFAULT PRIVILEGES ... REVOKE
-- EXECUTE ON FUNCTIONS FROM PUBLIC` NÃO remove o EXECUTE de PUBLIC — o
-- default ACL é MESCLADO com o default EMBUTIDO (que para funções é
-- `owner + PUBLIC`). A garantia real é o REVOKE EXPLÍCITO por função
-- (exigido pelo auditor estático) — e é ela que este teste mede.
select extensions.is(
    (select count(*)::int
       from pg_proc p
       join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public'
        and p.prokind = 'f'
        and p.proname not like 'test\_%'
        and has_function_privilege('public', p.oid, 'EXECUTE')),
    0,
    'T-WINDOW-1 nenhuma funcao de producao e executavel por PUBLIC'
);

-- T-WINDOW-5 — toda função de produção tem ACL EXPLICITA (proacl não nulo):
-- a garantia não depende do default privileges
select extensions.is(
    (select count(*)::int
       from pg_proc p
       join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public'
        and p.prokind = 'f'
        and p.proname not like 'test\_%'
        and p.proacl is null),
    0,
    'T-WINDOW-5 toda funcao de producao tem ACL explicita (revoke por funcao)'
);

-- ----------------------------------------------------------------------------
-- T-WINDOW-2 — nenhuma função de produção é executável pelo anon
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int
       from pg_proc p
       join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public'
        and p.prokind = 'f'
        and p.proname not like 'test\_%'
        and has_function_privilege('anon', p.oid, 'EXECUTE')),
    0,
    'T-WINDOW-2 anon nao executa nenhuma funcao de producao'
);

-- ----------------------------------------------------------------------------
-- T-WINDOW-3 — authenticated executa as 21 RPCs e as 6 helpers de policy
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
    'T-WINDOW-3 authenticated executa as 16 RPCs'
);

select extensions.is(
    (select count(*)::int
       from pg_proc p
       join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public'
        and p.prokind = 'f'
        and p.proname in (
            'fn_condominios_do_usuario', 'fn_e_membro', 'fn_papeis_do_usuario',
            'fn_acessa_condominio', 'fn_anexo_acessivel', 'fn_usuario_atual')
        and has_function_privilege('authenticated', p.oid, 'EXECUTE')),
    6,
    'T-WINDOW-3b authenticated executa as 6 helpers de policy'
);

-- ----------------------------------------------------------------------------
-- T-WINDOW-4 — nenhuma função referenciada numa policy é executável pelo anon
-- ----------------------------------------------------------------------------
select extensions.ok(
    not exists (
        select 1
          from unnest(array[
              'public.fn_condominios_do_usuario()',
              'public.fn_e_membro(uuid, public.papel_membro)',
              'public.fn_papeis_do_usuario(uuid)',
              'public.fn_acessa_condominio(uuid)',
              'public.fn_anexo_acessivel(text)',
              'public.fn_usuario_atual()']) as f(assinatura)
         where has_function_privilege('anon', f.assinatura::regprocedure, 'EXECUTE')),
    'T-WINDOW-4 nenhuma funcao de policy e executavel pelo anon'
);

-- ----------------------------------------------------------------------------
-- T-WINDOW-4b — toda função referenciada numa policy é executável por
--               authenticated (rede que fecha o gap "T42 não cobre pg_proc")
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int
       from unnest(array[
            'public.fn_condominios_do_usuario()',
            'public.fn_e_membro(uuid, public.papel_membro)',
            'public.fn_papeis_do_usuario(uuid)',
            'public.fn_acessa_condominio(uuid)',
            'public.fn_anexo_acessivel(text)']) as f(assinatura)
      where has_function_privilege('authenticated', f.assinatura::regprocedure, 'EXECUTE')),
    5,
    'T-WINDOW-4b authenticated executa as helpers usadas em policies'
);

select * from extensions.finish();
rollback;
