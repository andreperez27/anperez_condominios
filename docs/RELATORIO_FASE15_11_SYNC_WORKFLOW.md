# Relatório da FASE 15.11 — Sincronização mínima do workflow de publicação

**Data:** 19/11/2026. **Janela:** aproximadamente `19:00` a `19:15-03:00`.
**Classificação: APROVADA.** Os 6 arquivos autorizados foram sincronizados, o
commit contém exclusivamente o escopo aprovado e o remoto foi integralmente
validado. Ressalvas não impeditivas estão na §9.

> Sincronizado com `andreperez27/anperez_condominios_dev`, repositório **privado**.
> Nenhum segredo, token ou valor de credencial foi criado, configurado, lido ou
> registrado. Nenhuma alteração foi feita no repositório público, no repositório
> arquivado, no Supabase ou nas 22 divergências remanescentes.

---

## 1. Estado inicial (pré-condições)

Todas as pré-condições foram conferidas antes de qualquer mutação:

| Verificação | Resultado |
|---|---|
| Diretório de trabalho | `C:\Users\andre\AppData\Local\Temp\opencode\higienizacao\fase13_1_sanitizacao` ✓ |
| Branch atual | `main` ✓ |
| HEAD local | `85f8dd5022c43331f28f45fad116d93d3cae248e` ✓ |
| TREE local | `d455cf9993c58b84b79ccbdec69b6f18bb3e70eb` ✓ |
| HEAD remoto (`origin`) | `85f8dd5022c43331f28f45fad116d93d3cae248e` ✓ |
| TREE remoto (API) | `d455cf9993c58b84b79ccbdec69b6f18bb3e70eb` ✓ |
| Commits | 50 local e 50 remoto ✓ |
| Arquivos rastreados | 238 local e 238 remoto ✓ |
| Staging | vazio ✓ |
| `origin` | `https://github.com/andreperez27/anperez_condominios_dev.git` ✓ |
| Relatório da FASE 15.10 | revisado; lista mínima e hashes confirmados ✓ |
| Integridade | `git fsck --full` limpo; `ls-remote` com apenas `HEAD` e `refs/heads/main` ✓ |

O relatório da FASE 15.10 foi reconsultado nas linhas 166–180. Os hashes SHA-256
dos 6 arquivos medidos no início desta fase coincidiram exatamente com os seis
valores registrados lá. Não houve alteração inesperada desde a FASE 15.10: a
única diferença no inventário é a documentação produzida por aquela própria
fase (relatório 15.10 e entrada do diário).

---

## 2. Arquivos autorizados

Lista exibida antes do staging e conferida contra a §5 do relatório da FASE 15.10:

| # | Caminho | Bloco | SHA-256 medido |
|---|---|---|---|
| 1 | `.github/workflows/publicar.yml` | A — publicação | `6358E3FE0446ABAB27E84A7C4ABE9A614531362BA38662FDF6BCF831CC421837` |
| 2 | `front/package.json` | A — publicação | `561E14A982D3162A7DDDE3A1DD58C6A2F240FE91DE37FA17819FC4529C56A998` |
| 3 | `front/vite.config.js` | A — publicação | `1BD36E5CB069EB02B5E73CCAD119D9A48FBAA877CAEC14BCC460F564C65A8D69` |
| 4 | `front/src/lib/rotas.js` | A — publicação | `B3EED91EBCCFDEF091101C90D80BFAA2D4B93DFEEF4649AF5C54DD85BD97D352` |
| 5 | `front/scripts/validar-producao.js` | A — publicação | `58842048DED6C48E4EB1BB3B8F319E9788FC92EE38FE3D8A05A92F6AD832ECCD` |
| 6 | `front/public/.nojekyll` | A — publicação | `E3B0C44298FC1C149AFBF4C8996FB92427AE41E4649B934CA495991B7852B855` (vazio) |

---

## 3. Staging explícito

Executados seis comandos `git add -- <caminho>`, um por arquivo, sem `git add .`,
`git add -A`, `git add --all` ou staging indiscriminado. Todos retornaram
`EXIT=0`.

`git diff --cached --name-status` retornou exatamente 6 entradas:

```
A  .github/workflows/publicar.yml
M  front/package.json
A  front/public/.nojekyll
A  front/scripts/validar-producao.js
M  front/src/lib/rotas.js
M  front/vite.config.js
```

`git diff --cached` foi executado integralmente (357 linhas) e salvo em
`%TEMP%\opencode\fase15_11_evidencias\staging.diff`. Conferência:

