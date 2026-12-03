# Relatório FASE 7 — Preparação e Ensaio da Publicação Higienizada

**Projeto:** ANPEREZ Condomínios
**Data:** 18/11/2026
**Escopo:** preparar e ensaiar a substituição do histórico publicado, sem publicar
**Status:** CONCLUÍDO — **aguardando autorização explícita**
**Classificação:** **REPROVADO para autorização de publicação nesta condição** (bloqueio único e reparável — ver seção 6)

---

## 0. Resumo executivo

Toda a preparação e todos os ensaios pedidos foram executados com sucesso:

| Etapa | Resultado |
|---|---|
| 1 — Backups | Bundle íntegro, SHA-256 confere, abre e contém as refs esperadas |
| 2 — Históricos | 45/45 commits conferidos um a um (pai, autor, data, caminhos); refs sem sobras |
| 3 — Cópia independente | Criada e validada; build e testes OK |
| 4 — Ensaio de recuperação | Dois cenários testados com sucesso (clone novo e repo divergente) |
| 5 — Plano de publicação | Pronto, com comandos exatos, proteção e rollback |
| 6 — Relatório e diário | Este documento + entrada no diário |

**Porém**, a auditoria de publicação (mais ampla que a da FASE 5) encontrou **valores monetários reais em 4 mensagens de commit** do candidato. Esses commits **ainda não foram publicados** — o `main` público é anterior a eles. Publicar sem corrigir violaria a regra inviolável nº 6 do `AGENTS.md`.

A correção é estreita e conhecida: reescrever **as mensagens** de 34 commits (a partir do mais antigo afetado), preservando árvore, autores e datas. Isso é a FASE 8 proposta na seção 8 — **não executada nesta fase**, porque a FASE 7 proíbe alterar o histórico Git novamente.

---

## 1. ETAPA 1 — Conferência dos backups

| Item | Resultado |
|---|---|
| Arquivo | `<caminho local>` |
| Tamanho | 2.531.475 bytes |
| SHA-256 calculado | `768A64D1854904D93EA1DE2F25F982FAF0AA0E2DF0ACD28C845E3DB64E985423` |
| SHA-256 esperado | `768A64D1854904D93EA1DE2F25F982FAF0AA0E2DF0ACD28C845E3DB64E985423` |
| `git bundle verify` | `The bundle records a complete history.` / `is okay` |
| Refs no bundle | `refs/heads/main` = `<sha-original>…`; `refs/remotes/origin/main` = `<sha-publicado>…`; `origin/HEAD` = `<sha-publicado>…`; `HEAD` = `<sha-original>…` |

Cópia independente do histórico higienizado: `…\higienizacao\repo_mirror.git` (HEAD `<sha-higienizado>…`, 45 commits) e a cópia de trabalho `…\higienizacao\fase7_publicacao`. Nenhum backup foi removido ou alterado.

