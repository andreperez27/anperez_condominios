import { useMemo } from 'react'
import Card from '../../components/ui/Card.jsx'
import CardIndicador from '../../components/ui/CardIndicador.jsx'
import Badge from '../../components/ui/Badge.jsx'
import Tabela from '../../components/ui/Tabela.jsx'
import GraficoLinha from '../../components/graficos/GraficoLinha.jsx'
import GraficoBarra from '../../components/graficos/GraficoBarra.jsx'
import { EstadoCarregando, EstadoErro, EstadoVazio, AvisoSuprimido } from '../../components/ui/Estados.jsx'
import { usePainel } from '../../hooks/usePainel.js'
import { moeda, competenciaCurta, numero } from '../../lib/formato.js'
import { rotuloCompetencia } from '../../lib/periodos.js'
import { SITUACAO_CONCILIACAO, SITUACAO_COMPETENCIA } from '../../lib/situacoes.js'

/* ============================================================================
   PAINEL — o painel financeiro do condomínio ativo.
   ----------------------------------------------------------------------------
   Tudo vem do banco (views agregadas + `fn_resumo`, que respeita a
   granularidade e o limiar do PAPEL). Nenhum valor é calculado a partir de
   dado de demonstração: quando a consulta volta vazia, o card fica vazio
   ("—") e a tela diz o que falta.
   ========================================================================== */

/* O componente de dados recebe o painel ja carregado (props), para que o
   teste possa renderiza-lo sem depender do Supabase. */
export default function Dashboard({ condominioId, condominio, competencia }) {
  const painel = usePainel(condominioId, competencia?.id)
  return (
    <ConteudoDashboard
      {...painel}
      condominioId={condominioId}
      condominio={condominio}
      competencia={competencia}
    />
  )
}

