-- ============================================================================
-- BOOTSTRAP REMOTO — O QUE O `postgres` PODE FAZER
-- ============================================================================
-- Para o banco HOSPEDADO (https://aejuoiwxzzsxmhhizwau.supabase.co).
--
-- ⚠️ ESTE NÃO É O BOOTSTRAP LOCAL.
--    O bootstrap local (00-zerar_privilegios_padrao.sql) roda como
--    `supabase_admin` e faz coisas que o `postgres` hospedado NÃO PODE:
--      1. zerar os default privileges do papel `supabase_admin`;
--      2. conceder no schema `auth`.
--    No hospedado, `supabase_admin` não é acessível por senha.
--
-- COMO USAR
-- ---------
--   Dashboard > SQL Editor > cole este arquivo > Run
--   (ou: psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f 01-zerar_privilegios_remoto.sql)
--
-- ⚠️ RODE UMA VEZ, ANTES do `supabase db push` (ordem: bootstrap → push → drift).
--   O bootstrap zera os default privileges e revoga o default de PUBLIC das
--   funções em `public`; executá-lo DEPOIS do push deixaria os objetos
--   criados pelo push sob o default da plataforma.
-- ============================================================================


-- ============================================================================
-- 1. DEFAULT PRIVILEGES DO PRÓPRIO `postgres`
-- ============================================================================
-- O `postgres` PODE alterar os próprios default privileges. Assim, qualquer
-- tabela/função/sequência criada DEPOIS por ele nasce sem privilégio de
-- `anon`/`authenticated`.
--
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
-- É a isso que o teste de drift (T46) confere.
--
-- O `postgres` NÃO PODE alterar os default privileges do `supabase_admin`
-- (o papel é de outro usuário). Os defaults dele são RISCO RESIDUAL ACEITO
-- (decisão de 12/11/2026): o `supabase_admin` não cria nenhum dos nossos
-- objetos — as migrations rodam como `postgres` — e o T42 da bateria de
-- drift continua conferindo os GRANTS REAIS de tudo em `public`. O T46, no
-- remoto, avalia só os defaults de quem cria os nossos objetos: passe
-- `-v escopo_t46=postgres` (ver o cabeçalho do teste de drift).
alter default privileges for role postgres
    revoke all on tables    from anon, authenticated;
alter default privileges for role postgres
    revoke all on functions  from anon, authenticated;
alter default privileges for role postgres
    revoke all on sequences from anon, authenticated;

alter default privileges for role postgres in schema public
    revoke all on tables    from anon, authenticated;
alter default privileges for role postgres in schema public
    revoke all on functions  from anon, authenticated;
alter default privileges for role postgres in schema public
    revoke all on sequences from anon, authenticated;


-- ============================================================================
-- 1b. SCHEMA `storage` — PRIVILÉGIOS DO `anon` (achados A7 e M-1)
-- ============================================================================
-- O `anon` tem INSERT/UPDATE/DELETE em `storage.objects` E em
-- `storage.buckets`: a plataforma concede `grant all` nas duas (migration da
-- plataforma `0046-buckets-objects-grants.sql`), e a `0073` só revoga
-- TRUNCATE/REFERENCES/TRIGGER/MAINTAIN. O privilégio foi concedido pelo
-- OWNER da plataforma (`supabase_storage_admin`) num GRANT explícito — não é
-- default privilege.
--
-- ⚠️ LIMITAÇÃO DE PROPRIEDADE (esperada no hospedado):
--   revogar exige ser owner ou ter ADMIN OPTION sobre a concessão. O
--   `postgres` hospedado tem apenas GRANT OPTION sobre as PRÓPRIAS
--   concessões → o `revoke` do `anon` (concedido pelo owner) NÃO é aplicável
--   por este papel.
--
--   O que então protege o ambiente? A **Camada 1: o RLS**. As 4 policies do
--   bucket `anexos` são `to authenticated` → não existe policy nenhuma para
--   `anon`/`public` no schema `storage` → o `anon` não lê nem escreve nada
--   no bucket, mesmo com o privilégio de tabela. E a plataforma pode
--   reaplicar o GRANT a cada inicialização do projeto.
--
--   Por isso o passo é: TENTAR → VERIFICAR no catálogo → registrar o
--   resultado real (nunca declarar sucesso sem conferir), tabela por tabela
--   e privilégio por privilégio.
--
-- ⚠️ O QUE ESTE PASSO NÃO ALCANÇA (limitação registrada):
--   a plataforma também concede `ALL` a `anon` em `storage.buckets_analytics`
--   (migration da plataforma `0038`). Essa tabela não tem policy nenhuma →
--   o RLS nega tudo ao `anon` (exposição efetiva = zero), mas o ACL de
--   escrita existe e o `postgres` não pode revogá-lo (o owner é
--   `supabase_storage_admin`).
-- ============================================================================
do $$
declare
    v_antes   text;
    v_depois  text;
    v_antes_b text;
    v_depois_b text;
    v_ins     boolean;
    v_upd     boolean;
    v_del     boolean;
    v_ins_b   boolean;
    v_upd_b   boolean;
    v_del_b   boolean;
    v_owner   text;
begin
    select c.relowner::regrole::text into v_owner
      from pg_class c
      join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'storage' and c.relname = 'objects';

    -- --- estado ANTES (registrado para a evidencia) ---------------------
    select c.relacl::text into v_antes
      from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'storage' and c.relname = 'objects';
    select c.relacl::text into v_antes_b
      from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'storage' and c.relname = 'buckets';

    -- --- tentativa de revogacao (pode falhar por falta de propriedade) ----
    begin
        revoke insert, update, delete on storage.objects from anon;
    exception
        when insufficient_privilege then
            raise warning
                'A7: revogacao de anon em storage.objects NAO APLICAVEL por este papel '
                '(falta de propriedade — o owner e supabase_storage_admin). '
                'A protecao efetiva e o RLS: o bucket anexos nao tem policy para '
                'anon nem public.';
    end;
    begin
        revoke insert, update, delete on storage.buckets from anon;
    exception
        when insufficient_privilege then
            raise warning
                'A7/M-1: revogacao de anon em storage.buckets NAO APLICAVEL por este papel '
                '(falta de propriedade — o owner e supabase_storage_admin). '
                'A protecao efetiva e o RLS: nao ha policy alguma para anon em storage.buckets.';
    end;

    -- --- estado DEPOIS (medido, nunca presumido) --------------------------
    select c.relacl::text into v_depois
      from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'storage' and c.relname = 'objects';
    select c.relacl::text into v_depois_b
      from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'storage' and c.relname = 'buckets';

    select has_table_privilege('anon','storage.objects','INSERT'),
           has_table_privilege('anon','storage.objects','UPDATE'),
           has_table_privilege('anon','storage.objects','DELETE')
      into v_ins, v_upd, v_del;
    select has_table_privilege('anon','storage.buckets','INSERT'),
           has_table_privilege('anon','storage.buckets','UPDATE'),
           has_table_privilege('anon','storage.buckets','DELETE')
      into v_ins_b, v_upd_b, v_del_b;

    -- --- resultado REAL, por tabela e por privilegio ---------------------
    if v_ins or v_upd or v_del then
        raise warning
            'A7: o anon AINDA tem privilegio de escritura em storage.objects '
            '(privilegio residual da plataforma, sem policy que o exponha). '
            'INSERT=% UPDATE=% DELETE=% | ACL antes : % | ACL depois: %',
            v_ins, v_upd, v_del, coalesce(v_antes, '-'), coalesce(v_depois, '-');
    else
        raise notice
            'A7: privilege de escrita do anon removido de storage.objects (ACL: %)',
            coalesce(v_depois, '-');
    end if;

    if v_ins_b or v_upd_b or v_del_b then
        raise warning
            'A7/M-1: o anon AINDA tem privilegio de escritura em storage.buckets '
            '(privilegio residual da plataforma, sem policy que o exponha). '
            'INSERT=% UPDATE=% DELETE=% | ACL antes : % | ACL depois: %',
            v_ins_b, v_upd_b, v_del_b, coalesce(v_antes_b, '-'), coalesce(v_depois_b, '-');
    else
        raise notice
            'A7/M-1: privilege de escrita do anon removido de storage.buckets (ACL: %)',
            coalesce(v_depois_b, '-');
    end if;
end;
$$;

-- ----------------------------------------------------------------------------
-- 1c. DEFAULT PRIVILEGE DO PRÓPRIO `postgres` NO SCHEMA `storage` (B-3)
-- ----------------------------------------------------------------------------
-- Entrada medida no catálogo: `postgres | storage | tabelas` com
-- `anon=arwdDxtm/postgres`. É INERTE hoje (o `postgres` não tem CREATE no
-- schema `storage`), mas é uma armadilha.
--
-- ESTA REVOGAÇÃO É APLICÁVEL NO HOSPEDADO: um papel sempre pode alterar os
-- PRÓPRIOS default privileges — não depende de propriedade de objeto, ao
-- contrário da revogação dos privilégios de tabela acima.
--
-- REVERSÍVEL (exatamente): o comando inverso, com o mesmo papel e o mesmo
-- grantor, restaura o estado anterior:
--   alter default privileges for role postgres in schema storage
--       grant all on tables to anon;
-- ----------------------------------------------------------------------------
do $$
declare
    v_antes       text;
    v_depois      text;
    v_antes_anon  boolean;
    v_depois_anon boolean;
    v_executor    text;
    v_e_proprio   boolean;
    v_e_super     boolean;
    v_erro        text;
begin
    v_executor  := current_user;
    v_e_proprio := (v_executor = 'postgres');
    select r.rolsuper into v_e_super from pg_roles r where r.rolname = v_executor;

    select coalesce(d.defaclacl::text, '(sem entrada)') into v_antes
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

        select coalesce(d.defaclacl::text, '(sem entrada)') into v_depois
          from pg_default_acl d
         where d.defaclrole = 'postgres'::regrole
           and d.defaclnamespace = 'storage'::regnamespace
           and d.defaclobjtype = 'r';
        v_depois_anon := (v_depois like '%anon=%');

        if v_erro is not null then
            raise warning
                'A7/B-3: default privilege do postgres no schema storage: NAO APLICAVEL (%s). ACL antes: %',
                v_erro, v_antes;
        elsif v_depois_anon then
            raise warning
                'A7/B-3: default privilege do postgres no schema storage: AINDA CONCEDE ACESSO A ANON. ACL antes: % | ACL depois: %',
                v_antes, v_depois;
        elsif v_antes_anon then
            raise notice
                'A7/B-3: default privilege do postgres no schema storage: REVOGADO. ACL depois: %',
                v_depois;
        else
            raise notice
                'A7/B-3: default privilege do postgres no schema storage: JA_NAO CONCEDIA ACESSO A ANON. ACL: %',
                v_depois;
        end if;
    else
        raise warning
            'A7/B-3: default privilege do postgres no schema storage: NAO APLICAVEL '
            '(o executor e % e nao e o proprio papel postgres nem superuser). ACL antes: %',
            v_executor, v_antes;
    end if;
end;
$$;

-- A conferencia que importa: nenhuma policy de storage expoe o bucket ao
-- anon/public. (O resultado esperado e VAZIO.)
select policyname, cmd, roles::text as roles
  from pg_policies
 where schemaname = 'storage'
   and (roles::text like '%anon%' or roles::text like '%public%');


-- ============================================================================
-- 1b. Funções em `public` nascem SEM EXECUTE de PUBLIC (Fase 1.2, D6)
-- ============================================================================
-- O default interno do Postgres é EXECUTE para PUBLIC nas funções novas.
-- Nenhuma função da plataforma vive em `public` (verificado em 13/11/2026:
-- as 27 funções de `public` são todas nossas) — a revogação só afeta o que
-- criarmos daqui em diante. O default do `postgres` só governa objetos
-- criados por ele; objetos criados pelo `supabase_admin`/plataforma ficam
-- fora do alcance deste papel (risco aceito e documentado).
--
-- A migration 20261113002450 aplica o mesmo default ANTES de qualquer
-- migration que crie função nova — esta linha cobre os objetos criados
-- FORA das migrations.
-- ============================================================================
alter default privileges for role postgres in schema public
    revoke execute on functions from public;
-- O `grant execute ... to service_role` é NECESSÁRIO: o PostgreSQL descarta
-- um default privileges com UM ÚNICO item de ACL (só o owner) e usa o default
-- EMBUTIDO — que para funções é `owner + EXECUTE para PUBLIC` (medido em
-- 13/11/2026). Com o segundo item, o default passa a valer de fato. O
-- `service_role` é o mesmo papel que o ambiente hospedado já recebe por
-- default (D-8) — assim LOCAL e HOSPEDADO ficam equivalentes.
alter default privileges for role postgres in schema public
    grant execute on functions to service_role;


-- ============================================================================
-- 2. PRIVILÉGIOS DO app_owner NO SCHEMA public
-- ============================================================================
-- O `app_owner` é o owner das funções e views privilegiadas (SECURITY
-- DEFINER, com BYPASSRLS). Ele precisa de CREATE no schema public para
-- poder RECEBER a propriedade dos objetos, e precisa ser membro do
-- `postgres` para que o `postgres` possa fazer o `alter ... owner to`.
--
-- ⚠️ ASSIMETRIA CONSCIENTE (Fase 1.2, 13/11/2026)
-- ------------------------------------------------
-- O bootstrap LOCAL concede escrita (INSERT/UPDATE) ao `app_owner` em 8
-- tabelas de negócio (competencias, fontes_importacao, fundos, importacoes,
-- membros, perfis, rubricas, serie_historica_resumo) — por causa dos
-- helpers de teste, que só existem lá. Este bootstrap NÃO replica esses
-- grants, de propósito: nenhuma função de produção escreve nessas tabelas.
-- Quando uma função de produção precisar, o mínimo será concedido NA MESMA
-- migration da RPC que exija, com a validação de tenant dela — nunca um
-- grant global antecipado aqui ou lá.
--
-- ⚠️ `CREATE` NÃO é concedido permanentemente (Fase 1.3, F-01).
--
-- Quem exige CREATE é o `ALTER ... OWNER TO app_owner` — e ele exige o CREATE
-- do NOVO owner no schema. Quem concede, transfere e REVOGA é a própria
-- migration, dentro da mesma transação (padrão D5):
--
--   grant create on schema public to app_owner;   -- 20261113002550 / 02700
--   alter function ... owner to app_owner;
--   revoke create on schema public from app_owner;
--
-- Conceder aqui deixaria o `app_owner` com poder de CRIAR OBJETOS em
-- `public` para sempre — e o bootstrap roda ANTES do push, então um grant
-- permanente aqui voltaria a valer mesmo depois de a `02550` revogar.
-- Como as migrations da Fase 0 (01200/01300/01400) já estão registradas no
-- histórico hospedado e não reexecutam, nenhuma delas precisa do CREATE
-- durante o push.
--
-- O que o bootstrap DEVE manter de permanente: `usage` no schema (para as
-- funções SECURITY DEFINER do app_owner resolverem objetos) e a adesão
-- `app_owner to postgres` (sem ela o `postgres` não pode executar o
-- `ALTER ... OWNER`).
grant usage on schema public to app_owner;
grant app_owner to postgres;


-- ============================================================================
-- 3. SCHEMA `auth` — ESPERE ESTE PASSO FALHAR
-- ============================================================================
-- O schema `auth` pertence ao `supabase_admin`. O `postgres` hospedado
-- geralmente NÃO pode conceder nele, e o erro esperado é:
--
--     ERROR: permission denied for schema auth
--
-- ⚠️ **ISSO NÃO É BLOQUEIO.** As funções de produção NÃO chamam
--    `auth.uid()` — todas usam `public.fn_usuario_atual()`, que lê o GUC
--    de sessão (`request.jwt.claim.sub` / `request.jwt.claims`) direto,
--    sem resolver o schema `auth`.
--
--    O `auth.uid()` é usado apenas nas POLICIES, que rodam com os
--    privilégios do usuário `authenticated` — que tem USAGE no schema
--    `auth` por padrão no Supabase.
--
--    O único uso de `auth.users` é o helper de TESTE
--    `test_criar_usuario()`, que NÃO EXISTE no remoto (os usuários são
--    criados pela interface do Supabase).
--
--    => Se este passo falhar, tudo bem. Comente as duas linhas e siga.
--    => Para conferir o estado depois:
--       select has_schema_privilege('app_owner', 'auth', 'usage');
--
-- grant usage on schema auth to app_owner;


-- ============================================================================
-- 4. LEITURA DE auth.users (OPCIONAL, SÓ PARA OS HELPERS DE TESTE)
-- ============================================================================
-- O `app_owner` é o owner de `test_criar_usuario()` (helper de teste que
-- cria usuários com senha fixa). No remoto, os usuários são reais e
-- criados pela interface — logo, esta linha é OPCIONAL.
--
-- Se o passo 3 falhou, esta linha também falha (depende do mesmo
-- privilégio no schema auth).
--
-- grant select on auth.users to app_owner;


-- ============================================================================
-- 5. SCHEMA extensions (pgcrypto / pgtap)
-- ============================================================================
-- O `app_owner` usa `digest()` do pgcrypto no corpo das funções
-- privilegiadas. Sem USAGE no schema, o corpo falha com
-- "permission denied for schema extensions".
grant usage on schema extensions to app_owner;
grant execute on all functions in schema extensions to app_owner;


-- ============================================================================
-- 6. CONFERÊNCIA EM pg_default_acl
-- ============================================================================
-- Mostra o estado APÓS os revokes. A leitura usa as TRÊS categorias decididas
-- (ver docs/DEPLOY_REMOTO.md):
--
--   1. LIMPO — `postgres` (e `app_owner`) no schema `public` (ou na forma
--      global). É o que este bootstrap controla. Se aparecer `anon=` ou
--      `authenticated=`, qualquer objeto novo criado por ele nasceria
--      exposto — o ajuste é refazer este arquivo.
--
--   2. RISCO RESIDUAL ACEITO — defaults do `supabase_admin`. O `postgres`
--      NÃO PODE alterar os default privileges de outro papel (só o dono
--      pode). Mas o `supabase_admin` não cria NENHUM dos nossos objetos:
--      as migrations rodam como `postgres`. Os grants reais (o que importa)
--      são conferidos pelo T42 da bateria de drift. Ajustá-los exigiria o
--      Dashboard — e foi decidido aceitá-los.
--
--   3. SCHEMA INTERNO DA PLATAFORMA — defaults dentro de `storage`,
--      `graphql`, `graphql_public`, `supabase_functions` etc. São da
--      plataforma Supabase, valem só para objetos dela e NÃO devemos
--      alterar.
--
-- O que NÃO pode restar em nenhuma categoria: default privilege do
-- `postgres`/`app_owner` em `public` ou global concedendo acesso a
-- `anon`/`authenticated`.
select
    pg_get_userbyid(d.defaclrole)                     as papel,
    coalesce(n.nspname, '(todos os schemas)')          as schema_nome,
    case d.defaclobjtype
         when 'r' then 'tabela'
         when 'f' then 'funcao'
         when 'S' then 'sequencia'
         when 'T' then 'tipo'
         when 'n' then 'schema'
         else d.defaclobjtype
    end                                                as tipo,
    array_to_string(d.defaclacl, ', ')                as acl,
    case
        when (pg_get_userbyid(d.defaclrole) in ('postgres', 'app_owner'))
         and (d.defaclnamespace = 0
           or d.defaclnamespace = 'public'::regnamespace)
         and (d.defaclacl::text like '%anon=%'
           or d.defaclacl::text like '%authenticated=%')
        then '⚠️  CONCEDE ACESSO A ANON/AUTHENTICATED — refazer o bootstrap'
        when d.defaclnamespace <> 0
         and d.defaclnamespace <> 'public'::regnamespace
        then 'schema interno da plataforma (nao alterar)'
        when pg_get_userbyid(d.defaclrole) = 'supabase_admin'
        then 'risco residual aceito (nao cria nossos objetos; T42 confere os grants reais)'
        else 'ok'
    end                                                as situacao
from pg_default_acl d
left join pg_namespace n on n.oid = d.defaclnamespace
order by 1, 2, 4;


-- ============================================================================
-- 7. VERIFICAÇÃO FINAL
-- ============================================================================
-- confere se o app_owner foi criado com BYPASSRLS
select
    rolname,
    rolbypassrls,
    rolcanlogin,
    rolsuper
from pg_roles
where rolname in ('app_owner', 'app_importador', 'postgres', 'anon', 'authenticated')
order by rolname;

-- confere os default privileges (T46 do teste de drift)
-- ⚠️ Sem filtro de schema: a forma sem `in schema public` vale para TODOS os
-- schemas (defaclnamespace = 0).
select
    pg_get_userbyid(d.defaclrole) as papel,
    coalesce(n.nspname, '(todos os schemas)') as schema_nome,
    case d.defaclobjtype
         when 'r' then 'tabela'
         when 'f' then 'funcao'
         when 'S' then 'sequencia'
         else d.defaclobjtype
    end as tipo,
    array_to_string(d.defaclacl, ', ') as acl
from pg_default_acl d
left join pg_namespace n on n.oid = d.defaclnamespace
order by 1, 2, 4;

-- confere que nenhuma tabela de DETALHE tem privilegio para anon/authenticated
select
    table_name,
    grantee,
    string_agg(privilege_type, ',' order by privilege_type) as privs
from information_schema.table_privileges
where table_schema = 'public'
  and grantee in ('anon', 'authenticated')
  and table_name in (
      'membros','convites','unidades',
      'competencias','status_competencia','fundos','rubricas',
      'rubrica_aliases','contas_origem','config_visibilidade',
      'fontes_importacao','importacoes','staging_lancamentos',
      'staging_transacoes','staging_duplicatas','lancamentos',
      'lancamento_rubrica','grupos_transferencia','transferencias_internas',
      'duplicatas_candidatas','conciliacoes','conciliacao_detalhe',
      'documentos','anexos','pendencias','pendencia_anotacoes',
      'contestacoes','auditoria_log','acesso_log','config_retencao_acesso',
      'serie_historica_resumo','serie_historica_anotacoes'
  )
group by 1, 2
order by 2, 1;
-- (o resultado esperado é VAZIO)
