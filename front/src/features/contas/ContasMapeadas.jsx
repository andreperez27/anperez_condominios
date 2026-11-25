import { useState } from 'react'
import { useSessao } from '../../context/SessaoContexto.jsx'
import Botao from '../../components/ui/Botao.jsx'
import Campo from '../../components/ui/Campo.jsx'
import Modal from '../../components/ui/Modal.jsx'
import { EstadoCarregando, EstadoErro, EstadoVazio } from '../../components/ui/Estados.jsx'
import useContasMapeadas from './useContasMapeadas.js'
import '../../styles/contas.css'

/* ============================================================================
   CONTAS MAPEADAS — B.2C
   ----------------------------------------------------------------------------
   Tela propria, separada da importacao. Duas areas: contas mapeadas e
   identificacoes pendentes. O front nao escreve em tabela de detalhe e nao
   replica regras de negocio: apenas chama as RPCs da B.2B.
   ========================================================================== */

const TIPOS = {
  conta_corrente: 'Conta corrente',
  aplicacao_financeira: 'Aplicação financeira',
  caixa_local: 'Caixa local',
  nao_identificado: 'Não identificado',
}

function rotuloTipo(valor) {
  return TIPOS[valor] || 'Não identificado'
}

function CardConta({ conta, podeAdministrar, emOperacao, aoAbrir, aoDesativar }) {
  return (
    <li className="conta-cartao">
      <div className="conta-cartao__topo">
        <h3>{conta.nome_padronizado || conta.descricao_origem}</h3>
        <span className={`conta-etiqueta ${conta.ativo ? 'conta-etiqueta--ativa' : 'conta-etiqueta--inativa'}`}>
          {conta.ativo ? 'Ativa' : 'Inativa'}
        </span>
      </div>
      <dl className="conta-cartao__dados">
        <div><dt>Código original</dt><dd>{conta.codigo || '—'}</dd></div>
        <div><dt>Descrição original</dt><dd>{conta.descricao_origem || '—'}</dd></div>
        <div><dt>Instituição</dt><dd>{conta.instituicao_financeira || '—'}</dd></div>
        <div><dt>Tipo</dt><dd>{rotuloTipo(conta.tipo_conta)}</dd></div>
      </dl>
      {conta.apelidos?.length ? (
        <p className="conta-cartao__apelidos">
          <span className="rotulo">Identificações / apelidos</span>{' '}
          {conta.apelidos.join(' · ')}
        </p>
      ) : null}
      <div className="conta-cartao__acoes">
        <Botao variante="fantasma" tamanho="pequeno" onClick={() => aoAbrir('detalhes', conta)}>
          Detalhes
        </Botao>
        {podeAdministrar && conta.ativo ? (
          <>
            <Botao variante="secundario" tamanho="pequeno" onClick={() => aoAbrir('editar', conta)}>
              Editar
            </Botao>
            <Botao variante="secundario" tamanho="pequeno" onClick={() => aoAbrir('renomear', conta)}>
              Renomear
            </Botao>
            <Botao variante="secundario" tamanho="pequeno" onClick={() => aoAbrir('identificacao', conta)}>
              Identificação
            </Botao>
            <Botao variante="secundario" tamanho="pequeno" onClick={() => aoAbrir('apelido', conta)}>
              Apelido
            </Botao>
            <Botao variante="secundario" tamanho="pequeno" onClick={() => aoAbrir('statusId', conta)}>
              Desativar ID
            </Botao>
            <Botao variante="perigo" tamanho="pequeno" desabilitado={emOperacao} onClick={() => aoDesativar(conta)}>
              Desativar conta
            </Botao>
          </>
        ) : null}
        {podeAdministrar && !conta.ativo ? (
          <Botao variante="secundario" tamanho="pequeno" onClick={() => aoAbrir('statusId', conta)}>
            Reativar ID
          </Botao>
        ) : null}
      </div>
    </li>
  )
}

function CardPendente({ pendente, podeAdministrar, aoAbrir }) {
  return (
    <li className="conta-cartao">
      <div className="conta-cartao__topo">
        <h3>{pendente.codigo_original} — {pendente.descricao_original}</h3>
        <span className="conta-etiqueta conta-etiqueta--pendente">Pendente</span>
      </div>
      <dl className="conta-cartao__dados">
        <div><dt>Identificação original</dt><dd>{pendente.identificacao_original || '—'}</dd></div>
        <div><dt>Ocorrências</dt><dd className="num">{pendente.quantidade_ocorrencias ?? '—'}</dd></div>
        <div><dt>Última competência</dt><dd>{pendente.ultima_competencia || '—'}</dd></div>
      </dl>
      <div className="conta-cartao__acoes">
        <Botao variante="fantasma" tamanho="pequeno" onClick={() => aoAbrir('detalhesPendente', pendente)}>
          Detalhes
        </Botao>
        {podeAdministrar ? (
          <>
            <Botao variante="secundario" tamanho="pequeno" onClick={() => aoAbrir('associar', pendente)}>
              Associar
            </Botao>
            <Botao variante="primario" tamanho="pequeno" onClick={() => aoAbrir('criarPendente', pendente)}>
              Criar conta
            </Botao>
          </>
        ) : null}
      </div>
    </li>
  )
}

