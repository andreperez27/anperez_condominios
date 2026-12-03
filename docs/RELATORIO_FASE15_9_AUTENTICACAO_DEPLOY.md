# Relatório da FASE 15.9 — Auditoria da autenticação de deploy

**Data:** 19/11/2026. **Janela da auditoria:** aproximadamente `18:50` a `18:58-03:00`.
**Classificação: CONCLUÍDA.** Auditoria, avaliação e documentação executadas.

> **Nenhuma credencial foi criada, revogada ou alterada. Nenhum secret ou
> variable foi configurado. Nenhum valor de credencial foi lido, impresso ou
> registrado. Nenhum workflow foi alterado. Não houve commit, push, criação de
> branch, alteração remota, ativação de Pages, publicação do `dist/`, alteração
> no Supabase ou modificação do repositório arquivado.**

---

## 1. Objetivo e limites

A FASE 15.9 autorizou somente: auditar o workflow de publicação, verificar a
autenticação cross-repository, avaliar o Fine-grained PAT, definir o
privilégio mínimo, confirmar que o escopo de escrita fica restrito ao
repositório de produção, identificar os secrets e variables necessários,
elaborar instruções seguras e documentar o resultado.

Estiveram fora do escopo, e **não foram executadas**: criação, revogação ou
alteração de PAT; configuração de secrets ou variables; push, commit e
alterações remotas; criação de branches; alteração de Pages; publicação do
artefato; alterações no Supabase; reescrita de histórico; e modificação do
workflow. Se a auditoria apontasse necessidade de alteração, ela deveria ser
apenas recomendada para autorização posterior — foi exatamente o que ocorreu
(§8 e §9).

A publicação continua dependendo de autorização expressa separada. As
pré-condições R-02, R-08, R-09 e R-12 permanecem pendentes.

---

## 2. Metodologia e fontes