O diretório de backup também contém `repo\` (cópia da árvore de trabalho, HEAD `<sha-original>`, 46 commits alcançáveis incluindo o ramo publicado) e `NOTA_BACKUP.txt`.

---

## 2. ETAPA 2 — Conferência dos históricos

### 2.1 Os quatro estados do repositório

| Estado | Ref / HEAD | Commits | Onde |
|---|---|---|---|
| Publicado no GitHub | `origin/main` = `<sha-publicado>` | 5 | GitHub (público) |
| Original local | `main` = `<sha-original>` | 45 | `<caminho local>` |
| Higienizado (FASE 5) | `main` = `<sha-higienizado>` | 45 | `repo_mirror.git` |
| Candidato (FASE 7) | `main` = `<sha-candidato>` | 46 | `fase7_publicacao` |

O candidato = higienizado + 1 commit novo com as correções aprovadas na FASE 6 (nada foi reescrito; o histórico higienizado permanece intacto em `repo_mirror.git`).

### 2.2 Correspondência dos 45 commits (verificação automática)

| Verificação | Resultado |
|---|---|
| Pares no mapeamento | 45 |
| SHAs antigos ausentes no original | 0 |
| SHAs novos ausentes no higienizado | 0 |
| Ordem do `rev-list` antiga = mapeamento | sim |
| Ordem do `rev-list` nova = mapeamento | sim |
| Divergências de **pai** | 0 |
| Divergências de **autor/nome/e-mail/data** | 0 |
| Divergências de **committer/data** | 0 |
| Commits com conjunto de caminhos diferente | 0 (já normalizado o rename do arquivo real para `AMBIENTE_TESTE_EXEMPLO`) |
| Commits com blobs diferentes | 45 (esperado: resultado do mapa de substituição) |
| Arquivos distintos alterados pelo mapa | 40 |

Conclusão: cada commit antigo tem exatamente um correspondente novo, com a mesma posição na cadeia, o mesmo autor, a mesma data e os mesmos caminhos. As diferenças de conteúdo estão restritas aos 40 arquivos que o mapa de 320 regras tocou.

### 2.3 Referências (nenhuma esquecida)

| Local | Refs encontradas |
|---|---|
| GitHub | `refs/heads/main` apenas. **Zero tags**, branch **não protegida** |
| Repositório original | `refs/heads/main`, `refs/remotes/origin/HEAD`, `refs/remotes/origin/main`. Zero tags, zero stash, zero `refs/original`, zero `refs/replace`, zero `notes` |
| `repo_mirror.git` | `refs/heads/main` apenas. Sem `refs/original`, sem `alternates` |
| Worktrees auxiliares | `<caminho local>` e `<caminho local>` (destacados em `<sha-original>`, sem refs próprias) |

O `packed-refs` do original ainda lista o SHA pré-restart (`<sha-original>`), mas está **superado** por `refs/heads/main` (`<sha-original>`) e não é enviado em push.

### 2.4 Diff entre o conteúdo publicado e o candidato

O GitHub tem **um único arquivo** que não existe no candidato: `.github/workflows/main.yml`, criado pelo commit `<sha-publicado>` ("Create main.yml"). O blob tem **1 byte** (apenas um newline) — workflow vazio/inerte. O Pages do repositório usa o workflow dinâmico `pages-build-deployment`, não esse arquivo. Portanto a substituição do histórico **removerá esse arquivo vazio sem afetar o Pages**.

---

## 3. ETAPA 3 — Cópia de trabalho independente

### 3.1 Criação

- Clone limpo de `repo_mirror.git` em `…\higienizacao\fase7_publicacao` (`--no-hardlinks`).
- HEAD inicial `<sha-higienizado>…`, 45 commits, working tree limpo.
- Aplicadas as 4 alterações aprovadas na FASE 6 (conteúdo conferido por SHA-256 contra o `fase6_checkout`).
- **Um commit novo** (`<sha-candidato>`), com a mesma identidade do restante do histórico (`Andre Perez <andre@anperez.local>`). Nada de histórico reescrito.

Diff do commit novo (4 arquivos, +111/−1):

```
front/tests/api.test.js                          |   5 ++
front/tests/dashboard_etapa_c.test.jsx           |   5 ++
supabase/fixtures/ambiente_teste.sql             |   2 +-
supabase/tests/24_consistencia_fundos.test.sql   | 100 ++++++++++++++++++++++
```

### 3.2 Verificações de conteúdo

| Verificação | Resultado |
|---|---|
| Arquivos rastreados | 228 |
| `.env` versionado | nenhum (só `front/.env.example`) |
| Planilhas/PDF/CSV/ZIP/dump versionados | nenhum |
| Pastas de dado real (`dados_origem`, `dados_trabalho`, `documentos_recebidos`, `consolidado_mensal`, `supabase/.temp`) | não rastreadas |
| `.gitignore` | presente e cobrindo `.env.local`, `*.xls/xlsx/pdf/csv`, `dados_*`, `node_modules`, `dist`, segredos |
| `git fsck --full` | sem erro |
| `git status` | limpo |

### 3.3 Build e testes

| Suite | Resultado | Comparação |
|---|---|---|
| `npm ci` | OK | — |
| `vitest` | **120 passed / 1 failed** | Falha é `404.test.js`, **preexistente** (falha também em `<sha-original>`) |
| `pytest scripts/testes/` | **91 passed / 1 skipped** | Sem regressão |
| `vite build` | **OK** (`dist/` + `404.html`) | Sem regressão |

### 3.4 Auditoria de segurança do candidato

Varredura de **228 blobs do HEAD**, de **todas as mensagens** e de **todos os caminhos**:

| Categoria | Resultado em arquivos | Resultado em mensagens |
|---|---|---|
| Identidade do condomínio (nome, cidade, CNPJ, banco) | zero (só o pseudônimo fictício) | zero |
| Refs de unidade reais (`RC.UN.…`, `RB.…`, `NF-…`) | zero (apenas exemplos de formato) | zero |
| Chaves/JWT/`service_role` | zero segredo (só menções textuais em documentação) | zero |
| Valores monetários **reais do condomínio** (120 valores do mapa) | **zero** (3 falsos positivos em `gerar_amostras.py`, valores sintéticos do gerador "CONDOMINIO DE TESTE") | **6 valores reais em 4 commits — BLOQUEIO** |

Detalhe do bloqueio na seção 6.1.

Demais 145 valores monetários nos arquivos são sintéticos ou de fixture (1.030,00 / 1.080,00 / 2.803,00 e derivados), conforme permitido pelo projeto.

---

## 4. ETAPA 4 — Ensaio de recuperação

### 4.1 Cenário A — restauração a partir do bundle em diretório novo

```powershell
git clone <bundle> repo_restaurado
```

Resultado: HEAD `<sha-original>…`, 45 commits, `git status` limpo, `git fsck` sem erro, árvore `<tree-original>` **idêntica** ao HEAD original.

O `clone` não recria `refs/remotes/origin/main` do bundle como `<sha-publicado>`. Recuperação correta das refs:

```powershell
git fetch <bundle> "+refs/heads/main:refs/heads/main_original" `
                   "+refs/remotes/origin/main:refs/heads/main_publicada"
```

