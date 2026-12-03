# FASE 15.7 — Criação do repositório privado de desenvolvimento

**Data:** 19/11/2026  
**Classificação:** **CONCLUÍDA**  
**Escopo:** exclusivamente a criação e validação de `andreperez27/anperez_condominios_dev`. Nenhuma transferência de histórico, push, commit, configuração remota adicional ou alteração na cópia isolada de desenvolvimento além desta documentação.

---

## 1. Objetivo

Criar o repositório privado e vazio que passará a ser o repositório oficial de desenvolvimento do ANPEREZ Condomínios:

```text
andreperez27/anperez_condominios_dev
```

Arquitetura desejada confirmada:

| Repositório | Finalidade | Visibilidade |
|---|---|---|
| `anperez_condominios_arquivo` | Histórico antigo | Privado |
| `anperez_condominios_dev` | Código-fonte e desenvolvimento | Privado |
| `anperez_condominios` | Artefato de produção e GitHub Pages | Público |

---

## 2. Pré-condições

Antes de qualquer criação, foi confirmado:

| Item | Comando / origem | Resultado |
|---|---|---|
| Conta autenticada | `gh api user --jq '{login,type}'` | `andreperez27`, tipo `User`, `EXIT=0` |
| Arquivado | `gh api repos/andreperez27/anperez_condominios_arquivo --jq '{...}'` | privado, `size=2129`, `pushed_at=2026-11-14T22:48:36Z`, `has_pages=false`, `forks_count=0`, `EXIT=0` |
| Produção | `gh api repos/andreperez27/anperez_condominios --jq '{...}'` | público, `size=0`, `has_pages=false`, `forks_count=0`, `EXIT=0` |
| Repo de desenvolvimento | `gh api repos/andreperez27/anperez_condominios_dev --jq '.full_name'` | `HTTP 404`, `Not Found` — inexistente |
| Repositórios da conta | `gh api "user/repos?per_page=100" --jq '.[].full_name'` | continha `anperez_condominios` e `anperez_condominios_arquivo`; não continha `_dev` |

Estado local antes da operação: `HEAD 85f8dd5…`, árvore `d455cf9…`, 50 commits, 238 arquivos rastreados, 0 remotos, staging vazio.

Como a pré-condição foi atendida, a criação prosseguiu. Se o repositório já existisse, a fase seria interrompida sem modificá-lo.

---

## 3. Comando autorizado e execução

Comando exato autorizado na FASE 15.7:

```powershell
gh repo create andreperez27/anperez_condominios_dev `
  --private `
  --description "ANPEREZ Condomínios — desenvolvimento privado"
```

Devido aos acentos na descrição, foi executado por script `.ps1` UTF-8, com o mesmo comando em uma linha:

```text
gh repo create andreperez27/anperez_condominios_dev --private --description "ANPEREZ Condomínios — desenvolvimento privado"
```

Registro local de execução:

| Campo | Valor |
|---|---|
| Início | `2026-11-19T16:58:43-03:00` |
| Fim | `2026-11-19T16:58:49-03:00` |
| Saída | `https://github.com/andreperez27/anperez_condominios_dev` |
| Código de saída | `EXIT=0` |

Metadados informados pela API:

| Campo | Valor |
|---|---|
| `created_at` | `2026-11-19T19:57:56Z` |
| `pushed_at` | `2026-11-19T19:57:58Z` |
| `updated_at` | `2026-11-19T19:57:58Z` |

Os horários locais e os carimbos da API foram registrados separadamente, conforme recebidos de cada fonte.

---

## 4. Validação por API e GitHub CLI

Janela da verificação: início `2026-11-19T16:59:25-03:00`, fim `2026-11-19T16:59:32-03:00`.

### 4.1 Metadados

`GET /repos/andreperez27/anperez_condominios_dev` — `EXIT=0`:

| Campo | Valor |
|---|---|
| `full_name` | `andreperez27/anperez_condominios_dev` |
| `owner.login` | `andreperez27` |
| `private` | `true` |
| `visibility` | `private` |
| `size` | `0` |
| `forks_count` | `0` |
| `has_pages` | `false` |
| `description` | `ANPEREZ Condomínios — desenvolvimento privado` |
| `html_url` | `https://github.com/andreperez27/anperez_condominios_dev` |

Validação adicional por GitHub CLI:

```text
gh repo view andreperez27/anperez_condominios_dev --json nameWithOwner,visibility,isPrivate,isFork,url,description,createdAt,updatedAt
```

Resultado — `EXIT=0`: `nameWithOwner=andreperez27/anperez_condominios_dev`, `visibility=PRIVATE`, `isPrivate=true`, `isFork=false`, URL e descrição conferem.

### 4.2 Repositório vazio e sem arquivos iniciais

