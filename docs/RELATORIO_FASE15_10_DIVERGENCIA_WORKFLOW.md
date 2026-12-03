# Relatório da FASE 15.10 — Auditoria de divergência local/remota e preparação do workflow

**Data:** 19/11/2026. **Janela da auditoria:** aproximadamente `19:00` a `19:12-03:00`.
**Classificação: APROVADA.** Divergência totalmente identificada e plano de sincronização definido.

> **Nenhum comando de mutação foi executado.** Não houve `git add`, `commit`,
> `push`, `stash`, `reset`, `clean`, reescrita de histórico, alteração remota,
> criação de PAT, configuração de secrets, ativação de Pages, publicação do
> `dist/`, alteração no Supabase ou modificação dos repositórios público e
> arquivado. O workflow não foi modificado. Nenhuma alteração local foi
> descartada ou sobrescrevida.

---

## 1. Objetivo e escopo

Investigar a diferença entre o histórico sanitizado transferido na FASE 15.8,
o estado atual da cópia isolada e as alterações das FASES 15.2 a 15.9, a fim de
preparar — **sem executar** — a inclusão efetiva do workflow de publicação no
repositório privado de desenvolvimento.

Foram autorizadas apenas inspeção, comparação, identificação e classificação
de arquivos, auditoria do workflow, lista mínima necessária e elaboração de
plano. Tudo isso foi feito. A sincronização do remoto **não** foi realizada.

---

## 2. Identificadores: local, remoto e o enunciado

| Campo | Enunciado da FASE 15.10 | Local (cópia isolada) | Remoto (`anperez_condominios_dev`) | Registro da FASE 15.8 |
|---|---|---|---|---|
| HEAD | `85f8dd5022c43331f28f45fad116d93d3cae248e` | `85f8dd5022c43331f28f45fad116d93d3cae248e` | `85f8dd5022c43331f28f45fad116d93d3cae248e` | `85f8dd5022c43331f28f45fad116d93d3cae248e` |
| TREE | `d455cf9993c58b84b79ccbdec69b6f18d93d3cae248e` | `d455cf9993c58b84b79ccbdec69b6f18bb3e70eb` | `d455cf9993c58b84b79ccbdec69b6f18bb3e70eb` | `d455cf9993c58b84b79ccbdec69b6f18bb3e70eb` |
| Commits | 50 | 50 | 50 (API, `per_page=100`) | 50 |
| Arquivos rastreados | 238 | 238 | 238 (árvore recursiva) | 238 |

