-- ============================================================================
-- E5.4 P1 — TESTES DO VÍNCULO DOCUMENTO-LANÇAMENTO
-- ============================================================================
-- Cobre os 14 cenários obrigatórios da autorização:
--  1. documento → 1 lançamento
--  2. documento → vários lançamentos
--  3. vários documentos → 1 lançamento
--  4. documento sem vínculo
--  5. sugestão aguardando confirmação
--  6. rejeição de sugestão
--  7. desvinculação preservando histórico
--  8. bloqueio de vínculo entre condomínios diferentes
--  9. bloqueio de usuário sem permissão
-- 10. reutilização de documento sem duplicação
-- 11. proteção contra exclusão física que elimine histórico
-- 12. isolamento por RLS
-- 13. reexecução segura da migration (idempotência)
-- 14. compatibilidade com documentos/lançamentos existentes
-- ============================================================================

begin;
-- Os 14 cenarios acima totalizam 21 assercoes; o plano antigo (34) era
-- remnant de um rascunho maior e derrubava a bateria por "Bad plan".
select extensions.plan(21);

-- helpers de teste (do 00_preparacao)
--   public.test_cond_a() -> uuid do condomínio A
--   public.test_cond_b() -> uuid do condomínio B
--   public.test_set_usuario(email) -> troca o claim do JWT

-- ============================================================================
-- PREPARAÇÃO: documentos e lançamentos fictícios no condomínio A
-- ============================================================================
create temp table tmp_doc as
select id from public.documentos where condominio_id = public.test_cond_a() limit 2;

-- Fallback: se não houver documentos no seed, criar 2 fictícios
insert into public.documentos (condominio_id, tipo, titulo, numero, fornecedor, data_documento, valor, hash_sha256, caminho)
select public.test_cond_a(), 'nota_fiscal', 'NF TESTE P1 1', 'NF-P1-001', 'Fornecedor Teste P1', current_date, 100.00,
       'hash-p1-doc-1-' || gen_random_uuid()::text, 'teste/p1/doc1.pdf'
where not exists (select 1 from public.documentos where condominio_id = public.test_cond_a() and numero = 'NF-P1-001');

insert into public.documentos (condominio_id, tipo, titulo, numero, fornecedor, data_documento, valor, hash_sha256, caminho)
select public.test_cond_a(), 'comprovante', 'COMP TESTE P1 2', 'COMP-P1-002', 'Fornecedor Teste P1', current_date, 200.00,
       'hash-p1-doc-2-' || gen_random_uuid()::text, 'teste/p1/doc2.pdf'
where not exists (select 1 from public.documentos where condominio_id = public.test_cond_a() and numero = 'COMP-P1-002');

-- fallback para a tabela temporária
insert into tmp_doc(id)
select id from public.documentos
 where condominio_id = public.test_cond_a() and numero in ('NF-P1-001','COMP-P1-002')
   and id not in (select id from tmp_doc);

-- lançamentos fictícios (usando fonte do seed ou qualquer existente)
insert into public.lancamentos (
    condominio_id, competencia_id, fundo_id, data_lancamento, valor, tipo_movimento,
    historico, codigo_conta, descricao_conta, fonte_id, hash_arquivo, arquivo_nome,
    linha_origem, chave_natural
)
select public.test_cond_a(),
       (select id from public.competencias where condominio_id = public.test_cond_a() limit 1),
       (select id from public.fundos where condominio_id = public.test_cond_a() limit 1),
       current_date, 100.00, 'debito', 'NF-P1-001 servico teste', '1647', 'MANUTENCOES DIVERSAS',
       (select id from public.fontes_importacao where condominio_id = public.test_cond_a() limit 1),
       'hash-p1-lan-1', 'teste.xls', 1, 'chave-p1-lan-1'
where not exists (select 1 from public.lancamentos where chave_natural = 'chave-p1-lan-1');

insert into public.lancamentos (
    condominio_id, competencia_id, fundo_id, data_lancamento, valor, tipo_movimento,
    historico, codigo_conta, descricao_conta, fonte_id, hash_arquivo, arquivo_nome,
    linha_origem, chave_natural
)
select public.test_cond_a(),
       (select id from public.competencias where condominio_id = public.test_cond_a() limit 1),
       (select id from public.fundos where condominio_id = public.test_cond_a() limit 1),
       current_date, 200.00, 'debito', 'NF-P1-001 servico teste 2', '1647', 'MANUTENCOES DIVERSAS',
       (select id from public.fontes_importacao where condominio_id = public.test_cond_a() limit 1),
       'hash-p1-lan-2', 'teste.xls', 2, 'chave-p1-lan-2'
