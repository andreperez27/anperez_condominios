# Relatório da FASE 15.12 — Configuração de Secrets e Variables

**Data:** 20/11/2026. **Janela do diagnóstico:** aproximadamente `09:00` a `09:15-03:00`.
**Classificação: APROVADA COM RESSALVAS.** Diagnóstico e auditoria concluídos;
a configuração efetiva depende de ação manual do usuário, pois nenhum dos três
valores está disponível e a criação do PAT é proibida nesta fase.

> **Nenhum valor de secret, token, chave ou credencial foi lido, impresso,
> registrado, armazenado ou copiado.** As consultas à API retornaram apenas
> nomes, existência e datas. Nenhum secret ou variable foi criado nesta fase.
> Nenhum arquivo `.env` real foi criado. Nenhum commit ou push foi executado.

---

## 1. Estado inicial

| Item | Resultado |
|---|---|
| Repositório de desenvolvimento | `andreperez27/anperez_condominios_dev` (privado) |
| Branch | `main` |
| HEAD remoto | `50e31fce1413229f690b7408ceaa2d145b3aeaf0` |
| HEAD local | `50e31fce1413229f690b7408ceaa2d145b3aeaf0` |
| TREE local | `2376d9fc611d87caf29af8996b8fe7161698351a` |
| Workflow | `.github/workflows/publicar.yml`, ativo, 138 linhas, blob `0db977be…` idêntico ao local |
| Permissões do usuário no repo | `admin=true`, `push=true`, `pull=true` |
| GitHub Pages (dev) | `has_pages=false` |
| Repositório público | `andreperez27/anperez_condominios`, público, tamanho 0, `has_pages=false` |
| Repositório arquivado | privado, tamanho 2129, `has_pages=false` |
| Supabase | não modificado nesta fase |
| `.env` no projeto | somente `front/.env.example` (sem valor real) |
| Variáveis de ambiente do processo | nenhuma das relevantes definida |

---

## 2. Secrets e Variables identificados

### 2.1 Estado atual (somente nomes e datas)

| Nome | Tipo esperado | Estado | Nome/data |
|---|---|---|---|
| `PAGES_DEPLOY_TOKEN` | Repository Secret | **ausente** | nenhum |
| `VITE_SUPABASE_ANON_KEY` | Repository Secret | **ausente** | nenhum |
| `VITE_SUPABASE_URL` | Repository Variable | **ausente** | nenhum |

A API retornou `total_secrets=0` e `total_variables=0`. Nenhum valor foi
consultado. Não existe secret ou variable a auditar ou mascarar.

### 2.2 Variable ou Secret?

A arquitetura atual do workflow já define a separação, e ela deve ser mantida:

| Nome | Forma | Justificativa |
|---|---|---|
| `VITE_SUPABASE_URL` | **Repository Variable** (`vars.`) | é um endereço público do projeto; não é credencial. Fica em `vars` e não é mascarada em log, o que é aceitável para uma URL. |
| `VITE_SUPABASE_ANON_KEY` | **Repository Secret** (`secrets.`) | embora a chave `anon`/`publishable` seja pública por natureza e termine no bundle, o workflow a lê de `secrets` para evitar exposição em logs e manter a separação explícita. |
| `PAGES_DEPLOY_TOKEN` | **Repository Secret** (`secrets.`) | credencial de escrita no repositório público; nunca pode ser exposta. |

**Nunca** usar `service_role`, `sb_secret_` ou qualquer chave administrativa no
frontend. A chave pública só é aceitável porque a proteção real é feita por RLS,
grants e RPCs no banco — a publicidade da chave não torna os dados seguros por
si só.

---

## 3. `PAGES_DEPLOY_TOKEN` — situação e requisitos

**Estado:** ausente. **Não foi criado** nesta fase, conforme a proibição
explícita. A API de listagem de PATs finos do usuário retornou `HTTP 404` com a
credencial atual, portanto **não foi possível verificar** a existência de um PAT
fino prévio. O `gh` está autenticado com um token OAuth `gho_…` de escopos
clássicos (`gist`, `read:org`, `repo`, `workflow`), que **não deve ser
reutilizado** como token de deploy por ter acesso amplo.

Especificação obrigatória do token a ser criado pelo usuário:

