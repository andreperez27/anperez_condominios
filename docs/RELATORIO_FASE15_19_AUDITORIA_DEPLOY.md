# Relatorio da FASE 15.19 - Auditoria da primeira publicacao

**Data:** 20/11/2026
**Classificacao:** **REPROVADA**
**Objetivo:** auditar o resultado do workflow `Publicar site`, run `44819355967`, disparado pelo commit `0b619ffd9d0ae8d45f5a8ac0e4c0a3d352cd769c`.

Fase **somente de leitura e diagnostico**. Nao houve Re-run, novo workflow, alteracao de arquivos, commit, push, secrets/variables, Supabase, repositorio publico ou publicacao manual. Nenhum valor de secret/token foi lido ou exibido — o log do GitHub ja mascara a chave e o validador reportou apenas o tipo.

---

## 1. Consulta do run

| Campo | Valor |
|---|---|
| Run | `44819355967` — `Publicar site` |
| Estado | `completed` |
| **Conclusao** | **`failure`** |
| Evento | `push` |
| Head | `0b619ffd9d0ae8d45f5a8ac0e4c0a3d352cd769c` |
| Criado / atualizado | 2026-11-20T21:19:53Z / 21:20:08Z |
| Job | `publicar` (id `136575903831`), `completed` / `failure` |

### 1.1 Etapas

| # | Etapa | Resultado |
|---|---|---|
| 1 | Set up job | sucesso |
| 2 | Baixar codigo-fonte | sucesso |
| 3 | Preparar Node 24 | sucesso |
| 4 | Instalar dependencias | sucesso |
| 5 | Validar codigo e segredos | sucesso |
| **6** | **Validar configuracao de producao** | **FALHA** |
| 7 | Gerar build de producao | pulada |
| 8 | Verificar artefato | pulada |
| 9 | Baixar repositorio publico de destino | pulada |
| 10 | Substituir conteudo somente pelo dist/ | pulada |
| 11 | Publicar | pulada |

A falha ocorreu antes do build. Nenhum artefato foi gerado, nenhum checkout do repositorio publico foi feito e nenhum push de publicacao aconteceu.

### 1.2 Log relevante (sem valores)

O gate `check:producao` imprimiu:

```text
== validacao de producao ==
   FALHA: configuracao de producao invalida:
     - VITE_SUPABASE_ANON_KEY: chave administrativa sb_secret_ nunca vai no frontend.
```

O log tambem mostrou `VITE_SUPABASE_URL: https://aejuoiwxzzsxmhhizwau.supabase.co` (URL publica valida) e `VITE_SUPABASE_ANON_KEY: ***` (valor mascarado pelo GitHub). O validador identificou o **tipo** da chave pelo prefixo, sem exibi-la.

---

## 2. Causa exata

**Categoria: credenciais / configuracao de secrets.**

O Repository Secret `VITE_SUPABASE_ANON_KEY` do repositorio Dev contem uma chave **administrativa** (`sb_secret_...`) em vez da chave **publica** (`sb_publishable_...` ou JWT legado com `role: anon`). O validador `front/scripts/validar-producao.js` rejeitou corretamente esse formato, conforme sua spec documentada:

> Formatos rejeitados: `sb_secret_`, `sb_temp_`, `service_role`, ...

Distincao solicitada:

| Possibilidade | Aplicavel? | Evidencia |
|---|---|---|
| Falha de configuracao (valor errado no secret) | **SIM** | `VITE_SUPABASE_ANON_KEY` com prefixo `sb_secret_` |
| Credenciais | **SIM** (e a causa raiz) | chave administrativa no lugar da publica |
| Build | nao | etapa 7 pulada; build local aprovado na FASE 15.16 |
| Validacao de artefato | nao | etapa 8 pulada; o gate que falhou e o de configuracao, anterior ao build |
| Checkout do repositorio publico | nao | etapa 9 pulada |
| Permissoes de publicacao | nao | `PAGES_DEPLOY_TOKEN` nao foi usado; etapa 9 pulada |
| Push para o repositorio publico | nao | etapa 11 pulada |

**Nota temporal:** a API de secrets (somente metadados) mostra que `VITE_SUPABASE_ANON_KEY` foi atualizado as `21:00:48Z` e `VITE_SUPABASE_URL` as `21:01:55Z`, pouco antes do run as `21:19:53Z`. A atualizacao resolveu a causa do run anterior (variaveis vazias), mas introduziu a causa atual (chave administrativa). O workflow nao foi modificado: blob remoto `0db977be...`, identico ao registrado anteriormente.

**Risco de seguranca:** a chave administrativa esta armazenada como secret no repositorio Dev. Ela **nao vazou para o bundle** — o gate barrou o build antes disso, e o `front/dist` local nao contem credenciais. Ainda assim, recomenda-se rotacionar essa chave e substitui-la pela chave publica do mesmo projeto.

