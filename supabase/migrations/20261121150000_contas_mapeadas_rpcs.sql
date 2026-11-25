-- ============================================================================
-- MIGRATION — ETAPA B.2B: RPCs, SEGURANCA, RLS E AUDITORIA DE CONTAS MAPEADAS
-- ============================================================================
-- FINALIDADE (uma migration, uma finalidade):
--   expor as operações de administração de contas mapeadas e identificações,
--   todas com autorização validada no banco, RLS/FORCE preservados e trilha
--   reaproveitada de auditoria_log/auditoria_tecnica.
--
-- NÃO altera fn_importar_extrato_web, NÃO toca no frontend e NÃO concede
-- qualquer permissão financeira além das já existentes.
-- ============================================================================

-- app_owner precisa de CREATE para receber a propriedade das funções.
grant create on schema public to app_owner;

-- Os donos das RPCs (app_owner) precisam de DML mínima nas tabelas do modelo.
grant select, insert, update on public.contas_origem to app_owner;
grant select, insert, update on public.contas_origem_identificacao to app_owner;

-- A normalização criada na B.2A teve EXECUTE revogado de todos; as RPCs
-- precisam chamá-la como app_owner. Nenhum papel de aplicação recebe acesso.
grant execute on function public.fn_normalizar_identificacao_importacao(text) to app_owner;

