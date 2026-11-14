-- ============================================================================
-- MIGRATION 20261113002650 — FASE 1.2: AUDITORIA HÍBRIDA
-- ============================================================================
-- FINALIDADE (uma migração, uma finalidade):
--   trilha técnica por trigger + evento semântico por RPC + correlação por
--   transação (txid) + lista positiva de campos permitidos.
--
-- ARQUITETURA (decisão do V3 §2.6)
-- --------------------------------
-- CAMADA 1 — TRILHA TÉCNICA (`public.auditoria_tecnica`, NOVA)
--   Uma linha por ESCRITA em 12 tabelas de decisão de negócio, gravada pelo
--   trigger (FOR EACH ROW) NA MESMA TRANSAÇÃO da mudança:
--     • rollback desfaz a mudança E a trilha (consistência total);
--     • `antes`/`depois` mascarados pela LISTA POSITIVA de campos por
--       tabela (nunca valores financeiros: `valor`, `historico`,
--       `documento`, `texto_origem`, `referencia_extraida`, `hash_arquivo`,
--       `arquivo_nome`, `descricao_conta`, `fornecedor`, `cnpj`, `numero`,
--       `observacao` livre, `titulo`, `resolucao`, `texto`, `resposta`);
--     • `txid` (txid_current()) — CORRELA com a camada 2;
--     • `origem` = 'rpc' (via GUC `app.rpc_nome`, instrumentado nas RPCs
--       corrigidas desta fase) | 'direto' (com JWT de sessão) | 'sistema'
--       (sem contexto de usuário);
--     • `rpc_nome` = nome da RPC (quando aplicável).
--
-- CAMADA 2 — EVENTO SEMÂNTICO (`public.auditoria_log`, EXISTENTE)
--   O "porquê" da decisão (justificativa, parecer, aprovação). Ganha
--   `txid bigint` → as duas camadas se correlacionam PELA TRANSAÇÃO.
--
-- TABELAS INSTRUMENTADAS (12 — as de decisão de negócio, NÃO staging/config)
--   lancamentos, lancamento_rubrica, duplicatas_candidatas,
--   grupos_transferencia, transferencias_internas, contestacoes,
--   pendencias, pendencia_anotacoes, conciliacoes, documentos, anexos,
--   contas_origem.
--   FORA (deliberado): staging_*, config_*, granularidade_ordem, fontes,
--   importacoes, series_historica, membros/perfis/convites (operação
--   administrativa com log próprio) e AS PRÓPRIAS TABELAS DE LOG
--   (anti-recursão).
--
-- LIMITAÇÃO DECLARADA (obrigatória)
-- ---------------------------------
-- A trilha técnica NÃO é proteção contra administradores privilegiados do
-- banco: um superuser (ou owner) pode desabilitar/dropar o trigger ou
-- apagar a trilha. A garantia é de INTEGRIDADE NO NÍVEL DA APLICAÇÃO
-- (nenhuma rota da aplicação escapa da trilha) e de AUDITABILIDADE
-- (responsável registrado), não de inviolabilidade. O `service_role`
-- (BYPASSRLS) escreve direto: o trigger REGISTRA a mudança (com
-- `origem='sistema'` se não há contexto), mas não impede.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. auditoria_tecnica (CAMADA 1)
-- ----------------------------------------------------------------------------
create table if not exists public.auditoria_tecnica (
    id           uuid primary key default gen_random_uuid(),
    condominio_id uuid,
    usuario_id   uuid,
    operacao     text not null
        check (operacao in ('insert', 'update', 'delete')),
    tabela       text not null,
    entidade_id  text,
    antes        jsonb,
    depois       jsonb,
    txid         bigint not null default txid_current(),
    origem       text not null default 'direto'
        check (origem in ('rpc', 'direto', 'sistema')),
    rpc_nome     text,
    criado_em    timestamptz not null default now()
);

create index if not exists ix_auditoria_tecnica_condominio_txid
    on public.auditoria_tecnica (condominio_id, txid);

comment on table public.auditoria_tecnica is
    'Trilha tecnica de escritas (camada 1 da auditoria hibrida). Campos mascarados pela lista positiva.';

alter table public.auditoria_tecnica enable row level security;
alter table public.auditoria_tecnica force  row level security;

-- ----------------------------------------------------------------------------
-- 2. auditoria_log (CAMADA 2) ganha txid para CORRELA com a camada 1
-- ----------------------------------------------------------------------------
alter table public.auditoria_log
    add column if not exists txid bigint;

-- O txid e preenchido pelo DEFAULT: toda gravacao semantica (as 8 RPCs que
-- escrevem em auditoria_log) passa a carregar a transacao em que ocorreu,
-- sem precisar alterar cada RPC.
alter table public.auditoria_log
    alter column txid set default txid_current();

-- ----------------------------------------------------------------------------
-- 3. fn_auditoria_tecnica — trigger FOR EACH ROW, lista positiva por tabela
-- ----------------------------------------------------------------------------
create or replace function public.fn_auditoria_tecnica()
returns trigger
language plpgsql
volatile
security definer
set search_path = public, auth, extensions, pg_temp
as $fn$
declare
    v_linha     jsonb;
    v_old       jsonb;
    v_new       jsonb;
    v_cond      uuid;
    v_campos    text[];
    v_antes     jsonb;
    v_depois    jsonb;
    v_entidade  text;
    v_origem    text;
    v_rpc       text;
