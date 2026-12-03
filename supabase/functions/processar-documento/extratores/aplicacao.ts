/* ============================================================================
   EXTRATOR DO EXTRATO DE APLICACAO (BTG / conta de investimento)

   Dois caminhos:
   - PDF ROTULADO: sumario, movimentacao da conta corrente e "Total em fundos";
   - PDF NUMERICO: quando os rotulos vieram vetorizados, a leitura e' feita
     pela identidade contabil (conta corrente = bloco de 4 valores iguais;
     total = bloco cujo bruto inicial e' a soma dos outros dois). Se qualquer
     identidade nao fechar, o documento e' recusado — nunca se aposta.
   - PLANILHA/CSV com colunas canonicas (saldo_anterior, aportes, ...).

   Saida: item `kind='aplicacao'`. O `aplicacao_id` so e' preenchido quando
   existe fundo de aplicacao financeira ativo; caso contrario fica NULO e o
   item vira pendencia (a compilacao o ignora).
   ============================================================================ */

import { DocumentoInvalidoError } from '../erros.ts'
import {
  arredondar,
  camposBR,
  competenciaDeTexto,
  dataBR,
  normalizar,
  periodoDeTexto,
  texto,
  valorBR,
  valorDaCelula,
  valoresBR,
} from '../util.ts'
import {
  classificarPorProblemas,
  resolverAplicacaoPadrao,
  type ItemExtraido,
  type PendenciaExtraida,
  type ReferenciasExtracao,
  type ResultadoExtracao,
} from '../contrato.ts'

const RE_SUMARIO_QUADRO = /SUMARIO\s*-\s*DISTRIBUICAO/
const RE_CONTA_CORRENTE_MOVIMENTACAO = /CONTA\s+CORRENTE\s*-\s*MOVIMENTACAO/
const RE_CONTA_CORRENTE_POSICAO = /CONTA\s+CORRENTE\s*-\s*POSICAO/
const RE_FUNDOS_MOVIMENTACAO = /FUNDO\s+DE\s+INVESTIMENTO\s*-\s*MOVIMENTACAO/
const RE_TOTAL_EM_FUNDOS = /^TOTAL\s+EM\s+FUNDOS\b/
const RE_LINHA_MOVIMENTO = /^(\d{2}\/\d{2}\/\d{2,4})\s+(.*)$/
const RE_DATA_BTG = /^(\d{2})\/(\d{2})\/(\d{2})\b/
const RE_PERCENTUAL = /^\d+[.,]\d+%(-)?$/
const RE_LINHA_DE_NUMEROS = /^-?\d{1,3}(?:\.\d{3})*,\d{2,8}$/
const RE_CABECALHO_SECAO = /^(FUNDO\s+DE\s+INVESTIMENTO|CONTA\s+CORRENTE|DISTRIBUI|SUMARIO|EXTRATO\s+DA)/

type BlocoSumario = {
  contaCorrenteAnterior: number | null
  contaCorrenteAtual: number | null
  fundosAnterior: number | null
  fundosAtual: number | null
  totalAnterior: number | null
  totalAtual: number | null
  brutoTotalAnterior: number | null
  brutoTotalAtual: number | null
}

type ContaCorrente = {
  saldoAnterior: number | null
  saldoFinal: number | null
  creditos: number | null
  debitos: number | null
  resgatesInternos: number
  aplicacoesInternas: number
  posicaoFinal: number | null
}

function valoresDaLinhaDeNumeros(linha: string): number[] {
  const partes = texto(linha).split(/\s+/)
  if (!partes.length) return []
  const valores: number[] = []
  for (const parte of partes) {
    if (!RE_LINHA_DE_NUMEROS.test(parte)) return []
    const convertido = valorBR(parte)
    if (convertido === null) return []
    valores.push(convertido)
  }
  return valores
}

function rotuloDaLinha(linha: string): string {
  const achado = linha.match(/-?\d{1,3}(?:\.\d{3})*,\d{2}/)
  if (!achado || achado.index === undefined) return normalizar(linha)
  return normalizar(linha.slice(0, achado.index))
}

function fimDoSumario(linhas: string[], inicio: number): number {
  for (let i = inicio + 1; i < linhas.length; i++) {
    const norm = normalizar(linhas[i])
    if (norm.startsWith('SAC:')) return i
    if (/^(EXTRATO DA|DISTRIBUI|FUNDO DE INVESTIMENTO|PERFIL|DISCLAIMER)/.test(norm)) return i
  }
  return linhas.length
}

