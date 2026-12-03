# FASE 15.4A — Renomeação controlada do repositório antigo

**Data:** 19/11/2026
**Classificação final:** **CONCLUÍDA COM RESSALVAS**
**Alvo:** `andreperez27/anperez_condominios` → `andreperez27/anperez_condominios_arquivo`

---

## 1. Síntese

Houve duas tentativas nesta fase:

| # | Horário (-03:00) | Comando | Resultado |
|---|---|---|---|
| 1 | 16:20:00 | `gh repo edit andreperez27/anperez_condominios --name anperez_condominios_arquivo` | **falhou** — `unknown flag: --name`, `EXIT=1`. Nenhuma alteração remota. |
| 2 | 16:23:41–16:23:42 | `gh repo rename anperez_condominios_arquivo --repo andreperez27/anperez_condominios` | **sucesso** — `EXIT=0`, renomeação executada |

A segunda tentativa ocorreu somente após **autorização expressa do usuário** ao
comando alternativo. A renomeação preservou visibilidade, conteúdo e histórico.
A ressalva que impede a classificação como "CONCLUÍDA" é a persistência de um
alias do GitHub para o nome antigo (ver §7).

---

## 2. Estado anterior (medido antes da renomeação)

| Item | Valor |
|---|---|
| Conta autenticada | `andreperez27` (User) |
| Nome completo | `andreperez27/anperez_condominios` |
| Proprietário | `andreperez27` |
| Visibilidade | `private` (`visibility: private`) |
| Arquivado | não |
| Branch padrão | `main` |
| Criação | `2026-11-11T21:04:15Z` |
| Último push | `2026-11-14T22:48:36Z` |
| Forks | 0 |
| Tamanho | 2129 KB |
| Homepage declarada | `https://andreperez27.github.io/anperez_condominios/` |
| GitHub Pages | API retorna 404 — despublicado |
| Commits remotos | 5 |
| HEAD remoto | `94569ae0cb2d4ffaab2029e508ea5b0ec34a5441` |
| Árvore do HEAD | `ae303a13348ffb3752ba180360053a98c5d41a30` |

Os 5 SHAs medidos antes eram:

```text
94569ae0cb2d4ffaab2029e508ea5b0ec34a5441
ddaf8ef385d3be3f7104ffd964d7fe92a6bdf2b3
ad2881cd0e0af1b157f9d059298cac356301a209
bbac3c795c8bf3f6d40b360cf66248c2dbf4b53e
7252e22ab9164a3a462f711c749c3c3fc2842380
```

---

## 3. Pré-condições verificadas

| # | Pré-condição | Resultado |
|---|---|---|
| 1 | Consultar estado remoto atual | OK |
| 2 | Proprietário é `andreperez27` | OK |
| 3 | Repositório está privado | OK |
| 4 | GitHub Pages continua despublicado | OK — API 404 e URL 404 |
| 5 | Nome `anperez_condominios_arquivo` disponível | OK — API retornava 404 antes da renomeação |
| 6 | Repo de dev e de produção inexistentes | OK — ambos 404 |
| 7 | Estado local intacto | OK — HEAD `85f8dd5…`, árvore `d455cf9…`, 50 commits, 238 arquivos rastreados, 0 remotos, staging vazio |

As pré-condições foram verificadas **duas vezes**: antes da primeira tentativa e
novamente antes da renomeação efetiva.

---

## 4. Comandos executados e códigos de saída

### 4.1 Tentativa 1 — autorizada, inválida

```powershell
gh repo edit andreperez27/anperez_condominios `
  --name anperez_condominios_arquivo
```

- Horário: 16:20:00 -03:00
- Saída: `gh : unknown flag: --name`
- `EXIT=1`
- `gh` 2.101.0 não oferece a flag `--name` em `repo edit`
- Nenhuma chamada de escrita chegou ao GitHub

### 4.2 Tentativa 2 — autorizada, executada

```powershell
gh repo rename anperez_condominios_arquivo `
  --repo andreperez27/anperez_condominios
```

- Início: `2026-11-19T16:23:41-03:00`
- Conclusão: `2026-11-19T16:23:42-03:00`
- `EXIT=0`, sem saída de erro
- Nenhuma flag adicional, nenhum comando complementar

---

## 5. Estado posterior

| Item | Valor | Esperado | Resultado |
|---|---|---|---|
| Nome remoto | `anperez_condominios_arquivo` | `anperez_condominios_arquivo` | OK |
| Proprietário | `andreperez27` | `andreperez27` | OK |
| Visibilidade | `private` / `private: true` | privado | OK |
| Histórico Git | 5 commits, mesmos SHAs | preservado | OK |
| HEAD | `94569ae0cb2d4ffaab2029e508ea5b0ec34a5441` | inalterado | OK |
| Árvore do HEAD | `ae303a13348ffb3752ba180360053a98c5d41a30` | inalterada | OK |
| `pushed_at` | `2026-11-14T22:48:36Z` | inalterado | OK |
| `updated_at` | `2026-11-19T19:22:52Z` | mudança de metadado | OK |
| GitHub Pages | API 404 no novo nome | despublicado | OK |
| Forks | 0 | 0 | OK |
| Repo de dev | 404 | inexistente | OK |
| Repo de produção | 404 anônimo | inexistente | OK |
| Nome original | sem repositório próprio na conta, mas com alias na API | liberado | **ressalva** |

