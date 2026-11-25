import { Link } from 'react-router-dom'
import { useFluxoDoLink } from '../hooks/useFluxoDoLink.js'

/* ============================================================================
   CALLBACK DE AUTENTICACAO (/auth/callback)
   ----------------------------------------------------------------------------
   Ponto unico de retorno dos links de e-mail que apontam para ca. Le os
   parametros ANTES de limpar a URL, executa o fluxo (PKCE, token_hash ou
   tokens no hash) e mostra o resultado com um link de continuacao.

   A URL e limpa imediatamente: token/codigo nao devem ficar no historico do
   navegador nem ser reutilizados por um recarregamento.
   ========================================================================== */

export default function CallbackAuth() {
  const { processando, resultado } = useFluxoDoLink()

  const estado =
    resultado ??
    (processando
      ? null
      : {
          situacao: 'erro',
          mensagem: 'O link nao trouxe um codigo de autenticacao. Solicite um novo.',
          destino: '/login',
        })

  const concluido = estado?.situacao === 'ok'
  const titulo = !estado
    ? 'Validando o link'
    : concluido
      ? 'Link validado'
      : 'Nao foi possivel validar'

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
        <h1 className="login__titulo">{titulo}</h1>

        {!estado ? (
          <p className="login__texto">Aguarde enquanto confirmamos o seu link.</p>
        ) : (
          <p
            className={concluido ? 'login__sucesso' : 'login__erro'}
            role={concluido ? 'status' : 'alert'}
          >
            {estado.mensagem}
          </p>
        )}

        {estado ? (
          <Link className="login__link" to={estado.destino}>
            {concluido
              ? estado.destino === '/redefinir-senha'
                ? 'Definir minha senha'
                : 'Continuar'
              : 'Ir para o login'}
          </Link>
        ) : null}
      </div>
    </main>
  )
}
