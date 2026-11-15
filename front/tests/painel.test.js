import { describe, it, expect } from 'vitest'
import {
  agruparPorCompetencia,
  composicaoDespesas,
  saldoAcumulado,
  resumoConciliacao,
} from '../src/lib/painel.js'

describe('painel — agrupacao (funcoes puras)', () => {
  it('agrupa o agregado do banco por competencia', () => {
    const resumo = [
      { competencia_id: 'c1', creditos: 100, debitos: 40, suprimido: false },
      { competencia_id: 'c1', creditos: 50, debitos: 10, suprimido: false },
      { competencia_id: 'c2', creditos: 20, debitos: 20, suprimido: false },
    ]
    const evolucao = agruparPorCompetencia(resumo)
    expect(evolucao).toHaveLength(2)
    expect(evolucao[0].competenciaId).toBe('c1')
    expect(evolucao[0].creditos).toBe(150)
    expect(evolucao[0].debitos).toBe(50)
    expect(evolucao[0].valor).toBe(100)
    expect(evolucao[1].valor).toBe(0)
  })

  it('marca a competencia como suprimida quando uma celula foi suprimida', () => {
    const resumo = [
      { competencia_id: 'c1', creditos: null, debitos: null, suprimido: true },
      { competencia_id: 'c1', creditos: 10, debitos: 5, suprimido: false },
    ]
    const evolucao = agruparPorCompetencia(resumo)
    expect(evolucao[0].suprimido).toBe(true)
    // a celula suprimida NAO entra como zero silencioso: o valor e' do que
    // o banco entregou (10 - 5) e a interface mostra o aviso de supressao.
    expect(evolucao[0].creditos).toBe(10)
  })

  it('ignora linhas sem competencia', () => {
    expect(agruparPorCompetencia([{ creditos: 1, debitos: 1 }])).toEqual([])
    expect(agruparPorCompetencia(null)).toEqual([])
  })

  it('composicao de despesas usa so a competencia escolhida', () => {
    const resumo = [
      { competencia_id: 'c1', rotulo: 'CC', debitos: 50, creditos: 0 },
      { competencia_id: 'c1', rotulo: 'BENF', debitos: 200, creditos: 0 },
      { competencia_id: 'c2', rotulo: 'OUTRO', debitos: 999, creditos: 0 },
      { competencia_id: 'c1', rotulo: 'SEM DESPESA', debitos: 0, creditos: 10 },
    ]
    const composicao = composicaoDespesas(resumo, 'c1')
    expect(composicao).toHaveLength(2)
    expect(composicao[0].rotulo).toBe('BENF')
    expect(composicao.map((c) => c.rotulo)).not.toContain('OUTRO')
  })
})

describe('painel — saldo acumulado', () => {
  it('soma o saldo da competencia mais recente', () => {
    const serie = [
      { ano: 2026, mes: 9, saldo: 100, fundo_id: 'f1', bloco: 'conta' },
      { ano: 2026, mes: 10, saldo: 40, fundo_id: 'f1', bloco: 'conta' },
      { ano: 2026, mes: 10, saldo: 60, fundo_id: 'f2', bloco: 'conta' },
    ]
    const { saldo, disponivel } = saldoAcumulado(serie)
    expect(disponivel).toBe(true)
    expect(saldo).toBe(100)
  })

  it('NAO soma a linha SALDO FINAL do resumo (contaria o total duas vezes)', () => {
    const serie = [
      { ano: 2026, mes: 10, saldo: 40, fundo_id: 'f1', bloco: 'conta' },
      { ano: 2026, mes: 10, saldo: 60, fundo_id: 'f2', bloco: 'conta' },
      // a linha de total do RESUMO FINANCEIRO do balancete (sem fundo):
      { ano: 2026, mes: 10, saldo: 100, fundo_id: null, bloco: 'conta' },
    ]
    const { saldo } = saldoAcumulado(serie)
    expect(saldo).toBe(100)
  })

  it('NAO soma o bloco da aplicacao financeira (nao e um fundo de negocio)', () => {
    const serie = [
      { ano: 2026, mes: 10, saldo: 40, fundo_id: 'f1', bloco: 'conta' },
      { ano: 2026, mes: 10, saldo: 60, fundo_id: 'f2', bloco: 'conta' },
      { ano: 2026, mes: 10, saldo: 999, fundo_id: 'fapl', bloco: 'aplicacao_btg' },
    ]
    const { saldo } = saldoAcumulado(serie)
    expect(saldo).toBe(100)
  })

  it('devolve indisponivel (nao zero) quando o papel nao enxerga a serie', () => {
    const { saldo, disponivel } = saldoAcumulado([])
    expect(disponivel).toBe(false)
    expect(saldo).toBeNull()
  })
})

describe('painel — resumo da conciliacao', () => {
  it('conta por situacao, sem reclassificar', () => {
    const fundos = [
      { status: 'conciliado' },
      { status: 'conciliado' },
      { status: 'divergente' },
      { status: 'sem_fonte' },
      { status: 'nao_aplicavel' },
    ]
    expect(resumoConciliacao(fundos)).toEqual({
      total: 5,
      conciliados: 2,
      divergentes: 1,
      semFonte: 1,
      naoAplicaveis: 1,
    })
  })
})