function lerSumario(linhas: string[]): BlocoSumario | null {
  const resultado: BlocoSumario = {
    contaCorrenteAnterior: null,
    contaCorrenteAtual: null,
    fundosAnterior: null,
    fundosAtual: null,
    totalAnterior: null,
    totalAtual: null,
    brutoTotalAnterior: null,
    brutoTotalAtual: null,
  }
  const inicio = linhas.findIndex((l) => RE_SUMARIO_QUADRO.test(normalizar(l)))
  if (inicio < 0) return null
  const fim = fimDoSumario(linhas, inicio)
  let encontrou = false
  for (const linha of linhas.slice(inicio + 1, fim)) {
    const valores = valoresBR(linha)
    if (valores.length < 4) continue
    const rotulo = rotuloDaLinha(linha)
    if (rotulo === 'CONTA CORRENTE') {
      resultado.contaCorrenteAnterior = valores[1]
      resultado.contaCorrenteAtual = valores[3]
      encontrou = true
    } else if (rotulo === 'FUNDOS DE INVESTIMENTO') {
      resultado.fundosAnterior = valores[1]
      resultado.fundosAtual = valores[3]
      encontrou = true
    } else if (rotulo === 'TOTAL') {
      resultado.brutoTotalAnterior = valores[0]
      resultado.totalAnterior = valores[1]
      resultado.brutoTotalAtual = valores[2]
      resultado.totalAtual = valores[3]
      encontrou = true
    }
  }
  return encontrou ? resultado : null
}

function fimDaSecao(linhas: string[], inicio: number): number {
  for (let i = inicio + 1; i < linhas.length; i++) {
    const norm = normalizar(linhas[i])
    if (norm.startsWith('SAC:')) return i
    if (RE_CABECALHO_SECAO.test(norm)) return i
  }
  return linhas.length
}

function lerTotais(
  linhas: string[],
  inicio: number,
  fim: number,
  rotulos: string[],
): Record<string, number> {
  const totais: Record<string, number> = {}
  let i = inicio
  while (i < fim) {
    if (normalizar(linhas[i]) === 'TOTAL DE') {
      const valores: number[] = []
      let proximo = i + 1
      while (proximo < fim) {
        const rotulo = normalizar(linhas[proximo])
        if (rotulos.includes(rotulo)) break
        valores.push(...valoresBR(linhas[proximo]))
        proximo++
      }
      if (proximo < fim && valores.length) {
        const rotulo = normalizar(linhas[proximo])
        if (rotulos.includes(rotulo)) {
          totais[rotulo] = arredondar((totais[rotulo] || 0) + valores[valores.length - 1])
          i = proximo + 1
          continue
        }
      }
    }
    i++
  }
  return totais
}

function indiceDaSecao(linhas: string[], padrao: RegExp): number {
  return linhas.findIndex((l) => padrao.test(normalizar(l)))
}

