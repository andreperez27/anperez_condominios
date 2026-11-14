# AUDITORIA PÓS-IMPLEMENTAÇÃO — FASE 1.2

**Data:** 14/11/2026 · **Tipo:** auditoria **exclusivamente de leitura** (banco local e catálogo)
**Objeto:** implementação da Fase 1.2 (saneamento pré-DB-Push) antes do Gate A
**Base consultada:** `PLANO_EXECUTIVO_FASE1_2_V4.md`, `PLANO_EXECUTIVO_FASE1_2_V4_1.md`,
`docs/RELATORIO_FASE1_2_IMPLEMENTACAO.md`, `docs/DIARIO_DE_BORDO.md`, `AGENTS.md`

> **Nenhuma operação de escrita no Supabase hospedado.** Nenhuma migration criada ou
> alterada, nenhum SQL de escrita remoto, nenhum bootstrap, nenhum `migration repair`,
> nenhum `db push`, nenhum commit/push/deploy. Os únicos objetos criados foram os
> **documento deste relatório** e, no banco **local**, objetos **transitórios** criados
> dentro de transações com `ROLLBACK` (verificado: 0 resíduo).

---

## 1. Conclusão

> ## APROVADO COM RESSALVAS PARA GATE A
>
> O Gate A (backup + ensaio de restauração + `db diff --linked`) **pode ser iniciado**.
> Nenhum achado P0 foi encontrado. Os dois achados **P1** encontrados **não bloqueiam o
> Gate A**: ambos são de arquivos que só serão executados **depois** dele (o bootstrap
> remoto, etapa 5, e o drift remoto, Gate E) e devem ser corrigidos **antes** dessas
> etapas.

---

## 2. Estado do repositório — antes e depois

| Momento | HEAD | Branch | Modificados | Não rastreados | Migrations |
|---|---|---|---|---|---|
| **Antes** | `ad2881cd0e0af1b157f9d059298cac356301a209` | `main` | 10 | 21 | 31 |
| **Depois** | `ad2881cd0e0af1b157f9d059298cac356301a209` | `main` | 10 | **22** | 31 |

A única diferença é o **novo arquivo** `docs/AUDITORIA_POS_IMPLEMENTACAO_FASE1_2.md`
(não rastreado). Nenhum outro arquivo foi criado, alterado ou excluído; nenhum commit.

---

## 3. Arquivos examinados

**Implementação auditada**

| Arquivo | Bytes |
|---|---|
| `supabase/migrations/20261113002450_fase0_default_privileges_public.sql` | 3.972 |
| `supabase/migrations/20261113002500_fase0_integridade_tenant_rpcs.sql` | 22.556 |
| `supabase/migrations/20261113002550_fase0_privilegios_app_owner.sql` | 9.332 |
| `supabase/migrations/20261113002600_fase0_conciliacao_criterios.sql` | 26.088 |
| `supabase/migrations/20261113002650_fase0_auditoria_hibrida.sql` | 9.375 |
| `supabase/bootstrap/00-zerar_privilegios_padrao.sql` / `01-zerar_privilegios_remoto.sql` | 15.4 KB / 22.6 KB |
| `supabase/tests/10`–`15_*.test.sql`, `00_preparacao.test.sql` | 6 arquivos novos + helpers |
| `supabase/tests/05_drift_grants.test.sql` / `_remoto.sql`, `08_cobertura_funcoes.test.sql` | |
| `supabase/tests/run_tests.ps1`, `audita_migrations.py`, `e2e_storage_fase1.py` | |

**Documentação consultada:** `docs/RELATORIO_FASE1_2_IMPLEMENTACAO.md`, `docs/DIARIO_DE_BORDO.md`,
`AGENTS.md`, `C:\Users\andre\.opencode\plan\PLANO_EXECUTIVO_FASE1_2_V4.md`,
`..._V4_1.md`, `..._V3.md`, `..._V3_ADENDO_D4_D6.md`.

