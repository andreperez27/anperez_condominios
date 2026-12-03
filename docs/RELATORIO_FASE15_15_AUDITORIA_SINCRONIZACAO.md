# Relatorio da FASE 15.15 - Auditoria e preparacao da sincronizacao da Fase 15.14C

**Data:** 20/11/2026
**Classificacao:** **APROVADA COM RESSALVAS**
**Finalidade:** auditar e planejar a sincronizacao das alteracoes de autenticacao da FASE 15.14C para o repositorio privado `andreperez27/anperez_condominios_dev`, sem executar alteracoes.

Nesta fase **nao** houve commit, push, merge, rebase, reescrita de historico, workflow, publicacao, SQL, migration, alteracao remota, secret, variable ou codigo. Foram criados somente este relatorio e a entrada no diario de bordo. Nenhum valor de secret/token foi lido ou exibido.

---

## 1. Estado dos repositorios

### 1.1 Ambiente aberto (evidencias)

| Item | Evidencia | Valor |
|---|---|---|
| Repositorio/diretorio atual | `git rev-parse --show-toplevel` | `C:/Users/andre/AppData/Local/Temp/opencode/higienizacao/fase13_1_sanitizacao` |
| Branch | `git branch --show-current` | `main` |
| HEAD local | `git rev-parse HEAD` | `50e31fce1413229f690b7408ceaa2d145b3aeaf0` |
| Upstream | `git rev-parse --abbrev-ref @{upstream}` | **nao configurado** (`fatal: no upstream configured`) |
| Remote `origin` | `git config --get remote.origin.url` | `https://github.com/andreperez27/anperez_condominios_dev.git` (fetch e push) |
| Working tree | `git status --porcelain` | **48 entradas**: 11 modificados + 37 novos |
| Arquivos da 15.14C | presenca de `front/src/lib/authUrls.js` | **sim** — este clone contem as alteracoes |

### 1.2 Remoto de desenvolvimento (evidencias)

`git ls-remote origin HEAD refs/heads/main` (somente leitura) retornou:

```text
50e31fce1413229f690b7408ceaa2d145b3aeaf0  HEAD
50e31fce1413229f690b7408ceaa2d145b3aeaf0  refs/heads/main
```

**Confirmado:** o HEAD remoto ainda é `50e31fc`, exatamente o último HEAD conhecido. Ou seja, **a FASE 15.14C nao foi sincronizada** — as alteracoes existem apenas no working tree local, nao commitadas.

### 1.3 Outro clone local

| Clone | HEAD | Tem 15.14C? |
|---|---|---|
| `G:\Anperez_Condominios` (repositorio publico/origem dos dados reais) | `dbb434387451a4189715235b7e09d15168a0ea8e` | **nao** — 14 alteracoes locais proprias, sem `authUrls.js` |

Foram localizados outros 17 clones temporarios em `%TEMP%\opencode` (ensaio_recuperacao, f131_verifica_bundle, f14, f14_1_teste, fase6_original, fase7/8/9_publicacao, fase10_analise, fase11_impl, fase12_auditoria, fase13_rewrite, fase13_rewrites_seguranca, repo_mini etc.). **Nenhum** contem `front/src/lib/authUrls.js`. O unico clone com a 15.14C é a worktree sanitizada `fase13_1_sanitizacao`.

### 1.4 Repositorio publico de destino

`gh api repos/andreperez27/anperez_condominios` (somente leitura):

| Campo | Valor |
|---|---|
| `name` | `anperez_condominios` |
| `private` | `false` |
| `default_branch` | `main` |
| `size` | **0** |
| `created_at` / `pushed_at` | 19/11/2026 19:28:29Z / 19:28:31Z |
| `git/ref/heads/main` | **HTTP 409 — "Git Repository is empty."** |

`gh api repos/andreperez27/anperez_condominios/pages`:

| Campo | Valor |
|---|---|
| `html_url` | `https://andreperez27.github.io/anperez_condominios/` |
| `build_type` | `workflow` |
| `source` | `branch: main`, `path: /` |
| `custom_404` | `false` |
| `https_enforced` | `true` |

`curl.exe` confirmou **HTTP 200** para o repositorio no GitHub e **HTTP 404** para `https://andreperez27.github.io/anperez_condominios/`.

