import { describe, it, expect } from 'vitest'
import {
  saldosDaCompetencia,
  aplicacoesDaCompetencia,
  saldoTotalDoMes,
  totalDoFundo,
  variacaoDoMes,
  despesasPorCategoria,
  evolucaoDoSaldo,
  caixaLocalDoMes,
  fundosVisiveis,
  situacaoDoFundo,
} from '../src/lib/painel.js'

/* ============================================================================
   ETAPA C — as regras do painel.
   ----------------------------------------------------------------------------
   Os numeros sao os da FIXTURE (100% ficticia) de 2026-10:

     • as 5 contas da administradora somam 80.300,00 (o "SALDO FINAL" do balancete);
     • a aplicacao (conta de investimento do Fundo de Reserva) tem 4.255,00;
     • o Fundo de Reserva tem 8.300,00 na administradora + 4.255,00 na aplicacao;
     • houve 5.000,00 de aporte (saida para a aplicacao: nao e' despesa) e
       1.200,00 de resgate (volta da aplicacao: nao e' receita).
   ========================================================================== */

const COMP = 'comp-2026-10'

const SALDOS = [
  { competencia_id: COMP, escopo: 'fundo', fundo_id: 'f-cc', fundo_codigo: 'CC', fundo_nome: 'Conta Condomínio', saldo_anterior: 56000, creditos: 19200, debitos: 12900, saldo_final: 62300 },
  { competencia_id: COMP, escopo: 'fundo', fundo_id: 'f-benf', fundo_codigo: 'BENF', fundo_nome: 'Conta Benfeitorias', saldo_anterior: 3200, creditos: 1500, debitos: 700, saldo_final: 4000 },
  { competencia_id: COMP, escopo: 'fundo', fundo_id: 'f-fr', fundo_codigo: 'FR', fundo_nome: 'Fundo de Reserva', saldo_anterior: 14700, creditos: 0, debitos: 6400, saldo_final: 8300 },
  { competencia_id: COMP, escopo: 'fundo', fundo_id: 'f-pint', fundo_codigo: 'PINT', fundo_nome: 'Manutenção de Pintura', saldo_anterior: 2600, creditos: 1200, debitos: 1200, saldo_final: 2600 },
  { competencia_id: COMP, escopo: 'fundo', fundo_id: 'f-sal', fundo_codigo: 'SAL', fundo_nome: 'Salão de Festas', saldo_anterior: 2700, creditos: 700, debitos: 300, saldo_final: 3100 },
  { competencia_id: COMP, escopo: 'total', fundo_id: null, fundo_codigo: 'TOTAL', fundo_nome: 'Saldo total', saldo_anterior: 79200, creditos: 22600, debitos: 21500, saldo_final: 80300 },
]

const APLICACOES = [
  {
    competencia_id: COMP,
    aplicacao_id: 'a-1',
    aplicacao_codigo: 'APL',
    aplicacao_nome: 'Aplicação Financeira',
    fundo_origem_id: 'f-fr',
    saldo_atual: 4255,
    saldo_ultima_posicao: 4255,
    competencia_posicao_ano: 2026,
    competencia_posicao_mes: 10,
    desatualizada: false,
    meses_atraso: 0,
    aportes: 5000,
    rendimentos: 310,
    resgates: 1200,
    impostos_tarifas: 60,
  },
  {
    competencia_id: COMP,
    aplicacao_id: 'a-2',
    aplicacao_codigo: 'APL2',
    aplicacao_nome: 'Aplicação Reserva de Pintura',
    fundo_origem_id: 'f-pint',
    saldo_atual: null,
    saldo_ultima_posicao: null,
    competencia_posicao_ano: null,
    competencia_posicao_mes: null,
    desatualizada: false,
    meses_atraso: null,
    aportes: 0,
    rendimentos: 0,
    resgates: 0,
    impostos_tarifas: 0,
  },
]

const CAIXA_LOCAL = [
  { competencia_id: COMP, ano: 2026, mes: 10, debitos_despesas: 300, a_comprovar: 0, saldo_final: 0 },
]

