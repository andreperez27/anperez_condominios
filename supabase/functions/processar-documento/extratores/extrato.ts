/* ============================================================================
   EXTRATOR DO EXTRATO MENSAL (planilha .xls/.xlsx)

   Porte fiel das regras do importador Python (`parsers/extrato.py`):
   - detecta o layout pelo CONTEUDO do cabecalho;
   - layout v1 (codigo puro) e' recusado (fora do escopo, vira pendencia);
   - o corpo e' lido como esta: debito/credito separados, sem escolher
     significado pela coluna;
   - o AUTOTESTE compara as somas do corpo com o bloco RESUMO do arquivo.

   Saida: itens `kind='lancamento'` com a tupla semantica canonica.
   ============================================================================ */

import { DocumentoInvalidoError } from '../erros.ts'
import {
  arredondar,
  competenciaDeTexto,
  dataBR,
  limparTexto,
  normalizar,
  periodoDeTexto,
  texto,
  valorDaCelula,
  valoresBR,
} from '../util.ts'
import {
  classificarPorProblemas,
  contaPorCodigo,
  type ItemExtraido,
  type PendenciaExtraida,
  type ReferenciasExtracao,
  type ResultadoExtracao,
} from '../contrato.ts'

type Cabecalho = {
  linha: number
  layout: 'extrato_v2' | 'extrato_v3'
  iCod: number
  iDesc: number
  iData: number
  iHist: number
  iDeb: number
  iCred: number
  iDoc: number
}

const RE_CONTA_COM_DESCRICAO = /^\s*(\d{3,5})\s*-\s*(.+)$/

function acharCabecalho(linhas: unknown[][]): Cabecalho {
  for (let i = 0; i < Math.min(12, linhas.length); i++) {
    const rotulos = (linhas[i] || []).map((c) => normalizar(c))
    const idx = (...nomes: string[]) =>
      rotulos.findIndex((c) => nomes.some((n) => c === n || c.includes(n)))
    const temConta = rotulos.includes('CONTA')
    const temHistorico = rotulos.some((r) => r === 'HISTORICO' || r.includes('HISTORICO'))
    const temData = rotulos.some((r) => r === 'DATA')
    if (!temConta || !temHistorico || !temData) continue

    const iCod = rotulos.indexOf('CONTA')
    const iDesc = rotulos.findIndex((r) => r.includes('DESCRICAO'))
    const iData = rotulos.indexOf('DATA')
    const iHist = rotulos.findIndex((r) => r.includes('HISTORICO'))
    const iDeb = rotulos.findIndex((r) => r.includes('DEBITO'))
    const iCred = rotulos.findIndex((r) => r.includes('CREDITO'))
    const iDoc = rotulos.findIndex((r) => r.includes('DOCUMENTO'))
    if (iCod < 0 || iData < 0 || iHist < 0 || iDeb < 0 || iCred < 0) {
      throw new DocumentoInvalidoError(
        'cabecalho_extrato_incompleto',
        'o cabecalho nao tem Conta | Data | Historico | Debito | Credito',
      )
    }
    const layout = iDesc >= 0 && iDesc !== iCod ? 'extrato_v3' : 'extrato_v2'
    return { linha: i, layout, iCod, iDesc, iData, iHist, iDeb, iCred, iDoc }
  }
  throw new DocumentoInvalidoError(
    'cabecalho_extrato_ausente',
    'a planilha nao tem o cabecalho de extrato (Conta | Data | Historico | Debito | Credito)',
  )
}

function detectarV1(linhas: unknown[][], cab: Cabecalho, indiceResumo: number): boolean {
  let codigos = 0
  let puros = 0
  for (let i = cab.linha + 1; i < indiceResumo; i++) {
    const codigo = texto((linhas[i] || [])[cab.iCod])
    if (!codigo) continue
    codigos++
    if (/^\d{3,5}$/.test(codigo)) puros++
  }
  return codigos > 0 && puros === codigos
}

function acharResumo(linhas: unknown[][]): number {
  for (let i = 0; i < linhas.length; i++) {
    const primeira = normalizar((linhas[i] || [])[0])
    if (primeira.startsWith('RESUMO')) return i
  }
  throw new DocumentoInvalidoError(
    'resumo_extrato_ausente',
    'a planilha nao tem o bloco RESUMO (autoteste do arquivo)',
  )
}

function lerResumo(linhas: unknown[][], indice: number): {
  saldo_inicial: number | null
  debito_total: number | null
  credito_total: number | null
  saldo_final: number | null
} {
  const resumo = {
    saldo_inicial: null as number | null,
    debito_total: null as number | null,
    credito_total: null as number | null,
    saldo_final: null as number | null,
  }
  for (const linha of linhas.slice(indice + 1, indice + 6)) {
    const rotulo = normalizar((linha || [])[0])
    let valor: number | null = null
    for (let c = (linha || []).length - 1; c >= 0; c--) {
      if (texto(linha[c]) === '') continue
      valor = valorDaCelula(linha[c])
      break
    }
    if (rotulo.startsWith('SALDO INICIAL')) resumo.saldo_inicial = valor
    else if (rotulo.startsWith('DEBITO TOTAL')) resumo.debito_total = valor
    else if (rotulo.startsWith('CREDITO TOTAL')) resumo.credito_total = valor
    else if (rotulo.startsWith('SALDO FINAL')) resumo.saldo_final = valor
  }
  return resumo
}