| Verificação | Endpoint | Status HTTP | `EXIT` do `gh` | Interpretação |
|---|---|---:|---:|---|
| Commits | `GET /repos/.../commits` | `409` | `1` | `Git Repository is empty.` |
| Conteúdo da raiz | `GET /repos/.../contents/` | `404` | `1` | `This repository is empty.` |
| README | `GET /repos/.../readme` | `404` | `1` | ausente |
| LICENSE | `GET /repos/.../contents/LICENSE` | `404` | `1` | ausente |
| `.gitignore` | `GET /repos/.../contents/.gitignore` | `404` | `1` | ausente |

Os `EXIT=1` acima são o comportamento normal do `gh` para respostas HTTP de erro; são justamente os resultados esperados para um repositório vazio.

### 4.3 Pages, secrets e variables

| Verificação | Comando / endpoint | Resultado |
|---|---|---|
| GitHub Pages | `GET /repos/.../pages` | `HTTP 404`, `Not Found`; `has_pages=false` nos metadados |
| Secrets | `gh secret list --repo andreperez27/anperez_condominios_dev` | nenhum secret listado, `EXIT=0` |
| Variables | `gh variable list --repo andreperez27/anperez_condominios_dev` | nenhuma variable listada, `EXIT=0` |

Nenhum valor de secret ou variable foi impresso, copiado ou registrado.

### 4.4 Outros dois repositórios

| Repositório | Resultado pós-criação | Conformidade |
|---|---|---|
| `andreperez27/anperez_condominios_arquivo` | privado, `size=2129`, `pushed_at=2026-11-14T22:48:36Z`, `has_pages=false`, `forks_count=0`, `EXIT=0` | privado e intacto |
| `andreperez27/anperez_condominios` | público, `size=0`, `pushed_at=2026-11-19T19:28:31Z`, `has_pages=false`, `forks_count=0`, `EXIT=0` | público e vazio |

A listagem da conta passou a incluir `andreperez27/anperez_condominios_dev`, sem remoção dos demais repositórios.

---

## 5. Operações não executadas

Não foram executadas nesta fase:

- push, commit, transferência do histórico Git ou inclusão de arquivos no novo repositório;
- alterações no repositório arquivado ou no repositório público;
- criação de PAT;
- configuração de secrets ou variables;
- ativação/configuração do GitHub Pages;
- alterações no Supabase remoto, RLS, policies ou grants;
- alterações de código-fonte na cópia isolada de desenvolvimento;
- exclusões ou reescrita de histórico;
- publicação do `dist/`.

---

## 6. Evidências

Diretório: `%TEMP%\opencode\fase15_7_evidencias`

| Arquivo | Conteúdo |
|---|---|
| `usuario.json` | conta autenticada antes da criação |
| `arquivado-pre.json`, `producao-pre.json` | metadados prévios dos repositórios existentes |
| `dev-pre.txt` | resposta `404` antes da criação |
| `repos-pre.txt`, `repos-pos.txt` | listagem da conta antes e depois |
| `criar.ps1` | script UTF-8 usado para o comando autorizado |
| `horario-criacao.txt` | janela local da criação |
| `operacao-criacao.txt` | URL retornada pelo `gh repo create` |
| `horario-verificacao.txt` | janela local da verificação |
| `conta-pos.json` | conta autenticada após a criação |
| `dev-metadados.json` | metadados do repositório novo por API |
| `dev-cli.json` | validação por `gh repo view` |
| `dev-commits.txt`, `dev-contents.txt`, `dev-readme.txt`, `dev-license.txt`, `dev-gitignore.txt`, `dev-pages.txt` | status e mensagens dos endpoints de verificação |
| `dev-secrets.txt`, `dev-variables.txt` | listagens sem valores |
| `arquivado-pos.json`, `producao-pos.json` | metadados posteriores dos repositórios existentes |

Nenhum arquivo de evidência contém segredo, credencial ou dado real do condomínio.

---

## 7. Estado Git final

Verificado após a criação da documentação desta fase:

```text
HEAD:       85f8dd5022c43331f28f45fad116d93d3cae248e
TREE:       d455cf9993c58b84b79ccbdec69b6f18bb3e70eb
Commits:    50
Rastreados: 238
Remotos:    0
Staging:    vazio
fsck:       limpo
```

A alteração autorizada na cópia isolada foi somente documental: criação deste relatório e atualização do diário de bordo. Gravad **sem commit e sem push**. O repositório original `G:\Anperez_Condominios`, backups e quarentena não foram tocados.

---

## 8. Pendências

A transferência do histórico sanitizado para `anperez_condominios_dev` continua pendente e **não foi autorizada nesta fase**.

Seguem pendentes as demais ressalvas da FASE 15.5/15.6 e a decisão de publicação. Nenhuma foi tratada aqui.

---

## 9. Encerramento

**Classificação: CONCLUÍDA.** O repositório `andreperez27/anperez_condominios_dev` foi criado como privado, vazio, sem README, licença, `.gitignore`, commits, Pages, secrets ou variables. API e GitHub CLI confirmaram a configuração esperada; os repositórios arquivado e de produção permaneceram com suas visibilidades e estados anteriores.

Execução interrompida conforme solicitado. Nenhum histórico Git foi transferido e nenhuma operação remota adicional foi executada.