| Fonte | Uso |
|---|---|
| `.github/workflows/publicar.yml` na cópia sanitizada | leitura integral das 138 linhas |
| API REST do GitHub via `gh api` | metadados dos repositórios, lista de nomes de secrets/variables, árvore do HEAD remoto, workflows e permissões de Actions |
| `git rev-parse`, `git ls-files`, `git diff --cached` | HEAD local, árvore, contagem de arquivos e staging |
| Documentação oficial do GitHub | [criação e tipos de PAT](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/creating-a-personal-access-token), [permissões de PAT fino](https://docs.github.com/en/rest/authentication/permissions-required-for-fine-grained-personal-access-tokens), [GITHUB_TOKEN](https://docs.github.com/en/actions/security-for-github-actions/security-guides/automatic-token-authentication), [README do `actions/checkout`](https://github.com/actions/checkout), [fontes de publicação do Pages](https://docs.github.com/en/pages/getting-started-with-github-pages/configuring-a-publishing-source-for-your-github-pages-site) |

Todas as consultas de secrets e variables usaram filtros que retornam
**somente nomes**. Quando a lista veio vazia, o resultado foi registrado como
"ausente". Nenhum endpoint que devolve valor de secret foi chamado.

---

## 3. Auditoria do workflow `publicar.yml`

O arquivo existe apenas na cópia isolada e **não está rastreado** (§8, C-01).
A análise abaixo é do conteúdo local.

| Etapa | Credencial | Efeito | Avaliação |
|---|---|---|---|
| Gatilhos `push` em `main` e `workflow_dispatch` | nenhuma | dispara a publicação | adequado; permite disparo manual controlado |
| `permissions: contents: read` | `GITHUB_TOKEN` | leitura do repositório de origem | **mínimo correto**; nenhuma escrita é concedida ao token padrão |
| `actions/checkout@v4` | `GITHUB_TOKEN` implícito | baixa o código-fonte do repo dev | correto |
| `npm ci`, `check:ambiente`, `check:segredos`, `check:producao`, `build` | nenhuma | valida e compila | `check:producao` usa `vars.VITE_SUPABASE_URL` e `secrets.VITE_SUPABASE_ANON_KEY` sem imprimir valores; ver R-03 em §8 |
| Verificação do artefato | nenhuma | confirma `index.html`, `404.html`, `.nojekyll`, `assets/` e base `/anperez_condominios/`, e rejeita arquivos indevidos | correto; não publica nada |
| `actions/checkout@v4` com `repository: andreperez27/anperez_condominios`, `path: site` | `secrets.PAGES_DEPLOY_TOKEN` | clona o repositório público de destino | ponto de autenticação cross-repository; ver §5 |
| Substituição do conteúdo de `site/` pelo `front/dist/` | nenhuma | deixa o repo público com somente o artefato | correto; `.git` preservado |
| `git add`, `git commit`, `git push origin HEAD:main` | token persistido pelo `checkout` | publica o build na branch `main` do repo público | correto; usa a credencial do passo anterior |

**Conclusão da auditoria:** não há credencial literal no workflow. A
separação de funções está correta — o `GITHUB_TOKEN` lê o código e o token
dedicado escreve no destino. Nenhuma alteração ao workflow é necessária para
a autenticação em si; a única pendência relacionada é a ausência do arquivo
no remoto (C-01).

---

## 4. Estado real observado nos repositórios

| Item | `anperez_condominios_dev` | `anperez27/anperez_condominios` | `anperez_condominios_arquivo` |
|---|---|---|---|
| Visibilidade | privado | público | privado |
| Conteúdo | 50 commits, HEAD `85f8dd5022c43331f28f45fad116d93d3cae248e`, 269 caminhos na árvore remota | vazio (`size=0`) | inalterado (`size=2129`) |
| Workflows no remoto | **0** (`total_count=0`) | não aplicável | não aplicável |
| Secrets | **nenhum listado** | nenhum listado | não consultado |
| Variables | **nenhuma listada** | nenhuma listada | não consultado |
| Actions | `enabled=true`, `allowed_actions=all` | `enabled=true`, `allowed_actions=all` | não consultado |
| GitHub Pages | `has_pages=false` | `has_pages=false` | `has_pages=false` |
| `pushed_at` (API) | `2026-11-19T20:08:34Z` | `2026-11-19T19:28:31Z` | `2026-11-14T22:48:36Z` |

Estado local preservado: HEAD e árvore iguais aos do remoto dev, 50 commits,
238 arquivos rastreados, staging vazio, único remoto `origin` apontando para o
repo dev. A documentação das fases 15.5 a 15.9, o validador de produção, seus
testes e o workflow continuam **não commitados**.

**Credencial do CLI:** o `gh` 2.101.0 está autenticado como `andreperez27` com
um token OAuth `gho_…` e escopos clássicos `gist`, `read:org`, `repo` e
`workflow`. Trata-se da sessão interativa do CLI, com acesso amplo — **não é
um PAT fino e não deve ser reutilizado** como `PAGES_DEPLOY_TOKEN`. Nenhum PAT
foi criado nesta fase.

---

## 5. Método de deploy e autenticação cross-repository

O deploy não usa uma action de Pages nem o `GITHUB_TOKEN`: ele publica por
**push Git** na branch `main` do repositório público.

1. O `actions/checkout@v4` com `repository:` e `token:` clona o repositório de
   destino em `site/`. A documentação do action estabelece que o token é
   gravado na configuração local do Git e removido na limpeza do job — é por
   isso que o `git -C site push` subsequente funciona sem outra credencial.
2. O `GITHUB_TOKEN` padrão é emitido para o repositório **da execução** (o
   dev). Mesmo com `permissions: contents: read`, ele não habilita escrita em
   outro repositório. Por isso é necessário um token dedicado.
3. O token dedicado é lido exclusivamente de `secrets.PAGES_DEPLOY_TOKEN`,
   configurado no repositório **privado de desenvolvimento**. Nenhuma
   credencial é passada por `vars.*`, por arquivo ou por literal no YAML.
4. A escrita final (`git push origin HEAD:main`) depende apenas da permissão
   de conteúdos com escrita no repositório público de destino.

---

## 6. Fine-grained PAT — avaliação e privilégio mínimo

**Avaliação: apropriado e recomendado.** A documentação oficial recomenda
PATs finos no lugar dos clássicos sempre que possível, e traz como exemplo
exato deste caso um token com `contents:write` para "push access to
repositories". O modelo clássico com escopo `repo` foi **rejeitado**: ele daria
acesso a todos os repositórios pessoais do usuário, contrariando o princípio
de privilégio mínimo. Para automação de longo prazo, uma GitHub App seria
ainda mais adequada, mas isso fica fora desta fase.

Configuração a ser adotada **quando houver autorização expressa** (nada disso
foi executado):

| Campo | Valor | Justificativa |
|---|---|---|
| Nome | `anperez-pages-deploy` | identifica a finalidade única |
| Descrição | "Somente publicação do artefato no repositório público" | rastreabilidade sem valor sensível |
| Resource owner | `andreperez27` (conta pessoal) | o repositório de destino pertence à conta, não a organização |
| Repository access | **Only select repositories** → exclusivamente `andreperez27/anperez_condominios` | nenhum acesso de escrita ao dev, ao arquivo ou a qualquer outro repositório |
| Permissão de repositório | **Contents: Read and write** | necessária para `git push`, criação de blob/árvore/commit e atualização da ref `refs/heads/main`; `write` já inclui `read` |
| Metadata | **Read** (implícita/obrigatória) | faz parte de todo PAT fino; não é um privilégio adicional concedido aqui |
| Expiração | 30 a 90 dias, com rotação registrada | evita credencial perpétua; nunca "sem expiração" |
| Onde guardar | Secret `PAGES_DEPLOY_TOKEN` no repo **dev** | o repo público não precisa de nenhum secret |

**Não conceder:** `Actions`, `Administration`, `Pages`, `Secrets`, `Variables`,
`Workflows`, `Issues`, `Pull requests`, `Checks`, `Deployments`, `Webhooks`,
`Packages`, permissões de organização ou qualquer permissão de conta. O push
deste workflow não altera configuração do Pages, não dispara workflows e não
lê segredos do destino — apenas conteúdo e refs.

**Ressalva documental:** a própria documentação do GitHub informa que tokens
finos sempre incluem leitura somente-leitura de repositórios públicos. Isso é
inerente ao modelo; o que este desenho garante é que a **escrita** fica
restrita a `andreperez27/anperez_condominios`.

---

## 7. Inventário de secrets e variables (somente nomes)

| Nome | Tipo | Repositório | Estado observado | Finalidade |
|---|---|---|---|---|
| `VITE_SUPABASE_URL` | Variable | dev | **ausente** | URL HTTPS do Supabase usada no build e no gate `check:producao` |
| `VITE_SUPABASE_ANON_KEY` | Secret | dev | **ausente** | chave anon/public; termina no bundle, proteção feita por RLS e grants |
| `PAGES_DEPLOY_TOKEN` | Secret | dev | **ausente** (R-02) | PAT fino da §6, usado no checkout cross-repository |
| `GITHUB_TOKEN` | automático | dev | disponível na execução | somente leitura do código-fonte |

Nenhum valor foi lido, exibido, copiado ou gravado. Nenhum `.env` com valor
real foi criado. O repositório público não possui secrets nem variables e
deve permanecer assim.

---

## 8. Constatações e divergências

| ID | Constatação | Impacto |
|---|---|---|
| C-01 | **O workflow não existe no repositório dev remoto.** A API retornou `total_count=0`; a árvore do HEAD `85f8dd5…` tem 269 caminhos e nenhum começa com `.github/`; o arquivo local está não rastreado. O histórico transferido na FASE 15.8 não contém `publicar.yml`. | **Bloqueio operacional:** não há workflow para disparar. Corrigir somente com autorização posterior (§9, item 1). |
| C-02 | R-02 aberta: `PAGES_DEPLOY_TOKEN` ausente. | Sem publicação por workflow. |
| C-03 | `VITE_SUPABASE_URL` e `VITE_SUPABASE_ANON_KEY` ausentes. | Mesmo com o workflow presente, o gate `check:producao` interromperia o build. |
| C-04 | Actions estão habilitadas no repositório público (`enabled=true`, `allowed_actions=all`), contrariando a recomendação do `DEPLOY_PAGES.md` de mantê-las desativadas. | Superfície desnecessária; desativar por autorização posterior. |
| C-05 | R-03 permanece: `npm run check:segredos` chama o mesmo script de `check:ambiente` e ignora `--segredos`. | O passo "Validar código e segredos" não é um gate real de segredos. |
| C-06 | O token `gho_…` do `gh` CLI é OAuth de escopo clássico amplo. | Não usar como token de deploy; manter separado do PAT fino. |
| C-07 | Ações referenciadas por tag (`@v4`) e `sha_pinning_required=false`. | Rastrear para fase futura de endurecimento; não alterar agora. |
| C-08 | `actions/checkout@v4` roda em Node 20 enquanto o projeto usa Node 24. | Compatível; eventual atualização do action fica fora desta fase. |
| C-09 | R-08 (Site URL, redirects e CORS do Supabase), R-09 (`logo.png`) e R-12 (Pages do repo público) continuam pendentes. | Fora do escopo desta fase; listadas apenas para contexto. |

A divergência C-01 contradiz a expectativa registrada no resumo da FASE 15.8
e deve ser tratada como **fato verificado**: duas consultas independentes
(API de workflows e árvore Git recursiva do HEAD remoto) retornaram zero
workflows.

---

## 9. Recomendações para autorização posterior

Nenhuma foi executada. Todas exigem autorização expressa em fase própria.

1. **Autorizar o commit do `.github/workflows/publicar.yml`** no repositório
   dev, resolvendo C-01. Sem isso, qualquer configuração de credencial seria
   inútil.
2. **Criar o PAT fino** exatamente conforme a §6, com escopo de escrita
   restrito a `andreperez27/anperez_condominios` e validade curta.
3. **Configurar os três itens da §7 no repositório dev**, sem armazenar
   valores em arquivos versionados e sem imprimir valores em logs.
4. **Desativar Actions no repositório público** (C-04).
5. **Corrigir R-03** para que `check:segredos` executem uma verificação real.
6. **Concluir R-08, R-09 e R-12** antes de qualquer publicação: Supabase,
   decisão sobre `logo.png` e ativação do Pages com fonte `main / (root)`.
7. **Disparar o workflow com `workflow_dispatch`** e validar a URL final,
   assets, deep links, login, console e o SHA publicado — com navegador novo,
   para descartar cache.
8. **Registrar o SHA publicado como "último bom"** e manter a rotação do
   token; em caso de vazamento, revogar, emitir novo token de escopo único,
   atualizar o secret e re-disparar.

---

## 10. Encerramento

A autenticação de deploy foi **auditada e especificada**, com privilégio
mínimo definido e nenhum segredo criado ou exposto. O desenho é adequado,
mas a execução está bloqueada por C-01, C-02 e C-03. A publicação **não** foi
autorizada e **não** foi realizada. Execução interrompida aqui.
