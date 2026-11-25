-- ============================================================================
-- MIGRATION — E5.4 P1: VÍNCULO DOCUMENTO-LANÇAMENTO (N:N)
-- ============================================================================
-- FINALIDADE:
--   permitir que um documento comprove vários lançamentos e que um lançamento
--   tenha vários documentos, com rastreabilidade, integridade referencial e
--   isolamento por condomínio.
--
-- PRESERVAÇÃO HISTÓRICA (autorização E5.4 P1, seção 3):
--   NENHUMA exclusão física em cascata. As FKs usam ON DELETE RESTRICT:
--   excluir um documento ou lançamento com vínculo é BLOQUEADO. Desfazer um
--   vínculo é UPDATE para REJEITADO (desvinculação lógica), preservando o
--   histórico em auditoria_tecnica.
--
-- INTEGRIDADE ENTRE CONDOMÍNIOS (seção 4):
--   FKs COMPOSTAS (id, condominio_id) nas tabelas pai — padrão já usado em
--   fontes_importacao → config_documentos_esperados (condominio_id, tipo).
--   A validação nas RPCs é defesa em profundidade, não única barreira.
--
-- CORREÇÃO REGISTRADA (complementação E5.4 P1):
--   documentos.lancamento_id NÃO tem UNIQUE (apenas índice). Esta tabela é
--   necessária por rastreabilidade/cardinalidade N:N, não por unicidade.
--
-- IDEMPOTENTE: create table if not exists, create or replace function,
--   drop policy if exists, adição de constraint protegida por DO $$.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 0. UNIQUE compostas nas tabelas pai (pre-condição para FK composta)
-- ----------------------------------------------------------------------------
-- id já é PK, logo (id, condominio_id) é unicamente determinado. Nenhuma linha
-- existente é afetada.
do $$
begin
    if not exists (
        select 1 from pg_constraint
        where conname = 'documentos_id_condominio_unico'
          and conrelid = 'public.documentos'::regclass
    ) then
        alter table public.documentos
            add constraint documentos_id_condominio_unico unique (id, condominio_id);
    end if;
    if not exists (
        select 1 from pg_constraint
        where conname = 'lancamentos_id_condominio_unico'
          and conrelid = 'public.lancamentos'::regclass
    ) then
        alter table public.lancamentos
            add constraint lancamentos_id_condominio_unico unique (id, condominio_id);
    end if;
end;
$$;

-- ----------------------------------------------------------------------------
-- 1. Tabela de vínculo N:N
-- ----------------------------------------------------------------------------
create table if not exists public.documento_lancamento (
    id                uuid primary key default gen_random_uuid(),
    condominio_id     uuid not null references public.condominios(id) on delete restrict,

    documento_id      uuid not null,
    lancamento_id     uuid not null,

    origem_vinculo    text not null default 'manual'
        check (origem_vinculo in ('automatico', 'manual')),
    status            text not null default 'SUGERIDO'
        check (status in ('SUGERIDO', 'CONFIRMADO', 'REJEITADO')),

    confianca         numeric(4,3) check (confianca is null or (confianca >= 0 and confianca <= 1)),
    evidencia         text,

    confirmado_por    uuid references public.perfis(id),
    confirmado_em     timestamptz,
    criado_por        uuid references public.perfis(id),
    criado_em         timestamptz not null default now(),

    constraint documento_lancamento_unico unique (documento_id, lancamento_id),

    -- FKs COMPOSTAS: proteção no próprio banco contra vínculo cross-tenant.
    -- ON DELETE RESTRICT: preserva histórico — nunca cascata.
    constraint documento_lancamento_documento_fk
        foreign key (documento_id, condominio_id)
        references public.documentos (id, condominio_id) on delete restrict,
    constraint documento_lancamento_lancamento_fk
        foreign key (lancamento_id, condominio_id)
        references public.lancamentos (id, condominio_id) on delete restrict,

    -- CONFIRMADO exige responsável e data; REJEITADO não pode ter confirmação.
    constraint documento_lancamento_confirmacao check (
        (status <> 'CONFIRMADO' or (confirmado_por is not null and confirmado_em is not null))
        and (status <> 'REJEITADO' or (confirmado_por is null and confirmado_em is null))
    )
);

