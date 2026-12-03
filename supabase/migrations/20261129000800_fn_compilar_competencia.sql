-- ============================================================================
-- MIGRATION - E6.7.1-A: COMPILACAO AUTOMATICA DE COMPETENCIAS
-- ============================================================================
-- FINALIDADE:
--   disponibilizar `fn_compilar_competencia(p_competencia_id)`, RPC explicita
--   e idempotente que consolida os dados EFETIVAMENTE APROVADOS de uma
--   competencia nas estruturas consumidas pelo Dashboard e pelos Extratos:
--     - serie_historica_resumo
--     - balancete_composicao
--     - caixa_local_competencia
--     - aplicacao_financeira_competencia
--     - status_competencia
--
--   A compilacao NAO aprova, NAO rejeita, NAO cria lancamentos e NAO
--   reconcilia. A sequencia continua: aprovar -> compilar -> reconciliar ->
--   fechar. Lancamento aprovado NAO e' indicador conciliado.
--
-- FONTES ELEGIVEIS:
--   1) lancamentos ativos da competencia que possuem staging APROVADO com a
--      mesma chave natural. Serve os dois caminhos de staging (RPC do
--      navegador e integracao do processamento automatico), sem duplicar.
--   2) itens de processamento com `dados` (jsonb) ESTRUTURADO, quando o
--      documento processado pertence a competencia e esta' em estado final.
--      Chaves esperadas em `processamento_itens.dados`:
--        serie:      bloco, rubrica_alias, rubrica_id, fundo_id,
--                    saldo_anterior, creditos, debitos, saldo
--        composicao: secao, categoria, natureza, valor, rubrica_id, fundo_id
--        caixa:      saldo_anterior, creditos_remessas, debitos_despesas,
--                    saldo_final, saldo_balancete
--        aplicacao:  aplicacao_id, saldo_anterior, aportes, rendimentos,
--                    resgates, impostos_tarifas, saldo_final
--      Quando a estrutura nao existe (ex.: PDF ainda heurístico), a linha
--      NAO e' inventada: vai para a lista de pendencias do resultado.
--
-- REGRAS:
--   - somente auditor do condominio DA COMPETENCIA;
--   - nenhum fundo e' atribuido automaticamente;
--   - inferidos entram como SUGERIDOS, nunca como fatos confirmados;
--   - pendentes/rejeitados/conflito/erro_parse ficam de fora;
--   - idempotente por upsert nas unicas existentes — SEM delete;
--   - versao, data, usuario, contagens e pendencias registrados por
--     competencia em `compilacao_competencia`;
--   - novas aprovacoes posteriores a ultima compilacao sao sinalizadas por
--     `fn_status_compilacao`.
--
-- SEGURANCA:
--   SECURITY DEFINER, owner app_owner, search_path fixo, revoke triplo e
--   grant de EXECUTE somente a authenticated. Todas as escritas usam o
--   condominio obtido da competencia, nunca parametro do cliente.
--
-- IDEMPOTENTE: create table if not exists, create or replace function,
-- grants e revokes repetiveis.
-- ============================================================================

-- Privilegios minimos para o owner das funcoes (SECURITY DEFINER).
grant select on public.processamento_documentos to app_owner;
grant select on public.processamento_itens to app_owner;
grant select, insert, update on public.balancete_composicao to app_owner;
grant select, insert, update on public.caixa_local_competencia to app_owner;
grant select, insert, update on public.aplicacao_financeira_competencia to app_owner;

-- ----------------------------------------------------------------------------
-- Registro de cada compilacao (uma linha por competencia, versao incremental)
-- ----------------------------------------------------------------------------
create table if not exists public.compilacao_competencia (
    id                    uuid primary key default gen_random_uuid(),
    condominio_id         uuid not null references public.condominios(id),
    competencia_id        uuid not null references public.competencias(id),
    versao                integer not null default 1,
    compilado_em          timestamptz not null default now(),
    compilado_por         uuid,
    aprovacoes_ate        timestamptz,
    aprovacoes_count      integer not null default 0,
    lancamentos_compilados integer not null default 0,
    serie_linhas          integer not null default 0,
    composicao_linhas     integer not null default 0,
    caixa_linhas          integer not null default 0,
    aplicacao_linhas      integer not null default 0,
    pendencias            jsonb not null default '[]'::jsonb,
    criado_em             timestamptz not null default now(),
    constraint compilacao_competencia_unica unique (condominio_id, competencia_id)
);

-- Coluna adicionada de forma idempotente em bancos que ja rodaram esta migration.
do $$
begin
    if not exists (
        select 1 from information_schema.columns
         where table_schema = 'public'
           and table_name = 'compilacao_competencia'
           and column_name = 'aprovacoes_count'
    ) then
        alter table public.compilacao_competencia
            add column aprovacoes_count integer not null default 0;
    end if;
end
$$;

alter table public.compilacao_competencia enable row level security;
alter table public.compilacao_competencia force  row level security;

revoke all on public.compilacao_competencia from public;
revoke all on public.compilacao_competencia from anon;
revoke all on public.compilacao_competencia from authenticated;

comment on table public.compilacao_competencia is
    'Historico de compilacao por competencia: versao, data, usuario, '
    'contagens, pendencias e limite de aprovacoes consideradas. '
    'Leitura pela RPC fn_status_compilacao.';

