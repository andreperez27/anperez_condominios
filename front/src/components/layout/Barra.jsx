import Icone from '../ui/Icone.jsx'

export default function Barra({ aoAlternarMenu, usuario, condominio, aoSair, aoAbrirUsuario }) {
  // Selo discreto: so no ambiente LOCAL (dados ficticios). Em producao,
  // nenhum indicador — o selo nao pode competir com o nome do condominio.
  const eTeste = import.meta.env.VITE_AMBIENTE === 'local'

  return (
    <header className="barra">
      <button type="button" className="barra__menu" onClick={aoAlternarMenu} aria-label="Alternar menu">
        <Icone nome="menu" tamanho={20} />
      </button>

      <div className="barra__marca">
        <span className="barra__marca-texto">
          <strong>ANPEREZ</strong>
          <span>Condominios</span>
        </span>
      </div>

      <div className="barra__contexto">
        <span className="barra__condominio-linha">
          {condominio ? (
            <span className="barra__condominio" title="Condominio ativo">
              {condominio.nome || condominio.id}
            </span>
          ) : (
            <span className="barra__condominio barra__condominio--vazio">sem condominio ativo</span>
          )}
          {eTeste ? (
            <span className="barra__teste" title="Ambiente de teste — dados fictícios">
              teste
            </span>
          ) : null}
        </span>
      </div>

      <div className="barra__usuario">
        <button type="button" className="barra__usuario-botao" onClick={aoAbrirUsuario}>
          <Icone nome="usuario" tamanho={18} />
          <span>{usuario?.email || 'conta'}</span>
        </button>
        <button type="button" className="barra__sair" onClick={aoSair}>
          Sair
        </button>
      </div>
    </header>
  )
}
