import { useCallback, useState } from 'react'
import { chamarRpc, mensagemDeErro } from '../../lib/api.js'
import { sha256EmHex, montarCaminho, validarArquivo } from '../../lib/envioDocumentos.js'
import { enviarObjeto } from '../../lib/uploadObjeto.js'
import { lerArquivoExtrato } from '../../lib/leitorExtrato.js'
import { aprovarStaging } from '../../lib/promocaoAprovacao.js'
import { avisarAtualizacaoFluxo } from '../../lib/atualizacaoFluxo.js'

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
    // A competencia pode ainda nao existir (banco zerado): quem a cria e' a RPC
    // de registro do arquivo, que devolve o id. A lista da sessao so serve de
    // reserva; nao bloqueamos a importacao por ela.
    const competenciaDaLista = competencias.find((c) => Number(c.ano) === dados.ano && Number(c.mes) === dados.mes)

    setCarregando(true); setErro(null); setMensagem(null); setProgresso(0)

    // Declaradas FORA do try: o catch precisa saber ate onde o fluxo chegou.
    let registro = null
    let importacao = null
    try {
      const url = import.meta.env.VITE_SUPABASE_URL
      const anonKey = import.meta.env.VITE_SUPABASE_ANON_KEY
      const extensao = arquivo.name.toLowerCase().endsWith('.xlsx') ? 'xlsx' : 'xls'
      const caminho = montarCaminho(condominioId, dados.competencia, 'extrato', hash, extensao)

      // 1) arquivo no Storage
      await enviarObjeto({ url, anonKey, token, caminho, arquivo, aoProgresso: setProgresso })

      // 2) registro da fonte (devolve o id da FONTE, nao da importacao)
      registro = await chamarRpc('fn_registrar_envio_documento', {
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

      const competenciaId = registro.competencia_id || competenciaDaLista?.competencia_id
      if (!competenciaId) {
        throw new Error('o banco não devolveu a competência deste extrato')
      }

      // 3) importacao: grava o STAGING e devolve importacao_id + ids de staging
      importacao = await chamarRpc('fn_importar_extrato_web', {
        p_condominio_id: condominioId,
        p_fonte_id: registro.id,
        p_competencia_id: competenciaId,
        p_layout: dados.layout,
        p_periodo_inicio: dados.periodoInicio,
        p_periodo_fim: dados.periodoFim,
        p_resumo: {
          saldo_inicial: dados.resumo.saldo_inicial,
          debito_total: dados.resumo.debito_total,
          credito_total: dados.resumo.credito_total,
          saldo_final: dados.resumo.saldo_final,
        },
        p_linhas: linhas.map((l) => ({
          linha_origem: l.linha_origem,
          texto_origem: l.texto_origem,
          data_lancamento: l.data_lancamento,
          data_vencimento: l.data_vencimento,
          codigo_conta: l.codigo_conta,
          descricao_conta: l.descricao_conta,
          historico: l.historico,
          documento: l.documento,
          unidade_numero: l.unidade_numero,
          valor: l.valor,
          tipo_movimento: l.tipo_movimento,
        })),
      })
      if (!importacao?.importacao_id) {
        throw new Error('a importação não devolveu o identificador esperado')
      }

      // 4) aprovacao SOMENTE dos itens mapeados (reconhecidos). Os demais
      //    ficam no staging como pendencia, nunca sao descartados.
      const mapeados = Array.isArray(importacao.staging_ids_mapeados)
        ? importacao.staging_ids_mapeados : []
      let aprovacao = { lancamentos_criados: 0, lancamentos_atualizados: 0, duplicatas_criadas: 0 }
      let avisoEtapa = null
      if (mapeados.length > 0) {
        try {
          const ap = await aprovarStaging(importacao.importacao_id, mapeados)
          aprovacao = {
            lancamentos_criados: Number(ap.lancamentos_criados || 0),
            lancamentos_atualizados: Number(ap.lancamentos_atualizados || 0),
            duplicatas_criadas: Number(ap.duplicatas_criadas || 0),
          }
        } catch (e) {
          avisoEtapa = `Os dados foram para o staging, mas a aprovação automática falhou: ${mensagemDeErro(e)}`
        }
      }

      // 5) compilacao da competencia (so se algo foi efetivado)
      let compilacao = null
      if ((aprovacao.lancamentos_criados + aprovacao.lancamentos_atualizados) > 0) {
        try {
          const bruto = await chamarRpc('fn_compilar_competencia', {
            p_competencia_id: competenciaId,
          })
          const r = Array.isArray(bruto) ? bruto[0] : bruto
          const ok = ['compilado', 'compilado_com_pendencias', 'concluido'].includes(r?.status)
          compilacao = { status: ok ? 'concluida' : 'erro', mensagem: r?.erro || r?.status || '' }
          if (!ok && !avisoEtapa) {
            avisoEtapa = 'Os lançamentos foram efetivados, mas a compilação da competência não concluiu. Use a aba Conciliação para compilar.'
          }
        } catch (e) {
          compilacao = { status: 'erro', mensagem: mensagemDeErro(e) }
          if (!avisoEtapa) {
            avisoEtapa = `Os lançamentos foram efetivados, mas a compilação falhou: ${mensagemDeErro(e)}`
          }
        }
      }

      const total = linhas.length
      const pendentes = Array.isArray(importacao.staging_ids_pendentes)
        ? importacao.staging_ids_pendentes.length : Math.max(total - mapeados.length, 0)
      const texto = avisoEtapa
        || (pendentes === 0
          ? 'Importação concluída: todas as linhas foram efetivadas.'
          : `Importação concluída: ${aprovacao.lancamentos_criados} lançamento(s) efetivado(s); ${pendentes} linha(s) aguardam classificação.`)

      setResultado({
        ...importacao,
        lancamentos_criados: aprovacao.lancamentos_criados,
        lancamentos_atualizados: aprovacao.lancamentos_atualizados,
        duplicatas_criadas: aprovacao.duplicatas_criadas,
        compilacao,
        mensagem: texto,
        aviso: Boolean(avisoEtapa),
      })
      setEtapa('resultado')
      avisarAtualizacaoFluxo()
    } catch (e) {
      // Erro REAL, com o ponto em que parou. Nada de "sucesso com aviso".
      const ponto = !registro ? 'no envio do arquivo'
        : !importacao ? 'ao gravar o staging da importação'
        : 'após a importação'
      setErro(`Falha ${ponto}: ${mensagemDeErro(e)}`)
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