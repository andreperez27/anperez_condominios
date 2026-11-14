import { describe, it, expect, beforeEach, afterEach } from 'vitest'
import { mkdtempSync, writeFileSync, readFileSync, rmSync, existsSync } from 'node:fs'
import { join } from 'node:path'
import { tmpdir } from 'node:os'
import { gerar404 } from '../scripts/gerar-404.mjs'

const INDEX_HTML = `<!doctype html>
<html lang="pt-BR">
  <head>
    <meta charset="UTF-8" />
    <link rel="icon" type="image/svg+xml" href="/Anperez_condominios/favicon.svg" />
    <link rel="manifest" href="/Anperez_condominios/manifest.webmanifest" />
    <title>ANPEREZ Condominios</title>
  </head>
  <body>
    <div id="root"></div>
    <script type="module" src="/Anperez_condominios/assets/index-abc.js"></script>
  </body>
</html>`

describe('gerar404 (fallback do GitHub Pages)', () => {
  let tmp

  beforeEach(() => {
    tmp = mkdtempSync(join(tmpdir(), 'dist-404-'))
    writeFileSync(join(tmp, 'index.html'), INDEX_HTML, 'utf-8')
  })

  afterEach(() => {
    rmSync(tmp, { recursive: true, force: true })
  })

  it('gera o 404.html como copia do index.html', () => {
    const destino = gerar404(tmp)
    expect(existsSync(destino)).toBe(true)
    expect(readFileSync(destino, 'utf-8')).toBe(INDEX_HTML)
  })

  it('o fallback contem o que a SPA precisa (root + assets absolutos)', () => {
    gerar404(tmp)
    const html = readFileSync(join(tmp, '404.html'), 'utf-8')
    expect(html).toContain('id="root"')
    expect(html).toContain('/Anperez_condominios/favicon.svg')
    expect(html).toContain('/Anperez_condominios/manifest.webmanifest')
    expect(html).toContain('/Anperez_condominios/assets/')
  })

  it('o index.html de producao usa referencias ABSOLUTAS (nao ./ relativas)', () => {
    expect(INDEX_HTML).not.toContain('./favicon.svg')
    expect(INDEX_HTML).not.toContain('./manifest.webmanifest')
  })

  it('falha explicitamente quando o index.html nao existe', () => {
    rmSync(join(tmp, 'index.html'))
    expect(() => gerar404(tmp)).toThrow(/nao existe/)
  })

  it('falha quando o index.html nao tem <div id="root">', () => {
    writeFileSync(join(tmp, 'index.html'), '<html><body></body></html>', 'utf-8')
    expect(() => gerar404(tmp)).toThrow(/id="root"/)
  })
})
