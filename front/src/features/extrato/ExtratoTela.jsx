import { Link } from 'react-router-dom'
import SeletorCompetencia from '../../components/layout/SeletorCompetencia.jsx'
import Card from '../../components/ui/Card.jsx'
import CardIndicador from '../../components/ui/CardIndicador.jsx'
import Tabela from '../../components/ui/Tabela.jsx'
import Badge from '../../components/ui/Badge.jsx'
import Icone from '../../components/ui/Icone.jsx'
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
  const semLancamentos = !periodo || (painel.lancamentos || []).length === 0

  return (
    <section className="extrato-secao" aria-label="Extrato consolidado">
      {periodo ? (
        semLancamentos ? (
          <EstadoVazio
            titulo="lançamentos ainda não importados"
            descricao={`Os agregados de ${rotuloPeriodo} virão dos extratos da administradora após a importação. Nenhum valor é exibido como zero.`}
          />
        ) : (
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
            {totais.ressalva ? (
              <p className="aviso aviso--permissao" role="status">
                {totais.ressalva}
              </p>
            ) : null}
            <p className="extrato-nota">
              Origem: `v_resultado_liquido`, alimentada pelos lançamentos importados. A
              classificação original da administradora e a classificação analítica do
              aplicativo são exibidas separadamente; nenhuma é promovida automaticamente.
            </p>
          </>
        )
      ) : (
        <EstadoVazio
          titulo="Competência não selecionada"
          descricao="Selecione uma competência para consultar os agregados."
        />
      )}
    </section>
  )
}

function IndicadorDocumento({ lancamento }) {
  const situacao = lancamento.situacao_documento
  if (situacao === 'CONFIRMADO') {
    return (
      <span className="extrato-doc extrato-doc--ok" title="Documento confirmado">
        <Icone nome="check" tamanho={16} /> <span>documento</span>
      </span>
    )
  }
  if (situacao === 'SUGERIDO') {
    return (
      <span className="extrato-doc" title="Ver documento sugerido">
        <Icone nome="lupa" tamanho={16} /> <span>ver</span>
      </span>
    )
  }
  return (
    <span className="extrato-doc extrato-doc--anexar" title="Anexar documento">
      <Icone nome="anexar" tamanho={16} /> <span>anexar</span>
    </span>
  )
}

