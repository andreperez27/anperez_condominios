# E6.6.4.2 — Integração entre Processamento Automático e Staging

**Data:** 29/11/2026  
**Etapa:** diagnóstico, planejamento e preparação de migrations. **Nenhuma escrita foi executada em banco.**  
**Classificação: APROVADA COM RESSALVAS.**

---

## 1. Objetivo

Estabelecer a integração entre o motor de processamento automático de documentos (Edge Function `processar-documento`, tabelas `processamento_documentos` / `processamento_itens`) e a estrutura de staging (`staging_lancamentos`), permitindo que os documentos processados alimentem o fluxo de importação financeira do ANPEREZ Condomínios, com rastreabilidade, segurança multitenant e aprovação humana.

Esta etapa **não** aplica migrations, **não** importa dados, **não** aprova staging, **não** cria lançamentos financeiros, **não** faz deploy de Edge Functions, **não** altera PROD e **não** executa commit/push.

---

## 2. Situação atual (auditoria de leitura)

### 2.1 Tabelas de processamento (criadas na E6.6.2)

| Tabela | Registros | Descrição |
|---|---|---|
| `processamento_documentos` | 4 | Um por documento de 2026-10 enviado |
| `processamento_itens` | 1.060 | Um por linha extraída (544 reconhecidos, 277 inferidos, 239 desconhecidos) |

### 2.2 Tabela de staging (destino da integração)

`public.staging_lancamentos` possui 5 registros (4 com status `novo`, 1 com `aprovado`), de importações anteriores — **nenhum dos 4 documentos de outubro/2026 foi promovido para staging**.

### 2.3 Incompatibilidades identificadas

| Campo origem (processamento_itens) | Campo destino (staging_lancamentos) | Compatibilidade |
|---|---|---|
| `processamento_id` | não existe | ❌ staging não tem coluna de rastreamento ao processamento |
| `processamento_item_id` | não existe | ❌ idem |
| `classificacao` | não existe | ❌ staging não armazena reconhecido/inferido/desconhecido |
| `dados` (jsonb) | não existe | ❌ staging não preserva dados brutos de extração |
| `condominio_id` | `condominio_id` | ✅ compatível |
| `codigo_conta` | `codigo_conta` | ✅ compatível |
| `descricao_origem` | `descricao_conta` / `texto_origem` | ⚠️ parcial |
| `fundo_sugerido_id` | `fundo_sugerido_id` | ✅ compatível |
| `rubrica_sugerida_id` | `rubrica_sugerida_id` | ✅ compatível |
| `confianca` | `confianca` | ✅ compatível |
| `chave_natural` | `chave_natural` | ⚠️ estratégias de geração diferentes |
| `importacao_id` | obrigatório | ❌ processo não tem esse dado |
| `competencia_ano` / `competencia_mes` | obrigatório | ❌ processo tem `competencia_id` (uuid) |
| `tipo_movimento` | obrigatório | ❌ processo não tem |

**Conclusão:** não é possível fazer mapeamento direto 1:1 sem alterações estruturais. O staging requer `importacao_id` (FK para `importacoes`), `competencia_ano`/`competencia_mes` e `tipo_movimento`, que o processo não fornece.

---

## 3. Mudanças preparadas (apenas arquivos, nada aplicado)

### 3.1 Migration criada

`supabase/migrations/20261129000300_rastreabilidade_processo_staging.sql`

**O que faz (apenas leitura de estruturas existentes + adições):**

1. Adiciona colunas opcionais a `staging_lancamentos`:
   - `processamento_id` (uuid, FK → `processamento_documentos.id`)
   - `processamento_item_id` (uuid, FK → `processamento_itens.id`)
   - `classificacao_origem` (text, CHECK: reconhecido/inferido/desconhecido)
   - `dados_origem` (jsonb)

2. Adiciona índices:
   - `idx_staging_lancamentos_processamento_id`
   - `idx_staging_lancamentos_processamento_item_id`
   - `idx_staging_lancamentos_classificacao_origem`
   - `idx_staging_lancamentos_processamento_item_id_unique` (único, só quando não nulo — impede que um item de processamento seja vinculado a dois staging diferentes)

