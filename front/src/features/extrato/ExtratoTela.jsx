import { Link } from 'react-router-dom'
import SeletorCompetencia from '../../components/layout/SeletorCompetencia.jsx'
import Card from '../../components/ui/Card.jsx'
import CardIndicador from '../../components/ui/CardIndicador.jsx'
import Tabela from '../../components/ui/Tabela.jsx'
import Badge from '../../components/ui/Badge.jsx'
import { EstadoCarregando, EstadoErro, EstadoVazio } from '../../components/ui/Estados.jsx'
import { usePainel } from '../../hooks/usePainel.js'
import { moeda, numero, data, competenciaCurta } from '../../lib/formato.js'
import { SITUACAO_PENDENCIA, GRAVIDADE_PENDENCIA } from '../../lib/situacoes.js'

/* ============================================================================
   EXTRATO — as tres telas da navegacao (Etapa A).
   ----------------------------------------------------------------------------
   Consolidado, Analitico e Classificacao compartilham o condominio e a
   competencia do contexto. Os dados vem do `usePainel` (as mesmas views do
   Dashboard), respeitando o limiar/granularidade do papel. Nada e inventado:
   ausencia de dado vira estado vazio ou "—", nunca zero.
   ========================================================================== */

const SITUACAO_DOCUMENTO = {
  recebido: { variante: 'sucesso', rotulo: 'recebido' },
  recebido_nao_importado: { variante: 'provisorio', rotulo: 'recebido, aguardando importação' },
  recusado: { variante: 'erro', rotulo: 'recusado' },
  nao_recebido: { variante: 'alerta', rotulo: 'não recebido' },
}

const TELAS = {
  consolidado: {
    titulo: 'Extrato consolidado',
    subtitulo: 'Agregados do mês por competência.',
  },
  analitico: {
    titulo: 'Extrato analítico',
    subtitulo: 'Saldos por fundo da competência.',
  },
  classificacao: {
    titulo: 'Classificação',
    subtitulo: 'Pendências de classificação e cobertura documental.',
  },
}

export default function ExtratoTela({
  tela,
  condominioId,
  condominio,
  competencia,
  competencias = [],
  aoMudarCompetencia,
}) {
  const painel = usePainel(condominioId, competencia?.id)
  const config = TELAS[tela] || TELAS.consolidado
  const periodo = competencia
    ? `${competencia.ano}-${String(competencia.mes).padStart(2, '0')}`
    : null

  if (!condominioId) {
    return (
      <EstadoVazio
        titulo="Selecione um condomínio"
        descricao="O extrato mostra dados de um condomínio por vez."
      />
    )
  }

  return (
    <div className="painel">
      <header className="painel__cabecalho">
        <div>
          <h1>{config.titulo}</h1>
          <p className="painel__subtitulo">
            {condominio?.nome || 'Condomínio'}
            {periodo ? ` · ${competenciaCurta(periodo)}` : ' · sem competência selecionada'}
          </p>
        </div>
        <Link className="botao botao--secundario" to="/controle/conciliacao">
          Ver conciliação
        </Link>
      </header>

      <div className="painel__faixa">
        <div className="painel__faixa-esquerda">
          <SeletorCompetencia
            competencias={competencias}
            ativo={competencia?.id}
            aoMudar={aoMudarCompetencia}
          />
        </div>
      </div>

      {painel.carregando ? (
        <EstadoCarregando mensagem="Carregando o extrato..." />
      ) : painel.erro ? (
        <EstadoErro mensagem={painel.erro} aoTentarNovamente={painel.carregar} />
      ) : tela === 'analitico' ? (
        <Analitico painel={painel} />
      ) : tela === 'classificacao' ? (
        <Classificacao painel={painel} competencia={competencia} />
      ) : (
        <Consolidado painel={painel} periodo={periodo} />
      )}
    </div>
  )
}

