import { describe, it, expect } from 'vitest'
import {
  ACOES,
  BASENAME,
  MODULOS,
  GRUPOS,
  REPO,
  ROTAS_PROTEGIDAS,
  moduloPorRota,
} from '../src/lib/rotas.js'

describe('rotas', () => {
  it('o basename deriva do nome do repositorio', () => {
    expect(REPO).toBe('anperez_condominios')
    expect(BASENAME.startsWith('/')).toBe(true)
    // Em producao o basename e o subdiretorio do repositorio; em
    // desenvolvimento (e no teste) e a raiz.
    expect(BASENAME).toBe(import.meta.env.PROD ? `/${REPO}` : '/')
  })

  it('agrupa os modulos do menu em 4 grupos (Etapa A)', () => {
    expect(GRUPOS).toHaveLength(4)
    expect(MODULOS).toHaveLength(7)
    for (const modulo of MODULOS) {
      expect(GRUPOS.some((g) => g.id === modulo.grupo)).toBe(true)
    }
  })

  it('o menu tem os modulos prontos do extrato e do controle (Etapa A)', () => {
    expect(moduloPorRota('/').entrega).toBe('pronto')
    expect(moduloPorRota('/extrato/consolidado').entrega).toBe('pronto')
    expect(moduloPorRota('/extrato/analitico').entrega).toBe('pronto')
    expect(moduloPorRota('/extrato/classificacao').entrega).toBe('pronto')
    expect(moduloPorRota('/controle/conciliacao').entrega).toBe('pronto')
    expect(moduloPorRota('/controle/pendencias').entrega).toBe('pronto')
    expect(moduloPorRota('/controle/contas-mapeadas').entrega).toBe('pronto')
    expect(MODULOS.filter((m) => m.entrega === 'pronto')).toHaveLength(7)
    expect(MODULOS.filter((m) => m.entrega === 'em-desenvolvimento')).toHaveLength(0)
  })

  it('as acoes de entrada de dados nao sao rotas e sao do auditor', () => {
    expect(ACOES).toHaveLength(2)
    for (const acao of ACOES) {
      expect(acao.grupo).toBe('entrada')
      expect(acao.rota).toBeUndefined()
      expect(acao.papeis).toEqual(['auditor'])
      expect(ROTAS_PROTEGIDAS).not.toContain(acao.acao)
    }
  })

  it('o menu nao tem tela de cadastro nem de convites (Etapa C)', () => {
    const rotas = MODULOS.map((m) => m.rota)
    expect(rotas).not.toContain('/administracao/convites')
    expect(rotas).not.toContain('/administracao/configuracoes')
  })

  it('nao repete rota', () => {
    const rotas = MODULOS.map((m) => m.rota)
    expect(new Set(rotas).size).toBe(rotas.length)
  })
})

describe('prefixo do GitHub Pages', () => {
  const CAMINHO_PRODUCAO = `/${REPO}`

  it('usa o nome do repositorio em minusculas', () => {
    expect(REPO).toBe('anperez_condominios')
    expect(REPO).toBe(REPO.toLowerCase())
    expect(REPO).not.toBe('Anperez_condominios')
  })

  it('o caminho de producao bate com a URL publicada', () => {
    expect(CAMINHO_PRODUCAO).toBe('/anperez_condominios')
    expect(`${CAMINHO_PRODUCAO}/`).toBe('/anperez_condominios/')
    expect(CAMINHO_PRODUCAO).not.toContain('Anperez')
  })

  it('rejeita o caminho antigo com maiuscula', () => {
    expect(CAMINHO_PRODUCAO).not.toBe('/Anperez_condominios')
    expect(CAMINHO_PRODUCAO.toLowerCase()).toBe(CAMINHO_PRODUCAO)
    expect(moduloPorRota('/Anperez_condominios/controle/conciliacao')).toBeNull()
  })

  it('o basename e compativel com o caminho gerado no build', () => {
    // O Vite emite /<REPO>/assets/...; o Router usa /<REPO> como basename.
    expect(CAMINHO_PRODUCAO).toBe(`/${REPO}`)
    expect(BASENAME).toBe(import.meta.env.PROD ? CAMINHO_PRODUCAO : '/')
    expect(BASENAME.startsWith('/')).toBe(true)
    // O componente usa `basename={BASENAME}`; em teste o valor e a propria
    // raiz '/', entao a regra de sem barra final vale para o caminho de producao.
    expect(CAMINHO_PRODUCAO.endsWith('/')).toBe(false)
  })

  it('as rotas internas sao relativas e nao embutem o prefixo', () => {
    for (const modulo of MODULOS) {
      expect(modulo.rota.startsWith('/')).toBe(true)
      expect(modulo.rota).not.toContain('://')
      expect(modulo.rota).not.toMatch(/[A-Z]/)
      expect(modulo.rota.startsWith(CAMINHO_PRODUCAO)).toBe(false)
    }
  })

  it('o fallback de rota retorna vazio sem inventar modulo', () => {
    expect(moduloPorRota('/rota-inexistente')).toBeNull()
    expect(moduloPorRota('')).toBeNull()
    expect(moduloPorRota('/controle/conciliacao')).toBe(
      MODULOS.find((m) => m.id === 'conciliacao'),
    )
    expect(ROTAS_PROTEGIDAS).toEqual(MODULOS.map((m) => m.rota))
  })
})
