/* Regressao E6.7.5 — o modal legado deve passar { nome, tamanho } ao validador.
   Os testes B.2D mockavam `validarArquivo` e por isso nao pegaram o defeito. */
import { describe, it, expect, vi, beforeEach } from 'vitest'
import { render, screen, fireEvent } from '@testing-library/react'

const mocks = vi.hoisted(() => ({
  papeis: ['auditor'],
  rpc: vi.fn(),
  ler: vi.fn(),
  upload: vi.fn(),
  validar: vi.fn(),
}))

vi.mock('../src/context/SessaoContexto.jsx', () => ({
  useSessao: () => ({
    papeis: mocks.papeis,
    condominioAtivo: 'cond-A',
    competencias: [{ ano: 2026, mes: 10, competencia_id: 'comp-1' }],
    sessao: { access_token: 'token-teste' },
  }),
}))

vi.mock('../src/lib/api.js', () => ({
  chamarRpc: (...args) => mocks.rpc(...args),
  mensagemDeErro: (e) => e?.message || 'erro',
}))

vi.mock('../src/lib/uploadObjeto.js', () => ({
  enviarObjeto: (...args) => mocks.upload(...args),
}))

vi.mock('../src/lib/leitorExtrato.js', async (importOriginal) => {
  const real = await importOriginal()
  return { ...real, lerArquivoExtrato: (...args) => mocks.ler(...args) }
})

vi.mock('../src/lib/envioDocumentos.js', async (importOriginal) => {
  const real = await importOriginal()
  return {
    ...real,
    sha256EmHex: async () => 'hash-teste',
    validarArquivo: (...args) => {
      mocks.validar(...args)
      return real.validarArquivo(...args)
    },
    montarCaminho: () => 'cond-A/2026-10/extrato/hash-teste.xls',
    cryptoDisponivel: () => true,
  }
})

import ImportacaoExtrato from '../src/features/importacao/ImportacaoExtrato.jsx'

const LIDO = {
  layout: 'extrato_v3', competencia: '2026-10',
  periodoInicio: '2026-10-01', periodoFim: '2026-10-31',
  linhas: [{
    linha_origem: 4, texto_origem: '1723 | CAIXA LOCAL | 02/10/2026 | CAIXA LOCAL | 10,00 | 0,00',
    data_lancamento: '2026-10-02', data_vencimento: '', codigo_conta: '1723',
    descricao_conta: 'CAIXA LOCAL', historico: 'CAIXA LOCAL', documento: '',
    unidade_numero: '', valor: 10, tipo_movimento: 'debito',
  }],
  resumo: { saldo_inicial: 100, debito_total: 10, credito_total: 0, saldo_final: 90 },
  somaCreditos: 0, somaDebitos: 10, divergencias: [],
}

function rpcPadrao(nome) {
  if (nome === 'fn_consultar_envio_documento') return { status: 'nao_enviado' }
  if (nome === 'fn_consultar_contas_mapeadas') return {
    total: 1, linhas: [{ id: 'conta-1', codigo: '1723', nome_padronizado: 'Caixa Local', ativo: true }],
  }
  if (nome === 'fn_registrar_envio_documento') return { status: 'registrado', id: 'fonte-1' }
  if (nome === 'fn_importar_extrato_web') return {
    status: 'staging', importacao_id: 'imp-1', linhas_lidas: 1, staging_gravadas: 1,
    lancamentos_criados: 0, lancamentos_atualizados: 0, duplicatas_criadas: 0,
    pendencias_criadas: 0, pendencias_mapeamento: 0, internas_sugeridas: 0,
    pendencias_descricao_1723: 0, codigos_nao_mapeados: [], staging_ids: ['staging-1'],
    staging_ids_mapeados: ['staging-1'], staging_ids_pendentes: [],
  }
  return {}
}

async function selecionar(arquivo) {
  fireEvent.change(screen.getByLabelText('Arquivo de extrato'), {
    target: { files: [arquivo] },
  })
}

beforeEach(() => {
  mocks.validar.mockReset()
  mocks.rpc.mockReset(); mocks.rpc.mockImplementation(async (nome) => rpcPadrao(nome))
  mocks.ler.mockReset(); mocks.ler.mockResolvedValue(LIDO)
  mocks.upload.mockReset(); mocks.upload.mockResolvedValue({ status: 200, jaExiste: false })
})

describe('regressao E6.7.5 — validacao com File real', () => {
  it('aceita XLS e passa nome/tamanho do File ao validador', async () => {
    render(<ImportacaoExtrato aberto aoFechar={() => {}} />)
    const arquivo = new File(['conteudo'], 'extrato_condominio_2025-05.xls', {
      type: 'application/vnd.ms-excel',
    })
    await selecionar(arquivo)
    expect(await screen.findByText('Confirmar importação')).toBeTruthy()
    expect(mocks.validar).toHaveBeenCalledWith(
      { nome: 'extrato_condominio_2025-05.xls', tamanho: arquivo.size },
      ['xls', 'xlsx'],
    )
    expect(screen.queryByText(/formato não aceito/)).toBeNull()
  })

  it('aceita XLSX com a mesma regra', async () => {
    render(<ImportacaoExtrato aberto aoFechar={() => {}} />)
    const arquivo = new File(['conteudo'], 'extrato.xlsx', {
      type: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    })
    await selecionar(arquivo)
    expect(await screen.findByText('Confirmar importação')).toBeTruthy()
    expect(mocks.validar).toHaveBeenCalledWith(
      { nome: 'extrato.xlsx', tamanho: arquivo.size },
      ['xls', 'xlsx'],
    )
  })

  it('recusa extensao invalida sem iniciar envio ou RPC', async () => {
    render(<ImportacaoExtrato aberto aoFechar={() => {}} />)
    await selecionar(new File(['x'], 'extrato.pdf', { type: 'application/pdf' }))
    expect(await screen.findByText(/formato não aceito/)).toBeTruthy()
    expect(screen.queryByText('Confirmar importação')).toBeNull()
    expect(mocks.rpc).not.toHaveBeenCalled()
    expect(mocks.upload).not.toHaveBeenCalled()
  })

  it('recusa arquivo vazio sem iniciar envio', async () => {
    render(<ImportacaoExtrato aberto aoFechar={() => {}} />)
    await selecionar(new File([], 'extrato.xls', { type: 'application/vnd.ms-excel' }))
    expect(await screen.findByText(/arquivo está vazio/)).toBeTruthy()
    expect(mocks.rpc).not.toHaveBeenCalled()
    expect(mocks.upload).not.toHaveBeenCalled()
  })

  it('recusa arquivo acima de 20 MB com o tamanho correto do File', async () => {
    render(<ImportacaoExtrato aberto aoFechar={() => {}} />)
    const grande = new File([new Uint8Array(21 * 1024 * 1024)], 'extrato.xls', {
      type: 'application/vnd.ms-excel',
    })
    await selecionar(grande)
    expect(await screen.findByText(/excede o limite de 20 MB/)).toBeTruthy()
    expect(mocks.validar).toHaveBeenCalledWith(
      { nome: 'extrato.xls', tamanho: 21 * 1024 * 1024 },
      ['xls', 'xlsx'],
    )
    expect(mocks.rpc).not.toHaveBeenCalled()
    expect(mocks.upload).not.toHaveBeenCalled()
  })
})
