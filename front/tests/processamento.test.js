/* Testes do cliente de processamento automatico (E6.6.2). */
import { describe, it, expect, vi, beforeEach } from 'vitest'

const mocks = vi.hoisted(() => ({
  invoke: vi.fn(),
  from: vi.fn(),
}))

vi.mock('../src/lib/supabaseClient.js', () => ({
  supabase: {
    functions: { invoke: (...a) => mocks.invoke(...a) },
    from: (...a) => mocks.from(...a),
  },
}))

import { iniciarProcessamento, listarProcessamento, EM_ANDAMENTO } from '../src/lib/processamento.js'

describe('cliente de processamento', () => {
  beforeEach(() => {
    mocks.invoke.mockReset()
    mocks.from.mockReset()
  })

  it('envia apenas o id da fonte e o sinalizador de reprocessamento', async () => {
    mocks.invoke.mockResolvedValue({ data: { status: 'processado' }, error: null })
    const r = await iniciarProcessamento('fonte-1', { forcar: true })
    expect(r.status).toBe('processado')
    expect(mocks.invoke).toHaveBeenCalledWith('processar-documento', {
      body: { p_fonte_id: 'fonte-1', forcar: true },
    })
  })

  it('traduz erro de sessao sem revelar detalhes', async () => {
    mocks.invoke.mockResolvedValue({ data: null, error: { message: 'JWT expirado' } })
    await expect(iniciarProcessamento('fonte-1')).rejects.toThrow(/sessão expirou/i)
  })

  it('filtra a listagem pelo condominio e pela competencia', async () => {
    const eq = vi.fn().mockReturnThis()
    const order = vi.fn().mockReturnThis()
    const limit = vi.fn().mockResolvedValue({ data: [], error: null })
    const builder = { eq, order, limit }
    mocks.from.mockReturnValue({ select: () => builder })
    await listarProcessamento('cond-A', 'comp-1')
    expect(mocks.from).toHaveBeenCalledWith('v_processamento_documentos')
    expect(eq).toHaveBeenCalledWith('condominio_id', 'cond-A')
    expect(eq).toHaveBeenCalledWith('competencia_id', 'comp-1')
  })

  it('considera em andamento apenas estados que ainda mudam', () => {
    expect(EM_ANDAMENTO.has('processando')).toBe(true)
    expect(EM_ANDAMENTO.has('aguardando_processamento')).toBe(true)
    expect(EM_ANDAMENTO.has('processado')).toBe(false)
  })
})
