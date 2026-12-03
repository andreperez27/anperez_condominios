import { useMemo, useState } from 'react'
import Card from '../../components/ui/Card.jsx'
import CardIndicador from '../../components/ui/CardIndicador.jsx'
import CartaoFundo from '../../components/ui/CartaoFundo.jsx'
import CartaoSaldoTotal from '../../components/ui/CartaoSaldoTotal.jsx'
import SeletorCompetencia from '../../components/layout/SeletorCompetencia.jsx'
import Badge from '../../components/ui/Badge.jsx'
import Icone from '../../components/ui/Icone.jsx'
import Modal from '../../components/ui/Modal.jsx'
import Tabela from '../../components/ui/Tabela.jsx'
import GraficoLinha from '../../components/graficos/GraficoLinha.jsx'
import GraficoBarra from '../../components/graficos/GraficoBarra.jsx'
import { EstadoCarregando, EstadoErro, EstadoVazio, AvisoSuprimido } from '../../components/ui/Estados.jsx'
import { usePainel } from '../../hooks/usePainel.js'
import { useIndicadoresAnaliticos } from '../../hooks/useIndicadoresAnaliticos.js'
import CartaoIndicadorAnalitico from '../../components/ui/CartaoIndicadorAnalitico.jsx'
import { moeda, percentual, competenciaCurta, numero, data } from '../../lib/formato.js'
import { rotuloCompetencia } from '../../lib/periodos.js'
import { fundosVisiveis } from '../../lib/painel.js'
import { SITUACAO_CONCILIACAO, SITUACAO_COMPETENCIA } from '../../lib/situacoes.js'

/* ============================================================================
   PAINEL — o painel financeiro do condomínio ativo (Etapa C).
   ----------------------------------------------------------------------------
   Tudo vem do banco (views agregadas + `fn_resumo`, que respeita a
   granularidade e o limiar do PAPEL). Nenhum valor é calculado a partir de
   dado de demonstração: quando a consulta volta vazia, o card fica vazio
   ("—") e a tela diz o que falta.

   O PAINEL EM 3 LINHAS
   --------------------
   0. A FAIXA SUPERIOR (Etapa F1): o seletor de competência à esquerda e o
      "Saldo total" à direita, no mesmo nível, com o valor em destaque e a
      composição resumida embaixo (o detalhe abre ao clicar). O card do
      saldo total NÃO se repete na grade de cards.
   1. SALDO: um card por
      fundo (saldo final em destaque; saldo anterior, créditos e débitos no
      detalhe) e o card da "Conta de investimento" (a posição consolidada da
      conta de investimento, extrato do mês em destaque; sem extrato, "—" com
      ÍCONE e texto — nunca 0,00).
   2. MÊS: Receitas ordinárias, Despesas ordinárias, Despesas locais (parte
      das despesas ordinárias) e o Resultado ordinário — e, ao lado, a
      "Variação do saldo no mês", detalhada em resultado ordinário, resultado
      extraordinário e movimentações entre contas (neutras).
   3. GRÁFICOS: a evolução do saldo total e as despesas por categoria — este
      último só para quem passa no gate de granularidade; para quem não passa,
      o aviso de acesso restrito (sem dado).
   ========================================================================== */

/* O rotulo de cada FONTE da competencia (a cobertura vem do banco com o
   nome tecnico; a tela fala a lingua do sindico). So as fontes que alimentam
   os NUMEROS do mes entram no aviso: `extrato` (conta corrente) e
   `planilha_resumo` nunca recebem status de competencia — lista-los diria
   "falta importar" todo mes. */
const ROTULO_FONTE = {
  balancete: 'o balancete',
  caixa_local: 'as despesas locais',
}
const FONTES_DO_MES = Object.keys(ROTULO_FONTE)

/* O componente de dados recebe o painel ja carregado (props), para que o
   teste possa renderiza-lo sem depender do Supabase. */
