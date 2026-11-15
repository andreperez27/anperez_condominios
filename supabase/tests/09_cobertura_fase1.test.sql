-- ============================================================================
-- COBERTURA DA FASE 1 (achados A1, A2, A5, A7) — em pgTAP, como as demais
-- baterias.
-- ============================================================================
-- Roda DEPOIS de 06/07 (o runner chama as fixtures antes de cada arquivo),
-- então os usuários de teste, os condomínios e o fixture de lançamentos já
-- existem.
--
-- O QUE ELE COBRE
--   T-RLS-TODAS .... todas as tabelas do schema public com RLS E FORCE (A1)
--   T-MEMBROS-1/2/3 o membro só vê o PRÓPRIO perfil (regressão do achado
--                     B11, que se mostrou falso positivo)
--   T-SEM-DEB ...... célula de fundo sem débito tem débito numérico (A5)
--   T-SEM-CRE ...... célula de fundo sem crédito tem crédito numérico (A5)
--   T-SOMA-FUNDOS . a soma dos saldos por fundo é igual ao consolidado (A5)
--   T-SOMA-ZERO ... a célula só com crédito tem débito = 0, e não NULL (A5)
--   T-BRUTO-LIQ ... no consolidado, bruto e líquido coincidem
--   T-ANX-LEI ...... leitor não faz UPDATE em objeto do bucket (A2)
--   T-ANX-DEL ...... leitor não faz DELETE em objeto do bucket (A2)
--   T-ANX-AUD ...... auditor faz UPDATE (A2)
--   T-ANX-XC ....... objeto não pode ser movido para outro condomínio (A2)
--   T-ANON-POL ..... nenhuma policy de storage expõe o bucket a anon/public (A7)
--   T-ANON-OBJ ..... o anon não tem escrita no ACL de storage.objects (M-1)
--   T-ANON-BCK ..... o anon não tem escrita no ACL de storage.buckets (M-1)
--   T-DEFAULT-ANON . default privilege do postgres no schema storage sem anon (B-3)
--
-- ⚠️ CONTEXTO OBRIGATÓRIO NAS ASSERÇÕES DE VIEW:
-- as views financeiras filtram por `fn_condominios_do_usuario()`. Sem o GUC do
-- JWT e sem `set local role authenticated`, elas devolvem ZERO linhas e a
-- asserção passa à toa. Por isso as verificações de agregação rodam dentro de
-- uma sessão autenticada de verdade (leitor do condomínio A).
--
-- ⚠️ LIMIAR (regra de supressão, mantida pela migration 01800): uma célula com
-- poucas unidades é SUPRIMIDA e continua devolvendo NULL — isso é o desenho,
-- não o defeito do A5. As asserções de "sem NULL" olham só as células NÃO
-- suprimidas; a distinção entre "suprimido" e "zero" continua possível.
--
-- NOTA: o privilégio de tabela do `anon` em `storage.objects` é residual da
-- plataforma (concessão do owner) e é INFORMATIVO — a exposição efetiva é a
-- policy, que o teste acima exige que seja ZERO.
-- ============================================================================

begin;
select extensions.plan(17);

-- ----------------------------------------------------------------------------
-- T-RLS-TODAS — RLS (e FORCE) em todas as tabelas do schema public
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int
       from pg_class c
       join pg_namespace n on n.oid = c.relnamespace
      where n.nspname = 'public'
        and c.relkind = 'r'
        and (c.relrowsecurity is not true or c.relforcerowsecurity is not true)),
    0,
    'T-RLS-TODAS: todas as tabelas do schema public com RLS e FORCE'
);

-- ----------------------------------------------------------------------------
-- T-MEMBROS — o membro só vê o PRÓPRIO perfil e não alcança a tabela de
-- vínculos (regressão do achado B11, que a auditoria original reportou como
-- policy mais larga — o catalogo mostra que não era).
--
-- ⚠️ `authenticated` NÃO tem GRANT de SELECT em `membros` (o teste de drift
-- T41 confere isso): a leitura direta é recusada pelo Postgres antes do RLS.
-- E em `perfis` o GRANT existe, mas a policy é "só o próprio" — então o
-- membro vê uma linha (a dele) e nenhuma de terceiro.
-- ----------------------------------------------------------------------------
set local role authenticated;
select public.test_set_usuario('leitor@condA.test');

