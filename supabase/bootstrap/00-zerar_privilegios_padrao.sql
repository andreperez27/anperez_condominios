-- ============================================================================
-- BOOTSTRAP — ZERA OS PRIVILÉGIOS PADRÃO DO SCHEMA public
-- ============================================================================
-- Este script roda UMA VEZ por container, ANTES das migrations.
--
-- POR QUE EXISTE
-- --------------
-- No Supabase local existem DOIS conjuntos de default privileges relevantes:
--
--   1. do papel `postgres`       → é o papel que executa as migrations;
--   2. do papel `supabase_admin` → é o owner padrão de parte dos objetos do
--                                  schema public, e é superuser.
--
-- Ambos concedem, por padrão, privilégio a `anon` e `authenticated` em
-- qualquer tabela, função e sequência criados DEPOIS. Sem revogar, uma
-- tabela nova criada por engano nasceria com SELECT liberado para o leitor —
-- quebrando a garantia de acesso de forma silenciosa.
--
-- POR QUE PRECISA RODAR FORA DAS MIGRATIONS
-- -----------------------------------------
-- No Postgres, cada papel só pode alterar os PRÓPRIOS default privileges.
-- O papel `postgres` NÃO é superuser no Supabase local (só o `supabase_admin`
-- é), então ele recebe:
--
--   ERROR: permission denied to change default privileges
--
-- ao tentar revogar os default privileges do `supabase_admin`.
--
-- Verificado em 11/11/2026: rodando como `supabase_admin`, o revoke funciona.
--
-- COMO EXECUTAR
-- --------------
--   docker exec -i supabase_db_Anperez_Condominios psql -U supabase_admin -d postgres \
--       < supabase\bootstrap\00-zerar_privilegios_padrao.sql
--
-- O script de bootstrap do projeto (supabase/bootstrap/README.md) faz isso
-- automaticamente e registra o resultado no diário de bordo.
--
-- Idempotente: pode rodar quantas vezes for preciso.
-- ============================================================================

\echo '=== zerando default privileges (supabase_admin) ==='

-- ⚠️ POR QUE AS DUAS FORMAS
-- ----------------------
-- O Postgres guarda os default privileges em DUAS entradas independentes:
-- uma GLOBAL (sem cláusula de schema) e uma POR SCHEMA (`in schema public`).
-- As duas são aplicadas a um objeto novo. Por isso é preciso revogar nas
-- DUAS formas:
--
--   • SEM `in schema public` → vale para TODOS os schemas (é o default do
--     role). Sem isso, um objeto criado fora do `public` herdaria o acesso.
--   • COM `in schema public` → limpa a entrada que o Supabase já deixou
--     gravada no schema `public` (que existe desde a criação do projeto).
--
-- Revogar só a global NÃO limpa a entrada por schema — e vice-versa.
alter default privileges for role supabase_admin revoke all on tables    from anon, authenticated;
alter default privileges for role supabase_admin revoke all on functions  from anon, authenticated;
alter default privileges for role supabase_admin revoke all on sequences from anon, authenticated;

alter default privileges for role supabase_admin in schema public revoke all on tables    from anon, authenticated;
alter default privileges for role supabase_admin in schema public revoke all on functions  from anon, authenticated;
alter default privileges for role supabase_admin in schema public revoke all on sequences from anon, authenticated;

-- Funções criadas em `public` nascem SEM EXECUTE de PUBLIC (Fase 1.2, D6).
--
-- ⚠️ O `grant execute ... to service_role` é NECESSÁRIO: o PostgreSQL
-- descarta um default privileges com UM ÚNICO item de ACL (só o owner) e
-- usa o default EMBUTIDO — que para funções é `owner + EXECUTE para PUBLIC`
-- (medido em 13/11/2026). Com o segundo item (service_role, o mesmo papel que
-- o ambiente hospedado já recebe por default), o default passa a valer.
alter default privileges for role supabase_admin in schema public
    revoke execute on functions from public;
alter default privileges for role supabase_admin in schema public
    grant execute on functions to service_role;
