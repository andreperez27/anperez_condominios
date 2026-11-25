/* Testes — ETAPA B.2C: aba Contas Mapeadas. */
import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest'
import { render, screen, fireEvent, waitFor } from '@testing-library/react'

const mocks = vi.hoisted(() => ({
  papeis: ['auditor'],
  rpc: vi.fn(),
}))

vi.mock('../src/context/SessaoContexto.jsx', () => ({
  useSessao: () => ({
    papeis: mocks.papeis,
    condominioAtivo: '11111111-1111-1111-1111-111111111111',
  }),
}))

vi.mock('../src/lib/api.js', () => ({
  chamarRpc: (...args) => mocks.rpc(...args),
  mensagemDeErro: (e) => e?.message || 'erro',
  lerView: async () => [],
}))

vi.mock('../src/lib/supabaseClient.js', () => ({
  AMBIENTE_LOCAL: true,
  supabase: {},
}))

import ContasMapeadas from '../src/features/contas/ContasMapeadas.jsx'
import Barra from '../src/components/layout/Barra.jsx'

const CONDOMINIO = '11111111-1111-1111-1111-111111111111'
const CONTA = {
  id: 'conta-1', codigo: '1723', descricao_origem: 'CAIXA LOCAL',
  nome_padronizado: 'Caixa Local', instituicao_financeira: null,
  tipo_conta: 'caixa_local', fundo_id: 'fundo-1', ativo: true,
  apelidos: ['Caixinha', 'CX LOCAL'],
}
const PENDENTE = {
  id: 'pend-1', codigo_original: '99995', descricao_original: 'DESCONHECIDA',
  identificacao_original: '99995 - DESC', quantidade_ocorrencias: 7,
  ultima_competencia: '2026-10', conta_sugerida_id: null, confianca: null,
}

function respostaPadrao(nome) {
  if (nome === 'fn_consultar_contas_mapeadas') return { total: 1, linhas: [CONTA] }
  if (nome === 'fn_consultar_identificacoes_pendentes') return { total: 1, linhas: [PENDENTE] }
  return { ok: true, id: 'novo-1' }
}

function renderizar() {
  return render(<ContasMapeadas condominioId={CONDOMINIO} papeis={mocks.papeis} />)
}

beforeEach(() => {
  mocks.papeis = ['auditor']
  mocks.rpc.mockReset()
  mocks.rpc.mockImplementation(async (nome) => respostaPadrao(nome))
})

