-- ============================================================================
-- FASE 0 — O HISTORICO DO BTG e a regra do SALDO REPETIDO
-- ============================================================================
-- A posicao da conta de investimento (BTG) passa a ter tres origens:
--
--   * 'extrato'            — o PDF do BTG lido pelo importador (o padrao);
--   * 'planilha_historica' — a carga da planilha controle do app antigo
--                            (04/2024 a 08/2026), onde o significado das
--                            colunas mudou no tempo;
--   * 'repetido'           — a linha que o consolidador mensal gera quando o
--                            mes nao tem extrato (a partir de 2026-11): o
--                            saldo da ultima competencia com dado real. A
--                            view v_saldos_aplicacoes IGNORA linhas com essa
--                            origem — a repeticao e' SEMPRE computada por ela,
--                            nunca contada como dado real.
--
-- Alem disso:
--
--   * celulas VAZIAS da planilha historica viram NULL (dado desconhecido),
--     nunca zero inventado — aportes, resgates e rendimentos passam a aceitar
--     NULL;
--   * quando a planilha traz o movimento SEM a composicao (aporte ou resgate),
--     o valor fica em movimentacao_liquida e aportes/resgates ficam NULL;
--   * o rendimento pode ser NEGATIVO (a perda do fundo e' fato contabil
--     real — ex.: 04/2025, -422,49);
--   * data_ultima_atualizacao: a data do dado que gerou a posicao (o fim do
--     periodo do extrato, ou o ultimo dia da competencia no historico);
--   * a equacao da aplicacao aceita as tres formas (com composicao, com
--     movimentacao liquida, sem movimento).
-- ============================================================================

alter table public.aplicacao_financeira_competencia
    add column if not exists movimentacao_liquida numeric(14, 2);

alter table public.aplicacao_financeira_competencia
    add column if not exists origem text not null default 'extrato';

alter table public.aplicacao_financeira_competencia
    add column if not exists data_ultima_atualizacao date;

-- o dominio da origem (idempotente)
do $$
begin
    alter table public.aplicacao_financeira_competencia
        add constraint aplicacao_financeira_origem_ck
        check (origem in ('extrato', 'planilha_historica', 'repetido'));
exception
    when duplicate_object then null;
end $$;

-- celulas vazias = dado desconhecido (NULL), nunca zero inventado
alter table public.aplicacao_financeira_competencia
    alter column aportes drop not null;
alter table public.aplicacao_financeira_competencia
    alter column resgates drop not null;
alter table public.aplicacao_financeira_competencia
    alter column rendimentos drop not null;

