import { useEffect, useState } from 'react'
import { Outlet } from 'react-router-dom'
import Barra from './Barra.jsx'
import MenuLateral from './MenuLateral.jsx'
import MenuUsuario from './MenuUsuario.jsx'
import SeletorCondominio from './SeletorCondominio.jsx'
import SeletorCompetencia from './SeletorCompetencia.jsx'
import { useSessao } from '../../context/SessaoContexto.jsx'

export default function Layout() {
  const {
    sessao,
    condominios,
    condominioAtivo,
    setCondominioAtivo,
    competencias,
    competenciaAtiva,
    setCompetenciaAtiva,
    papeis,
    sair,
  } = useSessao()
  const [recolhido, setRecolhido] = useState(false)
  const [menuAberto, setMenuAberto] = useState(false)
  const [menuUsuario, setMenuUsuario] = useState(false)
  const [celular, setCelular] = useState(false)

  // No celular o menu e um painel sobreposto; no desktop, uma coluna fixa
  // que pode ser recolhida para uma faixa de icones.
  useEffect(() => {
    const mq = window.matchMedia('(max-width: 900px)')
    const aplica = () => {
      setCelular(mq.matches)
      setRecolhido(mq.matches)
      if (!mq.matches) setMenuAberto(false)
    }
    aplica()
    mq.addEventListener('change', aplica)
    return () => mq.removeEventListener('change', aplica)
  }, [])

  // No desktop o botao recolhe a coluna; no celular ele ABRE o painel.
  function alternarMenu() {
    if (celular) setMenuAberto((v) => !v)
    else setRecolhido((v) => !v)
  }

  const condominio = condominios.find((c) => c.id === condominioAtivo) || null

  return (
    <div className={`app ${recolhido ? 'app--recolhido' : ''}`.trim()}>
      <Barra
        aoAlternarMenu={alternarMenu}
        usuario={sessao?.user}
        condominio={condominio}
        aoSair={sair}
        aoAbrirUsuario={() => setMenuUsuario(true)}
      />

      <div className="app__corpo">
        {celular && menuAberto ? (
          <div className="app__fundo" onClick={() => setMenuAberto(false)} aria-hidden="true" />
        ) : null}
        <div className={`app__menu ${menuAberto ? 'app__menu--aberto' : ''}`.trim()}>
          <MenuLateral
            papeis={papeis}
            recolhido={recolhido && !(celular && menuAberto)}
            aoNavegar={() => setMenuAberto(false)}
          />
        </div>

        <main className="app__conteudo">
          <div className="app__filtros">
            {/* Com UM so condominio nao ha o que escolher: o seletor some
                (o nome ja esta no cabecalho). */}
            {condominios.length > 1 ? (
              <SeletorCondominio
                condominios={condominios}
                ativo={condominioAtivo}
                aoMudar={(id) => {
                  setCondominioAtivo(id)
                  setMenuAberto(false)
                }}
              />
            ) : null}
            <SeletorCompetencia
              competencias={competencias}
              ativo={competenciaAtiva}
              aoMudar={setCompetenciaAtiva}
            />
          </div>
          <Outlet />
        </main>
      </div>

      <MenuUsuario
        aberto={menuUsuario}
        aoFechar={() => setMenuUsuario(false)}
        usuario={sessao?.user}
        papeis={papeis}
        condominios={condominios}
        aoSair={sair}
      />
    </div>
  )
}
