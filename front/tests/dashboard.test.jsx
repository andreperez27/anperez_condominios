import { describe, it, expect, vi } from 'vitest'
import { render, screen } from '@testing-library/react'
import { EstadoVazio, EstadoErro, EstadoCarregando } from '../src/components/ui/Estados.jsx'
import CardIndicador from '../src/components/ui/CardIndicador.jsx'

describe('estados da interface', () => {
  it('mostra estado vazio com titulo', () => {
    render(<EstadoVazio titulo="Sem condominio" descricao="Escolha um condominio" />)
    expect(screen.getByText('Sem condominio')).toBeInTheDocument()
  })

  it('mostra estado de erro com acao de nova tentativa', () => {
    const aoTentar = vi.fn()
    render(<EstadoErro mensagem="Falhou" aoTentarNovamente={aoTentar} />)
    expect(screen.getByRole('alert')).toHaveTextContent('Falhou')
  })

  it('mostra carregando', () => {
    render(<EstadoCarregando mensagem="Carregando o painel..." />)
    expect(screen.getByText('Carregando o painel...')).toBeInTheDocument()
  })
})

describe('card de indicador', () => {
  it('mostra valor formatado e marca como provisorio', () => {
    render(<CardIndicador rotulo="Saldo do mes" valor={1234.5} periodo="out/2026" provisorio />)
    expect(screen.getByText(/1\.234,50/)).toBeInTheDocument()
    expect(screen.getByText('provisório')).toBeInTheDocument()
  })

  it('NUNCA mostra 0,00 quando o valor foi suprimido', () => {
    render(<CardIndicador rotulo="Receitas" valor={0} suprimido />)
    expect(screen.queryByText(/R\$\s*0,00/)).not.toBeInTheDocument()
    expect(screen.getByText(/suprimido/i)).toBeInTheDocument()
  })

  it('valor ausente e "—", nunca zero', () => {
    render(<CardIndicador rotulo="Receitas" valor={null} />)
    expect(screen.getByText('—')).toBeInTheDocument()
    expect(screen.queryByText(/R\$\s*0,00/)).not.toBeInTheDocument()
  })
})
