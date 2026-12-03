import { useCallback, useState } from 'react'
import {
  aprovarStaging,
  promoverProcessamento,
  rejeitarStaging,
  resumoAprovacao,
  resumoPromocao,
  resumoRejeicao,
} from '../lib/promocaoAprovacao.js'
import { avisarAtualizacaoFluxo } from '../lib/atualizacaoFluxo.js'

/* Estado das operações explícitas (E6.7.7). Cada processamento guarda o seu
   próprio resultado para que a tela possa mostrar promovidos, pendentes,
   aprovados, rejeitados e decisões — sem aprovar nada automaticamente. */
export function usePromocaoAprovacao({ aoAtualizar } = {}) {
  const [promovendo, setPromovendo] = useState(null)
  const [aprovando, setAprovando] = useState(null)
  const [rejeitando, setRejeitando] = useState(null)
  const [erro, setErro] = useState(null)
  const [resultados, setResultados] = useState({})
  const [selecionados, setSelecionados] = useState({})

  const mesclar = useCallback((processamentoId, parcial) => {
    setResultados((atual) => ({
      ...atual,
      [processamentoId]: { ...(atual[processamentoId] || {}), ...parcial },
    }))
  }, [])

  const recarregarTudo = useCallback(() => {
    if (typeof aoAtualizar === 'function') aoAtualizar()
    // Os dados do painel/Extrato vêm de lancamentos; só mudam depois da
    // aprovação. O aviso recarrega as telas abertas sem recalcular nada aqui.
    avisarAtualizacaoFluxo()
  }, [aoAtualizar])

  const promover = useCallback(async (processamentoId, decisoes = {}) => {
    if (!processamentoId) return null
    setPromovendo(processamentoId)
    setErro(null)
    try {
      const retorno = await promoverProcessamento(processamentoId, decisoes)
      const mensagem = resumoPromocao(retorno)
      // Limpa a seleção antiga: uma nova promoção gera novos ids de staging.
      setSelecionados((atual) => ({ ...atual, [processamentoId]: [] }))
      mesclar(processamentoId, { promocao: retorno, mensagem })
      if (!retorno.sucesso && !retorno.semEfeito) setErro(mensagem)
      if (retorno.sucesso && typeof aoAtualizar === 'function') aoAtualizar()
      return retorno
    } catch (e) {
      const mensagem = e?.message || 'falha ao promover'
      setErro(mensagem)
      mesclar(processamentoId, { mensagem })
      return null
    } finally {
      setPromovendo(null)
    }
  }, [aoAtualizar, mesclar])

  const aprovar = useCallback(async (processamentoId, importacaoId, stagingIds, decisoes = {}) => {
    if (!processamentoId || !importacaoId) return null
    setAprovando(processamentoId)
    setErro(null)
    try {
      const retorno = await aprovarStaging(importacaoId, stagingIds, decisoes)
      const mensagem = resumoAprovacao(retorno)
      mesclar(processamentoId, { aprovacao: retorno, mensagemAprovacao: mensagem })
      if (!retorno.sucesso) setErro(mensagem)
      if (retorno.sucesso) recarregarTudo()
      return retorno
    } catch (e) {
      const mensagem = e?.message || 'falha ao aprovar'
      setErro(mensagem)
      mesclar(processamentoId, { mensagemAprovacao: mensagem })
      return null
    } finally {
      setAprovando(null)
    }
  }, [mesclar, recarregarTudo])

  const rejeitar = useCallback(async (processamentoId, importacaoId, stagingIds, motivo) => {
    if (!processamentoId || !importacaoId) return null
    setRejeitando(processamentoId)
    setErro(null)
    try {
      const retorno = await rejeitarStaging(importacaoId, stagingIds, motivo)
      const mensagem = resumoRejeicao(retorno)
      mesclar(processamentoId, { rejeicao: retorno, mensagemRejeicao: mensagem })
      if (!retorno.sucesso) setErro(mensagem)
      if (retorno.sucesso) {
        setSelecionados((atual) => ({ ...atual, [processamentoId]: [] }))
        recarregarTudo()
      }
      return retorno
    } catch (e) {
      const mensagem = e?.message || 'falha ao rejeitar'
      setErro(mensagem)
      mesclar(processamentoId, { mensagemRejeicao: mensagem })
      return null
    } finally {
      setRejeitando(null)
    }
  }, [mesclar, recarregarTudo])

  const alternarSelecao = useCallback((processamentoId, stagingId) => {
    setSelecionados((atual) => {
      const lista = atual[processamentoId] || []
      return {
        ...atual,
        [processamentoId]: lista.includes(stagingId)
          ? lista.filter((id) => id !== stagingId)
          : [...lista, stagingId],
      }
    })
  }, [])

  const limparSelecao = useCallback((processamentoId) => {
    setSelecionados((atual) => ({ ...atual, [processamentoId]: [] }))
  }, [])

  return {
    promover,
    aprovar,
    rejeitar,
    alternarSelecao,
    limparSelecao,
    selecionados,
    promovendo,
    aprovando,
    rejeitando,
    erro,
    resultados,
  }
}
