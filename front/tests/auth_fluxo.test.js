import { describe, it, expect, vi, beforeEach } from 'vitest'

// Cliente mockado: nenhum teste fala com o Supabase.
const cliente = vi.hoisted(() => ({ auth: {} }))
vi.mock('../src/lib/supabaseClient.js', () => ({ supabase: cliente }))

import { destinoAposLink, executarFluxoAuth } from '../src/lib/authFluxo.js'

beforeEach(() => {
  cliente.auth = {
    exchangeCodeForSession: vi.fn(async () => ({ error: null })),
    verifyOtp: vi.fn(async () => ({ error: null })),
    setSession: vi.fn(async () => ({ error: null })),
    updateUser: vi.fn(async () => ({ error: null })),
  }
})

describe('fluxo do callback', () => {
  it('aceita convite com token_hash e manda definir senha', async () => {
    const resultado = await executarFluxoAuth({ tokenHash: 'hash', tipo: 'invite' })

    expect(cliente.auth.verifyOtp).toHaveBeenCalledWith({
      token_hash: 'hash',
      type: 'invite',
    })
    expect(cliente.auth.exchangeCodeForSession).not.toHaveBeenCalled()
    expect(resultado).toMatchObject({
      situacao: 'ok',
      destino: '/redefinir-senha',
    })
  })

  it('aceita recuperacao com token_hash', async () => {
    const resultado = await executarFluxoAuth({ tokenHash: 'hash', tipo: 'recovery' })

    expect(cliente.auth.verifyOtp).toHaveBeenCalledWith({
      token_hash: 'hash',
      type: 'recovery',
    })
    expect(resultado.destino).toBe('/redefinir-senha')
  })

  it('recusa convite expirado', async () => {
    cliente.auth.verifyOtp.mockResolvedValueOnce({
      error: { message: 'Invite token has expired' },
    })

    const resultado = await executarFluxoAuth({ tokenHash: 'hash', tipo: 'invite' })

    expect(resultado).toMatchObject({
      situacao: 'erro',
      destino: '/login',
    })
    expect(resultado.mensagem).toBe('Este link expirou. Solicite um novo.')
  })

  it('recusa tipo de OTP desconhecido sem consumir o token', async () => {
    const resultado = await executarFluxoAuth({ tokenHash: 'hash', tipo: 'inexistente' })

    expect(cliente.auth.verifyOtp).not.toHaveBeenCalled()
    expect(resultado.situacao).toBe('erro')
  })

  it('troca codigo PKCE por sessao', async () => {
    const resultado = await executarFluxoAuth({ code: 'codigo' })

    expect(cliente.auth.exchangeCodeForSession).toHaveBeenCalledWith('codigo')
    expect(resultado).toMatchObject({ situacao: 'ok', destino: '/' })
  })

  it('usa setSession para o link implicito do inviteUserByEmail', async () => {
    const resultado = await executarFluxoAuth({
      accessToken: 'access',
      refreshToken: 'refresh',
    })

    expect(cliente.auth.setSession).toHaveBeenCalledWith({
      access_token: 'access',
      refresh_token: 'refresh',
    })
    expect(resultado).toMatchObject({ situacao: 'ok', destino: '/' })
  })

  it('nao consome nada quando a URL ja chega com erro', async () => {
    const resultado = await executarFluxoAuth({ erro: 'otp_expired', code: 'codigo' })

    expect(cliente.auth.exchangeCodeForSession).not.toHaveBeenCalled()
    expect(resultado.situacao).toBe('erro')
    expect(resultado.destino).toBe('/login')
  })

  it('nao consome nada quando nao ha codigo', async () => {
    const resultado = await executarFluxoAuth({})

    expect(resultado.situacao).toBe('erro')
    expect(cliente.auth.verifyOtp).not.toHaveBeenCalled()
  })

  it('traduz erro de rede sem revelar detalhe', async () => {
    cliente.auth.exchangeCodeForSession.mockRejectedValueOnce(new Error('rede caiu'))

    const resultado = await executarFluxoAuth({ code: 'codigo' })

    expect(resultado.situacao).toBe('erro')
    expect(resultado.mensagem).not.toContain('rede caiu')
  })
})

describe('destino apos o link', () => {
  it('respeita next interno', () => {
    expect(destinoAposLink({ next: '/controle/conciliacao', tipo: 'invite' })).toBe(
      '/controle/conciliacao',
    )
  })

  it('ignora next externo e usa o destino do tipo', () => {
    expect(destinoAposLink({ next: 'https://evil.test', tipo: 'recovery' })).toBe(
      '/redefinir-senha',
    )
  })

  it('confirma o e-mail e volta para a raiz', () => {
    expect(destinoAposLink({ tipo: 'signup' })).toBe('/')
  })
})
