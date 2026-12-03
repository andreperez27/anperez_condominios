import { useState } from 'react'
import Card from '../../components/ui/Card.jsx'
import Badge from '../../components/ui/Badge.jsx'
import Botao from '../../components/ui/Botao.jsx'
import Tabela from '../../components/ui/Tabela.jsx'
import Modal from '../../components/ui/Modal.jsx'
import Campo from '../../components/ui/Campo.jsx'
import SeletorCompetencia from '../../components/layout/SeletorCompetencia.jsx'
import { EstadoCarregando, EstadoErro, EstadoVazio } from '../../components/ui/Estados.jsx'
import { useConciliacao } from '../../hooks/useConciliacao.js'
import { useSessao } from '../../context/SessaoContexto.jsx'
import { moeda, dataHora, competenciaCurta } from '../../lib/formato.js'
import {
  SITUACAO_CONCILIACAO,
  SITUACAO_COMPETENCIA,
  SITUACAO_PENDENCIA,
  GRAVIDADE_PENDENCIA,
} from '../../lib/situacoes.js'

/* ============================================================================
   CONCILIACAO — o primeiro modulo operacional.
   ----------------------------------------------------------------------------
   O modulo nao decide nada: ele apresenta o que o banco calculou e dispara as
   operacoes que o banco autoriza.

   • "Reconciliar" so aparece (e so funciona) para o AUDITOR do condominio —
     e o banco e' quem recusa o resto (42501).
   • Resolver uma pendencia exige justificativa e NAO promove a competencia.
   • Nenhuma operacao e considerada concluida sem a releitura do estado.
   ========================================================================== */

