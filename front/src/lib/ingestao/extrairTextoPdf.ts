/**
 * Extrator de camada textual de PDF (P2.5c — E5.14).
 *
 * Executa localmente no navegador, página a página, sem servidor, sem OCR,
 * sem banco e sem vínculo. O arquivo de origem nunca é alterado.
 *
 * Os estados são TÉCNICOS: nenhum deles é decisão humana nem vínculo.
 */
import * as pdfjs from 'pdfjs-dist/legacy/build/pdf.mjs'
import workerUrl from 'pdfjs-dist/legacy/build/pdf.worker.min.mjs?url'
import type {
  EstadoExtracaoPdf,
  EstadoPaginaTexto,
  FontePdf,
  MetadadosPaginaTexto,
  OpcoesExtracaoPdf,
  PaginaTextoExtraida,
  ProgressoExtracaoPdf,
  RegistroExtracaoParaPersistencia,
  ResultadoExtracaoPdf,
} from './tipos'

/** Versão estável do extrator — registrada com a versão da biblioteca. */
export const VERSAO_EXTRATOR = `2.5c-pdfjs-${pdfjs.version}`

const TAMANHO_MAXIMO_PADRAO = 20 * 1024 * 1024
const LIMITE_PAGINAS_PADRAO = 200
const MINIMO_CARACTERES_PADRAO = 20
const LIMITE_CARACTERES_PADRAO = 200_000

if (!pdfjs.GlobalWorkerOptions.workerSrc) {
  pdfjs.GlobalWorkerOptions.workerSrc = workerUrl
}

/** Cancelamento cooperativo entre páginas. */
export class ExtracaoCanceladaError extends Error {
  constructor() {
    super('extração cancelada')
    this.name = 'ExtracaoCanceladaError'
  }
}

/** Erro de limite técnico (tamanho ou páginas). */
export class LimiteExtracaoError extends Error {
  constructor(mensagem: string) {
    super(mensagem)
    this.name = 'LimiteExtracaoError'
  }
}

interface Configuracao {
  readonly limitePaginas: number
  readonly tamanhoMaximoBytes: number
  readonly minimoCaracteres: number
  readonly limiteCaracteresPorPagina: number
  readonly sinalAbort?: AbortSignal
  readonly aoProgresso?: (progresso: ProgressoExtracaoPdf) => void
}

interface FalhaDocumento {
  readonly estado: 'INVALIDO' | 'PROTEGIDO' | 'FALHA' | 'CANCELADO'
  readonly mensagem: string
}

/**
 * Extrai texto de um PDF em memória. Nunca grava nada e nunca recebe
 * condomínio ou usuário — a atribuição de tenant é feita pela RPC futura.
 */
export async function extrairTextoPdf(
  fonte: FontePdf,
  opcoes: OpcoesExtracaoPdf = {},
): Promise<ResultadoExtracaoPdf> {
  const config: Configuracao = {
    limitePaginas: opcoes.limitePaginas ?? LIMITE_PAGINAS_PADRAO,
    tamanhoMaximoBytes: opcoes.tamanhoMaximoBytes ?? TAMANHO_MAXIMO_PADRAO,
    minimoCaracteres: opcoes.minimoCaracteres ?? MINIMO_CARACTERES_PADRAO,
    limiteCaracteresPorPagina:
      opcoes.limiteCaracteresPorPagina ?? LIMITE_CARACTERES_PADRAO,
    ...(opcoes.sinalAbort ? { sinalAbort: opcoes.sinalAbort } : {}),
    ...(opcoes.aoProgresso ? { aoProgresso: opcoes.aoProgresso } : {}),
  }

  const executadoEm = new Date().toISOString()
  const paginas: PaginaTextoExtraida[] = []
  let falhaDocumento: FalhaDocumento | undefined
  let mensagemLimite: string | undefined
  let totalPaginas = 0

  try {
    verificarAbort(config)
    const bytes = await paraBytes(fonte, config)
    verificarAbort(config)

    // Cópia defensiva: o pdf.js transfere o buffer ao worker e desanexa o
    // ArrayBuffer original. Nunca entregamos a memória do chamador.
    const dadosParaPdf = new Uint8Array(bytes)
    const tarefa = pdfjs.getDocument({
      data: dadosParaPdf,
      useWorkerFetch: false,
      isEvalSupported: false,
      disableFontFace: true,
      useSystemFonts: true,
      verbosity: 0,
    })

    try {
      const documento = await tarefa.promise
      totalPaginas = documento.numPages

      if (totalPaginas > config.limitePaginas) {
        mensagemLimite = `PDF com ${totalPaginas} páginas; processadas apenas as primeiras ${config.limitePaginas}`
      }

      const quantidade = Math.min(totalPaginas, config.limitePaginas)
      for (let indice = 1; indice <= quantidade; indice += 1) {
        verificarAbort(config)
        const pagina = await analisarPagina(documento, indice, config)
        paginas.push(pagina)
        config.aoProgresso?.({
          pagina: indice,
          totalPaginas,
          estado: pagina.estado,
        })
      }
    } finally {
      // Libera worker, fontes e streams mesmo em caso de cancelamento.
      await tarefa.destroy()
    }
  } catch (erro) {
    falhaDocumento = classificarFalha(erro)
  }

  const estado = derivarEstado(paginas, falhaDocumento, mensagemLimite !== undefined)
  const mensagens = [
    falhaDocumento?.mensagem,
    mensagemLimite,
  ].filter((mensagem): mensagem is string => mensagem !== undefined)

  return {
    paginas,
    estado,
    totalPaginas,
    paginasProcessadas: paginas.length,
    paginasQuePrecisamOcr: paginas
      .filter((pagina) => pagina.precisaOcr)
      .map((pagina) => pagina.pagina),
    metodo: 'camada_texto_pdfjs',
    versaoExtrator: VERSAO_EXTRATOR,
    executadoEm,
    ...(mensagens.length > 0 ? { mensagemErro: mensagens.join('; ') } : {}),
  }
}

