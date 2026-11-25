/* ============================================================================
   LEITOR DE EXTRATO .XLS/.XLSX (B.2D)
   ----------------------------------------------------------------------------
   O arquivo e' lido no NAVEGADOR com a distribuicao oficial do SheetJS 0.20.3.
   Este modulo mantem as transformacoes puras separadas da leitura do arquivo
   para serem testaveis sem Supabase e sem dependencia de planilha real.
   Reglas espelham `scripts/importador/parsers/extrato.py`.
   ========================================================================== */

export const LAYOUTS_ACEITOS = ['extrato_v2', 'extrato_v3']
export const TOLERANCIA = 0.01

/**
 * Normalizacao local (NFD -> sem diacriticos -> maiusculo -> espaco unico).
 * No banco a mesma logica e feita com translate() IMMUTABLE; aqui usamos NFD
 * para cobrir qualquer acento sem depender de tabela de caracteres.
 */
export function normalizarTexto(valor) {
  return String(valor ?? '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toUpperCase()
    .replace(/\s+/g, ' ')
    .trim()
}

export function valorCelula(celula) {
  if (typeof celula === 'number') return Math.round(Number(celula) * 100) / 100
  const texto = String(celula ?? '').trim()
  if (!texto) return 0
  if (texto.includes(',')) {
    const limpo = texto.replace(/\./g, '').replace(',', '.')
    const n = Number(limpo)
    return Number.isFinite(n) ? Math.round(n * 100) / 100 : 0
  }
  const n = Number(texto)
  return Number.isFinite(n) ? Math.round(n * 100) / 100 : 0
}

export function dataBR(texto) {
  const encontrado = String(texto ?? '').match(/(\d{2}\/\d{2}\/\d{2,4})/)
  if (!encontrado) return null
  const partes = encontrado[1].split('/')
  if (partes.length !== 3) return null
  const [dia, mes, anoBruto] = partes.map((p) => Number(p))
  const ano = anoBruto < 100 ? 2000 + anoBruto : anoBruto
  if (!dia || !mes || !ano) return null
  const data = new Date(Date.UTC(ano, mes - 1, dia))
  if (data.getUTCDate() !== dia || data.getUTCMonth() !== mes - 1) return null
  return data.toISOString().slice(0, 10)
}

function texto(celula) {
  return String(celula ?? '').trim()
}

function cabecalhoValido(rotulos) {
  const v3 = ['CONTA', 'DESCRICAO CONTA', 'DATA', 'HISTORICO', 'DEBITO', 'CREDITO']
  const v2 = ['CONTA', 'DATA', 'HISTORICO', 'DEBITO', 'CREDITO']
  if (v3.every((r, i) => rotulos[i] === r)) return 'extrato_v3'
  if (v2.every((r, i) => rotulos[i] === r)) return 'extrato_v2'
  return null
}

function periodoDasLinhas(linhas) {
  for (const linha of linhas.slice(0, 6)) {
    if (!normalizarTexto(linha[0]).startsWith('PERIODO')) continue
    const datas = linha.map(dataBR).filter(Boolean)
    if (datas.length >= 2) return { inicio: datas[0], fim: datas[datas.length - 1] }
  }
  return null
}

function blocoResumo(linhas, indice) {
  const resumo = { saldo_inicial: 0, debito_total: 0, credito_total: 0, saldo_final: 0 }
  const encontrados = new Set()
  for (const linha of linhas.slice(indice + 1, indice + 6)) {
    const rotulo = normalizarTexto(linha?.[0])
    const valor = valorCelula([...linha].reverse().find((v) => valorCelula(v) !== 0) ?? 0)
    if (rotulo.startsWith('SALDO INICIAL')) { resumo.saldo_inicial = valor; encontrados.add('saldo_inicial') }
    if (rotulo.startsWith('DEBITO TOTAL')) { resumo.debito_total = valor; encontrados.add('debito_total') }
    if (rotulo.startsWith('CREDITO TOTAL')) { resumo.credito_total = valor; encontrados.add('credito_total') }
    if (rotulo.startsWith('SALDO FINAL')) { resumo.saldo_final = valor; encontrados.add('saldo_final') }
  }
  return { resumo, encontrados }
}

function extrairHistorico(historico) {
  const documento = historico.match(/\b(?:RB|CB)\.(\d{5,12})\b/i)?.[1] || ''
  const unidade = historico.match(/\b(?:RC\.UN|UN|UNID\.|ANTECIP\.UN|DECOB)\s*\.?\s*(\d{3,6})\b/i)?.[1]?.replace(/^0+/, '') || ''
  const vencimentoBruto = historico.match(/\bV(?:C)?\.(\d{2}\/\d{2}\/\d{2,4})\b/i)?.[1] || ''
  return {
    documento,
    unidade_numero: unidade || '',
    data_vencimento: dataBR(vencimentoBruto) || '',
  }
}

export function parsearLinhas(linhas) {
  if (!Array.isArray(linhas) || linhas.length === 0) {
    throw new Error('arquivo vazio ou sem linhas')
  }

  let indiceCabecalho = -1
  let layout = null
  for (let i = 0; i < Math.min(8, linhas.length); i += 1) {
    const rotulos = linhas[i].slice(0, 6).map((v) => normalizarTexto(v))
    const detectado = cabecalhoValido(rotulos)
    if (detectado) { indiceCabecalho = i; layout = detectado; break }
  }
  if (!layout) throw new Error('layout de extrato desconhecido — o arquivo não foi importado')
  if (!LAYOUTS_ACEITOS.includes(layout)) {
    throw new Error('layout de extrato fora do escopo desta etapa')
  }

  let indiceResumo = -1
  for (let i = indiceCabecalho + 1; i < linhas.length; i += 1) {
    if (normalizarTexto(linhas[i]?.[0]).startsWith('RESUMO')) { indiceResumo = i; break }
  }
  if (indiceResumo < 0) throw new Error('o extrato não tem o bloco RESUMO — o arquivo não foi importado')

  const periodo = periodoDasLinhas(linhas)
  const { resumo, encontrados } = blocoResumo(linhas, indiceResumo)
  if (encontrados.size < 4) {
    throw new Error('o bloco RESUMO está incompleto — o arquivo não foi importado')
  }

  const mapa = layout === 'extrato_v3'
    ? { conta: 0, descricao: 1, data: 2, historico: 3, debito: 4, credito: 5 }
    : { conta: 0, data: 1, historico: 2, debito: 3, credito: 4 }

  const linhasImportacao = []
  for (let i = indiceCabecalho + 1; i < indiceResumo; i += 1) {
    const linha = linhas[i] || []
    if (!linha.some((v) => texto(v))) continue
    let codigo = texto(linha[mapa.conta])
    let descricao = layout === 'extrato_v3' ? texto(linha[mapa.descricao]) : ''
    if (layout === 'extrato_v2') {
      const partes = codigo.match(/^\s*(\d{3,5})\s*-\s*(.+)$/)
      if (partes) { codigo = partes[1]; descricao = partes[2].trim() }
    }
    if (!/^\d{3,5}$/.test(codigo)) continue
    const data = dataBR(texto(linha[mapa.data]))
    const debito = valorCelula(linha[mapa.debito])
    const credito = valorCelula(linha[mapa.credito])
    if (!data && !debito && !credito) continue
    const historico = texto(linha[mapa.historico])
    const extra = extrairHistorico(historico)
    linhasImportacao.push({
      linha_origem: i + 1,
      texto_origem: linha.map((v) => texto(v)).join(' | '),
      data_lancamento: data || '',
      data_vencimento: extra.data_vencimento,
      codigo_conta: codigo,
      descricao_conta: descricao,
      historico,
      documento: extra.documento,
      unidade_numero: extra.unidade_numero,
      valor: Math.abs(debito || credito),
      tipo_movimento: credito > 0 ? 'credito' : 'debito',
    })
  }

  if (linhasImportacao.length === 0) throw new Error('nenhuma linha de lançamento foi encontrada no extrato')

  const somaCreditos = Math.round(linhasImportacao
    .filter((l) => l.tipo_movimento === 'credito')
    .reduce((s, l) => s + l.valor, 0) * 100) / 100
  const somaDebitos = Math.round(linhasImportacao
    .filter((l) => l.tipo_movimento === 'debito')
    .reduce((s, l) => s + l.valor, 0) * 100) / 100
  const divergencias = []
  if (Math.abs(somaCreditos - resumo.credito_total) > TOLERANCIA) {
    divergencias.push('a soma dos créditos não confere com o RESUMO')
  }
  if (Math.abs(somaDebitos - resumo.debito_total) > TOLERANCIA) {
    divergencias.push('a soma dos débitos não confere com o RESUMO')
  }
  const saldoCalculado = Math.round((resumo.saldo_inicial + somaCreditos - somaDebitos) * 100) / 100
  if (Math.abs(saldoCalculado - resumo.saldo_final) > TOLERANCIA) {
    divergencias.push('o saldo inicial + créditos − débitos não confere com o saldo final')
  }

  return {
    layout,
    periodoInicio: periodo?.inicio || '',
    periodoFim: periodo?.fim || '',
    competencia: periodo?.inicio ? periodo.inicio.slice(0, 7) : '',
    linhas: linhasImportacao,
    resumo,
    somaCreditos,
    somaDebitos,
    divergencias,
  }
}

/** Le o arquivo no navegador. Curso: XLS e XLSX. PDF continua fora do escopo. */
export async function lerArquivoExtrato(arquivo) {
  const nome = String(arquivo?.name || '').toLowerCase()
  if (!nome.endsWith('.xls') && !nome.endsWith('.xlsx')) {
    throw new Error('formato não aceito — envie um arquivo XLS ou XLSX')
  }
  const modulo = await import('xlsx')
  const XLSX = modulo.default || modulo
  const buffer = typeof arquivo.arrayBuffer === 'function'
    ? await arquivo.arrayBuffer()
    : await new Promise((resolve, reject) => {
      const leitor = new FileReader()
      leitor.onload = () => resolve(leitor.result)
      leitor.onerror = () => reject(new Error('não foi possível ler o arquivo'))
      leitor.readAsArrayBuffer(arquivo)
    })
  const workbook = XLSX.read(buffer, { type: 'array', cellDates: false, raw: true })
  const nomeAba = workbook.SheetNames.includes('contaCorrente')
    ? 'contaCorrente'
    : workbook.SheetNames[0]
  const planilha = workbook.Sheets[nomeAba]
  const linhas = XLSX.utils.sheet_to_json(planilha, { header: 1, raw: true, defval: null })
  return { ...parsearLinhas(linhas), aba: nomeAba }
}
