import { useCallback, useEffect, useMemo, useState } from 'react'
import { lerView, chamarRpc, mensagemDeErro } from '../lib/api.js'
import { agruparPorCompetencia, composicaoDespesas, saldoAcumulado } from '../lib/painel.js'

/* ============================================================================
   usePainel — dados do dashboard (Fase 1.3D: painel com dados REAIS).
   ----------------------------------------------------------------------------
   Decisao de contrato (medida no banco local — ver
   `docs/DIAGNOSTICO_FASE1_3D.md`):

   • Os valores do painel vem de `fn_resumo`, e NAO de
     `v_resumo_competencia_fundo`: a RPC e' a unica que aplica a
     GRANULARIDADE maxima do papel (o leitor so pode ver 'fundo'; o auditor
     ve 'unidade') E o limiar minimo de agregacao. A view nao aplica a
     granularidade — usar ela mostraria ao leitor mais do que o backend
     permite.

   • `fn_resumo` exige `p_competencia_id` UUID. A origem correta do uuid e'
     `v_cobertura_competencias.competencia_id` (carregada pelo contexto de
     sessao). A interface NUNCA converte "AAAA-MM" em uuid.

   • `p_competencia_id = null` devolve TODAS as competencias de uma vez
     (a RPC nao tem filtro de periodo). O front agrupa por `competencia_id` —
     a agregacao por competencia continua sendo a do banco; o front apenas
     organiza o que o banco ja entregou agregado.

   • O saldo ACUMULADO vem de `v_serie_historica`, que tem um gate de
     granularidade: quem so pode ver 'fundo' (o leitor) recebe ZERO linhas.
     Nesse caso o indicador fica vazio — e isso o comportamento correto.

   • Transferencias internas NUNCA sao somadas em receitas/despesas: elas
     aparecem em indicador proprio, com o valor que o banco devolveu.
   ========================================================================== */
