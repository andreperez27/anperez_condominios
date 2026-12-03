/* Testes — ETAPA B.2D: integração da importação de extrato. */
import { describe, it, expect, vi, beforeEach } from 'vitest'
import { render, screen, fireEvent, waitFor } from '@testing-library/react'

const mocks = vi.hoisted(() => ({
  papeis: ['auditor'],
  competencias: [{ ano: 2026, mes: 10, competencia_id: 'comp-1' }],
  rpc: vi.fn(),
  ler: vi.fn(),
  upload: vi.fn(),
}))

vi.mock('../src/context/SessaoContexto.jsx', () => ({
  useSessao: () => ({
    papeis: mocks.papeis,
    condominioAtivo: 'cond-A',
    competencias: mocks.competencias,
    sessao: { access_token: 'token-teste' },
  }),
}))

vi.mock('../src/lib/api.js', () => ({
  chamarRpc: (...args) => mocks.rpc(...args),
  mensagemDeErro: (e) => e?.message || 'erro',
}))

vi.mock('../src/lib/envioDocumentos.js', () => ({
  sha256EmHex: async () => 'hash-teste',
  validarArquivo: () => null,
  montarCaminho: () => 'cond-A/2026-10/extrato/hash-teste.xls',
  cryptoDisponivel: () => true,
}))

vi.mock('../src/lib/uploadObjeto.js', () => ({
  enviarObjeto: (...args) => mocks.upload(...args),
}))

vi.mock('../src/lib/leitorExtrato.js', async (importOriginal) => {
  const real = await importOriginal()
  return { ...real, lerArquivoExtrato: (...args) => mocks.ler(...args) }
})

import ImportacaoExtrato from '../src/features/importacao/ImportacaoExtrato.jsx'
import { parsearLinhas, normalizarTexto, valorCelula, dataBR } from '../src/lib/leitorExtrato.js'

const LINHA = {
  linha_origem: 4, texto_origem: '1723 | CAIXA LOCAL | 02/10/2026 | CAIXA LOCAL | 10,00 | 0,00',
  data_lancamento: '2026-10-02', data_vencimento: '', codigo_conta: '1723',
  descricao_conta: 'CAIXA LOCAL', historico: 'CAIXA LOCAL', documento: '',
  unidade_numero: '', valor: 10, tipo_movimento: 'debito',
}
const LIDO = {
  layout: 'extrato_v3', competencia: '2026-10',
  periodoInicio: '2026-10-01', periodoFim: '2026-10-31',
  linhas: [LINHA], resumo: { saldo_inicial: 100, debito_total: 10, credito_total: 0, saldo_final: 90 },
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
    pendencias_criadas: 0, pendencias_mapeamento: 0,
    internas_sugeridas: 0, pendencias_descricao_1723: 1,
    codigos_nao_mapeados: [], staging_ids: ['staging-1'],
    staging_ids_mapeados: ['staging-1'], staging_ids_pendentes: [],
  }
  if (nome === 'fn_aprovar_staging') return [{
    lancamentos_criados: 1, lancamentos_atualizados: 0,
    duplicatas_criadas: 0, pendencias_criadas: 0, transferencias_criadas: 0,
  }]
  if (nome === 'fn_compilar_competencia') return { status: 'compilado', competencia_id: 'comp-1' }
  if (nome === 'fn_registrar_identificacao_pendente') return { id: 'pend-1', duplicata: false }
  return {}
}

function renderizar() {
  return render(<ImportacaoExtrato aberto aoFechar={() => {}} />)
}

async function selecionar() {
  const arquivo = new File(['conteudo'], 'extrato.xls', { type: 'application/vnd.ms-excel' })
  fireEvent.change(screen.getByLabelText('Arquivo de extrato'), { target: { files: [arquivo] } })
  await screen.findByText('Confirmar importação')
}

beforeEach(() => {
  mocks.papeis = ['auditor']
  mocks.competencias = [{ ano: 2026, mes: 10, competencia_id: 'comp-1' }]
  mocks.rpc.mockReset(); mocks.rpc.mockImplementation(async (nome) => rpcPadrao(nome))
  mocks.ler.mockReset(); mocks.ler.mockResolvedValue(LIDO)
  mocks.upload.mockReset(); mocks.upload.mockResolvedValue({ status: 200, jaExiste: false })
})

