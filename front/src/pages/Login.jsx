import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { useSessao } from '../context/SessaoContexto.jsx'
import { supabase } from '../lib/supabaseClient.js'
import { urlRedefinirSenha } from '../lib/authUrls.js'
import Botao from '../components/ui/Botao.jsx'
import Campo from '../components/ui/Campo.jsx'

export default function Login() {
  const { entrar } = useSessao()
  const navegar = useNavigate()
  const [modo, setModo] = useState('entrar') // 'entrar' | 'recuperar'
  const [email, setEmail] = useState('')
  const [senha, setSenha] = useState('')
  const [erro, setErro] = useState(null)
  const [aviso, setAviso] = useState(null)
  const [enviando, setEnviando] = useState(false)

  async function aoEntrar(evento) {
    evento.preventDefault()
    setErro(null)
    setAviso(null)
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

  async function aoRecuperar(evento) {
    evento.preventDefault()
    setErro(null)
    setAviso(null)
    setEnviando(true)
    try {
      await supabase.auth.resetPasswordForEmail(email, {
        redirectTo: urlRedefinirSenha(),
      })
    } catch {
      // A resposta ao usuario e SEMPRE a mesma: o servidor nao revela se o
      // e-mail existe. Nao registrar o erro (pode conter dado do usuario).
    } finally {
      setEnviando(false)
      setAviso(
        'Se este e-mail estiver cadastrado, enviaremos as instrucoes para redefinir a senha.',
      )
    }
  }

  function alternarModo(proximo) {
    setModo(proximo)
    setErro(null)
    setAviso(null)
  }

  return (
    <main className="login">
      <div className="login__painel">
        <div className="login__marca">
          <img
            className="login__marca-logo"
            src={`${import.meta.env.BASE_URL}logo.png`}
            alt="ANPEREZ Condominios"
          />
        </div>
        <h1 className="login__titulo">
          {modo === 'entrar' ? 'Entrar' : 'Recuperar senha'}
        </h1>
        <p className="login__texto">
          {modo === 'entrar'
            ? 'Acesso restrito a quem tem vinculo com o condominio. Cada pessoa ve apenas o que o seu papel permite.'
            : 'Informe o e-mail da sua conta. Enviaremos um link para definir uma nova senha.'}
        </p>

        <form
          onSubmit={modo === 'entrar' ? aoEntrar : aoRecuperar}
          className="login__formulario"
        >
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

          {modo === 'entrar' ? (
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
          ) : null}

          {erro ? (
            <p className="login__erro" role="alert">
              {erro}
            </p>
          ) : null}
          {aviso ? (
            <p className="login__sucesso" role="status">
              {aviso}
            </p>
          ) : null}

          <Botao
            variante="primario"
            tamanho="grande"
            carregando={enviando}
            type="submit"
          >
            {modo === 'entrar' ? 'Entrar' : 'Enviar instrucoes'}
          </Botao>
        </form>

        {modo === 'entrar' ? (
          <button
            type="button"
            className="botao botao--fantasma botao--pequeno login__link-botao"
            onClick={() => alternarModo('recuperar')}
          >
            Esqueci minha senha
          </button>
        ) : (
          <button
            type="button"
            className="botao botao--fantasma botao--pequeno login__link-botao"
            onClick={() => alternarModo('entrar')}
          >
            Voltar para entrar
          </button>
        )}
      </div>
    </main>
  )
}