export function usePainel(condominioId, competenciaId) {
  const [carregando, setCarregando] = useState(false)
  const [erro, setErro] = useState(null)
  const [dados, setDados] = useState({
    resumo: [],
    resultadoLinhas: [],
    serie: [],
    pendencias: [],
    conciliacoes: [],
    cobertura: [],
  })

  const carregar = useCallback(async () => {
    if (!condominioId) {
      setDados({
        resumo: [],
        resultadoLinhas: [],
        serie: [],
        pendencias: [],
        conciliacoes: [],
        cobertura: [],
      })
      return
    }
    setCarregando(true)
    setErro(null)
    try {
      const [resumoRpc, resultadoLinhas, serie, pendencias, conciliacoes, cobertura] =
        await Promise.all([
          // Agregado do banco, com a granularidade e o limiar do PAPEL.
          chamarRpc('fn_resumo', {
            p_condominio_id: condominioId,
            p_competencia_id: null,
            p_granularidade: 'fundo',
          }),
          lerView(
            'v_resultado_liquido',
            'ano, mes, creditos, debitos, resultado, qtd_lancamentos, qtd_unidades, suprimido, transferencias_pendentes, transferencias_confirmadas',
            { condominioId, limite: 200 },
          ),
          // Gate de granularidade: o leitor recebe 0 linhas.
          // `fundo_id` e `bloco` vem junto porque a serie inclui a linha
          // 'SALDO FINAL' do resumo (que ja e' a soma dos fundos): sem
          // filtrar, o saldo acumulado contaria o total duas vezes.
          lerView(
            'v_serie_historica',
            'ano, mes, saldo, creditos, debitos, fundo_id, bloco',
            { condominioId, limite: 5000 },
          ),
          lerView(
            'v_pendencias_resumo',
            'tipo, gravidade, status, qtd, mais_antiga, mais_recente',
            { condominioId, limite: 100 },
          ),
          lerView(
            'v_conciliacao_detalhe',
            'ano, mes, fundo_id, fundo_nome, status, creditos_extrato, debitos_extrato, creditos_balancete, debitos_balancete, diferenca_creditos, diferenca_debitos, tolerancia_reais, situacao_competencia, pendencias_abertas',
            { condominioId, limite: 1000 },
          ),
          lerView(
            'v_cobertura_competencias',
            'ano, mes, competencia_id, data_inicio, data_fim, fonte, status, observacao',
            { condominioId, limite: 1000 },
          ),
        ])

      setDados({
        resumo: Array.isArray(resumoRpc) ? resumoRpc : [],
        resultadoLinhas: resultadoLinhas || [],
        serie: serie || [],
        pendencias: pendencias || [],
        conciliacoes: conciliacoes || [],
        cobertura: cobertura || [],
      })
    } catch (e) {
      setErro(e.message || mensagemDeErro(e))
    } finally {
      setCarregando(false)
    }
  }, [condominioId])

  useEffect(() => {
    carregar()
  }, [carregar])

  const painel = useMemo(() => {
    const resumo = dados.resumo || []

    // O ano/mes da competencia selecionada vem da COBERTURA (que ja traz o
    // uuid) — nunca de uma conversao de texto.
    const mapaCompetencia = new Map()
    for (const linha of dados.cobertura || []) {
      if (!mapaCompetencia.has(linha.competencia_id)) {
        mapaCompetencia.set(linha.competencia_id, { ano: linha.ano, mes: linha.mes })
      }
    }
    const ativa = mapaCompetencia.get(competenciaId)
    const ano = ativa?.ano ?? null
    const mes = ativa?.mes ?? null

    // --- indicadores do mes (view do banco, com o limiar do papel) ------
    const resultadoLinha =
      (dados.resultadoLinhas || []).find((l) => l.ano === ano && l.mes === mes) || null

    // --- evolucao: uma entrada por competencia -------------------------
    // O eixo do grafico mostra o PERIODO (AAAA-MM): o uuid fica como chave.
    const evolucao = agruparPorCompetencia(resumo).map((e) => {
      const periodo = mapaCompetencia.get(e.competenciaId)
      return {
        ...e,
        competencia: periodo
          ? `${periodo.ano}-${String(periodo.mes).padStart(2, '0')}`
          : null,
      }
    })

    // --- composicao de despesas da competencia --------------------------
    const doMes = resumo.filter((l) => l.competencia_id === competenciaId)
    const composicao = composicaoDespesas(resumo, competenciaId)
    const suprimidoNoMes = doMes.some((l) => l.suprimido)

    // --- saldo acumulado (gate de granularidade da v_serie_historica) ----
    const { saldo, disponivel: saldoDisponivel } = saldoAcumulado(dados.serie || [])

    // --- conciliacoes da competencia ------------------------------------
    const conciliacoesMes = (dados.conciliacoes || []).filter(
      (c) => c.ano === ano && c.mes === mes,
    )

    // --- cobertura por fonte da competencia -----------------------------
    const coberturaMes = (dados.cobertura || []).filter((c) => c.ano === ano && c.mes === mes)

    return {
      ...dados,
      totais: {
        creditos: resultadoLinha?.creditos ?? null,
        debitos: resultadoLinha?.debitos ?? null,
        resultado: resultadoLinha?.resultado ?? null,
        qtdLancamentos: resultadoLinha?.qtd_lancamentos ?? null,
        suprimido: Boolean(resultadoLinha?.suprimido),
        transferenciasPendentes: resultadoLinha?.transferencias_pendentes ?? null,
        transferenciasConfirmadas: resultadoLinha?.transferencias_confirmadas ?? null,
      },
      saldoAcumulado: saldo,
      saldoDisponivel,
      evolucao,
      composicao,
      suprimidoNoMes,
      conciliacoes: conciliacoesMes,
      cobertura: coberturaMes,
    }
  }, [dados, competenciaId])

  return { ...painel, carregando, erro, carregar }
}
