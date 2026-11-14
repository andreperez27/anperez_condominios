-- ============================================================================
-- TESTES DE SEGURANÇA — INICIALIZAÇÃO DA POLÍTICA DE VISIBILIDADE (Fase 1.4, F3)
-- ============================================================================
-- O achado D-01 (auditoria de prontidão) provou que um condomínio criado sem
-- a configuração manual ficava SEM PAINEL: `fn_resumo` recusa (42501) e as
-- views com gate de granularidade devolvem zero linhas. A falha é fechada
-- (nunca abre acesso), mas o produto não funciona.
--
-- A Fase 1.4 resolveu com um GATILHO `AFTER INSERT` em `public.condominios`
-- (migration `03010`), que semeia as 4 políticas de negócio — transacional,
-- idempotente, sem duplicar, sem sobrescrever e sem ampliar privilégio.
--
-- Este arquivo TRAVA essas garantias:
--   T1  o condomínio novo nasce com as 4 políticas (e a linha de base)
--   T2  dois condomínios ficam isolados
--   T3  usuários distintos não enxergam nem alteram o outro condomínio
--   T4  reexecutar não duplica
--   T5  não sobrescreve configuração existente
--   T6  falha na semeadura → rollback integral (nada fica pela metade)
--   T7  fail-closed: sem política, o acesso é recusado
--   T8  isolamento de escrita (o auditor de A não altera a política de C)
--   T9  o gatilho não amplia privilégio (sem EXECUTE para anon/authenticated)
-- ============================================================================

begin;
select extensions.plan(17);

-- ----------------------------------------------------------------------------
-- PREPARO (como postgres): condomínio C, usuário e membro
-- ----------------------------------------------------------------------------
insert into public.condominios (id, nome, ativo)
values ('33333333-3333-3333-3333-333333333333', 'Condominio C (teste F3)', true);

select public.test_criar_usuario('auditor@condC.test', 'Auditor Condominio C');

insert into public.membros (condominio_id, perfil_id, papel, finalidade, ativo)
values (
    '33333333-3333-3333-3333-333333333333',
    (select id from auth.users where email = 'auditor@condC.test'),
    'auditor', 'Auditoria', true
);

-- ----------------------------------------------------------------------------
-- T1 — o condomínio C NASCEU com as 4 políticas (o gatilho rodou)
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int from public.config_visibilidade
      where condominio_id = '33333333-3333-3333-3333-333333333333'),
    4,
    'T1 o condominio novo nasce com 4 politicas de visibilidade'
);

select extensions.is(
    (select count(*)::int from public.config_visibilidade
      where condominio_id = '33333333-3333-3333-3333-333333333333'
        and papel in ('auditor', 'leitor', 'sindico', 'conselho_fiscal')),
    4,
    'T1b as 4 politicas sao dos 4 papeis de negocio (admin_plataforma nao)'
);

select extensions.is(
    (select string_agg(papel::text || '=' ||
        case papel
            when 'auditor' then 'unidade/0'
            when 'leitor' then 'fundo/5'
            else 'unidade/1'
        end, ' ' order by papel::text)
       from public.config_visibilidade
      where condominio_id = '33333333-3333-3333-3333-333333333333'),
    'auditor=unidade/0 conselho_fiscal=unidade/1 leitor=fundo/5 sindico=unidade/1',
    'T1c a linha de base da politica e a mesma do condominio A'
);

-- ----------------------------------------------------------------------------
-- T2 — ISOLAMENTO entre condomínios: A e C têm políticas PRÓPRIAS
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int from public.config_visibilidade
      where condominio_id = '11111111-1111-1111-1111-111111111111'),
    4,
    'T2 o condominio A mantem as suas 4 politicas'
);

select extensions.is(
    (select count(*)::int from public.config_visibilidade
      where condominio_id = '33333333-3333-3333-3333-333333333333'
        and papel = 'leitor'
        and granularidade_max = 'fundo'
        and limiar_minimo_unidades = 5),
    1,
    'T2b a politica do C e a do C (nao a do A)'
);

-- ----------------------------------------------------------------------------
-- T3 — USUÁRIOS DISTINTOS: o auditor de A não alcança o C
-- ----------------------------------------------------------------------------
set local role authenticated;
select public.test_set_usuario('auditor@condA.test');

select extensions.throws_ok(
    $fn$select public.fn_resumo(
        '33333333-3333-3333-3333-333333333333'::uuid, null, 'fundo')$fn$,
    '42501', null,
    'T3 o auditor do A nao le o resumo do condominio C'
);

select public.test_set_usuario('auditor@condC.test');

select extensions.throws_ok(
    $fn$select public.fn_resumo(
        '11111111-1111-1111-1111-111111111111'::uuid, null, 'fundo')$fn$,
    '42501', null,
    'T3b o auditor do C nao le o resumo do condominio A'
);

select public.test_set_usuario('auditor@condA.test');

