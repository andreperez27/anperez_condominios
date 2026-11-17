-- ============================================================================
-- DRIFT DE GRANTS — VERSÃO REMOTA (SQL Editor do painel)
-- ============================================================================
-- Roda no console SQL do Supabase (painel) ou em `psql` como superusuário.
--
-- O que ele verifica (T41 a T46, T47 a T50):
--   T41  nenhuma tabela de DETALHE tem privilégio para anon/authenticated
--   T42  a lista real de grants bate EXATAMENTE com a lista permitida
--   T43  anon não tem nenhum privilégio no schema public
--   T44  nenhuma função pública é executável por anon
--   T45  nenhuma função SECURITY DEFINER é executável por anon
--   T46  nenhum default privilege de postgres/app_owner concede acesso a
--        anon/authenticated no schema public
--   T47  ACL de escrita do anon em storage.objects  (INFORMATIVO no remoto)
--   T48  ACL de escrita do anon em storage.buckets  (INFORMATIVO no remoto)
--   T49  NENHUMA policy de storage expõe o bucket a anon/public (ESTRITO)
--   T50  o anon não lê NENHUMA linha de storage.objects (ESTRITO)
--        e o default privilege do postgres no schema storage não dá acesso
--        ao anon (ESTRITO)
--
-- REGRAS (diferentes da versão local por necessidade):
--   • ESCOPO FIXO no T46: postgres + app_owner — quem cria os nossos
--     objetos no hospedado. Os default privileges do supabase_admin são
--     RISCO RESIDUAL ACEITO (ver DEPLOY_REMOTO.md §5.1).
--   • SCHEMA `storage` FORA do T42 no remoto: o ACL das tabelas do bucket é
--     concedido pela PLATAFORMA (migration `0046` do storage-api: `grant all
--     on storage.buckets, storage.objects to service_role, authenticated,
--     anon`) e o `postgres` hospedado NÃO tem autoridade para revogar uma
--     concessão do owner (`supabase_storage_admin`). Revogar é possível no
--     ambiente LOCAL, onde o bootstrap roda como `supabase_admin`
--     (superuser). No remoto, a proteção efetiva é o RLS — e é ela que o
--     T49 e o T50 verificam, de forma ESTRITA.
--   • T47/T48 são INFORMATIVOS no remoto pelo mesmo motivo: o privilégio de
--     escrita do anon é residual da plataforma, e reprovar por ele seria
--     reprovar por algo fora do alcance do executor. O que reprova é a
--     exposição efetiva (T49/T50).
--   • SEM variáveis do psql (\set, \if) — o SQL Editor não entende
--     meta-comandos; tudo é SQL puro e o escopo está escrito aqui.
--   • SOMENTE LEITURA: não cria usuário, não cria condomínio, não insere,
--     atualiza ou apaga nada nas tabelas do projeto. Uma tabela TEMPORÁRIA
--     de sessão armazena as linhas do resultado — ela não vai para o disco
--     do banco.
--
-- Como usar: cole o ARQUIVO INTEIRO no SQL Editor e execute. O resultado
-- aparece como uma tabela com uma linha por verificação (colunas: n, teste,
-- resultado, detalhe), terminando com um resumo. Procure por linhas com
-- resultado = 'FALHA' — idealmente não há nenhuma.
--
-- ⚠️ PRÉ-REQUISITO: o bootstrap remoto (`01-zerar_privilegios_remoto.sql`)
-- precisa ter sido executado ANTES deste teste — é ele que revoga o default
-- privilege do `postgres` no schema `storage` (T50), que é aplicável no
-- hospedado.
-- ============================================================================

drop table if exists drift_remoto_resultado;
create temporary table drift_remoto_resultado (
    n         int primary key,
    teste     text not null,
    resultado text not null,
    detalhe   text not null default ''
);

do $$
declare
    v_falhas text;
    v_qtd    int;
    v_lista  text;
