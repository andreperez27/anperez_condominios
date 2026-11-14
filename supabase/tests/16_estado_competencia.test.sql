-- ============================================================================
-- TESTES DE SEGURANÇA — MÁQUINA DE ESTADOS DA COMPETÊNCIA (Fase 1.3, F-03)
-- ============================================================================
-- Garante que:
--   • uma competência que Sofre divergência NÃO continua 'conciliado';
--   • 'sem_fonte' significa ausência de fonte; com fonte válida e sem
--     conciliação completa, o estado é 'importado';
--   • pendência aberta bloqueia a promoção;
--   • a resolução humana (auditor) permite nova avaliação, mas NÃO promove
--     a competência sozinha;
--   • o reprocessamento não duplica pendências nem perde histórico;
--   • erro de processamento não deixa falso estado 'conciliado';
--   • quem não é auditor (ou é auditor de outro condomínio) não transiciona.
-- ============================================================================

begin;
select extensions.plan(17);

-- ----------------------------------------------------------------------------
-- PRE-CONDIÇÃO: o fixture da matriz deixa uma pendência de divergência ABERTA
-- na competência 2026-10 (é o cenário de bloqueio). Este teste começa com
-- ela encerrada, para medir a máquina de estados a partir de um estado
-- conhecido. (A pendência é do fixture; o arquivo roda em transação própria.)
-- ----------------------------------------------------------------------------
delete from public.pendencias
 where condominio_id = '11111111-1111-1111-1111-111111111111'
   and tipo = 'divergencia';

-- ----------------------------------------------------------------------------
-- FIXTURE: balancete do condomínio A (2026-10) espelhando o extrato
--   CC   : COTA 1000,00 | MULTAS 30,00 | TRANSFERENCIA -50,00
--   BENF : TRANSFERENCIA +50,00
--   (os demais fundos do A não têm movimento -> nao_aplicavel)
-- ----------------------------------------------------------------------------
select public.test_criar_balancete_fixture(
    '11111111-1111-1111-1111-111111111111',
    public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10),
    2026, 10, public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'CC'),
    1000.00, 0, 1000.00, 'COTA_CONDOMINIAL', 'COTA_CONDOMINIAL');

select public.test_criar_balancete_fixture(
    '11111111-1111-1111-1111-111111111111',
    public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10),
    2026, 10, public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'CC'),
    30.00, 0, 30.00, 'MULTAS', 'MULTAS');

select public.test_criar_balancete_fixture(
    '11111111-1111-1111-1111-111111111111',
    public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10),
    2026, 10, public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'CC'),
    0, 50, -50.00, 'TRANSFERENCIA_CONTAS', 'TRANSFERENCIA_CONTAS');

select public.test_criar_balancete_fixture(
    '11111111-1111-1111-1111-111111111111',
    public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10),
    2026, 10, public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'BENF'),
    50.00, 0, 50.00, 'TRANSFERENCIA_CONTAS_BENF', 'TRANSFERENCIA_CONTAS');

set local role authenticated;
select public.test_set_usuario('auditor@condA.test');

-- ----------------------------------------------------------------------------
-- T1: reconciliacao com os numeros casados -> fundo conciliado
-- ----------------------------------------------------------------------------
select extensions.is(
    (select c.status::text
       from public.fn_reconciliar_competencia(
           public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)) c
      where c.fundo_id = public.test_id_fundo('11111111-1111-1111-1111-111111111111', 'CC')),
    'conciliado',
    'T1 fundo CC conciliado quando os numeros casam'
);

-- ----------------------------------------------------------------------------
-- T2: a competencia eh promovida (todos os fundos ok, sem pendencia aberta)
-- ----------------------------------------------------------------------------
select extensions.is(
    public.test_status_competencia(
        public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10),
        'balancete'),
    'conciliado',
    'T2 competencia promovida para conciliado'
);

