# Relatorio da FASE 15.24 - Acionamento manual do GitHub Pages

**Data:** 20/11/2026
**Classificacao:** **APROVADA COM RESSALVAS**
**Objetivo:** solicitar uma unica compilacao manual do GitHub Pages de `andreperez27/anperez_condominios` e validar o resultado.

**Autorizacao:** expressa do usuario, limitada a um unico `POST /pages/builds`, acompanhamento e validacao HTTP. **Nao** foram executados commits, push, Re-run, alteracao de workflow, secrets/variables, Supabase, configuracoes do Pages, conteudo do repositorio publico nem builds adicionais. Nenhum token, secret ou valor sensivel foi exibido.

---

## 1. Verificacao imediatamente anterior

| Condicao | Evidencia | Resultado |
|---|---|---|
| Pages `legacy` / `main` / `/` | `GET /pages` → `build_type=legacy`, `source={branch: main, path: /}` | **confirmado** |
| HEAD em `c951beb...` | `GET /git/ref/heads/main` = `c951beb0905ae7c36020483d3af9b79a67bf4cd2` | **confirmado** |
| Compilacoes existentes | `GET /pages/builds` → `[]` | **nenhuma** |
| Ultima compilacao | `GET /pages/builds/latest` → HTTP 404 | **nunca houve** |
| Build em andamento | nenhum | **nao havia** |

Como nao existia compilacao em andamento, a solicitacao autorizada foi enviada.

---

## 2. Solicitacao autorizada

Comando executado **uma unica vez**, exatamente como autorizado:

```text
gh api -X POST repos/andreperez27/anperez_condominios/pages/builds --jq '{status:.status,url:.url}'
```

| Item | Valor |
|---|---|
| Horario local | **2026-11-20T18:56:04-03:00** (21:56:04Z) |
| Codigo HTTP | **201 Created** (documentado; `gh` retornou `EXIT=0`, sem erro) |
| Status retornado | **`queued`** |
| URL da compilacao | `https://api.github.com/repositories/1464574568/pages/builds/latest` |
| Credencial | `gho_...` ja disponivel no GitHub CLI (escopo `repo`) — valor nao exibido |

---

## 3. Acompanhamento

Consultas a cada ~20 s, sem repetir o POST:

| Iteracao | Status | Commit | Erro | Atualizado |
|---|---|---|---|---|
| 1 | `building` | `c951beb...` | nenhum | 2026-11-20T21:55:15Z |
| 2 | **`built`** | `c951beb...` | nenhum | 2026-11-20T21:55:41Z |

| Item | Valor |
|---|---|
| Status final | **`built`** |
| Commit compilado | **`c951beb0905ae7c36020483d3af9b79a67bf4cd2`** — exatamente o esperado |
| Duracao | **26209 ms** (~26 s) |
| `error.message` | `null` |
| `GET /pages` apos | `status=built`, `build_type=legacy` |

---

## 4. Validacao HTTP

### 4.1 Rotas solicitadas

| URL | HTTP | Redirecionamento | Conteudo |
|---|---|---|---|
| `https://andreperez27.github.io/anperez_condominios/` | **200** | nenhum | `index.html` do app (1183 bytes) |
| `https://andreperez27.github.io/anperez_condominios/redefinir-senha` | **404** | nenhum | mesmo HTML do app (1183 bytes) |
| `https://andreperez27.github.io/anperez_condominios/auth/callback` | **404** | nenhum | mesmo HTML do app (1183 bytes) |

As rotas profundas retornam HTTP 404 porque o GitHub Pages responde com esse status para caminhos sem arquivo fisico, **entregando o `404.html`** (copia do `index.html`). Foi confirmado por SHA-256 que os tres conteudos sao **byte a byte identicos** (`1534808B19C559DBE3814EDB1A6A103788FE0C5B4AEFE5C2B485C6EC0D1239F2`), com `<title>ANPEREZ Condominios</title>` e o bundle `/anperez_condominios/assets/index-DL9Bz245.js`. Ou seja, o **SPA e servido e o React Router resolve a rota no cliente** — comportamento esperado e documentado desde a FASE 15.14A.

