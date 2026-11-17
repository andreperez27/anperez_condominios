/* ============================================================================
   FORMATO — dinheiro, competencia, data e percentual (pt-BR).
   ----------------------------------------------------------------------------
   Regra do projeto: valor MONETARIO sempre em `tabular-nums` e alinhado a
   direita; dinheiro INEXISTENTE e `—`, nunca "R$ 0,00" (zero parece
   "nao houve gasto" e mente).
   ========================================================================== */

const fmtMoeda = new Intl.NumberFormat('pt-BR', {
  style: 'currency',
  currency: 'BRL',
  minimumFractionDigits: 2,
  maximumFractionDigits: 2,
})

const fmtMoedaCurta = new Intl.NumberFormat('pt-BR', {
  style: 'currency',
  currency: 'BRL',
  minimumFractionDigits: 0,
  maximumFractionDigits: 0,
})

const fmtPercentual = new Intl.NumberFormat('pt-BR', {
  style: 'percent',
  minimumFractionDigits: 1,
  maximumFractionDigits: 1,
})

export const VAZIO = '—'

/** Dinheiro. `null`/`undefined` -> "—" (nunca 0,00). */
export function moeda(valor, { curto = false } = {}) {
  if (valor === null || valor === undefined || Number.isNaN(Number(valor))) return VAZIO
  return (curto ? fmtMoedaCurta : fmtMoeda).format(Number(valor))
}

/** Numero com casas decimais. */
export function numero(valor, casas = 0) {
  if (valor === null || valor === undefined || Number.isNaN(Number(valor))) return VAZIO
  return new Intl.NumberFormat('pt-BR', {
    minimumFractionDigits: casas,
    maximumFractionDigits: casas,
  }).format(Number(valor))
}

/** Percentual (0,1 -> "10,0%"). */
export function percentual(valor) {
  if (valor === null || valor === undefined || Number.isNaN(Number(valor))) return VAZIO
  return fmtPercentual.format(Number(valor))
}

/** Competencia no formato AAAA-MM (o padrao do dominio). */
export function competencia(valor) {
  if (!valor) return VAZIO
  const texto = String(valor)
  if (/^\d{4}-\d{2}$/.test(texto)) return texto
  if (/^\d{4}-\d{2}-\d{2}/.test(texto)) return texto.slice(0, 7)
  return texto
}

/** Competencia no formato "mmm/aaaa" (para eixos e cabecalhos). */
export function competenciaCurta(valor) {
  const c = competencia(valor)
  if (c === VAZIO) return VAZIO
  const [ano, mes] = c.split('-')
  const meses = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez']
  const indice = Number(mes) - 1
  if (indice < 0 || indice > 11) return c
  return `${meses[indice]}/${ano}`
}

/** Data ISO -> dd/mm/aaaa. */
/** Data -> dd/mm/aaaa. A data PURA (AAAA-MM-DD, o padrao do dominio) e'
 * LOCAL: sem a hora, `new Date` interpretaria como meia-noite UTC e a
 * exibiria no dia anterior (o fuso de Sao Paulo fica atras de tres horas). */
export function data(valor) {
  if (!valor) return VAZIO
  if (/^\d{4}-\d{2}-\d{2}$/.test(valor)) {
    const [ano, mes, dia] = valor.split('-').map(Number)
    return new Date(ano, mes - 1, dia).toLocaleDateString('pt-BR')
  }
  const d = new Date(valor)
  if (Number.isNaN(d.getTime())) return VAZIO
  return d.toLocaleDateString('pt-BR')
}

/** Data e hora ISO -> dd/mm/aaaa HH:mm. */
export function dataHora(valor) {
  if (!valor) return VAZIO
  const d = new Date(valor)
  if (Number.isNaN(d.getTime())) return VAZIO
  return d.toLocaleString('pt-BR', { dateStyle: 'short', timeStyle: 'short' })
}

/** Valor com sinal explicito (usado em variacoes de indicador). */
export function variacao(valor) {
  if (valor === null || valor === undefined || Number.isNaN(Number(valor))) return VAZIO
  const n = Number(valor)
  return `${n > 0 ? '+' : ''}${percentual(n)}`
}

/** true/false -> rotulo curto em pt-BR. */
export function booleano(valor) {
  if (valor === null || valor === undefined) return VAZIO
  return valor ? 'sim' : 'nao'
}