describe('painel — saldos por fundo', () => {
  it('separa os fundos da linha de total', () => {
    const { fundos, total } = saldosDaCompetencia(SALDOS, COMP)
    expect(fundos).toHaveLength(5)
    expect(total.saldo_final).toBe(80300)
  })

  it('o saldo total e a soma dos 5 fundos (a linha SALDO FINAL nunca entra)', () => {
    const { fundos, total } = saldosDaCompetencia(SALDOS, COMP)
    const soma = fundos.reduce((s, f) => s + Number(f.saldo_final || 0), 0)
    expect(soma).toBe(80300)
    expect(total.saldo_final).toBe(soma)
  })

  it('o saldo total soma as contas da administradora e as aplicacoes (separados)', () => {
    const { administradora, aplicacoes, total } = saldoTotalDoMes(SALDOS, APLICACOES, COMP)
    expect(administradora).toBe(80300)
    expect(aplicacoes).toBe(4255)
    expect(total).toBe(84555)
  })

  it('a aplicacao sem posicao (nunca houve extrato) nao entra como zero', () => {
    const { ativas, semPosicao } = aplicacoesDaCompetencia(APLICACOES, COMP)
    expect(ativas).toHaveLength(1)
    expect(semPosicao).toHaveLength(1)
    expect(semPosicao[0].saldo_ultima_posicao).toBeNull()
  })

  it('a posicao desatualizada NAO entra no saldo do mes', () => {
    const desatualizada = {
      ...APLICACOES[0],
      saldo_atual: null,
      saldo_ultima_posicao: 205,
      competencia_posicao_ano: 2026,
      competencia_posicao_mes: 8,
      desatualizada: true,
      meses_atraso: 2,
    }
    const { administradora, aplicacoes, total } = saldoTotalDoMes(
      SALDOS,
      [desatualizada],
      COMP,
    )
    expect(aplicacoes).toBeNull()
    expect(total).toBe(administradora)
  })

  it('sem o balancete do mes, o total volta PARCIAL (so as aplicacoes)', () => {
    const t = saldoTotalDoMes([], APLICACOES, COMP)
    expect(t.administradora).toBeNull()
    expect(t.aplicacoes).toBe(4255)
    expect(t.total).toBe(4255)
    expect(t.parcial).toBe(true)
  })

  it('sem balancete e sem posicao de aplicacao, o total e vazio (null, nunca 0)', () => {
    const t = saldoTotalDoMes([], [], COMP)
    expect(t.total).toBeNull()
    expect(t.parcial).toBe(false)
  })

  it('com o balancete, o total NAO e parcial', () => {
    const t = saldoTotalDoMes(SALDOS, APLICACOES, COMP)
    expect(t.parcial).toBe(false)
  })
})

describe('painel — o total de um recurso (administradora + aplicacao)', () => {
  it('o Fundo de Reserva total e a conta da administradora + a aplicacao vinculada', () => {
    const { fundos } = saldosDaCompetencia(SALDOS, COMP)
    const fr = totalDoFundo(fundos, APLICACOES, 'FR')
    expect(fr.administradora).toBe(8300)
    expect(fr.aplicacoes).toBe(4255)
    expect(fr.total).toBe(12555)
  })

  it('um fundo sem aplicacao e so a conta da administradora', () => {
    const { fundos } = saldosDaCompetencia(SALDOS, COMP)
    const cc = totalDoFundo(fundos, APLICACOES, 'CC')
    expect(cc.administradora).toBe(62300)
    expect(cc.aplicacoes).toBeNull()
    expect(cc.total).toBe(62300)
  })
})

describe('painel — variacao do mes', () => {
  it('a variacao fecha: ordinario + extraordinario + movimentacoes', () => {
    const v = variacaoDoMes(SALDOS, APLICACOES, COMP)
    expect(v.variacao).toBe(1100) // 22.600 - 21.500
    expect(v.ordinario).toBe(6300) // 19.200 - 12.900
    expect(v.extraordinario).toBe(-1400) // (3.400 - 1.200) - (8.600 - 5.000)
    expect(v.movimentacoes).toBe(-3800) // resgates - aportes
    expect(v.ordinario + v.extraordinario + v.movimentacoes).toBe(v.variacao)
  })

  it('as movimentacoes entre contas sao neutras: nao entram em receita nem em despesa', () => {
    const v = variacaoDoMes(SALDOS, APLICACOES, COMP)
    expect(v.aportes).toBe(5000)
    expect(v.resgates).toBe(1200)
    // sem as movimentacoes, o resultado extraordinario seria o dobro do que e'
    expect(v.extraordinario).toBe(-1400)
  })
})

