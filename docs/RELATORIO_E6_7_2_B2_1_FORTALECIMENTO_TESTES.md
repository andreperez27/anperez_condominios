# RELATÓRIO E6.7.2-B2.1 — Fortalecimento das asserções dos testes da RPC de promoção

**Data:** 30/11/2026
**Etapa:** E6.7.2-B2.1
**Objeto:** `scripts/importador/tests/test_b2_promocao_staging.py`
**Ambientes:** Supabase Local (**24/24**) e DEV `hjaknwsxarykuvjftbte` (**24/24**)
**Classificação:** **APROVADA** (correção mínima do cast autorizada pelo usuário e
aplicada na migration `20261130000800`; Local e DEV alinhados).

---

## 1. Resumo executivo

- **Os 10 cenários** do escopo foram fortalecidos. No Local, **24/24 aprovados**
  após a correção mínima do cast (seção 11.1), autorizada pelo usuário.
- O fortalecimento expôs um **defeito real da RPC**: a gravação de **qualquer
  decisão válida** falhava com
  `column "rubrica_id" is of type uuid but expression is of type text`.
- A correção foi feita em **nova migration** (`20261130000800`), sem editar a
  `20261130000700` já aplicada. Assinatura, retorno, segurança e regras de
  negócio não mudaram. O `md5(pg_get_functiondef)` passou de
  `3856feb94d2eda8b5e0f1f154967407e` para `d6375cdf8062776ecc8b1802a1dc5559`.
- Nenhum resíduo sintético no Local; regressão relacionada com **81 testes
  aprovados**.
- **DEV: 24/24 aprovados**, com `md5` idêntico ao Local
  (`d6375cdf8062776ecc8b1802a1dc5559`). Os cinco stagings do DEV foram
  conferidos como os pré-existentes de 27/11/2026, sem escrita nova.

Resultado do Local nesta rodada: **24 passed** em 10,56 s (3,55 s na repetição).
Resultado do DEV: **24 passed** em 95,09 s, 0 skips.

---

## 2. Diagnóstico individual dos dez cenários

