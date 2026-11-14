-- ============================================================================
-- MIGRATION 20261113002550 — FASE 1.2: PRIVILÉGIOS DO app_owner
-- ============================================================================
-- FINALIDADE (uma migração, uma finalidade):
--   regularizar a propriedade e o CREATE do `app_owner`, remover o grant
--   inoperante de `granularidade_ordem` e reescrever a purga do log de
--   acesso com escopo obrigatório por condomínio.
--
-- ITENS
-- -----
-- D4  `granularidade_ordem`: o `grant select ... to authenticated` prometia
--     acesso e entregava 0 linhas (a tabela tem RLS enable+force e NENHUMA
--     policy) e não tem nenhum consumidor funcional (o front não existe;
--     os consumidores internos leem via SECURITY DEFINER/views OWNER
--     app_owner). Removido o grant E a linha correspondente da lista
--     permitida `config_grants_permitidos` — os dois lados juntos, para o
--     T42 não acusar drift. Se uma tela futura precisar da escala, o
--     caminho é uma superfície de leitura dedicada (função), não a tabela.
--     (Decisão D4 — adendo D4/D6, resolvida sem dependência funcional.)
--
-- D5  `app_owner` SEM CREATE PERMANENTE no schema public. O `CREATE` só é
--     necessário para transferências de propriedade (`ALTER ... OWNER TO`):
--     a migração concede `CREATE`, transfere e REVOGA `CREATE` em seguida.
--
-- N9  Transferências de propriedade: `fn_usuario_atual`, `fn_log_escrita`,
--     `fn_purgar_acesso_log`, `fn_purgar_acesso_log_global` (nova, idem) e
--     os 4 helpers de revogação `fn_revogar_*` passam para `app_owner`
--     (BYPASSRLS). Motivo: as três funções de escrita
--     (`fn_log_escrita` na trilha técnica, `fn_purgar_acesso_log*` no
--     cleanup) operam sobre tabelas com FORCE RLS e não têm policy para
--     ninguém — o owner BYPASSRLS é o que as faz funcionar. Os
--     revogadores e `fn_usuario_atual` alinham-se ao contrato do projeto
--     (funções privilegiadas, owner app_owner).
--
-- I   `fn_purgar_acesso_log`: antes, com p_condominio_id = NULL, usava o
--     MAIOR meses_retencao de TODOS os condomínios e apagava linhas de
--     todos — um condomínio com retenção maior (obrigação legal) tinha o
--     log apagado antes do prazo. Contrato novo:
--       • p_condominio_id é OBRIGATÓRIO: NULL levanta 42501, nunca apaga
--         globalmente por omissão;
--       • apaga SÓ as linhas do condomínio, usando a PRÓPRIA retenção de
--         `config_retencao_acesso` daquele condomínio (fallback 12 meses);
--       • grava um registro da execução em `acesso_log`
--         (operacao='delete', detalhes = {tipo:'purga', condominio_id,
--         meses, removidos}) DEPOIS do DELETE;
--       • purga GLOBAL continua possível, mas em função SEPARADA
--         (`fn_purgar_acesso_log_global()`), iterando condomínio a
--         condomínio com a retenção INDIVIDUAL de cada um; executável
--         apenas por `postgres` (nunca authenticated);
--       • isola o condomínio A de B mesmo com B tendo retenção menor.
--
-- ASSIMETRIA CONSCIENTE (e deliberadamente NÃO replicada a remoto)
-- -----------------------------------------------------------------
-- O bootstrap LOCAL concede escrita (INSERT/UPDATE) ao `app_owner` em 8
-- tabelas de negócio (competencias, fontes_importacao, fundos, importacoes,
-- membros, perfis, rubricas, serie_historica_resumo) — por causa dos
-- HELPERS DE TESTE (test_criar_usuario insere em perfis/membros, as
-- fixtures criam competências/fontes/fundos). Nenhuma função de produção
-- escreve nessas tabelas (verificado: 0 ocorrências). O ambiente hospedado
-- NÃO recebe esses grants: quem precisar, no futuro, deve conceder o
-- MÍNIMO na mesma migração da RPC que exija, com a validação de tenant
-- dela (nunca um grant global antecipado).
--
-- ORDEM: as funções-alvo (novas e reescritas) são criadas ANTES do bloco
-- D5+N9, para que a transferência de propriedade aconteça com o CREATE
-- (temporário) já concedido — e o `revoke create` por último.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- D4. Remove o grant inoperante de `granularidade_ordem` e a sua linha na
--     lista permitida (os DOIS lados, para o T42 não divergir).
-- ----------------------------------------------------------------------------
revoke select on public.granularidade_ordem from authenticated;