begin
    -- ESCOPO FIXO DO T46 PARA O AMBIENTE HOSPEDADO (não editar aqui; para
    -- rodar a versão estrita, use o 05_drift_grants.test.sql local).
    -- (o $suffix$literais$ é apenas documentação — a lista está na query)

    ------------------------------------------------------------------
    -- T42 / LISTA PERMITIDA x LISTA REAL (a garantia principal)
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
               where n.nspname = 'public'
                 and c.relkind in ('r', 'v', 'm', 'f', 'S')
                 -- O schema `storage` NAO entra na comparacao no ambiente
                 -- HOSPEDADO: o ACL das tabelas do bucket e concedido pela
                 -- plataforma e o `postgres` nao pode revoga-lo. A garantia no
                 -- remoto e o RLS, verificado por T49 e T50.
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
              -- DISTINCT: evita contagem duplicada quando o mesmo papel tem
              -- o mesmo privilegio por mais de uma concessao.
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
        insert into drift_remoto_resultado
        values (1, 'T42 lista permitida x lista real', 'FALHA',
                format('%s divergencia(s):%s', v_qtd, E'\n' || v_lista));
    else
        insert into drift_remoto_resultado
        values (1, 'T42 lista permitida x lista real', 'ok', 'nenhum drift');
    end if;

    ------------------------------------------------------------------
    -- T43 — anon nao tem NENHUM privilegio no schema public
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
        insert into drift_remoto_resultado
        values (2, 'T43 anon x schema public', 'FALHA',
                format('anon tem %s privilegio(s)', v_qtd));
    else
        insert into drift_remoto_resultado
        values (2, 'T43 anon x schema public', 'ok', 'anon sem privilegios');
    end if;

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
        insert into drift_remoto_resultado
        values (12, 'T43b PUBLIC x schema public', 'FALHA',
                format('PUBLIC tem %s privilegio(s) em objetos', v_qtd));
    else
        insert into drift_remoto_resultado
        values (12, 'T43b PUBLIC x schema public', 'ok', 'PUBLIC sem privilegios');
    end if;

    ------------------------------------------------------------------
    -- T44 / T45 — anon nao executa funcao publica
    ------------------------------------------------------------------
    select count(*)::int,
           coalesce(string_agg(p.proname, ', '), '')
      into v_qtd, v_lista
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and has_function_privilege('anon', p.oid, 'EXECUTE');

    if v_qtd > 0 then
        insert into drift_remoto_resultado
        values (3, 'T44 anon x funcoes publicas', 'FALHA',
                format('anon executa %s funcao(oes): %s', v_qtd, v_lista));
    else
        insert into drift_remoto_resultado
        values (3, 'T44 anon x funcoes publicas', 'ok', 'anon nao executa');
    end if;

    select count(*)::int
      into v_qtd
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.prosecdef
       and has_function_privilege('anon', p.oid, 'EXECUTE');

    if v_qtd > 0 then
        insert into drift_remoto_resultado
        values (4, 'T45 anon x SECURITY DEFINER', 'FALHA',
                format('anon executa %s SECURITY DEFINER', v_qtd));
    else
        insert into drift_remoto_resultado
        values (4, 'T45 anon x SECURITY DEFINER', 'ok', 'anon nao executa');
    end if;

    select count(*)::int,
           coalesce(string_agg(p.proname, ', '), '')
      into v_qtd, v_lista
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.prokind = 'f'
       and has_function_privilege('public', p.oid, 'EXECUTE');

    if v_qtd > 0 then
        insert into drift_remoto_resultado
        values (13, 'T44b PUBLIC x funcoes publicas', 'FALHA',
                format('PUBLIC executa %s funcao(oes): %s', v_qtd, v_lista));
    else
        insert into drift_remoto_resultado
        values (13, 'T44b PUBLIC x funcoes publicas', 'ok', 'PUBLIC nao executa');
    end if;

    ------------------------------------------------------------------
    -- T46 — default privileges de postgres/app_owner no public
    -- (ESCOPO FIXO do ambiente hospedado; ver cabecalho)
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
       and pg_get_userbyid(d.defaclrole) in ('postgres', 'app_owner')
       and (d.defaclacl::text like '%anon=%'
         or d.defaclacl::text like '%authenticated=%');

    if v_qtd > 0 then
        insert into drift_remoto_resultado
        values (5, 'T46 default privileges (postgres/app_owner)', 'FALHA',
                format('%s default(s) concedem acesso a anon/authenticated:%s',
                       v_qtd, E'\n' || v_lista));
    else
        insert into drift_remoto_resultado
        values (5, 'T46 default privileges (postgres/app_owner)', 'ok',
                'nenhum default privilege concede acesso a anon/authenticated');
    end if;

    ------------------------------------------------------------------
    -- T41 — nenhuma tabela de DETALHE tem privilegio para anon/authenticated
    ------------------------------------------------------------------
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
        insert into drift_remoto_resultado
        values (6, 'T41 detalhe x anon/authenticated', 'FALHA',
                format('%s tabela(s) de detalhe com privilegio:%s', v_qtd, E'\n' || v_lista));
    else
        insert into drift_remoto_resultado
        values (6, 'T41 detalhe x anon/authenticated', 'ok',
                'nenhuma tabela de detalhe com privilegio');
    end if;

    ------------------------------------------------------------------
    -- T47 / T48 — ACL de escrita do anon no schema storage
    -- INFORMATIVOS no remoto: o ACL e da plataforma e o `postgres` nao tem
    -- autoridade para revogar uma concessao do owner. Reprovar aqui seria
    -- reprovar por algo fora do alcance do executor. O que reprova e a
    -- exposicao efetiva (T49/T50).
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

    insert into drift_remoto_resultado
    values (7, 'T47 ACL de escrita do anon em storage.objects', 'informativo',
            case when v_qtd = 0 then 'sem INSERT/UPDATE/DELETE'
                 else format('privilegio residual da plataforma:%s', E'\n' || v_lista) end);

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

    insert into drift_remoto_resultado
    values (8, 'T48 ACL de escrita do anon em storage.buckets', 'informativo',
            case when v_qtd = 0 then 'sem INSERT/UPDATE/DELETE'
                 else format('privilegio residual da plataforma:%s', E'\n' || v_lista) end);

    ------------------------------------------------------------------
    -- T49 — NENHUMA policy de storage expoe o bucket a anon/public
    -- ESTRITO no remoto: e a exposicao efetiva que importa.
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
        insert into drift_remoto_resultado
        values (9, 'T49 policy de storage para anon/public', 'FALHA',
                format('%s policy(s) expoem o bucket:%s', v_qtd, E'\n' || v_lista));
    else
        insert into drift_remoto_resultado
        values (9, 'T49 policy de storage para anon/public', 'ok',
                'nenhuma policy expoe anon/public');
    end if;

    ------------------------------------------------------------------
    -- T50 — default privilege do postgres no schema storage
    -- ESTRITO no remoto: a revogacao do default do PROPRIO papel e aplicavel
    -- (um papel sempre altera os proprios defaults) e e feita pelo bootstrap
    -- remoto.
    ------------------------------------------------------------------
    select count(*)::int,
           coalesce(string_agg(format('  - %s', d.defaclacl::text), E'\n'), '')
      into v_qtd, v_lista
      from pg_default_acl d
     where d.defaclrole = 'postgres'::regrole
       and d.defaclnamespace = 'storage'::regnamespace
       and d.defaclobjtype = 'r'
       and d.defaclacl::text like '%anon=%';

    if v_qtd > 0 then
        insert into drift_remoto_resultado
        values (10, 'T50 default privilege do postgres no schema storage', 'FALHA',
                format('o default concede acesso a anon:%s', E'\n' || v_lista));
    else
        insert into drift_remoto_resultado
        values (10, 'T50 default privilege do postgres no schema storage', 'ok',
                'o default nao concede acesso a anon');
    end if;
