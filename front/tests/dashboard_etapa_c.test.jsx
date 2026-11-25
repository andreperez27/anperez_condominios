import { describe, it, expect, vi, beforeEach } from 'vitest'
import { render, screen, within } from '@testing-library/react'
import Dashboard from '../src/features/painel/Dashboard.jsx'
import CartaoFundo from '../src/components/ui/CartaoFundo.jsx'
import { usePainel } from '../src/hooks/usePainel.js'
import {
  saldosDaCompetencia,
  aplicacoesDaCompetencia,
  saldoTotalDoMes,
  totalDoFundo,
  variacaoDoMes,
  despesasPorCategoria,
  evolucaoDoSaldo,
  caixaLocalDoMes,
} from '../src/lib/painel.js'

/* O Dashboard busca os dados no banco; aqui o hook e' substituido por uma
   painel montado com os numeros da FIXTURE (100% ficticia). */
vi.mock('../src/hooks/usePainel.js', () => ({ usePainel: vi.fn() }))

vi.mock('../src/context/SessaoContexto.jsx', () => ({
  useSessao: () => ({ papeis: ['auditor'] }),
}))

const COMP = 'comp-2026-10'

const SALDOS = [
  { competencia_id: COMP, escopo: 'fundo', fundo_id: 'f-cc', fundo_codigo: 'CC', fundo_nome: 'Conta Condomínio', saldo_anterior: 56000, creditos: 19200, debitos: 12900, saldo_final: 62300 },
  { competencia_id: COMP, escopo: 'fundo', fundo_id: 'f-benf', fundo_codigo: 'BENF', fundo_nome: 'Conta Benfeitorias', saldo_anterior: 3200, creditos: 1500, debitos: 700, saldo_final: 4000 },
  { competencia_id: COMP, escopo: 'fundo', fundo_id: 'f-fr', fundo_codigo: 'FR', fundo_nome: 'Fundo de Reserva', saldo_anterior: 14700, creditos: 0, debitos: 6400, saldo_final: 8300 },
  { competencia_id: COMP, escopo: 'fundo', fundo_id: 'f-pint', fondo: null, fundo_codigo: 'PINT', fundo_nome: 'Manutenção de Pintura', saldo_anterior: 2600, creditos: 1200, debitos: 1200, saldo_final: 2600 },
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
    saldo_anterior: 3545,
    aportes: 5000,
    rendimentos: 310,
    resgates: 1200,
    impostos_tarifas: 60,
  },
]

const COMPOSICAO = [
  { competencia_id: COMP, natureza: 'debito', categoria: 'DIVERSOS', valor: 900 },
  { competencia_id: COMP, natureza: 'debito', categoria: 'CAIXA LOCAL', valor: 300 },
]

function montarPainel({
  caixaLocal = null,
  acessoRubricas = true,
  aplicacoes = APLICACOES,
  documentos = [],
  saldosBrutos = SALDOS,
  cobertura = [],
} = {}) {
  const saldos = saldosDaCompetencia(saldosBrutos, COMP)
  const aplicacoesPainel = aplicacoesDaCompetencia(aplicacoes, COMP)
  return {
    resumo: [],
    resultadoLinhas: [],
    serie: [],
    pendencias: [],
    conciliacoes: [],
    cobertura,
    saldos,
    // o que o Dashboard consome e' o OBJETO AGRUPADO da competencia (o hook
    // faz o mesmo: usePainel.js, `aplicacoes: aplicacoesMes`); as funcoes
    // puras abaixo recebem a LISTA BRUTA (elas filtram internamente).
    aplicacoes: aplicacoesPainel,
    saldoTotal: saldoTotalDoMes(saldosBrutos, aplicacoes, COMP),
    variacao: variacaoDoMes(saldosBrutos, aplicacoes, COMP),
    fundoReserva: totalDoFundo(saldos.fundos, aplicacoes, 'FR'),
    categorias: despesasPorCategoria(COMPOSICAO, COMP),
    evolucaoSaldo: evolucaoDoSaldo(saldosBrutos, aplicacoes),
    caixaLocal: caixaLocal || caixaLocalDoMes([], COMP),
    documentos,
    acessoRubricas,
    carregando: false,
    erro: null,
  }
}

