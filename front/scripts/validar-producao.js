/* ============================================================================
   VALIDACAO DE CONFIGURACAO DE PRODUCAO
   ----------------------------------------------------------------------------
   Gate executado no workflow ANTES do build de producao. Nao imprime valores:
   apenas o nome da variavel e o motivo da falha.

   Formatos PUBLICOS aceitos (confirmados no Supabase CLI 2.107.0 e no
   supabase-js 2.119.0 instalados neste projeto):
     - chave nova: sb_publishable_<base64url>;
     - JWT legado: cabecalho {typ: JWT, alg: HS256} e payload {role: anon}.

   Formatos rejeitados: sb_secret_, sb_temp_, service_role, authenticated,
   qualquer outro JWT, URL http, host fora de <ref>.supabase.co e URL com
   caminho, credenciais, query ou fragmento.
   ========================================================================== */

const NOME_URL = 'VITE_SUPABASE_URL'
const NOME_CHAVE = 'VITE_SUPABASE_ANON_KEY'

// Ref de projeto Supabase: 20 caracteres minusculos/alfanumericos.
const RE_HOST_SUPABASE = /^[a-z0-9]{20}\.supabase\.co$/
const RE_CHAVE_NOVA = /^sb_publishable_[A-Za-z0-9_-]{20,}$/

function decodificarSegmento(segmento) {
  let base64 = segmento.replace(/-/g, '+').replace(/_/g, '/')
  while (base64.length % 4) base64 += '='
  try {
    const objeto = JSON.parse(Buffer.from(base64, 'base64').toString('utf8'))
    if (!objeto || typeof objeto !== 'object' || Array.isArray(objeto)) return null
    return objeto
  } catch {
    return null
  }
}

function validarUrl(valor, erros) {
  if (valor === undefined || valor === null) {
    erros.push(`${NOME_URL}: ausente.`)
    return null
  }
  if (typeof valor !== 'string') {
    erros.push(`${NOME_URL}: tipo inesperado (esperava texto).`)
    return null
  }
  const texto = valor.trim()
  if (!texto) {
    erros.push(`${NOME_URL}: vazia.`)
    return null
  }

  let url
  try {
    url = new URL(texto)
  } catch {
    erros.push(`${NOME_URL}: URL invalida.`)
    return null
  }

  if (url.protocol !== 'https:') {
    erros.push(`${NOME_URL}: o protocolo deve ser HTTPS.`)
  }
  if (url.username || url.password) {
    erros.push(`${NOME_URL}: credenciais nao permitidas na URL.`)
  }
  if (url.search || url.hash) {
    erros.push(`${NOME_URL}: query string e fragmento nao permitidos.`)
  }
  if (url.pathname !== '' && url.pathname !== '/') {
    erros.push(`${NOME_URL}: informe apenas a raiz do projeto, sem caminho.`)
  }
  if (url.port) {
    erros.push(`${NOME_URL}: porta explicita nao permitida.`)
  }

  // hostname ja vem normalizado para minusculas pelo parser de URL.
  if (!RE_HOST_SUPABASE.test(url.hostname)) {
    erros.push(`${NOME_URL}: host inesperado (esperado <ref>.supabase.co).`)
    return null
  }
  return url.hostname.split('.')[0]
}

function validarChave(valor, erros) {
  if (valor === undefined || valor === null) {
    erros.push(`${NOME_CHAVE}: ausente.`)
    return
  }
  if (typeof valor !== 'string') {
    erros.push(`${NOME_CHAVE}: tipo inesperado (esperava texto).`)
    return
  }
  const chave = valor.trim()
  if (!chave) {
    erros.push(`${NOME_CHAVE}: vazia.`)
    return
  }

  if (chave.startsWith('sb_secret_')) {
    erros.push(`${NOME_CHAVE}: chave administrativa sb_secret_ nunca vai no frontend.`)
    return
  }
  if (chave.startsWith('sb_temp_')) {
    erros.push(`${NOME_CHAVE}: chave temporaria sb_temp_ nao e valida em producao.`)
    return
  }

  if (chave.startsWith('sb_publishable_')) {
    if (!RE_CHAVE_NOVA.test(chave)) {
      erros.push(`${NOME_CHAVE}: chave publica sb_publishable_ com formato invalido.`)
    }
    return
  }

  const partes = chave.split('.')
  if (partes.length !== 3 || !partes[2]) {
    erros.push(`${NOME_CHAVE}: formato de chave nao reconhecido como publico.`)
    return
  }
  const cabecalho = decodificarSegmento(partes[0])
  const payload = decodificarSegmento(partes[1])
  if (!cabecalho || !payload) {
    erros.push(`${NOME_CHAVE}: JWT legado com cabecalho ou payload invalido.`)
    return
  }
  if (cabecalho.typ !== 'JWT' || cabecalho.alg !== 'HS256') {
    erros.push(`${NOME_CHAVE}: cabecalho JWT inesperado (esperado typ=JWT e alg=HS256).`)
    return
  }
  if (payload.role !== 'anon') {
    erros.push(`${NOME_CHAVE}: JWT com role administrativo ou inesperado (somente anon).`)
  }
}

/**
 * Valida as variaveis obrigatorias de producao.
 * @param {NodeJS.ProcessEnv} ambiente
 * @returns {{ ok: boolean, erros: string[], projeto: string | null }}
 */
export function validarConfiguracao(ambiente = process.env) {
  const erros = []
  const projeto = validarUrl(ambiente.VITE_SUPABASE_URL, erros)
  validarChave(ambiente.VITE_SUPABASE_ANON_KEY, erros)
  return { ok: erros.length === 0, erros, projeto }
}

const caminho = (process.argv[1] || '').replace(/\\/g, '/')
if (caminho.endsWith('/scripts/validar-producao.js')) {
  const resultado = validarConfiguracao(process.env)
  console.log('== validacao de producao ==')
  if (resultado.ok) {
    console.log('   OK: URL HTTPS e chave publica compativeis (valores nao exibidos).')
  } else {
    console.error('   FALHA: configuracao de producao invalida:')
    for (const mensagem of resultado.erros) console.error(`     - ${mensagem}`)
    process.exitCode = 1
  }
}
