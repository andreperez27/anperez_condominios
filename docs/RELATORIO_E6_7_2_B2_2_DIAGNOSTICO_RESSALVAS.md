# RELATÓRIO E6.7.2-B2.2 — Diagnóstico técnico das ressalvas da RPC de promoção

**Data:** 30/11/2026
**Etapa:** E6.7.2-B2.2 — diagnóstico exclusivamente de leitura (sem escrita, sem migration, sem alteração de código/testes, sem PROD, sem documentos reais).
**Objeto:** as seis ressalvas registradas na seção 11 do
`docs/RELATORIO_E6_7_2_B2_1_FORTALECIMENTO_TESTES.md` (itens 11.2–11.7).
**Referências:** `docs/ESPECIFICACAO_TECNICA_E6_7_2_B1_3_PROMOCAO_STAGING.md`,
`docs/ADENDO_E6_7_2_B1_1_DECISOES_PROMOCAO_STAGING.md`,
`supabase/migrations/20261130000700_fn_promover_processamento_staging.sql`,
`supabase/migrations/20261130000800_fix_promocao_decisoes_cast.sql`,
`supabase/migrations/20261130000600_b1_rastreabilidade_estrutural.sql`,
`scripts/importador/tests/test_b2_promocao_staging.py`.
**Classificação:** **DIAGNÓSTICO CONCLUÍDO — NENHUM BANCO OU DADO ALTERADO.**

---

## 1. Resumo executivo

A RPC `fn_promover_processamento_staging` funciona e está validada (Local e DEV
24/24, MD5 idêntico `d6375cdf8062776ecc8b1802a1dc5559`), mas seis
limitações registradas não foram corrigidas. Este relatório as diagnostica e
proposta arquitetura mínima de correção, **sem executá-la**.

| Ressalva | Classificação | Indispensável antes da B3 |
|---|---|---|
| B2.2-A Decisões fora do fingerprint | **ALTO** | sim |
| B2.2-B `staging_ids` sempre vazio | MÉDIO | não (mas antes da B4) |
| B2.2-C Pendências não persistidas | **ALTO** | sim |
| B2.2-D Campos da decisão ignorados | MÉDIO | não (mas antes da B4) |
| B2.2-E Regra D2 de `ambiguo` não implementada | MÉDIO | não |
| B2.2-F Validação de `p_decisoes` ausente | **ALTO** | sim |

Recomendação: implementar B2.2 (pelo menos A, C e F) **antes** de B3/B4. A, C e
F são indispensáveis; B, D e E podem ser adiados para a B4, mas D e E afetam a
rastreabilidade que a interface precisa.

---

## 2. Diagnóstico das seis ressalvas

### B2.2-A — Decisões fora do fingerprint

| Campo | Descrição |
|---|---|
| Situação atual | `v_hash_insumos` cobre processamento, fonte, competência, documento, tipo, tentativa, resultado e itens (linhas 296–337 da migration 00700). `p_decisoes` **não** entra. A idempotência (linhas 345–352) busca `promocao_execucoes` com `fingerprint = v_fingerprint`. |
| Problema | Uma segunda chamada com decisão nova, sem alteração dos itens, encontra a execução concluída com o mesmo fingerprint e devolve o resultado anterior sem gravar a decisão. No fluxo real (promover sem decisão → revisar → reenviar decisões) a decisão nunca é aplicada. |
| Impacto | Classificação/promoção desatualizada; decisões humanas descartadas silenciosamente; contagens do atalho são parciais (reconhecidos/inferidos/desconhecidos/ambiguos, duplicados, religados e erros_item ficam zerados no retorno idempotente). |
| Risco | ALTO |
| Correção proposta | Incluir `p_decisoes` (normalizado e ordenado por chave de item) no JSON canônico do fingerprint. Alternativa: invalidar o atalho quando `p_decisoes` não for vazio. Preferir a primeira, para preservar idempotência real quando a decisão não muda. |
| Testes necessários | Reprocessar o mesmo item com decisão diferente e exigir nova execução, nova linha ou decisão aplicada; reprocessar com a mesma decisão e exigir idempotência. |
| Dependências | B3/B4 (decisões chegam do front). |

