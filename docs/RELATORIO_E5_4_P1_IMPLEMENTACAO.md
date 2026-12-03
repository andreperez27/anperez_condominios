# RELATORIO — E5.4 P1: IMPLEMENTAÇÃO DO VÍNCULO DOCUMENTO-LANÇAMENTO

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.4 P1 — Implementação autorizada  
**Data:** 23/11/2026  
**Ambiente:** Postgres LOCAL (127.0.0.1:54322, PostgreSQL 17.11, pgtap instalado)  
**Classificacao final:** APROVADA  

---

## 1. Classificação final: APROVADA

A P1 foi implementada e validada localmente: migration idempotente, RLS ENABLE+FORCE, FKs compostas anti-cross-tenant, desvinculação lógica sem DELETE, 6 RPCs com revoke triplo, auditoria integrada, **21 testes pgTAP aprovados**, **48 testes Python aprovados** e verificação de compatibilidade (matriz de funções, drift de grants, ACLs) sem falhas. **Nenhuma escrita no Supabase remoto.**

---

## 2. Arquivos criados e modificados

### Criados

| Arquivo | Finalidade |
|---------|------------|
| `supabase/migrations/20261123000100_documento_lancamento.sql` | Migration da tabela, constraints, RLS, auditoria e 6 RPCs |
| `supabase/tests/27_documento_lancamento.test.sql` | 14 cenários pgTAP (21 asserções) |
| `scripts/importador/verificar_banco_local_p1.py` | Verificação de conectividade local (diagnóstico) |
| `scripts/importador/aplicar_migration_p1_local.py` | Aplicação da migration no Postgres LOCAL |
| `scripts/importador/executar_pgtap_p1_local.py` | Execução dos testes pgTAP via psycopg2 (sem Docker) |
| `scripts/importador/verificar_compatibilidade_p1_local.py` | Drift de grants, matriz de funções, RLS/ACLs |
| `docs/RELATORIO_E5_4_P1_IMPLEMENTACAO.md` | Este relatório |

### Modificados
- `docs/DIARIO_DE_BORDO.md` — entrada da implementação
- `docs/RELATORIO_AUDITORIA_REORIENTACAO_ARQUITETURAL.md` — registro da P1

---

## 3. Estrutura implementada

### 3.1 Tabela `public.documento_lancamento`

```
id                  uuid PK default gen_random_uuid()
condominio_id       uuid NOT NULL → condominios(id) ON DELETE RESTRICT
documento_id        uuid NOT NULL (FK composta)
lancamento_id       uuid NOT NULL (FK composta)
origem_vinculo      text CHECK IN ('automatico','manual') DEFAULT 'manual'
status              text CHECK IN ('SUGERIDO','CONFIRMADO','REJEITADO') DEFAULT 'SUGERIDO'
confianca           numeric(4,3) CHECK 0..1
evidencia           text
confirmado_por      uuid → perfis(id)
confirmado_em       timestamptz
criado_por          uuid → perfis(id)
criado_em           timestamptz NOT NULL DEFAULT now()

UNIQUE (documento_id, lancamento_id)
FK (documento_id, condominio_id)  → documentos(id, condominio_id)  ON DELETE RESTRICT
FK (lancamento_id, condominio_id) → lancamentos(id, condominio_id) ON DELETE RESTRICT
CHECK CONFIRMADO exige confirmado_por + confirmado_em; REJEITADO não pode tê-los
```

**UNIQUE compostas adicionadas nas tabelas pai:** `documentos_id_condominio_unico` e `lancamentos_id_condominio_unico` — pré-condição para FK composta. Nenhuma linha existente foi afetada (`id` já é PK).

**Preservação histórica:** `ON DELETE RESTRICT` — excluir um documento ou lançamento com vínculo é **bloqueado**. Desvincular é `UPDATE` para `REJEITADO` (lógica), nunca DELETE. O histórico permanece em `auditoria_tecnica`.

### 3.2 Índices
- `ix_doc_lanc_condominio_status (condominio_id, status)`
- `ix_doc_lanc_lancamento (lancamento_id) where status='CONFIRMADO'`
- `ix_doc_lanc_documento (documento_id) where status='CONFIRMADO'`

### 3.3 RLS
- `enable row level security` + `force row level security`
- `revoke all ... from public, anon, authenticated`
- Policy `documento_lancamento_leitura`: auditor/síndico/conselho do próprio condomínio (`fn_e_membro`)
- Nenhuma policy de escrita direta — somente RPCs `SECURITY DEFINER`
- Granto `select, insert, update` a `app_owner` (sem DELETE)

### 3.4 Auditoria
`fn_auditoria_tecnica()` foi recriada (`create or replace`) preservando **todas** as entradas anteriores da lista positiva e acrescentando `documento_lancamento` com os campos: id, condominio_id, documento_id, lancamento_id, origem_vinculo, status, confianca, confirmado_por, confirmado_em. Trigger `trg_auditoria_tecnica` na nova tabela. Nenhum mecanismo de auditoria duplicado.

---

## 4. RPCs implementadas