function renderizar(painel) {
  usePainel.mockReturnValue(painel)
  return render(
    <Dashboard
      condominioId="c1"
      condominio={{ id: 'c1', nome: 'Residencial Quinta da Niágara' }}
      competencia={{ id: COMP, ano: 2026, mes: 10 }}
    />,
  )
}

beforeEach(() => {
  usePainel.mockReset()
})

describe('dashboard — a faixa superior (o saldo total fora da grade)', () => {
  it('o saldo total fica na faixa, com o valor em destaque', () => {
    renderizar(montarPainel())
    expect(screen.getByText('Saldo total')).toBeInTheDocument()
    expect(screen.getAllByText(/84\.555,00/).length).toBeGreaterThan(0)
  })

  it('abaixo do valor, a composicao resumida (contas da administradora + aplicacoes)', () => {
    renderizar(montarPainel())
    expect(screen.getByText(/80\.300,00 nas contas da administradora/)).toBeInTheDocument()
    expect(screen.getByText(/\+ R\$ 4\.255,00 em aplicações/)).toBeInTheDocument()
  })

  it('o saldo total NAO repete a competencia dentro do card', () => {
    renderizar(montarPainel())
    const faixa = document.querySelector('.painel__faixa')
    expect(faixa.querySelector('.indicador__periodo')).toBeNull()
  })

  it('sem posicao de aplicacao, a linha "+ aplicacoes" NAO aparece', () => {
    renderizar(montarPainel({ aplicacoes: [] }))
    expect(screen.getByText(/80\.300,00 nas contas da administradora/)).toBeInTheDocument()
    expect(screen.queryByText(/em aplicações/)).not.toBeInTheDocument()
  })
})

describe('dashboard — linha 1 (saldo)', () => {
  it('mostra o saldo total (as contas da administradora + as aplicacoes)', () => {
    renderizar(montarPainel())
    expect(screen.getByText('Saldo total')).toBeInTheDocument()
    expect(screen.getAllByText(/84\.555,00/).length).toBeGreaterThan(0)
  })

  it('mostra um cartao por fundo, com o saldo final em destaque', () => {
    renderizar(montarPainel())
    expect(screen.getByText('Conta Condomínio')).toBeInTheDocument()
    expect(screen.getByText('Fundo de Reserva')).toBeInTheDocument()
    expect(screen.getAllByText(/12\.555,00/).length).toBeGreaterThan(0) // FR: administradora + aplicacao
  })

  it('o detalhe do cartao traz saldo anterior, creditos e debitos', () => {
    renderizar(montarPainel())
    expect(screen.getAllByText('Créditos').length).toBeGreaterThan(0)
    expect(screen.getAllByText('Débitos').length).toBeGreaterThan(0)
    expect(screen.getAllByText('Saldo anterior').length).toBeGreaterThan(0)
  })

  it('os creditos levam o prefixo "+" e os debitos o prefixo "−" (sinal e texto)', () => {
    renderizar(montarPainel())
    // a Conta Condominio: creditos 19.200,00 / debitos 12.900,00
    expect(screen.getByText('+ R$ 19.200,00')).toBeInTheDocument()
    expect(screen.getByText('− R$ 12.900,00')).toBeInTheDocument()
  })

  it('o Fundo de Reserva ganha o bloco extra da aplicacao (sem quebrar os demais)', () => {
    renderizar(montarPainel())
    expect(screen.getByText(/Aplicação \(do mês\)/)).toBeInTheDocument()
    expect(screen.getAllByText(/4\.255,00/).length).toBeGreaterThan(0)
  })

  it('celula suprimida (null) aparece como "—" SEM sinal, nunca 0,00', () => {
    render(
      <CartaoFundo
        fundo={{
          fundo_id: 'f-x',
          fundo_codigo: 'X',
          fundo_nome: 'Fundo sem dado',
          saldo_anterior: null,
          creditos: null,
          debitos: null,
          saldo_final: null,
        }}
      />,
    )
    expect(screen.getAllByText('—')).toHaveLength(4) // o valor principal + as 3 celulas do detalhe
    expect(screen.queryByText(/^\+ /)).not.toBeInTheDocument()
    expect(screen.queryByText(/^− /)).not.toBeInTheDocument()
    expect(screen.queryByText(/R\$\s*0,00/)).not.toBeInTheDocument()
  })
})