---

## 3. Resultado da publicacao

| Verificacao | Evidencia | Resultado |
|---|---|---|
| Commit publicado no repo publico | API `/commits` e `/git/ref/heads/main` retornam **HTTP 409 — "Git Repository is empty."** | **nenhum commit** |
| Conteudo da branch `main` | nao existe | **vazio** |
| `index.html` / `404.html` / `.nojekyll` / `assets/` | nao existem no repo publico (repo vazio) | **ausentes** |
| Correspondencia com `front/dist/` | nao ha como comparar: nenhuma publicacao ocorreu | **nao aplicavel** |
| Somente conteudo de producao publicado | nao houve publicacao; o workflow, se executado, remove tudo exceto `.git` e copia apenas `front/dist/` | **preservado** |

Metadados do repo publico: `name=anperez_condominios`, `private=false`, `default_branch=main`, `size=0`, `pushed_at=2026-11-19T19:28:31Z`, `has_pages=true`. Pages configurado como `build_type=workflow`, `source=main /`, `html_url=https://andreperez27.github.io/anperez_condominios/`. Ou seja: **Pages ativo, mas sem conteudo para servir**.

---

## 4. Teste de acesso HTTP

Requisicoes `curl.exe` sem redirecionamento automatico e sem tokens:

| URL | HTTP | Redirecionamento | Observacao |
|---|---|---|---|
| `https://andreperez27.github.io/anperez_condominios/` | **404** | nenhum | mesmo 404 do GitHub Pages observado na FASE 15.14D |
| `https://andreperez27.github.io/anperez_condominios/redefinir-senha` | **404** | nenhum | nao chega a servir o SPA |
| `https://andreperez27.github.io/anperez_condominios/index.html` | **404** | nenhum | confirma ausencia do artefato |
| `https://andreperez27.github.io/anperez_condominios/404.html` | **404** | nenhum | confirma ausencia do fallback |

Nao foram usados links reais de recuperacao nem tokens. O 404 e **anterior ao app**: nao e o fallback `404.html` do SPA (que exigiria conteudo publicado), mas a pagina padrao do GitHub Pages para repositorio vazio.

---

## 5. Ressalvas e riscos

| ID | Item | Impacto |
|---|---|---|
| P-01 | `VITE_SUPABASE_ANON_KEY` com chave `sb_secret_` | **Bloqueia** o deploy; risco de credencial administrativa em armazenamento remoto |
| P-02 | Repo publico vazio e Pages sem conteudo | site fora do ar (404) |
| P-03 | Dois runs consecutivos com a mesma etapa falhando (15.11 e esta) | historico de deploy interrompido; padrao de configuracao instavel (causas diferentes) |
| P-04 | `npm test`/`lint` nao sao gates do workflow | regressoes futuras poderiam passar — preexistente, nao alterado |
| P-05 | `check:segredos` nao e gate real (R-03 da FASE 15.12) | preexistente |
| P-06 | Comentario do workflow cita PD-05 como pendente | desatualizado desde a FASE 15.14C; cosmético |

---

## 6. Correcao recomendada (NAO EXECUTADA)

1. **Trocar o valor** do Repository Secret `VITE_SUPABASE_ANON_KEY` no repo Dev pela chave **publica** do mesmo projeto Supabase: `sb_publishable_...` (preferencial) ou o JWT legado com `role: anon`. Nunca `sb_secret_`, `sb_temp_` ou `service_role`.
2. **Rotacionar** a chave administrativa que foi armazenada por engano (ela deve ser considerada exposta em armazenamento remoto, embora nao tenha chegado ao bundle).
3. Conferir que `VITE_SUPABASE_URL` permanece `https://<ref>.supabase.co` (ja valido no log).
4. Somente com autorizacao: disparar novamente o workflow (re-run ou novo push) e auditar o novo run. **Nao foi feito nesta fase.**
5. Apos publicar, validar raiz e `/redefinir-senha` sem token, e so depois executar os testes reais de e-mail da FASE 15.14D.

---

## 7. Parecer final

**REPROVADA.**

O workflow `44819355967` falhou no step 6 (`Validar configuracao de producao`) porque o secret `VITE_SUPABASE_ANON_KEY` contem uma chave administrativa `sb_secret_`, rejeitada pelo validador. Nenhum build, artefato, checkout ou push de publicacao ocorreu. O repositorio publico continua vazio (`size=0`, sem `main`), o Pages esta ativo mas sem conteudo, e as quatro URLs testadas retornam HTTP 404 sem redirecionamento. A causa e de credencial/configuracao — nao de build, permissoes ou push — e nao foi corrigida automaticamente.

**Nenhuma acao corretiva foi executada. Aguardo autorizacao expressa.**
