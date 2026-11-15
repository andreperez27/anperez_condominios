# Relatório de conclusão — FASE 1.1 (correções complementares pós-auditoria)

**Data:** 13/11/2026
**Plano de referência:** `~\.opencode\plan\PLANO_FASE1_1_POS_AUDITORIA.md`
**Escopo:** M-1, M-2, B-1, B-2, B-3, B-4 (M-3 e P-1 adiados)
**Ambiente:** Supabase local (`127.0.0.1:54321`) e arquivos do repositório.
**Nenhum** commit, push, deploy ou aplicação no banco remoto foi feito.

---

## 1. Resumo executivo

A Fase 1.1 fechou os seis achados da auditoria complementar. O ponto central é a
**paridade de proteção e de verificação** entre o ambiente local e o hospedado:

* o `anon` deixou de ter privilégio de **escrita** em **`storage.buckets`**
  (que só era coberto pelo bootstrap local — a migration `02300` e o bootstrap
  remoto não o tocavam);
* a verificação deixou de medir **um** privilégio e passou a medir **três**,
  em **duas** tabelas, com quatro estados de resultado distintos — nenhuma
  mensagem declara remoção sem comprovação;
* o **default privilege latente** do papel `postgres` no schema `storage`
  (que concedia `anon=arwdDxtm` a tabelas futuras) foi revogado — é a
  **única** parcela da A7 que é aplicável no ambiente hospedado;
* o build passou a **cobrir o ACL** do `anon` no Storage (T47–T50), a
  **exposição efetiva** (o `anon` não lê nenhuma linha) e o **schema
  `storage`** na lista de grants permitidos e no snapshot de idempotência.

**Bateria completa: 302 verificações, BUILD OK** (baseline da Fase 1: 294 → **+8**,
**nenhuma** removida ou flexibilizada).

---

## 2. Tabela de achados: resolvidos e pendentes

| ID | Achado | Status | Como foi resolvido |
|---|---|---|---|
| **M-1** | `storage.buckets` fora da revogação | **RESOLVIDO** | migration `02400` (2 tabelas × 3 privilégios, classificação individual) + bootstrap local (já cobria) + bootstrap remoto (agora cobre, com o mesmo `WARNING` honesto) |
| **M-2** | sem teste de ACL do `anon`; idempotência não cobria `storage` | **RESOLVIDO** | T47–T50 no teste de drift local **e** remoto (11 linhas no par remoto); T42 estendido ao schema `storage` com `DISTINCT`; snapshot de idempotência com as policies do Storage; 3 asserts novos no `09` |
| **B-1** | `anexos.caminho` sem unicidade | **ADIADO COM CRITÉRIOS** | nenhuma constraint, nenhuma alteração de dados, `fn_anexo_acessivel` intacta; os 6 critérios de autorização futura registrados no plano (e reaffirmados aqui) |
| **B-2** | verificação incompleta / mensagens imprecisas | **RESOLVIDO** | classificação de 4 estados (REVOGADO / JÁ NÃO EXISTIA / AINDA PRESENTE / NÃO APLICÁVEL), por privilégio e por tabela, com o ACL antes/depois na evidência |
| **B-3** | default privilege latente do `postgres` | **RESOLVIDO (escopo tabelas)** | `ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA storage REVOKE ALL ON TABLES FROM anon` — executado pelo próprio papel, aplicável no local e no hospedado, reversível de forma idêntica |
| **B-4** | `v_mudou` morta na `02300` | **RESOLVIDO** | removida (declaração + atribuição); nenhuma outra linha da `02300` foi tocada |
| **M-3** | registro de anexos (RPC, GRANT, ciclo de vida) | **ADIADO** | fora do escopo; registrado como requisito da futura fase do módulo de anexos |
| **P-1** | consistência banco×Storage (órfãos) | **ADIADO** | idem |

---

## 3. Arquivos criados