function FormConta({ valores, onChange, fundos, incluirCodigo = true }) {
  return (
    <div className="conta-form">
      {incluirCodigo ? (
        <>
          <Campo rotulo="Código original" id="codigo">
            <input id="codigo" value={valores.codigo || ''} onChange={(e) => onChange({ ...valores, codigo: e.target.value })} />
          </Campo>
          <Campo rotulo="Descrição original" id="descricao">
            <input id="descricao" value={valores.descricao || ''} onChange={(e) => onChange({ ...valores, descricao: e.target.value })} />
          </Campo>
        </>
      ) : null}
      <Campo rotulo="Nome padronizado" id="nomePadronizado">
        <input id="nomePadronizado" value={valores.nomePadronizado || ''} onChange={(e) => onChange({ ...valores, nomePadronizado: e.target.value })} />
      </Campo>
      <Campo rotulo="Instituição financeira" id="instituicao">
        <input id="instituicao" value={valores.instituicao || ''} onChange={(e) => onChange({ ...valores, instituicao: e.target.value })} />
      </Campo>
      <Campo rotulo="Tipo de conta" id="tipoConta">
        <select id="tipoConta" value={valores.tipoConta || 'nao_identificado'} onChange={(e) => onChange({ ...valores, tipoConta: e.target.value })}>
          {Object.entries(TIPOS).map(([valor, rotulo]) => <option key={valor} value={valor}>{rotulo}</option>)}
        </select>
      </Campo>
      <Campo rotulo="Fundo" id="fundoId" dica={fundos.length ? undefined : 'Ainda não há fundos disponíveis nas contas mapeadas.'}>
        <select id="fundoId" value={valores.fundoId || ''} onChange={(e) => onChange({ ...valores, fundoId: e.target.value })}>
          <option value="">Selecione um fundo</option>
          {fundos.map((f) => <option key={f.id} value={f.id}>{f.nome}</option>)}
        </select>
      </Campo>
    </div>
  )
}

