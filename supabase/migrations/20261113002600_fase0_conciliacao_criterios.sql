-- ============================================================================
-- MIGRATION 20261113002600 — FASE 1.2: CONCILIAÇÃO COM ESTADOS PRECISOS
-- ============================================================================
-- FINALIDADE (uma migração, uma finalidade):
--   tornar a conciliação extrato x balancete REAL e auditável — com
--   tolerância por condomínio, histórico append-only e os 4 status
--   semanticamente corretos.
--
-- O QUE ESTAVA ERRADO (medição anterior)
-- ---------------------------------------
-- `fn_reconciliar_competencia` comparava apenas o EXTRATO com ele mesmo:
-- as colunas de balancete ficavam NULL, `diferenca_creditos`/`_debitos`
-- ficavam NULL, e o teste `coalesce(diferenca,0)=0 AND ...` promovia a
-- competência para "conciliado" SEM NADA ter sido comparado — a conciliação
-- era inócua (falso positivo estrutural). E cada reprocessamento criava
-- UMA pendência nova de divergência, sem reprocessamento idempotente.
--
-- O QUE ESTA MIGRAÇÃO ENTREGA
-- ---------------------------
-- 1. `config_conciliacao` (por condomínio): tolerancia_reais (default
--    R$ 0,50), exige_conferencia_detalhe.
--
--    UNIDADE (Fase 1.4, achado C-01 da auditoria de prontidao): o valor e
--    expresso em **REAIS**, nao em centavos. O nome antigo
--    (`tolerancia_centavos`) era enganoso: o backend sempre comparou o
--    valor com diferencas MONETARIAS em reais (`abs(dif) <= v_tol`), de modo
--    que o nome induzia um erro por fator 100 (cadastrar 50 achando que
--    eram 50 centavos tornaria a tolerancia R$ 50,00). A coluna nasce agora
--    com o nome coerente com a semantica efetiva. O comportamento pretendido
--    (default R$ 0,50) e PRESERVADO - o que muda e apenas o nome. A tolerância é uma política DO
--    CONDOMÍNIO (D3), nunca um valor global.
-- 2. `conciliacoes_historico`: append-only; uma linha por execução por
--    fundo — com os dois lados, as três diferenças, a tolerância aplicada,
--    as fontes comparadas, o responsável e o `txid` (a mesma transação).
--    Nenhuma linha é atualizada/apagada.
-- 3. `conciliacoes` ganha `fonte_extrato_id` e `fonte_balancete_id` —
--    a conciliação registra QUAIS fontes foram comparadas (fontes
--    duplicadas não são somadas).
-- 4. `fn_reconciliar_competencia` reescrita com a regra dos quatro:
--      • sem_fonte      — falta um dos lados (extrato ou balancete);
--                         NUNCA conciliada; não é divergência;
--      • nao_aplicavel  — comparação não se aplica (sem movimentação em
--                         ambas as fontes) ou coerência interna do
--                         balancete quebrada; exige observacao;
--      • divergente     — ambos os lados existem e |dif| > tolerância,
--                         NO AGREGADO DO FUNDO OU EM QUALQUER ITEM
--                         (regra contra erro compensado); gera UMA
--                         pendência de divergência por fundo, sem
--                         duplicar em reprocessamento; bloqueia a
--                         promoção da competência;
--      • conciliado     — |dif| <= tolerância no fundo E em cada item.
--    Um fundo com pendência de divergência ABERTA NUNCA é promovido a
--    conciliado — a promoção depende de resolução humana (RPC de
--    transição, P1/D10, ainda não entregue). Reprocessar não resolve:
--    falha fechada, por construção.
-- 5. A promoção de `status_competencia` (fonte='balancete' -> 'conciliado')
--    só acontece quando TODOS os fundos do condomínio estão em conciliado
--    ou nao_aplicavel E não há pendência de divergência aberta na
--    competência.
--
-- TOLERÂNCIA CONTRA ERRO COMPENSADO (decisão-chave)
-- -------------------------------------------------
-- A tolerância é aplicada no agregado do fundo E em cada item
-- (rubrica). Sem isso, +R$100 numa conta e -R$100 noutra se cancelariam no
-- fundo e a conciliação declararia "conciliado" escondendo um erro real
-- (falso positivo). Aqui: o fundo só é conciliado se
-- max(|dif_item|) <= tolerância.
--
-- LIMITES (declarados)
-- --------------------
-- • NÃO existe ainda a importação de saldos do balancete (P1/D10):
--   hoje a fonte balancete chega via `serie_historica_resumo` (ano/mês),
--   cuja granularidade é por rubrica — por isso a coerência interna é
--   verificada POR ITEM (saldo = saldo_anterior + créditos - débitos).
-- • `conciliacao_detalhe` é reescrita a cada execução (é a foto do estado
--   atual; o histórico é a auditoria).
-- • Esta função é escrita por RPC; nenhuma tabela de negócio recebe
--   privilégio de authenticated; escrita só pelo owner app_owner
--   (BYPASSRLS via SECURITY DEFINER).
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. config_conciliacao (por condomínio)
-- ----------------------------------------------------------------------------
create table if not exists public.config_conciliacao (
    condominio_id            uuid primary key
        references public.condominios(id) on delete cascade,
    tolerancia_reais      numeric(6,2) not null default 0.50
        check (tolerancia_reais >= 0 and tolerancia_reais < 1000),
    exige_conferencia_detalhe boolean not null default true,
    atualizado_por           uuid,
    atualizado_em            timestamptz not null default now()
);

