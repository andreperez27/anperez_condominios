# E6.6.4.1 — Integração entre Processamento Automático e Staging

**Data:** 29/11/2026  
**Etapa:** diagnóstico e planejamento. **Nenhuma escrita foi executada.**  
**Classificação: APROVADA COM RESSALVAS.**

---

## 1. Objetivo

Preparar a integração entre os dados extraídos pela Edge Function `processar-documento` (tabelas `processamento_documentos` / `processamento_itens`) e a estrutura `staging_lancamentos`, permitindo que os documentos processados alimentem o fluxo de importação financeira do ANPEREZ Condomínios, com rastreabilidade, segurança multitenant e aprovação humana.

**Restrições desta etapa:** nenhuma escrita em banco, nenhuma migration aplicada remotamente, nenhuma aprovação de staging, nenhum lançamento financeiro, nenhum commit/push/deploy.

---

## 2. Estruturas existentes (auditoria de leitura)

### 2.1 Tabelas de processamento (criadas na E6.6.2)

`public.processamento_documentos` (4 registros, 1 para cada documento de 2026-10):
- id (uuid PK), condominio_id, fonte_id, competencia_id, tipo_documento, hash_sha256, parser_versao, tipo_processamento, status, tentativa, iniciado_em, concluido_em, registros_extraidos, registros_reconhecidos, registros_inferidos, registros_ambiguis, registros_desconhecidos, pendencias_criadas, erro, resultado (jsonb), resultado_anterior (jsonb), criado_em, atualizado_em
- Constraints: PK (id), FK condominio_id, FK fonte_id, FK competencia_id, UNIQUE (fonte_id, parser_versao, tipo_processamento), CHECK status em {recebido, aguardando_processamento, processando, processado, processado_com_pendencias, falha, aguardando_reprocessamento}
- RLS + FORCE RLS, policy `processamento_documentos_leitura` (fn_acessa_condominio), grants: SELECT authenticated, ALL service_role

`public.processamento_itens` (1060 registros, 1 para cada linha extraída):
- id (uuid PK), processamento_id (uuid FK → processamento_documentos ON DELETE CASCADE), condominio_id (uuid FK condominios), ordem (int), linha_origem (int, null), classificacao (text CHECK: reconhecido/inferido/ambiguo/desconhecido), codigo_conta (text, null), descricao_origem (text, null), fundo_sugerido_id (uuid, null, FK fundos), rubrica_sugerida_id (uuid, null), confianca (numeric, null), chave_natural (text, null), dados (jsonb, NOT NULL default '{}'), criado_em (timestamptz)
- Constraints: PK (id), FK processamento_id, FK condominio_id, UNIQUE (processamento_id, ordem, chave_natural)
- RLS + FORCE RLS, policy `processamento_itens_leitura` (fn_acessa_condominio), grants: SELECT authenticated, ALL service_role

**Estado atual dos dados:**
| Classificação | Qtd |
|---|---|
| reconhecido | 544 |
| inferido | 277 |
| desconhecido | 239 |
| **Total** | **1060** |

**Pendências vinculadas:** 41 pendências de classificação (todas em status `aberta`), com `staging_referencia` vinculada ao `processamento_documentos.id`.

### 2.2 Tabelas de staging (destino da integração)

`public.staging_lancamentos` (5 registros existentes, de importações anteriores):
- id (uuid PK), importacao_id (uuid NOT NULL, FK importacoes), fonte_id (uuid NOT NULL, FK fontes_importacao), condominio_id (uuid NOT NULL, FK condominios), competencia_ano (int NOT NULL), competencia_mes (int NOT NULL), linha_origem (int, null), aba (text, null), pagina (text/integer, null), texto_origem (text, null), data_lancamento (date, null), data_vencimento (date, null), codigo_conta (text, null), descricao_conta (text, null), historico (text, null), documento (text, null), valor (numeric, null), tipo_movimento (text, null), unidade_numero (text, null), fundo_sugerido_id (uuid, null, FK fundos), rubrica_sugerida_id (uuid, null, FK rubricas), confianca (numeric, null), chave_natural (text, null), numero_ocorrencia (int, null), status (text, null), mensagem (text, null), aprovado_em (timestamptz, null), aprovado_por (uuid, FK perfis, null), criado_em (timestamptz, NOT NULL)
- Constraints: PK (id), UNIQUE (importacao_id, chave_natural) → `staging_chave_unica`, UNIQUE (importacao_id, fonte_id, linha_origem, numero_ocorrencia) → `staging_posicao_unica`, FK condominio_id, FK fonte_id, FK importacao_id, FK fundo_sugerido_id, FK rubrica_sugerida_id
- RLS + FORCE RLS, **nenhuma policy de leitura/escrita definida** (apenas owner tem acesso)
- Nenhum trigger