-- ----------------------------------------------------------------------------
-- RPC de compilacao
-- ----------------------------------------------------------------------------
create or replace function public.fn_compilar_competencia(
    p_competencia_id uuid
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, extensions, pg_temp
as $fn$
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

    select versao, aprovacoes_ate, aprovacoes_count
      into v_versao, v_aprov_anteriores, v_aprov_count_ant
      from public.compilacao_competencia
     where condominio_id = v_cond and competencia_id = p_competencia_id;

    if v_versao is null then
        v_versao := 1;
    end if;

    -- Limite das aprovacoes consideradas nesta execucao.
    select max(s.aprovado_em), count(*)
      into v_aprov_ate, v_aprov_count
      from public.staging_lancamentos s
      join public.fontes_importacao f on f.id = s.fonte_id
     where f.condominio_id = v_cond
       and f.competencia_id = p_competencia_id
       and s.status = 'aprovado';

    if v_aprov_anteriores is not null
       and (v_aprov_count > v_aprov_count_ant
            or (v_aprov_ate is not null and v_aprov_ate > v_aprov_anteriores)) then
        v_recompilacao := true;
        v_versao := v_versao + 1;
    elsif v_aprov_anteriores is not null then
        v_versao := v_versao + 1; -- recompilacao explicita tambem versiona
    end if;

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
            fonte_id, linha_origem
        )
        select
            v_cond, v_ano, v_mes, 'conta', c.rubrica_alias, c.rubrica_id,
            c.fundo_id, c.saldo_anterior, coalesce(c.creditos, 0),
            coalesce(c.debitos, 0),
            coalesce(c.creditos, 0) - coalesce(c.debitos, 0),
            c.fonte_id, 0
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
            fonte_id, linha_origem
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
            l.fonte_id, coalesce(l.linha_origem, 0)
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
            rubrica_id, natureza, valor, fundo_id, fonte_id, linha_origem
        )
        select
            v_cond, p_competencia_id, v_ano, v_mes,
            l.dados ->> 'secao', l.dados ->> 'categoria',
            nullif(l.dados ->> 'rubrica_id', '')::uuid,
            (l.dados ->> 'natureza')::public.tipo_movimento,
            abs((l.dados ->> 'valor')::numeric),
            nullif(l.dados ->> 'fundo_id', '')::uuid,
            l.fonte_id, coalesce(l.linha_origem, 0)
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
            fonte_id, linha_origem
        )
        select v_cond, p_competencia_id, saldo_anterior, creditos_remessas,
               debitos_despesas, saldo_final, saldo_balancete,
               fonte_id, coalesce(linha_origem, 1)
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
            fonte_id, linha_origem, origem, data_ultima_atualizacao
        )
        select v_cond, p_competencia_id, aplicacao_id, saldo_anterior,
               aportes, rendimentos, resgates, impostos, saldo_final,
               fonte_id, coalesce(linha_origem, 0), origem, current_date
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

    -- ------------------------------------------------------------------------
    -- 8. REGISTRO DA COMPILACAO (versao, data, usuario, contagens)
    -- ------------------------------------------------------------------------
    insert into public.compilacao_competencia (
        condominio_id, competencia_id, versao, compilado_em, compilado_por,
        aprovacoes_ate, aprovacoes_count, lancamentos_compilados, serie_linhas,
        composicao_linhas, caixa_linhas, aplicacao_linhas, pendencias
    )
    values (
        v_cond, p_competencia_id, v_versao, now(), v_usuario,
        v_aprov_ate, v_aprov_count, v_lanc, v_serie, v_comp, v_caixa, v_aplic, v_pend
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
            pendencias = excluded.pendencias;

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
        'compilado_em', now()
    );
end;
$fn$;

-- ----------------------------------------------------------------------------
-- Status da compilacao (leitura para o frontend)
-- ----------------------------------------------------------------------------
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
    v_cond uuid;
    r      public.compilacao_competencia%rowtype;
    v_aprov timestamptz;
    v_count integer := 0;
begin
    select c.condominio_id into v_cond
      from public.competencias c where c.id = p_competencia_id;

    if v_cond is null or not public.fn_e_membro(v_cond, 'auditor') then
        raise exception 'competencia inexistente ou sem permissao'
            using errcode = '42501';
    end if;

    select * into r
      from public.compilacao_competencia
     where condominio_id = v_cond and competencia_id = p_competencia_id;

    select max(s.aprovado_em), count(*) into v_aprov, v_count
      from public.staging_lancamentos s
      join public.fontes_importacao f on f.id = s.fonte_id
     where f.condominio_id = v_cond
       and f.competencia_id = p_competencia_id
       and s.status = 'aprovado';

    return jsonb_build_object(
        'compilada', r.id is not null,
        'versao', coalesce(r.versao, 0),
        'compilado_em', r.compilado_em,
        'compilado_por', r.compilado_por,
        'requer_recompilacao',
            r.id is not null
            and (
                v_count > r.aprovacoes_count
                or (v_aprov is not null and r.aprovacoes_ate is null)
                or (v_aprov is not null and r.aprovacoes_ate is not null
                    and v_aprov > r.aprovacoes_ate)
            ),
        'pendencias', coalesce(r.pendencias, '[]'::jsonb)
    );
end;
$fn$;

-- ----------------------------------------------------------------------------
-- Propriedade e permissoes
-- ----------------------------------------------------------------------------
grant create on schema public to app_owner;
alter function public.fn_compilar_competencia(uuid) owner to app_owner;
alter function public.fn_status_compilacao(uuid) owner to app_owner;
alter table public.compilacao_competencia owner to app_owner;
revoke create on schema public from app_owner;

revoke all on function public.fn_compilar_competencia(uuid) from public;
revoke all on function public.fn_compilar_competencia(uuid) from anon;
revoke all on function public.fn_compilar_competencia(uuid) from authenticated;
grant execute on function public.fn_compilar_competencia(uuid) to authenticated;

revoke all on function public.fn_status_compilacao(uuid) from public;
revoke all on function public.fn_status_compilacao(uuid) from anon;
revoke all on function public.fn_status_compilacao(uuid) from authenticated;
grant execute on function public.fn_status_compilacao(uuid) to authenticated;
