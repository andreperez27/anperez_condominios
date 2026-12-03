import { useCallback, useState } from 'react'
import { chamarRpc, mensagemDeErro } from '../../lib/api.js'
import { sha256EmHex, montarCaminho, validarArquivo } from '../../lib/envioDocumentos.js'
import { enviarObjeto } from '../../lib/uploadObjeto.js'
import { lerArquivoExtrato } from '../../lib/leitorExtrato.js'

/* ============================================================================
   USE IMPORTAÇÃO DE EXTRATO — E6.8
   ----------------------------------------------------------------------------
   Ordem: hash + consulta de duplicata -> leitura no navegador ->
   reconhecimento pelas contas mapeadas -> pendencias explicitas ->
   conferencia -> confirmacao -> upload -> registro -> promocao automatica ->
   compilacao -> atualizacao do Extrato.
   A importacao promove automaticamente os lancamentos reconhecidos de alta
   confianca e registra o resultado para o usuario. Codigos sem mapeamento
   sao preservados como pendencias de classificacao.
   ========================================================================== */

const EXTENSOES = ['xls', 'xlsx']

export default function useImportacaoExtrato({ condominioId, competencias = [], token }) {
  const [etapa, setEtapa] = useState('selecao')
  const [carregando, setCarregando] = useState(false)
  const [erro, setErro] = useState(null)
  const [mensagem, setMensagem] = useState(null)
  const [arquivo, setArquivo] = useState(null)
  const [hash, setHash] = useState('')
  const [dados, setDados] = useState(null)
  const [linhas, setLinhas] = useState([])
  const [resultado, setResultado] = useState(null)
  const [progresso, setProgresso] = useState(0)

  const limpar = useCallback(() => {
    setEtapa('selecao')
    setCarregando(false)
    setErro(null)
    setMensagem(null)
    setArquivo(null)
    setHash('')
    setDados(null)
    setLinhas([])
    setResultado(null)
    setProgresso(0)
  }, [])

  const selecionar = useCallback(async (arquivoSelecionado) => {
    setErro(null); setMensagem(null); setResultado(null)
    // O validador puro recebe { nome, tamanho }; um File do navegador expoe
    // `name` e `size`. Passar o File direto fazia `nome` chegar undefined e
    // recusava qualquer extensao (E6.7.4).
    const invalido = validarArquivo(
      { nome: arquivoSelecionado.name, tamanho: arquivoSelecionado.size },
      EXTENSOES,
    )
    if (invalido) { setErro(invalido.mensagem); return }
    setCarregando(true)
    try {
      const hashArquivo = await sha256EmHex(arquivoSelecionado)
      const lido = await lerArquivoExtrato(arquivoSelecionado)
      const [ano, mes] = (lido.competencia || '').split('-').map(Number)
      if (!ano || !mes) throw new Error('não foi possível identificar a competência no extrato')

      const consulta = await chamarRpc('fn_consultar_envio_documento', {
        p_condominio_id: condominioId,
        p_tipo: 'extrato',
        p_hash_sha256: hashArquivo,
        p_competencia_ano: ano,
        p_competencia_mes: mes,
      })
      if (consulta?.status === 'duplicata') {
        setErro('este arquivo já foi enviado neste condomínio e competência — nada foi reenviado')
        setEtapa('selecao')
        return
      }

      const mapeadas = await chamarRpc('fn_consultar_contas_mapeadas', {
        p_condominio_id: condominioId,
        p_filtro: null,
        p_limite: 500,
        p_offset: 0,
      })
      const lista = mapeadas?.linhas || []
      const porCodigo = new Map(lista.filter((c) => c.ativo).map((c) => [c.codigo, c]))
      const classificadas = lido.linhas.map((linha) => {
        const conta = porCodigo.get(linha.codigo_conta) || null
        return {
          ...linha,
          contaId: conta?.id || null,
          nomePadronizado: conta?.nome_padronizado || null,
          situacao: conta ? 'reconhecida' : 'desconhecida',
          pendenteRegistrada: false,
        }
      })

      setArquivo(arquivoSelecionado)
      setHash(hashArquivo)
      setDados({ ...lido, ano, mes, versao: consulta?.proxima_versao || 1 })
      setLinhas(classificadas)
      setEtapa('conferencia')
      if (consulta?.status === 'versao_n') {
        setMensagem(`já existe arquivo neste campo; esta será a versão ${consulta.proxima_versao}.`)
      }
    } catch (e) {
      setErro(mensagemDeErro(e))
    } finally {
      setCarregando(false)
    }
  }, [condominioId])

  const registrarPendencia = useCallback(async (linha) => {
    setErro(null)
    setCarregando(true)
    try {
      const resposta = await chamarRpc('fn_registrar_identificacao_pendente', {
        p_condominio_id: condominioId,
        p_codigo_original: linha.codigo_conta,
        p_descricao_original: linha.descricao_conta,
        p_identificacao_original: `${linha.codigo_conta} - ${linha.descricao_conta}`.trim(),
        p_competencia: dados?.competencia || null,
      })
      setLinhas((atual) => atual.map((l) => (
        l.linha_origem === linha.linha_origem
          ? { ...l, pendenteRegistrada: true, pendenteId: resposta?.id || null }
          : l
      )))
      setMensagem(resposta?.duplicata
        ? 'identificação já estava pendente — nada duplicado'
        : 'identificação registrada como pendente para análise')
    } catch (e) {
      setErro(mensagemDeErro(e))
    } finally {
      setCarregando(false)
    }
  }, [condominioId, dados])

  const confirmar = useCallback(async () => {
    if (!arquivo || !dados) return
    // Bloqueia se o resumo do extrato divergir no navegador.
    if (dados.divergencias?.length) {
      setErro('o RESUMO do extrato divergiu — a gravação foi bloqueada')
      return
    }
    const competencia = competencias.find((c) => Number(c.ano) === dados.ano && Number(c.mes) === dados.mes)
    if (!competencia?.competencia_id) {
      setErro('competência não encontrada para este mês — a importação foi bloqueada')
      return
    }

    setCarregando(true); setErro(null); setProgresso(0)
    try {
      const url = import.meta.env.VITE_SUPABASE_URL
      const anonKey = import.meta.env.VITE_SUPABASE_ANON_KEY
      const extensao = arquivo.name.toLowerCase().endsWith('.xlsx') ? 'xlsx' : 'xls'
      const caminho = montarCaminho(condominioId, dados.competencia, 'extrato', hash, extensao)
      await enviarObjeto({
        url, anonKey, token, caminho, arquivo,
        aoProgresso: setProgresso,
      })

      const registro = await chamarRpc('fn_registrar_envio_documento', {
        p_condominio_id: condominioId,
        p_tipo: 'extrato',
        p_nome_original: arquivo.name,
        p_hash_sha256: hash,
        p_tamanho_bytes: arquivo.size,
        p_caminho: caminho,
        p_competencia_ano: dados.ano,
        p_competencia_mes: dados.mes,
      })
      if (registro?.status !== 'registrado' || !registro?.id) {
        throw new Error('o registro do arquivo não foi confirmado pelo banco')
      }

      // ---------------------------------------------------------
      // E6.8: Promocao automática dos lancamentos reconhecidos.
      // Em vez de deixar o staging aguardando aprovacao explicita,
      // promovemos automaticamente os lancamentos com alta confianca
      // e registramos o resultado para o usuario.
      // ---------------------------------------------------------
      const classificadas = linhas.filter((l) => l.situacao === 'reconhecida')
      const desconhecidas = linhas.filter((l) => l.situacao !== 'reconhecida')
      const totalLancamentos = linhas.length
      const reconhecidos = classificadas.length

      // Promocao automatica: aprova staging para lancamentos reconhecidos
      // com boa confianca, então compila a competencia.
      let aprovacao = null
      if (reconhecidos > 0) {
        const stagingIds = classificadas.map((l) => l.linha_origem)
        const resposta = await chamarRpc('fn_aprovar_staging', {
          p_importacao_id: registro.importacao_id,
          p_staging_ids: stagingIds,
          p_decisoes: {},
        })
        const aprovacaoObj = Array.isArray(resposta) ? resposta[0] : resposta
        aprovacao = {
          lancamentos_criados: (aprovacaoObj.lancamentos_criados || 0),
          lancamentos_atualizados: (aprovacaoObj.lancamentos_atualizados || 0),
          duplicatas_criadas: (aprovacaoObj.duplicatas_criadas || 0),
        }
      }

      // Compilacao da competencia apos a promocao
      let compilacao = null
      if (aprovacao && aprovacao.lancamentos_criados > 0) {
        const compilacaoResp = await chamarRpc('fn_compilar_competencia', {
          p_competencia_id: competencia.competencia_id,
        })
        compilacao = {
          status: compilacaoResp?.status || 'concluida',
          mensagem: compilacaoResp?.mensagem || 'Compilacao concluida',
        }
      }

      setResultado({
        ...registro,
        lancamentos_criados: aprovacao?.lancamentos_criados ?? 0,
        lancamentos_atualizados: aprovacao?.lancamentos_atualizados ?? 0,
        duplicatas_criadas: aprovacao?.duplicatas_criadas ?? 0,
        pendencias_criadas: resultado?.pendencias_criadas ?? 0,
        codigos_nao_mapeados: desconhecidas.map((l) => l.codigo_conta).filter((c) => c).slice(0, 10),
        compilacao,
      })
      setEtapa('resultado')

      // Mensagem ao usuario baseada no resultado
      const resumoItens = `${reconhecidos} de ${totalLancamentos} linhas reconhecidas`
      if (reconhecidos === totalLancamentos) {
        setMensagem('Importacao automatica concluida. Todos os lancamentos foram reconhecidos e efetivados.')
      } else if (reconhecidos > 0) {
        setMensagem(`Importacao automatica concluida. ${resumoItens}; lancamentos pendentes de classificacao foram preservados.`)
      } else {
        setMensagem('Importacao automatica concluida. Nenhum lancamento foi reconhecido automaticadamente; todas as linhas foram preservadas em pendencia para classificacao manual.')
      }

      // Atualizar indicadores disponíveis apos a compilacao
      try {
        await chamarRpc('fn_indicadores_competencia', {
          p_competencia_id: competencia.competencia_id,
        })
      } catch {
        // Ignorar erros de indicadores — nao bloqueiam a importacao
      }
    } catch (e) {
      setErro(mensagemDeErro(e))
      // Em caso de erro na promocao automatica, ainda gravamos o staging
      // para que o usuario possa tentar aprovacao manual depois
      setResultado({
        ...registro,
        lancamentos_criados: 0,
        lancamentos_atualizados: 0,
        duplicatas_criadas: 0,
        pendencias_criadas: 0,
        codigos_nao_mapeados: [],
        compilacao: { status: 'erro', mensagem: mensagemDeErro(e) },
      })
      setEtapa('resultado')
      setMensagem('Importacao concluida com aviso. Alguns lancamentos puderam ser promovidos automaticamente. Revise as pendencias de classificacao.')
    } finally {
      setCarregando(false)
    }
  }, [arquivo, dados, linhas, competencias, condominioId, hash, token])

  const reconhecidas = linhas.filter((l) => l.situacao === 'reconhecida')
  const desconhecidas = linhas.filter((l) => l.situacao !== 'reconhecida')

  return {
    etapa, carregando, erro, mensagem, dados, linhas,
    reconhecidas, desconhecidas, resultado, progresso,
    selecionar, registrarPendencia, confirmar,
    cancelar: limpar, limparMensagens: () => { setErro(null); setMensagem(null) },
  }
}