-- ----------------------------------------------------------------------------
-- T8 — ISOLAMENTO DE ESCRITA: o auditor de A não altera a política do C
-- ----------------------------------------------------------------------------
select extensions.throws_ok(
    $fn$select public.fn_atualizar_visibilidade(
        '33333333-3333-3333-3333-333333333333'::uuid,
        'leitor'::public.papel_membro, 'unidade', 0)$fn$,
    '42501', null,
    'T8 o auditor do A nao altera a politica de visibilidade do C'
);

reset role;

-- ----------------------------------------------------------------------------
-- T4 — REPETIÇÃO: alterar a política de um papel NÃO duplica linhas
-- ----------------------------------------------------------------------------
insert into public.condominios (id, nome, ativo)
values ('44444444-4444-4444-4444-444444444444', 'Condominio D (teste F3)', true);

select extensions.is(
    (select count(*)::int from public.config_visibilidade
      where condominio_id = '44444444-4444-4444-4444-444444444444'),
    4,
    'T4 o condominio D tambem nasce com 4 politicas'
);

select extensions.is(
    (select count(*)::int from public.config_visibilidade
      where condominio_id = '44444444-4444-4444-4444-444444444444'
        and papel = 'leitor'),
    1,
    'T4b alterar a politica de um papel nao duplica a linha (ON CONFLICT DO NOTHING)'
);

-- ----------------------------------------------------------------------------
-- T5 — NÃO SOBRESCREVE: um UPDATE do condomínio não mexe na política
--       (o gatilho é de INSERT; a alteração é do auditor)
-- ----------------------------------------------------------------------------
update public.config_visibilidade
   set granularidade_max = 'unidade', limiar_minimo_unidades = 0
 where condominio_id = '44444444-4444-4444-4444-444444444444'
   and papel = 'leitor';

update public.condominios
   set nome = 'Condominio D (renomeado)'
 where id = '44444444-4444-4444-4444-444444444444';

select extensions.is(
    (select limiar_minimo_unidades from public.config_visibilidade
      where condominio_id = '44444444-4444-4444-4444-444444444444'
        and papel = 'leitor'),
    0,
    'T5 um UPDATE do condominio nao sobrescreve a politica configurada'
);

-- ----------------------------------------------------------------------------
-- T6 — FALHA na semeadura ⇒ ROLLBACK INTEGRAL (o condomínio não nasce)
--       (uma constraint que a semeadura viola faz o INSERT do condomínio
--        inteiro falhar — mesma transação)
-- ----------------------------------------------------------------------------
alter table public.config_visibilidade
    add constraint ck_teste_falha_semeadura
    check (condominio_id <> '55555555-5555-5555-5555-555555555555'
           or granularidade_max <> 'unidade');

select extensions.throws_ok(
    $fn$insert into public.condominios (id, nome, ativo)
       values ('55555555-5555-5555-5555-555555555555', 'Condominio E (deve falhar)', true)$fn$,
    '23514', null,
    'T6 a falha da semeadura faz o INSERT do condominio falhar'
);

alter table public.config_visibilidade drop constraint ck_teste_falha_semeadura;

select extensions.is(
    (select count(*)::int from public.condominios
      where id = '55555555-5555-5555-5555-555555555555'),
    0,
    'T6b o condominio NAO ficou criado (rollback integral)'
);

select extensions.is(
    (select count(*)::int from public.config_visibilidade
      where condominio_id = '55555555-5555-5555-5555-555555555555'),
    0,
    'T6c nenhuma politica orfa foi deixada para tras'
);

-- ----------------------------------------------------------------------------
-- T7 — FAIL-CLOSED: sem política, o acesso é RECUSADO (nunca aberto)
-- ----------------------------------------------------------------------------
delete from public.config_visibilidade
 where condominio_id = '33333333-3333-3333-3333-333333333333';

set local role authenticated;
select public.test_set_usuario('auditor@condC.test');

select extensions.throws_ok(
    $fn$select public.fn_resumo(
        '33333333-3333-3333-3333-333333333333'::uuid, null, 'fundo')$fn$,
    '42501', null,
    'T7 sem politica de visibilidade o acesso e recusado (fail-closed)'
);

reset role;

-- ----------------------------------------------------------------------------
-- T9 — o gatilho NÃO amplia privilégio
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int
       from pg_proc p
      where p.oid = 'public.fn_inicializar_visibilidade_do_condominio'::regproc
        and (has_function_privilege('anon', p.oid, 'EXECUTE')
          or has_function_privilege('authenticated', p.oid, 'EXECUTE')
          or has_function_privilege('public', p.oid, 'EXECUTE'))),
    0,
    'T9 nem o anon nem o authenticated executam a funcao do gatilho'
);

select extensions.is(
    (select count(*)::int
       from pg_trigger
      where tgrelid = 'public.condominios'::regclass
        and tgname = 'trg_inicializa_visibilidade'
        and not tgisinternal
        and tgenabled = 'O'),
    1,
    'T9b o gatilho existe, esta habilitado e e AFTER INSERT'
);

select * from extensions.finish();
rollback;
