# E6.7.2-B2.3 — Implementação das correções da RPC de promoção

**Data:** 01/12/2026
**Etapa:** E6.7.2-B2.3 — correções A, B, C, D, E e F diagnosticadas na B2.2
**Ambientes:** Supabase Local e DEV `hjaknwsxarykuvjftbte` (`anperez_testes`)
**PROD `aejuoiwxzzsxmhhizwau`:** não acessado
**Outubro/2026:** não processado

---

## 1. Objetivo e escopo

Corrigir as seis ressalvas registradas no diagnóstico B2.2 sobre
`public.fn_promover_processamento_staging(uuid, jsonb)`, preservando o
contrato existente (assinatura, seis status, equação de contagens, segurança e
isolamento por condomínio).

| Correção | Ressalva B2.2 | Severidade |
|---|---|---|
| F | validação de `p_decisoes` | ALTO |
| A | decisões fora do fingerprint | ALTO |
| C | pendências não persistidas | ALTO |
| B | `staging_ids`/`pendencias_ids` vazios | MÉDIO |
| D | campos da decisão ignorados | MÉDIO |
| E | regra D2 de `ambiguo` | MÉDIO |

Ordem de implementação: **F → A → C → B → D → E**.

Fora de escopo, respeitado: B3/B4, Edge Functions, importador, front,
aprovação/compilação reais, `supabase db reset`, remoção de registros
preexistentes, backfill por inferência, commit/push/merge/deploy.

---

## 2. Arquivos alterados e criados

| Arquivo | Natureza |
|---|---|
| `supabase/migrations/20261201000050_b2_3_pendencias_vinculo_processamento.sql` | nova migration aditiva |
| `supabase/migrations/20261201000100_b2_3_correcoes_promocao.sql` | nova migration da RPC |
| `scripts/importador/tests/test_b2_promocao_staging.py` | cenários 06/07/08 ajustados + 25–40 novos |
| `scripts/e672_b2_3_dev.ps1` | executor seguro do DEV |
| `docs/RELATORIO_E6_7_2_B2_3_IMPLEMENTACAO_CORRECOES.md` | este relatório |
| `docs/diario-de-bordo/2026-11-30.md` | seção B2.3 acrescentada |

As migrations `20261130000700_fn_promover_processamento_staging.sql` e
`20261130000800_fix_promocao_decisoes_cast.sql` **não foram editadas**.

---

## 3. Migration 20261201000050 — vínculo de pendências

A tabela `public.pendencias` só possuía `staging_referencia text`, insuficiente
para recuperar a fila por processamento e deduplicar reexecuções. A migration
acrescenta, sem backfill e sem remover legado:

- `processamento_id uuid` — processamento que originou a pendência;
- `processamento_item_id uuid` — item de origem;
- `motivo text` — motivo técnico curto (`sem_fundo`, `dados_insuficientes`,
  `decisao_manter_pendente`, `sem_decisao` etc.).

Chaves estrangeiras compostas (tenant sempre na chave):

```
(processamento_id, condominio_id) → processamento_documentos(id, condominio_id)
    ON DELETE CASCADE
(processamento_item_id, condominio_id) → processamento_itens(id, condominio_id)
    ON DELETE SET NULL (processamento_item_id)
```

O `SET NULL` incide apenas sobre a coluna do item: o reprocessamento apaga e
recria itens, e a pendência histórica precisa sobreviver perdendo somente o
vínculo direto. Exige PostgreSQL 15+ (`ON DELETE SET NULL (coluna)`).

Índices: `ix_pendencias_processamento`, `ix_pendencias_processamento_item` e
`ix_pendencias_item_aberta` (parcial, `status in ('aberta','em_analise')`, como
defesa adicional da deduplicação; a RPC também serializa por
`pg_advisory_xact_lock`).

Nenhuma policy, grant ou dado foi alterado. A tabela continua sem `SELECT`
direto para `authenticated`; a leitura segue por `public.v_pendencias`, que já
filtra o tenant explicitamente.

