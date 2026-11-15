# Relatório de conclusão — FASE 1 (Plano de Correções Pós-Auditoria V2.2)

**Data:** 13/11/2026
**Escopo:** A1 (RLS de `pendencias`), A5 (agregações que retornam NULL), A2 (policy de
UPDATE dos anexos), A7 (privilégios de `anon` no Storage) e o bootstrap correspondente.
**Ambiente:** Supabase local (`127.0.0.1:54321`) e arquivos do repositório.
**Nenhum** commit, push, deploy ou aplicação no banco remoto foi feito.

---

## 1. Estado inicial

| Item | Valor verificado no início |
|---|---|
| HEAD | `ad2881cd0e0af1b157f9d059298cac356301a209` (`ad2881c`) |
| `git status` | limpo (sem modificação, sem arquivo novo) |
| Remote | `origin` = repositório **privado** (nenhuma operação de rede feita) |
| Banco | container `supabase_db_anperez_condominios` **Up (healthy)**; ambiente local |
| Migrations existentes | 21 arquivos (`20261111000100` … `20261112001900`) |
| Colisão de nome | nenhuma — as 4 migrations da Fase 1 usam o prefixo novo `2026111300` |
| Bateria de segurança | **267** verificações verdes (baseline) |
| Guardas do repositório | `.gitignore` bloqueando dado do condomínio; `AGENTS.md` com as regras invioláveis |