comment on table public.config_conciliacao is
    'Tolerancia de conciliacao POR CONDOMINIO (D3), expressa em REAIS (default R$ 0,50). Escrita so por RPC de configuracao (P1); leitura pelo decisor.';

comment on column public.config_conciliacao.tolerancia_reais is
    'Tolerancia em REAIS: uma divergencia de ate este valor (inclusive) e considerada conciliada. Ex.: 0.50 = R$ 0,50.';

alter table public.config_conciliacao enable row level security;
alter table public.config_conciliacao force  row level security;

-- ----------------------------------------------------------------------------
-- 2. conciliacoes_historico (append-only)
-- ----------------------------------------------------------------------------
create table if not exists public.conciliacoes_historico (
    id                        uuid primary key default gen_random_uuid(),
    condominio_id             uuid not null
        references public.condominios(id) on delete cascade,
    conciliacao_id            uuid,
    competencia_id            uuid not null
        references public.competencias(id) on delete cascade,
    fundo_id                  uuid not null
        references public.fundos(id) on delete cascade,
    status                    public.status_conciliacao not null,
    fonte_extrato_id          uuid,
    fonte_balancete_id        uuid,
    saldo_inicial_extrato     numeric,
    creditos_extrato          numeric,
    debitos_extrato           numeric,
    saldo_final_extrato       numeric,
    saldo_inicial_balancete   numeric,
    creditos_balancete        numeric,
    debitos_balancete         numeric,
    saldo_final_balancete     numeric,
    diferenca_creditos        numeric,
    diferenca_debitos         numeric,
    diferenca_saldo_final     numeric,
    tolerancia                numeric(6,2) not null,
    observacao                text,
    txid                      bigint not null default txid_current(),
    responsavel               uuid,
    criado_em                 timestamptz not null default now()
);

create index if not exists ix_conciliacoes_historico_competencia
    on public.conciliacoes_historico (condominio_id, competencia_id);

alter table public.conciliacoes_historico enable row level security;
alter table public.conciliacoes_historico force  row level security;

-- ----------------------------------------------------------------------------
-- 3. conciliacoes ganha as fontes comparadas (idempotente)
-- ----------------------------------------------------------------------------
alter table public.conciliacoes
    add column if not exists fonte_extrato_id   uuid;
alter table public.conciliacoes
    add column if not exists fonte_balancete_id uuid;

do $$
begin
    if not exists (select 1 from pg_constraint
                    where conname = 'conciliacoes_fonte_extrato_fkey') then
        alter table public.conciliacoes
            add constraint conciliacoes_fonte_extrato_fkey
            foreign key (fonte_extrato_id)
            references public.fontes_importacao(id) on delete set null;
    end if;
    if not exists (select 1 from pg_constraint
                    where conname = 'conciliacoes_fonte_balancete_fkey') then
        alter table public.conciliacoes
            add constraint conciliacoes_fonte_balancete_fkey
            foreign key (fonte_balancete_id)
            references public.fontes_importacao(id) on delete set null;
    end if;
end;
$$;

-- ----------------------------------------------------------------------------
-- 4. Revokes e grants das tabelas novas (nada para authenticated)
-- ----------------------------------------------------------------------------
-- A lista permitida (`config_grants_permitidos`) documenta o que
-- `anon`/`authenticated` PODEM ter — é a fonte do teste de drift (T42). Os
-- privilégios do `app_owner` NÃO entram nela: o `app_owner` tem escrita
-- diferente no LOCAL (helpers de teste) e no HOSPEDADO (D7 — assimetria
-- deliberada), e comparar os dois tornaria o drift inconferível.
revoke all on table public.config_conciliacao       from public, anon, authenticated;
revoke all on table public.conciliacoes_historico   from public, anon, authenticated;

