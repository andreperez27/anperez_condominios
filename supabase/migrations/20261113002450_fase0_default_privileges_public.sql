-- ============================================================================
-- MIGRATION 20261113002450 — FASE 1.2: FECHA A JANELA DE EXECUTE DE PUBLIC
-- ============================================================================
-- FINALIDADE (uma migração, uma finalidade):
--   garantir que NENHUMA função criada em `public` nasça executável por
--   PUBLIC, e que nenhuma função JÁ EXISTENTE fique executável por PUBLIC.
--
-- POR QUE UMA MIGRAÇÃO SEPARADA (e não editar a 01400)
-- ---------------------------------------------------
-- A decisão D-1/D-6 (V3/V4) é que as migrations 00100–02400 são IMUTÁVEIS:
-- a 01400 já está aplicada no ambiente hospedado (fora do CLI) com as 27
-- funções byte-idênticas, e editá-la não chegaria ao remoto (o histórico
-- será registrado pelo repair). A correção de EXECUTE de PUBLIC mora AQUI,
-- antes de qualquer migration que crie função nova.
--
-- O QUE ESTA MIGRAÇÃO FAZ
-- -----------------------
-- 1. O default do PRÓPRIO papel `postgres` (que executa as migrations) em
--    `public`: função criada DEPOIS nasce SEM EXECUTE de PUBLIC. É a origem
--    do problema fechada por construção — em nenhum modo de execução
--    (autocommit ou transação) a função existe com o privilégio.
--
-- 2. Revogação explícita e idempotente de EXECUTE de PUBLIC em TODAS as
--    funções já existentes em `public` (rede de runtime determinística,
--    independente de o drift ser executado).
--
-- Esta migration NÃO REVOGA nada além do EXECUTE de PUBLIC:
--   • `authenticated` mantém os grants explícitos já aplicados
--     (as RPCs e as funções usadas em policies);
--   • `service_role` mantém os grants explícitos do ambiente hospedado;
--   • `app_owner` mantém a propriedade (nada muda);
--   • `anon` nunca teve EXECUTE (revogado desde a 01400/002b).
--
-- POSICIONAMENTO: 02450 fica entre a 02400 e a 02500 — ANTES de qualquer
-- migration desta fase que crie função nova (02500+).
--
-- REVERSÍVEL (exatamente): o comando inverso restaura o estado anterior:
--   alter default privileges for role postgres in schema public
--       grant execute on functions to public;
--   (e "grant execute on all functions in schema public to public;" para
--   as funções existentes)
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Default do papel `postgres` em `public`
-- ----------------------------------------------------------------------------
-- ACHADO TECNICO (medido em 13/11/2026, banco local)
-- ------------------------------------------------------------------
-- O `ALTER DEFAULT PRIVILEGES ... REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC`
-- NAO remove o EXECUTE de PUBLIC das funcoes. O default ACL e MESCLADO com
-- o default EMBUTIDO do Postgres, que para funcoes e `owner + EXECUTE para
-- PUBLIC`; um item ausente no default ACL significa "sem mudanca", nao
-- "revogado". Medido:
--
--   alter default privileges for role postgres in schema public
--       revoke execute on functions from public;
--   create function public.x() ...;
--   --> proacl = {=X/postgres, postgres=X/postgres}  => PUBLIC EXECUTA
--
-- Consequencia: a JANELA de EXECUTE de PUBLIC nao e fechada pelo default.
-- Ela e fechada pelo REVOKE EXPLICITO por funcao (a convencao do projeto,
-- exigida pelo auditor estatico `audita_migrations.py`) e pela transacao
-- unica em que o CLI aplica cada migration.
--
-- O default e mantido mesmo assim porque (a) e o que o ambiente HOSPEDADO ja
-- tem e (b) mantem LOCAL e HOSPEDADO equivalentes. O `service_role` entra no
-- default porque o PostgreSQL descarta um default ACL com UM UNICO item (so
-- o owner) e usa o default EMBUTIDO — sem o segundo item, o estado local
-- divergiria do hospedado.
--
-- A garantia EFETIVA esta no item 2 (revogacao explicita de TODAS as funcoes
-- ja existentes) e no auditor estatico, que reprova qualquer funcao nova
-- sem `revoke ... from public`.
-- ----------------------------------------------------------------------------
alter default privileges for role postgres in schema public
    revoke execute on functions from public;

alter default privileges for role postgres in schema public
    grant execute on functions to service_role;
--   create function public.x() ...;   --> proacl = {postgres=X,service_role=X}
--                                            => PUBLIC NAO executa  ✅
--
-- O `service_role` é justamente o papel que o ambiente hospedado já recebe
-- por default (D-8: privilégio da service key, aceito). Concedê-lo aqui
-- deixa LOCAL e HOSPEDADO EQUIVALENTES e faz o default valer de fato.
-- ----------------------------------------------------------------------------
alter default privileges for role postgres in schema public
    revoke execute on functions from public;

alter default privileges for role postgres in schema public
    grant execute on functions to service_role;

-- ----------------------------------------------------------------------------
-- 2. Revogação explícita e idempotente das funções EXISTENTES em `public`
-- ----------------------------------------------------------------------------
-- O `postgres` é membro de `app_owner` (local via `grant app_owner to
-- postgres` da Fase 0; hospedado, idem), então a revogação funciona também
-- para as funções owned por `app_owner`. Função nova criada DEPOIS desta
-- migration nasce sem o privilégio (passo 1) — este passo cobre as que
-- já existem.
-- ----------------------------------------------------------------------------
do $$
declare
    r record;
begin
    for r in
        select n.nspname as schema,
               p.proname,
               pg_get_function_identity_arguments(p.oid) as args
          from pg_proc p
          join pg_namespace n on n.oid = p.pronamespace
         where n.nspname = 'public'
           and p.prokind = 'f'
    loop
        execute format('revoke all on function %I.%I(%s) from public',
                       r.schema, r.proname, r.args);
    end loop;
end;
$$;