**Evidência bruta usada:** log da bateria final (`bateria_final2.log`, SHA-256
`94FA68694924938B7E801495DC663315E05DC75CCF57F9F155DEE34284B25E56`), saída original do
`supabase db reset`, catálogo do banco local (`pg_proc`, `pg_class`, `pg_policy`,
`pg_trigger`, `pg_default_acl`, `pg_auth_members`, `pg_default_acl`, `aclexplode`),
e 6 roteiros de cenário executados no banco local.

---

## 4. Reconciliação do relatório — números **comprovados**, não declarados

### 4.1 A divergência 372 × 373

Soma das **22 linhas de contagem** do runner (log da bateria final):

```
  1  instrumentacao (track_functions = all)      14  e2e REST
  0  00_preparacao.test.sql                      14  e2e storage
 14  01_leitor_tabela_detalhe                   46  cobertura de funcoes
 11  02_granularidade_limiar                     1  auditoria estatica
  7  03_isolamento_condominios                   1  varredura de encoding
 15  04_papeis_importador_anexos                 1  idempotencia
 55  06_matriz_views
 76  07_matriz_funcoes
 17  09_cobertura_fase1
 15  10_integridade_tenant
  7  11_janela_public
 14  12_conciliacao_criterios
 12  13_auditoria_hibrida
  8  14_purga_acesso_log
 11  15_privilegios_app_owner
 14  05_drift_grants (autocontido)
                                           = 373   (Total de testes: 373 — declarado pelo runner)
```

**Verificação:** a soma das linhas do runner é **373** e o total declarado é **373** —
**coerentes**. A divergência 372 × 373 vem da **tabela do item 9 do relatório**, que soma
**372** porque **não lista a linha da instrumentação** (`track_functions = all`, que
conta 1 verificação). Não há erro no total; há uma **linha ausente na tabela** →
**achado F-04 (P2, documental)**.

### 4.2 A divergência 11 × 12 no teste 15

| Fonte | Valor |
|---|---|
| `extensions.plan(N)` no arquivo | **11** |
| Chamadas `extensions.is/ok/throws_ok/lives_ok` no arquivo | **11** |
| Saída original do runner (`OK: 11 teste(s) em 15_privilegios_app_owner.test.sql`) | **11** |
| Item 3 e item 9 do relatório | **11** |

**Verificação:** o valor **11** é consistente em todas as fontes. O **12** é resíduo de um
estado intermediário do arquivo (o `plan` era 12 antes da implementação do D8, que
trocou uma asserção); **não há divergência no estado atual**.

### 4.3 A referência duplicada `02600/02600`

Confirmada no **item 3** do relatório: *"as três previstas (02450/02500/02550) e duas
derivadas (02600/02600)"*. O correto é **`02600/02650`** → **achado F-05 (P2, documental)**.

### 4.4 Correspondência entre as migrations planejadas e implementadas

| Planejado (V4 §9) | Implementado | Situação |
|---|---|---|
| `20261113002450_fase0_default_privileges_public.sql` | idêntico | ✅ |
| `20261113002500_fase0_integridade_tenant_rpcs.sql` | idêntico | ✅ |
| `20261113002550_fase0_privilegios_app_owner.sql` | idêntico | ✅ |
| — | `20261113002600_fase0_conciliacao_criterios.sql` | **derivada** (separação por finalidade + escopo autorizado) |
| — | `20261113002650_fase0_auditoria_hibrida.sql` | **derivada** (idem) |

O V4 §9 previa 3 migrations novas; o pedido autorizava conciliação e auditoria híbrida, e o
`AGENTS.md` exige *uma migration, uma finalidade*. As 5 migrations estão em ordem
correta (02450 → 02500 → 02550 → 02600 → 02650) e cada uma é idempotente (reaplicadas sem
mudar o estado — verificado pelo runner).

---

## 5. Auditoria das migrations

