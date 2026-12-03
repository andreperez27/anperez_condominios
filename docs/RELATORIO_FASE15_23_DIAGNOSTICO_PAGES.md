# Relatorio da FASE 15.23 - Diagnostico do acionamento do GitHub Pages

**Data:** 20/11/2026
**Classificacao:** **APROVADA** — causa identificada e procedimento seguro preparado.
**Objetivo:** identificar por que o GitHub Pages nao iniciou a compilacao da branch `main` do repositorio publico.

Fase **somente de leitura**. Nao foi executado o `POST /pages/builds`, nao houve commit, push, Re-run, alteracao de workflow, secrets, variables, Supabase, conteudo do repositorio publico, nem desativacao/reativacao do Pages. Nenhum token, valor de secret ou informacao sensivel foi exibido.

---

## 1. Auditoria

### 1.1 Credencial usada pelo workflow

Evidencia direta do `.github/workflows/publicar.yml` (somente nomes, sem valores):

| Linha | Conteudo | Interpretacao |
|---|---|---|
| 21-24 | `permissions: contents: read` + comentario "o GITHUB_TOKEN so le" | `GITHUB_TOKEN` **nao** foi usado para gravar no destino |
| 113 | `repository: andreperez27/anperez_condominios` | checkout cross-repository |
| 114 | `token: ${{ secrets.PAGES_DEPLOY_TOKEN }}` | **credencial de escrita: PAT configurado como Secret** |

O `PAGES_DEPLOY_TOKEN` e, conforme a decisao registrada nas FASES 15.9 e 15.12, um **Fine-grained PAT** com resource owner `andreperez27`, acesso somente ao repositorio publico e permissao **Contents: Read and write** (Metadata: Read, implicita). O token OAuth `gho_...` da CLI `gh` **nao** deve ser reutilizado como token de deploy.

**Conclusao:** a gravacao no repositorio publico foi feita com o **PAT fino** (`PAGES_DEPLOY_TOKEN`), nao com o `GITHUB_TOKEN`. A identificacao do tipo e documental — o valor do secret nao foi lido.

### 1.2 Autor e committer do commit `c951beb`

| Campo | Valor |
|---|---|
| SHA | `c951beb0905ae7c36020483d3af9b79a67bf4cd2` |
| Mensagem | `Publicar build 0b619ffd9d0ae8d45f5a8ac0e4c0a3d352cd769c` |
| Autor | `github-actions[bot]` `<41898282+github-actions[bot]@users.noreply.github.com>` |
| Committer | `github-actions[bot]` `<41898282+github-actions[bot]@users.noreply.github.com>` |
| Login do autor | `github-actions[bot]` |
| Data | 2026-11-20T21:34:54Z |
| Arquivos | 16 |
| Commit inicial anterior | `73c4f7e...` — autor `andreperez27` `<andre.270378@gmail.com>` |

O autor/committer bot e esperado: o workflow configura explicitamente `user.name='github-actions[bot]'` e `user.email='41898282+github-actions[bot]@users.noreply.github.com'` antes do `git commit`. O push em si autentica com o PAT fino.

### 1.3 Permissao administrativa e e-mail verificado

- `GET /repos/andreperez27/anperez_condominios/collaborators/andreperez27/permission` → **`permission: admin`**, `role_name: admin`, `site_admin: false`. O usuario tem permissao administrativa no repositorio publico.
- `GET /user/emails` → **HTTP 404**: "This API operation needs the `user` scope". A credencial `gho_...` disponivel nao possui esse escopo, entao **nao foi possivel confirmar se o e-mail esta verificado**. Nao foi solicitado `gh auth refresh` (seria alteracao de autenticacao, fora do escopo). Nenhum endereco foi exibido.

**Conclusao:** ha permissao administrativa suficiente; o status de verificacao do e-mail e **nao verificavel** com a credencial atual, mas nao e pre-condicao para o endpoint de build.

### 1.4 Estado atual do Pages (reconsultado)

| Endpoint | Resultado |
|---|---|
| `GET /pages` | `build_type=legacy`, `source={branch: main, path: /}`, `status=null`, `custom_404=true`, `public=true`, `https_enforced=true`, `html_url=https://andreperez27.github.io/anperez_condominios/` |
| `GET /pages/builds` | **`[]`** |
| `GET /pages/builds/latest` | **HTTP 404 — Not Found** |
| `GET /pages/deployments?environment=github-pages` | **`[]`** |
| `GET /repos/.../git/ref/heads/main` | `c951beb...` (commit esperado) |
| HTTP `https://andreperez27.github.io/anperez_condominios/` | **404** |
| Eventos recentes da API | lista vazia (sem eventos expostos via Google/credencial atual) |

### 1.5 Documentacao oficial

Fonte consultada: **GitHub REST API — "REST API endpoints for GitHub Pages"** (`docs.github.com/en/rest/pages/pages`).

Trecho relevante de **Request a GitHub Pages build**:

> `POST /repos/{owner}/{repo}/pages/builds`
>
> "You can request that your site be built from the latest revision on the default branch. This has the same effect as pushing a commit to your default branch, but does not require an additional commit. Manually triggering page builds can be helpful when diagnosing build warnings and failures."
>
> Resposta de sucesso: **201 Created**.
> Limites: "one concurrent build per repository and one concurrent build per requester"; se houver build em andamento, o novo fica na fila.

