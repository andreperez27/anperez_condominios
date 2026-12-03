import { useCallback, useEffect, useMemo, useRef, useState, useId } from 'react'
import Icone from '../ui/Icone.jsx'
import Botao from '../ui/Botao.jsx'
import { useSessao } from '../../context/SessaoContexto.jsx'
import { EstadoErro } from '../ui/Estados.jsx'
import { chamarRpc, mensagemDeErro } from '../../lib/api.js'
import {
  cryptoDisponivel,
  extensaoDoNome,
  formatarTamanho,
  montarCaminho,
  sha256EmHex,
  validarArquivo,
} from '../../lib/envioDocumentos.js'
import { enviarObjeto } from '../../lib/uploadObjeto.js'
import { iniciarProcessamento } from '../../lib/processamento.js'
import { lerArquivoExtrato } from '../../lib/leitorExtrato.js'
import { useProcessamento } from '../../hooks/useProcessamento.js'
import { usePromocaoAprovacao } from '../../hooks/usePromocaoAprovacao.js'
import useFluxoAutomatico from '../../hooks/useFluxoAutomatico.js'
import {
  decisoesParaAprovacao,
  detalhesPromocao,
  itensPendentes,
} from '../../lib/promocaoAprovacao.js'

/* ============================================================================
   PAINEL DE ENVIO DE DOCUMENTOS (ETAPA F2)
   ----------------------------------------------------------------------------
   O auditor envia os documentos do mes pelo app. O envio apenas GUARDA os
   documentos — o importador (`python -m scripts.importador pendentes`) le o
   conteudo depois; o envio nunca processa nem altera saldo nenhum.

   Fluxo:
     1. o painel lista os tipos esperados (`fn_listar_tipos_envio`); nada
        mais e lido da tabela de catalogo;
     2. o usuario escolhe arquivos (arrastar/soltar ou toque) — o SHA-256 e'
        calculado no NAVEGADOR antes de qualquer envio;
     3. antes de enviar, consulta (`fn_consultar_envio_documento`):
          - duplicata (mesmo arquivo, mesmo condominio) → NAO reenvia;
          - outro arquivo no mesmo campo/competencia → avisa e pede
            confirmacao (sera a versao N+1);
     4. envio: upload ao bucket `documentos` (caminho deterministico pelo
        hash — objeto ja existente e SUCESSO, nunca sobrescreve) e depois a
        RPC `fn_registrar_envio_documento` (que valida tudo de novo);
     5. falha em UM arquivo nao perde os outros nem a selecao.

   Regra de ouro: o envio so guarda o documento. O fluxo NUNCA altera saldo.
   ========================================================================== */

const STATUS = {
  vazio: 'vazio',
  invalido: 'invalido',
  calculando: 'calculando',
  pronto: 'pronto',
  enviando: 'enviando',
  registrando: 'registrando',
  enviado: 'enviado',
  duplicata: 'duplicata',
  erro: 'erro',
}

const MESES_PT = [
  'janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho',
  'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro',
]

/** As competencias do envio: do ultimo mes do ano que vem ate 5 anos atras,
    mais novas primeiro. O <select> nativo funciona em todo navegador (um
    input type="month" depende do seletor nativo, que NAO abre em
    navegadores embarcados). */
function opcoesCompetencia() {
  const agora = new Date()
  const anoAtual = agora.getFullYear()
  const lista = []
  for (let ano = anoAtual + 1; ano >= anoAtual - 5; ano -= 1) {
    for (let mes = 12; mes >= 1; mes -= 1) {
      const valor = `${ano}-${String(mes).padStart(2, '0')}`
      lista.push({ valor, rotulo: `${MESES_PT[mes - 1]} de ${ano}` })
    }
  }
  return lista
}

const ROTULO_STATUS = {
  [STATUS.enviando]: 'enviando…',
  [STATUS.registrando]: 'registrando…',
}

function rotuloSituacao(item) {
  const s = item?.status ?? item?.resultado
  if (s === STATUS.enviado) {
    return item.reprocessado
      ? 'reenviado — voltou para a fila de importação'
      : `recebido — aguardando importação (versão ${item.versao})`
  }
  if (s === STATUS.duplicata) return `já enviado em ${formatarData(item.enviado_em)} — nada reenviado`
  if (s === STATUS.erro) return 'não foi possível enviar'
  return ''
}

