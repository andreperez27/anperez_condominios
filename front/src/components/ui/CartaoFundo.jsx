import { moeda } from '../../lib/formato.js'
import Icone from './Icone.jsx'
import { situacaoDoFundo } from '../../lib/painel.js'

/* Cartão de um FUNDO (Etapa C; detalhe refeito na Etapa F1).
   - o valor em destaque é o saldo final (do fundo na administradora; no Fundo de
     Reserva, o total com a aplicação vinculada);
   - abaixo, uma grade FIXA de 3 colunas (Saldo anterior, Créditos, Débitos):
     rótulo pequeno acima, valor abaixo, mesma fonte, números tabulares —
     as colunas ficam alinhadas de forma idêntica em todos os cards;
   - prefixo "+" nos créditos e "−" nos débitos (sinal e texto, nunca só cor);
   - a aplicação vinculada (quando existe) é um BLOCO EXTRA abaixo da grade:
     ela não está nas contas da administradora e não confere com o balancete;
   - saldo final NEGATIVO gera ALERTA (ícone e texto, nunca só cor);
   - o fundo que saiu de saldo negativo para zero na competência leva a nota
     "regularizado no mês" (a correção fica visível, sem apagar o histórico). */

/** O valor com o sinal de operação: "+" nos créditos, "−" nos débitos.
    Valor ausente (celula suprimida) e VAZIO, sem sinal — nunca 0,00. */
function comSinal(valor, sinal) {
  if (valor === null || valor === undefined || Number.isNaN(Number(valor))) {
    return '—'
  }
  return `${sinal} ${moeda(valor)}`
}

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
      <dl className="fundo__detalhe">
        <div className="fundo__campo">
          <dt>Saldo anterior</dt>
          <dd className="num">{moeda(fundo.saldo_anterior)}</dd>
        </div>
        <div className="fundo__campo">
          <dt>Créditos</dt>
          <dd className="num">{comSinal(fundo.creditos, '+')}</dd>
        </div>
        <div className="fundo__campo">
          <dt>Débitos</dt>
          <dd className="num">{comSinal(fundo.debitos, '−')}</dd>
        </div>
      </dl>
      {/* ESPACO RESERVADO sob o detalhe: TODOS os cards da linha tem a mesma
          area livre aqui (CSS `.fundo__rodape`), de modo que a grade de 3
          colunas fica alinhada entre os cards mesmo quando o Fundo de Reserva
          preenche o espaco com o bloco da aplicacao. No celular o espaco
          some (cada card ocupa a linha inteira; alinhamento nao se aplica). */}
      <div className="fundo__rodape">
        {temAplicacao ? (
          <p className="fundo__aplicacao">
            <span className="fundo__aplicacao-rotulo">
              Aplicação{aplicacaoSemPosicao ? '' : ' (do mês)'}
            </span>
            <span
              className={`num ${
                aplicacaoSemPosicao ? 'fundo__aplicacao-valor--pendente' : 'fundo__aplicacao-valor'
              }`}
            >
              {aplicacaoSemPosicao ? 'sem posição' : moeda(aplicacao.saldo_atual)}
            </span>
          </p>
        ) : null}
      </div>
    </article>
  )
}