/**
 * Converte o resultado em linhas compatíveis com `documento_extracao`.
 * FUNÇÃO PURA: não grava nada e não recebe tenant — a RPC futura (P2.5e)
 * acrescenta condomínio, documento, anexo e chave de execução no backend.
 */
export function mapearParaRegistroExtracao(
  resultado: ResultadoExtracaoPdf,
): RegistroExtracaoParaPersistencia[] {
  if (resultado.paginas.length === 0) {
    return [
      {
        pagina: null,
        tipo_processamento: 'texto',
        metodo: resultado.metodo,
        versao_extrator: resultado.versaoExtrator,
        resultado: 'FALHA',
        estado: 'FALHA',
        texto_extraido: '',
        metadados_extraidos: { estado_extracao: resultado.estado },
        mensagem_erro: resultado.mensagemErro ?? 'extração sem páginas processadas',
      },
    ]
  }

  return resultado.paginas.map((pagina) => {
    const tecnico = pagina.estado === 'CONCLUIDA'
      ? ({ resultado: 'SUCESSO', estado: 'CONCLUIDA' } as const)
      : pagina.estado === 'FALHA' || pagina.estado === 'CANCELADO'
        ? ({ resultado: 'FALHA', estado: 'FALHA' } as const)
        : ({ resultado: 'SUCESSO', estado: 'PARCIAL' } as const)

    return {
      pagina: pagina.pagina,
      tipo_processamento: 'texto' as const,
      metodo: resultado.metodo,
      versao_extrator: resultado.versaoExtrator,
      ...tecnico,
      texto_extraido: pagina.texto,
      metadados_extraidos: {
        ...pagina.metadados,
        estado_pagina: pagina.estado,
        precisa_ocr: pagina.precisaOcr,
        tem_conteudo_grafico: pagina.temConteudoGrafico,
      },
      ...(pagina.mensagemErro ? { mensagem_erro: pagina.mensagemErro } : {}),
    }
  })
}

/** Converte a fonte em bytes sem modificar o original. */
async function paraBytes(
  fonte: FontePdf,
  config: Configuracao,
): Promise<Uint8Array> {
  let bytes: Uint8Array
  if (typeof Blob !== 'undefined' && fonte instanceof Blob) {
    if (fonte.size > config.tamanhoMaximoBytes) {
      throw new LimiteExtracaoError(
        `arquivo de ${fonte.size} bytes excede o limite de ${config.tamanhoMaximoBytes} bytes`,
      )
    }
    bytes = new Uint8Array(await fonte.arrayBuffer())
  } else if (fonte instanceof Uint8Array) {
    bytes = fonte
  } else {
    bytes = new Uint8Array(fonte as ArrayBuffer)
  }

  if (bytes.byteLength > config.tamanhoMaximoBytes) {
    throw new LimiteExtracaoError(
      `arquivo de ${bytes.byteLength} bytes excede o limite de ${config.tamanhoMaximoBytes} bytes`,
    )
  }
  if (bytes.byteLength === 0) {
    throw new LimiteExtracaoError('arquivo vazio')
  }
  return bytes
}

