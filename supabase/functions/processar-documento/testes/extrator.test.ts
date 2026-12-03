/* ============================================================================
   TESTES DO EXTRATOR CANONICO (E6.7.2-B3)

   Fixtures SINTETICAS e, somente nos testes 23/26, a copia canonica real de
   2025-05 em modo de leitura (nenhum valor e impresso). Executar com Node 24:
     node --test supabase/functions/processar-documento/testes/extrator.test.ts
   ============================================================================ */

import test from 'node:test'
import assert from 'node:assert/strict'
import { existsSync, readFileSync } from 'node:fs'
import path from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

import {
  extrairDocumento,
  itensComplementares,
  itensPromoviveis,
  type EntradaExtracao,
} from '../orquestrador.ts'
import type { ReferenciasExtracao } from '../contrato.ts'
import { normalizar } from '../util.ts'

const REFS: ReferenciasExtracao = {
  contas: [
    { id: 'c1', codigo: '1001', descricao_origem: 'CONDOMINIOS', fundo_id: 'f1', rubrica_id: 'r1', ativo: true },
    { id: 'c2', codigo: '1002', descricao_origem: 'AGUA', fundo_id: 'f1', rubrica_id: 'r2', ativo: true },
  ],
  fundos: [
    { id: 'f1', codigo: '1', nome: 'CONTA CONDOMINIO', natureza: 'principal', ativo: true },
    { id: 'f2', codigo: '3', nome: 'FUNDO DE RESERVA', natureza: 'reserva', ativo: true },
    { id: 'fa', codigo: 'APL', nome: 'APLICACAO FINANCEIRA', natureza: 'aplicacao_financeira', ativo: true },
  ],
  rubricas: [
    { id: 'r1', codigo: '1', nome: 'TAXA CONDOMINIAL', natureza: 'receita', fundo_padrao: 'f1', ativo: true },
    { id: 'r2', codigo: '2', nome: 'CONSUMO DE AGUA', natureza: 'receita', fundo_padrao: 'f1', ativo: true },
    { id: 'r3', codigo: '3', nome: 'DESPESAS COM PESSOAL', natureza: 'despesa', fundo_padrao: 'f1', ativo: true },
  ],
  aliases: [
    { rubrica_id: 'r3', fonte: 'balancete', alias: 'DESPESAS COM PESSOAL', contexto: null, ativo: true },
    { rubrica_id: 'r1', fonte: 'balancete', alias: 'TAXA CONDOMINIAL', contexto: null, ativo: true },
  ],
  aplicacaoPadraoId: 'fa',
}

function refsSemAplicacao(): ReferenciasExtracao {
  return {
    ...REFS,
    fundos: REFS.fundos.filter((f) => f.natureza !== 'aplicacao_financeira'),
    aplicacaoPadraoId: null,
  }
}

const EXTRATO: unknown[][] = [
  ['Periodo', 'de:', '01/10/2026', 'ate', '31/10/2026'],
  ['CONTA', 'DATA', 'HISTORICO', 'DEBITO', 'CREDITO'],
  ['1001 - CONDOMINIOS EM ATRASO', '05/10/2026', 'RC.UN.000012', 100, 0],
  ['9999 - CONSUMO DE AGUA', '10/10/2026', 'CB.00000015', 0, 50],
  ['RESUMO'],
  ['SALDO INICIAL', null, null, null, 1000],
  ['DEBITO TOTAL', null, null, null, 100],
  ['CREDITO TOTAL', null, null, null, 50],
  ['SALDO FINAL', null, null, null, 950],
]

const BALANCETE = [
  'BALANCETE MENSAL',
  'Periodo 01/10/2026 ate 31/10/2026',
  'COMPOSICAO DE ARRECADACAO',
  'TAXA CONDOMINIAL 10.000,00',
  'TOTAL 10.000,00',
  'COMPOSICAO DAS RECEITAS ORDINARIAS',
  'TAXA CONDOMINIAL 10.000,00',
  'COMPOSICAO DAS DESPESAS ORDINARIAS',
  'DESPESAS COM PESSOAL 4.000,00',
  'RESUMO FINANCEIRO',
  'DESCRICAO SALDO ANT. CREDITOS DEBITOS SALDO',
  'CONTA CONDOMINIO 1.000,00 10.000,00 -4.000,00 7.000,00',
  'SALDO FINAL 1.000,00 10.000,00 -4.000,00 7.000,00',
  'SALDO CAIXA LOCAL EM 31/10/2026 500,00',
]

