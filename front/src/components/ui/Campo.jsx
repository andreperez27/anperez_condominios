export default function Campo({ rotulo, dica, children, id, className = '' }) {
  return (
    <div className={`campo ${className}`.trim()}>
      {rotulo ? (
        <label className="campo__rotulo" htmlFor={id}>
          {rotulo}
        </label>
      ) : null}
      {children}
      {dica ? <p className="campo__dica">{dica}</p> : null}
    </div>
  )
}
