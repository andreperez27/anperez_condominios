import { describe, it, expect } from 'vitest'
import {
  TIPOS_OTP,
  lerParametrosAuth,
  mensagemDeErroAuth,
  mensagemDoLinkDeErro,
  temParametrosAuth,
  urlSemParametrosAuth,
} from '../src/lib/authLinks.js'

describe('leitura dos parametros do link', () => {
  it('le o codigo PKCE da query', () => {
    const p = lerParametrosAuth('/auth/callback?code=abc123&next=%2Fcontrole%2Fconciliacao')
    expect(p.code).toBe('abc123')
    expect(p.next).toBe('/controle/conciliacao')
    expect(p.tokenHash).toBeNull()
    expect(temParametrosAuth(p)).toBe(true)
  })

  it('le token_hash, tipo e next', () => {
    const p = lerParametrosAuth(
      'https://andreperez27.github.io/anperez_condominios/auth/callback?token_hash=hash&type=invite',
    )
    expect(p.tokenHash).toBe('hash')
    expect(p.tipo).toBe('invite')
    expect(p.code).toBeNull()
  })

  it('le os tokens do fluxo implicito no fragmento', () => {
    const p = lerParametrosAuth(
      '/auth/callback#access_token=tok&refresh_token=ref&expires_in=3600&type=invite',
    )
    expect(p.accessToken).toBe('tok')
    expect(p.refreshToken).toBe('ref')
    expect(p.tipo).toBe('invite')
  })

  it('le erro e descricao da query ou do fragmento', () => {
    expect(lerParametrosAuth('/auth/callback?error=otp_expired').erro).toBe('otp_expired')
    expect(
      lerParametrosAuth('/auth/callback#error=access_denied&error_description=negado')
        .erroDescricao,
    ).toBe('negado')
  })

  it('nao acusa parametros de auth em URL comum', () => {
    expect(temParametrosAuth(lerParametrosAuth('/login'))).toBe(false)
  })
})

describe('limpeza da URL', () => {
  it('remove todos os parametros de autenticacao e preserva os demais', () => {
    const entrada =
      'https://andreperez27.github.io/anperez_condominios/auth/callback?code=abc&next=%2Fpainel&utm=email#access_token=tok&refresh_token=ref&type=invite&outro=1'
    const saida = urlSemParametrosAuth(entrada)

    expect(saida).not.toContain('code=')
    expect(saida).not.toContain('access_token=')
    expect(saida).not.toContain('refresh_token=')
    expect(saida).not.toContain('type=')
    expect(saida).toContain('next=')
    expect(saida).toContain('utm=email')
    expect(saida).toContain('#outro=1')
  })

  it('nao altera URL sem parametros de autenticacao', () => {
    expect(urlSemParametrosAuth('https://exemplo.test/app/login?utm=x')).toBe(
      'https://exemplo.test/app/login?utm=x',
    )
  })
})

describe('traducao de erros', () => {
  it('aceita somente os tipos de OTP usados pelo app', () => {
    expect(TIPOS_OTP).toContain('invite')
    expect(TIPOS_OTP).toContain('recovery')
    expect(TIPOS_OTP).toContain('signup')
    expect(TIPOS_OTP).not.toContain('telefone')
  })

  it('traduz expirado, ja usado e invalido sem devolver texto cru', () => {
    expect(mensagemDeErroAuth({ message: 'Token is expired' })).toBe(
      'Este link expirou. Solicite um novo.',
    )
    expect(mensagemDoLinkDeErro({ erro: 'otp_expired', erroDescricao: 'expired' })).toBe(
      'Este link expirou. Solicite um novo.',
    )
    expect(mensagemDeErroAuth({ message: 'Token already used' })).toMatch(/ja foi usado/)
    expect(mensagemDeErroAuth({ message: 'Invalid token' })).toBe(
      'Este link e invalido. Solicite um novo.',
    )
  })

  it('usa a mensagem padrao para erros desconhecidos', () => {
    expect(mensagemDeErroAuth({ message: 'erro interno 500' }, 'Falha.')).toBe('Falha.')
    expect(mensagemDeErroAuth(null, 'Falha.')).toBe('Falha.')
  })
})
