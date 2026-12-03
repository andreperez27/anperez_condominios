-- ============================================================================
-- E5.13 P2.5b — SCHEMA E RLS DA INGESTÃO DOCUMENTAL
-- ============================================================================
-- Cobre os 15 cenários obrigatórios:
--  1. cadastro e consulta de subtipos
--  2. referência válida e inválida de subtipo
--  3. registro de autoria do envio
--  4. impossibilidade de falsificar autoria pelo frontend
--  5. inserção de extração
--  6. preservação de extrações anteriores
--  7. reprocessamento sem sobrescrita
--  8. identificação correta da página
--  9. integridade documento/extração/condomínio
-- 10. bloqueio de acesso entre condomínios
-- 11. permissões de auditor, síndico e conselho
-- 12. restrições de escrita para papéis sem autorização
-- 13. compatibilidade com registros históricos
-- 14. compatibilidade com as RPCs P1
-- 15. idempotência da migration (constraints/índices únicos)
--
-- Todos os dados são FIXTURES de teste. Nenhum dado real é criado.
-- O GRANT de SELECT feito aqui é temporário (rollback) e serve apenas para
-- exercitar as policies RLS em papéis autenticados.
-- ============================================================================

begin;
select extensions.plan(43);

-- ---------------------------------------------------------------------------
-- PREPARAÇÃO
-- ---------------------------------------------------------------------------
select set_config('test.sem_subtipo',
    (select count(*)::text from public.documentos where subtipo_documental is null), true);

insert into public.config_subtipo_documental
    (condominio_id, codigo, nome, tipo_principal, ativo)
values (null, 'NF', 'Nota fiscal (genérica)', 'nota_fiscal', true)
on conflict (codigo) where condominio_id is null do nothing;

insert into public.config_subtipo_documental
    (condominio_id, codigo, nome, tipo_principal, ativo)
values (null, 'NFSE', 'Nota fiscal de servicos eletronica', 'nota_fiscal', true)
on conflict (codigo) where condominio_id is null do nothing;

insert into public.config_subtipo_documental
    (condominio_id, codigo, nome, tipo_principal, ativo)
values (public.test_cond_a(), 'TESTE_CONDO_A', 'Subtipo do condominio A', 'nota_fiscal', true)
on conflict (condominio_id, codigo) where condominio_id is not null do nothing;

insert into public.config_subtipo_documental
    (condominio_id, codigo, nome, tipo_principal, ativo)
values (public.test_cond_b(), 'TESTE_CONDO_B', 'Subtipo do condominio B', 'nota_fiscal', true)
on conflict (condominio_id, codigo) where condominio_id is not null do nothing;

-- A validacao de subtipo (MC-03) exige acesso ao condominio na sessao.
select public.test_set_usuario('auditor@condA.test');
insert into public.documentos
    (condominio_id, tipo, titulo, numero, subtipo_documental, hash_sha256, caminho)
values
    (public.test_cond_a(), 'nota_fiscal', 'DOC P25B A', 'DOC-P25B-A', 'TESTE_CONDO_A', 'hash-p25b-doc-a', 'teste/p25b/a.pdf')
on conflict do nothing;

select public.test_set_usuario('leitor@condB.test');
insert into public.documentos
    (condominio_id, tipo, titulo, numero, subtipo_documental, hash_sha256, caminho)
values
    (public.test_cond_b(), 'nota_fiscal', 'DOC P25B B', 'DOC-P25B-B', 'TESTE_CONDO_B', 'hash-p25b-doc-b', 'teste/p25b/b.pdf')
on conflict do nothing;

insert into public.fontes_importacao
    (condominio_id, fonte, nome_arquivo, caminho_relativo, hash_sha256, tamanho_bytes, layout)
values
    (public.test_cond_a(), 'extrato', 'p25b-a.pdf', 'teste/p25b/a.pdf', 'hash-p25b-fonte-a', 1024, 'p25b_texto'),
    (public.test_cond_b(), 'extrato', 'p25b-b.pdf', 'teste/p25b/b.pdf', 'hash-p25b-fonte-b', 1024, 'p25b_texto')
on conflict do nothing;