describe('dashboard — o card Conta Investimento BTG', () => {
  it('com extrato do mes, mostra o saldo da conta de investimento', () => {
    renderizar(montarPainel())
    expect(screen.getByText('Conta de investimento')).toBeInTheDocument()
    expect(screen.getByText('extrato do mês no lugar')).toBeInTheDocument()
    // APL: 4.255,00 (getAllByText: o total do Fundo de Reserva tambem o usa)
    expect(screen.getAllByText(/4\.255,00/).length).toBeGreaterThan(0)
  })

  it('o card do caixa local ("a comprovar") NAO existe mais', () => {
    renderizar(
      montarPainel({
        caixaLocal: {
          competencia_id: COMP,
          debitos_despesas: 300,
          a_comprovar: 0,
          saldo_final: 0,
          idade_adiantamento_meses: null,
          idade_adiantamento_dias: null,
        },
      }),
    )
    expect(screen.queryByText('A comprovar (caixa local)')).not.toBeInTheDocument()
    expect(screen.queryByText('tudo comprovado')).not.toBeInTheDocument()
  })

  it('sem extrato algum: "—" com aviso — nunca 0,00 nem saldo inventado', () => {
    renderizar(
      montarPainel({
        aplicacoes: [{ ...APLICACOES[0], saldo_atual: null, saldo_ultima_posicao: null }],
      }),
    )
    expect(screen.getByText('Conta de investimento')).toBeInTheDocument()
    expect(screen.getByText('sem extrato recebido até agora')).toBeInTheDocument()
  })

  it('sem extrato no mes: mostra o ULTIMO saldo, com a data da ultima atualizacao', () => {
    renderizar(
      montarPainel({
        aplicacoes: [
          {
            ...APLICACOES[0],
            saldo_atual: null,
            saldo_ultima_posicao: 4100,
            competencia_posicao_ano: 2026,
            competencia_posicao_mes: 9,
            desatualizada: true,
            meses_atraso: 1,
          },
        ],
      }),
    )
    // o valor mostrado e' o ULTIMO saldo conhecido (4.100,00) — e a data dele
    expect(screen.getAllByText(/4\.100,00/).length).toBeGreaterThan(0)
    // sem data_ultima_atualizacao, a competencia da posicao vira a data
    expect(screen.getByText(/Saldo de set\/2026, último extrato Aplicação Financeira recebido/)).toBeInTheDocument()
    // o aviso detalhado aparece NO CARD e no AvisoAplicacoes (abaixo da linha)
    expect(screen.getAllByText(/1 mes\(es\) em atraso/).length).toBeGreaterThan(1)
  })

  it('a data da ultima atualizacao VEM DA VIEW (o fim do periodo do extrato)', () => {
    renderizar(
      montarPainel({
        aplicacoes: [
          {
            ...APLICACOES[0],
            saldo_atual: null,
            saldo_ultima_posicao: 4100,
            desatualizada: true,
            meses_atraso: 1,
            data_ultima_atualizacao: '2026-09-30',
          },
        ],
      }),
    )
    expect(screen.getByText(/Saldo de 30\/09\/2026, último extrato Aplicação Financeira recebido/)).toBeInTheDocument()
  })

  it('posicao do HISTORICO (planilha do app antigo): o aviso diz de onde o saldo veio', () => {
    renderizar(
      montarPainel({
        aplicacoes: [
          {
            ...APLICACOES[0],
            posicao_origem: 'planilha_historica',
          },
        ],
      }),
    )
    expect(screen.getByText('saldo do histórico — planilha do app antigo')).toBeInTheDocument()
    expect(screen.queryByText('extrato do mês no lugar')).not.toBeInTheDocument()
  })

  it('posicao do historico SEM dado no mes: o aviso NAO diz "extrato BTG recebido"', () => {
    renderizar(
      montarPainel({
        aplicacoes: [
          {
            ...APLICACOES[0],
            saldo_atual: null,
            saldo_ultima_posicao: 4100,
            competencia_posicao_ano: 2026,
            competencia_posicao_mes: 9,
            desatualizada: true,
            meses_atraso: 1,
            posicao_origem: 'planilha_historica',
            data_ultima_atualizacao: '2026-09-30',
          },
        ],
      }),
    )
    expect(screen.getByText(/Saldo de 30\/09\/2026/)).toBeInTheDocument()
    expect(screen.queryByText(/último extrato Aplicação Financeira recebido/)).not.toBeInTheDocument()
  })

  it('movimento SEM composicao: "Movimento líquido" no lugar de aportes/resgates', () => {
    renderizar(
      montarPainel({
        aplicacoes: [
          {
            ...APLICACOES[0],
            aportes: null,
            resgates: null,
            movimentacao_liquida: -77300,
          },
        ],
      }),
    )
    const card = screen.getByText('Conta de investimento').closest('article')
    // o card da aplicacao mostra o movimento liquido com o sinal
    expect(within(card).getByText('Movimento líquido')).toBeInTheDocument()
    expect(within(card).getByText(/− R\$ 77\.300,00/)).toBeInTheDocument()
    // e NAO mostra aportes/resgates no card da aplicacao (nunca 0,00
    // inventado para celula que nao veio escrita)
    expect(within(card).queryByText('Aportes')).not.toBeInTheDocument()
    expect(within(card).queryByText('Resgates')).not.toBeInTheDocument()
    expect(within(card).queryByText(/R\$\s*0,00/)).not.toBeInTheDocument()
  })

  it('com o extrato do mes, mostra o MOVIMENTO: saldo anterior, aportes e resgates', () => {
    renderizar(montarPainel())
    // os rotulos tambem aparecem nos cards de fundo: getAllByText
    expect(screen.getAllByText('Saldo anterior').length).toBeGreaterThan(0)
    expect(screen.getByText('Aportes')).toBeInTheDocument()
    expect(screen.getByText('Rendimentos')).toBeInTheDocument()
    expect(screen.getByText('Resgates')).toBeInTheDocument()
    expect(screen.getAllByText(/3\.545,00/).length).toBeGreaterThan(0) // saldo anterior
    expect(screen.getAllByText(/\+ R\$ 5\.000,00/).length).toBeGreaterThan(0) // aporte
    expect(screen.getAllByText(/− R\$ 1\.200,00/).length).toBeGreaterThan(0) // resgate
  })

  it('extrato RECUSADO (PDF ilegivel): o card explica o motivo', () => {
    renderizar(
      montarPainel({
        aplicacoes: [{ ...APLICACOES[0], saldo_atual: null, saldo_ultima_posicao: null }],
        documentos: [
          {
            competencia_id: COMP,
            tipo_documento: 'extrato_aplicacao',
            documento_nome: 'Extrato da conta de investimento',
            status: 'recusado',
          },
        ],
      }),
    )
    expect(screen.getByText(/extrato recusado/)).toBeInTheDocument()
    expect(screen.queryByText('sem extrato recebido até agora')).not.toBeInTheDocument()
  })
})

