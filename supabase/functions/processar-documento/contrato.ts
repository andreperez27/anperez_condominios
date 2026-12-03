/* ============================================================================
   CONTRATO CANONICO DO EXTRATOR (E6.7.2-B3)

   `dados.kind` e' o discriminador do destino:
     lancamento -> staging_lancamentos (unico tipo promovivel)
     serie / composicao / caixa / aplicacao -> compilacao

   Este modulo define os tipos, os campos obrigatorios e a validacao de cada
   item. Nao conhece banco, Storage nem PDF.
   ============================================================================ */

import { ausente, normalizar } from './util.ts'

export type Kind = 'lancamento' | 'serie' | 'composicao' | 'caixa' | 'aplicacao'
export type Classificacao = 'reconhecido' | 'inferido' | 'ambiguo' | 'desconhecido'
export type Gravidade = 'baixa' | 'media' | 'alta'

export const KINDS: readonly Kind[] = [
  'lancamento',
  'serie',
  'composicao',
  'caixa',
  'aplicacao',
]

export interface ItemExtraido {
  kind: Kind
  ordem: number
  linha_origem: number | null
  pagina: number | null
  secao: string | null
  texto_origem: string | null
  classificacao: Classificacao
  codigo_conta: string | null
  descricao_origem: string | null
  fundo_sugerido_id: string | null
  rubrica_sugerida_id: string | null
  confianca: number | null
  justificativa: string | null
  dados: Record<string, unknown>
  problemas: string[]
  /** Tupla semantica canonica, usada para a chave natural. */
  tupla_semantica: string
  /** Preenchida pelo orquestrador (sha256 da tupla + ocorrencia). */
  chave_natural?: string
}

export interface PendenciaExtraida {
  codigo: string
  titulo: string
  descricao: string
  gravidade: Gravidade
  referencia: string
  item_ordem?: number
  item_pagina?: number | null
}

export interface ResultadoExtracao {
  /** Tipo declarado na fonte (fonte.tipo_envio). */
  tipoDocumento: string
  /** Tipo efetivamente reconhecido pelo conteudo, quando diferente. */
  tipoDetectado: string
  competencia: string | null
  periodo: { inicio: string; fim: string } | null
  itens: ItemExtraido[]
  pendencias: PendenciaExtraida[]
  observacoes: string[]
  /** Alguma parte do documento nao pode ser lida (nao e' falha total). */
  limitacoes: boolean
  /** Valores declarados no proprio documento (para conferencia, sem virar item). */
  declarado: Record<string, unknown>
  /** Documento invalido: nada e' gravado como item. */
  valido: boolean
  erro: string | null
}

export interface ReferenciaConta {
  id: string
  codigo: string
  descricao_origem: string
  fundo_id: string | null
  rubrica_id: string | null
  ativo: boolean
}

export interface ReferenciaFundo {
  id: string
  codigo: string
  nome: string
  natureza: string
  ativo: boolean
}

export interface ReferenciaRubrica {
  id: string
  codigo: string
  nome: string
  natureza: string
  fundo_padrao: string | null
  ativo: boolean
}

export interface ReferenciaAlias {
  rubrica_id: string
  fonte: string
  alias: string
  contexto: string | null
  ativo: boolean
}

export interface ReferenciasExtracao {
  contas: ReferenciaConta[]
  fundos: ReferenciaFundo[]
  rubricas: ReferenciaRubrica[]
  aliases: ReferenciaAlias[]
  /** Fundo de aplicacao financeira ativo do condominio, se existir. */
  aplicacaoPadraoId: string | null
}

export const REFERENCIAS_VAZIAS: ReferenciasExtracao = {
  contas: [],
  fundos: [],
  rubricas: [],
  aliases: [],
  aplicacaoPadraoId: null,
}

/** Campos obrigatorios por kind, conforme a especificacao B1.3 secao 6. */
export const CAMPOS_OBRIGATORIOS: Record<Kind, readonly string[]> = {
  lancamento: ['data_lancamento', 'historico'],
  serie: ['bloco', 'rubrica_alias', 'saldo_anterior', 'creditos', 'debitos', 'saldo'],
  composicao: ['secao', 'categoria', 'natureza', 'valor'],
  caixa: ['saldo_anterior', 'creditos_remessas', 'debitos_despesas', 'saldo_final'],
  aplicacao: ['aplicacao_id', 'saldo_anterior', 'saldo_final'],
}

/** Secoes aceitas pela tabela balancete_composicao. */
export const SECOES_COMPOSICAO: readonly string[] = [
  'arrecadacao',
  'receitas_ordinarias',
  'despesas_ordinarias',
  'receitas_extraordinarias',
  'despesas_extraordinarias',
]

export function ehKind(v: unknown): v is Kind {
  return typeof v === 'string' && (KINDS as readonly string[]).includes(v)
}

/**
 * Valida um item contra o contrato do seu kind. Devolve a lista de problemas;
 * NAO preenche campo ausente e NAO transforma ausencia em zero.
 */
