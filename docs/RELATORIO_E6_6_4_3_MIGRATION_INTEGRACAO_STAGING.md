# E6.6.4.3 — Migration e integração processamento → staging

**Data:** 29/11/2026
**Etapa:** aplicação de migration no DEV e no Local, implementação do mapeamento no backend e testes automatizados.
**Classificação: APROVADA COM RESSALVAS.**

---

## 1. Objetivo

Fechar a ponte entre o motor de processamento automático de documentos
(`processamento_documentos` / `processamento_itens`) e a estrutura de staging
(`staging_lancamentos`), com:

- rastreabilidade do documento até a linha de staging;
- preservação da classificação (`reconhecido` / `inferido` / `desconhecido`);
- preservação do JSONB original da extração;
- idempotência que sobreviva a reprocessamento e concorrência;
- isolamento entre condomínios;
- nenhuma conversão automática dos 1.060 itens em lançamentos.

---

## 2. Escopo executado e limites respeitados

| Autorizado | Feito |
|---|---|
| Revisar e aplicar a migration no DEV | Sim (`20261129000300`) |
| Revisar e aplicar a migration no Local | Sim (`20261129000300`) |
| Implementar o mapeamento no backend | Sim (`scripts/importador/integracao_staging.py`) |
| Testes automatizados | Sim (18 testes, `pytest`) |
| Validações de segurança | Sim (drift de grants corrigido) |

| Proibido | Situação |
|---|---|
| Alterar PROD | Não tocado (nenhuma conexão a `aejuoiwxzzsxmhhizwau`) |
| Importar documentos de outubro | Nenhuma importação; nenhum staging gravado |
| Aprovar staging | Nenhuma aprovação; nenhuma chamada a `fn_aprovar_staging` |
| Criar lançamentos financeiros | Zero lançamentos criados |
| Atualizar agregados | Nada executado |
| Deploy de Edge Function | Nenhum deploy |
| Commit / push | Nenhum |

Duas migrations **corretivas** adicionais foram necessárias e são explicadas
nas seções 4 e 5.

---

## 3. Migrations da etapa

### 3.1 `20261129000300_rastreabilidade_processo_staging.sql` (preparada na E6.6.4.2)

Adiciona a `staging_lancamentos`:

- `processamento_id` (FK → `processamento_documentos`, `on delete cascade`);
- `processamento_item_id` (FK → `processamento_itens`);
- `classificacao_origem` (text, CHECK `reconhecido|inferido|desconhecido`);
- `dados_origem` (jsonb);
- índices `idx_staging_lancamentos_processamento_id`,
  `..._processamento_item_id`, `..._classificacao_origem`;
- `idx_staging_lancamentos_processamento_item_id_unique`
  (`UNIQUE (processamento_item_id) WHERE processamento_item_id IS NOT NULL`);
- policies `staging_lancamentos_leitura` (SELECT) e `staging_lancamentos_escrita`
  (INSERT), ambas com `fn_acessa_condominio(condominio_id)`.

Correção feita nesta etapa: o arquivo usava `add column if not exists`, que não
existe no PostgreSQL. Foi reescrito com blocos `DO $$ ... $$` que consultam
`information_schema.columns` — mantendo a idempotência exigida.

### 3.2 `20261129000400_staging_fk_item_set_null.sql` (nova)

**Problema encontrado.** Ao reprocessar um documento, a Edge Function
`processar-documento` executa `delete from processamento_itens where
processamento_id = ...` e reinsere os itens. Com a FK em `on delete cascade`,
esse `delete` apagaria em silêncio todo o staging derivado daquela extração —
inclusive registros já aprovados.

**Correção.** A FK `staging_lancamentos_processamento_item_id_fkey` passa a
`on delete set null`. A FK de `processamento_id` continua `on delete cascade`:
apagar o documento de processamento é uma purga explícita da extração.

Efeito prático: reprocessar preserva o staging e o vínculo é refeito pela
chave natural (seção 7).

