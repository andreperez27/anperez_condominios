-- ============================================================================
-- TESTES REAIS — ETAPA B.2B: CONTAS MAPEADAS
-- ============================================================================
-- Cobre papel, tenant, RLS, imutabilidade, apelidos, reativacao,
-- nao_identificado, auditoria e protecao dos dados originais.
-- Todos os dados sao sinteticos; transacao unica com ROLLBACK.
-- ============================================================================

begin;
select extensions.plan(20);
select public.test_limpar_dados();

select set_config('test.fundo_cc',
    (select id::text from public.fundos
      where condominio_id = '11111111-1111-1111-1111-111111111111'
        and codigo = 'CC'), true);

set local role authenticated;
select public.test_set_usuario('auditor@condA.test');

-- T1/T2: auditor e sindico administram mapeamentos.
select set_config('test.c0',
    (select public.fn_criar_conta_mapeada(
        '11111111-1111-1111-1111-111111111111', '99990', 'CAIXA TESTE',
        current_setting('test.fundo_cc')::uuid, null, null, null,
        'caixa_local'::public.tipo_conta_origem) ->> 'id'), true);
select extensions.ok(current_setting('test.c0') is not null,
    'T1 auditor cria conta mapeada'
);
select set_config('test.c1',
    (select public.fn_criar_conta_mapeada(
        '11111111-1111-1111-1111-111111111111', '99991', 'OUTRA CONTA TESTE',
        current_setting('test.fundo_cc')::uuid) ->> 'id'), true);

select public.test_set_usuario('sindico@condA.test');
select extensions.is(
    (select public.fn_renomear_conta_mapeada(
        '11111111-1111-1111-1111-111111111111',
        current_setting('test.c1')::uuid, 'NOME SINDICO') ->> 'novo'),
    'NOME SINDICO',
    'T2 sindico renomeia mapeamento'
);
select public.test_set_usuario('auditor@condA.test');

-- T3: leitor nao administra.
select public.test_set_usuario('leitor@condA.test');
select extensions.throws_ok(
    format('select public.fn_criar_conta_mapeada(%L, %L, %L, %L)',
        '11111111-1111-1111-1111-111111111111', '99992', 'TENTATIVA',
        current_setting('test.fundo_cc')),
    '42501', null, 'T3 leitor nao cria mapeamento'
);
select public.test_set_usuario('auditor@condA.test');

-- T4: usuario sem vinculo nao consulta.
select public.test_set_usuario('sempapel@test.test');
select extensions.throws_ok(
    'select public.fn_consultar_contas_mapeadas(''11111111-1111-1111-1111-111111111111'')',
    '42501', null, 'T4 sem vinculo nao consulta'
);
select public.test_set_usuario('auditor@condA.test');

-- T5: auditor de outro condominio nao acessa o A.
select public.test_set_usuario('auditor@condB.test');
select extensions.throws_ok(
    'select public.fn_consultar_contas_mapeadas(''11111111-1111-1111-1111-111111111111'')',
    '42501', null, 'T5 isolamento entre condominios'
);
select public.test_set_usuario('auditor@condA.test');

-- T6: fundo alheio e recusado.
select extensions.throws_ok(
    format('select public.fn_criar_conta_mapeada(%L, %L, %L, %L)',
        '11111111-1111-1111-1111-111111111111', '99993', 'FUNDO ALHEIO',
        '00000000-0000-0000-0000-000000000001'),
    '22023', null, 'T6 fundo fora do condominio e recusado'
);

-- T7: codigo duplicado.
select extensions.throws_ok(
    format('select public.fn_criar_conta_mapeada(%L, %L, %L, %L)',
        '11111111-1111-1111-1111-111111111111', '99990', 'DUPLICADA',
        current_setting('test.fundo_cc')),
    '23505', null, 'T7 codigo duplicado recusado'
);

-- T8/T9: normalizacao e duplicidade de identificacao.
select set_config('test.i1',
    (select public.fn_adicionar_identificacao_conta(
        '11111111-1111-1111-1111-111111111111', current_setting('test.c1')::uuid,
        '99990 - CX LOCAL  TESTE', '99990', 'CX LOCAL  TESTE', 'Caixinha') ->> 'id'), true);
reset role;
select extensions.is(
    (select chave_identificacao from public.contas_origem_identificacao
      where id = current_setting('test.i1')::uuid),
    '99990 - CX LOCAL TESTE',
    'T8 chave normalizada (espaco colapsado)'
);
set local role authenticated;
select public.test_set_usuario('auditor@condA.test');
select extensions.is(
    (select public.fn_adicionar_identificacao_conta(
        '11111111-1111-1111-1111-111111111111', current_setting('test.c1')::uuid,
        '99990 - CX LOCAL TESTE', '99990', 'CX LOCAL TESTE', 'Caixinha') ->> 'duplicata'),
    'true',
    'T9 identificacao duplicada nao cria outra linha'
);

