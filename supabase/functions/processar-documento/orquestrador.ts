/* ============================================================================
   ORQUESTRADOR DO EXTRATOR CANONICO (E6.7.2-B3)

   Recebe o conteudo JA LIDO (matriz de planilha ou linhas de texto do PDF),
   escolhe o extrator, valida cada item, gera pendencias explicativas e
   atribui a chave natural estavel.

   Nao conhece banco, Storage, pdfjs nem XLSX: essas portas ficam em
   `index.ts`. Assim o nucleo roda em Deno e em `node --test`.
   ============================================================================ */

import { DocumentoInvalidoError } from './erros.ts'
import { chaveNatural, normalizar, texto } from './util.ts'
import {
  classificarPorProblemas,
  type ItemExtraido,
  type PendenciaExtraida,
  type ReferenciasExtracao,
  type ResultadoExtracao,
  validarItem,
} from './contrato.ts'
import { extrairExtrato } from './extratores/extrato.ts'
import { extrairBalancete } from './extratores/balancete.ts'
import { extrairCaixa } from './extratores/caixa.ts'
import { extrairAplicacao, extrairAplicacaoTabular } from './extratores/aplicacao.ts'

export type EntradaExtracao = {
  tipoDocumento: string
  extensao: string
  nomeArquivo: string
  competenciaEsperada: string | null
  referencias: ReferenciasExtracao
  planilha?: unknown[][]
  linhasPdf?: string[]
  paginaDeLinha?: number[]
  saldoBalancete?: number | null
}

type Familia = 'extrato' | 'balancete' | 'caixa' | 'aplicacao' | 'desconhecida'

function familiaDoTipo(tipo: string): Familia {
  switch (normalizar(tipo)) {
    case 'EXTRATO':
    case 'EXTRATO_MENSAL':
    case 'LANCAMENTO':
      return 'extrato'
    case 'BALANCETE':
    case 'BALANCETE_PDF':
    case 'PLANILHA_RESUMO':
      return 'balancete'
    case 'DESPESAS_LOCAIS':
    case 'CAIXA_LOCAL':
    case 'CAIXA':
      return 'caixa'
    case 'EXTRATO_APLICACAO':
    case 'APLICACAO_BTG':
    case 'APLICACAO':
      return 'aplicacao'
    default:
      return 'desconhecida'
  }
}

function detectarFamilia(entrada: EntradaExtracao): Familia {
  const declarada = familiaDoTipo(entrada.tipoDocumento)
  if (declarada !== 'desconhecida') return declarada

  if (entrada.planilha?.length) {
    const cabecalho = entrada.planilha
      .slice(0, 12)
      .map((linha) => normalizar((linha || []).map((c) => texto(c)).join(' ')))
      .join('\n')
    if (/SALDO ANTERIOR/.test(cabecalho) && /SALDO FINAL/.test(cabecalho)) {
      return /APORTES|RENDIMENTOS|RESGATES/.test(cabecalho) ? 'aplicacao' : 'extrato'
    }
    if (/CONTA/.test(cabecalho) && /HISTORICO/.test(cabecalho) && /DEBITO|CREDITO/.test(cabecalho)) {
      return 'extrato'
    }
  }

  if (entrada.linhasPdf?.length) {
    const conteudo = normalizar(entrada.linhasPdf.join('\n'))
    if (/EXTRATO DA CONTA INVESTIMENTO|BTG PACTUAL|SUMARIO\s*-\s*DISTRIBUICAO/.test(conteudo)) {
      return 'aplicacao'
    }
    if (/CONTA\s+DESPESAS\s+LOCAIS|SALDO\s+DA\s+CONTA\s+DESPESAS\s+LOCAIS/.test(conteudo)) {
      return 'caixa'
    }
    if (/BALANCETE|RESUMO\s+FINANCEIRO|COMPOSICAO\s+DE\s+ARRECADACAO/.test(conteudo)) {
      return 'balancete'
    }
  }
  return 'desconhecida'
}

function pendenciaDocumentoInvalido(erro: DocumentoInvalidoError): ResultadoExtracao {
  return {
    tipoDocumento: 'desconhecido',
    tipoDetectado: 'invalido',
    competencia: null,
    periodo: null,
    itens: [],
    pendencias: [
      {
        codigo: 'documento_invalido',
        titulo: 'Documento nao reconhecido',
        descricao: `${erro.codigo}: ${erro.detalhe}`,
        gravidade: 'alta',
        referencia: 'documento:invalido',
      },
    ],
    observacoes: [`documento invalido: ${erro.codigo}`],
    limitacoes: true,
    declarado: {},
    valido: false,
    erro: `${erro.codigo}: ${erro.detalhe}`,
  }
}

function adicionarPendenciaUnica(pendencias: PendenciaExtraida[], nova: PendenciaExtraida): void {
  const existe = pendencias.some(
    (p) => p.codigo === nova.codigo && p.referencia === nova.referencia,
  )
  if (!existe) pendencias.push(nova)
}