-- o rendimento pode ser negativo (a perda do fundo e' um fato contabil real)
alter table public.aplicacao_financeira_competencia
    drop constraint if exists aplicacao_financeira_competencia_rendimentos_check;

-- A equacao da aplicacao, nas tres formas que o dado pode vir:
--   1. composicao conhecida (MESMO PARCIAL: um dos componentes confirmado
--      e o outro desconhecido e verificado como zero — se houvesse
--      resgate desconhecido a equacao NAO fecharia e a linha seria
--      recusada, para ir a auditoria):
--                              saldo = anterior + aportes + rendimentos
--                                      - resgates - impostos
--   2. mov. liquida:          saldo = anterior + movimentacao_liquida
--                             + rendimentos - impostos
--   3. sem movimento:         saldo = anterior + rendimentos - impostos
alter table public.aplicacao_financeira_competencia
    drop constraint if exists aplicacao_financeira_equacao;
alter table public.aplicacao_financeira_competencia
    add constraint aplicacao_financeira_equacao check (
        case
            when aportes is not null or resgates is not null then
                saldo_final = saldo_anterior
                    + coalesce(aportes, 0)
                    + coalesce(rendimentos, 0)
                    - coalesce(resgates, 0)
                    - coalesce(impostos_tarifas, 0)
            when movimentacao_liquida is not null then
                saldo_final = saldo_anterior
                    + coalesce(movimentacao_liquida, 0)
                    + coalesce(rendimentos, 0)
                    - coalesce(impostos_tarifas, 0)
            else
                saldo_final = saldo_anterior
                    + coalesce(rendimentos, 0)
                    - coalesce(impostos_tarifas, 0)
        end
    );

-- ============================================================================
-- A view v_saldos_aplicacoes, estendida:
--
--   * IGNORA linhas com origem 'repetido' (a repeticao e' computada por ela,
--     nunca contada como dado real);
--   * expoe a origem da posicao e a DATA DA ULTIMA ATUALIZACAO (a data do
--     dado que gerou a posicao; sem a coluna, o ultimo dia do mes da
--     competencia da posicao);
--   * o saldo do mes (saldo_atual) so entra quando a posicao E' do mes.
-- ============================================================================

create or replace view public.v_saldos_aplicacoes
with (security_barrier = true) as
with aplicacoes as (
    select f.id,
           f.condominio_id,
           f.codigo,
           f.nome,
           f.fundo_origem_id
      from public.fundos f
     where f.natureza = 'aplicacao_financeira'::natureza_fundo
       and f.ativo
       and f.condominio_id in (select condominio_id from public.fn_condominios_do_usuario())
),
posicoes as (
    select ac.aplicacao_id,
           ac.condominio_id,
           ac.competencia_id,
           ac.saldo_anterior,
           ac.aportes,
           ac.rendimentos,
           ac.resgates,
           ac.impostos_tarifas,
           ac.movimentacao_liquida,
           ac.origem,
           ac.saldo_final,
           ac.fonte_id,
           ac.data_ultima_atualizacao,
           c_1.ano,
           c_1.mes
      from public.aplicacao_financeira_competencia ac
      join public.competencias c_1 on c_1.id = ac.competencia_id
     where ac.condominio_id in (select condominio_id from public.fn_condominios_do_usuario())
       -- a linha repetida nunca conta como dado real: a repeticao e'
       -- computada abaixo (o saldo da ultima competencia com dado real)
       and ac.origem <> 'repetido'
),
ultima as (
    select distinct on (c_1.condominio_id, c_1.id, p.aplicacao_id)
           c_1.condominio_id,
           c_1.id as competencia_id,
           p.aplicacao_id,
           p.saldo_final,
           p.saldo_anterior,
           p.aportes,
           p.rendimentos,
           p.resgates,
           p.impostos_tarifas,
           p.movimentacao_liquida,
           p.origem,
           p.fonte_id,
           p.data_ultima_atualizacao,
           p.ano,
           p.mes
      from public.competencias c_1
      join posicoes p
        on p.condominio_id = c_1.condominio_id
       and (p.ano < c_1.ano or (p.ano = c_1.ano and p.mes <= c_1.mes))
     where c_1.condominio_id in (select condominio_id from public.fn_condominios_do_usuario())
     order by c_1.condominio_id, c_1.id, p.aplicacao_id, p.ano desc, p.mes desc
)
select a.condominio_id,
       c.id as competencia_id,
       c.ano,
       c.mes,
       a.id as aplicacao_id,
       a.codigo as aplicacao_codigo,
       a.nome as aplicacao_nome,
       a.fundo_origem_id,
       case when u.ano = c.ano and u.mes = c.mes then u.saldo_final end as saldo_atual,
       u.saldo_final as saldo_ultima_posicao,
       u.ano as competencia_posicao_ano,
       u.mes as competencia_posicao_mes,
       u.saldo_final is not null and (u.ano <> c.ano or u.mes <> c.mes) as desatualizada,
       case
           when u.saldo_final is null then null::integer
           else (extract(year from age(make_date(c.ano::int, c.mes::int, 1), make_date(u.ano::int, u.mes::int, 1)))::int * 12
                 + extract(month from age(make_date(c.ano::int, c.mes::int, 1), make_date(u.ano::int, u.mes::int, 1)))::int)
       end as meses_atraso,
       u.saldo_anterior,
       u.aportes,
       u.rendimentos,
       u.resgates,
       u.impostos_tarifas,
       u.movimentacao_liquida,
       u.origem as posicao_origem,
       coalesce(u.data_ultima_atualizacao,
                (make_date(u.ano, u.mes, 1) + interval '1 month - 1 day')::date)
           as data_ultima_atualizacao
  from public.competencias c
  join aplicacoes a on a.condominio_id = c.condominio_id
  left join ultima u
    on u.condominio_id = c.condominio_id
   and u.competencia_id = c.id
   and u.aplicacao_id = a.id
 where c.condominio_id in (select condominio_id from public.fn_condominios_do_usuario());

-- O `create or replace` PRESERVA os grants da view, mas a regra do repositorio
-- exige o revoke explicito NA PROPRIA migration (a auditoria estatica confere).
-- A entrada em `config_grants_permitidos` ja existe (a migration da Etapa C).
revoke all on public.v_saldos_aplicacoes from public, anon, authenticated;

grant select on public.v_saldos_aplicacoes to authenticated;