const CAIXA = [
  'Periodo de: 01/10/2026 ate 31/10/2026',
  'SALDO ANTERIOR 1.000,00',
  '05/10/2026 REMESSA SINDICO 500,00',
  '10/10/2026 PAGAMENTO NF 200,00',
  'SALDO DA CONTA DESPESAS LOCAIS 1.300,00',
]

const APLICACAO = [
  'EXTRATO DA CONTA INVESTIMENTO',
  'Periodo de 01/10/2026 a 31/10/2026',
  'SUMARIO - DISTRIBUICAO',
  'CONTA CORRENTE 1.000,00 1.000,00 1.000,00 1.000,00',
  'FUNDOS DE INVESTIMENTO 5.000,00 5.000,00 5.100,00 5.100,00',
  'TOTAL 6.000,00 6.000,00 6.100,00 6.100,00',
  'CONTA CORRENTE - MOVIMENTACAO',
  '01/10/2026 SALDO ANTERIOR 1.000,00',
  '05/10/2026 APLICACAO FUNDO -500,00 500,00',
  '10/10/2026 RESGATE FUNDO 500,00 1.000,00',
  'TOTAL DE',
  '500,00',
  'CREDITOS',
  'TOTAL DE',
  '-500,00',
  'DEBITOS',
  'TOTAL EM FUNDOS 5.050,00 50,00 5.100,00 100,00',
]

function entrada(over: Partial<EntradaExtracao>): EntradaExtracao {
  return {
    tipoDocumento: 'extrato',
    extensao: 'xlsx',
    nomeArquivo: 'sintetico.xlsx',
    competenciaEsperada: '2026-10',
    referencias: REFS,
    ...over,
  }
}

async function extrairExtrato(matriz: unknown[][] = EXTRATO, competencia = '2026-10') {
  return extrairDocumento(entrada({ planilha: matriz, competenciaEsperada: competencia }))
}

async function extrairBalancete(linhas: string[] = BALANCETE) {
  return extrairDocumento(entrada({
    tipoDocumento: 'balancete',
    extensao: 'pdf',
    nomeArquivo: 'balancete.pdf',
    linhasPdf: linhas,
    paginaDeLinha: linhas.map((_, i) => Math.floor(i / 5) + 1),
  }))
}

async function extrairCaixa(linhas: string[] = CAIXA) {
  return extrairDocumento(entrada({
    tipoDocumento: 'despesas_locais',
    extensao: 'pdf',
    nomeArquivo: 'caixa.pdf',
    linhasPdf: linhas,
    paginaDeLinha: linhas.map(() => 1),
  }))
}

async function extrairAplicacao(linhas: string[] = APLICACAO, referencias = REFS) {
  return extrairDocumento(entrada({
    tipoDocumento: 'extrato_aplicacao',
    extensao: 'pdf',
    nomeArquivo: 'btg.pdf',
    linhasPdf: linhas,
    paginaDeLinha: linhas.map(() => 1),
    referencias,
  }))
}

// ── 1. Extrato isolado ──────────────────────────────────────────────────────
test('01 extrato isolado produz kind=lancamento', async () => {
  const r = await extrairExtrato()
  assert.equal(r.valido, true)
  assert.equal(r.tipoDetectado, 'extrato')
  assert.equal(r.competencia, '2026-10')
  assert.equal(r.itens.length, 2)
  assert.ok(r.itens.every((i) => i.kind === 'lancamento'))
  assert.equal(r.itens[0].classificacao, 'reconhecido')
  assert.equal(r.itens[0].fundo_sugerido_id, 'f1')
  assert.equal(r.itens[1].classificacao, 'desconhecido')
  assert.ok(r.itens.every((i) => i.chave_natural && i.chave_natural.length === 64))
})

// ── 2. Extrato com balancete ────────────────────────────────────────────────
test('02 extrato + balancete: tipos diferentes no mesmo lote', async () => {
  const e = await extrairExtrato()
  const b = await extrairBalancete()
  const itens = [...e.itens, ...b.itens]
  assert.ok(itens.some((i) => i.kind === 'lancamento'))
  assert.ok(itens.some((i) => i.kind === 'serie'))
  assert.ok(itens.some((i) => i.kind === 'composicao'))
})

