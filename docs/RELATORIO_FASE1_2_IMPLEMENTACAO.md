# RELATÓRIO DA FASE 1.2 — IMPLEMENTAÇÃO LOCAL (SANEAMENTO PRÉ-DB-PUSH)

**Data:** 14/11/2026 · **Escopo:** implementação local, testes locais e documentação
**Base:** `PLANO_EXECUTIVO_FASE1_2_V3.md`, `..._V3_ADENDO_D4_D6.md`, `..._V4.md`, `..._V4_1.md`
**Situação:** **IMPLEMENTAÇÃO LOCAL APROVADA COM RESSALVAS** (ver item 16)

> Nenhuma operação de escrita no Supabase hospedado foi executada. Nenhum
> commit, push ou deploy foi feito. Nenhum `migration repair`, `db push` ou
> bootstrap remoto foi executado.

---

## 1. Resumo executivo

A Fase 1.2 implementou localmente o saneamento pré-DB-Push previsto nos
planos V3/V4/V4.1: **cinco** migrations novas (quatro planejadas + uma
derivada da separação "uma migration, uma finalidade"), correção das RPCs
com brecha de tenant, conciliação com quatro estados reais, auditoria
híbrida (trigger + log semântico + correlação por transação), purga de log
com escopo obrigatório, regularização dos privilégios do `app_owner` e
seis baterias de teste novas.

**Resultado:** `supabase db reset` limpo (31 migrations), **bateria completa
com 373 verificações, BUILD OK**, auditoria estática e varredura de encoding
verdes, idempotência das 13 migrations reaplicáveis comprovada.

**Achado técnico novo (relevante para o plano):** o
`ALTER DEFAULT PRIVILEGES ... REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC`
**não** remove o `EXECUTE` de `PUBLIC` das funções — o default ACL é
*mesclado* com o default embutido do Postgres, que para funções é
`owner + PUBLIC`. A garantia real de "nenhuma função executável por PUBLIC"
é o **revoke explícito por função** (convenção do projeto, exigida pelo
auditor estático) — e é exatamente isso que o teste `T-WINDOW-1` passa a
medir. O detalhamento está no item 14.

---

## 2. Estado inicial do repositório

| Item | Valor |
|---|---|
| Repositório | `G:\Anperez_Condominios` |
| Branch | `main` |
| HEAD | `ad2881cd0e0af1b157f9d059298cac356301a209` (inalterado ao fim) |
| Arquivos modificados | 7 |
| Arquivos não rastreados | 9 |
| Migrations | 26 |

O estado inicial confere **integralmente** com o registrado no V4.1 — não
houve divergência a diagnosticar, nem arquivo descartado ou sobrescrito.

---

## 3. Arquivos criados

| Arquivo | Finalidade |
|---|---|
| `supabase/migrations/20261113002450_fase0_default_privileges_public.sql` | Default privileges de `public` + revogação explícita de `PUBLIC` em todas as funções existentes |
| `supabase/migrations/20261113002500_fase0_integridade_tenant_rpcs.sql` | Integridade de tenant nas RPCs (`fn_aprovar_staging`, `fn_registrar_pendencia`, `fn_classificar_lancamento`, `fn_decidir_duplicata`) + par canônico de duplicatas |
| `supabase/migrations/20261113002550_fase0_privilegios_app_owner.sql` | D4 (`granularidade_ordem`), D5 (`CREATE` temporário do `app_owner`), D8 (importador sem privilégio), N9 (owners), I (purga do log de acesso) |
| `supabase/migrations/20261113002600_fase0_conciliacao_criterios.sql` | Conciliação com 4 estados + `config_conciliacao` + `conciliacoes_historico` |
| `supabase/migrations/20261113002650_fase0_auditoria_hibrida.sql` | Camada 1 da auditoria (trigger + lista positiva + `txid`) |
| `supabase/tests/10_integridade_tenant.test.sql` | 15 asserções de tenant/aprovação/duplicidade/rollback |
| `supabase/tests/11_janela_public.test.sql` | 7 asserções da janela de `PUBLIC` (T-WINDOW-1..5) |
| `supabase/tests/12_conciliacao_criterios.test.sql` | 14 asserções da conciliação |
| `supabase/tests/13_auditoria_hibrida.test.sql` | 12 asserções da auditoria híbrida |
| `supabase/tests/14_purga_acesso_log.test.sql` | 8 asserções da purga |
| `supabase/tests/15_privilegios_app_owner.test.sql` | 11 asserções de privilégios |
| `docs/RELATORIO_FASE1_2_IMPLEMENTACAO.md` | Este relatório |

