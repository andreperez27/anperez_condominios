import { useCallback, useEffect, useMemo, useState } from 'react'
import Card from '../../components/ui/Card.jsx'
import Badge from '../../components/ui/Badge.jsx'
import Botao from '../../components/ui/Botao.jsx'
import Icone from '../../components/ui/Icone.jsx'
import Tabela from '../../components/ui/Tabela.jsx'
import SeletorCompetencia from '../../components/layout/SeletorCompetencia.jsx'
import { EstadoCarregando, EstadoErro, EstadoVazio } from '../../components/ui/Estados.jsx'
import { lerView, mensagemDeErro } from '../../lib/api.js'
import { useSessao } from '../../context/SessaoContexto.jsx'
import PainelEnvioDocumentos from '../../components/envio/PainelEnvioDocumentos.jsx'
import { competenciaCurta, data as dataBr, numero } from '../../lib/formato.js'
import { SITUACAO_PENDENCIA, GRAVIDADE_PENDENCIA } from '../../lib/situacoes.js'

/* ============================================================================
   PENDÊNCIAS E COBERTURA — o checklist dos documentos de cada mês.
   ----------------------------------------------------------------------------
   A cobertura é lida do que REALMENTE EXISTE em `fontes_importacao`
   (`v_documentos_competencia`): o documento que não chegou aparece como
   "não recebido" — nenhum status é inventado aqui.

   Os 4 documentos esperados por mês:
     • extrato da conta corrente;
     • balancete mensal;
     • conta de despesas locais;
     • extrato da conta de investimento (da aplicação): a falta dele é
       PENDÊNCIA DE AUDITORIA (ele não aparece no extrato nem no balancete
       da administradora — só o síndico tem).
   ========================================================================== */

const STATUS_DOCUMENTO = {
  recebido: { variante: 'sucesso', rotulo: 'recebido' },
  recebido_nao_importado: { variante: 'alerta', rotulo: 'recebido, ainda não importado' },
  nao_recebido: { variante: 'erro', rotulo: 'não recebido' },
}

/* O rotulo do documento na tela (ETAPA F2): o "recebido" do envio pelo app
   e' aguardando a importacao (nunca lido); o do extrato de investimento e'
   "recebido (leitura pendente)" — o importador so recebe e registra. Um
   arquivo recusado pelo importador aparece como "recusado — reenvie o
   arquivo", nunca como recebido. */
function rotuloDocumento(d) {
  if (d.status === 'recebido') return STATUS_DOCUMENTO.recebido
  if (d.status === 'recebido_nao_importado') {
    return d.tipo_documento === 'extrato_aplicacao'
      ? { variante: 'alerta', rotulo: 'recebido (leitura pendente)' }
      : { variante: 'alerta', rotulo: 'recebido, aguardando importação' }
  }
  if (d.status === 'recusado') {
    return { variante: 'erro', rotulo: 'recusado — reenvie o arquivo' }
  }
  return STATUS_DOCUMENTO.nao_recebido
}