function ConteudoDashboard({
  condominioId,
  condominio,
  competencia,
  evolucao = [],
  composicao = [],
  totais = {},
  saldoAcumulado = null,
  saldoDisponivel = false,
  suprimidoNoMes = false,
  cobertura = [],
  pendencias = [],
  conciliacoes = [],
  carregando = false,
  erro = null,
  carregar,
}) {
  const pendenciasAbertas = useMemo(
    () => (pendencias || []).filter((p) => p.status === 'aberta' || p.status === 'em_analise'),
    [pendencias],
  )
  const totalPendencias = pendenciasAbertas.reduce((s, p) => s + Number(p.qtd || 0), 0)

  const conciliacoesDivergentes = useMemo(
    () => (conciliacoes || []).filter((c) => c.status === 'divergente'),
    [conciliacoes],
  )
  const semFonte = useMemo(
    () => (conciliacoes || []).filter((c) => c.status === 'sem_fonte'),
    [conciliacoes],
  )
  const temConciliacoes = (conciliacoes || []).length > 0
  const conciliado =
    temConciliacoes &&
    (conciliacoes || []).every((c) => c.status === 'conciliado' || c.status === 'nao_aplicavel')

  // O rotulo da competencia vem do contexto (AAAA-MM); o uuid e' do banco.
  const rotuloPeriodo = competencia
    ? rotuloCompetencia(`${competencia.ano}-${String(competencia.mes).padStart(2, '0')}`)
    : null
  const periodoCurto = competencia
    ? competenciaCurta(`${competencia.ano}-${String(competencia.mes).padStart(2, '0')}`)
    : null

  if (!condominioId) {
    return (
      <EstadoVazio
        titulo="Selecione um condominio"
        descricao="O painel so mostra dados de um condominio por vez."
      />
    )
  }
  if (carregando) return <EstadoCarregando mensagem="Carregando o painel..." />
  if (erro) return <EstadoErro mensagem={erro} aoTentarNovamente={carregar} />

  const semDados = !totais.creditos && !totais.debitos && !(evolucao || []).length
  const situacaoCompetencia = conciliacoes.find((c) => c.situacao_competencia)?.situacao_competencia

  return (
    <div className="painel">
      <header className="painel__cabecalho">
        <div>
          <h1>Dashboard</h1>
          <p className="painel__subtitulo">
            {condominio?.nome || 'Condominio'}
            {rotuloPeriodo ? ` · ${rotuloPeriodo}` : ' · sem competencia selecionada'}
          </p>
        </div>
        {situacaoCompetencia ? (
          <Badge variante={SITUACAO_COMPETENCIA[situacaoCompetencia]?.variante || 'neutro'}>
            {SITUACAO_COMPETENCIA[situacaoCompetencia]?.rotulo || situacaoCompetencia}
          </Badge>
        ) : !temConciliacoes ? (
          <Badge variante="neutro">sem conciliacao</Badge>
        ) : conciliado ? (
          <Badge variante="sucesso">conciliado</Badge>
        ) : (
          <Badge variante="provisorio">provisorio</Badge>
        )}
      </header>

      {semDados ? (
        <EstadoVazio
          titulo="Sem movimento no periodo"
          descricao="Nao ha lancamentos importados para esta competencia."
        />
      ) : (
        <>
          <div className="indicadores">
            <CardIndicador
              rotulo="Saldo acumulado"
              valor={saldoDisponivel ? saldoAcumulado : null}
              periodo={periodoCurto}
              observacao={
                saldoDisponivel
                  ? 'acumulado ate a competencia'
                  : 'visibilidade restrita ao nivel de rubrica'
              }
            />
            <CardIndicador
              rotulo="Receitas"
              valor={totais.creditos}
              periodo={periodoCurto}
              suprimido={totais.suprimido}
            />
            <CardIndicador
              rotulo="Despesas"
              valor={totais.debitos}
              periodo={periodoCurto}
              suprimido={totais.suprimido}
            />
            <CardIndicador
              rotulo="Resultado do mes"
              valor={totais.resultado}
              periodo={periodoCurto}
              suprimido={totais.suprimido}
              provisorio={!conciliado}
            />
            <CardIndicador
              rotulo="Lancamentos"
              valor={totais.qtdLancamentos}
              formato="inteiro"
              periodo={periodoCurto}
            />
            <CardIndicador
              rotulo="Transferencias internas"
              valor={totais.transferenciasPendentes}
              periodo={periodoCurto}
              observacao={
                totais.transferenciasConfirmadas !== null &&
                totais.transferenciasConfirmadas !== undefined
                  ? `${moeda(totais.transferenciasConfirmadas)} confirmadas`
                  : undefined
              }
            />
          </div>

          {totais.suprimido || suprimidoNoMes ? <AvisoSuprimido /> : null}

          <div className="painel__grade">
            <Card titulo="Evolucao mensal" subtitulo="Resultado do periodo por competencia">
              <GraficoLinha
                series={evolucao
                  .filter((e) => e.competencia)
                  .map((e) => ({ competencia: e.competencia, valor: e.valor }))}
                rotulo="Resultado por competencia"
              />
            </Card>

            <Card titulo="Composicao de despesas" subtitulo="Maiores fundos da competencia">
              {composicao.length ? (
                <GraficoBarra series={composicao} rotulo="Despesas por fundo" />
              ) : (
                <EstadoVazio titulo="Sem despesas na competencia" />
              )}
            </Card>

            <Card titulo="Situacao das conciliacoes" subtitulo="Por fundo">
              <Tabela
                colunas={[
                  { chave: 'fundo_nome', rotulo: 'Fundo' },
                  {
                    chave: 'status',
                    rotulo: 'Situacao',
                    render: (l) => {
                      const s = SITUACAO_CONCILIACAO[l.status] || SITUACAO_CONCILIACAO.sem_fonte
                      return <Badge variante={s.variante}>{s.rotulo}</Badge>
                    },
                  },
                  {
                    chave: 'diferenca_creditos',
                    rotulo: 'Dif. creditos',
                    numerica: true,
                    render: (l) => moeda(l.diferenca_creditos),
                  },
                  {
                    chave: 'diferenca_debitos',
                    rotulo: 'Dif. debitos',
                    numerica: true,
                    render: (l) => moeda(l.diferenca_debitos),
                  },
                ]}
                linhas={conciliacoes || []}
                vazio="Nenhum fundo conciliado nesta competencia."
              />
            </Card>

            <Card
              titulo="Alertas"
              subtitulo={
                conciliacoesDivergentes.length || semFonte.length
                  ? `${conciliacoesDivergentes.length} divergencia(s) e ${semFonte.length} fundo(s) sem fonte`
                  : 'Nenhum alerta de conciliacao'
              }
            >
              {conciliacoesDivergentes.length || semFonte.length ? (
                <ul className="cobertura">
                  {conciliacoesDivergentes.map((c) => (
                    <li key={c.fundo_id} className="cobertura__item">
                      <span>{c.fundo_nome}</span>
                      <Badge variante="erro">
                        {moeda(c.diferenca_creditos)} / {moeda(c.diferenca_debitos)}
                      </Badge>
                    </li>
                  ))}
                  {semFonte.map((c) => (
                    <li key={`s-${c.fundo_id}`} className="cobertura__item">
                      <span>{c.fundo_nome}</span>
                      <Badge variante="alerta">sem fonte</Badge>
                    </li>
                  ))}
                </ul>
              ) : (
                <EstadoVazio titulo="Nenhum fundo divergente" />
              )}
            </Card>

            <Card
              titulo="Pendencias e cobertura"
              subtitulo={`${totalPendencias} pendencia(s) em aberto`}
            >
              {pendenciasAbertas.length ? (
                <Tabela
                  colunas={[
                    { chave: 'tipo', rotulo: 'Tipo' },
                    { chave: 'gravidade', rotulo: 'Gravidade' },
                    { chave: 'qtd', rotulo: 'Qtd.', numerica: true, render: (l) => numero(l.qtd) },
                    {
                      chave: 'mais_antiga',
                      rotulo: 'Mais antiga',
                      render: (l) =>
                        l.mais_antiga ? new Date(l.mais_antiga).toLocaleDateString('pt-BR') : '—',
                    },
                  ]}
                  linhas={pendenciasAbertas}
                />
              ) : (
                <EstadoVazio titulo="Nenhuma pendencia em aberto" />
              )}
              {cobertura?.length ? (
                <ul className="cobertura">
                  {cobertura.map((c) => (
                    <li key={`${c.fonte}-${c.ano}-${c.mes}`} className="cobertura__item">
                      <span>
                        {competenciaCurta(`${c.ano}-${String(c.mes).padStart(2, '0')}`)} · {c.fonte}
                      </span>
                      <Badge variante={c.status === 'importado' ? 'sucesso' : 'alerta'}>
                        {c.status}
                      </Badge>
                    </li>
                  ))}
                </ul>
              ) : null}
            </Card>
          </div>
        </>
      )}
    </div>
  )
}
