import Icone from './Icone.jsx'

const VARIANTES = {
  primario: 'botao--primario',
  secundario: 'botao--secundario',
  fantasma: 'botao--fantasma',
  perigo: 'botao--perigo',
}

export default function Botao({
  variante = 'primario',
  tamanho = 'medio',
  icone,
  carregando = false,
  desabilitado = false,
  children,
  className = '',
  ...resto
}) {
  return (
    <button
      type="button"
      className={`botao botao--${variante} botao--${tamanho} ${className}`.trim()}
      disabled={desabilitado || carregando}
      {...resto}
    >
      {carregando ? <span className="botao__spinner" aria-hidden="true" /> : null}
      {!carregando && icone ? <Icone nome={icone} tamanho={16} /> : null}
      <span>{children}</span>
    </button>
  )
}
