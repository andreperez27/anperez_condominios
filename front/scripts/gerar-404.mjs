/* ============================================================================
   GERA O 404.HTML DO GITHUB PAGES (Fase 1.4, F6)
   ----------------------------------------------------------------------------
   O GitHub Pages serve o `404.html` do site para QUALQUER rota que nao
   corresponda a um arquivo estatico. Como o app e uma SPA (React +
   BrowserRouter com basename `/Anperez_condominios` em producao), servir o
   app nessa situacao e EXATAMENTE o que queremos:

     /Anperez_condominios/controle/conciliacao   (recarga de rota profunda)
          |
          |  GitHub Pages devolve o 404.html (HTTP 404) — MAS com o nosso app
          v
          |  o app sobe, o Router (basename = /Anperez_condominios) resolve
             a rota e renderiza a tela certa

   Por isso o `404.html` e uma COPIA do `dist/index.html` — nada de script
   de redirecionamento. Requisitos para funcionar (todos atendidos):

     - assets em caminho ABSOLUTO (o Vite emite /<repo>/assets/... em
       producao) — resolvem a partir de qualquer URL;
     - favicon/manifest com %BASE_URL% (relativo localmente, absoluto em
       producao) — resolvem a partir de qualquer URL;
     - o router com basename — o caminho profundo e a rota.
   ========================================================================== */

import { copyFileSync, existsSync, readFileSync, statSync } from 'node:fs'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'

export function gerar404(dirDist) {
  const raizDist = dirDist || fileURLToPath(new URL('../dist', import.meta.url))
  const origem = join(raizDist, 'index.html')
  const destino = join(raizDist, '404.html')

  if (!existsSync(origem)) {
    throw new Error(`404: ${origem} nao existe — rode o build antes`)
  }
  const html = readFileSync(origem, 'utf-8')

  // A SPA exige que a marca do fallback esteja presente (para detectar
  // quebras no futuro, inclusive em revisao de codigo).
  if (!html.includes('id="root"')) {
    throw new Error('404: dist/index.html sem <div id="root"> — o fallback nao funcionaria')
  }

  copyFileSync(origem, destino)
  const bytes = statSync(destino).size
  console.log(`404: dist/404.html gerado (${bytes} bytes, copia do index.html)`)
  return destino
}

// Execucao direta (node scripts/gerar-404.mjs) — usado pelo plugin do Vite
if (process.argv[1] && process.argv[1].endsWith('gerar-404.mjs')) {
  try {
    gerar404()
  } catch (erro) {
    console.error(String(erro.message || erro))
    process.exit(1)
  }
}
