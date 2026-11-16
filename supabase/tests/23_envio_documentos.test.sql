-- ============================================================================
-- TESTES DE SEGURANÇA — T60 a T80: O ENVIO DE DOCUMENTOS PELO APP (ETAPA F2)
-- ============================================================================
-- Cobre as RPCs `fn_listar_tipos_envio`, `fn_consultar_envio_documento` e
-- `fn_registrar_envio_documento`:
--   * o catalogo do envio e o do PROPRIO condominio;
--   * so o AUDITOR registra/consulta; o leitor e recusado (42501);
--   * o condominio alheio nao passa (42501);
--   * duplicata = mesmo condominio+hash, independente de layout (a linha
--     nunca e registrada duas vezes);
--   * o segundo arquivo do mesmo campo+competencia vira VERSAO 2;
--   * hash, caminho, nome e tamanho invalidos sao recusados;
--   * a competencia pode NAO existir (mes livre) — o registro a cria;
--   * a cobertura (v_documentos_competencia) mostra o envio como
--     "recebido_nao_importado" sem inventar status.
--
-- Roles: auditor e leitor de A via `set local role`; tudo dentro de uma
-- transacao com ROLLBACK no fim (nada persiste).
-- ============================================================================

begin;
select extensions.plan(25);

select public.test_limpar_dados();

-- Duas competencias de teste, uma em cada condominio (a de B simula o alheio).
insert into public.competencias (id, condominio_id, ano, mes, data_inicio, data_fim)
values
    ('22222222-2222-2222-2222-2222222222a1', public.test_cond_a(), 2026, 10,
     '2026-10-01', '2026-10-31'),
    ('22222222-2222-2222-2222-2222222222b1', public.test_cond_b(), 2026, 10,
     '2026-10-01', '2026-10-31');

set local role authenticated;
select public.test_set_usuario('auditor@condA.test');

-- T60: o catalogo do envio lista os 4 tipos do condominio
select extensions.is(
    (select jsonb_array_length(public.fn_listar_tipos_envio(
         public.test_cond_a()))::int),
    4,
    'T60 listar tipos do envio: os 4 tipos do catalogo'
);

-- T61: extrato_aplicacao aceita exatamente pdf, xls, xlsx e csv
select extensions.is(
    (select jsonb_array_length(d.value -> 'extensoes')::int
       from jsonb_array_elements(public.fn_listar_tipos_envio(
                public.test_cond_a())) d(value)
      where d.value ->> 'tipo' = 'extrato_aplicacao'),
    4,
    'T61 extrato_aplicacao aceita pdf, xls, xlsx e csv'
);

-- T62: consulta inicial (nada enviado)
select extensions.is(
    (select (public.fn_consultar_envio_documento(
                 public.test_cond_a(), 'balancete', repeat('a', 64), 2026, 10)
             ->> 'status')),
    'nao_enviado',
    'T62 consulta inicial: nao enviado'
);

-- T63: hash fora do formato (64 hex minusculas) e recusado
select extensions.throws_ok(
    format('select public.fn_consultar_envio_documento(
          %L, ''balancete'', ''zzz'', 2026, 10)', public.test_cond_a()),
    '22023', null,
    'T63 hash fora do formato e recusado'
);

-- T64: registrar um balancete valido (pdf de 1 KB, hash deterministico)
select extensions.is(
    (select (public.fn_registrar_envio_documento(
                 public.test_cond_a(),
                 'balancete',
                 'balancete_2026-10.pdf',
                 repeat('a', 64),
                 1024::bigint,
                 public.test_cond_a()::text || '/2026-10/balancete/' || repeat('a', 64) || '.pdf',
                 2026, 10)
             ->> 'status')),
    'registrado',
    'T64 o envio valido e registrado'
);

-- T65: o segundo arquivo do mesmo campo ainda nesta competencia e a versao 2
select extensions.is(
    (select (public.fn_registrar_envio_documento(
                 public.test_cond_a(),
                 'balancete',
                 'outro_balancete_2026-10.pdf',
                 repeat('b', 64),
                 2048::bigint,
                 public.test_cond_a()::text || '/2026-10/balancete/' || repeat('b', 64) || '.pdf',
                 2026, 10)
             ->> 'versao')::int),
    2,
    'T65 o segundo arquivo no mesmo campo e a versao 2'
);

