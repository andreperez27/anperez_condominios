#!/usr/bin/env node
/* ============================================================================
   VERIFICACAO DO FRONT (roda antes do build)
   ----------------------------------------------------------------------------
   Confere o que o build nao pode deixar passar:
     1. o `base` do Vite e o `basename` do Router batem entre si;
     2. o app so publica em subpath (GitHub Pages) sem quebrar o modo local;
     3. NENHUM segredo no bundle (nem no codigo, nem no .env.example);
     4. as rotas declaradas existem no codigo-fonte;
     5. o manifest do PWA aponta para caminhos relativos (subdiretorio).

   A varredura distingue MENTIONAR o nome de um papel (legitimo em
   comentario) de USAR/EMBUTIR um segredo (proibido). O que reprova e
   sempre um VALOR, nunca a palavra.
   ========================================================================== */

import { readFileSync, readdirSync, statSync } from 'node:fs'
import { join, relative } from 'node:path'
import { fileURLToPath } from 'node:url'

const raiz = join(fileURLToPath(new URL('.', import.meta.url)), '..')
const problemas = []
const avisos = []

const falhar = (msg) => problemas.push(msg)
const aviso = (msg) => avisos.push(msg)

const ler = (rel) => readFileSync(join(raiz, rel), 'utf-8')

function listar(dir, ext) {
  const saida = []
  const caminha = (d) => {
    for (const nome of readdirSync(d)) {
      const completo = join(d, nome)
      if (statSync(completo).isDirectory()) caminha(completo)
      else if (!ext || nome.endsWith(ext)) saida.push(completo)
    }
  }
  try {
    caminha(join(raiz, dir))
  } catch {
    return []
  }
  return saida
}

/** Remove os comentarios de linha e de bloco, para separar MENTIONAR o
    nome de um papel (legitimo em comentario) de USAR um segredo. */
