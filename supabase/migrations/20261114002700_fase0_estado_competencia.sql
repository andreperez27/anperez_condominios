-- ============================================================================
-- MIGRATION 20261113002700 — FASE 1.3: ESTADO DA COMPETENCIA E TRANSICAO
--                   DE PENDENCIA
-- ============================================================================
-- FINALIDADE (uma migration, uma finalidade):
--   (a) corrigir a maquina de estados de `status_competencia` — uma
--       competencia que Sofre divergencia NAO pode continuar marcada como
--       'conciliado';
--   (b) dar ao AUDITOR a transicao de uma pendencia (resolucao humana),
--       com registro na trilha de auditoria e SEM promover competencia;
--   (c) criar `v_conciliacao_detalhe` com as fontes comparadas, a tolerancia
--       aplicada, a situacao da competencia e as pendencias relacionadas.
--       (A view `v_conciliacao` NAO pode ser alterada: a migration 01800,
--       ja aplicada no hospedado, a recria com `create or replace` e uma
--       view nao pode perder colunas.)
--
-- ACHADO F-03 (medido no Gate A, 14/11/2026)
-- -------------------------------------------
-- `fn_reconciliar_competencia` (migration 02600) só PROMOVIA: uma vez
-- marcada como 'conciliado', a competencia mantinha o status mesmo depois de
-- uma nova reconciliacao encontrar divergencia (cenario E2 do ensaio: fundo
-- 'divergente' com `status_competencia` ainda em 'conciliado').
--
-- MAQUINA DE ESTADOS (fonte 'balancete')
-- -------------------------------------
--   sem_fonte  -> nao ha fonte de balancete para comparar
--   importado  -> ha fonte valida, mas a competencia ainda nao esta conciliada
--                  (divergencia em aberto, ou algum fundo sem fonte)
--   conciliado -> TODOS os fundos em conciliado/nao_aplicavel, nenhuma
--                  pendencia de divergencia aberta e fonte valida
--
-- REQUISITOS ATENDIDOS
-- ---------------------
-- 1. Divergencia retira a competencia do estado 'conciliado'      -> rebaixa
-- 2. Com fonte valida o estado e 'importado' (nao conciliado)   -> ok
-- 3. 'sem_fonte' so significa ausencia de fonte                  -> ok
-- 4. Pendencia aberta bloqueia a promocao                        -> ok
-- 5. A resolucao humana permite nova avaliacao                  -> RPC nova
-- 6. Resolver pendencia NAO promove automaticamente               -> ok
-- 7. Historico append-only (conciliacoes_historico)              -> preservado
-- 8. Reprocessamento nao duplica pendencias                      -> preservado
-- 9. A tolerancia configurada e preservada                        -> preservado
-- 10. Erro compensado (item > fundo) continua impedido            -> preservado
-- 11. Erro de processamento nao gera falso 'conciliado'           -> transacional
-- 12. Toda operacao e transacional                               -> ok
--
-- O QUE NAO MUDA
-- ---------------
-- • o corpo da conciliation (os 4 status, a tolerancia por condominio, a
--   regra de erro compensado, o historico append-only) — a correcao e
--   APENAS no bloco final, que passou a gravar o estado da competencia;
-- • a `fn_reconciliar_competencia` continua sendo executada pelo auditor e
--   continua sendo a unica a gravar `conciliacoes`/`conciliacoes_historico`.
-- ============================================================================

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
    -- Fase 1.3 (F-03): maquina de estados da competencia
    v_estado_final     public.status_fonte;
    v_observacao_final text;
    v_qtd_fundos       int;
    v_qtd_ok           int;
    v_tem_divergencia  boolean;
    v_tem_pendencia    boolean;
    v_tem_fonte        boolean;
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

    -- ---------- estado da competencia (maquina de estados) ----------
    -- Fase 1.3, achado F-03: a competencia NUNCA pode ficar marcada como
    -- 'conciliado' enquanto houver divergencia (de fundo ou de pendencia
    -- aberta). Regras:
    --   • 'conciliado'  -> todos os fundos em conciliado/nao_aplicavel E
    --                     nenhuma pendencia de divergencia aberta E ha fonte;
    --   • 'importado'   -> ha fonte valida, mas ainda nao esta conciliada
    --                     (divergencia em aberto OU algum fundo sem fonte);
    --   • 'sem_fonte'   -> nao ha fonte de balancete para comparar.
    -- A transicao de pendencia (fn_transicionar_pendencia) NAO promove nada:
    -- a promocao e reavaliada na proxima reconciliacao.
    select count(*)::int
      into v_qtd_fundos
      from public.conciliacoes c
     where c.competencia_id = p_competencia_id;

    select count(*)::int
      into v_qtd_ok
      from public.conciliacoes c
     where c.competencia_id = p_competencia_id
       and c.status in ('conciliado', 'nao_aplicavel');

    select exists (
            select 1 from public.conciliacoes c
             where c.competencia_id = p_competencia_id
               and c.status = 'divergente')
      into v_tem_divergencia;

    select exists (
            select 1 from public.pendencias p
             where p.condominio_id = v_cond
               and p.competencia_id = p_competencia_id
               and p.tipo = 'divergencia'
               and p.status in ('aberta', 'em_analise'))
      into v_tem_pendencia;

    v_tem_fonte := (v_fonte_balancete is not null);

    if v_tem_divergencia or v_tem_pendencia then
        v_estado_final := case when v_tem_fonte
                                then 'importado'::public.status_fonte
                                else 'sem_fonte'::public.status_fonte end;
        v_observacao_final := case
            when v_tem_divergencia then 'divergencia de conciliacao em aberto'
            when v_tem_pendencia  then 'pendencia de divergencia em aberto'
            else null end;
    elsif v_qtd_fundos > 0
          and v_qtd_ok = v_qtd_fundos
          and v_tem_fonte then
        v_estado_final := 'conciliado'::public.status_fonte;
        v_observacao_final := null;
    else
        v_estado_final := case when v_tem_fonte
                                then 'importado'::public.status_fonte
                                else 'sem_fonte'::public.status_fonte end;
        v_observacao_final := null;
    end if;

    insert into public.status_competencia (
        competencia_id, fonte, status, observacao, atualizado_por
    )
    values (p_competencia_id,
            'balancete'::public.fonte_contabil,
            v_estado_final,
            v_observacao_final,
            public.fn_usuario_atual())
    on conflict (competencia_id, fonte) do update
        set status = excluded.status,
            observacao = excluded.observacao,
            atualizado_em = now(),
            atualizado_por = public.fn_usuario_atual();

    return query
    select c.fundo_id, c.status, c.diferenca_creditos, c.diferenca_debitos
      from public.conciliacoes c
     where c.competencia_id = p_competencia_id
     order by c.fundo_id;
