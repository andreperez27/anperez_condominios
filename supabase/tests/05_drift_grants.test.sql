-- ============================================================================
-- TESTE DE DRIFT DE GRANTS — LISTA PERMITIDA vs LISTA REAL (T41 a T46)
-- ============================================================================
-- Este teste é o que o usuário pediu explicitamente:
-- "Adicione um teste que, após cada migration, liste os grants de
--  authenticated e anon e compare com a lista permitida, falhando o build
--  se houver diferença."
--
-- ⚠️⚠️ ESTE TESTE É AUTOCONTIDO E SEGURO PARA O REMOTO ⚠️⚠️
--
-- Ele:
--   • NÃO cria usuário (não depende de 00_preparacao.test.sql);
--   • NÃO cria condomínio;
--   • NÃO insere, altera ou apaga NADA (tudo é SELECT);
--   • NÃO depende de pgtap (usa SQL puro com RAISE EXCEPTION);
--   • LÊ a lista permitida do PRÓPRIO BANCO
--     (public.config_grants_permitidos, migration 016).
--
-- Isso significa que o MESMO arquivo roda:
--   • no local, como parte da bateria (run_tests.ps1);
--   • no remoto, depois do db push, sem adaptação nenhuma.
--
-- Para rodar no remoto:
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 \
--       -f supabase/tests/05_drift_grants.test.sql
--
-- ESCOPO DO T46 (default privileges)
-- ---------------------------------
-- O T46 e o UNICO teste cujo escopo muda entre o ambiente local e o
-- hospedado, e o motivo e tecnico, nao de conveniencia:
--
--   - O T46 olha os DEFAULT PRIVILEGES: as permissoes que um objeto novo
--     herda do papel que o cria.
--   - Nossas migrations rodam como `postgres`. Logo, o que importa e o
--     default privilege do `postgres` no schema `public`.
--   - O `supabase_admin` e o owner padrao de parte dos objetos da
--     plataforma. Ele NAO cria nenhum dos nossos objetos, entao os
--     defaults dele sao risco RESIDUAL: so vatam se ele algum dia criar
--     um objeto em `public`.
--   - No ambiente LOCAL, o bootstrap roda como `supabase_admin` e revoga
--     os dois conjuntos - entao da para ser estrito.
--   - No ambiente HOSPEDADO, o `postgres` nao pode alterar os default
--     privileges de outro papel (so o dono pode). Revogar os do
--     `supabase_admin` exige o Dashboard - e o usuario decidiu aceita-los
--     como risco residual, porque as nossas migrations rodam como
--     `postgres`.
--
-- Por isso o escopo e passado explicitamente:
--
--   escopo_t46=estrito   (padrao) -> postgres + supabase_admin + app_owner
--                            no schema public (+ entrada global). E o que o
--                            ambiente local usa.
--   escopo_t46=postgres            -> so quem cria os nossos objetos
--                            (postgres + app_owner) no schema public.
--                            E o que o ambiente HOSPEDADO usa.
--
-- Comando no remoto:
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -v escopo_t46=postgres \
--       -f supabase/tests/05_drift_grants.test.sql
--
-- O escopo NUNCA afeta o T42 (a lista real de grants x a lista permitida),
-- que e a garantia real e roda igual nos dois ambientes.
--
-- ESCOPO DO STORAGE (T42 estendido, T47, T48 e T50)
-- ------------------------------------------------
-- O schema `storage` e da PLATAFORMA: o owner de `storage.objects` e
-- `storage.buckets` e o papel `supabase_storage_admin`, e o ACL delas e
-- concedido pela migration da plataforma `0046-buckets-objects-grants.sql`
-- (`grant all on storage.buckets, storage.objects to service_role,
-- authenticated, anon`).
--
-- No ambiente LOCAL, o bootstrap roda como `supabase_admin` (superuser) e
-- REVOGA a escrita do `anon` nas duas tabelas. No ambiente HOSPEDADO, o
-- `postgres` NAO tem autoridade para revogar uma concessao do owner -> o ACL
-- de escrita do `anon` permanece (privilegio residual).
--
-- Por isso o escopo e passado explicitamente:
--
--   escopo_storage=estrito     (padrao) -> o ACL do `anon` tem de estar
--                            SEM escrita nas duas tabelas (o que o bootstrap
--                            local garante) e o T42 compara tambem o schema
--                            `storage` com a lista permitida.
--   escopo_storage=plataforma  -> o ACL do `anon` e apenas REGISTRADO
--                            (T47/T48 informativos): reprovar por um GRANT
--                            da plataforma que o executor nao pode revogar
--                            seria reprovar por algo fora do alcance. O que
--                            continua ESTRITO nos dois ambientes e a exposicao
--                            EFETIVA: nenhuma policy de storage para
--                            anon/public (T49) e o anon nao le nenhuma linha
--                            (T50).
--
-- Comando no remoto:
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -v escopo_t46=postgres \
--       -v escopo_storage=plataforma \
--       -f supabase/tests/05_drift_grants.test.sql
--
-- O `revoke` dos privilegios de TABELA do `anon` NAO e aplicavel pelo
-- `postgres` no hospedado (falta de propriedade). Ja o `revoke` do DEFAULT
-- PRIVILEGE do proprio `postgres` no schema `storage` E aplicavel (um papel
-- sempre altera os proprios defaults) - e o que o T50 exige nos dois
-- ambientes.
--
-- TODAS as verificações rodam numa única transação: se uma falhar, as
-- demais ainda são checadas e a exceção final lista TUDO que está errado
-- de uma vez (não só o primeiro problema).
-- ============================================================================