- nenhum arquivo das categorias C, D, E ou F foi incluído;
- nenhum `front/dist/`, `.env`, planilha, PDF, SQL, chave ou evidência entrou;
- nenhuma credencial literal: 0 ocorrências de `ghp_`, `github_pat_`, `gho_`,
  `ghs_`, `sb_secret_`, `sb_temp_`, `eyJ` ou `-----BEGIN` nos 6 arquivos;
- residuais justificados e inofensivos: a palavra `service_role` em comentário
  de proibição no workflow; `sb_secret_`/`sb_temp_`/`service_role` em mensagens
  de rejeição do validador; `@test` em dois nomes de pacotes `@testing-library`
  no `package.json`.

---

## 4. Validações antes do commit

| Validação | Resultado |
|---|---|
| Sintaxe YAML do workflow | OK — chaves de topo `name, on, permissions, concurrency, jobs`; gatilhos `push` e `workflow_dispatch`; `permissions: contents: read`; 10 etapas |
| Sintaxe JS do validador e JSON do `package.json` | OK — `node --check` e `JSON.parse` sem erros |
| Dependências do workflow | OK — `package-lock.json`, `verifica-front.mjs` e `gerar-404.mjs` já rastreados; as 3 dependências ausentes (workflow, validador, `.nojekyll`) estão neste commit |
| R-01 / `check:producao` | OK — 17/17 testes aprovados; rejeita URL sem HTTPS, host inválido, porta, caminho, query, credenciais, `sb_secret_`, `sb_temp_` e JWT com `role` diferente de `anon`; aceita `sb_publishable_` e JWT legado anon; não imprime valores |
| Gate sem variáveis | OK — falhou com `VITE_SUPABASE_URL: ausente` e `VITE_SUPABASE_ANON_KEY: ausente`, sem exibir valores (comportamento esperado) |
| `PAGES_DEPLOY_TOKEN` | usado apenas em `token: ${{ secrets.PAGES_DEPLOY_TOKEN }}`; nenhum valor exposto |
| Permissões do `GITHUB_TOKEN` | mínimas — `contents: read` |
| Destino | `repository: andreperez27/anperez_condominios`, `git push origin HEAD:main` |
| Publicação restrita a `dist/` | OK — `find site ... rm` + `cp -a front/dist/. site/` |
| Build de produção | OK — 108 módulos, 17 arquivos, SHA-256 `ED4143D36B7739C3374D0D644B7EB53B023424B6D32A5AB34E2C6FFBF4BD690F` idêntico em `index.html` e `404.html`, antes e depois do build |
| Base e `.nojekyll` | 6 ocorrências de `/anperez_condominios/assets/`; **0** ocorrências de `/Anperez_condominios/` (busca case-sensitive); `dist/.nojekyll` presente |
| Testes aplicáveis | validador 17/17; suíte completa 143 aprovados com 1 falha preexistente PD-05 em `tests/404.test.js` (§9) |
| Código-fonte/documentos no artefato | nenhum — o workflow rejeita `.sql`, `.md`, planilhas, PDF, `.env`, chaves, `package.json` e testes no `dist/` |

Nenhum arquivo foi modificado para corrigir problema algum nesta fase.

---

## 5. Commit

```
50e31fce1413229f690b7408ceaa2d145b3aeaf0
chore(deploy): prepare GitHub Pages workflow
6 files changed, 303 insertions(+), 4 deletions(-)
```

`git show --name-status --format='%H%n%s' HEAD` confirmou exatamente os 6
caminhos: 3 adições (workflow, `.nojekyll`, validador) e 3 modificações
(`package.json`, `rotas.js`, `vite.config.js`). Nenhum arquivo adicional.
Staging vazio após o commit.

Das 28 divergências presentes no início, 22 permaneceram de fora do commit:
5 rastreados modificados (`DEPLOY_REMOTO.md`, `DIARIO_DE_BORDO.md`,
`RELATORIO_FASE13_1_SANITIZACAO_FINAL.md`, `front/README.md`,
`tests/rotas.test.js`) e 17 não rastreados (documentação e
`tests/validar-producao.test.js`). O número é 22 e não 21 porque o relatório da
FASE 15.10 passou a existir como arquivo não rastreado adicional. Nenhuma
alteração não relacionada foi descartada.

---

## 6. Push

Pré-push: branch `main`, `origin` correto, remoto ainda em `85f8dd5…`, commit
com 6 arquivos. Executado `git push origin main` — **sem `--force`**, sem tags,
sem outras branches.

```
85f8dd5..50e31fc  main -> main
EXIT=0
```

Sem rejeição, divergência ou conflito. Nenhuma tentativa de contorno foi feita.

---

## 7. Validação remota (GitHub API)

