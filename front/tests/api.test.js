import { describe, it, expect } from 'vitest'
import { mensagemDeErro } from '../src/lib/api.js'
import {
  SITUACAO_CONCILIACAO,
  SITUACAO_COMPETENCIA,
  SITUACAO_PENDENCIA,
} from '../src/lib/situacoes.js'

describe('erros da API — a mensagem traduz a recusa, sem vazar o erro cru', () => {
  it('traduz a recusa do auditor na conciliacao', () => {
    const m = mensagemDeErro({ code: '42501', message: 'somente auditor reconcilia' })
    expect(m).toMatch(/auditor/i)
    expect(m).not.toMatch(/somente auditor reconcilia/)
  })

  it('traduz a recusa da transicao de pendencia', () => {
    const m = mensagemDeErro({
      code: '42501',
      message: 'somente auditor transiciona pendencia',
    })
    expect(m).toMatch(/auditor/i)
  })

  it('traduz o acesso negado a condominio alheio', () => {
    const m = mensagemDeErro({
      code: '42501',
      message: 'sem acesso ao condominio 99999999-9999-9999-9999-999999999999',
    })
    expect(m).toMatch(/acesso/i)
    expect(m).not.toMatch(/99999999/)
  })

  it('403 e 404 recebem a MESMA mensagem (nao revela existencia)', () => {
    expect(mensagemDeErro({ code: '403' })).toBe(mensagemDeErro({ code: '404' }))
  })

  it('sessao expirada pede o login de novo', () => {
    expect(mensagemDeErro({ code: '401' })).toMatch(/sessao/i)
  })

  it('erro desconhecido vira frase generica', () => {
    const m = mensagemDeErro({ code: '500', message: 'detalhe interno do postgres' })
    expect(m).toBe('Nao foi possivel carregar os dados agora.')
    expect(m).not.toMatch(/postgres/i)
  })
})

describe('situacoes — a nomenclatura vem do backend', () => {
  it('cobre todos os status de conciliacao do enum', () => {
    for (const s of ['sem_fonte', 'conciliado', 'divergente', 'nao_aplicavel']) {
      expect(SITUACAO_CONCILIACAO[s]).toBeTruthy()
    }
  })

  it('cobre todos os status de fonte do enum', () => {
    for (const s of ['sem_fonte', 'importado', 'conciliado', 'fechado']) {
      expect(SITUACAO_COMPETENCIA[s]).toBeTruthy()
    }
  })

  it('cobre todos os status de pendencia do enum', () => {
    for (const s of ['aberta', 'em_analise', 'resolvida', 'ignorada']) {
      expect(SITUACAO_PENDENCIA[s]).toBeTruthy()
    }
  })

  it('"importado" NAO aparece como conciliado', () => {
    expect(SITUACAO_COMPETENCIA.importado.rotulo).not.toMatch(/^conciliado$/i)
    expect(SITUACAO_COMPETENCIA.importado.variante).toBe('provisorio')
  })
})