Nenhuma credencial, `.env` ou configuração de produção foi alterada. O bundle com o
histórico original continua fora do repositório, em `~\.opencode\backups\`.

---

## 2. Arquivos criados e modificados

### Criados (7)

| Arquivo | Papel |
|---|---|
| `supabase/migrations/20261113002000_fase0_rls_pendencias.sql` | **A1** — ativa o RLS de `pendencias` |
| `supabase/migrations/20261113002100_fase0_agregados_coalesce.sql` | **A5** — `coalesce` nas 10 somas das 5 views financeiras |
| `supabase/migrations/20261113002200_fase0_storage_policy_update.sql` | **A2** — policy de UPDATE do bucket `anexos` |
| `supabase/migrations/20261113002300_fase0_storage_privilegios_anon.sql` | **A7** — revogação do `anon` no Storage, com verificação de catálogo |
| `supabase/tests/09_cobertura_fase1.test.sql` | 14 asserções pgTAP da Fase 1 |
| `supabase/tests/e2e_storage_fase1.py` | 13 verificações do Storage pela API HTTP real |
| `docs/RELATORIO_FASE1_POS_AUDITORIA.md` | este relatório |

### Modificados (5)

| Arquivo | O que mudou |
|---|---|
| `supabase/bootstrap/00-zerar_privilegios_padrao.sql` | nova seção `storage`: revoga `insert/update/delete` do `anon` em `storage.objects` e `storage.buckets`, revoga os *default privileges* dos papéis que criam objeto no schema `storage` e **verifica o catálogo depois** |
| `supabase/bootstrap/01-zerar_privilegios_remoto.sql` | idem para o banco hospedado, com `WARNING` explícito sobre a limitação de propriedade do `postgres` e consulta das policies expostas |
| `supabase/bootstrap/reset_local.ps1` | envia os SQL por `docker cp` + `psql -f` (o pipe do PS 5.1 corrompia acentos) |
| `supabase/tests/run_tests.ps1` | registra os 2 testes novos; lista de idempotência com as 7 migrations em ordem cronológica; normalizado para ASCII puro |
| `docs/DIARIO_DE_BORDO.md` | nova seção da Etapa 10 |

---

## 3. Descrição de cada migration

### 02000 — A1: RLS de `pendencias`

**Defeito:** na migration `20261111001000`, o comando
`alter table public.pendencias enable row level security;` ficou colado ao comentário
acima e virou texto. O `force row level security` da linha seguinte aplicou-se, mas
sem o `enable` o RLS nunca é ativado — as 2 policies da tabela ficavam **inertes**.

**Correção:** `alter table public.pendencias enable row level security;` + comentário
de tabela documentando a regra (leitura por papel nominal; escrita só pelo auditor).

**Por que o comportamento observável não muda:** não existe GRANT de
`SELECT/INSERT/UPDATE/DELETE` em `pendencias` (o teste de drift T41 confere), então
nenhuma leitura indevida é observável hoje. O que muda é que **a policy passa a valer
de fato** — sem isso, um GRANT acidental exporia a fila de pendências de todos os
condomínios (título, descrição e ligações com unidade e lançamento).

**Rollback:** `alter table public.pendencias disable row level security;`

### 02100 — A5: agregações que devolviam NULL

**Defeito:** nas 5 views financeiras, as somas usavam
`sum(l.valor) filter (where l.tipo_movimento = ...)` sem `coalesce`. O `sum` de um
filtro que não casa nenhuma linha devolve `NULL` (e não `0`), e `credito - NULL = NULL`.

**Correção:** `coalesce(sum(...) filter (...), 0)` nas 10 somas (2 por view). As
definições foram **geradas programaticamente** a partir da migration `01800` (que está
aplicada), trocando apenas o `coalesce` — a lista e a ordem das colunas são idênticas,
exigência do `create or replace view`. A migration também traz `revoke`/`grant`
explícitos das 5 views (regra do projeto e exigência do auditor estático).

**O que NÃO mudou:** a regra de supressão por limiar (que devolve `NULL` +
`suprimido = true`) permanece intacta — uma célula suprimida continua `NULL` e continua
distinguível de uma célula que vale zero.

**Rollback:** reaplicar a `01800` (está no histórico do repositório) — ela recria as
5 views sem o `coalesce`.

### 02200 — A2: policy de UPDATE dos anexos

**Defeito real (reclassificado de ALTO para MÉDIO):** a policy `anexos_atualizacao`
exigia apenas que o primeiro segmento do caminho fosse um condomínio do usuário —
sem exigir **papel**. `INSERT` e `DELETE` exigiam auditor; `UPDATE` não exigia papel
nenhum. O cruzamento entre condomínios via `UPDATE` **não** era possível: sem
`WITH CHECK`, o próprio `USING` vira `WITH CHECK` implícito no PostgreSQL, e a linha
nova precisa satisfazê-lo.

**Correção:** `UPDATE` passa a exigir papel de auditor (espelhando `INSERT` e
`DELETE`), com `WITH CHECK` escrito de forma **explícita** (redundante por desenho do
motor, mas deixa a regra no código e não dependente de um detalhe de implementação).

**Rollback:** `drop policy anexos_atualizacao on storage.objects;` e recriar a versão
anterior (a que está em `20261111001500`).

### 02300 — A7: privilégios do `anon` no Storage

**Investigação (13/11/2026):** o `anon` tinha `INSERT/UPDATE/DELETE` em
`storage.objects` e `storage.buckets`. A origem é um **GRANT explícito do template do
Storage da plataforma** (o grantor no ACL é o owner, `supabase_storage_admin`), e **não**
um default privilege. O `postgres` (que executa as migrations) não tem `CREATE` no
schema `storage` e não é o owner → **não pode revogar**.

**O que a migration faz (na ordem):**

1. mede o ACL **antes**;
2. **tenta** revogar `insert, update, delete` de `anon` em `storage.objects`;
3. mede o ACL **depois** e confere `has_table_privilege`;
4. registra o resultado **real**:
   - `NOTICE` de sucesso se o privilégio saiu;
   - `WARNING` com o ACL remanescente (antes e depois) se **não** saiu — **sem
     simular sucesso**;
5. tenta revogar os *default privileges* de `anon` para os papéis que realmente criam
   objeto no schema `storage` (`supabase_storage_admin` e `supabase_admin`) — o que só
   é aplicável onde o executor puder alterar os defaults de outro papel (local:
   `supabase_admin`, superuser → o **bootstrap** faz isso).

**Proteção efetiva (a que não depende de privilégio de tabela):** as 4 policies do
bucket `anexos` são `to authenticated`. Não há policy nenhuma para `anon` nem para
`public` no schema `storage` → o RLS nega tudo ao `anon`, mesmo com o privilégio de
tabela. A revogação é uma camada a mais; a autoridade continua sendo o RLS, que a
plataforma não reaplica.

**Rollback:** `grant insert, update, delete on storage.objects to anon;` (o bootstrap
local deixa o estado limpo; nada precisa ser desfeito no remoto, porque a revogação
não foi aplicável lá).

---

## 4. Resultado dos testes

**Bateria completa: 294 verificações, `BUILD OK`** (baseline 267 → **+27**:
14 do `09_cobertura_fase1` + 13 do e2e de Storage).

| Bloco | Verificações | Resultado |
|---|---|---|
| instrumentação (`track_functions = all`) | 1 | OK |
| `00_preparacao.test.sql` | 0 | OK |
| `01_leitor_tabela_detalhe.test.sql` | 14 | OK |
| `02_granularidade_limiar.test.sql` | 11 | OK |
| `03_isolamento_condominios.test.sql` | 7 | OK |
| `04_papeis_importador_anexos.test.sql` | 15 | OK |
| `06_matriz_views.test.sql` | 55 | OK |
| `07_matriz_funcoes.test.sql` | 76 | OK |
| **`09_cobertura_fase1.test.sql` (novo)** | **14** | **OK** |
| `05_drift_grants.test.sql` (drift de grants) | 7 | OK |
| auditoria estática das migrations | 1 | OK |
| varredura de encoding | 1 | OK |
| e2e REST (token real) | 33 | OK |
| **e2e de Storage (novo, API real)** | **13** | **OK** |
| cobertura de funções | 45 | OK |
| idempotência (reaplica 7 migrations e compara o estado) | 1 | OK |

### As 14 asserções da Fase 1 (`09_cobertura_fase1.test.sql`)

| # | Assert | O que prova |
|---|---|---|
| 1 | `T-RLS-TODAS` | as 36 tabelas do schema `public` têm RLS **e** FORCE (A1) |
| 2 | `T-MEMBROS-1` | o membro não alcança `public.membros` (sem GRANT) |
| 3 | `T-MEMBROS-2` | o membro vê **apenas o próprio** perfil (regressão do B11) |
| 4 | `T-SEM-DEB` | nenhuma célula **não suprimida** com crédito/débito `NULL` (A5) |
| 5 | `T-SEM-CRE` | nenhuma célula **não suprimida** com saldo `NULL` (A5) |
| 6 | `T-SOMA-FUNDOS` | a soma dos saldos por fundo = o consolidado (A5) |
| 7 | `T-SOMA-ZERO` | a célula só com crédito tem débito = **0**, e não `NULL` (A5) |
| 8 | `T-BRUTO-LIQ` | bruto e líquido consolidados coincidem |
| 9 | `T-MEMBROS-3` | nenhuma view expõe dados de perfis ou de membros |
| 10 | `T-ANX-LEI` | leitor: `UPDATE` no bucket afeta **0 linhas** (A2) |
| 11 | `T-ANX-DEL` | leitor: `DELETE` no bucket **não apaga** (A2) |
| 12 | `T-ANX-AUD` | auditor: `UPDATE` afeta **1 linha** (A2) |
| 13 | `T-ANX-XC` | objeto **não** pode mudar de condomínio — erro 42501 (A2) |
| 14 | `T-ANON-POL` | **nenhuma** policy de storage expõe o bucket a `anon`/`public` (A7) |

### As 13 verificações do e2e de Storage (HTTP real, token real)

| # | Cenário | Resultado medido |
|---|---|---|
| 1 | auditor sobe objeto em caminho **com** registro em `anexos` | HTTP 200 |
| 2 | auditor sobe objeto em caminho **sem** registro | HTTP 400 / `403 AccessDenied` (regra de visibilidade) |
| 3 | leitor tenta **substituir** (PUT) | HTTP 400 / `403 AccessDenied` |
| 4 | leitor tenta **apagar** (DELETE) | HTTP 400 / `403 Access denied` |
| 5 | auditor substitui | HTTP 200 |
| 6 | auditor escreve no path de **outro condomínio** | HTTP 400 / `403 AccessDenied` |
| 7 | preparação do anexo liberado | HTTP 200 |
| 8 | leitor baixa o anexo liberado | HTTP 200 (22 bytes) |
| 9 | `anon` baixa o objeto | HTTP 400 / `404 Object not found` |
| 10 | `anon` lista o bucket | HTTP 200 `[]` (nenhum objeto exposto) |
| 11–13 | cleanup dos 3 objetos de teste | HTTP 200 (um deles: `404`, nunca existiu) |

---

## 5. Evidências de RLS

```text
-- todas as tabelas do schema public
 tabelas | com_rls | com_force | sem_protecao
