# Relatorio da FASE 15.22 - Verificacao do deployment e acesso ao aplicativo

**Data:** 20/11/2026
**Classificacao:** **REPROVADA**
**Objetivo:** confirmar se a alteracao da fonte do GitHub Pages resolveu a publicacao do ANPEREZ Condominios.

Fase **somente de leitura e diagnostico**. Nao houve commit, push, Re-run, alteracao de workflow, Supabase, secrets/variables, arquivos do site ou configuracoes. Nao foram usados tokens reais de autenticacao.

---

## 1. Configuracao remota do Pages

`gh api repos/andreperez27/anperez_condominios/pages`:

| Campo | Valor | Conformidade |
|---|---|---|
| `build_type` | **`legacy`** (antes era `workflow`) | **corrigido** — equivale a "Deploy from a branch" |
| `source.branch` | **`main`** | **corrigido** |
| `source.path` | **`/`** (root) | **corrigido** |
| `custom_404` | `true` | coerente com o `404.html` publicado |
| `status` | `null` | sem status de build informado |
| `html_url` | `https://andreperez27.github.io/anperez_condominios/` | correto |
| `public` / `https_enforced` | `true` / `true` | correto |

**Confirmado:** a fonte foi alterada para **Deploy from a branch → `main` / (root)** e o Pages esta habilitado.

---

## 2. Estado da publicacao

| Verificacao | Evidencia | Resultado |
|---|---|---|
| HEAD do repositorio publico | `refs/heads/main` = **`c951beb0905ae7c36020483d3af9b79a67bf4cd2`** | **commit esperado** |
| Commit publicado | `Publicar build 0b619ffd9d0ae8d45f5a8ac0e4c0a3d352cd769c` (da FASE 15.21) | **confirmado** |
| Environment `github-pages` | existe, mas `GET /deployments?environment=github-pages` nao retorna itens | sem deployments via API |
| `GET /pages/builds` | **`[]`** — nenhum build do Pages registrado | **sem build** |
| Erros de publicacao | nenhum erro reportado pela API; `status=null` | inconclusivo |

---

## 3. Testes HTTP

Requisicoes realizadas antes e apos esperas de 20 s (6 tentativas), 60 s adicionais e com cache-buster:

| URL | HTTP | Redirecionamento | Conteudo |
|---|---|---|---|
| `https://andreperez27.github.io/anperez_condominios/` | **404** | nenhum | pagina "Site not found · GitHub Pages" (9115 bytes) |
| `https://andreperez27.github.io/anperez_condominios/redefinir-senha` | **404** | nenhum | mesma pagina "Site not found" |
| `https://andreperez27.github.io/anperez_condominios/auth/callback` | **404** | nenhum | mesma pagina "Site not found" |
| `.../index.html`, `.../404.html`, `.../manifest.webmanifest` | **404** | nenhum | mesma pagina |
| `.../assets/index-DL9Bz245.js`, `.../assets/index-BWiF-LcS.css`, `favicon.svg`, `logo.png` | **404** | nenhum | mesma pagina |
| `.../?cb=<aleatorio>` | **404** | nenhum | descarta cache local/CDN como causa |

A mensagem mudou em relacao as fases anteriores: antes "There isn't a GitHub Pages site here."; agora **"Site not found · GitHub Pages"** com `<h1>404</h1>`. Isso indica que o Pages reconhece o repositorio, mas **ainda nao disponibilizou o build**.

**Controle:** `https://raw.githubusercontent.com/andreperez27/anperez_condominios/main/index.html` retorna **HTTP 200, 1183 bytes** — o artefato existe no repositorio.

Nao foram usados tokens ou links reais de autenticacao.

---

## 4. Integridade

| Item | Resultado |
|---|---|
| `index.html` servido corretamente | **nao** — 404 no Pages (presente e correto no repositorio via `raw`) |
| Assets CSS/JS carregam | **nao** — 404 no Pages |
| Caminho base `/anperez_condominios/` | **correto no artefato** (`raw` mostra `/anperez_condominios/assets/...`) |
| Erro de carregamento da aplicacao | nao chega a carregar — bloqueio anterior ao app |
| Arquivos privados publicados | **nenhum** — verificacao de `package.json`, `.git/config`, `docs/*.md` e `front/src/**` retorna 404; arvore do repo contem somente os 17 arquivos do `dist/` |

O artefato esta íntegro no repositorio; o problema e exclusivamente de **servimento pelo GitHub Pages**.

---

## 5. Diagnostico

A fonte do Pages foi corrigida (`legacy` / `main` / `/`), o commit esperado `c951beb...` esta no topo da branch, e o conteudo do `dist/` esta no repositorio. Contudo:

- `GET /pages/builds` retorna `[]` — **nenhum build do Pages foi executado**;
- `/pages/deployments?environment=github-pages` nao registra deployments;
- todas as URLs do site retornam 404 com a pagina padrao "Site not found";
- a espera acumulada foi de aproximadamente **3 minutos** (6 x 20 s + 60 s + consultas), sem mudanca.

A mudanca de `build_type=workflow` para `legacy` **nao disparou automaticamente** a geracao do site. Isso e consistente com o comportamento do GitHub Pages em repositorios que nunca tiveram um build: pode ser necessario um novo push na branch publicada (ou algum gatilho de reconfiguracao) para o Pages processar o conteudo. Qualquer acao corretiva exigiria autorizacao e **nao foi executada** nesta fase.

---

## 6. Correcao recomendada (NAO EXECUTADA)

1. Aguardar mais alguns minutos e repetir a consulta (o processamento do Pages pode ser assincrono e demorar mais que a janela desta fase).
2. Se persistir: fazer um novo commit/push no repositorio publico para disparar o build do Pages — somente com autorizacao expressa.
3. Como alternativa, verificar no painel GitHub: **Settings → Pages**, conferir "Deploy from a branch / main / (root)", salvar novamente e observar o build.
4. Apos o site responder 200, validar as tres rotas e executar os testes reais de autenticacao da FASE 15.14D.

---

## 7. Parecer final

**REPROVADA.**

A configuracao do Pages foi corretamente alterada para `Deploy from a branch → main / (root)` (`build_type=legacy`, `custom_404=true`) e o repositorio publico esta no commit esperado `c951beb...` com os 17 arquivos do `dist/` e nenhum arquivo privado. Porem, **o site continua fora do ar**: as tres URLs solicitadas e todos os assets retornam HTTP 404 com "Site not found", `GET /pages/builds` esta vazio e nenhum deployment foi registrado, mesmo apos cerca de 3 minutos de espera e teste com cache-buster. A alteracao da fonte, ate o momento, **nao resolveu** a publicacao.

**Nenhuma acao corretiva foi executada. Aguardo autorizacao expressa.**