begin
    v_old := to_jsonb(old);
    v_new := to_jsonb(new);
    v_linha := coalesce(v_new, v_old);

    v_cond := nullif(v_linha ->> 'condominio_id', '')::uuid;

    -- Lista positiva por tabela — NUNCA campos livres/financeiros/sensíveis.
    v_campos := case tg_table_name
        when 'lancamentos' then array[
            'id', 'status', 'status_classificacao', 'origem_classificacao',
            'fundo_id', 'unidade_id', 'competencia_id', 'grupo_transferencia_id',
            'data_lancamento', 'data_vencimento', 'estornado_por_lancamento_id']
        when 'lancamento_rubrica' then array[
            'lancamento_id', 'rubrica_id', 'fundo_id', 'status', 'origem', 'confianca']
        when 'duplicatas_candidatas' then array[
            'id', 'status', 'criterio', 'lancamento_a_id', 'lancamento_b_id']
        when 'grupos_transferencia' then array[
            'id', 'condominio_id', 'competencia_id', 'grupo_ref']
        when 'transferencias_internas' then array[
            'id', 'grupo_transferencia_id', 'status']
        when 'contestacoes' then array[
            'id', 'tipo', 'status']
        when 'pendencias' then array[
            'id', 'tipo', 'origem', 'gravidade', 'status']
        when 'pendencia_anotacoes' then array[
            'id', 'pendencia_id', 'autor_id']
        when 'conciliacoes' then array[
            'id', 'competencia_id', 'fundo_id', 'status',
            'diferenca_creditos', 'diferenca_debitos', 'diferenca_saldo_final']
        when 'documentos' then array[
            'id', 'tipo', 'competencia_id', 'lancamento_id']
        when 'anexos' then array[
            'id', 'status', 'liberado_para_leitor',
            'liberado_em', 'liberado_por', 'documento_id', 'lancamento_id']
        when 'contas_origem' then array[
            'id', 'fundo_id', 'rubrica_id', 'status',
            'decidido_por', 'decidido_em']
        else array['id']
    end;

    if tg_op = 'INSERT' then
        v_antes  := null;
        v_depois := (select jsonb_object_agg(k, v_new -> k)
                       from unnest(v_campos) as k
                      where v_new ? k);
    elsif tg_op = 'UPDATE' then
        v_antes  := (select jsonb_object_agg(k, v_old -> k)
                       from unnest(v_campos) as k
                      where v_old ? k);
        v_depois := (select jsonb_object_agg(k, v_new -> k)
                       from unnest(v_campos) as k
                      where v_new ? k);
    else  -- DELETE
        v_antes  := (select jsonb_object_agg(k, v_old -> k)
                       from unnest(v_campos) as k
                      where v_old ? k);
        v_depois := null;
    end if;

    v_entidade := coalesce(
        v_linha ->> 'id',
        v_linha ->> 'lancamento_id',
        v_linha ->> 'pendencia_id',
        v_linha ->> 'grupo_transferencia_id',
        v_linha ->> 'conciliacao_id',
        v_linha ->> 'documento_id',
        '');

    v_rpc := nullif(current_setting('app.rpc_nome', true), '');
    v_origem := case
                    when v_rpc is not null then 'rpc'
                    when coalesce(current_setting('request.jwt.claim.sub', true), '') <> '' then 'direto'
                    else 'sistema'
                end;

    insert into public.auditoria_tecnica (
        condominio_id, usuario_id, operacao, tabela, entidade_id,
        antes, depois, txid, origem, rpc_nome
    )
    values (
        v_cond,
        public.fn_usuario_atual(),
        lower(tg_op),
        tg_table_name,
        v_entidade,
        v_antes,
        v_depois,
        txid_current(),
        v_origem,
        v_rpc
    );

    return coalesce(new, old);
end;
$fn$;

-- ----------------------------------------------------------------------------
-- 4. Triggers nas 12 tabelas de negócio (idempotente)
-- ----------------------------------------------------------------------------
do $$
declare
    t text;
    tabelas text[] := array[
        'lancamentos', 'lancamento_rubrica', 'duplicatas_candidatas',
        'grupos_transferencia', 'transferencias_internas', 'contestacoes',
        'pendencias', 'pendencia_anotacoes', 'conciliacoes',
        'documentos', 'anexos', 'contas_origem'];
begin
    foreach t in array tabelas loop
        execute format('drop trigger if exists trg_auditoria_tecnica on public.%I', t);
        execute format(
            'create trigger trg_auditoria_tecnica
                after insert or update or delete on public.%I
                for each row
                execute function public.fn_auditoria_tecnica()', t);
    end loop;
end;
$$;

-- ----------------------------------------------------------------------------
-- 5. Revokes/grants + lista permitida do T42 (os dois lados)
-- ----------------------------------------------------------------------------
revoke all on table public.auditoria_tecnica from public, anon, authenticated;
grant insert, select on public.auditoria_tecnica to app_owner;

-- A lista permitida (`config_grants_permitidos`) documenta o que
-- `anon`/`authenticated` PODEM ter (fonte do drift T42) — os privilégios do
-- `app_owner` não entram nela (ver migration 02600, mesmo motivo).

-- A trilha é gravada por um trigger FOR EACH ROW numa tabela com FORCE RLS:
-- a função tem de rodar como um papel BYPASSRLS (app_owner), ou o INSERT
-- falharia com violação de RLS em toda escrita de negócio.
grant create on schema public to app_owner;
alter function public.fn_auditoria_tecnica() owner to app_owner;
revoke create on schema public from app_owner;

revoke all on function public.fn_auditoria_tecnica() from public, anon, authenticated;
-- (Não há grant a authenticated/postgres: trigger functions não precisam.)
