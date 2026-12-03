# RELATÓRIO E6.7.2-B2 — Validação funcional no Supabase DEV

**Data:** 30/11/2026
**Projeto:** `hjaknwsxarykuvjftbte` (`anperez_testes`, `ACTIVE_HEALTHY`, `us-east-1`)
**Objeto:** RPC `public.fn_promover_processamento_staging(uuid, jsonb)`
**Resultado:** **24/24 aprovados, 0 falhas, 0 skips** — classificação **CONCLUÍDA COM RESSALVAS** (ressalvas no relatório consolidado).

---

## 1. Método de conexão

| Item | Valor |
|---|---|
| Driver | `psycopg2` (Python 3.14) |
| Host | `db.hjaknwsxarykuvjftbte.supabase.co` |
| Porta | `5432` (conexão direta) |
| Usuário | `postgres` |
| Banco | `postgres` |
| Senha | digitada pelo usuário no próprio terminal com `Read-Host -AsSecureString`; apenas em memória; repassada por `PGPASSWORD`; removida no `finally` |
| Timeout | 15 s |

Nenhuma credencial foi exibida, gravada em arquivo versionado ou registrada em
log. Não foi usada credencial de PROD. O Project Ref foi confirmado com
`supabase projects list` antes da conexão; o script aborta se o ref não for
exatamente `hjaknwsxarykuvjftbte` ou se for o ref de PROD
`aejuoiwxzzsxmhhizwau`.

Executor: `scripts/e672_b2_testes_dev.ps1`
Log: `dados_trabalho/e672_b2/testes_dev.log` (fora do Git)

Comando executado pelo usuário:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\e672_b2_testes_dev.ps1
```

---

## 2. Pré-condições verificadas

| Item | Resultado |
|---|---|
| Project Ref | `hjaknwsxarykuvjftbte` confirmado |
| Ledger | `20261130000700` presente no Remote (78/78) |
| Assinatura | `fn_promover_processamento_staging(uuid,jsonb)` |
| Owner | `app_owner` |
| `SECURITY DEFINER` | `true` |
| `search_path` | `public, extensions, pg_temp` |
| ACL | `app_owner`, `service_role`, `authenticated`; sem `public`/`anon` |
| `md5(pg_get_functiondef)` | `3856feb94d2eda8b5e0f1f154967407e` (igual ao Local) |
| RLS/FORCE RLS, constraints, índices e triggers | alinhados com o Local (seção 6) |

---

## 3. Resultado dos 24 cenários

```
test_01_reconhecido_promovido                     PASSED
test_02_inferido_com_decisao_valida               PASSED
test_03_inferido_sem_confirmacao_pendente         PASSED
test_04_desconhecido_sem_decisao_pendente         PASSED
test_05_desconhecido_com_decisao_valida           PASSED
test_06_ambiguo_preserva_classificacao            PASSED
test_07_decisao_invalida_nao_promove              PASSED
test_08_item_outro_processamento                  PASSED
test_09_acesso_entre_condominios                  PASSED
test_10_sem_papel_autorizado                      PASSED
test_11_sem_competencia_canonica                  PASSED
test_12_documento_sem_vinculo_inequivoco          PASSED
test_13_tipos_auxiliares_nao_geram_staging        PASSED
test_14_duplicatas_identificadas                  PASSED
test_15_idempotencia_reprocessamento              PASSED
test_16_religacao_registros_existentes            PASSED
test_17_alteracao_fingerprint_detectada           PASSED
test_18_rollback_integral                         PASSED
test_19_concorrencia                              PASSED
test_20_contagens_e_status                        PASSED
test_21_decisoes_append_only                      PASSED
test_22_execucoes_append_only                     PASSED
test_23_dados_historicos_preservados              PASSED
test_24_isolamento_multitenant                    PASSED