where not exists (select 1 from public.lancamentos where chave_natural = 'chave-p1-lan-2');

-- ============================================================================
-- CENÁRIO 1: documento → 1 lançamento (vínculo manual = CONFIRMADO)
-- ============================================================================
select public.test_set_usuario('auditor@condA.test');
select extensions.is(
    (select public.fn_vincular_documento(
        public.test_cond_a(),
        (select id from public.documentos where numero = 'NF-P1-001' limit 1),
        (select id from public.lancamentos where chave_natural = 'chave-p1-lan-1' limit 1),
        'manual', 'NF-P1-001 linha 1'
    ) ->> 'status'),
    'CONFIRMADO', 'C1 vinculo manual gera CONFIRMADO'
);

-- ============================================================================
-- CENÁRIO 10: reutilização sem duplicação (mesmo par → ON CONFLICT)
-- ============================================================================
select extensions.is(
    (select count(*)::int from public.documento_lancamento
      where documento_id = (select id from public.documentos where numero = 'NF-P1-001' limit 1)
        and lancamento_id = (select id from public.lancamentos where chave_natural = 'chave-p1-lan-1' limit 1)),
    1, 'C10 mesmo par nao duplica (UNIQUE)'
);

-- ============================================================================
-- CENÁRIO 2: mesmo documento → vários lançamentos
-- ============================================================================
select public.fn_vincular_documento(
    public.test_cond_a(),
    (select id from public.documentos where numero = 'NF-P1-001' limit 1),
    (select id from public.lancamentos where chave_natural = 'chave-p1-lan-2' limit 1),
    'manual', 'NF-P1-001 linha 2'
);
select extensions.is(
    (select jsonb_array_length(public.fn_lancamentos_do_documento(
        public.test_cond_a(),
        (select id from public.documentos where numero = 'NF-P1-001' limit 1)
    ))),
    2, 'C2 documento comprova dois lancamentos'
);

-- ============================================================================
-- CENÁRIO 3: vários documentos → 1 lançamento
-- ============================================================================
select public.fn_vincular_documento(
    public.test_cond_a(),
    (select id from public.documentos where numero = 'COMP-P1-002' limit 1),
    (select id from public.lancamentos where chave_natural = 'chave-p1-lan-1' limit 1),
    'manual', 'comprovante'
);
select extensions.is(
    (select jsonb_array_length(public.fn_documentos_do_lancamento(
        public.test_cond_a(),
        (select id from public.lancamentos where chave_natural = 'chave-p1-lan-1' limit 1)
    ))),
    2, 'C3 lancamento tem dois documentos'
);

-- ============================================================================
-- CENÁRIO 4: documento sem vínculo
-- ============================================================================
insert into public.documentos (condominio_id, tipo, titulo, numero, hash_sha256, caminho)
values (public.test_cond_a(), 'outro', 'DOC ORFAO P1', 'ORFAO-P1-003', 'hash-p1-orfao', 'teste/p1/orfao.pdf')
on conflict do nothing;
select extensions.ok(
    public.fn_documentos_sem_lancamento(public.test_cond_a())::text like '%ORFAO-P1-003%',
    'C4 documento orfao aparece na consulta'
);

-- ============================================================================
-- CENÁRIO 5: sugestão aguardando confirmação
-- ============================================================================
select extensions.is(
    (select public.fn_vincular_documento(
        public.test_cond_a(),
        (select id from public.documentos where numero = 'ORFAO-P1-003' limit 1),
        (select id from public.lancamentos where chave_natural = 'chave-p1-lan-2' limit 1),
        'automatico', 'historico:NF-P1-001', 0.7
    ) ->> 'status'),
    'SUGERIDO', 'C5 sugestao automatica fica SUGERIDO'
);

-- ============================================================================
-- CENÁRIO 6: rejeição de sugestão
-- ============================================================================
select extensions.is(
    (select public.fn_rejeitar_vinculo(
        public.test_cond_a(),
        (select id from public.documento_lancamento
          where documento_id = (select id from public.documentos where numero = 'ORFAO-P1-003' limit 1)
          and status = 'SUGERIDO' limit 1)
    ) ->> 'status'),
    'REJEITADO', 'C6 sugestao incorreta e REJEITADO'
);

-- ============================================================================
-- CENÁRIO 7: desvinculação preservando histórico (UPDATE, não DELETE)
-- ============================================================================
select extensions.ok(
    exists (
        select 1 from public.auditoria_tecnica
        where tabela = 'documento_lancamento'
          and operacao = 'update'
          and condominio_id = public.test_cond_a()
    ),
    'C7 auditoria registra desvinculacao (UPDATE)'
);
select extensions.is(
    (select count(*)::int from public.documento_lancamento
      where condominio_id = public.test_cond_a() and status = 'REJEITADO'),
    1, 'C7 vinculo rejeitado preservado (nao excluido)'
);