Resultado: `main_original` = `<sha-original>…`, `main_publicada` = `<sha-publicado>…` — **o estado publicado também é recuperável**.

### 4.2 Cenário B — recuperação dentro de repositório já divergente (simula produção)

Cópia do candidato (`<sha-candidato>…`, 46 commits) + o procedimento documentado:

```powershell
git fetch <bundle> "+refs/heads/main:refs/heads/main_original" `
                   "+refs/remotes/origin/main:refs/heads/main_publicada"
git reset --hard main_original
```

Resultado: HEAD de volta a `<sha-original>…`, 45 commits, árvore `<tree-original>` idêntica ao original, `status` limpo.

### 4.3 Cenário C — rollback do remoto (após um push ruim)

Como o bundle preserva a ref publicada, o rollback do GitHub é possível sem depender de cache local:

```powershell
git push --force-with-lease=refs/heads/main:<SHA_ERRADO> `
         origin <sha-publicado>:refs/heads/main
```

Nenhum ensaio tocou o GitHub nem o repositório original.

---

## 5. ETAPA 5 — Plano de publicação

> **Válido somente após a remediação da FASE 8 e nova autorização explícita.**
> Após a FASE 8, `<SHA_FINAL>` substitui `<sha-candidato>…` em todos os comandos.

### 5.1 SHAs

| Papel | SHA |
|---|---|
| HEAD original (pré-higienização) | `<sha-original>` |
| HEAD higienizado (FASE 5) | `<sha-higienizado>` |
| HEAD do candidato (após FASE 6) | `<sha-candidato>` |
| HEAD publicado hoje no GitHub | `<sha-publicado>` |
| Árvore do original | `<tree-original>` |
| Árvore higienizada (FASE 5) | `<tree-higienizada>` |
| Árvore do candidato (FASE 6) | `<tree-candidata>` |

### 5.2 Branches e tags afetadas

- **Branch:** apenas `main` (a única existente). Será **substituída** por force push.
- **Tags:** nenhuma (nem local, nem remota).
- **Outras refs:** nenhuma.
- **Arquivo que desaparece:** `.github/workflows/main.yml` (vazio, inerte).
- **Pages:** continua no workflow dinâmico `pages-build-deployment`; será reconstruído automaticamente a partir do novo `main`.

### 5.3 Comandos exatos previstos

```powershell
# 0. pré-condições (na cópia de publicação)
cd <copia_de_publicacao>
git status --porcelain            # deve estar vazio
git rev-parse HEAD                # deve ser <SHA_FINAL>
git remote set-url origin https://github.com/andreperez27/Anperez_condominios.git

# 1. confirmar o estado do remoto (deve ser <sha-publicado>…)
git ls-remote origin refs/heads/main

# 2. publicar
git push --force-with-lease=refs/heads/main:<sha-publicado> `
         --porcelain origin refs/heads/main:refs/heads/main

