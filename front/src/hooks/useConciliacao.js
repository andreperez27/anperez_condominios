import { useCallback, useEffect, useMemo, useState } from 'react'
import { lerView, chamarRpc, mensagemDeErro } from '../lib/api.js'

/* ============================================================================
   useConciliacao — o primeiro modulo OPERACIONAL (Fase 1.3D).
   ----------------------------------------------------------------------------
   Contrato medido no banco local (ver `docs/DIAGNOSTICO_FASE1_3D.md`):

   • `fn_reconciliar_competencia(p_competencia_id uuid)` — SOMENTE o auditor do
     condominio da competencia (o resto recebe 42501). Devolve o **estado por
     fundo**: `fundo_id, status, diferenca_creditos, diferenca_debitos`.
     O retorno e' a prova do efeito: a tela compara o que veio com o que
     estava na tela (e nao confia no HTTP 200).

   • `fn_transicionar_pendencia(p_pendencia_id uuid, p_status, p_resolucao)`
     — devolve `void`; o sucesso e' a ausencia de erro **+ a releitura** do
     estado da pendencia. A transicao NAO promove a competencia.

   • Leituras: `v_conciliacao_detalhe` (comparado por fundo, tolerancia
     efetiva e situacao), `v_cobertura_competencias` (as fontes da
     competencia), `v_conciliacao_historico` (o historico append-only) e
     `v_pendencias` (o detalhe, com o `id` que a RPC exige).
   ========================================================================== */