export function validarItem(item: ItemExtraido): string[] {
  const problemas: string[] = [...item.problemas]
  const dados = item.dados

  if (dados.kind !== item.kind) {
    problemas.push('kind_divergente')
  }

  for (const campo of CAMPOS_OBRIGATORIOS[item.kind]) {
    if (ausente(dados[campo])) problemas.push(`campo_obrigatorio_ausente:${campo}`)
  }

  const exigirNumero = (campo: string) => {
    if (ausente(dados[campo])) return
    if (typeof dados[campo] !== 'number' || !Number.isFinite(dados[campo] as number)) {
      problemas.push(`campo_numerico_invalido:${campo}`)
    }
  }

  switch (item.kind) {
    case 'lancamento': {
      const temValor = !ausente(dados.valor)
      const temDebito = !ausente(dados.debito) && Number(dados.debito) > 0
      const temCredito = !ausente(dados.credito) && Number(dados.credito) > 0
      if (!temValor && !temDebito && !temCredito) problemas.push('valor_ausente')
      if (temDebito && temCredito) problemas.push('debito_e_credito_simultaneos')
      exigirNumero('valor')
      exigirNumero('debito')
      exigirNumero('credito')
      if (ausente(dados.data_lancamento)) problemas.push('data_ausente')
      if (ausente(dados.historico)) problemas.push('historico_ausente')
      break
    }
    case 'serie': {
      for (const campo of ['saldo_anterior', 'creditos', 'debitos', 'saldo']) exigirNumero(campo)
      break
    }
    case 'composicao': {
      if (!SECOES_COMPOSICAO.includes(String(dados.secao || ''))) {
        problemas.push('secao_invalida')
      }
      if (!['credito', 'debito'].includes(String(dados.natureza || ''))) {
        problemas.push('natureza_invalida')
      }
      exigirNumero('valor')
      if (typeof dados.valor === 'number' && dados.valor < 0) {
        problemas.push('valor_negativo_em_composicao')
      }
      break
    }
    case 'caixa': {
      for (const campo of ['saldo_anterior', 'creditos_remessas', 'debitos_despesas', 'saldo_final']) {
        exigirNumero(campo)
      }
      if (
        typeof dados.saldo_anterior === 'number' &&
        typeof dados.creditos_remessas === 'number' &&
        typeof dados.debitos_despesas === 'number' &&
        typeof dados.saldo_final === 'number'
      ) {
        const calculado =
          dados.saldo_anterior + dados.creditos_remessas - dados.debitos_despesas
        if (Math.abs(calculado - dados.saldo_final) > 0.01) {
          problemas.push('equacao_invalida')
        }
      }
      break
    }
    case 'aplicacao': {
      for (const campo of ['saldo_anterior', 'saldo_final']) exigirNumero(campo)
      for (const campo of ['aportes', 'rendimentos', 'resgates', 'impostos_tarifas']) exigirNumero(campo)
      break
    }
  }

  return [...new Set(problemas)]
}

/** Define a classificacao de um item a partir dos problemas encontrados. */
export function classificarPorProblemas(
  base: Classificacao,
  problemas: string[],
  confiancaBase: number | null,
): { classificacao: Classificacao; confianca: number | null } {
  if (problemas.length === 0) return { classificacao: base, confianca: confiancaBase }
  const ambiguos = new Set([
    'debito_e_credito_simultaneos',
    'descricao_ambigua',
    'mais_de_um_candidato',
  ])
  if (problemas.some((p) => ambiguos.has(p))) {
    return { classificacao: 'ambiguo', confianca: Math.min(confiancaBase ?? 0.3, 0.3) }
  }
  if (problemas.some((p) => p === 'data_ausente' || p === 'historico_ausente')) {
    return { classificacao: 'inferido', confianca: Math.min(confiancaBase ?? 0.4, 0.4) }
  }
  return { classificacao: base, confianca: confiancaBase }
}

/** Resolve a conta de origem pelo codigo, exato e ativo. */
export function contaPorCodigo(
  referencias: ReferenciasExtracao,
  codigo: string | null,
): ReferenciaConta | null {
  if (!codigo) return null
  const alvo = normalizar(codigo)
  return referencias.contas.find((c) => c.ativo && normalizar(c.codigo) === alvo) || null
}

/** Resolve uma rubrica por alias ativo de uma fonte. */
export function rubricaPorAlias(
  referencias: ReferenciasExtracao,
  fonte: string,
  alias: string,
  contexto: string | null = null,
): ReferenciaRubrica | null {
  const alvo = normalizar(alias)
  const candidatos = referencias.aliases
    .filter((a) => a.ativo && a.fonte === fonte && normalizar(a.alias) === alvo)
    .filter((a) => !a.contexto || (contexto !== null && normalizar(a.contexto) === normalizar(contexto)))
  const unicos = [...new Set(candidatos.map((a) => a.rubrica_id))]
  if (unicos.length !== 1) return null
  return referencias.rubricas.find((r) => r.id === unicos[0] && r.ativo) || null
}

/** Fundo padrao de uma rubrica, quando houver. */
export function fundoDaRubrica(
  referencias: ReferenciasExtracao,
  rubrica: ReferenciaRubrica | null,
): string | null {
  if (!rubrica) return null
  return rubrica.fundo_padrao || null
}

/** Fundo de aplicacao financeira: nome "APLICACAO FINANCEIRA" ou codigo APL. */
export function resolverAplicacaoPadrao(referencias: ReferenciasExtracao): string | null {
  const ativos = referencias.fundos.filter((f) => f.ativo && f.natureza === 'aplicacao_financeira')
  const porNome = ativos.find((f) => normalizar(f.nome) === 'APLICACAO FINANCEIRA')
  if (porNome) return porNome.id
  const porCodigo = ativos.find((f) => normalizar(f.codigo) === 'APL')
  if (porCodigo) return porCodigo.id
  return ativos.length === 1 ? ativos[0].id : null
}