| Campo | Valor |
|---|---|
| Tipo | **Fine-grained personal access token** (não classic) |
| Resource owner | `andreperez27` (conta pessoal) |
| Repository access | **Only select repositories** → somente `andreperez27/anperez_condominios` |
| Repository permission | **Contents: Read and write** |
| Repository permission | **Metadata: Read** (implícita/obrigatória) |
| Expiration | 30 a 90 dias, com rotação registrada |
| Acesso ao repo dev, ao arquivado ou a qualquer outro repo | **nenhum** |

Não conceder `Actions`, `Administration`, `Pages`, `Secrets`, `Variables`,
`Workflows`, `Issues`, `Pull requests`, `Checks`, `Deployments`, `Webhooks` ou
permissões de conta/organização.

### 3.1 Instruções seguras para o usuário

1. Acesse **GitHub → Settings → Developer settings → Personal access tokens →
   Fine-grained tokens → Generate new token**.
2. Preencha nome (ex.: `anperez-pages-deploy`), expiração e descrição.
3. Em **Resource owner**, selecione `andreperez27`.
4. Em **Repository access**, escolha **Only select repositories** e marque
   **apenas** `andreperez27/anperez_condominios`.
5. Em **Repository permissions**, defina **Contents: Read and write**.
   **Metadata: Read** é implícita.
6. Gere o token e copie-o **uma única vez** — ele não será exibido novamente.
7. No repositório **dev**, vá em **Settings → Secrets and variables → Actions →
   Secrets → New repository secret**, nome **`PAGES_DEPLOY_TOKEN`**, cole o
   valor e salve.

**Não envie o token pelo chat, não o grave em arquivo e não o inclua em
documento algum.** A interface do GitHub é o canal seguro.

Alternativa por CLI, com prompt interativo (o valor não aparece no histórico
nem no chat):

```powershell
gh secret set PAGES_DEPLOY_TOKEN -R andreperez27/anperez_condominios_dev
```

---

## 4. Variables e Secrets do Supabase

**Estado:** ambos ausentes. Também dependem de ação do usuário, porque os
valores reais do projeto hospedado não estão disponíveis nesta cópia e a fase
proíbe criar `.env` real ou armazenar credenciais.

| Nome | Forma | Instrução |
|---|---|---|
| `VITE_SUPABASE_URL` | Variable | **Settings → Secrets and variables → Actions → Variables → New repository variable**. Valor: a URL HTTPS do projeto hospedado, sem caminho, query ou barra final, no formato `https://<project-ref>.supabase.co`. A URL de referência está em `docs/DEPLOY_PAGES.md`. |
| `VITE_SUPABASE_ANON_KEY` | Secret | **Secrets → New repository secret**. Valor: a chave **anon** ou **publishable** (`sb_publishable_…`) do **mesmo** projeto Supabase. Nunca `service_role` nem `sb_secret_`. |

Alternativa por CLI, também com prompt seguro:

```powershell
gh variable set VITE_SUPABASE_URL -R andreperez27/anperez_condominios_dev
gh secret set VITE_SUPABASE_ANON_KEY -R andreperez27/anperez_condominios_dev
```

**Validação de correspondência:** o gate local valida formato e host, mas não
consulta o Supabase. A correspondência real entre URL e chave só será
comprovada no primeiro login de teste, após a publicação — ou por uma
verificação de leitura no projeto, que **não** foi feita nesta fase para não
alterar nem consultar o Supabase.

---

## 5. Auditoria do workflow

Auditoria feita sobre o arquivo **remoto** (`blob 0db977be…`, idêntico ao local):