### 3.3 `20261129000500_processamento_revoga_select_detalhe.sql` (nova)

Ver seção 5.

---

## 4. Aplicação e paridade DEV × Local

### 4.1 DEV (`hjaknwsxarykuvjftbte`)

Project Ref conferido em `supabase\.temp\project-ref` antes de cada operação.
Aplicadas `20261129000300`, `20261129000400` e `20261129000500`; as duas últimas
registradas no ledger (`supabase_migrations.schema_migrations`).

Estado do ledger do DEV ao final: **68 versões registradas para 68 arquivos**.

### 4.2 Local (`127.0.0.1:54322`)

Aplicadas as mesmas três migrations, verificadas por consulta ao catálogo.

### 4.3 Paridade verificada em `staging_lancamentos`

| Item | DEV | Local |
|---|---|---|
| `processamento_id` | presente | presente |
| `processamento_item_id` | presente | presente |
| `classificacao_origem` | presente | presente |
| `dados_origem` | presente | presente |
| FK `processamento_id` | `on delete cascade` | `on delete cascade` |
| FK `processamento_item_id` | `on delete set null` | `on delete set null` |
| `UNIQUE (processamento_item_id)` parcial | presente | presente |
| CHECK de `classificacao_origem` | presente | presente |
| 4 índices novos | presentes | presentes |
| RLS + FORCE RLS | ativos | ativos |
| policies `leitura` / `escrita` | presentes | presentes |

### 4.4 Ressalva sobre o ledger do Local

O ledger do Local está **10 migrations atrás** do repositório (última registrada:
`20261124000500`), embora parte dos objetos dessas migrations já exista no banco
por aplicações manuais de etapas anteriores. Consequências:

- `supabase db push --local` continua falhando na `20261125000100`
  (`create or replace view` não pode remover colunas de uma view que já está
  com a definição mais nova no Local);
- a bateria pgTAP do Local falha por estado acumulado (seção 8.2).

A correção definitiva é `supabase db reset` (reconstrói o Local a partir das
migrations). **Não foi executado**: é destrutivo para os dados locais
acumulados e não estava autorizado.

---

## 5. Achado de segurança corrigido

O teste de drift de grants (`05_drift_grants.test.sql`) **quebrava o build**:

```
DRIFT DE GRANTS DETECTADO: 3 divergencia(s):
  - public.v_processamento_documentos / authenticated / SELECT (SOBRA o privilegio)
  - public.processamento_documentos    / authenticated / SELECT (SOBRA o privilegio)
  - public.processamento_itens         / authenticated / SELECT (SOBRA o privilegio)
```

Causa: a migration `20261129000100` (E6.6.2) concedeu `select` a `authenticated`
em duas **tabelas de detalhe**. `processamento_itens` guarda a extração linha a
linha, com valores — exatamente o tipo de detalhe que a regra do projeto proíbe
ao `authenticated`.

O front (`front/src/lib/processamento.js`) consulta **somente**
`v_processamento_documentos` (metadados: status, contagens, hash).

Correção (`20261129000500`):

- `revoke all` de `processamento_documentos` e `processamento_itens` para
  `public`, `anon` e `authenticated`;
- mantido `select` na view `v_processamento_documentos` (que filtra o tenant
  por dentro com `fn_acessa_condominio`);
- a view foi incluída na lista permitida (`config_grants_permitidos`) com
  justificativa — conforme a regra de manter a lista de grants sincronizada.

Resultado: DEV e Local passaram a ter **exatamente um** grant nesses objetos —
`authenticated` / `SELECT` / `v_processamento_documentos` — e o drift voltou a
passar (`OK: todas as verificacoes de drift passaram`).

`service_role` continua com acesso total (necessário à Edge Function).

---

## 6. Mapeamento no backend

### 6.1 Arquivos

