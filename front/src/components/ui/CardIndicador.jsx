import { moeda, percentual, variacao, VAZIO } from '../../lib/formato.js'

/* Card de indicador financeiro.
   - valor SEMPRE tabular e a direita;
   - `provisorio` desenha a borda tracejada dourada: dado importado ainda nao
     conciliado NAO pode aparecer como confirmado;
   - valor ausente e VAZIO ("—"), nunca 0,00. */
export default function CardIndicador({
  rotulo,
  valor,
  formato = 'moeda',
  variacao: variacaoValor,
  periodo,
  provisorio = false,
  suprimido = false,
  observacao,
  aoClicar,
}) {
  const conteudo = (() => {
    if (suprimido) return <span className="indicador__suprimido">dado suprimido pelo limiar de privacidade</span>
    if (formato === 'moeda') return moeda(valor)
    if (formato === 'percentual') return percentual(valor)
    if (formato === 'inteiro') return Number(valor ?? 0).toLocaleString('pt-BR')
    return valor ?? VAZIO
  })()

  return (
    <article
      className={`indicador ${provisorio ? 'indicador--provisorio' : ''}`.trim()}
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
      <p className="rotulo">{rotulo}</p>
      <p className="indicador__valor num">{conteudo}</p>
      <div className="indicador__rodape">
        {variacaoValor !== undefined && variacaoValor !== null ? (
          <span
            className={`indicador__variacao ${
              Number(variacaoValor) > 0
                ? 'indicador__variacao--positivo'
                : Number(variacaoValor) < 0
                  ? 'indicador__variacao--negativo'
                  : ''
            }`}
          >
            {variacao(variacaoValor)} no periodo
          </span>
        ) : null}
        {periodo ? <span className="indicador__periodo">{periodo}</span> : null}
        {provisorio ? <span className="etiqueta etiqueta--provisorio">provisório</span> : null}
        {observacao ? <span className="indicador__observacao">{observacao}</span> : null}
      </div>
    </article>
  )
}
