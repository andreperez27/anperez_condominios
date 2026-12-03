# E6.7.2-B1 — Implementação da estrutura e rastreabilidade documental

**Data:** 30/11/2026
**Referência:** `docs/ESPECIFICACAO_TECNICA_E6_7_2_B1_3_PROMOCAO_STAGING.md`.
**Classificação final: APROVADA.**

---

## 1. Resumo executivo

Implementada a estrutura de banco da B1: vínculo direto documento ↔ processamento, associação histórica append-only, view de resolução determinística, vínculo staging ↔ lançamento, histórico de decisões humanas e histórico de execuções de promoção. Nenhuma RPC de promoção, Edge Function, interface ou dado real foi alterado. Local e DEV ficaram estruturalmente alinhados (77/77 migrations).

---

## 2. Diagnóstico anterior à migration

### 2.1 Estado do Git
HEAD `3e3b5fe3862e26ede01184bf4c83f1a8e54623c2`. 229 alterações preexistentes no working tree, preservadas. Nenhum commit, push, merge ou deploy.

### 2.2 Cardinalidade medida (Local × DEV)

| Medição | Local | DEV |
|---|---|---|
| Documentos | 0 | 4 |
| Documentos sem `fonte_id` | 0 | 4 |
| Fontes com 1 documento | 0 | 0 |
| Fontes com mais de 1 documento | 0 | 0 |
| Máximo de documentos por fonte | 0 | 0 |
| Documentos com condomínio divergente da fonte | 0 | 0 |
| Processamentos | 0 | 4 |
| Processamentos com condomínio divergente da fonte | 0 | 0 |
| Processamentos com competência divergente da fonte | 0 | 0 |
| Lançamentos | 778 | 4 |
| Staging | 0 | 5 |

**Conclusão:** não existia ambiguidade histórica de vínculo; nenhum backfill por inferência foi feito. `documentos` não é populado pelo fluxo atual — não há `INSERT` em migrations, no front ou na Edge Function (a referência a `documentos` na Edge Function é o bucket de Storage).

### 2.3 Estruturas e segurança antes da aplicação
Verificados PKs, FKs, UNIQUEs, índices, triggers, policies, RLS/FORCE e grants. Diferença preexistente: `app_owner` tem `INSERT,UPDATE` em `fundos`/`rubricas` no Local e apenas `SELECT` no DEV. **Não alterada** — fora do escopo e sem necessidade demonstrada para a B1.

---

## 3. Migration criada e aplicada

`supabase/migrations/20261130000600_b1_rastreabilidade_estrutural.sql` — aplicada no **Supabase Local** e no **DEV** (`hjaknwsxarykuvjftbte`). Ledger: **77/77** em ambos.

### 3.1 Estruturas criadas/alteradas

| Estrutura | Detalhe |
|---|---|
| `processamento_documentos.documento_id` | nullable, sem backfill; FK simples + FK composta `(documento_id, condominio_id)` → `documentos(id, condominio_id)`; UNIQUE parcial `(documento_id, parser_versao, tipo_processamento) WHERE documento_id IS NOT NULL` |
| `processamento_documento_vinculo` | append-only; `con criterio`, `confianca` (0–1), UNIQUE `(processamento_id, documento_id, criterio)`; FKs compostas por condomínio; trigger anti-UPDATE/DELETE |
| `v_processamento_documento_resolvido` | `security_barrier`, filtro `fn_acessa_condominio`, owner `app_owner`, SELECT a `authenticated`; prefere `documento_id` direto, resolve histórico por maior confiança e ordem determinística; **empate devolve `NULL` e `ambiguo=true`** |
| `lancamentos.staging_id` | nullable, FK composta `(staging_id, condominio_id)` → `staging_lancamentos(id, condominio_id)` com `ON DELETE RESTRICT`; UNIQUE parcial `(staging_id)`; nenhuma associação histórica inferida |
| UNIQUEs de apoio | `(id, condominio_id)` em `processamento_documentos`, `processamento_itens` e `staging_lancamentos` — seguras porque `id` já é PK |
| `processamento_decisoes` | append-only; versão do contrato, decisão enumerada, conta/rubrica/fundo, justificativa, `decidido_por` default `fn_usuario_atual()`, `decidido_em`, auto-FK `decisao_anterior_id` para revisões; RLS+FORCE, revoke triplo, owner `app_owner`, trigger |
| `promocao_execucoes` | append-only; condomínio, processamento, fingerprint, status (`em_andamento/concluida/erro`), contagens, avisos, erros, usuário e timestamps; transição controlada por trigger (mesmo padrão de `compilacao_execucoes`) |