export default function Conciliacao({
  condominioId,
  condominio,
  competencia,
  competencias = [],
  aoMudarCompetencia,
}) {
  const { papeis } = useSessao()
  const podeReconciliar = papeis.includes('auditor')
  const painel = useConciliacao(condominioId, competencia)

  const [confirmarCompilacao, setConfirmarCompilacao] = useState(false)
  const [pendenciaAberta, setPendenciaAberta] = useState(null)
  const [statusEscolhido, setStatusEscolhido] = useState('resolvida')
  const [justificativa, setJustificativa] = useState('')
  const [erroFormulario, setErroFormulario] = useState(null)

  // A faixa de topo da tela: o seletor de competencia fica AQUI (ele saiu
  // da barra comum do app na Etapa F1) — assim o usuario escolhe o mes
  // mesmo quando a tela so tem o aviso "selecione uma competencia".
  const faixaCompetencia = (
    <div className="app__filtros">
      <SeletorCompetencia
        competencias={competencias}
        ativo={competencia?.id}
        aoMudar={aoMudarCompetencia}
      />
    </div>
  )

  if (!condominioId) {
    return (
      <EstadoVazio
        titulo="Selecione um condominio"
        descricao="A conciliacao e feita por condominio e competencia."
      />
    )
  }
  if (!competencia) {
    return (
      <div className="painel">
        {faixaCompetencia}
        <EstadoVazio
          titulo="Selecione uma competencia"
          descricao="A conciliacao compares extrato e balancete de uma competencia."
        />
      </div>
    )
  }
  if (painel.carregando && !(painel.fundos || []).length) {
    return <EstadoCarregando mensagem="Carregando a conciliacao..." />
  }
  if (painel.erro && !(painel.fundos || []).length) {
    return <EstadoErro mensagem={painel.erro} aoTentarNovamente={painel.carregar} />
  }

  const { resumo, fundos, fontes, historico, pendencias } = painel
  const periodo = competenciaCurta(`${competencia.ano}-${String(competencia.mes).padStart(2, '0')}`)

  async function aoResolver() {
    setErroFormulario(null)
    if (statusEscolhido === 'resolvida' && justificativa.trim().length < 5) {
      setErroFormulario('Escreva a justificativa da resolucao (a trilha de auditoria exige).')
      return
    }
    const r = await painel.transicionar(pendenciaAberta.id, statusEscolhido, justificativa.trim())
    if (r.ok) {
      setPendenciaAberta(null)
      setJustificativa('')
      setStatusEscolhido('resolvida')
    } else {
      setErroFormulario(r.mensagem)
    }
  }

  return (
    <div className="painel">
      {faixaCompetencia}
      <header className="painel__cabecalho">
        <div>
          <h1>Conciliação</h1>
          <p className="painel__subtitulo">
            {condominio?.nome || 'Condominio'} · {periodo} · tolerancia (R$) {' '}
            {resumo.tolerancia === null ? '—' : moeda(resumo.tolerancia)}
          </p>
        </div>
        {resumo.situacaoCompetencia ? (
          <Badge variante={SITUACAO_COMPETENCIA[resumo.situacaoCompetencia]?.variante || 'neutro'}>
            {SITUACAO_COMPETENCIA[resumo.situacaoCompetencia]?.rotulo ||
              resumo.situacaoCompetencia}
          </Badge>
        ) : (
          <Badge variante="neutro">nao conciliada</Badge>
        )}
        {painel.compilacao?.requer_recompilacao ? (
          <Badge variante="alerta">alteracoes: recompilar</Badge>
        ) : (
          <Badge
            variante={
              {
                calculado: 'info',
                complementado: 'sucesso',
                conciliado: 'sucesso',
                divergencia: 'alerta',
                pendente_documentacao: 'neutro',
              }[painel.compilacao?.estado_analitico] || 'neutro'
            }
          >
            {{
              calculado: 'calculado',
              complementado: 'complementado',
              conciliado: 'conciliado',
              divergencia: 'divergencia a esclarecer',
              pendente_documentacao: 'aguardando documentos',
            }[painel.compilacao?.estado_analitico] ||
              (painel.compilacao?.compilada
                ? `compilada v${painel.compilacao.versao}`
                : 'nao compilada')}
          </Badge>
        )}
      </header>

      {painel.ultimaOperacao ? (
        <p className={painel.ultimaOperacao.ok ? 'aviso aviso--ok' : 'aviso aviso--erro'} role="status">
          {painel.ultimaOperacao.mensagem}
        </p>
      ) : null}

      <Card
        titulo="Analise da competencia"
        subtitulo="Origem, limitacoes e pendencias da analise progressive"
      >
        {painel.compilacao ? (
          <>
            <p className="vazio__texto vazio__texto--suave">
              Fonte principal: extrato mensal. Estado:{' '}
              {painel.compilacao.estado_analitico || 'nao compilada'}.
              Atualizado em: {dataHora(painel.compilacao.compilado_em)}.
            </p>
            {painel.compilacao.resumo_declarado &&
            Object.keys(painel.compilacao.resumo_declarado).length ? (
              <p className="vazio__texto">
                Saldos DECLARADOS no extrato: inicial {moeda(painel.compilacao.resumo_declarado.saldo_inicial)};
                final {moeda(painel.compilacao.resumo_declarado.saldo_final)}. Origem: documento.
              </p>
            ) : (
              <p className="vazio__texto vazio__texto--suave">
                Saldo inicial/final ainda nao declarados em nenhum extrato processado.
              </p>
            )}
            <p className="vazio__texto vazio__texto--suave">
              Documentos complementares recebidos:{' '}
              {(painel.compilacao.documentos_complementares || []).length
                ? (painel.compilacao.documentos_complementares || []).join(', ')
                : 'nenhum'}.
            </p>
            {painel.compilacao.impacto_pendencias ? (
              <p className="vazio__texto vazio__texto--suave">
                Pendencias: {painel.compilacao.impacto_pendencias.impede || 0} impede(m) conclusao;{' '}
                {painel.compilacao.impacto_pendencias.limita || 0} apenas limita(m) o detalhe.
              </p>
            ) : null}
            {painel.compilacao.limitacoes?.length ? (
              <ul className="cobertura">
                {painel.compilacao.limitacoes.map((texto) => (
                  <li key={texto} className="cobertura__item">
                    <Badge variante="alerta">ressalva</Badge>
                    <span>{texto}</span>
                  </li>
                ))}
              </ul>
            ) : null}
          </>
        ) : (
          <p className="vazio__texto vazio__texto--suave">
            Compilaçao ainda nao executada para esta competencia.
          </p>
        )}
      </Card>

      <div className="acoes">
        {podeReconciliar ? (
          <>
            <Botao
              variante="secundario"
              icone="controle"
              carregando={painel.compilando}
              desabilitado={painel.compilando || painel.executando}
              onClick={() => setConfirmarCompilacao(true)}
            >
              Compilar competencia
            </Botao>
            <Botao
              variante="primario"
              icone="controle"
              carregando={painel.executando}
              desabilitado={painel.executando || painel.compilando}
              onClick={painel.reconciliar}
            >
              Reconciliar competencia
            </Botao>
          </>
        ) : (
          <p className="aviso aviso--permissao">
            Somente o auditor do condominio pode executar a conciliacao. Voce pode consultar
            o resultado.
          </p>
        )}
      </div>

      <div className="painel__grade">
        <Card
          titulo="Fontes da competencia"
          subtitulo="O que foiimportado para o periodo"
        >
          {fontes?.length ? (
            <ul className="cobertura">
              {fontes.map((f) => (
                <li key={f.fonte} className="cobertura__item">
                  <span>{f.fonte}</span>
                  <Badge variante={f.status === 'importado' ? 'sucesso' : 'alerta'}>{f.status}</Badge>
                </li>
              ))}
            </ul>
          ) : (
            <EstadoVazio titulo="Nenhuma fonte registrada" />
          )}
        </Card>

        <Card titulo="Resumo da comparacao" subtitulo="Por fundo">
          <ul className="cobertura">
            <li className="cobertura__item">
              <span>Conciliados</span>
              <Badge variante="sucesso">{resumo.conciliados}</Badge>
            </li>
            <li className="cobertura__item">
              <span>Divergentes</span>
              <Badge variante="erro">{resumo.divergentes}</Badge>
            </li>
            <li className="cobertura__item">
              <span>Sem fonte</span>
              <Badge variante="alerta">{resumo.semFonte}</Badge>
            </li>
            <li className="cobertura__item">
              <span>Sem aplicação</span>
              <Badge variante="neutro">{resumo.naoAplicaveis}</Badge>
            </li>
            <li className="cobertura__item">
              <span>Tolerancia aplicada (R$)</span>
              <Badge variante="neutro">
                {resumo.tolerancia === null ? '—' : moeda(resumo.tolerancia)}
              </Badge>
            </li>
          </ul>
        </Card>

        <Card titulo="Comparacao por fundo" subtitulo="Extrato x balancete">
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
                chave: 'creditos_extrato',
                rotulo: 'Cred. extrato',
                numerica: true,
                render: (l) => moeda(l.creditos_extrato),
              },
              {
                chave: 'creditos_balancete',
                rotulo: 'Cred. balancete',
                numerica: true,
                render: (l) => moeda(l.creditos_balancete),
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
              {
                chave: 'pendencias_abertas',
                rotulo: 'Pend.',
                numerica: true,
                render: (l) => (l.pendencias_abertas ? String(l.pendencias_abertas) : '—'),
              },
            ]}
            linhas={fundos || []}
            vazio="Nenhum fundo comparado nesta competencia."
          />
        </Card>

        <Card
          titulo="Pendencias relacionadas"
          subtitulo={`${resumo.pendenciasAbertas} em aberto`}
        >
          {pendencias?.length ? (
            <Tabela
              colunas={[
                { chave: 'titulo', rotulo: 'Pendencia' },
                {
                  chave: 'gravidade',
                  rotulo: 'Gravidade',
                  render: (l) => {
                    const g = GRAVIDADE_PENDENCIA[l.gravidade]
                    return g ? <Badge variante={g.variante}>{g.rotulo}</Badge> : l.gravidade
                  },
                },
                {
                  chave: 'status',
                  rotulo: 'Situacao',
                  render: (l) => {
                    const s = SITUACAO_PENDENCIA[l.status] || SITUACAO_PENDENCIA.aberta
                    return <Badge variante={s.variante}>{s.rotulo}</Badge>
                  },
                },
                { chave: 'criada_em', rotulo: 'Criada em', render: (l) => dataHora(l.criada_em) },
                {
                  chave: 'acoes',
                  rotulo: '',
                  render: (l) =>
                    podeReconciliar && (l.status === 'aberta' || l.status === 'em_analise') ? (
                      <Botao
                        variante="secundario"
                        tamanho="pequeno"
                        onClick={() => {
                          setPendenciaAberta(l)
                          setStatusEscolhido('resolvida')
                          setJustificativa('')
                          setErroFormulario(null)
                        }}
                      >
                        Resolver
                      </Botao>
                    ) : null,
                },
              ]}
              linhas={pendencias || []}
              vazio="Nenhuma pendencia nesta competencia."
            />
          ) : (
            <EstadoVazio
              titulo="Nenhuma pendencia visivel"
              descricao="O leitor nao enxerga pendencias; auditor, sindico e conselho veem as do condominio."
            />
          )}
        </Card>

        <Card titulo="Historico" subtitulo="Execucoes de conciliacao (append-only)">
          <Tabela
            colunas={[
              { chave: 'criado_em', rotulo: 'Quando', render: (l) => dataHora(l.criado_em) },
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
              { chave: 'tolerancia', rotulo: 'Tolerancia', numerica: true, render: (l) => moeda(l.tolerancia) },
            ]}
            linhas={historico || []}
            vazio="Nenhuma conciliacao executada nesta competencia."
          />
        </Card>
      </div>

      <Modal
        aberto={confirmarCompilacao}
        titulo="Compilar competencia"
        aoFechar={() => setConfirmarCompilacao(false)}
        largura={520}
      >
        <p className="vazio__texto">
          A compilacao consolida somente os itens aprovados desta competencia nas tabelas de
          serie, composicao, caixa local e aplicacoes. Ela NAO aprova pendencias e NAO
          reconcilia indicadores.
        </p>
        <p className="vazio__texto vazio__texto--suave">
          Pode ser repetida sem duplicar registros. Apos a compilacao, use "Reconciliar
          competencia" para comparar extrato e balancete.
        </p>
        <div className="acoes acoes--fim">
          <Botao variante="secundario" onClick={() => setConfirmarCompilacao(false)}>
            Cancelar
          </Botao>
          <Botao
            variante="primario"
            carregando={painel.compilando}
            desabilitado={painel.compilando}
            onClick={async () => {
              setConfirmarCompilacao(false)
              await painel.compilar()
            }}
          >
            Confirmar compilacao
          </Botao>
        </div>
      </Modal>

      <Modal
        aberto={Boolean(pendenciaAberta)}
        titulo="Resolver pendencia"
        aoFechar={() => setPendenciaAberta(null)}
        largura={520}
      >
        {pendenciaAberta ? (
          <>
            <p className="vazio__texto">
              <strong>{pendenciaAberta.titulo || pendenciaAberta.tipo}</strong>
            </p>
            <p className="vazio__texto vazio__texto--suave">
              Resolver a pendencia NAO promove a competencia para conciliada: a reavaliacao
              acontece na proxima conciliacao.
            </p>
            <Campo rotulo="Situacao" id="status-pendencia">
              <select
                id="status-pendencia"
                value={statusEscolhido}
                onChange={(e) => setStatusEscolhido(e.target.value)}
              >
                <option value="em_analise">Em análise</option>
                <option value="resolvida">Resolvida</option>
                <option value="ignorada">Ignorada</option>
              </select>
            </Campo>
            <Campo
              rotulo="Justificativa"
              id="justificativa-pendencia"
              dica="A justificativa fica na trilha de auditoria."
            >
              <textarea
                id="justificativa-pendencia"
                rows={4}
                value={justificativa}
                onChange={(e) => setJustificativa(e.target.value)}
              />
            </Campo>
            {erroFormulario ? (
              <p className="login__erro" role="alert">
                {erroFormulario}
              </p>
            ) : null}
            <div className="acoes acoes--fim">
              <Botao variante="secundario" onClick={() => setPendenciaAberta(null)}>
                Cancelar
              </Botao>
              <Botao
                variante="primario"
                carregando={painel.executando}
                desabilitado={painel.executando}
                onClick={aoResolver}
              >
                Confirmar
              </Botao>
            </div>
          </>
        ) : null}
      </Modal>
    </div>
  )
}