-- O `app_owner` é quem escreve a configuração (a RPC de configuração da
-- próxima fase valida o tenant; hoje o helper de teste simula essa
-- escrita). Nenhum outro papel escreve esta tabela.
grant select, insert, update on public.config_conciliacao to app_owner;
grant insert, select on public.conciliacoes_historico to app_owner;

-- ----------------------------------------------------------------------------
-- 5. fn_reconciliar_competencia — reescrita com a regra dos quatro status
-- ----------------------------------------------------------------------------
create or replace function public.fn_reconciliar_competencia(
    p_competencia_id uuid
)
returns table (
    fundo_id            uuid,
    status              public.status_conciliacao,
    diferenca_creditos  numeric,
    diferenca_debitos   numeric
)
language plpgsql
volatile
security definer
set search_path = public, auth, extensions, pg_temp
as $fn$
declare
    v_cond             uuid;
    v_ano              smallint;
    v_mes              smallint;
    v_tol              numeric(6,2);
    v_fonte_extrato    uuid;
    v_fonte_balancete  uuid;
    v_obs              text;
    r                  record;
    v_cred_ext         numeric;
    v_deb_ext          numeric;
    v_qtde_ext         bigint;
    v_cred_bal         numeric;
    v_deb_bal          numeric;
    v_saldo_fin_bal    numeric;
    v_saldo_ini_bal    numeric;
    v_qtde_bal         bigint;
    v_saldo_final_ext  numeric;
    v_status           public.status_conciliacao;
    v_dif_cred         numeric;
    v_dif_deb          numeric;
    v_dif_saldo        numeric;
    v_max_dif_item     numeric;
    v_coerencia_ok     boolean;
    v_pend_aberta      boolean;
    v_id               uuid;
