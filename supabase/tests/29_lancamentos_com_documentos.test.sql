-- ============================================================================
-- ETAPA B — LEITURA POR LANCAMENTO COM DOCUMENTOS
-- ============================================================================
-- Cobre a view v_lancamentos_com_documentos:
--   • estrutura de seguranca (security_barrier, owner, grants, lista permitida);
--   • matriz view x papel (auditor/sindico/conselho leem; leitor, sem papel e
--     anon nao leem nada — sem contagem e sem indicador);
--   • isolamento entre condominios (o filtro esta DENTRO da view);
--   • ausencia de documento NAO altera valor do lancamento nem status da
--     conciliacao — antes, durante e depois do vinculo.
-- Dados sinteticos, transacao unica com ROLLBACK.
-- ============================================================================

begin;
select extensions.plan(29);

-- ---------------------------------------------------------------------------
-- ESTRUTURA DE SEGURANCA (postgres, sem claims)
-- ---------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int
       from pg_class c
       join pg_namespace n on n.oid = c.relnamespace
      where n.nspname = 'public'
        and c.relname = 'v_lancamentos_com_documentos'
        and c.reloptions @> array['security_barrier=true']),
    1, 'B1 a view existe com security_barrier = true');

select extensions.is(
    (select pg_get_userbyid(c.relowner)
       from pg_class c
       join pg_namespace n on n.oid = c.relnamespace
      where n.nspname = 'public'
        and c.relname = 'v_lancamentos_com_documentos'),
    'app_owner', 'B2 owner da view e app_owner');

select extensions.is(
    has_table_privilege('authenticated', 'public.v_lancamentos_com_documentos', 'SELECT'),
    true, 'B3 authenticated tem SELECT na view');

select extensions.is(
    has_table_privilege('anon', 'public.v_lancamentos_com_documentos', 'SELECT'),
    false, 'B4 anon nao tem SELECT na view');

select extensions.is(
    (select count(*)::int from public.config_grants_permitidos
      where schema_nome = 'public'
        and objeto_nome = 'v_lancamentos_com_documentos'
        and papel = 'authenticated'
        and privilegios = 'SELECT'),
    1, 'B5 grant da view registrado na lista permitida (drift T42)');

select extensions.ok(
    (select pg_get_viewdef('public.v_lancamentos_com_documentos'::regclass, true)
             like '%fn_acessa_condominio%'),
    'B6 o filtro de tenant esta dentro da view');

-- ---------------------------------------------------------------------------
-- FIXTURE: dois lancamentos no condominio A, um sem e um com documento
-- ---------------------------------------------------------------------------
create temp table tmp_comp as
select c.id as competencia_id, c.ano, c.mes,
       (select id from public.fundos
         where condominio_id = public.test_cond_a() and codigo = 'CC' limit 1) as fundo_id
  from public.competencias c
 where c.condominio_id = public.test_cond_a()
 order by c.ano desc, c.mes desc
 limit 1;

insert into public.lancamentos (
    condominio_id, competencia_id, fundo_id, data_lancamento, valor,
    tipo_movimento, historico, codigo_conta, descricao_conta, fonte_id,
    hash_arquivo, arquivo_nome, linha_origem, chave_natural
)
select public.test_cond_a(), competencia_id, fundo_id, current_date, 123.45,
       'debito', 'ETAPA B sem documento', '1647', 'MANUTENCOES DIVERSAS',
       (select id from public.fontes_importacao
         where condominio_id = public.test_cond_a() limit 1),
       'hash-etapab-sem', 'teste.xls', 1, 'chave-etapab-sem'
  from tmp_comp
where not exists (select 1 from public.lancamentos
                   where chave_natural = 'chave-etapab-sem');

insert into public.lancamentos (
    condominio_id, competencia_id, fundo_id, data_lancamento, valor,
    tipo_movimento, historico, codigo_conta, descricao_conta, fonte_id,
    hash_arquivo, arquivo_nome, linha_origem, chave_natural
)
select public.test_cond_a(), competencia_id, fundo_id, current_date, 678.90,
       'debito', 'ETAPA B com documento', '1647', 'MANUTENCOES DIVERSAS',
       (select id from public.fontes_importacao
         where condominio_id = public.test_cond_a() limit 1),
       'hash-etapab-com', 'teste.xls', 2, 'chave-etapab-com'
  from tmp_comp
where not exists (select 1 from public.lancamentos
                   where chave_natural = 'chave-etapab-com');

create temp table tmp_lanc as
select id, valor, competencia_id, fundo_id
  from public.lancamentos
 where chave_natural in ('chave-etapab-sem', 'chave-etapab-com');

insert into public.conciliacoes (
    condominio_id, competencia_id, fundo_id, status, criado_em
)
select public.test_cond_a(), competencia_id, fundo_id, 'conciliado', now()
  from tmp_comp
on conflict (competencia_id, fundo_id) do update
    set status = excluded.status;


