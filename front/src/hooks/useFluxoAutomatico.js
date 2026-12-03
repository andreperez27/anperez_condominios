import { useCallback, useEffect, useRef, useState } from 'react'
import { avisarAtualizacaoFluxo } from '../lib/atualizacaoFluxo.js'
import { processarExtratoAutomaticamente, STATUS_PROCESSADO } from '../lib/fluxoAutomatico.js'

/* ============================================================================
   GATILHO UNICO DO FLUXO AUTOMATICO (E6.8.2)
   ----------------------------------------------------------------------------
   O painel apenas registra o documento e acompanha o processamento. Este hook
   e' o unico lugar que dispara promover/aprovar/compilar para extratos.

   A guarda por (processamento, tentativa) evita chamadas duplicadas na mesma
   sessao. A idempotencia real e' das RPCs: mesmo que a guarda seja perdida,
   reexecutar nao cria lancamento duplicado.
   ============================================================================ */

const CHAVE_GUARDA = 'anperez:fluxo-automatico:v1'

function lerGuarda() {
  try {
    const cru = globalThis.sessionStorage?.getItem(CHAVE_GUARDA)
    const objeto = cru ? JSON.parse(cru) : null
    return objeto && typeof objeto === 'object' ? objeto : {}
  } catch {
    return {}
  }
}

function salvarGuarda(guarda) {
  try {
    globalThis.sessionStorage?.setItem(CHAVE_GUARDA, JSON.stringify(guarda))
  } catch {
    // Ambiente sem sessionStorage: a idempotencia das RPCs continua valendo.
  }
}

export default function useFluxoAutomatico({ processamentos = [], aberto = false, podeAprovar = false, aoAtualizar }) {
  const [automatico, setAutomatico] = useState({})
  const fontesDestaSessao = useRef(new Set())
  const guarda = useRef(lerGuarda())
  const atualizarRef = useRef(aoAtualizar)
  atualizarRef.current = aoAtualizar

  // Marca a fonte enviada nesta sessao para que apenas ela seja automatizada.
  const registrarFonte = useCallback((fonteId) => {
    if (fonteId) fontesDestaSessao.current.add(fonteId)
  }, [])

  useEffect(() => {
    if (!aberto) return undefined

    // Ultimo processamento de cada fonte (o mais recente vence).
    const maisRecente = new Map()
    for (const p of processamentos) {
      if (p.tipo_documento !== 'extrato') continue
      if (!fontesDestaSessao.current.has(p.fonte_id)) continue
      // Pula status j totalmente processados (sem pendencias de promocao).
      // 'processado_com_pendencias' ainda tem itens reconhecidos elegiveis
      // que devem ser promovidos automaticamente.
      if (p.status === 'processado') continue
      const atual = maisRecente.get(p.fonte_id)
      if (!atual || Number(p.tentativa || 0) > Number(atual.tentativa || 0)) {
        maisRecente.set(p.fonte_id, p)
      }
    }

    let vivo = true
    for (const p of maisRecente.values()) {
      const chave = `${p.id}:${p.tentativa || 1}`
      if (guarda.current[chave]) continue
      guarda.current[chave] = true
      salvarGuarda(guarda.current)

      setAutomatico((atual) => ({ ...atual, [p.id]: { executando: true } }))

      // Nunca deixa Promise rejeitada sem tratamento.
      Promise.resolve()
        .then(() => processarExtratoAutomaticamente(p.id, { podeAprovar }))
        .then((res) => {
          if (!vivo) return
          setAutomatico((atual) => ({ ...atual, [p.id]: { executando: false, ...res } }))
          if (typeof atualizarRef.current === 'function') atualizarRef.current()
          avisarAtualizacaoFluxo()
        })
        .catch((e) => {
          if (!vivo) return
          setAutomatico((atual) => ({
            ...atual,
            [p.id]: { executando: false, ok: false, mensagem: `Falha no fluxo automático: ${e?.message || e}` },
          }))
        })
    }

    return () => { vivo = false }
  }, [processamentos, aberto, podeAprovar])

  return { automatico, registrarFonte }
}