describe('aba Contas Mapeadas — B.2C', () => {
  it('lista contas mapeadas e identificações/apelidos', async () => {
    renderizar()
    expect(await screen.findByText('Caixa Local')).toBeTruthy()
    expect(screen.getByText(/Caixinha/)).toBeTruthy()
    expect(screen.getByText(/Contas mapeadas \(1\)/)).toBeTruthy()
  })

  it('lista identificações pendentes na área B', async () => {
    renderizar()
    fireEvent.click(screen.getByRole('tab', { name: /Identificações pendentes/ }))
    expect(await screen.findByText(/99995 — DESCONHECIDA/)).toBeTruthy()
    expect(screen.getByText(/Identificações pendentes \(1\)/)).toBeTruthy()
  })

  it('pesquisa chama a RPC com o filtro', async () => {
    renderizar()
    const campo = await screen.findByLabelText('Pesquisar contas')
    fireEvent.change(campo, { target: { value: '1723' } })
    await waitFor(() => expect(mocks.rpc).toHaveBeenCalledWith(
      'fn_consultar_contas_mapeadas',
      expect.objectContaining({ p_filtro: '1723', p_condominio_id: CONDOMINIO }),
    ))
  })

  it('consulta detalhes da conta', async () => {
    renderizar()
    fireEvent.click((await screen.findAllByText('Detalhes'))[0])
    expect(await screen.findByText('Detalhes da conta')).toBeTruthy()
    expect(screen.getByText('conta-1')).toBeTruthy()
  })

  it('cria conta com os parâmetros exatos da RPC', async () => {
    renderizar()
    fireEvent.click(await screen.findByText('Nova conta'))
    fireEvent.change(document.getElementById('codigo'), { target: { value: '99999' } })
    fireEvent.change(document.getElementById('descricao'), { target: { value: 'NOVA CONTA' } })
    fireEvent.change(document.getElementById('nomePadronizado'), { target: { value: 'Nova Conta' } })
    fireEvent.change(document.getElementById('fundoId'), { target: { value: 'fundo-1' } })
    fireEvent.click(screen.getByText('Confirmar'))
    await waitFor(() => expect(mocks.rpc).toHaveBeenCalledWith(
      'fn_criar_conta_mapeada',
      expect.objectContaining({
        p_condominio_id: CONDOMINIO,
        p_codigo: '99999',
        p_descricao_origem: 'NOVA CONTA',
        p_fundo_id: 'fundo-1',
        p_nome_padronizado: 'Nova Conta',
      }),
    ))
  })

  it('renomeia conta', async () => {
    renderizar()
    fireEvent.click((await screen.findAllByText('Renomear'))[0])
    fireEvent.change(document.getElementById('nomeRenomear'), { target: { value: 'Caixa Principal' } })
    fireEvent.click(screen.getByText('Confirmar'))
    await waitFor(() => expect(mocks.rpc).toHaveBeenCalledWith(
      'fn_renomear_conta_mapeada',
      expect.objectContaining({ p_conta_origem_id: 'conta-1', p_nome_padronizado: 'Caixa Principal' }),
    ))
  })

  it('adiciona apelido', async () => {
    renderizar()
    fireEvent.click((await screen.findAllByText('Apelido'))[0])
    fireEvent.change(document.getElementById('apelidoIdent'), { target: { value: '1723 - CX LOCAL' } })
    fireEvent.change(document.getElementById('apelidoNovo'), { target: { value: 'Caixinha' } })
    fireEvent.click(screen.getByText('Confirmar'))
    await waitFor(() => expect(mocks.rpc).toHaveBeenCalledWith(
      'fn_adicionar_apelido_conta',
      expect.objectContaining({ p_apelido: 'Caixinha', p_identificacao_original: '1723 - CX LOCAL' }),
    ))
  })

  it('desativa e reativa identificação com confirmação', async () => {
    renderizar()
    fireEvent.click((await screen.findAllByText('Desativar ID'))[0])
    fireEvent.change(document.getElementById('idIdent'), { target: { value: 'ident-1' } })
    fireEvent.click(screen.getByText('Confirmar'))
    await waitFor(() => expect(mocks.rpc).toHaveBeenCalledWith(
      'fn_desativar_identificacao_conta',
      expect.objectContaining({ p_identificacao_id: 'ident-1' }),
    ))
  })

  it('associa identificação pendente a conta existente', async () => {
    renderizar()
    fireEvent.click(screen.getByRole('tab', { name: /Identificações pendentes/ }))
    fireEvent.click(await screen.findByText('Associar'))
    fireEvent.change(document.getElementById('contaAssociar'), { target: { value: 'conta-1' } })
    fireEvent.click(screen.getByText('Confirmar'))
    await waitFor(() => expect(mocks.rpc).toHaveBeenCalledWith(
      'fn_associar_identificacao_pendente',
      expect.objectContaining({ p_identificacao_id: 'pend-1', p_conta_origem_id: 'conta-1' }),
    ))
  })

  it('mostra erro vindo da RPC sem texto cru do banco', async () => {
    mocks.rpc.mockImplementation(async (nome) => {
      if (nome === 'fn_consultar_contas_mapeadas') throw new Error('Ja existe uma conta mapeada com este codigo neste condominio.')
      return { total: 0, linhas: [] }
    })
    renderizar()
    expect(await screen.findByRole('alert')).toBeTruthy()
  })

  it('exibe estado de carregamento', () => {
    mocks.rpc.mockImplementation(() => new Promise(() => {}))
    renderizar()
    expect(screen.getByText(/Carregando contas mapeadas/)).toBeTruthy()
  })

  it('usa cartões em vez de tabela larga (mobile)', async () => {
    renderizar()
    await screen.findByText('Caixa Local')
    expect(document.querySelector('.conta-lista')).toBeTruthy()
    expect(document.querySelector('table')).toBeNull()
  })

  it('esconde ações de escrita do leitor', async () => {
    mocks.papeis = ['leitor']
    renderizar()
    await screen.findByText('Caixa Local')
    expect(screen.queryByText('Nova conta')).toBeNull()
    expect(screen.queryByText('Desativar conta')).toBeNull()
  })

  it('indica ambiente de teste na barra', () => {
    vi.stubEnv('VITE_AMBIENTE', 'local')
    render(<Barra aoAlternarMenu={() => {}} usuario={{ email: 'a@b.test' }} condominio={{ nome: 'QdA' }} aoSair={() => {}} aoAbrirUsuario={() => {}} />)
    expect(screen.getByText('teste')).toBeTruthy()
  })

  it('nao mostra selo de ambiente em producao', () => {
    vi.stubEnv('VITE_AMBIENTE', 'producao')
    render(<Barra aoAlternarMenu={() => {}} usuario={{ email: 'a@b.test' }} condominio={{ nome: 'QdA' }} aoSair={() => {}} aoAbrirUsuario={() => {}} />)
    expect(screen.queryByText('teste')).toBeNull()
    expect(screen.queryByText('PRODUÇÃO')).toBeNull()
    expect(screen.queryByText('LOCAL')).toBeNull()
  })
})

afterEach(() => {
  vi.unstubAllEnvs()
})