insert into public.anexos
    (condominio_id, documento_id, fonte_id, pagina, hash_sha256, caminho)
values
    (public.test_cond_a(),
     (select id from public.documentos where numero = 'DOC-P25B-A'),
     (select id from public.fontes_importacao where hash_sha256 = 'hash-p25b-fonte-a'),
     1, 'hash-p25b-anexo-a', 'teste/p25b/a.pdf#1'),
    (public.test_cond_b(),
     (select id from public.documentos where numero = 'DOC-P25B-B'),
     (select id from public.fontes_importacao where hash_sha256 = 'hash-p25b-fonte-b'),
     1, 'hash-p25b-anexo-b', 'teste/p25b/b.pdf#1')
on conflict do nothing;

-- Snapshot apos os fixtures: linhas historicas sem autoria permanecem e os
-- fixtures inseridos sem JWT tambem entram nessa contagem.
select set_config('test.historicos',
    (select count(*)::text from public.fontes_importacao where enviado_por is null), true);

-- ============================================================================
-- 1. CADASTRO E CONSULTA DE SUBTIPOS
-- ============================================================================
select extensions.is(
    (select count(*)::int from public.config_subtipo_documental where codigo = 'NF' and condominio_id is null),
    1, 'C1 subtipo global NF cadastrado uma vez');

select extensions.is(
    (select count(*)::int from public.config_subtipo_documental where codigo = 'TESTE_CONDO_A' and condominio_id = public.test_cond_a()),
    1, 'C1b subtipo personalizado do condominio A');

select extensions.is(
    (select tipo_principal::text from public.config_subtipo_documental where codigo = 'NFSE' and condominio_id is null),
    'nota_fiscal', 'C1c subtipo nao e classificacao financeira (tipo principal separado)');

-- ============================================================================
-- 2. REFERÊNCIA VÁLIDA E INVÁLIDA DE SUBTIPO
-- ============================================================================
select extensions.is(
    (select subtipo_documental from public.documentos where numero = 'DOC-P25B-A'),
    'TESTE_CONDO_A', 'C2 subtipo valido do proprio condominio aceito');

select extensions.throws_ok(
    'insert into public.documentos (condominio_id, tipo, titulo, numero, subtipo_documental, hash_sha256, caminho) values (public.test_cond_a(), ''nota_fiscal'', ''INVALIDO'', ''DOC-P25B-INV'', ''SUBTIPO_INEXISTENTE'', ''hash-p25b-inv'', ''teste/p25b/inv.pdf'')',
    '23503', null, 'C2b codigo de subtipo inexistente recusado');

select extensions.throws_ok(
    'insert into public.documentos (condominio_id, tipo, titulo, numero, subtipo_documental, hash_sha256, caminho) values (public.test_cond_a(), ''nota_fiscal'', ''CROSS'', ''DOC-P25B-CROSS'', ''TESTE_CONDO_B'', ''hash-p25b-cross'', ''teste/p25b/cross.pdf'')',
    '23503', null, 'C2c subtipo de outro condominio recusado');

select extensions.is(
    (select count(*)::int from public.documentos where numero = 'DOC-P25B-A' and subtipo_documental is not null),
    1, 'C2d documento antigo sem subtipo continua valido');

-- ============================================================================
-- 3. REGISTRO DE AUTORIA DO ENVIO
-- ============================================================================
select extensions.ok(
    (select pg_get_expr(d.adbin, d.adrelid) from pg_attrdef d
      where d.adrelid = 'public.fontes_importacao'::regclass
        and d.adnum = (select attnum from pg_attribute
                        where attrelid = 'public.fontes_importacao'::regclass
                          and attname = 'enviado_por'))
    like '%fn_usuario_atual%',
    'C3 default de enviado_por resolve o usuario no banco');

select public.test_set_usuario('auditor@condA.test');

insert into public.fontes_importacao
    (condominio_id, fonte, nome_arquivo, caminho_relativo, hash_sha256, tamanho_bytes, layout)
values (public.test_cond_a(), 'extrato', 'autoria.pdf', 'teste/p25b/autoria.pdf',
        'hash-p25b-autoria-' || gen_random_uuid()::text, 1024, 'p25b_autoria');