-- ----------------------------------------------------------------------------
-- T3: nova divergencia -> a competencia SAI do estado conciliado
--     (o balancete do CC passa a 1100 em vez de 1000)
-- ----------------------------------------------------------------------------
reset role;
update public.serie_historica_resumo
   set creditos = 1100.00, saldo = 1100.00
 where condominio_id = '11111111-1111-1111-1111-111111111111'
   and ano = 2026 and mes = 10
   and rubrica_alias = 'COTA_CONDOMINIAL';
set local role authenticated;
select public.test_set_usuario('auditor@condA.test');

select public.fn_reconciliar_competencia(
    public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10));

select extensions.is(
    public.test_status_competencia(
        public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10),
        'balancete'),
    'importado',
    'T3 divergencia retira a competencia do estado conciliado (fica importado)'
);

-- ----------------------------------------------------------------------------
-- T4: a divergencia gerou exatamente 1 pendencia aberta
-- ----------------------------------------------------------------------------
reset role;
select extensions.is(
    (select count(*)::int from public.pendencias p
      where p.competencia_id = public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)
        and p.tipo = 'divergencia'
        and p.status in ('aberta', 'em_analise')),
    1,
    'T4 divergencia abre exatamente 1 pendencia'
);

-- ----------------------------------------------------------------------------
-- T5: reprocessamento NAO duplica a pendencia
-- ----------------------------------------------------------------------------
set local role authenticated;
select public.test_set_usuario('auditor@condA.test');
select public.fn_reconciliar_competencia(
    public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10));
reset role;
select extensions.is(
    (select count(*)::int from public.pendencias p
      where p.competencia_id = public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)
        and p.tipo = 'divergencia'
        and p.status in ('aberta', 'em_analise')),
    1,
    'T5 reprocessamento nao duplica a pendencia'
);

-- ----------------------------------------------------------------------------
-- T6: usuario SEM permissao nao transiciona a pendencia
-- ----------------------------------------------------------------------------
set local role authenticated;
select public.test_set_usuario('leitor@condA.test');
select extensions.throws_ok(
    $fn$select public.fn_transicionar_pendencia(
            public.test_id_pendencia_divergencia(
                public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)),
            'resolvida', 'teste')$fn$,
    '42501', null,
    'T6 leitor nao transiciona pendencia'
);

-- ----------------------------------------------------------------------------
-- T7: auditor de OUTRO condominio nao transiciona a pendencia
-- ----------------------------------------------------------------------------
select public.test_set_usuario('auditor@condB.test');
select extensions.throws_ok(
    $fn$select public.fn_transicionar_pendencia(
            public.test_id_pendencia_divergencia(
                public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)),
            'resolvida', 'teste')$fn$,
    '42501', null,
    'T7 auditor de outro condominio nao transiciona pendencia'
);

-- ----------------------------------------------------------------------------
-- T8: auditor do A transiciona a pendencia (resolucao humana)
-- ----------------------------------------------------------------------------
select public.test_set_usuario('auditor@condA.test');
select extensions.lives_ok(
    $fn$select public.fn_transicionar_pendencia(
            public.test_id_pendencia_divergencia(
                public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)),
            'resolvida', 'divergencia revisada manualmente')$fn$,
    'T8 auditor transiciona a pendencia'
);

-- ----------------------------------------------------------------------------
-- T9: resolver a pendencia NAO promove a competencia
-- ----------------------------------------------------------------------------
select extensions.is(
    public.test_status_competencia(
        public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10),
        'balancete'),
    'importado',
    'T9 resolver a pendencia nao promove a competencia'
);

-- ----------------------------------------------------------------------------
-- T10: nova avaliacao (reconciliacao) reavalia e promove quando os numeros
--       voltam a casar
-- ----------------------------------------------------------------------------
reset role;
update public.serie_historica_resumo
   set creditos = 1000.00, saldo = 1000.00
 where condominio_id = '11111111-1111-1111-1111-111111111111'
   and ano = 2026 and mes = 10
   and rubrica_alias = 'COTA_CONDOMINIAL';