describe('painel — graficos', () => {
  it('as despesas por categoria somam os debitos da composicao', () => {
    const composicao = [
      { competencia_id: COMP, natureza: 'debito', categoria: 'DIVERSOS', valor: 900 },
      { competencia_id: COMP, natureza: 'debito', categoria: 'CAIXA LOCAL', valor: 300 },
      { competencia_id: COMP, natureza: 'credito', categoria: 'COTAS CONDOMINIAIS', valor: 15800 },
    ]
    const categorias = despesasPorCategoria(composicao, COMP)
    expect(categorias).toHaveLength(2)
    expect(categorias[0].rotulo).toBe('DIVERSOS')
    expect(categorias.reduce((s, c) => s + c.valor, 0)).toBe(1200)
  })

  it('a evolucao do saldo total traz as contas da administradora e as aplicacoes', () => {
    const evolucao = evolucaoDoSaldo(SALDOS, APLICACOES)
    expect(evolucao).toHaveLength(1)
    expect(evolucao[0].administradora).toBe(80300)
    expect(evolucao[0].aplicacoes).toBe(4255)
    expect(evolucao[0].total).toBe(84555)
  })
})

describe('painel — caixa local', () => {
  it('devolve a linha do mes', () => {
    const linha = caixaLocalDoMes(CAIXA_LOCAL, COMP)
    expect(linha.a_comprovar).toBe(0)
    expect(linha.debitos_despesas).toBe(300)
  })
})

describe('painel — visibilidade dos fundos (a Porta Automatica)', () => {
  const FUNDOS = [
    { fundo_codigo: 'CC', saldo_anterior: 56000, creditos: 19200, debitos: 12900, saldo_final: 62300 },
    { fundo_codigo: 'PA', saldo_anterior: 0, creditos: 0, debitos: 0, saldo_final: 0 },
  ]

  it('o fundo com ALGUM valor diferente de zero tem card', () => {
    const visiveis = fundosVisiveis([
      { fundo_codigo: 'PA', saldo_anterior: 0, creditos: 0, debitos: 250, saldo_final: -250 },
    ])
    expect(visiveis).toHaveLength(1)
  })

  it('o fundo que o documento traz TODA ZERADA fica sem card (oculto)', () => {
    const visiveis = fundosVisiveis(FUNDOS)
    expect(visiveis).toHaveLength(1)
    expect(visiveis[0].fundo_codigo).toBe('CC')
  })

  it('a linha vem se algum campo isolado for diferente de zero (so o saldo anterior)', () => {
    const visiveis = fundosVisiveis([
      { fundo_codigo: 'PA', saldo_anterior: -250, creditos: 0, debitos: 0, saldo_final: 0 },
    ])
    expect(visiveis).toHaveLength(1)
  })

  it('ocultar o fundo zerado NAO muda a soma do saldo total', () => {
    const { fundos, total } = saldosDaCompetencia(SALDOS, COMP)
    const somaVisiveis = fundosVisiveis(fundos).reduce(
      (s, f) => s + Number(f.saldo_final || 0),
      0,
    )
    const somaTudo = fundos.reduce((s, f) => s + Number(f.saldo_final || 0), 0)
    expect(somaVisiveis).toBe(somaTudo)
    expect(total.saldo_final).toBe(somaTudo)
  })

  it('lista vazia ou nula devolve lista vazia (nunca erro)', () => {
    expect(fundosVisiveis(null)).toEqual([])
    expect(fundosVisiveis([])).toEqual([])
  })
})

describe('painel — a situacao do fundo (negativo e regularizado)', () => {
  it('saldo final NEGATIVO e alerta', () => {
    expect(situacaoDoFundo({ saldo_anterior: 0, saldo_final: -250 })).toEqual({
      negativo: true,
      regularizado: false,
    })
  })

  it('o fundo que saiu de saldo negativo para ZERO ficou "regularizado no mes"', () => {
    expect(situacaoDoFundo({ saldo_anterior: -250, saldo_final: 0 })).toEqual({
      negativo: false,
      regularizado: true,
    })
  })

  it('saldo zero SEM anterior negativo nao e regularizado', () => {
    expect(situacaoDoFundo({ saldo_anterior: 0, saldo_final: 0 })).toEqual({
      negativo: false,
      regularizado: false,
    })
  })

  it('saldo ainda negativo NAO e regularizado (o problema continua)', () => {
    expect(situacaoDoFundo({ saldo_anterior: -250, saldo_final: -300 })).toEqual({
      negativo: true,
      regularizado: false,
    })
  })

  it('os fundos comuns nao tem alerta nem nota', () => {
    const { fundos } = saldosDaCompetencia(SALDOS, COMP)
    for (const f of fundos) {
      expect(situacaoDoFundo(f)).toEqual({ negativo: false, regularizado: false })
    }
  })
})