function codigoDoProblema(problema: string): { codigo: string; gravidade: 'baixa' | 'media' | 'alta' } {
  if (
    problema === 'valor_ausente' ||
    problema === 'data_ausente' ||
    problema === 'historico_ausente' ||
    problema.startsWith('campo_obrigatorio_ausente') ||
    problema.startsWith('campo_numerico_invalido') ||
    problema === 'dados_insuficientes'
  ) {
    return { codigo: 'dados_insuficientes', gravidade: 'alta' }
  }
  if (problema === 'debito_e_credito_simultaneos' || problema === 'descricao_ambigua') {
    return { codigo: 'item_ambiguo', gravidade: 'media' }
  }
  if (problema === 'equacao_invalida') {
    return { codigo: 'equacao_invalida', gravidade: 'alta' }
  }
  if (problema === 'secao_invalida' || problema === 'natureza_invalida') {
    return { codigo: 'estrutura_invalida', gravidade: 'alta' }
  }
  if (problema === 'kind_divergente') {
    return { codigo: 'estrutura_invalida', gravidade: 'alta' }
  }
  return { codigo: 'item_com_problema', gravidade: 'media' }
}

/**
 * Valida e enriquece o resultado: rastreabilidade, pendencias por item,
 * divergencia de competencia e deduplicacao de pendencias.
 */
function consolidar(resultado: ResultadoExtracao, entrada: EntradaExtracao): ResultadoExtracao {
  const pendencias = [...resultado.pendencias]
  const mantidos: ItemExtraido[] = []

  for (const item of resultado.itens) {
    const problemas = [...new Set([...item.problemas, ...validarItem(item)])]
    item.problemas = problemas
    const ajustada = classificarPorProblemas(item.classificacao, problemas, item.confianca)
    item.classificacao = ajustada.classificacao
    item.confianca = ajustada.confianca

    item.dados.rastreabilidade = {
      linha_origem: item.linha_origem,
      pagina: item.pagina,
      secao: item.secao,
      texto_origem: item.texto_origem,
      justificativa: item.justificativa,
      confianca: item.confianca,
      classificacao_original: item.classificacao,
      nome_arquivo: entrada.nomeArquivo,
    }

    for (const problema of problemas) {
      const { codigo, gravidade } = codigoDoProblema(problema)
      adicionarPendenciaUnica(pendencias, {
        codigo,
        titulo: tituloDaPendencia(codigo),
        descricao: `Item ${item.ordem} (${item.kind}) na linha ${item.linha_origem ?? '?'}: ${problema}.`,
        gravidade,
        referencia: `item:${item.ordem}:${codigo}`,
        item_ordem: item.ordem,
        item_pagina: item.pagina,
      })
    }

    // Item COMPLEMENTAR sem campo obrigatorio nao vai para a compilacao: ela
    // preencheria ausencia com zero ou ignoraria em silencio. O texto de
    // origem fica preservado na pendencia. `lancamento` NAO e' descartado aqui:
    // ele segue para o staging com a classificacao pendente (fluxo B2.3).
    if (item.kind !== 'lancamento' && deveDescartarComplementar(item, problemas)) {
      adicionarPendenciaUnica(pendencias, {
        codigo: 'item_nao_compilavel',
        titulo: 'Item complementar sem campos obrigatorios',
        descricao:
          `Item ${item.ordem} (${item.kind}) nao sera enviado a compilacao.` +
          ` Original: ${(item.texto_origem || item.descricao_origem || 'sem texto').slice(0, 300)}`,
        gravidade: 'alta',
        referencia: `item:${item.ordem}:item_nao_compilavel`,
        item_ordem: item.ordem,
        item_pagina: item.pagina,
      })
      continue
    }
    mantidos.push(item)
  }

  // Codigos de conta sem mapeamento: uma pendencia por codigo unico.
  const codigosDesconhecidos = [
    ...new Set(
      mantidos
        .filter((i) => i.kind === 'lancamento' && i.classificacao === 'desconhecido' && i.codigo_conta)
        .map((i) => String(i.codigo_conta)),
    ),
  ]
  for (const codigo of codigosDesconhecidos) {
    adicionarPendenciaUnica(pendencias, {
      codigo: 'codigo_sem_mapeamento',
      titulo: 'Codigo de conta sem mapeamento',
      descricao: `O codigo ${codigo} nao esta em contas_origem; a linha foi preservada como pendente.`,
      gravidade: 'media',
      referencia: `codigo:${codigo}`,
    })
  }

  if (
    resultado.competencia &&
    entrada.competenciaEsperada &&
    resultado.competencia !== entrada.competenciaEsperada
  ) {
    adicionarPendenciaUnica(pendencias, {
      codigo: 'competencia_divergente',
      titulo: 'Competencia do documento difere da competencia da fonte',
      descricao: `Documento declara ${resultado.competencia}; fonte aponta ${entrada.competenciaEsperada}.`,
      gravidade: 'alta',
      referencia: 'competencia:documento',
    })
  }

  if (resultado.limitacoes && !pendencias.some((p) => p.codigo === 'extracao_parcial')) {
    adicionarPendenciaUnica(pendencias, {
      codigo: 'extracao_parcial',
      titulo: 'Extracao parcial do documento',
      descricao: 'Parte do conteudo nao pode ser extraida automaticamente; revisao humana necessaria.',
      gravidade: 'media',
      referencia: 'documento:extracao_parcial',
    })
  }

  return { ...resultado, itens: mantidos, pendencias }
}