-- T66: a consulta mostra proxima versao 3 (dois envios: a e b)
select extensions.is(
    (select (public.fn_consultar_envio_documento(
                 public.test_cond_a(), 'balancete', repeat('c', 64), 2026, 10)
             ->> 'proxima_versao')::int),
    3,
    'T66 consulta apos dois envios: proxima versao 3'
);

-- T67: o mesmo arquivo reenviado (mesmo hash) -> duplicata, NAO insere de novo
select extensions.is(
    (select (public.fn_registrar_envio_documento(
                 public.test_cond_a(),
                 'balancete',
                 'balancete_2026-10.pdf',
                 repeat('a', 64),
                 1024::bigint,
                 public.test_cond_a()::text || '/2026-10/balancete/' || repeat('a', 64) || '.pdf',
                 2026, 10)
             ->> 'status')),
    'duplicata',
    'T67 reenvio do mesmo arquivo e duplicata'
);

reset role;
-- T68: o banco tem EXATAMENTE uma fonte para o hash a (dedup condominio+hash)
select extensions.is(
    (select count(*)::int
       from public.fontes_importacao
      where condominio_id = public.test_cond_a()
        and hash_sha256   = repeat('a', 64)),
    1,
    'T68 a deduplicacao nao registrou o arquivo duas vezes'
);
set local role authenticated;
select public.test_set_usuario('auditor@condA.test');

-- T69: hash invalido no registro e recusado
select extensions.throws_ok(
    format('select public.fn_registrar_envio_documento(
          %L, ''balancete'', ''x.pdf'', ''zzz'', 1024::bigint, %L, 2026, 10)',
          public.test_cond_a(),
          public.test_cond_a()::text || '/2026-10/balancete/' || repeat('z', 64) || '.pdf'),
    '22023', null,
    'T69 hash invalido e recusado'
);

-- T70: caminho fora do formato deterministico
select extensions.throws_ok(
    format('select public.fn_registrar_envio_documento(
          %L, ''balancete'', ''x.pdf'', repeat(''d'', 64), 1024::bigint, ''outro/caminho.pdf'', 2026, 10)',
          public.test_cond_a()),
    '22023', null,
    'T70 caminho alheio ao formato deterministico e recusado'
);

-- T71: tipo desconhecido no catalogo
select extensions.throws_ok(
    format('select public.fn_registrar_envio_documento(
          %L, ''nota_fiscal'', ''x.pdf'', repeat(''e'', 64), 1024::bigint, %L, 2026, 10)',
          public.test_cond_a(),
          public.test_cond_a()::text || '/2026-10/nota_fiscal/' || repeat('e', 64) || '.pdf'),
    '22023', null,
    'T71 tipo fora do catalogo e recusado'
);

-- T72: balancete com extensao .xls (a extensao deve ser do tipo)
select extensions.throws_ok(
    format('select public.fn_registrar_envio_documento(
          %L, ''balancete'', ''x.xls'', repeat(''f'', 64), 1024::bigint, %L, 2026, 10)',
          public.test_cond_a(),
          public.test_cond_a()::text || '/2026-10/balancete/' || repeat('f', 64) || '.xls'),
    '22023', null,
    'T72 extensao alheia ao tipo e recusada'
);

-- T73: arquivo de 0 byte e recusado
select extensions.throws_ok(
    format('select public.fn_registrar_envio_documento(
          %L, ''balancete'', ''x.pdf'', repeat(''7'', 64), 0::bigint, %L, 2026, 10)',
          public.test_cond_a(),
          public.test_cond_a()::text || '/2026-10/balancete/' || repeat('7', 64) || '.pdf'),
    '22023', null,
    'T73 arquivo de 0 byte e recusado'
);

-- T74: arquivo acima de 20 MB e recusado
select extensions.throws_ok(
    format('select public.fn_registrar_envio_documento(
          %L, ''balancete'', ''x.pdf'', repeat(''8'', 64), 20971521::bigint, %L, 2026, 10)',
          public.test_cond_a(),
          public.test_cond_a()::text || '/2026-10/balancete/' || repeat('8', 64) || '.pdf'),
    '22023', null,
    'T74 arquivo acima de 20 MB e recusado'
);

-- T75: nome com quebra de linha e recusado
select extensions.throws_ok(
    format('select public.fn_registrar_envio_documento(
          %L, ''balancete'', ''x%s.pdf'', repeat(''9'', 64), 1024::bigint, %L, 2026, 10)',
          public.test_cond_a(), chr(10),
          public.test_cond_a()::text || '/2026-10/balancete/' || repeat('9', 64) || '.pdf'),
    '22023', null,
    'T75 nome com controle/quebra de linha e recusado'
);