-- ----------------------------------------------------------------------------
-- 1. Auxiliares internos (sem EXECUTE para authenticated)
-- ----------------------------------------------------------------------------
create or replace function public.fn_exige_admin_mapeamento(p_condominio_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $fn$
begin
    if not (
        public.fn_e_membro(p_condominio_id, 'auditor')
        or public.fn_e_membro(p_condominio_id, 'sindico')
    ) then
        raise exception 'sem permissão para administrar contas mapeadas'
            using errcode = '42501';
    end if;
end;
$fn$;

create or replace function public.fn_auditar_mapeamento(
    p_condominio_id uuid,
    p_entidade      text,
    p_entidade_id   uuid,
    p_acao          text,
    p_antes         jsonb,
    p_depois        jsonb
)
returns void
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $fn$
begin
    insert into public.auditoria_log (
        condominio_id, entidade, entidade_id, acao, antes, depois, usuario_id
    ) values (
        p_condominio_id, p_entidade, p_entidade_id::text, p_acao,
        p_antes, p_depois, public.fn_usuario_atual()
    );
end;
$fn$;

revoke all on function public.fn_exige_admin_mapeamento(uuid) from public, anon, authenticated;
revoke all on function public.fn_auditar_mapeamento(uuid, text, uuid, text, jsonb, jsonb)
    from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 2. Consultas
-- ----------------------------------------------------------------------------
create or replace function public.fn_consultar_contas_mapeadas(
    p_condominio_id uuid,
    p_filtro        text default null,
    p_limite        integer default 100,
    p_offset        integer default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $fn$
declare
    v_retorno jsonb;
begin
    perform set_config('app.rpc_nome', 'fn_consultar_contas_mapeadas', true);

    if not public.fn_acessa_condominio(p_condominio_id) then
        raise exception 'sem permissão para consultar contas mapeadas'
            using errcode = '42501';
    end if;
    if p_limite is null or p_limite < 1 or p_limite > 500
       or p_offset is null or p_offset < 0 then
        raise exception 'limite ou deslocamento inválido'
            using errcode = '22023';
    end if;

    with base as (
        select c.*
          from public.contas_origem c
         where c.condominio_id = p_condominio_id
           and (
                p_filtro is null
                or c.codigo ilike '%' || p_filtro || '%'
                or c.descricao_origem ilike '%' || p_filtro || '%'
                or c.nome_padronizado ilike '%' || p_filtro || '%'
           )
    ), total as (
        select count(*)::int as n from base
    ), pagina as (
        select * from base
         order by nome_padronizado, codigo
         limit p_limite offset p_offset
    )
    select jsonb_build_object(
        'total', (select n from total),
        'linhas', coalesce((
            select jsonb_agg(jsonb_build_object(
                'id', p.id,
                'codigo', p.codigo,
                'descricao_origem', p.descricao_origem,
                'nome_padronizado', p.nome_padronizado,
                'instituicao_financeira', p.instituicao_financeira,
                'tipo_conta', p.tipo_conta::text,
                'fundo_id', p.fundo_id,
                'rubrica_id', p.rubrica_id,
                'ativo', p.ativo,
                'apelidos', coalesce((
                    select jsonb_agg(i.apelido order by i.apelido)
                      from public.contas_origem_identificacao i
                     where i.conta_origem_id = p.id
                       and i.status = 'ativa'
                       and i.apelido is not null
                ), '[]'::jsonb)
            ))
            from pagina p
        ), '[]'::jsonb)
    ) into v_retorno;

    return v_retorno;
end;
$fn$;

create or replace function public.fn_consultar_identificacoes_pendentes(
    p_condominio_id uuid,
    p_limite        integer default 100,
    p_offset        integer default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $fn$
declare
    v_retorno jsonb;
begin
    perform set_config('app.rpc_nome', 'fn_consultar_identificacoes_pendentes', true);
    perform public.fn_exige_admin_mapeamento(p_condominio_id);
    if p_limite is null or p_limite < 1 or p_limite > 500
       or p_offset is null or p_offset < 0 then
        raise exception 'limite ou deslocamento inválido'
            using errcode = '22023';
    end if;

    with base as (
        select i.*
          from public.contas_origem_identificacao i
         where i.condominio_id = p_condominio_id
           and i.status = 'pendente'
    ), total as (
        select count(*)::int as n from base
    ), pagina as (
        select * from base
         order by quantidade_ocorrencias desc, codigo_original
         limit p_limite offset p_offset
    )
    select jsonb_build_object(
        'total', (select n from total),
        'linhas', coalesce((
            select jsonb_agg(jsonb_build_object(
                'id', p.id,
                'codigo_original', p.codigo_original,
                'descricao_original', p.descricao_original,
                'identificacao_original', p.identificacao_original,
                'quantidade_ocorrencias', p.quantidade_ocorrencias,
                'ultima_competencia', p.ultima_competencia,
                'conta_sugerida_id', p.conta_sugerida_id,
                'confianca', p.confianca
            ))
            from pagina p
        ), '[]'::jsonb)
    ) into v_retorno;

    return v_retorno;
end;
$fn$;

-- ----------------------------------------------------------------------------
-- 3. Escrita de contas
-- ----------------------------------------------------------------------------
create or replace function public.fn_criar_conta_mapeada(
    p_condominio_id          uuid,
    p_codigo                 text,
    p_descricao_origem       text,
    p_fundo_id               uuid,
    p_rubrica_id             uuid default null,
    p_nome_padronizado       text default null,
    p_instituicao_financeira text default null,
    p_tipo_conta             public.tipo_conta_origem default 'nao_identificado'
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $fn$
declare
    v_id      uuid;
    v_nome    text;
begin
    perform set_config('app.rpc_nome', 'fn_criar_conta_mapeada', true);
    perform public.fn_exige_admin_mapeamento(p_condominio_id);

    if coalesce(btrim(p_codigo), '') = '' or coalesce(btrim(p_descricao_origem), '') = '' then
        raise exception 'código e descrição originais são obrigatórios'
            using errcode = '22023';
    end if;
    if not exists (select 1 from public.fundos f
                    where f.id = p_fundo_id and f.condominio_id = p_condominio_id) then
        raise exception 'fundo informado não pertence ao condomínio'
            using errcode = '22023';
    end if;
    if p_rubrica_id is not null and not exists (
        select 1 from public.rubricas r
         where r.id = p_rubrica_id and r.condominio_id = p_condominio_id
    ) then
        raise exception 'rubrica informada não pertence ao condomínio'
            using errcode = '22023';
    end if;
    if exists (select 1 from public.contas_origem c
                where c.condominio_id = p_condominio_id and c.codigo = btrim(p_codigo)) then
        raise exception 'código já cadastrado neste condomínio'
            using errcode = '23505';
    end if;

    v_nome := coalesce(nullif(btrim(p_nome_padronizado), ''), btrim(p_descricao_origem));

    insert into public.contas_origem (
        condominio_id, codigo, descricao_origem, fundo_id, rubrica_id,
        nome_padronizado, instituicao_financeira, tipo_conta, status,
        origem_sugestao, decidido_por, decidido_em
    ) values (
        p_condominio_id, btrim(p_codigo), btrim(p_descricao_origem),
        p_fundo_id, p_rubrica_id, v_nome, p_instituicao_financeira,
        coalesce(p_tipo_conta, 'nao_identificado'::public.tipo_conta_origem),
        'confirmada'::public.status_classificacao,
        'interface_contas_mapeadas', public.fn_usuario_atual(), now()
    ) returning id into v_id;

    perform public.fn_auditar_mapeamento(
        p_condominio_id, 'contas_origem', v_id, 'criar_mapeamento', null,
        jsonb_build_object('codigo', btrim(p_codigo), 'nome_padronizado', v_nome)
    );

    return jsonb_build_object(
        'id', v_id, 'codigo', btrim(p_codigo), 'nome_padronizado', v_nome,
        'tipo_conta', coalesce(p_tipo_conta, 'nao_identificado'::public.tipo_conta_origem)::text
    );
end;
$fn$;

create or replace function public.fn_editar_conta_mapeada(
    p_condominio_id          uuid,
    p_conta_origem_id        uuid,
    p_fundo_id               uuid default null,
    p_rubrica_id             uuid default null,
    p_instituicao_financeira text default null,
    p_tipo_conta             public.tipo_conta_origem default null
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $fn$
declare
    v_antes jsonb;
    v_depois jsonb;
    v_linha public.contas_origem%rowtype;
begin
    perform set_config('app.rpc_nome', 'fn_editar_conta_mapeada', true);
    perform public.fn_exige_admin_mapeamento(p_condominio_id);

    select * into v_linha
      from public.contas_origem
     where id = p_conta_origem_id and condominio_id = p_condominio_id and ativo
       for update;
    if not found then
        raise exception 'conta mapeada não encontrada neste condomínio'
            using errcode = '22023';
    end if;
    if p_fundo_id is not null and not exists (
        select 1 from public.fundos f
         where f.id = p_fundo_id and f.condominio_id = p_condominio_id
    ) then
        raise exception 'fundo informado não pertence ao condomínio'
            using errcode = '22023';
    end if;
    if p_rubrica_id is not null and not exists (
        select 1 from public.rubricas r
         where r.id = p_rubrica_id and r.condominio_id = p_condominio_id
    ) then
        raise exception 'rubrica informada não pertence ao condomínio'
            using errcode = '22023';
    end if;

    v_antes := jsonb_build_object(
        'fundo_id', v_linha.fundo_id, 'rubrica_id', v_linha.rubrica_id,
        'instituicao_financeira', v_linha.instituicao_financeira,
        'tipo_conta', v_linha.tipo_conta::text
    );

    update public.contas_origem
       set fundo_id = coalesce(p_fundo_id, fundo_id),
           rubrica_id = coalesce(p_rubrica_id, rubrica_id),
           instituicao_financeira = coalesce(p_instituicao_financeira, instituicao_financeira),
           tipo_conta = coalesce(p_tipo_conta, tipo_conta),
           atualizado_em = now(),
           atualizado_por = public.fn_usuario_atual()
     where id = p_conta_origem_id;

    v_depois := jsonb_build_object(
        'fundo_id', coalesce(p_fundo_id, v_linha.fundo_id),
        'rubrica_id', coalesce(p_rubrica_id, v_linha.rubrica_id),
        'instituicao_financeira', coalesce(p_instituicao_financeira, v_linha.instituicao_financeira),
        'tipo_conta', coalesce(p_tipo_conta, v_linha.tipo_conta)::text
    );

    perform public.fn_auditar_mapeamento(
        p_condominio_id, 'contas_origem', p_conta_origem_id,
        'editar_mapeamento', v_antes, v_depois
    );
    return jsonb_build_object('antes', v_antes, 'depois', v_depois);
end;
$fn$;

create or replace function public.fn_renomear_conta_mapeada(
    p_condominio_id   uuid,
    p_conta_origem_id uuid,
    p_nome_padronizado text
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $fn$
declare
    v_anterior text;
    v_novo     text;
begin
    perform set_config('app.rpc_nome', 'fn_renomear_conta_mapeada', true);
    perform public.fn_exige_admin_mapeamento(p_condominio_id);
    v_novo := btrim(coalesce(p_nome_padronizado, ''));
    if v_novo = '' then
        raise exception 'nome padronizado não pode ser vazio'
            using errcode = '22023';
    end if;

    select nome_padronizado into v_anterior
      from public.contas_origem
     where id = p_conta_origem_id and condominio_id = p_condominio_id and ativo
       for update;
    if not found then
        raise exception 'conta mapeada não encontrada neste condomínio'
            using errcode = '22023';
    end if;

    update public.contas_origem
       set nome_padronizado = v_novo,
           atualizado_em = now(),
           atualizado_por = public.fn_usuario_atual()
     where id = p_conta_origem_id;

    perform public.fn_auditar_mapeamento(
        p_condominio_id, 'contas_origem', p_conta_origem_id,
        'renomear_mapeamento', jsonb_build_object('nome_padronizado', v_anterior),
        jsonb_build_object('nome_padronizado', v_novo)
    );
    return jsonb_build_object('anterior', v_anterior, 'novo', v_novo);
end;
$fn$;

create or replace function public.fn_desativar_conta_mapeada(
    p_condominio_id   uuid,
    p_conta_origem_id uuid
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $fn$
declare
    v_qtd integer;
begin
    perform set_config('app.rpc_nome', 'fn_desativar_conta_mapeada', true);
    perform public.fn_exige_admin_mapeamento(p_condominio_id);

    if not exists (
        select 1 from public.contas_origem
         where id = p_conta_origem_id and condominio_id = p_condominio_id and ativo
    ) then
        raise exception 'conta mapeada ativa não encontrada neste condomínio'
            using errcode = '22023';
    end if;

    update public.contas_origem
       set ativo = false, atualizado_em = now(), atualizado_por = public.fn_usuario_atual()
     where id = p_conta_origem_id;

    with desativadas as (
        update public.contas_origem_identificacao
           set status = 'inativa',
               desativado_em = now(),
               desativado_por = public.fn_usuario_atual(),
               atualizado_em = now(),
               atualizado_por = public.fn_usuario_atual()
         where condominio_id = p_condominio_id
           and conta_origem_id = p_conta_origem_id
           and status = 'ativa'
        returning id
    )
    select count(*)::int into v_qtd from desativadas;

    perform public.fn_auditar_mapeamento(
        p_condominio_id, 'contas_origem', p_conta_origem_id,
        'desativar_mapeamento', jsonb_build_object('ativo', true),
        jsonb_build_object('ativo', false, 'identificacoes_desativadas', v_qtd)
    );
    return jsonb_build_object('conta_origem_id', p_conta_origem_id,
                              'identificacoes_desativadas', v_qtd);
end;
$fn$;

-- ----------------------------------------------------------------------------
-- 4. Escrita de identificacoes / apelidos
-- ----------------------------------------------------------------------------
create or replace function public.fn_adicionar_identificacao_conta(
    p_condominio_id        uuid,
    p_conta_origem_id      uuid,
    p_identificacao_original text,
    p_codigo_original      text,
    p_descricao_original   text,
    p_apelido              text default null
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $fn$
declare
    v_chave text;
    v_id    uuid;
    v_status text;
begin
    perform set_config('app.rpc_nome', 'fn_adicionar_identificacao_conta', true);
    perform public.fn_exige_admin_mapeamento(p_condominio_id);

    if coalesce(btrim(p_identificacao_original), '') = ''
       or coalesce(btrim(p_codigo_original), '') = ''
       or coalesce(btrim(p_descricao_original), '') = '' then
        raise exception 'identificação, código e descrição originais são obrigatórios'
            using errcode = '22023';
    end if;
    if not exists (
        select 1 from public.contas_origem
         where id = p_conta_origem_id and condominio_id = p_condominio_id and ativo
    ) then
        raise exception 'conta mapeada ativa não encontrada neste condomínio'
            using errcode = '22023';
    end if;

    v_chave := public.fn_normalizar_identificacao_importacao(p_identificacao_original);

    select id, status::text into v_id, v_status
      from public.contas_origem_identificacao
     where condominio_id = p_condominio_id and chave_identificacao = v_chave;
    if found then
        if v_status = 'ativa' then
            return jsonb_build_object('id', v_id, 'chave_identificacao', v_chave,
                                      'status', v_status, 'duplicata', true);
        end if;
        raise exception 'identificação já existe com outro status; use associação ou reativação'
            using errcode = '23505';
    end if;

    if p_apelido is not null and exists (
        select 1 from public.contas_origem_identificacao i
         where i.condominio_id = p_condominio_id
           and i.status = 'ativa'
           and i.conta_origem_id is distinct from p_conta_origem_id
           and lower(coalesce(i.apelido, '')) = lower(btrim(p_apelido))
    ) then
        raise exception 'apelido já associado a outra conta ativa neste condomínio'
            using errcode = '23505';
    end if;

    begin
        insert into public.contas_origem_identificacao (
            condominio_id, conta_origem_id, identificacao_original,
            codigo_original, descricao_original, apelido, status,
            criado_por, atualizado_por
        ) values (
            p_condominio_id, p_conta_origem_id, btrim(p_identificacao_original),
            btrim(p_codigo_original), btrim(p_descricao_original),
            nullif(btrim(p_apelido), ''), 'ativa',
            public.fn_usuario_atual(), public.fn_usuario_atual()
        ) returning id into v_id;
    exception when unique_violation then
        raise exception 'identificação já associada a outra conta neste condomínio'
            using errcode = '23505';
    end;

    perform public.fn_auditar_mapeamento(
        p_condominio_id, 'contas_origem_identificacao', v_id,
        'adicionar_identificacao', null,
        jsonb_build_object('identificacao_original', btrim(p_identificacao_original),
                           'conta_origem_id', p_conta_origem_id,
                           'apelido', nullif(btrim(p_apelido), ''))
    );
    return jsonb_build_object('id', v_id, 'chave_identificacao', v_chave,
                              'status', 'ativa', 'duplicata', false);
end;
$fn$;

create or replace function public.fn_adicionar_apelido_conta(
    p_condominio_id          uuid,
    p_conta_origem_id        uuid,
    p_apelido                text,
    p_identificacao_original text
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $fn$
declare
    v_id      uuid;
    v_anterior text;
    v_novo     text;
begin
    perform set_config('app.rpc_nome', 'fn_adicionar_apelido_conta', true);
    perform public.fn_exige_admin_mapeamento(p_condominio_id);
    v_novo := btrim(coalesce(p_apelido, ''));
    if v_novo = '' or coalesce(btrim(p_identificacao_original), '') = '' then
        raise exception 'apelido e identificação original são obrigatórios'
            using errcode = '22023';
    end if;

    select id, apelido into v_id, v_anterior
      from public.contas_origem_identificacao
     where condominio_id = p_condominio_id
       and conta_origem_id = p_conta_origem_id
       and identificacao_original = btrim(p_identificacao_original)
       and status = 'ativa'
       for update;
    if not found then
        raise exception 'identificação ativa não encontrada para esta conta'
            using errcode = '22023';
    end if;
    if exists (
        select 1 from public.contas_origem_identificacao i
         where i.condominio_id = p_condominio_id
           and i.status = 'ativa'
           and i.conta_origem_id is distinct from p_conta_origem_id
           and lower(coalesce(i.apelido, '')) = lower(v_novo)
    ) then
        raise exception 'apelido já associado a outra conta ativa neste condomínio'
            using errcode = '23505';
    end if;

    update public.contas_origem_identificacao
       set apelido = v_novo,
           atualizado_em = now(),
           atualizado_por = public.fn_usuario_atual()
     where id = v_id;

    perform public.fn_auditar_mapeamento(
        p_condominio_id, 'contas_origem_identificacao', v_id,
        'adicionar_apelido', jsonb_build_object('apelido', v_anterior),
        jsonb_build_object('apelido', v_novo)
    );
    return jsonb_build_object('id', v_id, 'anterior', v_anterior, 'novo', v_novo);
end;
$fn$;

create or replace function public.fn_desativar_identificacao_conta(
    p_condominio_id     uuid,
    p_identificacao_id  uuid
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $fn$
declare
    v_conta uuid;
begin
    perform set_config('app.rpc_nome', 'fn_desativar_identificacao_conta', true);
    perform public.fn_exige_admin_mapeamento(p_condominio_id);

    select conta_origem_id into v_conta
      from public.contas_origem_identificacao
     where id = p_identificacao_id and condominio_id = p_condominio_id and status = 'ativa'
       for update;
    if not found then
        raise exception 'identificação ativa não encontrada neste condomínio'
            using errcode = '22023';
    end if;

    update public.contas_origem_identificacao
       set status = 'inativa',
           desativado_em = now(),
           desativado_por = public.fn_usuario_atual(),
           atualizado_em = now(),
           atualizado_por = public.fn_usuario_atual()
     where id = p_identificacao_id;

    perform public.fn_auditar_mapeamento(
        p_condominio_id, 'contas_origem_identificacao', p_identificacao_id,
        'desativar_identificacao', jsonb_build_object('status', 'ativa'),
        jsonb_build_object('status', 'inativa')
    );
    return jsonb_build_object('id', p_identificacao_id, 'status', 'inativa',
                              'conta_origem_id', v_conta);
end;
$fn$;

create or replace function public.fn_reativar_identificacao_conta(
    p_condominio_id    uuid,
    p_identificacao_id uuid
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $fn$
declare
    v_linha public.contas_origem_identificacao%rowtype;
begin
    perform set_config('app.rpc_nome', 'fn_reativar_identificacao_conta', true);
    perform public.fn_exige_admin_mapeamento(p_condominio_id);

    select * into v_linha
      from public.contas_origem_identificacao
     where id = p_identificacao_id and condominio_id = p_condominio_id and status = 'inativa'
       for update;
    if not found then
        raise exception 'identificação inativa não encontrada neste condomínio'
            using errcode = '22023';
    end if;
    if v_linha.conta_origem_id is null
       or not exists (
            select 1 from public.contas_origem c
             where c.id = v_linha.conta_origem_id
               and c.condominio_id = p_condominio_id and c.ativo
       ) then
        raise exception 'conta associada não está ativa neste condomínio'
            using errcode = '22023';
    end if;
    if exists (
        select 1 from public.contas_origem_identificacao i
         where i.condominio_id = p_condominio_id
           and i.id <> v_linha.id
           and i.status = 'ativa'
           and i.chave_identificacao = v_linha.chave_identificacao
    ) then
        raise exception 'chave da identificação já está ativa em outra conta'
            using errcode = '23505';
    end if;
    if v_linha.apelido is not null and exists (
        select 1 from public.contas_origem_identificacao i
         where i.condominio_id = p_condominio_id
           and i.id <> v_linha.id
           and i.status = 'ativa'
           and i.conta_origem_id is distinct from v_linha.conta_origem_id
           and lower(coalesce(i.apelido, '')) = lower(v_linha.apelido)
    ) then
        raise exception 'apelido já associado a outra conta ativa neste condomínio'
            using errcode = '23505';
    end if;

    update public.contas_origem_identificacao
       set status = 'ativa',
           desativado_em = null,
           desativado_por = null,
           atualizado_em = now(),
           atualizado_por = public.fn_usuario_atual()
     where id = p_identificacao_id;

    perform public.fn_auditar_mapeamento(
        p_condominio_id, 'contas_origem_identificacao', p_identificacao_id,
        'reativar_identificacao', jsonb_build_object('status', 'inativa'),
        jsonb_build_object('status', 'ativa')
    );
    return jsonb_build_object('id', p_identificacao_id, 'status', 'ativa');
end;
$fn$;

-- ----------------------------------------------------------------------------
-- 5. Pendencias de identificacao
-- ----------------------------------------------------------------------------
create or replace function public.fn_registrar_identificacao_pendente(
    p_condominio_id       uuid,
    p_codigo_original     text,
    p_descricao_original  text,
    p_identificacao_original text,
    p_competencia         text default null,
    p_conta_sugerida_id   uuid default null,
    p_confianca           numeric default null
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $fn$
declare
    v_chave text;
    v_id    uuid;
begin
    perform set_config('app.rpc_nome', 'fn_registrar_identificacao_pendente', true);
    perform public.fn_exige_admin_mapeamento(p_condominio_id);

    if coalesce(btrim(p_identificacao_original), '') = ''
       or coalesce(btrim(p_codigo_original), '') = ''
       or coalesce(btrim(p_descricao_original), '') = '' then
        raise exception 'identificação, código e descrição originais são obrigatórios'
            using errcode = '22023';
    end if;
    if p_competencia is not null and p_competencia !~ '^\d{4}-\d{2}$' then
        raise exception 'competência deve estar no formato AAAA-MM'
            using errcode = '22023';
    end if;
    if p_conta_sugerida_id is not null and not exists (
        select 1 from public.contas_origem c
         where c.id = p_conta_sugerida_id and c.condominio_id = p_condominio_id
    ) then
        raise exception 'conta sugerida não pertence ao condomínio'
            using errcode = '22023';
    end if;

    v_chave := public.fn_normalizar_identificacao_importacao(p_identificacao_original);
    select id into v_id
      from public.contas_origem_identificacao
     where condominio_id = p_condominio_id and chave_identificacao = v_chave;
    if found then
        return jsonb_build_object('id', v_id, 'chave_identificacao', v_chave,
                                  'duplicata', true);
    end if;

    insert into public.contas_origem_identificacao (
        condominio_id, identificacao_original, codigo_original,
        descricao_original, status, conta_sugerida_id, confianca,
        quantidade_ocorrencias, ultima_competencia,
        criado_por, atualizado_por
    ) values (
        p_condominio_id, btrim(p_identificacao_original), btrim(p_codigo_original),
        btrim(p_descricao_original), 'pendente', p_conta_sugerida_id, p_confianca,
        1, p_competencia, public.fn_usuario_atual(), public.fn_usuario_atual()
    ) returning id into v_id;

    perform public.fn_auditar_mapeamento(
        p_condominio_id, 'contas_origem_identificacao', v_id,
        'registrar_pendente', null,
        jsonb_build_object('codigo_original', btrim(p_codigo_original),
                           'identificacao_original', btrim(p_identificacao_original))
    );
    return jsonb_build_object('id', v_id, 'chave_identificacao', v_chave,
                              'duplicata', false);
end;
$fn$;

create or replace function public.fn_associar_identificacao_pendente(
    p_condominio_id    uuid,
    p_identificacao_id uuid,
    p_conta_origem_id  uuid
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $fn$
declare
    v_linha public.contas_origem_identificacao%rowtype;
begin
    perform set_config('app.rpc_nome', 'fn_associar_identificacao_pendente', true);
    perform public.fn_exige_admin_mapeamento(p_condominio_id);

    select * into v_linha
      from public.contas_origem_identificacao
     where id = p_identificacao_id and condominio_id = p_condominio_id
       and status = 'pendente'
       for update;
    if not found then
        raise exception 'identificação pendente não encontrada neste condomínio'
            using errcode = '22023';
    end if;
    if not exists (
        select 1 from public.contas_origem c
         where c.id = p_conta_origem_id and c.condominio_id = p_condominio_id and c.ativo
    ) then
        raise exception 'conta ativa não encontrada neste condomínio'
            using errcode = '22023';
    end if;
    if exists (
        select 1 from public.contas_origem_identificacao i
         where i.condominio_id = p_condominio_id
           and i.id <> v_linha.id
           and i.status = 'ativa'
           and i.chave_identificacao = v_linha.chave_identificacao
    ) then
        raise exception 'chave da identificação já está ativa em outra conta'
            using errcode = '23505';
    end if;

    update public.contas_origem_identificacao
       set conta_origem_id = p_conta_origem_id,
           conta_sugerida_id = null,
           status = 'ativa',
           atualizado_em = now(),
           atualizado_por = public.fn_usuario_atual()
     where id = p_identificacao_id;

    perform public.fn_auditar_mapeamento(
        p_condominio_id, 'contas_origem_identificacao', p_identificacao_id,
        'associar_pendente', jsonb_build_object('status', 'pendente'),
        jsonb_build_object('status', 'ativa', 'conta_origem_id', p_conta_origem_id)
    );
    return jsonb_build_object('id', p_identificacao_id, 'status', 'ativa',
                              'conta_origem_id', p_conta_origem_id);
end;
$fn$;

-- ----------------------------------------------------------------------------
-- 6. Extensao da auditoria tecnica (reaproveita a tabela existente)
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

drop trigger if exists trg_auditoria_tecnica on public.contas_origem_identificacao;
create trigger trg_auditoria_tecnica
    after insert or update or delete on public.contas_origem_identificacao
    for each row execute function public.fn_auditoria_tecnica();

revoke all on function public.fn_auditoria_tecnica() from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 7. Propriedade, REVOKE triplo e GRANT de execução
-- ----------------------------------------------------------------------------
alter function public.fn_exige_admin_mapeamento(uuid) owner to app_owner;
alter function public.fn_auditar_mapeamento(uuid, text, uuid, text, jsonb, jsonb) owner to app_owner;
alter function public.fn_consultar_contas_mapeadas(uuid, text, integer, integer) owner to app_owner;
alter function public.fn_consultar_identificacoes_pendentes(uuid, integer, integer) owner to app_owner;
alter function public.fn_criar_conta_mapeada(uuid, text, text, uuid, uuid, text, text, public.tipo_conta_origem) owner to app_owner;
alter function public.fn_editar_conta_mapeada(uuid, uuid, uuid, uuid, text, public.tipo_conta_origem) owner to app_owner;
alter function public.fn_renomear_conta_mapeada(uuid, uuid, text) owner to app_owner;
alter function public.fn_desativar_conta_mapeada(uuid, uuid) owner to app_owner;
alter function public.fn_adicionar_identificacao_conta(uuid, uuid, text, text, text, text) owner to app_owner;
alter function public.fn_adicionar_apelido_conta(uuid, uuid, text, text) owner to app_owner;
alter function public.fn_desativar_identificacao_conta(uuid, uuid) owner to app_owner;
alter function public.fn_reativar_identificacao_conta(uuid, uuid) owner to app_owner;
alter function public.fn_registrar_identificacao_pendente(uuid, text, text, text, text, uuid, numeric) owner to app_owner;
alter function public.fn_associar_identificacao_pendente(uuid, uuid, uuid) owner to app_owner;

revoke create on schema public from app_owner;

revoke all on function public.fn_consultar_contas_mapeadas(uuid, text, integer, integer) from public, anon, authenticated;
grant execute on function public.fn_consultar_contas_mapeadas(uuid, text, integer, integer) to authenticated;

revoke all on function public.fn_consultar_identificacoes_pendentes(uuid, integer, integer) from public, anon, authenticated;
grant execute on function public.fn_consultar_identificacoes_pendentes(uuid, integer, integer) to authenticated;

revoke all on function public.fn_criar_conta_mapeada(uuid, text, text, uuid, uuid, text, text, public.tipo_conta_origem) from public, anon, authenticated;
grant execute on function public.fn_criar_conta_mapeada(uuid, text, text, uuid, uuid, text, text, public.tipo_conta_origem) to authenticated;

revoke all on function public.fn_editar_conta_mapeada(uuid, uuid, uuid, uuid, text, public.tipo_conta_origem) from public, anon, authenticated;
grant execute on function public.fn_editar_conta_mapeada(uuid, uuid, uuid, uuid, text, public.tipo_conta_origem) to authenticated;

revoke all on function public.fn_renomear_conta_mapeada(uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.fn_renomear_conta_mapeada(uuid, uuid, text) to authenticated;

revoke all on function public.fn_desativar_conta_mapeada(uuid, uuid) from public, anon, authenticated;
grant execute on function public.fn_desativar_conta_mapeada(uuid, uuid) to authenticated;

revoke all on function public.fn_adicionar_identificacao_conta(uuid, uuid, text, text, text, text) from public, anon, authenticated;
grant execute on function public.fn_adicionar_identificacao_conta(uuid, uuid, text, text, text, text) to authenticated;

revoke all on function public.fn_adicionar_apelido_conta(uuid, uuid, text, text) from public, anon, authenticated;
grant execute on function public.fn_adicionar_apelido_conta(uuid, uuid, text, text) to authenticated;

revoke all on function public.fn_desativar_identificacao_conta(uuid, uuid) from public, anon, authenticated;
grant execute on function public.fn_desativar_identificacao_conta(uuid, uuid) to authenticated;

revoke all on function public.fn_reativar_identificacao_conta(uuid, uuid) from public, anon, authenticated;
grant execute on function public.fn_reativar_identificacao_conta(uuid, uuid) to authenticated;

revoke all on function public.fn_registrar_identificacao_pendente(uuid, text, text, text, text, uuid, numeric) from public, anon, authenticated;
grant execute on function public.fn_registrar_identificacao_pendente(uuid, text, text, text, text, uuid, numeric) to authenticated;

revoke all on function public.fn_associar_identificacao_pendente(uuid, uuid, uuid) from public, anon, authenticated;
grant execute on function public.fn_associar_identificacao_pendente(uuid, uuid, uuid) to authenticated;