create temp table tmp_antes as
select (select status::text from public.conciliacoes c
         join tmp_comp t on t.competencia_id = c.competencia_id
                        and t.fundo_id = c.fundo_id
        where c.condominio_id = public.test_cond_a() limit 1) as status_conciliacao;

-- As personas autenticadas precisam ler as temporarias (criadas por postgres).
grant select on tmp_comp, tmp_lanc, tmp_antes to authenticated;

insert into public.documentos (
    condominio_id, tipo, titulo, numero, fornecedor, data_documento, valor,
    hash_sha256, caminho
)
values (public.test_cond_a(), 'nota_fiscal', 'NF ETAPA B', 'NF-B-001',
        'Fornecedor Etapa B', current_date, 678.90,
        'hash-etapab-doc-1', 'teste/etapab/doc1.pdf')
on conflict do nothing;

-- Condominio B: lancamento + documento + vinculo CONFIRMADO. Serve para provar
-- que a invisibilidade e do FILTRO da view, nao ausencia de dado.
select public.test_criar_fixture_cond_b();
select public.test_criar_lancamento_cond_b();
insert into public.documentos (
    condominio_id, tipo, titulo, numero, hash_sha256, caminho
)
values (public.test_cond_b(), 'nota_fiscal', 'NF ETAPA B COND B', 'NF-B-002',
        'hash-etapab-doc-b', 'teste/etapab/doc-b.pdf')
on conflict do nothing;
insert into public.documento_lancamento (
    condominio_id, documento_id, lancamento_id, origem_vinculo, status,
    confirmado_por, confirmado_em
)
select public.test_cond_b(),
       (select id from public.documentos where numero = 'NF-B-002' limit 1),
       public.test_pegar_lancamento_cond_b(), 'manual', 'CONFIRMADO',
       (select id from public.perfis limit 1), now()
where not exists (
    select 1 from public.documento_lancamento
     where condominio_id = public.test_cond_b()
       and lancamento_id = public.test_pegar_lancamento_cond_b()
);

-- ---------------------------------------------------------------------------
create temp table tmp_doc as
select id, numero from public.documentos
 where numero in ('NF-B-001', 'NF-B-002');
grant select on tmp_doc to authenticated;

-- AUDITOR: linha sem documento existe, com valor e conciliacao intactos
-- ---------------------------------------------------------------------------
set local role authenticated;
select public.test_set_usuario('auditor@condA.test');

select extensions.is(
    (select count(*)::int from public.v_lancamentos_com_documentos v
       join tmp_lanc t on t.id = v.lancamento_id
      where v.condominio_id = public.test_cond_a()
        and v.situacao_documento = 'SEM_DOCUMENTO'
        and t.valor = 123.45),
    1, 'B7 auditor ve o lancamento sem documento, com o valor de origem');

select extensions.is(
    (select v.situacao_documento from public.v_lancamentos_com_documentos v
       join tmp_lanc t on t.id = v.lancamento_id
      where t.valor = 123.45),
    'SEM_DOCUMENTO', 'B8 sem documento: situacao SEM_DOCUMENTO');

select extensions.is(
    (select v.qtd_documentos_confirmados + v.qtd_documentos_sugeridos
       from public.v_lancamentos_com_documentos v
       join tmp_lanc t on t.id = v.lancamento_id
      where t.valor = 123.45),
    0, 'B9 sem documento: nenhuma contagem');

select extensions.is(
    (select v.valor from public.v_lancamentos_com_documentos v
       join tmp_lanc t on t.id = v.lancamento_id
      where t.valor = 123.45),
    123.45::numeric, 'B10 o valor do lancamento nao e alterado pela ausencia');

select extensions.is(
    (select status::text from public.v_conciliacao c
       join tmp_comp t on t.ano = c.ano and t.mes = c.mes
                      and t.fundo_id = c.fundo_id
      where c.condominio_id = public.test_cond_a()),
    (select status_conciliacao from tmp_antes),
    'B11 status de conciliacao inalterado antes do vinculo');

-- Vinculo manual (CONFIRMADO) no lancamento de 678,90; vinculo automatico
-- (SUGERIDO) no de 123,45. Nenhum dos dois altera valor ou conciliacao.
select public.fn_vincular_documento(
    public.test_cond_a(),
    (select id from tmp_doc where numero = 'NF-B-001'),
    (select id from tmp_lanc where valor = 678.90),
    'manual');

select set_config('test.vin_sugerido',
    (select public.fn_vincular_documento(
        public.test_cond_a(),
        (select id from tmp_doc where numero = 'NF-B-001'),
        (select id from tmp_lanc where valor = 123.45),
        'automatico', 'NF-B-001 linha 1', 0.7) ->> 'vinculo_id'), true);

select extensions.is(
    (select situacao_documento from public.v_lancamentos_com_documentos
      where lancamento_id = (select id from tmp_lanc where valor = 678.90)),
    'CONFIRMADO', 'B12 vinculo manual aparece como CONFIRMADO');

