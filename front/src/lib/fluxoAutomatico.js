/* ============================================================================
   ORQUESTRADOR UNICO DO FLUXO DE EXTRATO (E6.8.2)
   ----------------------------------------------------------------------------
   Encadeia as operacoes internas que antes exigiam cliques manuais:

     1. fn_promover_processamento_staging  (itens elegiveis vao ao staging)
     2. fn_aprovar_staging                 (somente os IDs elegiveis)
     3. fn_compilar_competencia            (gera os indicadores do Dashboard)

   Regras preservadas:
   - Quem decide o que e elegivel e' a RPC. Itens ambiguos, desconhecidos e
     inferidos sem decisao humana ficam como pendencia; nada e descartado.
   - Nenhuma decisao humana e inventada: p_decisoes vai sempre vazio.
   - A aprovacao usa `staging_ids_mapeados` quando a RPC o devolve. Quando a
     RPC nao o devolve, usa `staging_ids`, que ja contem somente itens
     `reconhecido` com fundo valido (ver 20261201000100_b2_3_correcoes_promocao).
   - Nenhuma compilacao acontece sem efetivacao valida.
   - A competencia devolvida pela compilacao e' conferida antes de aceita-la.
   - Nunca lanca: devolve { ok, etapa, mensagem, ... } com o ponto da falha.
   - Idempotencia: as RPCs ja sao idempotentes; repetir nao duplica lancamento.
   ============================================================================ */

import { chamarRpc, mensagemDeErro } from './api.js'
import { aprovarStaging, promoverProcessamento } from './promocaoAprovacao.js'

const COMPILACAO_OK = new Set(['compilado', 'compilado_com_pendencias', 'concluido'])

export const STATUS_PROCESSADO = new Set(['processado', 'processado_com_pendencias'])

/**
 * Compila a competencia. Nunca lanca.
 * Confere o id devolvido para nao aceitar resultado de outra competencia.
 */
export async function compilarCompetencia(competenciaId) {
  if (!competenciaId) return { ok: false, mensagem: 'competência não identificada' }
  try {
    const bruto = await chamarRpc('fn_compilar_competencia', { p_competencia_id: competenciaId })
    const r = Array.isArray(bruto) ? bruto[0] : bruto
    if (!r || !COMPILACAO_OK.has(r.status)) {
      return { ok: false, mensagem: r?.erro || r?.status || 'a compilação não devolveu resultado válido' }
    }
    if (r.competencia_id && r.competencia_id !== competenciaId) {
      return { ok: false, mensagem: 'a compilação retornou outra competência' }
    }
    return { ok: true, mensagem: r.status, retorno: r }
  } catch (e) {
    return { ok: false, mensagem: mensagemDeErro(e) }
  }
}

/**
 * IDs que podem ser aprovados. Prefere o contrato explicito da RPC; se ela
 * nao devolver `staging_ids_mapeados`, usa `staging_ids`, que ja passou pelo
 * filtro de elegibilidade do banco.
 */
function idsElegiveis(promocao) {
  if (Array.isArray(promocao?.staging_ids_mapeados) && promocao.staging_ids_mapeados.length > 0) {
    return promocao.staging_ids_mapeados
  }
  return Array.isArray(promocao?.staging_ids) ? promocao.staging_ids : []
}

/**
 * Encadeia promocao, aprovacao e compilacao de UM processamento de extrato.
 * `podeAprovar` indica se o usuario e auditor (so ele aprova).
 * Nunca lanca. Retorno:
 *   { ok, etapa, mensagem, promovidos, pendentes, lancamentos_criados,
 *     lancamentos_atualizados, compilada, competencia_id }
 * `etapa` = ultima etapa alcancada: promocao | aprovacao | compilacao | concluido.
 */
export async function processarExtratoAutomaticamente(processamentoId, { podeAprovar = false } = {}) {
  const r = {
    ok: false,
    etapa: 'promocao',
    mensagem: '',
    promovidos: 0,
    pendentes: 0,
    lancamentos_criados: 0,
    lancamentos_atualizados: 0,
    compilada: false,
    competencia_id: null,
  }

  let promocao
  try {
    promocao = await promoverProcessamento(processamentoId)
  } catch (e) {
    r.mensagem = `Falha ao promover para staging: ${mensagemDeErro(e)}`
    return r
  }

  r.competencia_id = promocao.competencia_id || null
  r.promovidos = Number(promocao.promovidos || 0)
  r.pendentes = Number(promocao.pendentes || 0)

  if (!promocao.sucesso) {
    r.mensagem = promocao.semEfeito
      ? 'Nenhum item elegível para promoção. Os itens restantes aguardam classificação.'
      : `Falha ao promover para staging: ${promocao.mensagemStatus}`
    return r
  }

  const ids = idsElegiveis(promocao)
  if (!podeAprovar) {
    r.etapa = 'aprovacao'
    r.mensagem = `${ids.length} item(ns) em staging aguardam a aprovação de um auditor.`
    return r
  }
  if (ids.length === 0) {
    r.etapa = 'aprovacao'
    r.mensagem = 'Nada novo a aprovar neste processamento.'
    return r
  }

  r.etapa = 'aprovacao'
  try {
    const ap = await aprovarStaging(promocao.importacao_id, ids, {})
    r.lancamentos_criados = Number(ap.lancamentos_criados || 0)
    r.lancamentos_atualizados = Number(ap.lancamentos_atualizados || 0)
  } catch (e) {
    r.mensagem = `Itens promovidos ao staging, mas a aprovação falhou: ${mensagemDeErro(e)}`
    return r
  }

  const efetivados = r.lancamentos_criados + r.lancamentos_atualizados
  const partes = [`${efetivados} lançamento(s) efetivado(s)`]
  if (r.pendentes > 0) partes.push(`${r.pendentes} item(ns) aguardam classificação`)

  // Nenhuma compilacao sem efetivacao valida.
  if (efetivados === 0) {
    r.etapa = 'compilacao'
    r.mensagem = `${partes.join('; ')}. Nada foi compilado porque nenhum lançamento foi efetivado.`
    return r
  }

  r.etapa = 'compilacao'
  const compilacao = await compilarCompetencia(promocao.competencia_id)
  r.compilada = compilacao.ok
  if (!compilacao.ok) {
    r.mensagem = `${partes.join('; ')}. A compilação não concluiu: ${compilacao.mensagem}`
    return r
  }

  r.etapa = 'concluido'
  r.ok = true
  r.mensagem = `${partes.join('; ')}; competência compilada.`
  return r
}