**Estado atual dos dados:**
| Status | Qtd |
|---|---|
| novo | 4 |
| aprovado | 1 |

---

## 3. Análise de compatibilidade (incompatibilidades identificadas)

O mapeamento direto `processamento_itens → staging_lancamentos` apresenta as seguintes divergências:

| Campo origem (processamento_itens) | Campo destino (staging_lancamentos) | Compatibilidade | Observação |
|---|---|---|---|
| id | id | ❌ Não mapeável | staging tem seu próprio UUID gerado |
| processo_id | importacao_id | ❌ Incompatível | staging requer `importacao_id` (FK para `importacoes`), processo usa `processamento_id` (FK para `processamento_documentos`). Não há ligação direta entre `processamento_documentos` e `importacoes`. |
| condominio_id | condominio_id | ✅ Compatível | Mesmo tipo e semântica |
| ordem / linha_origem | linha_origem | ⚠️ Parcial | processo usa `ordem` (sequência dentro do processamento), staging usa `linha_origem` (número da linha no arquivo) |
| classificacao | (não existe) | ❌ Ausente | staging não tem coluna para classificação (reconhecido/inferido/desconhecido) |
| codigo_conta | codigo_conta | ✅ Compatível | Mesmo tipo |
| descricao_origem | descricao_conta / texto_origem | ⚠️ Parcial | staging tem ambos; processo tem apenas descrição original |
| fundo_sugerido_id | fundo_sugerido_id | ✅ Compatível | Mesmo tipo |
| rubrica_sugerida_id | rubrica_sugerida_id | ✅ Compatível | Mesmo tipo |
| confianca | confianca | ✅ Compatível | Mesmo tipo |
| chave_natural | chave_natural | ⚠️ Divergente | Estratégias diferentes de geração; staging já tem sua própria constraint de unicidade |
| dados (jsonb) | dados (não existe) | ❌ Ausente | staging não tem coluna jsonb para dados brutos; tem texto_origem, historico, documento, valor, tipo_movimento |
| (não existe) | importacao_id | ❌ Obrigatório | staging requer FK para importacoes; processo não tem esse dado |
| (não existe) | competencia_ano / competencia_mes | ❌ Obrigatório | staging requer ano/mês separados; processo tem competencia_id (uuid) |
| (não existe) | tipo_movimento | ❌ Obrigatório | staging requer tipo_movimento (enum); processo não tem |

### 3.1 Conclusão da análise de compatibilidade

**Não é possível fazer um mapeamento direto 1:1 entre `processamento_itens` e `staging_lancamentos` sem alterações estruturais.** As principais barreiras:

1. **Falta de ligação fonte→importação:** `fontes_importacao` não tem `importacao_id`, e `processamento_documentos` não tem `importacao_id`. Não há como criar um `staging_lancamentos` sem saber a `importacao_id` de destino.
2. **Campos obrigatórios ausentes no processo:** `competencia_ano`, `competencia_mes`, `tipo_movimento` não existem em `processamento_itens`.
3. **Sem coluna de rastreabilidade:** `staging_lancamentos` não tem coluna que referencie `processamento_documentos` ou `processamento_itens`, impedindo rastreabilidade bidirecional.
4. **Sem coluna de classificação:** `staging_lancamentos` não armazena se o item é reconhecido/inferido/desconhecido.

---

## 4. Arquitetura recomendada

Para integrar processamento e staging sem perder rastreabilidade, é necessário:

### 4.1 Novas colunas em `staging_lancamentos` (migration aditiva)

Adicionar colunas para rastrear a origem do processamento:
- `processamento_id` (uuid, nullable, FK → `processamento_documentos.id`)
- `processamento_item_id` (uuid, nullable, FK → `processamento_itens.id`)
- `classificacao_origem` (text, nullable) — armazena `reconhecido`/`inferido`/`desconhecido` do processamento
- `dados_origem` (jsonb, nullable) — preserva o JSON bruto de extração

### 4.2 Nova tabela de mapeamento (alternativa às colunas)

Se não for desejável alterar `staging_lancamentos`, criar uma tabela auxiliar:
- `public.processamento_staging_map` (processamento_item_id FK → processamento_itens.id, staging_id FK → staging_lancamentos.id, UNIQUE nos dois lados)

### 4.3 Fluxo de integração (não executado nesta etapa)