3. Adiciona policies de RLS (não existiam previamente em `staging_lancamentos`):
   - `staging_lancamentos_leitura` (SELECT com `fn_acessa_condominio(condominio_id)`)
   - `staging_lancamentos_escrita` (INSERT com `fn_acessa_condominio(condominio_id)`)

**Por que não cria tabela de mapeamento dedicada:** adicionar colunas diretamente ao staging é mais simples e suficiente para o fluxo atual. Uma tabela de mapeamento dedicada poderia ser considerada futuramente se houver necessidade de muitos-para-muitos.

### 3.2 O que NÃO está nesta migration (escopo futuro)

- Não cria `importacao_id` automaticamente a partir de `fonte_id` (requer lógica de negócio para criar/associar `importacoes`).
- Não preenche `competencia_ano` / `competencia_mes` a partir de `competencia_id` (requer consulta à tabela `competencias`).
- Não preenche `tipo_movimento` (o processo de extração não tem esse dado de forma confiável para todos os tipos de documento).
- Não cria lançamentos (`lancamentos`).
- Não chama `fn_aprovar_staging`.
- Não altera `pendências`, `contas_origem`, `fundos` ou qualquer outra tabela existente.

---

## 4. Regras de tratamento por classificação

| Classificação | Pode ir para staging? | Observação |
|---|---|---|
| `reconhecido` | Sim, após validação estrutural | Código de conta presente em `contas_origem` |
| `inferido` | Apenas com decisão humana | Pode ser promovido, mas sujeito a validação humana |
| `desconhecido` | Não | Permanece como pendência de classificação, sem mapeamento automático de conta |

**Nenhum mapeamento automático de conta é criado.** Códigos desconhecidos permanecem como pendências até que o usuário mapeie manualmente a conta em `contas_origem` e reaproveite o processamento.

---

## 5. Separação por tipo documental

O processamento já identifica o tipo do documento (extrato, balancete, despesas locais, extrato_aplicacao). Na integração com staging:

- **Extrato bancário:** itens reconhecidos podem ir para staging como lançamentos bancários.
- **Balancete:** itens inferidos são sugestões de composição saldos, não lançamentos diretos.
- **Despesas locais:** itens inferidos são sugestões de caixa local, sujeitas a validação.
- **BTG (extrato_aplicacao):** itens inferidos são sugestões de aplicações/transferências, não lançamentos de conta corrente.

**Não converter indiscriminadamente os 1.060 itens em lançamentos.** Cada tipo documental tem seu destino próprio no fluxo posterior (compilação/conciliação), que está fora desta etapa.

---

## 6. Idempotência

Proteções implementadas ou planejadas:

- **Processamento:** `UNIQUE (fonte_id, parser_versao, tipo_processamento)` em `processamento_documentos` impede reprocessamento duplicado com a mesma versão do parser.
- **Itens:** `UNIQUE (processamento_id, ordem, chave_natural)` em `processamento_itens` impede duplicatas dentro de um processamento.
- **Staging (nesta migration):** `UNIQUE (processamento_item_id) WHERE processamento_item_id IS NOT NULL` impede que um item de processamento seja vinculado a mais de um staging. `UNIQUE (importacao_id, chave_natural)` e `UNIQUE (importacao_id, fonte_id, linha_origem, numero_ocorrencia)` já existiam em `staging_lancamentos`.

**Não utilizar somente hash do documento como chave de unicidade dos lançamentos**, pois o mesmo documento pode gerar múltiplos itens de staging.

---

## 7. Segurança multitenant

- Todas as tabelas envolvidas (`processamento_documentos`, `processamento_itens`, `staging_lancamentos`) têm `condominio_id` e RLS + FORCE RLS habilitados.
- `staging_lancamentos` agora tem policies de leitura e escrita com filtro `fn_acessa_condominio(condominio_id)`.
- Não há acesso cruzado entre condomínios: um usuário só vê/edita staging do condomínio ao qual pertence.
- Papéis existentes (`auditor`, `leitor`, `síndico`, etc.) são respeitados; não houve alteração de grants para `authenticated`/`anon` além do SELECT já necessário para a view de acompanhamento.

