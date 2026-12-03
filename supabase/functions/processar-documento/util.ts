/* ============================================================================
   UTILITARIOS DO EXTRATOR CANONICO (E6.7.2-B3)

   Modulo PURO: nao importa Deno, Supabase, npm nem bibliotecas de PDF/XLSX.
   Por isso pode ser testado com `node --test` (Node 24 remove os tipos) e
   executado no runtime Deno da Edge Function.

   Regras:
   - texto original e' preservado; `normalizar` serve apenas para casamento;
   - valor ausente continua NULO (nunca vira zero por conveniencia);
   - nenhuma data e' inferida de nome de arquivo.
   ============================================================================ */

export type Periodo = {
  inicio: string // ISO AAAA-MM-DD
  fim: string // ISO AAAA-MM-DD
  competencia: string // AAAA-MM
  mesCheio: boolean
}

export type ValorLido = {
  numero: number
  texto: string
}

const RE_ESPACOS = /[ \t]+/g
const RE_VALOR_BR = /-?\d{1,3}(?:\.\d{3})*,\d{2}/g
const RE_COMPETENCIA = /COMPETENCIA\s*:?\s*(\d{2})\/(\d{4})/
const RE_PERIODO =
  /PERIODO\s*(?:DE\s*:?\s*)?(\d{2}\/\d{2}\/\d{2,4})\s*(?:ATE|A)\s*(\d{2}\/\d{2}\/\d{2,4})/
const RE_DATA_BR = /(\d{2})\/(\d{2})\/(\d{2,4})/g

/** Texto como veio, sem espacos nas pontas; nulo vira string vazia. */
export function texto(v: unknown): string {
  if (v === null || v === undefined) return ''
  return String(v).trim()
}

/** Texto para casamento de padroes: sem acento, maiusculo, espacos colados. */
export function normalizar(v: unknown): string {
  return texto(v)
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(RE_ESPACOS, ' ')
    .toUpperCase()
    .trim()
}

/** Texto para gravar: preserva acentos e colapsa apenas espacos. */
export function limparTexto(v: unknown): string {
  return texto(v).replace(RE_ESPACOS, ' ')
}

/** Arredonda para duas casas decimais sem introduzir erro de ponto flutuante. */
export function arredondar(n: number): number {
  return Math.round((n + Number.EPSILON) * 100) / 100
}

/** Converte um valor em formato brasileiro ("1.234,56") para numero. */
export function valorBR(v: unknown): number | null {
  if (v === null || v === undefined) return null
  const bruto = texto(v)
  if (!bruto) return null
  const limpo = bruto.replace(/\./g, '').replace(',', '.')
  if (!/^-?\d+(?:\.\d+)?$/.test(limpo)) return null
  const n = Number(limpo)
  return Number.isFinite(n) ? n : null
}

/** Todos os valores BR de uma linha, na ordem em que aparecem. */
export function valoresBR(linha: string): number[] {
  const achados = texto(linha).match(RE_VALOR_BR) || []
  return achados.map((a) => valorBR(a)).filter((n): n is number => n !== null)
}

/** Campos de uma linha de totais: valores BR e o tracinho "-". */
export function camposBR(linha: string): string[] {
  return texto(linha).match(/-?\d{1,3}(?:\.\d{3})*,\d{2}|-/g) || []
}

/** Converte uma data dd/mm/aaaa (ou dd/mm/aa) para ISO, sem inventar. */
export function dataBR(v: unknown): { iso: string; br: string; ano: number; mes: number; dia: number } | null {
  const bruto = texto(v)
  const partes = bruto.split('/')
  if (partes.length !== 3) return null
  const dia = Number(partes[0])
  const mes = Number(partes[1])
  const ano = partes[2].length === 2 ? 2000 + Number(partes[2]) : Number(partes[2])
  if (!Number.isInteger(dia) || !Number.isInteger(mes) || !Number.isInteger(ano)) return null
  const d = new Date(Date.UTC(ano, mes - 1, dia))
  if (
    d.getUTCFullYear() !== ano ||
    d.getUTCMonth() !== mes - 1 ||
    d.getUTCDate() !== dia
  ) return null
  const dois = (n: number) => String(n).padStart(2, '0')
  return {
    iso: `${ano}-${dois(mes)}-${dois(dia)}`,
    br: `${dois(dia)}/${dois(mes)}/${ano}`,
    ano,
    mes,
    dia,
  }
}