// ── 3. Todos os documentos juntos ───────────────────────────────────────────
test('03 extrato + balancete + caixa + aplicacao', async () => {
  const e = await extrairExtrato()
  const b = await extrairBalancete()
  const c = await extrairCaixa()
  const a = await extrairAplicacao()
  const kinds = new Set([...e.itens, ...b.itens, ...c.itens, ...a.itens].map((i) => i.kind))
  assert.deepEqual([...kinds].sort(), ['aplicacao', 'caixa', 'composicao', 'lancamento', 'serie'])
})

// ── 4. Ausencia de BTG nao bloqueia ─────────────────────────────────────────
test('04 ausencia de BTG nao bloqueia extrato/balancete/caixa', async () => {
  const e = await extrairExtrato()
  const b = await extrairBalancete()
  const c = await extrairCaixa()
  assert.equal(e.valido, true)
  assert.equal(b.valido, true)
  assert.equal(c.valido, true)
  assert.ok(![...e.itens, ...b.itens, ...c.itens].some((i) => i.kind === 'aplicacao'))
})

// ── 5. Dados incompletos: nunca zero ────────────────────────────────────────
test('05 dados incompletos ficam nulos e geram pendencia', async () => {
  const matriz = EXTRATO.map((l) => [...l])
  matriz[2] = ['1001 - CONDOMINIOS EM ATRASO', '05/10/2026', 'RC.UN.000012', 0, 0]
  const r = await extrairExtrato(matriz)
  const item = r.itens.find((i) => normalizar(i.texto_origem).includes('1001'))
  assert.ok(item)
  assert.equal(item!.dados.valor, undefined)
  assert.ok(item!.problemas.includes('valor_ausente'))
  assert.ok(r.pendencias.some((p) => p.codigo === 'dados_insuficientes'))
})

// ── 6. Documento invalido ───────────────────────────────────────────────────
test('06 documento invalido nao produz item', async () => {
  const r = await extrairExtrato([['nada'], ['aqui']])
  assert.equal(r.valido, false)
  assert.equal(r.itens.length, 0)
  assert.ok(r.erro?.includes('cabecalho_extrato'))
  assert.equal(r.pendencias[0].codigo, 'documento_invalido')
})

// ── 7. Competencia divergente ───────────────────────────────────────────────
test('07 competencia divergente gera pendencia sem bloquear', async () => {
  const r = await extrairExtrato(EXTRATO, '2026-11')
  assert.equal(r.valido, true)
  assert.equal(r.itens.length, 2)
  assert.ok(r.pendencias.some((p) => p.codigo === 'competencia_divergente'))
})

// ── 8. Duplicidade real ─────────────────────────────────────────────────────
test('08 linhas identicas geram ocorrencias distintas', async () => {
  const matriz = EXTRATO.map((l) => [...l])
  matriz.splice(4, 0, ['1001 - CONDOMINIOS EM ATRASO', '05/10/2026', 'RC.UN.000012', 100, 0])
  const r = await extrairExtrato(matriz)
  const iguais = r.itens.filter((i) => i.kind === 'lancamento' && i.codigo_conta === '1001')
  assert.equal(iguais.length, 2)
  assert.equal(iguais[0].tupla_semantica, iguais[1].tupla_semantica)
  assert.notEqual(iguais[0].chave_natural, iguais[1].chave_natural)
})

// ── 9. Reprocessamento deterministico ───────────────────────────────────────
test('09 reprocessar o mesmo conteudo gera as mesmas chaves', async () => {
  const a = await extrairExtrato()
  const b = await extrairExtrato()
  assert.deepEqual(
    a.itens.map((i) => i.chave_natural),
    b.itens.map((i) => i.chave_natural),
  )
})