function lerContaCorrente(linhas: string[]): ContaCorrente {
  const resultado: ContaCorrente = {
    saldoAnterior: null,
    saldoFinal: null,
    creditos: null,
    debitos: null,
    resgatesInternos: 0,
    aplicacoesInternas: 0,
    posicaoFinal: null,
  }
  const inicio = indiceDaSecao(linhas, RE_CONTA_CORRENTE_MOVIMENTACAO)
  if (inicio < 0) return resultado
  const fim = fimDaSecao(linhas, inicio)

  for (const linha of linhas.slice(inicio + 1, fim)) {
    const norm = normalizar(linha)
    if (norm.startsWith('SAC:')) break
    if (RE_FUNDOS_MOVIMENTACAO.test(norm)) break
    if (RE_CONTA_CORRENTE_POSICAO.test(norm)) break
    const movimento = RE_LINHA_MOVIMENTO.exec(linha)
    if (!movimento) continue
    const descricao = movimento[2]
    const numeros = valoresBR(descricao)
    if (!numeros.length) continue
    const rotulo = normalizar(descricao)
    if (rotulo.includes('SALDO ANTERIOR')) {
      resultado.saldoAnterior = numeros[numeros.length - 1]
      continue
    }
    if (rotulo.includes('SALDO FINAL')) {
      resultado.saldoFinal = numeros[numeros.length - 1]
      continue
    }
    if (numeros.length < 2) continue
    const movimentacao = numeros[numeros.length - 2]
    if (/RESGATE.*FUNDO/.test(rotulo)) resultado.resgatesInternos += Math.abs(movimentacao)
    else if (/APLICACAO.*FUNDO/.test(rotulo)) resultado.aplicacoesInternas += Math.abs(movimentacao)
  }

  const totais = lerTotais(linhas, inicio, fim, ['CREDITOS', 'DEBITOS'])
  resultado.creditos = totais.CREDITOS ?? null
  resultado.debitos = totais.DEBITOS ?? null
  resultado.resgatesInternos = arredondar(resultado.resgatesInternos)
  resultado.aplicacoesInternas = arredondar(resultado.aplicacoesInternas)

  const posicao = indiceDaSecao(linhas, RE_CONTA_CORRENTE_POSICAO)
  if (posicao >= 0) {
    const fimPosicao = fimDaSecao(linhas, posicao)
    for (const linha of linhas.slice(posicao + 1, fimPosicao)) {
      const movimento = RE_LINHA_MOVIMENTO.exec(linha)
      if (!movimento) continue
      const numeros = valoresBR(movimento[2])
      if (numeros.length) {
        resultado.posicaoFinal = numeros[numeros.length - 1]
        break
      }
    }
  }
  return resultado
}

function lerFundos(linhas: string[]): { aplicacoesInternas: number; resgatesInternos: number } {
  let aplicacoes = 0
  let resgates = 0
  let i = 0
  while (i < linhas.length) {
    if (!RE_FUNDOS_MOVIMENTACAO.test(normalizar(linhas[i]))) {
      i++
      continue
    }
    const fim = fimDaSecao(linhas, i)
    const totais = lerTotais(linhas, i, fim, ['APLICACOES', 'RESGATES'])
    aplicacoes += Math.abs(totais.APLICACOES || 0)
    resgates += Math.abs(totais.RESGATES || 0)
    i = fim
  }
  return { aplicacoesInternas: arredondar(aplicacoes), resgatesInternos: arredondar(resgates) }
}

function lerTotalEmFundos(linhas: string[]): {
  saldoBruto: number | null
  saldoLiquido: number | null
  variacaoNominal: number | null
} {
  const resultado = {
    saldoBruto: null as number | null,
    saldoLiquido: null as number | null,
    variacaoNominal: null as number | null,
  }
  for (const linha of linhas) {
    if (!RE_TOTAL_EM_FUNDOS.test(normalizar(linha))) continue
    const partes = linha.split(/total\s+em\s+fundos/i)
    const resto = partes.length > 1 ? partes[partes.length - 1] : linha
    const campos = camposBR(resto)
    if (campos.length < 3) continue
    resultado.saldoBruto = valorBR(campos[0])
    resultado.saldoLiquido = valorBR(campos[campos.length - 2])
    resultado.variacaoNominal = valorBR(campos[campos.length - 1])
    break
  }
  return resultado
}

function paginasDe(linhas: string[], paginaDeLinha: number[]): string[][] {
  if (!paginaDeLinha.length) return [linhas]
  const mapa = new Map<number, string[]>()
  for (let i = 0; i < linhas.length; i++) {
    const p = paginaDeLinha[i] ?? 1
    if (!mapa.has(p)) mapa.set(p, [])
    mapa.get(p)!.push(linhas[i])
  }
  return [...mapa.keys()].sort((a, b) => a - b).map((p) => mapa.get(p)!)
}

function blocosDoSumario(
  paginas: string[][],
): { contaCorrente: number[]; fundos: number[]; total: number[] } | null {
  for (const pagina of paginas) {
    const percentuais = pagina.filter((l) => RE_PERCENTUAL.test(l))
    if (percentuais.length < 2) continue
    if (pagina.some((l) => RE_DATA_BTG.test(l))) continue
    const numeros: number[] = []
    for (const linha of pagina) numeros.push(...valoresDaLinhaDeNumeros(linha))
    if (numeros.length < 12) continue
    const blocos = [numeros.slice(0, 4), numeros.slice(4, 8), numeros.slice(8, 12)]
    const contaCorrente = blocos.find((b) => b[0] === b[1] && b[1] === b[2] && b[2] === b[3])
    if (!contaCorrente) continue
    const resto = blocos.filter((b) => b !== contaCorrente)
    if (resto.length < 2) continue
    const total = resto.find((b) => Math.abs(b[0] - (resto[0][0] + contaCorrente[0])) <= 0.02)
    if (!total) continue
    const fundos = resto.find((b) => b !== total)!
    return { contaCorrente, fundos, total }
  }
  return null
}