/** Analisa uma única página, preservando seu número original. */
async function analisarPagina(
  documento: pdfjs.PDFDocumentProxy,
  numero: number,
  config: Configuracao,
): Promise<PaginaTextoExtraida> {
  const pagina = await documento.getPage(numero)
  try {
    const conteudo = await pagina.getTextContent()
    const operacoes = await pagina.getOperatorList()
    const codigos = operacoes.fnArray
    const ops = pdfjs.OPS as unknown as Record<string, number>

    const codigosTexto = new Set(
      Object.keys(ops)
        .filter((chave) => chave.startsWith('showText'))
        .map((chave) => ops[chave]!),
    )
    const codigosPintura = new Set(
      Object.keys(ops)
        .filter((chave) =>
          chave.startsWith('paint') ||
          chave === 'fill' ||
          chave === 'stroke' ||
          chave === 'constructPath',
        )
        .map((chave) => ops[chave]!),
    )

    const operacoesTexto = codigos.filter((codigo) => codigosTexto.has(codigo)).length
    const operacoesGraficas = codigos.filter((codigo) => codigosPintura.has(codigo)).length

    let texto = conteudo.items
      .map((item) => ('str' in item ? item.str : ''))
      .join('')
      .trim()

    const textoTruncado = texto.length > config.limiteCaracteresPorPagina
    if (textoTruncado) {
      texto = texto.slice(0, config.limiteCaracteresPorPagina)
    }

    const { estado, precisaOcr, mensagemErro } = classificarPagina({
      tamanhoTexto: texto.length,
      operacoesTexto,
      operacoesGraficas,
      minimoCaracteres: config.minimoCaracteres,
    })

    const metadados: MetadadosPaginaTexto = {
      tamanhoTexto: texto.length,
      operacoesGraficas,
      operacoesTexto,
      textoTruncado,
    }

    return {
      pagina: numero,
      texto,
      estado,
      temConteudoGrafico: operacoesGraficas > 0,
      precisaOcr,
      metadados,
      ...(mensagemErro ? { mensagemErro } : {}),
    }
  } finally {
    pagina.cleanup()
  }
}

/** Classificação conservadora: ausência de texto NÃO prova página em branco. */
function classificarPagina(dados: {
  readonly tamanhoTexto: number
  readonly operacoesTexto: number
  readonly operacoesGraficas: number
  readonly minimoCaracteres: number
}): {
  readonly estado: EstadoPaginaTexto
  readonly precisaOcr: boolean
  readonly mensagemErro?: string
} {
  if (dados.tamanhoTexto >= dados.minimoCaracteres) {
    return { estado: 'CONCLUIDA', precisaOcr: false }
  }

  if (dados.operacoesTexto > 0 || dados.tamanhoTexto > 0) {
    return {
      estado: 'TEXTO_INSUFICIENTE',
      precisaOcr: false,
      mensagemErro: 'texto abaixo do limite mínimo',
    }
  }

  if (dados.operacoesGraficas > 0) {
    return {
      estado: 'SEM_CAMADA_TEXTO',
      precisaOcr: true,
      mensagemErro: 'página com conteúdo gráfico e sem camada textual — pode precisar de OCR',
    }
  }

  return {
    estado: 'PAGINA_EM_BRANCO',
    precisaOcr: false,
    mensagemErro: 'sem texto e sem operações gráficas — provável página em branco',
  }
}

/** Estado técnico global, derivado apenas das páginas e de falhas técnicas. */
function derivarEstado(
  paginas: readonly PaginaTextoExtraida[],
  falha: FalhaDocumento | undefined,
  limiteExcedido: boolean,
): EstadoExtracaoPdf {
  if (falha) return falha.estado
  if (paginas.length === 0) return 'FALHA'

  const estados = new Set(paginas.map((pagina) => pagina.estado))
  const comTexto = paginas.filter((pagina) => pagina.metadados.tamanhoTexto > 0).length
  const comFalha = paginas.filter((pagina) => pagina.estado === 'FALHA').length

  let estado: EstadoExtracaoPdf
  if (comFalha === paginas.length) {
    estado = 'FALHA'
  } else if (estados.size === 1 && estados.has('CONCLUIDA')) {
    estado = 'CONCLUIDA'
  } else if (comTexto === 0 && paginas.some((p) => p.temConteudoGrafico)) {
    estado = 'SEM_CAMADA_TEXTO'
  } else if (comTexto === 0) {
    estado = 'TEXTO_INSUFICIENTE'
  } else if (estados.has('CONCLUIDA') || estados.has('FALHA')) {
    estado = 'PARCIAL'
  } else {
    estado = 'TEXTO_INSUFICIENTE'
  }

  if (limiteExcedido && estado === 'CONCLUIDA') return 'PARCIAL'
  return estado
}

/** Traduz exceções do pdf.js para estados técnicos sem expor detalhes internos. */
function classificarFalha(erro: unknown): FalhaDocumento {
  if (erro instanceof ExtracaoCanceladaError || erro instanceof LimiteExtracaoError) {
    if (erro instanceof LimiteExtracaoError) {
      return { estado: 'FALHA', mensagem: erro.message }
    }
    return { estado: 'CANCELADO', mensagem: 'extração cancelada pelo usuário' }
  }

  const nome = erro instanceof Error ? erro.name : ''
  const mensagem = erro instanceof Error ? erro.message : String(erro)
  const texto = `${nome} ${mensagem}`.toLowerCase()

  if (texto.includes('password') || texto.includes('senha') || texto.includes('crypted')) {
    return { estado: 'PROTEGIDO', mensagem: 'PDF protegido por senha' }
  }
  if (texto.includes('cancel')) {
    return { estado: 'CANCELADO', mensagem: 'extração cancelada' }
  }
  return { estado: 'INVALIDO', mensagem: 'PDF inválido ou corrompido' }
}

/** Verifica cancelamento antes de cada etapa demorada. */
function verificarAbort(config: Configuracao): void {
  if (config.sinalAbort?.aborted) throw new ExtracaoCanceladaError()
}