**Diagnóstico do 404 observado nas imagens:** é consequencia do repositorio publico **vazio**, nao do app, do template de e-mail nem do `404.html`. O Pages ja esta configurado para publicar `main /`, mas nunca houve conteudo commitado la. Nao foi feita nenhuma alteracao no repo publico.

---

## 2. Arquivos da FASE 15.14C encontrados

Todos os arquivos previstos no relatorio da FASE 15.14C estao presentes e com conteudo coerente. Hash SHA-256 de cada arquivo (integridade):

| Arquivo | Estado | SHA-256 (inicio) |
|---|---|---|
| `front/src/lib/authUrls.js` | novo | `fb4a7eb8…` |
| `front/src/lib/authLinks.js` | novo | `6ce8ece5…` |
| `front/src/lib/authFluxo.js` | novo | `50d6c09c…` |
| `front/src/hooks/useFluxoDoLink.js` | novo | `a6780a34…` |
| `front/src/pages/CallbackAuth.jsx` | novo | `6ddedcc1…` |
| `front/src/pages/RedefinirSenha.jsx` | novo | `441fb785…` |
| `front/src/lib/supabaseClient.js` | modificado | `7d037765…` |
| `front/src/lib/rotas.js` | modificado | `519710af…` |
| `front/src/App.jsx` | modificado | `122ef5f2…` |
| `front/src/pages/Login.jsx` | modificado | `12430e5a…` |
| `front/src/styles/componentes.css` | modificado | `277a1a4c…` |
| `front/scripts/gerar-404.mjs` | modificado | `22aa7893…` |
| `front/tests/auth_urls.test.js` | novo | `378dd4f3…` |
| `front/tests/auth_links.test.js` | novo | `2e41d71a…` |
| `front/tests/auth_fluxo.test.js` | novo | `c515a881…` |
| `front/tests/auth_callback.test.jsx` | novo | `b5c42bf9…` |
| `front/tests/auth_redefinir.test.jsx` | novo | `69530cbe…` |
| `front/tests/auth_login.test.jsx` | novo | `c19b2232…` |
| `front/tests/auth_rotas.test.jsx` | novo | `83c4c20f…` |

Documentos da fase: `docs/RELATORIO_FASE15_14C_IMPLEMENTACAO_AUTH.md` e `docs/RELATORIO_FASE15_14D_CONFIGURACAO_AUTH.md`, ambos presentes.

### 2.1 Conferencia funcional

| Requisito | Evidencia no codigo | Resultado |
|---|---|---|
| Fluxo PKCE | `flowType: 'pkce'` em `supabaseClient.js`; `exchangeCodeForSession` em `authFluxo.js`; `detectSessionInUrl: false` | **conforme** |
| Callback | `/auth/callback` em `rotas.js`, `App.jsx` e `CallbackAuth.jsx`; fora do gate de sessao; limpeza da URL; `promessaRef` contra dupla execucao | **conforme** |
| Recuperacao | `resetPasswordForEmail(..., { redirectTo: urlRedefinirSenha() })` em `Login.jsx`; mensagem generica | **conforme** |
| Convite | `verifyOtp({ token_hash, type: 'invite' })` + fallback `setSession` em `authFluxo.js`; `TIPOS_OTP` inclui `invite` | **conforme** |
| Redefinicao | `/redefinir-senha` processa `code`/`token_hash`/hash; exige sessao; `SENHA_MINIMA = 12`; `updateUser({ password })` | **conforme** |
| GitHub Pages / subdiretorio | `BASENAME = /anperez_condominios` em `rotas.js`; `base = /anperez_condominios/` em `vite.config.js`; `404.html` = `index.html`; `destinoInternoSeguro` valida `next` | **conforme** |
| Sem credenciais privilegiadas | `supabaseClient.js` usa apenas `VITE_SUPABASE_URL`/`VITE_SUPABASE_ANON_KEY`; nenhuma `service_role`, `sb_secret_` ou token no front; `check:segredos` OK | **conforme** |
| PD-05 corrigido | shebang removido de `gerar-404.mjs` (diff: 1 linha removida); `tests/404.test.js` passa | **conforme** |

---

