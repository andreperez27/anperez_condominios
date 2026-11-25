/* ============================================================================
   PAINEL — as transformacoes puras do painel (Etapa C).
   ============================================================================
   Sao FUNCOES PURAS: assim podem ser testadas sem Supabase e sem React.

   Regra que atravessa o modulo: a interface NAO recalcula o agregado do
   banco. As linhas ja vem agregadas (por fundo, por competencia, com o
   limiar do papel aplicado); aqui so se AGRUPA e se ORDENA o que o banco
   entregou. Quando o banco devolve `null` (celula suprimida), o valor
   continua `null`/ausente — nunca vira zero.

   O QUE MUDOU NA ETAPA C
   ----------------------
   O painel passou a ler TRES superficies novas do banco:

     • `v_saldos_fundos_competencia` — o saldo por fundo e competencia (o lado
       BALANCETE das contas da administradora). A linha `escopo = 'total'` e' a soma
       dos 5 fundos; a linha 'SALDO FINAL' do balancete NAO e' somada com
       elas (e' comparacao).
     • `v_saldos_aplicacoes` — a posicao das aplicacoes financeiras (o
       dinheiro de um recurso guardado FORA da administradora, na conta de
       investimento administrada pelo sindico). A posicao desatualizada (o
       extrato do mes nao chegou) NUNCA entra como saldo do mes: aparece
       separada, com alerta.
     • `v_caixa_local` — a conta de despesas locais (o "a comprovar").

   E as DUAS regras de negocio que ficam aqui (e nao no banco), porque sao
   somas de ALIAS views diferentes:

     • "Fundo de Reserva total" = a conta do fundo na administradora + a aplicacao
       vinculada a ele;
     • "Saldo total" = as contas na administradora + as aplicacoes — SEPARADOS no
       card, porque so as contas da administradora conferem com o balancete.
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

/* ============================================================================
   ETAPA C — saldos por fundo, aplicacoes e caixa local
   ========================================================================== */

/** As linhas de saldos de uma competencia: os fundos e a linha de total. */
export function saldosDaCompetencia(saldos, competenciaId) {
  const linhas = (saldos || []).filter(
    (l) => !competenciaId || l.competencia_id === competenciaId,
  )
  return {
    fundos: linhas.filter((l) => l.escopo === 'fundo'),
    total: linhas.find((l) => l.escopo === 'total') || null,
  }
}

/**
 * Os fundos com CARD no painel: so o fundo que tem ALGUM valor diferente de
 * zero (saldo anterior, creditos, debitos ou saldo final). Um fundo que o
 * documento traz com a linha TODA ZERADA nao tem card (oculto) — mas a linha
 * dele continua na soma do saldo total (o total do painel confere com o
 * 'SALDO FINAL' do balancete mesmo com o card escondido, porque ocultar
 * zero nao muda a soma).
 *
 * @param {Array<{saldo_anterior: number|null, creditos: number|null, debitos: number|null, saldo_final: number|null}>} fundos
 * @returns {Array} os fundos visiveis, na mesma ordem
 */
export function fundosVisiveis(fundos) {
  const numero = (v) => Number(v || 0)
  return (fundos || []).filter(
    (f) =>
      numero(f.saldo_anterior) !== 0 ||
      numero(f.creditos) !== 0 ||
      numero(f.debitos) !== 0 ||
      numero(f.saldo_final) !== 0,
  )
}

/**
 * O ALERTA do fundo: saldo final NEGATIVO (um fundo nao devia ficar negativo;
 * o painel marca com icone e texto, nunca so cor) e a nota "regularizado no
 * mes" (o fundo saiu de saldo negativo para zero nesta competencia — a
 * correcao fica visivel).
 *
 * @param {{saldo_anterior: number|null, saldo_final: number|null}} fundo
 * @returns {{negativo: boolean, regularizado: boolean}}
 */
export function situacaoDoFundo(fundo) {
  if (!fundo) return { negativo: false, regularizado: false }
  const anterior = Number(fundo.saldo_anterior || 0)
  const final = Number(fundo.saldo_final || 0)
  return {
    negativo: final < 0,
    regularizado: anterior < 0 && final === 0,
  }
}

