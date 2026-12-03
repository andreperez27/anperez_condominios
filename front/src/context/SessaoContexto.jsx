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
        const lista = (dados || []).map((c) => ({
          id: c.condominio_id,
          nome: c.nome,
          cidade: c.cidade,
          uf: c.uf,
        }))
        // `v_meus_condominios` nao tem ORDER BY. Ordenar no front evita que
        // um condominio de testes vazio seja escolhido por acaso no primeiro
        // acesso. A ultima escolha do usuario e' preservada por sessao.
        const ordenada = [...lista].sort((a, b) =>
          String(a.nome ?? '').localeCompare(String(b.nome ?? ''), 'pt-BR'),
        )
        const chave = `anperez:condominio-ativo:${sessao?.user?.id ?? ''}`
        let salvo = null
        try {
          salvo = globalThis.localStorage?.getItem(chave) ?? null
        } catch {
          salvo = null
        }
        const inicial = ordenada.find((c) => c.id === salvo)?.id ?? ordenada[0]?.id
        setCondominios(ordenada)
        if (inicial) {
          setCondominioAtivo((atual) => atual ?? inicial)
        }
      } catch (e) {
        if (vivo) setErro(e)
      } finally {
        if (vivo) setListaParaSessao(sessao?.user?.id ?? null)
      }
    })()
    return () => {
      vivo = false
    }
  }, [sessao, condominioAtivo])

  // Persiste a escolha do condominio por usuario (somente preferencia local).
  useEffect(() => {
    if (!sessao?.user?.id || !condominioAtivo) return
    try {
      globalThis.localStorage?.setItem(
        `anperez:condominio-ativo:${sessao.user.id}`,
        condominioAtivo,
      )
    } catch {
      // Ambiente sem localStorage (teste/privacidade): segue sem persistir.
    }
  }, [condominioAtivo, sessao?.user?.id])

  // Identifica quando o condomínio muda para limpar estado stale.
  useEffect(() => {
    // Quando condominioAtivo muda, zera competencias e selecao para
    // forcar recalcculo isolado ao novo condomínio.
    if (!sessao || !condominioAtivo) {
      setCompetencias([])
      setCompetenciaAtiva(null)
      return undefined
    }
    // Verifica se o condomínio mudou comparando com o ultimo armazenado.
    const ultimoCondominio = localStorage.getItem('anperez:ultimo-condominio-id')
    if (ultimoCondominio !== condominioAtivo?.toString() && ultimoCondominio !== null) {
      // O condomínio mudou — zera estado antigo para evitar stale data.
      setCompetencias([])
      setCompetenciaAtiva(null)
    }
    // Atualiza o ultimo condomínio armazenado.
    try {
      localStorage.setItem('anperez:ultimo-condominio-id', condominioAtivo?.toString() ?? '')
    } catch {}
  }, [sessao, condominioAtivo])

  // Competencias do condominio ativo.
  //
  // ETAPA D: o seletor lista as competencias que TEM DADO no condomínio
  // atualmente selecionado. Todas as consultas consideram condominioAtivo,
  // nunca reutilizam resultados de consultas anteriores ou de outro condomínio.
  // A seleção automática escolhe a competencia mais recente do condomínio
  // atual. Se nao houver competencias disponíveis, apresenta estado vazio.
  // A interface nunca mostra competência de outro condomínio ou de sessão
  // anterior.
  useEffect(() => {
    let vivo = true
    if (!sessao || !condominioAtivo) {
      setCompetencias([])
      setCompetenciaAtiva(null)
      return undefined
    }
    ;(async () => {
      try {
        // 1. Buscar competencias das views de cobertura e saldos (balancete)
        // TODAS as queries consideram condominioAtivo — isolamento por condomínio.
        const [cobertura, saldos] = await Promise.all([
          lerView(
            'v_cobertura_competencias',
            'ano, mes, competencia_id, data_inicio, data_fim, status',
            { condominioId: condominioAtivo, limite: 1000 },
          ),
          lerView(
            'v_saldos_fundos_competencia',
            'ano, mes, competencia_id',
            { condominioId: condominioAtivo, limite: 2000 },
          ),
        ])
        if (!vivo) return

        const vistas = new Map()
        for (const linha of cobertura || []) {
          if (!vistas.has(linha.competencia_id)) {
            vistas.set(linha.competencia_id, {
              id: linha.competencia_id,
              ano: linha.ano,
              mes: linha.mes,
              dataInicio: linha.data_inicio,
              dataFim: linha.data_fim,
              temDocumento: false,
              temSaldo: false,
            })
          }
          // Um documento que NAO esta 'sem fonte' e' um documento que chegou.
          if (linha.status && linha.status !== 'sem_fonte') {
            vistas.get(linha.competencia_id).temDocumento = true
          }
        }
        for (const linha of saldos || []) {
          const vista = vistas.get(linha.competencia_id)
          if (vista) vista.temSaldo = true
        }

        // 2. ADICIONAL: também incluir competencias que tenham lancamentos
        // aprovados (extrato processado), mesmo sem balancete. Isso permite
        // que o extrato analitico fique disponivel imediatamente apos a
        // promocao e aprovacao do extrato, sem aguardar o balancete.
        // A query filtram por condominioAtivo — isolamento por condomínio.
        let lancamentosComCompetencia = {}
        try {
          const { data: lancamentos } = await supabase
            .from('lancamentos')
            .select('competencia_id')
            .eq('condominio_id', condominioAtivo)
            .eq('status', 'ativo')
          if (lancamentos && lancamentos.length > 0) {
            for (const l of lancamentos) {
              const cid = l.competencia_id
              if (!lancamentosComCompetencia[cid]) {
                lancamentosComCompetencia[cid] = { ano: l.ano, mes: l.mes }
                // Buscar also the competencia detail
                const { data: comp } = await supabase
                  .from('competencias')
                  .select('ano, mes')
                  .eq('id', cid)
                  .single()
                if (comp) {
                  lancamentosComCompetencia[cid].ano = comp.ano
                  lancamentosComCompetencia[cid].mes = comp.mes
                }
              }
            }
          }
        } catch (e) {
          // Se der erro na query de lancamentos, continua sem esse adicional
          // (nao quebra a funcionalidade principal de balancete)
        }

        // 3. Compor a lista final: inclui-se tanto as competencias das views
        //    (balancete) quanto as que têm lancamentos aprovados (extrato)
        // TODAS as competencias foram filtradas por condominioAtivo — isolamento.
        const vistasSet = new Set()
        for (const linha of cobertura || []) {
          vistasSet.add(linha.competencia_id)
        }
        for (const linha of saldos || []) {
          vistasSet.add(linha.competencia_id)
        }

        const lista = []
        // Primeiro: competencias das views (com dados de balancete)
        for (const vista of vistas.values()) {
          if (!vista.temDocumento && !vista.temSaldo) continue
          const cid = vista.id
          if (lancamentosComCompetencia[cid]) {
            // Já tem do balancete, mas também tem dados de lancamento
            lista.push({
              id: cid,
              ano: lancamentosComCompetencia[cid].ano !== undefined ? lancamentosComCompetencia[cid].ano : vista.ano,
              mes: lancamentosComCompetencia[cid].mes !== undefined ? lancamentosComCompetencia[cid].mes : vista.mes,
              dataInicio: vista.dataInicio,
              dataFim: vista.dataFim,
            })
          } else if (vista.temDocumento || vista.temSaldo) {
            lista.push({
              id: vista.id,
              ano: vista.ano,
              mes: vista.mes,
              dataInicio: vista.dataInicio,
              dataFim: vista.dataFim,
            })
          }
        }
        // Depois: competencias que SO têm lancamentos aprovados (sem balancete)
        for (const [cid, info] of Object.entries(lancamentosComCompetencia)) {
          // Evitar duplicatas com competencias ja adicionadas
          const jaExiste = lista.some((l) => l.id === cid)
          if (!jaExiste) {
            lista.push({
              id: cid,
              ano: info.ano,
              mes: info.mes,
              dataInicio: null,
              dataFim: null,
            })
          }
        }
        lista.sort((a, b) => (a.ano === b.ano ? a.mes - b.mes : a.ano - b.ano))
        setCompetencias(lista)
        // A competencia ativa deve ser a mais RECENTE do condomínio atual.
        // Se a selecao atual nao existe mais na nova lista (mudanca de condomínio
        // ou sessao), escolhe-se a mais recente da nova lista, ou null se vazia.
        const novaSelecao = lista.length ? lista[lista.length - 1].id : null
        // Se a competencia atual nao existe mais na lista (mudanca de condomínio),
        // ou se nao houver competencias, zera para a nova selecao automatica.
        // Se a competencia atual ainda existe, mantem-se (selecao manual).
        setCompetenciaAtiva((atual) => {
          // Se a competencia atual nao existe mais na lista (mudanca de condominio
          // ou sessao), ou se nao houver competencias, usa-se a nova selecao.
          if (!atual || !lista.some((c) => c.id === atual)) {
            return novaSelecao
          }
          // Se a competencia atual ainda esta na lista, mantem-a (selecao manual).
          return atual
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