| Cenário | Comportamento esperado | Lacuna identificada | Asserção proposta | Resultado |
|---|---|---|---|---|
| **02** `inferido_com_decisao_valida` | Item `inferido` com decisão `confirmar` é promovido como `classificacao_origem='inferido'`; sem decisão fica pendente. | O teste adicionava um segundo item e chamava a RPC **sem decisão** (`if False`); `promovidos >= 1` era satisfeito pelo item `reconhecido` preexistente. Não isolava o inferido, não verificava staging nem decisão. | Isolar um único `inferido`, chamar com `{"v":1,"decisao":"confirmar"}` e exigir `analisados=1`, `inferidos=1`, `reconhecidos=0`, `promovidos=1`, `pendentes=0`, `status='sucesso'`; conferir a linha de staging (classificação, status, item, valor, conta, fundo, rubrica, chave de 64 hex) e a decisão gravada; segunda chamada idempotente com o mesmo `execucao_id`. | **PASSED** após a correção (antes: FALHOU — cast `text → uuid`). |
| **06** `ambiguo_preserva_classificacao` | `ambiguo` não promove sem decisão; com decisão, a origem é preservada (item continua `ambiguo` e `dados_origem` idêntico ao `dados` de origem). | Selecionava staging (inexistente) e terminava em `assert True`; não verificava preservação nem o caminho com decisão. | Dois itens ambíguos na mesma chamada: um com decisão e outro sem. Exigir `ambiguos=2`, `promovidos=1`, `pendentes=1`, `pendentes_ids` com o item pendente, zero staging para o pendente; para o decidido, `promovidos=1`, item ainda `ambiguo`, `dados_origem` igual ao `dados` e `classificacao_origem='inferido'` (comportamento atual; ver ressalva D2). | **PASSED** após a correção (antes: FALHOU — cast `text → uuid`). |
| **12** `documento_sem_vinculo_inequivoco` | Documento sem vínculo inequívoco resolve `documento_id=NULL` e não bloqueia a promoção; nenhum documento é inventado. | `documento_id is None or is not None` é tautologia e havia `assert True`; não criava ambiguidade real. | Criar dois `documentos` e dois vínculos com a mesma confiança; exigir na view `documento_id=NULL` e `ambiguo=true`; a RPC devolve `documento_id=NULL`, `status='sucesso'`, `promovidos=1`, uma linha de staging, sem UUID de documento inventado. | **APROVADO** |
| **14** `duplicatas_identificadas` | Reprocessar o mesmo item gera `ja_existentes`/`duplicados`, sem nova linha; duas linhas idênticas no mesmo arquivo são ocorrências distintas. | Duas linhas idênticas no mesmo processamento são ocorrências distintas por desenho; a asserção `ja_existentes>=1 or duplicados>=0` era sempre verdadeira. | Promover uma vez; criar um segundo processamento com o mesmo item e exigir `promovidos=0`, `ja_existentes=1`, `duplicados=1`, `religados=0`, staging total=1. Acrescentar duas linhas idênticas com tupla nova em outro processamento e exigir `promovidos=2`, `numero_ocorrencia` 1 e 2, chaves distintas. | **APROVADO** |
| **16** `religacao_registros_existentes` | Item já existente sem vínculo é religado ao item atual (`religados=1`), sem duplicar. | `promovidos>=1 or ja_existentes>=0` era sempre verdadeira; nunca testava religação. | Promover; anular `processamento_item_id`; criar um segundo processamento com o mesmo item; exigir `promovidos=0`, `ja_existentes=1`, `religados=1`, `duplicados=0`; `processamento_item_id` restaurado e staging total=1. | **APROVADO** |
| **17** `alteracao_fingerprint_detectada` | Mudança de entrada altera `hash_insumos`/fingerprint e cria nova execução e nova linha; o histórico anterior permanece. | `hash != h1 or status in (...)` era sempre verdadeira; não verificava mudança real. | Exigir `hash_insumos` de 64 hex; criar um novo processamento com valor corrigido e exigir `h2 != h1`, novo `execucao_id`, `promovidos=1`, duas linhas (100 e 250) e a linha antiga intacta; repetir a chamada e exigir idempotência (mesmo `execucao_id`, duas linhas). | **APROVADO** |
| **18** `rollback_integral` | Falha no meio do bloco protegido reverte todas as escritas e marca a execução como `erro`. | Só testava `nao_autorizado`, que nem entra no bloco; não provava rollback parcial. | Dois itens válidos e um item com data inválida `31/02/2026`; exigir `status='erro'`, zero staging (inserts anteriores revertidos), uma execução `erro` com mensagem, zero decisões; remover o item inválido e reprocessar com sucesso (2 linhas); manter a checagem de `nao_autorizado` sem escrita. | **APROVADO** |
| **21** `decisoes_append_only` | Toda decisão aceita é inserida; `UPDATE`/`DELETE` são recusados pelo trigger append-only. | Só comparava contagens (`n2>=n1`) e a segunda chamada era idempotente, então nada crescia; nunca tentava alterar/excluir. | Duas decisões válidas na mesma chamada; exigir duas linhas com `decisao`, conta, fundo, rubrica e autor; tentar `UPDATE` e `DELETE` com savepoint e exigir erro `42501`/`append-only`; contagem final 2. | **PASSED** após a correção (antes: FALHOU — cast `text → uuid`). |
| **22** `execucoes_append_only` | Reprocessamento idempotente não cria execução redundante; execuções concluídas não podem ser alteradas/excluídas. | `n2>=n1` não provava idempotência nem append-only. | Duas chamadas iguais: mesmo `execucao_id`, exatamente 1 linha `concluida`. Tentar `UPDATE` e `DELETE` na execução: erro `42501`/`append-only`; a linha continua `concluida` e a contagem permanece 1. | **APROVADO** |
| **23** `dados_historicos_preservados` | Promoção não apaga nem altera staging histórico aprovado; lançamentos existentes permanecem. | Terminava em `assert True`; não verificava preservação. | Promover; marcar a linha como `aprovado` com `aprovado_em`/`aprovado_por` e `dados_origem` marcado; reprocessar o mesmo item e exigir a linha intacta (`ja_existentes`/`duplicados`); acrescentar um item novo em outro processamento e exigir nova linha, a antiga idêntica e `lancamentos` inalterado. | **APROVADO** |

---

## 3. Asserções antigas e novas, com justificativa técnica

### 3.1 Cenário 02

- **Antes:** adicionava um item `inferido` e chamava a RPC com `{}`; verificava
  apenas `promovidos >= 1`. O item `reconhecido` original já garantia a
  aprovação, então o cenário não exercitava o caso descrito.