// ── 10. Extracao parcial ────────────────────────────────────────────────────
test('10 balancete sem resumo financeiro e extracao parcial', async () => {
  const linhas = BALANCETE.filter((l) => !l.startsWith('DESCRICAO') && !l.startsWith('CONTA CONDOMINIO') && !l.startsWith('SALDO FINAL'))
  const r = await extrairBalancete(linhas)
  assert.equal(r.valido, true)
  assert.equal(r.limitacoes, true)
  assert.ok(r.itens.every((i) => i.kind === 'composicao'))
  assert.ok(r.pendencias.some((p) => p.codigo === 'extracao_parcial'))
})

// ── 11. Ambiguidade ─────────────────────────────────────────────────────────
test('11 debito e credito simultaneos viram ambiguo', async () => {
  const matriz = EXTRATO.map((l) => [...l])
  matriz[2] = ['1001 - CONDOMINIOS EM ATRASO', '05/10/2026', 'RC.UN.000012', 100, 50]
  const r = await extrairExtrato(matriz)
  const item = r.itens.find((i) => normalizar(i.texto_origem).includes('1001'))
  assert.equal(item!.classificacao, 'ambiguo')
  assert.ok(item!.problemas.includes('debito_e_credito_simultaneos'))
  assert.ok(r.pendencias.some((p) => p.codigo === 'item_ambiguo'))
})

// ── 12. Classificacao original preservada ───────────────────────────────────
test('12 classificacao original reconhecido/desconhecido preservada', async () => {
  const r = await extrairExtrato()
  assert.equal(r.itens[0].classificacao, 'reconhecido')
  assert.equal(r.itens[1].classificacao, 'desconhecido')
  assert.equal(r.itens[0].dados.rastreabilidade.classificacao_original, 'reconhecido')
})

// ── 13. Rastreabilidade ─────────────────────────────────────────────────────
test('13 cada item tem linha, pagina/secao e texto de origem', async () => {
  const b = await extrairBalancete()
  for (const item of b.itens) {
    assert.ok(item.linha_origem && item.linha_origem > 0)
    assert.ok(item.pagina && item.pagina > 0)
    assert.ok(item.secao)
    assert.ok(item.texto_origem)
    assert.ok(item.justificativa)
    assert.ok(item.dados.rastreabilidade)
  }
})

// ── 14. Separacao lancamento x complementares ───────────────────────────────
test('14 somente kind=lancamento e promovivel', async () => {
  const b = await extrairBalancete()
  assert.equal(itensPromoviveis(b).length, 0)
  assert.equal(itensComplementares(b).length, b.itens.length)
  const e = await extrairExtrato()
  assert.equal(itensPromoviveis(e).length, 2)
  assert.equal(itensComplementares(e).length, 0)
})

// ── 15. Campos canonicos exigidos pela compilacao ───────────────────────────
test('15 contrato de campos compativel com fn_compilar_competencia', async () => {
  const serie = (await extrairBalancete()).itens.find((i) => i.kind === 'serie')!
  assert.equal(typeof serie.dados.rubrica_alias, 'string')
  assert.equal(typeof serie.dados.saldo, 'number')
  assert.equal(typeof serie.dados.saldo_anterior, 'number')
  assert.equal(typeof serie.dados.creditos, 'number')
  assert.equal(typeof serie.dados.debitos, 'number')

  const composicao = (await extrairBalancete()).itens.find((i) => i.kind === 'composicao')!
  assert.ok(['arrecadacao', 'receitas_ordinarias', 'despesas_ordinarias'].includes(String(composicao.dados.secao)))
  assert.ok(['credito', 'debito'].includes(String(composicao.dados.natureza)))

  const caixa = (await extrairCaixa()).itens[0]
  for (const campo of ['saldo_anterior', 'creditos_remessas', 'debitos_despesas', 'saldo_final']) {
    assert.equal(typeof caixa.dados[campo], 'number')
  }

  const aplicacao = (await extrairAplicacao()).itens[0]
  assert.equal(aplicacao.dados.aplicacao_id, 'fa')
  assert.equal(typeof aplicacao.dados.saldo_anterior, 'number')
  assert.equal(typeof aplicacao.dados.saldo_final, 'number')
})

// ── 16. Ausencia de dupla contagem ──────────────────────────────────────────
test('16 documentos complementares nao geram lancamentos', async () => {
  const b = await extrairBalancete()
  const c = await extrairCaixa()
  const a = await extrairAplicacao()
  assert.equal([...b.itens, ...c.itens, ...a.itens].filter((i) => i.kind === 'lancamento').length, 0)
})

