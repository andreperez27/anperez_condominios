-- ============================================================================
-- MIGRATION - E6.7.2-A: CATALOGO DE INDICADORES E DASHBOARD ANALITICO
-- ============================================================================
-- FINALIDADE:
--   fornecer metadados centralizados dos indicadores financeiros e uma RPC
--   que devolve, por competencia, valor + natureza + estado analytico +
--   limitacoes + pendencias, SEM duplicar calculos do banco.
--
--   Os valores vem de:
--     - extrato_resumo_competencia (valores DECLARADOS)
--     - v_resultado_bruto (creditos/debitos calculados pelo banco)
--     - lancamentos / lancamento_rubrica (itens sem classificacao)
--     - v_documentos_competencia e pendencias (documentos faltantes)
--     - compilacao_competencia / status_competencia / conciliacoes (estado)
--
--   Indicadores que dependem de documentos complementares (balancete, caixa
--   local, aplicacoes, conciliacao) ficam no catalogo como RESERVADOS:
--   `disponivel = false`, valor NULL, estado `pendente_documentacao`.
--   Nenhum valor ausente e' convertido em zero.
--
-- SEGURANCA:
--   Tabela com RLS + FORCE RLS, revoke triplo, sem grants a anon/authenticated.
--   RPC SECURITY DEFINER, owner app_owner, search_path fixo, revoke triplo,
--   grant somente a authenticated. Condominio derivado da competencia e
--   validado por fn_acessa_condominio, nunca recebido do frontend.
--
-- IDEMPOTENTE: create table, insert on conflict, create or replace function.
-- ============================================================================

grant select on public.v_resultado_bruto to app_owner;
grant select on public.v_documentos_competencia to app_owner;
grant select on public.conciliacoes to app_owner;

create table if not exists public.indicador_catalogo (
    codigo            text primary key,
    nome              text not null,
    descricao_morador text not null,
    formato           text not null default 'moeda'
                          check (formato in ('moeda', 'numero', 'texto', 'lista')),
    fonte_documental  text not null,
    natureza          text not null
                          check (natureza in ('declarada', 'calculada', 'verificada')),
    documento_resolve text,
    limitacao         text,
    regra             text not null,
    ordem             integer not null default 0,
    ativo             boolean not null default true
);

alter table public.indicador_catalogo enable row level security;
alter table public.indicador_catalogo force  row level security;
revoke all on public.indicador_catalogo from public;
revoke all on public.indicador_catalogo from anon;
revoke all on public.indicador_catalogo from authenticated;

comment on table public.indicador_catalogo is
    'Metadados dos indicadores do Dashboard analitico. Nao contem valores financeiros.';