> **Divergência em relação ao pedido (registrada):** o pedido previa *três*
> migrations; o `AGENTS.md` exige *uma migration, uma finalidade* e o escopo
> autorizado inclui conciliação e auditoria híbrida. Entregar conciliação e
> auditoria dentro de `02500`/`02550` violaria a convenção do projeto. Foram,
> portanto, criadas **cinco**: as três previstas (02450/02500/02550) e duas
> derivadas (02600/02600), esta última com a auditoria. A ordem de execução
> é 02450 → 02500 → 02550 → 02600 → 02650.

---

## 4. Arquivos modificados

| Arquivo | Alteração |
|---|---|
| `supabase/bootstrap/00-zerar_privilegios_padrao.sql` | Default de `EXECUTE` de `PUBLIC`; documentação da assimetria do `app_owner` |
| `supabase/bootstrap/01-zerar_privilegios_remoto.sql` | Cabeçalho corrigido (bootstrap **antes** do push); default de `PUBLIC`; documentação da assimetria |
| `supabase/tests/00_preparacao.test.sql` | 18 helpers novos (definer/`app_owner`) + `test_limpar_dados` zera também a trilha/histórico/config |
| `supabase/tests/05_drift_grants.test.sql` | T49 corrigido (`pg_policies.roles`), T50 sem vacuidade (objeto de teste), T43b/T44b novos (`PUBLIC`) |
| `supabase/tests/05_drift_grants_remoto.sql` | Mesmas correções (mesmo arquivo roda no remoto) |
| `supabase/tests/08_cobertura_funcoes.test.sql` | Bloco B2: prova de execução da função trigger da auditoria |
| `supabase/tests/audita_migrations.py` | `PUBLIC` proibido em `grant`; allow-list de escrita em `config_grants_permitidos` |
| `supabase/tests/run_tests.ps1` | 6 baterias novas + 5 migrations idempotentes + **exit code dos e2e** + snapshot ampliado + "não executado = falha" |
| `supabase/tests/e2e_storage_fase1.py` | Códigos de recusa específicos (400/403), falha sem `anon key`, cleanup do path cross-condomínio |
| `docs/DIARIO_DE_BORDO.md` | Etapa 12 + correção de 9 entradas históricas (V4 §7) |

---

## 5. Migrations e respectivas finalidades

| # | Migration | Finalidade |
|---|---|---|
| 1 | `20261113002450_fase0_default_privileges_public.sql` | Fecha a exposição de `EXECUTE` de `PUBLIC`: (1) default do papel `postgres` em `public`; (2) revogação explícita e idempotente em **todas** as funções já existentes (rede determinística, independente do drift). Registra o achado de que o default, isoladamente, **não** remove `PUBLIC`. |
| 2 | `20261113002500_fase0_integridade_tenant_rpcs.sql` | `fn_aprovar_staging`: escopo restrito aos `p_staging_ids` aprovados, tenant da **fonte**, estados elegíveis, duplicatas por **tupla** com par canônico; `fn_registrar_pendencia` e `fn_classificar_lancamento`: referências validadas contra o condomínio; `fn_decidir_duplicata`: id de cancelamento validado; `CHECK duplicatas_par_canonico`. |
| 3 | `20261113002550_fase0_privilegios_app_owner.sql` | D4 (remove o grant inoperante de `granularidade_ordem` e a linha da lista); D5 (`grant create` → transferência de propriedade → `revoke create`); D8 (revogação dinâmica de todo privilégio do `app_importador`); N9 (9 funções → owner `app_owner`); I (`fn_purgar_acesso_log` com condomínio obrigatório + `fn_purgar_acesso_log_global` nova). |
| 4 | `20261113002600_fase0_conciliacao_criterios.sql` | `config_conciliacao` (tolerância por condomínio), `conciliacoes_historico` (append-only, com `txid`), `fonte_extrato_id`/`fonte_balancete_id` em `conciliacoes` e `fn_reconciliar_competencia` reescrita com os 4 status, tolerância no fundo **e** por item (erro compensado), pendência única e promoção bloqueada por pendência aberta. |
| 5 | `20261113002650_fase0_auditoria_hibrida.sql` | `auditoria_tecnica` (camada 1) + trigger genérico nas 12 tabelas de negócio com **lista positiva de campos** (sem valor, histórico, documento, texto) + `txid` + `origem`/`rpc_nome`; `auditoria_log.txid` com default `txid_current()` (correlação entre as camadas). |

