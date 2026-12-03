# Relatorio da FASE 15.21 - Inicializacao controlada do repositorio publico e nova publicacao

**Data:** 20/11/2026
**Classificacao:** **APROVADA COM RESSALVAS**
**Objetivo:** criar o commit inicial `.nojekyll` no repositorio publico e reexecutar o workflow existente para publicar o `dist/`.

Autorizacao executada: commit inicial `.nojekyll` no repositorio publico e reexecucao controlada do run `44819355967`. **Nao** foram alterados codigo, workflow, Supabase, secrets, variables ou configuracoes do Pages. Nenhum token foi exibido.

---

## 1. Verificacao inicial

| Condicao | Evidencia | Resultado |
|---|---|---|
| Repo publico sem branch `main` | `/git/ref/heads/main`, `/commits` e `/git/trees/main` retornam **HTTP 409 — "Git Repository is empty."** | **confirmado** |
| Ausencia de commits anteriores | `size=0`, `pushed_at=2026-11-19T19:28:31Z` | **confirmado** |
| Workflow Dev em `0b619ffd` | `git ls-remote origin HEAD refs/heads/main` = `0b619ffd9d0ae8d45f5a8ac0e4c0a3d352cd769c` | **confirmado** |
| Ultima tentativa falhou so no checkout | run attempt 2: steps 1-8 sucesso, step 9 (`Baixar repositorio publico`) failure, 10-11 pulados | **confirmado** |
| `front/dist/` valido | 17 arquivos; `index.html` e `404.html` com SHA-256 identico `DD844759...`; `.nojekyll`, `assets/`, `favicon.svg`, `manifest.webmanifest` presentes | **confirmado** |
| Autenticacao disponivel | `gh auth status`: conta `andreperez27`, escopo `repo` — sem exibir tokens | **confirmado** |

---

## 2. Inicializacao autorizada

A Git Data API rejeitou a criacao de blobs em repositorio vazio (`HTTP 409 — Git Repository is empty`). Foi entao usado o endpoint de criacao de arquivo (`PUT /repos/.../contents/.nojekyll`), com a credencial ja disponivel do `gh`, sem exibir tokens.

| Item | Valor |
|---|---|
| Commit inicial | **`73c4f7e5b3cba562bf3e81400281f326e8f53f82`** |
| Mensagem | `chore: initialize public site with .nojekyll` |
| Branch criada | `refs/heads/main` → `73c4f7e...` |
| Unico arquivo | `.nojekyll` (blob vazio, 0 bytes) |

**Nao foram adicionados** README, codigo-fonte, documentacao, arquivos de configuracao, dados do condominio, secrets ou credenciais.

---

## 3. Verificacao do destino antes da publicacao

| Verificacao | Evidencia | Resultado |
|---|---|---|
| Branch `main` existente | `refs/heads/main` = `73c4f7e...` | **confirmado** |
| Commit inicial registrado | `/commits` → 1 commit, mensagem correta | **confirmado** |
| Unico arquivo versionado | arvore recursiva: somente `.nojekyll` | **confirmado** |
| Sem outros arquivos | `/contents/` → `[{"name":".nojekyll","type":"file","size":0}]` | **confirmado** |

---

## 4. Nova publicacao

- Comando: `POST /repos/andreperez27/anperez_condominios_dev/actions/runs/44819355967/rerun` — `EXIT=0`.
- Mesmo run ID **`44819355967`**, **run_attempt=3** — nenhum commit novo no Dev.
- Job `136583416570`, **todas as etapas concluidas com `success`**:

| # | Etapa | Resultado |
|---|---|---|
| 1 | Set up job | sucesso |
| 2 | Baixar codigo-fonte | sucesso |
| 3 | Preparar Node 24 | sucesso |
| 4 | Instalar dependencias | sucesso |
| 5 | `check:ambiente` | sucesso |
| 6 | `check:segredos` | sucesso |
| 7 | `check:producao` | sucesso |
| 8 | Build de producao | sucesso |
| 9 | Verificar artefato | sucesso (`OK: artefato validado`) |
| 10 | Baixar repositorio publico | sucesso |
| 11 | Substituir conteudo somente pelo dist/ | sucesso |
| 12 | Publicar | sucesso — `[main c951beb] Publicar build 0b619ffd...` |

