/* E6.7.7 — promoção, aprovação, pendências e validação de competência na UI. */
import { describe, it, expect, vi, beforeEach } from 'vitest'
import { render, screen, fireEvent } from '@testing-library/react'

const mocks = vi.hoisted(() => ({
  papeis: ['auditor'],
  rpc: vi.fn(),
  upload: vi.fn(),
  processamentos: [],
  recarregar: vi.fn(),
}))

vi.mock('../src/context/SessaoContexto.jsx', () => ({
  useSessao: () => ({
    papeis: mocks.papeis,
    condominioAtivo: 'cond-A',
  }),
}))

vi.mock('../src/lib/supabaseClient.js', () => ({
  supabase: {
    auth: { getSession: async () => ({ data: { session: { access_token: 'token' } } }) },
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

vi.mock('../src/lib/leitorExtrato.js', () => ({
  lerArquivoExtrato: async () => ({ competencia: '2025-05' }),
}))

vi.mock('../src/hooks/useProcessamento.js', () => ({
  useProcessamento: () => ({
    itens: mocks.processamentos,
    erro: null,
    carregando: false,
    reprocessar: vi.fn(),
    recarregar: mocks.recarregar,
  }),
}))

import PainelEnvioDocumentos from '../src/components/envio/PainelEnvioDocumentos.jsx'
import {
  promoverProcessamento,
  aprovarStaging,
  rejeitarStaging,
  resumoPromocao,
  decisoesParaAprovacao,
  detalhesPromocao,
  itensPendentes,
} from '../src/lib/promocaoAprovacao.js'

const TIPOS = [
  { tipo: 'extrato', nome: 'Extrato da conta corrente', extensoes: ['xls', 'xlsx'], ordem: 10, pendencia_auditor: false },
]

const PROCESSADO = {
  id: 'proc-1', fonte_id: 'fonte-1', tipo_documento: 'extrato', status: 'processado_com_pendencias',
  registros_extraidos: 5, registros_reconhecidos: 1, registros_inferidos: 2,
  registros_ambiguis: 1, registros_desconhecidos: 1, pendencias_criadas: 2,
  parser_versao: '2026-12-01.1-b3', tentativa: 1, erro: null,
}

const PROMOCAO = {
  status: 'sucesso_com_pendencias', promovidos: 1, pendentes: 4, ja_existentes: 0,
  staging_ids: ['stg-1'], pendentes_ids: ['i2', 'i3', 'i4', 'i5'],
  importacao_id: 'imp-1', fingerprint: 'fp-1', execucao_id: 'exec-1', sucesso: true,
}

function configurarAmbienteSeguro() {
  Object.defineProperty(window, 'isSecureContext', { value: true, configurable: true })
  Object.defineProperty(window, 'crypto', {
    value: { subtle: { digest: async () => new Uint8Array(32).fill(7).buffer } },
    configurable: true,
  })
}

beforeEach(() => {
  configurarAmbienteSeguro()
  mocks.rpc.mockReset()
  mocks.rpc.mockImplementation(async (nome) => {
    if (nome === 'fn_listar_tipos_envio') return TIPOS
    if (nome === 'fn_registrar_importacao_processamento') return { status: 'ok', importacao_id: 'imp-1' }
    if (nome === 'fn_promover_processamento_staging') return PROMOCAO
    if (nome === 'fn_aprovar_staging') return [{
      lancamentos_criados: 1, lancamentos_atualizados: 0, duplicatas_criadas: 0,
      pendencias_criadas: 0, transferencias_criadas: 0,
    }]
    if (nome === 'fn_rejeitar_staging') return 1
    return {}
  })
  mocks.processamentos = [PROCESSADO]
  mocks.recarregar.mockReset()
})

describe('biblioteca de promoção e aprovação', () => {
  it('promove e registra a importação antes (idempotente)', async () => {
    const r = await promoverProcessamento('proc-1')
    expect(mocks.rpc).toHaveBeenCalledWith('fn_registrar_importacao_processamento', { p_processamento_id: 'proc-1' })
    expect(mocks.rpc).toHaveBeenCalledWith('fn_promover_processamento_staging', {
      p_processamento_id: 'proc-1', p_decisoes: {},
    })
    expect(r.sucesso).toBe(true)
    expect(r.pendentes).toBe(4)
  })

  it('não inventa sucesso quando a RPC devolve erro', async () => {
    mocks.rpc.mockImplementation(async (nome) => nome === 'fn_promover_processamento_staging'
      ? { status: 'erro' }
      : {})
    const r = await promoverProcessamento('proc-1')
    expect(r.sucesso).toBe(false)
  })

  it('aprova somente os ids recebidos e lê retorno em forma de tabela', async () => {
    const r = await aprovarStaging('imp-1', ['stg-1'])
    expect(mocks.rpc).toHaveBeenCalledWith('fn_aprovar_staging', {
      p_importacao_id: 'imp-1', p_staging_ids: ['stg-1'], p_decisoes: {},
    })
    expect(r.lancamentos_criados).toBe(1)
    expect(r.sucesso).toBe(true)
  })

  it('recusa aprovação sem ids e sem importação', async () => {
    await expect(aprovarStaging('imp-1', [])).rejects.toThrow(/nenhum item/)
    await expect(aprovarStaging(null, ['stg-1'])).rejects.toThrow(/importação/)
  })

  it('trata sem_itens_promoviveis como sem efeito, não como falha de comunicação', async () => {
    mocks.rpc.mockImplementation(async (nome) => nome === 'fn_promover_processamento_staging'
      ? { status: 'sem_itens_promoviveis', promovidos: 0 }
      : {})
    const r = await promoverProcessamento('proc-1')
    expect(r.sucesso).toBe(false)
    expect(r.semEfeito).toBe(true)
  })

  it('encaminha decisões humanas por item na promoção e na aprovação', async () => {
    const decisoes = { 'item-9': { v: 1, decisao: 'confirmar', justificativa: 'sintético' } }
    await promoverProcessamento('proc-1', decisoes)
    expect(mocks.rpc).toHaveBeenCalledWith('fn_promover_processamento_staging', {
      p_processamento_id: 'proc-1', p_decisoes: decisoes,
    })
    await aprovarStaging('imp-1', ['stg-1'], decisoesParaAprovacao(['stg-1']))
    expect(mocks.rpc).toHaveBeenCalledWith('fn_aprovar_staging', {
      p_importacao_id: 'imp-1', p_staging_ids: ['stg-1'], p_decisoes: { 'stg-1': 'aprovar' },
    })
  })

  it('rejeita staging explicitamente e exige motivo', async () => {
    const r = await rejeitarStaging('imp-1', ['stg-1'], 'codigo nao mapeado')
    expect(mocks.rpc).toHaveBeenCalledWith('fn_rejeitar_staging', {
      p_importacao_id: 'imp-1', p_staging_ids: ['stg-1'], p_motivo: 'codigo nao mapeado',
    })
    expect(r.sucesso).toBe(true)
    await expect(rejeitarStaging('imp-1', ['stg-1'], '')).rejects.toThrow(/motivo/)
    await expect(rejeitarStaging('imp-1', [], 'x')).rejects.toThrow(/selecione/)
  })

  it('não envia condomínio nas RPCs — o tenant é derivado pelo banco', async () => {
    await promoverProcessamento('proc-1')
    await aprovarStaging('imp-1', ['stg-1'])
    await rejeitarStaging('imp-1', ['stg-1'], 'sintetico')
    for (const [, argumentos] of mocks.rpc.mock.calls) {
      expect(argumentos).not.toHaveProperty('p_condominio_id')
    }
  })

  it('mostra itens já existentes sem contar como duplicação de lançamento', async () => {
    mocks.rpc.mockImplementation(async (nome) => nome === 'fn_promover_processamento_staging'
      ? { ...PROMOCAO, ja_existentes: 2, religados: 1, promovidos: 1, pendentes: 0 }
      : {})
    const r = await promoverProcessamento('proc-1')
    expect(resumoPromocao(r)).toMatch(/2 já existente\(s\)/)
    expect(resumoPromocao(r)).toMatch(/1 religado\(s\)/)
  })

  it('expõe avisos, erros, rastro e itens pendentes devolvidos pela RPC', () => {
    const retorno = {
      ...PROMOCAO,
      avisos: ['aviso sintetico'],
      erros_item: ['item sem fundo'],
    }
    expect(detalhesPromocao(retorno).map((d) => d.tipo)).toEqual(['aviso', 'erro', 'rastro', 'rastro'])
    expect(itensPendentes(retorno)).toEqual(['i2', 'i3', 'i4', 'i5'])
  })
})

describe('painel — promoção e aprovação na interface', () => {
  function renderizar() {
    return render(
      <PainelEnvioDocumentos aberto aoFechar={() => {}} mesInicial="2025-05" depoisDeEnvio={async () => {}} />,
    )
  }

  it('mostra contagens, itens que exigem decisão e promove/aprova com um clique cada', async () => {
    renderizar()
    expect(await screen.findByText(/Extração automática no backend/)).toBeTruthy()
    const avisoDecisao = await screen.findByText(/item\(ns\) exigem decisão humana/)
    expect(avisoDecisao.textContent).toMatch(/2 item\(ns\)/)
    const linha = (await screen.findByText(/extraídos:/)).closest('li')
    expect(linha.textContent).toMatch(/ambiguos:\s*1/)
    expect(linha.textContent).toMatch(/desconhecidos:\s*1/)

    fireEvent.click(screen.getByRole('button', { name: /Promover para staging/i }))
    expect(await screen.findByText(/1 promovido\(s\) \| 4 pendente\(s\)/)).toBeTruthy()
    expect(mocks.recarregar).toHaveBeenCalled()

    const botaoAprovar = screen.getByRole('button', { name: /Aprovar staging/i })
    fireEvent.click(botaoAprovar)
    expect(await screen.findByText(/1 lançamento\(s\) criado\(s\)/)).toBeTruthy()
    expect(screen.getByText(/compile a competência na aba Conciliação/i)).toBeTruthy()
    expect(mocks.rpc).toHaveBeenCalledWith('fn_aprovar_staging', {
      p_importacao_id: 'imp-1', p_staging_ids: ['stg-1'], p_decisoes: {},
    })
  })

  it('envia decisão humana explícita ao marcar um item de staging', async () => {
    renderizar()
    fireEvent.click(await screen.findByRole('button', { name: /Promover para staging/i }))
    await screen.findByText(/1 promovido\(s\) \| 4 pendente\(s\)/)
    const caixa = screen.getByRole('checkbox')
    fireEvent.click(caixa)
    fireEvent.click(screen.getByRole('button', { name: /Aprovar staging/i }))
    await screen.findByText(/1 lançamento\(s\) criado\(s\)/)
    expect(mocks.rpc).toHaveBeenCalledWith('fn_aprovar_staging', {
      p_importacao_id: 'imp-1', p_staging_ids: ['stg-1'], p_decisoes: { 'stg-1': 'aprovar' },
    })
  })

  it('rejeita itens selecionados com motivo registrado', async () => {
    renderizar()
    fireEvent.click(await screen.findByRole('button', { name: /Promover para staging/i }))
    await screen.findByText(/1 promovido\(s\) \| 4 pendente\(s\)/)
    const botaoRejeitar = screen.getByRole('button', { name: /Rejeitar selecionados/i })
    expect(botaoRejeitar.disabled).toBe(true)
    fireEvent.click(screen.getByRole('checkbox'))
    fireEvent.change(screen.getByRole('textbox', { name: /Motivo da rejeição/i }), {
      target: { value: 'codigo nao mapeado' },
    })
    expect(botaoRejeitar.disabled).toBe(false)
    fireEvent.click(botaoRejeitar)
    expect(await screen.findByText(/1 item\(ns\) rejeitado\(s\)/)).toBeTruthy()
    expect(mocks.rpc).toHaveBeenCalledWith('fn_rejeitar_staging', {
      p_importacao_id: 'imp-1', p_staging_ids: ['stg-1'], p_motivo: 'codigo nao mapeado',
    })
  })

  it('bloqueia arquivo com competência diferente da selecionada antes do envio', async () => {
    render(
      <PainelEnvioDocumentos aberto aoFechar={() => {}} mesInicial="2026-12" depoisDeEnvio={async () => {}} />,
    )
    const campo = (await screen.findByText('Extrato da conta corrente')).closest('.envio__campo')
    const input = campo.querySelector('input[type="file"]')
    fireEvent.change(input, {
      target: { files: [new File(['x'], 'extrato_2025-05.xlsx', {
        type: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      })] },
    })
    expect(await screen.findByText(/competência selecionada é 2026-12/)).toBeTruthy()
    expect(campo.textContent).not.toMatch(/calculando assinatura/i)
  })
})
