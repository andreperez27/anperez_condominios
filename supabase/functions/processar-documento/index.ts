// @ts-nocheck
/* ============================================================================
   EDGE FUNCTION — processar-documento (E6.7.2-B3)

   Fluxo:
     fonte registrada -> leitura do arquivo (Storage) -> extrator canonico
     (modulos puros) -> processamento_itens com `dados.kind` -> pendencias.

   NAO cria lancamentos, NAO compila, NAO aprova staging e NAO chama a RPC de
   promocao. Somente `kind='lancamento'` podera ser promovido depois; os
   demais kinds alimentam a compilacao.

   Seguranca:
   - JWT do usuario; papel auditor validado NO BANCO contra o condominio da
     propriedade fonte;
   - service_role apenas no backend;
   - hash conferido; Storage privado; nenhum segredo no front;
   - logs nao contem valores financeiros nem dados pessoais.

   Idempotencia/reprocessamento:
   - (fonte_id, parser_versao, tipo_processamento) unico;
   - reprocessamento preserva `resultado_anterior` e faz rollback dos itens
     anteriores se a nova gravacao falhar.
   ============================================================================ */

import { createClient } from 'npm:@supabase/supabase-js@2.49.4'
import * as XLSX from 'npm:xlsx@0.18.5'
import { resolverAplicacaoPadrao } from './contrato.ts'
import { extrairDocumento } from './orquestrador.ts'

const PARSER_VERSAO = '2026-12-02.1-e6710'
const TIPO_PROCESSAMENTO = 'extracao'
const LIMITE_BYTES = 20 * 1024 * 1024
const CONTRATO_VERSAO = 'E6.7.2-B3/1'

const cors = {
  'Access-Control-Allow-Origin': '*',
  // `x-application-name` e enviado pelo @supabase/supabase-js em
  // `functions.invoke`; sem ele a preflight do navegador e bloqueada (E6.7.4).
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-application-name',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}

function resp(status: number, corpo: unknown) {
  return new Response(JSON.stringify(corpo), {
    status,
    headers: { ...cors, 'Content-Type': 'application/json' },
  })
}

function decodificarClaims(token: string): any {
  try {
    const parte = token.split('.')[1]
    if (!parte) return null
    const base64 = parte.replace(/-/g, '+').replace(/_/g, '/')
    const preenchimento = '='.repeat((4 - (base64.length % 4)) % 4)
    return JSON.parse(atob(base64 + preenchimento))
  } catch {
    return null
  }
}

function texto(v: unknown): string {
  if (v === null || v === undefined) return ''
  return String(v).trim()
}

async function hashHex(bytes: Uint8Array): Promise<string> {
  const d = await crypto.subtle.digest('SHA-256', bytes as BufferSource)
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, '0')).join('')
}

function tipoDocumentoParaBanco(tipoDetectado: string, tipoDeclarado: string): string {
  switch (tipoDetectado) {
    case 'extrato':
      return 'extrato'
    case 'balancete':
      return 'balancete'
    case 'caixa':
      return 'despesas_locais'
    case 'aplicacao':
      return 'extrato_aplicacao'
    default:
      return tipoDeclarado || 'outro'
  }
}

function tipoPendencia(codigo: string): string {
  if (codigo === 'documento_invalido' || codigo === 'extracao_parcial') return 'arquivo_ilegivel'
  if (codigo === 'equacao_invalida' || codigo === 'competencia_divergente') return 'divergencia'
  if (codigo === 'item_ambiguo' || codigo === 'codigo_sem_mapeamento') return 'classificacao'
  return 'validacao_manual'
}

function origemPendencia(tipoDetectado: string): string {
  switch (tipoDetectado) {
    case 'extrato':
      return 'extrato'
    case 'balancete':
      return 'balancete'
    case 'caixa':
      return 'caixa_local'
    case 'aplicacao':
      return 'importacao'
    default:
      return 'sistema'
  }
}