export default function Dashboard({
  condominioId,
  condominio,
  competencia,
  competencias = [],
  aoMudarCompetencia,
}) {
  const painel = usePainel(condominioId, competencia?.id)
  return (
    <ConteudoDashboard
      {...painel}
      condominioId={condominioId}
      condominio={condominio}
      competencia={competencia}
      competencias={competencias}
      aoMudarCompetencia={aoMudarCompetencia}
    />
  )
}

function ConteudoDashboard({
  condominioId,
  condominio,
  competencia,
  competencias = [],
  aoMudarCompetencia,
  totais = {},
  suprimidoNoMes = false,
  cobertura = [],
  pendencias = [],
  conciliacoes = [],
  saldos = { fundos: [], total: null },
  aplicacoes = { ativas: [], desatualizadas: [], semPosicao: [] },
  saldoTotal = { administradora: null, aplicacoes: null, total: null },
  variacao = {},
  fundoReserva = null,
  caixaLocal = null,
  categorias = [],
  evolucaoSaldo = [],
  documentos = [],
  acessoRubricas = false,
  carregando = false,
  erro = null,
  carregar,
}) {
  const [composicaoAberta, setComposicaoAberta] = useState(false)
  const analise = useIndicadoresAnaliticos(condominioId, competencia?.id)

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

  // --- os numeros do mes ---------------------------------------------
  const contaCondominio = (saldos.fundos || []).find((f) => f.fundo_codigo === 'CC')
  const receitasOrdinarias = contaCondominio ? Number(contaCondominio.creditos || 0) : null
  const despesasOrdinarias = contaCondominio ? Number(contaCondominio.debitos || 0) : null
  const despesasLocais = caixaLocal ? Number(caixaLocal.debitos_despesas || 0) : null
  const percentualDespesasLocais =
    despesasLocais !== null && despesasOrdinarias
      ? (despesasLocais / despesasOrdinarias) * 100
      : null

  // As movimentacoes entre contas (a saida para a conta de investimento e a
  // volta) so ficam separadas quando sao CLASSIFICADAS (a etapa E). ate la,
  // elas estao dentro do resultado extraordinario — e o card avisa.
  const temMovimentacoesClassificadas = useMemo(
    () =>
      (aplicacoes.ativas || []).some(
        (a) => Number(a.aportes || 0) !== 0 || Number(a.resgates || 0) !== 0,
      ),
    [aplicacoes],
  )

  const aplicacaoDoFundo = useMemo(() => {
    if (!fundoReserva) return null
    const vinculadas = (aplicacoes.ativas || [])
      .concat(aplicacoes.desatualizadas || [], aplicacoes.semPosicao || [])
      .filter((a) => a.fundo_origem_id === fundoReserva.fundo?.fundo_id)
    return vinculadas[0] || null
  }, [fundoReserva, aplicacoes])

  // O CARD da conta de investimento NAO depende do balancete: ele mostra a
  // posicao das aplicacoes da COMPETENCIA (a do mes, a desatualizada ou a que
  // nunca teve extrato). Antes ele saia do `fundoReserva` — que so existe com
  // o balancete — e a competencia sem balancete dizia "sem aplicacao
  // cadastrada" mesmo com a posicao do mes conhecida.
  // Com o balancete, mantem o comportamento antigo: o card mostra a aplicacao
  // do FUNDO DE RESERVA. Sem ele, mostra a primeira aplicacao com posicao.
  const aplicacoesDoMes = useMemo(
    () => [
      ...(aplicacoes.ativas || []),
      ...(aplicacoes.desatualizadas || []),
      ...(aplicacoes.semPosicao || []),
    ],
    [aplicacoes],
  )
  const aplicacaoDoCartao = useMemo(() => {
    const comPosicao = aplicacoesDoMes.filter(
      (a) => a.saldo_atual !== null && a.saldo_atual !== undefined,
    )
    if (fundoReserva) {
      const doFundoDeReserva = comPosicao.find(
        (a) => a.fundo_origem_id === fundoReserva.fundo?.fundo_id,
      )
      if (doFundoDeReserva) return doFundoDeReserva
    }
    return comPosicao[0] || aplicacoesDoMes[0] || null
  }, [aplicacoesDoMes, fundoReserva])

  // O QUE FALTA NA COMPETENCIA (a cobertura por fonte do mes). A pagina de um
  // mes com o balancete fora da importacao mostra os cartoes do mes vazios —
  // e precisa DIZER isso, em vez de "sem movimento".
  const fontesFaltando = useMemo(
    () =>
      (cobertura || [])
        .filter((c) => FONTES_DO_MES.includes(c.fonte) && c.status !== 'importado')
        .map((c) => ROTULO_FONTE[c.fonte]),
    [cobertura],
  )
  const listaFontesFaltando =
    fontesFaltando.length <= 1
      ? fontesFaltando[0]
      : `${fontesFaltando.slice(0, -1).join(', ')} e ${fontesFaltando[fontesFaltando.length - 1]}`
  const mesIncompleto = !(saldos.fundos || []).length && fontesFaltando.length > 0

  // O DOCUMENTO do extrato da conta de investimento da competencia: e' ele
  // que diz se o extrato chegou (e se foi RECUSADO — por exemplo, o PDF
  // sem texto legivel).
  const documentoExtrato = useMemo(
    () =>
      (documentos || []).find(
        (d) => d.competencia_id === competencia?.id && d.tipo_documento === 'extrato_aplicacao',
      ) || null,
    [documentos, competencia],
  )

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

  // O estado vazio so vale quando NAO HA NADA a mostrar — inclusive a
  // competencia incompleta: nela os cartoes do mes aparecem vazios, com o
  // aviso do que falta importar, em vez de "sem movimento" (que sugere que o
  // mes nao teve movimento, e nao que a importacao nao aconteceu).
  const semDados =
    !(saldos.fundos || []).length &&
    !(evolucaoSaldo || []).length &&
    !(categorias || []).length &&
    !mesIncompleto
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
          <Badge variante="neutro">sem conciliação</Badge>
        ) : conciliado ? (
          <Badge variante="sucesso">conciliado</Badge>
        ) : (
          <Badge variante="provisorio">provisório</Badge>
        )}
      </header>

      {/* ======== A FAIXA SUPERIOR (Etapa F1) ========
          A esquerda: o seletor de competencia. A direita: o "Saldo total" com
          o valor em destaque — o card SAIU da grade de cards (nao duplica).
          Em tela estreita a faixa empilha: seletor em cima, saldo total logo
          abaixo, em largura total. As entradas de dados (enviar arquivos e
          importar lancamentos) ficam no menu lateral. */}
      <div className="painel__faixa">
        <div className="painel__faixa-esquerda">
          <SeletorCompetencia
            competencias={competencias}
            ativo={competencia?.id}
            aoMudar={aoMudarCompetencia}
          />
        </div>
        <CartaoSaldoTotal
          saldoTotal={saldoTotal}
          aoClicar={() => setComposicaoAberta(true)}
        />
      </div>

      {mesIncompleto ? (
        <div className="aviso" role="status">
          <Icone nome="alerta" tamanho={18} />
          <p>
            <strong>Competência incompleta.</strong> Sem {listaFontesFaltando} de{' '}
            {rotuloPeriodo}, os números do mês ficam incompletos até a importação. O
            que já chegou aparece nos cartões.
          </p>
        </div>
      ) : null}

      {/* E6.7.2-A: analise progressiva. Natureza e estado vem do banco;
          nenhum indicador dependente de documento complementar e' inventado. */}
      <Card
        titulo="Analise da competencia"
        subtitulo="O que o extrato ja permite afirmar e o que ainda depende de documentos"
      >
        {analise.carregando ? (
          <p className="vazio__texto vazio__texto--suave">Carregando indicadores...</p>
        ) : analise.erro ? (
          <p className="aviso aviso--erro" role="alert">
            Nao foi possivel carregar os indicadores desta competencia.
          </p>
        ) : analise.dados ? (
          <>
            <p className="vazio__texto vazio__texto--suave">
              Situacao: {analise.dados.estado_analitico || 'nao determinada'}. Fonte principal:
              extrato mensal. Valores declarados e calculados aparecem com identificacoes
              diferentes; nenhum deles e' apresentado como verificado sem reconciliacao.
            </p>
            <div className="analitico__grade">
              {(analise.dados.indicadores || []).map((indicador) => (
                <CartaoIndicadorAnalitico key={indicador.codigo} indicador={indicador} />
              ))}
            </div>
          </>
        ) : (
          <p className="vazio__texto vazio__texto--suave">
            Selecione uma competencia para ver a analise.
          </p>
        )}
      </Card>

      {semDados ? (
        <EstadoVazio
          titulo="Sem movimento no periodo"
          descricao="Não há dados importados para esta competência."
        />
      ) : (
        <>
          {/* ============ LINHA 1 — SALDO (o "Saldo total" esta na faixa
              superior: ele NAO se repete aqui) ============ */}
          <section className="linha linha--saldo" aria-label="Saldo">
            {/* Um card por fundo COM VALOR: o fundo que o documento traz
                toda zerado nao tem card (oculto) — mas continua na soma do
                saldo total, que confere com o 'SALDO FINAL' do balancete. */}
            {fundosVisiveis(saldos.fundos).map((fundo) => {
              const eFundoDeReserva = fundo.fundo_codigo === 'FR'
              const aplicacao = eFundoDeReserva ? aplicacaoDoFundo : null
              return (
                <CartaoFundo
                  key={fundo.fundo_id || fundo.fundo_codigo}
                  fundo={fundo}
                  aplicacao={aplicacao}
                  total={
                    eFundoDeReserva && fundoReserva && fundoReserva.total !== null
                      ? fundoReserva.total
                      : null
                  }
                />
              )
            })}

            <CartaoContaInvestimento
              aplicacao={aplicacaoDoCartao}
              documento={documentoExtrato}
              periodo={periodoCurto}
            />
          </section>

          {/* O alerta das aplicações desatualizadas (fora do card, para nao
              competir com o numero). */}
          {(aplicacoes.desatualizadas || []).length || (aplicacoes.semPosicao || []).length ? (
            <AvisoAplicacoes aplicacoes={aplicacoes} />
          ) : null}

          {/* ============ LINHA 2 — MES ============ */}
          <section className="linha linha--mes" aria-label="Movimento do mes">
            <CardIndicador
              rotulo="Receitas ordinárias"
              valor={receitasOrdinarias}
              periodo={periodoCurto}
            />
            <CardIndicador
              rotulo="Despesas ordinárias"
              valor={despesasOrdinarias}
              periodo={periodoCurto}
            />
            <CardIndicador
              rotulo="Despesas locais"
              valor={despesasLocais}
              periodo={periodoCurto}
              observacao={
                percentualDespesasLocais !== null
                  ? `${percentual(percentualDespesasLocais)} das despesas ordinarias`
                  : 'parte das despesas do mes'
              }
            />
            <CardIndicador
              rotulo="Resultado ordinário"
              valor={variacao.ordinario}
              periodo={periodoCurto}
            />
            <CartaoVariacao
              variacao={variacao}
              periodo={periodoCurto}
              temMovimentacoesClassificadas={temMovimentacoesClassificadas}
            />
          </section>

          {totais.suprimido || suprimidoNoMes ? <AvisoSuprimido /> : null}

          {/* ============ LINHA 3 — GRAFICOS ============ */}
          <div className="painel__grade">
            <Card
              titulo="Evolução do saldo total"
              subtitulo="Contas na administradora e aplicações, mês a mês"
            >
              {evolucaoSaldo.length ? (
                <GraficoLinha
                  series={evolucaoSaldo.map((e) => ({
                    // o grafico formata o rotulo: aqui vai o dado CRU
                    competencia: `${e.ano}-${String(e.mes).padStart(2, '0')}`,
                    valor: e.total,
                  }))}
                  rotulo="Saldo total por competência"
                />
              ) : (
                <EstadoVazio titulo="Sem serie de saldos" />
              )}
            </Card>

            <Card titulo="Despesas por categoria" subtitulo="Composicao do balancete">
              {acessoRubricas ? (
                categorias.length ? (
                  <GraficoBarra series={categorias} rotulo="Despesas por categoria" />
                ) : (
                  <EstadoVazio titulo="Sem despesas na competencia" />
                )
              ) : (
                <AvisoAcessoRestrito />
              )}
            </Card>

            <Card
              titulo="Situacao das conciliacoes"
              subtitulo="Por fundo"
            >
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
                  ? `${conciliacoesDivergentes.length} divergência(s) e ${semFonte.length} fundo(s) sem fonte`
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
                <EstadoVazio titulo="Nenhuma pendência em aberto" />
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

      <Modal
        aberto={composicaoAberta}
        titulo="Composicao do saldo total"
        aoFechar={() => setComposicaoAberta(false)}
      >
        <ul className="composicao">
          {(saldos.fundos || []).map((f) => (
            <li key={`c-${f.fundo_id}`} className="composicao__item">
              <span>{f.fundo_nome}</span>
              <span className="num">{moeda(f.saldo_final)}</span>
            </li>
          ))}
          <li className="composicao__item composicao__item--total">
            <span>Contas na administradora (confere com o balancete)</span>
            <span className="num">{moeda(saldoTotal.administradora)}</span>
          </li>
          <li className="composicao__item composicao__item--total">
            <span>Aplicações (extrato do síndico)</span>
            <span className="num">{moeda(saldoTotal.aplicacoes)}</span>
          </li>
          <li className="composicao__item composicao__item--total">
            <span>Saldo total</span>
            <span className="num">{moeda(saldoTotal.total)}</span>
          </li>
        </ul>
        <p className="vazio__texto vazio__texto--suave">
          A linha 'SALDO FINAL' do balancete é usada como COMPARAÇÃO das contas
          da administradora — nunca é somada junto com os fundos.
        </p>
      </Modal>
    </div>
  )
}

