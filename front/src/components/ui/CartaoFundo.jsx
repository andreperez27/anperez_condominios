import { moeda } from '../../lib/formato.js'

/* Cartão de um FUNDO (Etapa C).
   - o valor em destaque é o saldo final (do fundo na administradora; no Fundo de
     Reserva, o total com a aplicação vinculada);
   - o detalhe é o saldo anterior, os créditos e os débitos do mês;
   - a aplicação vinculada (quando existe) aparece SEPARADA: ela nao esta
     nas contas da administradora e não confere com o balancete. */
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

  return (
    <article
      className="indicador indicador--fundo"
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
