export default function Card({ titulo, subtitulo, acao, children, className = '', ...resto }) {
  return (
    <section className={`card ${className}`.trim()} {...resto}>
      {(titulo || acao) && (
        <header className="card__cabecalho">
          <div>
            {titulo ? <h3 className="card__titulo">{titulo}</h3> : null}
            {subtitulo ? <p className="card__subtitulo">{subtitulo}</p> : null}
          </div>
          {acao ? <div className="card__acao">{acao}</div> : null}
        </header>
      )}
      <div className="card__corpo">{children}</div>
    </section>
  )
}
