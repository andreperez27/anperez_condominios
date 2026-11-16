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

  const campoDoTipo = (tipo) =>
    campos[tipo] || { status: STATUS.vazio, progresso: 0 }

  const setCampo = (tipo, parche) =>
    setCampos((atual) => ({
      ...atual,
      [tipo]: { ...(atual[tipo] || { status: STATUS.vazio, progresso: 0 }), ...parche },
    }))

  function selecionarArquivo(tipo, arquivo) {
    setAvisoSemArquivo(false)
    const campo = visiveis.find((t) => t.tipo === tipo)
    if (!campo) return
    const validacao = validarArquivo(
      { nome: arquivo.name, tamanho: arquivo.size },
      campo.extensoes,
    )
    if (validacao) {
      setCampo(tipo, {
        status: STATUS.invalido,
        mensagem: validacao.mensagem,
        arquivo: null,
        hash: null,
        progresso: 0,
      })
      return
    }
    setCampo(tipo, {
      status: STATUS.calculando,
      mensagem: null,
      arquivo,
      hash: null,
      progresso: 0,
    })
    sha256EmHex(arquivo)
      .then((hash) => setCampo(tipo, { status: STATUS.pronto, hash }))
      .catch((erro) => setCampo(tipo, { status: STATUS.invalido, mensagem: erro.message }))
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
    <div className="modal modal--envio" role="dialog" aria-modal="true" aria-label="Enviar documentos">
      <div className="modal__fundo" onClick={aoFechar} />
      <div className="envio__caixa">
        <header className="envio__cabecalho">
          <h3>Enviar documentos</h3>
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
                Enviar documentos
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
