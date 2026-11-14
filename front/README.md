# ANPEREZ Condominios — interface (Entrega 1)

Fase 1.3C: fundacao visual. App **estatico** (React + Vite), publicado em
subdiretorio (GitHub Pages) e sem backend proprio — toda logica privileged
fica em RPC/Edge Function do Supabase.

## Rodar local

**Atalho (Windows):** execute `iniciar-local.bat` na raiz do repositorio. Ele
sobe o Supabase local (Docker), espera a API responder, instala as
dependencias se faltarem e abre o Vite em http://127.0.0.1:3000. **Nao apaga
dado nenhum** (nao roda `db reset`).

```bash
cd front
npm install
cp .env.example .env.local     # preencha VITE_SUPABASE_URL e VITE_SUPABASE_ANON_KEY
npm run dev                     # http://127.0.0.1:3000
```

O `anon key` e **publica** (fica no bundle). A `service_role` **nunca** vai para
o navegador — `npm run check:segredos` reprova a build se isso acontecer.

## Verificacoes

| Comando | O que faz |
|---|---|
| `npm run build` | verifica ambiente (`check:ambiente`) + build de producao |
| `npm run lint` | ESLint (react-hooks) |
| `npm test` | Vitest (formato, periodos, rotas, estados da interface) |
| `npm run check:ambiente` | base/basename, rotas, ausencia de segredos, manifest |
| `npm run check:segredos` | so a varredura de segredos |

## Estrutura

```
src/
  App.jsx                 rotas
  components/ui/          primitivos (sem regra de negocio)
  components/layout/      layout, menu, cabecalho
  features/painel/        painel (regra do modulo)
  hooks/                  um hook por leitura
  lib/                    api, formato, periodos, graficos (SVG proprio), rotas
  context/                sessao + condominio ativo
  pages/                  telas
  styles/                 tokens (identidade) + componentes
```

## Identidade

Derivada da logo do repositorio: azul-marinho `#001030`, azul profundo
`#002460` e **dourado `#F0CC54`** como acento (foco, item ativo, valor
destacado). O dourado nunca e cor dominante de superficie.

Regras que a interface respeita:

- dinheiro sempre em `tabular-nums` e a direita; valor inexistente e `—`
  (nunca `R$ 0,00`);
- celula suprimida pelo limiar mostra "dado suprimido pelo limiar de
  privacidade";
- dado importado e ainda nao conciliado aparece como **provisorio** (borda
  tracejada dourada + etiqueta);
- modulo sem implementacao aparece como "em desenvolvimento" — a interface
  **nao simula** funcionalidade inexistente.
