import { describe, it, expect, vi, beforeEach } from 'vitest'
import { render, screen, waitFor } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'

const cliente = vi.hoisted(() => ({ auth: {} }))
const sessao = vi.hoisted(() => ({
  sessao: null,
  carregando: false,
  listaCarregada: true,
  condominios: [],
  erro: null,
  entrar: vi.fn(),
  sair: vi.fn(),
}))

vi.mock('../src/lib/supabaseClient.js', () => ({ supabase: cliente }))
vi.mock('../src/context/SessaoContexto.jsx', () => ({ useSessao: () => sessao }))

import App from '../src/App.jsx'
import {
  ROTAS_DE_LINK_AUTH,
  ROTAS_PROTEGIDAS,
  ROTAS_PUBLICAS_AUTH,
} from '../src/lib/rotas.js'

function abrir(href) {
  window.history.replaceState({}, '', href)
  return render(
    <MemoryRouter initialEntries={[href]}>
      <App />
    </MemoryRouter>,
  )
}

beforeEach(() => {
  cliente.auth = {
    exchangeCodeForSession: vi.fn(async () => ({ error: null })),
    verifyOtp: vi.fn(async () => ({ error: null })),
    setSession: vi.fn(async () => ({ error: null })),
    updateUser: vi.fn(async () => ({ error: null })),
    resetPasswordForEmail: vi.fn(async () => ({ error: null })),
    onAuthStateChange: vi.fn(() => ({ data: { subscription: { unsubscribe() {} } } })),
  }
  sessao.sessao = null
  sessao.carregando = false
  sessao.listaCarregada = true
  sessao.condominios = []
  sessao.erro = null
})

describe('rotas publicas e privadas', () => {
  it('declara as rotas de link como publicas e fora dos modulos', () => {
    expect(ROTAS_PUBLICAS_AUTH).toEqual([
      '/login',
      '/sem-vinculo',
      '/auth/callback',
      '/redefinir-senha',
    ])
    expect(ROTAS_DE_LINK_AUTH).toEqual(['/auth/callback', '/redefinir-senha'])
    for (const rota of ROTAS_DE_LINK_AUTH) {
      expect(ROTAS_PROTEGIDAS).not.toContain(rota)
    }
  })

  it('sem sessao, rota privada vai para o login', () => {
    abrir('/')
    expect(screen.getByRole('heading', { name: 'Entrar' })).toBeInTheDocument()
  })

  it('sem sessao, /redefinir-senha nao e redirecionada para o login', () => {
    abrir('/redefinir-senha')
    expect(
      screen.getByRole('heading', { name: 'Link invalido ou expirado' }),
    ).toBeInTheDocument()
    expect(screen.queryByRole('heading', { name: 'Entrar' })).not.toBeInTheDocument()
  })

  it('com sessao sem condominio, rota privada vai para sem-vinculo', () => {
    sessao.sessao = { user: { id: 'user-1' } }
    abrir('/')
    expect(
      screen.getByRole('heading', { name: 'Sem vinculo por enquanto' }),
    ).toBeInTheDocument()
  })

  it('o callback nao e bloqueado pelo carregamento da sessao', async () => {
    sessao.sessao = { user: { id: 'user-1' } }
    sessao.carregando = true
    sessao.listaCarregada = false
    abrir('/auth/callback?code=abc')

    await waitFor(() => expect(screen.getByText('Link validado')).toBeInTheDocument())
    expect(cliente.auth.exchangeCodeForSession).toHaveBeenCalledWith('abc')
    expect(screen.queryByText('Verificando sua sessao...')).not.toBeInTheDocument()
  })
})
