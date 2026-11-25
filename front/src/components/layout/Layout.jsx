import { useEffect, useState } from 'react'
import { Outlet } from 'react-router-dom'
import Barra from './Barra.jsx'
import MenuLateral from './MenuLateral.jsx'
import MenuUsuario from './MenuUsuario.jsx'
import SeletorCondominio from './SeletorCondominio.jsx'
import PainelEnvioDocumentos from '../envio/PainelEnvioDocumentos.jsx'
import ImportacaoExtrato from '../../features/importacao/ImportacaoExtrato.jsx'
import { useSessao } from '../../context/SessaoContexto.jsx'
import { mesCorrente, mesSeguinte, paraPeriodo } from '../../lib/envioDocumentos.js'

export default function Layout() {
  const {
    sessao,
    condominios,
    condominioAtivo,
    setCondominioAtivo,
    competencias,
    competenciaAtiva,
    papeis,
    sair,
  } = useSessao()
  const [recolhido, setRecolhido] = useState(false)
  const [menuAberto, setMenuAberto] = useState(false)
  const [menuUsuario, setMenuUsuario] = useState(false)
  const [celular, setCelular] = useState(false)
  const [envioAberto, setEnvioAberto] = useState(false)
  const [importacaoAberta, setImportacaoAberta] = useState(false)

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

  // As acoes de "Entrada de dados" abrem os modais daqui (nao tem rota).
  function abrirAcao(acao) {
    if (acao === 'enviar-arquivos') setEnvioAberto(true)
    if (acao === 'importar-lancamentos') setImportacaoAberta(true)
  }

  const condominio = condominios.find((c) => c.id === condominioAtivo) || null
  const competencia = competencias.find((c) => c.id === competenciaAtiva) || null
  const mesEnvioPadrao = competencia
    ? mesSeguinte(paraPeriodo(competencia.ano, competencia.mes))
    : mesCorrente()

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
            aoAcao={abrirAcao}
          />
        </div>

        <main className="app__conteudo">
          {/* O SELETOR DE COMPETENCIA saiu daqui: cada tela agora tem a sua
              faixa de topo (a do Dashboard junta o seletor e o saldo total;
              as demais telas mostram o seletor em uma linha propria). Aqui
              so fica o seletor de condominio (quando ha mais de um). */}
          {condominios.length > 1 ? (
            <div className="app__filtros">
              <SeletorCondominio
                condominios={condominios}
                ativo={condominioAtivo}
                aoMudar={(id) => {
                  setCondominioAtivo(id)
                  setMenuAberto(false)
                }}
              />
            </div>
          ) : null}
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

      {/* Entrada de dados: os modais vivem no Layout porque o menu inteiro
          (inclusive nas outras telas) abre o mesmo fluxo. */}
      <PainelEnvioDocumentos
        aberto={envioAberto}
        aoFechar={() => setEnvioAberto(false)}
        mesInicial={mesEnvioPadrao}
      />
      <ImportacaoExtrato
        aberto={importacaoAberta}
        aoFechar={() => setImportacaoAberta(false)}
      />
    </div>
  )
}