---------+---------+-----------+-------------
      36 |      36 |        36 |            0

-- a tabela do achado A1
 relname   | rls | force
-----------+-----+-------
 pendencias | t   | t

-- as policies de pendencias (agora efetivas)
      polname       | polcmd | polroles
--------------------+--------+----------
 pendencias_leitura | r      | {16444}
 pendencias_escrita | *      | {16444}
```

`{16444}` = `authenticated`. Nenhuma policy de `public` ou `anon` em nenhuma tabela do
schema `public`.

---

## 6. Evidências do Storage

```text
-- policies do bucket anexos (todas para authenticated)
      polname       | polcmd | polroles
--------------------+--------+----------
 anexos_atualizacao | w      | {16444}
 anexos_escrita     | a      | {16444}
 anexos_leitura     | r      | {16444}
 anexos_remocao     | d      | {16444}

-- ACL final de storage.objects
{...,anon=r/supabase_storage_admin,authenticated=arwd/postgres}
```

**A7 — resultado real da revogação (medido no catálogo depois da tentativa):**

| Cenário | Resultado |
|---|---|
| `anon` com `INSERT`/`UPDATE`/`DELETE` **antes** do bootstrap | `t` (concessão do owner da plataforma) |
| migration `02300` aplicada pelo `postgres` (dono diferente) | `WARNING` com o ACL antes/depois **idêntico** → revogação **não aplicável** por esse papel |
| bootstrap local (roda como `supabase_admin`, superuser) | `NOTICE`: `privilegio de escrita do anon removido` |
| `anon` com `INSERT`/`UPDATE`/`DELETE` **depois** do bootstrap | `f` (removido) |
| `anon` com `SELECT` | `t` (concessão da plataforma, mantida de propósito — ver riscos residuais) |
| policies de storage para `anon`/`public` | **0** → exposição efetiva = **zero** |

O `WARNING` capturado da execução real da migration:

```text
WARNING:  A7: o papel anon AINDA tem privilegio de escrita em storage.objects.
ACL antes : {...,anon=arwd/supabase_storage_admin,...}
ACL depois: {...,anon=arwd/supabase_storage_admin,...}
WARNING:  A7: nao foi possivel revogar os default privileges de supabase_storage_admin
no schema storage (falta de propriedade). O bootstrap local faz isso.
```

---

## 7. Resultado da validação das agregações (A5)

**Medição do antes e depois no mesmo dado (condomínio A, 2026-10):**

```text
      fundo       | sem_coalesce | com_coalesce | creditos