-- Dados de CONFIGURACAO (nao sao dado do condominio).
insert into public.indicador_catalogo (
    codigo, nome, descricao_morador, formato, fonte_documental, natureza,
    documento_resolve, limitacao, regra, ordem, ativo
) values
    ('saldo_inicial', 'Saldo inicial',
     'Valor que o extrato informa como saldo no inicio do mes.',
     'moeda', 'extrato', 'declarada', 'extrato',
     'So aparece se o documento declarou e o valor foi validado.',
     'extrato_resumo_competencia.saldo_inicial_declarado', 1, true),

    ('receitas', 'Receitas identificadas',
     'Total de entradas encontradas nas linhas do extrato.',
     'moeda', 'extrato', 'calculada', null,
     'E' || chr(39) || ' movimento financeiro; nao e' || chr(39) ||
     ' classificacao contabil definitiva.',
     'v_resultado_bruto.creditos', 2, true),

    ('despesas', 'Despesas identificadas',
     'Total de saidas encontradas nas linhas do extrato.',
     'moeda', 'extrato', 'calculada', null,
     'E' || chr(39) || ' movimento financeiro; pode incluir transferencias e aplicacoes.',
     'v_resultado_bruto.debitos', 3, true),

    ('movimentacao_liquida', 'Movimentacao liquida',
     'Entradas menos saidas do extrato no periodo.',
     'moeda', 'extrato', 'calculada', null,
     'Nao e' || chr(39) || ' resultado operacional enquanto nao houver conciliacao.',
     'v_resultado_bruto.creditos - v_resultado_bruto.debitos', 4, true),

    ('saldo_final', 'Saldo final declarado',
     'Valor que o extrato informa como saldo no fim do mes.',
     'moeda', 'extrato', 'declarada', 'extrato',
     'Saldo declarado no documento; nao e' || chr(39) || ' saldo conciliado.',
     'extrato_resumo_competencia.saldo_final_declarado', 5, true),

    ('evolucao_mensal', 'Evolucao mensal',
     'Como as entradas e saidas variaram nos meses disponiveis.',
     'lista', 'extrato', 'calculada', null,
     'Apenas competencias com lancamentos efetivados aparecem; sem interpolacao.',
     'v_resultado_bruto por (ano, mes)', 6, true),

    ('itens_sem_classificacao', 'Itens sem classificacao',
     'Lancamentos que ainda nao receberam rubrica confiavel.',
     'numero', 'extrato', 'calculada', 'extrato',
     'A classificacao original da administradora nao e alterada.',
     'contagem de lancamentos sem lancamento_rubrica', 7, true),

    ('pendencias_documentais', 'Pendencias documentais',
     'Documentos esperados que ainda nao chegaram.',
     'lista', 'configuracao do condominio', 'calculada', null,
     'Ausencia de documento complementar nao e' || chr(39) || ' erro; apenas limita a analise.',
     'v_documentos_competencia (status = nao_recebido)', 8, true),

    ('saldos_por_fundo', 'Saldos por fundo',
     'Saldo de cada fundo na administradora.',
     'moeda', 'balancete', 'calculada', 'balancete',
     'Depende do balancete; sem ele nao ha saldo por fundo.',
     'v_saldos_fundos_competencia', 9, false),

    ('composicao_balancete', 'Composicao do balancete',
     'Detalhe de receitas e despesas por categoria.',
     'lista', 'balancete', 'calculada', 'balancete',
     'Sujeito ao gate de granularidade do papel.',
     'v_balancete_composicao', 10, false),

    ('caixa_local', 'Caixa local',
     'Gastos locais documentados e valor a comprovar.',
     'moeda', 'despesas_locais', 'calculada', 'despesas_locais',
     'Depende das despesas do caixa local e da conferencia com o balancete.',
     'v_caixa_local', 11, false),

    ('aplicacoes_financeiras', 'Aplicacoes financeiras',
     'Posicao do dinheiro guardado fora da administradora.',
     'moeda', 'extrato_aplicacao', 'calculada', 'extrato_aplicacao',
     'Instituicao e configuravel por condominio; BTG nao e obrigatorio.',
     'v_saldos_aplicacoes', 12, false),

    ('rendimentos', 'Rendimentos',
     'Rendimento das aplicacoes no periodo.',
     'moeda', 'extrato_aplicacao', 'declarada', 'extrato_aplicacao',
     'Depende do extrato de aplicacoes.',
     'v_saldos_aplicacoes.rendimentos', 13, false),

    ('resgates', 'Resgates',
     'Valores resgatados das aplicacoes no periodo.',
     'moeda', 'extrato_aplicacao', 'declarada', 'extrato_aplicacao',
     'Depende do extrato de aplicacoes.',
     'v_saldos_aplicacoes.resgates', 14, false),

    ('conciliacao_documental', 'Conferencia com documentos',
     'Comparacao entre extrato, balancete, caixa e aplicacoes.',
     'texto', 'extrato + complementares', 'verificada', 'balancete',
     'So e verificada apos reconciliacao com evidencias suficientes.',
     'fn_reconciliar_competencia / v_conciliacao_detalhe', 15, false)
on conflict (codigo) do update set
    nome = excluded.nome,
    descricao_morador = excluded.descricao_morador,
    formato = excluded.formato,
    fonte_documental = excluded.fonte_documental,
    natureza = excluded.natureza,
    documento_resolve = excluded.documento_resolve,
    limitacao = excluded.limitacao,
    regra = excluded.regra,
    ordem = excluded.ordem,
    ativo = excluded.ativo;