| Item | Resultado |
|---|---|
| Branch | `main` ✓ |
| HEAD remoto | `50e31fce1413229f690b7408ceaa2d145b3aeaf0` ✓ |
| TREE remoto | `2376d9fc611d87caf29af8996b8fe7161698351a` — idêntico ao TREE local ✓ |
| Commits remotos | 51 (50 + 1) ✓ |
| Arquivos na árvore remota | 241 blobs (238 + 3 adições), `truncated=false` ✓ |
| Último commit | exatamente 6 arquivos: 3 `added`, 3 `modified` ✓ |
| GitHub Actions | `total_count=1`; `Publicar site` em `.github/workflows/publicar.yml`, estado `active` ✓ |
| Outros arquivos transferidos | nenhum ✓ |

Comparação SHA a SHA dos 6 blobs, árvore remota vs `git rev-parse HEAD:<caminho>`:

| Arquivo | Blob remoto = blob local |
|---|---|
| `.github/workflows/publicar.yml` | `0db977be…` — igual ✓ |
| `front/package.json` | `cc8efa00…` — igual ✓ |
| `front/public/.nojekyll` | `e69de29b…` — igual ✓ |
| `front/scripts/validar-producao.js` | `a03ea6cb…` — igual ✓ |
| `front/src/lib/rotas.js` | `bcb1701e…` — igual ✓ |
| `front/vite.config.js` | `d994390a…` — igual ✓ |

**Não foi feito:** disparo manual do workflow, configuração de secrets ou
variables, ativação do Pages, publicação do `dist/` ou qualquer alteração no
repositório público.

---

## 8. Situação do GitHub Actions

O workflow agora existe e está **ativo** no repositório privado — a causa raiz
C-01 da FASE 15.10 está resolvida. Ele ainda não pode publicar: o job exige
`VITE_SUPABASE_URL` (Variable), `VITE_SUPABASE_ANON_KEY` (Secret) e
`PAGES_DEPLOY_TOKEN` (Secret), todos ausentes no dev, e o repositório público
não tem Pages ativado. O gate `check:producao` interromperia o build nesse
estado, exatamente como projetado.

---

## 9. Ressalvas e limitações

| ID | Ressalva | Impacto |
|---|---|---|
| S-01 | `git diff --cached --check` retornou `EXIT=2` com avisos de trailing whitespace em 3 linhas de `front/src/lib/rotas.js`. Causa: `core.autocrlf=true` sem `.gitattributes`; o working tree tem 49 CRLF e o Git os normaliza ao exibir o diff. Comparação byte a byte após normalização provou que o conteúdo lógico é idêntico (`B3AF8366…` nos dois lados), e o blob staged `bcb1701e…` é exatamente o registrado na FASE 15.10. | **Nenhum** — falso positivo de ferramenta, não divergência de conteúdo |
| S-02 | `npm test` falha em `tests/404.test.js:5` (`SyntaxError: Invalid or unexpected token`, PD-05). 143 testes passaram; o validador passou 17/17. O workflow não usa `npm test` como gate. | Preexistente e documentada; não impeditiva |
| S-03 | `check:producao` falha sem as variáveis de ambiente, por projeto. | Esperado; variáveis pendentes para a próxima fase |
| S-04 | 22 divergências locais permanecem fora do commit, incluindo documentação de segurança. | Intencional; nenhuma foi presumida autorizada |
| S-05 | O arquivo de evidência `staging.diff` mostra bullets corrompidos (`ÔÇó`) por conversão de encoding na leitura. O conteúdo commitado foi conferido diretamente no `git diff` e está correto. | Apenas no artefato de evidência |

---

## 10. Pendências para a próxima fase

1. Configurar `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY` e
   `PAGES_DEPLOY_TOKEN` no repositório dev — com autorização própria.
2. Desativar Actions no repositório público (recomendação C-04 da FASE 15.9).
3. Concluir R-08 (Site URL, redirects e CORS do Supabase), R-09 (`logo.png`) e
   R-12 (Pages com fonte `main / (root)`).
4. Corrigir R-03 (`check:segredos` não verifica segredos de fato) e PD-05.
5. Somente então, com autorização expressa de publicação, disparar
   `workflow_dispatch` e validar a URL final, registrar o SHA publicado e
   confirmar login e deep links.

---

## 11. Encerramento

A sincronização mínima foi concluída com sucesso: commit
`50e31fce1413229f690b7408ceaa2d145b3aeaf0` com exatamente os 6 arquivos
autorizados, push normal para `main` do repositório privado e validação remota
com HEAD, TREE, blobs e workflow reconhecidos pelo GitHub Actions. Nenhuma
credencial foi criada ou exposta; nada foi publicado no site.

**Classificação: APROVADA.** Execução interrompida; a FASE 15.12 não foi
antecipada.