## 3. Arquivos ausentes ou divergentes

- **Nenhum arquivo da FASE 15.14C esta ausente ou divergente** do registrado no relatorio 15.14C.
- **Workflow `.github/workflows/publicar.yml`:** existe no HEAD e no working tree, identicos. `git hash-object` local = `0db977be6c7756bb7f7ca2bf8a38c94aff30bba2`, igual ao blob informado em `docs/RELATORIO_FASE15_11_SYNC_WORKFLOW.md` e ao `sha` remoto obtido por API.
- **Divergencia de escopo (ressalva principal):** o working tree tem 48 entradas, mas apenas **22** pertencem as fases 15.14C/15.14D. As outras **26** sao de fases 14/15 anteriores que tambem nunca foram sincronizadas. A lista completa esta na secao 8.
- **Arquivo `front/tests/rotas.test.js` (modificado, nao é 15.14C):** ajusta a expectativa de `REPO` de `Anperez_condominios` para `anperez_condominios` (minúsculo), coerente com `rotas.js` atual. Faz parte da renomeacao da FASE 15.4A; sem ele, a suíte falharia apos a sincronizacao.
- **Comentario desatualizado no workflow:** as linhas 53-55 ainda citam PD-05 e o erro de `vi` em `tests/api.test.js` como "falhas preexistentes". O PD-05 foi corrigido na 15.14C — o comentario continua valido apenas para o erro de `vi`. Nao é falha funcional.

---

## 4. Resultado dos testes

Executados na worktree sanitizada, sem alterar arquivos versionados (`dist/` e `node_modules/` sao ignorados pelo `.gitignore`):

| Comando | Resultado |
|---|---|
| `npm test` | **20 arquivos, 202 testes aprovados** — nenhuma falha |
| `npm run check:ambiente` | **OK** — base/basename, rotas, ausencia de segredos |
| `npm run check:segredos` | **OK** — mesma varredura isolada |
| `npm run check:producao` | **OK com valores SINTETICOS** (URL `https://<ref>.supabase.co` e chave `sb_publishable_` de exemplo). Nenhum secret real foi lido |
| `npm run build` | **OK** — 114+ modulos, `dist/404.html` gerado com 1199 bytes, copia do `index.html` |
| Validacao do `dist/` | 17 arquivos; `.nojekyll` presente; `index.html` e `404.html` com SHA-256 identico `DD844759D962504BB4A8D2D07E0C6B8623AC0D3BC98610ECE40866433748277E`; prefixo `/anperez_condominios/assets/` presente; nenhuma caixa errada `/Anperez_condominios/` |
| `npm run lint` | **1 erro e 1 aviso PREEXISTENTES**: `vi is not defined` em `tests/api.test.js` e `react-refresh/only-export-components` em `SessaoContexto.jsx`. Nao introduzidos nesta fase |

### 4.1 Falhas preexistentes (separadas das novas)

| Origem | Falha | Situacao |
|---|---|---|
| Relatorio 15.2/15.12 | `npm test` falhava em `tests/404.test.js` (PD-05) | **Resolvida** na 15.14C; nao é mais falha |
| Relatorio 15.12 (R-03) | `check:segredos` nao é gate real | **Persiste** — o workflow executa o comando, mas o script apenas reporta; nao foi alterado |
| Relatorio 15.12 | erro de lint em `tests/api.test.js` | **Persiste** — preexistente, fora do escopo |
| Run 44625305386 | `check:producao` falhou com `VITE_SUPABASE_URL: vazia` e `VITE_SUPABASE_ANON_KEY: vazia` | **Causa historica**: na epoca as variaveis nao existiam no dev. Nomes consultados hoje existem (secao 5); valores nao foram lidos |

**Falhas novas identificadas nesta auditoria:** nenhuma.

---

## 5. Situacao do workflow

### 5.1 Nomes e usos (conferencia de correspondencia exata)

| Variavel/secret | Tipo no dev | Uso no workflow | Conferencia |
|---|---|---|---|
| `VITE_SUPABASE_URL` | **Repository Variable** (`vars.`) | `env` do gate `check:producao` e do build | **correspondente** |
| `VITE_SUPABASE_ANON_KEY` | **Repository Secret** (`secrets.`) | `env` do gate `check:producao` e do build | **correspondente** |
| `PAGES_DEPLOY_TOKEN` | **Repository Secret** (`secrets.`) | `token:` no checkout de `andreperez27/anperez_condominios` | **correspondente** |

