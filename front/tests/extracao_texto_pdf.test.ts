// @vitest-environment node
/**
 * Testes do extrator de camada textual de PDF (P2.5c — E5.14).
 *
 * Todos os PDFs são SINTÉTICOS, gerados em memória neste arquivo. Nenhum
 * documento real é lido, nenhum upload é feito e nenhum dado é gravado.
 */
import { describe, expect, it } from 'vitest'
import * as pdfjs from 'pdfjs-dist/legacy/build/pdf.mjs'

// O worker é resolvido localmente antes de carregar o módulo, para que os
// testes funcionem tanto no Node quanto no navegador (Vite).
pdfjs.GlobalWorkerOptions.workerSrc = new URL(
  '../node_modules/pdfjs-dist/legacy/build/pdf.worker.mjs',
  import.meta.url,
).href

const { extrairTextoPdf, mapearParaRegistroExtracao, VERSAO_EXTRATOR } =
  await import('../src/lib/ingestao/index')

interface PaginaFixture {
  readonly texto?: string
  readonly grafico?: boolean
}

/** Gera um PDF válido em memória, com xref correto e páginas numeradas. */
function criarPdf(paginas: readonly PaginaFixture[]): Uint8Array {
  const partes: string[] = []
  const deslocamentos: number[] = [0]
  let posicao = 0

  function acrescentar(trecho: string): void {
    partes.push(trecho)
    posicao += trecho.length
  }

  function objeto(id: number, corpo: string): void {
    deslocamentos[id] = posicao
    acrescentar(`${id} 0 obj\n${corpo}\nendobj\n`)
  }

  acrescentar('%PDF-1.4\n')
  const totalPaginas = paginas.length
  objeto(1, '<< /Type /Catalog /Pages 2 0 R >>')
  objeto(
    2,
    `<< /Type /Pages /Kids [${paginas.map((_, i) => `${3 + i * 2} 0 R`).join(' ')}] /Count ${totalPaginas} >>`,
  )

  const idFonte = 3 + totalPaginas * 2
  paginas.forEach((pagina, indice) => {
    const idPagina = 3 + indice * 2
    const idConteudo = idPagina + 1
    objeto(
      idPagina,
      `<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] ` +
        `/Resources << /Font << /F1 ${idFonte} 0 R >> >> /Contents ${idConteudo} 0 R >>`,
    )
    const fluxo = pagina.texto
      ? `BT /F1 12 Tf 72 720 Td (${pagina.texto}) Tj ET\n`
      : pagina.grafico
        ? '0 0 100 100 re f\n'
        : ''
    objeto(
      idConteudo,
      `<< /Length ${fluxo.length} >>\nstream\n${fluxo}endstream`,
    )
  })

  objeto(idFonte, '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>')

  const inicioXref = posicao
  const totalObjetos = idFonte + 1
  acrescentar(`xref\n0 ${totalObjetos}\n0000000000 65535 f \n`)
  for (let id = 1; id < totalObjetos; id += 1) {
    acrescentar(`${String(deslocamentos[id]).padStart(10, '0')} 00000 n \n`)
  }
  acrescentar(
    `trailer\n<< /Size ${totalObjetos} /Root 1 0 R >>\nstartxref\n${inicioXref}\n%%EOF\n`,
  )

  return Uint8Array.from(partes.join(''), (caractere) => caractere.charCodeAt(0))
}

/** Gera um PDF com dicionário /Encrypt, sem senha fornecida. */
function criarPdfProtegido(): Uint8Array {
  const partes: string[] = []
  const deslocamentos: number[] = [0]
  let posicao = 0
  function acrescentar(trecho: string): void {
    partes.push(trecho)
    posicao += trecho.length
  }
  function objeto(id: number, corpo: string): void {
    deslocamentos[id] = posicao
    acrescentar(`${id} 0 obj\n${corpo}\nendobj\n`)
  }
  acrescentar('%PDF-1.4\n')
  objeto(1, '<< /Type /Catalog /Pages 2 0 R >>')
  objeto(2, '<< /Type /Pages /Kids [3 0 R] /Count 1 >>')
  objeto(3, '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R >>')
  objeto(4, '<< /Length 0 >>\nstream\n\nendstream')
  objeto(
    5,
    `<< /Filter /Standard /V 1 /R 2 /O <${'00'.repeat(32)}> /U <${'00'.repeat(32)}> /P -4 >>`,
  )
  const inicioXref = posicao
  acrescentar('xref\n0 6\n0000000000 65535 f \n')
  for (let id = 1; id < 6; id += 1) {
    acrescentar(`${String(deslocamentos[id]).padStart(10, '0')} 00000 n \n`)
  }
  acrescentar(
    'trailer\n<< /Size 6 /Root 1 0 R /Encrypt 5 0 R ' +
      '/ID [<0102030405060708> <0102030405060708>] >>\n' +
      `startxref\n${inicioXref}\n%%EOF\n`,
  )
  return Uint8Array.from(partes.join(''), (caractere) => caractere.charCodeAt(0))
}