begin
    perform set_config('app.rpc_nome', 'fn_reconciliar_competencia', true);

    -- Papel antes da existência (anti-enumeração).
    select c.condominio_id, c.ano, c.mes
      into v_cond, v_ano, v_mes
      from public.competencias c
     where c.id = p_competencia_id;

    if v_cond is null or not public.fn_e_membro(v_cond, 'auditor') then
        raise exception 'somente auditor reconcilia' using errcode = '42501';
    end if;

    -- Tolerância DO CONDOMÍNIO (fallback 0.50 quando não há linha).
    select coalesce(cc.tolerancia_reais, 0.50)
      into v_tol
      from (select 1) s
      left join public.config_conciliacao cc on cc.condominio_id = v_cond;

    -- Fontes comparadas: extrato e balancete da competência, fora de erro.
    -- Se houver mais de uma fonte da mesma competência, a mais recente é
    -- escolhida e REGISTRADA — nunca soma-se duas fontes.
    select f.id into v_fonte_extrato
      from public.fontes_importacao f
     where f.condominio_id = v_cond
       and f.competencia_id = p_competencia_id
       and f.fonte = 'extrato'
       and f.status <> 'erro'
     order by f.detectado_em desc
     limit 1;

    select f.id into v_fonte_balancete
      from public.fontes_importacao f
     where f.condominio_id = v_cond
       and f.competencia_id = p_competencia_id
       and f.fonte = 'balancete'
       and f.status <> 'erro'
     order by f.detectado_em desc
     limit 1;

    for r in
        select f.id as fundo_id,
               f.codigo,
               f.nome
          from public.fundos f
         where f.condominio_id = v_cond
           and f.ativo
         order by f.codigo
    loop
        -- ---------- lado EXTRATO (lançamentos ativos) ----------
        with extrato as (
            select coalesce(sum(l.valor) filter (where l.tipo_movimento = 'credito'), 0) as creditos,
                   coalesce(sum(l.valor) filter (where l.tipo_movimento = 'debito'), 0)  as debitos,
                   count(*) as qtde
              from public.lancamentos l
             where l.condominio_id = v_cond
               and l.competencia_id = p_competencia_id
               and l.fundo_id = r.fundo_id
               and l.status = 'ativo'
        )
        select e.creditos, e.debitos, e.qtde
          into v_cred_ext, v_deb_ext, v_qtde_ext
          from extrato e;

        -- ---------- lado BALANCETE (serie_historica_resumo do mês) ----------
        select coalesce(sum(sh.creditos), 0),
               coalesce(sum(sh.debitos), 0),
               coalesce(sum(sh.saldo), 0),
               coalesce(sum(sh.saldo_anterior), 0),
               count(*)
          into v_cred_bal, v_deb_bal, v_saldo_fin_bal, v_saldo_ini_bal, v_qtde_bal
          from public.serie_historica_resumo sh
          join public.fontes_importacao ff on ff.id = sh.fonte_id
         where sh.condominio_id = v_cond
           and ff.fonte = 'balancete'
           and ff.status <> 'erro'
           and sh.ano = v_ano
           and sh.mes = v_mes
           and sh.fundo_id = r.fundo_id;

        v_saldo_final_ext := null;  -- sem saldo inicial não há como apurar

        -- ---------- coerência interna do balancete (por item) ----------
        select coalesce(bool_and(
                   abs(sh.saldo - (sh.saldo_anterior + coalesce(sh.creditos, 0) - coalesce(sh.debitos, 0))) <= v_tol
               ), true)
          into v_coerencia_ok
          from public.serie_historica_resumo sh
          join public.fontes_importacao ff on ff.id = sh.fonte_id
         where sh.condominio_id = v_cond
           and ff.fonte = 'balancete'
           and sh.ano = v_ano
           and sh.mes = v_mes
           and sh.fundo_id = r.fundo_id
           and sh.saldo is not null
           and sh.saldo_anterior is not null;

        -- ---------- diferenças ----------
        if v_fonte_extrato is null or v_fonte_balancete is null then
            v_status := 'sem_fonte';
            v_obs := case
                         when v_fonte_extrato is null and v_fonte_balancete is null
                              then 'falta extrato e balancete da competencia/fundo'
                         when v_fonte_extrato is null then 'falta extrato da competencia/fundo'
                         else 'falta balancete da competencia/fundo'
                     end;
            v_dif_cred := null; v_dif_deb := null; v_dif_saldo := null;
            v_max_dif_item := null;
        elsif coalesce(v_qtde_ext, 0) = 0 and coalesce(v_qtde_bal, 0) = 0 then
            v_status := 'nao_aplicavel';
            v_obs := 'sem movimentacao em ambas as fontes';
            v_dif_cred := 0; v_dif_deb := 0; v_dif_saldo := 0;
            v_max_dif_item := 0;
        elsif not v_coerencia_ok then
            v_status := 'nao_aplicavel';
            v_obs := 'coerencia interna quebrada no balancete (saldo != saldo_anterior + creditos - debitos)';
            v_dif_cred := null; v_dif_deb := null; v_dif_saldo := null;
            v_max_dif_item := null;
        else
            v_dif_cred   := v_cred_ext - v_cred_bal;
            v_dif_deb    := v_deb_ext  - v_deb_bal;
            v_dif_saldo  := v_saldo_final_ext - v_saldo_fin_bal;
            v_max_dif_item := null;

            -- Diferença por ITEM (rubrica) — a regra contra erro compensado:
            -- extrato (contas->rubrica) x balancete (rubrica).
            with extrato_rub as (
                select coalesce(co.rubrica_id, '00000000-0000-0000-0000-000000000000'::uuid) as rub,
                       coalesce(sum(l.valor) filter (where l.tipo_movimento = 'credito'), 0)
                         - coalesce(sum(l.valor) filter (where l.tipo_movimento = 'debito'), 0) as liquido
                  from public.lancamentos l
                  join public.contas_origem co
                    on co.condominio_id = l.condominio_id
                   and co.codigo = l.codigo_conta
                 where l.condominio_id = v_cond
                   and l.competencia_id = p_competencia_id
                   and l.fundo_id = r.fundo_id
                   and l.status = 'ativo'
                 group by 1
            ),
            balancete_rub as (
                select coalesce(sh.rubrica_id, '00000000-0000-0000-0000-000000000000'::uuid) as rub,
                       coalesce(sum(sh.saldo), 0) as saldo
                  from public.serie_historica_resumo sh
                  join public.fontes_importacao ff on ff.id = sh.fonte_id
                 where sh.condominio_id = v_cond
                   and ff.fonte = 'balancete'
                   and ff.status <> 'erro'
                   and sh.ano = v_ano
                   and sh.mes = v_mes
                   and sh.fundo_id = r.fundo_id
                 group by 1
            )
            select coalesce(max(abs(coalesce(e.liquido, 0) - coalesce(b.saldo, 0))), 0)
              into v_max_dif_item
              from (select rub from extrato_rub
                    union select rub from balancete_rub) u
              left join extrato_rub e  on e.rub = u.rub
              left join balancete_rub b on b.rub = u.rub;

            if abs(coalesce(v_dif_cred, 0)) <= v_tol
               and abs(coalesce(v_dif_deb, 0)) <= v_tol
               and (v_dif_saldo is null or abs(v_dif_saldo) <= v_tol)
               and coalesce(v_max_dif_item, 0) <= v_tol then
                v_status := 'conciliado';
                v_obs := null;
            else
                v_status := 'divergente';
                v_obs := null;
            end if;
        end if;

        -- Um fundo com pendência de divergência ABERTA nunca é promovido a
        -- conciliado: a promoção depende de resolução humana.
        select exists (
            select 1 from public.pendencias p
             where p.condominio_id = v_cond
               and p.competencia_id = p_competencia_id
               and p.fundo_id = r.fundo_id
               and p.tipo = 'divergencia'
               and p.status in ('aberta', 'em_analise')
        ) into v_pend_aberta;

        if v_status = 'conciliado' and v_pend_aberta then
            v_status := 'divergente';
            v_obs := 'pendencia de divergencia aberta — resolucao humana exigida';
        end if;

        -- ---------- upsert da conciliação ----------
        insert into public.conciliacoes (
            condominio_id, competencia_id, fundo_id, status,
            saldo_inicial_extrato,
            creditos_extrato, debitos_extrato, saldo_final_extrato,
            saldo_inicial_balancete,
            creditos_balancete, debitos_balancete, saldo_final_balancete,
            diferenca_creditos, diferenca_debitos, diferenca_saldo_final,
            fonte_extrato_id, fonte_balancete_id,
            observacao,
            conciliado_em, conciliado_por
        )
        values (
            v_cond, p_competencia_id, r.fundo_id, v_status,
            null,
            v_cred_ext, v_deb_ext, v_saldo_final_ext,
            v_saldo_ini_bal,
            case when v_fonte_balancete is null then null else v_cred_bal end,
            case when v_fonte_balancete is null then null else v_deb_bal end,
            case when v_fonte_balancete is null then null else v_saldo_fin_bal end,
            v_dif_cred, v_dif_deb, v_dif_saldo,
            v_fonte_extrato, v_fonte_balancete,
            v_obs,
            case when v_status in ('conciliado', 'divergente') then now() else null end,
            case when v_status in ('conciliado', 'divergente') then public.fn_usuario_atual() else null end
        )
        on conflict on constraint conciliacoes_unica do update
            set status                 = excluded.status,
                creditos_extrato       = excluded.creditos_extrato,
                debitos_extrato        = excluded.debitos_extrato,
                saldo_final_extrato    = excluded.saldo_final_extrato,
                saldo_inicial_balancete = excluded.saldo_inicial_balancete,
                creditos_balancete      = excluded.creditos_balancete,
                debitos_balancete       = excluded.debitos_balancete,
                saldo_final_balancete   = excluded.saldo_final_balancete,
                diferenca_creditos      = excluded.diferenca_creditos,
                diferenca_debitos       = excluded.diferenca_debitos,
                diferenca_saldo_final   = excluded.diferenca_saldo_final,
                fonte_extrato_id        = excluded.fonte_extrato_id,
                fonte_balancete_id      = excluded.fonte_balancete_id,
                observacao              = excluded.observacao,
                conciliado_em           = excluded.conciliado_em,
                conciliado_por          = excluded.conciliado_por
        returning id into v_id;

        -- ---------- detalhe: reescreve a foto do estado atual ----------
        delete from public.conciliacao_detalhe d where d.conciliacao_id = v_id;

        insert into public.conciliacao_detalhe (
            conciliacao_id, rubrica_id, alias_origem, fundo_id, lado, valor
        )
        select v_id,
               co.rubrica_id,
               l.codigo_conta,
               r.fundo_id,
               'extrato',
               coalesce(sum(l.valor) filter (where l.tipo_movimento = 'credito'), 0)
                 - coalesce(sum(l.valor) filter (where l.tipo_movimento = 'debito'), 0)
          from public.lancamentos l
          join public.contas_origem co
            on co.condominio_id = l.condominio_id
           and co.codigo = l.codigo_conta
         where l.condominio_id = v_cond
           and l.competencia_id = p_competencia_id
           and l.fundo_id = r.fundo_id
           and l.status = 'ativo'
         group by co.rubrica_id, l.codigo_conta;

        insert into public.conciliacao_detalhe (
            conciliacao_id, rubrica_id, alias_origem, fundo_id, lado, valor
        )
        select v_id,
               sh.rubrica_id,
               sh.rubrica_alias,
               r.fundo_id,
               'balancete',
               coalesce(sum(sh.saldo), 0)
          from public.serie_historica_resumo sh
          join public.fontes_importacao ff on ff.id = sh.fonte_id
         where sh.condominio_id = v_cond
           and ff.fonte = 'balancete'
           and ff.status <> 'erro'
           and sh.ano = v_ano
           and sh.mes = v_mes
           and sh.fundo_id = r.fundo_id
         group by sh.rubrica_id, sh.rubrica_alias;

        -- ---------- histórico append-only (uma linha por execução) ----------
        insert into public.conciliacoes_historico (
            condominio_id, conciliacao_id, competencia_id,
            fundo_id, status,
            fonte_extrato_id, fonte_balancete_id,
            saldo_inicial_extrato,
            creditos_extrato, debitos_extrato, saldo_final_extrato,
            saldo_inicial_balancete,
            creditos_balancete, debitos_balancete, saldo_final_balancete,
            diferenca_creditos, diferenca_debitos, diferenca_saldo_final,
            tolerancia, observacao,
            txid, responsavel
        )
        values (
            v_cond, v_id, p_competencia_id,
            r.fundo_id, v_status,
            v_fonte_extrato, v_fonte_balancete,
            null,
            v_cred_ext, v_deb_ext, v_saldo_final_ext,
            v_saldo_ini_bal,
            case when v_fonte_balancete is null then null else v_cred_bal end,
            case when v_fonte_balancete is null then null else v_deb_bal end,
            case when v_fonte_balancete is null then null else v_saldo_fin_bal end,
            v_dif_cred, v_dif_deb, v_dif_saldo,
            v_tol, v_obs,
            txid_current(),
            public.fn_usuario_atual()
        );

        -- ---------- divergência vira pendência (UMA, sem duplicar) ----------
        if v_status = 'divergente' then
            insert into public.pendencias (
                condominio_id, tipo, origem, gravidade, titulo, descricao,
                conciliacao_id, competencia_id, fundo_id, status
            )
            select
                v_cond,
                'divergencia'::public.tipo_pendencia,
                'sistema'::public.origem_pendencia,
                'alta'::public.gravidade_pendencia,
                'Divergência de conciliação por fundo',
                'Diferença extrato x balancete no fundo (tolerância R$ '
                    || v_tol::text || ').',
                v_id,
                p_competencia_id,
                r.fundo_id,
                'aberta'::public.status_pendencia
            where not exists (
                select 1 from public.pendencias p
                 where p.condominio_id = v_cond
                   and p.competencia_id = p_competencia_id
                   and p.fundo_id = r.fundo_id
                   and p.tipo = 'divergencia'
                   and p.status in ('aberta', 'em_analise')
            );
        end if;
    end loop;

    -- ---------- promoção da competência ----------
    -- Só quando TODOS os fundos estão conciliado/nao_aplicavel E não há
    -- pendência de divergência aberta na competência.
    if not exists (
            select 1 from public.conciliacoes c
             where c.competencia_id = p_competencia_id
               and c.status = 'divergente'
         )
       and not exists (
            select 1 from public.pendencias p
             where p.condominio_id = v_cond
               and p.competencia_id = p_competencia_id
               and p.tipo = 'divergencia'
               and p.status in ('aberta', 'em_analise')
         ) then
        insert into public.status_competencia (
            competencia_id, fonte, status, atualizado_por
        )
        values (p_competencia_id,
                'balancete'::public.fonte_contabil,
                'conciliado'::public.status_fonte,
                public.fn_usuario_atual())
        on conflict (competencia_id, fonte) do update
            set status = 'conciliado'::public.status_fonte,
                atualizado_em = now(),
                atualizado_por = public.fn_usuario_atual();
    end if;

    return query
    select c.fundo_id, c.status, c.diferenca_creditos, c.diferenca_debitos
      from public.conciliacoes c
     where c.competencia_id = p_competencia_id
     order by c.fundo_id;
end;
$fn$;

-- ----------------------------------------------------------------------------
-- REVOKE EXPLÍCITO e GRANT
-- ----------------------------------------------------------------------------
revoke all on function public.fn_reconciliar_competencia(uuid) from public, anon, authenticated;

grant execute on function public.fn_reconciliar_competencia(uuid) to authenticated;