Os **nomes** foram confirmados por API (somente nomes; nenhum valor foi consultado, impresso ou armazenado). O relatorio da FASE 15.12 os registrava como ausentes — a situacao mudou depois daquele relatorio.

### 5.2 Estrutura do workflow

- `on: push` em `main` + `workflow_dispatch`; `permissions: contents: read`; `concurrency` com `cancel-in-progress: false`.
- Ordem: checkout → Node 24 → `npm ci` → `check:ambiente` + `check:segredos` → `check:producao` → `npm run build` → validacao do `dist/` → checkout do repo publico com `PAGES_DEPLOY_TOKEN` → `find site ... -exec rm -rf` + `cp -a front/dist/. site/` → `git add`/`commit`/`push origin HEAD:main`.
- **Publicação sobrescreve corretamente**: todo o conteudo de `site/` é removido (exceto `.git`) e substituido pelo `dist/`. Nenhum codigo-fonte, SQL, documento, `.env` ou teste entra no artefato.
- **Compatibilidade de caminhos**: o gate exige `dist/index.html`, `dist/404.html`, `dist/.nojekyll`, `dist/assets`, prefixo `/anperez_condominios/assets/` e igualdade byte a byte entre `index.html` e `404.html` — todos confirmados localmente na secao 4.
- **Gates ausentes (ressalva):** `npm test` e `npm run lint` nao sao executados como gate; o propio workflow documenta isso no comentario atualizado na FASE 15.2/15.12.

### 5.3 Historico de execucao

- Unico run registrado: **id `44625305386`**, `Publicar site`, evento `push`, `head_sha 50e31fc`, `conclusion: failure`, criado em 19/11/2026 22:06:01Z.
- Job `publicar` (id `135917399928`): falhou no **step 6 — "Validar configuracao de producao"**; steps 7 a 11 foram pulados.
- O log do gate imprimiu apenas os nomes e `VITE_SUPABASE_URL: vazia` / `VITE_SUPABASE_ANON_KEY: vazia` — nenhum valor exposto. Isso explica por que o repo publico continua vazio e por que o Pages devolve 404.
- O workflow **nao foi executado** nesta fase.

---

## 6. Riscos identificados

| ID | Risco | Impacto | Mitigacao |
|---|---|---|---|
| R-01 | Repo publico vazio (`size: 0`, sem `main`) | Site fora do ar (404 observado) | Publicar via workflow apos a sincronizacao; nao criar conteudo manualmente |
| R-02 | Secrets/variables estao configurados, mas **valores nao foram validados** nesta fase (restricao) | O gate pode falhar novamente se o valor da chave/URL estiver invalido | O proprio workflow valida no proximo disparo; nao ler valores localmente |
| R-03 | Working tree com 48 alteracoes, sendo 26 de outras fases | `git add .` enviaria documentacao e ajustes nao revisados nesta auditoria | Decidir escopo explicitamente (secao 7) e usar `git add` por arquivo |
| R-04 | `front/tests/rotas.test.js` depende da renomacao minúscula | Se sincronizar só a 15.14C e deixar esse teste de fora, a suíte remota pode divergir da local | Incluir o arquivo no escopo "todas as alteracoes pendentes" |
| R-05 | Workflow nao roda `npm test`/`lint`; comentario sobre PD-05 desatualizado | Regressao poderia passar despercebida no deploy | Atualizar comentario e/ou adicionar gates em fase futura, com autorizacao |
| R-06 | `check:segredos` nao é gate real (R-03 da 15.12) | Arquivo sensivel poderia entrar no commit | Conferir `git diff --cached` antes do commit |
| R-07 | `docs/DIARIO_DE_BORDO.md` acumulou 1162 linhas novas | Revisao mais trabalhosa; possivel informacao operacional em documento versionado | Revisar o diff antes de incluir; o diario ja e versionado por convencao do projeto |
| R-08 | Repo publico é publico e o Pages responde HTTP 404 em rotas profundas mesmo apos publicar | Clientes de e-mail podem avisar sobre link quebrado | `404.html` ja entrega o SPA; testar no cliente real apos publicar |