comment on table public.documento_lancamento is
    'Vínculo N:N entre documentos e lançamentos. NUNCA exclui: desvínculo é UPDATE para REJEITADO, com histórico em auditoria_tecnica.';

create index if not exists ix_doc_lanc_condominio_status
    on public.documento_lancamento (condominio_id, status);
create index if not exists ix_doc_lanc_lancamento
    on public.documento_lancamento (lancamento_id) where status = 'CONFIRMADO';
create index if not exists ix_doc_lanc_documento
    on public.documento_lancamento (documento_id) where status = 'CONFIRMADO';

-- O owner das RPCs (app_owner) precisa de DML minima na tabela.
-- SEM DELETE: desvinculacao e' logica (UPDATE para REJEITADO).
grant select, insert, update on public.documento_lancamento to app_owner;

-- ----------------------------------------------------------------------------
-- 2. RLS — ENABLE + FORCE + REVOKE triplo
-- ----------------------------------------------------------------------------
alter table public.documento_lancamento enable row level security;
alter table public.documento_lancamento force  row level security;

revoke all on table public.documento_lancamento from public, anon, authenticated;

drop policy if exists documento_lancamento_leitura on public.documento_lancamento;
create policy documento_lancamento_leitura on public.documento_lancamento
    for select to authenticated
    using (
        public.fn_e_membro(condominio_id, 'auditor')
        or public.fn_e_membro(condominio_id, 'sindico')
        or public.fn_e_membro(condominio_id, 'conselho_fiscal')
    );

-- Nenhuma policy de escrita direta: gravacao somente por RPCs SECURITY DEFINER.

-- ----------------------------------------------------------------------------
-- 3. Auditoria — estender lista positiva de fn_auditoria_tecnica
-- ----------------------------------------------------------------------------
-- Mantém TODAS as entradas da versão anterior (20261121150000) e acrescenta
-- documento_lancamento. Nenhum mecanismo novo de auditoria é criado.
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
            'decidido_por', 'decidido_em', 'nome_padronizado',
            'tipo_conta', 'ativo', 'atualizado_por']
        when 'contas_origem_identificacao' then array[
            'id', 'conta_origem_id', 'apelido', 'status', 'conta_sugerida_id',
            'quantidade_ocorrencias', 'ultima_competencia',
            'desativado_em', 'desativado_por', 'atualizado_por']
        when 'documento_lancamento' then array[
            'id', 'condominio_id', 'documento_id', 'lancamento_id',
            'origem_vinculo', 'status', 'confianca',
            'confirmado_por', 'confirmado_em']
        else array['id']
    end;

    if tg_op = 'INSERT' then
        v_antes := null;
        v_depois := (select jsonb_object_agg(k, v_new -> k)
                       from unnest(v_campos) as k where v_new ? k);
    elsif tg_op = 'UPDATE' then
        v_antes := (select jsonb_object_agg(k, v_old -> k)
                       from unnest(v_campos) as k where v_old ? k);
        v_depois := (select jsonb_object_agg(k, v_new -> k)
                       from unnest(v_campos) as k where v_new ? k);
    else
        v_antes := (select jsonb_object_agg(k, v_old -> k)
                       from unnest(v_campos) as k where v_old ? k);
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
    ) values (
        v_cond, public.fn_usuario_atual(), lower(tg_op), tg_table_name,
        v_entidade, v_antes, v_depois, txid_current(), v_origem, v_rpc
    );

    return coalesce(new, old);
end;
$fn$;

drop trigger if exists trg_auditoria_tecnica on public.documento_lancamento;
create trigger trg_auditoria_tecnica
    after insert or update or delete on public.documento_lancamento
    for each row execute function public.fn_auditoria_tecnica();