------------------+--------------+--------------+----------
 BENFEITORIAS     |              |            0 |    50.00   <- antes: NULL
 CONTA CONDOMINIO |        50.00 |        50.00 |  1030.00
```

**Saída das views depois da correção (sessão autenticada do leitor):**

```text
    fundo_nome    | qtd_lancamentos | qtd_unidades | creditos | debitos | saldo_movimento | suprimido
------------------+-----------------+---------------+----------+---------+-----------------+-----------
 BENFEITORIAS     |               1 |             0 |    50.00 |       0 |           50.00 | f
 CONTA CONDOMINIO |              13 |            11 |  1030.00 |  50.00 |          980.00 | f
```

**Soma dos saldos por fundo × consolidado:**

```text
 soma_fundos | consolidado | liquido
-------------+-------------+---------
     1030.00 |     1030.00 | 1030.00
```

**A divergência silenciosa de R$ 50 sumiu.** Antes: a soma dos fundos dava **980**
contra um consolidado de **1.030** — sem erro em lugar nenhum. As 5 views têm 2
`coalesce` cada (10 no total), conferido no catálogo.

---

## 8. Resultado do build

```text
OK: instrumentacao (track_functions = all)
OK: 14 teste(s) em 01_leitor_tabela_detalhe.test.sql
OK: 11 teste(s) em 02_granularidade_limiar.test.sql
OK: 7 teste(s) em 03_isolamento_condominios.test.sql
OK: 15 teste(s) em 04_papeis_importador_anexos.test.sql
OK: 55 teste(s) em 06_matriz_views.test.sql
OK: 76 teste(s) em 07_matriz_funcoes.test.sql
OK: 14 teste(s) em 09_cobertura_fase1.test.sql
OK: 7 verificacao(oes) de drift em 05_drift_grants.test.sql
OK: auditoria estatica das migrations
OK: varredura de encoding
OK: 33 verificacao(oes) no e2e
OK: 13 verificacao(oes) no e2e de storage
OK: 45 verificacao(oes) de cobertura de funcoes
OK: migrations reaplicadas sem mudar o estado (idempotentes)