### 4.2 Arquivos de apoio

| Recurso | HTTP | Tamanho |
|---|---|---|
| `index.html` | 200 | 1183 |
| `404.html` | 200 | 1183 |
| `manifest.webmanifest` | 200 | 434 |
| `favicon.svg` | 200 | 266 |
| `logo.png` | 200 | 1 678 452 |

### 4.3 Recursos referenciados pelo HTML

Todos os 8 recursos extraidos do HTML publicado carregaram com **HTTP 200**:

```text
/anperez_condominios/assets/index-BWiF-LcS.css        -> 200  24710
/anperez_condominios/assets/index-DL9Bz245.js         -> 200  33035
/anperez_condominios/assets/react-D3be_aLq.js         -> 200 257080
/anperez_condominios/assets/rolldown-runtime-XKyaHtl9.js -> 200 726
/anperez_condominios/assets/supabaseClient-DeUkeQRe.js -> 200 427
/anperez_condominios/assets/supabase-D_8df79H.js      -> 200 216000
/anperez_condominios/favicon.svg                      -> 200 266
/anperez_condominios/manifest.webmanifest             -> 200 434
```

A base `/anperez_condominios/` esta correta em todas as referencias. Nao ha erro de carregamento.

### 4.4 Ausencia de arquivos privados

| Caminho | HTTP |
|---|---|
| `/anperez_condominios/package.json` | 404 |
| `/anperez_condominios/.git/config` | 404 |
| `/anperez_condominios/docs/RELATORIO_FASE15_24_ACIONAMENTO_PAGES.md` | 404 |
| `/anperez_condominios/front/src/lib/authUrls.js` | 404 |

Nenhum arquivo privado, codigo-fonte, documento, `.env` ou segredo foi publicado.

**Atencao:** HTTP 200 nas rotas de autenticacao confirmaria apenas que o frontend esta sendo servido. **Nao** valida login, recuperacao, convite ou redefinicao de senha — esses fluxos dependem das configuracoes manuais do Supabase da FASE 15.14D e de testes reais.

---

## 5. Riscos e ressalvas

1. **HTTP 404 nas rotas profundas** — esperado no Pages, mas alguns clientes de e-mail podem exibir aviso sobre link com status 404.
2. **Fluxos reais de autenticacao nao testados** — dependem das Redirect URLs e dos templates `{{ .TokenHash }}` pendentes no painel do Supabase (FASE 15.14D).
3. **Workflow sem gates de `npm test`/`lint`** — situacao preexistente, nao alterada.
4. **Comentario desatualizado no workflow** sobre PD-05 — cosmético.
5. **Entregas das fases 15.18 a 15.24** seguem como alteracoes locais nao commitadas no repositorio Dev.

---

## 6. Parecer final

**APROVADA COM RESSALVAS.**

O build manual foi solicitado **uma unica vez**, com HTTP 201 e status inicial `queued`, e concluiu em **~26 s** com status **`built`** no commit esperado `c951beb...`, sem erros. O site raiz responde **HTTP 200**, os 8 recursos referenciados carregam com 200, a base `/anperez_condominios/` esta correta e nenhum arquivo privado foi publicado. As rotas `/redefinir-senha` e `/auth/callback` retornam 404, porem servem o mesmo HTML do SPA (hash identico ao `index.html`) — comportamento esperado do fallback do GitHub Pages, que nao impede o funcionamento do aplicativo.

Pendencias: testes reais de autenticacao e configuracoes manuais do Supabase (FASE 15.14D), alem das ressalvas preexistentes do workflow.

**Nenhuma correcao adicional foi executada. Aguardo nova orientacao.**
