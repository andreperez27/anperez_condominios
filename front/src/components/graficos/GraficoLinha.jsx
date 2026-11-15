import { pontosLinha, caminhoLinha } from '../../lib/graficoLinha.js'
import { competenciaCurta, moeda } from '../../lib/formato.js'

/**
 * O eixo mostra NO MAXIMO `MAX_ROTULOS` rotulos: com 17 meses (a serie real
 * do balancete) um rotulo para cada mes fica ilegivel. O primeiro e o ultimo
 * sempre aparecem; os do meio entram de xx em xx.
 */
const MAX_ROTULOS = 8

export default function GraficoLinha({ series = [], rotulo = '', altura = 200 }) {
  const valores = series.map((p) => p.valor)
  const { pontos, largura, minimo, maximo, margem } = pontosLinha(valores, { altura })
  if (pontos.length === 0) {
    return <p className="grafico__vazio">Sem serie para o periodo.</p>
  }
  const passo = Math.max(1, Math.ceil(series.length / MAX_ROTULOS))
  const mostrarRotulo = (i) => i % passo === 0 || i === series.length - 1
  return (
    <figure className="grafico">
      {rotulo ? <figcaption className="grafico__rotulo">{rotulo}</figcaption> : null}
      <svg viewBox={`0 0 ${largura} ${altura}`} className="grafico__svg" role="img" aria-label={rotulo || 'Grafico'}>
        <line x1={margem.esquerda} y1={altura - margem.baixo} x2={largura - margem.direita} y2={altura - margem.baixo} className="grafico__eixo" />
        <line x1={margem.esquerda} y1={margem.topo} x2={margem.esquerda} y2={altura - margem.baixo} className="grafico__eixo" />
        <path d={caminhoLinha(pontos)} className="grafico__linha" />
        {pontos.map((p, i) => (
          <circle key={i} cx={p.x} cy={p.y} r="3" className="grafico__ponto">
            <title>{`${competenciaCurta(series[i]?.competencia)}: ${moeda(p.valor)}`}</title>
          </circle>
        ))}
        <text x={margem.esquerda - 8} y={margem.topo + 4} className="grafico__rotulo num" textAnchor="end">
          {moeda(maximo, { curto: true })}
        </text>
        <text x={margem.esquerda - 8} y={altura - margem.baixo} className="grafico__rotulo num" textAnchor="end">
          {moeda(minimo, { curto: true })}
        </text>
      </svg>
      <div className="grafico__eixo-rotulos">
        {series.map((p, i) => (
          mostrarRotulo(i) ? (
            <span key={i} className="grafico__eixo-texto">
              {competenciaCurta(p.competencia)}
            </span>
          ) : null
        ))}
      </div>
    </figure>
  )
}
