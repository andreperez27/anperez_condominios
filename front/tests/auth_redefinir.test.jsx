import { describe, it, expect, vi, beforeEach } from 'vitest'
import { fireEvent, render, screen, waitFor } from '@testing-library/react'
import { MemoryRouter, Route, Routes } from 'react-router-dom'

const cliente = vi.hoisted(() => ({ auth: {} }))
const sessao = vi.hoisted(() => ({ sessao: null, carregando: false }))

vi.mock('../src/lib/supabaseClient.js', () => ({ supabase: cliente }))
vi.mock('../src/context/SessaoContexto.jsx', () => ({ useSessao: () => sessao }))

import RedefinirSenha from '../src/pages/RedefinirSenha.jsx'

function abrir(href = '/redefinir-senha') {
  window.history.replaceState({}, '', href)
  return render(
    <MemoryRouter initialEntries={[href]}>
      <Routes>
        <Route path="/redefinir-senha" element={<RedefinirSenha />} />
        <Route path="/login" element={<p>Tela de login</p>} />
        <Route path="/" element={<p>Painel</p>} />
      </Routes>
    </MemoryRouter>,
  )
}

function preencher(senha, confirmacao = senha) {
  fireEvent.change(screen.getByLabelText('Nova senha'), { target: { value: senha } })
  fireEvent.change(screen.getByLabelText('Confirmar nova senha'), {
    target: { value: confirmacao },
  })
}

beforeEach(() => {
  cliente.auth = {
    exchangeCodeForSession: vi.fn(async () => ({ error: null })),
    verifyOtp: vi.fn(async () => ({ error: null })),
    setSession: vi.fn(async () => ({ error: null })),
    updateUser: vi.fn(async () => ({ error: null })),
  }
  sessao.sessao = { user: { id: 'user-1' } }
  sessao.carregando = false
})

describe('redefinicao de senha', () => {
  it('nao decide antes da sessao inicial carregar', () => {
    sessao.carregando = true
    abrir()
    expect(screen.getByText('Validando o link')).toBeInTheDocument()
    expect(screen.queryByText('Definir senha')).not.toBeInTheDocument()
  })

  it('recusa link sem sessao', () => {
    sessao.sessao = null
    abrir()
    expect(screen.getByText('Link invalido ou expirado')).toBeInTheDocument()
    expect(screen.queryByLabelText('Nova senha')).not.toBeInTheDocument()
    expect(cliente.auth.updateUser).not.toHaveBeenCalled()
  })

  it('recusa link expirado vindo da recuperacao', async () => {
    cliente.auth.verifyOtp.mockResolvedValueOnce({
      error: { message: 'Recovery token expired' },
    })
    abrir('/redefinir-senha?token_hash=hash&type=recovery')

    await waitFor(() =>
      expect(screen.getByText('Link invalido ou expirado')).toBeInTheDocument(),
    )
    expect(screen.getByRole('alert')).toHaveTextContent('Este link expirou.')
    expect(cliente.auth.updateUser).not.toHaveBeenCalled()
  })

  it('recusa senha curta antes de chamar o servidor', async () => {
    abrir()
    preencher('curta')
    fireEvent.click(screen.getByRole('button', { name: 'Salvar senha' }))

    await waitFor(() =>
      expect(screen.getByRole('alert')).toHaveTextContent('pelo menos 12 caracteres'),
    )
    expect(cliente.auth.updateUser).not.toHaveBeenCalled()
  })

  it('recusa senhas diferentes', async () => {
    abrir()
    preencher('senha-longa-123', 'senha-diferente-123')
    fireEvent.click(screen.getByRole('button', { name: 'Salvar senha' }))

    await waitFor(() =>
      expect(screen.getByRole('alert')).toHaveTextContent('nao coincidem'),
    )
    expect(cliente.auth.updateUser).not.toHaveBeenCalled()
  })

  it('define a senha com updateUser', async () => {
    abrir()
    preencher('senha-longa-123')
    fireEvent.click(screen.getByRole('button', { name: 'Salvar senha' }))

    await waitFor(() => expect(screen.getByText('Senha definida')).toBeInTheDocument())
    expect(cliente.auth.updateUser).toHaveBeenCalledWith({ password: 'senha-longa-123' })
    expect(screen.getByRole('link', { name: 'Ir para o painel' })).toHaveAttribute(
      'href',
      '/',
    )
  })

  it('mostra erro do servidor sem texto cru', async () => {
    cliente.auth.updateUser.mockResolvedValueOnce({
      error: { message: 'Weak password: internal detail 500' },
    })
    abrir()
    preencher('senha-longa-123')
    fireEvent.click(screen.getByRole('button', { name: 'Salvar senha' }))

    await waitFor(() => expect(screen.getByRole('alert')).toBeInTheDocument())
    expect(screen.getByRole('alert')).not.toHaveTextContent('internal detail')
  })
})
