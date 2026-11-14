import { useNavigate } from 'react-router-dom'
import Icone from '../components/ui/Icone.jsx'
import { useSessao } from '../context/SessaoContexto.jsx'

export default function SemVinculo() {
  const { sair } = useSessao()
  const navegar = useNavigate()

  // "Sair" encerra a SESSAO de verdade: um link apenas trocaria de rota e o
  // App devolveria o usuario para ca (a sessao continuaria ativa).
  async function aoSair() {
    await sair()
    navegar('/login', { replace: true })
  }

  return (
    <main className="login">
      <div className="login__painel">
        <div className="login__marca">
          <span className="login__marca-nome">ANPEREZ</span>
          <span className="login__marca-sub">Condominios</span>
        </div>
        <h1 className="login__titulo">Sem vinculo por enquanto</h1>
        <p className="login__texto">
          Sua conta esta valida, mas voce ainda nao tem papel em nenhum condominio.
          Fale com o administrador do condominio para requesting o acesso.
        </p>
        <p className="login__texto login__texto--suave">
          <Icone nome="alerta" tamanho={16} /> Nao e um erro de permissao: e uma conta
          sem vinculo.
        </p>
        <button type="button" className="botao botao--secundario botao--medio" onClick={aoSair}>
          Sair e entrar com outra conta
        </button>
      </div>
    </main>
  )
}