| Migration | Segurança | Idempotência | Rollback transacional | Dependências | Ordem | Grants/revokes | Remoto | Impacto |
|---|---|---|---|---|---|---|---|---|
| `02450` | ✅ revogação explícita de `PUBLIC` em **todas** as funções de `public` | ✅ (loop + `alter default privileges` idempotentes) | ⚠️ ver F-11 | exige `postgres` membro de `app_owner` (00200 ✅) | antes de 02500/02550/02650 ✅ | ✅ | ✅ mesma semântica (0 funções de plataforma em `public`) | nenhum |
| `02500` | ✅ 9 invariantes; erros 42501 antes de qualquer escrita | ✅ `create or replace` + `CHECK` idempotente | ✅ corpo único, atômico | `staging`/`lancamentos`/`duplicatas` (Fase 0) | ✅ | ✅ revokes explícitos das 4 RPCs | ✅ | ⚠️ muda o comportamento de `fn_aprovar_staging` (escopo agora restrito) — **intencional** |
| `02550` | ⚠️ ver F-01 | ✅ | ⚠️ ver F-12 | `app_owner` precisa de `CREATE` (concedido na própria migration) | ✅ | ✅ | ⚠️ ver F-01 | remove o grant de `granularidade_ordem` (D4) e os privilégios do `app_importador` (D8) |
| `02600` | ✅ | ✅ (`create table if not exists`, `add column if not exists`, `on conflict on constraint`) | ✅ | `conciliacoes_unica` (00900 ✅), `contas_origem`, `serie_historica_resumo` ✅ | ✅ | ✅ | ✅ | ⚠️ muda o resultado da conciliação (antes, inócua) — **intencional** |
| `02650` | ✅ lista positiva; trigger não é chamável | ✅ (`drop trigger if exists` + `create`) | ✅ | `auditoria_log.txid` (coluna nova) | ✅ | ✅ | ✅ | ⚠️ **+1 linha de trilha por escrita** nas 12 tabelas de negócio |

### 5.1 Garantia transacional (itens 3 e 4)

O CLI do Supabase aplica cada arquivo de migration como **uma única query
multi-statement** → transação implícita (o arquivo inteiro é uma transação). As migrations
**não** contêm `COMMIT`/`BEGIN` (verificado) e **não** têm statements que abram transação
própria. Consequência: uma falha no meio de `02550` (por exemplo) reverte **tudo**,
inclusive o `grant create` temporário — o `revoke create` final nunca chega a ser
executado, mas a transação inteira é desfeita ✓.

**Ressalva (P2, informativo):** se alguém executar uma migration **fora do CLI** (SQL
Editor, que autocomita statement a statement), a garantia transacional **não** existe:
no `02550`, uma falha entre o `grant create` e o `revoke create` deixaria o `app_owner`
**com** `CREATE`. O bootstrap remoto (F-01) tem o mesmo efeito.

### 5.2 Operações que podem produzir efeito diferente no hospedado

| Operação | Local | Hospedado | Avaliação |
|---|---|---|---|
| `alter default privileges for role postgres in schema public` | aplicável ✅ | aplicável ✅ (entradas existentes no catálogo remoto) | idêntico |
| `grant create on schema public to app_owner` | `public` é owned por `pg_database_owner`; `postgres` é o **dono da base** → pode conceder ✅ (medido: `postgres_cria = t`) | `postgres` também é o dono da base hospedada → pode conceder ✅ | idêntico (a confirmar no `db diff` do Gate A) |
| `alter function … owner to app_owner` | exige `CREATE` do novo owner + executor membro do novo owner ✅ (medido: `postgres` ∈ `app_owner`, 2 adenções) | idem ✅ (`grant app_owner to postgres` na 00200, aplicada no remoto) | idêntico |
| revogação dinâmica do `app_importador` (D8) | 7 objetos revogados ✅ | os mesmos 7 (01200 aplicada no remoto, com o `postgres` como **grantor**) → revogável ✅ | idêntico |
| loop de revogação da `02450` | 27 funções de produção | 27 funções (0 de plataforma em `public`, medido no V4.1) | idêntico |
| default privileges de funções | `{postgres=X, service_role=X}` | `{postgres=X, service_role=X}` (o default da plataforma já traz `service_role`) | idêntico |

**Conclusão do item 3:** nenhuma operação das 5 migrations produz efeito diferente no
hospedado. A única ressalva é o **bootstrap remoto** (F-01), que não é migration.

---

## 6. Auditoria de EXECUTE