delete from public.config_grants_permitidos
 where schema_nome = 'public'
   and objeto_nome = 'granularidade_ordem'
   and papel = 'authenticated';

-- O `app_owner` precisa LER a lista permitida (o teste de drift a consulta
-- como owner). A lista documenta o que `anon`/`authenticated` podem ter — os
-- privilégios do `app_owner` não são comparados por ela (ver migration
-- 02600: assimetria deliberada entre LOCAL e HOSPEDADO).
grant select on public.config_grants_permitidos to app_owner;

-- D8: o `app_importador` fica SEM privilegio de tabela no schema public.
-- Os grants que ele tinha (fontes_importacao, importacoes, staging_*,
-- serie_historica_resumo) eram INEFICAIS: nao ha NENHUMA policy para ele e
-- as tabelas tem FORCE ROW LEVEL SECURITY — ou seja, prometiam acesso e nao
-- entregavam nada. O importador de producao (P1) escreve por RPCs
-- controladas, executadas pelo papel tecnico, com validacao de tenant.
-- A revogação é DINÂMICA (todos os objetos do schema public): a migration
-- 01200 concedeu privilégios ao `app_importador` em 7 tabelas e listá-los
-- aqui seria fragile (qualquer tabela nova escaparia).
do $$
declare
    r record;
begin
    for r in
        select c.relname,
               case c.relkind
                    when 'S' then 'sequence'
                    when 'm' then 'materialized view'
                    else 'table'   -- views usam "ON TABLE" no REVOKE
               end as tipo
          from pg_class c
          join pg_namespace n on n.oid = c.relnamespace
         where n.nspname = 'public'
           and c.relkind in ('r', 'v', 'm', 'S')
    loop
        execute format('revoke all on %s public.%I from app_importador',
                       r.tipo, r.relname);
    end loop;
end;
$$;

-- ----------------------------------------------------------------------------
-- I. fn_purgar_acesso_log — condomínio obrigatório, retenção individual,
--    registro da execução. (Assinatura preservada: (uuid, default null).)
-- ----------------------------------------------------------------------------
create or replace function public.fn_purgar_acesso_log(p_condominio_id uuid default null)
returns bigint
language plpgsql
volatile
security definer
set search_path = public, auth, extensions, pg_temp
as $fn$
declare
    v_meses     integer;
    v_removidos bigint;
    v_usuario   uuid := public.fn_usuario_atual();
begin
    perform set_config('app.rpc_nome', 'fn_purgar_acesso_log', true);

    -- O condomínio é OBRIGATÓRIO. Purga global só pela função separada
    -- (fn_purgar_acesso_log_global), executável apenas por postgres.
    if p_condominio_id is null then
        raise exception 'informe o condominio (fn_purgar_acesso_log_global para purga geral)'
            using errcode = '42501';
    end if;

    -- A retenção é a DO PRÓPRIO condomínio (fallback 12 meses).
    select coalesce(
               (select c.meses_retencao
                  from public.config_retencao_acesso c
                 where c.condominio_id = p_condominio_id),
               12)
      into v_meses;

    delete from public.acesso_log
     where condominio_id = p_condominio_id
       and criado_em < now() - make_interval(months => v_meses);

    get diagnostics v_removidos = row_count;

    -- O registro vem DEPOIS do DELETE: é sempre mais novo que o corte.
    insert into public.acesso_log (
        condominio_id, usuario_id, operacao, recurso, entidade_id, detalhes
    )
    values (
        p_condominio_id,
        v_usuario,
        'delete'::public.operacao_acesso,
        'fn_purgar_acesso_log',
        p_condominio_id::text,
        jsonb_build_object(
            'tipo', 'purga',
            'condominio_id', p_condominio_id,
            'meses', v_meses,
            'removidos', v_removidos
        )
    );

    return v_removidos;