revoke all on function public.fn_auditoria_tecnica() from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 4. RPCs — SECURITY DEFINER, owner app_owner, revoke triplo
-- ----------------------------------------------------------------------------
grant create on schema public to app_owner;

-- ----------------------------------------------------------------------------
-- 4.1 fn_documentos_do_lancamento — documentos vinculados a um lançamento
-- ----------------------------------------------------------------------------
create or replace function public.fn_documentos_do_lancamento(
    p_condominio_id uuid,
    p_lancamento_id uuid
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $fn$
begin
    perform set_config('app.rpc_nome', 'fn_documentos_do_lancamento', true);
    if not public.fn_acessa_condominio(p_condominio_id) then
        raise exception 'sem acesso ao condominio' using errcode = '42501';
    end if;
    if not public.fn_e_membro(p_condominio_id, 'auditor')
       and not public.fn_e_membro(p_condominio_id, 'sindico')
       and not public.fn_e_membro(p_condominio_id, 'conselho_fiscal') then
        raise exception 'sem permissao para consultar vinculos' using errcode = '42501';
    end if;
    return coalesce((
        select jsonb_agg(jsonb_build_object(
            'vinculo_id', v.id,
            'documento_id', d.id,
            'titulo', d.titulo,
            'numero', d.numero,
            'fornecedor', d.fornecedor,
            'valor', d.valor,
            'status', v.status,
            'origem_vinculo', v.origem_vinculo,
            'caminho', d.caminho
        ) order by v.criado_em)
        from public.documento_lancamento v
        join public.documentos d on d.id = v.documento_id and d.condominio_id = p_condominio_id
        where v.condominio_id = p_condominio_id
          and v.lancamento_id = p_lancamento_id
          and v.status in ('SUGERIDO', 'CONFIRMADO')
    ), '[]'::jsonb);
end;
$fn$;

-- ----------------------------------------------------------------------------
-- 4.2 fn_lancamentos_do_documento — lançamentos vinculados a um documento
-- ----------------------------------------------------------------------------
create or replace function public.fn_lancamentos_do_documento(
    p_condominio_id uuid,
    p_documento_id  uuid
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $fn$
begin
    perform set_config('app.rpc_nome', 'fn_lancamentos_do_documento', true);
    if not public.fn_acessa_condominio(p_condominio_id) then
        raise exception 'sem acesso ao condominio' using errcode = '42501';
    end if;
    if not public.fn_e_membro(p_condominio_id, 'auditor')
       and not public.fn_e_membro(p_condominio_id, 'sindico')
       and not public.fn_e_membro(p_condominio_id, 'conselho_fiscal') then
        raise exception 'sem permissao para consultar vinculos' using errcode = '42501';
    end if;
    return coalesce((
        select jsonb_agg(jsonb_build_object(
            'vinculo_id', v.id,
            'lancamento_id', l.id,
            'data_lancamento', l.data_lancamento,
            'codigo_conta', l.codigo_conta,
            'historico', l.historico,
            'valor', l.valor,
            'tipo_movimento', l.tipo_movimento,
            'status_vinculo', v.status
        ) order by l.data_lancamento)
        from public.documento_lancamento v
        join public.lancamentos l on l.id = v.lancamento_id and l.condominio_id = p_condominio_id
        where v.condominio_id = p_condominio_id
          and v.documento_id = p_documento_id
          and v.status in ('SUGERIDO', 'CONFIRMADO')
    ), '[]'::jsonb);
end;
$fn$;

-- ----------------------------------------------------------------------------
-- 4.3 fn_documentos_sem_lancamento — documentos órfãos
-- ----------------------------------------------------------------------------
create or replace function public.fn_documentos_sem_lancamento(
    p_condominio_id uuid
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $fn$
begin
    perform set_config('app.rpc_nome', 'fn_documentos_sem_lancamento', true);
    if not public.fn_e_membro(p_condominio_id, 'auditor') then
        raise exception 'somente auditor pode consultar documentos sem vinculo' using errcode = '42501';
    end if;
    return coalesce((
        select jsonb_agg(jsonb_build_object(
            'documento_id', d.id, 'titulo', d.titulo, 'numero', d.numero,
            'fornecedor', d.fornecedor, 'valor', d.valor, 'criado_em', d.criado_em
        ) order by d.criado_em desc)
        from public.documentos d
        where d.condominio_id = p_condominio_id
          and not exists (
              select 1 from public.documento_lancamento v
              where v.documento_id = d.id and v.condominio_id = p_condominio_id
                and v.status = 'CONFIRMADO'
          )
    ), '[]'::jsonb);
end;
$fn$;

-- ----------------------------------------------------------------------------
-- 4.4 fn_vincular_documento — criar vínculo (SUGERIDO ou CONFIRMADO)
-- ----------------------------------------------------------------------------
create or replace function public.fn_vincular_documento(
    p_condominio_id uuid,
    p_documento_id  uuid,
    p_lancamento_id uuid,
    p_origem        text default 'manual',
    p_evidencia     text default null,
    p_confianca     numeric default null
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $fn$
declare
    v_id      uuid;
    v_status  text;
    v_doc_cond uuid;
    v_lan_cond uuid;
begin
    perform set_config('app.rpc_nome', 'fn_vincular_documento', true);
    -- papel ANTES da existência (anti-enumeração)
    if not public.fn_e_membro(p_condominio_id, 'auditor') then
        raise exception 'somente auditor pode vincular documentos' using errcode = '42501';
    end if;
    if p_origem not in ('automatico', 'manual') then
        raise exception 'origem invalida' using errcode = '22023';
    end if;

    select condominio_id into v_doc_cond from public.documentos where id = p_documento_id;
    select condominio_id into v_lan_cond from public.lancamentos where id = p_lancamento_id;
    -- mesma mensagem para inexistência e cross-tenant (anti-enumeração)
    if v_doc_cond is distinct from p_condominio_id
       or v_lan_cond is distinct from p_condominio_id then
        raise exception 'documento ou lancamento invalido neste condominio' using errcode = '42501';
    end if;

    v_status := case when p_origem = 'manual' then 'CONFIRMADO' else 'SUGERIDO' end;

    insert into public.documento_lancamento (
        condominio_id, documento_id, lancamento_id, origem_vinculo, status,
        confianca, evidencia,
        confirmado_por, confirmado_em, criado_por
    ) values (
        p_condominio_id, p_documento_id, p_lancamento_id, p_origem, v_status,
        p_confianca, p_evidencia,
        case when v_status = 'CONFIRMADO' then public.fn_usuario_atual() else null end,
        case when v_status = 'CONFIRMADO' then now() else null end,
        public.fn_usuario_atual()
    )
    on conflict (documento_id, lancamento_id) do update
        set status = excluded.status,
            origem_vinculo = excluded.origem_vinculo,
            evidencia = coalesce(excluded.evidencia, public.documento_lancamento.evidencia),
            confianca = coalesce(excluded.confianca, public.documento_lancamento.confianca),
            confirmado_por = excluded.confirmado_por,
            confirmado_em = excluded.confirmado_em
    returning id into v_id;

    return jsonb_build_object(
        'vinculo_id', v_id, 'status', v_status, 'origem', p_origem,
        'documento_id', p_documento_id, 'lancamento_id', p_lancamento_id
    );
end;
$fn$;

-- ----------------------------------------------------------------------------
-- 4.5 fn_confirmar_vinculo / fn_rejeitar_vinculo (desvinculação lógica)
-- ----------------------------------------------------------------------------
create or replace function public.fn_confirmar_vinculo(
    p_condominio_id uuid,
    p_vinculo_id    uuid
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $fn$
declare
    v_status text;
begin
    perform set_config('app.rpc_nome', 'fn_confirmar_vinculo', true);
    if not public.fn_e_membro(p_condominio_id, 'auditor') then
        raise exception 'somente auditor pode confirmar vinculos' using errcode = '42501';
    end if;
    update public.documento_lancamento
       set status = 'CONFIRMADO',
           confirmado_por = public.fn_usuario_atual(),
           confirmado_em = now()
     where id = p_vinculo_id and condominio_id = p_condominio_id
       and status = 'SUGERIDO'
    returning status into v_status;
    if v_status is null then
        raise exception 'vinculo sugerido nao encontrado neste condominio' using errcode = '42501';
    end if;
    return jsonb_build_object('vinculo_id', p_vinculo_id, 'status', 'CONFIRMADO');
end;
$fn$;

create or replace function public.fn_rejeitar_vinculo(
    p_condominio_id uuid,
    p_vinculo_id    uuid
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $fn$
declare
    v_status text;
begin
    perform set_config('app.rpc_nome', 'fn_rejeitar_vinculo', true);
    if not public.fn_e_membro(p_condominio_id, 'auditor') then
        raise exception 'somente auditor pode rejeitar vinculos' using errcode = '42501';
    end if;
    -- DESVINCULAÇÃO LÓGICA: UPDATE para REJEITADO, NUNCA DELETE.
    update public.documento_lancamento
       set status = 'REJEITADO',
           confirmado_por = null,
           confirmado_em = null
     where id = p_vinculo_id and condominio_id = p_condominio_id
       and status in ('SUGERIDO', 'CONFIRMADO')
    returning status into v_status;
    if v_status is null then
        raise exception 'vinculo nao encontrado neste condominio' using errcode = '42501';
    end if;
    return jsonb_build_object('vinculo_id', p_vinculo_id, 'status', 'REJEITADO',
                              'nota', 'desvinculacao logica: historico preservado');
end;
$fn$;

-- ----------------------------------------------------------------------------
-- 5. Propriedade e GRANTS
-- ----------------------------------------------------------------------------
alter function public.fn_documentos_do_lancamento(uuid, uuid) owner to app_owner;
alter function public.fn_lancamentos_do_documento(uuid, uuid) owner to app_owner;
alter function public.fn_documentos_sem_lancamento(uuid) owner to app_owner;
alter function public.fn_vincular_documento(uuid, uuid, uuid, text, text, numeric) owner to app_owner;
alter function public.fn_confirmar_vinculo(uuid, uuid) owner to app_owner;
alter function public.fn_rejeitar_vinculo(uuid, uuid) owner to app_owner;

revoke create on schema public from app_owner;

revoke all on function public.fn_documentos_do_lancamento(uuid, uuid) from public, anon, authenticated;
revoke all on function public.fn_lancamentos_do_documento(uuid, uuid) from public, anon, authenticated;
revoke all on function public.fn_documentos_sem_lancamento(uuid) from public, anon, authenticated;
revoke all on function public.fn_vincular_documento(uuid, uuid, uuid, text, text, numeric) from public, anon, authenticated;
revoke all on function public.fn_confirmar_vinculo(uuid, uuid) from public, anon, authenticated;
revoke all on function public.fn_rejeitar_vinculo(uuid, uuid) from public, anon, authenticated;

grant execute on function public.fn_documentos_do_lancamento(uuid, uuid) to authenticated;
grant execute on function public.fn_lancamentos_do_documento(uuid, uuid) to authenticated;
grant execute on function public.fn_documentos_sem_lancamento(uuid) to authenticated;
grant execute on function public.fn_vincular_documento(uuid, uuid, uuid, text, text, numeric) to authenticated;
grant execute on function public.fn_confirmar_vinculo(uuid, uuid) to authenticated;
grant execute on function public.fn_rejeitar_vinculo(uuid, uuid) to authenticated;

-- Fim da migration E5.4 P1.