# 3. conferência imediata
git ls-remote origin refs/heads/main
```

**Não criar branch de backup no GitHub** (isso manteria o histórico antigo acessível sob outro nome). O backup existe localmente (bundle + backup completo).

### 5.4 Proteção contra atualização concorrente

- `--force-with-lease=refs/heads/main:<sha-publicado>…` exige que o remoto ainda esteja **exatamente** nesse commit. Se alguém tiver empurrado algo nesse intervalo, o push é **recusado** (nada é sobrescrito).
- Se recusar: **parar**, inspecionar (`git ls-remote`), decidir com o usuário. Nunca repetir com `--force` puro.
- Branch não é protegida, então não há regra do GitHub bloqueando; a proteção é o lease + verificação prévia.

### 5.5 Procedimento de recuperação

Ordem de preferência:

1. **Rollback do remoto** (5.3/4.3): force push de `<sha-publicado>…` recuperado do bundle.
2. **Restauração local** (4.2): `git fetch` do bundle + `reset --hard main_original`.
3. **Restauração completa** (4.1): novo clone do bundle, árvore idêntica ao original.

O bundle **não deve ser apagado** até a publicação estar validada e o purge concluído.

### 5.6 Verificações posteriores no GitHub

| # | Verificação | Comando / critério |
|---|---|---|
| 1 | SHA do `main` remoto | `git ls-remote origin refs/heads/main` = `<SHA_FINAL>` |
| 2 | Único ref existente | `gh api repos/andreperez27/Anperez_condominios/git/refs` → só `refs/heads/main` |
| 3 | Sem tags | `gh api repos/andreperez27/Anperez_condominios/tags` → vazio |
| 4 | Contagem de commits | `gh api "repos/.../commits?per_page=1&sha=main"` + `git rev-list --count` = 45 (+1 da FASE 6/8) |
| 5 | Conteúdo crítico | `gh api repos/.../contents/supabase/fixtures/ambiente_teste.sql` contém os valores corrigidos |
| 6 | Arquivo vazio removido | `.github/workflows/main.yml` ausente |
| 7 | Pages | `gh api repos/.../pages/builds/latest` → `status=built`, `commit=<SHA_FINAL>`; abrir a URL e conferir |
| 8 | Clone limpo | clonar em pasta nova, rodar build + vitest + pytest |
| 9 | Auditoria final | repetir a varredura de blobs, mensagens e caminhos no clone |
| 10 | Commits antigos | `gh api repos/.../commits/<sha-publicado>` provavelmente ainda responde (cache/GC) → pedir purge |

### 5.7 Pedido de remoção de referências antigas ao suporte do GitHub

1. Concluir o force push e confirmar que o `main` está no novo histórico.
2. Abrir contato em **https://support.github.com/contact** → assunto "Remove cached data / rewritten history".
3. Informar: URL do repositório, que o histórico foi reescrito por conter dados sensíveis, e a **lista de SHAs antigos**.
4. A lista está em `<caminho local>` (fora do Git): `<sha-publicado>…` + os 45 SHAs originais com o par higienizado.
5. Pedir explicitamente: purge de *cached views*, remoção de acesso por SHA aos commits antigos e, se possível, invalidação de caches de API/raw.
6. Limitação conhecida: forks, clones e indexadores de terceiros **não** são alcançáveis pelo purge. O risco residual é inerente a qualquer reescrita de histórico público.

---

## 6. Achados, ressalvas e riscos

### 6.1 BLOQUEANTE — valores monetários reais em mensagens de commit

A auditoria da FASE 7 cruzou **todos** os valores do mapa de higienização (120 valores monetários) contra arquivos **e mensagens**. Resultado:

| Onde | Valores reais distintos | Ocorrências | Commits |
|---|---|---|---|
| Arquivos do HEAD | 0 | 0 | — |
| Mensagens de commit | **6** | **8** | 4 (entre 15 e 17/11/2026) |

- Os 6 valores são **reais** (cada um tem regra de substituição no mapa da FASE 5, com destino sintético ou máscara `XX.XXX,XX`).
- Eles sobreviveram porque `--replace-text` só reescreve **conteúdo de arquivos**; o `--message-callback` da FASE 5 aplicou apenas as 5 regras de identidade (`replace_message.txt`), não as regras de valor.
- A auditoria da FASE 4/5 não pegou isso porque verificou os tokens de identidade, não os padrões monetários nas mensagens.
- **Nenhum desses commits foi publicado**: os 4 são posteriores ao `main` público (que para em 14/11/2026). Não há exposição no GitHub neste momento.
- Os valores **não são reproduzidos neste relatório** (regra nº 6); estão mascarados aqui e identificados na lista local de trabalho.

**Impacto:** publicar o candidato como está violaria a regra inviolável nº 6. Por isso a classificação é REPROVADO para publicação nesta condição.

**Remediação (FASE 8, proposta):** reescrever **somente as mensagens**, reaplicando o mapa completo (regras textuais + regex) via `--message-callback`, sobre uma cópia do candidato. Afeta **34 commits** (do mais antigo afetado ao HEAD); árvore, autores e datas preservados. Depois: novo mapeamento de hashes, nova auditoria (arquivos + mensagens + caminhos) e nova validação.

### 6.2 Ressalva — identidade do autor nas mensagens

Todo o histórico usa `Andre Perez <andre@anperez.local>` (autor/committer). É a identidade do próprio mantenedor, **não** dado do condomínio; o e-mail é de domínio local. Se o usuário preferir anonimato total, isso também pode ser ajustado na FASE 8 (mailmap).

### 6.3 Ressalva — pseudônimo "Residencial Modelo"

O pseudônimo usado na FASE 5 mantinha parte do nome real, o que poderia permitir reconhecer o condomínio. Na FASE 8 ele foi substituído por um nome totalmente genérico ("Residencial Modelo").

### 6.4 Ressalvas técnicas conhecidas (não bloqueantes)

| # | Item | Situação |
|---|---|---|
| 1 | `tests/404.test.js` | Falha preexistente (imports ESM `node:`), também falha em `<sha-original>`. Não é regressão |
| 2 | pgTAP `24_consistencia_fundos.test.sql` | Criado e revisado, mas **não executado** (`supabase test db` zera o banco local) |
| 3 | `.github/workflows/main.yml` | Será removido (1 byte, inerte). Pages usa workflow dinâmico |
| 4 | Documentação das FASES 5/6/7 e diário | Estão no working tree de `<caminho local>`, **não commitados** — não entram no candidato sem decisão explícita |
| 5 | "Lei 13.700,00/2018" em `docs/SEGURANCA_RLS.md` | Erro editorial **preexistente** no original (não é da higienização); cosmético |
| 6 | Caches/forks do GitHub | Só o purge do suporte mitiga; forks/clones de terceiros são irrecuperáveis |

---

## 7. Classificação da fase

**REPROVADO para autorização de publicação nesta condição.**

Justificativa única: 6 valores monetários reais em 4 mensagens de commit (seção 6.1), que seriam publicados.

Todos os demais critérios foram **aprovados**: backups íntegros, mapeamento 45/45 conferido, refs sem sobras, cópia independente validada, build/testes sem regressão, auditoria de arquivos e caminhos limpa, recuperação ensaiada com sucesso.

A remediação é **estreita, determinística e já desenhada** (FASE 8). Após ela, o candidato pode ser reavaliado para autorização.

---

## 8. Próximos passos propostos

1. **FASE 8 — higienização das mensagens** (requer autorização):
   - cópia nova a partir do candidato atual;
   - `git filter-repo --message-callback` reaplicando o mapa completo às mensagens;
   - novo mapeamento de hashes e nova auditoria (arquivos + mensagens + caminhos + valores);
   - revalidar build/testes e árvore.
2. **Decisões pendentes do usuário** (podem entrar na FASE 8):
   - pseudônimo do condomínio (resolvido na FASE 8: "Residencial Modelo");
   - manter ou normalizar a identidade do autor (`andre@anperez.local`);
   - incluir (ou não) os relatórios das FASES 5/6/7 no histórico publicado.
3. **Publicação** (somente após 1 e 2, com autorização explícita e nova conferência de SHA).
4. **Pós-publicação:** verificações da seção 5.6 + pedido de purge (5.7) + realinhamento do repositório local de produção (decisão separada).

---

## 9. Artefatos desta fase

| Artefato | Caminho | Versionado? |
|---|---|---|
| Cópia de publicação (46 commits) | `…\higienizacao\fase7_publicacao` | não (fora do repo) |
| Ensaio de recuperação (clone + repo simulado) | `…\ensaio_recuperacao\` | não |
| Lista de SHAs para purge | `…\shas_antigos_para_purge.txt` | **não** (contém SHAs antigos) |
| Varredores/verificadores | `…\confere_mapeamento.py`, `…\varre_fase7.py`, `…\cruza_mapa_fase7.py` | não |
| Este relatório | `docs/RELATORIO_FASE7_PREPARACAO_PUBLICACAO.md` | sim (working tree) |

Nenhum push, nenhum force push, nenhuma publicação de Pages, nenhuma alteração no Supabase, nenhuma migration, nenhum backup removido, nenhum comando destrutivo no repositório de produção.
