import { moeda } from '../../lib/formato.js'
import Icone from './Icone.jsx'
import { situacaoDoFundo } from '../../lib/painel.js'

/* Cartão de um FUNDO (Etapa C).
   - o valor em destaque é o saldo final (do fundo na administradora; no Fundo de
     Reserva, o total com a aplicação vinculada);
   - o detalhe é o saldo anterior, os créditos e os débitos do mês;
   - a aplicação vinculada (quando existe) aparece SEPARADA: ela nao esta
     nas contas da administradora e não confere com o balancete;
   - saldo final NEGATIVO gera ALERTA (ícone e texto, nunca só cor);
   - o fundo que saiu de saldo negativo para zero na competência leva a nota
     "regularizado no mês" (a correção fica visível, sem apagar o histórico). */
export default function CartaoFundo({
  fundo,
  aplicacao = null,
  total = null,
  aoClicar,
}) {
  if (!fundo) return null

  const valor = total === null || total === undefined ? fundo.saldo_final : total
  const temAplicacao = Boolean(aplicacao)
  const aplicacaoSemPosicao = temAplicacao && aplicacao.saldo_atual === null
  const { negativo, regularizado } = situacaoDoFundo(fundo)

  return (
    <article
      className={`indicador indicador--fundo${negativo ? ' indicador--alerta' : ''}`}
      onClick={aoClicar}
      role={aoClicar ? 'button' : undefined}
      tabIndex={aoClicar ? 0 : undefined}
      onKeyDown={
        aoClicar
          ? (e) => {
              if (e.key === 'Enter' || e.key === ' ') {
                e.preventDefault()
                aoClicar()
              }
            }
          : undefined
      }
    >
      <p className="rotulo">{fundo.fundo_nome}</p>
      <p className="indicador__valor num">{moeda(valor)}</p>
      {negativo ? (
        <p className="indicador__aviso indicador__aviso--negativo" role="alert">
          <Icone nome="alerta" tamanho={16} />
          <span>saldo negativo</span>
        </p>
      ) : regularizado ? (
        <p className="indicador__aviso indicador__aviso--regularizado">
          <Icone nome="check" tamanho={16} />
          <span>regularizado no mês</span>
        </p>
      ) : null}
      <dl className="indicador__detalhe">
        <div>
          <dt>Anterior</dt>
          <dd className="num">{moeda(fundo.saldo_anterior)}</dd>
        </div>
        <div>
          <dt>Créditos</dt>
          <dd className="num">{moeda(fundo.creditos)}</dd>
        </div>
        <div>
          <dt>Débitos</dt>
          <dd className="num">{moeda(fundo.debitos)}</dd>
        </div>
        {temAplicacao ? (
          <div>
            <dt>Aplicação</dt>
            <dd className="num">
              {aplicacaoSemPosicao ? 'sem posição' : moeda(aplicacao.saldo_atual)}
            </dd>
          </div>
        ) : null}
      </dl>
    </article>
  )
}