alter default privileges for role postgres in schema public
    revoke execute on functions from public;
alter default privileges for role postgres in schema public
    grant execute on functions to service_role;

alter default privileges for role postgres revoke all on tables    from anon, authenticated;
alter default privileges for role postgres revoke all on functions  from anon, authenticated;
alter default privileges for role postgres revoke all on sequences from anon, authenticated;

alter default privileges for role postgres in schema public revoke all on tables    from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on functions  from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on sequences from anon, authenticated;

-- ============================================================================
-- SCHEMA `storage` — PRIVILÉGIOS DO `anon` (achado A7, 13/11/2026)
-- ============================================================================
-- Este script roda como `supabase_admin`, que é SUPERUSER — por isso consegue
-- revogar privilégios concedidos pelo owner da plataforma
-- (`supabase_storage_admin`), coisa que o `postgres` hospedado NÃO consegue.
--
-- O QUE É FEITO:
--   1. revoga INSERT/UPDATE/DELETE do `anon` em `storage.objects` e
--      `storage.buckets`;
--   2. revoga o DEFAULT PRIVILEGE latente do PRÓPRIO papel `postgres` no
--      schema `storage` (achado B-3): hoje existe a entrada
--      `postgres | storage | tabelas` concedendo `anon=arwdDxtm`. Ela é
--      INERTE (o `postgres` não tem CREATE no schema `storage`), mas é uma
--      armadilha: se ele ganhar CREATE, toda tabela nova criada por ele
--      nasceria com privilégio total do `anon`. Um papel sempre pode alterar
--      os PRÓPRIOS defaults — por isso esta revogação é aplicável tanto no
--      local quanto no hospedado;
--   3. revoga os DEFAULT PRIVILEGES do `anon` para os papéis que realmente
--      criam objeto no schema `storage` (`supabase_storage_admin` e
--      `supabase_admin`) — hoje essas entradas NÃO existem, então o revoke
--      é no-op; ficam como camada preventive;
--   4. VERIFICA o catálogo depois e registra o resultado real.
--
-- POR QUE ISSO NÃO É A PROTEÇÃO PRINCIPAL:
--   as 4 policies do bucket `anexos` são `to authenticated` → não há policy
--   nenhuma para `anon`/`public` no schema `storage` → o RLS nega tudo ao
--   `anon`, mesmo com o privilégio de tabela. A revogação é uma camada
--   a mais; a autoridade continua sendo o RLS (que a plataforma não
--   reaplica). E a plataforma pode reaplicar o GRANT a cada inicialização
--   do projeto — por isso este passo é idempotente e o bootstrap deve rodar
--   depois que o ambiente está de pé.
--
-- LIMITAÇÃO CONHECIDA (fora do escopo da Fase 1.1):
--   a plataforma também concede `ALL` a `anon` em `storage.buckets_analytics`
--   (migration da plataforma `0038`). Essa tabela não tem policy nenhuma →
--   o RLS nega tudo ao `anon` (exposição efetiva = zero), mas o ACL de
--   escrita existe e não é reversível pelo `postgres` (o owner é
--   `supabase_storage_admin`).
--
-- Idempotente: pode rodar quantas vezes for preciso.
-- ============================================================================

\echo '=== storage: revogando privilegios de escrita do anon ==='

revoke insert, update, delete on storage.objects from anon;
revoke insert, update, delete on storage.buckets  from anon;

-- Default privilege latente do PRÓPRIO papel `postgres` (B-3): o papel pode
-- sempre alterar os próprios defaults, sem depender de propriedade.
alter default privileges for role postgres in schema storage
    revoke all on tables from anon;

alter default privileges for role supabase_storage_admin in schema storage
    revoke all on tables from anon;
alter default privileges for role supabase_admin in schema storage
    revoke all on tables from anon;