set local role authenticated;
select public.test_set_usuario('auditor@condA.test');
select public.fn_reconciliar_competencia(
    public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10));

select extensions.is(
    public.test_status_competencia(
        public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10),
        'balancete'),
    'conciliado',
    'T10 nova avaliacao apos a resolucao volta a promover'
);

-- ----------------------------------------------------------------------------
-- T11: a pendencia resolvida NAO e reaberta pelo reprocessamento
-- ----------------------------------------------------------------------------
reset role;
select extensions.is(
    (select count(*)::int from public.pendencias p
      where p.competencia_id = public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)
        and p.tipo = 'divergencia'
        and p.status in ('aberta', 'em_analise')),
    0,
    'T11 reprocessamento nao reabre a pendencia resolvida'
);

-- ----------------------------------------------------------------------------
-- T12: competencia SEM fonte de balancete -> 'sem_fonte'
-- ----------------------------------------------------------------------------
reset role;
update public.fontes_importacao
   set status = 'erro'
 where condominio_id = '11111111-1111-1111-1111-111111111111'
   and fonte = 'balancete'
   and competencia_id = public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10);
set local role authenticated;
select public.test_set_usuario('auditor@condA.test');
select public.fn_reconciliar_competencia(
    public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10));

select extensions.is(
    public.test_status_competencia(
        public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10),
        'balancete'),
    'sem_fonte',
    'T12 competencia sem fonte valida fica sem_fonte'
);

-- ----------------------------------------------------------------------------
-- T13: erro de processamento -> rollback (nenhum falso 'conciliado')
-- ----------------------------------------------------------------------------
reset role;
update public.fontes_importacao
   set status = 'importado'
 where condominio_id = '11111111-1111-1111-1111-111111111111'
   and fonte = 'balancete'
   and competencia_id = public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10);

create or replace function public.test_erro_processamento()
returns trigger language plpgsql as $fn$
begin
    raise exception 'erro simulado de processamento';
end;
$fn$;

create trigger test_erro_bomba
    before insert on public.conciliacoes_historico
    for each row execute function public.test_erro_processamento();

set local role authenticated;
select public.test_set_usuario('auditor@condA.test');
select extensions.throws_ok(
    $fn$select public.fn_reconciliar_competencia(
            public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10))$fn$,
    'P0001', null,
    'T13 erro de processamento propaga'
);
reset role;

-- o estado NAO pode ter virado 'conciliado' por causa do erro
select extensions.is(
    public.test_status_competencia(
        public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10),
        'balancete'),
    'sem_fonte',
    'T13 erro de processing nao produz falso estado conciliado'
);

-- ----------------------------------------------------------------------------
-- T14: o historico append-only nao perdeu nem duplicou linhas
--      (5 execucoes bem-sucedidas x fundos ativos do condominio)
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int from public.conciliacoes_historico h
      where h.competencia_id = public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)),
    public.test_contar_fundos('11111111-1111-1111-1111-111111111111')::int * 5,
    'T14 historico append-only: 5 execucoes x fundos do condominio'
);

-- ----------------------------------------------------------------------------
-- T15: a transicao ficou registrada na trilha semantica
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int from public.auditoria_log al
      where al.entidade = 'pendencia' and al.acao = 'transicionar'),
    1,
    'T15 a transicao de pendencia ficou na trilha semantica'
);

-- ----------------------------------------------------------------------------
-- T16: a competencia nao foi promovida sem as condicoes (o historico mostra
--       as varias avaliacoes, todas com o estado rebaixado no erro)
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int from public.conciliacoes_historico h
      where h.competencia_id = public.test_id_competencia('11111111-1111-1111-1111-111111111111', 2026, 10)
        and h.txid is null),
    0,
    'T16 toda linha do historico carrega o txid (correlacao)'
);

reset role;
select * from extensions.finish();
rollback;
