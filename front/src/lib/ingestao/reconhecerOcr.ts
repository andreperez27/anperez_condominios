/**
 * OCR local sob demanda (P2.5d — E5.15).
 *
 * Usa tesseract.js com modelo e core LOCAIS — nenhum serviço externo é
 * contatado em tempo de execução. As páginas são escolhidas a partir de
 * `paginasQuePrecisamOcr`, produzido pelo extrator textual da P2.5c.
 *
 * Não grava nada, não cria vínculo, não altera PDF nem decisão humana.
 */
import { createWorker } from 'tesseract.js'
import corePathPadrao from 'tesseract.js-core/tesseract-core-simd-lstm.wasm.js?url'
import workerPathPadrao from 'tesseract.js/src/worker-script/browser/index.js?url'
import arquivoIdioma from '@tesseract.js-data/por/4.0.0_best_int/por.traineddata.gz?url'
import type { ResultadoExtracaoPdf } from './tipos'
import type {
  EstadoOcr,
  EstadoPaginaOcr,
  ImagemPagina,
  OpcoesOcr,
  PaginaOcrResultado,
  RegistroOcrParaPersistencia,
  ResultadoOcr,
} from './tiposOcr'

export const VERSAO_OCR = '2.5d-tesseract-7.0.0-por'

const MINIMO_CARACTERES_PADRAO = 10

class OcrCanceladaError extends Error {
  constructor() {
    super('OCR cancelado')
    this.name = 'OcrCanceladaError'
  }
}

function pastaDoIdioma(url: string): string {
  return new URL('.', new URL(url, import.meta.url)).href
}

/**
 * Executa OCR somente nas páginas indicadas pelo extrator textual.
 * O chamador fornece as imagens já renderizadas — o PDF original não é tocado.
 */
export async function reconhecerOcr(
  resultadoTexto: ResultadoExtracaoPdf,
  imagens: readonly ImagemPagina[],
  opcoes: OpcoesOcr = {},
): Promise<ResultadoOcr> {
  const selecionadas = new Set(resultadoTexto.paginasQuePrecisamOcr)
  const paginas = imagens
    .filter((item) => selecionadas.has(item.pagina))
    .sort((a, b) => a.pagina - b.pagina)
  const executadoEm = new Date().toISOString()
  const resultados: PaginaOcrResultado[] = []

  const minimo = opcoes.minimoCaracteres ?? MINIMO_CARACTERES_PADRAO
  const opcoesWorker = {
    langPath: opcoes.langPath ?? pastaDoIdioma(arquivoIdioma),
    corePath: opcoes.corePath ?? corePathPadrao,
    workerPath: opcoes.workerPath ?? workerPathPadrao,
    cachePath: opcoes.cachePath ?? '.',
    cacheMethod: 'none' as const,
    gzip: true,
    workerBlobURL: false,
    logger: () => undefined,
  }

  let estadoGlobal: EstadoOcr = 'CONCLUIDA'
  let mensagemErro: string | undefined

  if (paginas.length === 0) {
    return {
      paginas: [],
      estado: 'CONCLUIDA',
      totalPaginasSelecionadas: 0,
      paginasProcessadas: 0,
      metodo: 'ocr_local_tesseract',
      idioma: 'por',
      versaoExtrator: VERSAO_OCR,
      executadoEm,
    }
  }

  let worker: Awaited<ReturnType<typeof createWorker>> | undefined
  try {
    verificarAbort(opcoes)
    worker = await createWorker('por', 1, opcoesWorker)

    for (const item of paginas) {
      verificarAbort(opcoes)
      try {
        // tesseract aceita bytes estruturados; a tipagem declara apenas
        // tipos de imagem do DOM/Node, daí o cast restrito a esta chamada.
        const resultado = await worker.recognize(item.imagem as never)
        const texto = (resultado.data.text ?? '').trim()
        const confianca = resultado.data.confidence
        const estado: EstadoPaginaOcr =
          texto.length === 0
            ? 'SEM_TEXTO'
            : texto.length < minimo
              ? 'TEXTO_INSUFICIENTE'
              : 'CONCLUIDA'

        resultados.push({
          pagina: item.pagina,
          texto,
          estado,
          confiancaMediana: typeof confianca === 'number' ? confianca : null,
          ...(estado === 'SEM_TEXTO'
            ? { mensagemErro: 'OCR não encontrou texto na imagem' }
            : {}),
        })
      } catch (erro) {
        resultados.push({
          pagina: item.pagina,
          texto: '',
          estado: 'FALHA',
          confiancaMediana: null,
          mensagemErro: erro instanceof Error ? erro.message : 'falha no OCR',
        })
      }
      opcoes.aoProgresso?.({
        pagina: item.pagina,
        totalPaginas: paginas.length,
        estado: resultados[resultados.length - 1]!.estado,
      })
    }
  } catch (erro) {
    if (erro instanceof OcrCanceladaError) {
      estadoGlobal = 'CANCELADO'
      mensagemErro = 'OCR cancelado pelo usuário'
    } else {
      estadoGlobal = 'FALHA'
      mensagemErro = erro instanceof Error ? erro.message : 'falha ao iniciar OCR'
    }
  } finally {
    if (worker) await worker.terminate()
  }

  if (estadoGlobal === 'CONCLUIDA') {
    const estados = new Set(resultados.map((item) => item.estado))
    const concluidas = resultados.filter((item) => item.estado === 'CONCLUIDA').length
    if (estados.has('FALHA') && concluidas === 0) {
      estadoGlobal = 'FALHA'
      mensagemErro = 'todas as páginas falharam no OCR'
    } else if (concluidas === resultados.length && resultados.length > 0) {
      estadoGlobal = 'CONCLUIDA'
    } else {
      estadoGlobal = 'PARCIAL'
    }
  }

  return {
    paginas: resultados,
    estado: estadoGlobal,
    totalPaginasSelecionadas: paginas.length,
    paginasProcessadas: resultados.length,
    metodo: 'ocr_local_tesseract',
    idioma: 'por',
    versaoExtrator: VERSAO_OCR,
    executadoEm,
    ...(mensagemErro ? { mensagemErro } : {}),
  }
}

/** Adaptador puro para `documento_extracao` — sem tenant e sem decisão humana. */
export function mapearOcrParaRegistroExtracao(
  resultado: ResultadoOcr,
): RegistroOcrParaPersistencia[] {
  return resultado.paginas.map((pagina) => {
    const tecnico = pagina.estado === 'CONCLUIDA'
      ? ({ resultado: 'SUCESSO', estado: 'CONCLUIDA' } as const)
      : pagina.estado === 'FALHA' || pagina.estado === 'CANCELADO'
        ? ({ resultado: 'FALHA', estado: 'FALHA' } as const)
        : ({ resultado: 'SUCESSO', estado: 'PARCIAL' } as const)

    return {
      pagina: pagina.pagina,
      tipo_processamento: 'ocr' as const,
      metodo: resultado.metodo,
      versao_extrator: resultado.versaoExtrator,
      ...tecnico,
      texto_extraido: pagina.texto,
      metadados_extraidos: {
        estado_pagina_ocr: pagina.estado,
        confianca: pagina.confiancaMediana,
        idioma: resultado.idioma,
        origem: 'ocr',
      },
      ...(pagina.mensagemErro ? { mensagem_erro: pagina.mensagemErro } : {}),
    }
  })
}

function verificarAbort(opcoes: OpcoesOcr): void {
  if (opcoes.sinalAbort?.aborted) throw new OcrCanceladaError()
}

