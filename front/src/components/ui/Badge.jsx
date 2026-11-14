const VARIANTES = {
  neutro: 'etiqueta--neutro',
  sucesso: 'etiqueta--sucesso',
  alerta: 'etiqueta--alerta',
  erro: 'etiqueta--erro',
  info: 'etiqueta--info',
  dourado: 'etiqueta--dourado',
  provisorio: 'etiqueta--provisorio',
}

/** Rotulo de situacao (conciliacao, pendencia, papel). */
export default function Badge({ variante = 'neutro', children, className = '', ...resto }) {
  return (
    <span className={`etiqueta ${VARIANTES[variante] || VARIANTES.neutro} ${className}`.trim()} {...resto}>
      {children}
    </span>
  )
}