function lerCsv(conteudo: string): unknown[][] {
  const textoLimpo = conteudo.replace(/^\uFEFF/, '')
  const linhas = textoLimpo.split(/\r?\n/).filter((l) => l.trim() !== '')
  if (!linhas.length) return []
  const candidatos = [';', ',', '\t']
  let separador = ';'
  let melhor = -1
  for (const c of candidatos) {
    const n = (linhas[0].match(new RegExp(`\\${c}`, 'g')) || []).length
    if (n > melhor) {
      melhor = n
      separador = c
    }
  }
  return linhas.map((linha) => {
    const campos: string[] = []
    let atual = ''
    let aspas = false
    for (let i = 0; i < linha.length; i++) {
      const ch = linha[i]
      if (ch === '"') {
        if (aspas && linha[i + 1] === '"') {
          atual += '"'
          i++
        } else {
          aspas = !aspas
        }
      } else if (ch === separador && !aspas) {
        campos.push(atual)
        atual = ''
      } else {
        atual += ch
      }
    }
    campos.push(atual)
    return campos.map((c) => c.trim())
  })
}

/** Le o PDF e devolve as linhas reconstruidas por coordenada (y, depois x). */
async function lerPdf(bytes: Uint8Array): Promise<{ linhas: string[]; paginaDeLinha: number[] }> {
  const pdfjs: any = await import('npm:pdfjs-dist@4.10.38/legacy/build/pdf.mjs')
  const doc = await pdfjs.getDocument({ data: bytes, useSystemFonts: false, isEvalSupported: false }).promise
  const linhas: string[] = []
  const paginaDeLinha: number[] = []

  for (let p = 1; p <= doc.numPages; p++) {
    const pagina = await doc.getPage(p)
    const conteudo = await pagina.getTextContent()
    const grupos = new Map<number, Array<{ x: number; s: string }>>()
    for (const item of conteudo.items) {
      const s = texto(item?.str)
      if (!s) continue
      const transform = item.transform || [1, 0, 0, 1, 0, 0]
      const y = Math.round(Number(transform[5]) || 0)
      const x = Number(transform[4]) || 0
      if (!grupos.has(y)) grupos.set(y, [])
      grupos.get(y)!.push({ x, s })
    }
    const ys = [...grupos.keys()].sort((a, b) => b - a)
    for (const y of ys) {
      const partes = grupos
        .get(y)!
        .sort((a, b) => a.x - b.x)
        .map((i) => i.s)
      const linha = partes.join(' ').replace(/\s+/g, ' ').trim()
      if (!linha) continue
      linhas.push(linha)
      paginaDeLinha.push(p)
    }
  }
  return { linhas, paginaDeLinha }
}

