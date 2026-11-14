-- ============================================================================
-- MIGRATION 024 — FASE 1.1: PRIVILÉGIOS DO `anon` NO STORAGE (CONCLUSÃO)
-- ============================================================================
-- Complementa a migration `20261113002300_fase0_storage_privilegios_anon.sql`
-- (Fase 1). Nenhuma migration antiga foi reescrita: a 02300 permanece como
-- registro do que a Fase 1 aplicou e testou; esta migration carrega o
-- complemento.
--
-- ACHADOS TRATADOS (auditoria complementar de 13/11/2026)
-- -------------------------------------------------------
--   M-1  `storage.buckets` ficou fora da revogação: a 02300 tratava apenas
--        `storage.objects`, e o bootstrap remoto idem. A plataforma concede
--        `ALL` a `anon` nas DUAS tabelas (migration da plataforma
--        `0046-buckets-objects-grants.sql`: `grant all on storage.buckets,
--        storage.objects to service_role, authenticated, anon`), e a `0073`
--        só revoga TRUNCATE/REFERENCES/TRIGGER/MAINTAIN — a escrita fica.
--   B-2  A 02300 verificava só `has_table_privilege(...,'INSERT')` e emitia
--        "privilegio removido" mesmo quando o privilégio nunca existiu (a
--        revogação é idempotente). Aqui a verificação é POR PRIVILÉGIO e POR
--        TABELA, com 4 estados distintos.
--   B-3  Default privilege latente do papel `postgres` no schema `storage`:
--        `pg_default_acl` concede `anon=arwdDxtm` para tabelas criadas pelo
--        `postgres` nesse schema. Hoje é INERTE (o `postgres` não tem CREATE
--        no schema `storage`), mas é uma armadilha.
--
-- O QUE ESTA MIGRATION FAZ
-- -----------------------
-- 1. Para cada tabela (`storage.objects` e `storage.buckets`) e cada
--    privilégio de escrita (INSERT, UPDATE, DELETE): mede ANTES, tenta
--    revogar, mede DEPOIS e classifica o resultado em 4 estados — nunca
--    declara remoção sem comprovação;
-- 2. Revoga o DEFAULT PRIVILEGE latente do PRÓPRIO papel `postgres` no
--    schema `storage` (aplicável onde o papel pode alterar os próprios
--    defaults — local e hospedado);
-- 3. Carrega na lista de grants permitidos as 4 entradas do schema `storage`,
--    para que o teste de drift (T42) compare também o Storage.
--
-- PROPRIEDADE E AUTORIDADE (por que o `postgres` quase não consegue revogar)
-- -------------------------------------------------------------------------
-- O owner de `storage.objects` e `storage.buckets` é `supabase_storage_admin`
-- (papel da plataforma, não superuser). O `anon` foi concedido por esse
-- owner; o `postgres` tem GRANT OPTION apenas sobre os PRÓPRIOS privilégios
-- (os que ele recebeu do owner) — logo NÃO pode revogar a concessão que o
-- owner fez ao `anon`. O resultado é medido e reportado como "AINDA
-- PRESENTE" (ou "NÃO APLICÁVEL"), nunca como sucesso.
--
-- Onde a revogação de fato acontece é no BOOTSTRAP local, que roda como
-- `supabase_admin` (superuser) e pode revogar concessão de qualquer papel.
-- No ambiente HOSPEDADO a revogação não é aplicável pelo `postgres` — e a
-- proteção efetiva continua sendo o RLS: as 4 policies do bucket `anexos`
-- são `to authenticated` e NÃO há policy alguma para `anon`/`public` em
-- todo o schema `storage` (verificado no catálogo), de modo que o RLS nega
-- tudo ao `anon`, mesmo com o privilégio de tabela.
--
-- LIMITAÇÃO CONHECIDA (fora do escopo desta fase)
-- -----------------------------------------------
-- A plataforma também concede `ALL` a `anon` em `storage.buckets_analytics`
-- (migration da plataforma `0038`, linha 29). Essa tabela NÃO tem policy
-- nenhuma → o RLS nega tudo ao `anon` (exposição efetiva = zero), mas o ACL
-- de escrita existe e NÃO é objeto desta fase (o `postgres` também não
-- pode revogá-lo: o owner é `supabase_storage_admin`).
--
-- Idempotente: revogar de novo é no-op; a classificação final cai em
-- "JA_NAO_EXISTIA"; o `ALTER DEFAULT PRIVILEGES` de novo é no-op; o
-- `INSERT ... ON CONFLICT DO NOTHING` não duplica a lista.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. ESQUEMA `storage` — REVOGAÇÃO DO `anon`, POR PRIVILÉGIO E POR TABELA
-- ----------------------------------------------------------------------------
-- A classificação dos 4 estados:
--   REVOGADO ....... o privilégio existia e não existe mais;
--   JA_NAO_EXISTIA .. o privilégio já não estava concedido (nada a fazer);
--   AINDA_PRESENTE .. o privilégio continua lá (o REVOKE não surtiu);
--   NAO_APLICAVEL ... o REVOKE levantou `insufficient_privilege` (o papel
--                     executor não tem autoridade sobre a concessão).
-- ----------------------------------------------------------------------------
do $$
declare
    v_acl_antes text;
    v_acl_depois text;
    v_antes     boolean;
    v_depois    boolean;
    v_erro      text;
    v_estados   text := '';
    v_owner     text;
