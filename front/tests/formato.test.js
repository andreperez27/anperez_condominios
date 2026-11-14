import { describe, it, expect } from 'vitest'
import { moeda, percentual, competencia, competenciaCurta, numero, VAZIO } from '../src/lib/formato.js'
import { deslocaCompetencia, competenciasRecentes, rotuloCompetencia } from '../src/lib/periodos.js'

describe('formato (pt-BR)', () => {
  it('formata dinheiro em real', () => {
    expect(moeda(1234.5)).toContain('R$')
    expect(moeda(1234.5)).toContain('1.234,50')
  })

  it('nunca mostra 0,00 para valor ausente', () => {
    expect(moeda(null)).toBe(VAZIO)
    expect(moeda(undefined)).toBe(VAZIO)
    expect(moeda(0)).not.toBe(VAZIO)
  })

  it('formata percentual', () => {
    expect(percentual(0.125)).toBe('12,5%')
  })

  it('formata competencia', () => {
    expect(competencia('2026-10')).toBe('2026-10')
    expect(competenciaCurta('2026-10')).toBe('out/2026')
    expect(competenciaCurta('2026-01')).toBe('jan/2026')
  })

  it('formata numero', () => {
    expect(numero(1234.5, 0)).toBe('1.235')
  })
})

describe('periodos', () => {
  it('desloca competencia', () => {
    expect(deslocaCompetencia('2026-10', -1)).toBe('2026-09')
    expect(deslocaCompetencia('2026-01', -1)).toBe('2025-12')
  })

  it('lista competencias recentes em ordem crescente', () => {
    const lista = competenciasRecentes('2026-10', 3)
    expect(lista).toEqual(['2026-08', '2026-09', '2026-10'])
  })

  it('rotula competencia', () => {
    expect(rotuloCompetencia('2026-10')).toBe('outubro de 2026')
  })
})
