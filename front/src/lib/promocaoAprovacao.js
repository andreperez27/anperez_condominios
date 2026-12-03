/* ============================================================================
   PROMOCAO, APROVACAO E REJEICAO — operacoes explicitas (E6.7.7)
   ----------------------------------------------------------------------------
   Nenhuma destas funcoes aprova automaticamente item ambiguo ou inferido:
   as RPCs decidem o que e elegivel. O front apenas encaminha os IDs e as
   decisoes humanas, e confere o status devolvido. Nao ha RPC nova aqui.
   ========================================================================== */

import { chamarRpc } from './api.js'

/** Textos dos status funcionais da promocao (nao sao excecoes HTTP). */
export const MENSAGENS_PROMOCAO = {
  sucesso: 'promoção concluída',
  sucesso_com_pendencias: 'promoção concluída com pendências',
  sem_itens_promoviveis: 'nenhum item elegível — nada foi promovido',
  processamento_invalido: 'processamento inválido ou decisão fora do condomínio',
  nao_autorizado: 'sem permissão para promover este processamento',
  erro: 'falha na promoção',
}

const STATUS_COM_SUCESSO = new Set(['sucesso', 'sucesso_com_pendencias'])

/** Copia itens elegíveis do processamento para staging (status 'novo'). */
export async function promoverProcessamento(p_processamento_id, p_decisoes = {}) {
  if (!p_processamento_id) throw new Error('processamento não identificado')
  // A promoção exige importação vigente para (fonte, competência). A RPC abaixo
  // é idempotente e já é chamada pela Edge Function; repeti-la cobre os
  // processamentos antigos, anteriores à B3.1.3.
  let registroImportacao = null
  try {
    registroImportacao = await chamarRpc('fn_registrar_importacao_processamento', {
      p_processamento_id,
    })
  } catch (e) {
    // A própria promoção informará a falha; não inventamos sucesso aqui.
    registroImportacao = { erro: e?.message || 'falha ao registrar importação' }
  }
  const retorno = await chamarRpc('fn_promover_processamento_staging', {
    p_processamento_id,
    p_decisoes,
  })
  const status = retorno?.status || 'erro'
  return {
    ...retorno,
    status,
    sucesso: STATUS_COM_SUCESSO.has(status),
    semEfeito: status === 'sem_itens_promoviveis',
    registroImportacao,
    mensagemStatus: MENSAGENS_PROMOCAO[status] || status,
  }
}

/** Transforma staging em lançamentos. Nunca é automático. */
export async function aprovarStaging(p_importacao_id, p_staging_ids, p_decisoes = {}) {
  if (!p_importacao_id) throw new Error('importação não identificada')
  if (!Array.isArray(p_staging_ids) || p_staging_ids.length === 0) {
    throw new Error('nenhum item de staging para aprovar')
  }
  const retorno = await chamarRpc('fn_aprovar_staging', {
    p_importacao_id,
    p_staging_ids,
    p_decisoes,
  })
  // A RPC pode devolver um objeto ou um array de uma posicao.
  const resultado = Array.isArray(retorno) ? (retorno[0] || {}) : (retorno || {})
  const criados = Number(resultado.lancamentos_criados || 0)
  const atualizados = Number(resultado.lancamentos_atualizados || 0)
  return {
    ...resultado,
    lancamentos_criados: criados,
    lancamentos_atualizados: atualizados,
    sucesso: criados > 0 || atualizados > 0,
  }
}

/** Rejeição explicita — operação humana, registrada em auditoria pela RPC. */
export async function rejeitarStaging(p_importacao_id, p_staging_ids, p_motivo) {
  if (!p_importacao_id) throw new Error('importação não identificada')
  if (!Array.isArray(p_staging_ids) || p_staging_ids.length === 0) {
    throw new Error('selecione ao menos um item para rejeitar')
  }
  const motivo = String(p_motivo || '').trim()
  if (!motivo) throw new Error('informe o motivo da rejeição')
  const retorno = await chamarRpc('fn_rejeitar_staging', {
    p_importacao_id,
    p_staging_ids,
    p_motivo: motivo,
  })
  const rejeitados = Number(retorno || 0)
  return { rejeitados, sucesso: rejeitados > 0 }
}

/** Decisão explicita de aprovação por item (a RPC ignora em não-inferidos). */
export function decisoesParaAprovacao(ids = []) {
  return Object.fromEntries((ids || []).map((id) => [id, 'aprovar']))
}

/** Resumo legível para a interface, sem inventar sucesso. */
export function resumoPromocao(retorno) {
  if (!retorno) return ''
  if (!retorno.sucesso) {
    if (retorno.semEfeito) return MENSAGENS_PROMOCAO.sem_itens_promoviveis
    return `falha na promoção: ${retorno.mensagemStatus || retorno.status || 'erro'}`
  }
  const partes = [
    `${retorno.promovidos ?? 0} promovido(s)`,
    `${retorno.pendentes ?? 0} pendente(s)`,
  ]
  if (retorno.rejeitados) partes.push(`${retorno.rejeitados} rejeitado(s)`)
  if (retorno.duplicados) partes.push(`${retorno.duplicados} duplicado(s)`)
  if (retorno.ja_existentes) partes.push(`${retorno.ja_existentes} já existente(s)`)
  if (retorno.religados) partes.push(`${retorno.religados} religado(s)`)
  return `staging: ${partes.join(' | ')}`
}

export function resumoAprovacao(retorno) {
  if (!retorno) return ''
  if (!retorno.sucesso) return 'nenhum lançamento foi criado — verifique as decisões'
  const partes = [`${retorno.lancamentos_criados} lançamento(s) criado(s)`]
  if (retorno.lancamentos_atualizados) {
    partes.push(`${retorno.lancamentos_atualizados} atualizado(s)`)
  }
  if (retorno.duplicatas_criadas) partes.push(`${retorno.duplicatas_criadas} duplicata(s)`)
  if (retorno.transferencias_criadas) {
    partes.push(`${retorno.transferencias_criadas} transferência(s)`)
  }
  if (retorno.pendencias_criadas) partes.push(`${retorno.pendencias_criadas} pendência(s)`)
  return partes.join(' | ')
}

export function resumoRejeicao(retorno) {
  if (!retorno) return ''
  if (!retorno.sucesso) return 'nenhum item foi rejeitado'
  return `${retorno.rejeitados} item(ns) rejeitado(s)`
}

/** Detalhes devolvidos pela RPC que a tela deve mostrar sem esconder falhas. */
export function detalhesPromocao(retorno) {
  if (!retorno) return []
  const linhas = []
  const avisos = Array.isArray(retorno.avisos) ? retorno.avisos : []
  const erros = Array.isArray(retorno.erros) ? retorno.erros : []
  const errosItem = Array.isArray(retorno.erros_item) ? retorno.erros_item : []
  for (const aviso of avisos) linhas.push({ tipo: 'aviso', texto: String(aviso) })
  for (const erro of erros) linhas.push({ tipo: 'erro', texto: String(erro) })
  for (const erro of errosItem) linhas.push({ tipo: 'erro', texto: String(erro) })
  if (retorno.fingerprint) linhas.push({ tipo: 'rastro', texto: `fingerprint ${retorno.fingerprint}` })
  if (retorno.execucao_id) linhas.push({ tipo: 'rastro', texto: `execução ${retorno.execucao_id}` })
  return linhas
}

/** Identificação dos itens que permaneceram pendentes (sem abrir detalhe). */
export function itensPendentes(retorno) {
  const ids = retorno?.pendentes_ids || retorno?.pendencias_ids || []
  return Array.isArray(ids) ? ids : []
}
