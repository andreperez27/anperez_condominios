import { useCallback, useEffect, useMemo, useState } from 'react'
import { lerView, chamarRpc, mensagemDeErro } from '../lib/api.js'
import {
  agruparPorCompetencia,
  composicaoDespesas,
  saldoAcumulado,
  saldosDaCompetencia,
  aplicacoesDaCompetencia,
  saldoTotalDoMes,
  totalDoFundo,
  variacaoDoMes,
  despesasPorCategoria,
  evolucaoDoSaldo,
  caixaLocalDoMes,
} from '../lib/painel.js'
import { useAtualizacaoFluxo } from '../lib/atualizacaoFluxo.js'

/* ============================================================================
   usePainel — dados do dashboard (Fase 1.3D + Etapa C).
   ----------------------------------------------------------------------------
   Decisao de contrato (medida no banco local — ver
   `docs/DIAGNOSTICO_FASE1_3D.md`):

   • Os valores do painel vem do BANCO, com o limiar/granularidade do PAPEL.
     A interface nao recalcula agregado: ela agrupa o que o banco entregou.

   • ETAPA C: o dashboard passou a ler TRES superficies novas:
       - `v_saldos_fundos_competencia` (o saldo por fundo, lado balancete,
         das contas na administradora) — e a linha `escopo='total'`, que e' a SOMA dos
         5 fundos (a linha 'SALDO FINAL' do balancete nunca e' somada com
         eles: serve de comparacao);
       - `v_saldos_aplicacoes` (o dinheiro de um recurso guardado FORA da
         administradora, na conta de investimento administrada pelo sindico): a
         posicao desatualizada (extrato do mes nao chegou) NUNCA entra
         como saldo do mes — aparece separada, com alerta;
       - `v_caixa_local` (a conta de despesas locais: o "a comprovar").

   • A COMPOSICAO por categoria (`v_balancete_composicao`) tem GATE DE
     GRANULARIDADE: o leitor (granularidade 'fundo') recebe ZERO linhas. O
     gate e' perguntado ao BANCO (a RPC `fn_resumo` com granularidade
     'rubrica' recusa para quem nao pode) — o front nao adivinha pelo papel.

   • O saldo ACUMULADO vem de `v_serie_historica`, que tem um gate de
     granularidade: quem so pode ver 'fundo' (o leitor) recebe ZERO linhas.
     Nesse caso o indicador fica vazio — e isso o comportamento correto.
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
    saldos: [],
    aplicacoes: [],
    caixaLocal: [],
    composicao: [],
    documentos: [],
    lancamentos: [],
    acessoRubricas: false,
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
        saldos: [],
        aplicacoes: [],
        caixaLocal: [],
        composicao: [],
        documentos: [],
        acessoRubricas: false,
      })
      return
    }
    setCarregando(true)
    setErro(null)
    try {
      const [
        resumoRpc,
        resultadoLinhas,
        serie,
        pendencias,
        conciliacoes,
        cobertura,
        saldos,
        aplicacoes,
        caixaLocal,
        composicao,
        documentos,
        lancamentos,
      ] = await Promise.all([
        // Agregado do banco, com a granularidade e o limiar do PAPEL.
        chamarRpc('fn_resumo', {
          p_condominio_id: condominioId,
          p_competencia_id: null,
          p_granularidade: 'fundo',
        }),
        lerView(
          'v_resultado_liquido',
          'ano, mes, creditos, debitos, resultado, qtd_lancamentos, qtd_unidades, suprimido, transferencias_pendentes, transferencias_confirmadas, transferencias_identificadas, ressalva',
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
        // ETAPA C: saldo por fundo (o lado balancete das contas da administradora).
        lerView(
          'v_saldos_fundos_competencia',
          'ano, mes, competencia_id, escopo, fundo_id, fundo_codigo, fundo_nome, saldo_anterior, creditos, debitos, saldo_final',
          { condominioId, limite: 2000 },
        ),
        // ETAPA C: as aplicacoes financeiras (fora da administradora). A
        // ETAPA 36 acrescenta a origem da posicao (extrato, historico ou
        // repetido), a DATA da ultima atualizacao e o movimento liquido.
        lerView(
          'v_saldos_aplicacoes',
          'ano, mes, competencia_id, aplicacao_id, aplicacao_codigo, aplicacao_nome, fundo_origem_id, saldo_atual, saldo_ultima_posicao, competencia_posicao_ano, competencia_posicao_mes, desatualizada, meses_atraso, saldo_anterior, aportes, rendimentos, resgates, impostos_tarifas, movimentacao_liquida, posicao_origem, data_ultima_atualizacao',
          { condominioId, limite: 2000 },
        ),
        // ETAPA C: a conta de despesas locais ("a comprovar").
        lerView(
          'v_caixa_local',
          'ano, mes, competencia_id, saldo_anterior, creditos_remessas, debitos_despesas, saldo_final, saldo_balancete, a_comprovar, data_adiantamento_aberto_mais_antigo, idade_adiantamento_dias, idade_adiantamento_meses',
          { condominioId, limite: 1000 },
        ),
        // ETAPA C: a composicao por categoria (so para quem passa no gate).
        lerView(
          'v_balancete_composicao',
          'ano, mes, competencia_id, secao, categoria, rubrica_id, natureza, valor, fundo_id',
          { condominioId, limite: 5000 },
        ),
        // ETAPA C: o checklist dos documentos por competencia.
        lerView(
          'v_documentos_competencia',
          'ano, mes, competencia_id, data_inicio, data_fim, tipo_documento, documento_nome, ordem, pendencia_auditor, status, data_recebimento, origem_arquivo',
          { condominioId, limite: 2000 },
        ),
        // ETAPA C: detalhe por lancamento. A view nao depende de classificacao
        // nem de mapeamento: os indicadores vem como colunas derivadas.
        lerView(
          'v_lancamentos_com_documentos',
          'lancamento_id, competencia_id, codigo_conta, descricao_conta, historico, valor, tipo_movimento, situacao_documento, classificacao_pendente, conta_mapeada',
          { condominioId, limite: 5000 },
        ),
      ])

      // O GATE das categorias e' perguntado ao BANCO: a RPC `fn_resumo` so
      // aceita a granularidade 'rubrica' para quem tem o direito. Se ela
      // recusa, o papel nao enxerga a composicao por categoria.
      let acessoRubricas = false
      try {
        await chamarRpc('fn_resumo', {
          p_condominio_id: condominioId,
          p_competencia_id: null,
          p_granularidade: 'rubrica',
        })
        acessoRubricas = true
      } catch {
        acessoRubricas = false
      }

      setDados({
        resumo: Array.isArray(resumoRpc) ? resumoRpc : [],
        resultadoLinhas: resultadoLinhas || [],
        serie: serie || [],
        pendencias: pendencias || [],
        conciliacoes: conciliacoes || [],
        cobertura: cobertura || [],
        saldos: saldos || [],
        aplicacoes: aplicacoes || [],
        caixaLocal: caixaLocal || [],
        composicao: composicao || [],
        documentos: documentos || [],
        lancamentos: lancamentos || [],
        acessoRubricas,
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

  // E6.7.7: aprovar staging cria lancamentos; recarrega as telas abertas.
  useAtualizacaoFluxo(carregar)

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

    // --- ETAPA C: saldos, aplicacoes, caixa local ----------------------
    const saldosMes = saldosDaCompetencia(dados.saldos || [], competenciaId)
    const aplicacoesMes = aplicacoesDaCompetencia(dados.aplicacoes || [], competenciaId)
    const saldoTotal = saldoTotalDoMes(dados.saldos || [], dados.aplicacoes || [], competenciaId)
    const variacao = variacaoDoMes(dados.saldos || [], dados.aplicacoes || [], competenciaId)
    const caixaLocal = caixaLocalDoMes(dados.caixaLocal || [], competenciaId)
    const fundoReserva = totalDoFundo(
      saldosMes.fundos,
      aplicacoesMes.ativas.concat(aplicacoesMes.desatualizadas, aplicacoesMes.semPosicao),
      'FR',
    )
    const categorias = despesasPorCategoria(dados.composicao || [], competenciaId)
    const evolucaoSaldo = evolucaoDoSaldo(dados.saldos || [], dados.aplicacoes || [])

    // --- ETAPA C: tabela detalhada, agrupada por conta -------------------
    // Lancamento sem classificacao ou com codigo nao mapeado continua na
    // lista: o grupo "Sem conta mapeada" e explicito e os subtotais usam
    // somente o valor do lancamento, nunca a classificacao.
    const lancamentosMes = (dados.lancamentos || []).filter(
      (l) => l.competencia_id === competenciaId,
    )
    const gruposMapa = new Map()
    for (const l of lancamentosMes) {
      const chave = l.conta_mapeada
        ? `${l.codigo_conta || ''} - ${l.descricao_conta || 'Conta'}`
        : 'Sem conta mapeada'
      if (!gruposMapa.has(chave)) {
        gruposMapa.set(chave, {
          chave,
          codigo: l.conta_mapeada ? l.codigo_conta : null,
          descricao: l.conta_mapeada ? l.descricao_conta : null,
          linhas: [],
          creditos: 0,
          debitos: 0,
          pendentesClassificacao: 0,
          comDocumento: 0,
        })
      }
      const g = gruposMapa.get(chave)
      const valor = Number(l.valor || 0)
      g.linhas.push(l)
      if (l.tipo_movimento === 'credito') g.creditos += valor
      else g.debitos += valor
      if (l.classificacao_pendente) g.pendentesClassificacao += 1
      if (l.situacao_documento === 'CONFIRMADO' || l.situacao_documento === 'SUGERIDO') {
        g.comDocumento += 1
      }
    }
    const gruposLancamentos = [...gruposMapa.values()].sort((a, b) =>
      a.chave.localeCompare(b.chave),
    )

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
        transferenciasIdentificadas: resultadoLinha?.transferencias_identificadas ?? null,
        ressalva: resultadoLinha?.ressalva ?? null,
      },
      saldoAcumulado: saldo,
      saldoDisponivel,
      evolucao,
      composicao,
      suprimidoNoMes,
      conciliacoes: conciliacoesMes,
      cobertura: coberturaMes,
      // ETAPA C
      saldos: saldosMes,
      aplicacoes: aplicacoesMes,
      saldoTotal,
      variacao,
      fundoReserva,
      caixaLocal,
      categorias,
      evolucaoSaldo,
      lancamentos: lancamentosMes,
      gruposLancamentos,
    }
  }, [dados, competenciaId])

  return { ...painel, carregando, erro, carregar }
}