end;
$fn$;

-- ----------------------------------------------------------------------------
-- I. fn_purgar_acesso_log_global — purga TODOS os condomínios, um a um,
--    respeitando a retenção INDIVIDUAL de cada um. Nunca um máximo global.
--    Executável apenas por `postgres` (manutenção). NUNCA authenticated.
-- ----------------------------------------------------------------------------
create or replace function public.fn_purgar_acesso_log_global()
returns table (
    condominio_id uuid,
    removidos     bigint
)
language plpgsql
volatile
security definer
set search_path = public, auth, extensions, pg_temp
as $fn$
declare
    r record;
    v_meses     integer;
    v_removidos bigint;
begin
    perform set_config('app.rpc_nome', 'fn_purgar_acesso_log_global', true);

    for r in
        select c.condominio_id
          from public.config_retencao_acesso c
        union
        select distinct l.condominio_id
          from public.acesso_log l
         where l.condominio_id is not null
    loop
        select coalesce(
                   (select c.meses_retencao
                      from public.config_retencao_acesso c
                     where c.condominio_id = r.condominio_id),
                   12)
          into v_meses;

        delete from public.acesso_log al
         where al.condominio_id = r.condominio_id
           and al.criado_em < now() - make_interval(months => v_meses);

        get diagnostics v_removidos = row_count;

        insert into public.acesso_log (
            condominio_id, usuario_id, operacao, recurso, entidade_id, detalhes
        )
        values (
            r.condominio_id,
            public.fn_usuario_atual(),
            'delete'::public.operacao_acesso,
            'fn_purgar_acesso_log_global',
            r.condominio_id::text,
            jsonb_build_object(
                'tipo', 'purga_global',
                'condominio_id', r.condominio_id,
                'meses', v_meses,
                'removidos', v_removidos
            )
        );

        condominio_id := r.condominio_id;
        removidos := v_removidos;
        return next;
    end loop;
    return;
end;
$fn$;

-- ----------------------------------------------------------------------------
-- D5 + N9. CREATE temporário, transferências de propriedade, REVOKE final.
-- ----------------------------------------------------------------------------
grant create on schema public to app_owner;

alter function public.fn_usuario_atual() owner to app_owner;
alter function public.fn_log_escrita() owner to app_owner;
alter function public.fn_purgar_acesso_log(uuid) owner to app_owner;
alter function public.fn_purgar_acesso_log_global() owner to app_owner;
alter function public.fn_revogar_tabelas_publicas() owner to app_owner;
alter function public.fn_revogar_sequencias_publicas() owner to app_owner;
alter function public.fn_revogar_funcoes_publicas() owner to app_owner;
alter function public.fn_revogar_objetos_futuros() owner to app_owner;

revoke create on schema public from app_owner;

-- ----------------------------------------------------------------------------
-- REVOKE EXPLÍCITO e GRANT
-- ----------------------------------------------------------------------------
revoke all on function public.fn_purgar_acesso_log(uuid) from public, anon, authenticated;
revoke all on function public.fn_purgar_acesso_log_global() from public, anon, authenticated;

-- Manutenção apenas pelo papel técnico; nunca pelo authenticated.
grant execute on function public.fn_purgar_acesso_log(uuid) to postgres;
grant execute on function public.fn_purgar_acesso_log_global() to postgres;

-- Funções utilitárias/digestoras: sem acesso do authenticated.
revoke all on function public.fn_usuario_atual() from public, anon, authenticated;
revoke all on function public.fn_log_escrita() from public, anon, authenticated;
revoke all on function public.fn_revogar_tabelas_publicas() from public, anon, authenticated;
revoke all on function public.fn_revogar_sequencias_publicas() from public, anon, authenticated;
revoke all on function public.fn_revogar_funcoes_publicas() from public, anon, authenticated;
revoke all on function public.fn_revogar_objetos_futuros() from public, anon, authenticated;

grant execute on function public.fn_usuario_atual() to authenticated;
grant execute on function public.fn_revogar_tabelas_publicas() to postgres;
grant execute on function public.fn_revogar_sequencias_publicas() to postgres;
grant execute on function public.fn_revogar_funcoes_publicas() to postgres;
grant execute on function public.fn_revogar_objetos_futuros() to postgres;