export default function PendenciasCobertura({
  condominioId,
  condominio,
  competencias = [],
  competenciaAtiva,
  aoMudarCompetencia,
}) {
  const [carregando, setCarregando] = useState(false)
  const [erro, setErro] = useState(null)
  const [documentos, setDocumentos] = useState([])
  const [pendencias, setPendencias] = useState([])
  const { papeis } = useSessao()
  const eAuditor = papeis.includes('auditor')
  // atalho "Enviar" por documento faltante (ETAPA F2)
  const [envio, setEnvio] = useState(null) // { mes, campo } | null

  const carregar = useCallback(async () => {
    if (!condominioId) {
      setDocumentos([])
      setPendencias([])
      return
    }
    setCarregando(true)
    setErro(null)
    try {
      const [docs, pend] = await Promise.all([
        lerView(
          'v_documentos_competencia',
          'ano, mes, competencia_id, data_inicio, data_fim, tipo_documento, documento_nome, ordem, pendencia_auditor, status, data_recebimento, origem_arquivo',
          { condominioId, limite: 2000 },
        ),
        lerView(
          'v_pendencias_resumo',
          'tipo, gravidade, status, qtd, mais_antiga, mais_recente',
          { condominioId, limite: 100 },
        ),
      ])
      setDocumentos(docs || [])
      setPendencias(pend || [])
    } catch (e) {
      setErro(e.message || mensagemDeErro(e))
    } finally {
      setCarregando(false)
    }
  }, [condominioId])

  useEffect(() => {
    carregar()
  }, [carregar])

  // Agrupa os documentos por competencia (mes a mes).
  const porCompetencia = useMemo(() => {
    const mapa = new Map()
    for (const d of documentos || []) {
      if (!mapa.has(d.competencia_id)) {
        mapa.set(d.competencia_id, {
          competencia_id: d.competencia_id,
          ano: d.ano,
          mes: d.mes,
          data_inicio: d.data_inicio,
          data_fim: d.data_fim,
          documentos: [],
        })
      }
      mapa.get(d.competencia_id).documentos.push(d)
    }
    return [...mapa.values()]
      .map((c) => ({
        ...c,
        documentos: c.documentos.sort((a, b) => (a.ordem || 0) - (b.ordem || 0)),
        pendencias: c.documentos.filter((d) => d.pendencia_auditor && d.status === 'nao_recebido').length,
        faltando: c.documentos.filter((d) => d.status === 'nao_recebido').length,
      }))
      .sort((a, b) => (a.ano === b.ano ? b.mes - a.mes : b.ano - a.ano))
  }, [documentos])

  const pendenciasAbertas = useMemo(
    () => (pendencias || []).filter((p) => p.status === 'aberta' || p.status === 'em_analise'),
    [pendencias],
  )
  const totalPendencias = pendenciasAbertas.reduce((s, p) => s + Number(p.qtd || 0), 0)

  if (!condominioId) {
    return (
      <EstadoVazio
        titulo="Selecione um condominio"
        descricao="A cobertura so mostra dados de um condominio por vez."
      />
    )
  }
  // A tela cheia de "carregando" so' vale na PRIMEIRA carga. Nas recargas
  // (ex.: depois de enviar um documento) o conteudo atual fica na tela
  // enquanto a leitura nova acontece por baixo — trocar pela tela vazia
  // desmonta o painel de envio (o usuario veria "tudo reiniciado").
  if (carregando && !documentos.length && !pendencias.length) {
    return <EstadoCarregando mensagem="Carregando a cobertura..." />
  }
  if (erro) return <EstadoErro mensagem={erro} aoTentarNovamente={carregar} />

  return (
    <div className="painel">
      {/* A faixa de topo da tela: o seletor de competencia (ele saiu da barra
          comum do app na Etapa F1); a cobertura mostra todos os meses, mas o
          seletor muda o mes do painel e da conciliacao (o contexto e o mesmo). */}
      <div className="app__filtros">
        <SeletorCompetencia
          competencias={competencias}
          ativo={competenciaAtiva}
          aoMudar={aoMudarCompetencia}
        />
      </div>
      <header className="painel__cabecalho">
        <div>
          <h1>Pendências e cobertura</h1>
          <p className="painel__subtitulo">
            {condominio?.nome || 'Condominio'} · {porCompetencia.length} competência(s) ·{' '}
            {totalPendencias} pendência(s) em aberto
          </p>
        </div>
      </header>

      <div className="painel__grade">
        {porCompetencia.length ? (
          porCompetencia.map((c) => (
            <Card
              key={c.competencia_id}
              titulo={competenciaCurta(`${c.ano}-${String(c.mes).padStart(2, '0')}`)}
              subtitulo={`${c.faltando} documento(s) ausente(s)`}
            >
              <ul className="cobertura">
                {c.documentos.map((d) => {
                  const s = rotuloDocumento(d)
                  const periodoDoMes = `${c.ano}-${String(c.mes).padStart(2, '0')}`
                  return (
                    <li key={`${d.tipo_documento}`} className="cobertura__item">
                      <span className="cobertura__documento">
                        <Icone
                          nome={d.status === 'recebido' ? 'check' : 'alerta'}
                          tamanho={16}
                        />
                        {d.documento_nome}
                      </span>
                      <span className="cobertura__situacao">
                        <Badge variante={s.variante}>{s.rotulo}</Badge>
                        {d.pendencia_auditor && d.status === 'nao_recebido' ? (
                          <Badge variante="erro">pendência de auditoria</Badge>
                        ) : null}
                      </span>
                      {eAuditor && d.status === 'nao_recebido' ? (
                        <button
                          type="button"
                          className="cobertura__enviar"
                          aria-label={`Enviar ${d.documento_nome}`}
                          onClick={() => setEnvio({ mes: periodoDoMes, campo: d.tipo_documento })}
                        >
                          <Icone nome="download" tamanho={14} />
                          Enviar
                        </button>
                      ) : null}
                      {d.data_recebimento ? (
                        <span className="cobertura__extra">
                          recebido em {dataBr(d.data_recebimento)}
                          {d.origem_arquivo ? ` · ${d.origem_arquivo}` : ''}
                        </span>
                      ) : null}
                    </li>
                  )
                })}
              </ul>
            </Card>
          ))
        ) : (
          <EstadoVazio
            titulo="Sem cobertura de documentos"
            descricao="Nenhum documento esperado foi cadastrado para este condomínio."
          />
        )}

        <Card
          titulo="Pendências"
          subtitulo={`${totalPendencias} em aberto`}
        >
          {pendenciasAbertas.length ? (
            <Tabela
              colunas={[
                { chave: 'tipo', rotulo: 'Tipo' },
                {
                  chave: 'gravidade',
                  rotulo: 'Gravidade',
                  render: (l) => {
                    const g = GRAVIDADE_PENDENCIA[l.gravidade] || GRAVIDADE_PENDENCIA.baixa
                    return <Badge variante={g.variante}>{g.rotulo}</Badge>
                  },
                },
                {
                  chave: 'qtd',
                  rotulo: 'Qtd.',
                  numerica: true,
                  render: (l) => numero(l.qtd),
                },
                {
                  chave: 'status',
                  rotulo: 'Situação',
                  render: (l) => {
                    const s = SITUACAO_PENDENCIA[l.status] || SITUACAO_PENDENCIA.aberta
                    return <Badge variante={s.variante}>{s.rotulo}</Badge>
                  },
                },
                {
                  chave: 'mais_antiga',
                  rotulo: 'Mais antiga',
                  render: (l) => (l.mais_antiga ? dataBr(l.mais_antiga) : '—'),
                },
              ]}
              linhas={pendenciasAbertas}
            />
          ) : (
            <EstadoVazio titulo="Nenhuma pendência em aberto" />
          )}
        </Card>
      </div>

      {/* O painel de ENVIO de documentos (Etapa F2). O botao aparece em cada
          documento faltante; o envio apenas guarda — nada e processado nem
          alterado. */}
      {envio ? (
        <PainelEnvioDocumentos
          aberto
          aoFechar={() => setEnvio(null)}
          mesInicial={envio.mes}
          campoInicial={envio.campo}
          depoisDeEnvio={carregar}
        />
      ) : null}
    </div>
  )
}