| Item | Valor |
|---|---|
| Commit publicado | **`c951beb0905ae7c36020483d3af9b79a67bf4cd2`** |
| Mensagem | `Publicar build 0b619ffd9d0ae8d45f5a8ac0e4c0a3d352cd769c` |
| HEAD Dev | `0b619ffd...` (inalterado) |

---

## 5. Validacao do conteudo publicado

| Verificacao | Evidencia | Resultado |
|---|---|---|
| `index.html` | presente | **confirmado** |
| `404.html` | presente; **byte a byte identico** ao `index.html` publicado (1183 bytes, SHA-256 `1534808B...F2` em ambos) | **confirmado** |
| `.nojekyll` | presente | **confirmado** |
| `assets/` | 12 arquivos (11 `.js` + 1 `.css`) | **confirmado** |
| Demais arquivos | `favicon.svg`, `logo.png`, `manifest.webmanifest` | **confirmado** |
| Total | 17 arquivos — exatamente o esperado do `dist/` | **confirmado** |
| Ausencia de arquivos privados | nenhum `.md`, `.sql`, `.env`, `.key`, `.pem`, planilha, PDF, CSV ou teste na arvore | **confirmado** |
| Prefixo correto | `index.html` e `404.html` referenciam `/anperez_condominios/assets/...` | **confirmado** |

**Nota sobre os hashes dos chunks:** os nomes dos assets publicados (ex.: `index-DL9Bz245.js`) diferem dos do `dist/` local (ex.: `index-DMAxoLVX.js`). Isso e esperado: o build do CI embute as variaveis reais de producao, enquanto o build local foi feito sem elas. O artefato publicado e o gerado pelo proprio workflow — e o correto.

---

## 6. Teste HTTP

| URL | HTTP | Redirecionamento | Observacao |
|---|---|---|---|
| `https://andreperez27.github.io/anperez_condominios/` | **404** | nenhum | apos publicacao e 25 s de espera |
| `https://andreperez27.github.io/anperez_condominios/redefinir-senha` | **404** | nenhum | idem |

O conteudo esta correto no repositorio (`raw.githubusercontent.com` serve o `index.html` com o prefixo certo), mas o **GitHub Pages nao esta servindo**.

### 6.1 Causa do 404 persistente

`gh api repos/andreperez27/anperez_condominios/pages` retorna:

```text
build_type: "workflow"
source: { branch: "main", path: "/" }
status: null
```

E `GET /repos/.../deployments?environment=github-pages` retorna **0 deployments**.

Ou seja: o Pages esta configurado para publicar via **GitHub Actions** (`build_type=workflow`), que exige um deployment com o artifact `github-pages`. O workflow atual faz **push Git** para a branch `main` — ele nao gera deployment do Pages. Por isso a branch publicada nao e servida. Este e um ponto de configuracao do GitHub Pages, **fora da autorizacao desta fase**, e nao foi alterado.

---

## 7. Ressalvas

1. Site ainda fora do ar (HTTP 404) apos a publicacao bem-sucedida no repositorio — causa: Pages em modo `workflow` sem deployments.
2. A correcao exigiria trocar a fonte do Pages para **Deploy from a branch → `main` / (root)**, ou adaptar o workflow para usar `actions/deploy-pages`. Nao foi feito.
3. Os nomes dos chunks diferem do `dist/` local porque o build do CI usa as variaveis reais (comportamento esperado).
4. O comentario do workflow sobre PD-05 segue desatualizado; `npm test`/`lint` continuam fora dos gates — preexistentes.
5. Entregas desta fase e das fases 15.18-15.20 permanecem como alteracoes locais nao commitadas.

---

## 8. Parecer final

**APROVADA COM RESSALVAS.**

As acoes autorizadas foram concluidas com exito: o repositorio publico foi inicializado com um unico commit contendo somente `.nojekyll` (`73c4f7e...`), o run `44819355967` foi reexecutado (attempt 3) com **todas as etapas aprovadas**, e o build foi publicado em `c951beb...` com os 17 arquivos esperados e nenhum arquivo privado. A ressalva e bloqueante para o objetivo final: o GitHub Pages esta em modo `workflow` e nao gerou nenhum deployment, entao as URLs continuam retornando HTTP 404. A correcao dessa configuracao nao foi autorizada nesta fase e nao foi executada.

**Aguardando autorizacao expressa. Nenhuma correcao adicional foi executada.**