function periodoDaPlanilha(linhas: unknown[][]): {
  competencia: string | null
  periodo: { inicio: string; fim: string } | null
} {
  for (const linha of linhas.slice(0, 8)) {
    const juntas = (linha || []).map((c) => texto(c)).join(' ')
    const competencia = competenciaDeTexto(juntas)
    if (competencia) {
      const periodo = periodoDeTexto(juntas)
      return {
        competencia,
        periodo: periodo ? { inicio: periodo.inicio, fim: periodo.fim } : null,
      }
    }
    if (normalizar(juntas).includes('PERIODO')) {
      const datas = (linha || [])
        .map((c) => dataBR(texto(c))?.iso || null)
        .filter((d): d is string => d !== null)
        .sort()
      if (datas.length >= 2) {
        return {
          competencia: datas[datas.length - 1].slice(0, 7),
          periodo: { inicio: datas[0], fim: datas[datas.length - 1] },
        }
      }
    }
  }
  return { competencia: null, periodo: null }
}

function normalizarHistorico(historico: string): {
  vencimento: string | null
  unidade_numero: string | null
  documento: string | null
} {
  const norm = normalizar(historico)
  let vencimento: string | null = null
  const mVenc = norm.match(/\bV\.?(\d{2}\/\d{2}\/\d{2,4})\b/)
  if (mVenc) vencimento = dataBR(mVenc[1])?.br || null

  let unidade: string | null = null
  const mUn = norm.match(/\b(?:RC\.UN|UN|UNID\.|ANTECIP\.UN|DECOB)\s*\.?\s*(\d{3,6})\b/)
  if (mUn) unidade = mUn[1].replace(/^0+/, '') || '0'

  let documento: string | null = null
  const mDoc = norm.match(/\b(?:RB|CB)\.?(\d{5,12})\b/)
  if (mDoc) documento = mDoc[1]

  return { vencimento, unidade_numero: unidade, documento }
}

function tuplaDeLancamento(dados: Record<string, unknown>, competencia: string | null): string {
  const norm = (v: unknown) => normalizar(v).replace(/\s+/g, ' ')
  return [
    competencia || '',
    norm(dados.codigo_conta),
    String(dados.data_lancamento || ''),
    norm(dados.documento),
    String(dados.tipo_movimento || ''),
    Number(dados.valor ?? 0).toFixed(2),
    norm(dados.historico),
  ].join('|')
}

