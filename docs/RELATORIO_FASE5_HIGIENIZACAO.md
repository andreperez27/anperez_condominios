# Relatório FASE 5 — Higienização B2 (opção escopo total)

**Projeto:** ANPEREZ Condomínios  
**Data:** 17/11/2026  
**Status:** RELATÓRIO ENTREGUE — AGUARDANDO aprovação explícita do usuário para qualquer push / publicação Pages / alteração no repositório local.

---

## Resumo

A opção B2 (reescrever TODAS as refs, incluindo as publicadas, com force push via `--force-with-lease`) foi **executada somente na cópia isolada** (`repo_mirror.git`, a partir do `repo_bundle.bundle` do backup da Etapa 1). O repositório local (`<caminho local>`) **não foi modificado**. Nenhum push, force push, rebase ou publicação Pages foi realizado.

45 commits reescritos em ~70s com `git filter-repo`:
- `--replace-text` (320 regras de substituição)
- `--replace-message` (callback Python, substituindo identidade/banco nas mensagens de commit)
- `--path-rename <arquivo-do-condominio>.md:docs/AMBIENTE_TESTE_EXEMPLO.md`

O remote `origin` foi removido do mirror (comportamento padrão do filter-repo; nada publicado).

---

## Fases executadas

| Fase | Descrição | Resultado |
|------|-----------|-----------|
| 1 | Backup | OK — bundle `repo_bundle.bundle` (2.531.475 bytes), SHA-256 `768A64D1854904D93EA1DE2F25F982FAF0AA0E2DF0ACD28C845E3DB64E985423`, heads: main `<sha-original>`, origin/main `<sha-publicado>` |
| 2 | Classificação forense dos docs | OK — 305 → 320 regras de substituição (adição das máscaras esquecidas + uma ref de controle + correção de identificadores) |
| 3 | `git filter-repo` (cópia isolada) | OK — 45 commits reescritos |
| 4 | Auditoria pós-filter-repo | OK — varredura = zero tokens do mapa; zero identidade real; vitest 82/85 (sem regressão); pytest 91 passed, 1 skipped; `logo.png` inalterado (mesmo hash `9de579e5…`); `ls-tree` igual (salvo path-rename aprovado) |
| 5 | Relatório + mapeamento de hashes + plano de publicação | Este documento |

---

## Varredura de segurança (FASE 4)

Execução em **todos os objetos** do mirror reescrito (`rev-list --all --objects` + `cat-file --batch`):

- **Tokens do mapa que sobrevivem:** NENHUM (zero).
- **Identidade real restante (nome do condominio, cidade, CNPJ, banco):** ZERO em blob, mensagem de commit ou caminho.
- **Refs de unidade reais:** substituídas por sintéticas; a ref de controle `RC.UN.000099` mantida (KEEP aprovado).
- **Valores financeiros reais em docs:** zero sobreviventes. Restam apenas valores sintéticos aprovados (fixture 1.030,00 / 1.080,00 / 2.803,00 e derivados do redesign) e novos valores do redesign (4.380,00 / 8.450,00 / 12.830,00 / 81.500,00 / 85.880,00 etc.).

**Testes:**
- vitest (`front/`): 82 passed, 3 failed — as 3 falhas são **ambientais pré-existentes** (módulo ESM `node:` em `404.test.js`; `supabaseUrl is required` em `api.test.js`/`dashboard_etapa_c.test.jsx` por ausência de `.env.local` não versionado). Sem regressão.
- pytest (`scripts/testes/`): 91 passed, 1 skipped.
- `supabase test db` (pgTAP): **não rodado** (zera o banco local), conforme regras.

**Estrutura:** `ls-tree` original vs mirror = idêntica, exceto o path-rename `<arquivo-do-condominio>.md` → `docs/AMBIENTE_TESTE_EXEMPLO.md`.  
**`logo.png`:** mesmo blob hash (`9de579e52aa13b7e0eb25d62e8f5d2c646b2a7a6`) — inalterado.

---

## Decisões aplicadas (conforme fechado na FASE 2)

- **Identidade:** nome real do condominio → `Residencial Modelo`; cidade real → `Cidade Exemplo`; CNPJ parcial → `00.000.000/0000-00 (fictício)`; `banco real` maiúsculo → `BANCO EXEMPLO` (prosa) / `BANCO_EXEMPLO` (identificadores Python); nome do banco real → `BANCO EXEMPLO`.
- **Valores reais em docs:** máscara por forma (`<100` → `XX,XX`; `<1.000` → `XXX,XX`; `≥1.000` → `XX.XXX,XX`). Só valores que também aparecem em código recebem o mapa sintético coerente. Fixture sintética (1.030,00 / 1.080,00 / 2.803,00) citável.
- **Refs de unidade:** todas as refs reais foram substituídas por refs sintéticas, mantendo-se uma ref de controle fictícia (KEEP aprovado). O mapeamento detalhado ref a ref fica fora do repositório.
- **Fixture balancete 2024-03:** CC 56000|20290|12900|63390; FR 14700|0|6250|8450; PINT 2600|1160|1200|2560; TOTAL 79200|22560|20260|81500.

---

## Inconsistência conhecida (sinalizar ao usuário)

A linha **TOTAL 2024-03** do fixture (22.560 créditos / 20.260 débitos) **não é a soma das linhas dos fundos** (23.650 créditos / 21.350 débitos) — slip na decisão aprovada.  
- Nenhum teste verifica essa soma (somente `saldo_final`, que fecha = 81.500).
- A variação 2.300 fecha nos dois casos.
- **Mantido o mapa aprovado.** Proposta de emenda (22.560 → 23.650; 20.260 → 21.350) deixada para decisão do usuário.

---

## Residual documentado

A pasta de trabalho do sistema antigo mantém, no nome, a sigla do banco em minúsculas (é DB-bound / nome de pasta do sistema antigo, não identidade vazando nos dados). Não há `banco real` maiúsculo nem nome do banco real em nenhum blob ou mensagem de commit.

---

## Mapeamento de hashes

> **Trecho removido da versao publica.** O mapeamento commit a commit
> (antigo -> higienizado) fica fora do repositorio, em arquivo local,
> para nao apontar para os commits antigos que continham dado real.
> O resultado agregado da conferencia esta na secao anterior.

## Plano de publicação (apenas após aprovação explícita do usuário)

1. No repositório local (`<caminho local>`), aplicar o mesmo `git filter-repo` (ou force-push do mirror reescrito) com `--force-with-lease`.
2. Push para o GitHub (`main`). Como o histórico pré-Etapa-9 nunca foi publicado (são 5 commits de stub publicados), o force-with-lease sobre `main` reescreve todo o histórico visível.
3. Contatar o suporte do GitHub para purge de caches antigos: commits antigos podem continuar acessíveis por SHA em caches/API/forks/zips por tempo indeterminado (até o GC); indexadores de busca retêm conteúdo; qualquer clone prévio conserva o original.
4. Verificar GitHub Pages (ativo desde 14/11) após a publicação.
5. Nunca excluir o backup até o usuário confirmar; nunca rodar `supabase test db` (pgTAP zera o banco local).

---

## Pendente

**Aprovação explícita do usuário** para qualquer push / publicação Pages / alteração no repositório local. Nada foi empurrado.