---

## 6. Correções funcionais

| Correção | Antes | Depois |
|---|---|---|
| Escopo da aprovação | passos 2/3/4 varriam **todos** os lançamentos do condomínio | apenas os lançamentos derivados dos `p_staging_ids` aprovados nesta execução |
| Tenant do lançamento | `s.condominio_id` (coluna desnormalizada do staging) | `v_cond` (condomínio da **fonte**) |
| Ids alheios na lista | aceitos silenciosamente | recusa **total** da chamada (42501), sem escrita |
| Estados não elegíveis | só `erro_parse` era filtrado | apenas `novo` e `duplicado_candidato` são aprováveis |
| Duplicatas | comparadas por **chave**, par sem ordem canônica | comparadas por **tupla**; par sempre `least()/greatest()` + `CHECK` |
| Pendência de classificação | criada para qualquer lançamento do condomínio | criada só para o lote aprovado, sem rubrica |
| `fn_registrar_pendencia` | aceitava fundo/unidade/lançamento/fonte de outro condomínio | cada referência validada contra o condomínio (erro uniforme 42501) |
| `fn_classificar_lancamento` | aceitava rubrica/fundo de outro condomínio | validados contra o condomínio do lançamento |
| Conciliação | comparava o extrato com ele mesmo (`NULL` → "conciliado") | compara extrato × balancete, com 4 status reais |
| Erro compensado | não detectado | detectado (diferença por item > tolerância ⇒ divergente) |
| Pendência de divergência | nova a cada reprocessamento | uma por fundo, sem duplicar (guarda `not exists`) |
| Histórico da conciliação | `UPDATE` in-place (perdia o histórico) | `conciliacoes_historico` append-only, 1 linha por execução por fundo |
| Purga do log de acesso | `NULL` apagava **todos** os condomínios com o **maior** prazo | condomínio obrigatório; retenção **individual**; purga global em função separada; execução registrada |
| Importador (`app_importador`) | com privilégios em 7 tabelas, **ineficazes** (FORCE RLS, sem policy) | **zero** privilégio de tabela (D8) |

---

## 7. Correções de segurança

| Item | Situação final (medida) |
|---|---|
| Funções executáveis por `PUBLIC` | **0** de 29 (checagem nova `T44b`) |
| Funções executáveis por `anon` | **0** de 29 (`T44`/`T45`) |
| Objetos com privilégio para `PUBLIC` | **0** (checagem nova `T43b`) |
| `app_owner` com `CREATE` no schema `public` | **não** (D5) — `grant create` → transfere → `revoke create` |
| `app_importador` com privilégio de tabela | **0** objetos (D8) |
| `granularidade_ordem` com `SELECT` para `authenticated` | **não** (D4), e a linha saiu da lista permitida |
| Trilha de escrita | **inexistente** → 12 triggers (trigger + log semântico + `txid`) |
| Auditoria como proteção contra admin privilegiado | **não declarada** — é integridade de aplicação + auditabilidade |

---

## 8. Alterações nos bootstraps

**Local (`00-zerar_privilegios_padrao.sql`)**
- `alter default privileges ... in schema public revoke execute on functions from public` + `grant execute ... to service_role` (paridade com o hospedado).
- Documentação da **assimetria deliberada** do `app_owner`: os grants de escrita em 8 tabelas existem aqui **por causa dos helpers de teste**, que só existem no local; nenhuma função de produção escreve nelas (verificado: 0 ocorrências).

**Remoto (`01-zerar_privilegios_remoto.sql`)**
- Cabeçalho corrigido: o bootstrap roda **antes** do `db push` (ordem: bootstrap → push → drift), não depois.
- Mesmo default de `EXECUTE` de `PUBLIC`.
- Documentação da assimetria do `app_owner` e da regra de concessão mínima futura (por RPC, com validação de tenant).
- **Não executado** — nenhuma operação remota nesta etapa.

---

## 9. Testes executados