function Consolidado({ painel, periodo }) {
  const { totais = {} } = painel
  const rotuloPeriodo = periodo ? competenciaCurta(periodo) : null

  return (
    <section className="extrato-secao" aria-label="Extrato consolidado">
      {periodo ? (
        <>
          <div className="linha linha--mes">
            <CardIndicador
              rotulo="Créditos"
              valor={totais.creditos}
              periodo={rotuloPeriodo}
              suprimido={Boolean(totais.suprimido)}
            />
            <CardIndicador
              rotulo="Débitos"
              valor={totais.debitos}
              periodo={rotuloPeriodo}
              suprimido={Boolean(totais.suprimido)}
            />
            <CardIndicador
              rotulo="Resultado"
              valor={totais.resultado}
              periodo={rotuloPeriodo}
              suprimido={Boolean(totais.suprimido)}
            />
          </div>
          <p className="extrato-nota">
            Origem: dados agregados aprovados (`v_resultado_liquido` e `fn_resumo`). A
            classificação original da administradora e a classificação analítica do
            aplicativo são exibidas separadamente; nenhuma é promovida automaticamente.
          </p>
        </>
      ) : (
        <EstadoVazio
          titulo="Competência não selecionada"
          descricao="Selecione uma competência para consultar os agregados."
        />
      )}
    </section>
  )
}

function Analitico({ painel }) {
  const fundos = painel.saldos?.fundos || []
  const total = painel.saldos?.total || null
  const linhas = total
    ? [...fundos, { ...total, id: 'total', fundo_nome: 'Total' }]
    : fundos

  return (
    <section className="extrato-secao" aria-label="Extrato analítico">
      <Card titulo="Saldos por fundo" subtitulo="Origem: v_saldos_fundos_competencia">
        <Tabela
          colunas={[
            { chave: 'fundo_nome', rotulo: 'Fundo' },
            {
              chave: 'saldo_anterior',
              rotulo: 'Saldo anterior',
              numerica: true,
              render: (l) => moeda(l.saldo_anterior),
            },
            {
              chave: 'creditos',
              rotulo: 'Créditos',
              numerica: true,
              render: (l) => moeda(l.creditos),
            },
            {
              chave: 'debitos',
              rotulo: 'Débitos',
              numerica: true,
              render: (l) => moeda(l.debitos),
            },
            {
              chave: 'saldo_final',
              rotulo: 'Saldo final',
              numerica: true,
              render: (l) => moeda(l.saldo_final),
            },
          ]}
          linhas={linhas}
          vazio="Sem movimento no período."
        />
      </Card>
      <p className="extrato-nota">
        O total é a soma dos fundos do balancete; a linha 'SALDO FINAL' do documento
        não é somada junto (ela serve de comparação).
      </p>
    </section>
  )
}

function Classificacao({ painel, competencia }) {
  const pendencias = painel.pendencias || []
  const documentos = (painel.documentos || []).filter(
    (d) => !competencia || d.competencia_id === competencia.id,
  )

  return (
    <div className="painel__grade">
      <Card
        titulo="Pendências de classificação"
        subtitulo="Contagem por tipo, gravidade e situação"
      >
        <Tabela
          colunas={[
            { chave: 'tipo', rotulo: 'Tipo' },
            {
              chave: 'gravidade',
              rotulo: 'Gravidade',
              render: (l) => {
                const g = GRAVIDADE_PENDENCIA[l.gravidade]
                return g ? <Badge variante={g.variante}>{g.rotulo}</Badge> : l.gravidade || '—'
              },
            },
            {
              chave: 'status',
              rotulo: 'Situação',
              render: (l) => {
                const s = SITUACAO_PENDENCIA[l.status]
                return s ? <Badge variante={s.variante}>{s.rotulo}</Badge> : l.status || '—'
              },
            },
            {
              chave: 'qtd',
              rotulo: 'Qtd.',
              numerica: true,
              render: (l) => numero(l.qtd),
            },
            {
              chave: 'mais_antiga',
              rotulo: 'Mais antiga',
              render: (l) => (l.mais_antiga ? data(l.mais_antiga) : '—'),
            },
          ]}
          linhas={pendencias}
          vazio="Sem pendências de revisão."
        />
        <p className="extrato-nota">Inferência não é classificação confirmada.</p>
      </Card>

      <Card
        titulo="Documentos da competência"
        subtitulo="Checklist do mês (v_documentos_competencia)"
      >
        <Tabela
          colunas={[
            { chave: 'documento_nome', rotulo: 'Documento' },
            {
              chave: 'status',
              rotulo: 'Situação',
              render: (l) => {
                const s = SITUACAO_DOCUMENTO[l.status] || {
                  variante: 'neutro',
                  rotulo: l.status || '—',
                }
                return <Badge variante={s.variante}>{s.rotulo}</Badge>
              },
            },
            {
              chave: 'data_recebimento',
              rotulo: 'Recebido em',
              render: (l) => (l.data_recebimento ? data(l.data_recebimento) : '—'),
            },
          ]}
          linhas={documentos}
          vazio="Sem documentos para a competência."
        />
      </Card>
    </div>
  )
}