-- T10: apelido conflitante entre contas ativas.
select set_config('test.i2',
    (select public.fn_adicionar_identificacao_conta(
        '11111111-1111-1111-1111-111111111111',
        current_setting('test.c0')::uuid,
        '99990 - OUTRA CX 2', '99990', 'OUTRA CX 2') ->> 'id'), true);
select extensions.throws_ok(
    format('select public.fn_adicionar_apelido_conta(%L, %L, %L, %L)',
        '11111111-1111-1111-1111-111111111111',
        current_setting('test.c0')::uuid,
        'Caixinha', '99990 - OUTRA CX 2'),
    '23505', null, 'T10 apelido conflitante recusado'
);

-- T11/T12: desativar e reativar.
select extensions.is(
    (select public.fn_desativar_identificacao_conta(
        '11111111-1111-1111-1111-111111111111', current_setting('test.i1')::uuid) ->> 'status'),
    'inativa', 'T11 identificacao desativada'
);
select extensions.is(
    (select public.fn_reativar_identificacao_conta(
        '11111111-1111-1111-1111-111111111111', current_setting('test.i1')::uuid) ->> 'status'),
    'ativa', 'T12 identificacao reativada'
);

-- T13: reativacao conflitante por apelido.
select extensions.ok(
    (select public.fn_desativar_identificacao_conta(
        '11111111-1111-1111-1111-111111111111', current_setting('test.i1')::uuid) is not null),
    'T13a preparacao: desativar novamente'
);
select extensions.ok(
    (select public.fn_adicionar_apelido_conta(
        '11111111-1111-1111-1111-111111111111',
        current_setting('test.c0')::uuid,
        'Caixinha', '99990 - OUTRA CX 2') is not null),
    'T13b apelido agora livre na outra conta'
);
select extensions.throws_ok(
    format('select public.fn_reativar_identificacao_conta(%L, %L)',
        '11111111-1111-1111-1111-111111111111', current_setting('test.i1')),
    '23505', null, 'T13 reativacao conflitante recusada'
);

-- T14: nao_identificado nao valida identificacao.
select set_config('test.p1',
    (select public.fn_registrar_identificacao_pendente(
        '11111111-1111-1111-1111-111111111111', '99994', 'SUGESTAO NAO IDENTIFICADA',
        '99994 - NAO IDENTIFICADA', '2026-10',
        current_setting('test.c1')::uuid) ->> 'id'), true);
reset role;
select extensions.is(
    (select status::text from public.contas_origem_identificacao
      where id = current_setting('test.p1')::uuid),
    'pendente', 'T14 conta sugerida nao_identificado nao valida identificacao'
);
set local role authenticated;
select public.test_set_usuario('auditor@condA.test');

-- T15: associacao explicita.
select extensions.is(
    (select public.fn_associar_identificacao_pendente(
        '11111111-1111-1111-1111-111111111111', current_setting('test.p1')::uuid,
        current_setting('test.c1')::uuid) ->> 'status'),
    'ativa', 'T15 associacao pendente explicita'
);

-- T16: desativar conta desativa suas identificacoes.
select extensions.ok(
    (select public.fn_desativar_conta_mapeada(
        '11111111-1111-1111-1111-111111111111', current_setting('test.c1')::uuid) is not null),
    'T16 conta desativada'
);
reset role;
select extensions.is(
    (select status::text from public.contas_origem_identificacao
      where id = current_setting('test.i1')::uuid),
    'inativa', 'T16b identificacao da conta tambem inativa'
);

reset role;

-- T17/T18: auditoria reaproveitada.
select extensions.ok(
    (select count(*) > 0 from public.auditoria_log
      where condominio_id = '11111111-1111-1111-1111-111111111111'
        and entidade in ('contas_origem','contas_origem_identificacao')),
    'T17 auditoria semantica registrada'
);
select extensions.ok(
    (select count(*) > 0 from public.auditoria_tecnica
      where tabela = 'contas_origem_identificacao'),
    'T18 trilha tecnica registrada'
);

-- T19: campos originais protegidos.
select extensions.throws_ok(
    'update public.contas_origem set descricao_origem = ''ALTERADA'' where codigo = ''99990''',
    '22023', null, 'T19 descricao original protegida'
);

-- T20: frontend nao escreve direto na tabela.
set local role authenticated;
select extensions.throws_ok(
    'update public.contas_origem set nome_padronizado = ''DIRETO'' where codigo = ''99990''',
    '42501', null, 'T20 escrita direta negada'
);

rollback;