function serializarResultado(resultado: any) {
  return {
    contrato_versao: CONTRATO_VERSAO,
    tipo_documento: resultado.tipoDetectado,
    competencia: resultado.competencia,
    periodo: resultado.periodo,
    observacoes: resultado.observacoes,
    limitacoes: resultado.limitacoes,
    declarado: resultado.declarado,
    valido: resultado.valido,
    erro: resultado.erro,
    itens_por_kind: resultado.itens.reduce((acc: Record<string, number>, i: any) => {
      acc[i.kind] = (acc[i.kind] || 0) + 1
      return acc
    }, {}),
    pendencias: resultado.pendencias.map((p: any) => ({
      codigo: p.codigo,
      gravidade: p.gravidade,
      referencia: p.referencia,
    })),
  }
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  if (req.method !== 'POST') return resp(405, { erro: 'metodo nao permitido' })

  const url = Deno.env.get('SUPABASE_URL')!
  const anon = Deno.env.get('SUPABASE_ANON_KEY')!
  const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
  const token = (req.headers.get('authorization') || '').replace(/^Bearer\s+/i, '')
  if (!token) return resp(401, { erro: 'sessao ausente' })

  const usuario = createClient(url, anon, {
    global: { headers: { Authorization: `Bearer ${token}` } },
    auth: { persistSession: false },
  })
  const admin = createClient(url, service, { auth: { persistSession: false } })

  const claims = decodificarClaims(token)
  if (!claims || (!claims.sub && claims.role !== 'service_role')) {
    return resp(401, { erro: 'sessao invalida' })
  }

  let corpo: any
  try {
    corpo = await req.json()
  } catch {
    return resp(400, { erro: 'corpo invalido' })
  }
  const fonteId = texto(corpo?.p_fonte_id || corpo?.fonte_id)
  if (!fonteId) return resp(400, { erro: 'fonte_id ausente' })

  const { data: fonte, error: fonteErro } = await admin
    .from('fontes_importacao')
    .select('id,condominio_id,competencia_id,status,caminho_relativo,nome_arquivo,hash_sha256,tamanho_bytes,tipo_envio,layout')
    .eq('id', fonteId)
    .maybeSingle()
  if (fonteErro || !fonte) {
    return resp(404, {
      erro: 'fonte nao encontrada',
      detalhe: String(fonteErro?.message || 'sem registro'),
    })
  }

  const papelBackend =
    (claims as any).role === 'service_role' ||
    (claims as any).app_metadata?.role === 'service_role'
  if (!papelBackend) {
    const { data: membro, error: membroErro } = await usuario.rpc('fn_e_membro', {
      p_condominio_id: fonte.condominio_id,
      p_papel: 'auditor',
    })
    if (membroErro || membro !== true) return resp(403, { erro: 'sem permissao neste condominio' })
  }

  const { data: cfg } = await admin
    .from('config_documentos_esperados')
    .select('tipo,layouts_aceitos,extensoes_aceitas')
    .eq('condominio_id', fonte.condominio_id)
    .eq('tipo', fonte.tipo_envio)
    .eq('ativo', true)
    .maybeSingle()

  const extensao = (fonte.nome_arquivo || '').split('.').pop()?.toLowerCase() || ''
  const extensoes: string[] = cfg?.extensoes_aceitas || ['xls', 'xlsx', 'csv', 'pdf']
  if (!extensoes.includes(extensao)) {
    return resp(422, {
      erro: 'formato nao suportado',
      extensao,
      orientacao: 'Use um dos formatos cadastrados para este tipo de documento.',
      fonte_id: fonte.id,
    })
  }

  const { data: obj, error: objErro } = await admin.storage
    .from('documentos')
    .download(fonte.caminho_relativo)
  if (objErro || !obj) return resp(404, { erro: 'arquivo ausente no Storage' })

  const bytes = new Uint8Array(await obj.arrayBuffer())
  if (bytes.byteLength === 0) return resp(422, { erro: 'arquivo vazio' })
  if (bytes.byteLength > LIMITE_BYTES) return resp(422, { erro: 'arquivo excede 20 MB' })
  const hash = await hashHex(bytes)
  if (hash !== fonte.hash_sha256) {
    return resp(409, { erro: 'hash divergente', esperado: fonte.hash_sha256, obtido: hash })
  }

  // Idempotencia por fonte + versao do parser + tipo de processamento.
  const { data: anterior } = await admin
    .from('processamento_documentos')
    .select('*')
    .eq('fonte_id', fonte.id)
    .eq('parser_versao', PARSER_VERSAO)
    .eq('tipo_processamento', TIPO_PROCESSAMENTO)
    .maybeSingle()

  const forcar = corpo?.forcar === true
  if (anterior && !forcar && ['processado', 'processado_com_pendencias'].includes(anterior.status)) {
    return resp(200, {
      id: anterior.id,
      status: anterior.status,
      reprocessado: false,
      ja_processado: true,
      mensagem: 'documento ja processado com esta versao do parser',
    })
  }

  let procId: string
  let tentativa = 1
  if (anterior) {
    procId = anterior.id
    tentativa = Number(anterior.tentativa || 1) + 1
    await admin.from('processamento_documentos').update({
      status: 'processando',
      tentativa,
      iniciado_em: new Date().toISOString(),
      concluido_em: null,
      erro: null,
      resultado_anterior: anterior.resultado,
      atualizado_em: new Date().toISOString(),
    }).eq('id', procId)
  } else {
    const { data: criado, error: criacaoErro } = await admin
      .from('processamento_documentos')
      .insert({
        condominio_id: fonte.condominio_id,
        fonte_id: fonte.id,
        competencia_id: fonte.competencia_id,
        tipo_documento: fonte.tipo_envio || 'outro',
        hash_sha256: hash,
        parser_versao: PARSER_VERSAO,
        tipo_processamento: TIPO_PROCESSAMENTO,
        status: 'processando',
        iniciado_em: new Date().toISOString(),
      })
      .select('id')
      .single()
    if (criacaoErro || !criado) return resp(500, { erro: 'falha ao registrar processamento' })
    procId = criado.id
  }

  // Snapshot dos itens anteriores: rollback compensatorio se a nova gravacao falhar.
  const { data: itensAnteriores } = await admin
    .from('processamento_itens')
    .select('*')
    .eq('processamento_id', procId)

  // Referencias do condominio via RPC dedicada (E6.7.2-B3.1.3). A Edge Function
  // nao le tabelas de referencia com service_role direto: a leitura passa pela
  // funcao SECURITY DEFINER com filtro de tenant e checagem de papel, dispensando
  // grant de SELECT em fundos/rubricas/rubrica_aliases/competencias (ausente
  // desde a migration de grants de 2026-11-29).
  const clientReferencias = papelBackend ? admin : usuario
  const { data: refs, error: refsErro } = await clientReferencias.rpc('fn_referencias_processamento', {
    p_condominio_id: fonte.condominio_id,
    p_fonte_id: fonte.id,
  })
  if (refsErro) {
    return resp(500, { erro: 'falha ao consultar referencias', detalhe: String(refsErro?.message || 'sem resposta') })
  }
  const refsBody: any = refs
  if (refsBody?.status === 'sem_permissao') {
    return resp(403, { erro: 'sem permissao neste condominio' })
  }
  const rubricasRefs = refsBody?.rubricas || []
  const rubricaIds = new Set(rubricasRefs.map((r: any) => r.id))
  const referencias = {
    contas: refsBody?.contas || [],
    fundos: refsBody?.fundos || [],
    rubricas: rubricasRefs,
    aliases: (refsBody?.aliases || []).filter((a: any) => rubricaIds.has(a.rubrica_id)),
    aplicacaoPadraoId: resolverAplicacaoPadrao({
      contas: refsBody?.contas || [],
      fundos: refsBody?.fundos || [],
      rubricas: rubricasRefs,
      aliases: (refsBody?.aliases || []).filter((a: any) => rubricaIds.has(a.rubrica_id)),
      aplicacaoPadraoId: null,
    }),
  }

  // O saldo do caixa local declarado pelo balancete e' conferencia, nao item.
  let saldoBalancete: number | null = null
  {
    const { data: balancetesData } = await admin
      .from('processamento_documentos')
      .select('id,resultado')
      .eq('condominio_id', fonte.condominio_id)
      .eq('competencia_id', fonte.competencia_id)
      .in('tipo_documento', ['balancete', 'balancete_pdf'])
      .in('status', ['processado', 'processado_com_pendencias'])
    for (const b of balancetesData || []) {
      const valor = b?.resultado?.declarado?.saldo_caixa_local
      if (typeof valor === 'number' && Number.isFinite(valor)) {
        saldoBalancete = valor
        break
      }
    }
  }

  // Competencia esperada (AAAA-MM) a partir da competencia da fonte.
  let competenciaEsperada: string | null = null
  if (refsBody?.competencia_ano && refsBody?.competencia_mes) {
    competenciaEsperada = `${String(refsBody.competencia_ano).padStart(4, '0')}-${String(refsBody.competencia_mes).padStart(2, '0')}`
  }

  // Leitura do conteudo, conforme a extensao. Nenhuma extracao aqui.
  let planilha: unknown[][] | undefined
  let linhasPdf: string[] | undefined
  let paginaDeLinha: number[] | undefined
  try {
    if (extensao === 'xls' || extensao === 'xlsx') {
      const wb = XLSX.read(bytes, { type: 'array', cellDates: false, raw: true })
      const planha = wb.Sheets[wb.SheetNames[0]]
      planilha = XLSX.utils.sheet_to_json(planha, { header: 1, raw: true, defval: null }) as unknown[][]
    } else if (extensao === 'csv') {
      planilha = lerCsv(new TextDecoder().decode(bytes))
    } else if (extensao === 'pdf') {
      const lido = await lerPdf(bytes)
      linhasPdf = lido.linhas
      paginaDeLinha = lido.paginaDeLinha
    }
  } catch (e) {
    await admin.from('processamento_documentos').update({
      status: 'falha',
      concluido_em: new Date().toISOString(),
      erro: `leitura: ${String(e).slice(0, 400)}`,
      atualizado_em: new Date().toISOString(),
    }).eq('id', procId)
    return resp(422, { erro: 'falha na leitura do arquivo', id: procId })
  }

  const resultado = await extrairDocumento({
    tipoDocumento: fonte.tipo_envio || 'outro',
    extensao,
    nomeArquivo: fonte.nome_arquivo || '',
    competenciaEsperada,
    referencias,
    planilha,
    linhasPdf,
    paginaDeLinha,
    saldoBalancete,
  })

  const tipoBanco = tipoDocumentoParaBanco(resultado.tipoDetectado, fonte.tipo_envio || 'outro')

  // Documento invalido: nao grava itens; mantem os itens anteriores (se houver).
  if (!resultado.valido) {
    const referencia = `${procId}:documento:invalido`
    const { data: existentes } = await admin
      .from('pendencias')
      .select('id')
      .eq('condominio_id', fonte.condominio_id)
      .eq('staging_referencia', referencia)
      .limit(1)
    let criadas = 0
    if (!existentes?.length) {
      const { error } = await admin.from('pendencias').insert({
        condominio_id: fonte.condominio_id,
        tipo: 'arquivo_ilegivel',
        origem: origemPendencia(resultado.tipoDetectado),
        gravidade: 'alta',
        titulo: 'Documento nao reconhecido',
        descricao: resultado.erro || 'documento invalido',
        fonte_id: fonte.id,
        competencia_id: fonte.competencia_id,
        processamento_id: procId,
        importacao_id: null,
        staging_referencia: referencia,
        status: 'aberta',
      })
      if (!error) criadas = 1
    }
    await admin.from('processamento_documentos').update({
      status: 'falha',
      tipo_documento: tipoBanco,
      concluido_em: new Date().toISOString(),
      registros_extraidos: 0,
      registros_reconhecidos: 0,
      registros_inferidos: 0,
      registros_ambiguis: 0,
      registros_desconhecidos: 0,
      pendencias_criadas: criadas,
      resultado: serializarResultado(resultado),
      erro: String(resultado.erro || 'documento invalido').slice(0, 500),
      atualizado_em: new Date().toISOString(),
    }).eq('id', procId)
    return resp(422, {
      id: procId,
      status: 'falha',
      reprocessado: Boolean(anterior),
      tentativa,
      erro: resultado.erro,
      pendencias: resultado.pendencias.map((p) => p.codigo),
      observacoes: resultado.observacoes,
    })
  }

  // Gravacao dos itens: apaga os anteriores e insere os novos.
  const linhasParaInserir = resultado.itens.map((item) => ({
    processamento_id: procId,
    condominio_id: fonte.condominio_id,
    ordem: item.ordem,
    linha_origem: item.linha_origem,
    classificacao: item.classificacao,
    codigo_conta: item.codigo_conta,
    descricao_origem: item.descricao_origem,
    fundo_sugerido_id: item.fundo_sugerido_id,
    rubrica_sugerida_id: item.rubrica_sugerida_id,
    confianca: item.confianca,
    chave_natural: item.chave_natural,
    dados: item.dados,
  }))

  const { error: limpezaErro } = await admin
    .from('processamento_itens')
    .delete()
    .eq('processamento_id', procId)
  if (limpezaErro) {
    await admin.from('processamento_documentos').update({
      status: 'falha',
      erro: `limpeza: ${String(limpezaErro.message).slice(0, 400)}`,
      concluido_em: new Date().toISOString(),
    }).eq('id', procId)
    return resp(500, { erro: 'falha ao preparar reprocessamento', id: procId })
  }

  for (let i = 0; i < linhasParaInserir.length; i += 200) {
    const lote = linhasParaInserir.slice(i, i + 200)
    const { error: itensErro } = await admin.from('processamento_itens').insert(lote)
    if (itensErro) {
      // Rollback compensatorio: remove o lote parcial e restaura o snapshot.
      await admin.from('processamento_itens').delete().eq('processamento_id', procId)
      if (itensAnteriores?.length) {
        await admin.from('processamento_itens').insert(itensAnteriores)
      }
      await admin.from('processamento_documentos').update({
        status: 'falha',
        erro: `itens: ${String(itensErro.message).slice(0, 400)}`,
        concluido_em: new Date().toISOString(),
      }).eq('id', procId)
      return resp(500, { erro: 'falha ao gravar itens extraidos', id: procId })
    }
  }

  // Pendencias: idempotentes por staging_referencia.
  let pendenciasCriadas = 0
  for (const p of resultado.pendencias) {
    const referencia = `${procId}:${p.referencia}`
    const { data: existentes } = await admin
      .from('pendencias')
      .select('id')
      .eq('condominio_id', fonte.condominio_id)
      .eq('staging_referencia', referencia)
      .limit(1)
    if (existentes?.length) continue
    const { error } = await admin.from('pendencias').insert({
      condominio_id: fonte.condominio_id,
      tipo: tipoPendencia(p.codigo),
      origem: origemPendencia(resultado.tipoDetectado),
      gravidade: p.gravidade,
      titulo: p.titulo,
      descricao: p.descricao,
      fonte_id: fonte.id,
      competencia_id: fonte.competencia_id,
      processamento_id: procId,
      importacao_id: null,
      staging_referencia: referencia,
      status: 'aberta',
    })
    if (!error) pendenciasCriadas++
  }

  const contagem = (c: string) => resultado.itens.filter((i) => i.classificacao === c).length
  const reconhecidos = contagem('reconhecido')
  const inferidos = contagem('inferido')
  const ambiguos = contagem('ambiguo')
  const desconhecidos = contagem('desconhecido')
  const statusFinal =
    resultado.limitacoes || resultado.pendencias.length > 0
      ? 'processado_com_pendencias'
      : 'processado'

  const { error: erroFinal } = await admin.from('processamento_documentos').update({
    status: statusFinal,
    tipo_documento: tipoBanco,
    concluido_em: new Date().toISOString(),
    registros_extraidos: resultado.itens.length,
    registros_reconhecidos: reconhecidos,
    registros_inferidos: inferidos,
    registros_ambiguis: ambiguos,
    registros_desconhecidos: desconhecidos,
    pendencias_criadas: resultado.pendencias.length,
    resultado: serializarResultado(resultado),
    erro: null,
    atualizado_em: new Date().toISOString(),
  }).eq('id', procId)

  if (erroFinal) {
    return resp(500, { erro: 'falha ao finalizar processamento', detalhe: erroFinal.message })
  }

  // Registro da importacao do processo (E6.7.2-B3.1.3): o fluxo B2.3 de
  // promocao exige importacao para a (fonte, competencia) canonica.
  const clientRegistro = papelBackend ? admin : usuario
  const { data: registroImportacao, error: registroErro } = await clientRegistro.rpc('fn_registrar_importacao_processamento', {
    p_processamento_id: procId,
  })
  const statusRegistro: string | undefined = (registroImportacao as any)?.status
  if (registroErro || statusRegistro !== 'ok') {
    return resp(500, {
      erro: 'falha ao registrar importacao',
      detalhe: String((registroErro as any)?.message || statusRegistro || 'sem resposta'),
      id: procId,
    })
  }

  const itensPorKind = resultado.itens.reduce((acc: Record<string, number>, i) => {
    acc[i.kind] = (acc[i.kind] || 0) + 1
    return acc
  }, {})

  return resp(200, {
    id: procId,
    status: statusFinal,
    reprocessado: Boolean(anterior),
    tentativa,
    tipo_documento: tipoBanco,
    competencia: resultado.competencia,
    itens_extraidos: resultado.itens.length,
    itens_por_kind: itensPorKind,
    registros_reconhecidos: reconhecidos,
    registros_inferidos: inferidos,
    registros_ambiguis: ambiguos,
    registros_desconhecidos: desconhecidos,
    pendencias_criadas: pendenciasCriadas,
    pendencias: resultado.pendencias.map((p) => p.codigo),
    observacoes: resultado.observacoes,
  })
})