end;
$fn$;

-- ============================================================================
-- fn_transicionar_pendencia — resolucao humana da pendencia (auditor)
-- ============================================================================
-- Somente o AUDITOR do condominio da propria pendencia transiciona.
-- Estados aceitos: 'em_analise', 'resolvida', 'ignorada'.
-- • O token em claro nunca e' gravado; o historico fica em `auditoria_log`.
-- • TRANSICIONAR NAO PROMOVE COMPETENCIA: a reavaliacao acontece na
--   proxima `fn_reconciliar_competencia` (e so entao a competencia pode
--   voltar a 'conciliado').
-- • Erro 42501 tanto para pendencia inexistente quanto para pendencia de
--   outro condominio (o chamador nao consegue nem saber que ela existe).
-- ============================================================================
create or replace function public.fn_transicionar_pendencia(
    p_pendencia_id uuid,
    p_status        public.status_pendencia,
    p_resolucao     text default null
)
returns void
language plpgsql
volatile
security definer
set search_path = public, auth, extensions, pg_temp
as $fn$
declare
    v_cond        uuid;
    v_status_atual public.status_pendencia;
    v_tipo        public.tipo_pendencia;
begin
    perform set_config('app.rpc_nome', 'fn_transicionar_pendencia', true);

    -- Identidade e vinculo: o papel e avaliado no condominio da pendencia.
    select p.condominio_id, p.status, p.tipo
      into v_cond, v_status_atual, v_tipo
      from public.pendencias p
     where p.id = p_pendencia_id;

    if v_cond is null or not public.fn_e_membro(v_cond, 'auditor') then
        raise exception 'somente auditor transiciona pendencia'
            using errcode = '42501';
    end if;

    -- Destino valido.
    if p_status not in ('em_analise', 'resolvida', 'ignorada') then
        raise exception 'transicao de status invalida'
            using errcode = '42501';
    end if;

    -- So transiciona pendencia ainda em aberto.
    if v_status_atual not in ('aberta', 'em_analise') then
        raise exception 'pendencia nao esta em aberto'
            using errcode = '42501';
    end if;

    update public.pendencias
       set status = p_status,
           resolucao = coalesce(p_resolucao, resolucao),
           resolvida_em = case when p_status in ('resolvida', 'ignorada')
                               then now() else null end,
           resolvida_por = case when p_status in ('resolvida', 'ignorada')
                               then public.fn_usuario_atual() else null end
     where id = p_pendencia_id
       and condominio_id = v_cond;

    -- Trilha semantica da transicao (camada 2 da auditoria hibrida).
    insert into public.auditoria_log (
        condominio_id, entidade, entidade_id, acao, antes, depois, usuario_id
    )
    values (
        v_cond, 'pendencia', p_pendencia_id::text, 'transicionar',
        jsonb_build_object('status', v_status_atual, 'tipo', v_tipo),
        jsonb_build_object('status', p_status, 'resolucao', p_resolucao),
        public.fn_usuario_atual()
    );
