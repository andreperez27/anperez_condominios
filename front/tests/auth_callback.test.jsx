import { StrictMode } from 'react'
import { describe, it, expect, vi, beforeEach } from 'vitest'
import { render, screen, waitFor } from '@testing-library/react'
import { MemoryRouter, Route, Routes } from 'react-router-dom'

const cliente = vi.hoisted(() => ({ auth: {} }))
vi.mock('../src/lib/supabaseClient.js', () => ({ supabase: cliente }))

import CallbackAuth from '../src/pages/CallbackAuth.jsx'

function abrir(href) {
  window.history.replaceState({}, '', href)
  return render(
    <MemoryRouter initialEntries={[href]}>
      <Routes>
        <Route path="/auth/callback" element={<CallbackAuth />} />
        <Route path="/login" element={<p>Tela de login</p>} />
        <Route path="/redefinir-senha" element={<p>Tela de senha</p>} />
        <Route path="/" element={<p>Painel</p>} />
      </Routes>
    </MemoryRouter>,
  )
}

beforeEach(() => {
  cliente.auth = {
    exchangeCodeForSession: vi.fn(async () => ({ error: null })),
    verifyOtp: vi.fn(async () => ({ error: null })),
    setSession: vi.fn(async () => ({ error: null })),
    updateUser: vi.fn(async () => ({ error: null })),
  }
  window.history.replaceState({}, '', '/')
})

describe('callback de autenticacao', () => {
  it('troca o codigo PKCE e limpa a URL', async () => {
    abrir('/auth/callback?code=abc&next=%2Fcontrole%2Fconciliacao')

    await waitFor(() => expect(screen.getByText('Link validado')).toBeInTheDocument())
    expect(cliente.auth.exchangeCodeForSession).toHaveBeenCalledWith('abc')
    // O codigo sai; `next` e parametro do app (nao credencial) e permanece.
    expect(window.location.search).toBe('?next=%2Fcontrole%2Fconciliacao')
    expect(window.location.hash).toBe('')
    expect(screen.getByRole('link', { name: 'Continuar' })).toHaveAttribute(
      'href',
      '/controle/conciliacao',
    )
  })

  it('convite com token_hash leva para a redefinicao de senha', async () => {
    abrir('/auth/callback?token_hash=hash&type=invite')

    await waitFor(() => expect(screen.getByText('Link validado')).toBeInTheDocument())
    expect(cliente.auth.verifyOtp).toHaveBeenCalledWith({
      token_hash: 'hash',
      type: 'invite',
    })
    expect(screen.getByRole('link', { name: 'Definir minha senha' })).toHaveAttribute(
      'href',
      '/redefinir-senha',
    )
  })

  it('aceita tokens no fragmento (link implicito)', async () => {
    abrir('/auth/callback#access_token=tok&refresh_token=ref&type=invite')

    await waitFor(() => expect(screen.getByText('Link validado')).toBeInTheDocument())
    expect(cliente.auth.setSession).toHaveBeenCalledWith({
      access_token: 'tok',
      refresh_token: 'ref',
    })
  })

  it('mostra erro de link expirado sem chamar o SDK', async () => {
    abrir('/auth/callback?error=otp_expired&error_description=expired')

    await waitFor(() =>
      expect(screen.getByText('Nao foi possivel validar')).toBeInTheDocument(),
    )
    expect(screen.getByRole('alert')).toHaveTextContent('Este link expirou.')
    expect(cliente.auth.verifyOtp).not.toHaveBeenCalled()
    expect(cliente.auth.exchangeCodeForSession).not.toHaveBeenCalled()
  })

  it('mostra erro quando o codigo ja foi usado', async () => {
    cliente.auth.exchangeCodeForSession.mockResolvedValueOnce({
      error: { message: 'Code already used' },
    })
    abrir('/auth/callback?code=abc')

    await waitFor(() =>
      expect(screen.getByText('Nao foi possivel validar')).toBeInTheDocument(),
    )
    expect(screen.getByRole('link', { name: 'Ir para o login' })).toHaveAttribute(
      'href',
      '/login',
    )
  })

  it('nao consome o codigo duas vezes sob StrictMode', async () => {
    window.history.replaceState({}, '', '/auth/callback?code=abc')
    render(
      <StrictMode>
        <MemoryRouter initialEntries={['/auth/callback?code=abc']}>
          <Routes>
            <Route path="/auth/callback" element={<CallbackAuth />} />
          </Routes>
        </MemoryRouter>
      </StrictMode>,
    )

    await waitFor(() => expect(screen.getByText('Link validado')).toBeInTheDocument())
    await new Promise((resolve) => setTimeout(resolve, 0))
    expect(cliente.auth.exchangeCodeForSession).toHaveBeenCalledTimes(1)
  })

  it('nao aceita next externo', async () => {
    abrir('/auth/callback?code=abc&next=https%3A%2F%2Fevil.test')

    await waitFor(() => expect(screen.getByText('Link validado')).toBeInTheDocument())
    expect(screen.getByRole('link', { name: 'Continuar' })).toHaveAttribute('href', '/')
  })
})