| Arquivo | Asserções | Resultado |
|---|---|---|
| `01_leitor_tabela_detalhe.test.sql` | 14 | OK |
| `02_granularidade_limiar.test.sql` | 11 | OK |
| `03_isolamento_condominios.test.sql` | 7 | OK |
| `04_papeis_importador_anexos.test.sql` | 15 | OK |
| `06_matriz_views.test.sql` | 55 | OK |
| `07_matriz_funcoes.test.sql` | 76 | OK |
| `09_cobertura_fase1.test.sql` | 17 | OK |
| **`10_integridade_tenant.test.sql`** (novo) | **15** | OK |
| **`11_janela_public.test.sql`** (novo) | **7** | OK |
| **`12_conciliacao_criterios.test.sql`** (novo) | **14** | OK |
| **`13_auditoria_hibrida.test.sql`** (novo) | **12** | OK |
| **`14_purga_acesso_log.test.sql`** (novo) | **8** | OK |
| **`15_privilegios_app_owner.test.sql`** (novo) | **11** | OK |
| `05_drift_grants.test.sql` (autocontido) | 14 | OK |
| `08_cobertura_funcoes.test.sql` (autocontido) | 46 | OK |
| e2e REST (API real) | 33 | OK |
| e2e Storage (API real) | 14 | OK |
| Auditoria estática das migrations | 1 | OK |
| Varredura de encoding | 1 | OK |
| Idempotência (13 migrations reaplicadas + snapshot) | 1 | OK |
| **Total** | **373** | **BUILD OK** |

Os 302 checks pré-existentes foram **preservados** (nenhum removido, nenhum
flexibilizado); os 71 novos são adicionais.

---

## 10. Resultados individuais (novos)

| Bateria | Cobre |
|---|---|
| `10` | escopo da aprovação, tenant da fonte, id alheio (recusa total), rollback integral, elegibilidade, par canônico, auditor de B não aprova A |
| `11` | `PUBLIC` não executa nada em `public`; `anon` não executa nada; `authenticated` executa as 16 RPCs e as 6 helpers; ACL explícita em toda função de produção |
| `12` | `sem_fonte`, `nao_aplicavel`, `divergente` (erro compensado), `conciliado`; tolerância por condomínio (0,50 → 0,20); pendência única; histórico append-only; competência não promovida com divergência; fontes comparadas registradas |
| `13` | camada 1 (trigger) e camada 2 (semântica) correlacionadas por `txid`; `origem='rpc'` e `rpc_nome`; ausência de `valor`/`historico`/`documento`; rollback desfaz a trilha; 12 triggers; anti-recursão |
| `14` | `NULL` recusado (42501); purga por condomínio; isolamento entre A e B; retenção individual na purga global; registro da execução |
| `15` | `app_owner` sem `CREATE`; D4 (grant e lista); N9 (9 owners); ACL da purga; D7/D8 (importador zerado); regressões das 16 RPCs e dos 20 owners |

---

## 11. BUILD

```
Total de testes: 373
BUILD OK
```
Código de saída do runner: **0**.

## 12. LINT

- **Varredura de encoding** (`supabase/tools/varre_encoding.py`): 70 arquivos,
  todos em UTF-8 válido, sem BOM, sem mojibake; `.ps1` em ASCII puro — OK.
- **Auditoria estática das migrations** (`audita_migrations.py`): 31 migrations
  auditadas, todo objeto criado com `REVOKE` explícito de `anon`,
  `authenticated` (e de `public`, nas funções); nenhum `GRANT` para `anon` ou
  `PUBLIC`; escrita em `config_grants_permitidos` restrita à allow-list — OK.

## 13. Resultado do `db reset`

`supabase db reset` aplica as **31 migrations** sem erro, do zero
(`Recreating database...` → `Finished supabase db reset on branch main`),
seguido do bootstrap local (`00-zerar_privilegios_padrao.sql` → extensões →
seed) sem erro. O ambiente local reproduz o comportamento esperado a partir
de uma instalação limpa.

## 14. Resultado do teste `T-WINDOW-1`

**Achado (corrige a premissa do V3/D6):** o
`ALTER DEFAULT PRIVILEGES ... REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC`
**não** fecha a janela — medido no banco local:

```
proacl da função nova = {=X/postgres, postgres=X/postgres, service_role=X/postgres}
has_function_privilege('anon', ...) = true
```

O default ACL é **mesclado** com o default embutido (que para funções é
`owner + PUBLIC`); um item ausente significa "sem mudança", não "revogado".

