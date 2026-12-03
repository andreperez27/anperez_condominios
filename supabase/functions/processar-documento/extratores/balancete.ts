/* ============================================================================
   EXTRATOR DO BALANCETE (PDF textual da administradora)

   Porte do parser Python (`parsers/balancete.py`):
   - composicao de arrecadacao, receitas/despesas ordinarias e extraordinarias;
   - RESUMO FINANCEIRO por fundo (saldos, creditos, debitos, saldo);
   - a linha SALDO FINAL e' o TOTAL do documento e NAO vira serie;
   - o saldo do caixa local e' declarado para conferencia, nao vira item.

   Saida: itens `kind='serie'` e `kind='composicao'`. Nenhum item de
   balancete vira lancamento.
   ============================================================================ */

import { DocumentoInvalidoError } from '../erros.ts'
import {
  arredondar,
  competenciaDeTexto,
  limparTexto,
  normalizar,
  periodoDeTexto,
  texto,
  valoresBR,
} from '../util.ts'
import {
  classificarPorProblemas,
  fundoDaRubrica,
  rubricaPorAlias,
  SECOES_COMPOSICAO,
  type Classificacao,
  type ItemExtraido,
  type PendenciaExtraida,
  type ReferenciasExtracao,
  type ResultadoExtracao,
} from '../contrato.ts'

const SECOES: Array<{ nome: string; padrao: RegExp }> = [
  { nome: 'arrecadacao', padrao: /COMPOSI.+\s+DE\s+ARRECADA/ },
  { nome: 'receitas_ordinarias', padrao: /COMPOSI.+\s+RECEITAS\s+ORDIN/ },
  { nome: 'despesas_ordinarias', padrao: /COMPOSI.+\s+DESPESAS\s+ORDIN/ },
  { nome: 'acordos', padrao: /RESUMO\s+DE\s+ACORDOS/ },
  { nome: 'receitas_extraordinarias', padrao: /RECEBIMENTO\s+DE\s+CONTAS\s+EXTRAORDIN/ },
  { nome: 'despesas_extraordinarias', padrao: /DESPESAS\s+DE\s+CONTAS\s+EXTRAORDIN/ },
  { nome: 'inadimplencia', padrao: /RESUMO\s+DE\s+INADIMPL/ },
  { nome: 'cotas_em_aberto', padrao: /RESUMO\s+COTAS\s+EM\s+ABERTO/ },
  { nome: 'resumo_financeiro', padrao: /^RESUMO\s+FINANCEIRO$/ },
  { nome: 'saldo_caixa_local', padrao: /SALDO\s+CAIXA\s+LOCAL/ },
  { nome: 'saldos_bancarios', padrao: /SALDO\s+EM\s+CONTAS\s+BANC/ },
]

const RE_VALOR = /-?\d{1,3}(?:\.\d{3})*,\d{2}/

function descricaoAtePrimeiroValor(linha: string): { descricao: string; valores: number[] } {
  const valores = valoresBR(linha)
  const achado = RE_VALOR.exec(linha)
  if (!achado) return { descricao: limparTexto(linha), valores }
  return { descricao: limparTexto(linha.slice(0, achado.index)), valores }
}

function tuplaSerie(bloco: string, alias: string, competencia: string | null, saldo: number): string {
  return ['serie', competencia || '', bloco, normalizar(alias), saldo.toFixed(2)].join('|')
}

function tuplaComposicao(
  secao: string,
  categoria: string,
  natureza: string,
  valor: number,
  competencia: string | null,
): string {
  return ['composicao', competencia || '', secao, normalizar(categoria), natureza, valor.toFixed(2)].join('|')
}

