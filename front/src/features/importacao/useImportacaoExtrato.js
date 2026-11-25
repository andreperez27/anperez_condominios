import { useCallback, useState } from 'react'
import { chamarRpc, mensagemDeErro } from '../../lib/api.js'
import { sha256EmHex, montarCaminho, validarArquivo } from '../../lib/envioDocumentos.js'
import { enviarObjeto } from '../../lib/uploadObjeto.js'
import { lerArquivoExtrato } from '../../lib/leitorExtrato.js'

/* ============================================================================
   USE IMPORTAÇÃO DE EXTRATO — B.2D
   ----------------------------------------------------------------------------
   Ordem aprovada: hash + consulta de duplicata -> leitura no navegador ->
   reconhecimento pelas contas mapeadas -> pendencias explicitas ->
   conferencia -> confirmacao -> upload -> registro -> fn_importar_extrato_web.
   Nenhuma regra de negocio e replicada: o banco valida tudo de novo.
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
    const invalido = validarArquivo(arquivoSelecionado, EXTENSOES)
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
    const desconhecidas = linhas.filter((l) => l.situacao !== 'reconhecida')
    if (desconhecidas.length) {
      setErro(' ainda existem identificações desconhecidas — registre a pendência ou mapeie a conta antes de importar'.trim())
      return
    }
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

      const retorno = await chamarRpc('fn_importar_extrato_web', {
        p_condominio_id: condominioId,
        p_fonte_id: registro.id,
        p_competencia_id: competencia.competencia_id,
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
      setResultado(retorno)
      setEtapa('resultado')
      setMensagem('importação concluída')
    } catch (e) {
      setErro(mensagemDeErro(e))
    } finally {
      setCarregando(false)
    }
  }, [arquivo, dados, linhas, competencias, condominioId, hash, token])

  const reconhecidas = linhas.filter((l) => l.situacao === 'reconhecida')
  const desconhecidas = linhas.filter((l) => l.situacao !== 'reconhecida')

  return {
    etapa, carregando, erro, mensagem, dados, linhas,
    reconhecidas, desconhecidas, resultado, progresso,
    selecionar, registrarPendencia, confirmar, cancelar: limpar, limparMensagens: () => { setErro(null); setMensagem(null) },
  }
}