**Consequência de projeto:** a garantia real é o **revoke explícito por
função** — convenção já exigida pelo auditor estático — e a transação única
em que o CLI aplica cada migration. O `T-WINDOW-1` foi reescrito para medir
a garantia que de fato existe:

| Verificação | Resultado |
|---|---|
| T-WINDOW-1: funções de produção executáveis por `PUBLIC` | **0** (de 29) |
| T-WINDOW-5: funções de produção sem ACL explícita (`proacl IS NULL`) | **0** (de 29) |
| T-WINDOW-2: executáveis por `anon` | **0** |
| T-WINDOW-3/3b: `authenticated` executa as 16 RPCs e as 6 helpers | 16 e 6 |
| T-WINDOW-4/4b: helpers de policy — `anon` não, `authenticated` sim | OK |

## 15. Verificação de RLS e privilégios

| Verificação | Resultado |
|---|---|
| Tabelas `public` com `enable row level security` | **39 / 39** |
| Tabelas `public` com `force row level security` | **39 / 39** |
| Policies em `public` | 53 (nenhuma para `anon`/`public`) |
| Policies em `storage` | 4 (nenhuma para `anon`/`public`) |
| Funções de produção | 29 — **todas** `SECURITY DEFINER` **com** `search_path` fixo |
| Owners das funções de produção | 29 / 29 em `app_owner` |
| Executáveis por `anon` / `PUBLIC` | 0 / 0 |
| Default `postgres\|public\|funções` | `{postgres=X, service_role=X}` |
| `app_owner` com `CREATE` em `public` | **não** |
| `app_importador` com privilégio de tabela | **0** |
| Bucket `anexos` | presente, privado; `anon` sem escrita (0) |
| Lista de grants permitidos | 19 linhas (15 `public` + 4 `storage`) |
| Integridade multi-condomínio | `10` (15) e `03` (7) verdes; `fn_e_membro` sempre por condomínio |

---

## 16. Pendências e riscos residuais

**Pendências (não bloqueiam esta etapa, exigem autorização própria):**

| Pendência | Situação |
|---|---|
| Backup do remoto + ensaio de restauração | **não executado** (etapa 4) |
| Bootstrap remoto | **não executado** (etapa 5) |
| `migration repair` das 21 versões | **não executado** (etapa 7) |
| `db push --dry-run` e `db push` | **não executado** (etapas 9 e 10) |
| Script de início do condomínio (`02_iniciar_condominio.sql`) | **não implementado** — fora da enumeração 4.1–4.5 da autorização; fica para a próxima leva (o remoto precisa dele para `granularidade_ordem`/`config_visibilidade`) |
| FK composta cross-condomínio e RPC de transição de pendências (D10) | **não implementadas** — dependem do importador (P1) |
| `D5` (arquivar auditorias complementares em `docs/`) | segue **não autorizado** |

**Riscos residuais:**

| Risco | Prob. | Impacto | Nota |
|---|---|---|---|
| `anon` mantém escrita no ACL do `storage` no hospedado | certa | baixo | limite de propriedade; exposição efetiva 0 (RLS nega); T47/T48 informativos |
| Default de `PUBLIC` continua implícito para funções criadas **fora** do projeto | média | baixo | o auditor estático cobre as migrations; objetos criados ad-hoc escapam |
| Função com pendência de divergência aberta nunca volta a `conciliado` | certa | **médio** | **por construção** (promoção exige resolução humana; a RPC de transição é P1/D10) |
| `config_conciliacao` gravada por `app_owner` (sem RPC de configuração ainda) | — | baixo | o `authenticated` não escreve; a RPC de configuração vem na P1 |
| `storage.buckets_analytics` com `ALL` para `anon` (plataforma) | certa | baixo | fora do escopo; sem policy ⇒ RLS nega |
| Ambiente instável (Docker caiu 3× durante a execução) | — | — | sem impacto no estado do repositório; o banco local foi reconstruído do zero a cada reset |

---

## 17. Comparação com V4/V4.1