/** Complementar que a compilacao consumiria com zero/ignoraria em silencio. */
function deveDescartarComplementar(item: ItemExtraido, problemas: string[]): boolean {
  if (item.kind === 'aplicacao' && problemas.includes('aplicacao_sem_fundo')) return true
  return problemas.some(
    (p) =>
      p.startsWith('campo_obrigatorio_ausente') ||
      p.startsWith('campo_numerico_invalido') ||
      p === 'kind_divergente' ||
      p === 'secao_invalida' ||
      p === 'natureza_invalida',
  )
}

function tituloDaPendencia(codigo: string): string {
  switch (codigo) {
    case 'dados_insuficientes':
      return 'Item com dados insuficientes'
    case 'item_ambiguo':
      return 'Item ambiguo'
    case 'equacao_invalida':
      return 'Equacao do documento nao fecha'
    case 'estrutura_invalida':
      return 'Item fora do contrato canonico'
    default:
      return 'Item com problema de extracao'
  }
}

/** Atribui a chave natural estavel (mesma tupla -> mesma chave). */
export async function atribuirChaves(resultado: ResultadoExtracao): Promise<ResultadoExtracao> {
  const ocorrencias = new Map<string, number>()
  for (const item of resultado.itens) {
    const n = (ocorrencias.get(item.tupla_semantica) || 0) + 1
    ocorrencias.set(item.tupla_semantica, n)
    item.chave_natural = await chaveNatural(item.tupla_semantica, n)
  }
  return resultado
}

/** Executa a extracao canonica de um documento. */
export async function extrairDocumento(entrada: EntradaExtracao): Promise<ResultadoExtracao> {
  const familia = detectarFamilia(entrada)
  if (familia === 'desconhecida') {
    return pendenciaDocumentoInvalido(
      new DocumentoInvalidoError(
        'tipo_documento_desconhecido',
        `tipo declarado "${entrada.tipoDocumento}" e conteudo nao reconhecido`,
      ),
    )
  }

  let resultado: ResultadoExtracao
  try {
    switch (familia) {
      case 'extrato': {
        if (!entrada.planilha?.length) {
          throw new DocumentoInvalidoError(
            'extrato_sem_planilha',
            'o extrato mensal exige planilha .xls/.xlsx',
          )
        }
        resultado = extrairExtrato(entrada.planilha, entrada.referencias, entrada.competenciaEsperada)
        break
      }
      case 'balancete': {
        if (!entrada.linhasPdf?.length) {
          throw new DocumentoInvalidoError(
            'balancete_sem_texto',
            'o balancete exige PDF com camada de texto',
          )
        }
        resultado = extrairBalancete(
          entrada.linhasPdf,
          entrada.referencias,
          entrada.competenciaEsperada,
          entrada.paginaDeLinha,
        )
        break
      }
      case 'caixa': {
        if (!entrada.linhasPdf?.length) {
          throw new DocumentoInvalidoError(
            'caixa_sem_texto',
            'a conta de despesas locais exige PDF com camada de texto',
          )
        }
        resultado = extrairCaixa(
          entrada.linhasPdf,
          entrada.referencias,
          entrada.competenciaEsperada,
          entrada.saldoBalancete ?? null,
          entrada.paginaDeLinha,
        )
        break
      }
      case 'aplicacao': {
        if (entrada.planilha?.length) {
          resultado = extrairAplicacaoTabular(
            entrada.planilha,
            entrada.referencias,
            entrada.competenciaEsperada,
          )
        } else if (entrada.linhasPdf?.length) {
          resultado = extrairAplicacao(
            entrada.linhasPdf,
            entrada.referencias,
            entrada.competenciaEsperada,
            entrada.paginaDeLinha,
          )
        } else {
          throw new DocumentoInvalidoError(
            'aplicacao_sem_conteudo',
            'o extrato de aplicacao exige PDF, XLS, XLSX ou CSV',
          )
        }
        break
      }
    }
  } catch (erro) {
    if (erro instanceof DocumentoInvalidoError) return pendenciaDocumentoInvalido(erro)
    const detalhe = erro instanceof Error ? erro.message : String(erro)
    return pendenciaDocumentoInvalido(
      new DocumentoInvalidoError('falha_extracao', detalhe.slice(0, 300)),
    )
  }

  const consolidado = consolidar(resultado, entrada)
  return atribuirChaves(consolidado)
}

/** Somente itens `kind='lancamento'` podem ir ao staging. */
export function itensPromoviveis(resultado: ResultadoExtracao): ItemExtraido[] {
  return resultado.itens.filter((i) => i.kind === 'lancamento')
}

/** Itens complementares alimentam a compilacao, nunca o staging. */
export function itensComplementares(resultado: ResultadoExtracao): ItemExtraido[] {
  return resultado.itens.filter((i) => i.kind !== 'lancamento')
}
