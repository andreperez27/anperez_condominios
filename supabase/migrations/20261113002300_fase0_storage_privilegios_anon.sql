-- ============================================================================
-- MIGRATION 023 — FASE 1: PRIVILÉGIOS DO `anon` NO STORAGE
-- ============================================================================
-- ACHADO A7 (auditoria de 13/11/2026): o papel `anon` (não autenticado)
-- tem INSERT/UPDATE/DELETE em `storage.objects` e `storage.buckets`.
--
-- DE ONDE VEM O PRIVILÉGIO (investigação de 13/11/2026)
-- ------------------------------------------------------
--   • owner de `storage.objects` .......... `supabase_storage_admin` (papel da
--     plataforma; NAO e superuser);
--   • quem concedeu ....................... o proprio owner (o grantor no ACL e
--     `supabase_storage_admin`) => veio de um GRANT EXPLICITO do template do
--     Storage, e NAO de default privilege (nao existe entrada de default
--     privileges para `supabase_storage_admin` no schema `storage`);
--   • quem cria objeto novo no schema ... `supabase_admin` e
--     `supabase_storage_admin`. O `postgres` NAO tem CREATE no schema
--     `storage` — logo, `ALTER DEFAULT PRIVILEGES FOR ROLE postgres` NAO
--     protege objeto nenhum criado nesse schema;
--   • o `revoke` da migration 01500 nao surtiu: revogar exige ser owner ou
--     ter ADMIN OPTION, e o `postgres` tem apenas GRANT OPTION sobre as
--     PRÓPRIAS concessoes (o `anon` foi concedido pelo owner).
--
-- PROTEÇÃO REAL (e que não depende de privilégio de tabela)
-- -------------------------------------------------------
-- As 4 policies do bucket `anexos` sao `to authenticated`. Nao ha policy
-- nenhuma para `anon` nem para `public` no schema `storage` => o RLS NEGA
-- tudo ao anon, mesmo com o privilegio de tabela. A exposicao real seria
-- uma policy `to anon`/`to public` no `storage.objects` — e o teste
-- automatizado (T-ANON-STORAGE) falha exatamente nesse caso.
--
-- O QUE ESTA MIGRATION FAZ
-- -----------------------
-- 1. TENTA revogar INSERT/UPDATE/DELETE do `anon` em `storage.objects`;
-- 2. VERIFICA o catalogo DEPOIS e registra o resultado real:
--    - se o privilege saiu: NOTICE de sucesso;
--    - se NAO saiu (falta de propriedade): WARNING com o ACL remanescente e
--      a explicacao. NAO e declarado sucesso;
-- 3. TENTA revogar os default privileges de `anon` para os papeis que
--    realmente criam objeto no schema `storage` (`supabase_storage_admin` e
--    `supabase_admin`) — no ambiente local quem pode e o `supabase_admin`
--    (superuser) e o bootstrap faz isso; o `postgres` hospedado nao pode
--    alterar default privileges de outro papel.
--
-- A revogacao pode ser DESFEITA pela plataforma a cada inicializacao do
-- projeto (o template do Storage reaplica o GRANT). Por isso a protecao
-- principal continua sendo o RLS (camada 1), e o bootstrap local (que roda
-- como `supabase_admin`) refaz a revogacao.
--
-- Documento de referencia: docs/AUDITORIA_TECNICA_ANPEREZ_CONDOMINIOS.md (A7)
-- Idempotente: revogar de novo e no-op; a verificacao final e a mesma.
-- ============================================================================

do $$
declare
    v_antes   text;
    v_depois  text;
    v_anon    boolean;
begin
    -- --- 1. estado ANTES (registrado para a evidencia) -------------------
    select c.relacl::text into v_antes
      from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'storage' and c.relname = 'objects';

    -- --- 2. revogacao (pode falhar por falta de propriedade) ------------
    begin
        revoke insert, update, delete on storage.objects from anon;
    exception
        when insufficient_privilege then
            raise warning
                'A7: nao foi possivel revogar o privilegio de anon em storage.objects '
                '(falta de propriedade: o owner e supabase_storage_admin). '
                'A protecao efetiva continua sendo o RLS: o bucket anexos nao tem '
                'policy para anon nem para public. Ver bootstrap 00 (roda como '
                'supabase_admin) e o teste T-ANON-STORAGE.';
    end;

    -- --- 3. verificacao DEPOIS (nunca declarar sucesso sem conferir) ---
    select c.relacl::text into v_depois
      from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'storage' and c.relname = 'objects';

    select has_table_privilege('anon', 'storage.objects', 'INSERT') into v_anon;

    if v_anon then
        raise warning
            'A7: o papel anon AINDA tem privilegio de escrita em storage.objects. '
            'ACL antes : % | ACL depois: %', coalesce(v_antes, '-'), coalesce(v_depois, '-');
    else
        raise notice
            'A7: privilege de escrita do anon removido de storage.objects (ACL: %)',
            coalesce(v_depois, '-');
    end if;
end;
$$;

-- --- 4. default privileges dos papeis que CRIAM objeto no schema storage ---
-- O `postgres` nao tem CREATE no schema `storage`; quem cria e a plataforma.
-- Estes revokes so sobrevivem onde o papel executor puder alterar os defaults
-- de outro papel (local: `supabase_admin`, superuser). No hospedado, o
-- `postgres` nao pode — e a protecao se apoia no RLS (ver o WARNING acima).
do $$
begin
    begin
        execute 'alter default privileges for role supabase_storage_admin in schema storage '
             || 'revoke all on tables from anon';
    exception when insufficient_privilege then
        raise warning
            'A7: nao foi possivel revogar os default privileges de supabase_storage_admin '
            'no schema storage (falta de propriedade). O bootstrap local faz isso.';
    end;

    begin
        execute 'alter default privileges for role supabase_admin in schema storage '
             || 'revoke all on tables from anon';
    exception when insufficient_privilege then
        raise warning
            'A7: nao foi possivel revogar os default privileges de supabase_admin '
            'no schema storage (falta de propriedade). O bootstrap local faz isso.';
    end;
end;
$$;

-- ----------------------------------------------------------------------------
-- CONFERENCIA (o esperado e: nenhuma policy de storage para anon/public, e o
-- anon sem leitura no bucket):
--
--   select policyname, cmd, roles::text
--     from pg_policies
--    where schemaname = 'storage' and (roles::text like '%anon%'
--                                      or roles::text like '%public%');
--   -- esperado: VAZIO
--
--   select has_table_privilege('anon', 'storage.objects', 'INSERT');
--   -- informativo: o RLS e a autoridade (o bucket nao tem policy para anon)
-- ============================================================================
