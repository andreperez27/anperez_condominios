import { NavLink } from 'react-router-dom'
import Icone from '../ui/Icone.jsx'
import { ACOES, GRUPOS, MODULOS } from '../../lib/rotas.js'

/* Menu lateral em grupos. Modulo sem implementacao aparece com o rotulo
   "em desenvolvimento" e NAO navega (a interface nao simula o que nao
   existe). As ACOES (Entrada de dados) abrem um modal do Layout em vez de
   navegar — por isso nao tem rota. */
export default function MenuLateral({ papeis = [], recolhido = false, aoNavegar, aoAcao }) {
  const visivel = (item) => !item.papeis || item.papeis.some((p) => papeis.includes(p))

  return (
    <nav className={`menu ${recolhido ? 'menu--recolhido' : ''}`.trim()} aria-label="Navegacao principal">
      {GRUPOS.map((grupo) => {
        const modulos = MODULOS.filter((m) => m.grupo === grupo.id && visivel(m))
        const acoes = ACOES.filter((a) => a.grupo === grupo.id && visivel(a))
        if (modulos.length === 0 && acoes.length === 0) return null
        return (
          <div className="menu__grupo" key={grupo.id}>
            <p className="menu__grupo-titulo">
              <Icone nome={grupo.icone} tamanho={16} />
              {!recolhido ? <span>{grupo.titulo}</span> : null}
            </p>
            <ul className="menu__lista">
              {modulos.map((modulo) => (
                <li key={modulo.id}>
                  {modulo.entrega === 'pronto' ? (
                    <NavLink
                      to={modulo.rota}
                      end={modulo.rota === '/'}
                      className={({ isActive }) => `menu__item ${isActive ? 'menu__item--ativo' : ''}`.trim()}
                      onClick={aoNavegar}
                      title={recolhido ? modulo.titulo : undefined}
                    >
                      <Icone nome={modulo.icone || modulo.id} tamanho={18} />
                      {!recolhido ? <span>{modulo.titulo}</span> : null}
                    </NavLink>
                  ) : (
                    <span
                      className="menu__item menu__item--desabilitado"
                      title="Modulo em desenvolvimento (sem implementacao no backend)"
                    >
                      <Icone nome={modulo.icone || modulo.id} tamanho={18} />
                      {!recolhido ? (
                        <>
                          <span>{modulo.titulo}</span>
                          <small className="menu__tag">em desenvolvimento</small>
                        </>
                      ) : null}
                    </span>
                  )}
                </li>
              ))}

              {acoes.map((acao) => (
                <li key={acao.id}>
                  <button
                    type="button"
                    className="menu__item menu__item--acao"
                    title={recolhido ? acao.titulo : undefined}
                    onClick={() => {
                      aoAcao?.(acao.acao)
                      aoNavegar?.()
                    }}
                  >
                    <Icone nome={acao.icone || acao.id} tamanho={18} />
                    {!recolhido ? <span>{acao.titulo}</span> : null}
                  </button>
                </li>
              ))}
            </ul>
          </div>
        )
      })}
    </nav>
  )
}