/* ---------------------------------------------------------------------------
   A CONTA INVESTIMENTO BANCO EXEMPLO
   ---------------------------------------------------------------------------
   O card da conta de investimento (o extrato do BANCO EXEMPLO, consolidado na
   aplicação vinculada ao Fundo de Reserva). Três estados, SEM INVENTAR
   número:
     • com dado do mês        — o saldo em destaque e o MOVIMENTO do mês
       (saldo anterior, aportes, rendimentos e resgates; quando a
       composição não é conhecida, o MOVIMENTO LÍQUIDO no lugar dos
       aportes/resgates — a ETAPA 36, o histórico do BANCO EXEMPLO);
     • sem dado neste mês     — o ÚLTIMO saldo enviado, com a DATA da
       última atualização (o "Saldo de dd/mm/AAAA, último extrato BANCO EXEMPLO
       recebido") e o aviso de quantos meses estão em atraso (o valor
       antigo NUNCA aparece como se fosse o saldo do mês);
     • sem dado algum         — "—", com o aviso (ou com o motivo da
       recusa, quando o documento foi recusado por estar ilegível).
   A ORIGEM da posição (extrato, histórico do app antigo ou repetido) é
   a que a view `v_saldos_aplicacoes` expõe — a repetição é computada
   POR ELA e nunca aparece como dado real.
   O alerta detalhado continua no aviso abaixo da linha (AvisoAplicacoes).
   ------------------------------------------------------------------------ */