// ── 17. Falha nao deixa item parcial ────────────────────────────────────────
test('17 falha de leitura devolve zero itens (rollback logico)', async () => {
  const r = await extrairDocumento(entrada({
    planilha: undefined,
    linhasPdf: undefined,
  }))
  assert.equal(r.valido, false)
  assert.equal(r.itens.length, 0)
})

// ── 18. Caixa com equacao invalida ──────────────────────────────────────────
test('18 caixa que nao fecha gera equacao_invalida', async () => {
  const linhas = CAIXA.map((l) => l)
  linhas[3] = 'SALDO DA CONTA DESPESAS LOCAIS 1.999,00'
  const r = await extrairCaixa(linhas)
  const item = r.itens[0]
  assert.ok(item.problemas.includes('equacao_invalida'))
  assert.ok(r.pendencias.some((p) => p.codigo === 'equacao_invalida'))
})

// ── 19. Aplicacao sem fundo de destino ──────────────────────────────────────
test('19 aplicacao sem fundo nao inventa aplicacao_id e fica fora da compilacao', async () => {
  const r = await extrairAplicacao(APLICACAO, refsSemAplicacao())
  assert.equal(r.valido, true)
  assert.equal(r.itens.length, 0)
  assert.ok(r.pendencias.some((p) => p.codigo === 'aplicacao_sem_fundo'))
  assert.ok(r.pendencias.some((p) => p.codigo === 'item_nao_compilavel'))
})

// ── 20. Balancete: SALDO FINAL nao vira serie ───────────────────────────────
test('20 SALDO FINAL do balancete e declarado, nao vira serie', async () => {
  const r = await extrairBalancete()
  const series = r.itens.filter((i) => i.kind === 'serie')
  assert.equal(series.length, 1)
  assert.equal(series[0].dados.rubrica_alias, 'CONTA CONDOMINIO')
  assert.equal(r.declarado.saldo_final_balancete, 7000)
  assert.equal(r.declarado.saldo_caixa_local, 500)
})

// ── 21. Aplicacao: separacao de aportes/resgates/rendimentos ────────────────
test('21 aplicacao separa aportes, resgates e rendimentos', async () => {
  const r = await extrairAplicacao()
  const d = r.itens[0].dados
  assert.equal(d.saldo_anterior, 6000)
  assert.equal(d.aportes, 0)
  assert.equal(d.resgates, 0)
  assert.equal(d.rendimentos, 100)
  assert.equal(d.saldo_final, 6100)
})

// ── 22. Tipo desconhecido e detectado pelo conteudo ─────────────────────────
test('22 tipo declarado desconhecido e detectado pelo conteudo', async () => {
  const r = await extrairDocumento(entrada({
    tipoDocumento: 'outro',
    extensao: 'pdf',
    linhasPdf: BALANCETE,
  }))
  assert.equal(r.tipoDetectado, 'balancete')
  assert.ok(r.itens.length > 0)
})

// ── Fixture canonica real (somente leitura) ─────────────────────────────────
const RAIZ = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../../..')
const CANONICO = path.join(RAIZ, 'dados_trabalho/documentos/2025-05/extrato_2025-05.xls')

async function matrizDoCanonico(): Promise<unknown[][]> {
  const xlsx = await import(
    pathToFileURL(path.join(RAIZ, 'front/node_modules/xlsx/xlsx.mjs')).href
  )
  const workbook = xlsx.read(readFileSync(CANONICO), { type: 'buffer' })
  const planilha = workbook.Sheets[workbook.SheetNames[0]]
  return xlsx.utils.sheet_to_json(planilha, {
    header: 1, raw: true, defval: '',
  }) as unknown[][]
}

// ── 23. v3 real com codigo puro e coluna de descricao ────────────────────────
test('23 extrato_v3 com codigo puro e descricao e aceito (fixture canonica)', async (t) => {
  if (!existsSync(CANONICO)) {
    t.skip('fixture canonica de 2025-05 ausente')
    return
  }
  const r = await extrairDocumento(entrada({
    tipoDocumento: 'extrato',
    extensao: 'xls',
    nomeArquivo: 'extrato_2025-05.xls',
    planilha: await matrizDoCanonico(),
    competenciaEsperada: '2025-05',
  }))
  assert.equal(r.valido, true)
  assert.equal(r.erro, null)
  assert.equal(r.competencia, '2025-05')
  assert.equal(r.itens.length, 575)
  assert.ok(r.itens.some((i) => i.classificacao === 'reconhecido'))
  assert.ok(r.itens.some((i) => i.classificacao === 'desconhecido'))
  assert.ok(!r.pendencias.some((p) => p.codigo === 'divergencia_resumo_extrato'))
})