- **Depois:** remove todos os itens, cria um único `inferido`, envia a decisão
  `confirmar` e verifica o retorno, a linha de staging, a decisão gravada e a
  idempotência.
- **Justificativa:** o nome do cenário promete “inferido com decisão válida”;
  a asserção anterior podia passar sem qualquer decisão. A nova asserção
  comprova o caminho completo.
- **Resultado:** PASSED após a correção (antes: bloqueado pelo defeito de gravação de decisão — seção 11.1).

### 3.2 Cenário 06

- **Antes:** criava um `ambiguo`, chamava sem decisão, verificava `ambiguos >= 1`,
  selecionava staging (vazio) e terminava em `assert True`.
- **Depois:** dois itens ambíguos na mesma chamada (um com decisão, outro sem),
  verificação das contagens, da lista de pendentes, da classificação preservada
  no item, do `dados_origem` e da linha de staging.
- **Justificativa:** “preservar classificação” só pode ser observado no item de
  origem e no `dados_origem`; a asserção anterior não verificava nenhum dos dois.
- **Ressalva D2:** a especificação B1.1 D2 exige `classificacao_origem='desconhecido'`
  e `dados_origem.classificacao_original='ambiguo'`. A RPC atual grava
  `classificacao_origem='inferido'` e não injeta `classificacao_original`.
  O teste verifica o comportamento atual e registra a divergência; corrigi-la
  exige alteração da RPC.
- **Resultado:** PASSED após a correção (antes: bloqueado pelo defeito de gravação de decisão — seção 11.1).

### 3.3 Cenário 12

- **Antes:** chamava a RPC sem vínculo e usava
  `documento_id is None or documento_id is not None` (tautologia) e `assert True`.
- **Depois:** cria dois documentos e dois vínculos com a mesma confiança,
  consulta a view (`documento_id=NULL`, `ambiguo=true`) e verifica que a RPC
  devolve `documento_id=NULL`, promove o item e não inventa documento.
- **Justificativa:** o cenário só tem valor se a ambiguidade for real; a
  tautologia não provava nada.
- **Ressalva:** a especificação prevê pendência `documento_nao_vinculado`; a RPC
  atual não persiste pendências (seção 11.5). O teste verifica a resolução e a
  não-obstrução, não a pendência.
- **Resultado:** aprovado.

### 3.4 Cenário 14

- **Antes:** dois itens idênticos no mesmo processamento e duas chamadas;
  `ja_existentes >= 1 or duplicados >= 0` era sempre verdadeira.
- **Depois:** a duplicidade é testada com um **segundo processamento** e a mesma
  tupla (mesma chave natural, sem nova linha). Em seguida, duas linhas idênticas
  no mesmo arquivo são verificadas como ocorrências distintas (`numero_ocorrencia`
  1 e 2, chaves diferentes).
- **Justificativa:** dentro do mesmo arquivo, a ocorrência é parte da chave
  natural; o teste anterior confundia “duplicata” com “ocorrência”. O novo teste
  separa os dois conceitos.
- **Resultado:** aprovado.

### 3.5 Cenário 16

- **Antes:** `promovidos >= 1 or ja_existentes >= 0` (sempre verdadeira) e
  `assert True`.
- **Depois:** promove, anula `processamento_item_id` (registro histórico sem
  vínculo), cria um segundo processamento com o mesmo item e exige
  `religados=1`, `duplicados=0` e o vínculo restaurado.
- **Justificativa:** religação é um caminho específico da RPC; a asserção
  anterior não o exercitava.
- **Resultado:** aprovado.

### 3.6 Cenário 17

- **Antes:** mudava o valor e aceitava `hash != h1 or status in (...)` (sempre
  verdadeira).
- **Depois:** exige hash de 64 hex, novo processamento com valor corrigido,
  `h2 != h1`, novo `execucao_id`, duas linhas (100 e 250), linha antiga intacta
  e idempotência na repetição.
- **Justificativa:** provar que a mudança de entrada realmente altera o
  fingerprint e gera nova execução/linha, sem apagar o histórico.
- **Limitação de desenho:** corrigir o valor do **mesmo** item já promovido é
  bloqueado por `idx_staging_lancamentos_processamento_item_id_unique` (uma
  linha por item) e por `staging_posicao_unica` (mesma linha/ocorrência). O
  teste usa um novo processamento/item, que é o fluxo suportado pela RPC atual.