24 passed in 87.68s (0:01:27)
```

`RESUMO: passed=24 failed=0 skipped=0`

O executor reprova a execução se houver `FAILED` ou `SKIPPED`; a suite também
transforma falha de conexão remota em `fail`, nunca em `skip`.

---

## 4. Concorrência e rollback

- Cenário 19 com **duas sessões independentes** (`psycopg2` em threads, cada
  uma com conexão própria), claim JWT definido por sessão.
- A sessão A segura o lock advisory por 0,8 s; a sessão B só conclui depois
  (duração ≥ 0,5 s, asseverada).
- As duas sessões enxergam exatamente 1 staging na própria transação e revertem.
- Nenhuma escrita da RPC fica commitada: `staging_lancamentos` e
  `promocao_execucoes` do processamento sintético terminam em zero.

Justificativa: `promocao_execucoes` e `processamento_decisoes` são append-only e
recusam `DELETE`. Commitar a promoção sintética criaria resíduo permanente e não
removível. A prevenção de duplicidade com commit concorrente é coberta pelos
cenários 14–17.

Cenário 18: chamada `nao_autorizado` não altera a contagem de staging.

---

## 5. Idempotência

Cenários 14, 15, 16 e 17 aprovados no DEV:

- reprocessamento com mesmo fingerprint não gera execução concluída redundante;
- itens já existentes são classificados como `ja_existentes` (duplicados/religados);
- alteração de valor altera o fingerprint;
- histórico de execuções permanece consistente.

---

## 6. Comparação estrutural Local × DEV

| Categoria | Resultado |
|---|---|
| Função (assinatura, owner, SECURITY DEFINER, search_path, ACL, md5) | **IGUAL** |
| RLS + FORCE RLS (18 tabelas) | **IGUAL** (18 × 18) |
| Constraints | **IGUAL** (106 × 106) |
| Índices | **IGUAL** (64 × 64) |
| Triggers | **IGUAL** (9 × 9) |
| Grants de tabela | 4 diferenças pré-existentes |
| Extensões | 2 diferenças pré-existentes |

Diferenças de grants: `app_owner` com `INSERT`/`UPDATE` em `fundos` e `rubricas`
apenas no Local, originadas do bootstrap
`supabase/bootstrap/00-zerar_privilegios_padrao.sql`. Fora do escopo da B2; não
alteradas.

Diferenças de extensões: `pg_net` e `pgtap` apenas no Local (stack local e
pgTAP). Fora do escopo da B2.

Volumes (preservados, não igualados): Local 778 lançamentos / 4 condomínios /
0 staging; DEV 4 lançamentos / 5 condomínios / 5 staging / 4 processamentos /
1.060 itens / 41 pendências. As 5 linhas de staging do DEV são de 27/11/2026,
com `processamento_id` nulo — pré-existentes.

---

## 7. Resíduos sintéticos (verificação pós-execução)

```
RESIDUOS condominios=0 perfis=0 execucoes=0 decisoes=0 staging=5
```

As 5 linhas de staging são as pré-existentes de 27/11/2026; nenhuma foi criada
pela execução. Verificação complementar:

| Item | Resultado |
|---|---|
| Condomínios sintéticos | 0 |
| Perfis sintéticos | 0 |
| `promocao_execucoes` | 0 |
| `processamento_decisoes` | 0 |
| Staging órfão (sem condomínio) | 0 |
| Auditoria órfã | 0 |
| `processamento_documentos` | 4 (todos de 29/11/2026) |
| Função após a execução | md5 `3856feb94d2eda8b5e0f1f154967407e` inalterado |

Nenhum registro real foi alterado para viabilizar os testes.

---

## 8. Falhas e correções nesta rodada

Nenhuma falha funcional no DEV. Ajustes feitos **antes** da execução remota, no
próprio repositório:

1. Conexão parametrizada por variáveis de ambiente, mantendo o Local como
   padrão e falhando (em vez de pular) quando o alvo é remoto.
2. `test_19` reescrito para não commitar escritas da RPC, evitando resíduo
   permanente em tabelas append-only; passou a provar a serialização do lock.
3. Alinhamento do Local ao arquivo canônico da migration e reparo do ledger
   (78/78), sem `db reset`.
4. Remoção do resíduo sintético deixado pela versão antiga do `test_19` no
   Local (3 fixtures) e reexecução da suite local: 24/24.

---

## 9. Limitações

- Parte dos cenários tem asserções fracas herdadas da suite do Local
  (02, 06, 12, 14, 16, 17, 18, 21, 22, 23). Foram executados e aprovados, mas
  provam menos do que o nome sugere. Detalhamento no relatório consolidado,
  seção 11.
- A prova de duplicidade sob commit concorrente não é possível sem resíduo
  permanente (append-only); ver seção 4.

---

## 10. Estado do Git e preservação

- Branch `main`, HEAD `3e3b5fe3862e26ede01184bf4c83f1a8e54623c2`.
- Nenhum commit, push, merge ou deploy.
- Alterações preexistentes preservadas.
- PROD `aejuoiwxzzsxmhhizwau` **não acessado**.
- Documentos reais de outubro/2026 **não processados**; nenhum staging real,
  nenhuma aprovação/rejeição real, nenhuma compilação.
- Nenhum `supabase db reset`.

---

## 11. Conclusão

Os 24 cenários foram executados no DEV com fixtures artificiais e transações
revertidas, com o mesmo arquivo aprovado no Local. Estrutura da B2 alinhada,
segurança multitenant preservada, concorrência serializada e zero resíduo
sintético. Classificação: **CONCLUÍDA COM RESSALVAS** pelas asserções fracas
herdadas e pelas diferenças estruturais pré-existentes fora do escopo.

**A E6.7.2-B3 não foi iniciada.**

> **Atualização de 30/11/2026 (E6.7.2-B2.1).** O fortalecimento das asserções
> revelou um defeito real da RPC no caminho de gravação de decisão. O usuário
> autorizou a correção mínima do cast, aplicada na migration `20261130000800`.
> O Local voltou a **24/24**; a execução no DEV está pendente. Ver seção 12.

---

## 12. Atualização E6.7.2-B2.1 — fortalecimento das asserções

**Objeto:** `scripts/importador/tests/test_b2_promocao_staging.py`.
**Relatório dedicado:** `docs/RELATORIO_E6_7_2_B2_1_FORTALECIMENTO_TESTES.md`.

### 12.1 O que foi feito

Os dez cenários fracos (02, 06, 12, 14, 16, 17, 18, 21, 22 e 23) tiveram as
asserções reescritas. O fortalecimento expôs um defeito real da RPC; após a
correção mínima autorizada (migration `20261130000800`), o Local passou a 24/24.
O `md5(pg_get_functiondef)` mudou de `3856feb94d2eda8b5e0f1f154967407e` para
`d6375cdf8062776ecc8b1802a1dc5559` no Local; o DEV ainda precisa receber a
migration.

Foram acrescentados helpers de verificação (`_staging`, `_scalar`,
`_novo_processamento`, `_item_em`, `_call_rpc_em` e `_assert_append_only_recusa`)
e as fixtures passaram a usar `linha_origem` distinta por item, para respeitar
`staging_posicao_unica (importacao_id, fonte_id, linha_origem, numero_ocorrencia)`.

### 12.2 Resultado no Local

**Antes da correção:**

```
3 failed, 21 passed in 3.84s
```

**Depois da correção (migration `20261130000800`):**

```
24 passed in 10.56s
```

| Cenário | Antes | Depois |
|---|---|---|
| 02 inferido com decisão válida | FAILED — RPC retorna `erro` | PASSED |
| 06 ambíguo preserva classificação | FAILED — RPC retorna `erro` | PASSED |
| 12 documento sem vínculo inequívoco | PASSED | PASSED |
| 14 duplicatas identificadas | PASSED | PASSED |
| 16 religação de registros existentes | PASSED | PASSED |
| 17 alteração de fingerprint detectada | PASSED | PASSED |
| 18 rollback integral | PASSED | PASSED |
| 21 decisões append-only | FAILED — RPC retorna `erro` | PASSED |
| 22 execuções append-only | PASSED | PASSED |
| 23 dados históricos preservados | PASSED | PASSED |

As três falhas tinham a mesma causa, um defeito da RPC e não do teste:

```
column "rubrica_id" is of type uuid but expression is of type text
```

Na migration `20261130000700_fn_promover_processamento_staging.sql`, o `insert`
em `processamento_decisoes` (linhas 663–671) gravava as variáveis `text`
`v_c_rubrica` e `v_c_fundo` diretamente em colunas `uuid`, sem cast. O
PostgreSQL não faz cast implícito `text → uuid`, então **toda decisão válida**
abortava o bloco protegido. O `insert` de staging, na mesma função, já fazia
`nullif(v_c_fundo, '')::uuid` e por isso funcionava.

A correção aplicada em `20261130000800_fix_promocao_decisoes_cast.sql` usa
`nullif(v_c_rubrica, '')::uuid` e `nullif(v_c_fundo, '')::uuid`, sem mudar
assinatura, retorno, segurança ou regras.

Observação importante: a execução B2 anterior (24/24) passava porque os cenários
05, 06 e 21 usavam asserções que não observavam o erro. O cenário 05 verifica
apenas `promovidos >= 1`, contador incrementado em memória **antes** da exceção;
o retorno real era `status='erro'`. O fortalecimento expôs o defeito.

### 12.3 Execução no DEV

**Executada com sucesso.** O executor
`scripts/e672_b2_1_fix_e_testes_dev.ps1` aplicou a migration
`20261130000800` ao DEV e rodou os 24 cenários:

```
24 passed in 95.09s (0:01:35)
```

`md5(pg_get_functiondef)` no DEV: `d6375cdf8062776ecc8b1802a1dc5559`, idêntico ao
Local. Ledger `20261130000800` = 1. Log:
`dados_trabalho/e672_b2/fix_e_testes_dev_b2_1.log`.

A conferência dos cinco stagings preexistentes (somente leitura) está na seção
12.6.

Project Ref usado: `hjaknwsxarykuvjftbte`. PROD `aejuoiwxzzsxmhhizwau` não foi
acessado.

### 12.4 Regressão e resíduos

- Regressão no Local: **81 passed, 0 failed, 0 skipped**
  (`test_aprovacao_staging.py`, `test_integracao_staging.py`,
  `test_b1_rastreabilidade.py`, `test_compilacao_competencia.py`,
  `test_atomicidade_compilacao.py`, `test_robustez_compilacao.py`).
- Resíduos sintéticos no Local: zero em todas as tabelas verificadas.
- Nenhum commit, push, merge ou deploy; HEAD `3e3b5fe`.

### 12.5 Conclusão da B2.1

**Classificação: APROVADA.**

| Critério | Resultado |
|---|---|
| Cenários fortalecidos | 10 de 10 (02, 06, 12, 14, 16, 17, 18, 21, 22, 23) |
| Local | **24/24** |
| DEV | **24/24** (95,09 s, 0 falhas, 0 skips) |
| `md5(pg_get_functiondef)` | `d6375cdf8062776ecc8b1802a1dc5559` no Local **e** no DEV |
| Regressão Local | **81/81** |
| Resíduos sintéticos | zero no Local; zero no DEV |
| Stagings preexistentes do DEV | 5, conferidos e intocados (seção 12.6) |

- Correção aplicada em migration nova (`20261130000800`), sem alterar a
  `20261130000700` nem o contrato da RPC.
- Os itens 11.2–11.7 do relatório B2.1 (decisões fora do fingerprint,
  `staging_ids`, pendências, campos da decisão, D2, validações) continuam como
  ressalvas para uma B2.2.

**A E6.7.2-B3 não foi iniciada.**

### 12.6 Conferência dos cinco stagings preexistentes no DEV

Executada por `scripts/e672_b2_1_conferencia_dev.ps1`, com a sessão psycopg2 em
modo **somente leitura** (`set_session(readonly=True)`) e `rollback` no fim.
Nenhum registro foi excluído, alterado ou aprovado. Log:
`dados_trabalho/e672_b2/conferencia_staging_dev_b2_1.log`.

| id | importacao_id | fonte_id | linha | valor | status | criado_em |
|---|---|---|---|---|---|---|
| `160d4a65-77ed-49bf-a6e3-738338fc2e49` | `55b663ee-a02b-451f-889a-06ad6d90f43c` | `…0380` | 1 | 100,00 | novo | 27/11 20:15:02 |
| `c72040e9-b8d0-4b02-87a2-f467d50bb62a` | `650acd03-5cea-4a4d-a426-7c3b467423ad` | `…0420` | 1 | 100,00 | aprovado (27/11 20:15:25) | 27/11 20:15:14 |
| `7632c3ba-d445-4e06-8f70-43c02d7f49f4` | `8eb07154-f079-4a7c-93aa-3ab916415318` | `…0430` | 1 | 100,00 | novo | 27/11 20:15:18 |
| `a923cadd-95ce-4ffa-8703-52ea42b994d8` | `27783909-bfdb-44e3-a6b7-fffdfaadd92b` | `…0440` | 1 | 60,00 | novo | 27/11 20:15:22 |
| `f12f9c5d-4d61-4421-ad22-68fbff56231c` | `27783909-bfdb-44e3-a6b7-fffdfaadd92b` | `…0440` | 2 | 40,00 | novo | 27/11 20:15:22 |

Todos com `condominio_id = aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1`,
`processamento_id` e `processamento_item_id` nulos, competência 2026/10 e
`numero_ocorrencia = 1`.

Verificações:

| Verificação | Resultado |
|---|---|
| `staging_total` | 5 |
| Linhas com `processamento_id` nulo | 5 de 5 |
| Linhas criadas em 30/11/2026 | **0** |
| Linhas criadas após 27/11/2026 | **0** |
| Condomínios sintéticos | 0 |
| Perfis sintéticos | 0 |
| `promocao_execucoes` | 0 |
| `processamento_decisoes` | 0 |
| `lancamentos` | 4 (igual à B2) |
| `processamento_documentos` | 4 (igual à B2) |
| `processamento_itens` | 1.060 (igual à B2) |
| `pendencias` | 41 (igual à B2) |

O relatório B2 anterior não guardou os UUIDs individuais; a identificação se
apoia no conjunto de invariantes (contagem 5, janela 20:15:02–20:15:22 de 27/11,
mesmo condomínio sintético, `processamento_id` nulo, zero linhas novas). Os UUIDs
ficam agora registrados. **Nenhum resíduo sintético da B2.1 permaneceu no DEV.**