select extensions.throws_ok(
    $fn$select * from public.membros$fn$,
    '42501', null,
    'T-MEMBROS-1: o membro nao le a tabela de vinculos (sem GRANT)'
);

select extensions.is(
    (select count(*)::int from public.perfis),
    1,
    'T-MEMBROS-2: o membro ve apenas o proprio perfil'
);

-- ----------------------------------------------------------------------------
-- T-SEM-DEB / T-SEM-CRE / T-SOMA-FUNDOS / T-SOMA-ZERO — as agregações não
-- devolvem mais NULL (achado A5).
--
-- Antes da correção, o fundo que tinha SÓ crédito (BENFEITORIAS) devolvia
-- `debitos = NULL` e `saldo_movimento = NULL`, e a soma dos saldos por fundo
-- dava 980 contra um consolidado de 1.030 — uma divergência silenciosa de
-- R$ 50 no painel.
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int
       from public.v_resumo_competencia_fundo
      where not suprimido
        and (creditos is null or debitos is null)),
    0,
    'T-SEM-DEB: nenhuma celula NAO suprimida com credito/debito NULL'
);

select extensions.is(
    (select count(*)::int
       from public.v_resumo_competencia_fundo
      where not suprimido
        and saldo_movimento is null),
    0,
    'T-SEM-CRE: nenhuma celula NAO suprimida com saldo NULL'
);

select extensions.is(
    (select coalesce(sum(saldo_movimento), 0)
       from public.v_resumo_competencia_fundo
      where condominio_id = public.test_cond_a()
        and ano = 2026 and mes = 10
        and not suprimido),
    (select coalesce(sum(resultado), 0)
       from public.v_resultado_bruto
      where condominio_id = public.test_cond_a()
        and ano = 2026 and mes = 10
        and not suprimido),
    'T-SOMA-FUNDOS: a soma dos saldos por fundo e igual ao consolidado'
);

select extensions.is(
    (select debitos
       from public.v_resumo_competencia_fundo
      where condominio_id = public.test_cond_a()
        and ano = 2026 and mes = 10
        and fundo_id = public.test_id_fundo(public.test_cond_a(), 'BENF')),
    0::numeric,
    'T-SOMA-ZERO: a celula so com credito tem debito = 0 (e nao NULL)'
);

-- ----------------------------------------------------------------------------
-- T-BRUTO-LIQ — no consolidado, bruto e líquido coincidem por construção
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int
       from public.v_resultado_bruto b
       join public.v_resultado_liquido l
         on l.condominio_id = b.condominio_id
        and l.ano = b.ano and l.mes = b.mes
      where b.creditos is distinct from l.creditos
         or b.debitos is distinct from l.debitos
         or b.resultado is distinct from l.resultado),
    0,
    'T-BRUTO-LIQ: bruto e liquido consolidados coincidem'
);

reset role;

-- ----------------------------------------------------------------------------
-- T-MEMBROS-3 — nenhuma view expõe dados de perfis ou de membros
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int
       from pg_class c
       join pg_namespace n on n.oid = c.relnamespace
      where n.nspname = 'public'
        and c.relkind = 'v'
        and (pg_get_viewdef(c.oid, true) like '%public.perfis%'
             or pg_get_viewdef(c.oid, true) like '%public.membros%')),
    0,
    'T-MEMBROS-3: nenhuma view expoe dados de perfis ou de membros'
);

