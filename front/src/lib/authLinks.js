/* ============================================================================
   LINKS DE AUTENTICACAO - leitura, limpeza e traducao dos parametros.
   ----------------------------------------------------------------------------
   Um link de e-mail pode chegar de TRES formas:

     1. PKCE:  ?code=...            -> exchangeCodeForSession(code)
     2. OTP:   ?token_hash=...&type=... -> verifyOtp({ token_hash, type })
     3. Implicito: #access_token=...&refresh_token=... -> setSession(...)

   A forma 2 e a recomendada para convite e recuperacao: o token so e
   consumido quando o app chama `verifyOtp` (POST), o que resiste a scanners
   de e-mail e funciona em outro dispositivo (nao depende do `code_verifier`
   guardado no navegador de origem, como o PKCE).

   A forma 1 depende do `code_verifier` do MESMO navegador. A forma 3 e a que
   o `inviteUserByEmail` (Admin API, sem PKCE) entrega hoje.

   Nada aqui registra token em console: os parametros sao lidos, usados e
   removidos da barra de enderecos.
   ========================================================================== */

/** Tipos de OTP aceitos pelo Supabase que fazem sentido neste app. */
export const TIPOS_OTP = ['signup', 'invite', 'magiclink', 'recovery', 'email_change', 'email']

/** Parametros que NUNCA devem permanecer na URL depois do uso. */
export const PARAMETROS_AUTH = [
  'code',
  'token_hash',
  'type',
  'access_token',
  'refresh_token',
  'expires_in',
  'expires_at',
  'token_type',
  'provider',
  'error',
  'error_code',
  'error_description',
]

function comoUrl(href) {
  if (href instanceof URL) return href
  // Aceita tanto href absoluto (window.location.href) quanto caminho relativo
  // (util em teste e em chamadas internas).
  const base = typeof window !== 'undefined' ? window.location.origin : undefined
  return new URL(String(href), base)
}

/**
 * Le os parametros de autenticacao da query E do fragmento.
 * O fragmento e lido porque o fluxo implicito entrega os tokens nele.
 */
export function lerParametrosAuth(href) {
  const url = comoUrl(href)
  const consulta = url.searchParams
  const hash = new URLSearchParams(url.hash.replace(/^#/, ''))
  const ler = (nome) => consulta.get(nome) ?? hash.get(nome) ?? null

  return {
    code: ler('code'),
    tokenHash: ler('token_hash'),
    tipo: ler('type'),
    accessToken: ler('access_token'),
    refreshToken: ler('refresh_token'),
    erro: ler('error'),
    erroDescricao: ler('error_description'),
    next: ler('next'),
  }
}

/** Ha algum parametro que indique um retorno de autenticacao? */
export function temParametrosAuth(parametros) {
  return Boolean(
    parametros &&
      (parametros.code ||
        parametros.tokenHash ||
        parametros.accessToken ||
        parametros.erro),
  )
}

/** URL sem os parametros de autenticacao (query e fragmento). */
export function urlSemParametrosAuth(href) {
  const url = comoUrl(href)
  for (const nome of PARAMETROS_AUTH) url.searchParams.delete(nome)

  const hash = new URLSearchParams(url.hash.replace(/^#/, ''))
  for (const nome of PARAMETROS_AUTH) hash.delete(nome)
  const resto = hash.toString()
  url.hash = resto ? `#${resto}` : ''
  return url.toString()
}

/**
 * Remove os parametros de autenticacao da barra de enderecos SEM recarregar a
 * pagina. Deve ser chamado antes de qualquer navegacao.
 */
export function limparParametrosAuthDaUrl() {
  if (typeof window === 'undefined' || !window.history?.replaceState) return
  const antes = window.location.href
  const depois = urlSemParametrosAuth(antes)
  if (depois !== antes) window.history.replaceState({}, '', depois)
}

const ERROS_CONHECIDOS = [
  {
    teste: /expired|expirad|otp_expired/i,
    texto: 'Este link expirou. Solicite um novo.',
  },
  {
    teste: /already|ja foi usado|used|consumed/i,
    texto: 'Este link ja foi usado. Se precisar, solicite um novo.',
  },
  {
    teste: /invalid|invalido|not found|missing|incorrect/i,
    texto: 'Este link e invalido. Solicite um novo.',
  },
]

/**
 * Traduz o erro do SDK/link para uma frase unica do app.
 * O texto cru do servidor NAO vai para a tela nem para o console.
 */
export function mensagemDeErroAuth(erro, padrao = 'Nao foi possivel concluir a autenticacao. Tente novamente.') {
  const bruto = String(erro?.message ?? erro?.error_description ?? erro?.erroDescricao ?? erro ?? '')
  for (const conhecido of ERROS_CONHECIDOS) {
    if (conhecido.teste.test(bruto)) return conhecido.texto
  }
  return padrao
}

/** Mensagem para o retorno que ja chega com `error` na URL. */
export function mensagemDoLinkDeErro({ erro, erroDescricao } = {}) {
  return mensagemDeErroAuth(
    { message: `${erro ?? ''} ${erroDescricao ?? ''}` },
    'Nao foi possivel validar o link. Ele pode ter expirado ou ja ter sido usado.',
  )
}
