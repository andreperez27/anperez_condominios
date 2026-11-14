/* ============================================================================
   PERIODOS — competencias e recortes de tempo.
   ----------------------------------------------------------------------------
   O dominio trabalha com competencia (AAAA-MM). As funcoes aqui sao PUAS:
   nao ha agregacao no cliente — o banco entrega o agregado no nivel e na
   granularidade permitidos; o front so organiza e apresenta.
   ========================================================================== */

/** Competencia (AAAA-MM) deslocada em `meses` (positivo = futuro). */
export function deslocaCompetencia(competencia, meses) {
  if (!competencia) return null
  const [ano, mes] = String(competencia).split('-').map(Number)
  if (!ano || !mes) return competencia
  const d = new Date(Date.UTC(ano, mes - 1 + meses, 1))
  return `${d.getUTCFullYear()}-${String(d.getUTCMonth() + 1).padStart(2, '0')}`
}

/** Lista de `quantidade` competencias terminando em `ate` (inclusive). */
export function competenciasRecentes(ate, quantidade = 12) {
  if (!ate) return []
  return Array.from({ length: quantidade }, (_, i) =>
    deslocaCompetencia(ate, -i),
  ).reverse()
}

/** Competencias do mes corrente do servidor (fuso local). */
export function competenciaCorrente() {
  const hoje = new Date()
  return `${hoje.getFullYear()}-${String(hoje.getMonth() + 1).padStart(2, '0')}`
}

/** Rotulo de periodo ("outubro de 2026"). */
export function rotuloCompetencia(competencia) {
  if (!competencia) return ''
  const meses = [
    'janeiro', 'fevereiro', 'marco', 'abril', 'maio', 'junho',
    'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro',
  ]
  const [ano, mes] = String(competencia).split('-').map(Number)
  if (!ano || !mes || mes < 1 || mes > 12) return competencia
  return `${meses[mes - 1]} de ${ano}`
}