describe('1-7. Extração textual e numeração', () => {
  it('1. PDF com texto em todas as páginas', async () => {
    const resultado = await extrairTextoPdf(
      criarPdf([{ texto: 'PRIMEIRA PAGINA DO DOCUMENTO DE TESTE' }, { texto: 'SEGUNDA PAGINA DO DOCUMENTO DE TESTE' }]),
    )
    expect(resultado.estado).toBe('CONCLUIDA')
    expect(resultado.paginas).toHaveLength(2)
    expect(resultado.paginas.map((p) => p.texto)).toEqual([
      'PRIMEIRA PAGINA DO DOCUMENTO DE TESTE',
      'SEGUNDA PAGINA DO DOCUMENTO DE TESTE',
    ])
  })

  it('2. PDF com páginas textuais e digitalizadas', async () => {
    const resultado = await extrairTextoPdf(
      criarPdf([{ texto: 'PAGINA COM TEXTO SUFICIENTE PARA EXTRACAO' }, { grafico: true }]),
    )
    expect(resultado.estado).toBe('PARCIAL')
    expect(resultado.paginas[1]?.estado).toBe('SEM_CAMADA_TEXTO')
    expect(resultado.paginasQuePrecisamOcr).toEqual([2])
  })

  it('3. PDF totalmente digitalizado', async () => {
    const resultado = await extrairTextoPdf(
      criarPdf([{ grafico: true }, { grafico: true }]),
    )
    expect(resultado.estado).toBe('SEM_CAMADA_TEXTO')
    expect(resultado.paginas.every((p) => p.precisaOcr)).toBe(true)
  })

  it('4. Página em branco não é tratada como digitalizada', async () => {
    const resultado = await extrairTextoPdf(criarPdf([{}]))
    expect(resultado.paginas[0]?.estado).toBe('PAGINA_EM_BRANCO')
    expect(resultado.paginas[0]?.precisaOcr).toBe(false)
  })

  it('5. Texto insuficiente é identificado', async () => {
    const resultado = await extrairTextoPdf(criarPdf([{ texto: 'NF 1234' }]), {
      minimoCaracteres: 100,
    })
    expect(resultado.paginas[0]?.estado).toBe('TEXTO_INSUFICIENTE')
    expect(resultado.estado).toBe('TEXTO_INSUFICIENTE')
  })

  it('6. PDF com múltiplas páginas é processado página a página', async () => {
    const estados: string[] = []
    const resultado = await extrairTextoPdf(
      criarPdf([
        { texto: 'PAGINA UM DO DOCUMENTO DE TESTE' },
        { texto: 'PAGINA DOIS DO DOCUMENTO DE TESTE' },
        { texto: 'PAGINA TRES DO DOCUMENTO DE TESTE' },
        { texto: 'PAGINA QUATRO DO DOCUMENTO DE TESTE' },
        { texto: 'PAGINA CINCO DO DOCUMENTO DE TESTE' },
      ]),
      { aoProgresso: (p) => estados.push(p.estado) },
    )
    expect(resultado.paginas).toHaveLength(5)
    expect(estados).toHaveLength(5)
    expect(resultado.estado).toBe('CONCLUIDA')
  })

  it('7. Numeração original das páginas é preservada', async () => {
    const resultado = await extrairTextoPdf(
      criarPdf([{ texto: 'A' }, { texto: 'B' }, { texto: 'C' }]),
    )
    expect(resultado.paginas.map((p) => p.pagina)).toEqual([1, 2, 3])
    expect(resultado.totalPaginas).toBe(3)
  })
})