### B2.2-B — `staging_ids` sempre vazio

| Campo | Descrição |
|---|---|
| Situação atual | `v_staging_ids` é inicializado em `'[]'::jsonb` (linha 78) e **nunca** recebe os IDs inseridos. O `insert into staging_lancamentos` (linhas 601–622) não usa `RETURNING`. O retorno (linhas 762, 798) sempre traz `staging_ids=[]`. O atalho idempotente (linhas 365) lê de `contagens->>'staging_ids'`, que também é `[]`. |
| Problema | O contrato §5.4 exige `staging_ids` com os identificadores criados. Sem eles, o frontend não pode vincular a revisão/aprovação ao staging nem exibir "o que foi promovido". |
| Impacto | MÉDIO (rastreabilidade/UX); não afeta correção da promoção. Hoje não há interface de promoção (B4 não implementado), então o impacto é latente. |
| Risco | MÉDIO |
| Correção proposta | Usar `insert ... returning id` (ou `RETURNING` em bloco) e acumular em `v_staging_ids` via `jsonb_build_array`/concatenação. No atalho idempotente, reconstruir a partir de `staging_lancamentos` filtrando por `processamento_id` e `processamento_item_id`, para não depender da contagem armazenada. |
| Testes necessários | Após promoção, `staging_ids` deve conter exatamente os IDs das linhas criadas; em idempotência, os mesmos IDs; em `ja_existentes`, os IDs das linhas existentes. |
| Dependências | B4 (consumo dos IDs). |

### B2.2-C — Pendências não persistidas

| Campo | Descrição |
|---|---|
| Situação atual | `v_pendente` é montado (linhas 649–659) e **descartado**. Não há `insert into public.pendencias`. A RPC devolve apenas `pendentes_ids`. A tabela `pendencias` (migration 20261111001000) não tem FK para `processamento_id` nem `processamento_item_id`; só `staging_referencia text`. |
| Problema | Pendências existem apenas no retorno da chamada. Encerrada a sessão, não são recuperáveis, não aparecem na fila de auditoria, não preservam histórico. Uma nova execução pode sobrescrever o estado percebido (os contadores mudam) sem rastro. |
| Impacto | ALTO: perda de pendências entre sessões; auditoria incompleta; interface não consegue "retomar" a revisão. |
| Risco | ALTO |
| Correção proposta | Persistir cada pendência em `public.pendencias` dentro do bloco protegido, com `processamento_id`, `processamento_item_id` (exige migration adicionando FK composta tenant-aware para `processamento_itens`), `condominio_id`, `competencia_id`, `tipo`, `gravidade`, `titulo`, `descricao`, `status='aberta'`. Para não perder histórico, não sobrescrever: reprocessamento cria nova pendência ou mantém a aberta (definir regra de deduplicação por `processamento_item_id` + motivo). |
| Testes necessários | Após promoção com item pendente, existir registro em `pendencias` com os campos; reprocessar e verificar que a pendência anterior não é apagada nem duplicada indevidamente; isolamento entre condomínios. |
| Dependências | Migration aditiva (FK composta + colunas); autorização específica. |

### B2.2-D — Campos da decisão não atribuídos

