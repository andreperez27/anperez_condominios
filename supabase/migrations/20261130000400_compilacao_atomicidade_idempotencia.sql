-- ============================================================================
-- MIGRATION - E6.7.1-D: ATOMICIDADE E IDEMPOTENCIA DA COMPILACAO
-- ============================================================================
-- Corrige tres defeitos comprovados na E6.7.1-C:
--   1) os DELETE das geracoes anteriores estavam FORA do bloco EXCEPTION,
--      entao uma falha interna apagava os resultados validos anteriores;
--   2) toda chamada criava nova execucao/geracao mesmo com fingerprint igual;
--   3) (frontend) tratamento de status 'erro' como sucesso - corrigido no
--      codigo do front, sem alteracao de permissões aqui.
--
-- A execucao e' registrada ANTES do bloco protegido, para que o erro reste no
-- historico; deletes, inserts, atualizacao de estado e fechamento da execucao
-- ficam DENTRO do bloco e sao desfeitos em caso de falha.
--
-- O atalho de idempotencia exige fingerprint igual, ultima compilacao
-- concluida e nenhuma execucao com erro posterior a essa conclusao.
--
-- SECURITY DEFINER, owner app_owner, search_path fixo. Nenhum grant novo.
-- Idempotente: create or replace function.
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
    v_pend_ant          jsonb := '[]'::jsonb;
    v_geracao_ant       uuid;
    v_exec_ant          uuid;
    v_compilado_ant     timestamptz;
    v_status_ant        text;
    v_erros_pendentes   integer := 0;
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

    select versao, fingerprint, aprovacoes_ate, aprovacoes_count,
           pendencias, geracao_id, ultima_execucao_id, compilado_em, status_analise
      into v_versao, v_fingerprint_ant, v_aprov_anteriores, v_aprov_count_ant,
           v_pend_ant, v_geracao_ant, v_exec_ant, v_compilado_ant, v_status_ant
      from public.compilacao_competencia
     where condominio_id = v_cond and competencia_id = p_competencia_id;

    -- Erros posteriores a ultima conclusao impedem o atalho de idempotencia:
    -- uma tentativa anterior falhou e precisa de nova execucao.
    select count(*) into v_erros_pendentes
      from public.compilacao_execucoes e
     where e.condominio_id = v_cond
       and e.competencia_id = p_competencia_id
       and e.status = 'erro'
       and e.versao > coalesce((
            select max(e2.versao)
              from public.compilacao_execucoes e2
             where e2.condominio_id = v_cond
               and e2.competencia_id = p_competencia_id
               and e2.status = 'concluida'), 0);

    if v_fingerprint_ant is not null
       and v_fingerprint_ant = v_fingerprint
       and v_erros_pendentes = 0
       and exists (
            select 1 from public.compilacao_execucoes e
             where e.condominio_id = v_cond
               and e.competencia_id = p_competencia_id
               and e.status = 'concluida'
               and e.fingerprint = v_fingerprint
       ) then
        return jsonb_build_object(
            'status', case
                when jsonb_array_length(coalesce(v_pend_ant, '[]'::jsonb)) = 0
                    then 'compilado'
                else 'compilado_com_pendencias'
            end,
            'idempotente', true,
            'competencia_id', p_competencia_id,
            'condominio_id', v_cond,
            'ano', v_ano,
            'mes', v_mes,
            'versao', v_versao,
            'geracao_id', v_geracao_ant,
            'execucao_id', v_exec_ant,
            'estado_analitico', v_status_ant,
            'pendencias', coalesce(v_pend_ant, '[]'::jsonb),
            'compilado_em', v_compilado_ant,
            'fingerprint', v_fingerprint,
            'recompilacao_por_fingerprint', false
        );
    end if;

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

    -- Toda alteracao de resultados fica dentro da subtransacao abaixo.
    begin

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


grant create on schema public to app_owner;
alter function public.fn_compilar_competencia(uuid) owner to app_owner;
revoke create on schema public from app_owner;

revoke all on function public.fn_compilar_competencia(uuid) from public;
revoke all on function public.fn_compilar_competencia(uuid) from anon;
revoke all on function public.fn_compilar_competencia(uuid) from authenticated;
grant execute on function public.fn_compilar_competencia(uuid) to authenticated;