- **Resultado:** aprovado.

### 3.7 Cenário 18

- **Antes:** apenas verificava que `nao_autorizado` não escrevia; não entrava no
  bloco protegido.
- **Depois:** insere dois itens válidos e um item com data `31/02/2026`, que
  provoca `date field value out of range` dentro do bloco; exige `status='erro'`,
  staging zero, execução `erro` com mensagem, zero decisões; depois remove o item
  inválido e reprocessa com sucesso; por fim, repete a checagem de
  `nao_autorizado`.
- **Justificativa:** rollback integral só é comprovado se houver escritas
  anteriores dentro da mesma subtransação.
- **Resultado:** aprovado (mensagem observada: `date field value out of range:
  2026-02-31`; os dois inserts anteriores foram revertidos).

### 3.8 Cenário 21

- **Antes:** gravava uma decisão, contava `n1`, repetia a mesma chamada
  (idempotente) e exigia `n2 >= n1`.
- **Depois:** duas decisões válidas na mesma chamada, verificação das duas linhas
  (decisão, conta, fundo, rubrica, autor) e tentativa de `UPDATE`/`DELETE` com
  savepoint, exigindo `42501`/`append-only`.
- **Justificativa:** `n2 >= n1` não prova append-only; é preciso tentar alterar e
  excluir e observar a recusa do trigger.
- **Resultado:** PASSED após a correção (antes: bloqueado pelo defeito de gravação de decisão — seção 11.1).

### 3.9 Cenário 22

- **Antes:** duas chamadas e `n2 >= n1`.
- **Depois:** exige o mesmo `execucao_id` nas duas chamadas iguais, exatamente uma
  linha `concluida`, e tenta `UPDATE`/`DELETE` com savepoint, exigindo recusa e
  preservação da linha.
- **Justificativa:** separa idempotência (mesmo fingerprint) de append-only
  (recusa de alteração/exclusão).
- **Resultado:** aprovado.

### 3.10 Cenário 23

- **Antes:** chamava a RPC, verificava o status e terminava em `assert True`.
- **Depois:** marca a linha como `aprovado`, com `aprovado_em`, `aprovado_por` e
  `dados_origem` próprios; reprocessa o mesmo item e exige a linha intacta;
  acrescenta um item novo e exige nova linha, a antiga idêntica e `lancamentos`
  inalterado.
- **Justificativa:** “dados históricos preservados” exige comparar o estado
  antes/depois, não apenas a ausência de exceção.
- **Resultado:** aprovado.

---

## 4. Alterações realizadas (somente testes e fixtures)

Arquivo alterado: `scripts/importador/tests/test_b2_promocao_staging.py`.

- Helpers novos: `_staging`, `_scalar`, `_novo_processamento`, `_item_em`,
  `_call_rpc_em` e `_assert_append_only_recusa` (savepoint + `pytest.raises`).
- `make_item` e `_item_em` passaram a aceitar `linha` (padrão `ordem + 1`), pois
  `staging_posicao_unica` é `(importacao_id, fonte_id, linha_origem,
  numero_ocorrencia)`.
- Cenários 14, 17, 18 e 23 usam linhas distintas para não colidir com o staging
  já existente na mesma importação.
- Cenário 17 usa um novo processamento/item, porque o índice único de
  `processamento_item_id` impede uma segunda linha para o mesmo item.
- Nenhuma alteração em RPC, migration, tabela, view, trigger, RLS ou dado real.

---

## 5. Execução no Local

Comando:

```bash
python -m pytest scripts/importador/tests/test_b2_promocao_staging.py -q
```

Resultado **após a correção mínima** (migration `20261130000800`):

```
24 passed in 10.56s
```

