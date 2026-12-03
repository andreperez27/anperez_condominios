# Relatório FASE 8 — Higienização das mensagens e consolidação do candidato

**Projeto:** ANPEREZ Condomínios
**Data:** 18/11/2026
**Escopo:** reescrever as mensagens de commit que ainda continham valores reais, padronizar o pseudônimo do condomínio e incorporar os relatórios das FASES 5, 6 e 7 ao histórico candidato.
**Status:** **APROVADO COM RESSALVAS** — o candidato está apto a uma nova preparação de publicação. Nenhum push, force push, publicação de Pages, migration ou alteração no Supabase foi executado.

---

## 1. Resultado em uma linha

| Item | Antes (FASE 7) | Depois (FASE 8) |
|---|---|---|
| Commits | 46 | **47** |
| HEAD | `<sha-fase7>` | **`f9078e6b3956cbf409f5df02a736172bda878aeb`** |
| Árvore do HEAD | `<tree-fase7>` | **`8899c5d1530cef188d062e0d6d6a8acce598cf91`** |
| Arquivos | 228 | **231** |
| Valores reais nas mensagens | 6 valores em 8 ocorrências (4 commits) | **zero** |
| Pseudônimo do condomínio | pseudônimo antigo (continha parte do nome real) | **"Residencial Modelo"** |
| Relatórios 5/6/7 no histórico | ausentes | **incluídos, sanitizados** |

O candidato da FASE 8 é uma cópia independente do candidato da FASE 7. O repositório de trabalho local não foi reescrito, não recebeu commit e continua sem `remote` de publicação configurado nesta cópia.

---

## 2. Método

1. Cópia independente criada a partir do candidato da FASE 7 (46 commits), sem reutilizar o mirror nem o repositório de trabalho.
2. `git filter-repo` com:
   - `--message-callback`: reaplica o **mapa completo da FASE 5** (320 regras: literais + `regex:`) às mensagens de commit, que a FASE 5 não havia tocado;
   - `--replace-text`: aplica as regras de pseudônimo aos blobs e a correção do vazamento residual descrito no item 3.3;
   - o callback também mascara caminhos locais e hashes de documento (`sha256 ...`).
3. Auditoria de todos os objetos de todos os commits (não só do HEAD), comparando com o candidato da FASE 7.
4. Inclusão, em um commit novo, dos relatórios das FASES 5, 6 e 7 já sanitizados.
5. Limpeza dos metadados locais do `filter-repo` e sincronização de `packed-refs`.

---

## 3. Mudanças aplicadas

### 3.1 Mensagens de commit

Seis commits tiveram a mensagem alterada (posições 0, 4, 12, 26, 27 e 29 da ordem histórica):

| Posição | Assunto (já sanitizado) | O que foi corrigido |
|---|---|---|
| 0 | ANPEREZ CONDOMINIOS - Fase 0 (historico reiniciado com estado sanitizado) | caminho local do bundle de backup |
| 4 | feat(ambiente): cria bootstrap de teste do Residencial Modelo (etapa A) | pseudônimo do condomínio |
| 12 | DIARIO: incidente da bateria apagando dados e a restauracao | valor real de saldo |
| 26 | Importador: a LEITURA do extrato da conta de investimento (BANCO EXEMPLO) | valores reais da equação da conta |
| 27 | Importador: a recusa do extrato vetorizado fica precisa | hash do documento |
| 29 | Extrato BANCO EXEMPLO: a leitura NUMERICA pela identidade contabil | pseudônimo do condomínio |

Resultado: **zero** ocorrências dos 320 padrões do mapa e **zero** dos seis valores que bloquearam a FASE 7, em todas as 47 mensagens. Nenhum SHA antigo, caminho local ou `sha256` de documento permanece nas mensagens.

### 3.2 Pseudônimo do condomínio

Padronizado para **`Residencial Modelo`** em blobs, mensagens e documentos. Todas as variantes do pseudônimo antigo foram eliminadas. O identificador não guarda relação com o nome real, o bairro ou o edifício.

### 3.3 Vazamento residual encontrado e corrigido