Total de testes: 294
BUILD OK
```

Complementos que foram corrigidos no caminho (todos dentro do escopo da Fase 1):

- `run_tests.ps1` estava com caracteres não-ASCII (o PS 5.1 lê `.ps1` sem BOM como ANSI)
  → normalizado para ASCII puro;
- a lista de idempotência não incluía a `02100` → a reaplicação da `01800` tirava o
  `coalesce` e a verificação acusava "reaplicação mudou o estado" → lista completada com
  as 7 migrations em ordem cronológica;
- a `02100` faltava `revoke`/`grant` explícitos das views → acrescentados (exigência do
  auditor estático);
- o `reset_local.ps1` mandava os SQL pelo pipe do PS 5.1, corrompendo acentos →
  passou a usar `docker cp` + `psql -f` (bytes íntegros).

---

## 9. Riscos residuais

1. **`anon` mantém `SELECT` em `storage.objects`** (concessão do owner da plataforma).
   Não há policy para `anon`/`public`, então o RLS devolve **zero linhas** — a
   exposição efetiva é nula. A revogação do `SELECT` **não** foi feita de propósito:
   ela quebraria o mecanismo de bucket público da plataforma (que depende do
   privilégio de tabela + policy), e o achado A7 tratava das permissões de escrita.
2. **A plataforma reaplica o `GRANT` do `anon` a cada inicialização do projeto.**
   Por isso o bootstrap local é idempotente e precisa rodar depois que o ambiente
   está de pé (comprovado: após `supabase stop`/`start`, o `anon` voltou a ter
   escrita e o bootstrap refez a revogação).
3. **No banco hospedado a revogação não é aplicável** pelo `postgres` (falta de
   propriedade). A proteção continua sendo o RLS (nenhuma policy para `anon`), e o
   `01-zerar_privilegios_remoto.sql` registra o `WARNING` em vez de fingir sucesso.
4. **Achado novo (não previsto no plano): o `INSERT ... ON CONFLICT DO UPDATE` do
   storage-api exige que o caminho já tenha registro em `anexos`.** Medido e
   explicado: para `ON CONFLICT DO UPDATE`, o PostgreSQL exige `SELECT` no alvo e
   **reutiliza as policies de SELECT como verificação de INSERT**, avaliadas contra a
   linha nova; como a policy de leitura exige `fn_anexo_acessivel(name)`, um objeto
   cujo caminho ainda não tem registro em `anexos` é recusado (403), **mesmo pelo
   auditor**. A ordem correta do fluxo (front) é: **registrar o anexo → subir o
   arquivo**. Isso é uma restrição de uso, não uma falha de segurança: o objeto sem
   registro fica invisível para todos de qualquer forma.
5. **O `DELETE` direto em `storage.objects` é bloqueado pela trava da plataforma**
   (`storage.protect_delete()`, `ERRCODE = 42501`), que dispara **antes** do RLS. Por
   isso o teste SQL do `DELETE` verifica que o objeto **não** foi apagado (qualquer
   motivo de recusa), e a recusa pela API (HTTP 403) fica para o e2e.
6. **A4 segue em aberto** (achado reavaliado): `v_resultado_liquido` consolidada está
   correta (o giro se cancela); a errada é `v_resultado_liquido_por_fundo`, que elimina
   uma ponta e não o par. Não foi tocada (fora do escopo).

---

## 10. Rollback

Cada correção é isolada em uma migration e pode ser revertida isoladamente:

| Migration | Rollback |
|---|---|
| `20261113002000` (A1) | `alter table public.pendencias disable row level security;` (volta ao estado anterior — RLS desligado) |
| `20261113002100` (A5) | reaplicar a `20261112001800_fase0_views_limiar.sql` (recria as 5 views sem o `coalesce`) — ou, se o `coalesce` for undesired, remover apenas os `coalesce` das somas |
| `20261113002200` (A2) | `drop policy anexos_atualizacao on storage.objects;` + recriar a versão de `20261111001500` |
| `20261113002300` (A7) | `grant insert, update, delete on storage.objects to anon;` (o bootstrap local deixa o estado limpo; no hospedado nada foi alterado) |
| bootstrap local | remover a seção `storage` do `00-zerar_privilegios_padrao.sql` (ou reexecutar o `grant`) |
| bootstrap remoto | remover a seção `1b` do `01-zerar_privilegios_remoto.sql` |
| testes | remover `09_cobertura_fase1.test.sql` e `e2e_storage_fase1.py` e as 2 entradas do `run_tests.ps1` |

Reversão completa (voltar ao estado do `HEAD` `ad2881c`):

```powershell
git stash -u            # ou: git restore . ; remover os 6 arquivos novos
```

Como **nenhum commit** foi feito, nada precisa ser revertido no histórico.

---

## 11. Estado final do Git

```text
HEAD: ad2881cd0e0af1b157f9d059298cac356301a209  (ad2881c) — inalterado

 M supabase/bootstrap/00-zerar_privilegios_padrao.sql
 M supabase/bootstrap/01-zerar_privilegios_remoto.sql
 M supabase/bootstrap/reset_local.ps1
 M supabase/tests/run_tests.ps1
 M docs/DIARIO_DE_BORDO.md
