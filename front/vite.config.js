import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import { gerar404 } from './scripts/gerar-404.mjs'

// O app e ESTATICO e publicado em um SUBDIRETORIO (GitHub Pages publica em
// /<repo>/). O `base` precisa bater com o caminho de publicacao — e o
// `basename` do React Router precisa bater com o mesmo valor.
//
// A separacao entre local e producao fica no proprio config:
//   • local  -> base '/' e o app fala com o Supabase LOCAL (127.0.0.1)
//   • producao -> base '/Anperez_condominios/' (o nome do repositorio)
//
// O prefixo VITE_ e embutido no bundle: ele NUNCA carrega segredo.
const REPO = 'Anperez_condominios'
const base = process.env.NODE_ENV === 'production' ? `/${REPO}/` : '/'

// Fallback de rota do GitHub Pages: o `404.html` servido pelo Pages em
// qualquer deep link contem o app inteiro — a SPA resolve a rota.
function gerar404Plugin() {
  return {
    name: 'anperez-gerar-404',
    apply: 'build',
    closeBundle() {
      gerar404()
    },
  }
}

export default defineConfig({
  base,
  plugins: [react(), gerar404Plugin()],
  server: {
    host: true,
    port: 3000,
  },
  preview: {
    port: 3000,
  },
  build: {
    outDir: 'dist',
    sourcemap: false,
    // Divisao de codigo: o `supabase-js` (o cliente HTTP + o realtime) vai
    // para o proprio chunk e nao pesa no chunk principal. As telas entram
    // por `React.lazy` (uma rota = um chunk).
    rollupOptions: {
      output: {
        manualChunks(id) {
          if (id.includes('node_modules/@supabase')) return 'supabase'
          if (id.includes('node_modules/react') || id.includes('node_modules/scheduler')) {
            return 'react'
          }
          return undefined
        },
      },
    },
  },
  // O vitest (vite 7) transforma JSX com esbuild: sem o runtime automatico,
  // o `React` teria de ser importado em cada arquivo. No build de producao
  // quem transforma e' o oxc (que ja usa o runtime automatico), e a opcao
  // abaixo so atrapalharia com um aviso.
  ...(process.env.VITEST ? { esbuild: { jsx: 'automatic' } } : {}),
  test: {
    environment: 'jsdom',
    globals: true,
    setupFiles: ['./tests/setup.js'],
    include: ['tests/**/*.test.{js,jsx,ts,tsx}'],
  },
})
