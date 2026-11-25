import { createClient } from '@supabase/supabase-js'

/* ============================================================================
   CLIENTE SUPABASE — o unico do app.
   ----------------------------------------------------------------------------
   ⚠️ A `anon key` vai para o navegador: ela e PUBLICA por natureza (esta no
   bundle). A protecao NAO e a chave: sao o RLS, os grants e as RPCs do banco.
   A `service_role` NUNCA entra aqui — nem em variavel, nem em fallback.
   ========================================================================== */

const url = import.meta.env.VITE_SUPABASE_URL
const anonKey = import.meta.env.VITE_SUPABASE_ANON_KEY

if (!url || !anonKey) {
  // Falha cedo e legivel: sem URL/anon key o app nao tem como falar com
  // o banco, e o sintoma (erro 400 do PostgREST) seria obscuro.
  console.error(
    '[anperez] VITE_SUPABASE_URL e VITE_SUPABASE_ANON_KEY nao definidas. ' +
      'Copie .env.example para .env.local e preencha (a anon key e publica).',
  )
}

export const supabase = createClient(url || '', anonKey || '', {
  auth: {
    persistSession: true,
    autoRefreshToken: true,
    // PKCE: o codigo trocado por sessao e de uso unico e nunca aparece em
    // tokens de longa duracao na URL. O `code_verifier` fica no mesmo
    // navegador que iniciou o fluxo (ver FASE 15.14C).
    flowType: 'pkce',
    // Continua DESLIGADO: este app tem callback explicito
    // (`/auth/callback` e `/redefinir-senha`). Ligar o parse automatico
    // faria qualquer rota consumir o codigo antes da tela propria.
    detectSessionInUrl: false,
  },
  global: {
    headers: { 'x-application-name': 'anperez-condominios' },
  },
})

/** Verdadeiro quando o app esta apontando para o ambiente LOCAL. */
export const AMBIENTE_LOCAL = /^https?:\/\/(127\.0\.0\.1|localhost)/.test(url || '')