export function extrairBalancete(
  linhas: string[],
  referencias: ReferenciasExtracao,
  competenciaEsperada: string | null,
  paginaDeLinha: number[] = [],
): ResultadoExtracao {
  const textoCompleto = linhas.join('\n')
  const competencia = competenciaDeTexto(textoCompleto)
  const periodo = periodoDeTexto(textoCompleto)

  const itens: ItemExtraido[] = []
  const pendencias: PendenciaExtraida[] = []
  const observacoes: string[] = []
  const totaisImpressos: Record<string, number | null> = {}
  const resumoFinanceiro: Array<Record<string, unknown>> = []
  let saldoFinalBalancete: number | null = null
  let saldoCaixaLocal: number | null = null

  let secaoAtual: string | null = null
  let coletandoResumo = false
  let ordem = 0

  const pagina = (i: number) => paginaDeLinha[i] ?? null

  for (let i = 0; i < linhas.length; i++) {
    const linha = linhas[i]
    const norm = normalizar(linha)
    if (!norm) continue
    if (norm.includes('PAG.') || norm.includes('BALANCETE MENSAL')) continue

    if (/DESCRI.+\s+SALDO\s+ANT/.test(norm)) {
      coletandoResumo = true
      continue
    }

    const secaoDetectada = SECOES.find((s) => s.padrao.test(norm))?.nome || null
    if (secaoDetectada) {
      secaoAtual = secaoDetectada
      coletandoResumo = false
      if (secaoDetectada !== 'saldo_caixa_local') continue
    }

    if (secaoAtual && SECOES_COMPOSICAO.includes(secaoAtual)) {
      const { descricao, valores } = descricaoAtePrimeiroValor(linha)
      if (!descricao || !valores.length) continue
      const normDesc = normalizar(descricao)
      if (normDesc.includes('COMPOSI') || normDesc.includes('RESUMO') || normDesc.includes('DESCRI')) {
        continue
      }
      const valor = valores[valores.length - 1]
      if (normDesc.startsWith('TOTAL')) {
        totaisImpressos[secaoAtual] = valor
        continue
      }
      const natureza = secaoAtual.startsWith('receitas') || secaoAtual === 'arrecadacao'
        ? 'credito'
        : 'debito'
      const rubrica = rubricaPorAlias(referencias, 'balancete', descricao)
      const fundo = rubrica?.fundo_padrao || null
      const problemas: string[] = []
      if (valor < 0) problemas.push('valor_negativo_em_composicao')
      const ajustada = classificarPorProblemas(
        rubrica ? 'reconhecido' : 'inferido',
        problemas,
        rubrica ? 1 : 0.5,
      )
      const dados: Record<string, unknown> = {
        kind: 'composicao',
        secao: secaoAtual,
        categoria: descricao,
        natureza,
        valor: arredondar(Math.abs(valor)),
        rubrica_id: rubrica?.id || null,
        fundo_id: fundo,
      }
      itens.push({
        kind: 'composicao',
        ordem: ordem++,
        linha_origem: i + 1,
        pagina: pagina(i),
        secao: secaoAtual,
        texto_origem: linha.slice(0, 1000),
        classificacao: ajustada.classificacao as Classificacao,
        codigo_conta: null,
        descricao_origem: descricao,
        fundo_sugerido_id: fundo,
        rubrica_sugerida_id: rubrica?.id || null,
        confianca: ajustada.confianca,
        justificativa: rubrica
          ? 'alias do balancete resolvido em rubrica_aliases'
          : 'categoria do balancete sem alias canonico',
        dados,
        problemas,
        tupla_semantica: tuplaComposicao(secaoAtual, descricao, natureza, Math.abs(valor), competencia || competenciaEsperada),
      })
      continue
    }

    if (secaoAtual === 'resumo_financeiro' && coletandoResumo) {
      const valores = valoresBR(linha)
      if (valores.length < 4) continue
      const { descricao } = descricaoAtePrimeiroValor(linha)
      if (!descricao) continue
      const saldoAnterior = valores[0]
      const creditos = valores[1]
      const debitos = Math.abs(valores[2])
      const saldo = valores[3]

      if (normalizar(descricao) === 'SALDO FINAL') {
        saldoFinalBalancete = saldo
        continue
      }

      const rubrica = rubricaPorAlias(referencias, 'balancete', descricao)
      const fundo = rubrica?.fundo_padrao || null
      const dados: Record<string, unknown> = {
        kind: 'serie',
        bloco: 'conta',
        rubrica_alias: descricao,
        rubrica_id: rubrica?.id || null,
        fundo_id: fundo,
        saldo_anterior: arredondar(saldoAnterior),
        creditos: arredondar(creditos),
        debitos: arredondar(debitos),
        saldo: arredondar(saldo),
      }
      const ajustada = classificarPorProblemas(
        rubrica ? 'reconhecido' : 'inferido',
        [],
        rubrica ? 1 : 0.6,
      )
      itens.push({
        kind: 'serie',
        ordem: ordem++,
        linha_origem: i + 1,
        pagina: pagina(i),
        secao: 'resumo_financeiro',
        texto_origem: linha.slice(0, 1000),
        classificacao: ajustada.classificacao,
        codigo_conta: null,
        descricao_origem: descricao,
        fundo_sugerido_id: fundo,
        rubrica_sugerida_id: rubrica?.id || null,
        confianca: ajustada.confianca,
        justificativa: rubrica
          ? 'linha do resumo financeiro com alias canonico'
          : 'linha do resumo financeiro sem alias canonico',
        dados,
        problemas: [],
        tupla_semantica: tuplaSerie('conta', descricao, competencia || competenciaEsperada, saldo),
      })
      resumoFinanceiro.push({
        descricao,
        saldo_anterior: arredondar(saldoAnterior),
        creditos: arredondar(creditos),
        debitos: arredondar(debitos),
        saldo: arredondar(saldo),
      })
      continue
    }

    if (secaoAtual === 'saldo_caixa_local') {
      const valores = valoresBR(linha)
      if (valores.length) saldoCaixaLocal = valores[valores.length - 1]
    }
  }

  if (itens.length === 0) {
    throw new DocumentoInvalidoError(
      'balancete_sem_conteudo_reconhecido',
      'o PDF nao tem composicao nem resumo financeiro reconheciveis',
    )
  }

  if (!resumoFinanceiro.length) {
    pendencias.push({
      codigo: 'balancete_sem_resumo_financeiro',
      titulo: 'Balancete sem resumo financeiro legivel',
      descricao: 'A composicao foi lida, mas o resumo financeiro por fundo nao foi encontrado.',
      gravidade: 'alta',
      referencia: 'secao:resumo_financeiro',
    })
  }

  if (competencia && competenciaEsperada && competencia !== competenciaEsperada) {
    pendencias.push({
      codigo: 'competencia_divergente',
      titulo: 'Competencia do balancete difere da competencia da fonte',
      descricao: `Documento declara ${competencia}; fonte aponta ${competenciaEsperada}.`,
      gravidade: 'alta',
      referencia: 'competencia:balancete',
    })
  }
  if (!competencia) {
    pendencias.push({
      codigo: 'competencia_nao_declarada',
      titulo: 'Balancete sem periodo legivel',
      descricao: 'O periodo nao pode ser lido do documento; a competencia da fonte foi mantida.',
      gravidade: 'media',
      referencia: 'competencia:balancete',
    })
  }

  observacoes.push(`balancete: ${linhas.length} linha(s) de texto; ${itens.length} item(ns) estruturado(s)`)
  observacoes.push(`balancete: resumo financeiro com ${resumoFinanceiro.length} fundo(s)`)

  return {
    tipoDocumento: 'balancete',
    tipoDetectado: 'balancete',
    competencia,
    periodo: periodo ? { inicio: periodo.inicio, fim: periodo.fim } : null,
    itens,
    pendencias,
    observacoes,
    limitacoes: !resumoFinanceiro.length || !competencia,
    declarado: {
      totais_impressos: totaisImpressos,
      resumo_financeiro: resumoFinanceiro,
      saldo_final_balancete: saldoFinalBalancete,
      saldo_caixa_local: saldoCaixaLocal,
    },
    valido: true,
    erro: null,
  }
}