A auditoria de **todo o histórico** (e não apenas do HEAD) encontrou um valor real que sobreviveu à FASE 5 em **6 versões históricas de `docs/IMPORTADOR.md`**. A regra da FASE 5 para esse valor era específica de contexto e não cobria a frase do documento. O valor foi substituído pela máscara já usada no próprio histórico original (`X.XXX,XX`), de modo que as versões antigas ficaram iguais à versão final do arquivo.

- Versões corrigidas: **6** (0 divergências em relação à substituição esperada).
- O blob do HEAD desse arquivo **não mudou** (já estava mascarado).
- O mesmo valor aparece em `scripts/testes/gerar_amostras.py` como valor **sintético** do gerador; não foi alterado.

Para não repetir o problema, a varredura final cruzou **três conjuntos**: as 320 regras da FASE 5, os 120 valores monetários do mapa e os 111 valores mascarados manualmente no commit de sanitização do histórico original. Resultado: nenhum valor real sobrevive em blobs ou mensagens, exceto as coincidências sintéticas do gerador (item 6.1).

### 3.4 Relatórios das FASES 5, 6 e 7

Incluídos em um commit novo (`docs: inclui relatorios das fases 5, 6 e 7`), após sanitização:

- removida a seção de mapeamento commit a commit da FASE 5 (fica em arquivo local);
- SHAs antigos, higienizados e do candidato substituídos por marcadores `<sha-...>` / `<tree-...>`;
- caminhos locais substituídos por `<caminho local>`;
- removidas as listas de refs de unidade reais (mantida apenas a menção genérica à ref de controle fictícia);
- nome do condomínio, cidade, CNPJ e banco reais substituídos por referências genéricas;
- mantido apenas o hash do `logo.png`, que é um artefato público e inalterado.

Conferência dos três arquivos no HEAD: zero valores reais, zero SHAs (exceto o logo), zero caminhos locais, zero termos de identidade.

---

## 4. Preservação do histórico

| Verificação | Resultado |
|---|---|
| Commits do candidato da FASE 7 preservados por posição | 46/46 |
| Divergências de parentesco | **0** |
| Divergências de autor/data de autoria | **0** |
| Divergências de committer/data de commit | **0** |
| Ordem cronológica | não decrescente |
| Commit novo | 1 (apenas os três relatórios) |
| Refs | somente `refs/heads/main` |
| `remote` configurado | nenhum |
| `git fsck` | sem erro |
| Objetos inalcançáveis | nenhum |
| Reflog | apenas o commit novo (histórico do filter-repo limpo) |
| `.git/filter-repo` | removido após extrair o mapeamento |

Identidade dos commits: `Andre Perez <andre@anperez.local>` (e a variante acentuada do nome, já presente no histórico original), sempre com o e-mail técnico definido.

O mapeamento FASE 7 → FASE 8 (46 entradas) foi extraído para arquivo local, fora do repositório, e não é publicado.

---

## 5. Integridade da árvore

- HEAD da FASE 7 vs HEAD da FASE 8: **10 blobs alterados** (todos por substituição exata do pseudônimo) + **3 arquivos novos** (relatórios). Nenhum arquivo removido.
- Em **todos** os 46 commits comparados por posição: as únicas diferenças de caminho são os 10 arquivos do pseudônimo e as 6 versões de `docs/IMPORTADOR.md`. Nenhuma alteração fora dessa lista.
- `front/public/logo.png`: blob `9de579e52aa13b7e0eb25d62e8f5d2c646b2a7a6` — **inalterado**.
- Fixture de teste: 2024-03 mantém créditos 23.650,00, débitos 21.350,00 e saldo 81.500,00 (valores sintéticos aprovados na FASE 6).

---

## 6. Auditoria de segurança

### 6.1 Valores monetários

Varredura de **todos os blobs de texto de todos os commits** (428 blobs únicos, 719 objetos) e de **todas as mensagens**:

| Conjunto pesquisado | Blobs | Mensagens |
|---|---|---|
| 320 regras da FASE 5 | 0 casamentos | 0 casamentos |
| 120 valores do mapa | 2 coincidências sintéticas | 0 |
| 111 valores do commit manual de sanitização | 1 coincidência sintética | 0 |
| Seis valores bloqueantes da FASE 7 | 0 | 0 |