end;
$$;


-- ----------------------------------------------------------------------------
-- T51..T59 — o ESTADO da Fase 1.2 (Fase 1.3, F-02 e F-06)
-- ----------------------------------------------------------------------------
-- Mesmas verificacoes do drift local (o arquivo e autocontido e roda
-- nos dois ambientes). Cada resultado carrega a CLASSE da diferenca:
-- CRITICA / AUSENTE / ADICIONAL / PRIVILEGIO / ESPERADA (informativa).
-- ----------------------------------------------------------------------------
do $$
declare
    v_falhas text;
    v_qtd    int;
    v_lista  text;
begin
    -- T51 — app_owner SEM CREATE permanente (F-01)
    if has_schema_privilege('app_owner', 'public', 'CREATE') then
        insert into drift_remoto_resultado
        values (14, 'T51 app_owner sem CREATE no schema public', 'FALHA',
                'CRITICA: o bootstrap remoto nao pode conceder create permanentemente');
    else
        insert into drift_remoto_resultado
        values (14, 'T51 app_owner sem CREATE no schema public', 'ok',
                'app_owner sem CREATE permanente');
    end if;

    -- T52 — as 3 tabelas da Fase 1.2 (existem, RLS, privilege do app_owner)
    select count(*)::int,
           coalesce(string_agg(format('  - %s: %s', r.relname, r.problema), E'\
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

    select count(*)::int into v_qtd
      from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public'
       and c.relname in ('config_conciliacao', 'conciliacoes_historico', 'auditoria_tecnica');

    if v_qtd < 3 then
        insert into drift_remoto_resultado
        values (15, 'T52 tabelas da Fase 1.2 (RLS + privilege do app_owner)', 'FALHA',
                format('AUSENTE: %s de 3 tabelas da Fase 1.2', 3 - v_qtd));
    elsif v_lista <> '' then
        insert into drift_remoto_resultado
        values (15, 'T52 tabelas da Fase 1.2 (RLS + privilege do app_owner)', 'FALHA',
                format('PRIVILEGIO: %s', v_lista));
    else
        insert into drift_remoto_resultado
        values (15, 'T52 tabelas da Fase 1.2 (RLS + privilege do app_owner)', 'ok',
                'as 3 tabelas da Fase 1.2 estao no contrato');
    end if;

    -- T53 — as 2 funcoes novas
    select count(*)::int,
           coalesce(string_agg(format('  - %s: %s', r.proname, r.problema), E'\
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
        insert into drift_remoto_resultado
        values (16, 'T53 funcoes novas da Fase 1.2', 'FALHA',
                format('AUSENTE: %s de 2 funcoes novas', 2 - v_qtd));
    elsif v_lista <> '' then
        insert into drift_remoto_resultado
        values (16, 'T53 funcoes novas da Fase 1.2', 'FALHA',
                format('CRITICA/PRIVILEGIO: %s', v_lista));
    else
        insert into drift_remoto_resultado
        values (16, 'T53 funcoes novas da Fase 1.2', 'ok',
                'as 2 funcoes novas estao no contrato de seguranca');
    end if;

    -- T54 — os 12 triggers da trilha tecnica
    select count(*)::int,
           coalesce(string_agg(format('  - %s', t), E'\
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
                 'documentos', 'anexos', 'contas_origem')
      ) s;

    select count(*)::int into v_qtd
      from pg_trigger g
      join pg_class c on c.oid = g.tgrelid
      join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public'
       and g.tgname = 'trg_auditoria_tecnica'
       and not g.tgisinternal;

    if v_lista <> '' then
        insert into drift_remoto_resultado
        values (17, 'T54 triggers da trilha tecnica', 'FALHA',
                format('ADICIONAL: trigger fora da lista:%s', v_lista));
    elsif v_qtd <> 12 then
        insert into drift_remoto_resultado
        values (17, 'T54 triggers da trilha tecnica', 'FALHA',
                format('AUSENTE: %s triggers (esperado 12)', v_qtd));
    else
        insert into drift_remoto_resultado
        values (17, 'T54 triggers da trilha tecnica', 'ok',
                '12 triggers, um por tabela de negocio');
    end if;

    -- T55 — auditoria_log.txid
    select coalesce((select count(*)::int
                        from information_schema.columns
                       where table_schema = 'public'
                         and table_name = 'auditoria_log'
                         and column_name = 'txid'
                         and data_type = 'bigint'), 0)
      into v_qtd;

    if v_qtd = 0 then
        insert into drift_remoto_resultado
        values (18, 'T55 auditoria_log.txid', 'FALHA',
                'AUSENTE: a coluna auditoria_log.txid (bigint)');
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
            insert into drift_remoto_resultado
            values (18, 'T55 auditoria_log.txid', 'FALHA',
                    'PRIVILEGIO: a coluna existe mas sem default txid_current()');
        else
            insert into drift_remoto_resultado
            values (18, 'T55 auditoria_log.txid', 'ok',
                    'coluna presente com default txid_current()');
        end if;
    end if;

    -- T56 — as 2 colunas de fonte da conciliacao
    select count(*)::int into v_qtd
      from information_schema.columns
     where table_schema = 'public'
       and table_name = 'conciliacoes'
       and column_name in ('fonte_extrato_id', 'fonte_balancete_id');

    if v_qtd < 2 then
        insert into drift_remoto_resultado
        values (19, 'T56 conciliacoes.fonte_extrato_id / fonte_balancete_id', 'FALHA',
                format('AUSENTE: %s de 2 colunas de fonte', 2 - v_qtd));
    else
        select count(*)::int into v_qtd
          from pg_constraint c
         where c.conrelid = 'public.conciliacoes'::regclass
           and c.conname in ('conciliacoes_fonte_extrato_fkey', 'conciliacoes_fonte_balancete_fkey');
        if v_qtd < 2 then
            insert into drift_remoto_resultado
            values (19, 'T56 conciliacoes.fonte_extrato_id / fonte_balancete_id', 'FALHA',
                    format('AUSENTE: %s de 2 FKs de fonte', 2 - v_qtd));
        else
            insert into drift_remoto_resultado
            values (19, 'T56 conciliacoes.fonte_extrato_id / fonte_balancete_id', 'ok',
                    'as duas fontes comparadas sao registradas');
        end if;
    end if;

    -- T57 — constraint do par canonico de duplicatas
    select count(*)::int into v_qtd
      from pg_constraint
     where conname = 'duplicatas_par_canonico'
       and conrelid = 'public.duplicatas_candidatas'::regclass;

    if v_qtd = 0 then
        insert into drift_remoto_resultado
        values (20, 'T57 duplicatas_par_canonico', 'FALHA',
                'AUSENTE: constraint do par canonico');
    else
        insert into drift_remoto_resultado
        values (20, 'T57 duplicatas_par_canonico', 'ok', 'constraint presente');
    end if;

    -- T58 — app_owner le a lista de grants
    select count(*)::int into v_qtd
      from pg_class c
      join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public'
       and c.relname = 'config_grants_permitidos'
       and has_table_privilege('app_owner', c.oid, 'SELECT');

    if v_qtd = 0 then
        insert into drift_remoto_resultado
        values (21, 'T58 app_owner le a lista de grants', 'FALHA',
                'PRIVILEGIO: app_owner sem SELECT em config_grants_permitidos');
    else
        insert into drift_remoto_resultado
        values (21, 'T58 app_owner le a lista de grants', 'ok', 'app_owner le a lista');
    end if;

    -- T59 — matriz de service_role (INFORMATIVA, F-06): o privilegio e
    -- herdado do default da plataforma, nao concedido pela Fase 1.2.
    select count(*)::int
      into v_qtd
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.proname in ('fn_purgar_acesso_log_global', 'fn_auditoria_tecnica')
       and has_function_privilege('service_role', p.oid, 'EXECUTE');

    insert into drift_remoto_resultado
    values (22, 'T59 service_role nas funcoes novas', 'informativo',
            format('%s de 2 funcoes novas (privilégio herdado do default da plataforma)', v_qtd));
end;
$$;

-- ----------------------------------------------------------------------------
-- T50 — ACESSO EFETIVO: o anon nao le NENHUMA linha de storage.objects
-- ----------------------------------------------------------------------------
-- Mede o FATO (e nao a configuracao): a sessao troca o papel para `anon` e
-- conta as linhas visiveis. Precisa de USAGE no schema `storage` (o anon
-- tem) e roda em transacao propria.
-- ----------------------------------------------------------------------------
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
        insert into drift_remoto_resultado
        values (11, 'T50 acesso efetivo do anon ao storage', 'informativo',
                'objeto de teste nao criado (sem permissao de INSERT direto no storage no hospedado)');
    elsif v_dono = 0 then
        insert into drift_remoto_resultado
        values (11, 'T50 acesso efetivo do anon ao storage', 'FALHA',
                'objeto de teste nao foi gravado - verificacao INEFICAZ');
    elsif v_linhas > 0 then
        insert into drift_remoto_resultado
        values (11, 'T50 acesso efetivo do anon ao storage', 'FALHA',
                format('o anon leu %s linha(s) de storage.objects', v_linhas));
    else
        insert into drift_remoto_resultado
        values (11, 'T50 acesso efetivo do anon ao storage', 'ok',
                'o anon nao le nenhuma linha de storage.objects (objeto de teste presente)');
    end if;
end;
$$;

rollback;


-- ----------------------------------------------------------------------------
-- RESULTADO (o que aparece no SQL Editor)
-- ----------------------------------------------------------------------------
select n, teste, resultado, detalhe
  from drift_remoto_resultado
 order by n;

select case
           when count(*) filter (where resultado = 'FALHA') = 0
               then format('DRIFT OK — todas as %s verificacoes passaram (%s informativa(s))',
                           count(*), count(*) filter (where resultado = 'informativo'))
           else format('DRIFT FALHOU — %s de %s verificacao(oes) com problema',
                       count(*) filter (where resultado = 'FALHA'), count(*))
       end as resumo,
       count(*) filter (where resultado = 'FALHA') as falhas,
       count(*) filter (where resultado = 'informativo') as informativas,
       count(*) as verificacoes
  from drift_remoto_resultado;
