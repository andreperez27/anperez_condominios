import { useId, useState } from 'react'
import Icone from './Icone.jsx'

/** Seletor (dropdown) acessivel, com rotulo e valor atual. */
export default function Seletor({ rotulo, valor, opcoes, aoMudar, vazio = 'Selecione', id }) {
  const idAutomatico = useId()
  const idCampo = id || idAutomatico
  const [aberto, setAberto] = useState(false)
  const selecionada = opcoes.find((o) => o.valor === valor)

  return (
    <div className="seletor">
      {rotulo ? (
        <span className="seletor__rotulo" id={`${idCampo}-rotulo`}>
          {rotulo}
        </span>
      ) : null}
      <button
        type="button"
        id={idCampo}
        className="seletor__botao"
        aria-haspopup="listbox"
        aria-expanded={aberto}
        aria-labelledby={rotulo ? `${idCampo}-rotulo` : undefined}
        onClick={() => setAberto((v) => !v)}
      >
        <span className={selecionada ? '' : 'seletor__vazio'}>{selecionada?.rotulo || vazio}</span>
        <Icone nome="seta" tamanho={16} />
      </button>
      {aberto ? (
        <ul className="seletor__lista" role="listbox">
          {opcoes.length === 0 ? (
            <li className="seletor__item seletor__item--vazio">Nenhuma opcao</li>
          ) : (
            opcoes.map((o) => (
              <li key={o.valor}>
                <button
                  type="button"
                  role="option"
                  aria-selected={o.valor === valor}
                  className="seletor__item"
                  onClick={() => {
                    aoMudar(o.valor)
                    setAberto(false)
                  }}
                >
                  {o.rotulo}
                </button>
              </li>
            ))
          )}
        </ul>
      ) : null}
    </div>
  )
}