-- ----------------------------------------------------------------------------
-- T-ANX-* — a policy de UPDATE do bucket `anexos` (achado A2)
--
-- ⚠️ COMO A VISIBILIDADE DO STORAGE FUNCIONA (medido em 13/11/2026):
-- a policy de leitura do bucket exige `fn_anexo_acessivel(name)`, que procura
-- o REGISTRO do anexo na tabela `anexos` pelo caminho. Um objeto que não tem
-- registro NÃO é visível para ninguém (nem para o auditor) — e o UPDATE
-- silenciosamente afeta 0 linhas, SEM erro.
--
-- Por isso o teste usa um caminho que TEM registro no fixture e mede QUANTAS
-- LINHAS foram afetadas (funcoes pg_temp, que rodam com os direitos de quem
-- chama — a RLS continua valendo):
--   • leitor  -> não vê o anexo bloqueado e, mesmo se visse, não tem papel
--                de auditor -> 0 linhas afetadas (sem erro);
--   • auditor -> vê e tem papel -> 1 linha afetada;
--   • auditor -> mover para o path de OUTRO condomínio -> o WITH CHECK
--                bloqueia (erro 42501).
--
-- O DELETE direto é bloqueado pela TRAVA DA PLATAFORMA
-- (`storage.protect_delete()`: "Direct deletion from storage tables is not
-- allowed"), que dispara ANTES do RLS. Por isso o teste do DELETE aceita
-- qualquer recusação (a trava OU a policy `anexos_remocao`, que exige papel
-- de auditor) e verifica o que importa: o objeto NÃO foi apagado.
-- A recusa pela API (HTTP 403) é verificada no e2e de storage.
-- ----------------------------------------------------------------------------
create or replace function pg_temp.teste_update_objeto(p_id uuid) returns int
language plpgsql as $fn$
declare v int;
begin
    update storage.objects set updated_at = now() where id = p_id;
    get diagnostics v = row_count;
    return v;
end;
$fn$;

create or replace function pg_temp.teste_delete_objeto(p_id uuid) returns text
language plpgsql as $fn$
declare v int; v_estado text;
begin
    begin
        delete from storage.objects where id = p_id;
        get diagnostics v = row_count;
        return 'apagou:' || v::text;
    exception when others then
        get stacked diagnostics v_estado = RETURNED_SQLSTATE;
        return 'erro:' || v_estado;
    end;
end;
$fn$;

-- o objeto de teste é criado aqui; a transação faz rollback de tudo no fim.
--
-- ⚠️ O caminho é ÚNICO por execução (uuid) porque o storage tem índice único
-- em (bucket_id, name) e a plataforma bloqueia DELETE direto em
-- storage.objects. Como a visibilidade depende do REGISTRO em `anexos`, o
-- teste registra um anexo de teste com o mesmo caminho — a transação faz
-- rollback dele junto com o resto.
select set_config(
    'test.caminho_teste',
    '11111111-1111-1111-1111-111111111111/teste-fase1-' || gen_random_uuid()::text || '.pdf',
    true);

insert into public.anexos (
    condominio_id, fonte_id, pagina, rotulo, hash_sha256, caminho, status
)
select public.test_cond_a(),
       (select a.fonte_id
          from public.anexos a
         where a.caminho = '11111111-1111-1111-1111-111111111111/anexo-1.pdf'),
       99,
       'teste da fase 1',
       'hash-teste-fase1',
       current_setting('test.caminho_teste'),
       'vinculado';

select set_config(
    'test.objeto_storage',
    (select gen_random_uuid()::text),
    true);

insert into storage.objects (id, bucket_id, name, owner)
select current_setting('test.objeto_storage')::uuid,
       'anexos',
       current_setting('test.caminho_teste'),
       (select u.id from auth.users u where u.email = 'auditor@condA.test');

-- leitor: UPDATE não pode alterar nada
set local role authenticated;
select public.test_set_usuario('leitor@condA.test');

select extensions.is(
    pg_temp.teste_update_objeto(current_setting('test.objeto_storage')::uuid),
    0,
    'T-ANX-LEI: leitor nao altera objeto do bucket (0 linhas afetadas)'
);

-- leitor: DELETE não pode apagar nada
select extensions.isnt(
    pg_temp.teste_delete_objeto(current_setting('test.objeto_storage')::uuid),
    'apagou:1',
    'T-ANX-DEL: leitor nao apaga objeto do bucket'
);

reset role;

-- auditor: UPDATE permitido (1 linha afetada)
set local role authenticated;
select public.test_set_usuario('auditor@condA.test');

select extensions.is(
    pg_temp.teste_update_objeto(current_setting('test.objeto_storage')::uuid),
    1,
    'T-ANX-AUD: auditor altera objeto do bucket (1 linha afetada)'
);

-- o objeto NÃO pode ser movido para o path de OUTRO condomínio
-- (o WITH CHECK da policy é avaliado na linha nova: o novo path precisa
--  satisfazer a policy também)
select extensions.throws_ok(
    $fn$update storage.objects
          set name = '99999999-9999-9999-9999-999999999999/teste-fase1.pdf'
        where id = current_setting('test.objeto_storage')::uuid$fn$,
    '42501', null,
    'T-ANX-XC: o objeto nao pode mudar de condominio'
);

reset role;

-- ----------------------------------------------------------------------------
-- T-ANON-POL — nenhuma policy de storage expõe o bucket a anon/public
-- (a exposição EFETIVA do anon é esta; o privilégio de tabela é residual da
--  plataforma e não abre acesso sem policy)
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int
       from pg_policies
      where schemaname = 'storage'
        and (roles::text like '%anon%' or roles::text like '%public%')),
    0,
    'T-ANON-POL: nenhuma policy de storage expoe anon/public'
);