| Cenário | Resultado |
|---|---|
| 01 reconhecido promovido | PASSED |
| 02 inferido com decisão válida | PASSED |
| 03 inferido sem confirmação pendente | PASSED |
| 04 desconhecido sem decisão pendente | PASSED |
| 05 desconhecido com decisão válida | PASSED (asserção antiga, não verifica persistência) |
| 06 ambíguo preserva classificação | PASSED |
| 07 decisão inválida não promove | PASSED |
| 08 item de outro processamento | PASSED |
| 09 acesso entre condomínios | PASSED |
| 10 sem papel autorizado | PASSED |
| 11 sem competência canônica | PASSED |
| 12 documento sem vínculo inequívoco | PASSED |
| 13 tipos auxiliares não geram staging | PASSED |
| 14 duplicatas identificadas | PASSED |
| 15 idempotência no reprocessamento | PASSED |
| 16 religação de registros existentes | PASSED |
| 17 alteração de fingerprint detectada | PASSED |
| 18 rollback integral | PASSED |
| 19 concorrência | PASSED |
| 20 contagens e status | PASSED |
| 21 decisões append-only | PASSED |
| 22 execuções append-only | PASSED |
| 23 dados históricos preservados | PASSED |
| 24 isolamento multitenant | PASSED |

### 5.1 Antes da correção (evidência do defeito)

Antes da migration `20261130000800`, o mesmo arquivo produzia
`3 failed, 21 passed`. As três falhas não eram de teste: 02 e 06 exigem uma
decisão gravada e 21 exige linhas em `processamento_decisoes`. A RPC retornava
`status='erro'` e revertia a promoção, com a mensagem:

```
column "rubrica_id" is of type uuid but expression is of type text
```

O cenário 05 continuava passando porque verifica apenas `promovidos >= 1`; a
contagem é incrementada antes da exceção e o rollback não é observado por essa
asserção. O cenário 07 passava porque a decisão inválida (`foo`) não chegava a
ser gravada. O cenário 21 antigo também passava porque comparava apenas
contagens (ambas zero).

---

## 6. Execução no DEV

**Executada com sucesso.** O executor
`scripts/e672_b2_1_fix_e_testes_dev.ps1` aplicou a migration
`20261130000800` ao DEV e rodou os 24 cenários em uma única sessão segura.

```
24 passed in 95.09s (0:01:35)
```

| Item | Resultado |
|---|---|
| Cenários aprovados | **24/24** |
| Falhas | 0 |
| Skips | 0 |
| `md5(pg_get_functiondef)` no DEV | `d6375cdf8062776ecc8b1802a1dc5559` (idêntico ao Local) |
| Ledger `20261130000800` no DEV | 1 |
| Log | `dados_trabalho/e672_b2/fix_e_testes_dev_b2_1.log` |

O executor confirma o Project Ref `hjaknwsxarykuvjftbte`, recusa PROD, lê a senha
com `Read-Host -AsSecureString` (só em memória, limpa no `finally`) e aborta se o
md5 divergir do Local.

A conferência dos cinco stagings preexistentes está na seção 13.

Project Ref usado: `hjaknwsxarykuvjftbte`. PROD `aejuoiwxzzsxmhhizwau` não foi
acessado.

---

## 7. Regressão

Suíte relacionada, executada no Local após as alterações:

| Arquivo | Resultado |
|---|---|
| `test_aprovacao_staging.py` | aprovado |
| `test_integracao_staging.py` | aprovado |
| `test_b1_rastreabilidade.py` | aprovado |
| **Subtotal** | **41 passed in 5.15s** |
| `test_compilacao_competencia.py` | aprovado |
| `test_atomicidade_compilacao.py` | aprovado |
| `test_robustez_compilacao.py` | aprovado |
| **Subtotal** | **40 passed in 5.69s** |
| **Total** | **81 passed, 0 failed, 0 skipped** (execução combinada: 12,73 s) |

As alterações de fixture são locais ao arquivo da B2.1; não houve regressão nas
suítes de aprovação, integração de staging, rastreabilidade ou compilação.

---

## 8. Verificação de rollback

- O cenário 18 força uma exceção real **depois** de dois inserts válidos
  (`31/02/2026` → `date field value out of range: 2026-02-31`).
- Resultado observado: `status='erro'`, `staging_lancamentos` do processamento
  = 0, uma linha em `promocao_execucoes` com `status='erro'` e mensagem
  preenchida, zero `processamento_decisoes`.
- Em seguida, o item inválido é removido e a promoção é refeita com sucesso
  (2 linhas), provando que o erro não deixou a transação “envenenada”.
- A chamada `nao_autorizado` continua sem escrever (contagem antes/depois igual).
- Os cenários 21 e 22 usam `savepoint` para tentar `UPDATE`/`DELETE` e verificar
  a recusa do trigger (`42501`/`append-only`), sem abortar a transação de teste.

---

## 9. Verificação de resíduos

