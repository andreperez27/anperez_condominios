import { useRef } from 'react'
import { useSessao } from '../../context/SessaoContexto.jsx'
import { EstadoCarregando, EstadoSucesso, EstadoErro, EstadoVazio } from '../../components/ui/Estados.jsx'
import Botao from '../../components/ui/Botao.jsx'
import Modal from '../../components/ui/Modal.jsx'
import useImportacaoExtrato from './useImportacaoExtrato.js'
import '../../styles/importacao.css'

/* ============================================================================
   IMPORTAÇÃO DE EXTRATO — E6.8
   ----------------------------------------------------------------------------
   O usuario envia o extrato e o aplicativo processa automaticamente.
   Nao e necessario clicar em "Promover para staging" nem aprovar explicitamente.
   O sistema identifica as linhas reconhecidas, promove automaticamente e
   compila a competencia. O usuario visualiza um resumo claro do resultado.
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
          <p>Selecione o arquivo XLS/XLSX do extrato. A leitura acontece no navegador; o arquivo original sera processado automaticamente.</p>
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

      {podeImportar && fluxo.etapa === 'conferencia' && fluxo.dados ? (
        <div className="imp">
          <div className="imp__resumo">
            <div><span className="rotulo">Periodo</span><strong>{fluxo.dados.periodoInicio} a {fluxo.dados.periodoFim}</strong></div>
            <div><span className="rotulo">Layout</span><strong>{fluxo.dados.layout}</strong></div>
            <div><span className="rotulo">Linhas</span><strong className="num">{fluxo.linhas.length}</strong></div>
            <div><span className="rotulo">Creditos</span><strong className="num">{moeda(fluxo.dados.somaCreditos)}</strong></div>
            <div><span className="rotulo">Debitos</span><strong className="num">{moeda(fluxo.dados.somaDebitos)}</strong></div>
            <div><span className="rotulo">Saldo final</span><strong className="num">{moeda(fluxo.dados.resumo.saldo_final)}</strong></div>
          </div>

          {fluxo.dados.divergencias?.length ? (
            <div className="imp__aviso imp__aviso--erro" role="alert">
              {fluxo.dados.divergencias.map((d) => <p key={d}>{d}</p>)}
            </div>
          ) : (
            <p className="imp__aviso imp__aviso--ok" role="status">As questoes fundamentais do RESUMO foram verificadas no navegador.</p>
          )}

          <h3>Linha(s) reconhecidas ({fluxo.reconhecidas.length})</h3>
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

          <h3>Outras linhas ({fluxo.desconhecidas.length})</h3>
          {fluxo.desconhecidas.length > 0 ? (
            <p className="imp__aviso" role="status">
              Estas linhas serao preservadas para classificacao manual; nao serao descartadas nem excluidas.
            </p>
          ) : (
            <EstadoVazio titulo="Nenhuma linha pendente" />
          )}

          <div className="imp__resultado">
            <p className="imp__aviso imp__aviso--ok" role="status">
              {fluxo.resultado?.mensagem || 'Processamento automatico concluido.'}
            </p>
            {fluxo.resultado?.compilacao && fluxo.resultado.compilacao.status === 'concluida' ? (
              <p className="imp__info">Competencia compilada e indicadores atualizados.</p>
            ) : null}
            {fluxo.resultado?.lancamentos_criados > 0 && (
              <p className="imp__sucesso">
                {fluxo.resultado.lancamentos_criados} lancamento(ns) efetivado(s) automaticamente.
              </p>
            )}
            {fluxo.resultado?.pendencias_criadas > 0 && (
              <p className="imp__aviso">
                {fluxo.resultado.pendencias_criadas} pendencia(ns) para classificacao manual.
              </p>
            )}
            {fluxo.resultado?.codigos_nao_mapeados && fluxo.resultado.codigos_nao_mapeados.length > 0 && (
              <div className="imp__aviso">
                <p>Codigos sem mapeamento preservados para classificacao:</p>
                <ul>
                  {fluxo.resultado.codigos_nao_mapeados.map((codigo) => (
                    <li key={codigo}>{codigo}</li>
                  ))}
                </ul>
              </div>
            )}
          </div>
        </div>
      ) : null}

      {podeImportar && fluxo.etapa === 'resultado' && fluxo.resultado ? (
        <div className="imp">
          <p className="imp__aviso imp__aviso--ok" role="status">
            {fluxo.resultado.mensagem || 'Processamento automatico concluido.'}
          </p>
          <ul className="imp__resultado">
            <li>Linhas lidas: <strong>{fluxo.resultado.linhas_lidas ?? fluxo.linhas.length}</strong></li>
            <li>Lancamentos efetivados automaticamente: <strong>{fluxo.resultado.lancamentos_criados ?? 0}</strong></li>
            <li>Lancamentos atualizados: <strong>{fluxo.resultado.lancamentos_atualizados ?? 0}</strong></li>
            <li>Duplicatas: <strong>{fluxo.resultado.duplicatas_criadas ?? 0}</strong></li>
            <li>Pendencias de classificacao: <strong>{fluxo.resultado.pendencias_criadas ?? 0}</strong></li>
            <li>Codigos sem mapeamento: <strong>{fluxo.resultado.codigos_nao_mapeados?.length ?? 0}</strong></li>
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