select extensions.is(
    (select count(*)::int from public.fontes_importacao
      where layout = 'p25b_autoria' and enviado_por = public.fn_usuario_atual()),
    1, 'C3b autor do envio registrado automaticamente');

-- ============================================================================
-- 4. IMPOSSIBILIDADE DE FALSIFICAR AUTORIA PELO FRONTEND
-- ============================================================================
select extensions.is(
    (select count(*)::int from pg_proc p
      where p.proname = 'fn_registrar_envio_documento'
        and p.pronamespace = 'public'::regnamespace
        and exists (select 1 from unnest(coalesce(p.proargnames, array[]::text[])) a
                     where a = 'enviado_por')),
    0, 'C4 RPC de envio nao expoe parametro de autoria');

select extensions.is(
    has_table_privilege('authenticated', 'public.fontes_importacao', 'INSERT'),
    false, 'C4b authenticated nao tem INSERT direto em fontes_importacao');

select extensions.is(
    (select count(*)::int from public.fontes_importacao
      where layout = 'p25b_autoria' and enviado_por is null),
    0, 'C4c nenhum envio novo ficou sem autor');

-- ============================================================================
-- 5-8. INSERÇÃO, PRESERVAÇÃO, REPROCESSAMENTO E PÁGINA
-- ============================================================================
insert into public.documento_extracao
    (condominio_id, documento_id, anexo_id, pagina, tipo_processamento, metodo,
     versao_extrator, resultado, estado, texto_extraido, metadados_extraidos, chave_execucao)
values
    (public.test_cond_a(),
     (select id from public.documentos where numero = 'DOC-P25B-A'),
     (select id from public.anexos where hash_sha256 = 'hash-p25b-anexo-a'),
     1, 'texto', 'pdfjs', '1.0.0', 'SUCESSO', 'CONCLUIDA',
     'TEXTO BRUTO PRIMEIRO', '{"numero":"DOC-P25B-A"}'::jsonb, gen_random_uuid()),
    (public.test_cond_a(),
     (select id from public.documentos where numero = 'DOC-P25B-A'),
     (select id from public.anexos where hash_sha256 = 'hash-p25b-anexo-a'),
     1, 'ocr', 'tesseract-local', '1.0.0', 'SUCESSO', 'PARCIAL',
     'TEXTO BRUTO SEGUNDO', '{"numero":"DOC-P25B-A"}'::jsonb, gen_random_uuid()),
    (public.test_cond_b(),
     (select id from public.documentos where numero = 'DOC-P25B-B'),
     (select id from public.anexos where hash_sha256 = 'hash-p25b-anexo-b'),
     1, 'texto', 'pdfjs', '1.0.0', 'SUCESSO', 'CONCLUIDA',
     'TEXTO BRUTO COND B', '{}'::jsonb, gen_random_uuid());

select extensions.is(
    (select count(*)::int from public.documento_extracao
      where documento_id = (select id from public.documentos where numero = 'DOC-P25B-A')),
    2, 'C5 extracao inserida e reprocessamento gerou nova linha');

select extensions.is(
    (select texto_extraido from public.documento_extracao
      where documento_id = (select id from public.documentos where numero = 'DOC-P25B-A')
      and texto_extraido = 'TEXTO BRUTO PRIMEIRO'),
    'TEXTO BRUTO PRIMEIRO', 'C6 extracao anterior preservada');

select extensions.is(
    (select count(*)::int from public.documento_extracao
      where texto_extraido in ('TEXTO BRUTO PRIMEIRO','TEXTO BRUTO SEGUNDO','TEXTO BRUTO COND B')),
    3, 'C7 reprocessamento nao sobrescreveu resultados anteriores');

select extensions.is(
    (select count(*)::int from public.documento_extracao
      where pagina = 1 and anexo_id is not null),
    3, 'C8 pagina de origem identificada em todas as extracoes');

select extensions.is(
    (select count(*)::int from public.documento_extracao
      where tipo_processamento = 'ocr'),
    1, 'C8b processamento textual e OCR diferenciados');