-- ----------------------------------------------------------------------------
-- RPC de indicadores da competencia
-- ----------------------------------------------------------------------------
create or replace function public.fn_indicadores_competencia(
    p_competencia_id uuid
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, extensions, pg_temp
as $fn$
declare
    v_cond            uuid;
    v_ano             smallint;
    v_mes             smallint;
    v_estado          text;
    v_compilado_em    timestamptz;
    v_declarado       public.extrato_resumo_competencia%rowtype;
    v_resumo          record;
    v_evolucao        jsonb := '[]'::jsonb;
    v_docs_faltantes  jsonb := '[]'::jsonb;
    v_pendencias      jsonb := '[]'::jsonb;
    v_sem_class_qtd   integer := 0;
    v_sem_class_valor numeric := 0;
    v_indicadores     jsonb := '[]'::jsonb;
    r                 record;
    v_valor           numeric;
    v_serie           jsonb;
    v_lista           jsonb;
    v_disponivel      boolean;
    v_limitacao       text;
    v_atualizado      timestamptz;
begin
    select c.condominio_id, c.ano, c.mes
      into v_cond, v_ano, v_mes
      from public.competencias c
     where c.id = p_competencia_id;

    if v_cond is null or not public.fn_acessa_condominio(v_cond) then
        raise exception 'competencia inexistente ou sem acesso'
            using errcode = '42501';
    end if;

    -- Estado analitico da competencia (calculado a partir de evidencias).
    if not exists (
        select 1 from public.compilacao_competencia
         where condominio_id = v_cond and competencia_id = p_competencia_id
    ) then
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
        v_estado := 'divergencia_esclarecer';
    else
        select coalesce(max(case when status_analise = 'divergencia'
                                 then 'divergencia_esclarecer'
                                 else status_analise end), 'calculado'),
               max(compilado_em)
          into v_estado, v_compilado_em
          from public.compilacao_competencia
         where condominio_id = v_cond and competencia_id = p_competencia_id;
    end if;

    -- Valores DECLARADOS no extrato (podem nao existir).
    select * into v_declarado
      from public.extrato_resumo_competencia
     where condominio_id = v_cond and competencia_id = p_competencia_id
     order by processado_em desc
     limit 1;

    -- Valores CALCULADOS pelo banco (respeitam granularidade do papel).
    select creditos, debitos, resultado, qtd_lancamentos, suprimido
      into v_resumo
      from public.v_resultado_bruto
     where condominio_id = v_cond and ano = v_ano and mes = v_mes
     limit 1;

    select coalesce(jsonb_agg(jsonb_build_object(
               'ano', rb.ano, 'mes', rb.mes,
               'creditos', rb.creditos, 'debitos', rb.debitos,
               'resultado', rb.resultado, 'suprimido', rb.suprimido
           ) order by rb.ano, rb.mes), '[]'::jsonb)
      into v_evolucao
      from public.v_resultado_bruto rb
     where rb.condominio_id = v_cond;

    select coalesce(jsonb_agg(jsonb_build_object(
               'tipo_documento', d.tipo_documento,
               'documento', d.documento_nome,
               'resolve', d.tipo_documento
           ) order by d.ordem, d.tipo_documento), '[]'::jsonb),
           count(*)
      into v_docs_faltantes, v_valor
      from public.v_documentos_competencia d
     where d.condominio_id = v_cond
       and d.competencia_id = p_competencia_id
       and d.status = 'nao_recebido';

    select coalesce(jsonb_agg(jsonb_build_object(
               'titulo', p.titulo, 'descricao', p.descricao,
               'impacto', p.impacto, 'fonte_id', p.fonte_id
           ) order by p.criada_em), '[]'::jsonb)
      into v_pendencias
      from public.pendencias p
     where p.condominio_id = v_cond
       and p.competencia_id = p_competencia_id
       and p.status in ('aberta', 'em_analise');

    select count(*), coalesce(sum(l.valor), 0)
      into v_sem_class_qtd, v_sem_class_valor
      from public.lancamentos l
     where l.condominio_id = v_cond
       and l.competencia_id = p_competencia_id
       and l.status = 'ativo'
       and not exists (
            select 1 from public.lancamento_rubrica lr
             where lr.lancamento_id = l.id
       );

    for r in
        select * from public.indicador_catalogo
         order by ordem, codigo
    loop
        v_valor := null;
        v_serie := null;
        v_lista := null;
        v_disponivel := r.ativo;
        v_limitacao := coalesce(r.limitacao, '');
        v_atualizado := coalesce(v_declarado.processado_em, v_compilado_em);

        case r.codigo
            when 'saldo_inicial' then
                v_valor := v_declarado.saldo_inicial_declarado;
                if v_valor is null then
                    v_disponivel := false;
                    v_limitacao := v_limitacao || ' O extrato nao declarou saldo inicial.';
                end if;
            when 'saldo_final' then
                v_valor := v_declarado.saldo_final_declarado;
                if v_valor is null then
                    v_disponivel := false;
                    v_limitacao := v_limitacao || ' O extrato nao declarou saldo final.';
                end if;
            when 'receitas' then
                v_valor := v_resumo.creditos;
                if v_resumo.suprimido then
                    v_limitacao := v_limitacao ||
                        ' Valor suprimido pela regra de visibilidade do seu papel.';
                end if;
            when 'despesas' then
                v_valor := v_resumo.debitos;
                if v_resumo.suprimido then
                    v_limitacao := v_limitacao ||
                        ' Valor suprimido pela regra de visibilidade do seu papel.';
                end if;
            when 'movimentacao_liquida' then
                if v_resumo.creditos is not null and v_resumo.debitos is not null then
                    v_valor := v_resumo.creditos - v_resumo.debitos;
                end if;
            when 'evolucao_mensal' then
                v_serie := v_evolucao;
                if jsonb_array_length(v_evolucao) = 0 then
                    v_disponivel := false;
                    v_limitacao := v_limitacao || ' Nenhuma competencia com lancamentos efetivados.';
                end if;
            when 'itens_sem_classificacao' then
                v_valor := v_sem_class_qtd::numeric;
                v_lista := jsonb_build_object('valor_total', v_sem_class_valor);
            when 'pendencias_documentais' then
                v_valor := (select count(*) from public.v_documentos_competencia d
                             where d.condominio_id = v_cond
                               and d.competencia_id = p_competencia_id
                               and d.status = 'nao_recebido')::numeric;
                v_lista := v_docs_faltantes;
            else
                -- Indicadores complementares: espaco arquitetural, sem valor.
                v_disponivel := false;
                v_limitacao := v_limitacao || ' Documento complementar ainda nao disponibilizado.';
        end case;

        v_indicadores := v_indicadores || jsonb_build_object(
            'codigo', r.codigo,
            'nome', r.nome,
            'descricao_morador', r.descricao_morador,
            'formato', r.formato,
            'fonte_documental', r.fonte_documental,
            'natureza', r.natureza,
            'estado_analitico', case when v_disponivel then v_estado
                                     else 'pendente_documentacao' end,
            'competencia_id', p_competencia_id,
            'condominio_id', v_cond,
            'competencia_ano', v_ano,
            'competencia_mes', v_mes,
            'valor', v_valor,
            'serie', v_serie,
            'detalhes', v_lista,
            'disponivel', v_disponivel,
            'limitacao', nullif(btrim(v_limitacao), ''),
            'documento_resolve', r.documento_resolve,
            'pendencias', v_pendencias,
            'atualizado_em', v_atualizado,
            'origem', r.regra
        );
    end loop;

    return jsonb_build_object(
        'competencia_id', p_competencia_id,
        'condominio_id', v_cond,
        'ano', v_ano,
        'mes', v_mes,
        'estado_analitico', v_estado,
        'fonte_principal', 'extrato',
        'indicadores', v_indicadores
    );
end;
$fn$;

grant create on schema public to app_owner;
alter function public.fn_indicadores_competencia(uuid) owner to app_owner;
alter table public.indicador_catalogo owner to app_owner;
revoke create on schema public from app_owner;

revoke all on function public.fn_indicadores_competencia(uuid) from public;
revoke all on function public.fn_indicadores_competencia(uuid) from anon;
revoke all on function public.fn_indicadores_competencia(uuid) from authenticated;
grant execute on function public.fn_indicadores_competencia(uuid) to authenticated;