describe('dashboard — linha 2 (o mes)', () => {
  it('mostra receitas, despesas, despesas locais e o resultado ordinario', () => {
    renderizar(montarPainel())
    expect(screen.getByText('Receitas ordinárias')).toBeInTheDocument()
    expect(screen.getByText('Despesas ordinárias')).toBeInTheDocument()
    expect(screen.getByText('Despesas locais')).toBeInTheDocument()
    expect(screen.getAllByText('Resultado ordinário').length).toBeGreaterThan(0)
  })

  it('a variacao do mes e\' detalhada em ordinario, extraordinario e movimentacoes', () => {
    renderizar(montarPainel())
    expect(screen.getByText('Variação do saldo no mês')).toBeInTheDocument()
    expect(screen.getByText('Resultado extraordinário')).toBeInTheDocument()
    expect(screen.getByText('Movimentações entre contas')).toBeInTheDocument()
  })
})

describe('dashboard — linha 3 (graficos)', () => {
  it('quem passa no gate ve as despesas por categoria', () => {
    renderizar(montarPainel({ acessoRubricas: true }))
    expect(screen.getAllByText('Despesas por categoria').length).toBeGreaterThan(0)
    expect(screen.queryByText(/Acesso restrito/)).not.toBeInTheDocument()
  })

  it('quem NAO passa no gate ve o aviso de acesso restrito (e nenhum dado)', () => {
    renderizar(montarPainel({ acessoRubricas: false }))
    expect(screen.getByText(/Acesso restrito/)).toBeInTheDocument()
    expect(screen.queryByText('DIVERSOS')).not.toBeInTheDocument()
  })
})