| Campo | Descrição |
|---|---|
| Situação atual | `v_decisao_codigo`, `v_decisao_fundo`, `v_decisao_rubrica` e `v_decisao_justificativa` são declarados (linhas 118–121) mas **nunca atribuídos** a partir de `v_dec_raw` (linhas 468–475). A RPC usa sempre `v_item_codigo`/`v_item_fundo`/`v_item_rubrica` (linhas 529–531, 554–556). O `insert` em `processamento_decisoes` (linhas 663–671) grava `v_c_codigo`/`v_c_rubrica`/`v_c_fundo` (derivados do item) e `v_decisao_justificativa` (sempre null). |
| Problema | A especificação §5.2 prevê que a decisão possa informar `codigo_conta`, `fundo_id`, `rubrica_id` e `justificativa`. Hoje esses campos da decisão são ignorados: a decisão registrada difere dos dados efetivamente gravados no staging quando o usuário quer corrigir conta/fundo/rubrica ou justificar. |
| Impacto | MÉDIO: perda de intenção humana; `justificativa` sempre null; auditoria não reflete a correção solicitada. |
| Risco | MÉDIO |
| Correção proposta | Extrair de `v_dec_raw` (quando objeto) os campos `codigo_conta`, `fundo_id`, `rubrica_id`, `justificativa`, validar pertencimento ao condomínio (`42501` se alheio) e usar `coalesce(decisão, item)` já existente (linhas 529–531). Persistir a justificativa em `processamento_decisoes`. |
| Testes necessários | Enviar decisão com `codigo_conta`/`fundo_id`/`rubrica_id`/`justificativa` diferentes e verificar que o staging e a decisão refletem os valores da decisão; justificativa gravada. |
| Dependências | B2.2-F (validação de UUIDs e campos). |

### B2.2-E — Regra D2 para itens ambíguos

| Campo | Descrição |
|---|---|
| Situação atual | Linhas 458–461 definem `v_class_efeitiva='desconhecido'` e `v_preserva_origem=true` quando `v_class_origem='ambiguo'`, mas `v_preserva_origem` **nunca é usado**. O staging grava `classificacao_origem = v_class_destino`, que para `ambiguo` promovido por decisão é `'inferido'` (linhas 566–568), e `dados_origem = v_item_dados` (linha 618) sem injeção de `classificacao_original`. O teste 06 registra essa divergência. |
| Problema | A decisão D2 exige `classificacao_origem='desconhecido'` e `dados_origem.classificacao_original='ambiguo'`. A RPC grava `'inferido'` e não preserva a origem. |
| Impacto | MÉDIO: relatórios que agrupam por `classificacao_origem` não distinguem ambiguidade sem ler `dados_origem`; rastreabilidade parcial. CHECK respeitado (não ampliado). |
| Risco | MÉDIO |
| Correção proposta | Quando `v_class_origem='ambiguo'`, gravar `v_class_destino='desconhecido'` (não `'inferido'`) e injetar em `dados_origem` a chave `classificacao_original='ambiguo'` (merge com `v_item_dados`). Manter `confianca` original. |
| Testes necessários | Promover item `ambiguo` com decisão e verificar `classificacao_origem='desconhecido'`, `dados_origem.classificacao_original='ambiguo'`, `confianca` preservada; item permanece `ambiguo` em `processamento_itens`. |
| Dependências | B2.2-D (merge de `dados_origem`). |

### B2.2-F — Validação do tipo de `p_decisoes`

| Campo | Descrição |
|---|---|
| Situação atual | `v_decisoes := coalesce(p_decisoes, '{}'::jsonb)` (linha 43) sem validação de tipo. Se `p_decisoes` for array/string/número/booleano, o cast implícito pode falhar ou comportar-se de forma não documentada. Chaves de item de outro processamento/condomínio simplesmente não são encontradas (nenhum erro `42501`). `v_v_decisao` é fixo em `1` (linha 470), nunca lido de `v_dec_raw` (o campo `v` da decisão é ignorado). Campos desconhecidos são ignorados silenciosamente. |
| Problema | Contrato §5.1/§5.3 exige `processamento_invalido` para tipo não-objeto e `42501` para chaves de item alheio. A ausência de validação permite entrada inválida sem erro claro e pode gerar promoção indevida ou contagens inconsistentes. |
| Impacto | ALTO: risco de segurança (isolamento) e de correção (decisão inválida aplicada sem aviso). |
| Risco | ALTO |
| Correção proposta | No início da RPC, após carregar o processamento, validar `jsonb_typeof(p_decisoes) in ('object','null')` → senão `processamento_invalido`. Tratar `null` como `{}`. Para cada chave de `p_decisoes`, exigir que exista item com aquele id no mesmo processamento/condomínio; caso contrário, lançar `42501` (chamada inteira recusada). Validar `v` (versão) e `decisao` (domínio). Validar UUIDs de `fundo_id`/`rubrica_id` com cast seguro e pertencimento ao condomínio. Ignorar campos desconhecidos ou rejeitá-los (decidir; recomenda-se ignorar com aviso). |
| Testes necessários | null, `{}`, array, string, número, booleano; UUID inválido; item de outro processamento/condomínio; decisão com `v` desconhecida; campos desconhecidos; valores inválidos → comportamento esperado. |
| Dependências | B2.2-D (campos da decisão). |

