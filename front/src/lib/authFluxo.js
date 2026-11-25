/* ============================================================================
   FLUXO DO CALLBACK - transforma o link de e-mail em sessao.
   ----------------------------------------------------------------------------
   Separado do componente para poder ser testado sem React e para deixar
   explicito que CADA formato de link tem um mecanismo proprio:

     code        -> exchangeCodeForSession (PKCE; mesmo navegador)
     token_hash  -> verifyOtp (convite/recovery/confirmacao; qualquer aparelho)
     tokens hash -> setSession (implicito, entregue pelo inviteUserByEmail)

   O retorno e sempre um objeto de estado - o componente nunca precisa
   interpretar erro do SDK.
   ========================================================================== */

import { supabase } from './supabaseClient.js'
import { destinoInternoSeguro } from './authUrls.js'
import { TIPOS_OTP, mensagemDeErroAuth, mensagemDoLinkDeErro } from './authLinks.js'

/** Fluxos que terminam definindo senha (convite e recuperacao). */
export const DESTINO_PADRAO_POR_TIPO = {
  invite: '/redefinir-senha',
  recovery: '/redefinir-senha',
}

/** Destino interno do link: `next` valido > tipo do link > raiz. */
export function destinoAposLink(parametros) {
  const pedido = destinoInternoSeguro(parametros?.next)
  if (pedido !== '/') return pedido
  return DESTINO_PADRAO_POR_TIPO[parametros?.tipo] ?? '/'
}

/**
 * Executa o fluxo descrito pelos parametros do link.
 * Devolve `{ situacao: 'ok' | 'erro', mensagem, destino }`.
 */
export async function executarFluxoAuth(parametros) {
  const destino = destinoAposLink(parametros)

  if (parametros?.erro) {
    return {
      situacao: 'erro',
      mensagem: mensagemDoLinkDeErro(parametros),
      destino: '/login',
    }
  }

  let erro = null

  try {
    if (parametros?.code) {
      const resposta = await supabase.auth.exchangeCodeForSession(parametros.code)
      erro = resposta?.error ?? null
    } else if (parametros?.tokenHash) {
      if (!TIPOS_OTP.includes(parametros.tipo)) {
        return {
          situacao: 'erro',
          mensagem: 'Este link de autenticacao nao e reconhecido. Solicite um novo.',
          destino: '/login',
        }
      }
      const resposta = await supabase.auth.verifyOtp({
        token_hash: parametros.tokenHash,
        type: parametros.tipo,
      })
      erro = resposta?.error ?? null
    } else if (parametros?.accessToken && parametros?.refreshToken) {
      const resposta = await supabase.auth.setSession({
        access_token: parametros.accessToken,
        refresh_token: parametros.refreshToken,
      })
      erro = resposta?.error ?? null
    } else {
      return {
        situacao: 'erro',
        mensagem: 'O link nao trouxe um codigo de autenticacao. Solicite um novo.',
        destino: '/login',
      }
    }
  } catch (falha) {
    return {
      situacao: 'erro',
      mensagem: mensagemDeErroAuth(falha),
      destino: '/login',
    }
  }

  if (erro) {
    return {
      situacao: 'erro',
      mensagem: mensagemDeErroAuth(erro),
      destino: '/login',
    }
  }

  return {
    situacao: 'ok',
    mensagem:
      destino === '/redefinir-senha'
        ? 'Link validado. Defina sua senha para concluir.'
        : 'Link validado. Sua sessao esta ativa.',
    destino,
  }
}
