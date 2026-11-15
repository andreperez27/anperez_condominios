/* ============================================================================
   PAINEL — as transformacoes puras do painel.
   ----------------------------------------------------------------------------
   Ficam aqui (e nao no hook) porque sao FUNCOES PURAS: assim podem ser
   testadas sem Supabase e sem React.

   Regra que atravessa o modulo: a interface NAO recalcula o agregado do
   banco. As linhas ja vem agregadas (por fundo, por competencia, com o
   limiar do papel aplicado); aqui so se AGRUPA e se ORDENA o que o banco
   entregou. Quando o banco devolve `null` (célula suprimida), o valor
   continua `null`/ausente — nunca vira zero.
   ========================================================================== */

/**
 * Agrupa as linhas do `fn_resumo` por competencia.
 * @param {Array<{competencia_id: string, creditos: number|null, debitos: number|null, suprimido: boolean}>} resumo
 * @returns {Array<{competenciaId: string, creditos: number, debitos: number, valor: number, suprimido: boolean}>}
 */
export function agruparPorCompetencia(resumo) {
  const porCompetencia = new Map()
  for (const linha of resumo || []) {
    const chave = linha.competencia_id
    if (!chave) continue
    const atual = porCompetencia.get(chave) || {
      creditos: 0,
      debitos: 0,
      suprimido: false,
    }
    atual.creditos += Number(linha.creditos || 0)
    atual.debitos += Number(linha.debitos || 0)
    atual.suprimido = atual.suprimido || Boolean(linha.suprimido)
    porCompetencia.set(chave, atual)
  }
  return [...porCompetencia.entries()]
    .map(([id, v]) => ({
      competenciaId: id,
      creditos: v.creditos,
      debitos: v.debitos,
      valor: v.creditos - v.debitos,
      suprimido: v.suprimido,
    }))
    .sort((a, b) => (a.competenciaId < b.competenciaId ? -1 : 1))
}

/**
 * Composicao de despesas de UMA competencia (os maiores fundos).
 * @param {Array} resumo linhas do `fn_resumo`
 * @param {string} competenciaId
 * @param {number} limite
 */
export function composicaoDespesas(resumo, competenciaId, limite = 8) {
  return (resumo || [])
    .filter((l) => l.competencia_id === competenciaId)
    .filter((l) => Number(l.debitos || 0) !== 0)
    .map((l) => ({ rotulo: l.rotulo, valor: Number(l.debitos || 0) }))
    .sort((a, b) => b.valor - a.valor)
    .slice(0, limite)
}

/**
 * Uma linha da serie e' de FUNDO?
 *
 * A `v_serie_historica` expoe TODAS as linhas de `serie_historica_resumo`,
 * e o RESUMO FINANCEIRO do balancete tem uma linha 'SALDO FINAL' que ja e' a
 * SOMA dos fundos. Somar todas as linhas contaria o total duas vezes (o
 * dobro do saldo). Por isso, aqui so entram:
 *   • as linhas COM fundo (os fundos de negocio); e
 *   • do bloco 'conta' (o bloco 'aplicacao_btg' e' a aplicacao financeira,
 *     que nao faz parte do saldo dos fundos).
 *
 * A comparacao com a linha 'SALDO FINAL' e' FEITA A PARTE (no banco, na
 * view `v_saldos_fundos_competencia`) — nunca somando as duas coisas.
 */
export function ehLinhaDeFundo(l) {
  if (!l || !l.fundo_id) return false
  return !l.bloco || l.bloco === 'conta'
}

/**
 * Saldo acumulado na competencia mais recente da serie historica.
 * A serie vem da `v_serie_historica`, que tem um GATE de granularidade: o
 * leitor ( granularidade 'fundo') recebe ZERO linhas — nesse caso o saldo
 * e `null` (e a interface mostra "—"), nunca 0.
 *
 * @param {Array<{ano: number, mes: number, saldo: number|null, fundo_id?: string, bloco?: string}>} serie
 * @returns {{ saldo: number|null, disponivel: boolean }}
 */
export function saldoAcumulado(serie) {
  const linhas = (serie || []).filter(ehLinhaDeFundo)
  if (linhas.length === 0) return { saldo: null, disponivel: false }

  let ano = 0
  let mes = 0
  for (const l of linhas) {
    const a = Number(l.ano || 0)
    const m = Number(l.mes || 0)
    if (a > ano || (a === ano && m > mes)) {
      ano = a
      mes = m
    }
  }
  if (!ano || !mes) return { saldo: null, disponivel: false }

  const saldo = linhas
    .filter((l) => Number(l.ano) === ano && Number(l.mes) === mes)
    .reduce((acc, l) => acc + Number(l.saldo || 0), 0)
  return { saldo, disponivel: true }
}

/**
 * Resumo da conciliacao (contagens por situacao) — a tela e o painel
 * contam, mas nao mudam a classificacao do banco.
 * @param {Array<{status: string}>} fundos
 */
export function resumoConciliacao(fundos) {
  const lista = fundos || []
  return {
    total: lista.length,
    conciliados: lista.filter((f) => f.status === 'conciliado').length,
    divergentes: lista.filter((f) => f.status === 'divergente').length,
    semFonte: lista.filter((f) => f.status === 'sem_fonte').length,
    naoAplicaveis: lista.filter((f) => f.status === 'nao_aplicavel').length,
  }
}