/**
 * As aplicacoes de uma competencia, separadas em:
 *   • `ativas`         — tem posicao DO MES (o extrato chegou);
 *   • `desatualizadas` — a ultima posicao e' de OUTRO mes (o extrato do mes
 *                        nao chegou): entra no painel SEPARADA, com alerta,
 *                        nunca somada como se fosse do mes;
 *   • `semPosicao`     — nunca houve extrato: a posicao e' DESCONHECIDA
 *                        (nunca zero).
 */
export function aplicacoesDaCompetencia(aplicacoes, competenciaId) {
  const linhas = (aplicacoes || []).filter(
    (l) => !competenciaId || l.competencia_id === competenciaId,
  )
  const temNumero = (v) => v !== null && v !== undefined && !Number.isNaN(Number(v))
  return {
    ativas: linhas.filter((l) => temNumero(l.saldo_atual)),
    desatualizadas: linhas.filter((l) => !temNumero(l.saldo_atual) && temNumero(l.saldo_ultima_posicao)),
    semPosicao: linhas.filter((l) => !temNumero(l.saldo_atual) && !temNumero(l.saldo_ultima_posicao)),
  }
}

/**
 * O SALDO TOTAL do mes: as contas na administradora (que conferem com o balancete) e
 * as aplicacoes (que vem do extrato do sindico) — SEPARADOS.
 *
 * QUANDO FALTA O BALANCETE DO MES: sem a linha de total, o saldo da
 * administradora e' DESCONHECIDO — mas a posicao das aplicacoes pode existir
 * (o extrato do sindico chegou). Nesse caso o total volta PARCIAL: so as
 * aplicacoes, com `parcial: true`, para a interface mostrar o valor com o
 * selo "parcial" — nunca como se fosse o saldo total do mes. Sem nenhuma
 * posicao, o total continua `null` (vazio, nunca 0,00).
 */
export function saldoTotalDoMes(saldos, aplicacoes, competenciaId) {
  const { total } = saldosDaCompetencia(saldos, competenciaId)
  const { ativas } = aplicacoesDaCompetencia(aplicacoes, competenciaId)
  const administradora = total && total.saldo_final !== null && total.saldo_final !== undefined
    ? Number(total.saldo_final)
    : null
  const valorAplicacoes = ativas.reduce((s, a) => s + Number(a.saldo_atual || 0), 0)
  const temAplicacoes = ativas.length > 0
  const parcial = administradora === null && temAplicacoes
  return {
    administradora,
    aplicacoes: temAplicacoes ? valorAplicacoes : null,
    total: administradora === null ? (parcial ? valorAplicacoes : null) : administradora + valorAplicacoes,
    parcial,
  }
}

/**
 * O TOTAL de um recurso: a conta na administradora + a(s) aplicacao(oes) vinculada(s)
 * a ele (`fundos.fundo_origem_id`).
 */
export function totalDoFundo(fundos, aplicacoes, codigoFundo) {
  const fundo = (fundos || []).find((f) => f.fundo_codigo === codigoFundo)
  if (!fundo) return null
  const vinculadas = (aplicacoes || []).filter((a) => a.fundo_origem_id === fundo.fundo_id)
  const temNumero = (v) => v !== null && v !== undefined && !Number.isNaN(Number(v))
  const comPosicao = vinculadas.filter((a) => temNumero(a.saldo_atual))
  const semPosicao = vinculadas.filter((a) => !temNumero(a.saldo_atual))
  const administradora = Number(fundo.saldo_final || 0)
  const valorAplicacoes = comPosicao.length
    ? comPosicao.reduce((s, a) => s + Number(a.saldo_atual || 0), 0)
    : null
  return {
    fundo,
    administradora,
    aplicacoes: valorAplicacoes,
    total: valorAplicacoes === null ? administradora : administradora + valorAplicacoes,
    semPosicao,
  }
}

