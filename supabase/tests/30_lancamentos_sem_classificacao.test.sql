-- ============================================================================
-- EXTRATO E DASHBOARD NAO DEPENDEM DE CLASSIFICACAO
-- ============================================================================
-- Regra de projeto: o LANCAMENTO e o dado base. Classificacao
-- (lancamento_rubrica) e mapeamento de contas (contas_origem) sao camadas de
-- analise. Lancamento sem classificacao e lancamento com codigo sem
-- mapeamento aparecem normalmente, com valor, saldo e totais intactos.
--
-- Este teste prova, no banco de TESTES, que:
--   * v_lancamentos_com_documentos nao faz JOIN com classificacao/mapeamento;
--   * os dois lancamentos aparecem na view, com o valor de origem;
--   * os totais de debito e a quantidade de lancamentos crescem com eles.
-- Dados sinteticos do condominio A, transacao unica com ROLLBACK.
-- ============================================================================

begin;
select extensions.plan(10);

create temp table tmp_comp as
select c.id as competencia_id, c.ano, c.mes
  from public.competencias c
 where c.condominio_id = public.test_cond_a()
 order by c.ano desc, c.mes desc
 limit 1;

-- Fonte sintetica existente (a mesma usada pelas outras fixtures).
create temp table tmp_fonte as
select id from public.fontes_importacao
 where condominio_id = public.test_cond_a()
 limit 1;

create temp table tmp_fundo as
select id from public.fundos
 where condominio_id = public.test_cond_a() and codigo = 'CC'
 limit 1;

-- ANTES: soma direta em lancamentos (postgres, sem RLS).
create temp table tmp_antes as
select coalesce(sum(l.valor) filter (where l.tipo_movimento = 'debito'), 0) as debitos,
       count(*)::bigint as qtd
  from public.lancamentos l
 where l.condominio_id = public.test_cond_a()
   and l.competencia_id = (select competencia_id from tmp_comp);

-- (1) codigo MAPEADO, mas SEM linha em lancamento_rubrica.
insert into public.lancamentos (
    condominio_id, competencia_id, fundo_id, data_lancamento, valor,
    tipo_movimento, historico, codigo_conta, descricao_conta, fonte_id,
    hash_arquivo, arquivo_nome, linha_origem, chave_natural
)
select public.test_cond_a(), competencia_id, (select id from tmp_fundo),
       current_date, 111.11, 'debito', 'SEM CLASSIFICACAO - teste 30',
       '1002', 'COTAS CONDOMINIAIS', (select id from tmp_fonte),
       'hash-t30-sem-classificacao', 'teste.xls', 901, 'chave-t30-sem-classificacao'
  from tmp_comp
 where not exists (select 1 from public.lancamentos
                    where chave_natural = 'chave-t30-sem-classificacao');

-- (2) codigo SEM MAPEAMENTO em contas_origem, tambem sem classificacao.
insert into public.lancamentos (
    condominio_id, competencia_id, fundo_id, data_lancamento, valor,
    tipo_movimento, historico, codigo_conta, descricao_conta, fonte_id,
    hash_arquivo, arquivo_nome, linha_origem, chave_natural
)
select public.test_cond_a(), competencia_id, (select id from tmp_fundo),
       current_date, 222.22, 'debito', 'CODIGO SEM MAPEAMENTO - teste 30',
       'CODIGO_SEM_MAPEAMENTO', 'CONTA NAO MAPEADA', (select id from tmp_fonte),
       'hash-t30-sem-mapeamento', 'teste.xls', 902, 'chave-t30-sem-mapeamento'
  from tmp_comp
 where not exists (select 1 from public.lancamentos
                    where chave_natural = 'chave-t30-sem-mapeamento');

create temp table tmp_lanc as
select id, valor, codigo_conta
  from public.lancamentos
 where chave_natural in ('chave-t30-sem-classificacao', 'chave-t30-sem-mapeamento');

create temp table tmp_depois as
select coalesce(sum(l.valor) filter (where l.tipo_movimento = 'debito'), 0) as debitos,
       count(*)::bigint as qtd
  from public.lancamentos l
 where l.condominio_id = public.test_cond_a()
   and l.competencia_id = (select competencia_id from tmp_comp);

create temp table tmp_delta as
select d.debitos - a.debitos as debitos, d.qtd - a.qtd as qtd
  from tmp_depois d cross join tmp_antes a;

grant select on tmp_comp, tmp_fonte, tmp_fundo, tmp_antes, tmp_lanc,
                 tmp_depois, tmp_delta to authenticated;

-- A view nao pode depender das camadas de analise.
select extensions.ok(
    (select pg_get_viewdef('public.v_lancamentos_com_documentos'::regclass, true)
              not like '%lancamento_rubrica%'
        and pg_get_viewdef('public.v_lancamentos_com_documentos'::regclass, true)
              not like '%contas_origem%'),
    'C1 a view nao faz JOIN com classificacao nem com mapeamento de contas');

select extensions.is(
    (select qtd from tmp_delta), 2::bigint,
    'C2 a quantidade de lancamentos cresce com os dois lancamentos');

select extensions.is(
    (select debitos from tmp_delta), 333.33::numeric,
    'C3 os debitos crescem com o valor dos dois lancamentos');

select extensions.is(
    (select count(*)::int from public.lancamento_rubrica lr
       join tmp_lanc t on t.id = lr.lancamento_id),
    0, 'C4 nenhum dos dois lancamentos possui classificacao');

-- Leitura pela view, com identidade de auditor do condominio A.
set local role authenticated;
select public.test_set_usuario('auditor@condA.test');

select extensions.is(
    (select count(*)::int from public.v_lancamentos_com_documentos v
       join tmp_lanc t on t.id = v.lancamento_id),
    2, 'C5 os dois lancamentos aparecem na view');

select extensions.is(
    (select count(*)::int from public.v_lancamentos_com_documentos v
       join tmp_lanc t on t.id = v.lancamento_id
      where t.valor = 111.11),
    1, 'C6 o lancamento sem classificacao aparece');

select extensions.is(
    (select count(*)::int from public.v_lancamentos_com_documentos v
       join tmp_lanc t on t.id = v.lancamento_id
      where t.codigo_conta = 'CODIGO_SEM_MAPEAMENTO'),
    1, 'C7 o lancamento com codigo sem mapeamento aparece');

select extensions.is(
    (select v.valor from public.v_lancamentos_com_documentos v
       join tmp_lanc t on t.id = v.lancamento_id
      where t.codigo_conta = 'CODIGO_SEM_MAPEAMENTO'),
    222.22::numeric, 'C8 o valor do lancamento sem mapeamento e preservado');

select extensions.is(
    (select v.codigo_conta from public.v_lancamentos_com_documentos v
       join tmp_lanc t on t.id = v.lancamento_id
      where t.valor = 111.11),
    '1002', 'C9 o codigo de conta e preservado mesmo sem classificacao');

select extensions.is(
    (select v.situacao_documento from public.v_lancamentos_com_documentos v
       join tmp_lanc t on t.id = v.lancamento_id
      where t.valor = 111.11),
    'SEM_DOCUMENTO', 'C10 a ausencia de classificacao nao finge documento');

rollback;