-- VERIFICAÇÃO (o resultado real, não uma promessa):
-- A proteção de verdade é o RLS (nenhuma policy para anon/public); aqui se
-- mede o ACL, que é a camada a mais. A reprovação é feita pelo build, pelos
-- testes T47-T50 do arquivo de drift.
select v.verificacao, v.resultado, v.situacao
  from (
    select 'anon: escrita em storage.objects' as verificacao,
           (select count(*)::int
              from (values ('INSERT'),('UPDATE'),('DELETE')) p(pr)
             where has_table_privilege('anon','storage.objects',p.pr)) as resultado,
           case when (select count(*)
                        from (values ('INSERT'),('UPDATE'),('DELETE')) p(pr)
                       where has_table_privilege('anon','storage.objects',p.pr)) = 0
                then 'ok — o anon nao tem escrita em storage.objects'
                else 'FALHA — o anon tem escrita em storage.objects' end as situacao
    union all
    select 'anon: escrita em storage.buckets',
           (select count(*)::int
              from (values ('INSERT'),('UPDATE'),('DELETE')) p(pr)
             where has_table_privilege('anon','storage.buckets',p.pr)),
           case when (select count(*)
                        from (values ('INSERT'),('UPDATE'),('DELETE')) p(pr)
                       where has_table_privilege('anon','storage.buckets',p.pr)) = 0
                then 'ok — o anon nao tem escrita em storage.buckets'
                else 'FALHA — o anon tem escrita em storage.buckets' end
    union all
    select 'policy de storage para anon/public',
           (select count(*)::int from pg_policies
             where schemaname = 'storage'
               and (roles::text like '%anon%' or roles::text like '%public%')),
           case when (select count(*) from pg_policies
                       where schemaname = 'storage'
                         and (roles::text like '%anon%' or roles::text like '%public%')) = 0
                then 'ok — nenhuma policy expoe o storage ao anon/public'
                else 'FALHA — ha policy de storage para anon/public' end
    union all
    select 'default privilege do postgres no schema storage concede a anon?',
           (select count(*)::int from pg_default_acl d
             where d.defaclrole = 'postgres'::regrole
               and d.defaclnamespace = 'storage'::regnamespace
               and d.defaclobjtype = 'r'
               and d.defaclacl::text like '%anon=%'),
           case when (select count(*) from pg_default_acl d
                       where d.defaclrole = 'postgres'::regrole
                         and d.defaclnamespace = 'storage'::regnamespace
                         and d.defaclobjtype = 'r'
                         and d.defaclacl::text like '%anon=%') = 0
                then 'ok — o default nao concede acesso a anon'
                else 'FALHA — o default concede acesso a anon' end
  ) v;

-- ============================================================================
-- ACESSO DO app_owner AO SCHEMA auth
-- ============================================================================
-- O `app_owner` é o owner das funções SECURITY DEFINER — é ELE quem executa
-- o corpo delas, inclusive o `auth.uid()`. Sem USAGE no schema `auth`, o
-- `auth.uid()` falha com "permission denied for schema auth" (verificado em
-- 11/11/2026).
--
-- O schema `auth` pertence ao `supabase_admin`, e o `postgres` NÃO pode
-- conceder nele ("no privileges were granted for auth"). Por isso o grant
-- é feito aqui, que roda como `supabase_admin`.
grant usage on schema auth to app_owner;
grant execute on function auth.uid() to app_owner;

-- Os helpers de TESTE (supabase/tests/00_preparacao.test.sql) são
-- SECURITY DEFINER com owner = app_owner, e precisam ler `auth.users` para
-- mapear e-mail → id. O schema auth pertence ao supabase_admin, então o
-- grant é feito aqui (que roda como supabase_admin).
grant select on auth.users to app_owner;

-- O schema `extensions` guarda o pgcrypto e o pgtap. Sem USAGE, o
-- `authenticated` não consegue executar as funções do pgTAP nos testes
-- (o `set local role authenticated` remove o acesso implícito).
grant usage on schema extensions to authenticated;
grant execute on all functions in schema extensions to authenticated;

-- O app_importador também precisa de USAGE no schema extensions: é o
-- papel usado no bloco de testes que verifica o comportamento do
-- importador (set role app_importador).
grant usage on schema extensions to app_importador;