---

## 7. Plano recomendado de sincronizacao (NAO EXECUTADO)

1. **Decidir o escopo** com o administrador:
   - **Opção A (restrita):** apenas os 22 arquivos das fases 15.14C/15.14D.
   - **Opção B (recomendada):** todos os 48 arquivos pendentes. É a unica forma de o HEAD publicado corresponder exatamente ao estado local que passou nos 202 testes e de manter `rotas.test.js`, `README.md` e a documentacao de deploy coerentes.
2. Revisar o diff integral (`git diff` e `git diff --cached` apos o `add`), com atencao especial ao diario e aos arquivos `docs/`.
3. Fazer `git add` **por arquivo** (nunca `git add .`), usando a lista da secao 8.
4. Criar commit local com mensagem descritiva, ex.: `auth: convite, recuperacao e callback com token_hash (FASE 15.14C/D)`.
5. `git push origin main` para `andreperez27/anperez_condominios_dev` — **somente apos autorizacao expressa**.
6. Acompanhar o disparo automatico do workflow. Se falhar no gate, verificar o novo run (sem ler valores de secrets).
7. Apos o publish: conferir `https://andreperez27.github.io/anperez_condominios/` (raiz) e `.../redefinir-senha` sem token (deve mostrar "Link invalido ou expirado", nao o 404 do GitHub).
8. Somente entao executar os testes reais de e-mail do roteiro da FASE 15.14D.
9. Nao modificar o repositorio publico manualmente; a publicacao é feita exclusivamente pelo workflow.

---

## 8. Lista exata de arquivos que seriam enviados

### 8.1 FASE 15.14C/15.14D — 22 arquivos

```text
M  docs/DIARIO_DE_BORDO.md                              (inclui entradas 15.14C, 15.14D e 15.15)
M  front/scripts/gerar-404.mjs
M  front/src/App.jsx
M  front/src/lib/rotas.js
M  front/src/lib/supabaseClient.js
M  front/src/pages/Login.jsx
M  front/src/styles/componentes.css
?? docs/RELATORIO_FASE15_14C_IMPLEMENTACAO_AUTH.md
?? docs/RELATORIO_FASE15_14D_CONFIGURACAO_AUTH.md
?? front/src/hooks/useFluxoDoLink.js
?? front/src/lib/authFluxo.js
?? front/src/lib/authLinks.js
?? front/src/lib/authUrls.js
?? front/src/pages/CallbackAuth.jsx
?? front/src/pages/RedefinirSenha.jsx
?? front/tests/auth_callback.test.jsx
?? front/tests/auth_fluxo.test.js
?? front/tests/auth_links.test.js
?? front/tests/auth_login.test.jsx
?? front/tests/auth_redefinir.test.jsx
?? front/tests/auth_rotas.test.jsx
?? front/tests/auth_urls.test.js
```

### 8.2 Pendencias de fases anteriores — 26 arquivos

```text
M  docs/DEPLOY_REMOTO.md
M  docs/RELATORIO_FASE13_1_SANITIZACAO_FINAL.md
M  front/README.md
M  front/tests/rotas.test.js
?? docs/DEPLOY_PAGES.md
?? docs/RELATORIO_FASE14_1_FECHAMENTO_RESSALVAS.md
?? docs/RELATORIO_FASE14_2_DIAGNOSTICO_GENERALIZACAO.md
?? docs/RELATORIO_FASE14_AUDITORIA_INDEPENDENTE_FINAL.md
?? docs/RELATORIO_FASE15_10_DIVERGENCIA_WORKFLOW.md
?? docs/RELATORIO_FASE15_11_SYNC_WORKFLOW.md
?? docs/RELATORIO_FASE15_12_CONFIGURACAO_SECRETS.md
?? docs/RELATORIO_FASE15_13_AUDITORIA_SEGURANCA_SUPABASE.md
?? docs/RELATORIO_FASE15_14A_AUDITORIA_AUTH.md
?? docs/RELATORIO_FASE15_14B_PREPARACAO_AUTH.md
?? docs/RELATORIO_FASE15_1_PREPARACAO_PUBLICACAO.md
?? docs/RELATORIO_FASE15_2_IMPLEMENTACAO_LOCAL.md
?? docs/RELATORIO_FASE15_3_CONTENCAO_REMOTA.md
?? docs/RELATORIO_FASE15_4A_RENOMEACAO.md
?? docs/RELATORIO_FASE15_4B_CRIACAO_PRODUCAO.md
?? docs/RELATORIO_FASE15_5_PREPARACAO_PAGES.md
?? docs/RELATORIO_FASE15_6_VALIDACAO_WORKFLOW.md
?? docs/RELATORIO_FASE15_7_CRIACAO_DEV.md
?? docs/RELATORIO_FASE15_8_TRANSFERENCIA_DEV.md
?? docs/RELATORIO_FASE15_9_AUTENTICACAO_DEPLOY.md
?? docs/RELATORIO_FASE15_PREPARACAO_GITHUB_PAGES.md
?? front/tests/validar-producao.test.js
```

