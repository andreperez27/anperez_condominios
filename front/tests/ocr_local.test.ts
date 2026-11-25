// @vitest-environment node
/**
 * Testes do OCR local sob demanda (P2.5d — E5.15).
 *
 * O worker é simulado: o que se verifica é a orquestração (seleção de
 * páginas, progresso, cancelamento, estados, mapeamento e isolamento).
 * Nenhum Supabase é importado e nenhum dado é gravado.
 */
import { beforeEach, describe, expect, it, vi } from 'vitest'
import type { ResultadoExtracaoPdf } from '../src/lib/ingestao/index'

const hoisted = vi.hoisted(() => ({
  fila: [] as Array<{ text: string; confidence: number }>,
  erros: new Map<number, string>(),
  recognize: vi.fn(),
  terminate: vi.fn(),
  createWorker: vi.fn(),
}))

vi.mock('tesseract.js', () => ({
  createWorker: hoisted.createWorker,
}))

const { reconhecerOcr, mapearOcrParaRegistroExtracao, VERSAO_OCR } =
  await import('../src/lib/ingestao/index')

function resultadoTexto(paginasQuePrecisamOcr: readonly number[]): ResultadoExtracaoPdf {
  return {
    paginas: [
      { pagina: 1, texto: 'TEXTO', estado: 'CONCLUIDA', temConteudoGrafico: false, precisaOcr: false, metadados: { tamanhoTexto: 5, operacoesGraficas: 0, operacoesTexto: 1, textoTruncado: false } },
      { pagina: 2, texto: '', estado: 'SEM_CAMADA_TEXTO', temConteudoGrafico: true, precisaOcr: true, metadados: { tamanhoTexto: 0, operacoesGraficas: 3, operacoesTexto: 0, textoTruncado: false } },
      { pagina: 3, texto: 'TEXTO', estado: 'CONCLUIDA', temConteudoGrafico: false, precisaOcr: false, metadados: { tamanhoTexto: 5, operacoesGraficas: 0, operacoesTexto: 1, textoTruncado: false } },
      { pagina: 4, texto: '', estado: 'SEM_CAMADA_TEXTO', temConteudoGrafico: true, precisaOcr: true, metadados: { tamanhoTexto: 0, operacoesGraficas: 2, operacoesTexto: 0, textoTruncado: false } },
    ],
    estado: 'PARCIAL',
    totalPaginas: 4,
    paginasProcessadas: 4,
    paginasQuePrecisamOcr,
    metodo: 'camada_texto_pdfjs',
    versaoExtrator: '2.5c-pdfjs-4.10.38',
    executadoEm: '2026-11-24T00:00:00.000Z',
  }
}

const imagens = [1, 2, 3, 4].map((pagina) => ({
  pagina,
  imagem: new Uint8Array([pagina]),
}))

beforeEach(() => {
  hoisted.fila = [
    { text: 'NOTA FISCAL DE TESTE', confidence: 91 },
    { text: 'RECIBO DE TESTE', confidence: 88 },
  ]
  hoisted.erros.clear()
  hoisted.recognize.mockReset()
  hoisted.terminate.mockReset()
  hoisted.createWorker.mockReset()
  hoisted.terminate.mockResolvedValue({})
  hoisted.recognize.mockImplementation(async () => {
    const item = hoisted.fila.shift() ?? { text: '', confidence: 0 }
    return { data: { text: item.text, confidence: item.confidence } }
  })
  hoisted.createWorker.mockResolvedValue({
    recognize: hoisted.recognize,
    terminate: hoisted.terminate,
  })
})

