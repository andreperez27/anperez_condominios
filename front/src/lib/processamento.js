import { supabase } from './supabaseClient.js'

/* ============================================================================
   PROCESSAMENTO AUTOMATICO DE DOCUMENTOS (E6.6.2)
   ----------------------------------------------------------------------------
   O front apenas dispara e acompanha a Edge Function. Toda autorizacao e
   gravacao acontece no backend. Nenhum segredo e passado por aqui.
   ========================================================================== */

const COLUNAS = [
  'id', 'fonte_id', 'tipo_documento', 'status', 'tentativa',
  'iniciado_em', 'concluido_em', 'registros_extraidos',
  'registros_reconhecidos', 'registros_inferidos', 'registros_ambiguis',
  'registros_desconhecidos', 'pendencias_criadas', 'erro', 'parser_versao',
]

// Estados que ainda podem mudar sozinhos (o hook renova a consulta).
export const EM_ANDAMENTO = new Set(['recebido', 'aguardando_processamento', 'processando'])

function erroAmigavel(error) {
  const texto = String(error?.message || error || '')
  if (/401|JWT|sessao/i.test(texto)) return 'Sua sessão expirou. Entre novamente.'
  if (/403|permissao/i.test(texto)) return 'Você não tem permissão para processar neste condomínio.'
  return 'Não foi possível processar o documento agora.'
}

export async function iniciarProcessamento(p_fonte_id, { forcar = false } = {}) {
  const { data, error } = await supabase.functions.invoke('processar-documento', {
    body: { p_fonte_id, forcar },
  })
  if (error) throw new Error(erroAmigavel(error))
  return data
}

export async function listarProcessamento(condominioId, competenciaId = null) {
  let query = supabase
    .from('v_processamento_documentos')
    .select(COLUNAS.join(','))
    .eq('condominio_id', condominioId)
  if (competenciaId) query = query.eq('competencia_id', competenciaId)
  const { data, error } = await query
    .order('criado_em', { ascending: false })
    .limit(100)
  if (error) throw new Error(erroAmigavel(error))
  return data || []
}