| Arquivo | Papel |
|---|---|
| `scripts/importador/integracao_staging.py` | biblioteca: planejamento puro + persistência idempotente |
| `scripts/e6643_integrar_staging.py` | CLI: simula por padrão, grava só com `--aplicar` |
| `scripts/importador/tests/test_integracao_staging.py` | 18 testes com fixtures sintéticas |

### 6.2 Camada pura — `planejar()`

Recebe `DocumentoProcessado`, `Competencia`, `importacao_id` e a lista de
`ItemProcessado`. Devolve `PlanoIntegracao` com `promoviveis` e `pendencias`
(cada pendência com motivo de vocabulário fechado).

Decisões por tipo documental:

| `tipo_documento` | Vai para staging? | Motivo |
|---|---|---|
| `extrato` | Sim (reconhecidos e inferidos) | linha de conta corrente |
| `balancete` | Não | composição de saldos, não lançamento |
| `despesas_locais` / `caixa_local` | Não | caixa local, sujeito a fluxo próprio |
| `extrato_aplicacao` (BTG) | Não | aplicação/transferência, não conta corrente |
| desconhecido | Não | `tipo_documental_sem_lancamento` |

Isso atende à exigência de **respeitar a natureza de cada documento** e
**evitar duplicidade entre eles**: balancete, despesas locais e BTG não
disputam espaço com o extrato.

Decisões por classificação:

| Classificação | Destino | Marcação |
|---|---|---|
| `reconhecido` | staging | `classificacao_origem = 'reconhecido'` |
| `inferido` | staging | `classificacao_origem = 'inferido'`, `status = 'novo'`, `mensagem = 'inferido: requer validacao humana antes da aprovacao'` |
| `desconhecido` | pendência | `conta_desconhecida` — nunca promovido |

Campos derivados:

- `competencia_ano` / `competencia_mes` ← `competencias.ano/mes` (nunca do texto
  do documento);
- `tipo_movimento` ← `dados.debito` / `dados.credito` (ou `tipo_movimento` +
  `valor` quando a extração já separa); sem essa informação o item fica
  pendente com `tipo_movimento_indeterminado` (é o caso das linhas de PDF/CSV);
- `linha_origem` ← `processamento_itens.linha_origem` (fallback `ordem`);
- `texto_origem` (NOT NULL) ← descrição, histórico, texto ou JSON da extração;
- `dados_origem` ← cópia profunda do JSONB original + rastreabilidade
  (`processamento_id`, `processamento_item_id`, `hash_documento`,
  `parser_versao`, `classificacao`, `chave_natural_item`, `ordem_item`).

### 6.3 `importacao_id`

`resolver_importacao()` procura uma `importacoes` da mesma `fonte_id` cujo
`iniciada_em` caia no mês da competência; se não houver, cria uma em
`em_andamento`. O schema de `importacoes` não guarda a competência, então a
competência é inferida do mês de início — decisão registrada como ressalva.

`finalizar_importacao()` fecha com `status = 'concluida'` e os contadores.

---

## 7. Idempotência, reprocessamento e concorrência

Três proteções independentes, nenhuma baseada apenas no hash do documento:

1. **Por item de processamento** —
   `UNIQUE (processamento_item_id) WHERE processamento_item_id IS NOT NULL`.
   Um item não pode gerar dois registros de staging.
2. **Por fato contábil** — `chave_natural = sha256(tupla_semantica + '#' +
   numero_ocorrencia)`, com a tupla definida no `AGENTS.md` (competência, conta,
   data, documento, tipo, valor, histórico normalizado). `numero_ocorrencia`
   distingue linhas idênticas dentro do mesmo documento (1, 2, 3...), então
   duplicatas reais são **inseridas e marcadas**, não descartadas em silêncio.
   A `UNIQUE (importacao_id, chave_natural)` já existente fecha o cerco.
3. **Reprocessamento** — com a FK em `on delete set null`, apagar os itens não
   apaga o staging. A regravação encontra a mesma `chave_natural` e **religa** o
   `processamento_item_id` ao item novo (`resumo.religados`), em vez de duplicar.

Fluxo de gravação (`gravar_plano`):