| Item | Resultado |
|---|---|
| `PAGES_DEPLOY_TOKEN` usado corretamente | ✓ `token: ${{ secrets.PAGES_DEPLOY_TOKEN }}` no checkout do destino |
| Variables Supabase usadas corretamente | ✓ `vars.VITE_SUPABASE_URL` e `secrets.VITE_SUPABASE_ANON_KEY` no gate e no build |
| R-01 antes do build | ✓ etapa "Validar configuracao de producao" executa `npm run check:producao` antes de `npm run build` |
| Falha segura com variável ausente | ✓ testado: sem variáveis, falha com "ausente" e `EXIT=1`, sem imprimir valores |
| Chave administrativa rejeitada | ✓ testado com valor **sintético**: `sb_secret_` é recusado |
| Impressão de valores sensíveis | ✓ nenhuma; o validador imprime apenas nome e motivo |
| Destino correto | ✓ `repository: andreperez27/anperez_condominios` e `git -C site push origin HEAD:main` |
| Publicação restrita a `dist/` | ✓ remove todo o conteúdo de `site/` exceto `.git` e copia `front/dist/.` |
| Permissões mínimas do `GITHUB_TOKEN` | ✓ somente `contents: read` |
| Permissões desnecessárias | ✓ nenhuma |
| Publicação de código-fonte/documentação/SQL/`.env`/histórico | ✓ não; o artefato é validado e arquivos indevidos são rejeitados |
| Credenciais literais | ✓ 0 ocorrências de `ghp_`, `github_pat_`, `gho_`, `sb_secret_`, `sb_temp_`, `eyJ`, `-----BEGIN` |

Nenhum problema impeditivo foi encontrado. O workflow não foi modificado.

---

## 6. Validações realizadas

1. **Presença:** API confirmou `total_secrets=0` e `total_variables=0`.
2. **Bloqueio seguro:** `npm run check:producao` sem variáveis falhou com
   `VITE_SUPABASE_URL: ausente` e `VITE_SUPABASE_ANON_KEY: ausente`, sem exibir
   valores (`EXIT=1`).
3. **Rejeição de chave administrativa:** valor sintético `sb_secret_…` recusado.
4. **Integridade do workflow:** blob remoto igual ao local; 138 linhas; todas as
   âncoras estruturais presentes.
5. **Menor privilégio:** usuário com `admin=true` no repo dev (necessário para
   configurar secrets); o token de deploy deverá ser restrito ao repo público.
6. **Não exposição:** nenhum valor foi lido ou impresso; nenhum `.env` real
   existe; nenhuma variável de ambiente do processo está definida.

---

## 7. Situação final

| Item | Resultado |
|---|---|
| `PAGES_DEPLOY_TOKEN` | **Pendente** — requer criação manual do PAT e inserção do secret |
| `VITE_SUPABASE_URL` | **Pendente** — requer o valor do projeto hospedado |
| `VITE_SUPABASE_ANON_KEY` | **Pendente** — requer a chave pública do mesmo projeto |
| Workflow | Presente, válido e ativo |
| R-01 | Funcional |
| Secrets | **0 configurados**, nenhum exposto |
| Variables | **0 configuradas** |
| Permissões | Mínimas no workflow; token de deploy ainda a criar |
| Supabase | **Não modificado** |
| GitHub Pages | **Ainda desativado** |
| Publicação | **Não realizada** |

---

## 8. Pendências e riscos

| ID | Pendência / risco | Observação |
|---|---|---|
| P-01 | Criar o PAT fino e configurar `PAGES_DEPLOY_TOKEN` | ação manual do usuário; sem ele o checkout do destino falha |
| P-02 | Configurar `VITE_SUPABASE_URL` e `VITE_SUPABASE_ANON_KEY` | sem elas o gate R-01 interrompe o build |
| P-03 | Validar que a chave pertence ao mesmo projeto da URL | só é possível com login de teste ou consulta ao projeto |
| P-04 | Desativar Actions no repositório público | recomendação C-04 da FASE 15.9, ainda pendente |
| P-05 | R-08, R-09 e R-12 | Supabase, `logo.png` e ativação do Pages |
| P-06 | R-03 e PD-05 | `check:segredos` não é gate real; falha preexistente em `tests/404.test.js` |
| P-07 | Rotação e revogação do PAT | definir validade curta e procedimento de troca |

Nenhum risco de exposição foi introduzido nesta fase: os valores permanecem
desconhecidos do agente e deverão ser inseridos diretamente na interface segura
do GitHub.

---

## 9. Encerramento

O diagnóstico e a auditoria estão completos e o workflow está tecnicamente
pronto. A configuração efetiva **não pôde ser concluída** porque os três valores
não estão disponíveis e a criação do PAT é expressamente proibida nesta fase. A
ação necessária é manual e está detalhada nas §3.1 e §4.

**Classificação: APROVADA COM RESSALVAS.** Nenhuma configuração foi criada,
nenhum valor foi exposto, nada foi publicado e o Supabase não foi alterado.
Execução interrompida; a FASE 15.13 não foi antecipada.