**Correção do TREE informado no enunciado:** o valor
`d455cf9993c58b84b79ccbdec69b6f18d93d3cae248e` tem **42 caracteres**, portanto
não é um SHA-1 válido. Conforme a própria instrução da FASE 15.10 ("conferir
com o valor completo registrado na FASE 15.8"), foi adotado o valor de 40
caracteres confirmado de forma independente pelo `git rev-parse HEAD^{tree}`
local, pelo campo `commit.tree.sha` da API remota e pelo relatório da FASE 15.8
(linhas 15, 45, 116 e 206): `d455cf9993c58b84b79ccbdec69b6f18bb3e70eb`.

**Integridade do histórico confirmada.** `git ls-remote origin` mostrou apenas
`HEAD` e `refs/heads/main`, ambos no mesmo SHA do `HEAD` local. Último commit:
`85f8dd5…`, `2026-11-18T19:57:23-03:00`, mensagem `docs: incorpora a arvore
aprovada e as correcoes da fase 13`. `git fsck --full` retornou limpo.
Staging vazio. Remoto único: `origin -> https://github.com/andreperez27/anperez_condominios_dev.git`.

---

## 3. Inventário das divergências

A árvore de trabalho tem **27 divergências**: 8 arquivos rastreados modificados
(`M`) e 19 arquivos não rastreados (`??`). Nenhum arquivo foi removido e nada
está no staging.

### 3.1 Arquivos rastreados modificados

| Arquivo | Diferença | Categoria |
|---|---|---|
| `front/package.json` | + script `check:producao` → `node scripts/validar-producao.js` | **A — publicação** |
| `front/vite.config.js` | `REPO` de `Anperez_condominios` para `anperez_condominios`; base de produção minúscula | **A — publicação** |
| `front/src/lib/rotas.js` | `REPO` e `BASENAME` alinhados ao prefixo minúsculo | **A — publicação** |
| `front/tests/rotas.test.js` | testes do prefixo minúsculo e do `BASENAME` | **D — testes** |
| `docs/DEPLOY_REMOTO.md` | esclarece que `origin` é o repo dev e nunca o público | **C — documentação** (com conteúdo de segurança) |
| `docs/DIARIO_DE_BORDO.md` | +686 linhas (FASES 14.1 a 15.9) | **C — documentação** |
| `docs/RELATORIO_FASE13_1_SANITIZACAO_FINAL.md` | correção documental de contagens (FASE 14.1) | **C — documentação** |
| `front/README.md` | seção "Publicação" com URL final e link para `DEPLOY_PAGES.md` | **C — documentação** |

`git diff --stat`: 813 inserções e 47 remoções no total. Há um aviso do Git em
`front/tests/rotas.test.js` sobre LF sendo convertido para CRLF — a alteração é
de conteúdo, mas o diff pode incluir mudança de finais de linha.

### 3.2 Arquivos não rastreados

| Arquivo | Categoria |
|---|---|
| `.github/workflows/publicar.yml` | **A — publicação** (núcleo) |
| `front/scripts/validar-producao.js` | **A — publicação** (gate R-01) |
| `front/public/.nojekyll` | **A — publicação** (artefato) |
| `front/tests/validar-producao.test.js` | **D — testes** (17 testes) |
| `docs/DEPLOY_PAGES.md` | C — documentação |
| `docs/RELATORIO_FASE14_AUDITORIA_INDEPENDENTE_FINAL.md` | C — documentação |
| `docs/RELATORIO_FASE14_1_FECHAMENTO_RESSALVAS.md` | C — documentação |
| `docs/RELATORIO_FASE14_2_DIAGNOSTICO_GENERALIZACAO.md` | C — documentação |
| `docs/RELATORIO_FASE15_PREPARACAO_GITHUB_PAGES.md` | C — documentação |
| `docs/RELATORIO_FASE15_1_PREPARACAO_PUBLICACAO.md` | C — documentação |
| `docs/RELATORIO_FASE15_2_IMPLEMENTACAO_LOCAL.md` | C — documentação |
| `docs/RELATORIO_FASE15_3_CONTENCAO_REMOTA.md` | C — documentação |
| `docs/RELATORIO_FASE15_4A_RENOMEACAO.md` | C — documentação |
| `docs/RELATORIO_FASE15_4B_CRIACAO_PRODUCAO.md` | C — documentação |
| `docs/RELATORIO_FASE15_5_PREPARACAO_PAGES.md` | C — documentação |
| `docs/RELATORIO_FASE15_6_VALIDACAO_WORKFLOW.md` | C — documentação |
| `docs/RELATORIO_FASE15_7_CRIACAO_DEV.md` | C — documentação |
| `docs/RELATORIO_FASE15_8_TRANSFERENCIA_DEV.md` | C — documentação |
| `docs/RELATORIO_FASE15_9_AUTENTICACAO_DEPLOY.md` | C — documentação |

O relatório desta FASE 15.10 é mais um arquivo C gerado nesta auditoria e
também ficará não rastreado.

### 3.3 Consolidação por categoria

| Categoria | Quantidade | Arquivos | Podem ser incorporados depois? |
|---|---:|---|---|
| **A — necessária para publicação** | 6 | workflow, `package.json`, `vite.config.js`, `rotas.js`, `validar-producao.js`, `.nojekyll` | **Sim, em primeiro lugar**, com autorização expressa |
| **B — necessária para segurança** | 0 (exclusivos) | o gate R-01 está no arquivo A `validar-producao.js` | tratado dentro da camada A |
| **C — documentação** | 19 | diário, 15 relatórios, 2 docs de deploy e README | **A critério**, em commit separado; não é necessária ao deploy |
| **D — testes** | 2 | `tests/rotas.test.js`, `tests/validar-producao.test.js` | **Sim, recomendável**, em commit separado |
| **E — melhorias não relacionadas** | 0 | nenhuma identificada | — |
| **F — temporários/evidências** | 0 | nenhum dentro da cópia; evidências ficam em `%TEMP%\opencode\fase15_*_evidencias` | — |

**Não presumir autorização:** nenhum dos 27 arquivos foi incorporado. A
classificação acima é apenas diagnóstico; a inclusão de qualquer camada exige
autorização posterior específica. `front/dist/` e `front/node_modules/`
**nunca** devem ser commitados — ambos estão protegidos por `.gitignore`
(linhas 66 e 65, respectivamente), confirmado por `git check-ignore -v`.

---

## 4. Auditoria específica do workflow

Arquivo: `.github/workflows/publicar.yml` (138 linhas, 10 etapas).

| Item verificado | Resultado |
|---|---|
| Existe na cópia local? | **Sim** |
| Está rastreado (`git ls-files`)? | **Não** — é `??` |
| Existe no HEAD local? | **Não** — `git cat-file -e HEAD:.github/workflows/publicar.yml` falhou |
| Existe no remoto? | **Não** — API de workflows retornou `total_count=0`; a árvore recursiva do HEAD remoto (269 caminhos) não contém `.github/` |
| Contém a validação R-01? | **Sim, indireta e correta.** Etapa "Validar configuracao de producao" executa `npm run check:producao`, que aponta para `scripts/validar-producao.js`. O script rejeita URL não HTTPS, host fora de `<ref>.supabase.co`, porta, caminho, query, fragmento e credenciais na URL; rejeita `sb_secret_`, `sb_temp_`, `service_role`, `authenticated` e JWT com `role` diferente de `anon`; aceita `sb_publishable_<base64url>` e JWT legado `typ=JWT`/`alg=HS256`/`role=anon`. Não imprime valores. |
| Usa `PAGES_DEPLOY_TOKEN`? | **Sim**, exclusivamente em `token: ${{ secrets.PAGES_DEPLOY_TOKEN }}` na etapa de checkout do destino |
| Destino correto? | **Sim** — `repository: andreperez27/anperez_condominios`, `git push origin HEAD:main` |
| Publica exclusivamente `dist/`? | **Sim** — a etapa "Substituir conteudo somente pelo dist/" remove todo conteúdo de `site/` exceto `.git` e copia `front/dist/.`; o artefato atual tem 17 arquivos e `index.html`/`404.html` com SHA-256 `ED4143D3…D690F` idênticos |
| Credenciais literais? | **Nenhuma.** Varredura encontrou 0 ocorrências de `ghp_`, `github_pat_`, `gho_`, `ghs_`, `sb_secret_`, `sb_temp_`, `eyJ`, `-----BEGIN`, `password` ou `senha:`. A única ocorrência de `service_role` é a palavra no comentário "Nunca usar service_role", não um valor |
| Estrutura válida? | **Sim.** Parse YAML com `yaml.BaseLoader` bem-sucedido; chaves de topo `name, on, permissions, concurrency, jobs`; gatilhos `push` e `workflow_dispatch`; `permissions: contents: read`; job `publicar` com 10 etapas nomeadas |
| Permissões do `GITHUB_TOKEN` | **Mínimas** — somente `contents: read` |
| Outras verificações | `concurrency` com `cancel-in-progress: false`; checkout do destino com `clean: true`; verificação de artefato rejeita base com maiúcula e arquivos `.sql`, `.md`, planilhas, `.env`, chaves e testes; `actions/setup-node@v4` com Node 24 |

**Conclusão:** o workflow está tecnicamente correto e pronto, mas é **inerte**
porque nunca entrou no repositório. O problema não é o conteúdo — é a ausência
do arquivo no `HEAD`.

### 4.1 Dependências de arquivos locais não rastreados

O workflow depende diretamente de três arquivos que hoje **não estão no
remoto**:

1. `.github/workflows/publicar.yml` — o próprio workflow;
2. `front/scripts/validar-producao.js` — executado por `check:producao` (R-01);
3. `front/public/.nojekyll` — copiado pelo Vite para `dist/.nojekyll`, que a
   etapa "Verificar artefato" exige com `test -f dist/.nojekyll`.

Se apenas o YAML for enviado, o job falhará no gate de produção
(`Cannot find module .../validar-producao.js`) ou na verificação do artefato.
Por isso a lista mínima não pode ser de um arquivo só.

Dependências já rastreadas e que não precisam de inclusão:
`front/package-lock.json` (`cache-dependency-path` e `npm ci`),
`front/scripts/verifica-front.mjs` (`check:ambiente` e `check:segredos`),
`front/scripts/gerar-404.mjs` (geração do `404.html`) e `front/src/**`.

---

## 5. Lista mínima para habilitar o deploy

Hash SHA-256 registrado no momento da auditoria, para conferência posterior:

| # | Arquivo | Motivo | SHA-256 |
|---|---|---|---|
| 1 | `.github/workflows/publicar.yml` | define o job e a publicação | `6358E3FE0446ABAB27E84A7C4ABE9A614531362BA38662FDF6BCF831CC421837` |
| 2 | `front/package.json` | expõe `check:producao` e `build` | `561E14A982D3162A7DDDE3A1DD58C6A2F240FE91DE37FA17819FC4529C56A998` |
| 3 | `front/vite.config.js` | base `/anperez_condominios/` | `1BD36E5CB069EB02B5E73CCAD119D9A48FBAA877CAEC14BCC460F564C65A8D69` |
| 4 | `front/src/lib/rotas.js` | `BASENAME` coerente com o build | `B3EED91EBCCFDEF091101C90D80BFAA2D4B93DFEEF4649AF5C54DD85BD97D352` |
| 5 | `front/scripts/validar-producao.js` | gate R-01 | `58842048DED6C48E4EB1BB3B8F319E9788FC92EE38FE3D8A05A92F6AD832ECCD` |
| 6 | `front/public/.nojekyll` | garante `dist/.nojekyll` | `E3B0C44298FC1C149AFBF4C8996FB92427AE41E4649B934CA495991B7852B855` (arquivo vazio) |

`front/package-lock.json` não foi modificado e já está rastreado. Nenhum
valor de secret ou `.env` faz parte desta lista.

---

## 6. Plano de sincronização recomendado — NÃO EXECUTADO

1. Obter autorização expressa para a camada A (6 arquivos da §5). Não usar
   `git add -A`, `git add .` nem `git commit -a`.
2. Adicionar **somente** os 6 caminhos explícitos da §5. Conferir com
   `git diff --cached --name-status` e `git diff --cached --check`.
3. Confirmar que o staged não contém `front/dist/`, `.env`, documentação,
   testes, `logo.png`, planilhas ou evidências.
4. Registrar o novo HEAD/TREE local e comparar os hashes da §5 antes do commit.
5. `git commit` com mensagem descritiva, sem `--amend` e sem reescrita.
6. Verificar se o remoto continua em `85f8dd5…` (por exemplo,
   `git ls-remote origin refs/heads/main`). Se houver divergência, parar e
   investigar. Se estiver igual, aplicar com `git push origin HEAD:refs/heads/main`
   — sem `--force`.
7. Validar no remoto: `actions/workflows` com `total_count >= 1`, conteúdo de
   `.github/workflows/publicar.yml` no novo HEAD, TREE atualizado e árvore com
   os 6 arquivos presentes.
8. Só após isso, configurar `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY` e
   `PAGES_DEPLOY_TOKEN` no repo dev (FASE 15.9, §7), desativar Actions no repo
   público e disparar `workflow_dispatch` — tudo depende de autorização própria.
9. Em commits separados e com autorização distinta: camada D (2 testes) e, se
   desejado, camada C (documentação). A camada C dev permanecerá apenas no
   repositório privado; nenhuma documentação vai para o site público.

---

## 7. Riscos e pendências

| ID | Risco / pendência | Situação |
|---|---|---|
| D-01 | Workflow ausente no remoto (`total_count=0`) | causa raiz confirmada; correção planejada na §6, não executada |
| D-02 | TREE de 42 caracteres no enunciado | corrigido para o valor de 40 caracteres validado em três fontes (§2) |
| D-03 | Três arquivos não rastreados são dependências diretas do job | listados na §4.1 e na §5 |
| D-04 | `VITE_SUPABASE_URL` e `VITE_SUPABASE_ANON_KEY` ausentes no dev | o gate `check:producao` interromperia o build mesmo com o workflow presente |
| D-05 | `PAGES_DEPLOY_TOKEN` ausente (R-02) | sem credencial de escrita no repo público |
| D-06 | R-03: `check:segredos` chama `check:ambiente` e ignora `--segredos` | o passo não é um gate real de segredos |
| D-07 | Actions habilitadas no repo público | recomendação de desativar permanece pendente |
| D-08 | Finais de linha de `front/tests/rotas.test.js` (LF→CRLF) | risco apenas de diff ruidoso; não afeta o deploy |
| D-09 | R-08, R-09 e R-12 pendentes | Supabase, decisão sobre `logo.png` e Pages do repo público |
| D-10 | Qualquer sincronização com `git add -A` incorporaria documentação de segurança e testes sem autorização | mitigada pelo plano de `add` explícito da §6 |

Nenhum dado real do condomínio foi encontrado nas divergências; as alterações
são de código, configuração de publicação e documentação já revisada nas fases
anteriores.

---

## 8. Encerramento

A origem e a integridade do histórico foram confirmadas: local e remoto estão
exatamente no mesmo `HEAD`, `TREE`, 50 commits e 238 arquivos rastreados. As 27
divergências da árvore de trabalho estão integralmente inventariadas e
classificadas. O workflow está correto, validado e **inerente ao remoto**; a
causa é a ausência do arquivo no `HEAD`, não um defeito de conteúdo. O plano de
sincronização foi definido com lista mínima de 6 arquivos e etapas de
verificação. Nenhuma etapa do plano foi executada.

**Classificação: APROVADA.** Execução interrompida; remoto não sincronizado
nesta fase.