function totalEmFundosNumerico(
  paginas: string[][],
  fundos: number[],
): { liquido: number; variacao: number } | null {
  for (const pagina of paginas) {
    for (const linha of pagina) {
      const valores = valoresDaLinhaDeNumeros(linha)
      if (valores.length !== 4) continue
      const [bruto, ir, liquido, variacao] = valores
      if (Math.abs(bruto - ir - liquido) > 0.02) continue
      if (Math.abs(bruto - fundos[2]) > 0.02 || Math.abs(liquido - fundos[3]) > 0.02) continue
      return { liquido: arredondar(liquido), variacao: arredondar(variacao) }
    }
  }
  return null
}

function competenciaDasPaginas(paginas: string[][]): string | null {
  const datas: string[] = []
  for (const pagina of paginas) {
    for (const linha of pagina) {
      const achado = RE_DATA_BTG.exec(linha)
      if (!achado) continue
      const d = dataBR(`${achado[1]}/${achado[2]}/${achado[3]}`)
      if (d) datas.push(d.iso)
    }
  }
  if (!datas.length) return null
  datas.sort()
  return datas[datas.length - 1].slice(0, 7)
}

function tuplaAplicacao(
  competencia: string | null,
  aplicacaoId: string | null,
  saldoAnterior: number | null,
  saldoFinal: number | null,
): string {
  return [
    'aplicacao',
    competencia || '',
    aplicacaoId || '',
    saldoAnterior === null ? '' : saldoAnterior.toFixed(2),
    saldoFinal === null ? '' : saldoFinal.toFixed(2),
  ].join('|')
}

function montarSaida(
  competencia: string | null,
  periodo: { inicio: string; fim: string } | null,
  numeros: {
    saldoAnterior: number | null
    saldoFinal: number | null
    aportes: number | null
    rendimentos: number | null
    resgates: number | null
    impostosTarifas: number | null
    origem: string
  },
  declarado: Record<string, unknown>,
  referencias: ReferenciasExtracao,
  competenciaEsperada: string | null,
  observacoes: string[],
): ResultadoExtracao {
  const aplicacaoId = referencias.aplicacaoPadraoId || resolverAplicacaoPadrao(referencias)
  const problemas: string[] = []
  if (!aplicacaoId) problemas.push('aplicacao_sem_fundo')
  if (numeros.saldoAnterior === null) problemas.push('campo_obrigatorio_ausente:saldo_anterior')
  if (numeros.saldoFinal === null) problemas.push('campo_obrigatorio_ausente:saldo_final')
  if (
    numeros.saldoAnterior !== null &&
    numeros.saldoFinal !== null &&
    numeros.aportes !== null &&
    numeros.resgates !== null &&
    numeros.impostosTarifas !== null
  ) {
    const calculado = arredondar(
      numeros.saldoAnterior +
        numeros.aportes +
        (numeros.rendimentos || 0) -
        numeros.resgates -
        numeros.impostosTarifas,
    )
    if (Math.abs(calculado - numeros.saldoFinal) > 0.01) problemas.push('equacao_invalida')
  }

  const ajustada = classificarPorProblemas('reconhecido', problemas, 0.95)
  const dados: Record<string, unknown> = {
    kind: 'aplicacao',
    aplicacao_id: aplicacaoId,
    saldo_anterior: numeros.saldoAnterior,
    aportes: numeros.aportes,
    rendimentos: numeros.rendimentos,
    resgates: numeros.resgates,
    impostos_tarifas: numeros.impostosTarifas,
    saldo_final: numeros.saldoFinal,
    origem: numeros.origem,
  }
  const item: ItemExtraido = {
    kind: 'aplicacao',
    ordem: 0,
    linha_origem: null,
    pagina: null,
    secao: 'sumario',
    texto_origem: null,
    classificacao: ajustada.classificacao,
    codigo_conta: null,
    descricao_origem: 'Extrato da conta de investimento',
    fundo_sugerido_id: aplicacaoId,
    rubrica_sugerida_id: null,
    confianca: ajustada.confianca,
    justificativa: aplicacaoId
      ? 'fundo de aplicacao financeira ativo do condominio'
      : 'condominio sem fundo de aplicacao financeira ativo',
    dados,
    problemas,
    tupla_semantica: tuplaAplicacao(competencia || competenciaEsperada, aplicacaoId, numeros.saldoAnterior, numeros.saldoFinal),
  }

  const pendencias: PendenciaExtraida[] = []
  if (!aplicacaoId) {
    pendencias.push({
      codigo: 'aplicacao_sem_fundo',
      titulo: 'Extrato de aplicacao sem fundo de destino',
      descricao: 'Nao existe fundo ativo com natureza aplicacao_financeira; a posicao nao pode ser compilada.',
      gravidade: 'alta',
      referencia: 'aplicacao:fundo',
      item_ordem: 0,
    })
  }
  const semDados = problemas.filter((p) => p.startsWith('campo_obrigatorio_ausente') || p === 'equacao_invalida')
  if (semDados.length) {
    pendencias.push({
      codigo: 'aplicacao_dados_insuficientes',
      titulo: 'Extrato de aplicacao com dados insuficientes',
      descricao: `Problemas: ${semDados.join(', ')}.`,
      gravidade: 'alta',
      referencia: 'aplicacao:sumario',
      item_ordem: 0,
    })
  }
  if (competencia && competenciaEsperada && competencia !== competenciaEsperada) {
    pendencias.push({
      codigo: 'competencia_divergente',
      titulo: 'Competencia da aplicacao difere da competencia da fonte',
      descricao: `Documento declara ${competencia}; fonte aponta ${competenciaEsperada}.`,
      gravidade: 'alta',
      referencia: 'competencia:aplicacao',
    })
  }

  return {
    tipoDocumento: 'extrato_aplicacao',
    tipoDetectado: 'aplicacao',
    competencia,
    periodo,
    itens: [item],
    pendencias,
    observacoes,
    limitacoes: problemas.length > 0,
    declarado,
    valido: true,
    erro: null,
  }
}

