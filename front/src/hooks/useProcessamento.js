import { useCallback, useEffect, useRef, useState } from 'react'
import { iniciarProcessamento, listarProcessamento, EM_ANDAMENTO } from '../lib/processamento.js'

/* Acompanha o processamento dos documentos enviados. Somente leitura, salvo
   quando o usuario clica explicitamente em reprocessar. */
export function useProcessamento(condominioId, competenciaId) {
  const [itens, setItens] = useState([])
  const [erro, setErro] = useState(null)
  const [carregando, setCarregando] = useState(false)
  const timer = useRef(null)

  const carregar = useCallback(async () => {
    if (!condominioId) return
    try {
      setItens(await listarProcessamento(condominioId, competenciaId || null))
      setErro(null)
    } catch (e) {
      setErro(e.message)
    }
  }, [condominioId, competenciaId])

  useEffect(() => {
    carregar()
    return () => { if (timer.current) clearTimeout(timer.current) }
  }, [carregar])

  useEffect(() => {
    if (!itens.some((i) => EM_ANDAMENTO.has(i.status))) return undefined
    timer.current = setTimeout(carregar, 4000)
    return () => { if (timer.current) clearTimeout(timer.current) }
  }, [itens, carregar])

  const reprocessar = useCallback(async (fonteId) => {
    if (!fonteId) return
    setCarregando(true); setErro(null)
    try {
      await iniciarProcessamento(fonteId, { forcar: true })
      await carregar()
    } catch (e) {
      setErro(e.message)
    } finally {
      setCarregando(false)
    }
  }, [carregar])

  return { itens, erro, carregando, reprocessar, recarregar: carregar }
}