---

## 4. Correção F — validação estrita de `p_decisoes`

Executada **antes de qualquer promoção**, portanto sem promoção parcial:

- `NULL` e o `JSON null` são equivalentes a `{}`;
- tipo raiz diferente de objeto (`array`, string, número, booleano) →
  `processamento_invalido`, sem escrever nada;
- chave que não seja UUID, ou que não pertença ao **mesmo**
  processamento/condomínio → exceção `42501`;
- item deve ser string ou objeto; string restrita a
  `confirmar | selecionar | manter_pendente | rejeitar | esclarecer`;
- objeto aceita apenas `v`, `decisao`, `codigo_conta`, `fundo_id`,
  `rubrica_id`, `justificativa`, `decidido_por`, `decidido_em`; campo
  desconhecido → `processamento_invalido`;
- tipos validados (`v` numérico; `codigo_conta`, `justificativa`,
  `decidido_por`, `decidido_em` string ou null; UUIDs válidos);
- `codigo_conta` deve existir em `contas_origem` do condomínio;
- `fundo_id`/`rubrica_id` de outro condomínio → `42501`;
- versão desconhecida (`v <> 1`) **não** aborta a chamada: a decisão é ignorada
  e registrada em `avisos` (`versao_decisao_nao_suportada`), conforme o
  contrato §5.2.

A validação distingue três desfechos: entrada inválida
(`processamento_invalido`), autorização/vínculo (`42501`) e falha operacional
(`status = 'erro'`, com rollback do bloco protegido).

---

## 5. Correção A — decisões no fingerprint

`v_decisoes_canonicas` monta, por item, exatamente
`{v, decisao, codigo_conta, fundo_id, rubrica_id, justificativa}` com as chaves
ordenadas, e entra no `v_hash_insumos` como a chave `decisoes`.

Consequências verificadas:

- mudar decisão, conta, fundo, rubrica ou justificativa muda o fingerprint e
  cria nova execução; a decisão **não** é descartada pelo atalho de
  idempotência;
- a ordem das propriedades no JSON não altera o hash;
- `decidido_por`/`decidido_em` são metadados informativos e ficam fora do hash;
- a mesma entrada preserva a idempotência (mesma execução, mesmos IDs);
- o retorno idempotente reconstrói **todas** as contagens persistidas
  (`reconhecidos`, `inferidos`, `desconhecidos`, `ambiguos`, `duplicados`,
  `religados`, `erros_item`, `staging_ids`, `pendentes_ids`,
  `pendencias_ids`), com a mesma regra de status do caminho não idempotente.

---

## 6. Correção C — persistência das pendências

Quando o item fica pendente, a RPC grava em `public.pendencias` na **mesma
transação lógica** do staging:

- `tipo`: `classificacao` ou `classificacao_sugerida` (para
  `dados_insuficientes`);
- `origem = 'importacao'`, `gravidade = 'alta' | 'media'`, `status = 'aberta'`;
- `fonte_id`, `competencia_id`, `importacao_id`, `processamento_id`,
  `processamento_item_id`, `motivo`, `criada_por`.

Deduplicação por `condominio_id + processamento_item_id + status aberto/
em_analise`: reexecuções e mudanças de decisão não duplicam a fila nem apagam
histórico. O ID é devolvido em `pendencias_ids` (distinto de `pendentes_ids`,
que continua sendo a lista de **itens** pendentes).

Se o bloco protegido falhar, o `EXCEPTION` reverte staging, decisões e
pendências em conjunto (cenário 33).

---

## 7. Correção B — identificadores efetivamente criados

- o `INSERT` de staging usa `RETURNING id`; `staging_ids` recebe o ID criado;
- em conflito, o ID da linha preexistente também é devolvido, mas a linha é
  contada em `ja_existentes`, nunca em `promovidos`;