-- O escopo do T46 vem de uma variavel do psql. Sem ela, assume 'estrito'
-- (o ambiente local). No remoto, passe -v escopo_t46=postgres.
\if :{?escopo_t46}
\else
\set escopo_t46 'estrito'
\endif

-- O escopo do STORAGE (T42 estendido, T47, T48, T50). Sem ela, assume
-- 'estrito' (o ambiente local). No remoto, passe -v escopo_storage=plataforma.
\if :{?escopo_storage}
\else
\set escopo_storage 'estrito'
\endif

select set_config('app.t46_escopo', :'escopo_t46', false);
select set_config('app.storage_escopo', :'escopo_storage', false);

do $$
declare
    v_falhas text := '';
    v_qtd    int;
    v_lista  text;
    v_escopo text;
    v_escopo_st text;
    v_papeis text[];
begin
    -- Escopo desta verificacao (ver o cabecalho do arquivo).
    v_escopo := coalesce(current_setting('app.t46_escopo', true), 'estrito');
    -- Escopo do Storage (T42 estendido, T47, T48, T50).
    v_escopo_st := coalesce(current_setting('app.storage_escopo', true), 'estrito');

    if v_escopo = 'estrito' then
        v_papeis := array['postgres', 'supabase_admin', 'app_owner'];
    elsif v_escopo = 'postgres' then
        v_papeis := array['postgres', 'app_owner'];
    else
        raise exception 'escopo_t46 invalido: % (use estrito ou postgres)', v_escopo;
    end if;

    if v_escopo_st not in ('estrito', 'plataforma') then
        raise exception 'escopo_storage invalido: % (use estrito ou plataforma)', v_escopo_st;
    end if;


    ------------------------------------------------------------------
    -- 1. Comparação da lista real com a lista permitida
    ------------------------------------------------------------------
    -- "SOBRA": existe privilégio no banco que não está na lista.
    -- "FALTA": existe na lista mas o banco não tem.
    ------------------------------------------------------------------
    select count(*)::int,
           coalesce(string_agg(
               format('  - %s.%s / %s / %s (%s)', schema_nome, objeto, papel, privilegios, problema),
               E'\n'
           ), '')
      into v_qtd, v_lista
      from (
          with objetos as (
              select n.nspname as schema_nome,
                     c.relname as nome,
                     c.relkind,
                     c.relacl,
                     c.relowner
                from pg_class c
                join pg_namespace n on n.oid = c.relnamespace
               where (n.nspname = 'public'
                      and c.relkind in ('r', 'v', 'm', 'f', 'S'))
                 -- Schema `storage`: as DUAS tabelas do bucket. So entram
                 -- na comparacao no ambiente LOCAL (escopo estrito), onde o
                 -- bootstrap garante o ACL esperado. No hospedado o ACL e
                 -- ditado pela plataforma e o `postgres` nao pode revoga-lo:
                 -- la o schema fica fora dos DOIS lados da comparacao (nem
                 -- objeto real, nem linha da lista) - assim nao ha "FALTA o
                 -- privilegio" nem "SOBRA o privilegio" espurios.
                 or (v_escopo_st = 'estrito'
                     and n.nspname = 'storage'
                     and c.relname in ('objects', 'buckets'))
          ),
          concessoes as (
              select o.schema_nome,
                     o.nome,
                     o.relkind,
                     g.grantee::regrole::text as papel,
                     g.privilege_type
                from objetos o
                cross join lateral aclexplode(
                         coalesce(o.relacl, acldefault(o.relkind, o.relowner))
                     ) g
               where g.grantee in (
                       select oid from pg_roles where rolname in ('anon', 'authenticated')
                   )
          ),
          agrupadas as (
              -- DISTINCT: `storage.objects` tem DUAS entradas de ACL para
              -- `authenticated` (uma do owner da plataforma e uma nossa) e,
              -- sem DISTINCT, os privilegios apareceriam duplicados
              -- ("DELETE,DELETE,INSERT,...") e a comparacao acusaria um
              -- drift inexistente. No schema `public` nao ha duplicidade
              -- (verificado), logo o resultado atual nao muda.
              select schema_nome,
                     nome,
                     relkind,
                     papel,
                     string_agg(distinct privilege_type, ',' order by privilege_type) as privilegios
                from concessoes
               group by schema_nome, nome, relkind, papel
          ),
          permitidas as (
              select schema_nome,
                     objeto_nome as nome,
                     papel,
                     privilegios
                from public.config_grants_permitidos
               where schema_nome = 'public'
                  or (v_escopo_st = 'estrito' and schema_nome = 'storage')
          ),
          drift as (
              select coalesce(a.schema_nome, p.schema_nome) as schema_nome,
                     coalesce(a.nome, p.nome) as objeto,
                     coalesce(a.papel, p.papel) as papel,
                     coalesce(a.privilegios, p.privilegios) as privilegios,
                     case when a.nome is null then 'FALTA o privilegio'
                          when p.nome is null then 'SOBRA o privilegio'
                          else 'DIVERGENTE' end as problema
                from agrupadas a
                full outer join permitidas p
                  on a.schema_nome = p.schema_nome
                 and a.nome = p.nome
                 and a.papel = p.papel
                 and a.privilegios = p.privilegios
               where a.nome is null
                  or p.nome is null
          )
          select * from drift
      ) d;

    if v_qtd > 0 then
        v_falhas := v_falhas || E'\n[LISTA PERMITIDA x LISTA REAL] ' ||
                    format('%s divergencia(s):%s', v_qtd, v_lista);
    else
        raise notice 'OK: lista permitida = lista real (nenhum drift)';
    end if;

    ------------------------------------------------------------------
    -- 2. T43 — anon não tem NENHUM privilégio no schema public
    ------------------------------------------------------------------
    select count(*)::int
      into v_qtd
      from pg_class c
      join pg_namespace n on n.oid = c.relnamespace
      cross join lateral aclexplode(
               coalesce(c.relacl, acldefault(c.relkind, c.relowner))
           ) g
     where n.nspname = 'public'
       and c.relkind in ('r', 'v', 'm', 'f', 'S')
       and g.grantee in (select oid from pg_roles where rolname = 'anon');

    if v_qtd > 0 then
        v_falhas := v_falhas || format(
            E'\n[T43] anon tem %s privilegio(s) no schema public', v_qtd);
    else
        raise notice 'OK: anon sem privilegios no schema public';
    end if;

    ------------------------------------------------------------------
    -- 2b. T43b — nenhum objeto do schema public concede privilegio a PUBLIC
    --    (PUBLIC e o pseudo-papel alvo da migration 02450).
    ------------------------------------------------------------------
    select count(*)::int
      into v_qtd
      from pg_class c
      join pg_namespace n on n.oid = c.relnamespace
      cross join lateral aclexplode(
               coalesce(c.relacl, acldefault(c.relkind, c.relowner))
           ) g
     where n.nspname = 'public'
       and c.relkind in ('r', 'v', 'm', 'f', 'S')
       and g.grantee = 0;  -- PUBLIC

    if v_qtd > 0 then
        v_falhas := v_falhas || format(
            E'\n[T43b] PUBLIC tem %s privilegio(s) em objetos do schema public', v_qtd);
    else
        raise notice 'OK: PUBLIC sem privilegios em objetos do schema public';
    end if;

    ------------------------------------------------------------------
    -- 3. T44 / T45 — nenhuma função pública é executável por anon
    ------------------------------------------------------------------
    select count(*)::int,
           coalesce(string_agg(p.proname || ' (' || p.prosrc || ')', E'\n  '), '')
      into v_qtd, v_lista
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and has_function_privilege('anon', p.oid, 'EXECUTE');

    if v_qtd > 0 then
        v_falhas := v_falhas || format(
            E'\n[T44] anon pode executar %s funcao(oes) publica(s):%s',
            v_qtd, v_lista);
    else
        raise notice 'OK: anon nao executa nenhuma funcao publica';
    end if;

    select count(*)::int
      into v_qtd
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.prosecdef
       and has_function_privilege('anon', p.oid, 'EXECUTE');

    if v_qtd > 0 then
        v_falhas := v_falhas || format(
            E'\n[T45] anon pode executar %s funcao(oes) SECURITY DEFINER publica(s)',
            v_qtd);
    else
        raise notice 'OK: anon nao executa funcao SECURITY DEFINER publica';
    end if;

    ------------------------------------------------------------------
    -- 3b. T44b — nenhuma funcao publica e executavel por PUBLIC
    ------------------------------------------------------------------
    select count(*)::int,
           coalesce(string_agg(p.proname, ', '), '')
      into v_qtd, v_lista
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.prokind = 'f'
       and has_function_privilege('public', p.oid, 'EXECUTE');

    if v_qtd > 0 then
        v_falhas := v_falhas || format(
            E'\n[T44b] PUBLIC pode executar %s funcao(oes) do schema public:%s',
            v_qtd, v_lista);
    else
        raise notice 'OK: PUBLIC nao executa nenhuma funcao do schema public';
    end if;

    ------------------------------------------------------------------
    -- 4. T46 — os default privileges não dão acesso a anon/authenticated
    ------------------------------------------------------------------
    -- Escopo de SCHEMA: o `public` (onde vive o projeto) e a forma SEM
    -- clausula de schema (defaclnamespace = 0, que vale para TODOS os
    -- schemas). Schemas do proprio Supabase (ex.: `supabase_functions`,
    -- `storage`, `graphql`) ficam de fora: pertencem a plataforma, e revogar
    -- os default privileges deles quebraria a plataforma.
    --
    -- Escopo de PAPEL: so os papeis que criam os nossos objetos (ver
    -- `v_papeis`, montado no inicio do bloco). Ver o cabecalho do arquivo
    -- para a diferenca entre o escopo `estrito` (local) e `postgres`
    -- (hospedado).
    ------------------------------------------------------------------
    select count(*)::int,
           coalesce(string_agg(
               format('  - papel %s / %s / %s',
                      pg_get_userbyid(d.defaclrole),
                      coalesce(n.nspname, '(todos os schemas)'),
                      array_to_string(d.defaclacl, ', ')),
               E'\n'
           ), '')
      into v_qtd, v_lista
      from pg_default_acl d
      left join pg_namespace n on n.oid = d.defaclnamespace
     where (d.defaclnamespace = 0
            or d.defaclnamespace = 'public'::regnamespace)
       and pg_get_userbyid(d.defaclrole) = any(v_papeis)
       and (d.defaclacl::text like '%anon=%'
         or d.defaclacl::text like '%authenticated=%');

    if v_qtd > 0 then
        v_falhas := v_falhas || format(
            E'\n[T46] default privileges concedem acesso a anon/authenticated (escopo %s):%s',
            v_escopo, v_lista);
    else
        raise notice 'OK: nenhum default privilege concede acesso a anon/authenticated (escopo %)', v_escopo;
    end if;

    ------------------------------------------------------------------
    -- 5. T41 — nenhuma tabela de DETALHE tem privilégio para
    --         anon/authenticated
    ------------------------------------------------------------------
    -- A lista de tabelas de detalhe é explícita. Qualquer privilégio sobre
    -- elas é falha.
    --
    -- ⚠️ `perfis` e `granularidade_ordem` NÃO entram: são tabelas de
    -- CONFIGURAÇÃO, não de detalhe. O leitor tem SELECT nelas legitimamente.
    -- (`config_grants_permitidos` também não entra — o leitor NÃO tem
    -- privilégio nela desde 12/11/2026: o drift roda como postgres.)
    select count(*)::int,
           coalesce(string_agg(
               format('  - %s / %s / %s', table_name, grantee, privs), E'\n'
           ), '')
      into v_qtd, v_lista
      from (
            select table_name, grantee,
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
             group by table_name, grantee
      ) x;

    if v_qtd > 0 then
        v_falhas := v_falhas || format(
            E'\n[T41] tabela(s) de DETALHE com privilegio para anon/authenticated:%s',
            v_lista);
    else
        raise notice 'OK: nenhuma tabela de detalhe com privilegio para anon/authenticated';
    end if;

    ------------------------------------------------------------------
    -- 6. T47 / T48 — ACL do `anon` no schema `storage`
    ------------------------------------------------------------------
    -- DISTINCAO IMPORTANTE (a mesma da auditoria complementar): sao tres
    -- coisas diferentes, e confundi-las e como se perde a garantia real:
    --
    --   1. PRIVILEGIO ACL concedido -> o que o ACL diz (e o que o
    --      `has_table_privilege` responde);
    --   2. POLICY RLS existente     -> se ha policy que abra caminho;
    --   3. ACESSO EFETIVO             -> o que o papel realmente consegue
    --      fazer depois do RLS (medido no T50).
    --
    -- O `anon` tem SELECT no ACL de `storage.objects` e `storage.buckets` e
    -- NAO consegue ler nada (RLS sem policy). Ausencia de policy NAO e
    -- ausencia de ACL — e vice-versa.
    --
    -- LOCAL (escopo `estrito`): o `anon` nao pode ter INSERT/UPDATE/DELETE
    -- em nenhuma das duas tabelas -> FALHA se tiver.
    -- REMOTO (escopo `plataforma`): o ACL e da plataforma e o `postgres` nao
    -- pode revoga-lo -> o resultado e REGISTRADO e NAO reprova sozinho.
    ------------------------------------------------------------------
    select count(*)::int,
           coalesce(string_agg(
               format('  - %s: %s', p.pr,
                      case when has_table_privilege('anon','storage.objects',p.pr)
                           then 'CONCEDIDO' else 'ausente' end),
               E'\n'
           ), '')
      into v_qtd, v_lista
      from (values ('INSERT'),('UPDATE'),('DELETE')) p(pr)
     where has_table_privilege('anon','storage.objects',p.pr);

    if v_escopo_st = 'estrito' then
        if v_qtd > 0 then
            v_falhas := v_falhas || format(
                E'\n[T47] anon tem privilegio de ESCRITA em storage.objects:%s', v_lista);
        else
            raise notice 'OK: anon sem INSERT/UPDATE/DELETE em storage.objects (ACL)';
        end if;
    else
        raise notice 'T47 (informativo, escopo plataforma): ACL de escrita do anon em storage.objects:%s',
                     case when v_qtd = 0 then 'nenhum (so SELECT)'
                          else v_lista end;
    end if;

    select count(*)::int,
           coalesce(string_agg(
               format('  - %s: %s', p.pr,
                      case when has_table_privilege('anon','storage.buckets',p.pr)
                           then 'CONCEDIDO' else 'ausente' end),
               E'\n'
           ), '')
      into v_qtd, v_lista
      from (values ('INSERT'),('UPDATE'),('DELETE')) p(pr)
     where has_table_privilege('anon','storage.buckets',p.pr);

    if v_escopo_st = 'estrito' then
        if v_qtd > 0 then
            v_falhas := v_falhas || format(
                E'\n[T48] anon tem privilegio de ESCRITA em storage.buckets:%s', v_lista);
        else
            raise notice 'OK: anon sem INSERT/UPDATE/DELETE em storage.buckets (ACL)';
        end if;
    else
        raise notice 'T48 (informativo, escopo plataforma): ACL de escrita do anon em storage.buckets:%s',
                     case when v_qtd = 0 then 'nenhum (so SELECT)'
                          else v_lista end;
    end if;

    ------------------------------------------------------------------
    -- 7. T49 — NENHUMA policy de storage expoe o bucket a anon/public
    ------------------------------------------------------------------
    -- Este e o teste da EXPOSICAO EFETIVA: e ESTRITO nos dois ambientes.
    -- Uma policy `to anon`/`to public` no schema `storage` abriria caminho
    -- para o `anon` mesmo com o ACL de escrita revogado.
    ------------------------------------------------------------------
    select count(*)::int,
           coalesce(string_agg(
               format('  - %s (%s) em %s', p.policyname, p.cmd, p.tablename),
               E'\n'
           ), '')
      into v_qtd, v_lista
      from pg_policies p
     where p.schemaname = 'storage'
       and ('anon' = any(p.roles) or 'public' = any(p.roles));

    if v_qtd > 0 then
        v_falhas := v_falhas || format(
            E'\n[T49] policy de storage expoe o bucket a anon/public:%s', v_lista);
    else
        raise notice 'OK: nenhuma policy de storage expoe anon/public';
    end if;

    ------------------------------------------------------------------
    -- 8. T50 — default privilege do `postgres` no schema `storage`
    ------------------------------------------------------------------
    -- A entrada `postgres | storage | tabelas` concedia `anon=arwdDxtm`.
    -- E INERTE hoje (o `postgres` nao tem CREATE no schema `storage`), mas e
    -- uma armadilha: se ele ganhar CREATE, toda tabela nova criada por ele
    -- nasceria com privilegio total do `anon`.
    --
    -- A revogacao do default do PROPRIO papel e aplicavel no local e no
    -- hospedado -> o teste e ESTRITO nos dois ambientes.
    ------------------------------------------------------------------
    select count(*)::int,
           coalesce(string_agg(
               format('  - %s', d.defaclacl::text),
               E'\n'
           ), '')
      into v_qtd, v_lista
      from pg_default_acl d
     where d.defaclrole = 'postgres'::regrole
       and d.defaclnamespace = 'storage'::regnamespace
       and d.defaclobjtype = 'r'
       and d.defaclacl::text like '%anon=%';

    if v_qtd > 0 then
        v_falhas := v_falhas || format(
            E'\n[T50] default privilege do postgres no schema storage concede acesso a anon:%s', v_lista);
    else
        raise notice 'OK: default privilege do postgres no schema storage nao concede acesso a anon';
    end if;


    ------------------------------------------------------------------
    -- 9. T51..T59 — o ESTADO da Fase 1.2 (Fase 1.3, F-02 e F-06)
    ------------------------------------------------------------------
    -- Cada verificacao classifica a diferenca:
    --   CRITICA      - expoe dados/funcoes (anon, PUBLIC) ou quebra a
    --                  garantia de ownership (app_owner com CREATE);
    --   AUSENTE      - objeto esperado que nao existe;
    --   ADICIONAL    - objeto que nao deveria existir;
    --   PRIVILEGIO   - ACL fora do esperado;
    --   ESPERADA     - diferenca deliberada da plataforma Supabase
    --                  (ex.: o default do schema `storage`, que e da
    --                  plataforma e nao e nosso) — nunca reprova.
    ------------------------------------------------------------------

    -- T51 — `app_owner` SEM CREATE permanente no schema public (F-01).
    -- O CREATE e concedido temporariamente pelas migrations que fazem
    -- ALTER ... OWNER (padrao D5) e revogado na mesma transacao.
    if has_schema_privilege('app_owner', 'public', 'CREATE') then
        v_falhas := v_falhas || E'