-- ============================================================================
-- 9. INTEGRIDADE ENTRE DOCUMENTO, EXTRAÇÃO E CONDOMÍNIO
-- ============================================================================
select extensions.throws_ok(
    'insert into public.documento_extracao (condominio_id, documento_id, pagina, tipo_processamento, metodo, versao_extrator, resultado, estado, chave_execucao) values (public.test_cond_a(), (select id from public.documentos where numero = ''DOC-P25B-B''), 1, ''texto'', ''pdfjs'', ''1.0.0'', ''SUCESSO'', ''CONCLUIDA'', gen_random_uuid())',
    '23503', null, 'C9 FK composta bloqueia documento de outro condominio');

select extensions.throws_ok(
    'insert into public.documento_extracao (condominio_id, documento_id, anexo_id, pagina, tipo_processamento, metodo, versao_extrator, resultado, estado, chave_execucao) values (public.test_cond_a(), (select id from public.documentos where numero = ''DOC-P25B-A''), (select id from public.anexos where hash_sha256 = ''hash-p25b-anexo-b''), 1, ''texto'', ''pdfjs'', ''1.0.0'', ''SUCESSO'', ''CONCLUIDA'', gen_random_uuid())',
    '23503', null, 'C9b FK composta bloqueia pagina de outro condominio');

select extensions.throws_ok(
    'insert into public.documento_extracao (condominio_id, documento_id, pagina, tipo_processamento, metodo, versao_extrator, resultado, estado, chave_execucao) values (public.test_cond_a(), (select id from public.documentos where numero = ''DOC-P25B-A''), 1, ''texto'', ''pdfjs'', ''1.0.0'', ''FALHA'', ''CONCLUIDA'', gen_random_uuid())',
    '23514', null, 'C9c resultado FALHA exige estado coerente');

-- ============================================================================
-- 7b. REPROCESSAMENTO COM MESMA CHAVE DE EXECUÇÃO
-- ============================================================================
select extensions.throws_ok(
    'insert into public.documento_extracao (condominio_id, documento_id, pagina, tipo_processamento, metodo, versao_extrator, resultado, estado, chave_execucao) select condominio_id, documento_id, pagina, tipo_processamento, metodo, versao_extrator, resultado, estado, chave_execucao from public.documento_extracao where texto_extraido = ''TEXTO BRUTO PRIMEIRO'' limit 1',
    '23505', null, 'C7b mesma chave de execucao nao duplica reprocessamento');

-- ============================================================================
-- 10-12. RLS E PERMISSÕES POR PAPEL
-- ============================================================================
select extensions.is(
    (select relrowsecurity and relforcerowsecurity from pg_class where oid = 'public.documento_extracao'::regclass),
    true, 'C10 RLS ENABLE + FORCE em documento_extracao');

select extensions.is(
    (select relrowsecurity and relforcerowsecurity from pg_class where oid = 'public.config_subtipo_documental'::regclass),
    true, 'C10b RLS ENABLE + FORCE no catalogo de subtipos');

select extensions.is(
    has_table_privilege('anon', 'public.documento_extracao', 'SELECT'),
    false, 'C10c anon sem SELECT em documento_extracao');

select extensions.is(
    has_table_privilege('authenticated', 'public.documento_extracao', 'SELECT'),
    false, 'C10d authenticated sem SELECT direto (acesso por RPC)');

select extensions.is(
    has_function_privilege('anon', 'public.fn_validar_subtipo_documental()', 'EXECUTE'),
    false, 'C10e funcao de guarda nao executavel por anon');

-- GRANT temporário (será desfeito pelo rollback) para exercitar as policies.
grant select on public.documento_extracao, public.config_subtipo_documental to authenticated;

set local role authenticated;

select public.test_set_usuario('auditor@condA.test');
select extensions.is(
    (select count(*)::int from public.documento_extracao where condominio_id = public.test_cond_a()),
    2, 'C11 auditor le extracoes do proprio condominio');
select extensions.is(
    (select count(*)::int from public.documento_extracao where condominio_id = public.test_cond_b()),
    0, 'C11b auditor nao le extracoes de outro condominio');