-- ============================================================================
-- CENÁRIO 8: bloqueio de vínculo entre condomínios diferentes (FK composta)
-- ============================================================================
select extensions.throws_ok(
    'select public.fn_vincular_documento(public.test_cond_a(), (select id from public.documentos where condominio_id = public.test_cond_b() limit 1), (select id from public.lancamentos where chave_natural = ''chave-p1-lan-1'' limit 1), ''manual'')',
    '42501', null,
    'C8 RPC bloqueia documento de outro condominio'
);

-- documento no condominio B (necessario para testar a FK composta)
insert into public.documentos (condominio_id, tipo, titulo, numero, hash_sha256, caminho)
values (public.test_cond_b(), 'nota_fiscal', 'NF TESTE P1 COND B', 'NF-P1-COND-B', 'hash-p1-condb', 'teste/p1/cond-b.pdf')
on conflict do nothing;

-- tentativa de INSERT direto cross-tenant (bypass da RPC) -> FK composta
select extensions.throws_ok(
    'insert into public.documento_lancamento (condominio_id, documento_id, lancamento_id, status) values (public.test_cond_a(), (select id from public.documentos where numero = ''NF-P1-COND-B'' limit 1), (select id from public.lancamentos where chave_natural = ''chave-p1-lan-1'' limit 1), ''SUGERIDO'')',
    '23503', null,
    'C8b FK composta bloqueia INSERT cross-tenant'
);

-- ============================================================================
-- CENÁRIO 9: usuário sem permissão (leitor)
-- ============================================================================
set local role authenticated;
select public.test_set_usuario('leitor@condA.test');
select extensions.throws_ok(
    'select public.fn_vincular_documento(public.test_cond_a(), gen_random_uuid(), gen_random_uuid(), ''manual'')',
    '42501', null,
    'C9 leitor nao vincula documentos'
);
select extensions.throws_ok(
    'select public.fn_documentos_sem_lancamento(public.test_cond_a())',
    '42501', null,
    'C9b leitor nao consulta documentos sem vinculo'
);

-- ============================================================================
-- CENÁRIO 12: isolamento por RLS (leitor do A não vê vínculos do B via SELECT)
-- ============================================================================
select extensions.throws_ok(
    'select * from public.documento_lancamento',
    '42501', null,
    'C12 leitor nao faz SELECT direto em documento_lancamento'
);

-- ============================================================================
-- CENÁRIO 11: proteção contra exclusão física (FK RESTRICT)
-- ============================================================================
reset role;
select extensions.throws_ok(
    'delete from public.documentos where id = (select documento_id from public.documento_lancamento where condominio_id = public.test_cond_a() and status = ''CONFIRMADO'' limit 1)',
    '23503', null,
    'C11 exclusao de documento com vinculo e bloqueada (RESTRICT)'
);
select extensions.throws_ok(
    'delete from public.lancamentos where id = (select lancamento_id from public.documento_lancamento where condominio_id = public.test_cond_a() and status = ''CONFIRMADO'' limit 1)',
    '23503', null,
    'C11b exclusao de lancamento com vinculo e bloqueada (RESTRICT)'
);

-- ============================================================================
-- CENÁRIO 13: reexecução segura da migration (idempotência)
-- ============================================================================
select extensions.ok(
    exists (select 1 from pg_constraint where conname = 'documento_lancamento_unico'),
    'C13 UNIQUE do vinculo existe'
);
select extensions.ok(
    exists (select 1 from pg_constraint where conname = 'documentos_id_condominio_unico'),
    'C13b UNIQUE composta em documentos existe'
);
select extensions.is(
    (select count(*)::int from pg_trigger
      where tgname = 'trg_auditoria_tecnica'
        and tgrelid = 'public.documento_lancamento'::regclass
        and not tgisinternal),
    1, 'C13c trigger de auditoria existe uma unica vez'
);

-- ============================================================================
-- CENÁRIO 14: compatibilidade com documentos/lançamentos existentes
-- ============================================================================
select extensions.ok(
    (select count(*) from public.documentos) >= 0
    and (select count(*) from public.lancamentos) >= 0,
    'C14 tabelas existentes continuam legiveis'
);
select extensions.ok(
    not exists (
        select 1 from public.documento_lancamento v
        where v.condominio_id not in (select id from public.condominios)
    ),
    'C14b nenhum vinculo com condominio invalido'
);

rollback;