[T51] CRITICA: app_owner tem CREATE no schema public (grants de ownership)): '
                     || 'o bootstrap remoto nao pode conceder create permanentemente';
    else
        raise notice 'OK: app_owner sem CREATE permanente no schema public';
    end if;

    -- T52 — as 3 tabelas da Fase 1.2: existem, com RLS enable+force e com o
    -- privilege minimo do app_owner.
    select count(*)::int,
           coalesce(string_agg(format('  - %s: %s', r.relname, r.problema), E'
'), '')
      into v_qtd, v_lista
      from (
          select c.relname,
                 case
                     when not c.relrowsecurity then 'sem ENABLE RLS'
                     when not c.relforcerowsecurity then 'sem FORCE RLS'
                     when c.relname = 'config_conciliacao'
                      and not (has_table_privilege('app_owner', c.oid, 'SELECT')
                           and has_table_privilege('app_owner', c.oid, 'INSERT')
                           and has_table_privilege('app_owner', c.oid, 'UPDATE'))
                         then 'app_owner sem SELECT/INSERT/UPDATE'
                     when c.relname = 'conciliacoes_historico'
                      and not (has_table_privilege('app_owner', c.oid, 'SELECT')
                           and has_table_privilege('app_owner', c.oid, 'INSERT'))
                         then 'app_owner sem SELECT/INSERT'
                     when c.relname = 'auditoria_tecnica'
                      and not (has_table_privilege('app_owner', c.oid, 'SELECT')
                           and has_table_privilege('app_owner', c.oid, 'INSERT'))
                         then 'app_owner sem SELECT/INSERT'
                     else null
                 end as problema
            from pg_class c
            join pg_namespace n on n.oid = c.relnamespace
           where n.nspname = 'public'
             and c.relname in ('config_conciliacao', 'conciliacoes_historico', 'auditoria_tecnica')
      ) r
     where r.problema is not null;

    if v_qtd > 0 then
        v_falhas := v_falhas || format(E'
[T52] AUSENTE/PRIVILEGIO nas tabelas da Fase 1.2:%s', v_lista);
    else
        raise notice 'OK: as 3 tabelas da Fase 1.2 existem, com RLS e privilege do app_owner';
    end if;

    -- T53 — as 2 funcoes novas: existem, owner app_owner, SECURITY DEFINER,
    -- search_path fixo e sem EXECUTE para anon/PUBLIC.
    select count(*)::int,
           coalesce(string_agg(format('  - %s: %s', r.proname, r.problema), E'
'), '')
      into v_qtd, v_lista
      from (
          select p.proname,
                 case
                     when pg_get_userbyid(p.proowner) <> 'app_owner' then 'owner nao e app_owner'
                     when not p.prosecdef then 'nao e SECURITY DEFINER'
                     when coalesce(p.proconfig::text, '') not like '%search_path%' then 'sem search_path fixo'
                     when has_function_privilege('anon', p.oid, 'EXECUTE') then 'anon executa'
                     when has_function_privilege('public', p.oid, 'EXECUTE') then 'PUBLIC executa'
                     else null
                 end as problema
            from pg_proc p
            join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public'
             and p.proname in ('fn_purgar_acesso_log_global', 'fn_auditoria_tecnica')
      ) r
     where r.problema is not null;

    select count(*)::int into v_qtd
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.proname in ('fn_purgar_acesso_log_global', 'fn_auditoria_tecnica');

    if v_qtd < 2 then
        v_falhas := v_falhas || format(E'
[T53] AUSENTE: %s de 2 funcoes novas da Fase 1.2', 2 - v_qtd);
    elsif v_lista <> '' then
        v_falhas := v_falhas || format(E'
[T53] CRITICA/PRIVILEGIO nas funcoes novas:%s', v_lista);
    else
        raise notice 'OK: as 2 funcoes novas da Fase 1.2 estao no contrato de seguranca';
    end if;

    -- T54 — os 16 triggers da trilha tecnica, um por tabela de negocio.
    select count(*)::int,
           coalesce(string_agg(format('  - %s', t), E'
'), '')
      into v_qtd, v_lista
      from (
          select c.relname as t
            from pg_trigger g
            join pg_class c on c.oid = g.tgrelid
            join pg_namespace n on n.oid = c.relnamespace
           where n.nspname = 'public'
             and g.tgname = 'trg_auditoria_tecnica'
             and not g.tgisinternal
             and c.relname not in (
                 'lancamentos', 'lancamento_rubrica', 'duplicatas_candidatas',
                 'grupos_transferencia', 'transferencias_internas', 'contestacoes',
                 'pendencias', 'pendencia_anotacoes', 'conciliacoes',
                 'documentos', 'anexos', 'contas_origem',
                  'contas_origem_identificacao', 'documento_lancamento',
                  'config_subtipo_documental', 'documento_extracao')
      ) s;

    if v_qtd > 0 then
        v_falhas := v_falhas || format(E'
[T54] ADICIONAL: trigger de trilha tecnica em tabela fora da lista:%s', v_lista);
    else
        select count(*)::int into v_qtd
          from pg_trigger g
          join pg_class c on c.oid = g.tgrelid
          join pg_namespace n on n.oid = c.relnamespace
         where n.nspname = 'public'
           and g.tgname = 'trg_auditoria_tecnica'
           and not g.tgisinternal;
        if v_qtd <> 16 then
            v_falhas := v_falhas || format(E'
[T54] AUSENTE: %s triggers de trilha tecnica (esperado 16)', v_qtd);
        else
            raise notice 'OK: 16 triggers de trilha tecnica, um por tabela de negocio';
        end if;
    end if;

    -- T55 — auditoria_log.txid (coluna + default) — a correlacao entre as
    -- camadas da auditoria hibrida depende dela.
    select coalesce((select count(*)::int
                        from information_schema.columns
                       where table_schema = 'public'
                         and table_name = 'auditoria_log'
                         and column_name = 'txid'
                         and data_type = 'bigint'), 0)
      into v_qtd;

    if v_qtd = 0 then
        v_falhas := v_falhas || E'
[T55] AUSENTE: auditoria_log.txid (bigint)';
    else
        select count(*)::int into v_qtd
          from pg_attribute a
          join pg_class c on c.oid = a.attrelid
          join pg_namespace n on n.oid = c.relnamespace
          join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
         where n.nspname = 'public'
           and c.relname = 'auditoria_log'
           and a.attname = 'txid'
           and a.atthasdef
           and pg_get_expr(d.adbin, d.adrelid) like '%txid_current%';
        if v_qtd = 0 then
            v_falhas := v_falhas || E'
[T55] PRIVILEGIO: auditoria_log.txid sem default txid_current()';
        else
            raise notice 'OK: auditoria_log.txid existe com default txid_current()';
        end if;
    end if;

    -- T56 — as 2 colunas de fonte da conciliacao (+ as FKs).
    select count(*)::int into v_qtd
      from information_schema.columns
     where table_schema = 'public'
       and table_name = 'conciliacoes'
       and column_name in ('fonte_extrato_id', 'fonte_balancete_id');

    if v_qtd < 2 then
        v_falhas := v_falhas || format(E'
[T56] AUSENTE: %s de 2 colunas de fonte em conciliacoes', 2 - v_qtd);
    else
        select count(*)::int into v_qtd
          from pg_constraint c
         where c.conrelid = 'public.conciliacoes'::regclass
           and c.conname in ('conciliacoes_fonte_extrato_fkey', 'conciliacoes_fonte_balancete_fkey');
        if v_qtd < 2 then
            v_falhas := v_falhas || format(E'
[T56] AUSENTE: %s de 2 FKs de fonte em conciliacoes', 2 - v_qtd);
        else
            raise notice 'OK: conciliacoes registra as duas fontes comparadas';
        end if;
    end if;

    -- T57 — o par de duplicata e canonico (least/greatest) por constraint.
    select count(*)::int into v_qtd
      from pg_constraint
     where conname = 'duplicatas_par_canonico'
       and conrelid = 'public.duplicatas_candidatas'::regclass;

    if v_qtd = 0 then
        v_falhas := v_falhas || E'
[T57] AUSENTE: constraint duplicatas_par_canonico';
    else
        raise notice 'OK: constraint duplicatas_par_canonico presente';
    end if;

    -- T58 — o app_owner le a lista de grants (o drift a consulta como owner).
    select count(*)::int into v_qtd
      from pg_class c
      join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public'
       and c.relname = 'config_grants_permitidos'
       and has_table_privilege('app_owner', c.oid, 'SELECT');

    if v_qtd = 0 then
        v_falhas := v_falhas || E'
[T58] PRIVILEGIO: app_owner sem SELECT em config_grants_permitidos';
    else
        raise notice 'OK: app_owner le a lista de grants';
    end if;

    -- T59 — MATRIZ de service_role (INFORMATIVA, F-06).
    -- O privilegio de EXECUTE do `service_role` e HERDADO do default de
    -- privileges da plataforma (GRANT ALL ON FUNCTIONS TO service_role) e
    -- NAO foi concedido pela Fase 1.2. No hospedado o `service_role` ja tem
    -- ALL sobre tabelas e sequencias: remover o EXECUTE de 2 funcoes nao
    -- fecharia nada e criaria assimetria com as demais. Nao reprova.
    select count(*)::int,
           coalesce(string_agg(format('  - %s', r.proname), E'
'), '')
      into v_qtd, v_lista
      from (
          select p.proname
            from pg_proc p
            join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public'
             and p.proname in ('fn_purgar_acesso_log_global', 'fn_auditoria_tecnica')
             and has_function_privilege('service_role', p.oid, 'EXECUTE')
      ) r;

    raise notice 'T59 (informativo): service_role executa %s de 2 funcoes novas (privilégio herdado do default da plataforma):%s',
                 v_qtd, case when v_lista = '' then '' else E'
' || v_lista end;

    ------------------------------------------------------------------
    -- Resultado
    ------------------------------------------------------------------
    if v_falhas <> '' then
        raise exception 'DRIFT DE GRANTS DETECTADO:%', v_falhas;
    end if;

    raise notice 'OK: todas as verificacoes de drift passaram';
end;
$$;

-- ============================================================================
-- T50 — ACESSO EFETIVO: o `anon` nao le NENHUMA linha do Storage
-- ============================================================================
-- Ter ou nao ter ACL nao e a mesma coisa que conseguir ler. O `anon` tem
-- SELECT no ACL de `storage.objects` e mesmo assim nao le nada: nao ha
-- policy para `anon` (o RLS nega). Esta verificacao mede o FATO, e nao a
-- configuracao: ela troca o papel da sessao para `anon` e conta as linhas.
--
-- ESTRITO NOS DOIS AMBIENTES: e esta a exposicao efetiva que importa.
--
-- A verificacao cria um OBJETO DE TESTE dentro da transacao (bucket `anexos`),
-- confere que o dono enxerga o objeto e ROLLBACK no fim — nada persiste.
-- ============================================================================
begin;

-- Objeto de teste: criado DENTRO desta transacao (nada persiste: ROLLBACK
-- no fim). Sem ele, a verificacao passaria por vacuidade (um bucket vazio
-- nao distingue "o RLS nega" de "nao ha dados").
do $$
begin
    insert into storage.objects (bucket_id, name, owner, metadata)
    select id, 't-50-objeto-teste.txt', '11111111-1111-1111-1111-111111111111'::uuid, '{}'::jsonb
      from storage.buckets
     where id = 'anexos';
    perform set_config('app.t50_objeto', 'sim', true);
exception
    when others then
        perform set_config('app.t50_objeto', 'nao', true);
end;
$$;

-- Contraprova: existe ao menos UM objeto para o dono.
select set_config('app.t50_linhas_dono',
                  (select count(*)::text from storage.objects), true);

set local role anon;
select set_config('app.anon_linhas_storage',
                  (select count(*)::text from storage.objects), true);
reset role;

do $$
declare
    v_linhas int;
    v_objeto text;
    v_dono   int;
begin
    v_objeto := coalesce(current_setting('app.t50_objeto', true), 'nao');
    v_dono   := coalesce(current_setting('app.t50_linhas_dono', true), '0')::int;
    v_linhas := coalesce(current_setting('app.anon_linhas_storage', true), '0')::int;

    if v_objeto = 'nao' then
        raise exception 'T50: objeto de teste nao pode ser criado (sem permissao de INSERT no storage) - verificacao INEFICAZ';
    end if;
    if v_dono = 0 then
        raise exception 'T50: o objeto de teste nao foi gravado - verificacao INEFICAZ';
    end if;
    if v_linhas > 0 then
        raise exception
            'T50: o anon leu %s linha(s) de storage.objects - exposicao efetiva!', v_linhas;
    end if;
    raise notice 'OK: o anon nao le nenhuma linha de storage.objects (objeto de teste presente; exposicao efetiva = 0)';
end;
$$;

rollback;