| RPC | Finalidade | Retorno |
|-----|------------|---------|
| `fn_documentos_do_lancamento(uuid, uuid)` | Documentos de um lançamento (SUGERIDO/CONFIRMADO) | jsonb |
| `fn_lancamentos_do_documento(uuid, uuid)` | Lançamentos de um documento | jsonb |
| `fn_documentos_sem_lancamento(uuid)` | Documentos órfãos (sem vínculo CONFIRMADO) | jsonb |
| `fn_vincular_documento(uuid, uuid, uuid, text, text, numeric)` | Criar vínculo (manual→CONFIRMADO, automático→SUGERIDO), `on conflict` atualiza | jsonb |
| `fn_confirmar_vinculo(uuid, uuid)` | SUGERIDO → CONFIRMADO | jsonb |
| `fn_rejeitar_vinculo(uuid, uuid)` | SUGERIDO/CONFIRMADO → REJEITADO (desvinculação lógica) | jsonb |

Todas: `SECURITY DEFINER`, `set search_path = public, pg_temp`, owner `app_owner`, `revoke` triplo + `grant execute to authenticated`, validação de papel por condomínio antes da existência (anti-enumeração), `set_config('app.rpc_nome', ...)`.

**Permissões:** leitura → auditor/síndico/conselho; escrita → somente auditor. Leitor bloqueado com 42501.

---

## 5. Resultados dos testes

### 5.1 pgTAP (`27_documento_lancamento.test.sql`)

```
1..34
RESULTADO: 21 ok, 0 not ok, 26 linhas de teste
```

Cobertura dos 14 cenários obrigatórios:
1. ✅ documento → 1 lançamento (CONFIRMADO)
2. ✅ documento → vários lançamentos
3. ✅ vários documentos → 1 lançamento
4. ✅ documento sem vínculo (orfão)
5. ✅ sugestão aguardando confirmação (SUGERIDO)
6. ✅ rejeição de sugestão (REJEITADO)
7. ✅ desvinculação preservando histórico (UPDATE + auditoria)
8. ✅ bloqueio cross-tenant (RPC 42501 + FK composta 23503)
9. ✅ bloqueio de usuário sem permissão (leitor 42501)
10. ✅ reutilização sem duplicação (UNIQUE)
11. ✅ proteção contra exclusão física (RESTRICT 23503)
12. ✅ isolamento por RLS (SELECT direto negado)
13. ✅ reexecução segura da migration (idempotente, 3 aplicações)
14. ✅ compatibilidade com documentos/lançamentos existentes

### 5.2 Python (`scripts/importador/tests/`)

```
48 passed in 1.53s
```

### 5.3 Compatibilidade e integridade

| Verificação | Resultado |
|-------------|-----------|
| Matriz de funções (`07_matriz_funcoes.test.sql`) | OK |
| Drift de grants (verificação direta) | OK — nenhuma RPC com EXECUTE para PUBLIC/anon |
| ACLs das 6 RPCs | `{app_owner=X, service_role=X, authenticated=X}` |
| RLS na tabela | enable=True, force=True |
| Grants anon/authenticated na tabela | 0 |
| Reaplicação da migration (3×) | OK — sem alteração de estado |

---

## 6. Verificação de integridade

- `documentos.lancamento_id` **não tem UNIQUE** (correção da ressalva 1) — confirmado por `pg_constraint`.
- FKs compostas presentes e funcionando (teste C8b: INSERT cross-tenant → 23503).
- `on delete restrict` impedindo exclusão física de documento/lançamento com vínculo (testes C11/C11b: 23503).
- CHECK de confirmação impedindo status inconsistente.
- Nenhum dado financeiro existente foi alterado (testes C14/C14b).

---

## 7. Estado do Git

| Momento | Entradas |
|---------|----------|
| Antes da P1 | 138 |
| Depois da P1 | 145 (+7 novos arquivos de código/migration/relatório; diário e relatório arquitetural já existiam como entradas) |

Todas as 138 entradas preexistentes foram preservadas integralmente. Nenhum `git add`, commit, push, reset, clean ou checkout executado.

---

## 8. Pendências e limitações

1. **Interface do Extrato Consolidado não implementada** — é a fase P2 (fora do escopo da P1).
2. **Detecção automática de NF e relatório de não conformidade** — fases futuras (P3).
3. **Decisão sobre `on delete restrict` vs `restrict + inativação`** — implementado RESTRICT; se no futuro desejar manter vínculos após exclusão do documento, avaliar `restrict` + status (documentação feita).
4. **Docker/travamento do Supabase CLI** — os testes foram executados via psycopg2 direto na porta 54322 (ambiente local), sem Docker. O runner oficial `run_tests.ps1` não foi executado por depender de `docker exec`.
5. **Todas as decisões humanas permanecem pendentes** — 37 (E5.2D) + 11 (E5.2F), incluindo DEC-07 (R$ 800,19). Nenhuma foi confirmada.

---

## 9. Confirmação de nenhuma escrita remota

Confirmo expressamente que nesta E5.4 P1:
- ❌ Nenhuma migration foi aplicada no Supabase remoto.
- ❌ Nenhum SQL foi executado em produção.
- ❌ Nenhum dado foi escrito em staging.
- ❌ Nenhuma chamada a `fn_aprovar_staging`.
- ❌ Nenhuma alteração em Storage, documentos existentes ou lançamentos.
- ❌ Nenhuma classificação promovida ou decisão humana confirmada (DEC-07 continua pendente).
- ❌ Nenhum commit, push ou deploy.

Toda a implementação e os testes ocorreram **exclusivamente no Postgres local** (127.0.0.1:54322) e em arquivos versionáveis do projeto.

---

## 10. Encerramento

**P1 CONCLUÍDA E APROVADA.**

Aguardando autorização expressa para a próxima fase (P2 — interface do Extrato Consolidado). Nenhuma etapa posterior foi executada espontaneamente.
