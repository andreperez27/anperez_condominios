-- ============================================================================
-- MIGRATION — E5.13 P2.5b: AUDITORIA DAS ESTRUTURAS NOVAS
-- ============================================================================
-- FINALIDADE:
--   estender a LISTA POSITIVA de public.fn_auditoria_tecnica() com as duas
--   tabelas novas (config_subtipo_documental, documento_extracao), incluir
--   subtipo_documental em documentos e ligar os triggers. Nenhum mecanismo
--   novo de auditoria é criado.
--
-- PRESERVAÇÃO:
--   TODAS as entradas da versão anterior (20261123000100) são mantidas.
--  -texto_extraido e metadados_extraidos NÃO entram na lista positiva
--   (dado sensível); a trilha registra apenas identificadores e estados.
--
-- IDEMPOTENTE: create or replace function + drop/create trigger.
-- ============================================================================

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
            'id', 'tipo', 'subtipo_documental', 'competencia_id', 'lancamento_id']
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
        when 'config_subtipo_documental' then array[
            'id', 'condominio_id', 'codigo', 'nome', 'tipo_principal', 'ativo']
        when 'documento_extracao' then array[
            'id', 'condominio_id', 'documento_id', 'anexo_id', 'pagina',
            'tipo_processamento', 'metodo', 'versao_extrator',
            'resultado', 'estado']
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

drop trigger if exists trg_auditoria_tecnica on public.config_subtipo_documental;
create trigger trg_auditoria_tecnica
    after insert or update or delete on public.config_subtipo_documental
    for each row execute function public.fn_auditoria_tecnica();

drop trigger if exists trg_auditoria_tecnica on public.documento_extracao;
create trigger trg_auditoria_tecnica
    after insert or update or delete on public.documento_extracao
    for each row execute function public.fn_auditoria_tecnica();

revoke all on function public.fn_auditoria_tecnica() from public, anon, authenticated;
