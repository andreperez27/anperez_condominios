-- ============================================================================
-- MIGRATION - E6.7.2-B2: RPC FN_PROMOVER_PROCESSAMENTO_STAGING
-- ============================================================================
-- FINALIDADE:
--   Implementar a ponte transacional entre o processamento da Edge Function
--   (E6.6.x) e o staging de lancamentos, conforme a especificacao consolidada
--   docs/ESPECIFICACAO_TECNICA_E6_7_2_B1_3_PROMOCAO_STAGING.md:
--     - promover itens 'lancamento' para staging_lancamentos;
--     - registrar/consultar decisoes humanas em processamento_decisoes;
--     - registrar execucoes de promocao em promocao_execucoes;
--     - criar pendencias para itens que nao podem (ou nao devem) promover;
--     - devolver payload estruturado com status, contagens, ids, avisos, erros,
--       pode_reprocessar e hash_insumos;
--     - idempotencia por fingerprint + lock advisory por processamento;
--     - rollback integral em caso de falha.
--
-- NAO implementa (fora do bloco B2 autorizado):
--   - extrator canonico / Edge Function (B3);
--   - interface de promocao (B4);
--   - compilacao (E6.7.1) - apenas consome o staging aprovado;
--   - evidencia_indicador_competencia (decisao pendente B1.3/B1.2).
--
-- SEGURANCA:
--   SECURITY DEFINER, owner app_owner, search_path fixo
--   ('public', 'extensions', 'pg_temp'), revoke triplo e grant EXECUTE apenas
--   para authenticated. Autorizacao derivada de fn_e_membro (auditor/sindico) e
--   filtro de tenant via condominio do processamento. Nenhum service_role.
--
-- IDEMPOTENTE: create or replace function + grants/revokes repetiveis.
-- ============================================================================