function CartaoContaInvestimento({ aplicacao, periodo, documento }) {
  const temNumero = (v) => v !== null && v !== undefined && !Number.isNaN(Number(v))
  const ativa = Boolean(aplicacao) && temNumero(aplicacao.saldo_atual)
  const ultima = !ativa && Boolean(aplicacao) && temNumero(aplicacao.saldo_ultima_posicao)
  const valor = ativa
    ? Number(aplicacao.saldo_atual)
    : ultima
      ? Number(aplicacao.saldo_ultima_posicao)
      : null
  // ETAPA 36: a DATA do dado que gerou a posicao (o fim do periodo do
  // extrato, ou o ultimo dia da competencia no historico) — antes de
  // existir a data, a competencia da posicao.
  const dataPosicao = aplicacao?.data_ultima_atualizacao
    ? data(aplicacao.data_ultima_atualizacao)
    : aplicacao
      ? competenciaCurta(
          `${aplicacao.competencia_posicao_ano}-${String(aplicacao.competencia_posicao_mes || 0).padStart(2, '0')}`,
        )
      : null
  // A origem da posicao: o extrato do BANCO EXEMPLO, a planilha do app antigo ou a
  // repeticao do saldo (que a view IGNORA — a repeticao e' computada por
  // ela, nunca contada como dado real).
  const origem = aplicacao?.posicao_origem || 'extrato'
  const nomeAplicacao = aplicacao?.aplicacao_nome || 'conta de investimento'
  const rotuloOrigem =
    origem === 'planilha_historica'
      ? 'saldo do histórico — planilha do app antigo'
      : 'extrato do mês no lugar'
  // Quando a planilha traz o movimento SEM a composicao, o valor fica em
  // movimentacao_liquida (aportes/resgates NULL — nunca zero inventado).
  const temComposicao =
    temNumero(aplicacao?.aportes) || temNumero(aplicacao?.resgates)
  const movLiquido = !temComposicao && temNumero(aplicacao?.movimentacao_liquida)
  const meses = aplicacao?.meses_atraso
  const recusado = documento?.status === 'recusado'

  return (
    <article className={`indicador ${ativa ? 'indicador--neutro' : 'indicador--alerta'}`}>
      <p className="rotulo">Conta de investimento</p>
      <p className="indicador__valor num">{moeda(valor)}</p>
      {ativa ? (
        <dl className="indicador__detalhe">
          <div>
            <dt>Saldo anterior</dt>
            <dd className="num">{moeda(aplicacao.saldo_anterior)}</dd>
          </div>
          {movLiquido ? (
            <div>
              <dt>Movimento líquido</dt>
              <dd className="num">
                {Number(aplicacao.movimentacao_liquida) < 0
                  ? `− ${moeda(Math.abs(aplicacao.movimentacao_liquida))}`
                  : Number(aplicacao.movimentacao_liquida) > 0
                    ? `+ ${moeda(aplicacao.movimentacao_liquida)}`
                    : moeda(aplicacao.movimentacao_liquida)}
              </dd>
            </div>
          ) : (
            <>
              <div>
                <dt>Aportes</dt>
                <dd className="num">
                  {Number(aplicacao.aportes || 0) > 0
                    ? `+ ${moeda(aplicacao.aportes)}`
                    : moeda(aplicacao.aportes)}
                </dd>
              </div>
              <div>
                <dt>Resgates</dt>
                <dd className="num">
                  {Number(aplicacao.resgates || 0) > 0
                    ? `− ${moeda(aplicacao.resgates)}`
                    : moeda(aplicacao.resgates)}
                </dd>
              </div>
            </>
          )}
          <div>
            <dt>Rendimentos</dt>
            <dd className="num">
              {Number(aplicacao.rendimentos || 0) > 0
                ? `+ ${moeda(aplicacao.rendimentos)}`
                : moeda(aplicacao.rendimentos)}
            </dd>
          </div>
        </dl>
      ) : null}
      <p className="indicador__aviso">
        {ativa ? (
          <>
            <Icone nome="check" tamanho={16} />
            <span>{rotuloOrigem}</span>
          </>
        ) : ultima ? (
          <>
            <Icone nome="alerta" tamanho={16} />
            <span>
              Saldo de {dataPosicao}
              {origem === 'extrato' ? `, último extrato ${nomeAplicacao} recebido` : ''}
              {meses ? ` — ${numero(meses)} mes(es) em atraso` : ''}
            </span>
          </>
        ) : (
          <>
            <Icone nome="alerta" tamanho={16} />
            <span>
              {recusado
                ? `extrato recusado — peça uma nova emissão à ${nomeAplicacao}`
                : aplicacao
                  ? 'sem extrato recebido até agora'
                  : 'sem aplicação cadastrada'}
            </span>
          </>
        )}
      </p>
      {periodo ? <p className="indicador__periodo">{periodo}</p> : null}
    </article>
  )
}

