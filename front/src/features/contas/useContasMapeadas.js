import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { chamarRpc, mensagemDeErro } from '../../lib/api.js'

/* ============================================================================
   USE CONTAS MAPEADAS — B.2C
   ----------------------------------------------------------------------------
   O front apenas chama as RPCs da B.2B. Toda validacao, autorizacao,
   integridade e auditoria continuam no banco.
   ========================================================================== */

const LIMITE = 100

const vazio = { contas: [], pendentes: [], totalContas: 0, totalPendentes: 0 }

export default function useContasMapeadas(condominioId, papeis = []) {
  const [dados, setDados] = useState(vazio)
  const [filtro, setFiltro] = useState('')
  const [carregando, setCarregando] = useState(false)
  const [operando, setOperando] = useState(false)
  const [erro, setErro] = useState(null)
  const [mensagem, setMensagem] = useState(null)

  const podeAdministrar =
    papeis.includes('auditor') || papeis.includes('sindico')

  const recarregar = useCallback(
    async (filtroAtual = filtro) => {
      if (!condominioId) return
      setCarregando(true)
      setErro(null)
      try {
        const [respContas, respPendentes] = await Promise.all([
          chamarRpc('fn_consultar_contas_mapeadas', {
            p_condominio_id: condominioId,
            p_filtro: filtroAtual || null,
            p_limite: LIMITE,
            p_offset: 0,
          }),
          chamarRpc('fn_consultar_identificacoes_pendentes', {
            p_condominio_id: condominioId,
            p_limite: LIMITE,
            p_offset: 0,
          }),
        ])
        setDados({
          contas: respContas?.linhas || [],
          pendentes: respPendentes?.linhas || [],
          totalContas: Number(respContas?.total || 0),
          totalPendentes: Number(respPendentes?.total || 0),
        })
      } catch (e) {
        setErro(mensagemDeErro(e))
      } finally {
        setCarregando(false)
      }
    },
    [condominioId, filtro],
  )

  // A ref evita recarregar quando apenas o filtro muda: a troca de filtro ja
  // chama recarregar(texto) em `buscar`, sem duplicar a requisicao.
  const recarregarRef = useRef(recarregar)
  recarregarRef.current = recarregar

  useEffect(() => {
    setFiltro('')
    setDados(vazio)
    setErro(null)
    setMensagem(null)
    if (condominioId) recarregarRef.current('')
  }, [condominioId])

  const buscar = useCallback(
    (texto) => {
      setFiltro(texto)
      recarregar(texto)
    },
    [recarregar],
  )

  const executar = useCallback(
    async (nome, argumentos, textoSucesso) => {
      setOperando(true)
      setErro(null)
      setMensagem(null)
      try {
        const resultado = await chamarRpc(nome, argumentos)
        setMensagem(textoSucesso)
        await recarregar(filtro)
        return resultado
      } catch (e) {
        setErro(mensagemDeErro(e))
        return null
      } finally {
        setOperando(false)
      }
    },
    [filtro, recarregar],
  )

  /** Opcoes de fundo derivadas das contas ja mapeadas (somente leitura). */
  const fundos = useMemo(() => {
    const mapa = new Map()
    for (const conta of dados.contas) {
      if (conta.fundo_id && !mapa.has(conta.fundo_id)) {
        mapa.set(conta.fundo_id, conta.nome_padronizado || conta.descricao_origem || 'Fundo')
      }
    }
    return [...mapa].map(([id, nome]) => ({ id, nome }))
  }, [dados.contas])

  const acoes = useMemo(
    () => ({
      criarConta: (valores) =>
        executar(
          'fn_criar_conta_mapeada',
          {
            p_condominio_id: condominioId,
            p_codigo: valores.codigo,
            p_descricao_origem: valores.descricao,
            p_fundo_id: valores.fundoId,
            p_rubrica_id: valores.rubricaId || null,
            p_nome_padronizado: valores.nomePadronizado || null,
            p_instituicao_financeira: valores.instituicao || null,
            p_tipo_conta: valores.tipoConta || 'nao_identificado',
          },
          'Conta mapeada criada.',
        ),
      editarConta: (conta, valores) =>
        executar(
          'fn_editar_conta_mapeada',
          {
            p_condominio_id: condominioId,
            p_conta_origem_id: conta.id,
            p_fundo_id: valores.fundoId || null,
            p_rubrica_id: valores.rubricaId || null,
            p_instituicao_financeira: valores.instituicao || null,
            p_tipo_conta: valores.tipoConta || null,
          },
          'Conta mapeada atualizada.',
        ),
      renomearConta: (conta, nome) =>
        executar(
          'fn_renomear_conta_mapeada',
          {
            p_condominio_id: condominioId,
            p_conta_origem_id: conta.id,
            p_nome_padronizado: nome,
          },
          'Nome padronizado atualizado.',
        ),
      adicionarIdentificacao: (conta, valores) =>
        executar(
          'fn_adicionar_identificacao_conta',
          {
            p_condominio_id: condominioId,
            p_conta_origem_id: conta.id,
            p_identificacao_original: valores.identificacao,
            p_codigo_original: valores.codigo,
            p_descricao_original: valores.descricao,
            p_apelido: valores.apelido || null,
          },
          'Identificação associada à conta.',
        ),
      adicionarApelido: (conta, valores) =>
        executar(
          'fn_adicionar_apelido_conta',
          {
            p_condominio_id: condominioId,
            p_conta_origem_id: conta.id,
            p_apelido: valores.apelido,
            p_identificacao_original: valores.identificacao,
          },
          'Apelido salvo.',
        ),
      desativarIdentificacao: (id) =>
        executar(
          'fn_desativar_identificacao_conta',
          { p_condominio_id: condominioId, p_identificacao_id: id },
          'Identificação desativada.',
        ),
      reativarIdentificacao: (id) =>
        executar(
          'fn_reativar_identificacao_conta',
          { p_condominio_id: condominioId, p_identificacao_id: id },
          'Identificação reativada.',
        ),
      desativarConta: (conta) =>
        executar(
          'fn_desativar_conta_mapeada',
          { p_condominio_id: condominioId, p_conta_origem_id: conta.id },
          'Conta mapeada desativada.',
        ),
      associarPendente: (pendente, contaId) =>
        executar(
          'fn_associar_identificacao_pendente',
          {
            p_condominio_id: condominioId,
            p_identificacao_id: pendente.id,
            p_conta_origem_id: contaId,
          },
          'Identificação associada à conta escolhida.',
        ),
      criarContaParaPendente: async (pendente, valores) => {
        const criada = await acoes.criarConta({
          codigo: pendente.codigo_original,
          descricao: pendente.descricao_original,
          fundoId: valores.fundoId,
          nomePadronizado: valores.nomePadronizado,
          tipoConta: valores.tipoConta,
          instituicao: valores.instituicao,
        })
        if (!criada?.id) return null
        return acoes.associarPendente(pendente, criada.id)
      },
    }),
    [condominioId, executar],
  )

  return {
    ...dados,
    filtro,
    carregando,
    operando,
    erro,
    mensagem,
    podeAdministrar,
    fundos,
    buscar,
    recarregar,
    limparMensagens: () => {
      setErro(null)
      setMensagem(null)
    },
    acoes,
  }
}
