import { describe, it, expect, vi, beforeEach } from 'vitest'
import { fireEvent, render, screen, waitFor } from '@testing-library/react'
import { MemoryRouter, Route, Routes } from 'react-router-dom'

const cliente = vi.hoisted(() => ({ auth: {} }))
const sessao = vi.hoisted(() => ({ entrar: vi.fn() }))

vi.mock('../src/lib/supabaseClient.js', () => ({ supabase: cliente }))
vi.mock('../src/context/SessaoContexto.jsx', () => ({ useSessao: () => sessao }))

import Login from '../src/pages/Login.jsx'

function abrir() {
  window.history.replaceState({}, '', '/login')
  return render(
    <MemoryRouter initialEntries={['/login']}>
      <Routes>
        <Route path="/login" element={<Login />} />
        <Route path="/" element={<p>Painel</p>} />
      </Routes>
    </MemoryRouter>,
  )
}

beforeEach(() => {
  sessao.entrar = vi.fn(async () => {})
  cliente.auth = {
    resetPasswordForEmail: vi.fn(async () => ({ error: null })),
  }
})

describe('login', () => {
  it('entra com e-mail e senha e volta ao painel', async () => {
    abrir()
    fireEvent.change(screen.getByLabelText('E-mail'), {
      target: { value: 'usuario@exemplo.test' },
    })
    fireEvent.change(screen.getByLabelText('Senha'), { target: { value: 'senha-123' } })
    fireEvent.click(screen.getByRole('button', { name: 'Entrar' }))

    await waitFor(() => expect(screen.getByText('Painel')).toBeInTheDocument())
    expect(sessao.entrar).toHaveBeenCalledWith('usuario@exemplo.test', 'senha-123')
  })

  it('nao revela se a conta existe quando o login falha', async () => {
    sessao.entrar.mockRejectedValueOnce(new Error('User not found'))
    abrir()
    fireEvent.change(screen.getByLabelText('E-mail'), {
      target: { value: 'ninguem@exemplo.test' },
    })
    fireEvent.change(screen.getByLabelText('Senha'), { target: { value: 'senha-123' } })
    fireEvent.click(screen.getByRole('button', { name: 'Entrar' }))

    await waitFor(() =>
      expect(screen.getByRole('alert')).toHaveTextContent('E-mail ou senha invalidos.'),
    )
    expect(screen.getByRole('alert')).not.toHaveTextContent('User not found')
  })

  it('envia recuperacao para a rota de redefinicao', async () => {
    abrir()
    fireEvent.click(screen.getByRole('button', { name: 'Esqueci minha senha' }))
    expect(screen.queryByLabelText('Senha')).not.toBeInTheDocument()

    fireEvent.change(screen.getByLabelText('E-mail'), {
      target: { value: 'usuario@exemplo.test' },
    })
    fireEvent.click(screen.getByRole('button', { name: 'Enviar instrucoes' }))

    await waitFor(() =>
      expect(cliente.auth.resetPasswordForEmail).toHaveBeenCalledWith(
        'usuario@exemplo.test',
        { redirectTo: `${window.location.origin}/redefinir-senha` },
      ),
    )
    expect(screen.getByRole('status')).toHaveTextContent(
      'Se este e-mail estiver cadastrado',
    )
    expect(sessao.entrar).not.toHaveBeenCalled()
  })

  it('mantem a mesma resposta se a recuperacao falhar', async () => {
    cliente.auth.resetPasswordForEmail.mockRejectedValueOnce(new Error('conta inexistente'))
    abrir()
    fireEvent.click(screen.getByRole('button', { name: 'Esqueci minha senha' }))
    fireEvent.change(screen.getByLabelText('E-mail'), {
      target: { value: 'ninguem@exemplo.test' },
    })
    fireEvent.click(screen.getByRole('button', { name: 'Enviar instrucoes' }))

    await waitFor(() => expect(screen.getByRole('status')).toBeInTheDocument())
    expect(screen.getByRole('status')).not.toHaveTextContent('conta inexistente')
  })

  it('volta para o modo de entrada', () => {
    abrir()
    fireEvent.click(screen.getByRole('button', { name: 'Esqueci minha senha' }))
    fireEvent.click(screen.getByRole('button', { name: 'Voltar para entrar' }))
    expect(screen.getByLabelText('Senha')).toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'Entrar' })).toBeInTheDocument()
  })
})