**Nao entraria no commit:** `.github/workflows/publicar.yml` (ja esta no HEAD, identico ao remoto), `front/dist/` (ignorado), `node_modules/` (ignorado), `.env.local` (ignorado, nunca lido).

---

## 9. Hashes dos commits e artefatos envolvidos

| Hash | Natureza | Onde |
|---|---|---|
| `50e31fce1413229f690b7408ceaa2d145b3aeaf0` | HEAD local e remoto do **dev** | worktree sanitizada e `refs/heads/main` do dev |
| `dbb434387451a4189715235b7e09d15168a0ea8e` | HEAD do clone local do **publico** | `G:\Anperez_Condominios` |
| `85f8dd5022c43331f28f45fad116d93d3cae248e` | base dos ensaios de recuperacao (fase 14) | clones `f14*` |
| `473b1750015627fe5abf8b91f282b0974e8e03ed` | base dos bundles da fase 13.1 | clones `f131_verifica_bundle/*` |
| `0db977be6c7756bb7f7ca2bf8a38c94aff30bba2` | **blob Git** do workflow (nao é commit) | local (`git hash-object`) e remoto (API) |
| `6358e3fe0446abab27e84a7c4abe9a614531362ba38662fdf6bcf831cc421837` | SHA-256 do conteudo de `publicar.yml` | arquivo local |
| `DD844759D962504BB4A8D2D07E0C6B8623AC0D3BC98610ECE40866433748277E` | SHA-256 de `dist/index.html` e `dist/404.html` | build local atual |
| `44625305386` / `135917399928` | ids do run/job falho do workflow | GitHub Actions do dev |

Os SHA-256 individuais dos 20 arquivos de codigo/teste da 15.14C estao na secao 2 (prefixos de 8 caracteres).

---

## 10. Parecer final

**APROVADA COM RESSALVAS.**

A auditoria confirma que:

- o ambiente correto é a worktree sanitizada, com HEAD `50e31fc`, remote apontando para o **dev** e sem upstream;
- **todos** os arquivos da FASE 15.14C estao presentes e integros, com fluxos PKCE/token_hash/implicito, callback, recuperacao, convite, redefinicao, fallback do Pages e ausencia de credenciais privilegiadas conferidos;
- o remoto dev continua exatamente em `50e31fc` — nada foi sincronizado;
- o workflow usa os nomes corretos de variable/secret, publica somente o `dist/` e tem compatibilidade de caminhos validada; porem nao roda `npm test`/`lint` e seu comentario sobre PD-05 esta desatualizado;
- os testes locais estao verdes (202/202), build e `dist/` sao validos, e as unicas falhas de lint/check sao preexistentes;
- o 404 do site é explicado: **o repositorio publico esta vazio** e o unico run do workflow falhou no gate por variaveis vazias na epoca. Os nomes das configuracoes agora existem no dev; os valores nao foram consultados.

Ressalvas que impedem classificacao sem ressalvas: escopo de sincronizacao ainda nao decidido (22 x 48 arquivos), valores de secrets nao validados por restricao, e ausencia de gates de teste/lint no workflow.

**Nada foi alterado nesta fase.** Aguardo autorizacao expressa para qualquer commit, push, merge, workflow, publicacao ou alteracao de configuracao.