Após a execução no Local (incluindo as três falhas, cujas fixtures são revertidas):

```
condominios_sinteticos = 0
perfis_sinteticos = 0
promocao_execucoes = 0
processamento_decisoes = 0
staging_lancamentos = 0
auditoria_log = 0
```

Nenhum resíduo artificial. O cenário 19 continua commitando a fixture apenas
para as duas sessões independentes e a remove em `finally`, sem deixar escrita
da RPC.

No DEV não houve execução nesta rodada; a verificação da B2.0 permanece: 0
condomínios/perfis sintéticos, 0 execuções/decisões e 5 linhas de staging
pré-existentes de 27/11/2026.

---

## 10. Integridade da RPC e estado do Git

- `md5(pg_get_functiondef)` no Local, **antes**: `3856feb94d2eda8b5e0f1f154967407e`.
- `md5(pg_get_functiondef)` no Local, **depois** da migration `20261130000800`:
  `d6375cdf8062776ecc8b1802a1dc5559`.
- `md5(pg_get_functiondef)` no DEV, **depois** da migration: 
  `d6375cdf8062776ecc8b1802a1dc5559` (idêntico ao Local).
- A migration `20261130000700` **não foi editada** (checksum preservado). A
  correção está em migration nova, `create or replace function` com o mesmo
  corpo, assinatura, retorno, segurança e regras.
- Nenhuma tabela, view, trigger ou política RLS foi alterada.
- Nenhum `supabase db reset`.
- Git: branch `main`, HEAD `3e3b5fe3862e26ede01184bf4c83f1a8e54623c2`; nenhum
  commit, push, merge ou deploy. O arquivo de testes, a migration nova, o
  executor e os relatórios estão alterados/não versionados no working tree.
- PROD `aejuoiwxzzsxmhhizwau` **não acessado**.
- Documentos reais de outubro/2026 **não processados**; nenhuma importação real,
  nenhum staging real, nenhuma aprovação/rejeição real, nenhuma compilação.

### 10.1 Achado fora do escopo — funções de sondagem no Local

A bateria pgTAP `05_drift_grants.test.sql` acusa `PUBLIC` executando funções
`fn_promover_probe_a/b/g/j/k/l/m/n/q` e `fn_t1..t7`. Essas funções **não existem
no repositório** (nenhuma referência em `supabase/`, `scripts/` ou
`dados_trabalho/`); são resíduos de sondagens ad-hoc da sessão B2, anteriores a
esta rodada. A ACL da função principal está correta:

```
public_executa_funcao_principal = false
anon_executa = false
auth_executa = true
```

A bateria completa já falhava antes desta etapa por outros motivos
pré-existentes (arquivos de teste modificados no working tree e estado de dados
do Local). Nenhuma dessas funções foi criada pela B2.1. A limpeza não foi feita
sem autorização; fica registrada como pendência de higiene do Local.

---

## 11. Defeitos e lacunas da RPC identificados

O usuário autorizou **apenas** a correção mínima do cast (item 11.1). Os demais
achados abaixo ficam registrados para autorização específica e **não** foram
mascarados nos testes.

### 11.1 Bloqueador — gravação de decisão com cast `text → uuid` — **CORRIGIDO**

No `insert into public.processamento_decisoes` (migration
`20261130000700_fn_promover_processamento_staging.sql`, linhas 663–671), as
variáveis `v_c_rubrica` e `v_c_fundo` são `text` e eram inseridas diretamente em
colunas `uuid`. O PostgreSQL não faz cast implícito `text → uuid`; o `INSERT`
falhava no planejamento, mesmo quando o valor era `NULL`.

Efeito antes da correção: **toda decisão válida** (`confirmar`, `selecionar`,
`rejeitar`, `manter_pendente`, `esclarecer`) provocava exceção, o bloco protegido
era revertido e a RPC devolvia `status='erro'`. Os cenários 02, 06 e 21 ficavam
bloqueados.

**Correção aplicada** na migration
`20261130000800_fix_promocao_decisoes_cast.sql`:

```sql
v_c_codigo, nullif(v_c_rubrica, '')::uuid, nullif(v_c_fundo, '')::uuid,
```

no `values` do `insert` de `processamento_decisoes`. Nenhuma mudança de
assinatura, retorno, segurança ou regra de negócio. A migration anterior
permanece intacta. Resultado: os 24 cenários passam no Local.