As coincidências são exclusivamente `scripts/testes/gerar_amostras.py`, que **gera** valores sintéticos por definição. Duas delas são apenas substrings de valores maiores do próprio gerador (falso positivo de varredura por substring). Nenhum documento, fixture, código de produção ou mensagem contém valor real.

### 6.2 Identidade e identificadores

| Categoria | Ocorrências |
|---|---|
| Nome real e variantes | **0** |
| Variantes do pseudônimo antigo | **0** |
| CNPJ real | **0** |
| Cidade real | **0** |
| E-mail pessoal | **0** |
| Caminhos Windows locais | **0** |
| Token JWT | **0** |
| Caminhos com identidade no nome | **0** |
| Refs de unidade reais | substituídas por sintéticas desde a FASE 5 |

**Ressalva herdada:** o nome do banco real aparece em minúsculas como identificador de código e de pasta (`aplicacao_...`, `historico_...`, `monitor_...`, `carga_...`, nomes de migration e de teste). Não é identidade do condomínio e não foi introduzido nesta fase; renomear exigiria mudança de schema, código e testes, fora do escopo da higienização de mensagens. A decisão da FASE 5 de manter esses identificadores permanece registrada.

### 6.3 Relatórios incorporados

Ver item 3.4. Nenhum valor real, SHA antigo, caminho local ou identidade do condomínio nos três arquivos.

---

## 7. Testes executados

| Verificação | Resultado |
|---|---|
| Vitest (`npm test`) | **120 testes passando**; 1 suíte falhando (`tests/404.test.js`) |
| pytest (`pytest scripts`) | **91 passando, 1 ignorado** |
| Build (`npm run build`) | **OK** — 108 módulos, `dist/404.html` gerado |
| Testes SQL de consistência (pgTAP) | **não executados** — `supabase test db` zera o banco local; limitação declarada |
| Consistência estática da fixture 2024-03 | **OK** (23.650,00 / 21.350,00 / 81.500,00) |
| `git fsck` | sem erro |
| Hash do logo | inalterado |
| Árvore por commit | somente os 11 arquivos previstos |

**Falha preexistente:** `tests/404.test.js` falha ao importar `scripts/gerar-404.mjs` (`SyntaxError: Invalid or unexpected token`). Os dois arquivos têm **blobs idênticos** aos do repositório de trabalho, portanto a falha não é regressão e não foi introduzida pela higienização.

---

## 8. O que não foi feito

- Nenhum `push`, `--force`, `--force-with-lease` ou publicação de Pages.
- Nenhuma alteração no Supabase, banco remoto, migrations ou dados.
- Nenhum commit no repositório de trabalho local; apenas arquivos em `docs\` foram gravados (fora do histórico Git).
- As três cópias locais dos relatórios 5/6/7 foram substituídas pelas versões sanitizadas (os originais ficaram em backup local, fora do repositório) e as seções antigas do diário local que ainda citavam o pseudônimo anterior foram uniformizadas para `Residencial Modelo`.
- Nenhum backup apagado.
- O relatório desta fase **não** foi incluído no histórico candidato: ele descreve o próprio resultado e será incorporado, se aprovado, na próxima preparação de publicação.

---

## 9. Ressalvas

1. Nome do banco real em identificadores de código (item 6.2) — herdado, não bloqueante.
2. pgTAP não executado (limitação de ambiente) — a consistência da fixture foi conferida estaticamente.
3. `tests/404.test.js` continua falhando por problema preexistente de parsing.
4. Valores sintéticos do gerador coincidem com entradas do mapa; são sintéticos por construção.
5. O candidato está pronto para uma **nova preparação de publicação**, mas a publicação continua dependendo de autorização explícita.

---

## 10. Conclusão

**Classificação: APROVADO COM RESSALVAS.**

O bloqueio da FASE 7 (valores reais nas mensagens) foi eliminado. A auditoria ampliada encontrou e corrigiu um vazamento adicional em blobs históricos. O histórico preserva conteúdo, árvore, autores, datas, parentesco e ordem; a única adição de conteúdo são os três relatórios sanitizados. As ressalvas são herdadas ou de ambiente e não impedem a próxima etapa, que deverá ser novamente submetida à avaliação do usuário antes de qualquer publicação.
