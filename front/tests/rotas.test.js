import { describe, it, expect } from 'vitest'
import { BASENAME, MODULOS, GRUPOS, REPO, moduloPorRota } from '../src/lib/rotas.js'

describe('rotas', () => {
  it('o basename deriva do nome do repositorio', () => {
    expect(REPO).toBe('Anperez_condominios')
    expect(BASENAME.startsWith('/')).toBe(true)
    // Em producao o basename e o subdiretorio do repositorio; em
    // desenvolvimento (e no teste) e a raiz.
    expect(BASENAME).toBe(import.meta.env.PROD ? `/${REPO}` : '/')
  })

  it('agrupa os modulos do menu em 2 grupos (Etapa C)', () => {
    expect(GRUPOS).toHaveLength(2)
    expect(MODULOS).toHaveLength(3)
    for (const modulo of MODULOS) {
      expect(GRUPOS.some((g) => g.id === modulo.grupo)).toBe(true)
    }
  })

  it('o menu tem os 3 modulos prontos (Etapa C)', () => {
    expect(moduloPorRota('/').entrega).toBe('pronto')
    expect(moduloPorRota('/controle/conciliacao').entrega).toBe('pronto')
    expect(moduloPorRota('/controle/pendencias').entrega).toBe('pronto')
    expect(MODULOS.filter((m) => m.entrega === 'pronto')).toHaveLength(3)
    expect(MODULOS.filter((m) => m.entrega === 'em-desenvolvimento')).toHaveLength(0)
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