-- T76: envio para competencia que NAO existe cria a competencia (mes livre)
select extensions.is(
    (select (public.fn_registrar_envio_documento(
                 public.test_cond_a(),
                 'extrato_aplicacao',
                 'extrato_investimento.pdf',
                 repeat('1', 64),
                 4096::bigint,
                 public.test_cond_a()::text || '/2030-05/extrato_aplicacao/' || repeat('1', 64) || '.pdf',
                 2030, 5)
             ->> 'status')),
    'registrado',
    'T76 mes livre: o registro cria a competencia que falta'
);

-- T77: condominio ALHEIO: o auditor do A nao registra no B
select extensions.throws_ok(
    format('select public.fn_registrar_envio_documento(
          %L, ''balancete'', ''x.pdf'', repeat(''j'', 64), 1024::bigint, %L, 2026, 10)',
          public.test_cond_b(),
          public.test_cond_b()::text || '/2026-10/balancete/' || repeat('j', 64) || '.pdf'),
    '42501', null,
    'T77 condominio alheio: registrar e recusado'
);

reset role;
set local role authenticated;
select public.test_set_usuario('leitor@condA.test');

-- T78: o leitor nao lista, nao consulta e nao registra (42501)
select extensions.throws_ok(
    format('select public.fn_listar_tipos_envio(%L)', public.test_cond_a()),
    '42501', null,
    'T78a leitor nao lista o catalogo do envio'
);
select extensions.throws_ok(
    format('select public.fn_consultar_envio_documento(
          %L, ''balancete'', repeat(''a'', 64), 2026, 10)', public.test_cond_a()),
    '42501', null,
    'T78b leitor nao consulta o envio'
);
select extensions.throws_ok(
    format('select public.fn_registrar_envio_documento(
          %L, ''balancete'', ''x.pdf'', repeat(''k'', 64), 1024::bigint, %L, 2026, 10)',
          public.test_cond_a(),
          public.test_cond_a()::text || '/2026-10/balancete/' || repeat('k', 64) || '.pdf'),
    '42501', null,
    'T78c leitor nao registra o envio'
);

reset role;
-- Simula a RECUSA do importador (o que o `pendentes` faz quando o arquivo
-- nao passa na conferencia de conteudo): a fonte vira 'recusado' com motivo.
update public.fontes_importacao
   set status = 'recusado',
       mensagem = 'periodo divergente (teste)'
 where condominio_id = public.test_cond_a()
   and tipo_envio = 'balancete'
   and hash_sha256 = repeat('b', 64);
set local role authenticated;
select public.test_set_usuario('auditor@condA.test');
-- T81: o reenvio do MESMO arquivo (ainda com o arquivo recusado no bucket)
-- volta para a fila: registrado, reprocessado
select extensions.is(
    (select (public.fn_registrar_envio_documento(
                 public.test_cond_a(),
                 'balancete',
                 'reenviado.pdf',
                 repeat('b', 64),
                 2048::bigint,
                 public.test_cond_a()::text || '/2026-10/balancete/' || repeat('b', 64) || '.pdf',
                 2026, 10)
             ->> 'reprocessado')::boolean),
    true,
    'T81 o reenvio de arquivo recusado volta para a fila'
);
reset role;
-- T82: e a fonte voltou para recebido (a mensagem de recusa saiu)
select extensions.is(
    (select status::text from public.fontes_importacao
      where condominio_id = public.test_cond_a()
        and hash_sha256 = repeat('b', 64)),
    'recebido',
    'T82 o reenvio de arquivo recusado voltou para recebido'
);
set local role authenticated;
select public.test_set_usuario('auditor@condA.test');

-- T79: a cobertura mostra o envio (a competencia 2030-05 foi criada no T76)
select extensions.is(
    (select status from public.v_documentos_competencia
      where condominio_id = public.test_cond_a()
        and ano = 2030 and mes = 5
        and tipo_documento = 'extrato_aplicacao'),
    'recebido_nao_importado',
    'T79 o envio aparece na cobertura como recebido, aguardando importacao'
);

reset role;

-- T80: o registro mostra o status, o tipo_envio, o caminho e a versao
select extensions.is(
    (select count(*)::int from public.fontes_importacao
      where condominio_id = public.test_cond_a()
        and tipo_envio     = 'balancete'
        and caminho_storage is not null
        and status         = 'recebido'),
    2,
    'T80 o envio grava tipo_envio, caminho_storage e status recebido'
);

select * from finish();
rollback;