| Item do plano | Planejado | Executado | Observação |
|---|---|---|---|
| `02450` (D6) | default + revogação explícita | ✅ | **premissa corrigida**: o default não remove `PUBLIC` (item 14) |
| `02500` (tenant) | invariantes de `fn_aprovar_staging` + validações | ✅ | 9 invariantes implementados e testados |
| `02550` (D4/D5/D8/N9/I) | privilégios do `app_owner` + purga | ✅ | D8 acrescentado (não previsto, mas decidido no V3) |
| Conciliação (V3 §2.4) | 4 status + `config_conciliacao` + histórico | ✅ | em migration própria (02600) |
| Auditoria híbrida (V3 §2.6) | trigger + semântico + `txid` + lista positiva | ✅ | em migration própria (02650) |
| `T-WINDOW-1..5` | 5 testes | ✅ | **reescritos** para a garantia real (item 14) |
| T49 inerte | corrigido para `pg_policies.roles` | ✅ | local e remoto |
| T50 vacuous | objeto de teste | ✅ | "objeto de teste presente" no drift |
| `PUBLIC` nos checks | T41/T42/T43 | ✅ | T43b/T44b novos (14 verificações no drift) |
| Exit code dos e2e | conferido | ✅ | "não executado" = falha |
| Auditoria estática | `PUBLIC` + allow-list | ✅ | 31 migrations auditadas |
| D7 (sem concessão antecipada) | decisão | ✅ | nenhuma concessão; assimetria documentada nos 2 bootstraps |
| Importador / script de início | não implementados | ⚠️ | fora da enumeração da autorização (item 16) |

**Divergências em relação ao pedido, com justificativa:**
1. **Cinco** migrations em vez de três (separação "uma finalidade" + escopo autorizado).
2. **T-WINDOW-1** reescrito (a premissa do plano era tecnicamente incorreta) — o nome do teste e o item do plano foram mantidos, com o conteúdo ajustado à garantia real.
3. Script de início e FK composta **não implementados** (pendências, não falhas).

---

## 18. Estado final do Git

| Item | Valor |
|---|---|
| HEAD | `ad2881cd0e0af1b157f9d059298cac356301a209` (**inalterado**) |
| Modificados | 10 |
| Não rastreados | 21 |
| Migrations | 31 |
| Commits | **0** (nenhum commit, push ou deploy) |

Arquivos modificados: `docs/DIARIO_DE_BORDO.md`, os 2 bootstraps,
`supabase/tests/00_preparacao.test.sql`, `05_drift_grants.test.sql`,
`05_drift_grants_remoto.sql`, `08_cobertura_funcoes.test.sql`,
`audita_migrations.py`, `run_tests.ps1`, `e2e_storage_fase1.py`.
Arquivos não rastreados: os 2 relatórios anteriores, as 9 migrations da
Fase 1/1.1/1.2, `09_cobertura_fase1.test.sql`, os 6 testes novos da Fase 1.2
e `e2e_storage_fase1.py`.

> **Correção de 14/11/2026 (Gate A):** este relatório afirmava que o histórico
> remoto de migrations estava **vazio**. A exportação **data-only** comprovou
> **21 versões** registradas (`20261111000100`…`20261112001900`), com as *statements*
> completas. Consequências: (a) o **`migration repair` das 21 versões é dispensável**;
> (b) o próximo `db push --dry-run` deve listar **10** pendentes, não 8; (c) o schema
> foi aplicado **via `db push`** (corroborado pelo diário da Etapa 7: "o db push no
> remoto foi aplicado (18 migrations, conferido pelo usuário)"; 18 + `01700`/`01800`/
> `01900` = 21). Evidência: `docs/RELATORIO_GATE_A_BACKUP_RESTAURACAO.md` e
> `docs/DEPLOY_REMOTO.md` §0.2. A afirmação original é preservada abaixo, como
> registro do que era conhecido em 14/11/2026 pela manhã.

## 19. Confirmação sobre o ambiente remoto

- **Nenhuma escrita** no Supabase hospedado: nenhum DDL, DML, `GRANT`,
  `REVOKE`, `ALTER`, bootstrap ou migration.
- **Nenhum** `supabase migration repair`, `supabase db push` (nem
  `--dry-run`, nem `--include-all`).
- **Nenhuma** consulta remota nesta etapa (as evidências do V3/V4 já estavam
  colhidas; o ambiente local foi a única fonte de verificação).
- **Nenhum** commit, push ou deploy; `.env` e credenciais intactas.
- **Nenhum** dado real lido ou gravado — o banco local contém apenas as
  fixtures fictícias do projeto.
- O bootstrap remoto foi **atualizado**, mas **não executado**.