-- ----------------------------------------------------------------------------
-- T-ANON-OBJ / T-ANON-BCK — ACL do `anon` no schema `storage` (Fase 1.1)
--
-- O T-ANON-POL acima prova que não há POLICY para anon/public; estes dois
-- provam que o `anon` também não tem PRIVILÉGIO DE ESCRITA no ACL das duas
-- tabelas do bucket. São coisas diferentes: o ACL é o que o Postgres autoriza;
-- a policy é o que o RLS permite. A exposição efetiva é zero quando as duas
-- condições valem (o teste de drift mede também o acesso efetivo: o `anon`
-- não lê NENHUMA linha).
--
-- No ambiente LOCAL o bootstrap (roda como `supabase_admin`, superuser)
-- revoga a escrita do `anon` nas DUAS tabelas. No ambiente HOSPEDADO a
-- revogação não é aplicável pelo `postgres` (o owner é
-- `supabase_storage_admin`) → o privilégio residual é aceito e o teste
-- remoto o registra como INFORMATIVO (não reprova por algo fora do
-- alcance do executor).
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int
       from (values ('INSERT'), ('UPDATE'), ('DELETE')) p(pr)
      where has_table_privilege('anon', 'storage.objects', p.pr)),
    0,
    'T-ANON-OBJ: anon sem INSERT/UPDATE/DELETE em storage.objects (ACL)'
);

select extensions.is(
    (select count(*)::int
       from (values ('INSERT'), ('UPDATE'), ('DELETE')) p(pr)
      where has_table_privilege('anon', 'storage.buckets', p.pr)),
    0,
    'T-ANON-BCK: anon sem INSERT/UPDATE/DELETE em storage.buckets (ACL)'
);

-- ----------------------------------------------------------------------------
-- T-DEFAULT-ANON — default privilege do `postgres` no schema `storage`
-- ----------------------------------------------------------------------------
-- A entrada `postgres | storage | tabelas` concedia `anon=arwdDxtm`. É inerte
-- (o `postgres` não tem CREATE no schema `storage`), mas é uma armadilha: se
-- ele ganhar CREATE, toda tabela nova criada por ele nasceria com privilégio
-- total do `anon`. A revogação do default do PRÓPRIO papel é aplicável no
-- local e no hospedado.
-- ----------------------------------------------------------------------------
select extensions.is(
    (select count(*)::int
       from pg_default_acl d
      where d.defaclrole = 'postgres'::regrole
        and d.defaclnamespace = 'storage'::regnamespace
        and d.defaclobjtype = 'r'
        and d.defaclacl::text like '%anon=%'),
    0,
    'T-DEFAULT-ANON: default privilege do postgres no schema storage nao da acesso a anon'
);

select * from finish();
rollback;
