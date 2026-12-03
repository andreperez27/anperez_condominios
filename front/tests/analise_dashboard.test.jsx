import { describe, it, expect, vi, beforeEach } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { render, screen, fireEvent, cleanup, waitFor } from '@testing-library/react'

const css = readFileSync(resolve(process.cwd(), 'src/styles/painel.css'), 'utf8')

const estadoRpc = vi.hoisted(() => ({ retorno: null, lancar: false, chamadas: [] }))

vi.mock('../src/lib/api.js', () => ({
  chamarRpc: vi.fn(async (nome, params) => {
    estadoRpc.chamadas.push({ nome, params })
    if (estadoRpc.lancar) throw new Error('falha de comunicacao')
    return estadoRpc.retorno
  }),
  mensagemDeErro: (e) => String(e),
}))

import CartaoIndicadorAnalitico from '../src/components/ui/CartaoIndicadorAnalitico.jsx'
import { useIndicadoresAnaliticos } from '../src/hooks/useIndicadoresAnaliticos.js'

const INDICADOR = {
  codigo: 'saldo_inicial',
  nome: 'Saldo inicial',
  descricao_morador: 'Valor no inicio do mes.',
  formato: 'moeda',
  fonte_documental: 'extrato',
  natureza: 'declarada',
  estado_analitico: 'calculado',
  competencia_id: 'c-1',
  competencia_ano: 2026,
  competencia_mes: 10,
  valor: 1234.56,
  disponivel: true,
  limitacao: 'So aparece se o extrato declarou.',
  documento_resolve: 'extrato',
  pendencias: [],
  atualizado_em: '2026-11-01T10:00:00Z',
}

describe('CartaoIndicadorAnalitico', () => {
  beforeEach(() => cleanup())

  it('mostra nome, valor, natureza, estado e limitacao', () => {
    render(<CartaoIndicadorAnalitico indicador={INDICADOR} />)
    expect(screen.getByText('Saldo inicial')).toBeTruthy()
    expect(screen.getByText('declarado no documento')).toBeTruthy()
    expect(screen.getByText('calculado')).toBeTruthy()
    expect(screen.getByText(/So aparece se o extrato declarou/)).toBeTruthy()
    const card = document.querySelector('.cartao-indicador')
    expect(card.getAttribute('data-natureza')).toBe('declarada')
    expect(card.getAttribute('data-estado')).toBe('calculado')
  })

  it('valor ausente nao e apresentado como zero', () => {
    render(
      <CartaoIndicadorAnalitico
        indicador={{ ...INDICADOR, valor: null, disponivel: false, estado_analitico: 'pendente_documentacao' }}
      />,
    )
    expect(screen.getByText('sem valor disponivel')).toBeTruthy()
    expect(screen.queryByText(/0,00/)).toBeNull()
    expect(document.querySelector('.cartao-indicador').getAttribute('data-estado')).toBe(
      'pendente_documentacao',
    )
  })

  it('detalhes aparecem sob acao explicita', () => {
    render(<CartaoIndicadorAnalitico indicador={INDICADOR} />)
    const botao = screen.getByRole('button', { name: 'Mais detalhes' })
    expect(botao.getAttribute('aria-expanded')).toBe('false')
    fireEvent.click(botao)
    expect(screen.getAllByText('extrato').length).toBeGreaterThan(0)
    expect(screen.getByText(/2026-10/)).toBeTruthy()
    expect(screen.getByRole('button', { name: 'Menos detalhes' })).toBeTruthy()
  })
})

function TelaHook() {
  const { dados, carregando, erro } = useIndicadoresAnaliticos('cond', 'c-1')
  if (carregando) return <p>carregando</p>
  if (erro) return <p data-testid="erro">{erro}</p>
  return <pre data-testid="dados">{JSON.stringify(dados)}</pre>
}

describe('useIndicadoresAnaliticos', () => {
  beforeEach(() => {
    cleanup()
    estadoRpc.retorno = null
    estadoRpc.lancar = false
    estadoRpc.chamadas = []
  })

  it('carrega indicadores sem enviar condominio_id', async () => {
    estadoRpc.retorno = { competencia_id: 'c-1', indicadores: [INDICADOR], estado_analitico: 'calculado' }
    render(<TelaHook />)
    await waitFor(() => expect(screen.getByTestId('dados')).toBeTruthy())
    const chamada = estadoRpc.chamadas.find((c) => c.nome === 'fn_indicadores_competencia')
    expect(chamada.params).toEqual({ p_competencia_id: 'c-1' })
  })

  it('trata erro de comunicacao sem mostrar sucesso', async () => {
    estadoRpc.lancar = true
    render(<TelaHook />)
    await waitFor(() => expect(screen.getByTestId('erro')).toBeTruthy())
  })
})

describe('layout responsivo', () => {
  it('usa grade automatica e ajuste para telas estreitas', () => {
    expect(css).toContain('grid-template-columns: repeat(auto-fit, minmax(260px, 1fr))')
    expect(css).toContain('@media (max-width: 600px)')
  })
})