describe('1-5. Seleção, idioma e progresso', () => {
  it('1. somente páginas de paginasQuePrecisamOcr são processadas', async () => {
    const resultado = await reconhecerOcr(resultadoTexto([2, 4]), imagens)
    expect(resultado.paginas.map((p) => p.pagina)).toEqual([2, 4])
    expect(hoisted.recognize).toHaveBeenCalledTimes(2)
  })

  it('2. idioma português e caminhos locais (nenhum serviço externo)', async () => {
    await reconhecerOcr(resultadoTexto([2]), imagens)
    const chamada = hoisted.createWorker.mock.calls[0]!
    expect(chamada[0]).toBe('por')
    const opcoes = chamada[2] as Record<string, string>
    for (const chave of ['langPath', 'corePath', 'workerPath']) {
      expect(String(opcoes[chave])).not.toMatch(/^https?:\/\//)
    }
  })

  it('3. progresso é reportado por página', async () => {
    const progressos: number[] = []
    await reconhecerOcr(resultadoTexto([2, 4]), imagens, {
      aoProgresso: (p) => progressos.push(p.pagina),
    })
    expect(progressos).toEqual([2, 4])
  })

  it('4. resultado é identificado como extração OCR', async () => {
    const resultado = await reconhecerOcr(resultadoTexto([2]), imagens)
    expect(resultado.metodo).toBe('ocr_local_tesseract')
    expect(resultado.idioma).toBe('por')
    expect(resultado.versaoExtrator).toBe(VERSAO_OCR)
    expect(resultado.estado).toBe('CONCLUIDA')
  })

  it('5. nenhuma página selecionada não inicia worker', async () => {
    const resultado = await reconhecerOcr(resultadoTexto([]), imagens)
    expect(resultado.estado).toBe('CONCLUIDA')
    expect(resultado.paginas).toHaveLength(0)
    expect(hoisted.createWorker).not.toHaveBeenCalled()
  })
})

describe('6-9. Cancelamento, recursos e preservação', () => {
  it('6. cancelamento antes do início', async () => {
    const controle = new AbortController()
    controle.abort()
    const resultado = await reconhecerOcr(resultadoTexto([2]), imagens, {
      sinalAbort: controle.signal,
    })
    expect(resultado.estado).toBe('CANCELADO')
    expect(hoisted.createWorker).not.toHaveBeenCalled()
  })

  it('7. cancelamento entre páginas', async () => {
    const controle = new AbortController()
    const resultado = await reconhecerOcr(resultadoTexto([2, 4]), imagens, {
      sinalAbort: controle.signal,
      aoProgresso: () => controle.abort(),
    })
    expect(resultado.estado).toBe('CANCELADO')
    expect(resultado.paginas).toHaveLength(1)
  })

  it('8. worker e memória são liberados ao final', async () => {
    await reconhecerOcr(resultadoTexto([2, 4]), imagens)
    expect(hoisted.terminate).toHaveBeenCalledTimes(1)
  })

  it('9. imagens de entrada não são modificadas', async () => {
    const copia = imagens.map((item) => Array.from(item.imagem))
    await reconhecerOcr(resultadoTexto([2, 4]), imagens)
    expect(imagens.map((item) => Array.from(item.imagem))).toEqual(copia)
  })
})

describe('10-16. Estado, reprocessamento e compatibilidade', () => {
  it('10. reprocessamento não sobrescreve resultado anterior', async () => {
    const primeiro = await reconhecerOcr(resultadoTexto([2]), imagens)
    hoisted.fila = [{ text: 'SEGUNDO RECONHECIMENTO', confidence: 70 }]
    const segundo = await reconhecerOcr(resultadoTexto([2]), imagens)
    expect(primeiro.paginas[0]?.texto).toBe('NOTA FISCAL DE TESTE')
    expect(segundo.paginas[0]?.texto).toBe('SEGUNDO RECONHECIMENTO')
  })

  it('11. falha de uma página gera estado técnico FALHA', async () => {
    hoisted.recognize.mockRejectedValueOnce(new Error('falha no worker'))
    const resultado = await reconhecerOcr(resultadoTexto([2]), imagens)
    expect(resultado.paginas[0]?.estado).toBe('FALHA')
    expect(resultado.estado).toBe('FALHA')
    expect(resultado.paginas[0]?.mensagemErro).toContain('falha no worker')
  })

  it('12. texto vazio é SEM_TEXTO e texto curto é TEXTO_INSUFICIENTE', async () => {
    hoisted.fila = [
      { text: '', confidence: 0 },
      { text: 'NF', confidence: 60 },
    ]
    const resultado = await reconhecerOcr(resultadoTexto([2, 4]), imagens)
    expect(resultado.paginas[0]?.estado).toBe('SEM_TEXTO')
    expect(resultado.paginas[1]?.estado).toBe('TEXTO_INSUFICIENTE')
  })

  it('13. compatibilidade com documento_extracao', async () => {
    const resultado = await reconhecerOcr(resultadoTexto([2]), imagens)
    const registros = mapearOcrParaRegistroExtracao(resultado)
    expect(registros).toHaveLength(1)
    expect(registros[0]!.tipo_processamento).toBe('ocr')
    expect(registros[0]!.pagina).toBe(2)
    expect(['CONCLUIDA', 'PARCIAL', 'ILEGIVEL', 'FALHA']).toContain(registros[0]!.estado)
    if (registros[0]!.resultado === 'FALHA') {
      expect(registros[0]!.mensagem_erro).toBeTruthy()
    }
  })

  it('14. isolamento: nenhum campo de tenant é produzido', async () => {
    const resultado = await reconhecerOcr(resultadoTexto([2]), imagens)
    expect(Object.keys(resultado)).not.toContain('condominioId')
    expect(Object.keys(resultado)).not.toContain('usuarioId')
    const registro = mapearOcrParaRegistroExtracao(resultado)[0]!
    expect(Object.keys(registro)).not.toContain('condominio_id')
    expect(Object.keys(registro)).not.toContain('registrado_por')
  })

  it('15. nenhuma decisão humana é alterada', async () => {
    const resultado = await reconhecerOcr(resultadoTexto([2]), imagens)
    for (const chave of Object.keys(resultado)) {
      expect(chave).not.toMatch(/conferid|revis|vincul|confirm/)
    }
  })

  it('16. parcial quando há mistura de sucesso e falha', async () => {
    hoisted.fila = [{ text: 'NOTA FISCAL DE TESTE', confidence: 90 }, { text: '', confidence: 0 }]
    const resultado = await reconhecerOcr(resultadoTexto([2, 4]), imagens)
    expect(resultado.estado).toBe('PARCIAL')
  })
})
