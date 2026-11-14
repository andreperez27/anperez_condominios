/* ============================================================================
   GRAFICO DE LINHA (SVG proprio, sem biblioteca).
   ----------------------------------------------------------------------------
   Devolve os pontos ja projetados; o componente so desenha. Eixos e grade sao
   desenhados em cinza claro para nao competir com a serie.
   ========================================================================== */

export function pontosLinha(valores, { largura = 640, altura = 200, margem = { topo: 16, direita: 16, baixo: 28, esquerda: 56 } } = {}) {
  const serie = (valores || []).filter((v) => typeof v === 'number' && Number.isFinite(v))
  if (serie.length === 0) return { pontos: [], largura, altura, minimo: 0, maximo: 0, margem }

  const minimo = Math.min(...serie)
  const maximo = Math.max(...serie)
  const amplitude = maximo - minimo || 1
  const larguraUtil = largura - margem.esquerda - margem.direita
  const alturaUtil = altura - margem.topo - margem.baixo
  const passo = serie.length > 1 ? larguraUtil / (serie.length - 1) : 0

  const pontos = serie.map((valor, i) => ({
    x: margem.esquerda + i * passo,
    y: margem.topo + alturaUtil - ((valor - minimo) / amplitude) * alturaUtil,
    valor,
    indice: i,
  }))

  return { pontos, largura, altura, minimo, maximo, margem }
}

export function caminhoLinha(pontos) {
  return pontos.map((p, i) => `${i === 0 ? 'M' : 'L'}${p.x.toFixed(2)},${p.y.toFixed(2)}`).join(' ')
}