### 11.2 Campos da decisão ignorados

`v_decisao_codigo`, `v_decisao_fundo`, `v_decisao_rubrica` e
`v_decisao_justificativa` são declarados, mas **nunca atribuídos** a partir de
`v_dec_raw`. A RPC usa sempre a conta/fundo/rubrica do próprio item. A
especificação §5.2 prevê que a decisão possa informar esses campos. Corrigir
exige alteração da RPC.

### 11.3 Decisões fora do fingerprint

O fingerprint (`v_hash_insumos`) cobre processamento, fonte, competência,
documento, tipo, tentativa, resultado e itens, mas **não** `p_decisoes`. Assim,
uma segunda chamada com decisão nova, sem alteração dos itens, encontra o atalho
de idempotência e devolve o resultado anterior sem gravar a decisão. No fluxo
real (promover sem decisão → revisar → reenviar decisões), a decisão nunca é
aplicada. Corrigir exige incluir as decisões no fingerprint (ou invalidar o
atalho quando houver decisões). É um bloqueador funcional para a B3/B4.

### 11.4 `staging_ids` nunca preenchido

`v_staging_ids` é inicializado como `[]` e nunca recebe os IDs inseridos. O
retorno sempre traz `staging_ids=[]`, contrariando o contrato §5.4. Os testes
novos não dependem desse campo; usam consultas ao banco.

### 11.5 Pendências não persistidas

`v_pendente` é montado (linhas 649–659) e **descartado**; não há `insert into
public.pendencias`. A RPC apenas devolve `pendentes_ids`. A especificação
§5.3/§5.5 prevê a criação de pendências. O cenário 12 verifica a resolução do
documento e a não-obstrução, mas não a pendência.

### 11.6 Mapeamento D2 de `ambiguo` não implementado

A especificação B1.1 D2 exige `classificacao_origem='desconhecido'` e
`dados_origem.classificacao_original='ambiguo'`. A RPC grava
`classificacao_origem='inferido'` e não injeta `classificacao_original`. O
cenário 06 verifica o comportamento atual e registra a divergência.

### 11.7 Validações de `p_decisoes` ausentes

A especificação §5.1/§5.3 exige `processamento_invalido` para `p_decisoes` que
não seja objeto e `42501` para chaves de item de outro processamento/condomínio.
A RPC atual ignora chaves desconhecidas e não valida o tipo. O cenário 08
continua passando pela asserção antiga, que aceita a ausência de promoção.

### 11.8 Restrições de desenho do staging

- `staging_posicao_unica` é `(importacao_id, fonte_id, linha_origem,
  numero_ocorrencia)`: um novo processamento que reutilize a mesma linha colide
  com o staging existente da mesma importação.
- `idx_staging_lancamentos_processamento_item_id_unique`: um item já promovido
  não pode gerar uma segunda linha; corrigir o valor do mesmo item sem remover a
  linha antiga falha.

Os testes 14, 17, 18 e 23 usam linhas/processamentos distintos para exercitar o
fluxo suportado. A substituição de versão (correção do mesmo item) não é
implementada pela RPC e deve ser decidida antes da B3.

---

## 12. Classificação e próximo passo

**Classificação: APROVADA.**

Critérios de aceite:

- 24/24 no Local: **sim** (após a correção mínima autorizada).
- 24/24 no DEV: **sim** (95,09 s, 0 falhas, 0 skips).
- Dez cenários com asserções fortalecidas: **10 de 10**.
- RPC: corrigida apenas no cast autorizado, em migration nova; assinatura,
  retorno, segurança e regras preservados.
- MD5 da função: **idêntico** no Local e no DEV
  (`d6375cdf8062776ecc8b1802a1dc5559`).
- Regressão: **81/81 aprovada** no Local.
- Resíduos: **zero** no Local e **zero** no DEV; os cinco stagings do DEV foram
  conferidos como os pré-existentes de 27/11/2026 (seção 13).
- Funções de sondagem pré-existentes no Local: registradas na seção 10.1, sem
  limpeza por falta de autorização.

Os itens 11.2–11.7 continuam como ressalvas para uma B2.2, pois afetam o fluxo
real de decisões e pendências. Nenhum deles foi mascarado nos testes.

**A E6.7.2-B3 não foi iniciada.**

---

## 13. Validação DEV dos cinco stagings preexistentes