// ── 24. v1 verdadeiro continua recusado ─────────────────────────────────────
test('24 extrato_v1 de cinco colunas sem descricao continua recusado', async () => {
  const v1: unknown[][] = [
    ['Periodo', 'de', '01/05/2025', 'ate', '31/05/2025'],
    ['CONTA', 'DATA', 'HISTORICO', 'DEBITO', 'CREDITO'],
    ['1001', '05/05/2025', 'RC.UN.000012', 100, 0],
    ['9000', '10/05/2025', 'CB.00000015', 0, 50],
    ['RESUMO'],
    ['SALDO INICIAL', null, null, null, 1000],
    ['DEBITO TOTAL', null, null, null, 100],
    ['CREDITO TOTAL', null, null, null, 50],
    ['SALDO FINAL', null, null, null, 950],
  ]
  const r = await extrairDocumento(entrada({ planilha: v1, competenciaEsperada: '2025-05' }))
  assert.equal(r.valido, false)
  assert.match(String(r.erro), /layout_extrato_v1_fora_de_escopo/)
  assert.equal(r.itens.length, 0)
})

// ── 25. v2 continua funcionando ─────────────────────────────────────────────
test('25 extrato_v2 com codigo e descricao colados continua aceito', async () => {
  const r = await extrairExtrato()
  assert.equal(r.valido, true)
  assert.equal(r.itens[0].codigo_conta, '1001')
  assert.equal(r.itens[0].descricao_origem, 'CONDOMINIOS EM ATRASO')
})

// ── 26. Descricoes e historicos originais preservados ───────────────────────
test('26 descricao e historico originais sao preservados (fixture canonica)', async (t) => {
  if (!existsSync(CANONICO)) {
    t.skip('fixture canonica de 2025-05 ausente')
    return
  }
  const matriz = await matrizDoCanonico()
  const r = await extrairDocumento(entrada({
    tipoDocumento: 'extrato',
    extensao: 'xls',
    nomeArquivo: 'extrato_2025-05.xls',
    planilha: matriz,
    competenciaEsperada: '2025-05',
  }))
  const primeiro = r.itens.find((i) => i.linha_origem === 4)
  assert.ok(primeiro)
  assert.equal(primeiro.descricao_origem, String(matriz[3][1]))
  assert.equal(primeiro.dados.historico, String(matriz[3][3]))
  assert.equal(primeiro.dados.data_lancamento, String(matriz[3][2]))
  assert.ok(String(primeiro.texto_origem).includes(String(matriz[3][3])))
})

// ── 27. Codigo desconhecido nao bloqueia ─────────────────────────────────────
test('27 codigo desconhecido fica desconhecido sem bloquear a extracao', async () => {
  const r = await extrairExtrato()
  const desconhecido = r.itens.find((i) => i.codigo_conta === '9999')
  assert.ok(desconhecido)
  assert.equal(desconhecido.classificacao, 'desconhecido')
  assert.equal(r.itens.length, 2)
  assert.ok(r.pendencias.some((p) => p.codigo === 'codigo_sem_mapeamento'))
})

// ── 28. RESUMO continua sendo validado ──────────────────────────────────────
test('28 divergencia com o RESUMO gera pendencia sem invalidar o documento', async () => {
  const divergente = EXTRATO.map((linha) => [...linha])
  const indice = divergente.findIndex((linha) => String(linha[0]).startsWith('DEBITO TOTAL'))
  divergente[indice] = [divergente[indice][0], null, null, null, 999]
  const r = await extrairDocumento(entrada({ planilha: divergente }))
  assert.equal(r.valido, true)
  assert.ok(r.itens.length > 0)
  assert.ok(r.pendencias.some((p) => p.codigo === 'divergencia_resumo_extrato'))
})
