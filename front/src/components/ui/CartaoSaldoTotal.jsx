import { moeda } from '../../lib/formato.js'
import Badge from './Badge.jsx'

/* O "Saldo total" da faixa superior do painel (Etapa F1).
   - o valor em destaque e o total (contas na administradora + aplicacoes);
   - abaixo do valor, a composicao resumida: o quanto esta "nas contas da
     administradora" e, quando existe posicao do mes, "+ ... em aplicacoes".
     O detalhe completo (um item por fundo) fica no modal, aberto ao clicar;
   - NAO repete a competencia: o periodo ja esta no seletor, a esquerda da
     mesma faixa (e no subtitulo do cabecalho).
   - valor ausente e VAZIO ("—"), nunca 0,00.
   - SALDO PARCIAL (sem balancete): quando a competencia nao tem a linha de
     total (a importacao do balancete nao aconteceu), a administradora e'
     desconhecida — mas a posicao das aplicacoes pode existir. O valor das
     aplicacoes aparece com o selo "parcial", nunca como o saldo total do mes. */
export default function CartaoSaldoTotal({ saldoTotal, aoClicar }) {
  const {
    administradora = null,
    aplicacoes = null,
    total = null,
    parcial = false,
  } = saldoTotal || {}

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
        {parcial ? (
          <span className="saldo__linha">
            <Badge variante="provisorio">parcial</Badge> só as aplicações — sem balancete
          </span>
        ) : administradora === null || administradora === undefined ? (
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