/* ---------------------------------------------------------------------------
   A "VARIACAO DO SALDO NO MES"
   ---------------------------------------------------------------------------
   A variacao das contas da administradora = resultado ordinario + resultado
   extraordinário + movimentações entre contas (neutras). As movimentações são
   o dinheiro que mudou de lugar dentro do condomínio (a saída para a conta
   de investimento e a volta): não são receita nem despesa.
   ------------------------------------------------------------------------ */
function CartaoVariacao({ variacao, periodo, temMovimentacoesClassificadas = true }) {
  return (
    <article className="indicador indicador--variacao">
      <p className="rotulo">Variação do saldo no mês</p>
      <p className="indicador__valor num">{moeda(variacao?.variacao)}</p>
      <dl className="indicador__detalhe">
        <div>
          <dt>Resultado ordinário</dt>
          <dd className="num">{moeda(variacao?.ordinario)}</dd>
        </div>
        <div>
          <dt>Resultado extraordinário</dt>
          <dd className="num">{moeda(variacao?.extraordinario)}</dd>
        </div>
        <div>
          <dt>Movimentações entre contas</dt>
          <dd className="num">{moeda(variacao?.movimentacoes)}</dd>
        </div>
      </dl>
      {!temMovimentacoesClassificadas ? (
        <p className="indicador__aviso indicador__aviso--atencao">
          <Icone nome="alerta" tamanho={16} />
          <span>
            O resultado extraordinário inclui movimentações entre contas ainda
            não classificadas
          </span>
        </p>
      ) : null}
      {periodo ? <p className="indicador__periodo">{periodo}</p> : null}
    </article>
  )
}