/** Competência declarada no arquivo. No extrato ela vem do bloco PERIODO; nos
    demais documentos, do nome quando ele contém AAAA-MM. Nunca inventa mês. */
async function competenciaDoArquivo(tipo, arquivo) {
  const extensao = extensaoDoNome(arquivo.name)
  if (tipo === 'extrato' && ['xls', 'xlsx'].includes(extensao)) {
    const lido = await lerArquivoExtrato(arquivo)
    return lido?.competencia || null
  }
  const encontrado = String(arquivo.name || '').match(/(20\d{2})[-_]?(0[1-9]|1[0-2])/)
  return encontrado ? `${encontrado[1]}-${encontrado[2]}` : null
}

export default function PainelEnvioDocumentos({
  aberto,
  aoFechar,
  mesInicial,
  campoInicial,
  depoisDeEnvio,
}) {
  const { condominioAtivo, papeis } = useSessao()
  const seguro = cryptoDisponivel()

  const [tipos, setTipos] = useState([])
  const [erroTipos, setErroTipos] = useState(null)
  const [carregandoTipos, setCarregandoTipos] = useState(false)

  const [periodo, setPeriodo] = useState(mesInicial || '')
  const {
    itens: processamentos,
    erro: erroProcessamento,
    carregando: reprocessando,
    reprocessar,
    recarregar: recarregarProcessamento,
  } = useProcessamento(condominioAtivo)
  const {
    promover,
    aprovar,
    rejeitar,
    alternarSelecao,
    selecionados,
    promovendo,
    aprovando,
    rejeitando,
    erro: erroPromocaoAprovacao,
    resultados: resultadosPromocao,
  } = usePromocaoAprovacao({ aoAtualizar: recarregarProcessamento })
  const { automatico, registrarFonte } = useFluxoAutomatico({
    processamentos,
    aberto,
    podeAprovar: papeis.includes('auditor'),
    aoAtualizar: recarregarProcessamento,
  })
  const [motivosRejeicao, setMotivosRejeicao] = useState({})
  const [campos, setCampos] = useState({}) // tipo -> estado do campo
  const [fase, setFase] = useState('edição') // 'edição' | 'confirmando' | 'enviando' | 'resumo'
  const [confirmando, setConfirmando] = useState([]) // tipos da proxima versao
  const [consultaPendente, setConsultaPendente] = useState(null)
  const [resultados, setResultados] = useState(null)
  const [avisoSemArquivo, setAvisoSemArquivo] = useState(false)

  const url = import.meta.env.VITE_SUPABASE_URL
  const anonKey = import.meta.env.VITE_SUPABASE_ANON_KEY

  // -- o catalogo vem da RPC; a SECURITY definer decide o papel
  const carregarTipos = useCallback(async () => {
    if (!aberto || !condominioAtivo) return
    setCarregandoTipos(true)
    setErroTipos(null)
    try {
      const resposta = await chamarRpc('fn_listar_tipos_envio', {
        p_condominio_id: condominioAtivo,
      })
      setTipos(Array.isArray(resposta) ? resposta : [])
      setCampos((atual) => {
        const novo = {}
        for (const t of Array.isArray(resposta) ? resposta : []) {
          novo[t.tipo] = atual[t.tipo] || { status: STATUS.vazio, progresso: 0 }
        }
        return novo
      })
    } catch (e) {
      setErroTipos(e.message || mensagemDeErro(e))
    } finally {
      setCarregandoTipos(false)
    }
  }, [aberto, condominioAtivo])

  useEffect(() => {
    if (aberto) {
      setPeriodo((atual) => atual || mesInicial || '')
      carregarTipos()
    }
  }, [aberto, carregarTipos, mesInicial])

  useEffect(() => {
    if (!aberto) {
      setFase('edição')
      setConfirmando([])
      setResultados(null)
      setAvisoSemArquivo(false)
    }
  }, [aberto])

  useEffect(() => {
    const aoTeclar = (e) => {
      if (e.key === 'Escape') aoFechar?.()
    }
    if (!aberto) return undefined
    window.addEventListener('keydown', aoTeclar)
    return () => window.removeEventListener('keydown', aoTeclar)
  }, [aberto, aoFechar])

  const visiveis = useMemo(
    () => tipos.filter((t) => t && t.tipo),
    [tipos],
  )

  if (!aberto) return null
  const auditor = papeis.includes('auditor')
  // D1 (ADENDO_E6_7_2_B1_1): auditor e síndico promovem; só auditor aprova/rejeita.
  const podePromover = auditor || papeis.includes('sindico')
  const podeAprovar = auditor

  const campoDoTipo = (tipo) =>
    campos[tipo] || { status: STATUS.vazio, progresso: 0 }

  const setCampo = (tipo, parche) =>
    setCampos((atual) => ({
      ...atual,
      [tipo]: { ...(atual[tipo] || { status: STATUS.vazio, progresso: 0 }), ...parche },
    }))

  async function selecionarArquivo(tipo, arquivo) {
    setAvisoSemArquivo(false)
    const campo = visiveis.find((t) => t.tipo === tipo)
    if (!campo) return
    const recusar = (mensagem) => setCampo(tipo, {
      status: STATUS.invalido, mensagem, arquivo: null, hash: null, progresso: 0,
    })
    const validacao = validarArquivo(
      { nome: arquivo.name, tamanho: arquivo.size },
      campo.extensoes,
    )
    if (validacao) { recusar(validacao.mensagem); return }

    // Marca como "calculando" ANTES de qualquer await: a leitura da competência
    // e o hash são assíncronos e o usuário não deve enviar nessa janela.
    setCampo(tipo, {
      status: STATUS.calculando,
      mensagem: null,
      arquivo,
      hash: null,
      progresso: 0,
    })

    // A competência do arquivo precisa bater com a selecionada antes do envio:
    // sem isso um XLS de maio/2025 pode ser registrado sob dezembro/2026.
    let competenciaArquivo = null
    try {
      competenciaArquivo = await competenciaDoArquivo(tipo, arquivo)
    } catch {
      // Se não for possível ler, não inventamos competência: a validação do
      // backend e o processamento continuarão responsáveis pelo arquivo.
      competenciaArquivo = null
    }
    if (competenciaArquivo && periodo && competenciaArquivo !== periodo) {
      recusar(
        `O arquivo é da competência ${competenciaArquivo}, mas a competência selecionada é ${periodo}. Ajuste a competência antes de enviar.`,
      )
      return
    }

    try {
      const hash = await sha256EmHex(arquivo)
      setCampo(tipo, { status: STATUS.pronto, hash })
    } catch (e) {
      recusar(e?.message || 'não foi possível calcular o hash')
    }
  }

  function removerArquivo(tipo) {
    setCampo(tipo, { status: STATUS.vazio, arquivo: null, hash: null, mensagem: null, progresso: 0 })
  }

  async function consultarTudo() {
    const consulta = {}
    for (const campo of visiveis) {
      const estado = campoDoTipo(campo.tipo)
      if (estado.status !== STATUS.pronto) continue
      const periodoParts = periodo.split('-')
      const resposta = await chamarRpc('fn_consultar_envio_documento', {
        p_condominio_id: condominioAtivo,
        p_tipo: campo.tipo,
        p_hash_sha256: estado.hash,
        p_competencia_ano: Number(periodoParts[0]),
        p_competencia_mes: Number(periodoParts[1]),
      })
      consulta[campo.tipo] = resposta
    }
    return consulta
  }

  async function enviar() {
    // o botao NUNCA fica mudo: sem arquivo, avisa na hora (fica na edicao,
    // sem perder o que ja foi escolhido)
    if (totalPronto === 0) {
      setAvisoSemArquivo(true)
      return
    }
    setAvisoSemArquivo(false)
    if (!periodo.match(/^\d{4}-(0[1-9]|1[0-2])$/)) {
      setResultados({ erroGeral: 'Escolha uma competência válida.' })
      setFase('resumo')
      return
    }
    setResultados(null)
    let consulta = {}
    try {
      consulta = await consultarTudo()
    } catch (e) {
      setResultados({ erroGeral: e.message || mensagemDeErro(e) })
      setFase('resumo')
      return
    }
    // quando NAO ha confirmacao pendente (versao_n), processar direto —
    // o resultado aparece no resumo com o estado de cada arquivo
    // (enviado / duplicata / erro), nunca em silencio
    const versoes = []
    for (const campo of visiveis) {
      const r = consulta[campo.tipo]
      if (r && r.status === 'versao_n') {
        versoes.push({ tipo: campo.tipo, nome: campo.nome, proxima: r.proxima_versao })
      }
    }
    if (versoes.length) {
      setConsultaPendente(consulta)
      setConfirmando(versoes)
      setFase('confirmando')
      return
    }
    await processarEnvio(consulta)
  }

  function cancelarEnvio() {
    setFase('edição')
    setConfirmando([])
    setConsultaPendente(null)
    setAvisoSemArquivo(false)
  }

  /** Trocar a competência limpa TODOS os arquivos anexados: um arquivo
      anexado vale para a competência da VEZ — manter os mesmos arquivos ao
      trocar o mês mandaria o documento errado para o mês errado. Também
      volta para a edição (sai do resumo/confirmação). */
  function trocarCompetencia(valor) {
    setPeriodo(valor)
    setCampos({})
    setConfirmando([])
    setConsultaPendente(null)
    setResultados(null)
    setAvisoSemArquivo(false)
    setFase('edição')
  }

  async function confirmarEnvio() {
    setFase('enviando')
    const consulta = consultaPendente
    setConsultaPendente(null)
    setConfirmando([])
    await processarEnvio(consulta)
  }

  async function processarEnvio(consulta) {
    if (!consulta) {
      setFase('edição')
      return
    }
    setFase('enviando')
    const itens = await enviarComConsulta(consulta)
    setFase('resumo')
    setResultados({ itens })
    const enviou = itens.some((i) => i.resultado === STATUS.enviado)
    if (enviou && typeof depoisDeEnvio === 'function') {
      try {
        await depoisDeEnvio()
      } catch {
        // o refresh e' detalhe — a cobertura aparece na proxima leitura
      }
    }
  }

  const contexto = {
    url,
    anonKey,
    condominioId: condominioAtivo,
    periodo,
  }

  async function enviarComConsulta(consulta) {
    const partes = periodo.split('-')
    const ano = Number(partes[0])
    const mes = Number(partes[1])
    const itens = []

    for (const campo of visiveis) {
      const estado = campoDoTipo(campo.tipo)
      if (estado.status !== STATUS.pronto) continue
      const r = consulta[campo.tipo] || { status: 'nao_enviado' }

      // arquivo identico ja enviado — NAO reenvia (dedup por condominio+hash)
      if (r.status === 'duplicata' && r.situacao !== 'recusado') {
        itens.push({ tipo: campo.tipo, resultado: STATUS.duplicata, enviado_em: r.enviado_em })
        setCampo(campo.tipo, {
          status: STATUS.duplicata,
          mensagem: `já enviado em ${formatarData(r.enviado_em)}`,
          progresso: 0,
        })
        continue
      }

      const nome = estado.arquivo.name
      const extensao = extensaoDoNome(nome)
      const caminho = montarCaminho(contexto.condominioId, periodo, campo.tipo, estado.hash, extensao)

      setCampo(campo.tipo, { status: STATUS.enviando, progresso: 0 })

      // o token da sessao: quem chama e' o dono do arquivo
      let token = null
      try {
        const { supabase } = await import('../../lib/supabaseClient.js')
        const { data } = await supabase.auth.getSession()
        token = data?.session?.access_token || null
      } catch {
        token = null
      }
      if (!token) {
        itens.push({ tipo: campo.tipo, resultado: STATUS.erro, mensagem: 'sessão expirada — entre novamente' })
        setCampo(campo.tipo, { status: STATUS.erro, mensagem: 'sessão expirada — entre novamente' })
        continue
      }

      try {
        await enviarObjeto({
          url,
          anonKey,
          token,
          caminho,
          arquivo: estado.arquivo,
          aoProgresso: (p) => setCampo(campo.tipo, { progresso: p }),
        })
      } catch (erro) {
        itens.push({ tipo: campo.tipo, resultado: STATUS.erro, mensagem: erro.message })
        setCampo(campo.tipo, { status: STATUS.erro, mensagem: erro.message })
        continue
      }

      setCampo(campo.tipo, { status: STATUS.registrando, progresso: 100 })
      try {
        const resposta = await chamarRpc('fn_registrar_envio_documento', {
          p_condominio_id: contexto.condominioId,
          p_tipo: campo.tipo,
          p_nome_original: nome,
          p_hash_sha256: estado.hash,
          p_tamanho_bytes: estado.arquivo.size,
          p_caminho: caminho,
          p_competencia_ano: ano,
          p_competencia_mes: mes,
        })
        if (resposta && resposta.status === 'registrado') {
          itens.push({ tipo: campo.tipo, resultado: STATUS.enviado, versao: resposta.versao, reprocessado: Boolean(resposta.reprocessado) })
          setCampo(campo.tipo, {
            status: STATUS.enviado,
            versao: resposta.versao,
            reprocessado: Boolean(resposta.reprocessado),
            mensagem: null,
          })
          // Marca a fonte para o orquestrador unico acompanhar o processamento.
          registrarFonte(resposta.id)
          // Dispara o processamento interno. Falha aqui nao desfaz o envio.
          try {
            const processado = await iniciarProcessamento(resposta.id)
            setCampo(campo.tipo, {
              status: STATUS.enviado,
              versao: resposta.versao,
              reprocessado: Boolean(resposta.reprocessado),
              mensagem: processado?.status ? `processamento: ${processado.status}` : null,
            })
          } catch {
            setCampo(campo.tipo, {
              status: STATUS.enviado,
              versao: resposta.versao,
              reprocessado: Boolean(resposta.reprocessado),
              mensagem: 'enviado; processamento podera ser iniciado na lista abaixo',
            })
          }
        } else {
          itens.push({ tipo: campo.tipo, resultado: STATUS.duplicata, enviado_em: resposta?.enviado_em })
          setCampo(campo.tipo, { status: STATUS.duplicata, mensagem: 'já enviado — nada reenviado' })
        }
      } catch (e) {
        itens.push({ tipo: campo.tipo, resultado: STATUS.erro, mensagem: e.message || mensagemDeErro(e) })
        setCampo(campo.tipo, { status: STATUS.erro, mensagem: e.message || mensagemDeErro(e) })
      }
    }
    return itens
  }

  const envioDisponivel = auditor && seguro
  const totalPronto = visiveis.filter((c) => campoDoTipo(c.tipo).status === STATUS.pronto).length

  return (
    <div className="modal modal--envio" role="dialog" aria-modal="true" aria-label="Enviar arquivos">
      <div className="modal__fundo" onClick={aoFechar} />
      <div className="envio__caixa">
        <header className="envio__cabecalho">
          <h3>Enviar arquivos</h3>
          <button type="button" className="modal__fechar" onClick={aoFechar} aria-label="Fechar">
            <Icone nome="fechar" tamanho={18} />
          </button>
        </header>

        <div className="envio__corpo">
          {!auditor ? (
            <p className="envio__aviso">Apenas o auditor deste condomínio pode enviar documentos.</p>
          ) : !seguro ? (
            <p className="envio__aviso envio__aviso--erro" role="alert">
              O envio exige conexão segura (HTTPS ou localhost). Abra o app em{' '}
              <code>127.0.0.1</code>/<code>localhost</code> ou via HTTPS para enviar.
            </p>
          ) : (
            <>
              <div className="envio__linha-periodo">
                <label className="rotulo" htmlFor="envio-competencia">Competência</label>
                <select
                  id="envio-competencia"
                  className="envio__periodo"
                  value={periodo}
                  onChange={(e) => trocarCompetencia(e.target.value)}
                >
                  {opcoesCompetencia().map((op) => (
                    <option key={op.valor} value={op.valor}>{op.rotulo}</option>
                  ))}
                </select>
                <p className="envio__nota">
                  Os arquivos anexados valem para a competência escolhida — trocar o mês limpa a seleção.
                </p>
              </div>

              {erroTipos ? (
                <EstadoErro mensagem={erroTipos} aoTentarNovamente={carregarTipos} />
              ) : carregandoTipos ? (
                <p className="envio__carregando">Carregando os documentos esperados…</p>
              ) : (
                <div className="envio__grade">
                  {visiveis.map((campo) => (
                    <CampoArquivo
                      key={campo.tipo}
                      campo={campo}
                      estado={campoDoTipo(campo.tipo)}
                      aoSelecionar={selecionarArquivo}
                      aoRemover={removerArquivo}
                      destaque={campoInicial === campo.tipo}
                    />
                  ))}
                </div>
              )}

              {fase === 'confirmando' ? (
                <div className="envio__confirmacao" role="alertdialog" aria-label="Confirmar versão 2">
                  <p><Icone nome="alerta" tamanho={16} /> Será enviado como nova versão:</p>
                  <ul>
                    {confirmando.map((c) => (
                      <li key={c.tipo}>
                        {c.nome} — versão <strong>{c.proxima}</strong>
                      </li>
                    ))}
                  </ul>
                  <div className="envio__acoes">
                    <Botao variante="secundario" onClick={cancelarEnvio}>Cancelar</Botao>
                    <Botao onClick={confirmarEnvio}>Enviar mesmo assim</Botao>
                  </div>
                </div>
              ) : null}

              {fase === 'resumo' && resultados ? (
                <div className="envio__resumo">
                  {resultados.erroGeral ? (
                    <p className="envio__aviso envio__aviso--erro" role="alert">{resultados.erroGeral}</p>
                  ) : (
                    <>
                      <p>Resultado do envio:</p>
                      <ul>
                        {(resultados.itens || []).map((item) => {
                          const campo = visiveis.find((t) => t.tipo === item.tipo)
                          return (
                            <li key={item.tipo}>
                              <strong>{campo?.nome || item.tipo}</strong>: {rotuloSituacao(item)}
                            </li>
                          )
                        })}
                      </ul>
                      <p className="envio__nota">
                        O envio apenas guarda os documentos — o importador lê o conteúdo depois.
                        Nenhum saldo é alterado agora.
                      </p>
                    </>
                  )}
                </div>
              ) : null}

              <section className="envio__processamento" aria-label="Processamento automático">
                <h4>Processamento dos documentos</h4>
                <p className="envio__nota">
                  Extração automática no backend. Para extratos, o fluxo interno promove,
                  aprova apenas os itens elegíveis e compila a competência. Itens ambíguos
                  e desconhecidos continuam pendentes.
                </p>
                {erroProcessamento || erroPromocaoAprovacao ? (
                  <p className="envio__campo-erro" role="alert">{erroProcessamento || erroPromocaoAprovacao}</p>
                ) : null}
                {processamentos.length === 0 ? (
                  <p className="envio__nota">Nenhum documento processado ainda.</p>
                ) : (
                  <ul className="envio__processamento-lista">
                    {processamentos.map((p) => {
                      const r = resultadosPromocao[p.id] || {}
                      const decidir = Number(p.registros_ambiguis || 0) + Number(p.registros_desconhecidos || 0)
                      const identificados = Number(p.registros_reconhecidos || 0) + Number(p.registros_inferidos || 0)
                      const operavel = ['processado', 'processado_com_pendencias'].includes(p.status)
                      const ids = r.promocao?.staging_ids || []
                      const marcados = selecionados[p.id] || []
                      const pendentes = itensPendentes(r.promocao)
                      const detalhes = detalhesPromocao(r.promocao)
                      const auto = automatico[p.id]
                      const autoAtivo = Boolean(auto?.executando || auto?.ok)
                      return (
                        <li key={p.id}>
                          <span><strong>{p.tipo_documento}</strong> — {p.status}</span>
                          {automatico[p.id] ? (
                            <span
                              className={automatico[p.id].executando || automatico[p.id].ok ? 'envio__nota' : 'envio__aviso'}
                              role="status"
                            >
                              {automatico[p.id].executando
                                ? 'Processando automaticamente: promovendo, aprovando e compilando...'
                                : automatico[p.id].mensagem}
                            </span>
                          ) : null}
                          <span>
                            extraídos: {p.registros_extraidos} | identificados: {identificados}
                            {' '}| reconhecidos: {p.registros_reconhecidos}
                            {' '}| inferidos: {p.registros_inferidos || 0}
                            {' '}| ambiguos: {p.registros_ambiguis || 0}
                            {' '}| desconhecidos: {p.registros_desconhecidos || 0}
                            {' '}| pendências: {p.pendencias_criadas}
                          </span>
                          {decidir > 0 ? (
                            <span className="envio__aviso">
                              {decidir} item(ns) exigem decisão humana — não são aprovados automaticamente.
                            </span>
                          ) : null}
                          <span>parser {p.parser_versao} | tentativa {p.tentativa}</span>
                          {p.erro ? <span className="envio__campo-erro">{p.erro}</span> : null}
                          {ids.length > 0 ? (
                            <div className="envio__decisoes">
                              <p className="envio__nota">
                                {ids.length} item(ns) em staging. Marque os que deseja aprovar
                                explicitamente (inclusive inferidos); os não marcados seguem a
                                regra da RPC. Decisões marcadas são enviadas como aprovação
                                humana e registradas no banco.
                              </p>
                              <ul>
                                {ids.map((id, indice) => (
                                  <li key={id}>
                                    <label>
                                      <input
                                        type="checkbox"
                                        checked={marcados.includes(id)}
                                        disabled={!podeAprovar}
                                        onChange={() => alternarSelecao(p.id, id)}
                                      />
                                      <span>item {indice + 1} — {String(id).slice(0, 8)}…</span>
                                    </label>
                                  </li>
                                ))}
                              </ul>
                              {podeAprovar ? (
                                <div className="envio__rejeicao">
                                  <input
                                    type="text"
                                    value={motivosRejeicao[p.id] || ''}
                                    placeholder="Motivo da rejeição"
                                    aria-label={`Motivo da rejeição de ${p.tipo_documento}`}
                                    onChange={(e) => setMotivosRejeicao((atual) => ({
                                      ...atual, [p.id]: e.target.value,
                                    }))}
                                  />
                                  <Botao
                                    tamanho="pequeno"
                                    variante="perigo"
                                    carregando={rejeitando === p.id}
                                    desabilitado={marcados.length === 0}
                                    onClick={() => rejeitar(
                                      p.id,
                                      r.promocao.importacao_id,
                                      marcados,
                                      motivosRejeicao[p.id],
                                    )}
                                  >
                                    Rejeitar selecionados
                                  </Botao>
                                </div>
                              ) : null}
                            </div>
                          ) : null}
                          {operavel ? (
                            <>
                              {podePromover && !autoAtivo ? (
                                <Botao
                                  tamanho="pequeno"
                                  carregando={promovendo === p.id}
                                  onClick={() => promover(p.id)}
                                >
                                  Promover para staging
                                </Botao>
                              ) : null}
                              {ids.length > 0 ? (
                                <>
                                  <span role="status">{r.mensagem}</span>
                                  {pendentes.length > 0 ? (
                                    <span className="envio__aviso">
                                      {pendentes.length} item(ns) permaneceram pendentes —
                                      não foram aprovados.
                                    </span>
                                  ) : null}
                                  {detalhes.map((d, i) => (
                                    <span
                                      key={`${p.id}-detalhe-${i}`}
                                      className={d.tipo === 'erro' ? 'envio__campo-erro' : 'envio__nota'}
                                      role={d.tipo === 'erro' ? 'alert' : undefined}
                                    >
                                      {d.texto}
                                    </span>
                                  ))}
                                  {podeAprovar && !autoAtivo ? (
                                    <Botao
                                      tamanho="pequeno"
                                      variante="primario"
                                      carregando={aprovando === p.id}
                                      onClick={() => aprovar(
                                        p.id,
                                        r.promocao.importacao_id,
                                        ids,
                                        decisoesParaAprovacao(marcados),
                                      )}
                                    >
                                      Aprovar staging
                                    </Botao>
                                  ) : !podeAprovar ? (
                                    <span className="envio__nota">
                                      Somente o auditor deste condomínio pode aprovar staging.
                                    </span>
                                  ) : null}
                                </>
                              ) : null}
                            </>
                          ) : null}
                          {r.mensagemAprovacao ? (
                            <span role="status">
                              {r.mensagemAprovacao} — compile a competência na aba Conciliação;
                              os indicadores só são definitivos após a compilação e a
                              reconciliação.
                            </span>
                          ) : null}
                          {r.mensagemRejeicao ? (
                            <span role="status">{r.mensagemRejeicao}</span>
                          ) : null}
                          {!['processando', 'aguardando_processamento'].includes(p.status) ? (
                            <Botao
                              tamanho="pequeno"
                              variante="secundario"
                              carregando={reprocessando}
                              onClick={() => reprocessar(p.fonte_id)}
                            >
                              Reprocessar
                            </Botao>
                          ) : null}
                        </li>
                      )
                    })}
                  </ul>
                )}
              </section>
            </>
          )}
        </div>

        <footer className="envio__rodape">
          <Botao variante="secundario" onClick={aoFechar}>
            {fase === 'resumo' ? 'Fechar' : 'Cancelar'}
          </Botao>
          {fase !== 'resumo' ? (
            <>
              {avisoSemArquivo ? (
                <p className="envio__aviso envio__aviso--erro" role="alert">
                  Escolha ao menos um arquivo acima (toque na zona ou arraste) para enviar.
                </p>
              ) : envioDisponivel && totalPronto === 0 ? (
                <p className="envio__dica-rodape">
                  Escolha ao menos um arquivo acima para ativar o envio.
                </p>
              ) : null}
              <Botao
                desabilitado={!envioDisponivel || fase === 'enviando' || fase === 'confirmando'}
                carregando={fase === 'enviando'}
                onClick={enviar}
              >
                Enviar arquivos
              </Botao>
            </>
          ) : null}
        </footer>
      </div>
    </div>
  )
}

