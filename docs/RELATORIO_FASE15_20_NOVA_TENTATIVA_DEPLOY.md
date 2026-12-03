# Relatorio da FASE 15.20 - Validacao da credencial e nova tentativa de publicacao

**Data:** 20/11/2026
**Classificacao:** **REPROVADA**
**Objetivo:** validar a correcao do secret `VITE_SUPABASE_ANON_KEY` e reexecutar o workflow `Publicar site` (run `44819355967`) para publicar no GitHub Pages.

Autorizacao: **somente reexecucao controlada do workflow existente e auditoria do resultado**. Nao houve alteracao de codigo, SQL, migrations, workflow, secrets, variables, Supabase ou repositorio publico. Nenhum valor de secret foi lido, exibido ou registrado; o usuario nao foi solicitado a compartilhar a chave.

---

## 1. Verificacao inicial

| Item | Evidencia (somente metadados) | Resultado |
|---|---|---|
| Secret `VITE_SUPABASE_ANON_KEY` | existe; `created_at=2026-11-20T18:08:44Z`, `updated_at=2026-11-20T21:28:37Z` | **confirmado** |
| Atualizacao posterior ao run falho | run 1 falhou as `21:20:08Z`; secret atualizado as `21:28:37Z` | **confirmado** |
| Variable `VITE_SUPABASE_URL` | existe; `created_at=2026-11-20T18:09:45Z`, `updated_at=2026-11-20T21:01:55Z` | **confirmado** |
| Workflow `publicar.yml` | blob `0db977be6c7756bb7f7ca2bf8a38c94aff30bba2`, 4832 bytes — identico ao registrado anteriormente | **integro** |
| HEAD remoto Dev | `0b619ffd9d0ae8d45f5a8ac0e4c0a3d352cd769c` em `HEAD` e `refs/heads/main` | **confirmado** |

Condicao da FASE 15.20 satisfeita: a atualizacao do secret e posterior a execucao que falhou. Nao foi criado novo commit para disparar a publicacao.

---

## 2. Reexecucao

- Comando: `POST /repos/andreperez27/anperez_condominios_dev/actions/runs/44819355967/rerun` (opcao de reexecucao do GitHub Actions), `EXIT=0`.
- Mesmo run ID `44819355967`, **run_attempt=2** (nao foi criado um novo run).
- Job `136581119424`, iniciado as `21:30:17Z` e concluido as `21:30:58Z`.
- Resultado final: **`completed` / `failure`**.

---

## 3. Resultado de cada etapa (attempt 2)

| # | Etapa | Resultado |
|---|---|---|
| 1 | Set up job | sucesso |
| 2 | Baixar codigo-fonte | sucesso |
| 3 | Preparar Node 24 | sucesso |
| 4 | Instalar dependencias | sucesso |
| 5 | `npm run check:ambiente` | **sucesso** |
| 6 | `npm run check:segredos` | **sucesso** |
| **7** | **`npm run check:producao`** | **sucesso** — a credencial foi corrigida; log: `OK: URL HTTPS e chave publica compativeis (valores nao exibidos)` |
| 8 | Build de producao | **sucesso** — `404.html` gerado (1183 bytes, copia do `index.html`) |
| 9 | Verificar artefato | **sucesso** — `test -f` de `index.html`/`404.html`/`.nojekyll`/`assets`, prefixo minusculo e `cmp` entre `index.html` e `404.html` |
| **10** | **Baixar repositorio publico de destino** | **FALHA** (`actions/checkout@v4`) |
| 11 | Substituir conteudo somente pelo dist/ | pulada |
| 12 | Publicar | pulada |

A correcao do secret foi **validada com sucesso**: o gate que falhou na FASE 15.19 passou, e o build e a validacao do artefato tambem passaram. A nova falha ocorreu em etapa posterior.

---

## 4. Causa exata da nova falha

**Categoria: configuracao do repositorio de destino (bootstrap).**

O log do checkout do repositorio publico mostrou:

```text
Run actions/checkout@v4
  repository: andreperez27/anperez_condominios
  token: ***
Syncing repository: andreperez27/anperez_condominios
[command]/usr/bin/git remote add origin https://github.com/andreperez27/anperez_condominios
[command]/usr/bin/git config --local http.https://github.com/.extraheader AUTHORIZATION: basic ***
[error]fatal: couldn't find remote ref refs/heads/main
The process '/usr/bin/git' failed with exit code 128
```

O `actions/checkout` tentou buscar `refs/heads/main` no repositorio publico e nao encontrou, porque **o repositorio esta vazio** — nunca houve um commit inicial que criasse a branch `main`. Houve tres tentativas, todas com o mesmo erro.

**Nao e problema de credencial ou permissao:** o checkout conseguiu sincronizar o repositorio, adicionar o remote e configurar a autorizacao com `PAGES_DEPLOY_TOKEN` (valor mascarado como `***` no log). Nao houve `403`, `404` de autenticacao nem "permission denied". O token de deploy funcionou para acessar o repositorio; o que falta e um `refs/heads/main` remoto.

**Nao e problema de build, artefato, Secrets ou Variables:** steps 1 a 9 passaram.

---

## 5. Estado apos a tentativa

| Verificacao | Evidencia | Resultado |
|---|---|---|
| Commit publicado no repo publico | API `/commits` e `/git/ref/heads/main` retornam **HTTP 409 — "Git Repository is empty."** | **nenhum commit** |
| Conteudo da branch `main` | nao existe | **vazio** |
| `index.html` / `404.html` / `.nojekyll` / assets | nao existem no repositorio publico | **ausentes** |
| Repo publico | `size=0`, `default_branch=main`, `pushed_at=2026-11-19T19:28:31Z`, `has_pages=true`; Pages em `workflow` / `main /` | **inalterado** |
| HTTP `.../anperez_condominios/` | **404**, sem redirecionamento | fora do ar |
| HTTP `.../anperez_condominios/redefinir-senha` | **404**, sem redirecionamento | fora do ar |
| HEAD Dev | `0b619ffd...` em `HEAD` e `main` | **inalterado** |

Nao foram usados tokens ou links reais de recuperacao. Nao houve publicacao manual.

---

## 6. Correcao recomendada (NAO EXECUTADA)

O workflow presume que o repositorio publico ja possui `main`. Como ele foi criado vazio, e necessario criar o commit inicial antes de qualquer nova tentativa. Opcoes a decidir com autorizacao:

1. **Bootstrap minimo do destino:** criar um commit inicial no repositorio publico (por exemplo, `.nojekyll` vazio) para estabelecer `refs/heads/main`. O workflow entao conseguira fazer checkout e substituira o conteudo pelo `dist/`.
2. **Ajuste do workflow:** tornar a etapa de checkout tolerante a repositorio vazio (inicializar repositorio local sem `checkout` quando nao houver `main`), com revisao de seguranca. **Nao foi alterado nesta fase.**
3. Somente apos a correcao: nova tentativa controlada e auditoria do resultado. **Nao foi iniciada outra tentativa nesta fase**, conforme a restricao.

---

## 7. Ressalvas

1. O run `44819355967` agora registra dois attempts: o 1 (causa: chave `sb_secret_`) e o 2 (causa: repo publico vazio). Ambos `failure`.
2. Nenhuma correcao automatica foi executada; secrets, variables, workflow e repositorio publico permanecem como estavam.
3. O comentario do workflow ainda cita PD-05 como pendente (desatualizado desde a 15.14C) — cosmético.
4. `npm test`/`lint` continuam fora dos gates do workflow — preexistente.
5. As entregas desta fase e das fases 15.18/15.19 seguem como alteracoes locais nao commitadas.

---

## 8. Parecer final

**REPROVADA.**

A credencial foi efetivamente corrigida — `check:producao`, build e validacao do `dist` passaram no attempt 2 do run `44819355967`. A publicacao, porem, falhou no checkout do repositorio publico: `fatal: couldn't find remote ref refs/heads/main`, porque o destino nunca recebeu um commit inicial. O repositorio publico continua vazio e as URLs retornam HTTP 404. A causa e de configuracao do destino, nao de credencial, build ou permissoes. Nenhuma correcao foi executada e nenhuma nova tentativa foi iniciada.

**Aguardando autorizacao expressa para qualquer correcao ou nova tentativa.**