-- O app_owner (owner das funções privilegiadas) também precisa de USAGE
-- e EXECUTE no schema extensions: as funções usam digest() do pgcrypto
-- (verificado em 12/11/2026: "permission denied for schema extensions").
grant usage on schema extensions to app_owner;
grant execute on all functions in schema extensions to app_owner;

-- O app_owner é o owner dos helpers de TESTE (supabase/tests/), que criam
-- fixtures: condomínio B com fundos, competência, fonte de importação e
-- lançamentos. Sem estes privilégios o corpo falha com "permission denied
-- for table fundos" (verificado em 12/11/2026).
--
-- ⚠️ ASSIMETRIA CONSCIENTE (Fase 1.2, 13/11/2026)
-- --------------------------------------------
-- Estes grants de escrita existem APENAS aqui, por causa dos helpers de
-- teste, que só existem no ambiente local. NENHUMA função de produção
-- escreve em `competencias`, `fontes_importacao`, `fundos`, `importacoes`,
-- `membros`, `perfis`, `rubricas`, `serie_historica_resumo` (verificado em
-- 13/11/2026: zero ocorrências no corpo das 21 funções de produção).
-- O ambiente hospedado NÃO recebe esses grants: quando uma função de
-- produção exigir essas escritas (importador, convites), o mínimo será
-- concedido NA MESMA migration da RPC que exija, com a validação de tenant
-- dela. Nenhum grant antecipado.
--
-- O e2e REST normal não precisa de nada disso (o caso real de escrita pelo
-- importador é por RPC/planos — ver docs/DIARIO_DE_BORDO.md).
grant insert, update on public.fundos to app_owner;
grant insert, update on public.rubricas to app_owner;
grant insert, update on public.competencias to app_owner;
grant insert, update on public.fontes_importacao to app_owner;
grant insert, update on public.importacoes to app_owner;
grant insert, update on public.membros to app_owner;
grant insert, update on public.perfis to app_owner;
grant insert, update on public.lancamentos to app_owner;
grant insert, update on public.lancamento_rubrica to app_owner;
grant insert, update on public.duplicatas_candidatas to app_owner;
grant insert, update on public.grupos_transferencia to app_owner;
grant insert, update on public.transferencias_internas to app_owner;
grant insert, update on public.anexos to app_owner;
grant insert, update on public.acesso_log to app_owner;
grant insert, update on public.auditoria_log to app_owner;
grant select on public.fundos, public.rubricas, public.competencias,
                public.fontes_importacao, public.importacoes, public.membros,
                public.perfis, public.unidades, public.lancamentos,
                public.lancamento_rubrica, public.duplicatas_candidatas,
                public.grupos_transferencia, public.transferencias_internas,
                public.anexos, public.acesso_log, public.auditoria_log
to app_owner;

\echo '=== estado final dos default privileges ==='
-- ⚠️ Sem filtro de schema: a forma sem `in schema public` vale para todos os
-- schemas (defaclnamespace = 0). O esperado é que NENHUMA linha tenha
-- `anon=` ou `authenticated=` no ACL.
select pg_get_userbyid(d.defaclrole) as papel,
       coalesce(n.nspname, '(todos os schemas)') as schema_nome,
       case d.defaclobjtype
            when 'r' then 'tabela'
            when 'f' then 'funcao'
            when 'S' then 'sequencia'
            else d.defaclobjtype
       end as tipo,
       array_to_string(d.defaclacl, ', ') as acl,
       case
            when d.defaclnamespace <> 0
             and d.defaclnamespace <> 'public'::regnamespace
            then 'fora do escopo (schema do Supabase)'
            when d.defaclacl::text like '%anon=%'
              or d.defaclacl::text like '%authenticated=%'
            then 'CONCEDE ACESSO A ANON/AUTHENTICATED'
            else 'ok'
       end as situacao
  from pg_default_acl d
  left join pg_namespace n on n.oid = d.defaclnamespace
 order by 1, 2, 4;

\echo '=== fim ==='