---

## 3. Análise integrada do fluxo

Fluxo alvo: Processamento → Decisões → Promoção → Staging → Aprovação → Compilação.

| Etapa | Capacidade atual | Lacuna |
|---|---|---|
| Identificar o que foi extraído | sim (`processamento_itens` com classificação de origem) | — |
| Distinguir reconhecido/inferido/desconhecido/ambíguo | sim (contagens) | ambíguo não preservado na promoção (B2.2-E) |
| Registrar decisões humanas | sim (`processamento_decisoes`, append-only) | campos ignorados (B2.2-D); decisões podem ser perdidas por idempotência (B2.2-A) |
| Preservar decisões e justificativas | parcial | justificativa sempre null (B2.2-D) |
| Promover os itens corretos | sim | — |
| Retornar identificadores criados | **não** (`staging_ids=[]`, B2.2-B) | |
| Recuperar pendências posteriormente | **não** (não persistidas, B2.2-C) | |
| Reprocessar sem duplicar/perder | sim (idempotência por fingerprint) | decisões não consideradas (B2.2-A) |

Papéis: síndico e auditor promovem; somente auditor aprova/rejeita; conselho e leitor não executam. A RPC já aplica isso (linhas 182–197) e os testes 09/10/24 o comprovam. As correções propostas não alteram autorização.

## 4. Matriz de riscos

| Risco | Probabilidade | Impacto | Mitigação |
|---|---|---|---|
| Decisão ignorada por idempotência (A) | alta no fluxo real | alto | incluir decisões no fingerprint |
| Pendência perdida entre sessões (C) | alta | alto | persistir em `pendencias` |
| Promoção indevida por entrada inválida (F) | média | alto | validação de tipo/chaves |
| Incoerência decisão vs. staging (D) | média | médio | extrair e aplicar campos |
| Perda de origem da ambiguidade (E) | baixa | médio | merge em `dados_origem` |
| Interface sem IDs (B) | certa (quando B4 for construída) | médio | `RETURNING id` |

## 5. Proposta de arquitetura de correção (não executada)

- **Migration A (segurança/validação):** alterar a RPC para validar `p_decisoes` (B2.2-F) e extrair campos (B2.2-D). Sem mudança de schema.
- **Migration B (fingerprint):** incluir `p_decisoes` normalizado no `v_hash_insumos` (B2.2-A).
- **Migration C (identificadores):** `insert ... returning id` acumulando `v_staging_ids` (B2.2-B).
- **Migration D (pendências + D2):** adicionar colunas/FK tenant-aware em `pendencias` para `processamento_id`/`processamento_item_id`; persistir pendências; implementar D2 em `dados_origem` (B2.2-C, B2.2-E). Requer autorização específica (o usuário proibiu criar `evidencia_indicador_competencia`; aqui é alteração de `pendencias`, também sujeita a autorização).

Todas as correções devem manter `SECURITY DEFINER`, owner `app_owner`, `search_path` fixo, revoke triplo, filtro de tenant explícito e triggers append-only. Nenhuma SQL dinâmica.