begin
    select c.relowner::regrole::text into v_owner
      from pg_class c
      join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'storage' and c.relname = 'objects';

    ------------------------------------------------------------------
    -- 1.1 storage.objects
    ------------------------------------------------------------------
    select c.relacl::text into v_acl_antes
      from pg_class c
      join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'storage' and c.relname = 'objects';

    -- INSERT
    select has_table_privilege('anon','storage.objects','INSERT') into v_antes;
    v_erro := null;
    begin
        revoke insert on storage.objects from anon;
    exception when insufficient_privilege then
        v_erro := 'o papel executor nao tem autoridade sobre a concessao';
    end;
    select has_table_privilege('anon','storage.objects','INSERT') into v_depois;
    if v_erro is not null then
        v_estados := v_estados || format(E'\n  - storage.objects / INSERT .... NAO APLICAVEL (%s)', v_erro);
    elsif v_depois then
        v_estados := v_estados || format(E'\n  - storage.objects / INSERT .... AINDA PRESENTE (o owner e %s)', v_owner);
    elsif v_antes then
        v_estados := v_estados || E'\n  - storage.objects / INSERT .... REVOGADO';
    else
        v_estados := v_estados || E'\n  - storage.objects / INSERT .... JA_NAO_EXISTIA';
    end if;

    -- UPDATE
    select has_table_privilege('anon','storage.objects','UPDATE') into v_antes;
    v_erro := null;
    begin
        revoke update on storage.objects from anon;
    exception when insufficient_privilege then
        v_erro := 'o papel executor nao tem autoridade sobre a concessao';
    end;
    select has_table_privilege('anon','storage.objects','UPDATE') into v_depois;
    if v_erro is not null then
        v_estados := v_estados || format(E'\n  - storage.objects / UPDATE .... NAO APLICAVEL (%s)', v_erro);
    elsif v_depois then
        v_estados := v_estados || format(E'\n  - storage.objects / UPDATE .... AINDA PRESENTE (o owner e %s)', v_owner);
    elsif v_antes then
        v_estados := v_estados || E'\n  - storage.objects / UPDATE .... REVOGADO';
    else
        v_estados := v_estados || E'\n  - storage.objects / UPDATE .... JA_NAO_EXISTIA';
    end if;

    -- DELETE
    select has_table_privilege('anon','storage.objects','DELETE') into v_antes;
    v_erro := null;
    begin
        revoke delete on storage.objects from anon;
    exception when insufficient_privilege then
        v_erro := 'o papel executor nao tem autoridade sobre a concessao';
    end;
    select has_table_privilege('anon','storage.objects','DELETE') into v_depois;
    if v_erro is not null then
        v_estados := v_estados || format(E'\n  - storage.objects / DELETE .... NAO APLICAVEL (%s)', v_erro);
    elsif v_depois then
        v_estados := v_estados || format(E'\n  - storage.objects / DELETE .... AINDA PRESENTE (o owner e %s)', v_owner);
    elsif v_antes then
        v_estados := v_estados || E'\n  - storage.objects / DELETE .... REVOGADO';
    else
        v_estados := v_estados || E'\n  - storage.objects / DELETE .... JA_NAO_EXISTIA';
    end if;

    select c.relacl::text into v_acl_depois
      from pg_class c
      join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'storage' and c.relname = 'objects';

    ------------------------------------------------------------------
    -- 1.2 storage.buckets
    ------------------------------------------------------------------
    select c.relacl::text into v_acl_antes
      from pg_class c
      join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'storage' and c.relname = 'buckets';

    -- INSERT
    select has_table_privilege('anon','storage.buckets','INSERT') into v_antes;
    v_erro := null;
    begin
        revoke insert on storage.buckets from anon;
    exception when insufficient_privilege then
        v_erro := 'o papel executor nao tem autoridade sobre a concessao';
    end;
    select has_table_privilege('anon','storage.buckets','INSERT') into v_depois;
    if v_erro is not null then
        v_estados := v_estados || format(E'\n  - storage.buckets / INSERT .... NAO APLICAVEL (%s)', v_erro);
    elsif v_depois then
        v_estados := v_estados || format(E'\n  - storage.buckets / INSERT .... AINDA PRESENTE (o owner e %s)', v_owner);
    elsif v_antes then
        v_estados := v_estados || E'\n  - storage.buckets / INSERT .... REVOGADO';
    else
        v_estados := v_estados || E'\n  - storage.buckets / INSERT .... JA_NAO_EXISTIA';
    end if;

    -- UPDATE
    select has_table_privilege('anon','storage.buckets','UPDATE') into v_antes;
    v_erro := null;
    begin
        revoke update on storage.buckets from anon;
    exception when insufficient_privilege then
        v_erro := 'o papel executor nao tem autoridade sobre a concessao';
    end;
    select has_table_privilege('anon','storage.buckets','UPDATE') into v_depois;
    if v_erro is not null then
        v_estados := v_estados || format(E'\n  - storage.buckets / UPDATE .... NAO APLICAVEL (%s)', v_erro);
    elsif v_depois then
        v_estados := v_estados || format(E'\n  - storage.buckets / UPDATE .... AINDA PRESENTE (o owner e %s)', v_owner);
    elsif v_antes then
        v_estados := v_estados || E'\n  - storage.buckets / UPDATE .... REVOGADO';
    else
        v_estados := v_estados || E'\n  - storage.buckets / UPDATE .... JA_NAO_EXISTIA';
    end if;

    -- DELETE
    select has_table_privilege('anon','storage.buckets','DELETE') into v_antes;
    v_erro := null;
    begin
        revoke delete on storage.buckets from anon;
    exception when insufficient_privilege then
        v_erro := 'o papel executor nao tem autoridade sobre a concessao';
    end;
    select has_table_privilege('anon','storage.buckets','DELETE') into v_depois;
    if v_erro is not null then
        v_estados := v_estados || format(E'\n  - storage.buckets / DELETE .... NAO APLICAVEL (%s)', v_erro);
    elsif v_depois then
        v_estados := v_estados || format(E'\n  - storage.buckets / DELETE .... AINDA PRESENTE (o owner e %s)', v_owner);
    elsif v_antes then
        v_estados := v_estados || E'\n  - storage.buckets / DELETE .... REVOGADO';
    else
        v_estados := v_estados || E'\n  - storage.buckets / DELETE .... JA_NAO_EXISTIA';
    end if;

    select c.relacl::text into v_acl_depois
      from pg_class c
      join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'storage' and c.relname = 'buckets';

    -- O estado por privilégio vai em NOTICE (é informativo). O que reprova é
    -- o teste de drift (T47/T48), não a migration.
    raise notice 'A7.1 - revoke do anon no schema storage, por privilegio:%', v_estados;
    raise notice 'A7.1 - ACL storage.objects antes : %', coalesce(v_acl_antes,'-');
    raise notice 'A7.1 - ACL storage.objects depois: %', coalesce(v_acl_depois,'-');
