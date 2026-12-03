# FASE 15.8 — Transferência controlada para o repositório dev

**Data:** 19/11/2026  
**Classificação:** **APROVADA**  
**Escopo:** transferência do histórico Git sanitizado da cópia isolada para `andreperez27/anperez_condominios_dev`. Nenhuma operação remota adicional, nenhuma publicação e nenhuma configuração de PAT, secrets, Supabase ou GitHub Pages.

---

## 1. Objetivo

Transferir o histórico Git sanitizado preservando exatamente:

```text
HEAD:       85f8dd5022c43331f28f45fad116d93d3cae248e
TREE:       d455cf9993c58b84b79ccbdec69b6f18bb3e70eb
Commits:    50
Rastreados: 238
```

Origem:

```text
%TEMP%\opencode\higienizacao\fase13_1_sanitizacao
```

Destino:

```text
https://github.com/andreperez27/anperez_condominios_dev.git
```

---

## 2. Pré-condições

Executadas antes de qualquer escrita remota. O verificador foi executado até obter `RESULTADO_PRECHECK=OK` às `17:08:56-03:00`.

### 2.1 Origem

| Verificação | Resultado |
|---|---|
| Raiz Git | `C:/Users/andre/AppData/Local/Temp/opencode/higienizacao/fase13_1_sanitizacao` — confere com a cópia sanitizada |
| Branch atual | `main` |
| `HEAD` | `85f8dd5022c43331f28f45fad116d93d3cae248e` |
| `TREE` | `d455cf9993c58b84b79ccbdec69b6f18bb3e70eb` |
| `git rev-list --count HEAD` | `50` |
| `git rev-list --all --count` | `50` |
| Arquivos rastreados no `HEAD` | `238` |
| Staging | vazio |
| Remotos antes da fase | `0` |
| Referências | somente `refs/heads/main` |
| Tags locais | `0` |
| `push.followTags` | não ativado |
| Hooks `pre-push`/`post-push` não-sample | nenhum |
| `git fsck --full` | `EXIT=0`, sem saída |

### 2.2 Destino

| Verificação | Resultado |
|---|---|
| Proprietário | `andreperez27` |
| Visibilidade | `private` |
| `full_name` | `andreperez27/anperez_condominios_dev` |
| `size` | `0` |
| `has_pages` | `false` |
| `git ls-remote <url>` | nenhuma referência, `EXIT=0` |
| Branches por API | nenhuma |
| Tags por API | nenhuma |
| `GET /commits` | `HTTP 409` — `Git Repository is empty.` |
| `GET /contents/` | `HTTP 404` — `This repository is empty.` |
| `GET /pages` | `HTTP 404` — `Not Found` |

### 2.3 Repositórios que não deveriam mudar

| Repositório | Estado confirmado antes do push |
|---|---|
| `andreperez27/anperez_condominios_arquivo` | privado, `size=2129`, `pushed_at=2026-11-14T22:48:36Z`, `has_pages=false`, `forks_count=0` |
| `andreperez27/anperez_condominios` | público, `size=0`, `pushed_at=2026-11-19T19:28:31Z`, `has_pages=false`, `forks_count=0` |

Todas as pré-condições foram atendidas. O push só foi executado depois disso.

---

## 3. Comandos executados

Janela da criação do remoto e do push: início `2026-11-19T17:09:20-03:00`, fim `2026-11-19T17:09:24-03:00`.

| Comando | Finalidade | `EXIT` |
|---|---|---:|
| `git remote add origin https://github.com/andreperez27/anperez_condominios_dev.git` | adicionar o único remoto autorizado | `0` |
| `git remote get-url origin` | conferir a URL | `0` |
| `git remote` | conferir que havia somente `origin` | `0` |
| `git push origin HEAD:refs/heads/main` | transferir exclusivamente `main` | `0` |

Saída relevante do push:

```text
To https://github.com/andreperez27/anperez_condominios_dev.git
 * [new branch]      HEAD -> main
```

Não foi usado `--force`, `--tags`, `--all`, `--follow-tags` nem qualquer refspec adicional.

---

## 4. Validação após a transferência

Executada até obter `RESULTADO_VALIDACAO=OK` às `17:11:44-03:00`.

### 4.1 Comparação direta

| Verificação | Origem | Destino | Conformidade |
|---|---|---|---|
| Branch | `main` | `main` (`default_branch=main`) | ✓ |
| `HEAD` | `85f8dd5022c43331f28f45fad116d93d3cae248e` | `85f8dd5022c43331f28f45fad116d93d3cae248e` | ✓ |
| `TREE` | `d455cf9993c58b84b79ccbdec69b6f18bb3e70eb` | `d455cf9993c58b84b79ccbdec69b6f18bb3e70eb` | ✓ |
| Commits | `50` | `50` | ✓ |
| Arquivos rastreados no `HEAD` | `238` | `238` blobs na árvore recursiva | ✓ |
| Tags | `0` | `0` | ✓ |
| Branches adicionais | nenhuma | nenhuma — somente `main` | ✓ |

`git ls-remote origin` retornou exatamente:

```text
85f8dd5022c43331f28f45fad116d93d3cae248e HEAD
85f8dd5022c43331f28f45fad116d93d3cae248e refs/heads/main
```

`git ls-remote --tags origin` retornou vazio.

### 4.2 Metadados remotos

| Campo | Valor |
|---|---|
| `private` | `true` |
| `visibility` | `private` |
| `owner` | `andreperez27` |
| `default_branch` | `main` |
| `has_pages` | `false` |
| `forks_count` | `0` |
| `pushed_at` | `2026-11-19T20:08:34Z` |
| `updated_at` | `2026-11-19T20:08:43Z` |

O campo `size` da API permaneceu `0` imediatamente após o push. Isso não indica falha: os endpoints `/commits`, `/git/trees/…` e o próprio `git ls-remote` confirmaram o conteúdo transferido. Registro observado como comportamento de metadados/índice do GitHub, sem impacto na aprovação.

---

## 5. Alterações não commitadas ficaram de fora

O push enviou somente os objetos já existentes no commit `85f8dd5…`. Não foram executados `git add`, `git commit`, `git stash`, `git reset` nem `git clean`.

Confirmações:

| Item | Resultado |
|---|---|
| `docs/RELATORIO_FASE15_7_CRIACAO_DEV.md` no remoto | ausente |
| `docs/RELATORIO_FASE15_6_VALIDACAO_WORKFLOW.md` no remoto | ausente |
| `front/scripts/validar-producao.js` no remoto | ausente |
| `front/tests/validar-producao.test.js` no remoto | ausente |
| `.github/workflows/publicar.yml` no remoto | ausente |
| Blob remoto de `docs/DIARIO_DE_BORDO.md` | `67ac409a8fc86adf4e57e6b18b5a0561f8bf5939` |
| Blob local no `HEAD` de `docs/DIARIO_DE_BORDO.md` | `67ac409a8fc86adf4e57e6b18b5a0561f8bf5939` |

O blob remoto corresponde à versão comprometida no `HEAD`, não às alterações documentais presentes no diretório de trabalho. Toda a documentação pendente permaneceu apenas local.

---

## 6. Outros repositórios

Após o push, os metadados foram consultados novamente:

| Repositório | Estado posterior | Conformidade |
|---|---|---|
| `anperez_condominios_arquivo` | privado, `size=2129`, `pushed_at=2026-11-14T22:48:36Z`, `has_pages=false`, `forks_count=0` | inalterado |
| `anperez_condominios` | público, `size=0`, `pushed_at=2026-11-19T19:28:31Z`, `has_pages=false`, `forks_count=0` | inalterado |

Nenhum push foi feito para esses repositórios.

---

## 7. Evidências

Diretório: `%TEMP%\opencode\fase15_8_evidencias`

| Arquivo | Conteúdo |
|---|---|
| `prechecks.ps1`, `prechecks.txt` | verificador final de pré-condições e resultado `OK` |
| `prechecks-primeira-tentativa.txt`, `prechecks-segunda-tentativa.txt` | execuções preliminares do verificador, com ajustes de normalização de caminho, contagem de saída vazia e parsing de datas |
| `dev-metadados-pre.json`, `arq-metadados-pre.json`, `prod-metadados-pre.json` | metadados antes do push |
| `push.ps1`, `push.txt` | comandos, janela de execução e `EXIT=0` do push |
| `validacao.ps1`, `validacao.txt` | verificador final de integridade e resultado `OK` |
| `validacao-primeira-tentativa.txt`, `validacao-segunda-tentativa.txt` | execuções preliminares do verificador, com ajustes no tratamento de `HEAD` do `git ls-remote` e na interpolação da URL da árvore |
| `dev-metadados-pos.json`, `arq-metadados-pos.json`, `prod-metadados-pos.json` | metadados após o push |
| `diagnostico.ps1` | diagnóstico local do parsing de metadados JSON |

As execuções preliminares dos verificadores não fizeram escrita remota: o push ocorreu somente depois de `RESULTADO_PRECHECK=OK`.

Nenhum arquivo de evidência contém segredo, credencial, token ou dado real do condomínio.

---

## 8. Estado final do Git local

```text
HEAD:       85f8dd5022c43331f28f45fad116d93d3cae248e
TREE:       d455cf9993c58b84b79ccbdec69b6f18bb3e70eb
Commits:    50
Rastreados: 238
Staging:    vazio
Tags:       0
fsck:       limpo
```

Remotos locais:

```text
origin -> https://github.com/andreperez27/anperez_condominios_dev.git
```

Não existem outros remotos. O repositório original `G:\Anperez_Condominios`, backups e quarentena não foram modificados.

A documentação desta fase e a documentação pendente das fases anteriores continuam **sem commit e sem push**.

---

## 9. Encerramento

**Classificação: APROVADA.** O push transferiu exatamente a branch `main` com os 50 commits e a árvore auditada. Os SHAs local e remoto são idênticos; não há branches adicionais nem tags no destino; os repositórios público e arquivado permanecem inalterados; nenhuma alteração não commitada foi incluída.

Execução interrompida conforme solicitado. Não houve FASE 15.9, PAT, secrets, Supabase, GitHub Pages, publicação do `dist/` nem push adicional da documentação.