1. `select ... where processamento_item_id = ...` → se existe, `ignorados += 1`;
2. `insert ... on conflict (processamento_item_id) where ... do nothing`;
3. se a `UNIQUE (importacao_id, chave_natural)` disparar (`23505`), volta ao
   savepoint e faz `update ... set processamento_item_id = ... where
   processamento_item_id is null` → `religados += 1`;
4. se nada casar, `conflitos += 1` (nunca silencioso).

Concorrência: duas transações inserindo o mesmo item são serializadas pelo
índice único parcial — a segunda espera a primeira e termina em `do nothing`.
Testado com `statement_timeout` (seção 8.1, teste 7).

Isolamento: `condominio_id` do staging vem **sempre do documento**, nunca do
item; `planejar()` levanta `ErroTenant` se algum item — ou a competência — for
de outro condomínio, e nesse caso nada é gravado.

---

## 8. Testes

### 8.1 `pytest` — 18 testes, todos passando

```
python -m pytest scripts/importador/tests/test_integracao_staging.py -q
..................                                                       [100%]
18 passed
```

Suíte completa do importador (sem regressão):

```
python -m pytest scripts/importador/tests -q
66 passed
```

Cobertura dos 12 comportamentos exigidos:

| # | Comportamento | Teste |
|---|---|---|
| 1 | Rastreabilidade documento → processamento → item → staging | `test_rastreabilidade_liga_documento_item_e_staging` |
| 2 | Competência vinda de `competencias` | `test_competencia_vem_da_tabela_competencias` |
| 3 | Tipo de movimento por débito/crédito | `test_tipo_movimento_vem_do_debito_e_do_credito` |
| 4 | JSONB original preservado | `test_dados_origem_preserva_json_original` |
| 5 | Idempotência | `test_idempotencia_nao_duplica_registro` |
| 6 | Reprocessamento | `test_reprocessamento_preserva_staging_e_refaz_vinculo` |
| 7 | Concorrência | `test_concorrencia_serializa_pelo_indice_unico` |
| 8 | Isolamento multitenant | `test_isolamento_recusa_item_de_outro_condominio` |
| 9 | Histórico (normalizado na tupla, preservado no registro) | `test_historico_normalizado_na_tupla_e_preservado_no_registro` |
| 10 | Separação documental | `test_separacao_documental_nao_promove_outras_naturezas` (4 tipos) |
| 11 | Desconhecidos | `test_desconhecido_fica_pendente_sem_promocao` |
| 12 | Inferidos | `test_inferido_e_promovido_com_marcacao_explicita` |

Testes complementares: competência ausente, importação ausente, PDF sem
movimento determinável e fechamento da importação.

Os testes de banco criam um condomínio sintético no Local e **desfazem a
transação no final**. Verificado após a execução: `condominios` sintéticos = 0,
`staging_lancamentos` = 0, `lancamentos` inalterado.

Nenhum documento real de outubro foi usado.

### 8.2 pgTAP (`supabase test db`) — estado do Local

O drift de grants, que **quebrava o build**, passou a passar. Permanecem
falhas **pré-existentes**, sem relação com staging ou processamento:

| Arquivo | Causa |
|---|---|
| `01_leitor_tabela_detalhe` (1) | estado acumulado do Local |
| `02_granularidade_limiar` (5) | estado acumulado |
| `04_papeis_importador_anexos` (3) | estado acumulado |
| `06_matriz_views` (22) | objetos das migrations 20261125–20261128 ausentes no Local |
| `07_matriz_funcoes` (14) | idem |
| `08_cobertura_funcoes` | idem |
| `10_integridade_tenant` (2) | 781 lançamentos acumulados × 17 esperados pela fixture |
| `12`, `16`, `19`, `26`, `30` | estado acumulado |
| `21`, `22` | objetos ausentes no Local |

Diagnóstico: o Local tem **778 lançamentos** de etapas anteriores e um ledger
10 migrations atrás. A suíte assume base limpa. `03_isolamento_condominios`
passa integralmente.