export function useConciliacao(condominioId, competencia) {
  const [carregando, setCarregando] = useState(false)
  const [erro, setErro] = useState(null)
  const [executando, setExecutando] = useState(false)
  const [compilando, setCompilando] = useState(false)
  const [compilacao, setCompilacao] = useState(null)
  const [ultimaOperacao, setUltimaOperacao] = useState(null)

  const [dados, setDados] = useState({
    fundos: [],
    fontes: [],
    historico: [],
    pendencias: [],
  })

  const ano = competencia?.ano ?? null
  const mes = competencia?.mes ?? null

  const carregar = useCallback(async () => {
    if (!condominioId || !ano || !mes) {
      const vazio = { fundos: [], fontes: [], historico: [], pendencias: [] }
      setDados(vazio)
      return vazio
    }
    setCarregando(true)
    setErro(null)
    try {
      const [fundos, fontes, historico, pendencias, statusCompilacao] = await Promise.all([
        lerView(
          'v_conciliacao_detalhe',
          'ano, mes, fundo_id, fundo_nome, status, creditos_extrato, debitos_extrato, creditos_balancete, debitos_balancete, diferenca_creditos, diferenca_debitos, diferenca_saldo_final, fonte_extrato_id, fonte_balancete_id, tolerancia_reais, situacao_competencia, pendencias_abertas',
          { condominioId, filtros: { ano, mes }, limite: 500 },
        ),
        lerView(
          'v_cobertura_competencias',
          'ano, mes, competencia_id, data_inicio, data_fim, fonte, status, observacao',
          { condominioId, filtros: { ano, mes }, limite: 50 },
        ),
        lerView(
          'v_conciliacao_historico',
          'ano, mes, competencia_id, fundo_id, fundo_nome, status, creditos_extrato, debitos_extrato, creditos_balancete, debitos_balancete, diferenca_creditos, diferenca_debitos, diferenca_saldo_final, tolerancia, observacao, responsavel, criado_em, txid',
          { condominioId, filtros: { ano, mes }, limite: 500 },
        ),
        lerView(
          'v_pendencias',
          'id, tipo, origem, gravidade, status, titulo, resolucao, competencia_id, fundo_id, criada_em, resolvida_em',
          { condominioId, filtros: { competencia_id: competencia?.id }, limite: 200 },
        ),
        competencia?.id
          ? chamarRpc('fn_status_compilacao', { p_competencia_id: competencia.id })
          : Promise.resolve(null),
      ])

      const status = Array.isArray(statusCompilacao)
        ? statusCompilacao[0]
        : statusCompilacao
      setCompilacao(status || null)

      const carregado = {
        fundos: fundos || [],
        fontes: fontes || [],
        historico: historico || [],
        pendencias: pendencias || [],
      }
      setDados(carregado)
      return carregado
    } catch (e) {
      setErro(e.message || mensagemDeErro(e))
      return null
    } finally {
      setCarregando(false)
    }
  }, [condominioId, ano, mes, competencia?.id])

  useEffect(() => {
    carregar()
  }, [carregar])

  /**
   * Compila a competencia (acao explicita do auditor). A RPC e' idempotente
   * e devolve contagens e pendencias; o sucesso so e' aceito se o retorno
   * trouxer a competencia e as contagens esperadas.
   */
  const compilar = useCallback(async () => {
    if (!competencia?.id) return { ok: false, mensagem: 'Nenhuma competencia selecionada.' }
    setCompilando(true)
    setErro(null)
    try {
      const retorno = await chamarRpc('fn_compilar_competencia', {
        p_competencia_id: competencia.id,
      })
      const r = Array.isArray(retorno) ? retorno[0] : retorno
      const falha = (mensagem, detalhe = null) => {
        setUltimaOperacao({ tipo: 'compilacao', ok: false, mensagem, detalhe, retorno: r })
        return { ok: false, mensagem, detalhe }
      }

      // Erro FUNCIONAL devolvido pela RPC e' diferente de erro de comunicacao
      // (que vai para o catch). Nunca e' tratado como sucesso.
      if (r && r.status === 'erro') {
        return falha(
          'A compilacao nao pôde ser concluida. A geração anterior foi preservada.',
          r.erro || null,
        )
      }
      const STATUS_SUCESSO = ['compilado', 'compilado_com_pendencias', 'concluido']
      if (!r || typeof r !== 'object' || !STATUS_SUCESSO.includes(r.status)
          || r.competencia_id !== competencia.id) {
        return falha('A compilacao nao retornou um resultado valido para esta competencia.')
      }
      const pendencias = Array.isArray(r.pendencias) ? r.pendencias : []
      const detalhes = pendencias
        .map((p) => `${p.quantidade} ${p.motivo}`)
        .join(', ')
      const mensagem =
        `Compilacao v${r.versao}: ${r.lancamentos_compilados} lancamento(s), ` +
        `${r.serie_linhas} serie, ${r.composicao_linhas} composicao, ` +
        `${r.caixa_linhas} caixa, ${r.aplicacao_linhas} aplicacao(oes).` +
        (detalhes ? ` Pendencias: ${detalhes}.` : '')
      setUltimaOperacao({
        tipo: 'compilacao',
        ok: true,
        mensagem,
        retorno: r,
      })
      await carregar()
      return { ok: true, retorno: r }
    } catch (e) {
      const detalhe = e.message || mensagemDeErro(e)
      const mensagem = 'Nao foi possivel compilar a competencia no momento.'
      setErro(mensagem)
      setUltimaOperacao({ tipo: 'compilacao', ok: false, mensagem, detalhe })
      return { ok: false, mensagem, detalhe }
    } finally {
      setCompilando(false)
    }
  }, [competencia?.id, carregar])

  /**
   * Executa a conciliacao e VERIFICA o retorno funcional.
   * A RPC devolve o estado por fundo: se ela voltar vazia, a conciliacao
   * NAO produziu efeito — e isso e' tratado como falha, nao como sucesso.
   */
  const reconciliar = useCallback(async () => {
    if (!competencia?.id) return { ok: false, mensagem: 'Nenhuma competencia selecionada.' }
    setExecutando(true)
    setErro(null)
    try {
      const retorno = await chamarRpc('fn_reconciliar_competencia', {
        p_competencia_id: competencia.id,
      })
      const linhas = Array.isArray(retorno) ? retorno : []
      if (linhas.length === 0) {
        setUltimaOperacao({
          tipo: 'conciliacao',
          ok: false,
          mensagem: 'A conciliacao nao produziu resultado para esta competencia.',
        })
        return { ok: false, mensagem: 'A conciliacao nao produziu resultado.' }
      }
      const conciliados = linhas.filter((l) => l.status === 'conciliado').length
      const divergentes = linhas.filter((l) => l.status === 'divergente').length
      const semFonte = linhas.filter((l) => l.status === 'sem_fonte').length
      setUltimaOperacao({
        tipo: 'conciliacao',
        ok: true,
        mensagem:
          `Conciliacao executada: ${conciliados} fundo(s) conciliado(s), ` +
          `${divergentes} divergente(s), ${semFonte} sem fonte.`,
        retorno: linhas,
      })
      await carregar()
      return { ok: true, retorno: linhas }
    } catch (e) {
      const mensagem = e.message || mensagemDeErro(e)
      setErro(mensagem)
      setUltimaOperacao({ tipo: 'conciliacao', ok: false, mensagem })
      return { ok: false, mensagem }
    } finally {
      setExecutando(false)
    }
  }, [competencia?.id, carregar])

  /**
   * Transiciona uma pendencia (auditor). A RPC devolve `void`: o sucesso
   * so e' confirmado pela releitura do estado.
   */
  const transicionar = useCallback(
    async (pendenciaId, status, resolucao) => {
      setExecutando(true)
      setErro(null)
      try {
        await chamarRpc('fn_transicionar_pendencia', {
          p_pendencia_id: pendenciaId,
          p_status: status,
          p_resolucao: resolucao || null,
        })
        // A RPC devolve `void`: o efeito so e' confirmado pela RELEITURA.
        const relido = await carregar()
        const atual = (relido?.pendencias || []).find((p) => p.id === pendenciaId)
        const confirmada = !atual || atual.status === status
        const mensagem = confirmada
          ? 'Pendencia atualizada.'
          : 'A pendencia foi aceita, mas a releitura ainda mostra o estado anterior.'
        setUltimaOperacao({ tipo: 'pendencia', ok: confirmada, mensagem })
        return { ok: confirmada, mensagem }
      } catch (e) {
        const mensagem = e.message || mensagemDeErro(e)
        setErro(mensagem)
        setUltimaOperacao({ tipo: 'pendencia', ok: false, mensagem })
        return { ok: false, mensagem }
      } finally {
        setExecutando(false)
      }
    },
    [carregar],
  )

  const resumo = useMemo(() => {
    const fundos = dados.fundos || []
    return {
      total: fundos.length,
      conciliados: fundos.filter((f) => f.status === 'conciliado').length,
      divergentes: fundos.filter((f) => f.status === 'divergente').length,
      semFonte: fundos.filter((f) => f.status === 'sem_fonte').length,
      naoAplicaveis: fundos.filter((f) => f.status === 'nao_aplicavel').length,
      tolerancia: fundos.length ? Number(fundos[0].tolerancia_reais) : null,
      situacaoCompetencia: fundos.find((f) => f.situacao_competencia)?.situacao_competencia || null,
      pendenciasAbertas: (dados.pendencias || []).filter(
        (p) => p.status === 'aberta' || p.status === 'em_analise',
      ).length,
    }
  }, [dados])

  return {
    ...dados,
    resumo,
    carregando,
    erro,
    executando,
    compilando,
    compilacao,
    ultimaOperacao,
    compilar,
    reconciliar,
    transicionar,
    carregar,
  }
}