function Analitico({ painel }) {
  const fundos = painel.saldos?.fundos || []
  const total = painel.saldos?.total || null
  const linhasFundos = total
    ? [...fundos, { ...total, id: 'total', fundo_nome: 'Total' }]
    : fundos

  const aplicacoes = [
    ...(painel.aplicacoes?.ativas || []),
    ...(painel.aplicacoes?.desatualizadas || []),
    ...(painel.aplicacoes?.semPosicao || []),
  ]
  const grupos = painel.gruposLancamentos || []

  const linhasDetalhadas = []
  for (const g of grupos) {
    for (const l of g.linhas) {
      linhasDetalhadas.push({
        id: l.lancamento_id,
        conta: g.chave,
        historico: l.historico || '—',
        valor: l.valor,
        tipo: l.tipo_movimento,
        documento: l,
        classificacao: l,
        subtotal: false,
      })
    }
    linhasDetalhadas.push({
      id: `subtotal-${g.chave}`,
      conta: `Subtotal · ${g.chave}`,
      historico: `${g.linhas.length} lançamento(s)${g.pendentesClassificacao ? ` · ${g.pendentesClassificacao} pendente(s) de classificação` : ''}`,
      valor: null,
      tipo: null,
      subtotal: true,
      creditos: g.creditos,
      debitos: g.debitos,
    })
  }

  const totalGeral = painel.saldoTotal?.total ?? null
  const totalAdministradora = painel.saldoTotal?.administradora ?? null
  const totalAplicacoes = painel.saldoTotal?.aplicacoes ?? null

  return (
    <section className="extrato-secao" aria-label="Extrato analítico">
      <Card titulo="Saldos por fundo" subtitulo="Administradora · origem: v_saldos_fundos_competencia">
        <Tabela
          colunas={[
            { chave: 'fundo_nome', rotulo: 'Fundo' },
            { chave: 'saldo_anterior', rotulo: 'Saldo anterior', numerica: true, render: (l) => moeda(l.saldo_anterior) },
            { chave: 'creditos', rotulo: 'Créditos', numerica: true, render: (l) => moeda(l.creditos) },
            { chave: 'debitos', rotulo: 'Débitos', numerica: true, render: (l) => moeda(l.debitos) },
            { chave: 'saldo_final', rotulo: 'Saldo final', numerica: true, render: (l) => moeda(l.saldo_final) },
          ]}
          linhas={linhasFundos}
          vazio="Sem movimento no período."
        />
      </Card>

      <Card
        titulo="Aplicações financeiras (BTG)"
        subtitulo="Bloco separado — não entra nos créditos e débitos da administradora"
      >
        <Tabela
          colunas={[
            { chave: 'aplicacao_nome', rotulo: 'Aplicação' },
            { chave: 'saldo_anterior', rotulo: 'Saldo anterior', numerica: true, render: (l) => moeda(l.saldo_anterior) },
            { chave: 'aportes', rotulo: 'Aportes da administradora', numerica: true, render: (l) => moeda(l.aportes) },
            { chave: 'resgates', rotulo: 'Retiradas para a administradora', numerica: true, render: (l) => moeda(l.resgates) },
            { chave: 'rendimentos', rotulo: 'Rendimento', numerica: true, render: (l) => moeda(l.rendimentos) },
            { chave: 'saldo_atual', rotulo: 'Saldo final', numerica: true, render: (l) => moeda(l.saldo_atual ?? l.saldo_ultima_posicao) },
          ]}
          linhas={aplicacoes}
          vazio="Sem posição de aplicação nesta competência."
        />
      </Card>

      <div className="linha linha--mes">
        <CardIndicador rotulo="Saldo total geral" valor={totalGeral} periodo={null} suprimido={false} />
        <CardIndicador rotulo="Administradora" valor={totalAdministradora} periodo={null} suprimido={false} />
        <CardIndicador rotulo="Aplicações" valor={totalAplicacoes} periodo={null} suprimido={false} />
      </div>

      <Card titulo="Lançamentos detalhados" subtitulo="Agrupados por conta · o dado base é o lançamento">
        <Tabela
          colunas={[
            { chave: 'conta', rotulo: 'Conta / grupo' },
            { chave: 'historico', rotulo: 'Histórico' },
            { chave: 'valor', rotulo: 'Valor', numerica: true, render: (l) => (l.subtotal ? '—' : moeda(l.valor)) },
            { chave: 'tipo', rotulo: 'Tipo', render: (l) => (l.subtotal ? '—' : l.tipo === 'credito' ? 'Crédito' : 'Débito') },
            { chave: 'creditos', rotulo: 'Subtotal créditos', numerica: true, render: (l) => (l.subtotal ? moeda(l.creditos) : '—') },
            { chave: 'debitos', rotulo: 'Subtotal débitos', numerica: true, render: (l) => (l.subtotal ? moeda(l.debitos) : '—') },
            { chave: 'documento', rotulo: 'Documento', render: (l) => (l.subtotal ? '—' : <IndicadorDocumento lancamento={l.documento} />) },
            {
              chave: 'classificacao',
              rotulo: 'Classificação',
              render: (l) =>
                l.subtotal ? '—' : l.classificacao?.classificacao_pendente ? (
                  <Badge variante="provisorio">pendente de classificação</Badge>
                ) : (
                  <Badge variante="sucesso">classificado</Badge>
                ),
            },
          ]}
          linhas={linhasDetalhadas}
          vazio="Lançamentos ainda não importados."
        />
      </Card>

      <p className="extrato-nota">
        Os blocos (a) e (b) são independentes: as transferências entre a administradora e o BTG
        aparecem em cada lado, mas não são somadas duas vezes no saldo total geral. A tabela
        detalhada lista os lançamentos mesmo sem classificação ou com código não mapeado;
        nesses casos o grupo "Sem conta mapeada" e o indicador de classificação pendente
        mantêm o valor, o saldo e os totais intactos.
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