/** Competencia (AAAA-MM) escrita como "COMPETENCIA: 10/2026". */
export function competenciaRotulo(v: string): string | null {
  const achado = normalizar(v).match(RE_COMPETENCIA)
  if (!achado) return null
  return `${achado[2]}-${achado[1]}`
}

/** Periodo declarado no texto ("Periodo de: 01/10/2026 ate 31/10/2026"). */
export function periodoDeTexto(v: string): Periodo | null {
  const achado = normalizar(v).match(RE_PERIODO)
  if (!achado) return null
  const inicio = dataBR(achado[1])
  const fim = dataBR(achado[2])
  if (!inicio || !fim) return null
  return {
    inicio: inicio.iso,
    fim: fim.iso,
    competencia: fim.iso.slice(0, 7),
    mesCheio: inicio.dia === 1 && fim.iso.endsWith(ultimoDiaDoMes(fim.ano, fim.mes)),
  }
}

/** Competencia do texto: primeiro o rotulo, depois o periodo. */
export function competenciaDeTexto(v: string): string | null {
  return competenciaRotulo(v) || periodoDeTexto(v)?.competencia || null
}

/** Ultimo dia do mes no formato AAAA-MM-DD. */
export function ultimoDiaDoMes(ano: number, mes: number): string {
  const d = new Date(Date.UTC(ano, mes, 0))
  return d.toISOString().slice(0, 10)
}

/** Competencia (AAAA-MM) da ultima data encontrada em um texto. */
export function competenciaDaUltimaData(v: string): string | null {
  const datas: string[] = []
  const textoNormalizado = texto(v)
  let achado: RegExpExecArray | null
  RE_DATA_BR.lastIndex = 0
  while ((achado = RE_DATA_BR.exec(textoNormalizado)) !== null) {
    const d = dataBR(`${achado[1]}/${achado[2]}/${achado[3]}`)
    if (d) datas.push(d.iso)
  }
  if (!datas.length) return null
  datas.sort()
  return datas[datas.length - 1].slice(0, 7)
}

/** Converte um numero desconhecido (celula de planilha) para valor monetario. */
export function valorDaCelula(celula: unknown): number {
  if (typeof celula === 'number' && Number.isFinite(celula)) return arredondar(celula)
  const bruto = texto(celula)
  if (!bruto) return 0
  if (bruto.includes(',')) return arredondar(valorBR(bruto) ?? 0)
  const n = Number(bruto)
  return Number.isFinite(n) ? arredondar(n) : arredondar(valorBR(bruto) ?? 0)
}

/** SHA-256 em hexadecimal. Disponivel no Deno e no Node 24 (Web Crypto). */
export async function sha256Hex(v: string): Promise<string> {
  const bytes = new TextEncoder().encode(v)
  const digest = await crypto.subtle.digest('SHA-256', bytes as BufferSource)
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('')
}

/**
 * Chave natural canonica: sha256(sha256(tupla_semantica) + '#' + ocorrencia).
 * A tupla e' sempre normalizada e nunca contem o hash do arquivo, para que o
 * reprocessamento do MESMO fato gere a MESMA chave.
 */
export async function chaveNatural(tupla: string, ocorrencia = 1): Promise<string> {
  const hashTupla = await sha256Hex(tupla)
  return sha256Hex(`${hashTupla}#${ocorrencia}`)
}

/** Soma segura de uma lista de numeros, arredondando o resultado. */
export function somar(valores: Array<number | null | undefined>): number {
  return arredondar(
    valores.reduce<number>((total, n) => total + (typeof n === 'number' ? n : 0), 0),
  )
}

/** Compara dois valores monetarios com tolerancia de um centavo. */
export function iguais(a: number | null, b: number | null, tolerancia = 0.01): boolean {
  if (a === null || b === null) return false
  return Math.abs(a - b) <= tolerancia
}

/** Indica se um campo esta ausente (null, undefined ou string vazia). */
export function ausente(v: unknown): boolean {
  return v === null || v === undefined || (typeof v === 'string' && v.trim() === '')
}