/* ---------------------------------------------------------------------------
   O AVISO DAS APLICACOES
   ---------------------------------------------------------------------------
   A posição desatualizada (o extrato da conta de investimento não chegou no
   mês) NÃO entra no saldo total: ela aparece separada, com o alerta e a
   pendência de auditoria ("sem extrato desde AAAA-MM" e quantos meses estão
   em atraso).
   ------------------------------------------------------------------------ */
function AvisoAplicacoes({ aplicacoes }) {
  const linhas = []
  for (const a of aplicacoes.desatualizadas || []) {
    linhas.push({
      aplicacao: a,
      texto: `sem extrato desde ${competenciaCurta(
        `${a.competencia_posicao_ano}-${String(a.competencia_posicao_mes || 0).padStart(2, '0')}`,
      )}`,
      meses: a.meses_atraso,
    })
  }
  for (const a of aplicacoes.semPosicao || []) {
    linhas.push({
      aplicacao: a,
      texto: 'sem extrato recebido até agora',
      meses: null,
    })
  }
  if (!linhas.length) return null

  return (
    <div className="aviso" role="status">
      <Icone nome="alerta" tamanho={18} />
      <ul className="aviso__lista">
        {linhas.map(({ aplicacao, texto, meses }) => (
          <li key={aplicacao.aplicacao_id}>
            <strong>{aplicacao.aplicacao_nome}</strong>: {texto}
            {meses ? ` — ${numero(meses)} mes(es) em atraso` : ''}. A posicao
            NAO entra no saldo total deste mes.
          </li>
        ))}
      </ul>
    </div>
  )
}

/* O aviso de acesso restrito: o grafico de categorias so existe para quem
   tem granularidade rubrica. Quem não tem vê o aviso — e NENHUM dado. */
function AvisoAcessoRestrito() {
  return (
    <div className="aviso aviso--restrito" role="status">
      <Icone nome="controle" tamanho={18} />
      <p>
        <strong>Acesso restrito.</strong> A composição por categoria exige
        granularidade por rubrica, que o seu papel nao tem. O grafico nao e'
        exibido.
      </p>
    </div>
  )
}
