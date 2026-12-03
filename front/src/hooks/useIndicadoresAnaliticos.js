import { useCallback, useEffect, useState } from 'react'
import { chamarRpc, mensagemDeErro } from '../lib/api.js'
import { useAtualizacaoFluxo } from '../lib/atualizacaoFluxo.js'

/* ============================================================================
   INDICADORES ANALITICOS (E6.7.2-A)
   ----------------------------------------------------------------------------
   Le a RPC `fn_indicadores_competencia`. O condominio NAO e enviado: o banco
   deriva e valida o tenant a partir da competencia. Nenhum valor financeiro
   e calculado aqui — o hook apenas transporta os metadados e os valores que
   o banco ja calculou.
   ========================================================================== */
export function useIndicadoresAnaliticos(condominioId, competenciaId) {
  const [dados, setDados] = useState(null)
  const [carregando, setCarregando] = useState(false)
  const [erro, setErro] = useState(null)

  const carregar = useCallback(async () => {
    if (!condominioId || !competenciaId) {
      setDados(null)
      return null
    }
    setCarregando(true)
    setErro(null)
    try {
      const retorno = await chamarRpc('fn_indicadores_competencia', {
        p_competencia_id: competenciaId,
      })
      const objeto = Array.isArray(retorno) ? retorno[0] : retorno
      if (!objeto || !Array.isArray(objeto.indicadores)) {
        throw new Error('resposta invalida da RPC de indicadores')
      }
      setDados(objeto)
      return objeto
    } catch (e) {
      setDados(null)
      setErro(e.message || mensagemDeErro(e))
      return null
    } finally {
      setCarregando(false)
    }
  }, [condominioId, competenciaId])

  useEffect(() => {
    carregar()
  }, [carregar])

  // E6.7.7: a aprovação muda `lancamentos`, base destes indicadores.
  useAtualizacaoFluxo(carregar)

  return { dados, carregando, erro, recarregar: carregar }
}