export default function ContasMapeadas({ condominioId: condominioProp, papeis: papeisProp } = {}) {
  const sessao = useSessao()
  const papeis = papeisProp || sessao.papeis || []
  const condominioId = condominioProp || sessao.condominioAtivo
  const Estados = useContasMapeadas(condominioId, papeis)
  const [area, setArea] = useState('contas')
  const [modal, setModal] = useState(null)
  const [valores, setValores] = useState({})
  const [confirmacao, setConfirmacao] = useState(null)

  const fechar = () => {
    setModal(null)
    setValores({})
    Estados.limparMensagens()
  }

  const abrir = (tipo, registro) => {
    setValores({})
    Estados.limparMensagens()
    setModal({ tipo, registro })
  }

  const confirmar = () => {
    if (!confirmacao) return
    const acao = confirmacao
    setConfirmacao(null)
    if (acao.tipo === 'conta') Estados.acoes.desativarConta(acao.registro)
    if (acao.tipo === 'id') {
      if (acao.operacao === 'desativar') Estados.acoes.desativarIdentificacao(acao.id)
      else Estados.acoes.reativarIdentificacao(acao.id)
    }
  }

  const salvar = async () => {
    if (!modal) return
    const t = modal.tipo
    const r = modal.registro
    if (t === 'criar' || t === 'criarPendente') {
      if (t === 'criarPendente') await Estados.acoes.criarContaParaPendente(r, valores)
      else await Estados.acoes.criarConta(valores)
    } else if (t === 'editar') await Estados.acoes.editarConta(r, valores)
    else if (t === 'renomear') await Estados.acoes.renomearConta(r, valores.nome || '')
    else if (t === 'identificacao') await Estados.acoes.adicionarIdentificacao(r, valores)
    else if (t === 'apelido') await Estados.acoes.adicionarApelido(r, valores)
    else if (t === 'associar') await Estados.acoes.associarPendente(r, valores.contaId)
    else if (t === 'statusId') {
      if ((valores.operacao || 'desativar') === 'desativar') {
        await Estados.acoes.desativarIdentificacao(valores.id)
      } else {
        await Estados.acoes.reativarIdentificacao(valores.id)
      }
    }
    if (t !== 'statusId') fechar()
  }

  const titulos = {
    criar: 'Nova conta mapeada', criarPendente: 'Criar conta para identificação',
    editar: 'Editar conta', renomear: 'Renomear conta',
    identificacao: 'Adicionar identificação', apelido: 'Adicionar apelido',
    associar: 'Associar identificação', statusId: 'Alterar situação da identificação',
    detalhes: 'Detalhes da conta', detalhesPendente: 'Detalhes da identificação',
  }

  return (
    <main className="pagina-contas">
      <header className="pagina-contas__cabecalho">
        <div>
          <h1>Contas mapeadas</h1>
          <p>Identificações dos extratos reconhecidas e padronizadas para este condomínio.</p>
        </div>
        {Estados.podeAdministrar ? (
          <Botao icone="check" onClick={() => abrir('criar', null)}>Nova conta</Botao>
        ) : null}
      </header>

      <div className="pagina-contas__abas" role="tablist" aria-label="Áreas de contas mapeadas">
        <button type="button" role="tab" aria-selected={area === 'contas'} className={area === 'contas' ? 'aba aba--ativa' : 'aba'} onClick={() => setArea('contas')}>
          Contas mapeadas ({Estados.totalContas})
        </button>
        <button type="button" role="tab" aria-selected={area === 'pendentes'} className={area === 'pendentes' ? 'aba aba--ativa' : 'aba'} onClick={() => setArea('pendentes')}>
          Identificações pendentes ({Estados.totalPendentes})
        </button>
      </div>

      {Estados.mensagem ? <p className="conta-aviso conta-aviso--ok" role="status">{Estados.mensagem}</p> : null}
      {Estados.erro ? <p className="conta-aviso conta-aviso--erro" role="alert">{Estados.erro}</p> : null}

      {area === 'contas' ? (
        <section aria-label="Contas mapeadas">
          <div className="conta-pesquisa">
            <label className="apenas-leitor" htmlFor="pesquisaContas">Pesquisar contas</label>
            <input id="pesquisaContas" type="search" placeholder="Pesquisar por código, descrição ou nome" value={Estados.filtro} onChange={(e) => Estados.buscar(e.target.value)} />
          </div>
          {Estados.carregando ? <EstadoCarregando mensagem="Carregando contas mapeadas..." /> : null}
          {!Estados.carregando && Estados.contas.length === 0 ? (
            <EstadoVazio titulo="Nenhuma conta mapeada" descricao="Ajuste a pesquisa ou cadastre uma nova conta." />
          ) : null}
          <ul className="conta-lista">
            {Estados.contas.map((conta) => (
              <CardConta
                key={conta.id}
                conta={conta}
                podeAdministrar={Estados.podeAdministrar}
                emOperacao={Estados.operando}
                aoAbrir={abrir}
                aoDesativar={(c) => setConfirmacao({ tipo: 'conta', registro: c })}
              />
            ))}
          </ul>
        </section>
      ) : (
        <section aria-label="Identificações pendentes">
          {Estados.carregando ? <EstadoCarregando mensagem="Carregando identificações pendentes..." /> : null}
          {!Estados.carregando && Estados.pendentes.length === 0 ? (
            <EstadoVazio titulo="Nenhuma identificação pendente" descricao="Todas as identificações conhecidas estão associadas." />
          ) : null}
          <ul className="conta-lista">
            {Estados.pendentes.map((pendente) => (
              <CardPendente key={pendente.id} pendente={pendente} podeAdministrar={Estados.podeAdministrar} aoAbrir={abrir} />
            ))}
          </ul>
        </section>
      )}

      <Modal aberto={Boolean(modal)} titulo={modal ? titulos[modal.tipo] : ''} aoFechar={fechar}>
        {modal?.tipo === 'criar' || modal?.tipo === 'criarPendente' ? (
          <FormConta valores={valores} onChange={setValores} fundos={Estados.fundos} incluirCodigo={modal.tipo === 'criar'} />
        ) : null}
        {modal?.tipo === 'editar' ? (
          <FormConta
            valores={{ ...valores, codigo: modal.registro?.codigo, descricao: modal.registro?.descricao_origem }}
            onChange={setValores}
            fundos={Estados.fundos}
            incluirCodigo={false}
          />
        ) : null}
        {modal?.tipo === 'renomear' ? (
          <Campo rotulo="Nome padronizado" id="nomeRenomear">
            <input id="nomeRenomear" value={valores.nome || ''} onChange={(e) => setValores({ ...valores, nome: e.target.value })} />
          </Campo>
        ) : null}
        {modal?.tipo === 'identificacao' ? (
          <>
            <Campo rotulo="Identificação original" id="identOriginal"><input id="identOriginal" value={valores.identificacao || ''} onChange={(e) => setValores({ ...valores, identificacao: e.target.value })} /></Campo>
            <Campo rotulo="Código original" id="identCodigo"><input id="identCodigo" value={valores.codigo || ''} onChange={(e) => setValores({ ...valores, codigo: e.target.value })} /></Campo>
            <Campo rotulo="Descrição original" id="identDescricao"><input id="identDescricao" value={valores.descricao || ''} onChange={(e) => setValores({ ...valores, descricao: e.target.value })} /></Campo>
            <Campo rotulo="Apelido (opcional)" id="identApelido"><input id="identApelido" value={valores.apelido || ''} onChange={(e) => setValores({ ...valores, apelido: e.target.value })} /></Campo>
          </>
        ) : null}
        {modal?.tipo === 'apelido' ? (
          <>
            <Campo rotulo="Identificação original" id="apelidoIdent"><input id="apelidoIdent" value={valores.identificacao || ''} onChange={(e) => setValores({ ...valores, identificacao: e.target.value })} /></Campo>
            <Campo rotulo="Apelido" id="apelidoNovo"><input id="apelidoNovo" value={valores.apelido || ''} onChange={(e) => setValores({ ...valores, apelido: e.target.value })} /></Campo>
          </>
        ) : null}
        {modal?.tipo === 'associar' ? (
          <>
            <p>Identificação: <strong>{modal.registro?.identificacao_original}</strong></p>
            <Campo rotulo="Conta existente" id="contaAssociar">
              <select id="contaAssociar" value={valores.contaId || ''} onChange={(e) => setValores({ ...valores, contaId: e.target.value })}>
                <option value="">Selecione uma conta</option>
                {Estados.contas.filter((c) => c.ativo).map((c) => <option key={c.id} value={c.id}>{c.nome_padronizado}</option>)}
              </select>
            </Campo>
          </>
        ) : null}
        {modal?.tipo === 'statusId' ? (
          <>
            <p className="conta-aviso">A RPC exige o identificador da identificação. A listagem de IDs ativos será incluída em evolução futura do contrato.</p>
            <Campo rotulo="ID da identificação" id="idIdent"><input id="idIdent" value={valores.id || ''} onChange={(e) => setValores({ ...valores, id: e.target.value })} /></Campo>
            <Campo rotulo="Operação" id="operacaoId">
              <select id="operacaoId" value={valores.operacao || 'desativar'} onChange={(e) => setValores({ ...valores, operacao: e.target.value })}>
                <option value="desativar">Desativar</option>
                <option value="reativar">Reativar</option>
              </select>
            </Campo>
          </>
        ) : null}
        {modal?.tipo === 'detalhes' ? (
          <dl className="conta-cartao__dados">
            <div><dt>ID</dt><dd>{modal.registro?.id}</dd></div>
            <div><dt>Código original</dt><dd>{modal.registro?.codigo}</dd></div>
            <div><dt>Descrição original</dt><dd>{modal.registro?.descricao_origem}</dd></div>
            <div><dt>Nome padronizado</dt><dd>{modal.registro?.nome_padronizado}</dd></div>
            <div><dt>Instituição</dt><dd>{modal.registro?.instituicao_financeira || '—'}</dd></div>
            <div><dt>Tipo</dt><dd>{rotuloTipo(modal.registro?.tipo_conta)}</dd></div>
          </dl>
        ) : null}
        {modal?.tipo === 'detalhesPendente' ? (
          <dl className="conta-cartao__dados">
            <div><dt>Código original</dt><dd>{modal.registro?.codigo_original}</dd></div>
            <div><dt>Descrição original</dt><dd>{modal.registro?.descricao_original}</dd></div>
            <div><dt>Identificação original</dt><dd>{modal.registro?.identificacao_original}</dd></div>
            <div><dt>Ocorrências</dt><dd className="num">{modal.registro?.quantidade_ocorrencias ?? '—'}</dd></div>
            <div><dt>Última competência</dt><dd>{modal.registro?.ultima_competencia || '—'}</dd></div>
          </dl>
        ) : null}

        <div className="conta-modal__acoes">
          {modal?.tipo !== 'detalhes' && modal?.tipo !== 'detalhesPendente' ? (
            <Botao onClick={salvar} carregando={Estados.operando}>Confirmar</Botao>
          ) : null}
          <Botao variante="secundario" onClick={fechar}>Fechar</Botao>
        </div>
      </Modal>

      <Modal aberto={Boolean(confirmacao)} titulo="Confirmar operação" aoFechar={() => setConfirmacao(null)}>
        <p>Esta operação será registrada na auditoria. Deseja continuar?</p>
        <div className="conta-modal__acoes">
          <Botao variante="perigo" onClick={confirmar}>Confirmar</Botao>
          <Botao variante="secundario" onClick={() => setConfirmacao(null)}>Cancelar</Botao>
        </div>
      </Modal>
    </main>
  )
}