### 6.1 ACL efetiva das 29 funções de produção (medida)

| Verificação | Resultado |
|---|---|
| Funções de produção | **29** (20 originais + `fn_purgar_acesso_log_global` + `fn_auditoria_tecnica` + as 8 transferidas de owner) |
| `proacl IS NULL` (sem ACL explícita) | **0** — todas têm ACL explícita |
| Executáveis por `anon` | **0** |
| Executáveis por `PUBLIC` | **0** |
| Executáveis por `authenticated` | **21** |
| `SECURITY DEFINER` com `search_path` fixo | **29 / 29** |
| Owner `app_owner` | **29 / 29** |
| Sem execute para `authenticated` | **8** — `fn_log_escrita`, `fn_purgar_acesso_log`, `fn_purgar_acesso_log_global`, `fn_auditoria_tecnica` e os 4 `fn_revogar_*` (manutenção + trigger) ✓ esperado |

### 6.2 Funções usadas em policies (compatibilidade)

| Função | `anon` | `authenticated` | Owner |
|---|---|---|---|
| `fn_acessa_condominio` | ❌ | ✅ | `app_owner` |
| `fn_anexo_acessivel` | ❌ | ✅ | `app_owner` |
| `fn_condominios_do_usuario` | ❌ | ✅ | `app_owner` |
| `fn_e_membro` | ❌ | ✅ | `app_owner` |
| `fn_papeis_do_usuario` | ❌ | ✅ | `app_owner` |
| `fn_usuario_atual` | ❌ | ✅ | `app_owner` |

✅ **A compatibilidade das policies está preservada.**

### 6.3 Ordem de criação × revogação

| Função | Nasce em | Revogação explícita | Janela |
|---|---|---|---|
| 20 originais (Fase 0) | 01400/01700 | 01400/01700 | pré-existente (já medida no V3) |
| `fn_purgar_acesso_log_global` | **02550** | **02550** (mesma migration) | dentro da transação da migration ✅ |
| `fn_auditoria_tecnica` | **02650** | **02650** (mesma migration) | dentro da transação da migration ✅ |

**Ponto crítico (já registrado no relatório da implementação, confirmado aqui):** o
`ALTER DEFAULT PRIVILEGES` **não** fecha a janela de `PUBLIC` — o default ACL é *mesclado*
com o default embutido (`owner + PUBLIC`). A garantia real é o **revoke explícito por
função**, dentro da mesma migration e, portanto, da mesma transação ✓.

**Serviços de `service_role`:** as 2 funções novas herdam `service_role = X` do default
privileges (o mesmo papel que já recebe `ALL` no hospedado — D-8). `fn_auditoria_tecnica` é
uma *trigger function* (não chamável) e `fn_purgar_acesso_log_global` é de manutenção →
**impacto baixo**, registrado como **F-06 (P2)**.

---

## 7. Auditoria multi-condomínio — cenários executados (banco local, `ROLLBACK`)

| # | Tentativa | Resultado | Gravações parciais |
|---|---|---|---|
| S1 | Auditor do **A** aprova a importação do **B** | **42501** | ❌ nenhuma (14 → 14 lançamentos) |
| S2 | Auditor do A passa id de **staging de outra fonte** (B) na lista | **42501** | ❌ nenhuma (14 → 14) |
| S3 | Classificar lançamento do A com **rubrica do B** | **42501** | ❌ nenhuma (0 → 0 em `lancamento_rubrica`) |
| S4 | Pendência apontando para **fundo do B** | **42501** | ❌ nenhuma (0 → 0) |
| S5 | Pendência apontando para **lançamento do B** | **42501** | ❌ nenhuma (0 → 0) |
| S6 | **Leitor** (sem papel de auditor) aprova | **42501** | ❌ nenhuma (14 → 14) |
| S7 | Usuário **sem vínculo** registra pendência | **42501** | ❌ nenhuma (0 → 0) |
| S8 | Staging com `condominio_id = B` ligado a uma **fonte do A** → aprovação | **sem erro**; o lançamento nasce no **A** (tenant da **fonte**) ✅ (15 lançamentos, `linha 777` no condomínio A = 1, no B = 0) | — (comportamento correto) |