- `duplicados` e `religados` continuam subconjuntos de `ja_existentes`;
- `pendencias_ids` recebe apenas IDs de pendências do processamento;
- a reexecução idempotente devolve os IDs originais gravados em
  `promocao_execucoes.contagens`.

---

## 8. Correção D — campos da decisão aplicados

`codigo_conta`, `fundo_id`, `rubrica_id` e `justificativa` são lidos da decisão
e aplicados:

- ao **staging** promovido (conta, fundo e rubrica efetivos; decisão humana tem
  precedência sobre os valores do item);
- ao **histórico** `processamento_decisoes` (`codigo_conta`, `fundo_id`,
  `rubrica_id`, `justificativa`), que é append-only.

O item do processamento (`processamento_itens`) não é reescrito: a origem
permanece intacta. A `chave_natural` continua derivada do código do **item**,
para que a identidade do fato de origem permaneça estável entre repromoções;
duas decisões que mudem a conta de um item já promovido continuam limitadas
pela unicidade de `staging_lancamentos.processamento_item_id` (limitação
preexistente, registrada no cenário 17 e aqui mantida).

---

## 9. Correção E — regra D2 para `ambiguo`

Item `ambiguo` promovido por decisão entra no staging com:

- `classificacao_origem = 'desconhecido'` (nunca `'reconhecido'`);
- `dados_origem.classificacao_original = 'ambiguo'`;
- `dados_origem.confianca_original` e `dados_origem.decisao_aplicada`.

O CHECK de `classificacao_origem` não foi ampliado, nenhuma conta/fundo/rubrica
foi inventada e o item de origem continua `ambiguo` em `processamento_itens`.

---

## 10. Contrato preservado

- assinatura `fn_promover_processamento_staging(uuid, jsonb)` e
  `default '{}'::jsonb`;
- seis status: `sucesso`, `sucesso_com_pendencias`, `sem_itens_promoviveis`,
  `processamento_invalido`, `nao_autorizado`, `erro`;
- equação de contagens
  `analisados = promovidos + pendentes + rejeitados + ja_existentes + erros_item`
  e `analisados = reconhecidos + inferidos + desconhecidos + ambiguos`;
- `SECURITY DEFINER`, owner `app_owner`, `search_path = public, extensions,
  pg_temp`;
- revoke triplo (`public`, `anon`, `authenticated`) + `grant execute` apenas
  para `authenticated`;
- papéis por condomínio: síndico e auditor promovem; somente auditor
  aprova/rejeita; conselho e leitor não promovem;
- RLS + FORCE em `pendencias`, FKs compostas, triggers append-only
  (`trg_decisoes_append_only`, `trg_promocao_execucoes_append_only`);
- serialização por `pg_advisory_xact_lock(hashtextextended(processamento_id))`.

---

## 11. Testes implementados

`scripts/importador/tests/test_b2_promocao_staging.py` passou a cobrir:

| Cenário | Foco |
|---|---|
| 01–05 | classificação e promoção (regressão) |
| 06 | D2: `ambiguo` → `desconhecido`, origem preservada |
| 07 | decisão fora do domínio → `processamento_invalido`, sem staging |
| 08 | item de outro processamento → `42501` com savepoint |
| 09–10 | autorização por papel e entre condomínios |
| 11–13 | competência, documento ambíguo, tipos auxiliares |
| 14–17 | duplicidade, idempotência, religação, fingerprint |
| 18–19 | rollback integral e concorrência entre sessões |
| 20–24 | contagens/status, append-only, histórico, multitenancy |
| 25 | tipo raiz inválido de `p_decisoes` (4 parametrizações) |
| 25b | `NULL` ≡ `JSON null` ≡ `{}` |
| 26 | campo desconhecido rejeitado |
| 27 | versão não suportada ignorada com aviso |
| 28 | decisão nova muda fingerprint e é registrada |
| 29 | `staging_ids` criados e reaproveitados |
| 30 | pendência persistida, deduplicada e preservada |
| 31 | campos da decisão no staging e no histórico |
| 32 | fundo de outro condomínio → `42501` |
| 33 | rollback conjunto de pendências e decisões |
| 34 | contagens idempotentes completas |
| 35 | ordem de propriedades e metadados fora do fingerprint |
| 36 | `ambiguo` + `selecionar` não vira reconhecido |
| 37 | pendência sobrevive ao reprocessamento (`SET NULL`) |
| 38 | isolamento por RLS via `v_pendencias` e ausência de grant direto |
| 39 | `decidido_por` da decisão não sobrescreve a sessão |
| 40 | tipos inválidos (`justificativa`, `codigo_conta`, `decidido_em`, `fundo_id`) |