Conferência feita com `scripts/e672_b2_1_conferencia_dev.ps1`, que abre a sessão
psycopg2 em modo **somente leitura** (`set_session(readonly=True)`) e termina em
`rollback`. Nenhum registro foi excluído, alterado ou aprovado. Log:
`dados_trabalho/e672_b2/conferencia_staging_dev_b2_1.log`.

### 13.1 Baseline documentado na B2

O relatório B2 registrou: 5 linhas em `staging_lancamentos`, criadas em
27/11/2026 20:15, com `processamento_id` nulo, pertencentes ao condomínio
sintético `aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1`. O relatório não guardou os
UUIDs individuais.

### 13.2 Registros encontrados no DEV

| id | importacao_id | fonte_id | linha | valor | chave_natural (início) | status | criado_em | aprovado_em |
|---|---|---|---|---|---|---|---|---|
| `160d4a65-77ed-49bf-a6e3-738338fc2e49` | `55b663ee-a02b-451f-889a-06ad6d90f43c` | `…0380` | 1 | 100,00 | `f6238650…` | novo | 27/11 20:15:02 | — |
| `c72040e9-b8d0-4b02-87a2-f467d50bb62a` | `650acd03-5cea-4a4d-a426-7c3b467423ad` | `…0420` | 1 | 100,00 | `f6238650…` | aprovado | 27/11 20:15:14 | 27/11 20:15:25 |
| `7632c3ba-d445-4e06-8f70-43c02d7f49f4` | `8eb07154-f079-4a7c-93aa-3ab916415318` | `…0430` | 1 | 100,00 | `9948a101…` | novo | 27/11 20:15:18 | — |
| `a923cadd-95ce-4ffa-8703-52ea42b994d8` | `27783909-bfdb-44e3-a6b7-fffdfaadd92b` | `…0440` | 1 | 60,00 | `dc324940…` | novo | 27/11 20:15:22 | — |
| `f12f9c5d-4d61-4421-ad22-68fbff56231c` | `27783909-bfdb-44e3-a6b7-fffdfaadd92b` | `…0440` | 2 | 40,00 | `4f2f6bd7…` | novo | 27/11 20:15:22 | — |

Todos têm `condominio_id = aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1`,
`processamento_id` e `processamento_item_id` nulos, `classificacao_origem` e
`dados_origem` nulos, `numero_ocorrencia = 1` e competência 2026/10.

### 13.3 Verificações

| Verificação | Resultado |
|---|---|
| `staging_total` | 5 |
| Linhas com `processamento_id` nulo | 5 de 5 |
| Linhas com `condominio_id = aaaaaaaa-…1` | 5 de 5 |
| Linhas criadas em 30/11/2026 | **0** |
| Linhas criadas após 27/11/2026 | **0** |
| Condomínios sintéticos (`COND B2`, `COND B2 B`, `COND ISO`) | 0 |
| Perfis sintéticos (`b2-*@example.invalid`, `b2b@`, `leitor@`, `iso@`) | 0 |
| `promocao_execucoes` | 0 |
| `processamento_decisoes` | 0 |
| `lancamentos` | 4 (igual à B2) |
| `processamento_documentos` | 4 (igual à B2) |
| `processamento_itens` | 1.060 (igual à B2) |
| `pendencias` | 41 (igual à B2) |
| `md5` da função no DEV | `d6375cdf8062776ecc8b1802a1dc5559` (igual ao Local) |
| Ledger `20261130000800` no DEV | 1 |

### 13.4 Conclusão da conferência

Os cinco registros são **inequivocamente os pré-existentes de 27/11/2026**:

- a contagem permanece 5;
- todas as cinco linhas foram criadas na janela 20:15:02–20:15:22 de 27/11;
- nenhuma linha foi criada em 30/11 nem após 27/11;
- todas mantêm `processamento_id` nulo e o mesmo condomínio sintético;
- a linha aprovada tem `aprovado_em` de 27/11/2026 20:15:25, anterior a esta
  rodada, e não foi tocada.

Como o relatório B2 não guardou os UUIDs individuais, a identificação se apoia
no conjunto de invariantes acima (contagem + janela de criação + condomínio +
`processamento_id` nulo + ausência de linhas novas). Os UUIDs individuais ficam
agora registrados para conferências futuras. **Nenhum resíduo sintético da B2.1
permaneceu no DEV.**
