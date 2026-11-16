/* Testes do ENVIO DE DOCUMENTOS (ETAPA F2) — as partes puras e o painel. */
import { describe, it, expect, vi, beforeEach } from 'vitest'
import { render, screen, fireEvent, waitFor } from '@testing-library/react'

vi.mock('../src/context/SessaoContexto.jsx', () => ({
  useSessao: () => ({
    papeis: mocks.papeis,
    condominioAtivo: '11111111-1111-1111-1111-111111111111',
  }),
}))

vi.mock('../src/lib/supabaseClient.js', () => ({
  supabase: {
    auth: {
      getSession: async () => ({ data: { session: { access_token: 'token-de-teste' } } }),
    },
  },
  AMBIENTE_LOCAL: true,
}))

vi.mock('../src/lib/api.js', () => ({
  chamarRpc: (...args) => mocks.rpc(...args),
  mensagemDeErro: (e) => e?.message || 'erro',
  lerView: async () => [],
}))

vi.mock('../src/lib/uploadObjeto.js', () => ({
  enviarObjeto: (...args) => mocks.upload(...args),
  ErroUpload: class ErroUpload extends Error {},
}))

const mocks = vi.hoisted(() => ({
  papeis: ['auditor'],
  rpc: vi.fn(),
  upload: vi.fn(),
}))

import PainelEnvioDocumentos from '../src/components/envio/PainelEnvioDocumentos.jsx'
import {
  extensaoDoNome,
  formatarTamanho,
  montarCaminho,
  mesSeguinte,
  periodoPadrao,
  validarArquivo,
} from '../src/lib/envioDocumentos.js'

const TIPOS = [
  { tipo: 'extrato', nome: 'Extrato da conta corrente', extensoes: ['xls', 'xlsx'], ordem: 10, pendencia_auditor: false },
  { tipo: 'balancete', nome: 'Balancete mensal', extensoes: ['pdf'], ordem: 20, pendencia_auditor: false },
  { tipo: 'despesas_locais', nome: 'Conta de despesas locais', extensoes: ['pdf'], ordem: 30, pendencia_auditor: false },
  { tipo: 'extrato_aplicacao', nome: 'Extrato da conta de investimento', extensoes: ['pdf', 'xls', 'xlsx', 'csv'], ordem: 40, pendencia_auditor: true },
]

function configurarAmbienteSeguro() {
  Object.defineProperty(window, 'isSecureContext', { value: true, configurable: true })
  Object.defineProperty(window, 'crypto', {
    value: {
      subtle: {
        digest: async () => new Uint8Array(32).fill(7).buffer,
      },
    },
    configurable: true,
  })
}

function renderizar(props = {}) {
  return render(
    <PainelEnvioDocumentos
      aberto
      aoFechar={() => {}}
      mesInicial="2026-11"
      depoisDeEnvio={async () => {}}
      {...props}
    />,
  )
}

describe('envio — funcoes puras', () => {
  it('extensaoDoNome: minusculas, sem ponto', () => {
    expect(extensaoDoNome('Balancete.PDF')).toBe('pdf')
    expect(extensaoDoNome('sem-extensao')).toBe('')
    expect(extensaoDoNome('.pdf')).toBe('pdf') // ".pdf" e tratado como extension
    expect(extensaoDoNome('')).toBe('')
  })

  it('extensaoDoNome: tres niveis de nome', () => {
    expect(extensaoDoNome('pasta/balancete final.v1.pdf')).toBe('pdf')
  })

  it('montarCaminho: formato {condominio}/{AAAA-MM}/{tipo}/{sha256}.{ext}', () => {
    expect(montarCaminho('c1', '2026-11', 'balancete', 'abc123', 'pdf')).toBe(
      'c1/2026-11/balancete/abc123.pdf',
    )
  })

  it('mesSeguinte calcula o mes seguinte corretamente (incluindo virada de ano)', () => {
    expect(mesSeguinte('2026-11')).toBe('2026-12')
    expect(mesSeguinte('2026-12')).toBe('2027-01')
  })

  it('periodoPadrao devolve o mes seguinte ao ultimo com dados', () => {
    const evolucao = [
      { ano: 2026, mes: 8 },
      { ano: 2026, mes: 9 },
      { ano: 2026, mes: 11 },
    ]
    expect(periodoPadrao(evolucao)).toBe('2026-12')
    expect(periodoPadrao([])).toMatch(/^\d{4}-\d{2}$/)
  })

  it('validarArquivo aceita extensoes do tipo (csv no investimento)', () => {
    expect(
      validarArquivo({ nome: 'extrato.CSV', tamanho: 100 }, ['pdf', 'xls', 'xlsx', 'csv']),
    ).toBeNull()
    expect(validarArquivo({ nome: 'extrato.pdf', tamanho: 100 }, ['xls', 'xlsx'])).toMatchObject({
      codigo: 'extensao',
    })
  })

  it('validarArquivo rejeita arquivos acima de 20 MB e vazios', () => {
    expect(validarArquivo({ nome: 'x.pdf', tamanho: 21 * 1024 * 1024 }, ['pdf'])).toMatchObject({
      codigo: 'tamanho',
    })
    expect(validarArquivo({ nome: 'x.pdf', tamanho: 0 }, ['pdf'])).toMatchObject({
      codigo: 'vazio',
    })
  })

  it('formatarTamanho usa as unidades certas', () => {
    expect(formatarTamanho(900)).toBe('900 B')
    expect(formatarTamanho(2048)).toBe('2 KB')
    expect(formatarTamanho(5 * 1024 * 1024)).toBe('5.0 MB')
  })
})

