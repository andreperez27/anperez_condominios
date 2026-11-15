import { moeda } from '../../lib/formato.js'

/* O "Saldo total" da faixa superior do painel (Etapa F1).
   - o valor em destaque e o total (contas na administradora + aplicacoes);
   - abaixo do valor, a composicao resumida: o quanto esta "nas contas da
     administradora" e, quando existe posicao do mes, "+ ... em aplicacoes".
     O detalhe completo (um item por fundo) fica no modal, aberto ao clicar;
   - NAO repete a competencia: o periodo ja esta no seletor, a esquerda da
     mesma faixa (e no subtitulo do cabecalho).
   - valor ausente e VAZIO ("—"), nunca 0,00. */
export default function CartaoSaldoTotal({ saldoTotal, aoClicar }) {
  const { administradora = null, aplicacoes = null, total = null } = saldoTotal || {}

  return (
    <article
      className="indicador indicador--saldo"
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
      <p className="rotulo">Saldo total</p>
      <p className="indicador__valor num">{moeda(total)}</p>
      <p className="saldo__composicao">
        {administradora === null || administradora === undefined ? (
          <span className="saldo__linha">sem saldo carregado</span>
        ) : (
          <>
            <span className="saldo__linha">{moeda(administradora)} nas contas da administradora</span>
            {aplicacoes !== null && aplicacoes !== undefined ? (
              <span className="saldo__linha">+ {moeda(aplicacoes)} em aplicações</span>
            ) : null}
          </>
        )}
      </p>
    </article>
  )
}
