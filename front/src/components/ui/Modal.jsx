import { useEffect } from 'react'
import Icone from './Icone.jsx'

export default function Modal({ aberto, titulo, children, aoFechar, largura = 560 }) {
  useEffect(() => {
    if (!aberto) return undefined
    const aoTeclar = (e) => {
      if (e.key === 'Escape') aoFechar?.()
    }
    window.addEventListener('keydown', aoTeclar)
    return () => window.removeEventListener('keydown', aoTeclar)
  }, [aberto, aoFechar])

  if (!aberto) return null
  return (
    <div className="modal" role="dialog" aria-modal="true" aria-label={titulo}>
      <div className="modal__fundo" onClick={aoFechar} />
      <div className="modal__caixa" style={{ maxWidth: largura }}>
        <header className="modal__cabecalho">
          <h3>{titulo}</h3>
          <button type="button" className="modal__fechar" onClick={aoFechar} aria-label="Fechar">
            <Icone nome="fechar" tamanho={18} />
          </button>
        </header>
        <div className="modal__corpo">{children}</div>
      </div>
    </div>
  )
}