select extensions.is(
    (select qtd_documentos_confirmados from public.v_lancamentos_com_documentos
      where lancamento_id = (select id from tmp_lanc where valor = 678.90)),
    1, 'B13 quantidade de documentos confirmados');

select extensions.is(
    (select situacao_documento from public.v_lancamentos_com_documentos
      where lancamento_id = (select id from tmp_lanc where valor = 123.45)),
    'SUGERIDO', 'B14 sugestao aparece como SUGERIDO');

select extensions.is(
    (select qtd_documentos_sugeridos from public.v_lancamentos_com_documentos
      where lancamento_id = (select id from tmp_lanc where valor = 123.45)),
    1, 'B15 quantidade de documentos sugeridos');

select extensions.is(
    (select valor from public.v_lancamentos_com_documentos
      where lancamento_id = (select id from tmp_lanc where valor = 123.45)),
    123.45::numeric, 'B16 vincular documento NAO muda o valor');

reset role;
create temp table tmp_depois as
select id, valor from public.lancamentos
 where id = (select id from tmp_lanc where valor = 123.45);
grant select on tmp_depois to authenticated;
set local role authenticated;
select public.test_set_usuario('auditor@condA.test');

select extensions.is(
    (select valor from tmp_depois),
    123.45::numeric, 'B17 a tabela de origem NAO e alterada');

select extensions.is(
    (select status::text from public.v_conciliacao c
       join tmp_comp t on t.ano = c.ano and t.mes = c.mes
                      and t.fundo_id = c.fundo_id
      where c.condominio_id = public.test_cond_a()),
    (select status_conciliacao from tmp_antes),
    'B18 vincular documento NAO muda o status de conciliacao');

-- Desvinculacao logica: a sugestao vira REJEITADO e sai da leitura.
select public.fn_rejeitar_vinculo(
    public.test_cond_a(), current_setting('test.vin_sugerido')::uuid);

select extensions.is(
    (select situacao_documento from public.v_lancamentos_com_documentos
      where lancamento_id = (select id from tmp_lanc where valor = 123.45)),
    'SEM_DOCUMENTO', 'B19 REJEITADO nao aparece como documento');

select extensions.is(
    (select valor from public.v_lancamentos_com_documentos
      where lancamento_id = (select id from tmp_lanc where valor = 123.45)),
    123.45::numeric, 'B20 desvincular NAO muda o valor');

select extensions.is(
    (select status::text from public.v_conciliacao c
       join tmp_comp t on t.ano = c.ano and t.mes = c.mes
                      and t.fundo_id = c.fundo_id
      where c.condominio_id = public.test_cond_a()),
    (select status_conciliacao from tmp_antes),
    'B21 desvincular NAO muda o status de conciliacao');

-- ---------------------------------------------------------------------------
-- MATRIZ DE VIEWS x PAPEL
-- ---------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int from public.v_lancamentos_com_documentos v
       join tmp_lanc t on t.id = v.lancamento_id
      where v.condominio_id = public.test_cond_a()),
    2, 'B22 auditor le as duas linhas da fixture no condominio A');

select public.test_set_usuario('leitor@condA.test');
select extensions.is(
    (select count(*)::int from public.v_lancamentos_com_documentos),
    0, 'B23 leitor recebe ZERO linhas (nenhuma contagem de documento)');

select public.test_set_usuario('sempapel@test.test');
select extensions.is(
    (select count(*)::int from public.v_lancamentos_com_documentos),
    0, 'B24 usuario sem vinculo recebe ZERO linhas');

select public.test_set_usuario('sindico@condA.test');
select extensions.ok(
    (select count(*) > 0 from public.v_lancamentos_com_documentos
      where condominio_id = public.test_cond_a()),
    'B25 sindico le as linhas do condominio A');

select public.test_set_usuario('conselho@condA.test');
select extensions.ok(
    (select count(*) > 0 from public.v_lancamentos_com_documentos
      where condominio_id = public.test_cond_a()),
    'B26 conselho fiscal le as linhas do condominio A');

-- Isolamento: o vinculo do condominio B EXISTE na tabela, mas a view do
-- auditor do A nao devolve nenhuma linha de B.
select public.test_set_usuario('auditor@condA.test');
select extensions.is(
    (select count(*)::int from public.v_lancamentos_com_documentos
      where condominio_id = public.test_cond_b()),
    0, 'B27 isolamento: auditor A nao ve linhas do condominio B');

reset role;
select extensions.is(
    (select count(*)::int from public.documento_lancamento
      where condominio_id = public.test_cond_b()
        and status = 'CONFIRMADO'),
    1, 'B28 o vinculo de B existe na tabela (a invisibilidade e da view)');

set local role anon;
select extensions.throws_ok(
    'select count(*) from public.v_lancamentos_com_documentos',
    '42501', null,
    'B29 anon nao pode selecionar a view');

rollback;
