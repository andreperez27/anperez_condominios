-- ============================================================================
-- MIGRATION - E6.7.1-B: RPCs DE COMPILACAO ROBUSTA
-- ============================================================================
-- Substitui fn_compilar_competencia por versao com fingerprint, geracao,
-- limpeza transacional de obsoletos, historico append-only e estados
-- analiticos. fn_status_compilacao passa a comparar assinaturas.
-- fn_importar_extrato_web passa a PERSISTIR o resumo declarado.
--
-- SECURITY DEFINER, owner app_owner, search_path fixo, revoke triplo,
-- grant somente a authenticated. Idempotente: create or replace.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.fn_compilar_competencia(p_competencia_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
    v_cond              uuid;
    v_ano               smallint;
    v_mes               smallint;
    v_usuario           uuid;
    v_versao            integer := 1;
    v_aprov_anteriores  timestamptz;
    v_aprov_ate         timestamptz;
    v_aprov_count       integer := 0;
    v_aprov_count_ant   integer := 0;
    v_recompilacao      boolean := false;
    v_lanc              integer := 0;
    v_serie             integer := 0;
    v_comp              integer := 0;
    v_caixa             integer := 0;
    v_aplic             integer := 0;
    v_pend              jsonb := '[]'::jsonb;
    v_qtd               integer;
    v_tmp               integer;
    v_fingerprint       text;
    v_fingerprint_ant   text;
    v_geracao           uuid;
    v_execucao_id       uuid;
    v_status_analise    text;
begin
    perform set_config('app.rpc_nome', 'fn_compilar_competencia', true);

    -- Competencia inexistente e' recusada com o MESMO erro de autorizacao:
    -- nao permite enumerar competencias de outros condominios.
    select c.condominio_id, c.ano, c.mes
      into v_cond, v_ano, v_mes
      from public.competencias c
     where c.id = p_competencia_id;

    if v_cond is null or not public.fn_e_membro(v_cond, 'auditor') then
        raise exception 'competencia inexistente ou sem permissao para compilar'
            using errcode = '42501';
    end if;

    v_usuario := public.fn_usuario_atual();

    -- Serializa compilacoes concorrentes da MESMA competencia/condominio.
    perform pg_advisory_xact_lock(
        hashtextextended(v_cond::text || ':' || p_competencia_id::text, 0)
    );

    -- Assinatura canonizada de TODOS os insumos relevantes.
    v_fingerprint := public.fn_fingerprint_competencia(p_competencia_id);

    select versao, fingerprint, aprovacoes_ate, aprovacoes_count
      into v_versao, v_fingerprint_ant, v_aprov_anteriores, v_aprov_count_ant
      from public.compilacao_competencia
     where condominio_id = v_cond and competencia_id = p_competencia_id;

    v_versao := coalesce(v_versao, 0) + 1;
    v_recompilacao := v_fingerprint_ant is not null
                      and v_fingerprint_ant is distinct from v_fingerprint;

    -- Limite das aprovacoes consideradas (informacao auxiliar).
    select max(s.aprovado_em), count(*)
      into v_aprov_ate, v_aprov_count
      from public.staging_lancamentos s
      join public.fontes_importacao f on f.id = s.fonte_id
     where f.condominio_id = v_cond
       and f.competencia_id = p_competencia_id
       and s.status = 'aprovado';

    -- Registro de execucao (append-only) e nova geracao.
    v_geracao := gen_random_uuid();
    insert into public.compilacao_execucoes (
        condominio_id, competencia_id, versao, geracao_id, fingerprint,
        status, usuario_id, iniciado_em
    ) values (
        v_cond, p_competencia_id, v_versao, v_geracao, v_fingerprint,
        'em_andamento', v_usuario, now()
    ) returning id into v_execucao_id;

    -- Remove SOMENTE o que uma geracao anterior desta competencia produziu.
    -- Linhas legadas (geracao_id is null) e linhas de outros condominios/competencias ficam.
    delete from public.serie_historica_resumo s
     where s.condominio_id = v_cond and s.ano = v_ano and s.mes = v_mes
       and s.geracao_id in (
            select e.geracao_id from public.compilacao_execucoes e
             where e.condominio_id = v_cond
               and e.competencia_id = p_competencia_id
               and e.status = 'concluida'
       );
    delete from public.balancete_composicao b
     where b.condominio_id = v_cond and b.competencia_id = p_competencia_id
       and b.geracao_id in (
            select e.geracao_id from public.compilacao_execucoes e
             where e.condominio_id = v_cond
               and e.competencia_id = p_competencia_id
               and e.status = 'concluida'
       );
    delete from public.caixa_local_competencia c
     where c.condominio_id = v_cond and c.competencia_id = p_competencia_id
       and c.geracao_id in (
            select e.geracao_id from public.compilacao_execucoes e
             where e.condominio_id = v_cond
               and e.competencia_id = p_competencia_id
               and e.status = 'concluida'
       );
    delete from public.aplicacao_financeira_competencia a
     where a.condominio_id = v_cond and a.competencia_id = p_competencia_id
       and a.geracao_id in (
            select e.geracao_id from public.compilacao_execucoes e
             where e.condominio_id = v_cond
               and e.competencia_id = p_competencia_id
               and e.status = 'concluida'
       );

    -- Bloco com rollback proprio: se falhar, a execucao e' marcada como erro.
    begin

    -- ------------------------------------------------------------------------
    -- 1. SERIE HISTORICA — linhas 'conta' a partir de lancamentos aprovados
    --    (qualquer dos dois caminhos de staging, desde que haja aprovacao).
    -- ------------------------------------------------------------------------
    with fatos as (
        select
            coalesce(l.codigo_conta, 'SEM CONTA') as rubrica_alias,
            co.rubrica_id,
            l.fundo_id,
            min(l.fonte_id::text)::uuid as fonte_id,
            sum(l.valor) filter (where l.tipo_movimento = 'credito') as creditos,
            sum(l.valor) filter (where l.tipo_movimento = 'debito')  as debitos
        from public.lancamentos l
        left join public.contas_origem co
               on co.condominio_id = l.condominio_id
              and co.codigo = l.codigo_conta
        where l.condominio_id = v_cond
          and l.competencia_id = p_competencia_id
          and l.status = 'ativo'
          and exists (
                select 1 from public.staging_lancamentos s
                 where s.condominio_id = l.condominio_id
                   and s.chave_natural = l.chave_natural
                   and s.status = 'aprovado'
          )
        group by 1, 2, 3
    ), com_saldo_anterior as (
        select f.*, coalesce(ant.saldo, 0) as saldo_anterior
          from fatos f
          left join lateral (
                select a.saldo
                  from public.serie_historica_resumo a
                 where a.condominio_id = v_cond
                   and a.bloco = 'conta'
                   and a.rubrica_alias = f.rubrica_alias
                   and (a.ano * 100 + a.mes) < (v_ano * 100 + v_mes)
                 order by a.ano desc, a.mes desc
                 limit 1
          ) ant on true
        where f.fundo_id is not null
    ), ins as (
        insert into public.serie_historica_resumo (
            condominio_id, ano, mes, bloco, rubrica_alias, rubrica_id,
            fundo_id, saldo_anterior, creditos, debitos, saldo,
            fonte_id, linha_origem, geracao_id
        )
        select
            v_cond, v_ano, v_mes, 'conta', c.rubrica_alias, c.rubrica_id,
            c.fundo_id, c.saldo_anterior, coalesce(c.creditos, 0),
            coalesce(c.debitos, 0),
            coalesce(c.creditos, 0) - coalesce(c.debitos, 0),
            c.fonte_id, 0, v_geracao
          from com_saldo_anterior c
        on conflict (condominio_id, ano, mes, bloco, rubrica_alias) do update
            set rubrica_id = excluded.rubrica_id,
                fundo_id = excluded.fundo_id,
                creditos = excluded.creditos,
                debitos = excluded.debitos,
                saldo = excluded.saldo,
                fonte_id = excluded.fonte_id
        returning 1
    )
    select count(*) into v_serie from ins;

    select count(*) into v_lanc
      from public.lancamentos l
     where l.condominio_id = v_cond
       and l.competencia_id = p_competencia_id
       and l.status = 'ativo'
       and exists (
            select 1 from public.staging_lancamentos s
             where s.condominio_id = v_cond
               and s.chave_natural = l.chave_natural
               and s.status = 'aprovado'
       );

    -- Pendencias de staging que impedem ou aguardam compilacao.
    select count(*) into v_qtd
      from public.staging_lancamentos s
      join public.fontes_importacao f on f.id = s.fonte_id
     where f.condominio_id = v_cond
       and f.competencia_id = p_competencia_id
       and s.fundo_sugerido_id is null
       and s.status in ('novo', 'duplicado_candidato');
    if v_qtd > 0 then
        v_pend := v_pend || jsonb_build_array(jsonb_build_object(
            'motivo', 'staging_sem_fundo_nao_compilado', 'quantidade', v_qtd));
    end if;

    select count(*) into v_qtd
      from public.staging_lancamentos s
      join public.fontes_importacao f on f.id = s.fonte_id
     where f.condominio_id = v_cond
       and f.competencia_id = p_competencia_id
       and s.status in ('novo', 'duplicado_candidato', 'conflito', 'erro_parse');
    if v_qtd > 0 then
        v_pend := v_pend || jsonb_build_array(jsonb_build_object(
            'motivo', 'staging_pendente_excluido', 'quantidade', v_qtd));
    end if;

    select count(*) into v_qtd
      from public.staging_lancamentos s
      join public.fontes_importacao f on f.id = s.fonte_id
     where f.condominio_id = v_cond
       and f.competencia_id = p_competencia_id
       and s.status = 'rejeitado';
    if v_qtd > 0 then
        v_pend := v_pend || jsonb_build_array(jsonb_build_object(
            'motivo', 'staging_rejeitado_excluido', 'quantidade', v_qtd));
    end if;

    -- Lancamentos aprovados sem fundo nao podem ser compilados.
    select count(*) into v_qtd
      from public.lancamentos l
     where l.condominio_id = v_cond
       and l.competencia_id = p_competencia_id
       and l.status = 'ativo'
       and l.fundo_id is null;
    if v_qtd > 0 then
        v_pend := v_pend || jsonb_build_array(jsonb_build_object(
            'motivo', 'lancamento_aprovado_sem_fundo', 'quantidade', v_qtd));
    end if;

    -- Lancamentos sem staging aprovado nao entram (nao foram efetivados
    -- por uma aprovacao explicita neste fluxo).
    select count(*) into v_qtd
      from public.lancamentos l
     where l.condominio_id = v_cond
       and l.competencia_id = p_competencia_id
       and l.status = 'ativo'
       and not exists (
            select 1 from public.staging_lancamentos s
             where s.condominio_id = v_cond
               and s.chave_natural = l.chave_natural
               and s.status = 'aprovado'
       );
    if v_qtd > 0 then
        v_pend := v_pend || jsonb_build_array(jsonb_build_object(
            'motivo', 'lancamento_sem_aprovacao_de_staging', 'quantidade', v_qtd));
    end if;

    -- ------------------------------------------------------------------------
    -- 2. SERIE HISTORICA — linhas estruturadas do BALANCETE.
    -- ------------------------------------------------------------------------
    with linhas as (
        select
            it.dados,
            it.linha_origem,
            d.fonte_id
          from public.processamento_itens it
          join public.processamento_documentos d on d.id = it.processamento_id
         where d.condominio_id = v_cond
           and d.competencia_id = p_competencia_id
           and d.status in ('processado', 'processado_com_pendencias')
           and d.tipo_documento in ('balancete', 'balancete_pdf')
           and it.dados -> 'rubrica_alias' is not null
           and it.dados -> 'saldo' is not null
    ), ins as (
        insert into public.serie_historica_resumo (
            condominio_id, ano, mes, bloco, rubrica_alias, rubrica_id,
            fundo_id, saldo_anterior, creditos, debitos, saldo,
            fonte_id, linha_origem, geracao_id
        )
        select
            v_cond, v_ano, v_mes,
            coalesce(l.dados ->> 'bloco', 'conta'),
            l.dados ->> 'rubrica_alias',
            nullif(l.dados ->> 'rubrica_id', '')::uuid,
            nullif(l.dados ->> 'fundo_id', '')::uuid,
            coalesce((l.dados ->> 'saldo_anterior')::numeric, 0),
            coalesce((l.dados ->> 'creditos')::numeric, 0),
            coalesce((l.dados ->> 'debitos')::numeric, 0),
            (l.dados ->> 'saldo')::numeric,
            l.fonte_id, coalesce(l.linha_origem, 0), v_geracao
          from linhas l
        on conflict (condominio_id, ano, mes, bloco, rubrica_alias) do update
            set rubrica_id = excluded.rubrica_id,
                fundo_id = excluded.fundo_id,
                saldo_anterior = excluded.saldo_anterior,
                creditos = excluded.creditos,
                debitos = excluded.debitos,
                saldo = excluded.saldo,
                fonte_id = excluded.fonte_id,
                linha_origem = excluded.linha_origem
        returning 1
    )
    select count(*) into v_tmp from ins;
    v_serie := v_serie + v_tmp;

    -- ------------------------------------------------------------------------
    -- 3. COMPOSICAO DO BALANCETE
    -- ------------------------------------------------------------------------
    with linhas as (
        select
            it.dados,
            it.linha_origem,
            d.fonte_id
          from public.processamento_itens it
          join public.processamento_documentos d on d.id = it.processamento_id
         where d.condominio_id = v_cond
           and d.competencia_id = p_competencia_id
           and d.status in ('processado', 'processado_com_pendencias')
           and d.tipo_documento in ('balancete', 'balancete_pdf')
           and it.dados -> 'secao' is not null
           and it.dados -> 'categoria' is not null
           and it.dados -> 'valor' is not null
           and it.dados ->> 'secao' in (
                'arrecadacao', 'receitas_ordinarias', 'despesas_ordinarias',
                'receitas_extraordinarias', 'despesas_extraordinarias')
           and it.dados ->> 'natureza' in ('credito', 'debito')
    ), ins as (
        insert into public.balancete_composicao (
            condominio_id, competencia_id, ano, mes, secao, categoria,
            rubrica_id, natureza, valor, fundo_id, fonte_id, linha_origem,
            geracao_id
        )
        select
            v_cond, p_competencia_id, v_ano, v_mes,
            l.dados ->> 'secao', l.dados ->> 'categoria',
            nullif(l.dados ->> 'rubrica_id', '')::uuid,
            (l.dados ->> 'natureza')::public.tipo_movimento,
            abs((l.dados ->> 'valor')::numeric),
            nullif(l.dados ->> 'fundo_id', '')::uuid,
            l.fonte_id, coalesce(l.linha_origem, 0), v_geracao
          from linhas l
        on conflict (competencia_id, secao, categoria) do update
            set rubrica_id = excluded.rubrica_id,
                valor = excluded.valor,
                fundo_id = excluded.fundo_id,
                fonte_id = excluded.fonte_id,
                linha_origem = excluded.linha_origem
        returning 1
    )
    select count(*) into v_comp from ins;

    -- ------------------------------------------------------------------------
    -- 4. CAIXA LOCAL (uma linha por competencia; valida a equacao)
    -- ------------------------------------------------------------------------
    with candidatos as (
        select
            (it.dados ->> 'saldo_anterior')::numeric   as saldo_anterior,
            (it.dados ->> 'creditos_remessas')::numeric as creditos_remessas,
            (it.dados ->> 'debitos_despesas')::numeric  as debitos_despesas,
            (it.dados ->> 'saldo_final')::numeric      as saldo_final,
            nullif(it.dados ->> 'saldo_balancete', '')::numeric as saldo_balancete,
            d.fonte_id,
            it.linha_origem
          from public.processamento_itens it
          join public.processamento_documentos d on d.id = it.processamento_id
         where d.condominio_id = v_cond
           and d.competencia_id = p_competencia_id
           and d.status in ('processado', 'processado_com_pendencias')
           and d.tipo_documento in ('despesas_locais', 'caixa_local')
           and it.dados -> 'saldo_anterior' is not null
           and it.dados -> 'creditos_remessas' is not null
           and it.dados -> 'debitos_despesas' is not null
           and it.dados -> 'saldo_final' is not null
         order by it.ordem, it.id
         limit 1
    ), validos as (
        select * from candidatos
         where saldo_anterior >= 0
           and creditos_remessas >= 0
           and debitos_despesas >= 0
           and saldo_final = saldo_anterior + creditos_remessas - debitos_despesas
    ), ins as (
        insert into public.caixa_local_competencia (
            condominio_id, competencia_id, saldo_anterior, creditos_remessas,
            debitos_despesas, saldo_final, saldo_balancete,
            fonte_id, linha_origem, geracao_id
        )
        select v_cond, p_competencia_id, saldo_anterior, creditos_remessas,
               debitos_despesas, saldo_final, saldo_balancete,
               fonte_id, coalesce(linha_origem, 1), v_geracao
          from validos
        on conflict (competencia_id) do update
            set saldo_anterior = excluded.saldo_anterior,
                creditos_remessas = excluded.creditos_remessas,
                debitos_despesas = excluded.debitos_despesas,
                saldo_final = excluded.saldo_final,
                saldo_balancete = excluded.saldo_balancete,
                fonte_id = excluded.fonte_id,
                linha_origem = excluded.linha_origem
        returning 1
    )
    select count(*) into v_caixa from ins;

    select count(*) into v_qtd
      from public.processamento_itens it
      join public.processamento_documentos d on d.id = it.processamento_id
     where d.condominio_id = v_cond
       and d.competencia_id = p_competencia_id
       and d.tipo_documento in ('despesas_locais', 'caixa_local')
       and it.dados -> 'saldo_anterior' is not null
       and it.dados -> 'saldo_final' is not null
       and (it.dados ->> 'saldo_final')::numeric <>
           (it.dados ->> 'saldo_anterior')::numeric
             + coalesce((it.dados ->> 'creditos_remessas')::numeric, 0)
             - coalesce((it.dados ->> 'debitos_despesas')::numeric, 0);
    if v_qtd > 0 then
        v_pend := v_pend || jsonb_build_array(jsonb_build_object(
            'motivo', 'caixa_local_equacao_invalida', 'quantidade', v_qtd));
    end if;

    -- ------------------------------------------------------------------------
    -- 5. APLICACOES FINANCEIRAS (validacao de dominio e da equacao)
    -- ------------------------------------------------------------------------
    with candidatos as (
        select
            nullif(it.dados ->> 'aplicacao_id', '')::uuid as aplicacao_id,
            (it.dados ->> 'saldo_anterior')::numeric as saldo_anterior,
            nullif(it.dados ->> 'aportes', '')::numeric as aportes,
            nullif(it.dados ->> 'rendimentos', '')::numeric as rendimentos,
            nullif(it.dados ->> 'resgates', '')::numeric as resgates,
            coalesce(nullif(it.dados ->> 'impostos_tarifas', '')::numeric, 0) as impostos,
            (it.dados ->> 'saldo_final')::numeric as saldo_final,
            coalesce(it.dados ->> 'origem', 'extrato') as origem,
            d.fonte_id,
            it.linha_origem
          from public.processamento_itens it
          join public.processamento_documentos d on d.id = it.processamento_id
         where d.condominio_id = v_cond
           and d.competencia_id = p_competencia_id
           and d.status in ('processado', 'processado_com_pendencias')
           and d.tipo_documento in ('extrato_aplicacao', 'aplicacao_btg')
           and it.dados -> 'aplicacao_id' is not null
           and it.dados -> 'saldo_anterior' is not null
           and it.dados -> 'saldo_final' is not null
    ), validos as (
        select c.*
          from candidatos c
          join public.fundos f
            on f.id = c.aplicacao_id
           and f.condominio_id = v_cond
           and f.natureza = 'aplicacao_financeira'
           and f.ativo
         where c.origem in ('extrato', 'planilha_historica', 'repetido')
           and c.saldo_anterior >= 0
           and c.impostos >= 0
           and coalesce(c.aportes, 0) >= 0
           and coalesce(c.resgates, 0) >= 0
           and (
                ((c.aportes is not null or c.resgates is not null)
                 and c.saldo_final = c.saldo_anterior
                     + coalesce(c.aportes, 0) + coalesce(c.rendimentos, 0)
                     - coalesce(c.resgates, 0) - c.impostos)
                or (c.aportes is null and c.resgates is null
                    and c.saldo_final = c.saldo_anterior
                        + coalesce(c.rendimentos, 0) - c.impostos)
           )
    ), ins as (
        insert into public.aplicacao_financeira_competencia (
            condominio_id, competencia_id, aplicacao_id, saldo_anterior,
            aportes, rendimentos, resgates, impostos_tarifas, saldo_final,
            fonte_id, linha_origem, origem, data_ultima_atualizacao,
            geracao_id
        )
        select v_cond, p_competencia_id, aplicacao_id, saldo_anterior,
               aportes, rendimentos, resgates, impostos, saldo_final,
               fonte_id, coalesce(linha_origem, 0), origem, current_date,
               v_geracao
          from validos
        on conflict (competencia_id, aplicacao_id) do update
            set saldo_anterior = excluded.saldo_anterior,
                aportes = excluded.aportes,
                rendimentos = excluded.rendimentos,
                resgates = excluded.resgates,
                impostos_tarifas = excluded.impostos_tarifas,
                saldo_final = excluded.saldo_final,
                fonte_id = excluded.fonte_id,
                linha_origem = excluded.linha_origem,
                origem = excluded.origem,
                data_ultima_atualizacao = excluded.data_ultima_atualizacao
        returning 1
    )
    select count(*) into v_aplic from ins;

    select count(*) into v_qtd
      from public.processamento_itens it
      join public.processamento_documentos d on d.id = it.processamento_id
     where d.condominio_id = v_cond
       and d.competencia_id = p_competencia_id
       and d.tipo_documento in ('extrato_aplicacao', 'aplicacao_btg')
       and it.dados -> 'aplicacao_id' is not null;
    if v_qtd > v_aplic then
        v_pend := v_pend || jsonb_build_array(jsonb_build_object(
            'motivo', 'aplicacao_sem_estrutura_valida',
            'quantidade', v_qtd - v_aplic));
    end if;

    -- ------------------------------------------------------------------------
    -- 6. INFERIDOS: preservados como SUGERIDOS, nunca confirmados.
    -- ------------------------------------------------------------------------
    select count(*) into v_qtd
      from public.staging_lancamentos s
      join public.fontes_importacao f on f.id = s.fonte_id
     where f.condominio_id = v_cond
       and f.competencia_id = p_competencia_id
       and s.status = 'aprovado'
       and s.classificacao_origem = 'inferido';
    if v_qtd > 0 then
        v_pend := v_pend || jsonb_build_array(jsonb_build_object(
            'motivo', 'classificacao_inferida_compilada_como_sugerida',
            'quantidade', v_qtd));
    end if;

    -- ------------------------------------------------------------------------
    -- 7. STATUS DA COMPETENCIA — 'importado', NUNCA 'conciliado'/'fechado'.
    -- ------------------------------------------------------------------------
    if v_lanc > 0 then
        insert into public.status_competencia (competencia_id, fonte, status)
        values (p_competencia_id, 'extrato'::public.fonte_contabil,
                'importado'::public.status_fonte)
        on conflict (competencia_id, fonte) do nothing;
    end if;

    -- Estado analitico: as fontes complementares definem a progressao.
    v_status_analise := case
        when v_lanc = 0 and v_comp = 0 and v_caixa = 0 and v_aplic = 0
            then 'pendente_documentacao'
        when v_comp > 0 or v_caixa > 0 or v_aplic > 0
            then 'complementado'
        else 'calculado'
    end;

    -- ------------------------------------------------------------------------
    -- 8. REGISTRO DA COMPILACAO (versao, data, usuario, contagens)
    -- ------------------------------------------------------------------------
    insert into public.compilacao_competencia (
        condominio_id, competencia_id, versao, compilado_em, compilado_por,
        aprovacoes_ate, aprovacoes_count, lancamentos_compilados, serie_linhas,
        composicao_linhas, caixa_linhas, aplicacao_linhas, pendencias,
        fingerprint, geracao_id, status_analise, ultima_execucao_id
    )
    values (
        v_cond, p_competencia_id, v_versao, now(), v_usuario,
        v_aprov_ate, v_aprov_count, v_lanc, v_serie, v_comp, v_caixa, v_aplic, v_pend,
        v_fingerprint, v_geracao, v_status_analise, v_execucao_id
    )
    on conflict (condominio_id, competencia_id) do update
        set versao = excluded.versao,
            compilado_em = excluded.compilado_em,
            compilado_por = excluded.compilado_por,
            aprovacoes_ate = excluded.aprovacoes_ate,
            aprovacoes_count = excluded.aprovacoes_count,
            lancamentos_compilados = excluded.lancamentos_compilados,
            serie_linhas = excluded.serie_linhas,
            composicao_linhas = excluded.composicao_linhas,
            caixa_linhas = excluded.caixa_linhas,
            aplicacao_linhas = excluded.aplicacao_linhas,
            pendencias = excluded.pendencias,
            fingerprint = excluded.fingerprint,
            geracao_id = excluded.geracao_id,
            status_analise = excluded.status_analise,
            ultima_execucao_id = excluded.ultima_execucao_id;

    -- ------------------------------------------------------------------------
    -- 9. AUDITORIA SEMANTICA
    -- ------------------------------------------------------------------------
    insert into public.auditoria_log (
        condominio_id, entidade, entidade_id, acao, depois, usuario_id
    )
    values (
        v_cond, 'competencia', p_competencia_id::text, 'compilar',
        jsonb_build_object(
            'versao', v_versao,
            'recompilacao_por_novas_aprovacoes', v_recompilacao,
            'lancamentos', v_lanc,
            'serie', v_serie,
            'composicao', v_comp,
            'caixa', v_caixa,
            'aplicacoes', v_aplic,
            'pendencias', v_pend
        ),
        v_usuario
    );

    update public.compilacao_execucoes
       set status = 'concluida',
           concluido_em = now(),
           contagens = jsonb_build_object(
               'lancamentos', v_lanc, 'serie', v_serie,
               'composicao', v_comp, 'caixa', v_caixa,
               'aplicacoes', v_aplic
           ),
           pendencias = v_pend
     where id = v_execucao_id;

    return jsonb_build_object(
        'status', case when jsonb_array_length(v_pend) = 0
                       then 'compilado' else 'compilado_com_pendencias' end,
        'competencia_id', p_competencia_id,
        'condominio_id', v_cond,
        'ano', v_ano,
        'mes', v_mes,
        'versao', v_versao,
        'recompilacao_por_novas_aprovacoes', v_recompilacao,
        'lancamentos_compilados', v_lanc,
        'serie_linhas', v_serie,
        'composicao_linhas', v_comp,
        'caixa_linhas', v_caixa,
        'aplicacao_linhas', v_aplic,
        'pendencias', v_pend,
        'compilado_em', now(),
        'fingerprint', v_fingerprint,
        'geracao_id', v_geracao,
        'execucao_id', v_execucao_id,
        'status_analise', v_status_analise,
        'recompilacao_por_fingerprint', v_recompilacao
    );
exception when others then
    update public.compilacao_execucoes
       set status = 'erro',
           erro = left(sqlerrm, 1000),
           concluido_em = now()
     where id = v_execucao_id;
    return jsonb_build_object(
        'status', 'erro',
        'competencia_id', p_competencia_id,
        'condominio_id', v_cond,
        'execucao_id', v_execucao_id,
        'erro', left(sqlerrm, 1000)
    );
end;
end;
$function$;

create or replace function public.fn_status_compilacao(
    p_competencia_id uuid
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, extensions, pg_temp
as $fn$
declare
    v_cond       uuid;
    r            public.compilacao_competencia%rowtype;
    v_fp_atual   text;
    v_declarado  jsonb := '{}'::jsonb;
    v_compl      jsonb := '[]'::jsonb;
    v_limit      jsonb := '[]'::jsonb;
    v_estado     text;
    v_imp        jsonb;
begin
    select c.condominio_id into v_cond
      from public.competencias c where c.id = p_competencia_id;

    if v_cond is null or not public.fn_e_membro(v_cond, 'auditor') then
        raise exception 'competencia inexistente ou sem permissao'
            using errcode = '42501';
    end if;

    v_fp_atual := public.fn_fingerprint_competencia(p_competencia_id);

    select * into r
      from public.compilacao_competencia
     where condominio_id = v_cond and competencia_id = p_competencia_id;

    select jsonb_build_object(
               'saldo_inicial', e.saldo_inicial_declarado,
               'saldo_final', e.saldo_final_declarado,
               'creditos', e.creditos_declarados,
               'debitos', e.debitos_declarados,
               'origem', 'declarado_no_extrato',
               'fonte_id', e.fonte_id,
               'processado_em', e.processado_em
           )
      into v_declarado
      from public.extrato_resumo_competencia e
     where e.condominio_id = v_cond and e.competencia_id = p_competencia_id
     order by e.processado_em desc
     limit 1;
    v_declarado := coalesce(v_declarado, '{}'::jsonb);

    select coalesce(jsonb_agg(f.tipo_envio order by f.tipo_envio), '[]'::jsonb)
      into v_compl
      from public.fontes_importacao f
     where f.condominio_id = v_cond
       and f.competencia_id = p_competencia_id
       and f.tipo_envio in ('balancete', 'despesas_locais', 'extrato_aplicacao');

    select jsonb_build_object(
               'impede',
                   (select count(*) from public.pendencias p
                     where p.condominio_id = v_cond
                       and p.competencia_id = p_competencia_id
                       and p.impacto = 'impede'),
               'limita',
                   (select count(*) from public.pendencias p
                     where p.condominio_id = v_cond
                       and p.competencia_id = p_competencia_id
                       and p.impacto = 'limita')
           )
      into v_imp;

    if v_declarado = '{}'::jsonb then
        v_limit := v_limit || '["saldo inicial/final nao declarado no extrato"]'::jsonb;
    end if;
    if jsonb_array_length(v_compl) = 0 then
        v_limit := v_limit ||
            '["sem balancete, caixa local ou aplicacoes: indicadores complementares aguardando"]'::jsonb;
    end if;
    if not exists (
        select 1 from public.transferencias_internas t
         where t.condominio_id = v_cond and t.competencia_id = p_competencia_id
    ) then
        v_limit := v_limit ||
            '["transferencias internas ainda nao identificadas; resultado operacional sujeito a revisao"]'::jsonb;
    end if;

    if r.id is null then
        v_estado := 'pendente_documentacao';
    elsif exists (
        select 1 from public.status_competencia sc
         where sc.competencia_id = p_competencia_id
           and sc.status in ('conciliado', 'fechado')
    ) then
        v_estado := 'conciliado';
    elsif exists (
        select 1 from public.conciliacoes c
         where c.condominio_id = v_cond
           and c.competencia_id = p_competencia_id
           and c.status = 'divergente'
    ) then
        v_estado := 'divergencia';
    else
        v_estado := coalesce(r.status_analise, 'calculado');
    end if;

    return jsonb_build_object(
        'competencia_id', p_competencia_id,
        'condominio_id', v_cond,
        'compilada', r.id is not null,
        'versao', coalesce(r.versao, 0),
        'compilado_em', r.compilado_em,
        'compilado_por', r.compilado_por,
        'geracao_id', r.geracao_id,
        'ultima_execucao_id', r.ultima_execucao_id,
        'fingerprint', r.fingerprint,
        'fingerprint_atual', v_fp_atual,
        'requer_recompilacao',
            r.id is not null
            and (r.fingerprint is null or r.fingerprint is distinct from v_fp_atual),
        'estado_analitico', v_estado,
        'fonte_principal', 'extrato',
        'resumo_declarado', v_declarado,
        'documentos_complementares', v_compl,
        'pendencias', coalesce(r.pendencias, '[]'::jsonb),
        'impacto_pendencias', v_imp,
        'limitacoes', v_limit
    );
end;
$fn$;;

CREATE OR REPLACE FUNCTION public.fn_importar_extrato_web(p_condominio_id uuid, p_fonte_id uuid, p_competencia_id uuid, p_layout text, p_periodo_inicio date, p_periodo_fim date, p_resumo jsonb, p_linhas jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
    v_tolerancia       constant numeric(6,2) := 0.01;
    v_fonte            public.fontes_importacao%rowtype;
    v_ano              smallint;
    v_mes              smallint;
    v_layouts          text[];
    v_saldo_inicial    numeric(14,2);
    v_debito_total     numeric(14,2);
    v_credito_total    numeric(14,2);
    v_saldo_final      numeric(14,2);
    v_soma_creditos    numeric(14,2);
    v_soma_debitos     numeric(14,2);
    v_codigos_array    text[];
    v_importacao_id    uuid;
    v_ids              uuid[];
    v_ids_mapeados     uuid[];
    v_ids_pendentes    uuid[];
    v_staging          int;
    v_linhas           int;
    v_internas         int;
    v_pend_1723        int;
    v_pend_mapeamento  int;
    v_pendencias_total int;
begin
    perform set_config('app.rpc_nome', 'fn_importar_extrato_web', true);

    -- 1) Papel PRIMEIRO: antes de existir fonte, competencia ou arquivo.
    --    O condominio_id vem do frontend, mas e validado contra o papel do
    --    usuario autenticado e contra a fonte/competencia abaixo.
    if not public.fn_e_membro(p_condominio_id, 'auditor') then
        raise exception 'somente o auditor pode importar o extrato'
            using errcode = '42501';
    end if;

    -- 2) Fonte do proprio condominio, travada contra concorrencia.
    select f.* into v_fonte
      from public.fontes_importacao f
     where f.id = p_fonte_id
       and f.condominio_id = p_condominio_id
       for update of f;
    if not found then
        raise exception 'fonte de importacao nao encontrada neste condominio'
            using errcode = '22023';
    end if;
    if v_fonte.status <> 'recebido' then
        raise exception 'a fonte de importacao nao esta aguardando importacao'
            using errcode = '22023';
    end if;
    if v_fonte.tipo_envio is distinct from 'extrato' then
        raise exception 'a fonte informada nao e um extrato'
            using errcode = '22023';
    end if;

    -- 3) Competencia do proprio condominio.
    select c.ano, c.mes into v_ano, v_mes
      from public.competencias c
     where c.id = p_competencia_id
       and c.condominio_id = p_condominio_id;
    if not found then
        raise exception 'competencia nao encontrada neste condominio'
            using errcode = '22023';
    end if;

    -- 4) Periodo do arquivo dentro do mes da competencia.
    if p_periodo_inicio is null or p_periodo_fim is null
       or p_periodo_inicio > p_periodo_fim
       or date_trunc('month', p_periodo_inicio) <> make_date(v_ano::int, v_mes::int, 1)
       or date_trunc('month', p_periodo_fim) <> make_date(v_ano::int, v_mes::int, 1) then
        raise exception 'o periodo do arquivo esta fora da competencia informada'
            using errcode = '22023';
    end if;

    -- 5) Layout conhecido e dentro do escopo desta fatia.
    if p_layout is null or p_layout in ('extrato_v1', 'extrato_xlsx_v1') then
        raise exception 'layout de extrato fora do escopo desta etapa'
            using errcode = '22023';
    end if;
    select d.layouts_aceitos into v_layouts
      from public.config_documentos_esperados d
     where d.condominio_id = p_condominio_id
       and d.tipo = 'extrato'
       and d.ativo;
    if v_layouts is null or not (p_layout = any(v_layouts)) then
        raise exception 'layout de extrato desconhecido'
            using errcode = '22023';
    end if;

    -- 6) RESUMO completo e numerico (sem texto cru do Postgres na mensagem).
    if p_resumo is null
       or jsonb_typeof(p_resumo -> 'saldo_inicial') is distinct from 'number'
       or jsonb_typeof(p_resumo -> 'debito_total') is distinct from 'number'
       or jsonb_typeof(p_resumo -> 'credito_total') is distinct from 'number'
       or jsonb_typeof(p_resumo -> 'saldo_final') is distinct from 'number' then
        raise exception 'o resumo do extrato esta incompleto'
            using errcode = '22023';
    end if;
    v_saldo_inicial := (p_resumo ->> 'saldo_inicial')::numeric(14,2);
    v_debito_total  := (p_resumo ->> 'debito_total')::numeric(14,2);
    v_credito_total := (p_resumo ->> 'credito_total')::numeric(14,2);
    v_saldo_final   := (p_resumo ->> 'saldo_final')::numeric(14,2);

    -- 7) Linhas: presenca e integridade dos campos obrigatorios.
    --    Toda comparacao e a prova de NULL (is distinct from / coalesce) e
    --    nenhum cast e avaliado antes de conferir o tipo JSON.
    if p_linhas is null or jsonb_typeof(p_linhas) is distinct from 'array'
       or jsonb_array_length(p_linhas) = 0 then
        raise exception 'nenhuma linha de lancamento foi recebida'
            using errcode = '22023';
    end if;
    v_linhas := jsonb_array_length(p_linhas);
    if exists (
        select 1
          from jsonb_array_elements(p_linhas) x(valor)
         where jsonb_typeof(valor -> 'linha_origem') is distinct from 'number'
            or jsonb_typeof(valor -> 'valor') is distinct from 'number'
            or coalesce(
                   case when jsonb_typeof(valor -> 'valor') = 'number'
                        then (valor ->> 'valor')::numeric end,
                   -1) < 0
            or coalesce(valor ->> 'codigo_conta', '') = ''
            or coalesce(valor ->> 'descricao_conta', '') = ''
            or coalesce(valor ->> 'historico', '') = ''
            or coalesce(valor ->> 'data_lancamento', '') = ''
            or pg_input_is_valid(valor ->> 'data_lancamento', 'date') is distinct from true
            or (coalesce(valor ->> 'data_vencimento', '') <> ''
                and pg_input_is_valid(valor ->> 'data_vencimento', 'date') is distinct from true)
            or (valor ->> 'tipo_movimento') is distinct from 'credito'
               and (valor ->> 'tipo_movimento') is distinct from 'debito'
    ) then
        raise exception 'ha linha de lancamento incompleta ou invalida no arquivo'
            using errcode = '22023';
    end if;

    -- 8) Codigos sem mapeamento NAO rejeitam o arquivo. Eles sao listados
    --    para o retorno e geram pendencia de classificacao depois da
    --    gravacao do staging. A mensagem nao expoe valores nem historicos.
    select coalesce(array_agg(distinct l.codigo order by l.codigo), '{}'::text[])
      into v_codigos_array
      from (
          select x.valor ->> 'codigo_conta' as codigo
            from jsonb_array_elements(p_linhas) x(valor)
      ) l
     where not exists (
               select 1
                 from public.contas_origem co
                where co.condominio_id = p_condominio_id
                  and co.codigo = l.codigo
           );

    -- 9) VALIDACAO CRUZADA com o RESUMO — recalculada no banco.
    select
        coalesce(sum((x.valor ->> 'valor')::numeric)
                 filter (where x.valor ->> 'tipo_movimento' = 'credito'), 0),
        coalesce(sum((x.valor ->> 'valor')::numeric)
                 filter (where x.valor ->> 'tipo_movimento' = 'debito'), 0)
      into v_soma_creditos, v_soma_debitos
      from jsonb_array_elements(p_linhas) x(valor);

    if abs(v_soma_creditos - v_credito_total) > v_tolerancia then
        raise exception
            'a soma dos creditos das linhas (%) nao confere com CREDITO TOTAL do resumo (%)',
            v_soma_creditos, v_credito_total
            using errcode = '22023';
    end if;
    if abs(v_soma_debitos - v_debito_total) > v_tolerancia then
        raise exception
            'a soma dos debitos das linhas (%) nao confere com DEBITO TOTAL do resumo (%)',
            v_soma_debitos, v_debito_total
            using errcode = '22023';
    end if;
    if abs(v_saldo_inicial + v_soma_creditos - v_soma_debitos - v_saldo_final) > v_tolerancia then
        raise exception
            'saldo inicial + creditos - debitos (%) nao confere com SALDO FINAL do resumo (%)',
            v_saldo_inicial + v_soma_creditos - v_soma_debitos, v_saldo_final
            using errcode = '22023';
    end if;

    -- 10) Execucao da importacao (somente staging).
    insert into public.importacoes (fonte_id, status, linhas_lidas, executado_por)
    values (p_fonte_id, 'em_andamento', v_linhas, public.fn_usuario_atual())
    returning id into v_importacao_id;

    -- 10b) Persiste o RESUMO DECLARADO. Os valores calculados sao guardados
    -- a parte: declarado e calculado NAO se substituem silenciosamente.
    insert into public.extrato_resumo_competencia (
        condominio_id, competencia_id, fonte_id, importacao_id,
        saldo_inicial_declarado, saldo_final_declarado,
        creditos_declarados, debitos_declarados,
        creditos_calculados, debitos_calculados, saldo_calculado,
        processado_em, criado_por
    )
    values (
        p_condominio_id, p_competencia_id, p_fonte_id, v_importacao_id,
        v_saldo_inicial, v_saldo_final, v_credito_total, v_debito_total,
        v_soma_creditos, v_soma_debitos,
        v_saldo_inicial + v_soma_creditos - v_soma_debitos,
        now(), public.fn_usuario_atual()
    )
    on conflict (competencia_id, fonte_id) do update
        set importacao_id = excluded.importacao_id,
            saldo_inicial_declarado = excluded.saldo_inicial_declarado,
            saldo_final_declarado = excluded.saldo_final_declarado,
            creditos_declarados = excluded.creditos_declarados,
            debitos_declarados = excluded.debitos_declarados,
            creditos_calculados = excluded.creditos_calculados,
            debitos_calculados = excluded.debitos_calculados,
            saldo_calculado = excluded.saldo_calculado,
            processado_em = excluded.processado_em,
            criado_por = excluded.criado_por;

    with linhas as (
        select
            (x.valor ->> 'linha_origem')::int                       as linha_origem,
            coalesce(x.valor ->> 'texto_origem', '')                as texto_origem,
            (x.valor ->> 'data_lancamento')::date                   as data_lancamento,
            nullif(x.valor ->> 'data_vencimento', '')::date         as data_vencimento,
            x.valor ->> 'codigo_conta'                              as codigo_conta,
            x.valor ->> 'descricao_conta'                           as descricao_conta,
            x.valor ->> 'historico'                                 as historico,
            nullif(x.valor ->> 'documento', '')                     as documento,
            nullif(x.valor ->> 'unidade_numero', '')                as unidade_numero,
            (x.valor ->> 'valor')::numeric(14,2)                    as valor,
            x.valor ->> 'tipo_movimento'                            as tipo_movimento
          from jsonb_array_elements(p_linhas) x(valor)
    ), normalizadas as (
        -- Normalizacao SOMENTE para a tupla: o texto gravado continua original.
        select l.*,
               regexp_replace(btrim(coalesce(l.historico, '')), '[[:space:]]+', ' ', 'g')
                   as historico_tupla,
               btrim(coalesce(l.documento, '')) as documento_tupla
          from linhas l
    ), com_tupla as (
        select n.*,
               encode(extensions.digest(
                   v_ano::text || '-' || lpad(v_mes::text, 2, '0') || '|'
                   || coalesce(n.data_lancamento::text, '') || '|'
                   || coalesce(n.codigo_conta, '') || '|'
                   || coalesce(n.valor::text, '') || '|'
                   || coalesce(n.tipo_movimento, '') || '|'
                   || coalesce(n.documento_tupla, '') || '|'
                   || coalesce(n.historico_tupla, ''),
                   'sha256'), 'hex') as tupla
          from normalizadas n
    ), numeradas as (
        select c.*,
               row_number() over (partition by c.tupla order by c.linha_origem)
                   as numero_ocorrencia
          from com_tupla c
    ), ins as (
        insert into public.staging_lancamentos (
            importacao_id, fonte_id, condominio_id, competencia_ano, competencia_mes,
            linha_origem, texto_origem, data_lancamento, data_vencimento,
            codigo_conta, descricao_conta, historico, documento, valor,
            tipo_movimento, unidade_numero, fundo_sugerido_id, rubrica_sugerida_id,
            chave_natural, numero_ocorrencia, status
        )
        select
            v_importacao_id, p_fonte_id, p_condominio_id, v_ano, v_mes,
            n.linha_origem, n.texto_origem, n.data_lancamento, n.data_vencimento,
            n.codigo_conta, n.descricao_conta, n.historico, n.documento, n.valor,
            n.tipo_movimento::public.tipo_movimento, n.unidade_numero,
            co.fundo_id, co.rubrica_id,
            encode(extensions.digest(
                n.tupla || '#' || n.numero_ocorrencia, 'sha256'), 'hex'),
            n.numero_ocorrencia, 'novo'::public.status_staging
          from numeradas n
          -- LEFT JOIN: codigo desconhecido entra com fundo/rubrica nulos e
          -- NAO interrompe a importacao.
          left join public.contas_origem co
            on co.condominio_id = p_condominio_id
           and co.codigo = n.codigo_conta
        on conflict (importacao_id, chave_natural) do update
            set status = 'novo'::public.status_staging,
                mensagem = null,
                valor = excluded.valor,
                linha_origem = excluded.linha_origem
        returning id
    )
    select coalesce(array_agg(id), '{}'::uuid[]) into v_ids from ins;

    v_staging := coalesce(array_length(v_ids, 1), 0);

    -- Metadados para a aprovacao explicita: somente linhas com fundo mapeado
    -- podem ser efetivadas enquanto a classificacao da pendencia nao ocorre.
    select coalesce(array_agg(id order by linha_origem), '{}'::uuid[])
      into v_ids_mapeados
      from public.staging_lancamentos
     where importacao_id = v_importacao_id
       and fundo_sugerido_id is not null;
    select coalesce(array_agg(id order by linha_origem), '{}'::uuid[])
      into v_ids_pendentes
      from public.staging_lancamentos
     where importacao_id = v_importacao_id
       and fundo_sugerido_id is null;

    -- 11) Linhas internas: SEMPRE sugestao, nunca confirmada, e continuam
    --     somando nos creditos/debitos (nada e subtraido). Conta 1723 nunca
    --     entra; contas 1820/1821 entram mesmo sem palavra-chave.
    insert into public.staging_transacoes (
        importacao_id, fonte_id, condominio_id, competencia_ano, competencia_mes,
        grupo_ref_sugerido, fundo_origem_id, valor, linha_origem_origem,
        regra, confianca, status
    )
    select
        v_importacao_id, p_fonte_id, p_condominio_id, v_ano, v_mes,
        'sugerido:' || s.chave_natural, s.fundo_sugerido_id, s.valor,
        s.linha_origem, 'palavra_chave_historico', 0.500, 'sugerida'::public.status_transferencia
      from public.staging_lancamentos s
     where s.importacao_id = v_importacao_id
       and coalesce(s.codigo_conta, '') <> '1723'
       and (
            coalesce(s.codigo_conta, '') in ('1820', '1821')
         or strpos(upper(coalesce(s.historico, '')), 'TRANSFERENCIA') > 0
         or strpos(upper(coalesce(s.historico, '')), 'TRANSF.') > 0
         or strpos(upper(coalesce(s.historico, '')), 'APLICACAO') > 0
         or strpos(upper(coalesce(s.historico, '')), 'REMESSA DE NUMERARIO') > 0
       );
    get diagnostics v_internas = row_count;

    -- 12) Pendencia para codigo de conta sem mapeamento. A chave de negocio
    --     e (condominio, competencia, tipo, chave_natural da linha), gravada
    --     em staging_referencia — reimportar com outro hash nao duplica a
    --     pendencia. Nenhum valor e exposto na descricao.
    insert into public.pendencias (
        condominio_id, tipo, origem, gravidade, titulo, descricao,
        fonte_id, competencia_id, fundo_id, importacao_id, staging_referencia, status
    )
    select
        p_condominio_id, 'classificacao'::public.tipo_pendencia,
        'importacao'::public.origem_pendencia, 'media'::public.gravidade_pendencia,
        'Conta sem mapeamento',
        'O codigo ' || s.codigo_conta
            || ' nao esta em contas_origem. Cadastre o mapeamento e reaproveite a linha.',
        p_fonte_id, p_competencia_id, s.fundo_sugerido_id, v_importacao_id,
        s.chave_natural, 'aberta'::public.status_pendencia
      from public.staging_lancamentos s
     where s.importacao_id = v_importacao_id
       and s.fundo_sugerido_id is null
       and not exists (
             select 1
               from public.pendencias pe
              where pe.condominio_id = p_condominio_id
                and pe.competencia_id = p_competencia_id
                and pe.tipo = 'classificacao'::public.tipo_pendencia
                and pe.staging_referencia = s.chave_natural
           );
    get diagnostics v_pend_mapeamento = row_count;

    -- 13) Conta 1723: pendencia de descricao (comportamento mantido).
    insert into public.pendencias (
        condominio_id, tipo, origem, gravidade, titulo, descricao,
        fonte_id, competencia_id, fundo_id, importacao_id, staging_referencia, status
    )
    select
        p_condominio_id, 'conferencia_importacao'::public.tipo_pendencia,
        'importacao'::public.origem_pendencia, 'media'::public.gravidade_pendencia,
        'Descricao pendente',
        'O extrato mostra apenas ''caixa local''. O detalhe depende do PDF de despesas locais, que ainda nao foi importado.',
        p_fonte_id, p_competencia_id, s.fundo_sugerido_id, v_importacao_id,
        s.chave_natural, 'aberta'::public.status_pendencia
      from public.staging_lancamentos s
     where s.importacao_id = v_importacao_id
       and s.codigo_conta = '1723'
       and not exists (
             select 1
               from public.pendencias pe
              where pe.condominio_id = p_condominio_id
                and pe.competencia_id = p_competencia_id
                and pe.tipo = 'conferencia_importacao'::public.tipo_pendencia
                and pe.staging_referencia = s.chave_natural
           );
    get diagnostics v_pend_1723 = row_count;

    v_pendencias_total := coalesce(v_pend_mapeamento, 0) + coalesce(v_pend_1723, 0);

    -- 14) Fechamento da fonte e da execucao. A APROVACAO NAO E FEITA AQUI:
    --     fn_aprovar_staging continua sendo operacao separada, com
    --     autorizacao propria e conferencia de ids.
    update public.fontes_importacao
       set status = 'importado', layout = p_layout, mensagem = null
     where id = p_fonte_id;
    update public.importacoes
       set status = 'concluida', concluida_em = now(),
           linhas_lidas = v_linhas,
           linhas_novas = v_staging,
           linhas_atualizadas = 0,
           linhas_rejeitadas = 0,
           erro = null
     where id = v_importacao_id;

    return jsonb_build_object(
        'status', 'staging',
        'importacao_id', v_importacao_id,
        'linhas_lidas', v_linhas,
        'staging_gravadas', v_staging,
        'lancamentos_criados', 0,
        'lancamentos_atualizados', 0,
        'duplicatas_criadas', 0,
        'pendencias_criadas', v_pendencias_total,
        'pendencias_mapeamento', coalesce(v_pend_mapeamento, 0),
        'pendencias_descricao_1723', coalesce(v_pend_1723, 0),
        'internas_sugeridas', coalesce(v_internas, 0),
        'codigos_nao_mapeados', to_jsonb(v_codigos_array),
        'staging_ids', to_jsonb(v_ids),
        'staging_ids_mapeados', to_jsonb(v_ids_mapeados),
        'staging_ids_pendentes', to_jsonb(v_ids_pendentes)
    );
end;
$function$;


-- ----------------------------------------------------------------------------
-- Propriedade e permissoes
-- ----------------------------------------------------------------------------
grant create on schema public to app_owner;
alter function public.fn_compilar_competencia(uuid) owner to app_owner;
alter function public.fn_status_compilacao(uuid) owner to app_owner;
alter function public.fn_importar_extrato_web(uuid, uuid, uuid, text, date, date, jsonb, jsonb) owner to app_owner;
revoke create on schema public from app_owner;

revoke all on function public.fn_compilar_competencia(uuid) from public;
revoke all on function public.fn_compilar_competencia(uuid) from anon;
revoke all on function public.fn_compilar_competencia(uuid) from authenticated;
grant execute on function public.fn_compilar_competencia(uuid) to authenticated;

revoke all on function public.fn_status_compilacao(uuid) from public;
revoke all on function public.fn_status_compilacao(uuid) from anon;
revoke all on function public.fn_status_compilacao(uuid) from authenticated;
grant execute on function public.fn_status_compilacao(uuid) to authenticated;