end;
$fn$;

-- A funcao foi RECRIADA aqui: o revoke explicito e obrigatorio na propria
-- migration (regra do auditor estatico).
revoke all on function public.fn_reconciliar_competencia(uuid) from public, anon, authenticated;
grant execute on function public.fn_reconciliar_competencia(uuid) to authenticated;

revoke all on function public.fn_transicionar_pendencia(uuid, public.status_pendencia, text) from public, anon, authenticated;

grant execute on function public.fn_transicionar_pendencia(uuid, public.status_pendencia, text) to authenticated;

-- D5 + N9: a funcao nasce com o owner do papel que a executa (app_owner),
-- nao com o dono da migration. O `CREATE` no schema e concedido e REVOGADO
-- na MESMA transacao (a concessao permanente fica no bootstrap, e o bootstrap
-- remoto ja nao concede `create` — ver F-01).
grant create on schema public to app_owner;

alter function public.fn_transicionar_pendencia(uuid, public.status_pendencia, text) owner to app_owner;

revoke create on schema public from app_owner;

-- ============================================================================
-- v_conciliacao — fontes comparadas, tolerancia, situacao e pendencias
-- ============================================================================
-- Colunas NOVAS (as existentes, com a mesma ordem e tipo, sao preservadas):
--   fonte_extrato_id / fonte_balancete_id : as fontes efetivamente comparadas
--   tolerancia_reais                  : a tolerancia aplicada (por condominio)
--   situacao_competencia                 : o estado da competencia na fonte balancete
--   pendencias_abertas                   : pendencias de divergencia em aberto do fundo
-- A observacao continua restrita ao papel nominal (decisao do backend).
-- ============================================================================
create or replace view public.v_conciliacao_detalhe
with (security_barrier = true) as
select
    cc.condominio_id,
    c.ano,
    c.mes,
    cc.fundo_id,
    f.nome                                          as fundo_nome,
    cc.status,
    cc.creditos_extrato,
    cc.debitos_extrato,
    cc.creditos_balancete,
    cc.debitos_balancete,
    cc.diferenca_creditos,
    cc.diferenca_debitos,
    cc.diferenca_saldo_final,
    case when public.fn_e_membro(cc.condominio_id, 'auditor')
          or public.fn_e_membro(cc.condominio_id, 'sindico')
          or public.fn_e_membro(cc.condominio_id, 'conselho_fiscal')
         then cc.observacao
    end                                             as observacao,
    cc.fonte_extrato_id,
    cc.fonte_balancete_id,
    coalesce(cfg.tolerancia_reais, 0.50)        as tolerancia_reais,
    sc.status                                       as situacao_competencia,
    (select count(*)::int
       from public.pendencias p
      where p.condominio_id = cc.condominio_id
        and p.competencia_id = cc.competencia_id
        and p.fundo_id = cc.fundo_id
        and p.tipo = 'divergencia'
        and p.status in ('aberta', 'em_analise')) as pendencias_abertas
from public.conciliacoes cc
join public.competencias c on c.id = cc.competencia_id
join public.fundos f       on f.id = cc.fundo_id
left join public.config_conciliacao cfg on cfg.condominio_id = cc.condominio_id
left join public.status_competencia sc
       on sc.competencia_id = cc.competencia_id
      and sc.fonte = 'balancete'
where cc.condominio_id in (select condominio_id from public.fn_condominios_do_usuario());

revoke all on public.v_conciliacao_detalhe from public, anon, authenticated;

grant select on public.v_conciliacao_detalhe to authenticated;

-- A lista permitida (fonte do drift T42) acompanha o grant novo.
insert into public.config_grants_permitidos (
    schema_nome, objeto_nome, papel, privilegios, justificativa
)
values ('public', 'v_conciliacao_detalhe', 'authenticated', 'SELECT',
        'Conciliacao por fundo com as fontes comparadas, a tolerancia aplicada, a situacao da competencia e as pendencias relacionadas.')
on conflict (schema_nome, objeto_nome, papel, privilegios) do nothing;
