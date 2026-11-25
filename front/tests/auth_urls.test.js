import { describe, it, expect } from 'vitest'
import { BASENAME } from '../src/lib/rotas.js'
import {
  CAMINHOS_AUTH,
  destinoInternoSeguro,
  urlCallback,
  urlDoApp,
  urlLogin,
  urlRedefinirSenha,
} from '../src/lib/authUrls.js'

const PRODUCAO = {
  origem: 'https://andreperez27.github.io',
  base: '/anperez_condominios',
}

describe('URLs de autenticacao', () => {
  it('monta as URLs exatas cadastradas no Supabase', () => {
    expect(urlCallback(PRODUCAO)).toBe(
      'https://andreperez27.github.io/anperez_condominios/auth/callback',
    )
    expect(urlRedefinirSenha(PRODUCAO)).toBe(
      'https://andreperez27.github.io/anperez_condominios/redefinir-senha',
    )
    expect(urlLogin(PRODUCAO)).toBe(
      'https://andreperez27.github.io/anperez_condominios/login',
    )
  })

  it('usa a origem atual e o BASENAME como padrao', () => {
    expect(BASENAME).toBe('/')
    expect(urlCallback()).toBe(`${window.location.origin}/auth/callback`)
    expect(urlRedefinirSenha()).toBe(`${window.location.origin}/redefinir-senha`)
  })

  it('normaliza o prefixo com e sem barra final', () => {
    expect(urlDoApp('/x', { origem: 'https://exemplo.test', base: '/repo/' })).toBe(
      'https://exemplo.test/repo/x',
    )
    expect(urlDoApp('/x', { origem: 'https://exemplo.test', base: '/repo' })).toBe(
      'https://exemplo.test/repo/x',
    )
    expect(urlDoApp('/x', { origem: 'https://exemplo.test/', base: '/' })).toBe(
      'https://exemplo.test/x',
    )
  })

  it('os caminhos sao relativos e nao embutem o prefixo', () => {
    for (const caminho of Object.values(CAMINHOS_AUTH)) {
      expect(caminho.startsWith('/')).toBe(true)
      expect(caminho).not.toContain('anperez_condominios')
      expect(caminho).not.toContain('://')
    }
  })
})

describe('destino interno seguro (protecao contra open redirect)', () => {
  it('aceita apenas caminhos internos', () => {
    expect(destinoInternoSeguro('/')).toBe('/')
    expect(destinoInternoSeguro('/controle/conciliacao')).toBe('/controle/conciliacao')
    expect(destinoInternoSeguro(' /login ')).toBe('/login')
  })

  it('rejeita URL absoluta, protocol-relative e esquema', () => {
    const ruins = [
      'https://evil.test/login',
      'http://evil.test',
      '//evil.test/login',
      'javascript:alert(1)',
      '/javascript:alert(1)',
      '/data:text/html;base64,AA',
      '\\\\evil\\compartilho',
      '/\\evil',
    ]
    for (const valor of ruins) expect(destinoInternoSeguro(valor)).toBe('/')
  })

  it('rejeita travessia de diretorio e valores vazios', () => {
    expect(destinoInternoSeguro('/a/../b')).toBe('/')
    expect(destinoInternoSeguro('/..')).toBe('/')
    expect(destinoInternoSeguro('')).toBe('/')
  })

  it('devolve o padrao informado quando o valor e invalido', () => {
    expect(destinoInternoSeguro(null, '/login')).toBe('/login')
    expect(destinoInternoSeguro('https://evil.test', '/login')).toBe('/login')
  })
})