Os cenários são sintéticos, rodam em transação revertida e não usam documento
real de outubro/2026. O cenário 19 é o único que commita a fixture e a remove
ao final; a checagem de resíduos é feita antes/depois.

---

## 12. Resultados — Supabase Local

- Migration `20261201000050`: aplicada; colunas, FKs (`CASCADE`/`SET NULL`),
  índices e comentários conferidos.
- Migration `20261201000100`: aplicada; `CREATE FUNCTION` + grants.
- Reaplicação das duas migrations: idempotente (`EXIT=0`).
- Ledger: `20261201000050` e `20261201000100` registrados.
- `SECURITY DEFINER = true`, owner `app_owner`,
  `search_path = public, extensions, pg_temp`.
- `anon` sem EXECUTE; `authenticated` com EXECUTE. `service_role` aparece na
  ACL por *default privileges* do ambiente, exatamente como em
  `fn_compilar_competencia` (pré-existente, não introduzido nesta etapa).
- `pendencias`: RLS + FORCE, FKs validadas, três índices, triggers append-only
  habilitados.
- `md5(pg_get_functiondef)` = `1b651db4a35153da044eefd26bcadcc7`.
- Bateria B2: **47 passed**, 0 falhas, 0 skips.
- Regressão completa de `scripts/importador/tests`: **192 passed**, 0 falhas.
- Resíduos: `staging_lancamentos`, `processamento_decisoes` e
  `promocao_execucoes` em 0; nenhum condomínio/perfil/perfil `b2-*` criado
  permaneceu. (Existe um `perfis` `b2@example.invalid` de 30/11/2026, anterior
  a esta etapa, mantido por não haver autorização para removê-lo.)

---

## 13. Resultados — DEV `hjaknwsxarykuvjftbte`

Execução pelo runner seguro `scripts/e672_b2_3_dev.ps1` (Project Ref
confirmado, senha via `Read-Host -AsSecureString`, nunca gravada).

- Migrations `20261201000050` e `20261201000100`: aplicadas na ordem; ledger
  com as duas versões (`LEDGER 2`).
- Conferências idênticas ao Local:
  - `FUNCAO secdef=True owner=app_owner config=['search_path=public, extensions, pg_temp']`;
  - `EXEC_anon False`, `EXEC_authenticated True`;
  - `RLS_PENDENCIAS (True, True)`;
  - colunas `motivo`, `processamento_id`, `processamento_item_id`;
  - FKs `pendencias_item_condominio_fkey` (SET NULL) e
    `pendencias_processamento_condominio_fkey` (CASCADE), ambas validadas;
  - índices `ix_pendencias_item_aberta`, `ix_pendencias_processamento` e
    `ix_pendencias_processamento_item`;
  - triggers `trg_decisoes_append_only` e
    `trg_promocao_execucoes_append_only`.
- `md5(pg_get_functiondef)` = `1b651db4a35153da044eefd26bcadcc7`, **idêntico ao
  Local** (o runner aborta em divergência).
- Bateria B2: **47 passed em 181,64 s**, 0 falhas, 0 skips.
- Resíduos medidos antes/depois: `staging` 5 → 5, `decisoes` 0 → 0,
  `execucoes` 0 → 0, condomínios 0, perfis 0. Os cinco stagings de 27/11/2026
  permaneceram intocados.