## 6. Novos testes necessários (propostos, não implementados)

- **A:** reprocessar item com decisão diferente → nova execução e decisão aplicada; mesma decisão → idempotente.
- **B:** `staging_ids` contém exatamente os IDs inseridos; idempotência devolve os mesmos; `ja_existentes` devolve IDs existentes.
- **C:** pendência persistida após promoção; reprocessamento não apaga nem duplica indevidamente; isolamento entre condomínios; consulta posterior via `pendencias`.
- **D:** decisão com `codigo_conta`/`fundo_id`/`rubrica_id`/`justificativa` diferentes → staging e decisão refletem a decisão; justificativa gravada; fundo/rubrica alheios → `42501`.
- **E:** item `ambiguo` promovido com decisão → `classificacao_origem='desconhecido'`, `dados_origem.classificacao_original='ambiguo'`, `confianca` preservada.
- **F:** `p_decisoes` null/`{}`/array/string/número/booleano; UUID inválido; item de outro processamento/condomínio; `v` desconhecida; campos desconhecidos; valores inválidos.

## 7. Dependências da B3 e B4

- **B3 (extrator canônico):** depende de A (decisões consideradas no fingerprint) e F (validação), para que reprocessamento após nova extração não descarte decisões.
- **B4 (interface):** depende de B (IDs para revisão), C (pendências recuperáveis) e D (exibir justificativa e correções). Sem B e C, a interface não consegue revisar entre sessões nem vincular lançamentos.

## 8. Sequência recomendada de implementação

1. B2.2-F (validação) — segurança.
2. B2.2-A (fingerprint) — funcional.
3. B2.2-C (pendências) — com autorização para migration aditiva.
4. B2.2-B (staging_ids).
5. B2.2-D (campos da decisão).
6. B2.2-E (D2).

## 9. Riscos de compatibilidade

- Incluir decisões no fingerprint altera o valor do fingerprint para chamadas existentes; execuções anteriores (status `concluida`) com fingerprint antigo deixam de ser encontradas pelo atalho, forçando reprocessamento uma vez. Isso é desejável, mas deve ser documentado.
- Persistir pendências em tabela nova exige migration aditiva e pode gerar duplicatas se reprocessado sem regra de deduplicação.
- Aplicar campos da decisão altera `codigo_conta`/`fundo`/`rubrica` do staging; lançamentos já aprovados não são afetados (append-only preservado).

## 10. Estado do Git

- Branch `main`, HEAD `3e3b5fe3862e26ede01184bf4c83f1a8e54623c2`.
- Nenhum commit, push, merge ou deploy.
- PROD `aejuoiwxzzsxmhhizwau` **não acessado**.
- Documentos reais de outubro/2026 **não processados**.
- Nenhum `supabase db reset`, nenhuma migration aplicada, nenhuma alteração de código/teste.
- Confirmação: **nenhum banco ou dado foi alterado** nesta etapa. Apenas leitura e documentação.

## 11. Recomendação final

- **B2.2 deve ser implementada antes da B3?** Sim, pelo menos os itens ALTO (A, C, F). B e D podem ser adiados para a B4, mas D afeta a rastreabilidade que a interface precisa exibir.
- **Indispensáveis:** A (decisões consideradas), C (pendências persistidas), F (validação de entrada).
- **Adiáveis:** B (IDs), D (campos da decisão), E (D2) — mas recomenda-se incluir D e E na mesma janela para evitar segunda passagem.
- **A arquitetura atual permite construir a interface B4 com segurança?** Parcialmente. A promoção e a segurança multitenant estão sólidas, mas sem B e C a interface não consegue revisar pendências entre sessões nem vincular lançamentos aos stagings. Implementar B2.2 (A, C, F no mínimo) antes da B4.

**PARE. Aguardando autorização expressa para qualquer implementação. A E6.7.2-B3 não foi iniciada.**