Recomendação: `supabase db reset` + `supabase test db` quando houver
autorização. É destrutivo para os dados locais; por isso não foi feito aqui.

---

## 9. Estado dos ambientes ao final

| Ambiente | Migrations | `staging_lancamentos` | `lancamentos` | Staging de outubro |
|---|---|---|---|---|
| DEV | 68/68 no ledger | 5 (histórico) | inalterado | nenhum |
| Local | 3 aplicadas, ledger atrás | 0 | 778 (histórico) | nenhum |
| PROD | intocado | — | — | — |

Nenhum registro novo de staging foi gravado no DEV. Nenhum lançamento foi
criado em nenhum ambiente.

---

## 10. Pendências e riscos

1. **Ledger do Local** — 10 migrations atrás; `db push --local` continua
   falhando. Resolver com `supabase db reset` (autorização pendente).
2. **pgTAP no Local** — falhas pré-existentes por estado acumulado; só faz
   sentido reavaliar após o reset.
3. **Competência em `importacoes`** — o schema não guarda competência; a
   inferência usa o mês de `iniciada_em`. Se houver mais de uma importação da
   mesma fonte no mês, a mais recente é reutilizada. Aceitável para o volume
   atual; revisar se o fluxo crescer.
4. **`tipo_movimento` em PDF/CSV** — a extração não separa débito de crédito;
   esses itens ficam pendentes por decisão, não por falha. Ampliar o parser é
   trabalho de outra etapa.
5. **`fundo_sugerido_id`** — `lancamentos.fundo_id` é NOT NULL; staging com
   fundo nulo não pode ser aprovado. A aprovação (e a exigência de fundo) é da
   etapa seguinte.
6. **Front** — ainda não exibe `classificacao_origem`, `dados_origem` nem o
   motivo da pendência. Ajuste de UI fora do escopo desta etapa.
7. **`numero_ocorrencia`** — calculado pela ordem dos itens do documento.
   Depende de o parser produzir ordem estável (hoje produz).

---

## 11. Critérios de conclusão

| Critério | Status |
|---|---|
| Migration aplicada no DEV | ✅ |
| Migration aplicada no Local | ✅ (estrutural; ledger com ressalva) |
| `processamento_id`/`processamento_item_id` do mesmo documento e condomínio | ✅ garantido no mapeamento + FK |
| Nenhuma associação cruzada entre condomínios | ✅ `ErroTenant` + `condominio_id` do documento |
| Reconhecidos promovidos após validação estrutural | ✅ |
| Inferidos com marcação explícita | ✅ |
| Desconhecidos permanecem pendência | ✅ |
| Natureza documental respeitada | ✅ só `extrato` promove |
| Idempotência além do hash do documento | ✅ item + tupla + ocorrência |
| Reprocessamento não destrói staging | ✅ FK `set null` + religação |
| Concorrência tratada | ✅ índice único parcial + teste |
| Testes com fixtures artificiais | ✅ 18 testes, nenhum documento real |
| Nenhum lançamento criado | ✅ |
| Nenhum staging aprovado | ✅ |
| PROD intocado | ✅ |
| Sem commit / push / deploy | ✅ |
| Drift de grants corrigido | ✅ |

---

## 12. Classificação final

**APROVADA COM RESSALVAS.**

A rastreabilidade, o mapeamento e as garantias de idempotência estão
implementados e testados. O achado de segurança dos grants de detalhe foi
corrigido e o drift voltou a passar. As ressalvas são de ambiente e de escopo
seguinte, não de correção:

1. o ledger do Local está atrás e a suíte pgTAP local só será confiável após
   `supabase db reset` (autorização pendente);
2. a competência de `importacoes` é inferida do mês de início;
3. itens de PDF/CSV sem movimento determinável permanecem pendentes;
4. a aprovação do staging (e a exigência de fundo) é da próxima etapa.

**PARE — aguardando autorização para a próxima etapa.**
