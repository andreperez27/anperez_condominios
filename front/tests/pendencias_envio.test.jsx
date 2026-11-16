/* Testes da tela PENDÊNCIAS E COBERTURA — a visibilidade do atalho
   "Enviar" (ETAPA F2): o botão só existe para o AUDITOR; o leitor não vê
   nenhum atalho. */
import { describe, it, expect, vi, beforeEach } from 'vitest'
import { render, screen, waitFor } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'

vi.mock('../src/context/SessaoContexto.jsx', () => ({
  useSessao: () => ({ papeis: mocks.papeis }),
}))

vi.mock('../src/lib/api.js', () => ({
  lerView: vi.fn(async (view) => {
    if (view === 'v_documentos_competencia') return LINHAS_DOC
    if (view === 'v_pendencias_resumo') return []
    return []
  }),
  mensagemDeErro: (e) => e?.message || 'erro',
}))

vi.mock('../src/components/envio/PainelEnvioDocumentos.jsx', () => ({
  default: () => null,
}))

const mocks = vi.hoisted(() => ({ papeis: ['auditor'] }))

import PendenciasCobertura from '../src/features/pendencias/PendenciasCobertura.jsx'

const LINHAS_DOC = [
  {
    ano: 2026,
    mes: 10,
    competencia_id: 'aaaaaaaa-1111-1111-1111-111111111111',
    data_inicio: '2026-10-01',
    data_fim: '2026-10-31',
    tipo_documento: 'extrato',
    documento_nome: 'Extrato da conta corrente',
    ordem: 10,
    pendencia_auditor: false,
    status: 'recebido',
    data_recebimento: '2026-11-01T00:00:00Z',
    origem_arquivo: null,
  },
  {
    ano: 2026,
    mes: 10,
    competencia_id: 'aaaaaaaa-1111-1111-1111-111111111111',
    data_inicio: '2026-10-01',
    data_fim: '2026-10-31',
    tipo_documento: 'balancete',
    documento_nome: 'Balancete mensal',
    ordem: 20,
    pendencia_auditor: false,
    status: 'nao_recebido',
    data_recebimento: null,
    origem_arquivo: null,
  },
]

function renderizar() {
  return render(
    <MemoryRouter>
      <PendenciasCobertura
        condominioId="11111111-1111-1111-1111-111111111111"
        condominio={{ nome: 'Condominio Teste' }}
        competencias={[]}
        competenciaAtiva="c-1"
        aoMudarCompetencia={() => {}}
      />
    </MemoryRouter>,
  )
}

describe('pendências e cobertura — atalho Enviar', () => {
  beforeEach(() => {
    mocks.papeis = ['auditor']
  })

  it('o auditor ve o atalho "Enviar" no documento que falta', async () => {
    renderizar()
    await waitFor(() =>
      expect(screen.getByRole('button', { name: /Enviar Balancete mensal/i })).toBeInTheDocument(),
    )
  })

  it('o leitor NAO ve nenhum atalho de envio', async () => {
    mocks.papeis = ['leitor']
    renderizar()
    await waitFor(() =>
      expect(screen.getByText('Balancete mensal')).toBeInTheDocument(),
    )
    expect(screen.queryByRole('button', { name: /Enviar Balancete mensal/i })).not.toBeInTheDocument()
  })
})
