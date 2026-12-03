import { describe, it, expect, vi, beforeEach } from 'vitest'
import { render, screen, fireEvent, waitFor, cleanup } from '@testing-library/react'

/* Regressao E6.7.1-D: o retorno de fn_compilar_competencia e' inspecionado
   pelo STATUS, nao apenas por competencia_id. Erro funcional, erro de
   comunicacao e resposta invalida sao tratados separadamente. */

const COMP = { id: 'c-uuid', ano: 2026, mes: 10 }

const estado = vi.hoisted(() => ({ retorno: null, lancar: false }))

vi.mock('../src/lib/api.js', () => ({
  lerView: vi.fn().mockResolvedValue([]),
  mensagemDeErro: (e) => String(e),
  chamarRpc: vi.fn(async (nome) => {
    if (nome === 'fn_status_compilacao') return { compilada: false }
    if (nome === 'fn_compilar_competencia') {
      if (estado.lancar) throw new Error('falha de comunicacao simulada')
      return estado.retorno
    }
    return []
  }),
}))

import { useConciliacao } from '../src/hooks/useConciliacao.js'

function Tela() {
  const painel = useConciliacao('cond', COMP)
  return (
    <div>
      <button onClick={() => painel.compilar()}>compilar</button>
      <pre data-testid="op">{JSON.stringify(painel.ultimaOperacao)}</pre>
    </div>
  )
}

async function executar() {
  cleanup()
  render(<Tela />)
  fireEvent.click(screen.getByText('compilar'))
  await waitFor(() => expect(screen.getByTestId('op').textContent).toContain('compilacao'))
  return JSON.parse(screen.getByTestId('op').textContent)
}

describe('tratamento do resultado de fn_compilar_competencia', () => {
  beforeEach(() => {
    estado.retorno = null
    estado.lancar = false
  })

  it("status erro e' tratado como falha", async () => {
    estado.retorno = {
      status: 'erro', competencia_id: COMP.id, condominio_id: 'cond',
      execucao_id: 'exec-x', erro: 'falha interna simulada',
    }
    const op = await executar()
    expect(op.ok).toBe(false)
    expect(op.tipo).toBe('compilacao')
  })

  it("status compilado e' tratado como sucesso", async () => {
    estado.retorno = {
      status: 'compilado', competencia_id: COMP.id, versao: 3,
      lancamentos_compilados: 2, serie_linhas: 2, composicao_linhas: 0,
      caixa_linhas: 0, aplicacao_linhas: 0, pendencias: [],
    }
    const op = await executar()
    expect(op.ok).toBe(true)
    expect(op.mensagem).toContain('v3')
  })

  it("excecao de comunicacao e' tratada como falha separada", async () => {
    estado.lancar = true
    const op = await executar()
    expect(op.ok).toBe(false)
    expect(op.detalhe).toContain('falha de comunicacao simulada')
  })

  it("estrutura invalida nao e' apresentada como sucesso", async () => {
    estado.retorno = {}
    const op = await executar()
    expect(op.ok).toBe(false)
  })

  it("mensagem de erro retornada pela funcao e' preservada", async () => {
    estado.retorno = {
      status: 'erro', competencia_id: COMP.id, erro: 'cast invalido em fundo_id',
    }
    const op = await executar()
    expect(op.detalhe).toBe('cast invalido em fundo_id')
  })

  it('nenhum cenário de falha produz falso sucesso', async () => {
    const respostas = [
      { status: 'erro', competencia_id: COMP.id },
      { status: 'erro', competencia_id: 'outra' },
      { competencia_id: COMP.id },
      null,
      'texto',
    ]
    for (const retorno of respostas) {
      estado.retorno = retorno
      const op = await executar()
      expect(op.ok).toBe(false)
    }
  })
})