?? supabase/migrations/20261113002000_fase0_rls_pendencias.sql
?? supabase/migrations/20261113002100_fase0_agregados_coalesce.sql
?? supabase/migrations/20261113002200_fase0_storage_policy_update.sql
?? supabase/migrations/20261113002300_fase0_storage_privilegios_anon.sql
?? supabase/tests/09_cobertura_fase1.test.sql
?? supabase/tests/e2e_storage_fase1.py
?? docs/RELATORIO_FASE1_POS_AUDITORIA.md
```

- **Nenhum commit, push, tag ou deploy foi executado.**
- **Nenhuma migration foi aplicada no Supabase remoto** — só no ambiente local.
- `.env`, credenciais e configurações de produção: **inalterados**.
- A varredura de encoding confirma: 0 problemas (UTF-8 válido, sem BOM, sem mojibake,
  `.ps1` em ASCII puro).

---

## 12. Itens não implementados (fora do escopo autorizado)

| Item | Descrição | Situação |
|---|---|---|
| **A3** | auditoria híbrida (trilha de log das sobrescritas) | não implementado — escopo da Fase 2 |
| **A4** | correções dos indicadores financeiros (`v_resultado_liquido_por_fundo`) | não implementado — Fase 2 |
| **A6** | aprovação de staging vazio | não implementado |
| **B1** | paridade de transferências | não implementado |
| **D5** | view de saldo acumulado | não implementado |
| **D7** | Edge Function (`storage.create_signed_url` não existe em SQL → precisaria de validade fixa de 300 s) | não implementado — Fase 2 |
| Front-end | qualquer funcionalidade de interface | não implementado (Fase 0.5 do plano do front, à parte) |
| Importador Python | parsing e carga | não implementado |
| Obras / orçamentos / assembleias | Fase 2 | não implementado |

Também permanecem em aberto, sem alteração: as 3 migrations da Etapa 7 (`01700`,
`01800`, `01900`) e as 4 da Fase 1 continuam **locais**, aguardando revisão do usuário
antes de irem ao remoto.
