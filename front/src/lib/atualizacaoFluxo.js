/* ============================================================================
   ATUALIZACAO DO FLUXO — aviso local entre operacoes e telas (E6.7.7)
   ----------------------------------------------------------------------------
   A aprovacao de staging cria lancamentos. As views do painel/Extrato sao
   derivadas de `public.lancamentos`, mas nao ha um observer no Supabase:
   quem aprova avisa e as telas abertas recarregam. Nada aqui escreve no banco.
   ========================================================================== */

import { useEffect } from 'react'

export const EVENTO_ATUALIZACAO_FLUXO = 'anperez:fluxo-importacao-atualizado'

export function avisarAtualizacaoFluxo() {
  if (typeof window === 'undefined') return
  window.dispatchEvent(new Event(EVENTO_ATUALIZACAO_FLUXO))
}

export function useAtualizacaoFluxo(callback) {
  useEffect(() => {
    if (typeof window === 'undefined' || typeof callback !== 'function') return undefined
    window.addEventListener(EVENTO_ATUALIZACAO_FLUXO, callback)
    return () => window.removeEventListener(EVENTO_ATUALIZACAO_FLUXO, callback)
  }, [callback])
}