describe('leitor puro de extrato', () => {
  const linhas = () => [
    ['Conta Corrente'], ['Período', 'DE: 01/10/2026', 'ATE: 31/10/2026'],
    ['Conta', 'Descrição Conta', 'Data', 'Histórico', 'Débito', 'Crédito'],
    ['1723', 'CAIXA LOCAL', '02/10/2026', 'CAIXA LOCAL', 10, 0],
    ['RESUMO'], ['SALDO INICIAL', '', '', '', '', '100,00'],
    ['DÉBITO TOTAL', '', '', '', '', '10,00'], ['CRÉDITO TOTAL', '', '', '', '', '0,00'],
    ['SALDO FINAL', '', '', '', '', '90,00'],
  ]

  it('normaliza texto como o banco', () => {
    expect(normalizarTexto('  código  -  CAIXA   LOCAL ')).toBe('CODIGO - CAIXA LOCAL')
  })

  it('converte valor BR e data BR', () => {
    expect(valorCelula('1.234,56')).toBe(1234.56)
    expect(dataBR('02/10/2026')).toBe('2026-10-02')
  })

  it('parseia layout v3 com RESUMO e periodo', () => {
    const r = parsearLinhas(linhas())
    expect(r.layout).toBe('extrato_v3')
    expect(r.competencia).toBe('2026-10')
    expect(r.linhas).toHaveLength(1)
    expect(r.divergencias).toHaveLength(0)
  })

  it('bloqueia RESUMO divergente', () => {
    const l = linhas(); l[8] = ['SALDO FINAL', '', '', '', '', '999,00']
    expect(parsearLinhas(l).divergencias.length).toBeGreaterThan(0)
  })

  it('recusa arquivo vazio e layout desconhecido', () => {
    expect(() => parsearLinhas([])).toThrow(/vazio/)
    expect(() => parsearLinhas([['x'], ['y']])).toThrow(/desconhecido/)
  })
})