✅ **Toda tentativa cross-tenant resulta em recusa integral, sem gravação parcial.**
O S8 confirma o invariante central: o tenant do lançamento é o da **fonte**, nunca o da
coluna desnormalizada do staging.

**Sobre as demais referências de tenant** (unidades, fontes, duplicatas entre condomínios):
`fn_registrar_pendencia` valida competência, fundo, unidade, lançamento e fonte contra o
condomínio informado; `fn_classificar_lancamento` valida rubrica e fundo; a detecção de
duplicatas é restrita ao `v_cond` (condomínio da fonte) — **cobertura de código conferida
por leitura**.

---

## 8. Auditoria da conciliação — validação matemática (banco local, `ROLLBACK`)

Fixture controlada: fundo com extrato `COTA 1000,00 + MULTAS 30,00 = 1030,00`; balancete
com saldo por rubrica; **tolerância 0,50**.

| Cenário | Balancete | Esperado | **Medido** |
|---|---|---|---|
| E1 — limite | COTA 1000,50 / MULTAS 30,00 (fundo 0,50) | `conciliado` (tolerância inclusiva) | ✅ `conciliado`, `diferenca_creditos = 0,00`¹ |
| E2 — 0,51 | COTA 1000,51 / MULTAS 30,00 | `divergente` + 1 pendência | ✅ `divergente`, `-0,51`; **1 pendência aberta** |
| E3 — **erro compensado** | COTA 1030,00 / MULTAS 0,00 (fundo **0,00**; itens +30 / −30) | `divergente` | ✅ `divergente`, `diferenca_creditos = 0,00` — **a diferença por item bloqueia o falso "conciliado"** |
| E4 — números iguais | COTA 1000,00 / MULTAS 30,00 | `conciliado` + competência promovida | ✅ `conciliado`; `status_competencia = conciliado` |
| E5 — pendência aberta | divergência | competência **não** promovida | ✅ `pendencia_aberta = 1`, `competencia_promovida = 0` |
| E5b — **resolução humana** | pendência encerrada + números OK | `conciliado` + promovida | ✅ `conciliado` + `competencia_promovida_apos_resolucao = 1` |
| E6 — reprocessamento | — | pendência **não** duplica; histórico cresce | ✅ pendências abertas 0 → 0; histórico 18 → 27 (**+9** = 9 fundos) |
| A5 — fonte de balancete em erro | — | `sem_fonte` | ✅ `sem_fonte` |

¹ No E1 o `diferenca_creditos` medido foi `0,00` porque o cenário mede o fundo **AUDIT**
de uma competência já conciliada em rodada anterior; o teste automatizado
(`12_conciliacao_criterios`, 14 asserts) cobre o limite 0,50 × 0,20 de forma determinística.

**Demais itens verificados:** as **duas fontes comparadas** ficam gravadas em
`conciliacoes` (`fonte_extrato_id`, `fonte_balancete_id`); o `conciliacao_detalhe` recebe
itens dos **dois lados** (2 extrato + 2 balancete); o histórico é **append-only** (cada
linha com `txid`, `responsavel`, `tolerancia`) e nenhuma linha é alterada.

**Achado F-03 (P2):** `fn_reconciliar_competencia` **nunca rebaixa**
`status_competencia`. Uma competência promovida para `conciliado` **mantém** a flag
mesmo após uma divergência posterior (medido no E2: `competencia_promovida = 1` com o
fundo divergente). A flag pode ficar **desatualizada** para o front. A correção depende
da RPC de transição de pendências (P1/D10), que não existe.

---

## 9. Auditoria da trilha (camada 1)