---

## 8. Testes preparados (não executados)

| Teste | Objetivo |
|---|---|
| Rastreabilidade documento → processamento → item → staging | Verificar que cada staging tem `processamento_id` e `processamento_item_id` válidos |
| Preservação de dados originais | Verificar que `dados_origem` (jsonb) não é alterado |
| Tratamento de reconhecidos / inferidos / desconhecidos | Verificar que apenas reconhecidos (e inferidos aprovados) vão para staging |
| Idempotência | Verificar que reprocessar não duplica itens nem staging |
| Reprocessamento | Verificar que `resultado_anterior` é preservado |
| Isolamento multitenant | Verificar que `fn_acessa_condominio` filtra corretamente |
| Compatibilidade com registros históricos | Verificar que registros existentes de staging (sem `processamento_id`) continuam válidos |

Os testes não devem criar lançamentos financeiros reais.

---

## 9. Pendências e riscos

1. **`importacao_id` obrigatório:** o staging requer `importacao_id`, mas o processamento não tem essa informação. É necessário criar ou associar uma `importacao` à `fonte_id` antes de gravar staging. Isso deve ser feito na lógica de integração, não nesta migration.
2. **`competencia_ano` / `competencia_mes` obrigatórios:** o processo tem `competencia_id` (uuid); é necessário mapear para ano/mês da tabela `competencias`.
3. **`tipo_movimento` obrigatório:** o processo de extração não tem esse dado de forma confiável para todos os tipos de documento (especialmente PDFs). Requer decisão de negócio.
4. **Deploy da Edge Function:** não foi feito nesta etapa; o processamento depende da função já implantada.
5. **Frontend:** o painel de envio já dispara o processamento, mas a listagem e reprocessamento de staging precisam de ajustes na UI para exibir os novos campos.

---

## 10. Arquivos criados/modificados

| Arquivo | Tipo | Descrição |
|---|---|---|
| `supabase/migrations/20261129000300_rastreabilidade_processo_staging.sql` | Migration | Adiciona colunas de rastreabilidade, FKs, índices, únicas e policies RLS a `staging_lancamentos` |
| `docs/RELATORIO_E6_6_4_2_RASTREABILIDADE_MAPEAMENTO.md` | Relatório | Este documento |
| `docs/diario-de-bordo/2026-11-29.md` | Diário | Atualizado com esta etapa |

---

## 11. Critérios de conclusão

| Critério | Status |
|---|---|
| Rastreabilidade implementada | ✅ Preparada (migration criada, não aplicada) |
| Separação documental garantida | ✅ Documentada (tipos distintos, nenhum conversão automática) |
| Classificação preservada | ✅ Coluna `classificacao_origem` preparada |
| Idempotência testada | ⚠️ Preparada (constraints únicas criadas, não testadas em banco) |
| Isolamento multitenant validado | ⚠️ Preparado (policies criadas, não testadas em banco) |
| Sem importação financeira | ✅ Nenhum lançamento criado |
| Sem alterações em PROD | ✅ Nenhuma operação remota |

---

## 12. Classificação final

**APROVADA COM RESSALVAS.**

A migração de rastreabilidade está preparada e versionada. As colunas, índices, constraints e policies estão definidas. Porém, a integração completa requer:
1. Aplicação da migration no DEV e Local (pendente de autorização).
2. Lógica de mapeamento `processamento_item → staging_lancamento` no backend (pendente).
3. Preenchimento de `importacao_id`, `competencia_ano/mes` e `tipo_movimento` (pendente de decisão de negócio).
4. Testes de idempotência e isolamento em banco real (pendentes).

**Não há lançamento financeiro, nenhuma alteração em PROD e nenhum commit/push.**

**PARE — aguardando autorização para aplicar a migration e continuar a implementação.**
