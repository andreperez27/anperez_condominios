import { useEffect, useRef, useState } from 'react'
import {
  lerParametrosAuth,
  limparParametrosAuthDaUrl,
  temParametrosAuth,
} from '../lib/authLinks.js'
import { executarFluxoAuth } from '../lib/authFluxo.js'

/* ============================================================================
   HOOK DO LINK DE AUTENTICACAO
   ----------------------------------------------------------------------------
   Le os parametros da URL UMA vez, limpa a barra de enderecos e executa o
   fluxo uma unica vez (o `promessaRef` evita que o duplo efeito do
   StrictMode consuma o mesmo codigo/token duas vezes).

   Usado tanto pelo callback quanto pela tela de redefinir senha - o link de
   recuperacao com PKCE chega direto em `/redefinir-senha?code=...`.
   ========================================================================== */

export function useFluxoDoLink() {
  const [parametros] = useState(() => lerParametrosAuth(window.location.href))
  const [processando, setProcessando] = useState(() => temParametrosAuth(parametros))
  const [resultado, setResultado] = useState(null)
  const promessaRef = useRef(null)

  useEffect(() => {
    if (!temParametrosAuth(parametros)) return undefined
    let vivo = true
    if (!promessaRef.current) {
      limparParametrosAuthDaUrl()
      promessaRef.current = executarFluxoAuth(parametros)
    }
    promessaRef.current.then((estado) => {
      if (!vivo) return
      setResultado(estado)
      setProcessando(false)
    })
    return () => {
      vivo = false
    }
  }, [parametros])

  return { processando, resultado, parametros }
}
