/* Grafico de barras (SVG proprio). */
export function barras(valores, { largura = 640, altura = 200, margem = { topo: 16, direita: 16, baixo: 28, esquerda: 56 } } = {}) {
  const serie = (valores || []).filter((v) => typeof v === 'number' && Number.isFinite(v))
  if (serie.length === 0) return { barras: [], largura, altura, maximo: 0, margem }

  const maximo = Math.max(...serie.map((v) => Math.abs(v)), 1)
  const larguraUtil = largura - margem.esquerda - margem.direita
  const alturaUtil = altura - margem.topo - margem.baixo
  const larguraBarra = Math.max(4, (larguraUtil / serie.length) * 0.62)
  const passo = larguraUtil / serie.length

  const barras = serie.map((valor, i) => {
    const alturaBarra = (Math.abs(valor) / maximo) * alturaUtil
    return {
      x: margem.esquerda + i * passo + (passo - larguraBarra) / 2,
      y: margem.topo + alturaUtil - alturaBarra,
      largura: larguraBarra,
      altura: alturaBarra,
      valor,
      indice: i,
    }
  })

  return { barras, largura, altura, maximo, margem }
}