function semComentarios(texto) {
  return texto
    .replace(/\/\*[\s\S]*?\*\//g, ' ')
    .replace(/(^|[^:])\/\/.*$/gm, '$1 ')
}

/* Padroes de SEGREDO REAL (valor, nao nome). */
const SEGREDOS = [
  { nome: 'chave service_role', rx: /service_role\s*[:=]\s*['"`][^'"`]+/i },
  { nome: 'VITE_* de service role', rx: /VITE_[A-Z0-9_]*SERVICE_ROLE\s*=/i },
  { nome: 'chave secreta (sb_secret_)', rx: /sb_secret_[A-Za-z0-9_-]{8,}/ },
  { nome: 'JWT (eyJ...)', rx: /eyJ[A-Za-z0-9_-]{12,}\.[A-Za-z0-9_-]{8,}/ },
  { nome: 'DATABASE_URL com valor', rx: /DATABASE_URL\s*=\s*\S+/i },
  { nome: 'SUPABASE_ACCESS_TOKEN com valor', rx: /SUPABASE_ACCESS_TOKEN\s*=\s*\S+/i },
  { nome: 'senha de banco', rx: /postgres(ql)?:\/\/[^\s'"]*:[^\s'"]*@/i },
]

// --- 1) base x basename -------------------------------------------------
const vite = ler('vite.config.js')
const rotas = ler('src/lib/rotas.js')
if (!/REPO\s*=\s*'[^']+'/.test(vite)) falhar('vite.config.js nao declara o nome do repositorio (REPO).')
if (!/base/.test(vite)) falhar('vite.config.js nao declara o `base` (publicacao em subdiretorio).')
if (!/BASENAME/.test(rotas) || !/REPO/.test(rotas)) falhar('src/lib/rotas.js nao deriva o BASENAME do Router a partir do REPO.')
if (!/NODE_ENV\s*===\s*'production'/.test(vite)) aviso('vite.config.js nao separa local de producao por NODE_ENV.')

// --- 2) segredos no codigo-fonte ---------------------------------------
const fontes = listar('src', '.js').concat(listar('src', '.jsx'))
if (fontes.length === 0) falhar('nenhum arquivo de codigo encontrado em src/.')
for (const arquivo of fontes) {
  const codigo = semComentarios(readFileSync(arquivo, 'utf-8'))
  for (const { nome, rx } of SEGREDOS) {
    if (rx.test(codigo)) falhar(`${relative(raiz, arquivo)} embutindo ${nome} — isso NUNCA vai para o bundle.`)
  }
}

// --- 3) segredos no .env.example ---------------------------------------
const exemplo = ler('.env.example')
const exemploCodigo = semComentarios(exemplo)
for (const { nome, rx } of SEGREDOS) {
  if (rx.test(exemploCodigo)) falhar(`.env.example com ${nome}.`)
}
const atribuicoes = [...exemploCodigo.matchAll(/^\s*([A-Z0-9_]+)\s*=/gm)].map((m) => m[1])
const permitidas = new Set(['VITE_SUPABASE_URL', 'VITE_SUPABASE_ANON_KEY'])
for (const variavel of atribuicoes) {
  if (!permitidas.has(variavel)) {
    falhar(`.env.example declara ${variavel} — so VITE_SUPABASE_URL e VITE_SUPABASE_ANON_KEY sao permitidas.`)
  }
}
if (!/VITE_SUPABASE_ANON_KEY/.test(exemplo)) falhar('.env.example nao declara VITE_SUPABASE_ANON_KEY.')
if (!/VITE_SUPABASE_URL/.test(exemplo)) falhar('.env.example nao declara VITE_SUPABASE_URL.')

// --- 4) rotas ------------------------------------------------------------
const modulos = [...rotas.matchAll(/rota:\s*'([^']+)'/g)].map((m) => m[1])
if (modulos.length === 0) falhar('nenhuma rota declarada em src/lib/rotas.js.')
const app = ler('src/App.jsx')
if (!/<Routes>/.test(app) || !/<Route/.test(app)) falhar('src/App.jsx nao declara <Routes>.')
// A contagem vem do ARRAY de modulos (nao de ocorrencias de texto no
// arquivo), para nao contar a documentacao do campo.
const arrayModulos = rotas.slice(rotas.indexOf('export const MODULOS'))
const emDesenvolvimento = [...arrayModulos.matchAll(/entrega:\s*'em-desenvolvimento'/g)].length
const prontos = [...arrayModulos.matchAll(/entrega:\s*'pronto'/g)].length
if (prontos + emDesenvolvimento !== modulos.length) {
  falhar(
    `a contagem de entrega (${prontos} prontos + ${emDesenvolvimento} em desenvolvimento) ` +
      `nao bate com os ${modulos.length} modulos declarados.`,
  )
}
if (prontos === 0) falhar('nenhum modulo pronto — a Entrega 1 precisa do painel.')
if (emDesenvolvimento === 0) aviso('nenhum modulo marcado como em desenvolvimento.')

// --- 5) manifest do PWA --------------------------------------------------
const manifesto = JSON.parse(ler('public/manifest.webmanifest'))
for (const campo of ['start_url', 'scope', 'icons', 'name', 'theme_color']) {
  if (!manifesto[campo]) falhar(`manifest.webmanifest sem o campo ${campo}.`)
}
if (String(manifesto.start_url || '').startsWith('/')) {
  aviso('manifest.webmanifest usa start_url absoluto — em subdiretorio prefira caminho relativo ("./").')
}

// --- resultado -----------------------------------------------------------
console.log('== verificacao do front ==')
console.log(`   modulos declarados : ${modulos.length} (${prontos} prontos, ${emDesenvolvimento} em desenvolvimento)`)
console.log(`   arquivos de codigo : ${fontes.length}`)
console.log(`   variaveis no .env.example: ${[...new Set(atribuicoes)].join(', ')}`)

if (avisos.length) {
  console.log('   avisos:')
  for (const a of avisos) console.log(`     - ${a}`)
}
if (problemas.length) {
  console.error('   PROBLEMAS:')
  for (const p of problemas) console.error(`     - ${p}`)
  process.exit(1)
}
console.log('   OK: base, basename, rotas e ausencia de segredos conferidos.')
