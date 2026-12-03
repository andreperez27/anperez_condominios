/* ============================================================================
   EXTRATOR DA CONTA DE DESPESAS LOCAIS (PDF) — kind='caixa'

   Porte do parser Python (`parsers/despesas_locais.py`):
   - saldo anterior e saldo final vem do RESUMO impresso;
   - creditos (remessas) e debitos sao somados das linhas de movimento;
   - a equacao saldo_anterior + creditos - debitos = saldo_final e' conferida;
   - valores ausentes permanecem NULOS (nunca zero).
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
  type ItemExtraido,
  type PendenciaExtraida,
  type ReferenciasExtracao,
  type ResultadoExtracao,
} from '../contrato.ts'

const RE_SALDO_ANTERIOR = /^SALDO\s+ANTERIOR\b/i
const RE_SALDO_FINAL = /^SALDO\s+DA\s+CONTA\s+DESPESAS\s+LOCAIS\b/i
const RE_LINHA_MOVIMENTO = /^(\d{2}\/\d{2}\/\d{4})\s+(.*)$/
const RE_TOTAL_SEM_ROTULO = /^\s*([\d.]+,\d{2})\s+([\d.]+,\d{2})\s*$/
const RE_NAO_E_DESPESA = /DEVOLU/i
const RE_ENTRADA = /REMESSA|REPOSI/i

function tuplaCaixa(
  competencia: string | null,
  saldoAnterior: number | null,
  creditos: number | null,
  debitos: number | null,
  saldoFinal: number | null,
): string {
  return [
    'caixa',
    competencia || '',
    saldoAnterior === null ? '' : saldoAnterior.toFixed(2),
    creditos === null ? '' : creditos.toFixed(2),
    debitos === null ? '' : debitos.toFixed(2),
    saldoFinal === null ? '' : saldoFinal.toFixed(2),
  ].join('|')
}

export function extrairCaixa(
  linhas: string[],
  referencias: ReferenciasExtracao,
  competenciaEsperada: string | null,
  saldoBalancete: number | null = null,
  paginaDeLinha: number[] = [],
): ResultadoExtracao {
  const textoCompleto = linhas.join('\n')
  const competencia = competenciaDeTexto(textoCompleto)
  const periodo = periodoDeTexto(textoCompleto)

  let saldoAnterior: number | null = null
  let saldoFinal: number | null = null
  let somaDebitos = 0
  let somaCreditos = 0
  let somaNaoDespesas = 0
  let totaisImpressos: { debitos: number | null; creditos: number | null } | null = null
  let movimentos = 0

  for (const linhaBruta of linhas) {
    const linha = texto(linhaBruta)
    if (!linha) continue

    if (RE_SALDO_ANTERIOR.test(linha)) {
      const numeros = valoresBR(linha)
      if (numeros.length) saldoAnterior = arredondar(numeros[numeros.length - 1])
      continue
    }
    if (RE_SALDO_FINAL.test(linha)) {
      const numeros = valoresBR(linha)
      if (numeros.length) saldoFinal = arredondar(numeros[numeros.length - 1])
      continue
    }

    const movimento = RE_LINHA_MOVIMENTO.exec(linha)
    if (!movimento) {
      const totais = RE_TOTAL_SEM_ROTULO.exec(linha)
      if (totais) {
        totaisImpressos = {
          debitos: numerosOuNull(totais[1]),
          creditos: numerosOuNull(totais[2]),
        }
      }
      continue
    }

    const resto = movimento[2]
    const numeros = valoresBR(resto)
    let debito = 0
    let credito = 0
    if (numeros.length === 1) {
      if (RE_ENTRADA.test(resto)) credito = numeros[0]
      else debito = numeros[0]
    } else if (numeros.length >= 2) {
      debito = numeros[numeros.length - 2]
      credito = numeros[numeros.length - 1]
    } else {
      continue
    }
    somaDebitos += debito
    somaCreditos += credito
    movimentos++
    if (RE_NAO_E_DESPESA.test(resto)) somaNaoDespesas += debito
  }

  if (saldoAnterior === null && saldoFinal === null && movimentos === 0) {
    throw new DocumentoInvalidoError(
      'despesas_locais_sem_resumo',
      'o PDF nao tem saldo anterior, saldo final nem movimentos reconheciveis',
    )
  }

  const creditos = arredondar(somaCreditos)
  const debitos = arredondar(somaDebitos)
  const problemas: string[] = []
  if (saldoAnterior === null) problemas.push('campo_obrigatorio_ausente:saldo_anterior')
  if (saldoFinal === null) problemas.push('campo_obrigatorio_ausente:saldo_final')
  if (saldoAnterior !== null && saldoFinal !== null) {
    const calculado = arredondar(saldoAnterior + creditos - debitos)
    if (Math.abs(calculado - saldoFinal) > 0.01) problemas.push('equacao_invalida')
  }

  const ajustada = classificarPorProblemas('reconhecido', problemas, 0.9)
  const dados: Record<string, unknown> = {
    kind: 'caixa',
    saldo_anterior: saldoAnterior,
    creditos_remessas: creditos,
    debitos_despesas: debitos,
    saldo_final: saldoFinal,
    saldo_balancete: saldoBalancete,
  }
  const item: ItemExtraido = {
    kind: 'caixa',
    ordem: 0,
    linha_origem: null,
    pagina: paginaDeLinha.length ? paginaDeLinha[0] ?? null : null,
    secao: 'resumo',
    texto_origem: linhas.slice(0, 10).join(' | ').slice(0, 1000),
    classificacao: ajustada.classificacao,
    codigo_conta: null,
    descricao_origem: 'Conta Despesas Locais',
    fundo_sugerido_id: null,
    rubrica_sugerida_id: null,
    confianca: ajustada.confianca,
    justificativa: 'resumo da conta de despesas locais lido do PDF',
    dados,
    problemas,
    tupla_semantica: tuplaCaixa(competencia || competenciaEsperada, saldoAnterior, creditos, debitos, saldoFinal),
  }

  const pendencias: PendenciaExtraida[] = []
  if (problemas.length) {
    pendencias.push({
      codigo: 'caixa_local_dados_insuficientes',
      titulo: 'Caixa local com dados insuficientes ou equacao invalida',
      descricao: `Problemas: ${[...new Set(problemas)].join(', ')}.`,
      gravidade: 'alta',
      referencia: 'caixa:resumo',
      item_ordem: 0,
      item_pagina: item.pagina,
    })
  }
  if (somaNaoDespesas > 0) {
    pendencias.push({
      codigo: 'caixa_local_devolucoes',
      titulo: 'Caixa local com movimentos que nao sao despesa',
      descricao: `Devolucoes somam ${arredondar(somaNaoDespesas).toFixed(2)}; os debitos foram preservados como no documento.`,
      gravidade: 'baixa',
      referencia: 'caixa:devolucoes',
      item_ordem: 0,
    })
  }
  if (competencia && competenciaEsperada && competencia !== competenciaEsperada) {
    pendencias.push({
      codigo: 'competencia_divergente',
      titulo: 'Competencia do caixa local difere da competencia da fonte',
      descricao: `Documento declara ${competencia}; fonte aponta ${competenciaEsperada}.`,
      gravidade: 'alta',
      referencia: 'competencia:caixa',
    })
  }

  return {
    tipoDocumento: 'despesas_locais',
    tipoDetectado: 'caixa',
    competencia,
    periodo: periodo ? { inicio: periodo.inicio, fim: periodo.fim } : null,
    itens: [item],
    pendencias,
    observacoes: [
      `caixa local: ${movimentos} movimento(s); debitos ${debitos.toFixed(2)}; creditos ${creditos.toFixed(2)}`,
      `caixa local: saldo anterior ${saldoAnterior === null ? 'ausente' : saldoAnterior.toFixed(2)}; saldo final ${saldoFinal === null ? 'ausente' : saldoFinal.toFixed(2)}`,
    ],
    limitacoes: problemas.length > 0,
    declarado: {
      saldo_anterior: saldoAnterior,
      saldo_final: saldoFinal,
      creditos_corpo: creditos,
      debitos_corpo: debitos,
      debitos_nao_despesas: arredondar(somaNaoDespesas),
      totais_impressos: totaisImpressos,
    },
    valido: true,
    erro: null,
  }
}

function numerosOuNull(v: string): number | null {
  const n = valoresBR(v)
  return n.length ? n[0] : null
}