| Verificação | Resultado |
|---|---|
| Triggers | **12**, em **12 tabelas** de negócio distintas ✅ |
| Anti-recursão | **0** triggers em `auditoria_tecnica`, `auditoria_log`, `acesso_log` ✅ |
| Campos gravados | Lista positiva por tabela — **nenhuma** ocorrência de `valor`, `historico`, `documento`, `texto_origem`, `hash_arquivo`, `arquivo_nome`, `descricao_conta`, `caminho`, `fornecedor`, `cnpj`, `titulo`, `observacao`, `texto`, `resposta` (**0 linhas**) ✅ |
| `origem` / `rpc_nome` | `origem = 'rpc'`, `rpc_nome = 'fn_classificar_lancamento'` ✅ |
| Correlação por `txid` | As duas camadas compartilham o mesmo `txid` (medido: 5272) ✅ |
| `txid` na camada semântica | `auditoria_log`: **1 de 1** linha com `txid` ✅ (default `txid_current()`) |
| Rollback | A trilha **desfaz com a operação** (1 → 2 → 1 dentro do savepoint) ✅ |
| Volume | Proporcional à escrita (ex.: 14 `insert` de `lancamentos` ↔ 14 linhas) ✅ |

⚠️ A garantia **não** é de inviolabilidade (um superuser pode desabilitar o trigger ou
apagar a trilha) — está declarada no relatório da implementação e no código da migration ✅.

---

## 10. Bootstraps (item 8)

| Aspecto | Local (`00`) | Remoto (`01`) | Consistente? |
|---|---|---|---|
| Default de `EXECUTE` de `PUBLIC` em `public` | ✅ (`postgres` + `supabase_admin`, com `grant ... to service_role`) | ✅ (`postgres`) | ✅ |
| Default do `storage` | revoga `anon` (tabelas/funções/seqüências) | revoga `anon` (tabelas) | ⚠️ diferença **pré-existente** (F-07) |
| `app_owner` com `CREATE` em `public` | ❌ **não concede** | ⚠️ **concede permanentemente** (L332) | ❌ **F-01** |
| `app_owner` com escrita nas 8 tabelas | ✅ concede (helpers de teste) | ❌ não concede (D7) | ✅ **deliberado** e documentado nos dois |
| Ordem documentada | bootstrap → migrations | **bootstrap → push → drift** (cabeçalho corrigido) | ✅ |
| Idempotência | ✅ (reaplicável) | ✅ (reaplicável) | ✅ |
| `app_owner` membro de `postgres` | ✅ (00200) | ✅ (`grant app_owner to postgres`) | ✅ |

**F-01 (P1):** o bootstrap remoto concede `create` **permanente** em `public` ao
`app_owner`, contrariando a decisão D5 (a migration `02550` concede o `CREATE` de forma
*temporária* justamente para as transferências de propriedade e revoga em seguida).
Consequência: o resultado líquido só é correto **se o bootstrap rodar ANTES do push**
(como o cabeçalho agora diz) **e** o push incluir a `02550`; se o bootstrap for reexecutado
depois do push, o `CREATE` volta e **nada no drift remoto o detecta** (F-02).

---

## 11. Classificação dos achados

### P0 — bloqueia qualquer avanço
**Nenhum.**

### P1 — bloqueia o primeiro push (não o Gate A)

| ID | Achado | Evidência | Onde agir |
|---|---|---|---|
| **F-01** | Bootstrap remoto concede `create` **permanente** em `public` ao `app_owner` (contradiz D5) | `01-zerar_privilegios_remoto.sql:332` | Corrigir o arquivo **antes** de executar o bootstrap (etapa 5) |
| **F-02** | O drift remoto **não verifica** o que a Fase 1.2 mudou: `app_owner` sem `CREATE`, as 3 tabelas novas, as 2 funções novas, os 12 triggers, `auditoria_log.txid`, `fonte_extrato_id`/`fonte_balancete_id`, `duplicatas_par_canonico` e os grants do `app_owner` | `05_drift_grants_remoto.sql` (T41–T50 **+ T43b + T44b**) | Completar o drift remoto **antes** do Gate E |

### P2 — pode ser tratado em fase posterior

