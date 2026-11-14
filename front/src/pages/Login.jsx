import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { useSessao } from '../context/SessaoContexto.jsx'
import Botao from '../components/ui/Botao.jsx'
import Campo from '../components/ui/Campo.jsx'

export default function Login() {
  const { entrar } = useSessao()
  const navegar = useNavigate()
  const [email, setEmail] = useState('')
  const [senha, setSenha] = useState('')
  const [erro, setErro] = useState(null)
  const [enviando, setEnviando] = useState(false)

  async function aoEnviar(evento) {
    evento.preventDefault()
    setErro(null)
    setEnviando(true)
    try {
      await entrar(email, senha)
      navegar('/', { replace: true })
    } catch {
      setErro('E-mail ou senha invalidos.')
    } finally {
      setEnviando(false)
    }
  }

  return (
    <main className="login">
      <div className="login__painel">
        <div className="login__marca">
          <span className="login__marca-nome">ANPEREZ</span>
          <span className="login__marca-sub">Condominios</span>
        </div>
        <h1 className="login__titulo">Entrar</h1>
        <p className="login__texto">
          Acesso restrito a quem tem vinculo com o condominio. Cada pessoa ve
          apenas o que o seu papel permite.
        </p>

        <form onSubmit={aoEnviar} className="login__formulario">
          <Campo rotulo="E-mail" id="login-email">
            <input
              id="login-email"
              type="email"
              autoComplete="username"
              required
              value={email}
              onChange={(e) => setEmail(e.target.value)}
            />
          </Campo>
          <Campo rotulo="Senha" id="login-senha">
            <input
              id="login-senha"
              type="password"
              autoComplete="current-password"
              required
              value={senha}
              onChange={(e) => setSenha(e.target.value)}
            />
          </Campo>
          {erro ? (
            <p className="login__erro" role="alert">
              {erro}
            </p>
          ) : null}
          <Botao variante="primario" tamanho="grande" carregando={enviando} type="submit">
            Entrar
          </Botao>
        </form>
      </div>
    </main>
  )
}
