/* ============================================================================
   URLS DE AUTENTICACAO - montagem das URLs de retorno e validacao de destino.
   ----------------------------------------------------------------------------
   O app e publicado em SUBDIRETORIO (`/anperez_condominios/`) e usa
   `BrowserRouter` com o mesmo `basename`. Um link de e-mail precisa apontar
   para a URL ABSOLUTA do site publicado - e essa URL tem de estar cadastrada
   na allow-list do Supabase (Redirect URLs). Montar a URL aqui, com a mesma
   fonte (`BASENAME`), evita divergencia entre o que o app espera e o que foi
   cadastrado no painel.

   `destinoInternoSeguro` existe porque o parametro `next` (destino apos o
   login/callback) vem da URL e, sem validacao, viraria um open redirect.
   ========================================================================== */

import { BASENAME } from './rotas.js'

/** Caminhos internos do fluxo de autenticacao (relativos, sem o basename). */
export const CAMINHOS_AUTH = {
  login: '/login',
  callback: '/auth/callback',
  redefinirSenha: '/redefinir-senha',
}

/** Normaliza o prefixo de publicacao para sempre terminar em "/". */
function prefixo(base) {
  if (!base || base === '/') return '/'
  return `${String(base).replace(/\/+$/, '')}/`
}

/**
 * URL absoluta de um caminho interno do app.
 *
 * `origem` e `base` existem para teste e para uso fora do navegador; em
 * producao o padrao e a origem atual + `BASENAME`.
 */
export function urlDoApp(caminho, { origem, base } = {}) {
  const origemEfetiva = String(origem ?? window.location.origin).replace(/\/+$/, '')
  const caminhoEfetivo = String(caminho).replace(/^\/+/, '')
  return `${origemEfetiva}${prefixo(base ?? BASENAME)}${caminhoEfetivo}`
}

export function urlLogin(opcoes) {
  return urlDoApp(CAMINHOS_AUTH.login, opcoes)
}

export function urlCallback(opcoes) {
  return urlDoApp(CAMINHOS_AUTH.callback, opcoes)
}

export function urlRedefinirSenha(opcoes) {
  return urlDoApp(CAMINHOS_AUTH.redefinirSenha, opcoes)
}

/**
 * Aceita apenas caminho INTERNO (ex.: `/controle/conciliacao`).
 *
 * Rejeita URL absoluta, esquema de protocolo (`javascript:`), caminho
 * relativo ao protocolo (`//host`), barra invertida, `..` e o proprio
 * prefixo de publicacao (que seria aplicado em dobro pelo Router).
 * Qualquer valor suspeito volta para o destino padrao.
 */
export function destinoInternoSeguro(valor, padrao = '/') {
  if (typeof valor !== 'string') return padrao
  const destino = valor.trim()
  if (!destino.startsWith('/') || destino.startsWith('//')) return padrao
  if (destino.includes('\\') || destino.includes('\0')) return padrao
  if (destino.split('/').includes('..')) return padrao
  // `/javascript:...`, `/data:...` e afins nao sao caminhos internos.
  if (/^\/[a-z][a-z0-9+.-]*:/i.test(destino)) return padrao
  if (BASENAME !== '/' && (destino === BASENAME || destino.startsWith(`${BASENAME}/`))) {
    return padrao
  }
  return destino
}