end;
$$;

-- ----------------------------------------------------------------------------
-- 2. DEFAULT PRIVILEGE LATENTE DO PAPEL `postgres` NO SCHEMA `storage`
-- ----------------------------------------------------------------------------
-- A entrada que existe hoje (verificada no catálogo):
--   postgres | storage | tabelas | {..., anon=arwdDxtm/postgres, ...}
-- Ela é INERTE: `has_schema_privilege('postgres','storage','CREATE') = f`.
-- Se algum dia o `postgres` ganhar CREATE no schema `storage`, toda tabela
-- nova criada por ele nasceria com privilégio total do `anon`.
--
-- QUEM PODE APLICAR: um papel sempre pode alterar os PRÓPRIOS default
-- privileges. Como as migrations rodam como `postgres`, esta revogação é
-- aplicável tanto no ambiente LOCAL quanto no HOSPEDADO — ao contrário da
-- revogação dos privilégios de tabela, que depende do owner.
--
-- REVERSIBILIDADE (exata): o comando inverso, com o mesmo papel e o mesmo
-- grantor, restaura o estado anterior:
--   alter default privileges for role postgres in schema storage
--       grant all on tables to anon;
--
-- ⚠️ O `execute` abaixo usa um LITERAL fixo — não há concatenação de dado
-- externo — e o comando é executado apenas quando o papel executor tem
-- autoridade sobre os defaults do `postgres`.
-- ----------------------------------------------------------------------------
do $$
declare
    v_antes      text;
    v_depois     text;
    v_antes_anon boolean;
    v_depois_anon boolean;
    v_executor   text;
    v_e_proprio  boolean;
    v_e_super    boolean;
    v_erro       text;