export function extrairExtrato(
  linhas: unknown[][],
  referencias: ReferenciasExtracao,
  competenciaEsperada: string | null,
): ResultadoExtracao {
  const cab = acharCabecalho(linhas)
  const indiceResumo = acharResumo(linhas)
  if (cab.iDesc < 0 && detectarV1(linhas, cab, indiceResumo)) {
    throw new DocumentoInvalidoError(
      'layout_extrato_v1_fora_de_escopo',
      'layout extrato_v1 (codigo puro) esta fora do escopo; o arquivo vira pendencia',
    )
  }

  const { competencia, periodo } = periodoDaPlanilha(linhas)
  const resumo = lerResumo(linhas, indiceResumo)
  const itens: ItemExtraido[] = []
  const pendencias: PendenciaExtraida[] = []
  const observacoes: string[] = []
  let ordem = 0

  let somaDebitos = 0
  let somaCreditos = 0

  for (let i = cab.linha + 1; i < indiceResumo; i++) {
    const linha = linhas[i] || []
    if (!linha.some((c) => texto(c) !== '')) continue

    let codigo = texto(linha[cab.iCod])
    let descricao = cab.iDesc >= 0 ? limparTexto(linha[cab.iDesc]) : ''
    if (cab.layout === 'extrato_v2') {
      const achado = codigo.match(RE_CONTA_COM_DESCRICAO)
      if (achado) {
        codigo = achado[1]
        descricao = limparTexto(achado[2])
      }
    }

    const data = dataBR(texto(linha[cab.iData]))
    const debito = valorDaCelula(linha[cab.iDeb])
    const credito = valorDaCelula(linha[cab.iCred])
    const historico = limparTexto(linha[cab.iHist])
    if (!data && debito === 0 && credito === 0) continue

    const problemas: string[] = []
    if (!data) problemas.push('data_ausente')
    if (!historico) problemas.push('historico_ausente')
    if (debito > 0 && credito > 0) problemas.push('debito_e_credito_simultaneos')
    if (debito === 0 && credito === 0) problemas.push('valor_ausente')

    if (debito > 0) somaDebitos += debito
    if (credito > 0) somaCreditos += credito

    const conta = contaPorCodigo(referencias, codigo)
    const base = conta ? 'reconhecido' : codigo ? 'desconhecido' : 'inferido'
    const confiancaBase = conta ? 1 : codigo ? 0 : 0.4
    const ajustada = classificarPorProblemas(base, problemas, confiancaBase)

    const normalizado = normalizarHistorico(historico)
    const dados: Record<string, unknown> = {
      kind: 'lancamento',
      codigo_conta: codigo || null,
      data_lancamento: data?.br || null,
      historico: historico || null,
      documento: normalizado.documento,
      data_vencimento: normalizado.vencimento,
      unidade_numero: normalizado.unidade_numero,
      descricao_conta: descricao || null,
    }
    if (debito > 0 && credito === 0) {
      dados.valor = arredondar(debito)
      dados.debito = arredondar(debito)
      dados.tipo_movimento = 'debito'
    } else if (credito > 0 && debito === 0) {
      dados.valor = arredondar(credito)
      dados.credito = arredondar(credito)
      dados.tipo_movimento = 'credito'
    } else if (debito > 0 && credito > 0) {
      dados.debito = arredondar(debito)
      dados.credito = arredondar(credito)
      dados.tipo_movimento = null
    }

    itens.push({
      kind: 'lancamento',
      ordem: ordem++,
      linha_origem: i + 1,
      pagina: null,
      secao: null,
      texto_origem: linha.map((c) => texto(c)).join(' | ').slice(0, 1000),
      classificacao: ajustada.classificacao,
      codigo_conta: codigo || null,
      descricao_origem: descricao || historico || null,
      fundo_sugerido_id: conta?.fundo_id || null,
      rubrica_sugerida_id: conta?.rubrica_id || null,
      confianca: ajustada.confianca,
      justificativa: conta
        ? 'codigo encontrado em contas_origem'
        : codigo
          ? 'codigo nao mapeado em contas_origem'
          : 'linha sem codigo de conta',
      dados,
      problemas,
      tupla_semantica: tuplaDeLancamento({ ...dados, codigo_conta: codigo }, competencia || competenciaEsperada),
    })
  }

  // AUTOTESTE: o corpo tem de fechar com o RESUMO do proprio arquivo.
  const divergencias: string[] = []
  if (resumo.debito_total !== null && Math.abs(arredondar(somaDebitos) - resumo.debito_total) > 0.01) {
    divergencias.push('debitos_do_corpo_nao_batem_com_resumo')
  }
  if (resumo.credito_total !== null && Math.abs(arredondar(somaCreditos) - resumo.credito_total) > 0.01) {
    divergencias.push('creditos_do_corpo_nao_batem_com_resumo')
  }
  if (
    resumo.saldo_inicial !== null &&
    resumo.saldo_final !== null &&
    Math.abs(
      arredondar(resumo.saldo_inicial + somaCreditos - somaDebitos) - resumo.saldo_final,
    ) > 0.01
  ) {
    divergencias.push('saldo_final_nao_fecha')
  }

  if (divergencias.length) {
    pendencias.push({
      codigo: 'divergencia_resumo_extrato',
      titulo: 'Extrato nao fecha com o proprio resumo',
      descricao: `Divergencias: ${divergencias.join(', ')}.`,
      gravidade: 'alta',
      referencia: 'autoteste:resumo',
    })
  }
  if (itens.length === 0) {
    pendencias.push({
      codigo: 'extrato_sem_movimento',
      titulo: 'Extrato sem linhas de movimento',
      descricao: 'O cabecalho e o resumo foram lidos, mas nenhuma linha de movimento foi encontrada.',
      gravidade: 'media',
      referencia: 'corpo:extrato',
    })
  }

  if (competencia && competenciaEsperada && competencia !== competenciaEsperada) {
    pendencias.push({
      codigo: 'competencia_divergente',
      titulo: 'Competencia do documento difere da competencia da fonte',
      descricao: `Documento declara ${competencia}; fonte aponta ${competenciaEsperada}.`,
      gravidade: 'alta',
      referencia: 'competencia:extrato',
    })
  }

  observacoes.push(
    `extrato: layout ${cab.layout}; cabecalho na linha ${cab.linha + 1}; resumo na linha ${indiceResumo + 1}`,
  )
  observacoes.push(`extrato: ${itens.length} linha(s); debitos ${arredondar(somaDebitos).toFixed(2)}; creditos ${arredondar(somaCreditos).toFixed(2)}`)

  return {
    tipoDocumento: 'extrato',
    tipoDetectado: 'extrato',
    competencia,
    periodo,
    itens,
    pendencias,
    observacoes,
    limitacoes: divergencias.length > 0 || itens.length === 0,
    declarado: { ...resumo, debitos_corpo: arredondar(somaDebitos), creditos_corpo: arredondar(somaCreditos) },
    valido: true,
    erro: null,
  }
}
