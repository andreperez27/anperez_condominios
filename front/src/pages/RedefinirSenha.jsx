import { useState } from 'react'
import { Link } from 'react-router-dom'
import { useSessao } from '../context/SessaoContexto.jsx'
import { useFluxoDoLink } from '../hooks/useFluxoDoLink.js'
import { supabase } from '../lib/supabaseClient.js'
import { mensagemDeErroAuth } from '../lib/authLinks.js'
import Botao from '../components/ui/Botao.jsx'
import Campo from '../components/ui/Campo.jsx'

/* ============================================================================
   REDEFINIR SENHA (/redefinir-senha)
   ----------------------------------------------------------------------------
   Usada por DOIS fluxos:

     - convite aceito (token_hash tipo `invite` ou link implicito);
     - recuperacao de senha (tipo `recovery`, com PKCE ou token_hash).

   Nos dois casos o link cria uma sessao valida e esta tela so define a senha
   com `updateUser`. Se nao houver sessao, o link e considerado expirado ou
   ja usado - nunca e criada uma conta nem aberto cadastro.

   O hook processa tambem o `?code` que chega DIRETO nesta rota, porque o
   `resetPasswordForEmail` com PKCE redireciona para o `redirectTo` informado
   (que e exatamente esta tela).
   ========================================================================== */

// Política local minima. O servidor pode exigir mais (complexidade); essa
// validacao inicial apenas evita idas desnecessarias e mensagens cruas.
const SENHA_MINIMA = 12

function PainelAuth({ children }) {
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
        {children}
      </div>
    </main>
  )
}

export default function RedefinirSenha() {
  const { sessao, carregando } = useSessao()
  const { processando, resultado } = useFluxoDoLink()
  const [senha, setSenha] = useState('')
  const [confirmacao, setConfirmacao] = useState('')
  const [erro, setErro] = useState(null)
  const [enviando, setEnviando] = useState(false)
  const [concluido, setConcluido] = useState(false)

  async function aoEnviar(evento) {
    evento.preventDefault()
    setErro(null)

    if (senha.length < SENHA_MINIMA) {
      setErro(`A senha precisa ter pelo menos ${SENHA_MINIMA} caracteres.`)
      return
    }
    if (senha !== confirmacao) {
      setErro('As senhas nao coincidem.')
      return
    }

    setEnviando(true)
    try {
      const resposta = await supabase.auth.updateUser({ password: senha })
      if (resposta?.error) {
        setErro(
          mensagemDeErroAuth(
            resposta.error,
            'Nao foi possivel alterar a senha. Verifique os requisitos e tente novamente.',
          ),
        )
        return
      }
      setSenha('')
      setConfirmacao('')
      setConcluido(true)
    } catch (falha) {
      setErro(
        mensagemDeErroAuth(
          falha,
          'Nao foi possivel alterar a senha. Tente novamente.',
        ),
      )
    } finally {
      setEnviando(false)
    }
  }

  // Enquanto o link ou a sessao inicial estao sendo resolvidos, nao dar
  // "link invalido" (seria mentir sobre o estado da carga).
  if (processando || carregando) {
    return (
      <PainelAuth>
        <h1 className="login__titulo">Validando o link</h1>
        <p className="login__texto">Aguarde enquanto confirmamos o seu convite.</p>
      </PainelAuth>
    )
  }

  if (resultado?.situacao === 'erro') {
    return (
      <PainelAuth>
        <h1 className="login__titulo">Link invalido ou expirado</h1>
        <p className="login__erro" role="alert">
          {resultado.mensagem}
        </p>
        <p className="login__texto">
          Solicite um novo link ao administrador do condominio ou use a
          recuperacao na tela de entrada.
        </p>
        <Link className="login__link" to="/login">
          Ir para o login
        </Link>
      </PainelAuth>
    )
  }

  // Sem sessao nao ha como chamar `updateUser` com seguranca.
  if (!sessao) {
    return (
      <PainelAuth>
        <h1 className="login__titulo">Link invalido ou expirado</h1>
        <p className="login__texto">
          Este link de convite ou recuperacao nao esta mais valido. Solicite
          um novo ao administrador ou use "Esqueci minha senha" na tela de
          entrada.
        </p>
        <Link className="login__link" to="/login">
          Ir para o login
        </Link>
      </PainelAuth>
    )
  }

  if (concluido) {
    return (
      <PainelAuth>
        <h1 className="login__titulo">Senha definida</h1>
        <p className="login__sucesso" role="status">
          Sua senha foi atualizada. Voce ja pode entrar normalmente.
        </p>
        <Link className="login__link" to="/">
          Ir para o painel
        </Link>
      </PainelAuth>
    )
  }

  return (
    <PainelAuth>
      <h1 className="login__titulo">Definir senha</h1>
      <p className="login__texto">
        Escolha uma senha com pelo menos {SENHA_MINIMA} caracteres. O servidor
        pode exigir letras, numeros e simbolos.
      </p>
      <form onSubmit={aoEnviar} className="login__formulario">
        <Campo rotulo="Nova senha" id="redefinir-senha-nova">
          <input
            id="redefinir-senha-nova"
            type="password"
            autoComplete="new-password"
            required
            minLength={SENHA_MINIMA}
            value={senha}
            onChange={(e) => setSenha(e.target.value)}
          />
        </Campo>
        <Campo rotulo="Confirmar nova senha" id="redefinir-senha-confirmacao">
          <input
            id="redefinir-senha-confirmacao"
            type="password"
            autoComplete="new-password"
            required
            minLength={SENHA_MINIMA}
            value={confirmacao}
            onChange={(e) => setConfirmacao(e.target.value)}
          />
        </Campo>
        {erro ? (
          <p className="login__erro" role="alert">
            {erro}
          </p>
        ) : null}
        <Botao
          variante="primario"
          tamanho="grande"
          carregando={enviando}
          type="submit"
        >
          Salvar senha
        </Botao>
      </form>
    </PainelAuth>
  )
}
