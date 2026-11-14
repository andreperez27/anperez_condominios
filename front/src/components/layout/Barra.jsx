import Icone from '../ui/Icone.jsx'

export default function Barra({ aoAlternarMenu, usuario, condominio, aoSair, aoAbrirUsuario }) {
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
        {condominio ? (
          <span className="barra__condominio" title="Condominio ativo">
            {condominio.nome || condominio.id}
          </span>
        ) : (
          <span className="barra__condominio barra__condominio--vazio">sem condominio ativo</span>
        )}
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