begin
    v_executor  := current_user;
    v_e_proprio := (v_executor = 'postgres');
    select r.rolsuper into v_e_super from pg_roles r where r.rolname = v_executor;

    -- estado ANTERIOR (entrada do papel postgres, schema storage, tabelas)
    select coalesce(d.defaclacl::text, '(sem entrada)')
      into v_antes
      from pg_default_acl d
     where d.defaclrole = 'postgres'::regrole
       and d.defaclnamespace = 'storage'::regnamespace
       and d.defaclobjtype = 'r';

    v_antes_anon := (v_antes like '%anon=%');

    if v_e_proprio or v_e_super then
        v_erro := null;
        begin
            execute 'alter default privileges for role postgres in schema storage '
                 || 'revoke all on tables from anon';
        exception when insufficient_privilege then
            v_erro := 'o papel executor nao pode alterar os defaults do papel postgres';
        end;

        select coalesce(d.defaclacl::text, '(sem entrada)')
          into v_depois
          from pg_default_acl d
         where d.defaclrole = 'postgres'::regrole
           and d.defaclnamespace = 'storage'::regnamespace
           and d.defaclobjtype = 'r';

        v_depois_anon := (v_depois like '%anon=%');

        if v_erro is not null then
            raise warning
                'A7.2 - default privilege do postgres no schema storage: NAO APLICAVEL (%s). ACL antes: %',
                v_erro, v_antes;
        elsif v_depois_anon then
            raise warning
                'A7.2 - default privilege do postgres no schema storage: AINDA CONCEDE ACESSO A ANON. ACL antes: % | ACL depois: %',
                v_antes, v_depois;
        elsif v_antes_anon then
            raise notice
                'A7.2 - default privilege do postgres no schema storage: REVOGADO (o anon saiu da entrada). ACL depois: %',
                v_depois;
        else
            raise notice
                'A7.2 - default privilege do postgres no schema storage: JA_NAO CONCEDIA ACESSO A ANON. ACL: %',
                v_depois;
        end if;
    else
        raise warning
            'A7.2 - default privilege do postgres no schema storage: NAO APLICAVEL '
            '(o executor e % e nao e o proprio papel postgres nem superuser). ACL antes: %',
            v_executor, v_antes;
    end if;