| Arquivo | Conteúdo |
|---|---|
| `supabase/migrations/20261113002400_fase0_storage_privilegios_anon_buckets.sql` | M-1, B-2, B-3 e a carga da lista permitida com `schema_nome = 'storage'` |
| `docs/RELATORIO_FASE1_1_POS_AUDITORIA.md` | este relatório |

## 4. Arquivos modificados

| Arquivo | O que mudou |
|---|---|
| `supabase/bootstrap/00-zerar_privilegios_padrao.sql` | revoga o default do próprio `postgres` no schema `storage`; **amplia a verificação** para 2 tabelas × 3 privilégios + default privilege; a seção de storage documenta a limitação da `buckets_analytics` |
| `supabase/bootstrap/01-zerar_privilegios_remoto.sql` | **paridade**: tenta também `storage.buckets`; adiciona a revogação do default do `postgres` (aplicável no hospedado); mede e reporta por privilégio e por tabela |
| `supabase/tests/05_drift_grants.test.sql` | novo escopo `escopo_storage` (estrito/plataforma); T42 multi-schema com `DISTINCT`; T47, T48, T49, T50; medição do **acesso efetivo** do `anon` |
| `supabase/tests/05_drift_grants_remoto.sql` | paridade no remoto: T47/T48 **informativos**, T49/T50 **estritos**, medição do acesso efetivo, resumo com 11 verificações |
| `supabase/tests/09_cobertura_fase1.test.sql` | 3 asserts novos (T-ANON-OBJ, T-ANON-BCK, T-DEFAULT-ANON); `plan(17)` |
| `supabase/tests/run_tests.ps1` | `02400` na lista de idempotência; snapshot de idempotência com as **policies** e os flags de RLS do schema `storage` (sem o `relacl` cru) |
| `docs/DIARIO_DE_BORDO.md` | Etapa 11 |

---

## 5. Migration criada: `20261113002400_fase0_storage_privilegios_anon_buckets.sql`

