/* ============================================================================
   SITUACOES — a nomenclatura vem do BACKEND.
   ----------------------------------------------------------------------------
   A interface NUNCA inventa um estado que o banco nao tem. Os rotulos sao a
   traducao dos valores reais dos enums:

     status_conciliacao : sem_fonte | conciliado | divergente | nao_aplicavel
     status_fonte       : sem_fonte | importado | conciliado | fechado
     status_pendencia   : aberta | em_analise | resolvida | ignorada

   Uma competencia cuja fonte esta 'importado' NAO esta conciliada — por isso
   'importado' aparece como provisorio, e nao como sucesso.
   ========================================================================== */

export const SITUACAO_CONCILIACAO = {
  sem_fonte: { variante: 'alerta', rotulo: 'sem fonte' },
  conciliado: { variante: 'sucesso', rotulo: 'conciliado' },
  divergente: { variante: 'erro', rotulo: 'divergente' },
  nao_aplicavel: { variante: 'neutro', rotulo: 'nao aplicavel' },
}

/** Estado da competencia por fonte (`status_fonte`). */
export const SITUACAO_COMPETENCIA = {
  sem_fonte: { variante: 'alerta', rotulo: 'sem fonte' },
  importado: { variante: 'provisorio', rotulo: 'importado (nao conciliado)' },
  conciliado: { variante: 'sucesso', rotulo: 'conciliado' },
  fechado: { variante: 'neutro', rotulo: 'fechado' },
}

/** Estado da pendencia (`status_pendencia`). */
export const SITUACAO_PENDENCIA = {
  aberta: { variante: 'erro', rotulo: 'aberta' },
  em_analise: { variante: 'alerta', rotulo: 'em analise' },
  resolvida: { variante: 'sucesso', rotulo: 'resolvida' },
  ignorada: { variante: 'neutro', rotulo: 'ignorada' },
}

/** Gravidade da pendencia (`gravidade_pendencia`). */
export const GRAVIDADE_PENDENCIA = {
  baixa: { variante: 'neutro', rotulo: 'baixa' },
  media: { variante: 'info', rotulo: 'media' },
  alta: { variante: 'alerta', rotulo: 'alta' },
  critica: { variante: 'erro', rotulo: 'critica' },
}

/** Rotulo legivel de um status desconhecido (nao inventar). */
export function rotuloStatus(valor, mapa) {
  if (!valor) return '—'
  return mapa[valor]?.rotulo || valor
}
