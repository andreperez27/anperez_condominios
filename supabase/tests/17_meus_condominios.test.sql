-- ============================================================================
-- TESTES DE SEGURANÇA — VISÃO DOS CONDOMÍNIOS DO USUÁRIO (Fase 1.3)
-- ============================================================================
-- A view `v_meus_condominios` é a superfície que o frontend usa para o
-- seletor de condomínio. Ela precisa:
--   • devolver SOMENTE o condomínio do próprio usuário (isolamento);
--   • devolver o NOME (o `fn_condominios_do_usuario` só devolve o uuid);
--   • não devolver nada para usuário sem vínculo;
--   • não ser lida pelo `anon` nem pelo `PUBLIC`;
--   • ter `security_barrier` (filtro de tenant dentro da view).
-- ============================================================================

begin;
select extensions.plan(8);

-- ----------------------------------------------------------------------------
-- T1: o auditor do A vê o condomínio A, com nome
-- ----------------------------------------------------------------------------
set local role authenticated;
select public.test_set_usuario('auditor@condA.test');

select extensions.is(
    (select count(*)::int from public.v_meus_condominios
      where condominio_id = public.test_cond_a()),
    1,
    'T1 o auditor do A ve o proprio condominio'
);

-- ----------------------------------------------------------------------------
-- T2: o nome vem preenchido
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int from public.v_meus_condominios
      where condominio_id = public.test_cond_a()
        and nome is not null
        and length(nome) > 0),
    1,
    'T2 o condominio vem com o nome preenchido'
);

-- ----------------------------------------------------------------------------
-- T3: isolamento — o auditor do A NÃO vê o condomínio B
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int from public.v_meus_condominios
      where condominio_id = public.test_cond_b()),
    0,
    'T3 o auditor do A nao ve o condominio B'
);

-- ----------------------------------------------------------------------------
-- T4: o leitor do B vê o B (e só o B)
-- ----------------------------------------------------------------------------
select public.test_set_usuario('leitor@condB.test');

select extensions.is(
    (select count(*)::int from public.v_meus_condominios
      where condominio_id = public.test_cond_b()),
    1,
    'T4 o leitor do B ve o proprio condominio'
);

select extensions.is(
    (select count(*)::int from public.v_meus_condominios
      where condominio_id = public.test_cond_a()),
    0,
    'T5 o leitor do B nao ve o condominio A'
);

-- ----------------------------------------------------------------------------
-- T6: usuário SEM vínculo não vê condomínio nenhum
-- ----------------------------------------------------------------------------
select public.test_set_usuario('sempapel@test.test');

select extensions.is(
    (select count(*)::int from public.v_meus_condominios),
    0,
    'T6 usuario sem vinculo nao ve nenhum condominio'
);

reset role;

-- ----------------------------------------------------------------------------
-- T7: o anon e o PUBLIC não leem a view
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int
       from pg_class c
      where c.oid = 'public.v_meus_condominios'::regclass
        and (has_table_privilege('anon', c.oid, 'SELECT')
          or has_table_privilege('public', c.oid, 'SELECT'))),
    0,
    'T7 nem o anon nem o PUBLIC leem a view'
);

-- ----------------------------------------------------------------------------
-- T8: a view tem security_barrier e o grant do authenticated existe
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int
       from pg_class c
      where c.oid = 'public.v_meus_condominios'::regclass
        and (c.reloptions::text like '%security_barrier=true%')
        and has_table_privilege('authenticated', c.oid, 'SELECT')),
    1,
    'T8 a view tem security_barrier e o authenticated pode ler'
);

reset role;
select * from extensions.finish();
rollback;