export function extrairAplicacao(
  linhas: string[],
  referencias: ReferenciasExtracao,
  competenciaEsperada: string | null,
  paginaDeLinha: number[] = [],
): ResultadoExtracao {
  const textoCompleto = linhas.join('\n')
  const normTexto = normalizar(textoCompleto)
  const paginas = paginasDe(linhas, paginaDeLinha)
  const competenciaTexto = competenciaDeTexto(textoCompleto)
  const periodo = periodoDeTexto(textoCompleto)

  const rotulado =
    normTexto.includes('EXTRATO DA CONTA INVESTIMENTO') &&
    (normTexto.includes('SUMARIO') || RE_CONTA_CORRENTE_MOVIMENTACAO.test(normTexto))

  if (rotulado) {
    const sumario = lerSumario(linhas)
    if (!sumario || sumario.totalAnterior === null || sumario.totalAtual === null) {
      throw new DocumentoInvalidoError(
        'aplicacao_sumario_ilegivel',
        'o Sumario do extrato de aplicacao nao tem os saldos totais legiveis',
      )
    }
    const conta = lerContaCorrente(linhas)
    const fundos = lerFundos(linhas)
    const totalFundos = lerTotalEmFundos(linhas)
    const creditos = conta.creditos || 0
    const debitos = Math.abs(conta.debitos || 0)
    const resgatesInternos = conta.resgatesInternos || fundos.resgatesInternos
    const aplicacoesInternas = conta.aplicacoesInternas || fundos.aplicacoesInternas
    const aportes = arredondar(creditos - resgatesInternos)
    const resgates = arredondar(debitos - aplicacoesInternas)
    const rendimentos = totalFundos.variacaoNominal
    const declarado = {
      sumario_total_anterior: sumario.totalAnterior,
      sumario_total_atual: sumario.totalAtual,
      sumario_conta_corrente_anterior: sumario.contaCorrenteAnterior,
      sumario_conta_corrente_atual: sumario.contaCorrenteAtual,
      sumario_fundos_anterior: sumario.fundosAnterior,
      sumario_fundos_atual: sumario.fundosAtual,
      conta_corrente_posicao: conta.posicaoFinal,
      total_em_fundos_bruto: totalFundos.saldoBruto,
      total_em_fundos_liquido: totalFundos.saldoLiquido,
      variacao_nominal: totalFundos.variacaoNominal,
      resgates_internos: resgatesInternos,
      aplicacoes_internas: aplicacoesInternas,
      creditos_conta_corrente: conta.creditos,
      debitos_conta_corrente: conta.debitos,
      layout: 'rotulado',
    }
    return montarSaida(
      competenciaTexto,
      periodo ? { inicio: periodo.inicio, fim: periodo.fim } : null,
      {
        saldoAnterior: sumario.totalAnterior,
        saldoFinal: sumario.totalAtual,
        aportes,
        rendimentos,
        resgates,
        impostosTarifas: 0,
        origem: 'extrato',
      },
      declarado,
      referencias,
      competenciaEsperada,
      [
        `aplicacao: layout rotulado; ${linhas.length} linha(s) de texto`,
        `aplicacao: aportes ${aportes.toFixed(2)}; resgates ${resgates.toFixed(2)}; rendimentos ${rendimentos === null ? 'ausente' : rendimentos.toFixed(2)}`,
      ],
    )
  }

  // Layout numerico (rotulos vetorizados).
  const blocos = blocosDoSumario(paginas)
  if (!blocos) {
    throw new DocumentoInvalidoError(
      'aplicacao_ilegivel',
      'o PDF nao tem o Sumario rotulado nem os tres blocos numericos; peca nova emissao ao banco',
    )
  }
  const { contaCorrente, fundos, total } = blocos
  const totalFundos = totalEmFundosNumerico(paginas, fundos)
  if (!totalFundos) {
    throw new DocumentoInvalidoError(
      'aplicacao_total_fundos_ilegivel',
      'a linha Total em fundos nao fecha bruto - IR = liquido',
    )
  }
  const saldoAnterior = total[1]
  const saldoFinal = total[3]
  const contaCorrenteAnterior = arredondar(total[1] - fundos[1])
  const contaCorrenteFinal = arredondar(total[3] - fundos[3])
  if (Math.abs(contaCorrenteAnterior - contaCorrenteFinal) > 0.02) {
    throw new DocumentoInvalidoError(
      'aplicacao_conta_corrente_mudou',
      'a conta corrente mudou no mes e as movimentacoes nao podem ser lidas neste layout',
    )
  }
  if (Math.abs((saldoFinal - saldoAnterior) - totalFundos.variacao) > 0.02) {
    throw new DocumentoInvalidoError(
      'aplicacao_variacao_nao_fecha',
      'a variacao dos fundos nao bate com a variacao do patrimonio',
    )
  }
  const competencia = competenciaDasPaginas(paginas) || competenciaTexto
  const declarado = {
    sumario_total_anterior: saldoAnterior,
    sumario_total_atual: saldoFinal,
    sumario_conta_corrente_anterior: contaCorrenteAnterior,
    sumario_conta_corrente_atual: contaCorrenteFinal,
    sumario_fundos_anterior: fundos[1],
    sumario_fundos_atual: fundos[3],
    total_em_fundos_bruto: fundos[2],
    total_em_fundos_liquido: totalFundos.liquido,
    variacao_nominal: totalFundos.variacao,
    conta_corrente_bloco: contaCorrente,
    layout: 'numerico',
  }
  return montarSaida(
    competencia,
    null,
    {
      saldoAnterior,
      saldoFinal,
      aportes: 0,
      rendimentos: totalFundos.variacao,
      resgates: 0,
      impostosTarifas: 0,
      origem: 'extrato',
    },
    declarado,
    referencias,
    competenciaEsperada,
    [`aplicacao: layout numerico; saldo anterior ${saldoAnterior.toFixed(2)}; saldo final ${saldoFinal.toFixed(2)}`],
  )
}