function CampoArquivo({ campo, estado, aoSelecionar, aoRemover, destaque }) {
  const inputRef = useRef(null)
  const [arrasto, setArrasto] = useState(false)
  const inputId = useId()

  const extensoes = (campo.extensoes || []).map((e) => String(e).toLowerCase())
  const accept = extensoes.map((e) => `.${e}`).join(',')

  function aoSoltar(evento) {
    evento.preventDefault()
    setArrasto(false)
    const arquivo = evento.dataTransfer?.files?.[0]
    if (arquivo) aoSelecionar(campo.tipo, arquivo)
  }

  const porcentagem = estado.status === STATUS.calculando ? null : estado.progresso || 0

  return (
    <div
      className={`envio__campo${destaque ? ' envio__campo--destaque' : ''}${arrasto ? ' envio__campo--arrasto' : ''}`}
      onDragEnter={(e) => { e.preventDefault(); setArrasto(true) }}
      onDragOver={(e) => e.preventDefault()}
      onDragLeave={() => setArrasto(false)}
      onDrop={aoSoltar}
    >
      <div className="envio__campo-cabecalho">
        <p className="envio__campo-rotulo">{campo.nome}</p>
        <p className="envio__campo-formatos">{extensoes.join(', ').toUpperCase()}</p>
      </div>

      {estado.arquivo ? (
        <div className="envio__arquivo">
          <Icone nome="lancamentos" tamanho={18} />
          <div>
            <p className="envio__arquivo-nome" title={estado.arquivo.name}>{estado.arquivo.name}</p>
            <p className="envio__arquivo-meta">{formatarTamanho(estado.arquivo.size)}</p>
          </div>
          <button type="button" className="envio__remover" onClick={() => aoRemover(campo.tipo)} aria-label="Remover arquivo">
            <Icone nome="fechar" tamanho={16} />
          </button>
        </div>
      ) : (
        <label className="envio__zona" htmlFor={inputId}>
          <Icone nome="download" tamanho={22} />
          <span>Toque para escolher ou arraste aqui</span>
          <span className="envio__zona-sub">o nome do arquivo é mantido — ninguém precisa renomear</span>
          <input
            id={inputId}
            ref={inputRef}
            type="file"
            className="envio__input"
            accept={accept}
            onChange={(e) => {
              const arquivo = e.target.files?.[0]
              if (arquivo) aoSelecionar(campo.tipo, arquivo)
              e.target.value = '' // o mesmo arquivo pode ser escolhido de novo
            }}
          />
        </label>
      )}

      {estado.status === STATUS.calculando ? (
        <p className="envio__campo-estado">calculando assinatura do arquivo…</p>
      ) : null}
      {estado.status === STATUS.enviando || estado.status === STATUS.registrando ? (
        <div className="envio__progresso" role="progressbar" aria-valuenow={porcentagem} aria-valuemin={0} aria-valuemax={100}>
          <div className="envio__progresso-barra" style={{ width: `${porcentagem ?? 0}%` }} />
          <span>{ROTULO_STATUS[estado.status] || ''} {estado.status === STATUS.enviando ? `${porcentagem ?? 0}%` : ''}</span>
        </div>
      ) : null}
      {estado.status === STATUS.invalido ? (
        <p className="envio__campo-erro" role="alert">{estado.mensagem}</p>
      ) : null}
      {estado.status === STATUS.erro ? (
        // a selecao continua; so a mensagem do erro some — falha isolada
        <p className="envio__campo-erro" role="alert">{estado.mensagem}</p>
      ) : null}
      {estado.status === STATUS.enviado ? (
        <p className="envio__campo-ok">
          <Icone nome="check" tamanho={14} /> {rotuloSituacao({ status: STATUS.enviado, versao: estado.versao, reprocessado: estado.reprocessado })}
        </p>
      ) : null}
      {estado.status === STATUS.duplicata ? (
        <p className="envio__campo-aviso"><Icone nome="alerta" tamanho={14} /> {estado.mensagem || 'já enviado'}</p>
      ) : null}
    </div>
  )
}

function formatarData(iso) {
  if (!iso) return '—'
  try {
    // TZ fixo: um fuso errado nao muda o dia exibido de quem enviou
    return new Date(iso).toLocaleDateString('pt-BR', { timeZone: 'UTC' })
  } catch {
    return '—'
  }
}
