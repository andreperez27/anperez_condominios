import { useRef } from 'react'
import { useSessao } from '../../context/SessaoContexto.jsx'
import Botao from '../../components/ui/Botao.jsx'
import Modal from '../../components/ui/Modal.jsx'
import { EstadoCarregando, EstadoErro, EstadoVazio } from '../../components/ui/Estados.jsx'
import useImportacaoExtrato from './useImportacaoExtrato.js'
import '../../styles/importacao.css'

/* ============================================================================
   IMPORTAÇÃO DE EXTRATO — B.2D
   ----------------------------------------------------------------------------
   Tela de conferência antes de gravar. O usuario ve identificacoes
   reconhecidas, pendentes e rejeitadas. Nada e' escrito sem confirmacao.
   ========================================================================== */

function moeda(valor) {
  const n = Number(valor || 0)
  return n.toLocaleString('pt-BR', { minimumFractionDigits: 2, maximumFractionDigits: 2 })
}

export default function ImportacaoExtrato({ aberto, aoFechar }) {
  const inputRef = useRef(null)
  const { condominioAtivo, competencias = [], papeis = [], sessao } = useSessao()
  const fluxo = useImportacaoExtrato({
    condominioId: condominioAtivo,
    competencias,
    token: sessao?.access_token,
  })
  const podeImportar = papeis.includes('auditor')

  const fechar = () => {
    fluxo.cancelar()
    aoFechar?.()
  }

  if (!aberto) return null

  return (
    <Modal aberto={aberto} titulo="Importar lançamentos" aoFechar={fechar} largura={860}>
      {!podeImportar ? (
        <EstadoErro mensagem="Somente o auditor pode importar extratos. Você pode conferir contas mapeadas no menu próprio." />
      ) : null}

      {podeImportar && fluxo.etapa === 'selecao' ? (
        <div className="imp">
          <p>Escolha o arquivo XLS/XLSX do extrato. A leitura acontece no navegador; o arquivo original só é enviado após a sua confirmação.</p>
          <input
            ref={inputRef}
            type="file"
            accept=".xls,.xlsx"
            aria-label="Arquivo de extrato"
            onChange={(e) => fluxo.selecionar(e.target.files?.[0])}
          />
          {fluxo.carregando ? <EstadoCarregando mensagem="Lendo o extrato e consultando mapeamentos..." /> : null}
        </div>
      ) : null}

      {fluxo.etapa === 'conferencia' && fluxo.dados ? (
        <div className="imp">
          <div className="imp__resumo">
            <div><span className="rotulo">Período</span><strong>{fluxo.dados.periodoInicio} a {fluxo.dados.periodoFim}</strong></div>
            <div><span className="rotulo">Layout</span><strong>{fluxo.dados.layout}</strong></div>
            <div><span className="rotulo">Linhas</span><strong className="num">{fluxo.linhas.length}</strong></div>
            <div><span className="rotulo">Créditos</span><strong className="num">{moeda(fluxo.dados.somaCreditos)}</strong></div>
            <div><span className="rotulo">Débitos</span><strong className="num">{moeda(fluxo.dados.somaDebitos)}</strong></div>
            <div><span className="rotulo">Saldo final</span><strong className="num">{moeda(fluxo.dados.resumo.saldo_final)}</strong></div>
          </div>

          {fluxo.dados.divergencias?.length ? (
            <div className="imp__aviso imp__aviso--erro" role="alert">
              {fluxo.dados.divergencias.map((d) => <p key={d}>{d}</p>)}
            </div>
          ) : (
            <p className="imp__aviso imp__aviso--ok" role="status">As três validações do RESUMO foram aprovadas no navegador; o banco as repetirá antes de gravar.</p>
          )}

          <h3>Reconhecidas ({fluxo.reconhecidas.length})</h3>
          {fluxo.reconhecidas.length === 0 ? <EstadoVazio titulo="Nenhuma linha reconhecida" /> : (
            <ul className="imp__linhas">
              {fluxo.reconhecidas.slice(0, 30).map((l) => (
                <li key={l.linha_origem}>
                  <span>{l.data_lancamento}</span>
                  <span>{l.codigo_conta} — {l.nomePadronizado || l.descricao_conta}</span>
                  <span className="num">{l.tipo_movimento === 'credito' ? '+' : '−'} {moeda(l.valor)}</span>
                </li>
              ))}
            </ul>
          )}

          <h3>Desconhecidas ou pendentes ({fluxo.desconhecidas.length})</h3>
          {fluxo.desconhecidas.length === 0 ? <EstadoVazio titulo="Nenhuma identificação pendente" /> : (
            <ul className="imp__linhas">
              {fluxo.desconhecidas.map((l) => (
                <li key={l.linha_origem}>
                  <span>{l.codigo_conta} — {l.descricao_conta || '(sem descrição)'}</span>
                  <span>{l.pendenteRegistrada ? 'pendente registrada' : 'não reconhecida'}</span>
                  {!l.pendenteRegistrada ? (
                    <Botao tamanho="pequeno" variante="secundario" onClick={() => fluxo.registrarPendencia(l)}>
                      Registrar pendência
                    </Botao>
                  ) : null}
                </li>
              ))}
            </ul>
          )}

          <div className="imp__acoes">
            <Botao
              onClick={fluxo.confirmar}
              carregando={fluxo.carregando}
              desabilitado={fluxo.desconhecidas.length > 0 || Boolean(fluxo.dados.divergencias?.length)}
            >
              Confirmar importação
            </Botao>
            <Botao variante="secundario" onClick={fechar} desabilitado={fluxo.carregando}>Cancelar</Botao>
          </div>
          {fluxo.progresso > 0 && fluxo.progresso < 100 ? <p>Enviando arquivo: {fluxo.progresso}%</p> : null}
        </div>
      ) : null}

      {fluxo.etapa === 'resultado' && fluxo.resultado ? (
        <div className="imp">
          <p className="imp__aviso imp__aviso--ok" role="status">Importação concluída pelo banco.</p>
          <ul className="imp__resultado">
            <li>Lançamentos criados: <strong>{fluxo.resultado.lancamentos_criados}</strong></li>
            <li>Atualizados: <strong>{fluxo.resultado.lancamentos_atualizados}</strong></li>
            <li>Duplicatas: <strong>{fluxo.resultado.duplicatas_criadas}</strong></li>
            <li>Pendências: <strong>{fluxo.resultado.pendencias_criadas}</strong></li>
            <li>Linhas internas sugeridas: <strong>{fluxo.resultado.internas_sugeridas}</strong></li>
            <li>Pendências de descrição (caixa local): <strong>{fluxo.resultado.pendencias_descricao_1723}</strong></li>
          </ul>
          <div className="imp__acoes">
            <Botao variante="secundario" onClick={fechar}>Fechar</Botao>
          </div>
        </div>
      ) : null}

      {fluxo.erro ? <EstadoErro mensagem={fluxo.erro} /> : null}
      {fluxo.mensagem ? <p className="imp__aviso imp__aviso--ok" role="status">{fluxo.mensagem}</p> : null}
    </Modal>
  )
}
