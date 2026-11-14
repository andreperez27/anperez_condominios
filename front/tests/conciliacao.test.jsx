import { describe, it, expect, vi, beforeEach } from 'vitest'
import { render, screen } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'

/* A tela de conciliacao e' testada com o hook INJETADO (sem Supabase): o
   que se verifica aqui e' o COMPORTAMENTO da interface — a permissao do
   botao de reconciliar, a representacao das situacoes do backend e a
   exigencia de justificativa — nao a rede. */

const mocks = vi.hoisted(() => ({
  papeis: ['auditor'],
  hook: {
    fundos: [],
    fontes: [],
    historico: [],
    pendencias: [],
    resumo: {
      total: 0,
      conciliados: 0,
      divergentes: 0,
      semFonte: 0,
      naoAplicaveis: 0,
      tolerancia: 0.5,
      situacaoCompetencia: null,
      pendenciasAbertas: 0,
    },
    carregando: false,
    erro: null,
    executando: false,
    ultimaOperacao: null,
    reconciliar: vi.fn(),
    transicionar: vi.fn(),
    carregar: vi.fn(),
  },
}))

vi.mock('../src/hooks/useConciliacao.js', () => ({
  useConciliacao: () => mocks.hook,
}))

vi.mock('../src/context/SessaoContexto.jsx', () => ({
  useSessao: () => ({ papeis: mocks.papeis }),
}))

import Conciliacao from '../src/features/conciliacao/Conciliacao.jsx'

const COMPETENCIA = { id: 'c-uuid', ano: 2026, mes: 10 }
const CONDOMINIO = { nome: 'Condominio A' }

function renderizar() {
  return render(
    <MemoryRouter>
      <Conciliacao
        condominioId="11111111-1111-1111-1111-111111111111"
        condominio={CONDOMINIO}
        competencia={COMPETENCIA}
      />
    </MemoryRouter>,
  )
}

describe('tela de conciliacao', () => {
  beforeEach(() => {
    mocks.papeis = ['auditor']
    mocks.hook.fundos = []
    mocks.hook.fontes = []
    mocks.hook.historico = []
    mocks.hook.pendencias = []
    mocks.hook.resumo = {
      total: 0,
      conciliados: 0,
      divergentes: 0,
      semFonte: 0,
      naoAplicaveis: 0,
      tolerancia: 0.5,
      situacaoCompetencia: null,
      pendenciasAbertas: 0,
    }
    mocks.hook.carregando = false
    mocks.hook.erro = null
    mocks.hook.executando = false
    mocks.hook.ultimaOperacao = null
    mocks.hook.reconciliar = vi.fn()
    mocks.hook.transicionar = vi.fn()
  })

  it('sem condominio, mostra o estado vazio em vez de tela quebrada', () => {
    render(
      <MemoryRouter>
        <Conciliacao condominioId={null} condominio={null} competencia={null} />
      </MemoryRouter>,
    )
    expect(screen.getByText(/Selecione um condominio/i)).toBeInTheDocument()
  })

  it('sem competencia, pede a selecao da competencia', () => {
    render(
      <MemoryRouter>
        <Conciliacao
          condominioId="11111111-1111-1111-1111-111111111111"
          condominio={CONDOMINIO}
          competencia={null}
        />
      </MemoryRouter>,
    )
    expect(screen.getByText(/Selecione uma competencia/i)).toBeInTheDocument()
  })

  it('o AUDITOR ve o botao de reconciliar', () => {
    renderizar()
    expect(screen.getByRole('button', { name: /Reconciliar competencia/i })).toBeInTheDocument()
  })

  it('o LEITOR nao ve o botao de reconciliar e recebe a explicacao', () => {
    mocks.papeis = ['leitor']
    renderizar()
    expect(screen.queryByRole('button', { name: /Reconciliar competencia/i })).toBeNull()
    expect(screen.getByText(/Somente o auditor/i)).toBeInTheDocument()
  })

  it('mostra o status da conciliacao exatamente como o backend o nomeia', () => {
    mocks.hook.fundos = [
      {
        fundo_id: 'f1',
        fundo_nome: 'CONTA CONDOMINIO',
        status: 'divergente',
        diferenca_creditos: -50,
        diferenca_debitos: 0,
      },
      {
        fundo_id: 'f2',
        fundo_nome: 'BENFEITORIAS',
        status: 'conciliado',
        diferenca_creditos: 0,
        diferenca_debitos: 0,
      },
    ]
    mocks.hook.resumo = { ...mocks.hook.resumo, total: 2, divergentes: 1, conciliados: 1 }
    renderizar()
    expect(screen.getByText('divergente')).toBeInTheDocument()
    expect(screen.getByText('conciliado')).toBeInTheDocument()
  })

  it('a tolerancia aparece em reais (a coluna do banco e `tolerancia_reais` desde a Fase 1.4)', () => {
    mocks.hook.resumo = { ...mocks.hook.resumo, tolerancia: 0.5 }
    renderizar()
    expect(screen.getAllByText(/R\$\s*0,50/).length).toBeGreaterThan(0)
  })

  it('a pendencia aberta so aparece com acao para quem pode transicionar', () => {
    mocks.hook.pendencias = [
      {
        id: 'p1',
        tipo: 'divergencia',
        gravidade: 'alta',
        status: 'aberta',
        titulo: 'Divergencia no CC',
        criada_em: '2026-11-14T10:00:00Z',
      },
    ]
    renderizar()
    expect(screen.getByRole('button', { name: /Resolver/i })).toBeInTheDocument()
  })

  it('o leitor nao ve pendencia (o banco nao devolve nenhuma)', () => {
    mocks.papeis = ['leitor']
    mocks.hook.pendencias = []
    renderizar()
    expect(screen.getByText(/Nenhuma pendencia visivel/i)).toBeInTheDocument()
  })
})