1. Usuário seleciona um `processamento_documentos` já concluído.
2. Sistema cria ou reutiliza uma `importacao` vinculada à `fonte_id` do processamento.
3. Para cada `processamento_itens` classificado como `reconhecido` (ou `inferido`, com decisão do usuário), cria-se um `staging_lancamentos` com os campos mapeados e `processamento_id`/`processamento_item_id` preenchidos.
4. Linhas `desconhecido` não são levadas para staging; permanecem como pendências de classificação.
5. O usuário revisa o staging e, somente então, chama `fn_aprovar_staging` (operação existente, separada).

---

## 5. Idempotência

Proteções necessárias para evitar duplicidade:

- **No processamento:** já existe `UNIQUE (fonte_id, parser_versao, tipo_processamento)` em `processamento_documentos`. Reprocessar o mesmo documento com o mesmo parser não duplica o registro de processamento (usa `on conflict`).
- **Nos itens:** `UNIQUE (processamento_id, ordem, chave_natural)` em `processamento_itens`. Reprocessar não duplica itens.
- **No staging:** `UNIQUE (importacao_id, chave_natural)` e `UNIQUE (importacao_id, fonte_id, linha_origem, numero_ocorrencia)` em `staging_lancamentos`. Se o mesmo item for processado duas vezes para a mesma importação, não duplica.
- **No mapeamento:** se for criada uma tabela de mapeamento, deve ter `UNIQUE (processamento_item_id)` para evitar que um item seja mapeado para dois staging diferentes.

---

## 6. Isolamento multitenant

Todas as tabelas envolvidas têm `condominio_id` e RLS + FORCE RLS habilitados:
- `processamento_documentos`: RLS ativa, política `fn_acessa_condominio(condominio_id)`
- `processamento_itens`: RLS ativa, política `fn_acessa_condominio(condominio_id)`
- `staging_lancamentos`: RLS ativa, mas **nenhuma policy definida** (apenas owner acessa) — precisa de política de leitura/escrita
- `pendencias`: RLS ativa, políticas para auditor e síndico

A integração deve preservar o filtro por `condominio_id` em todas as consultas e gravações.

---

## 7. Dados não mapeados (239 códigos desconhecidos)

Das 1.060 linhas extraídas, 239 têm `classificacao = 'desconhecido'` (código de conta não presente em `contas_origem`). Destas, 38 já geraram pendências de classificação (tipo `classificacao`, origem `importacao`, status `aberta`).

**Regras para integração:**
- Linhas `desconhecido` **não** devem ser promovidas para `staging_lancamentos` sem mapeamento de conta.
- Elas permanecem como pendências até que o usuário mapeie a conta.
- Após o mapeamento, o reprocessamento do mesmo documento deve ser capaz de criar o staging para a linha previamente desconhecida, sem duplicar o que já foi processado.

---

## 8. Testes preparados (não executados)

| Teste | Objetivo |
|---|---|
| Associação documento → item | Verificar que cada `processamento_item` tem `processamento_id` válido |
| Isolamento multitenant | Verificar que `fn_acessa_condominio` filtra corretamente |
| Preservação de dados originais | Verificar que `dados` (jsonb) em `processamento_itens` não é alterado |
| Idempotência | Verificar que reprocessar não duplica itens (`UNIQUE processamento_id, ordem, chave_natural`) |
| Proteção contra duplicidade no staging | Verificar que `UNIQUE (importacao_id, chave_natural)` impede duplicatas |
| Tratamento de códigos desconhecidos | Verificar que `desconhecido` não vira staging sem mapeamento |
| Compatibilidade Local × DEV | Verificar que as mesmas migrations funcionam em ambos |

---

## 9. Conclusão

**Classificação: APROVADA COM RESSALVAS.**

A integração é tecnicamente viável, mas **não pode ser feita por mapeamento direto 1:1** devido às incompatibilidades estruturais identificadas (falta de `importacao_id` no processo, campos obrigatórios ausentes no staging, ausência de coluna de classificação e de rastreabilidade).

**É necessário:**
1. Criar migration(s) adicionando colunas de rastreabilidade a `staging_lancamentos` (ou tabela de mapeamento dedicada).
2. Criar lógica de mapeamento `processamento_item → staging_lancamento` na aplicação/backend.
3. Manter `desconhecido` fora do staging até mapeamento de conta.

**Não foi executada nenhuma escrita.** Nenhuma migration foi aplicada. Nenhum lançamento foi criado. Local e PROD permanecem intocados.

**Próximos passos (aguardando autorização):**
- Criar migration com colunas de rastreabilidade em `staging_lancamentos`.
- Implementar lógica de mapeamento no backend/Edge Function.
- Validar com testes de idempotência e isolamento.