### 3.2 Evidências analíticas — não implementadas

`evidencia_indicador_competencia` **não foi criada**. A B1.3 a relaciona entre as estruturas propostas (seção 4), mas o bloco B1 do plano de implementação (seção 14) não a inclui e a seção 16 a deixa como decisão pendente. Conforme a autorização ("se houver ambiguidade, registre a dúvida e interrompa somente essa parte"), a dúvida foi registrada e a estrutura não foi improvisada.

### 3.3 Fora do escopo (não implementado)
`fn_promover_processamento_staging`, Edge Function, interface, aprovação/rejeição, lançamentos e compilação.

---

## 4. Segurança e multitenancy

- Todas as tabelas novas: RLS + FORCE RLS, owner `app_owner`, `revoke all` de `public`, `anon` e `authenticated`; nenhum grant indevido (medição: 0).
- Triggers append-only efetivos: 3 presentes em Local e DEV.
- FKs compostas com `condominio_id` impedem vínculo entre condomínios diferentes (comprovado por teste, `23503`).
- Nenhuma policy existente foi modificada; nenhum `service_role` no front; nenhuma credencial exposta.

---

## 5. Testes executados

### 5.1 Backend
```
python -m pytest scripts/importador/tests -q
145 passed
```
Os 12 testes novos (`test_b1_rastreabilidade.py`) cobriram: integridade por condomínio; rejeição de vínculo cruzado; compatibilidade histórica sem `documento_id`; resolução determinística; empate sem escolha arbitrária; preservação de lançamentos sem `staging_id`; FK staging-lançamento; append-only de decisões, vínculos e execuções; isolamento multitenant na view; estrutura consistente.

Todos com fixtures artificiais (`COND B1 A/B`) em transação revertida.

### 5.2 Frontend (regressão)
```
npm test -- --run
31 arquivos, 374 testes aprovados
```

### 5.3 Local × DEV

| Item | Local | DEV |
|---|---|---|
| Migrations | 77 / `20261130000600` | 77 / `20261130000600` |
| Colunas novas | 2 | 2 |
| Tabelas novas | 3 | 3 |
| View `security_barrier` | 1 | 1 |
| Triggers append-only | 3 | 3 |
| Grants indevidos | 0 | 0 |
| RLS+FORCE + owner `app_owner` | idêntico | idêntico |
| Dados históricos | 778 lançamentos, 0 staging | 4 lançamentos, 5 staging |

Únicas diferenças: volumes históricos de dados — esperado e preservado.

---

## 6. Dados preservados e ausência de resíduos

- Nenhum backfill; nenhum `documento_id` atribuído a registro histórico; nenhum `staging_id` preenchido em lançamento existente.
- Após os testes: 0 condomínios sintéticos, 0 decisões, 0 execuções de promoção em ambos os ambientes.
- 778 lançamentos no Local e 4 no DEV inalterados; 5 registros de staging no DEV inalterados.

---

## 7. Ressalvas e limitações

1. `evidencia_indicador_competencia` não implementada por ambiguidade de escopo na B1.3 — depende de decisão expressa.
2. Preexistente: `app_owner` tem mais privilégios em `fundos`/`rubricas` no Local do que no DEV; não alterado por estar fora do escopo.
3. `documentos` continua sem produtor no repositório; a view de resolução trata isso explicitamente, sem inventar vínculos.
4. Nenhuma RPC, Edge Function ou interface foi alterada — a B1 é apenas estrutural.
5. Testes de concorrência e falha da futura RPC não se aplicam ainda (B2).

---

## 8. PROD, outubro/2026 e Git

- PROD não foi acessado nem modificado.
- Documentos reais de outubro/2026 não foram processados, lidos para processamento, aprovados ou compilados.
- Nenhum `db reset`, nenhuma exclusão ou sobrescrita de dados.
- Git: HEAD `3e3b5fe`; nenhum commit, push, merge ou deploy. Arquivos novos permanecem no working tree.

---

## 9. Classificação final

**APROVADA.**

- Todas as estruturas autorizadas foram implementadas ✅
- Vínculos respeitam isolamento por condomínio ✅
- Registros históricos preservados, sem inferência ✅
- Append-only efetivamente protegido ✅
- Local e DEV estruturalmente alinhados ✅
- Testes aprovados (145 backend + 374 frontend) ✅
- Sem resíduos sintéticos ✅
- PROD e outubro/2026 intocados ✅

**Não foi iniciada a B2. PARE — aguardando avaliação do relatório e nova autorização do usuário.**