- `pendencias` não entrou nos contadores antes/depois do runner; a ausência de
  resíduo é garantida pelo desenho da bateria (toda fixture é revertida no
  `finally`) e pela limpeza do único cenário que commita (19), que apaga
  `pendencias` do condomínio sintético antes de remover a fixture. No Local o
  mesmo critério foi conferido explicitamente: `pendencias` vinculadas = 0.
- Log: `dados_trabalho/e672_b2/b2_3_dev.log`.

**Conferência Local × DEV:** mesma definição de função (md5), mesma ACL,
mesmo owner, mesmo `search_path`, mesma estrutura de `pendencias` e mesma
bateria 47/47. Nenhuma divergência.

> **Observação operacional:** na primeira execução o runner parou após aplicar
> as migrations porque o trecho de conferência não reimprimia `MD5_FUNCAO`
> (a linha existia apenas na etapa de aplicação). O defeito era do runner, não
> da migration; corrigido em `scripts/e672_b2_3_dev.ps1` e reexecutado com
> sucesso. Na primeira execução, nada além das duas migrations e do ledger foi
> alterado no DEV.

---

## 14. Riscos, limitações e ressalvas

1. **Conta alterada após promoção.** A unicidade de
   `staging_lancamentos.processamento_item_id` impede uma segunda linha para o
   mesmo item. Como a `chave_natural` é derivada do código do **item**, uma
   nova decisão que mude a conta de um item já promovido cai em
   `ja_existentes`: a decisão fica registrada no histórico append-only, mas o
   staging mantém a conta anterior. Corrigir exige decisão de produto
   (versionar staging ou atualizar a linha ainda não aprovada) e fica para
   etapa posterior.
2. **Motivo de pendência reaproveitada.** A deduplicação mantém uma única
   pendência aberta por item. Se o motivo mudar entre execuções (por exemplo,
   `sem_decisao` → `decisao_manter_pendente`), a pendência existente é
   reaproveitada sem reescrever `motivo`/`descricao`, preservando o registro
   original. A transição de status continua sendo ação humana explícita
   (`fn_transicionar_pendencia`).
3. **Deduplicação de pendências concorrente.** Protegida pelo advisory lock por
   processamento e pelo índice parcial; o cenário 19 cobre a serialização da
   RPC, mas não um teste com dois commits reais de pendência (as transações de
   teste são revertidas).
4. **`service_role` na ACL.** Herdado dos *default privileges* do ambiente para
   funções novas; não é concedido pela migration e ocorre igualmente em funções
   anteriores.
5. **`pendencias` sem grant direto.** É o desenho vigente: leitura por
   `v_pendencias`, escrita pela RPC `SECURITY DEFINER`.
6. **Resíduo local anterior.** `perfis` `b2@example.invalid` de 30/11/2026 não
   foi removido por falta de autorização.
7. **`supabase test db` completo.** Continua falhando por problemas
   pré-existentes (funções de sondagem locais fora do Git), alheios a esta
   etapa; a validação usou a bateria pytest específica e as conferências SQL.
---

## 15. Estado final

- **Classificação: APROVADA.** Local 47/47 e DEV 47/47, md5 idêntico
  (`1b651db4a35153da044eefd26bcadcc7`), segurança e estrutura conferidas nos
  dois ambientes, resíduos zero no Local (incluindo pendências vinculadas) e
  sem variação no DEV nas tabelas medidas.
- PROD `aejuoiwxzzsxmhhizwau`: **intocado**.
- Outubro/2026: **não processado**; nenhuma importação, staging, aprovação ou
  compilação real executada.
- B3/B4: **não iniciadas**.
- Git: nada commitado, pushado ou deployado; branch `main`, HEAD
  `3e3b5fe3862e26ede01184bf4c83f1a8e54623c2`.
- Migrations antigas preservadas; nenhuma exclusão de registro preexistente.
- `evidencia_indicador_competencia`: **não criada**.

**PARE.**
