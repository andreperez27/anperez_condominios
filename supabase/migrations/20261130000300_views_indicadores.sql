-- ============================================================================
-- MIGRATION - E6.7.1-B: INDICADORES COM ORIGEM E RESSALVA
-- ============================================================================
-- v_resultado_liquido: acrescenta colunas que informam se as transferencias
-- internas ja foram identificadas e uma ressalva explicita quando nao foram.
-- O valor operacional continua disponivel, mas deixa de parecer definitivo.
--
-- v_saldos_fundos_competencia: exclui explicitamente a linha 'SALDO FINAL'
-- do ramo TOTAL, que ja e' a soma dos fundos, evitando dupla contagem.
--
-- Nenhuma coluna existente e' removida; grants e policies permanecem.
-- Idempotente: create or replace view.
-- ============================================================================

create or replace view public.v_resultado_liquido
with (security_barrier = true) as
WITH cells AS (
         SELECT l.condominio_id,
            c.ano,
            c.mes,
            count(*) AS qtd_lancamentos,
            COALESCE(sum(l.valor) FILTER (WHERE l.tipo_movimento = 'credito'::tipo_movimento), 0::numeric) AS creditos,
            COALESCE(sum(l.valor) FILTER (WHERE l.tipo_movimento = 'debito'::tipo_movimento), 0::numeric) AS debitos,
            count(DISTINCT l.unidade_id) FILTER (WHERE l.unidade_id IS NOT NULL) AS qtd_unidades
           FROM lancamentos l
             JOIN competencias c ON c.id = l.competencia_id
          WHERE l.status = 'ativo'::status_lancamento AND (l.condominio_id IN ( SELECT fn_condominios_do_usuario.condominio_id
                   FROM fn_condominios_do_usuario() fn_condominios_do_usuario(condominio_id)))
          GROUP BY l.condominio_id, c.ano, c.mes
        ), pol AS (
         SELECT c.condominio_id,
            COALESCE(max(cv.limiar_minimo_unidades), 5) AS limiar
           FROM ( SELECT DISTINCT cells.condominio_id
                   FROM cells) c
             LEFT JOIN ( SELECT cv_1.condominio_id,
                    cv_1.limiar_minimo_unidades
                   FROM config_visibilidade cv_1
                     JOIN LATERAL fn_papeis_do_usuario(cv_1.condominio_id) pu(papel) ON pu.papel = cv_1.papel) cv ON cv.condominio_id = c.condominio_id
          GROUP BY c.condominio_id
        )
 SELECT s.condominio_id,
    s.ano,
    s.mes,
    s.qtd_lancamentos,
        CASE
            WHEN s.qtd_unidades > 0 AND s.qtd_unidades < p.limiar THEN NULL::numeric
            ELSE s.creditos
        END AS creditos,
        CASE
            WHEN s.qtd_unidades > 0 AND s.qtd_unidades < p.limiar THEN NULL::numeric
            ELSE s.debitos
        END AS debitos,
        CASE
            WHEN s.qtd_unidades > 0 AND s.qtd_unidades < p.limiar THEN NULL::numeric
            ELSE s.creditos - s.debitos
        END AS resultado,
        CASE
            WHEN s.qtd_unidades > 0 AND s.qtd_unidades < p.limiar THEN NULL::numeric
            ELSE COALESCE(( SELECT sum(t.valor) AS sum
               FROM transferencias_internas t
                 JOIN competencias ct ON ct.id = t.competencia_id
              WHERE t.condominio_id = s.condominio_id AND ct.ano = s.ano AND ct.mes = s.mes AND t.status = 'sugerida'::status_transferencia), 0::numeric)
        END AS transferencias_pendentes,
        CASE
            WHEN s.qtd_unidades > 0 AND s.qtd_unidades < p.limiar THEN NULL::numeric
            ELSE COALESCE(( SELECT sum(t.valor) AS sum
               FROM transferencias_internas t
                 JOIN competencias ct ON ct.id = t.competencia_id
              WHERE t.condominio_id = s.condominio_id AND ct.ano = s.ano AND ct.mes = s.mes AND t.status = 'confirmada'::status_transferencia), 0::numeric)
        END AS transferencias_confirmadas,
    s.qtd_unidades,
    s.qtd_unidades > 0 AND s.qtd_unidades < p.limiar AS suprimido,
    EXISTS (
        SELECT 1
          FROM public.transferencias_internas t
          JOIN public.competencias ct ON ct.id = t.competencia_id
         WHERE t.condominio_id = s.condominio_id
           AND ct.ano = s.ano AND ct.mes = s.mes
    ) AS transferencias_identificadas,
    CASE
        WHEN NOT EXISTS (
            SELECT 1
              FROM public.transferencias_internas t
              JOIN public.competencias ct ON ct.id = t.competencia_id
             WHERE t.condominio_id = s.condominio_id
               AND ct.ano = s.ano AND ct.mes = s.mes
        )
        THEN 'transferencias internas ainda nao identificadas: '
             || 'resultado operacional sujeito a revisao'::text
        ELSE NULL::text
    END AS ressalva
   FROM cells s
     JOIN pol p ON p.condominio_id = s.condominio_id;;

