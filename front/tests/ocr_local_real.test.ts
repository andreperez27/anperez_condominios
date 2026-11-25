// @vitest-environment node
/**
 * Teste REAL do OCR local com imagem sintética (P2.5d — E5.15).
 *
 * A imagem é gerada em memória com uma fontebitmap mínima; nenhum documento
 * real é usado e nenhum serviço externo é contatado (modelo e core locais).
 */
import zlib from 'node:zlib'
import { fileURLToPath } from 'node:url'
import { describe, expect, it } from 'vitest'
import type { ResultadoExtracaoPdf } from '../src/lib/ingestao/index'

const { reconhecerOcr } = await import('../src/lib/ingestao/index')

const GLIFOS: Record<string, string[]> = {
  N: ['10001', '11001', '10101', '10011', '10001', '10001', '10001'],
  F: ['11111', '10000', '10000', '11110', '10000', '10000', '10000'],
  9: ['01110', '10001', '10001', '01111', '00001', '00001', '01110'],
  ' ': ['00000', '00000', '00000', '00000', '00000', '00000', '00000'],
}

/** PNG em tons de cinza gerado sem bibliotecas externas. */
function gerarPng(texto: string): Uint8Array {
  const escala = 10
  const largura = texto.length * 6 * escala
  const altura = 7 * escala
  const pixels = new Uint8Array(largura * altura).fill(255)

  ;[...texto].forEach((caractere, indice) => {
    const glifo = GLIFOS[caractere] ?? GLIFOS[' ']!
    for (let y = 0; y < 7; y += 1) {
      for (let x = 0; x < 5; x += 1) {
        if (glifo[y]![x] !== '1') continue
        for (let dy = 0; dy < escala; dy += 1) {
          for (let dx = 0; dx < escala; dx += 1) {
            const px = (indice * 6 + x) * escala + dx
            const py = y * escala + dy
            pixels[py! * largura + px!] = 0
          }
        }
      }
    }
  })

  const linhas = new Uint8Array(altura * (1 + largura))
  for (let y = 0; y < altura; y += 1) {
    linhas[y * (1 + largura)] = 0
    for (let x = 0; x < largura; x += 1) {
      linhas[y * (1 + largura) + 1 + x] = pixels[y * largura + x]!
    }
  }

  const tabela: number[] = []
  for (let n = 0; n < 256; n += 1) {
    let c = n
    for (let k = 0; k < 8; k += 1) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1
    tabela[n] = c >>> 0
  }
  const crc = (dados: Uint8Array): number => {
    let c = 0xffffffff
    for (const byte of dados) c = tabela[(c ^ byte) & 0xff]! ^ (c >>> 8)
    return (c ^ 0xffffffff) >>> 0
  }
  const parte = (tipo: string, dados: Uint8Array): Uint8Array => {
    const tamanho = new Uint8Array(4)
    new DataView(tamanho.buffer).setUint32(0, dados.length)
    const corpo = new Uint8Array(tipo.length + dados.length)
    corpo.set([...tipo].map((c) => c.charCodeAt(0)))
    corpo.set(dados, tipo.length)
    const verificacao = new Uint8Array(4)
    new DataView(verificacao.buffer).setUint32(0, crc(corpo))
    return new Uint8Array([...tamanho, ...corpo, ...verificacao])
  }

  const cabecalho = new Uint8Array(13)
  const visao = new DataView(cabecalho.buffer)
  visao.setUint32(0, largura)
  visao.setUint32(4, altura)
  cabecalho[8] = 8
  cabecalho[9] = 0

  return new Uint8Array([
    137, 80, 78, 71, 13, 10, 26, 10,
    ...parte('IHDR', cabecalho),
    ...parte('IDAT', zlib.deflateSync(linhas) as unknown as Uint8Array),
    ...parte('IEND', new Uint8Array(0)),
  ])
}

function resultadoComOcrNaPagina(pagina: number): ResultadoExtracaoPdf {
  return {
    paginas: [],
    estado: 'SEM_CAMADA_TEXTO',
    totalPaginas: 1,
    paginasProcessadas: 0,
    paginasQuePrecisamOcr: [pagina],
    metodo: 'camada_texto_pdfjs',
    versaoExtrator: '2.5c-pdfjs-4.10.38',
    executadoEm: '2026-11-24T00:00:00.000Z',
  }
}

describe('OCR real local', () => {
  it('reconhece texto em imagem sintética com modelo português local', async () => {
    const base = fileURLToPath(new URL('../node_modules/', import.meta.url))
    const resultado = await reconhecerOcr(resultadoComOcrNaPagina(1), [
      { pagina: 1, imagem: gerarPng('NF 99') },
    ], {
      langPath: `${base}@tesseract.js-data/por/4.0.0_best_int`,
      corePath: `${base}tesseract.js-core/tesseract-core-simd-lstm.wasm.js`,
      workerPath: `${base}tesseract.js/src/worker-script/node/index.js`,
      minimoCaracteres: 3,
    })

    expect(resultado.estado).toBe('CONCLUIDA')
    expect(resultado.metodo).toBe('ocr_local_tesseract')
    expect(resultado.idioma).toBe('por')
    expect(resultado.paginas).toHaveLength(1)
    expect(resultado.paginas[0]!.texto.length).toBeGreaterThan(0)
  }, 120_000)
})