/**
 * A VARIACAO do mes nas contas da administradora, com o detalhe que fecha:
 *
 *     variacao = resultado ordinario + resultado extraordinario
 *              + movimentacoes entre contas (neutras)
 *
 * A "movimentacao entre contas" e' o dinheiro que mudou de lugar dentro do
 * condominio (a saida do fundo para a conta de investimento e a volta):
 * ela NAO e' receita nem despesa. Por isso as receitas/despesas
 * extraordinarias sao os valores dos 4 fundos MENOS os aportes/resgates da
 * aplicacao.
 */
export function variacaoDoMes(saldos, aplicacoes, competenciaId) {
  const { fundos, total } = saldosDaCompetencia(saldos, competenciaId)
  if (!total) {
    return {
      creditos: null,
      debitos: null,
      variacao: null,
      ordinario: null,
      extraordinario: null,
      movimentacoes: null,
    }
  }
  const { ativas } = aplicacoesDaCompetencia(aplicacoes, competenciaId)
  const aportes = ativas.reduce((s, a) => s + Number(a.aportes || 0), 0)
  const resgates = ativas.reduce((s, a) => s + Number(a.resgates || 0), 0)

  const cc = fundos.find((f) => f.fundo_codigo === 'CC')
  const outros = fundos.filter((f) => f.fundo_codigo !== 'CC')
  const creditos = Number(total.creditos || 0)
  const debitos = Number(total.debitos || 0)

  const ordinario = cc
    ? Number(cc.creditos || 0) - Number(cc.debitos || 0)
    : null
  const creditosOutros = outros.reduce((s, f) => s + Number(f.creditos || 0), 0)
  const debitosOutros = outros.reduce((s, f) => s + Number(f.debitos || 0), 0)
  const extraordinario = (creditosOutros - resgates) - (debitosOutros - aportes)
  const movimentacoes = resgates - aportes

  return {
    creditos,
    debitos,
    variacao: creditos - debitos,
    ordinario,
    extraordinario,
    movimentacoes,
    aportes,
    resgates,
  }
}

/** As despesas por CATEGORIA (da composicao do balancete) da competencia. */
export function despesasPorCategoria(composicao, competenciaId) {
  const linhas = (composicao || []).filter(
    (l) => !competenciaId || l.competencia_id === competenciaId,
  )
  const porCategoria = new Map()
  for (const l of linhas) {
    if (l.natureza !== 'debito') continue
    porCategoria.set(l.categoria, (porCategoria.get(l.categoria) || 0) + Number(l.valor || 0))
  }
  return [...porCategoria.entries()]
    .map(([rotulo, valor]) => ({ rotulo, valor }))
    .sort((a, b) => b.valor - a.valor)
}

/**
 * A evolucao do saldo total, mes a mes: as contas da administradora e as aplicacoes
 * (separadas) e o total.
 */
export function evolucaoDoSaldo(saldos, aplicacoes) {
  const porCompetencia = new Map()
  for (const l of saldos || []) {
    if (l.escopo !== 'total') continue
    const atual = porCompetencia.get(l.competencia_id) || {
      competenciaId: l.competencia_id,
      ano: l.ano,
      mes: l.mes,
      administradora: 0,
      aplicacoes: 0,
      temAplicacao: false,
    }
    atual.administradora = Number(l.saldo_final || 0)
    porCompetencia.set(l.competencia_id, atual)
  }
  for (const a of aplicacoes || []) {
    const atual = porCompetencia.get(a.competencia_id)
    if (!atual) continue
    if (a.saldo_atual !== null && a.saldo_atual !== undefined) {
      atual.aplicacoes += Number(a.saldo_atual || 0)
      atual.temAplicacao = true
    }
  }
  return [...porCompetencia.values()]
    .map((e) => ({
      ...e,
      aplicacoes: e.temAplicacao ? e.aplicacoes : null,
      total: e.administradora + (e.temAplicacao ? e.aplicacoes : 0),
    }))
    .sort((a, b) => (a.ano === b.ano ? a.mes - b.mes : a.ano - b.ano))
}

/** A "comprovacao" do caixa local do mes (o "a comprovar"). */
export function caixaLocalDoMes(caixaLocal, competenciaId) {
  const linhas = (caixaLocal || []).filter(
    (l) => !competenciaId || l.competencia_id === competenciaId,
  )
  return linhas[0] || null
}
