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

  it('agrupa os 16 modulos em 5 grupos', () => {
    expect(GRUPOS).toHaveLength(5)
    expect(MODULOS).toHaveLength(16)
    for (const modulo of MODULOS) {
      expect(GRUPOS.some((g) => g.id === modulo.grupo)).toBe(true)
    }
  })

  it('marca o painel e a conciliacao como prontos (Fase 1.3D)', () => {
    expect(moduloPorRota('/').entrega).toBe('pronto')
    expect(moduloPorRota('/controle/conciliacao').entrega).toBe('pronto')
    expect(MODULOS.filter((m) => m.entrega === 'pronto')).toHaveLength(2)
    expect(MODULOS.filter((m) => m.entrega === 'em-desenvolvimento')).toHaveLength(14)
  })

  it('nao repete rota', () => {
    const rotas = MODULOS.map((m) => m.rota)
    expect(new Set(rotas).size).toBe(rotas.length)
  })
})