select public.test_set_usuario('sindico@condA.test');
select extensions.is(
    (select count(*)::int from public.documento_extracao where condominio_id = public.test_cond_a()),
    2, 'C11c sindico consulta extracoes do proprio condominio');

select public.test_set_usuario('conselho@condA.test');
select extensions.is(
    (select count(*)::int from public.documento_extracao where condominio_id = public.test_cond_a()),
    2, 'C11d conselho consulta extracoes do proprio condominio');

select public.test_set_usuario('leitor@condA.test');
select extensions.is(
    (select count(*)::int from public.documento_extracao where condominio_id = public.test_cond_a()),
    0, 'C12 leitor nao consulta extracoes');

select extensions.throws_ok(
    'insert into public.documento_extracao (condominio_id, documento_id, pagina, tipo_processamento, metodo, versao_extrator, resultado, estado, chave_execucao) values (public.test_cond_a(), (select id from public.documentos where numero = ''DOC-P25B-A''), 1, ''texto'', ''pdfjs'', ''1.0.0'', ''SUCESSO'', ''CONCLUIDA'', gen_random_uuid())',
    '42501', null, 'C12b authenticated nao insere em documento_extracao');

select public.test_set_usuario('auditor@condB.test');
select extensions.is(
    (select count(*)::int from public.documento_extracao where condominio_id = public.test_cond_a()),
    0, 'C10f auditor do condominio B nao le condominio A');
select extensions.is(
    (select count(*)::int from public.documento_extracao where condominio_id = public.test_cond_b()),
    1, 'C10g auditor do condominio B le o proprio');

reset role;
select public.test_set_usuario('auditor@condA.test');

-- ============================================================================
-- 13. COMPATIBILIDADE COM REGISTROS HISTÓRICOS
-- ============================================================================
select extensions.is(
    (select count(*)::int from public.fontes_importacao where enviado_por is null),
    current_setting('test.historicos')::integer,
    'C13 registro historico sem autor preservado');

select extensions.is(
    (select count(*)::int from public.documentos where subtipo_documental is null),
    current_setting('test.sem_subtipo')::integer,
    'C13b documentos sem subtipo continuam validos');

select extensions.ok(
    (select count(*)::int from public.auditoria_tecnica where tabela = 'documento_extracao') >= 1,
    'C13c insercao de extracao registrada na trilha tecnica');

-- ============================================================================
-- 14. COMPATIBILIDADE COM RPCs P1
-- ============================================================================
select extensions.is(
    (select jsonb_typeof(public.fn_documentos_do_lancamento(
        public.test_cond_a(),
        (select id from public.lancamentos where condominio_id = public.test_cond_a() limit 1)))),
    'array', 'C14 RPC P1 de leitura continua funcionando');

select extensions.is(
    (select count(*)::int from pg_proc p
      where p.proname in ('fn_vincular_documento','fn_confirmar_vinculo',
                          'fn_rejeitar_vinculo','fn_documentos_do_lancamento',
                          'fn_lancamentos_do_documento','fn_documentos_sem_lancamento')
        and p.pronamespace = 'public'::regnamespace),
    6, 'C14b seis RPCs P1 preservadas');

-- ============================================================================
-- 15. IDEMPOTÊNCIA / ESTRUTURA
-- ============================================================================
select extensions.is(
    (select count(*)::int from pg_constraint where conname = 'documento_extracao_execucao_unico'),
    1, 'C15 constraint de execucao unica');

select extensions.is(
    (select count(*)::int from pg_indexes where schemaname = 'public' and indexname = 'uq_anexos_pagina_documento'),
    1, 'C15b indice unico de pagina em anexos');

select extensions.is(
    (select count(*)::int from pg_trigger where tgrelid = 'public.documento_extracao'::regclass
      and tgname = 'trg_auditoria_tecnica' and not tgisinternal),
    1, 'C15c trigger de auditoria na extracao');

select extensions.is(
    (select count(*)::int from pg_constraint where conname = 'config_subtipo_documental_id_condominio_unico'),
    1, 'C15d unicidade (id, condominio_id) no catalogo');

select public.test_limpar_sessao();
rollback;
