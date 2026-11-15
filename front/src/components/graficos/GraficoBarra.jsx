import { barras } from '../../lib/graficoBarra.js'
import { competenciaCurta, moeda } from '../../lib/formato.js'

export default function GraficoBarra({ series = [], rotulo = '', altura = 200 }) {
  const valores = series.map((p) => p.valor)
  const { barras: barrasDesenhadas, largura, margem } = barras(valores, { altura })
  if (barrasDesenhadas.length === 0) {
    return <p className="grafico__vazio">Sem composicao para o periodo.</p>
  }
  return (
    <figure className="grafico">
      {rotulo ? <figcaption className="grafico__rotulo">{rotulo}</figcaption> : null}
      <svg viewBox={`0 0 ${largura} ${altura}`} className="grafico__svg" role="img" aria-label={rotulo || 'Grafico'}>
        <line x1={margem.esquerda} y1={altura - margem.baixo} x2={largura - margem.direita} y2={altura - margem.baixo} className="grafico__eixo" />
        {barrasDesenhadas.map((b, i) => (
          <rect key={i} x={b.x} y={b.y} width={b.largura} height={b.altura} className="grafico__barra">
            <title>{`${series[i]?.rotulo || competenciaCurta(series[i]?.competencia)}: ${moeda(b.valor)}`}</title>
          </rect>
        ))}
      </svg>
      <div className="grafico__eixo-rotulos grafico__eixo-rotulos--empilhado">
        {series.map((p, i) => (
          <span key={i} className="grafico__eixo-texto" title={p.rotulo || competenciaCurta(p.competencia)}>
            {p.rotulo || competenciaCurta(p.competencia)}
          </span>
        ))}
      </div>
    </figure>
  )
}