create or replace view public.v_saldos_fundos_competencia
with (security_barrier = true) as
SELECT s.condominio_id,
    s.ano,
    s.mes,
    c.id AS competencia_id,
    'fundo'::text AS escopo,
    s.fundo_id,
    f.codigo AS fundo_codigo,
    f.nome AS fundo_nome,
    max(s.saldo_anterior) AS saldo_anterior,
    sum(COALESCE(s.creditos, 0::numeric)) AS creditos,
    sum(COALESCE(s.debitos, 0::numeric)) AS debitos,
    max(s.saldo) AS saldo_final
   FROM serie_historica_resumo s
     JOIN fontes_importacao ff ON ff.id = s.fonte_id AND ff.fonte = 'balancete'::fonte_contabil AND ff.status <> 'erro'::status_fonte_arquivo
     JOIN competencias c ON c.condominio_id = s.condominio_id AND c.ano = s.ano AND c.mes = s.mes
     JOIN fundos f ON f.id = s.fundo_id AND f.ativo AND (f.natureza = ANY (ARRAY['principal'::natureza_fundo, 'fundo'::natureza_fundo]))
  WHERE s.bloco = 'conta'::text AND s.fundo_id IS NOT NULL
    AND s.rubrica_alias <> 'SALDO FINAL'::text
    AND (s.condominio_id IN ( SELECT fn_condominios_do_usuario.condominio_id
           FROM fn_condominios_do_usuario() fn_condominios_do_usuario(condominio_id)))
  GROUP BY s.condominio_id, s.ano, s.mes, c.id, s.fundo_id, f.codigo, f.nome
UNION ALL
 SELECT s.condominio_id,
    s.ano,
    s.mes,
    c.id AS competencia_id,
    'total'::text AS escopo,
    NULL::uuid AS fundo_id,
    'TOTAL'::text AS fundo_codigo,
    'Saldo total'::text AS fundo_nome,
    sum(COALESCE(s.saldo_anterior, 0::numeric)) AS saldo_anterior,
    sum(COALESCE(s.creditos, 0::numeric)) AS creditos,
    sum(COALESCE(s.debitos, 0::numeric)) AS debitos,
    sum(COALESCE(s.saldo, 0::numeric)) AS saldo_final
   FROM serie_historica_resumo s
     JOIN fontes_importacao ff ON ff.id = s.fonte_id AND ff.fonte = 'balancete'::fonte_contabil AND ff.status <> 'erro'::status_fonte_arquivo
     JOIN competencias c ON c.condominio_id = s.condominio_id AND c.ano = s.ano AND c.mes = s.mes
     JOIN fundos f ON f.id = s.fundo_id AND f.ativo AND (f.natureza = ANY (ARRAY['principal'::natureza_fundo, 'fundo'::natureza_fundo]))
  WHERE s.bloco = 'conta'::text AND s.fundo_id IS NOT NULL
    AND s.rubrica_alias <> 'SALDO FINAL'::text
    AND (s.condominio_id IN ( SELECT fn_condominios_do_usuario.condominio_id
           FROM fn_condominios_do_usuario() fn_condominios_do_usuario(condominio_id)))
  GROUP BY s.condominio_id, s.ano, s.mes, c.id;;

alter view public.v_resultado_liquido owner to app_owner;
alter view public.v_saldos_fundos_competencia owner to app_owner;