describe('painel de envio — acesso e avisos', () => {
  beforeEach(() => {
    mocks.papeis = ['auditor']
    mocks.rpc.mockReset()
    mocks.upload.mockReset()
    configurarAmbienteSeguro()
  })

  it('sem crypto segura (HTTP), mostra a mensagem de conexao segura e NAO envia', async () => {
    Object.defineProperty(window, 'isSecureContext', { value: false, configurable: true })
    mocks.rpc.mockResolvedValue(TIPOS)
    renderizar()
    expect(
      await screen.findByText(/o envio exige conexão segura/i),
    ).toBeInTheDocument()
    expect(screen.queryByText('Balancete mensal')).not.toBeInTheDocument()
  })

  it('leitor nao pode enviar: painel fecha o envio e mostra aviso', async () => {
    mocks.papeis = ['leitor']
    mocks.rpc.mockResolvedValue(TIPOS)
    renderizar()
    expect(
      await screen.findByText(/apenas o auditor deste condomínio pode enviar documentos/i),
    ).toBeInTheDocument()
    expect(screen.queryByText('Balancete mensal')).not.toBeInTheDocument()
  })

  it('auditor ve os 4 campos de documento', async () => {
    mocks.rpc.mockResolvedValue(TIPOS)
    renderizar()
    expect(await screen.findByText('Extrato da conta corrente')).toBeInTheDocument()
    expect(screen.getByText('Balancete mensal')).toBeInTheDocument()
    expect(screen.getByText('Conta de despesas locais')).toBeInTheDocument()
    expect(screen.getByText('Extrato da conta de investimento')).toBeInTheDocument()
  })

  it('arquivo de extensao errada no campo mostra mensagem e nao seleciona', async () => {
    mocks.rpc.mockResolvedValue(TIPOS)
    renderizar()
    await screen.findByText('Balancete mensal')

    const campo = screen.getByText('Balancete mensal').closest('.envio__campo')
    const zona = campo.querySelector('.envio__zona')
    const input = zona.querySelector('input[type="file"]')
    const arquivo = new File(['conteudo'], 'balancete.docx', { type: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document' })
    fireEvent.change(input, { target: { files: [arquivo] } })

    expect(await screen.findByText(/formato não aceito para este documento/i)).toBeInTheDocument()
  })

  it('arquivo acima de 20 MB mostra a mensagem de limite', async () => {
    mocks.rpc.mockResolvedValue(TIPOS)
    renderizar()
    await screen.findByText('Balancete mensal')

    const campo = screen.getByText('Balancete mensal').closest('.envio__campo')
    const input = campo.querySelector('input[type="file"]')
    const arquivo = new File(['x'], 'balancete.pdf', { type: 'application/pdf' })
    Object.defineProperty(arquivo, 'size', { value: 21 * 1024 * 1024 })
    fireEvent.change(input, { target: { files: [arquivo] } })

    expect(await screen.findByText(/o arquivo excede o limite de 20 MB/i)).toBeInTheDocument()
  })
})

describe('painel de envio — o envio em si', () => {
  beforeEach(() => {
    mocks.papeis = ['auditor']
    mocks.rpc.mockReset()
    mocks.upload.mockReset()
    configurarAmbienteSeguro()
  })

  async function selecionarBalancete(nome = 'balancete.pdf', conteudo = 'pdf de teste') {
    const campo = screen.getByText('Balancete mensal').closest('.envio__campo')
    const input = campo.querySelector('input[type="file"]')
    const arquivo = new File([conteudo], nome, { type: 'application/pdf' })
    fireEvent.change(input, { target: { files: [arquivo] } })
    // espera o hash terminar: o texto de calculo some quando o campo fica PRONTO
    await screen.findByText(nome)
    await waitFor(() => expect(campo.textContent).not.toMatch(/calculando assinatura/i))
    return arquivo
  }

  it('sem arquivo: o clique NAO fica mudo — mostra aviso e continua na edicao', async () => {
    mocks.rpc.mockImplementation(async (nome) => {
      if (nome === 'fn_listar_tipos_envio') return TIPOS
      throw new Error(`rpc inesperada: ${nome}`)
    })

    renderizar()
    await screen.findByText('Balancete mensal')

    fireEvent.click(screen.getByRole('button', { name: /Enviar documentos/i }))

    expect(await screen.findByText(/escolha ao menos um arquivo/i)).toBeInTheDocument()
    // nao saiu da edicao: os campos continuam visiveis
    expect(screen.getByText('Balancete mensal')).toBeInTheDocument()
    expect(mocks.upload).not.toHaveBeenCalled()
  })

  it('trocar a competência limpa os arquivos anexados (nao manda o documento para o mes errado)', async () => {
    mocks.rpc.mockImplementation(async (nome) => {
      if (nome === 'fn_listar_tipos_envio') return TIPOS
      if (nome === 'fn_consultar_envio_documento') return { status: 'nao_enviado' }
      throw new Error(`rpc inesperada: ${nome}`)
    })

    renderizar()
    await screen.findByText('Balancete mensal')
    await selecionarBalancete()

    // troca o mes
    const select = screen.getByLabelText('Competência')
    fireEvent.change(select, { target: { value: '2025-06' } })
    expect(select).toHaveValue('2025-06')

    // a nota explica a regra
    expect(screen.getByText(/trocar o mês limpa a seleção/i)).toBeInTheDocument()

    // o arquivo saiu: clicar em Enviar mostra o aviso, e a RPC de registrar
    // NUNCA e chamada (o arquivo nao iria para o mes novo)
    fireEvent.click(screen.getByRole('button', { name: /Enviar documentos/i }))
    expect(await screen.findByText(/escolha ao menos um arquivo/i)).toBeInTheDocument()
    expect(mocks.upload).not.toHaveBeenCalled()
    expect(mocks.rpc.mock.calls.some((c) => c[0] === 'fn_registrar_envio_documento')).toBe(false)
  })

  it('fluxo feliz: consulta nao_enviado, sobe e registra; resumo mostra "aguardando importação (versão 1)"', async () => {
    mocks.rpc.mockImplementation(async (nome) => {
      if (nome === 'fn_listar_tipos_envio') return TIPOS
      if (nome === 'fn_consultar_envio_documento') return { status: 'nao_enviado' }
      if (nome === 'fn_registrar_envio_documento') {
        return { status: 'registrado', id: 'fonte-1', versao: 1, competencia_id: 'c-1', enviado_em: '2026-11-15T00:00:00Z' }
      }
      throw new Error(`rpc inesperada: ${nome}`)
    })
    mocks.upload.mockResolvedValue({ status: 200, jaExiste: false })

    renderizar()
    await screen.findByText('Balancete mensal')
    await selecionarBalancete()

    fireEvent.click(screen.getByRole('button', { name: /Enviar documentos/i }))

    await waitFor(() => expect(mocks.upload).toHaveBeenCalledTimes(1))
    expect(screen.getAllByText(/recebido — aguardando importação \(versão 1\)/i).length).toBeGreaterThan(0)
    const registro = mocks.rpc.mock.calls.find((c) => c[0] === 'fn_registrar_envio_documento')
    expect(registro[1]).toMatchObject({
      p_tipo: 'balancete',
      p_nome_original: 'balancete.pdf',
      p_competencia_ano: 2026,
      p_competencia_mes: 11,
    })
  })

  it('duplicata: avisa "já enviado" e NAO sobe o arquivo', async () => {
    mocks.rpc.mockImplementation(async (nome) => {
      if (nome === 'fn_listar_tipos_envio') return TIPOS
      if (nome === 'fn_consultar_envio_documento') {
        return { status: 'duplicata', enviado_em: '2026-11-10T00:00:00Z', situacao: 'recebido' }
      }
      throw new Error(`rpc inesperada: ${nome}`)
    })

    renderizar()
    await screen.findByText('Balancete mensal')
    await selecionarBalancete()

    fireEvent.click(screen.getByRole('button', { name: /Enviar documentos/i }))

    await waitFor(() =>
      expect(screen.getAllByText(/já enviado em 10\/11\/2026/i).length).toBeGreaterThan(0),
    )
    expect(mocks.upload).not.toHaveBeenCalled()
    expect(mocks.rpc.mock.calls.some((c) => c[0] === 'fn_registrar_envio_documento')).toBe(false)
  })

  it('outro arquivo no mesmo campo: antes de subir, pede confirmacao de versao 2', async () => {
    mocks.rpc.mockImplementation(async (nome) => {
      if (nome === 'fn_listar_tipos_envio') return TIPOS
      if (nome === 'fn_consultar_envio_documento') {
        return { status: 'versao_n', versoes: 1, proxima_versao: 2 }
      }
      if (nome === 'fn_registrar_envio_documento') {
        return { status: 'registrado', id: 'fonte-2', versao: 2, reprocessado: false }
      }
      throw new Error(`rpc inesperada: ${nome}`)
    })
    mocks.upload.mockResolvedValue({ status: 200, jaExiste: false })

    renderizar()
    await screen.findByText('Balancete mensal')
    await selecionarBalancete('outro.pdf')

    fireEvent.click(screen.getByRole('button', { name: /Enviar documentos/i }))
    // a confirmacao aparece ANTES do upload
    expect(await screen.findByText(/Aceitar a versão 2|Será enviado como nova versão/i)).toBeInTheDocument()
    expect(mocks.upload).not.toHaveBeenCalled()

    fireEvent.click(screen.getByRole('button', { name: /Enviar mesmo assim/i }))
    await waitFor(() => expect(mocks.upload).toHaveBeenCalledTimes(1))
    expect(screen.getAllByText(/versão 2/i).length).toBeGreaterThan(0)
    // e o clique em Cancelar NAO envia
  })

  it('o envio de UM arquivo falha e o OUTRO segue (falha isolada)', async () => {
    mocks.rpc.mockImplementation(async (nome, args) => {
      if (nome === 'fn_listar_tipos_envio') return TIPOS
      if (nome === 'fn_consultar_envio_documento') return { status: 'nao_enviado' }
      if (nome === 'fn_registrar_envio_documento') {
        if (args.p_tipo === 'balancete') return { status: 'registrado', id: 'f-b', versao: 1 }
        return { status: 'registrado', id: 'f-d', versao: 1 }
      }
      throw new Error(`rpc inesperada: ${nome}`)
    })
    mocks.upload.mockImplementation(async ({ caminho }) => {
      if (caminho.includes('/despesas_locais/')) {
        throw new Error('não foi possível enviar o arquivo agora. Tente novamente.')
      }
      return { status: 200, jaExiste: false }
    })

    renderizar()
    await screen.findByText('Balancete mensal')
    await selecionarBalancete('balancete.pdf')
    const campoD = screen.getByText('Conta de despesas locais').closest('.envio__campo')
    const inputD = campoD.querySelector('input[type="file"]')
    fireEvent.change(inputD, { target: { files: [new File(['x'], 'despesas.pdf', { type: 'application/pdf' })] } })
    // espera o hash do campo terminar (a assinatura some)
    await waitFor(() => expect(campoD.textContent).not.toMatch(/calculando assinatura/i))

    fireEvent.click(screen.getByRole('button', { name: /Enviar documentos/i }))

    expect(await screen.findByText(/Resultado do envio/i)).toBeInTheDocument()
    expect(screen.getAllByText(/não foi possível enviar/i).length).toBeGreaterThan(0)
    expect(screen.getAllByText(/recebido — aguardando importação \(versão 1\)/i).length).toBeGreaterThan(0)
  })

  it('recusado antes: reenviar volta como registrado (reprocessado)', async () => {
    mocks.rpc.mockImplementation(async (nome) => {
      if (nome === 'fn_listar_tipos_envio') return TIPOS
      if (nome === 'fn_consultar_envio_documento') {
        return { status: 'duplicata', enviado_em: '2026-11-01T00:00:00Z', situacao: 'recusado' }
      }
      if (nome === 'fn_registrar_envio_documento') {
        return { status: 'registrado', id: 'fonte-r', versao: 1, reprocessado: true }
      }
      throw new Error(`rpc inesperada: ${nome}`)
    })
    mocks.upload.mockResolvedValue({ status: 200, jaExiste: true })

    renderizar()
    await screen.findByText('Balancete mensal')
    await selecionarBalancete('reenviado.pdf')

    fireEvent.click(screen.getByRole('button', { name: /Enviar documentos/i }))

    await waitFor(() =>
      expect(screen.getAllByText(/reenviado — voltou para a fila de importação/i).length).toBeGreaterThan(0),
    )
    expect(mocks.upload).toHaveBeenCalledTimes(1)
  })
})

describe('painel de envio — erros da RPC', () => {
  beforeEach(() => {
    mocks.papeis = ['auditor']
    mocks.rpc.mockReset()
    mocks.upload.mockReset()
    configurarAmbienteSeguro()
  })

  it('erro na listagem: mostra EstadoErro com nova tentativa', async () => {
    mocks.rpc.mockRejectedValue(new Error('boom'))
    renderizar()
    expect(await screen.findByText(/boom/i)).toBeInTheDocument()
    expect(screen.getByRole('button', { name: /try|tentar/i })).toBeInTheDocument()
  })
})