describe('importação — B.2D', () => {
  it('reconhece conta mapeada e mostra conferência', async () => {
    renderizar()
    await selecionar()
    expect(screen.getByText(/Caixa Local/)).toBeTruthy()
    expect(screen.getByText(/verificadas no navegador/)).toBeTruthy()
  })

  it('mostra identificações desconhecidas SEM bloquear a gravação', async () => {
    mocks.rpc.mockImplementation(async (nome) => nome === 'fn_consultar_contas_mapeadas'
      ? { total: 0, linhas: [] }
      : rpcPadrao(nome))
    renderizar()
    await selecionar()
    expect(screen.getByText(/Outras linhas \(1\)/)).toBeTruthy()
    expect(screen.getByText(/preservadas para classificacao manual/)).toBeTruthy()
    expect(screen.getByText('Confirmar importação').closest('button').disabled).toBe(false)
  })

  it('confirma, envia pelo Storage e chama as RPCs na ordem', async () => {
    renderizar()
    await selecionar()
    fireEvent.click(screen.getByText('Confirmar importação'))
    await waitFor(() => expect(mocks.rpc).toHaveBeenCalledWith(
      'fn_importar_extrato_web',
      expect.objectContaining({
        p_condominio_id: 'cond-A', p_fonte_id: 'fonte-1',
        p_competencia_id: 'comp-1', p_layout: 'extrato_v3',
      }),
    ))
    expect(mocks.upload).toHaveBeenCalledTimes(1)
  })

  it('aprova automaticamente so os mapeados e compila a competencia', async () => {
    renderizar()
    await selecionar()
    fireEvent.click(screen.getByText('Confirmar importação'))
    expect(await screen.findByText(/Importação concluída/)).toBeTruthy()
    const nomes = mocks.rpc.mock.calls.map(([nome]) => nome)
    expect(nomes.indexOf('fn_registrar_envio_documento')).toBeLessThan(nomes.indexOf('fn_importar_extrato_web'))
    expect(nomes.indexOf('fn_importar_extrato_web')).toBeLessThan(nomes.indexOf('fn_aprovar_staging'))
    expect(nomes.indexOf('fn_aprovar_staging')).toBeLessThan(nomes.indexOf('fn_compilar_competencia'))
    expect(mocks.rpc).toHaveBeenCalledWith('fn_aprovar_staging', expect.objectContaining({
      p_importacao_id: 'imp-1', p_staging_ids: ['staging-1'], p_decisoes: {},
    }))
    expect(mocks.rpc).toHaveBeenCalledWith('fn_compilar_competencia', { p_competencia_id: 'comp-1' })
  })

  it('usa a competencia devolvida pelo banco quando a lista da sessao esta vazia', async () => {
    mocks.competencias = []
    mocks.rpc.mockImplementation(async (nome) => nome === 'fn_registrar_envio_documento'
      ? { status: 'registrado', id: 'fonte-1', competencia_id: 'comp-nova' }
      : rpcPadrao(nome))
    renderizar()
    await selecionar()
    fireEvent.click(screen.getByText('Confirmar importação'))
    await waitFor(() => expect(mocks.rpc).toHaveBeenCalledWith(
      'fn_importar_extrato_web',
      expect.objectContaining({ p_competencia_id: 'comp-nova' }),
    ))
  })

  it('nao aprova nem compila quando nada foi reconhecido', async () => {
    mocks.rpc.mockImplementation(async (nome) => nome === 'fn_importar_extrato_web'
      ? { ...rpcPadrao(nome), staging_ids_mapeados: [], staging_ids_pendentes: ['staging-1'] }
      : rpcPadrao(nome))
    renderizar()
    await selecionar()
    fireEvent.click(screen.getByText('Confirmar importação'))
    expect(await screen.findByText(/aguardam classificação/)).toBeTruthy()
    const nomes = mocks.rpc.mock.calls.map(([nome]) => nome)
    expect(nomes).not.toContain('fn_aprovar_staging')
    expect(nomes).not.toContain('fn_compilar_competencia')
  })

  it('mostra a falha real e o ponto em que parou, sem fingir sucesso', async () => {
    mocks.rpc.mockImplementation(async (nome) => {
      if (nome === 'fn_importar_extrato_web') throw new Error('permissão negada')
      return rpcPadrao(nome)
    })
    renderizar()
    await selecionar()
    fireEvent.click(screen.getByText('Confirmar importação'))
    expect(await screen.findByText(/Falha ao gravar o staging da importação: permissão negada/)).toBeTruthy()
    expect(screen.queryByText(/Importação concluída/)).toBeNull()
  })

  it('exibe codigos nao mapeados devolvidos pela RPC', async () => {
    mocks.rpc.mockImplementation(async (nome) => {
      if (nome === 'fn_importar_extrato_web') {
        return { ...rpcPadrao(nome), codigos_nao_mapeados: ['9999'], staging_ids_mapeados: [], pendencias_mapeamento: 1 }
      }
      return rpcPadrao(nome)
    })
    renderizar()
    await selecionar()
    fireEvent.click(screen.getByText('Confirmar importação'))
    expect(await screen.findByText(/Códigos sem mapeamento preservados/)).toBeTruthy()
    expect(screen.getByText('9999')).toBeTruthy()
  })

  it('detecta reenvio do mesmo arquivo', async () => {
    mocks.rpc.mockImplementation(async (nome) => nome === 'fn_consultar_envio_documento'
      ? { status: 'duplicata' }
      : rpcPadrao(nome))
    renderizar()
    fireEvent.change(screen.getByLabelText('Arquivo de extrato'), {
      target: { files: [new File(['x'], 'extrato.xls')] },
    })
    expect(await screen.findByText(/já foi enviado neste condomínio/)).toBeTruthy()
    expect(mocks.upload).not.toHaveBeenCalled()
  })

  it('mostra erro vindo da RPC sem texto cru', async () => {
    mocks.rpc.mockImplementation(async (nome) => {
      if (nome === 'fn_consultar_contas_mapeadas') throw new Error('falha de permissão')
      return rpcPadrao(nome)
    })
    renderizar()
    fireEvent.change(screen.getByLabelText('Arquivo de extrato'), {
      target: { files: [new File(['x'], 'extrato.xls')] },
    })
    expect(await screen.findByRole('alert')).toBeTruthy()
  })

  it('valida o condomínio em toda chamada', async () => {
    renderizar()
    await selecionar()
    const chamadas = mocks.rpc.mock.calls.map(([nome, args]) => [nome, args?.p_condominio_id])
    expect(chamadas.every(([, cond]) => cond === 'cond-A')).toBe(true)
  })

  it('oculta a importação do leitor', () => {
    mocks.papeis = ['leitor']
    renderizar()
    expect(screen.getByText(/Somente o auditor pode importar/)).toBeTruthy()
  })

  it('não grava quando há divergência do RESUMO', async () => {
    mocks.ler.mockResolvedValue({ ...LIDO, divergencias: ['soma divergente'] })
    renderizar()
    await selecionar()
    expect(screen.getByText('Confirmar importação').closest('button').disabled).toBe(true)
    fireEvent.click(screen.getByText('Cancelar'))
    expect(mocks.upload).not.toHaveBeenCalled()
  })

  it('cancela antes da confirmação', async () => {
    renderizar()
    await selecionar()
    fireEvent.click(screen.getByText('Cancelar'))
    expect(screen.queryByText('Confirmar importação')).toBeNull()
  })

  it('aceita duas linhas idênticas como ocorrências distintas', () => {
    const lido = parsearLinhas([
      ['Conta Corrente'],
      ['Conta', 'Descrição Conta', 'Data', 'Histórico', 'Débito', 'Crédito'],
      ['1723', 'CX', '02/10/2026', 'IGUAL', 5, 0],
      ['1723', 'CX', '02/10/2026', 'IGUAL', 5, 0],
      ['RESUMO'], ['SALDO INICIAL', '', '', '', '', '0,00'],
      ['DÉBITO TOTAL', '', '', '', '', '10,00'],
      ['CRÉDITO TOTAL', '', '', '', '', '0,00'],
      ['SALDO FINAL', '', '', '', '', '-10,00'],
    ])
    expect(lido.linhas).toHaveLength(2)
  })
})