A mesma pagina confirma:

- `GET /pages/builds` — 200, lista de builds;
- `GET /pages/builds/latest` — 200 (ou 404 se nunca houve build);
- `GET /pages` — `status` pode ser `built`, `building`, `errored` ou `null`.

Outros endpoints (`POST /pages/deployments`) exigem `artifact_url`/`oidc_token` de GitHub Actions — **nao aplicaveis** aqui, pois o modo atual e `legacy`.

---

## 2. Causa provavel

**Nao ha impedimento de configuracao nem de permissao.** O problema e a **ausencia de gatilho de build apos a mudanca de fonte do Pages**.

Linha do tempo:

1. O commit `c951beb...` foi publicado as **21:34:54-56Z**, enquanto o Pages ainda estava com `build_type=workflow` — portanto o push **nao** gerou build legacy.
2. Em seguida, a fonte foi alterada manualmente para `legacy` / `main` / `/` (FASE 15.22: `custom_404` passou de `false` para `true`). Essa alteracao, por si só, **nao disparou** a compilacao: `/pages/builds` continua `[]`, `/pages/builds/latest` retorna 404 e o `status` e `null`.
3. Como nao houve novo push na branch `main` apos a mudanca, o GitHub Pages nunca recebeu o evento que inicia o build. O HTTP 404 persiste.

Isso e coerente com a documentacao oficial: builds legacy sao iniciados por push na branch de origem **ou** por solicitacao explicita via `POST /pages/builds`. O repositorio nunca teve nenhum build registrado (`[]` e `latest` 404).

Causas descartadas:

| Causa | Por que nao e |
|---|---|
| Configuracao invalida | `legacy` + `main` + `/` e exatamente o esperado |
| Permissao insuficiente | usuario e admin do repositorio; PAT fino tem `Contents: Read and write` |
| Credencial errada no workflow | o push funcionou: commit `c951beb` existe no destino |
| Conteudo ausente | 17 arquivos no repo, `index.html` 200 via `raw.githubusercontent.com` |
| Arquivo proibido bloqueando build | `.nojekyll` desliga o Jekyll; nao ha `.md`, `.env` ou segredos no repo |
| Cache/CDN | teste com cache-buster na FASE 15.22 tambem retornou 404 |

---

## 3. Proposta de correcao (NAO EXECUTADA)

Solicitar a compilacao manual pela API oficial, usando a credencial `gho_...` ja disponivel na CLI `gh` (escopo `repo`), sem exibir ou registrar o valor:

```text
POST /repos/andreperez27/anperez_condominios/pages/builds
```

Forma segura de execucao (somente apos autorizacao):

```powershell
gh api -X POST repos/andreperez27/anperez_condominios/pages/builds --jq '{status:.status,url:.url}'
```

Resposta esperada: **HTTP 201** com `{ "status": "queued", "url": "..." }`.

Acompanhamento (somente leitura):

```text
GET /repos/andreperez27/anperez_condominios/pages/builds        # deve listar o build
GET /repos/andreperez27/anperez_condominios/pages/builds/latest # status: building -> built
GET /repos/andreperez27/anperez_condominios/pages               # status: built
```

Validacao final apos `status=built`: HTTP 200 na raiz, em `/redefinir-senha` e em `/auth/callback`, com `index.html`/`404.html` servindo o SPA e assets carregando.

**Nao serao executados:** commit vazio, push, Re-run do workflow, alteracao de secrets/variables/workflow, desativacao/reativacao do Pages, mudanca de conteudo do repositorio publico.

---

## 4. Riscos

| Risco | Avaliacao |
|---|---|
| Build falhar por conteudo | **Baixo** — artefato e o proprio `dist/` validado, `.nojekyll` presente, sem Jekyll |
| Build em andamento / fila | documentado; basta aguardar e consultar novamente |
| Token sem permissao | **Baixo** — `gho_` tem escopo `repo` e o usuario e admin |
| Nao resolver o 404 | medio — se o build terminar com `errored`, sera necessario ler `error.message` e diagnosticar; **nao corrigir automaticamente** |
| Tentativas repetidas | nao fazer: um build por vez por repositorio/solicitante |

---

## 5. Parecer final

**APROVADA.**

A causa foi identificada: o push que publicou `c951beb...` ocorreu enquanto o Pages ainda estava em modo `workflow`; a posterior mudanca manual para `legacy`/`main`/`/` nao gerou nenhum build (`/pages/builds` vazio, `latest` 404, `status=null`), e nao houve novo push. Nao ha impedimento de configuracao ou permissao — o usuario e admin do repositorio e a credencial disponivel tem escopo `repo`. O procedimento seguro e documentado e `POST /repos/andreperez27/anperez_condominios/pages/builds`, **nao executado** nesta fase. O status de verificacao do e-mail nao pôde ser consultado por falta do escopo `user` no token, sem impacto na operacao.

**Aguardando autorizacao expressa para solicitar o build. Nenhuma alteracao remota foi feita.**