describe('8-11. Falhas técnicas', () => {
  it('8. PDF inválido', async () => {
    const resultado = await extrairTextoPdf(
      Uint8Array.from('isto nao e um pdf', (c) => c.charCodeAt(0)),
    )
    expect(resultado.estado).toBe('INVALIDO')
    expect(resultado.paginas).toHaveLength(0)
    expect(resultado.mensagemErro).toBeTruthy()
  })

  it('9. PDF protegido por senha', async () => {
    const resultado = await extrairTextoPdf(criarPdfProtegido())
    expect(resultado.estado).toBe('PROTEGIDO')
    expect(resultado.paginas).toHaveLength(0)
  })

  it('10. Cancelamento antes do início e entre páginas', async () => {
    const antes = new AbortController()
    antes.abort()
    const resultadoAntes = await extrairTextoPdf(criarPdf([{ texto: 'TEXTO SUFICIENTE PARA EXTRACAO' }]), {
      sinalAbort: antes.signal,
    })
    expect(resultadoAntes.estado).toBe('CANCELADO')
    expect(resultadoAntes.paginas).toHaveLength(0)

    const durante = new AbortController()
    const resultadoDurante = await extrairTextoPdf(
      criarPdf([{ texto: 'PAGINA UM DO TESTE' }, { texto: 'PAGINA DOIS DO TESTE' }]),
      {
        sinalAbort: durante.signal,
        aoProgresso: () => durante.abort(),
      },
    )
    expect(resultadoDurante.estado).toBe('CANCELADO')
    expect(resultadoDurante.paginas).toHaveLength(1)
  })

  it('11. Falha de processamento por limite técnico', async () => {
    const grande = new Blob([new Uint8Array(64)], { type: 'application/pdf' })
    const resultado = await extrairTextoPdf(grande, { tamanhoMaximoBytes: 10 })
    expect(resultado.estado).toBe('FALHA')
    expect(resultado.mensagemErro).toContain('excede o limite')
  })
})

describe('12-16. Integridade, compatibilidade e isolamento', () => {
  it('12. Reprocessamento não sobrescreve resultado anterior', async () => {
    const bytes = criarPdf([{ texto: 'DOCUMENTO ORIGINAL DE TESTE COM TEXTO' }])
    const primeiro = await extrairTextoPdf(bytes)
    const segundo = await extrairTextoPdf(bytes, { minimoCaracteres: 100 })
    expect(primeiro.paginas[0]?.estado).toBe('CONCLUIDA')
    expect(segundo.paginas[0]?.estado).toBe('TEXTO_INSUFICIENTE')
    expect(primeiro.paginas[0]?.texto).toBe('DOCUMENTO ORIGINAL DE TESTE COM TEXTO')
  })

  it('13. PDF original permanece intacto', async () => {
    const bytes = criarPdf([{ texto: 'PRESERVAR BYTES DO PDF ORIGINAL' }])
    const copia = Uint8Array.from(bytes)
    await extrairTextoPdf(bytes)
    expect(Array.from(bytes)).toEqual(Array.from(copia))
  })

  it('14. Resultado é compatível com documento_extracao', async () => {
    const resultado = await extrairTextoPdf(
      criarPdf([{ texto: 'NOTA FISCAL DE TESTE COM TEXTO' }, { grafico: true }]),
    )
    const registros = mapearParaRegistroExtracao(resultado)
    expect(registros).toHaveLength(2)
    for (const registro of registros) {
      expect(registro.tipo_processamento).toBe('texto')
      expect(registro.metodo).toBe('camada_texto_pdfjs')
      expect(registro.versao_extrator.length).toBeGreaterThan(0)
      expect(['CONCLUIDA', 'PARCIAL', 'FALHA', 'ILEGIVEL']).toContain(registro.estado)
      if (registro.resultado === 'FALHA') {
        expect(registro.mensagem_erro).toBeTruthy()
      }
      if (registro.pagina !== null) expect(registro.pagina).toBeGreaterThan(0)
    }
    expect(VERSAO_EXTRATOR).toContain('pdfjs')
  })

  it('15. Isolamento: resultado não contém condomínio nem usuário', async () => {
    const resultado = await extrairTextoPdf(criarPdf([{ texto: 'TEXTO PARA TESTE DE ISOLAMENTO' }]))
    expect(Object.keys(resultado)).not.toContain('condominioId')
    expect(Object.keys(resultado)).not.toContain('usuarioId')
    const registro = mapearParaRegistroExtracao(resultado)[0]!
    expect(Object.keys(registro)).not.toContain('condominio_id')
    expect(Object.keys(registro)).not.toContain('registrado_por')
  })

  it('16. Nenhum metadado humano é alterado', async () => {
    const resultado = await extrairTextoPdf(criarPdf([{ texto: 'SEM DECISAO HUMANA NESTE DOCUMENTO' }]))
    const chaves = Object.keys(resultado)
    expect(chaves).not.toContain('conferidoPor')
    expect(chaves).not.toContain('situacaoRevisao')
    expect(chaves).not.toContain('vinculoConfirmado')
    expect(resultado.estado).toBe('CONCLUIDA')
  })
})
