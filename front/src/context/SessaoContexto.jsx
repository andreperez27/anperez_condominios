import { createContext, useContext, useEffect, useMemo, useState, useCallback } from 'react'
import { supabase } from '../lib/supabaseClient.js'
import { chamarRpc, lerView } from '../lib/api.js'

/* ============================================================================
   SESSAO — sessao do Auth + condominios do usuario + papeis no condominio ativo.
   ----------------------------------------------------------------------------
   O contexto e a UNICA fonte de "quem sou eu e onde estou". O banco e a
   autoridade: `fn_condominios_do_usuario()` e `fn_papeis_do_usuario(cond)`
   sao as fontes; a UI apenas esconde o que o papel nao permite.
   ========================================================================== */

const Contexto = createContext(null)

export function SessaoContexto({ children }) {
  const [sessao, setSessao] = useState(null)
  const [carregando, setCarregando] = useState(true)
  const [condominios, setCondominios] = useState([])
  // `listaParaSessao` = o id da sessao CUJA lista de condominios ja
  // terminou de carregar. Sem ela, a interface confundiria "ainda
  // carregando" com "conta sem vinculo" e mandaria o usuario para a tela
  // errada (ou mostraria a lista da sessao anterior).
  const [listaParaSessao, setListaParaSessao] = useState(null)
  const [condominioAtivo, setCondominioAtivo] = useState(null)
  // Competencias do condominio ativo. O `id` e' o `uuid` que `fn_resumo`
  // exige — a interface NUNCA converte "AAAA-MM" em uuid por suposicao.
  const [competencias, setCompetencias] = useState([])
  const [competenciaAtiva, setCompetenciaAtiva] = useState(null)
  const [papeis, setPapeis] = useState([])
  const [erro, setErro] = useState(null)

  useEffect(() => {
    let vivo = true
    supabase.auth.getSession().then(({ data }) => {
      if (!vivo) return
      setSessao(data?.session ?? null)
      setCarregando(false)
    })
    const { data: listener } = supabase.auth.onAuthStateChange((_evento, nova) => {
      setSessao(nova)
    })
    return () => {
      vivo = false
      listener?.subscription?.unsubscribe()
    }
  }, [])

  // Condominios do usuario (a base do seletor).
  useEffect(() => {
    let vivo = true
    if (!sessao) {
      setCondominios([])
      setCondominioAtivo(null)
      setListaParaSessao(null)
      return undefined
    }
    ;(async () => {
      try {
        // A view `v_meus_condominios` devolve o condominio do proprio
        // usuario COM o nome (a RPC `fn_condominios_do_usuario` so devolve
        // o uuid, e a tabela `condominios` nao e legivel pelo papel
        // `authenticated`).
        const dados = await lerView(
          'v_meus_condominios',
          'condominio_id, nome, cidade, uf',
          { limite: 100 },
        )
        if (!vivo) return
        setCondominios(
          (dados || []).map((c) => ({
            id: c.condominio_id,
            nome: c.nome,
            cidade: c.cidade,
            uf: c.uf,
          })),
        )
      } catch (e) {
        if (vivo) setErro(e)
      } finally {
        if (vivo) setListaParaSessao(sessao?.user?.id ?? null)
      }
    })()
    return () => {
      vivo = false
    }
  }, [sessao])

  // Competencias do condominio ativo (`v_cobertura_competencias`): a view
  // devolve uma linha por FONTE de cada competencia — aqui ela e' reduzida
  // a uma linha por competencia (o `status` por fonte fica com a tela de
  // conciliacao, que e' quem precisa dele).
  useEffect(() => {
    let vivo = true
    if (!sessao || !condominioAtivo) {
      setCompetencias([])
      setCompetenciaAtiva(null)
      return undefined
    }
    ;(async () => {
      try {
        const linhas = await lerView(
          'v_cobertura_competencias',
          'ano, mes, competencia_id, data_inicio, data_fim',
          { condominioId: condominioAtivo, limite: 1000 },
        )
        if (!vivo) return
        const vistas = new Map()
        for (const linha of linhas || []) {
          if (!vistas.has(linha.competencia_id)) {
            vistas.set(linha.competencia_id, {
              id: linha.competencia_id,
              ano: linha.ano,
              mes: linha.mes,
              dataInicio: linha.data_inicio,
              dataFim: linha.data_fim,
            })
          }
        }
        const lista = [...vistas.values()].sort((a, b) =>
          a.ano === b.ano ? a.mes - b.mes : a.ano - b.ano,
        )
        setCompetencias(lista)
        // A competencia ativa e a mais RECENTE com dados; se a selecionada
        // nao existe no novo condominio, troca por ela.
        setCompetenciaAtiva((atual) => {
          if (atual && lista.some((c) => c.id === atual)) return atual
          return lista.length ? lista[lista.length - 1].id : null
        })
      } catch (e) {
        if (vivo) setErro(e)
      }
    })()
    return () => {
      vivo = false
    }
  }, [sessao, condominioAtivo])

  // Papeis no condominio ativo.
  useEffect(() => {
    let vivo = true
    if (!sessao || !condominioAtivo) {
      setPapeis([])
      return undefined
    }
    ;(async () => {
      try {
        const dados = await chamarRpc('fn_papeis_do_usuario', {
          p_condominio_id: condominioAtivo,
        })
        if (!vivo) return
        // A RPC devolve `{ papel }` por linha; a interface usa o rotulo.
        setPapeis((Array.isArray(dados) ? dados : []).map((d) => d.papel ?? d))
      } catch (e) {
        if (vivo) setErro(e)
      }
    })()
    return () => {
      vivo = false
    }
  }, [sessao, condominioAtivo])

  const entrar = useCallback(async (email, senha) => {
    const { error } = await supabase.auth.signInWithPassword({ email, password: senha })
    if (error) throw error
  }, [])

  const sair = useCallback(async () => {
    await supabase.auth.signOut()
    setCondominios([])
    setCondominioAtivo(null)
    setCompetencias([])
    setCompetenciaAtiva(null)
    setPapeis([])
  }, [])

  const temPapel = useCallback((papel) => papeis.includes(papel), [papeis])

  // A lista vale apenas para a sessao que a carregou.
  const listaCarregada = sessao
    ? listaParaSessao === (sessao?.user?.id ?? null)
    : true

  const valor = useMemo(
    () => ({
      sessao,
      carregando,
      listaCarregada,
      erro,
      condominios,
      condominioAtivo,
      setCondominioAtivo,
      competencias,
      competenciaAtiva,
      setCompetenciaAtiva,
      papeis,
      temPapel,
      entrar,
      sair,
    }),
    [
      sessao,
      carregando,
      listaCarregada,
      erro,
      condominios,
      condominioAtivo,
      competencias,
      competenciaAtiva,
      papeis,
      temPapel,
      entrar,
      sair,
    ],
  )

  return <Contexto.Provider value={valor}>{children}</Contexto.Provider>
}

export function useSessao() {
  const ctx = useContext(Contexto)
  if (!ctx) throw new Error('useSessao precisa estar dentro de <SessaoContexto>')
  return ctx
}