`gh repo view` confirmou: `{"isPrivate":true,
"nameWithOwner":"andreperez27/anperez_condominios_arquivo",
"url":"https://github.com/andreperez27/anperez_condominios_arquivo"}`.

SHAs após a renomeação — idênticos aos anteriores:

```text
94569ae0cb2d4ffaab2029e508ea5b0ec34a5441
ddaf8ef385d3be3f7104ffd964d7fe92a6bdf2b3
ad2881cd0e0af1b157f9d059298cac356301a209
bbac3c795c8bf3f6d40b360cf66248c2dbf4b53e
7252e22ab9164a3a462f711c749c3c3fc2842380
```

---

## 6. Evidências da API

Diretório: `%TEMP%\opencode\fase15_4b_evidencias\`

| Arquivo | Conteúdo |
|---|---|
| `usuario.json` | conta autenticada |
| `repositorio-pre.json` | metadados antes da renomeação |
| `commits-pre.txt` | 5 SHAs antes |
| `operacao.txt` | saída do comando (vazia — sucesso) |
| `horario.txt` | início e fim da operação |
| `repositorio-depois.json` | metadados do repositório renomeado |
| `repo-view.txt` | saída do `gh repo view` |
| `commits-depois.txt` | 5 SHAs depois — idênticos |
| `head-depois.json` | SHA do HEAD e da árvore |
| `nome-antigo.txt`, `nome-antigo-cabecalhos.txt` | comportamento do nome antigo |
| `repos-da-conta.txt` | lista de repositórios da conta |

Evidências da tentativa 1 permanecem em `%TEMP%\opencode\fase15_4a_evidencias\`.
Nenhuma evidência contém dado do condomínio — apenas metadados, SHAs, URLs e
códigos HTTP.

---

## 7. Confirmações e ressalvas

### 7.1 Confirmações plenas

- **Privacidade preservada:** `private: true` antes e depois.
- **Histórico preservado:** 5 commits, mesmos SHAs, mesmo HEAD e mesma árvore.
- **Conteúdo Git intacto:** nenhum push, force push, reescrita ou exclusão.
- **Pages despublicado:** API 404 no novo nome; URL antiga do Pages 404.
- **Repos dev e produção:** continuam inexistentes.
- **Redirecionamentos visíveis:** a URL antiga do `github.com` e a URL antiga do
  Pages retornam 404 para acesso anônimo — não há mais conteúdo público ali.
- **Estado local intacto:** HEAD `85f8dd5022c43331f28f45fad116d93d3cae248e`,
  árvore `d455cf9993c58b84b79ccbdec69b6f18bb3e70eb`, 50 commits, 238 arquivos
  rastreados, 0 remotos, staging vazio.

### 7.2 Ressalva: nome antigo não totalmente livre

A lista `GET /user/repos` **não** contém mais `andreperez27/anperez_condominios`
— nenhum repositório da conta possui esse nome. Porém:

- `GET /repos/andreperez27/anperez_condominios` **autenticado** retorna HTTP 200
  com os dados de `andreperez27/anperez_condominios_arquivo`;
- o mesmo pedido **anônimo** retorna 404 (o alvo é privado);
- não há cabeçalho `Location` exposto ao cliente, mas o comportamento indica
  alias/redirecionamento mantido pelo GitHub após a renomeação.

Portanto **não é possível afirmar, por meio somente leitura, que o nome
`anperez_condominios` pode ser usado imediatamente para criar um novo
repositório**. Isso precisa ser verificado no momento da criação, na FASE
15.4B. Se a criação falhar por nome reservado, será necessário aguardar a
remoção do redirecionamento ou escolher outro nome. Nenhuma tentativa de
criação foi feita nesta fase.

### 7.3 Outras ressalvas

- O campo `homepage` do repositório arquivado ainda aponta para a antiga URL do
  Pages. Não foi alterado, pois a autorização cobria somente o nome.
- O repositório **não** foi arquivado nem excluído — continua como evidência
  privada, exatamente como previsto.
- Forks: 0; nenhuma ação em forks.

---

## 8. Restrições cumpridas

Não foram executados: criação de repositório, alteração de visibilidade,
ativação do Pages, push, force push, commit, reescrita ou exclusão de histórico,
alteração no Supabase, criação/alteração de PAT, modificações em arquivos de
código, exclusão de backups ou quarentena, operações no repositório de
desenvolvimento e operações em `G:\Anperez_Condominios`.

As únicas escritas locais são este relatório e o diário de bordo, **sem commit e
sem push**.

---

## 9. Encerramento

**Classificação: CONCLUÍDA COM RESSALVAS.** A renomeação foi executada e todas
as verificações de identidade, privacidade, histórico, Pages e repositórios
inexistentes foram aprovadas. A única ressalva é a impossibilidade de confirmar
por consulta somente leitura que o nome antigo já pode ser reutilizado para
criação, devido ao alias mantido pelo GitHub.

Execução interrompida. **FASE 15.4B não iniciada.** Aguardando autorização
separada para criar o repositório público de produção.