/**
 * Caminho tabular (XLS/XLSX/CSV). Aceita:
 * - colunas canonicas de resumo (saldo_anterior, saldo_final, aportes, ...);
 * - ou linhas com SALDO ANTERIOR / SALDO FINAL e movimentos datados.
 */
export function extrairAplicacaoTabular(
  linhas: unknown[][],
  referencias: ReferenciasExtracao,
  competenciaEsperada: string | null,
): ResultadoExtracao {
  if (!linhas.length) {
    throw new DocumentoInvalidoError('aplicacao_planilha_vazia', 'a planilha de aplicacao esta vazia')
  }

  const achados = {
    saldo_anterior: null as number | null,
    saldo_final: null as number | null,
    aportes: null as number | null,
    rendimentos: null as number | null,
    resgates: null as number | null,
    impostos_tarifas: null as number | null,
  }
  let competencia: string | null = null
  let periodo: { inicio: string; fim: string } | null = null
  let cabecalho = -1
  let mapa: Record<string, number> = {}

  for (let i = 0; i < Math.min(15, linhas.length); i++) {
    const rotulos = (linhas[i] || []).map((c) => normalizar(c))
    const indice = (nome: string) => rotulos.findIndex((r) => r.includes(nome))
    const candidato = {
      saldo_anterior: indice('SALDO ANTERIOR'),
      saldo_final: indice('SALDO FINAL'),
      aportes: indice('APORTES'),
      rendimentos: indice('RENDIMENTOS'),
      resgates: indice('RESGATES'),
      impostos_tarifas: indice('IMPOSTOS') >= 0 ? indice('IMPOSTOS') : indice('TARIFAS'),
    }
    if (candidato.saldo_anterior >= 0 && candidato.saldo_final >= 0) {
      cabecalho = i
      mapa = candidato
      break
    }
  }

  if (cabecalho >= 0) {
    const valores = linhas[cabecalho + 1] || []
    const ler = (campo: string) => {
      const idx = mapa[campo]
      return idx >= 0 && idx < valores.length ? valorDaCelula(valores[idx]) : null
    }
    achados.saldo_anterior = ler('saldo_anterior')
    achados.saldo_final = ler('saldo_final')
    achados.aportes = ler('aportes')
    achados.rendimentos = ler('rendimentos')
    achados.resgates = ler('resgates')
    achados.impostos_tarifas = ler('impostos_tarifas')
  } else {
    // Linhas de extrato: SALDO ANTERIOR / SALDO FINAL e movimentos.
    let aportes = 0
    let resgates = 0
    let movimentos = 0
    for (let i = 0; i < linhas.length; i++) {
      const linha = linhas[i] || []
      const juntas = normalizar(linha.map((c) => texto(c)).join(' '))
      if (juntas.includes('SALDO ANTERIOR')) {
        const numeros = valoresBR(juntas)
        if (numeros.length) achados.saldo_anterior = numeros[numeros.length - 1]
        continue
      }
      if (juntas.includes('SALDO FINAL')) {
        const numeros = valoresBR(juntas)
        if (numeros.length) achados.saldo_final = numeros[numeros.length - 1]
        continue
      }
      const temData = linha.some((c) => dataBR(texto(c)) !== null)
      if (!temData) continue
      const numeros = linha.flatMap((c) => (typeof c === 'number' ? [c] : valoresBR(texto(c))))
      if (!numeros.length) continue
      const valor = numeros[numeros.length - 1]
      if (juntas.includes('RESGATE')) resgates += Math.abs(valor)
      else aportes += Math.abs(valor)
      movimentos++
    }
    if (movimentos > 0) {
      achados.aportes = arredondar(aportes)
      achados.resgates = arredondar(resgates)
    }
  }

  for (const linha of linhas.slice(0, 8)) {
    const juntas = (linha || []).map((c) => texto(c)).join(' ')
    competencia = competencia || competenciaDeTexto(juntas)
    const p = periodoDeTexto(juntas)
    if (p) periodo = { inicio: p.inicio, fim: p.fim }
  }

  if (achados.saldo_anterior === null && achados.saldo_final === null) {
    throw new DocumentoInvalidoError(
      'aplicacao_planilha_sem_saldos',
      'a planilha nao tem saldo anterior nem saldo final reconheciveis',
    )
  }

  return montarSaida(
    competencia,
    periodo,
    {
      saldoAnterior: achados.saldo_anterior,
      saldoFinal: achados.saldo_final,
      aportes: achados.aportes,
      rendimentos: achados.rendimentos,
      resgates: achados.resgates,
      impostosTarifas: achados.impostos_tarifas ?? 0,
      origem: 'planilha_historica',
    },
    { ...achados, layout: 'tabular' },
    referencias,
    competenciaEsperada,
    [`aplicacao: layout tabular; ${linhas.length} linha(s)`],
  )
}