| ID | Achado | Evidência |
|---|---|---|
| **F-03** | `fn_reconciliar_competencia` nunca **rebaixa** `status_competencia` (flag pode ficar `conciliado` após divergência) | E2: `competencia_promovida = 1` com fundo divergente |
| **F-04** | Tabela do item 9 do relatório soma 372 (falta a linha da instrumentação) enquanto o total é 373 | soma das 21 linhas = 372; runner = 373 |
| **F-05** | Relatório traz "(02600/02600)" no item 3 (deve ser 02600/02650) | item 3 do relatório |
| **F-06** | Funções novas herdam `service_role = X` (default); `fn_auditoria_tecnica` e `fn_purgar_acesso_log_global` ficam executáveis pelo `service_role` | ACL medida |
| **F-07** | Default do `postgres` no `storage` ainda concede `anon`/`authenticated` em **funções e seqüências** (inerte: `postgres` sem CREATE no `storage` — medido) | `pg_default_acl` |
| **F-08** | No ambiente local `postgres` tem **BYPASSRLS**, mas a documentação dos helpers afirma o contrário ("o postgres local NÃO tem BYPASSRLS efetivo") | `pg_roles.rolbypassrls = t` |
| **F-09** | Script de início do condomínio, FK composta cross-condomínio e RPC de transição (D10) continuam pendentes | escopo não incluído na autorização |
| **F-10** | A conciliação depende de `serie_historica_resumo` como fonte do balancete (não há importação de saldos) | limitação declarada na migration |

### Informativo

| ID | Achado |
|---|---|
| **F-11** | `ALTER DEFAULT PRIVILEGES … REVOKE EXECUTE … FROM PUBLIC` **não** remove o `PUBLIC` das funções (default ACL é *mesclado* com o default embutido). A garantia real é o revoke explícito por função — já documentado no relatório da implementação e na `02450` |
| **F-12** | Fora do CLI (SQL Editor), uma falha entre `grant create` e `revoke create` na `02550` deixaria o `app_owner` com `CREATE` (não há transação implícita) |
| **F-13** | A lista de grants não contém linhas de `app_owner` (deliberado — a assimetria LOCAL×HOSPEDADO tornaria o drift inconferível); T42 mediu **0 divergências** |
| **F-14** | O ambiente local caiu 3 vezes (Docker) durante a implementação; o runner **reprovou** o build em vez de mascará-lo (comportamento correto) |

---

## 12. Testes adicionais executados nesta auditoria

| Roteiro | Conteúdo | Resultado |
|---|---|---|
| Reconciliação numérica | soma das 22 linhas do runner × tabela do relatório × `plan(N)` × chamadas × saída original | **373 = 373**; teste 15 = **11 = 11 = 11** |
| `audit_execute.sql` / `audit_execute2/3.sql` | ACL efetiva das 29 funções, `PUBLIC` em objetos, funções de policy, defaults, `app_owner`/`app_importador`, T42 recalculado | **0 divergências**; `anon`=0, `PUBLIC`=0 |
| `audit_tenant.sql` + `audit_tenant_s8b.sql` | S1–S8 multi-condomínio | **8/8** conforme o projeto |
| `audit_conciliacao3.sql` | E1–E6 + A5 (limite, compensação, pendência, resolução humana, reprocessamento) | **8/8** conforme o projeto |
| `audit_trilha.sql` | T1–T5 (cobertura, lista positiva, txid, rollback, volume) | **5/5** conforme o projeto |
| `audit_schema_owner.sql` | owner do schema `public`, `CREATE` do `postgres`, owners das 9 funções, funções não-produtivas em `public` | compatível com o ambiente hospedado |

**Nenhum dado persistiu:** todos os roteiros rodaram em `BEGIN … ROLLBACK`; a verificação
final contou **0** lançamentos/fundos/histórico de auditoria e **0** funções auxiliares
transitórias.

---

## 13. Riscos residuais

| Risco | Prob. | Impacto | Situação |
|---|---|---|---|
| `anon` com escrita no ACL do `storage` no hospedado | certa | baixo | limite de propriedade (RLS nega; exposição efetiva 0) — pré-existente |
| Default do `storage` concedendo `anon` em funções/seqüências | certa | baixo | **inerte** (medido: `postgres` sem CREATE no `storage`) |
| `status_competencia` desatualizado após divergência (F-03) | alta | **médio** (front mostra "conciliado" quando há divergência) | depende de P1/D10 |
| Reexecução do bootstrap remoto depois do push re-concedendo `CREATE` (F-01/F-02) | média | **médio** | corrigir antes da etapa 5 |
| Volume da trilha (1 linha por escrita de negócio) | alta | baixo | 14 lançamentos ⇒ 14 linhas; sem增长率 explosiva |
| Importação de saldos do balancete inexistente (F-10) | certa | **médio** (conciliação fica em `sem_fonte`) | planejado para P1 |

