-- ============================================================================
-- ASSINATURA DE PRIVILÉGIOS — IMPRESSÃO DIGITAL DE UM AMBIENTE (Fase 1.4, F4)
-- ============================================================================
-- Objetivo: produzir uma SAÍDA CANÔNICA (determinística, ordenada) do estado
-- de privilégios de um ambiente, para que DOIS ambientes possam ser
-- COMPARADOS entre si.
--
-- POR QUE ISTO EXISTE (achado A-05 da auditoria de prontidão)
-- ----------------------------------------------------------
-- O drift existente (`05_drift_grants.test.sql`) é AUTOCONTIDO: ele compara a
-- LISTA PERMITIDA com as ACLs REAIS **DENTRO** de cada ambiente. Cada
-- ambiente é, portanto, internamente consistente — e a divergência ENTRE eles
-- (o `granularidade_ordem`, que o hospedado tem e o local não tem) **não é
-- vista por ele**.
--
-- Esta assinatura é o complemento: ela descreve o ambiente inteiro, de forma
-- comparável. O `compara_ambientes.py` recebe duas assinaturas e acusa a
-- diferença.
--
-- USO
-- ---
--   psql "$DATABASE_URL" -X -A -t -v ON_ERROR_STOP=1 \
--        -f supabase/tests/drift_entre_ambientes.sql > assinatura.txt
--
--   # LOCAL
--   psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -X -A -t \
--        -v ON_ERROR_STOP=1 -f supabase/tests/drift_entre_ambientes.sql > assinatura.txt
--
--   # HOSPEDADO (Gate C — proibido nesta fase)
--   psql "$DATABASE_URL" -X -A -t -v ON_ERROR_STOP=1 \
--        -f supabase/tests/drift_entre_ambientes.sql > assinatura.txt
--
--   python supabase/tests/compara_ambientes.py local.txt hospedado.txt
--
-- A saída é estável entre execuções (sem `now()`, sem `random()`), para que
-- o diff possa ser lido por humanos E por máquina.
-- ============================================================================

\pset format unaligned
\pset tuples_only on
\pset footer off

-- ---------------------------------------------------------------------------
-- SEÇÃO 1 — PRIVILÉGIOS EFETIVOS POR OBJETO E POR PAPEL
--   P|schema|objeto|relkind|papel|privilegios|owner|rls|force
-- ---------------------------------------------------------------------------
with concessoes as (
    select n.nspname as schema_nome,
           c.relname as objeto,
           c.relkind::text as relkind,
           coalesce(r.rolname, 'PUBLIC') as papel,
           g.privilege_type as privilegio,
           pg_get_userbyid(c.relowner) as owner,
           c.relrowsecurity as rls,
           c.relforcerowsecurity as force_rls
      from pg_class c
      join pg_namespace n on n.oid = c.relnamespace
      cross join lateral aclexplode(coalesce(c.relacl, acldefault(c.relkind, c.relowner))) g
      left join pg_roles r on r.oid = g.grantee
     where n.nspname in ('public', 'storage')
       and c.relkind in ('r', 'v', 'm', 'f', 'S')
       and g.privilege_type <> 'MAINTAIN'
)
select 'P|' || schema_nome || '|' || objeto || '|' || relkind || '|' || papel || '|'
       || string_agg(distinct privilegio, ',' order by privilegio) || '|'
       || owner || '|' || rls || '|' || force_rls
  from concessoes
 group by schema_nome, objeto, relkind, papel, owner, rls, force_rls
 order by schema_nome, objeto, relkind, papel;

-- ---------------------------------------------------------------------------
-- SEÇÃO 2 — DEFAULT PRIVILEGES (o "molde" do schema public)
--   D|owner|objtype|acl
-- ---------------------------------------------------------------------------
select 'D|' || pg_get_userbyid(d.defaclrole) || '|' || d.defaclobjtype::text || '|' || d.defaclacl::text
  from pg_default_acl d
  join pg_namespace n on n.oid = d.defaclnamespace
 where n.nspname = 'public'
 order by 1;

-- ---------------------------------------------------------------------------
-- SEÇÃO 3 — LISTA PERMITIDA (a fonte da verdade do T42)
--   G|schema|objeto|papel|privilegios
-- ---------------------------------------------------------------------------
select 'G|' || schema_nome || '|' || objeto_nome || '|' || papel || '|' || privilegios
  from public.config_grants_permitidos
 order by schema_nome, objeto_nome, papel, privilegios;

-- ---------------------------------------------------------------------------
-- SEÇÃO 4 — FUNÇÕES PRIVILEGIADAS (owner, search_path, SECURITY DEFINER)
--   F|nome|owner|secdef|search_path
-- ---------------------------------------------------------------------------
select 'F|' || p.proname || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef || '|'
       || coalesce(
            (select s from unnest(coalesce(p.proconfig, '{}')) s
              where s like 'search_path=%' limit 1),
            'search_path=INHERIT'
          )
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
   and p.proname not like 'test\_%'
 order by p.proname;

-- ---------------------------------------------------------------------------
-- SEÇÃO 5 — PAPÉIS (os atributos que mudam o que o papel consegue fazer)
--   R|papel|superuser|bypassrls|canlogin|createrole|createdb
-- ---------------------------------------------------------------------------
select 'R|' || rolname || '|' || rolsuper || '|' || rolbypassrls || '|' || rolcanlogin || '|'
       || rolcreaterole || '|' || rolcreatedb
  from pg_roles
 where rolname in ('anon', 'authenticated', 'service_role', 'app_owner', 'app_importador', 'postgres', 'supabase_admin')
 order by rolname;

-- ---------------------------------------------------------------------------
-- SEÇÃO 6 — RLS E POLICIES (a garantia de isolamento, resumida)
--   L|tabela|rls|force|policies
-- ---------------------------------------------------------------------------
select 'L|' || c.relname || '|' || c.relrowsecurity || '|' || c.relforcerowsecurity || '|'
       || coalesce((
            select string_agg(p.policyname || ':' || p.cmd, ',' order by p.policyname)
              from pg_policies p
             where p.schemaname = 'public' and p.tablename = c.relname
          ), '-')
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
 where n.nspname = 'public' and c.relkind = 'r'
 order by c.relname;