describe('dashboard — a Porta Automatica (negativo, regularizado e oculto)', () => {
  const PA_NEGATIVO = {
    competencia_id: COMP,
    escopo: 'fundo',
    fundo_id: 'f-pa',
    fundo_codigo: 'PA',
    fundo_nome: 'Porta Automática',
    saldo_anterior: 0,
    creditos: 0,
    debitos: 250,
    saldo_final: -250,
  }
  const PA_REGULARIZADA = {
    ...PA_NEGATIVO,
    saldo_anterior: -250,
    creditos: 250,
    debitos: 0,
    saldo_final: 0,
  }
  const PA_ZERADA = {
    ...PA_NEGATIVO,
    saldo_anterior: 0,
    creditos: 0,
    debitos: 0,
    saldo_final: 0,
  }

  function painelComPa(pa) {
    const base = montarPainel()
    return {
      ...base,
      saldos: {
        fundos: [...base.saldos.fundos, pa],
        total: base.saldos.total,
      },
    }
  }

  it('saldo final NEGATIVO: o card vem com o alerta (icone e texto, nunca so cor)', () => {
    renderizar(painelComPa(PA_NEGATIVO))
    expect(screen.getByText('Porta Automática')).toBeInTheDocument()
    expect(screen.getByText('saldo negativo')).toBeInTheDocument()
  })

  it('o fundo que saiu de negativo para ZERO leva a nota "regularizado no mes"', () => {
    renderizar(painelComPa(PA_REGULARIZADA))
    expect(screen.getByText('Porta Automática')).toBeInTheDocument()
    expect(screen.getByText('regularizado no mês')).toBeInTheDocument()
    expect(screen.queryByText('saldo negativo')).not.toBeInTheDocument()
  })

  it('o fundo TODA ZERADA nao tem card (mas o total continua conferindo)', () => {
    renderizar(painelComPa(PA_ZERADA))
    expect(screen.queryByText('Porta Automática')).not.toBeInTheDocument()
    expect(screen.getByText('Saldo total')).toBeInTheDocument()
  })
})