Três blocos, uma finalidade ("concluir a proteção de privilégios do `anon` no
schema `storage`"), toda idempotente:

**5.1 — Revogação por privilégio × tabela.** Para `storage.objects` e
`storage.buckets`, para `INSERT`, `UPDATE` e `DELETE`: mede o estado **antes**,
tenta revogar, mede o **depois** e classifica em quatro estados:

| Estado | Condição | Mensagem |
|---|---|---|
| `REVOGADO` | existia e não existe mais | NOTICE |
| `JA_NAO_EXISTIA` | já não estava concedido | NOTICE informativo |
| `AINDA_PRESENTE` | continua lá (o revoke não surtiu) | WARNING, com o owner |
| `NAO_APLICAVEL` | o revoke levantou `insufficient_privilege` | WARNING, com o motivo |

O `ACL` **antes** e **depois** de cada tabela é registrado no NOTICE — é a
evidência. O `except` captura **apenas** `insufficient_privilege`; qualquer
outro erro aborta a migration (visível), como na `02300`.

**5.2 — Default privilege do `postgres` (B-3).** Confere `current_user`; se for
o próprio `postgres` (ou um superuser), executa
`alter default privileges for role postgres in schema storage revoke all on tables from anon`;
mediu a entrada de `pg_default_acl` **antes** e **depois** e reporta
`REVOGADO` / `JA_NAO CONCEDIA ACESSO A ANON` / `AINDA CONCEDE` / `NÃO APLICÁVEL`.
O `execute` usa um **literal fixo** (sem concatenação de dado externo).

**5.3 — Lista de grants permitidos.** Carrega as 4 entradas com
`schema_nome = 'storage'` (`on conflict do nothing`):

| schema | objeto | papel | privilégios |
|---|---|---|---|
| storage | objects | anon | SELECT |
| storage | objects | authenticated | DELETE,INSERT,SELECT,UPDATE |
| storage | buckets | anon | SELECT |
| storage | buckets | authenticated | DELETE,INSERT,SELECT,UPDATE |

**Execução real (ambiente local, após `db reset`):**

```
NOTICE:  A7.1 - revoke do anon no schema storage, por privilegio:
  - storage.objects / INSERT .... JA_NAO_EXISTIA
  - storage.objects / UPDATE .... JA_NAO_EXISTIA
  - storage.objects / DELETE .... JA_NAO_EXISTIA
  - storage.buckets / INSERT .... JA_NAO_EXISTIA
  - storage.buckets / UPDATE .... JA_NAO_EXISTIA
  - storage.buckets / DELETE .... JA_NAO_EXISTIA
NOTICE:  A7.2 - default privilege do postgres no schema storage: REVOGADO
         (o anon saiu da entrada). ACL depois: {postgres=arwdDxtm/postgres,
         authenticated=arwdDxtm/postgres, service_role=arwdDxtm/postgres}
INSERT 0 4
```

---

## 6. Decisões efetivamente implementadas

| Decisão | Implementação | Onde |
|---|---|---|
| **D-1** — migration complementar `02400`, sem reescrever a `02300` | `02400` criada; a `02300` teve **apenas** a remoção de `v_mudou` (B-4), sem qualquer outra alteração | `supabase/migrations/` |
| **D-2** — ACL estrito no local, informativo no remoto; RLS/exposição efetiva estritos nos dois | novo escopo `escopo_storage` (`estrito` no local, `plataforma` no remoto) governa T47/T48 e a extensão do T42; T49 e T50 e a medição do acesso efetivo são **estritos nos dois** | `05_drift_grants.test.sql`, `05_drift_grants_remoto.sql` |
| **D-3** — T42 ampliado ao schema `storage` com `DISTINCT` | CTEs `objetos`/`permitidas` passaram a carregar `schema_nome`; a agregação usa `string_agg(distinct privilege_type, ',' order by privilege_type)` — **sem** `distinct`, `storage.objects`/`authenticated` agregaria `DELETE,DELETE,INSERT,...` (duas entradas de ACL) e acusaria drift inexistente | `05_drift_grants.test.sql` (local e remoto) |
| **D-4** — revogar o default privilege latente do próprio `postgres`, com validação do papel executor e reversibilidade | a migration verifica `current_user`; o bootstrap local e o remoto aplicam; a reversão é o comando inverso, com o mesmo papel e o mesmo grantor | `02400`, `00-zerar...`, `01-zerar...` |
| **D-6** — não alterar `fn_anexo_acessivel` | nenhuma alteração na função; a ambiguidade da linha arbitrária permanece **registrada** (B-1 adiado) | — |

---

## 7. Testes executados e resultados

**Bateria completa: 302 verificações — BUILD OK.**

| Bloco | Fase 1 | Fase 1.1 | Δ |
|---|---|---|---|
| instrumentação | 1 | 1 | — |
| `01_leitor_tabela_detalhe` | 14 | 14 | — |
| `02_granularidade_limiar` | 11 | 11 | — |
| `03_isolamento_condominios` | 7 | 7 | — |
| `04_papeis_importador_anexos` | 15 | 15 | — |
| `06_matriz_views` | 55 | 55 | — |
| `07_matriz_funcoes` | 76 | 76 | — |
| **`09_cobertura_fase1`** | 14 | **17** | **+3** |
| **drift de grants (`05`)** | 7 | **12** | **+5** |
| auditoria estática das migrations | 1 | 1 | — |
| varredura de encoding | 1 | 1 | — |
| e2e REST | 33 | 33 | — |
| e2e de Storage | 13 | 13 | — |
| cobertura de funções | 45 | 45 | — |
| idempotência | 1 | 1 | — |
| **TOTAL** | **294** | **302** | **+8** |

**Nada foi removido, mascarado ou flexibilizado.** Os +8 são exatamente:
`T-ANON-OBJ`, `T-ANON-BCK`, `T-DEFAULT-ANON` (no `09`) e `T47`, `T48`, `T49`,
`T50` + a medição do acesso efetivo do `anon` (no drift).

### Os asserts novos, um a um

| ID | Onde | O que prova | Modo local | Modo remoto |
|---|---|---|---|---|
| **T47** | drift | `anon` **sem** INSERT/UPDATE/DELETE no ACL de `storage.objects` | falha se houver | **informativo** |
| **T48** | drift | `anon` **sem** INSERT/UPDATE/DELETE no ACL de `storage.buckets` | falha se houver | **informativo** |
| **T49** | drift | **nenhuma** policy de `storage` para `anon`/`public` (exposição efetiva) | falha | **falha** |
| **T50** | drift | o default privilege do `postgres` no schema `storage` **não** dá acesso ao `anon` | falha | **falha** |
| **T50 (acesso)** | drift | o `anon` **não lê nenhuma linha** de `storage.objects` (medição do fato, trocando o papel da sessão) | falha | **falha** |
| **T-ANON-OBJ** | `09` | ACL de `storage.objects` sem escrita para o `anon` (estrito local) | falha | — |
| **T-ANON-BCK** | `09` | ACL de `storage.buckets` sem escrita para o `anon` (estrito local) | falha | — |
| **T-DEFAULT-ANON** | `09` | default privilege do `postgres` sem `anon=` | falha | — |

### Evidência de execução (drift local, escopo `estrito`)

```
OK: lista permitida = lista real (nenhum drift)
OK: anon sem privilegios no schema public
OK: anon nao executa nenhuma funcao publica
OK: anon nao executa funcao SECURITY DEFINER publica
OK: nenhum default privilege concede acesso a anon/authenticated (escopo estrito)
OK: nenhuma tabela de detalhe com privilegio para anon/authenticated
OK: anon sem INSERT/UPDATE/DELETE em storage.objects (ACL)
OK: anon sem INSERT/UPDATE/DELETE em storage.buckets (ACL)
OK: nenhuma policy de storage expoe anon/public
OK: default privilege do postgres no schema storage nao concede acesso a anon
OK: o anon nao le nenhuma linha de storage.objects (exposicao efetiva = 0)
```

### Evidência de execução (escopo `plataforma`, simulando o hospedado)

```
T47 (informativo, escopo plataforma): ACL de escrita do anon em storage.objects: ...
T48 (informativo, escopo plataforma): ACL de escrita do anon em storage.buckets: ...
OK: nenhuma policy de storage expoe anon/public
OK: default privilege do postgres no schema storage nao concede acesso a anon
OK: o anon nao le nenhuma linha de storage.objects (exposicao efetiva = 0)
```

### Evidência de execução (teste remoto, rodado localmente para validar sintaxe)

```
 n  |                        teste                        |  resultado  |
----+-----------------------------------------------------+-------------+
  1 | T42 lista permitida x lista real                    | ok          |
 ...
  7 | T47 ACL de escrita do anon em storage.objects       | informativo |
  8 | T48 ACL de escrita do anon em storage.buckets       | informativo |
  9 | T49 policy de storage para anon/public              | ok          |
 10 | T50 default privilege do postgres no schema storage | ok          |
 11 | T50 acesso efetivo do anon ao storage               | ok          |

DRIFT OK — todas as 11 verificacoes passaram (2 informativa(s)) | falhas: 0
```

---

## 8. Resultado do build

```
OK: instrumentacao (track_functions = all)
OK: 14 teste(s) em 01_leitor_tabela_detalhe.test.sql
OK: 11 teste(s) em 02_granularidade_limiar.test.sql
OK: 7 teste(s) em 03_isolamento_condominios.test.sql
OK: 15 teste(s) em 04_papeis_importador_anexos.test.sql
OK: 55 teste(s) em 06_matriz_views.test.sql
OK: 76 teste(s) em 07_matriz_funcoes.test.sql
OK: 17 teste(s) em 09_cobertura_fase1.test.sql
OK: 12 verificacao(oes) de drift em 05_drift_grants.test.sql
OK: auditoria estatica das migrations
OK: varredura de encoding
OK: 33 verificacao(oes) no e2e
OK: 13 verificacao(oes) no e2e de storage
OK: 45 verificacao(oes) de cobertura de funcoes
OK: migrations reaplicadas sem mudar o estado (idempotentes)

Total de testes: 302
BUILD OK
```

Ciclo executado do zero: `supabase db reset` (26 migrations, sem erro) →
`reset_local.ps1` (bootstrap) → bateria completa.

**Correção durante a execução:** o primeiro uso do snapshot de idempotência
falhou com `operator is not unique: "char" || unknown` — o `pg_policy.polcmd` é
do tipo `"char"` e exigia cast explícito (`p.polcmd::text`). Corrigido; a
bateria passou na sequência seguinte. Nenhum teste foi removido por causa
disso.

---

## 9. Estado do banco local: antes e depois

| Métrica | Antes da Fase 1.1 | Depois |
|---|---|---|
| migrations aplicadas | 25 | **26** |
| `anon` com escrita em `storage.objects` | não | **não** |
| `anon` com escrita em `storage.buckets` | não (bootstrap local) | **não** |
| `anon` com SELECT nas duas | sim | sim (inalterado, por decisão) |
| policies de storage para `anon`/`public` | 0 | **0** |
| default privilege `postgres`/`storage`/tabelas com `anon=` | **sim** (`anon=arwdDxtm`) | **não** |
| linhas na lista permitida com `schema_nome='storage'` | 0 | **4** |
| `authenticated` em `storage.objects`/`buckets` | DELETE,INSERT,SELECT,UPDATE | **inalterado** |
| `service_role` em `storage.objects`/`buckets` | privilégio total | **inalterado** |
| tabelas de `public` sem RLS+FORCE | 0 | **0** |
| `storage.objects` (linhas) | 0 | 0 |

---

## 10. Diferenças entre o ambiente local e o hospedado

| Item | Local | Hospedado |
|---|---|---|
| Revogação da escrita do `anon` em `objects`/`buckets` | **efetiva** (bootstrap como `supabase_admin`, superuser) | **não aplicável** pelo `postgres` (o owner é `supabase_storage_admin`) → o ACL residual permanece |
| Default privilege do `postgres` no schema `storage` | revogado | **revogável** (o papel altera os próprios defaults) → o bootstrap remoto faz |
| Policies de storage para `anon`/`public` | 0 | 0 (a proteção que vale nos dois) |
| Leitura efetiva do `anon` | 0 linhas | 0 linhas |
| T47/T48 no drift | **estritos** | **informativos** |
| T49 / T50 / acesso efetivo | estritos | **estritos** |

⚠️ **Não se deve afirmar que o ambiente remoto está protegido por uma migration
ainda não aplicada.** A `02400` **tentará** a revogação no hospedado e
reportará `NAO_APLICAVEL`/`AINDA PRESENTE` com o ACL real; a proteção efetiva
lá é o **RLS** (nenhuma policy para `anon`/`public`), e o default privilege
(latente) **é** revogável pelo bootstrap remoto.

---

## 11. Limitações de privilégios (registradas)

1. **`storage.buckets_analytics`**: a plataforma concede `ALL` a `anon`
   (migration da plataforma `0038`, linha 29). A tabela **não tem policy
   nenhuma** → o RLS nega tudo ao `anon` (exposição efetiva = zero), mas o ACL
   de escrita existe e **não** é reversível pelo `postgres` (o owner é
   `supabase_storage_admin`). Fora do escopo aprovado — registrado aqui e nos
   dois bootstraps.
2. **`storage.objects`/`buckets`**: o `anon` **mantém SELECT** no ACL, por
   decisão consciente (revogá-lo quebraria o mecanismo de bucket público da
   plataforma). Como não há policy para `anon`, o efeito é zero — medido pelo
   teste de acesso efetivo.
3. **Default privilege do `postgres` no schema `storage`, para FUNÇÕES e
   SEQUÊNCIAS**: a correção aprovada cobre **TABELAS**. As entradas de
   `f` (funções) e `S` (sequências) do mesmo papel continuam concedendo
   `anon=`. São igualmente **inertes** (o `postgres` não tem CREATE no schema
   `storage`) e ficam registradas como item de endurecimento futuro.
4. **Revogação de privilégio de tabela é assimétrica**: revogar é fácil;
   **reconceder** não restaura o ACL original (o grantor original é o owner da
   tabela). Detalhado na seção 13.

---

## 12. Riscos residuais

| Risco | Probabilidade | Impacto | Mitigação em vigor |
|---|---|---|---|
| A plataforma reaplica o GRANT do `anon` a cada boot | **alta** | baixo (RLS nega) | o build **falha** se o bootstrap não tiver sido rodado (T47/T48 estritos) |
| Uma policy `to anon`/`to public` aparecer no schema `storage` | baixa | **alto** | T49 (estrito nos dois ambientes) |
| O `anon` ganhar leitura efetiva por uma policy futura | baixa | **alto** | teste de acesso efetivo (T50), estrito nos dois ambientes |
| Default privilege do `postgres` voltar a dar acesso ao `anon` | baixa | baixo (inerte) | T50 estrito + o `ALTER DEFAULT PRIVILEGES` no bootstrap |
| O `anon` manter SELECT no ACL | — | nenhum | sem policy → RLS nega; medido |
| Flakiness do snapshot de idempotência | baixa | médio | o snapshot **não** inclui o `relacl` cru (a plataforma o reescreve no boot); inclui policies e flags de RLS |
| `storage.buckets_analytics` com ACL de escrita do `anon` | **certa** (plataforma) | baixo (0 policies → RLS nega) | registrado; reversão exige o owner da plataforma |
| B-1 (unicidade de `caminho`) | — | baixo (0 duplicatas hoje) | critérios registrados; a ambiguidade só ocorreria com duplicatas |

---

## 13. Rollback

| Alteração | Rollback | Exato? | Observação |
|---|---|---|---|
| Revogação da escrita do `anon` em `objects`/`buckets` | `grant insert, update, delete on storage.<tabela> to anon;` | **não idêntico**: o grantor passa a ser quem executou (não o owner `supabase_storage_admin`), sobram duas entradas para o `anon`, e o novo grant sobrevive à reaplicação da plataforma. No hospedado o `postgres` **não pode** conceder de volta (sem `GRANT OPTION` sobre a concessão do owner) | efeito de segurança nulo (o RLS nega); reversão real exige o Dashboard como `supabase_admin` |
| Default privilege do `postgres` no schema `storage` | `alter default privileges for role postgres in schema storage grant all on tables to anon;` | **sim** (mesmo papel, mesmo grantor) | reversão trivial e idêntica |
| Linhas da lista permitida (4) | `delete from public.config_grants_permitidos where schema_nome = 'storage';` | **sim** | a tabela é de configuração; a carga é por migration |
| Extensão do T42 ao schema `storage` | reverter o diff do arquivo de drift | sim | o T42 volta a comparar só `public` |
| Snapshot do schema `storage` | reverter o diff do runner | sim | — |
| Migration `02400` | não há "down": para desfazer, aplicar as instruções de rollback acima | — | por isso a migration é idempotente e só revoga/verifica |
| Remoção de `v_mudou` | sem efeito funcional (variável morta) | — | — |

---

## 14. Itens adiados

| Item | Motivo | Onde fica registrado |
|---|---|---|
| **M-3** — `fn_registrar_anexo`, GRANT de `authenticated` em `public.anexos`, estados do ciclo de vida, confirmação de upload | exige decisão de produto e de UX; fora do escopo aprovado | plano V2.1 §9; este relatório, seção 2 |
| **P-1** — caminho imutável/UUID, órfãos, reconciliação somente leitura, proibição de exclusão automática | idem | idem |
| **B-1** — `UNIQUE(caminho)` + CHECK de coerência | decisão adiada com 6 critérios objetivos | plano V2.1 §5.6; este relatório, seção 2 |
| Determinismo de `fn_anexo_acessivel` (`ORDER BY`/`LIMIT 1`) | D-6: não alterar a função nesta fase | idem |
| Revogação do `SELECT` do `anon` | quebraria o bucket público da plataforma | seção 11, item 2 |
| Default privilege do `postgres` para **funções/sequências** no schema `storage` | o escopo aprovado cobre tabelas | seção 11, item 3 |
| `storage.buckets_analytics` | ACL de escrita concedido pela plataforma, sem policy (RLS nega) | seção 11, item 1 |
| Arquivamento da auditoria complementar em `docs/` | **não autorizado** (D-5 não estava na lista de decisões aprovadas) | pendente de autorização |
| E10 (trilha de auditoria de leitura) | já em aberto no `SEGURANCA_RLS.md` §3.5.5 | fora do escopo |

---

## 15. Estado do Git

```
HEAD: ad2881cd0e0af1b157f9d059298cac356301a209  (ad2881c) — INALTERADO

 M docs/DIARIO_DE_BORDO.md
 M supabase/bootstrap/00-zerar_privilegios_padrao.sql
 M supabase/bootstrap/01-zerar_privilegios_remoto.sql
 M supabase/bootstrap/reset_local.ps1
 M supabase/tests/05_drift_grants.test.sql
 M supabase/tests/05_drift_grants_remoto.sql
 M supabase/tests/run_tests.ps1
?? docs/RELATORIO_FASE1_POS_AUDITORIA.md
?? docs/RELATORIO_FASE1_1_POS_AUDITORIA.md
?? supabase/migrations/20261113002000_fase0_rls_pendencias.sql
?? supabase/migrations/20261113002100_fase0_agregados_coalesce.sql
?? supabase/migrations/20261113002200_fase0_storage_policy_update.sql
?? supabase/migrations/20261113002300_fase0_storage_privilegios_anon.sql
?? supabase/migrations/20261113002400_fase0_storage_privilegios_anon_buckets.sql
?? supabase/tests/09_cobertura_fase1.test.sql
?? supabase/tests/e2e_storage_fase1.py
```

* **Nenhum commit, push, tag ou deploy.**
* **Nenhuma migration aplicada no Supabase remoto** — só no ambiente local.
* `.env`, credenciais e configurações de produção: **inalterados**.
* A varredura de encoding: **0 problemas** (UTF-8 válido, sem BOM, sem
  mojibake, `.ps1` em ASCII puro).
* A auditoria estática das migrations: **aprovada** (26 migrations, 95+ objetos
  com REVOKE explícito verificado).

---

## 16. Próxima etapa recomendada

1. **Revisão das 26 migrations** (as 21 da Fase 0 + as 4 da Fase 1 + a `02400`)
   antes de qualquer `db push` — nenhuma delas foi aplicada fora do ambiente
   local.
2. **Aplicar o bootstrap remoto** (`01-zerar_privilegios_remoto.sql`) **depois**
   do `db push`, e então rodar o teste de drift remoto
   (`05_drift_grants_remoto.sql`) — o resultado esperado é 11 verificações, 0
   falhas, 2 informativas.
3. **Decidir D-5** (arquivar a auditoria complementar em `docs/`).
4. **Planejar a fase do módulo de anexos** (M-3 + P-1 + B-1), que é o
   bloqueador real para o front-end: hoje não existe caminho de API para
   registrar o anexo, e o `upload` em modo `upsert` exige registro prévio.