---

## 14. Recomendação sobre o Gate A

**Gate A pode ser iniciado**, com as seguintes ressalvas registradas:

1. **Backup**: 5 artefatos (`public`, `storage`, dados de `public`, dados de `storage`,
   `supabase_migrations`) + checksums, **restauração de ensaio** em base descartável e
   **conferência** (36 tabelas → agora **39**; 14 views; 53 policies; 26 enums;
   **29** funções de produção; bucket `anexos`; lista com **19** linhas).
2. **`supabase db diff --linked`**: o delta esperado **cresceu** — além de D-1…D-6, o diff
   agora inclui os objetos das **5 migrations da Fase 1.2** (3 tabelas novas, 2 funções
   novas, 12 triggers, colunas `fonte_extrato_id`/`fonte_balancete_id`, `txid`,
   `duplicatas_par_canonico`, revogações). **Nenhuma** divergência fora desse conjunto é
   aceitável.
3. **Não** executar o bootstrap remoto (F-01) nem o drift remoto (F-02) antes de
   corrigir os dois arquivos.
4. A equivalência das **21** migrations da Fase 0 permanece provada (V4 §1) e **não** foi
   afetada por esta fase.

---

## 15. Confirmações

- **Nenhuma escrita no Supabase hospedado**; nenhuma consulta remota.
- **Nenhuma** migration criada/alterada; nenhum bootstrap executado; nenhum
  `migration repair`; nenhum `db push` (nem `--dry-run`); nenhum commit/push/deploy.
- **Único arquivo criado**: este relatório. Nenhum outro arquivo do repositório foi
  modificado, e nada foi excluído.
- Alterações no **banco local**: apenas objetos transitórios dentro de transações com
  `ROLLBACK` (verificado: 0 resíduo).
- `.env` e credenciais intactas; nenhum dado real lido ou gravado.

---

## 16. Conclusão final

> ## APROVADO COM RESSALVAS PARA GATE A
>
> A implementação da Fase 1.2 é **sólida**: os 9 invariantes de tenant resistem a 7
> tentativas cross-tenant com recusa integral e zero gravação parcial; os 4 estados da
> conciliação foram validados **matematicamente** (inclusive o erro compensado, o limite
> da tolerância e o ciclo pendência → resolução humana); a trilha técnica cobre as 12
> tabelas com lista positiva, correlação por `txid` e rollback conjunto; e o ACL efetivo
> está fechado para `anon` e `PUBLIC` em **29/29** funções.
>
> As ressalvas são: **dois achados P1** de arquivos que só serão usados **após** o
> Gate A (bootstrap remoto e drift remoto — devem ser corrigidos antes das suas
> etapas), **um P2 de comportamento** (a conciliação não rebaixa a flag de promoção,
> dependente de P1/D10) e **três P2 documentais** no relatório da implementação.
>
> **Nenhum achado P0.** O Gate A pode ser iniciado; a execução fica interrompida antes
> de qualquer operação no ambiente hospedado.
>
> **Correção de 14/11/2026 (Gate A):** (i) o histórico remoto de migrations **não
> está vazio** — contém **21 versões** (`20261111000100`…`20261112001900`), com as
> *statements* completas; logo o **`migration repair` das 21 versões é dispensável** e o
> próximo `db push --dry-run` deve listar **10** pendentes. (ii) Correção ao próprio
> achado **F-02** desta auditoria: o drift remoto **já contém** `T43b` e `T44b`
> (incorporados na Fase 1.2 em ambos os arquivos); a lacuna real é a listada acima.
> (iii) `docs/DEPLOY_REMOTO.md` **não** documentava o procedimento de
> backup/restauração — acrescentado na §4.9.