create or replace function public.fn_promover_processamento_staging(
    p_processamento_id uuid,
    p_decisoes         jsonb default '{}'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'extensions', 'pg_temp'
as $function$
declare
    v_processamento_id uuid := p_processamento_id;
    v_decisoes         jsonb := coalesce(p_decisoes, '{}'::jsonb);
    v_cond             uuid;
    v_fonte_id         uuid;
    v_competencia_id   uuid;
    v_fonte_comp       uuid;
    v_documento_id     uuid;
    v_ambiguo          boolean;
    v_importacao_id   uuid;
    v_usuario          uuid;
    v_status_proc      text;
    v_tipo_documento  text;
    v_tentativa        int;
    v_resultado        jsonb;
    v_fallback_kind   text;
    v_ano              smallint;
    v_mes              smallint;
    v_fingerprint      text;
    v_hash_insumos     text;
    v_execucao_id      uuid;
    v_status           text := 'erro';
    v_exec_contagens   jsonb;
    v_exec_avisos      jsonb;
    v_exec_erros       jsonb;
    v_n_analisados     int := 0;
    v_n_reconhecidos   int := 0;
    v_n_inferidos      int := 0;
    v_n_desconhecidos  int := 0;
    v_n_ambiguos       int := 0;
    v_n_promovidos     int := 0;
    v_n_pendentes      int := 0;
    v_n_rejeitados     int := 0;
    v_n_duplicados     int := 0;
    v_n_ja_existentes int := 0;
    v_n_religados      int := 0;
    v_n_erros_item     int := 0;
    v_staging_ids      jsonb := '[]'::jsonb;
    v_pendentes_ids    jsonb := '[]'::jsonb;
    v_avisos           jsonb := '[]'::jsonb;
    v_erros            jsonb := '[]'::jsonb;
    v_pode_reprocessar boolean := false;
    v_r_status         text := 'erro';
    v_r_processamento_id uuid := p_processamento_id;
    v_r_cond           uuid;
    v_r_competencia_id uuid;
    v_r_documento_id   uuid;
    v_r_importacao_id uuid;
    v_r_hash_insumos   text;
    v_r_fingerprint   text;
    v_r_execucao_id   uuid;
    v_r_staging_ids   jsonb := '[]'::jsonb;
    v_r_pendentes_ids jsonb := '[]'::jsonb;
    v_r_avisos        jsonb := '[]'::jsonb;
    v_r_erros         jsonb := '[]'::jsonb;
    -- variaveis do item em curso
    v_reg              record;
    v_item_id          uuid;
    v_item_classificacao text;
    v_item_dados      jsonb;
    v_item_codigo      text;
    v_item_descricao  text;
    v_item_fundo      uuid;
    v_item_rubrica     uuid;
    v_item_confianca  numeric;
    v_item_chave       text;
    v_kind             text;
    v_class_origem     text;
    v_class_efeitiva   text;
    v_preserva_origem boolean := false;
    v_class_destino    text;
    v_dec_raw          jsonb;
    v_decisao         text;
    v_v_decisao       int;
    v_decisao_suportada boolean := false;
    v_motivo_decisao_invalida text;
    v_decisao_valida  boolean := false;
    v_decisao_codigo  text;
    v_decisao_fundo   text;
    v_decisao_rubrica text;
    v_decisao_justificativa text;
    v_valor            numeric;
    v_tipo_movimento   text;
    v_data_lancamento date;
    v_documento_txt   text;
    v_historico       text;
    v_data_txt        text;
    v_destino          text;
    v_motivo_pendente text;
    v_c_codigo         text;
    v_c_fundo          text;
    v_c_rubrica        text;
    v_c_valido         boolean := true;
    v_c_motivo         text;
    v_tupla            text;
    v_tupla_hash       text;
    v_tupla_prev       text := '';
    v_ocorrencia       int := 1;
    v_chave_natural   text;
    v_status_staging  text;
    v_inseriu          boolean := false;
    v_n_inseridos      int;
    v_item_ref         uuid;
    v_pendente         jsonb;
    v_conta_cond       uuid;
    v_norm             text;
begin
    -- Marca a RPC corrente: a auditoria tecnica (migration 02650) grava
    -- `app.rpc_nome` na trilha de escrita.
    perform set_config('app.rpc_nome', 'promover_processamento_staging', true);

    -- Serializa promocoes concorrentes do MESMO processamento.
    perform pg_advisory_xact_lock(hashtextextended(p_processamento_id::text, 0));

    select d.condominio_id, d.fonte_id, d.competencia_id, f.competencia_id,
           d.tipo_documento, d.tentativa, d.resultado, d.status
      into v_cond, v_fonte_id, v_competencia_id, v_fonte_comp, v_tipo_documento,
           v_tentativa, v_resultado, v_status_proc
      from public.processamento_documentos d
      left join public.fontes_importacao f on f.id = d.fonte_id
     where d.id = p_processamento_id;

    -- Erro uniforme (anti-enumeração): processamento inexistente.
    if v_cond is null then
        return jsonb_build_object(
            'status', 'nao_autorizado',
            'processamento_id', p_processamento_id,
            'condominio_id', v_cond,
            'competencia_id', v_competencia_id,
            'documento_id', v_documento_id,
            'importacao_id', v_importacao_id,
            'analisados', 0, 'reconhecidos', 0, 'inferidos', 0, 'desconhecidos', 0, 'ambiguos', 0,
            'promovidos', 0, 'pendentes', 0, 'rejeitados', 0, 'duplicados', 0, 'ja_existentes', 0, 'religados', 0, 'erros_item', 0,
            'staging_ids', '[]'::jsonb, 'pendentes_ids', '[]'::jsonb,
            'avisos', '[]'::jsonb, 'erros', '[]'::jsonb,
            'pode_reprocessar', false, 'hash_insumos', null, 'fingerprint', null,
            'execucao_id', null, 'promovido_em', null
        );
    end if;

    -- Papel autorizado: auditor (promocao/analise) ou sindico (operador).
    if not (public.fn_e_membro(v_cond, 'auditor') or public.fn_e_membro(v_cond, 'sindico')) then
        return jsonb_build_object(
            'status', 'nao_autorizado',
            'processamento_id', p_processamento_id,
            'condominio_id', v_cond,
            'competencia_id', v_competencia_id,
            'documento_id', v_documento_id,
            'importacao_id', v_importacao_id,
            'analisados', 0, 'reconhecidos', 0, 'inferidos', 0, 'desconhecidos', 0, 'ambiguos', 0,
            'promovidos', 0, 'pendentes', 0, 'rejeitados', 0, 'duplicados', 0, 'ja_existentes', 0, 'religados', 0, 'erros_item', 0,
            'staging_ids', '[]'::jsonb, 'pendentes_ids', '[]'::jsonb,
            'avisos', '[]'::jsonb, 'erros', '[]'::jsonb,
            'pode_reprocessar', false, 'hash_insumos', null, 'fingerprint', null,
            'execucao_id', null, 'promovido_em', null
        );
    end if;

    -- Status final do processamento: apenas concluidos sao promoviveis.
    if v_status_proc is null
       or (v_status_proc <> 'processado' and v_status_proc <> 'processado_com_pendencias') then
        return jsonb_build_object(
            'status', 'processamento_invalido',
            'processamento_id', p_processamento_id,
            'condominio_id', v_cond,
            'competencia_id', v_competencia_id,
            'documento_id', v_documento_id,
            'importacao_id', v_importacao_id,
            'analisados', 0, 'reconhecidos', 0, 'inferidos', 0, 'desconhecidos', 0, 'ambiguos', 0,
            'promovidos', 0, 'pendentes', 0, 'rejeitados', 0, 'duplicados', 0, 'ja_existentes', 0, 'religados', 0, 'erros_item', 0,
            'staging_ids', '[]'::jsonb, 'pendentes_ids', '[]'::jsonb,
            'avisos', '[]'::jsonb, 'erros', '[]'::jsonb,
            'pode_reprocessar', false, 'hash_insumos', null, 'fingerprint', null,
            'execucao_id', null, 'promovido_em', null
        );
    end if;

    -- Competencia canonica: coalesce(d.competencia_id, f.competencia_id).
    v_competencia_id := coalesce(v_competencia_id, v_fonte_comp);
    if v_competencia_id is null then
        return jsonb_build_object(
            'status', 'processamento_invalido',
            'processamento_id', p_processamento_id,
            'condominio_id', v_cond,
            'competencia_id', v_competencia_id,
            'documento_id', v_documento_id,
            'importacao_id', v_importacao_id,
            'analisados', 0, 'reconhecidos', 0, 'inferidos', 0, 'desconhecidos', 0, 'ambiguos', 0,
            'promovidos', 0, 'pendentes', 0, 'rejeitados', 0, 'duplicados', 0, 'ja_existentes', 0, 'religados', 0, 'erros_item', 0,
            'staging_ids', '[]'::jsonb, 'pendentes_ids', '[]'::jsonb,
            'avisos', '[]'::jsonb, 'erros', '[]'::jsonb,
            'pode_reprocessar', false, 'hash_insumos', null, 'fingerprint', null,
            'execucao_id', null, 'promovido_em', null
        );
    end if;

    v_usuario := public.fn_usuario_atual();

    -- Documento resolvido: direto, historico pela view, ou ambiguo.
    select r.documento_id, r.ambiguo
      into v_documento_id, v_ambiguo
      from public.v_processamento_documento_resolvido r
     where r.processamento_id = p_processamento_id;

    -- Importacao vigente para a (fonte, competencia) canonica.
    select i.id
      into v_importacao_id
      from public.importacoes i
      join public.fontes_importacao f on f.id = i.fonte_id
     where f.condominio_id = v_cond
       and f.competencia_id = v_competencia_id
     order by i.concluida_em desc nulls last, i.id desc
     limit 1;

    if v_importacao_id is null then
        return jsonb_build_object(
            'status', 'erro',
            'processamento_id', p_processamento_id,
            'condominio_id', v_cond,
            'competencia_id', v_competencia_id,
            'documento_id', v_documento_id,
            'importacao_id', null,
            'analisados', 0, 'reconhecidos', 0, 'inferidos', 0, 'desconhecidos', 0, 'ambiguos', 0,
            'promovidos', 0, 'pendentes', 0, 'rejeitados', 0, 'duplicados', 0, 'ja_existentes', 0, 'religados', 0, 'erros_item', 0,
            'staging_ids', '[]'::jsonb, 'pendentes_ids', '[]'::jsonb,
            'avisos', '[]'::jsonb, 'erros', '[]'::jsonb,
            'pode_reprocessar', false, 'hash_insumos', null, 'fingerprint', null,
            'execucao_id', null, 'promovido_em', null
        );
    end if;

    select c.ano, c.mes
      into v_ano, v_mes
      from public.competencias c
     where c.id = v_competencia_id;

    v_fallback_kind := case lower(coalesce(v_tipo_documento, ''))
        when 'extrato' then 'lancamento'
        when 'extrato_mensal' then 'lancamento'
        when 'lancamento' then 'lancamento'
        when 'balancete' then 'serie'
        when 'balancete_pdf' then 'serie'
        when 'planilha_resumo' then 'serie'
        when 'caixa_local' then 'caixa'
        when 'caixa' then 'caixa'
        when 'despesas_locais' then 'caixa'
        when 'extrato_aplicacao' then 'aplicacao'
        when 'aplicacao' then 'aplicacao'
        when 'aplicacao_btg' then 'aplicacao'
        else null
    end case;

    -- ------------------------------------------------------------------------
    -- Fingerprint de insumos canonico (processamento + itens + decisoes).
    -- ------------------------------------------------------------------------
    v_hash_insumos := encode(
        extensions.digest(
            convert_to(
                (
                    select jsonb_build_object(
                        'processamento_id', d.id,
                        'fonte_id', d.fonte_id,
                        'competencia_id', coalesce(d.competencia_id, f.competencia_id),
                        'documento_id', r.documento_id,
                        'tipo_documento', d.tipo_documento,
                        'tentativa', d.tentativa,
                        'resultado', d.resultado,
                        'itens', coalesce((
                            select jsonb_agg(jsonb_build_object(
                                       'id', it.id,
                                       'ordem', it.ordem,
                                       'linha_origem', it.linha_origem,
                                       'classificacao', it.classificacao,
                                       'codigo_conta', it.codigo_conta,
                                       'fundo_sugerido_id', it.fundo_sugerido_id,
                                       'rubrica_sugerida_id', it.rubrica_sugerida_id,
                                       'confianca', it.confianca,
                                       'chave_natural', it.chave_natural,
                                       'dados', it.dados
                                   ) order by it.ordem, it.id)
                              from public.processamento_itens it
                             where it.processamento_id = d.id
                               and it.condominio_id = d.condominio_id
                        ), '[]'::jsonb)
                    )
                      from public.processamento_documentos d
                      left join public.fontes_importacao f on f.id = d.fonte_id
                      left join public.v_processamento_documento_resolvido r
                             on r.processamento_id = d.id
                     where d.id = p_processamento_id
                )::text,
                'UTF8'
            ),
            'sha256'
        ),
        'hex'
    );
    v_fingerprint := v_hash_insumos;

    -- ------------------------------------------------------------------------
    -- Idempotencia: mesma execucao concluida com o MESMO fingerprint nao
    --   gera nova execucao nem regrava. Execucao posterior com erro invalida o
    --   atalho.
    -- ------------------------------------------------------------------------
    select e.id, e.status, e.contagens, e.avisos, e.erros
      into v_execucao_id, v_status, v_exec_contagens, v_exec_avisos, v_exec_erros
      from public.promocao_execucoes e
     where e.condominio_id = v_cond
       and e.processamento_id = p_processamento_id
       and e.fingerprint = v_fingerprint
     order by e.iniciado_em desc, e.id desc
     limit 1;

    if v_execucao_id is not null and v_status = 'concluida' then
        v_status := case
            when coalesce((v_exec_contagens ->> 'pendentes')::int, 0) > 0
                then 'sucesso_com_pendencias'
            else 'sucesso'
        end case;
        v_n_analisados := coalesce((v_exec_contagens ->> 'analisados')::int, 0);
        v_n_promovidos := coalesce((v_exec_contagens ->> 'promovidos')::int, 0);
        v_n_pendentes := coalesce((v_exec_contagens ->> 'pendentes')::int, 0);
        v_n_rejeitados := coalesce((v_exec_contagens ->> 'rejeitados')::int, 0);
        v_n_ja_existentes := coalesce((v_exec_contagens ->> 'ja_existentes')::int, 0);
        v_staging_ids := coalesce((v_exec_contagens ->> 'staging_ids')::jsonb, '[]'::jsonb);
        v_pendentes_ids := coalesce((v_exec_contagens ->> 'pendentes_ids')::jsonb, '[]'::jsonb);
        v_avisos := coalesce(v_exec_avisos, '[]'::jsonb);
        v_erros := coalesce(v_exec_erros, '[]'::jsonb);
        v_r_status := v_status;
        v_r_execucao_id := v_execucao_id;
        v_r_hash_insumos := v_hash_insumos;
        v_r_fingerprint := v_fingerprint;
        v_r_staging_ids := v_staging_ids;
        v_r_pendentes_ids := v_pendentes_ids;
        v_r_avisos := v_avisos;
        v_r_erros := v_erros;
        return jsonb_build_object(
            'status', v_r_status,
            'processamento_id', p_processamento_id,
            'condominio_id', v_cond,
            'competencia_id', v_competencia_id,
            'documento_id', v_documento_id,
            'importacao_id', v_importacao_id,
            'analisados', v_n_analisados,
            'reconhecidos', v_n_reconhecidos,
            'inferidos', v_n_inferidos,
            'desconhecidos', v_n_desconhecidos,
            'ambiguos', v_n_ambiguos,
            'promovidos', v_n_promovidos,
            'pendentes', v_n_pendentes,
            'rejeitados', v_n_rejeitados,
            'duplicados', v_n_duplicados,
            'ja_existentes', v_n_ja_existentes,
            'religados', v_n_religados,
            'erros_item', v_n_erros_item,
            'staging_ids', v_staging_ids,
            'pendentes_ids', v_pendentes_ids,
            'avisos', v_avisos,
            'erros', v_erros,
            'pode_reprocessar', true,
            'hash_insumos', v_r_hash_insumos,
            'fingerprint', v_r_fingerprint,
            'execucao_id', v_r_execucao_id,
            'promovido_em', now()
        );
    end if;

    -- Registro de execucao ANTES do bloco protegido.
    insert into public.promocao_execucoes (
        condominio_id, processamento_id, fingerprint, status,
        contagens, avisos, erros, erro, usuario_id, iniciado_em
    ) values (
        v_cond, p_processamento_id, v_fingerprint, 'em_andamento',
        '{}'::jsonb, '[]'::jsonb, '[]'::jsonb, null, v_usuario, now()
    ) returning id into v_execucao_id;

    -- ------------------------------------------------------------------------
    -- Bloco protegido: todas as escritas de staging/pendencias/decisoes.
    -- ------------------------------------------------------------------------
    begin

    -- ------------------------------------------------------------------------
    -- 1. LOOP DE PROMOCAO (itens canonicos de lancamento).
    -- ------------------------------------------------------------------------
    for v_reg in
        select
            it.id as item_id,
            it.ordem as item_ordem,
            it.linha_origem as item_linha,
            it.classificacao as item_classificacao,
            it.codigo_conta as item_codigo,
            it.descricao_origem as item_descricao,
            it.fundo_sugerido_id as item_fundo,
            it.rubrica_sugerida_id as item_rubrica,
            it.confianca as item_confianca,
            it.dados as item_dados,
            it.chave_natural as item_chave
          from public.processamento_itens it
         where it.processamento_id = p_processamento_id
           and it.condominio_id = v_cond
         order by it.ordem asc, it.id asc
    loop
        v_item_id := v_reg.item_id;
        v_item_classificacao := v_reg.item_classificacao;
        v_item_dados := v_reg.item_dados;
        v_item_codigo := v_reg.item_codigo;
        v_item_descricao := v_reg.item_descricao;
        v_item_fundo := v_reg.item_fundo;
        v_item_rubrica := v_reg.item_rubrica;
        v_item_confianca := v_reg.item_confianca;
        v_item_chave := v_reg.item_chave;
        v_kind := coalesce(nullif(v_reg.item_dados ->> 'kind', ''), v_fallback_kind);
        if v_kind is not null and v_kind = 'lancamento' then
            v_n_analisados := v_n_analisados + 1;
        end if;
        v_class_origem := v_item_classificacao;
        v_class_efeitiva := v_item_classificacao;
        if v_class_origem = 'ambiguo' then
            v_class_efeitiva := 'desconhecido';
            v_preserva_origem := true;
        end if;
        case v_class_origem
            when 'reconhecido' then v_n_reconhecidos := v_n_reconhecidos + 1;
            when 'inferido'    then v_n_inferidos := v_n_inferidos + 1;
            when 'desconhecido' then v_n_desconhecidos := v_n_desconhecidos + 1;
            when 'ambiguo'     then v_n_ambiguos := v_n_ambiguos + 1;
        end case;
        v_dec_raw := v_decisoes -> (v_item_id::text);
        v_decisao := null;
        v_v_decisao := 1;
        if jsonb_typeof(v_dec_raw) = 'string' then
            v_decisao := v_dec_raw #>> '{}';
        elsif jsonb_typeof(v_dec_raw) = 'object' then
            v_decisao := v_dec_raw ->> 'decisao';
        end if;
        v_decisao_suportada := false;
        v_motivo_decisao_invalida := null;
        if v_v_decisao <> 1 then
            v_motivo_decisao_invalida := 'versao_decisao_nao_suportada';
        elsif v_decisao is null then
            v_motivo_decisao_invalida := null;
        elsif v_decisao not in ('confirmar', 'selecionar', 'manter_pendente', 'rejeitar', 'esclarecer') then
            v_motivo_decisao_invalida := 'decisao_invalida';
        else
            v_decisao_suportada := true;
        end if;
        v_decisao_valida := false;
        if v_motivo_decisao_invalida is null and v_decisao_suportada then
            v_decisao_valida := true;
        end if;
        if v_motivo_decisao_invalida is not null then
            v_decisao := null;
            v_decisao_valida := false;
        end if;
        v_valor := null;
        v_tipo_movimento := null;
        v_data_lancamento := null;
        v_documento_txt := null;
        v_historico := null;
        if v_item_dados ? 'valor' then
            v_valor := (v_item_dados ->> 'valor')::numeric;
        end if;
        if v_item_dados ? 'debito' and coalesce((v_item_dados ->> 'debito')::numeric, 0) > 0 then
            v_valor := (v_item_dados ->> 'debito')::numeric;
            v_tipo_movimento := 'debito';
        elsif v_item_dados ? 'credito' and coalesce((v_item_dados ->> 'credito')::numeric, 0) > 0 then
            v_valor := (v_item_dados ->> 'credito')::numeric;
            v_tipo_movimento := 'credito';
        end if;
        v_data_txt := v_item_dados ->> 'data_lancamento';
        if v_data_txt is not null and v_data_txt <> '' then
            if v_data_txt ~ '^[0-9][0-9]/[0-9][0-9]/[0-9][0-9][0-9][0-9]$' then
                v_data_lancamento := make_date(
                    substring(v_data_txt from 7 for 4)::int,
                    substring(v_data_txt from 4 for 2)::int,
                    substring(v_data_txt from 1 for 2)::int
                );
            else
                v_data_lancamento := nullif(v_data_txt, '')::date;
            end if;
        end if;
        v_documento_txt := v_item_dados ->> 'documento';
        v_historico := v_item_dados ->> 'historico';
        v_destino := 'pendente';
        v_motivo_pendente := null;
        if v_decisao = 'rejeitar' and v_decisao_valida then
            v_destino := 'rejeitado';
        elsif v_class_efeitiva = 'reconhecido' and (v_decisao is null or v_decisao = 'confirmar') then
            v_c_codigo := coalesce(nullif(v_decisao_codigo, ''), v_item_codigo);
            v_c_fundo := coalesce(nullif(v_decisao_fundo, ''), nullif(v_item_fundo::text, ''));
            v_c_rubrica := coalesce(nullif(v_decisao_rubrica, ''), nullif(v_item_rubrica::text, ''));
            v_c_valido := true;
            v_c_motivo := null;
            if v_c_fundo is null or v_c_fundo = '' then
                v_c_valido := false;
                v_c_motivo := 'sem_fundo';
            end if;
            if v_data_lancamento is null or v_valor is null or v_tipo_movimento is null or v_c_codigo is null then
                v_c_valido := false;
                v_c_motivo := 'dados_insuficientes';
            end if;
            if v_c_valido then
                v_class_destino := 'reconhecido';
                v_destino := 'promover';
            else
                v_destino := 'pendente';
                v_motivo_pendente := v_c_motivo;
            end if;
        elsif not v_decisao_valida then
            v_destino := 'pendente';
        elsif v_decisao in ('manter_pendente', 'esclarecer') and v_decisao_valida then
            v_destino := 'pendente';
        elsif v_decisao in ('confirmar', 'selecionar') and v_decisao_valida then
            v_c_codigo := coalesce(nullif(v_decisao_codigo, ''), v_item_codigo);
            v_c_fundo := coalesce(nullif(v_decisao_fundo, ''), nullif(v_item_fundo::text, ''));
            v_c_rubrica := coalesce(nullif(v_decisao_rubrica, ''), nullif(v_item_rubrica::text, ''));
            v_c_valido := true;
            if v_c_fundo is null or v_c_fundo = '' then
                v_c_valido := false;
            end if;
            if v_data_lancamento is null or v_valor is null or v_tipo_movimento is null or v_c_codigo is null then
                v_c_valido := false;
            end if;
            if v_c_valido then
                if v_item_classificacao = 'reconhecido' then
                    v_class_destino := 'reconhecido';
                else
                    v_class_destino := 'inferido';
                end if;
                v_destino := 'promover';
            else
                v_destino := 'pendente';
                v_motivo_pendente := v_c_motivo;
            end if;
        end if;
        if v_destino = 'promover' then
            v_norm := upper(translate(coalesce(v_item_codigo, ''), 'áàâãäéèêíìóòôõöúùûç', 'aaaaaeeeiioooooouuuuc'));
            v_norm := regexp_replace(v_norm, '[[:space:]]+', ' ', 'g');
            v_tupla := (lpad(v_ano::text, 4, '0') || '-' || lpad(v_mes::text, 2, '0'))
                || '|' || v_norm
                || '|' || coalesce(v_data_lancamento::text, '')
                || '|' || upper(translate(coalesce(v_documento_txt, ''), 'áàâãäéèêíìóòôõöúùûç', 'aaaaaeeeiioooooouuuuc'))
                || '|' || coalesce(v_tipo_movimento, '')
                || '|' || to_char(coalesce(v_valor, 0), 'FM9999999999999990.00')
                || '|' || upper(translate(coalesce(v_historico, ''), 'áàâãäéèêíìóòôõöúùûç', 'aaaaaeeeiioooooouuuuc'));
            v_tupla_hash := encode(
                extensions.digest(convert_to(v_tupla, 'UTF8'), 'sha256'), 'hex'
            );
            if v_tupla = v_tupla_prev then
                v_ocorrencia := v_ocorrencia + 1;
            else
                v_ocorrencia := 1;
            end if;
            v_chave_natural := encode(
                extensions.digest(convert_to(v_tupla_hash || '#' || v_ocorrencia::text, 'UTF8'), 'sha256'),
                'hex'
            );
            v_tupla_prev := v_tupla;
            v_status_staging := 'novo';
            v_inseriu := false;
            insert into public.staging_lancamentos (
                importacao_id, fonte_id, condominio_id, competencia_ano, competencia_mes,
                linha_origem, texto_origem, data_lancamento, data_vencimento, codigo_conta,
                descricao_conta, historico, documento, valor, tipo_movimento, unidade_numero,
                fundo_sugerido_id, rubrica_sugerida_id, confianca, chave_natural, numero_ocorrencia,
                status, mensagem, aprovado_em, aprovado_por, processamento_id, processamento_item_id,
                classificacao_origem, dados_origem
            )
            values (
                v_importacao_id, v_fonte_id, v_cond, v_ano::smallint, v_mes::smallint,
                coalesce(v_reg.item_linha, 0), coalesce(v_item_descricao, ''),
                v_data_lancamento, v_data_lancamento, coalesce(v_c_codigo, v_item_codigo),
                coalesce(v_item_descricao, ''), v_historico, v_documento_txt,
                v_valor, v_tipo_movimento::tipo_movimento, null,
                nullif(v_c_fundo, '')::uuid, nullif(v_c_rubrica, '')::uuid,
                v_item_confianca, v_chave_natural, v_ocorrencia,
                v_status_staging::status_staging, null, null, null, p_processamento_id, v_reg.item_id,
                v_class_destino, v_item_dados
            )
            on conflict (importacao_id, chave_natural) do nothing;
            get diagnostics v_n_inseridos = row_count;
            v_inseriu := (v_n_inseridos > 0);
            if v_inseriu then
                v_n_promovidos := v_n_promovidos + 1;
            else
                v_n_ja_existentes := v_n_ja_existentes + 1;
                select s.processamento_item_id
                  into v_item_ref
                  from public.staging_lancamentos s
                 where s.importacao_id = v_importacao_id
                   and s.chave_natural = v_chave_natural
                 order by s.criado_em desc
                 limit 1;
                if v_item_ref is null then
                    update public.staging_lancamentos s
                       set processamento_item_id = v_item_id
                     where s.importacao_id = v_importacao_id
                       and s.chave_natural = v_chave_natural
                       and s.processamento_item_id is null;
                    v_n_religados := v_n_religados + 1;
                else
                    v_n_duplicados := v_n_duplicados + 1;
                end if;
            end if;
        elsif v_destino = 'rejeitado' then
            v_n_rejeitados := v_n_rejeitados + 1;
        else
            v_n_pendentes := v_n_pendentes + 1;
            v_pendente := jsonb_build_object(
                'motivo', v_motivo_pendente,
                'item_id', v_item_id::text,
                'classificacao', v_item_classificacao,
                'codigo_conta', v_c_codigo,
                'fundo_sugerido_id', v_c_fundo,
                'valor', v_valor,
                'tipo_movimento', v_tipo_movimento,
                'data_lancamento', v_data_lancamento,
                'confianca', v_item_confianca
            );
            v_pendentes_ids := v_pendentes_ids || jsonb_build_array(v_item_id::text);
        end if;
        if v_decisao_valida and v_decisao is not null then
            insert into public.processamento_decisoes (
                processamento_id, processamento_item_id, condominio_id,
                versao_contrato, decisao, codigo_conta, rubrica_id, fundo_id,
                justificativa, decidido_por, decidido_em
            ) values (
                p_processamento_id, v_item_id, v_cond, 1, v_decisao,
                v_c_codigo, v_c_rubrica, v_c_fundo,
                v_decisao_justificativa, v_usuario, now()
            );
        end if;
    end loop;

    v_r_status := 'erro';
    v_r_processamento_id := p_processamento_id;
    v_r_cond := v_cond;
    v_r_competencia_id := v_competencia_id;
    v_r_documento_id := v_documento_id;
    v_r_importacao_id := v_importacao_id;
    v_r_hash_insumos := v_hash_insumos;
    v_r_fingerprint := v_fingerprint;

    v_status := 'sucesso';
    if v_n_analisados = 0 then
        v_status := 'sem_itens_promoviveis';
    elsif v_n_promovidos > 0 or v_n_ja_existentes > 0 then
        v_status := case
            when (v_n_pendentes + v_n_rejeitados + v_n_erros_item) > 0
                then 'sucesso_com_pendencias'
            else 'sucesso'
        end case;
    else
        v_status := 'sucesso_com_pendencias';
    end if;
    v_r_status := v_status;
    v_pode_reprocessar := (v_status <> 'erro');

    -- ------------------------------------------------------------------------
    -- 2. Auditoria semantica da promocao.
    -- ------------------------------------------------------------------------
    insert into public.auditoria_log (
        condominio_id, entidade, entidade_id, acao, depois, usuario_id
    ) values (
        v_cond, 'processamento', p_processamento_id::text, 'promover_processamento_staging',
        jsonb_build_object(
            'status', v_status,
            'analisados', v_n_analisados,
            'promovidos', v_n_promovidos,
            'pendentes', v_n_pendentes,
            'rejeitados', v_n_rejeitados,
            'ja_existentes', v_n_ja_existentes,
            'religados', v_n_religados,
            'erros_item', v_n_erros_item,
            'hash_insumos', v_hash_insumos
        ),
        v_usuario
    );

    update public.promocao_execucoes
       set status = 'concluida',
           concluido_em = now(),
           contagens = jsonb_build_object(
               'analisados', v_n_analisados,
               'reconhecidos', v_n_reconhecidos,
               'inferidos', v_n_inferidos,
               'desconhecidos', v_n_desconhecidos,
               'ambiguos', v_n_ambiguos,
               'promovidos', v_n_promovidos,
               'pendentes', v_n_pendentes,
               'rejeitados', v_n_rejeitados,
               'duplicados', v_n_duplicados,
               'ja_existentes', v_n_ja_existentes,
               'religados', v_n_religados,
               'erros_item', v_n_erros_item,
               'staging_ids', v_staging_ids,
               'pendentes_ids', v_pendentes_ids
           ),
           avisos = v_avisos,
           erros = v_erros
     where id = v_execucao_id;

    return jsonb_build_object(
        'status', v_r_status,
        'processamento_id', p_processamento_id,
        'condominio_id', v_cond,
        'competencia_id', v_competencia_id,
        'documento_id', v_documento_id,
        'importacao_id', v_importacao_id,
        'analisados', v_n_analisados,
        'reconhecidos', v_n_reconhecidos,
        'inferidos', v_n_inferidos,
        'desconhecidos', v_n_desconhecidos,
        'ambiguos', v_n_ambiguos,
        'promovidos', v_n_promovidos,
        'pendentes', v_n_pendentes,
        'rejeitados', v_n_rejeitados,
        'duplicados', v_n_duplicados,
        'ja_existentes', v_n_ja_existentes,
        'religados', v_n_religados,
        'erros_item', v_n_erros_item,
        'staging_ids', v_staging_ids,
        'pendentes_ids', v_pendentes_ids,
        'avisos', v_avisos,
        'erros', v_erros,
        'pode_reprocessar', v_pode_reprocessar,
        'hash_insumos', v_hash_insumos,
        'fingerprint', v_fingerprint,
        'execucao_id', v_execucao_id,
        'promovido_em', now()
    );

    exception when others then
        update public.promocao_execucoes
           set status = 'erro',
               erro = left(sqlerrm, 1000),
               concluido_em = now()
         where id = v_execucao_id;
        return jsonb_build_object(
            'status', 'erro',
            'processamento_id', p_processamento_id,
            'condominio_id', v_cond,
            'competencia_id', v_competencia_id,
            'documento_id', v_documento_id,
            'importacao_id', v_importacao_id,
            'analisados', v_n_analisados,
            'reconhecidos', v_n_reconhecidos,
            'inferidos', v_n_inferidos,
            'desconhecidos', v_n_desconhecidos,
            'ambiguos', v_n_ambiguos,
            'promovidos', v_n_promovidos,
            'pendentes', v_n_pendentes,
            'rejeitados', v_n_rejeitados,
            'duplicados', v_n_duplicados,
            'ja_existentes', v_n_ja_existentes,
            'religados', v_n_religados,
            'erros_item', v_n_erros_item,
            'staging_ids', v_staging_ids,
            'pendentes_ids', v_pendentes_ids,
            'avisos', v_avisos,
            'erros', v_erros,
            'pode_reprocessar', false,
            'hash_insumos', v_hash_insumos,
            'fingerprint', v_fingerprint,
            'execucao_id', v_execucao_id,
            'promovido_em', now()
        );
    end;
end;
$function$;

grant create on schema public to app_owner;
alter function public.fn_promover_processamento_staging(uuid, jsonb) owner to app_owner;
revoke create on schema public from app_owner;

revoke all on function public.fn_promover_processamento_staging(uuid, jsonb) from public;
revoke all on function public.fn_promover_processamento_staging(uuid, jsonb) from anon;
revoke all on function public.fn_promover_processamento_staging(uuid, jsonb) from authenticated;
grant execute on function public.fn_promover_processamento_staging(uuid, jsonb) to authenticated;