describe('dashboard — competencia SEM balancete (a importacao nao aconteceu)', () => {
  const COBERTURA_INCOMPLETA = [
    { ano: 2026, mes: 10, fonte: 'extrato', status: 'importado' },
    { ano: 2026, mes: 10, fonte: 'balancete', status: 'sem_fonte' },
    { ano: 2026, mes: 10, fonte: 'caixa_local', status: 'sem_fonte' },
    { ano: 2026, mes: 10, fonte: 'planilha_resumo', status: 'sem_fonte' },
  ]

  function painelSemBalancete() {
    return montarPainel({
      saldosBrutos: [],
      cobertura: COBERTURA_INCOMPLETA,
      aplicacoes: [
        APLICACOES[0],
        {
          ...APLICACOES[0],
          aplicacao_id: 'a-2',
          aplicacao_codigo: 'APL2',
          aplicacao_nome: 'Aplicação Reserva de Pintura',
          fundo_origem_id: 'f-pint',
          saldo_atual: null,
          saldo_ultima_posicao: null,
          competencia_posicao_ano: null,
          competencia_posicao_mes: null,
        },
      ],
    })
  }

  it('o saldo total mostra a posicao das aplicacoes com o selo "parcial"', () => {
    renderizar(painelSemBalancete())
    expect(screen.getByText('Saldo total')).toBeInTheDocument()
    expect(screen.getByText('parcial')).toBeInTheDocument()
    expect(screen.getByText(/só as aplicações — sem balancete/)).toBeInTheDocument()
    expect(screen.getAllByText(/R\$ 4\.255,00/).length).toBeGreaterThan(0)
    expect(screen.queryByText('sem saldo carregado')).not.toBeInTheDocument()
  })

  it('o card da conta de investimento mostra a posicao do mes (nao "sem aplicacao cadastrada")', () => {
    renderizar(painelSemBalancete())
    expect(screen.getByText('Conta de investimento')).toBeInTheDocument()
    expect(screen.getByText('extrato do mês no lugar')).toBeInTheDocument()
    expect(screen.queryByText('sem aplicação cadastrada')).not.toBeInTheDocument()
  })

  it('a competencia incompleta e DITA na tela (o que falta importar)', () => {
    renderizar(painelSemBalancete())
    expect(screen.getByText(/Competência incompleta/)).toBeInTheDocument()
    expect(screen.getByText(/Sem o balancete e as despesas locais de outubro de 2026/)).toBeInTheDocument()
    // `extrato` e `planilha_resumo` nunca recebem status de competencia: nao
    // entram na lista (seria um "falta importar" permanente em todo mes).
    expect(screen.queryByText(/planilha-resumo/)).not.toBeInTheDocument()
  })

  it('a competencia incompleta NAO cai no "sem movimento" (nada de tela vazia)', () => {
    const painel = painelSemBalancete()
    renderizar({
      ...painel,
      // sem nenhuma serie/categoria: so a cobertura e a posicao da aplicacao
      evolucaoSaldo: [],
      categorias: [],
      resumo: [],
    })
    expect(screen.queryByText('Sem movimento no periodo')).not.toBeInTheDocument()
    expect(screen.getByText('Conta de investimento')).toBeInTheDocument()
    expect(screen.getByText(/Competência incompleta/)).toBeInTheDocument()
  })
})

describe('dashboard — estado vazio', () => {
  it('sem dados, mostra o estado vazio (e nenhum valor inventado)', () => {
    renderizar(
      montarPainel().constructor === Object
        ? {
            ...montarPainel(),
            saldos: { fundos: [], total: null },
            // a faixa superior SEMPRE renderiza o card do saldo total (Etapa
            // F1): no estado vazio ele vem VAZIO ("—" e "sem saldo carregado").
            saldoTotal: { administradora: null, aplicacoes: null, total: null },
            evolucaoSaldo: [],
            categorias: [],
          }
        : {},
    )
    expect(screen.getByText('Sem movimento no periodo')).toBeInTheDocument()
    expect(screen.queryByText(/84\.555,00/)).not.toBeInTheDocument()
  })
})