end;
$$;

-- ----------------------------------------------------------------------------
-- 3. LISTA DE GRANTS PERMITIDOS — SCHEMA `storage`
-- ----------------------------------------------------------------------------
-- A lista (public.config_grants_permitidos) e multi-schema desde a migration
-- 01600. Estas sao as 4 entradas do Storage:
--
--   * `anon` mantem SELECT (decisao consciente: revogar o SELECT quebraria o
--     mecanismo de bucket publico da plataforma, que depende do privilegio de
--     tabela + policy). A exposicao efetiva e ZERO porque NAO ha policy para
--     `anon`/`public` no schema `storage` — o RLS nega tudo;
--   * `authenticated` mantem a escrita (e o upload do Storage API depende
--     dela) e `service_role` nao e listado porque o teste de drift compara
--     apenas `anon` e `authenticated`.
--
-- O teste de drift (T42) so compara o schema `storage` no ambiente LOCAL
-- (escopo `estrito`): no hospedado, o ACL e ditado pela plataforma e o
-- `postgres` nao pode revoga-lo — la a garantia e o RLS (ver T49).
-- ----------------------------------------------------------------------------
insert into public.config_grants_permitidos (
    schema_nome, objeto_nome, papel, privilegios, justificativa
)
values
    ('storage', 'objects', 'anon', 'SELECT',
     'Leitura negada pelo RLS: nao ha policy para anon/public no schema storage (T49). O SELECT e mantido para nao quebrar o mecanismo de bucket publico da plataforma.'),
    ('storage', 'objects', 'authenticated', 'DELETE,INSERT,SELECT,UPDATE',
     'Escrita no bucket privado (upload/substituicao/exclusao) e leitura, filtrada pelas 4 policies anexos_*. O UPDATE exige papel de auditor (migration 02200).'),
    ('storage', 'buckets', 'anon', 'SELECT',
     'Leitura negada pelo RLS: a tabela nao tem policy alguma, logo o anon nao le bucket nenhum.'),
    ('storage', 'buckets', 'authenticated', 'DELETE,INSERT,SELECT,UPDATE',
     'Concessao da plataforma (migration 0046 do storage-api). Necessaria para o funcionamento do Storage API; o RLS, sem policy, impede o uso direto pelo papel autenticado.')
on conflict (schema_nome, objeto_nome, papel, privilegios) do nothing;

-- ----------------------------------------------------------------------------
-- CONFERENCIA (o resultado esperado no ambiente LOCAL, depois do bootstrap):
--
--   select has_table_privilege('anon','storage.objects','INSERT');   -- false
--   select has_table_privilege('anon','storage.buckets','INSERT');   -- false
--   select count(*) from pg_policies
--    where schemaname = 'storage'
--      and (roles::text like '%anon%' or roles::text like '%public%');  -- 0
--
--   select defaclacl::text from pg_default_acl
--    where defaclrole = 'postgres'::regrole
--      and defaclnamespace = 'storage'::regnamespace
--      and defaclobjtype = 'r';   -- sem 'anon='
-- ============================================================================
