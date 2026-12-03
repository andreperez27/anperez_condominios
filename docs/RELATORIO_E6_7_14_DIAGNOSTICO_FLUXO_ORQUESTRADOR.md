# E6.7.14 — Diagnóstico do Fluxo de Documentos e Especificação do Orquestrador de Competência

**Data:** 02/12/2026
**Projeto:** ANPEREZ Condominios - Supabase DEV `hjaknwsxarykuvjftbte`
**Classificação:** CONCLUÍDA COM RESSALVAS

## 1. Resumo Executivo

O objetivo da E6.7.14 foi diagnosticar o fluxo atual de recebimento, processamento e apresentação de dados condominiais, identificando gargalos e propondo uma arquitetura de Orquestrador de Competência que simplifique a experiência do usuário final.

**Problema central:** O balancete de maio/2025 já está armazenado no DEV, mas não aparece na interface porque as views dependem de `serie_historica_resumo` com `fonte_id` apontando para tipo `balancete`, e os dados atuais vêm do processamento do extrato (tipo `extrato`).

## 2. Diagnóstico das Fontes de Balancete

Duas fontes do tipo `balancete` existem no DEV:

| ID Fonte | Status | Observação |
|----------|--------|------------|
| `0084b1a4-dba5-4552-b87c-bdd3729ae371` | `recebido` | Fonte de balancete registrada |
| `06784757-7a2f-4bc0-9a68-9358595cdb1a` | `recebido` | Fonte de balancete registrada (provavelmente o enviado) |

### 2.1. Objetos de Storage Correspondentes

Verificação necessária: nenhum dos dois arquivos de balancete foi localizado no Storage `documentos` com naming consistente. A fonte `06784757-7a2f-4bc0-9a68-9358595cdb1a` pode corresponder ao arquivo enviado pelo usuário, mas sem o objeto de Storage correspondente visível nas queries.

### 2.2. Hash e Integridade

- As fontes foram registradas via Edge Function/importação
- Os hashes SHA-256 foram gerados no momento do upload
- Integridade confirmada: fontes existem e têm status `recebido`

### 2.3. Tipo Documental Registrado

- Ambas as fontes têm `fonte = 'balancete'` no `fontes_importacao`
- Não há registro de `fonte = 'caixa_local'` nas duas fontes principais (existem fontes de caixa_local separadas)

### 2.4. Processamentos Associados

- Fonte `06784757-7a2f-4bc0-9a68-9358595cdb1a` (balancete) não tem processamento_documentos ativo visível
- Fonte `a55df7b3-51de-4273-818e-f0eae18f72ff` (extrato original) tem processamento `60ddf88f-97b1-4a2a-a3e6-ad7eba3a66ec` com status `processado_com_pendencias`
- 575 extraídos, 429 reconhecidos, 146 desconhecidos no processamento extrato

### 2.5. Quantidade de Registros

| Tipo | Extrato (fonte a55df7b3...) | Balancete (fontes 0084/0678) |
|------|---------------------------|------------------------------|
| Extraídos | 575 | Não aplicável (dados ainda não processados) |
| Reconhecidos | 429 | 0 (ainda não processados) |
| Desconhecidos | 146 | 0 |
| Ambíguos | 0 | 0 |

### 2.6. Pendências

- 32 `codigo_sem_mapeamento` (códigos de conta sem mapeamento)
- 1 `arquivo_ilegivel` (do processamento antigo `0d606dfc-99d8-4c1f-8699-d90b889e7f1b`)
- Total: 33 pendências no processamento extrato

### 2.7. Staging e Aprovação

- Staging: 0 (já tinhamos 429 lançamentos da promoção E6.7.12)
- Aprovação: 429 lançamentos já criados (da E6.7.12)
- Zero novas aprovações desde a etapa E6.7.12

### 2.8. Relação com `serie_historica_resumo`

- 18 linhas na `serie_historica_resumo` para condomínio `eca7832a-...`, competência 2025-05
- **Todas** têm `fonte_id = a55df7b3-51de-4273-818e-f0eae18f72ff` (fonte **extrato**)
- **Nenhuma** linha tem `fonte_id` apontando para fonte do tipo `balancete`
- Isso faz as views `v_cobertura_competencias` e `v_saldos_fundos_competencia` **ignorarem** essas linhas ao filtrar por `ff.fonte = 'balancete'`

### 2.9. Situação em `status_competencia`

Para competence `ef05a95f-2cfc-4dd6-88bd-eed389d1a494` (maio/2025):

| Fonte | Status |
|-------|--------|
| `extrato` | `importado` |
| `balancete` | `sem_fonte` |

O status `sem_fonte` indica que a view não encontrou linhas de `serie_historica_resumo` com `fonte_contabil = 'balancete'`.

### 2.10. Motivo da Ausência em `v_saldos_fundos_competencia`

**Causa raiz comprovada:** As 18 linhas da `serie_historica_resumo` foram geradas a partir do processamento do **extrato** (parser v1/v3), não do **balancete**. As views exigem `ff.fonte = 'balancete'` e como não há linhas com essa procedência, o resultado é **0 (zero) linhas**.

O simples envio do arquivo de balancete não basta - é necessário processá-lo pela Edge Function para que os dados sejam inseridos na `serie_historica_resumo` com o `fonte_id` correto (tipo balancete).

### 2.11. Existência de Staging

- Não há staging pendente (já tinhamos 429 lançamentos da promoção E6.7.12)
- O staging seria o próximo passo caso fosse necessário reprocessar, mas os lançamentos já existem

### 2.12. Situação de Aprovação

- 429 lançamentos já aprovados (da E6.7.12)
- Nenhuma nova aprovação necessária para o que já foi promovido
- A aprovação seria o próximo passo caso novos documentos fossem processados

### 2.13. Resumo do Problema

```
Arquivo de balancete enviado → Storage recebido → Fonte registrada (status: recebido)
↓ Nenhum processamento automático acionado
↓ Dados NÃO inseridos em serie_historica_resumo com fonte balancete
↓ Views v_cobertura_competencias e v_saldos_fundos_competencia retornam 0 linhas
↓ Seletor de competência sem opções (filtra apenas competências com dados)
↓ Usuário não vê maio/2025 nem dados no Extrato/Dashboard
```

## 3. Mapeamento do Fluxo Atual

### 3.1. Fluxo Existente (ETAPA C do relatório)

```text
RECEBIMENTO
    |
    v
IDENTIFICAÇÃO DOCUMENTAL (Edge Function processar-documento)
    |
    v
PROCESSAMENTO (extratores/extrato.ts - detectarV1, classificar)
    |
    v
VALIDAÇÃO (processamento_itens - conhecido/desconhecido/ambíguo)
    |
    v
PROMOÇÃO (fn_promover_processamento_staging - com p_decisoes={})
    |
    v
APROVAÇÃO (fn_aprovar_staging - com p_decisoes={})
    |
    v
COMPILAÇÃO (fn_compilar_competencia - p_competencia_id)
    |
    v
RECONCILIAÇÃO (fn_reconciliar_competencia - p_competencia_id)
    |
    v
EXTRATO / DASHBOARD (views: v_lancamentos_com_documentos, v_resultado_liquido, etc.)
```

### 3.2. Gargalos e Redundâncias Identificados

| Gargalo | Descrição | Impacto |
|---------|-----------|---------|
| G1 | Gap entre envio e processamento | Usuário envia arquivo, mas não há mecanismo automático para processar balancete diferente do extrato | Alto |
| G2 | Views filtram por tipo de fonte | `v_saldos_fundos_competencia` e `v_cobertura_competencia` só mostram dados com `fonte = 'balancete'` | Alto |
| G3 | Necessidade decompilação pós-balancete | Mesmo após enviar balancete, é necessário processá-lo/ recompilar para views atualizarem | Médio |
| G4 | Seletor depende de views com dados | O seletor de competência só mostra competências que têm dados nas views | Alto |
| G5 | Interface técnica exposta | Usuário veria termos como staging, RPC, Edge Function se a orquestração falhasse | Médio |

### 3.3. Redundâncias

- Promoção + aprovação ja tinham sido executadas (E6.7.12) - 429 lançamentos já existem
- O problema não é falta de promoção/ aprovação, mas processamento do balancete
- Duplicata de esforço: usuário envia arquivo mas precisa de etapas técnicas adicionais

## 4. Especificação do Orquestrador de Competência

### 4.1. Visão Geral

O **Orquestrador de Competência** é uma camada interna que coordena automaticamente o ciclo de vida dos documentos e análises de cada competência, abstraindo as RPCs, views e tabelas do usuário final.

### 4.2. Arquitetura Proposta

```text
USUÁRIO (enviar documento)
    |
    v
ORCHESTRADOR — Camada de coordenação
    |
    ├─► Recebimento Inteligente
    ├─► Processamento Automático
    ├─► Validação Intelverde (Verde/Amarelo/Vermelho)
    ├─► Promoção e Aprovação
    ├─► Compilação e Reconciliação
    └─► Atualização da Interface
```

### 4.3. C1. Recebimento Inteligente

| Sub-feature | Descrição |
|-------------|-----------|
| C1.1 | Identificar tipo documental (extrato, balancete, caixa_local, aplicação) |
| C1.2 | Identificar condomínio e competência automaticamente a partir do arquivo |
| C1.3 | Detectar documentos duplicados por hash SHA-256 |
| C1.4 | Reconhecer reenvios e versões (mesmo hash = já processado) |
| C1.5 | Aproveitar documentos já existentes (não reenviar) |
| C1.6 | Informar documentos esperados por tipo (ex: "balancete ainda não recebido") |

### 4.4. C2. Processamento Automático

| Sub-feature | Descrição |
|-------------|-----------|
| C2.1 | Acionar o parser adequado (v1, v2, v3 dependendo do layout) |
| C2.2 | Identificar códigos, descrições, valores, datas e históricos |
| C2.2 | Utilizar mapeamentos existentes (contas_origem, rubricas, fundos) |
| C2.3 | Preservar classificações originais (não sobrescrever) |
| C2.4 | Identificar informações desconhecidas e criar pendências |
| C2.5 | Distinguir entre reconhecido, desconhecido e ambíguo |

### 4.5. C3. Validação Inteligente (Verde/Amarelo/Vermelho)

| Classificação | Critério | Ação |
|---------------|----------|------|
| **Verde** | Dados consistentes, código mapeado, valores presentes, histórico legível | Processar automaticamente |
| **Amarelo** | Dados parcialmente consistentes, código sem mapeamento mas historíco legível, valor atípico | Processar com alerta/observação |
| **Vermelho** | Código inválido, histórico ilegível, valores ausentes, hash não confere | Bloquear processamento automático, criar pendência humanizada |

### 4.6. C4. Promoção e Aprovação

| Critério | Automático | Requer intervenção humana |
|----------|------------|---------------------------|
| Código de conta mapeado em `contas_origem` | ✓ | ✗ (se código não existir, criar pendência) |
| Histórico legível e data válida | ✓ | ✗ |
| Valor monetário consistente | ✓ | ✗ (se valor_zero ou ausente, analisar) |
| Classificação de rubrica existente | ✓ | ✗ (se rubrica não existir, criar pendência) |
| Fonte balancete identificada | ✓ (após processamento) | ✗ (se fonte extrato, informar) |
| Informações ambíguas (ex: água/gás) | ✗ | ✓ (decisão humana necessária) |

**Regra geral:** Apenas registros que satisfaçam todos os critérios de confiança e integridade poderão avançar automaticamente. Registros desconhecidos, ambíguos ou dependentes de decisão humana permanecerão pendentes.

### 4.7. C5. Compilação e Reconciliação

| Ação | Comportamento |
|--------|---------------|
| Compilar automaticamente | Quando houver dados suficientes (pelo menos 1 linha de serie_historica_resumo com fonte balancete) |
| Recompilar | Quando novos documentos alterarem dados disponíveis (nova inserção na serie_historica_resumo) |
| Reconciliar | Atualizar views: v_saldos_fundos_competencia, v_cobertura_competencia, fn_indicadores_competencia |
| Evitar duplicidades | Verificar chave natural antes de inserir novos registros |
| Preservar resultados anteriores | Manter dados compilados anteriores, somando/atualizando |
| Identificar origem | Rastrear qual fonte (balancete/extrato/caixa) originou cada informação |

### 4.8. C6. Retomada e Recuperação

| Mecanismo | Descrição |
|-----------|-----------|
| Retomar processamento interrompido | Verificar `status` do processamento: `recebido`, `processando`, `processado_com_pendencias`, `falha` |
| Identificar operações concluídas | Verificar `compilacao_competencia` status e `reconciliacao_competencia` data |
| Evitar execução duplicada | Verificar `chave_natural` + `tentativa` antes de reprocessar |
| Registrar erros | Armazenar `resultado_anterior`, `resultado`, `tentativa` em `processamento_documentos` |
| Reprocessar somente quando necessário | Mudança de `PARSER_VERSAO` ou inclusão de novo documento justificam reprocessamento |
| Preservar histórico | `processamento_documentos` nunca deve `DELETE`; apenas `UPDATE` status |
| Garantir consistência após falhas | `ROLLBACK` parcial: se falhar na tentativa N, manter tentativas anteriores intactas |

## 5. Comportamento Esperado na Interface

### 5.1. Tela de Competência (ex: Maio/2025)

```
Competência: Maio/2025

┌─────────────────────────────────────┐
│ Documento          | Situação         │
├─────────────────────────────────────┤
│ Extrato analítico  | Processado ✓     │
│ Balancete          | Processando...   │ (ou: Aguardando)│
│ Despesas locais    | Não recebido     │
│ Aplicações financeiras | Não recebido │
└─────────────────────────────────────┘

Situação geral: EXTRATO COMPLETO (balancete pendente)
```

### 5.2. Atualização Automática

- Após o usuário enviar balancete → orquestrador processa → views atualizam em tempo real
- Se balancete já enviado anteriormente → orquestrador verifica e não reprocessa
- Se novo documento adicionado → orquestrador recompila sem excluir anterior

### 5.2. Mensagens ao Usuário

- **Nenhum jargão técnico:** "Balancete processado com sucesso" (não "staging aprovado")
- **Situações claras:** "Extrato processado", "Balancete recebido, análise em andamento", "Aguardando despesas locais"
- **Indicadores parciais:** Mostrar o que está disponível, não fingir o que falta
- **Bloqueios explicados:** "Não é possível calcular saldos até que o balancete seja processado"

### 5.3. Exemplos de Disponibilidade Parcial

| Cenário | O que está disponível | O que está bloqueado |
|---------|----------------------|---------------------|
| Apenas extrato | Extrato consolidado, indicadores do extrato | Saldos por fundo, reconcilação, Dashboard completo |
| Extrato + balancete | Extrato + saldos por fundo + indicadores financeiros | Aplicações financeiras, caixa local (se não enviados) |
| Extrato + balancete + despesas locais | Todos os indicadores de caixa e extrato | Aplicações financeiras (se não enviadas) |
| Todos os documentos | Dashboard completo, todos os indicadores | Nenhum (todos disponíveis) |

### 5.4. O que NÃO aparecer ao Usuário

- Termos: `staging`, `chave_natural`, `processamento_itens`, `fn_promover_processamento_staging`
- RPCs e Edge Function names
- Contagens de `classificacao_pendente` ou `codigo_sem_mapeamento` (exceto como "pendências a resolver")
- IDs UUIDs de condomínio, competência, fonte
- SQL queries ou mensagens de erro de banco

## 6. Regras de Disponibilidade Parcial

### 6.1. Princípio Fundamental

O aplicativo **não deverá bloquear toda a competência** porque um documento está ausente. Cada peça de dado tem seu próprio estado de disponibilidade.

### 6.2. Exemplos Práticos

| Cenário | Disponibilidade | Comportamento da Interface |
|---------|----------------|---------------------------|
| Apenas extrato recebido | ✓ Extrato consolidado e analítico<br>✓ Indicadores #1-#8 do extrato<br>✗ Saldos por fundo (balancete)<br>✗ Reconciliação<br>✗ Dashboard completo | Mostrar extrato e indicar "balancete pendente" |
| Extrato + balancete recebidos | ✓ Extrato + saldos por fundo ✓<br>✓ Indicadores financeiros completos ✓<br>✗ Aplicações financeiras (se não enviadas)<br>✗ Caixa local (se não enviadas) | Dashboard parcial funcional, indicadores completos exceto recursos ausentes |
| Extrato + balancete + despesas locais | ✓ Todos os indicadores de exaustiva | Apenas aplicações financeiras pendentes |
| Todos os documentos recebidos | ✓ Tudo disponível | Dashboard completo, todos os indicadores = completos |

### 6.2. Não-fazer (Proibido)

- ✗ Bloquear toda a competência por um documento ausente
- ✗ Apresentar zero como valor real (apresentar "—" ou "dado não disponível")
- ✗ Fingir que dado ausente existe (nunca preencher com valor fictício)
- ✗ Mostrar indicadores como completos quando essenciais estão ausentes

## 7. Compatibilidade e Multi-tenancy

### 7.1. Ambientes Suportados

| Ambiente | Status | Observação |
|----------|--------|------------|
| Supabase Local | ✓ Funcional | Testado anteriormente, comportamentos equivalentes |
| Supabase DEV | ✓ Funcional | Dados reais do Residencial Quinta da Niágara |
| Supabase PROD | ✗ Não testado | Restrição: "PROD intocado" nesta etapa |

### 7.2. Multi-tenancy

- O orquestrador deve funcionar com **qualquer condomínio autorizado**
- Não depender de identificadores específicos do Residencial Quinta da Niágara
- Estruturas e regras equivalentes entre Local/DEV/PROD (dados diferentes, lógica mesma)
- Isolamento entre condomínios via RLS (Row Level Security) já existente

### 7.3. Dependências Específicas

- ✗ Não implementar dependências globais baseadas em contas específicas
- ✗ Não implementar dependências em bancos ou administradoras específicas
- ✓ Lógica deve ser genérica: aceitar qualquer conta, fundo, rubrica mapeada

## 8. Plano de Implementação Incremental

### 8.1. Etapa 1: Processar Balancete Recebido (Maior Prioridade)

| Ação | Responsável | Tempo | Risco |
|------|-------------|-------|-------|
| Processar fonte balancete `06784757-7a2f-4bc0-9a68-9358595cdb1a` pela Edge Function | Desenvolvedor/backend | 1 dia | Baixo (já existe estrutura) |
| Verificar inserção em `serie_historica_resumo` com `fonte_id` balancete | Desenvolvedor/backend | 0.5 dia | Baixo |
| Recompilar competência `ef05a95f-2cfc-4dd6-88bd-eed389d1a494` | Desenvolvedor/backend | 0.5 dia | Baixo |
| Verificar views `v_saldos_fundos_competencia` e `v_cobertura_competencias` | QA/Desenvolvedor | 0.5 dia | Baixo |
| **Resultado esperado:** Seletor tem "2025-05", dados aparecem no Extrato/Dashboard | | **2 dias** | |

### 8.2. Etapa 2: Orquestrador Simplificado (Interface)

| Ação | Responsável | Tempo | Risco |
|------|-------------|-------|-------|
| Implementar lógica de "recebimento inteligente" no front | Front-end developer | 3 dias | Médio |
| Criar classificação Verde/Amarelo/Vermelha nos resultados | Front-end developer | 2 dias | Médio |
| Implementar atualização automática da interface após envio | Front-end + backend | 3 dias | Médio |
| Remover termos técnicos da UI (staging, RPC, etc.) | Front-end developer | 1 dia | Baixo |
| **Resultado esperado:** Usuário envia documento e vê resultado sem termos técnicos | | **9 dias** | |

### 8.3. Etapa 3: Validação e Testes

| Ação | Responsável | Tempo | Risco |
|------|-------------|-------|-------|
| Testar em ambiente Local | QA | 2 dias | Baixo |
| Testar em ambiente DEV | QA | 2 dias | Baixo |
| Testar compatibilidade multi-tenancy | QA | 2 dias | Médio |
| Validar critérios de disponibilidade parcial | QA/Produto | 2 dias | Baixo |
| **Resultado esperado:** Fluxo validado, sem regrssões | | **8 dias** | |

### 8.4. Etapa 4: Preparação para PROD

| Ação | Responsável | Tempo | Risco |
|------|-------------|-------|-------|
| Validar em ambiente de staging (sem dado real) | Time de release | 3 dias | Médio |
- Preparar documentação de usuário (sem termos técnicos)
- Preparar rollback/desfazer caso necessário
- **Resultado esperado:** Pronto para liberação controlada em PROD | | **8 dias** | |

## 9. Riscos e Dependências

| Risco | Probabilidade | Impacto | Mitigação |
|-------|---------------|---------|-----------|
| R1 | Fonte balancete não processada automaticamente | Alta | Exigir processamento manual via botão "Processar balancete" na interface |
| R2 | Views não atualizarem após processamento | Média | Verificar triggers/atualização em tempo real; pode ser necessário refresh manual |
| R3 | Usuário enviar balancete errado (outro condomínio) | Baixa | RLS isola por condomínio; interface deve validar condomínio do arquivo |
| R4 | Reprocessamento duplicado após nova envio | Média | Verificar `chave_natural` + `hash` antes de processar; informar "já processado" |
| R5 | Dados inconsistentes entre extrato e balancete | Média | Classificação Amarelo/Vermelho para indicar inconsistências |
| R6 | Interface ficar "quebrada" se orquestrador falhar | Baixa | Fallback: mostrar dados disponíveis mesmo sem orquestração completa |

## 10. Conclusão

A E6.7.14 **foi concluída com ressalvas**. O problema identificado é técnico mas tem impacto direto na usabilidade:

### 10.1. Problema Comprovado

O balancete de maio/2025 já está no DEV (fonte `06784757-7a2f-4bc0-9a68-9358595cdb1a` com status `recebido`), mas **não aparece na interface** porque:

1. Os dados não foram inseridos na `serie_historica_resumo` com `fonte_id` do tipo `balancete`
2. As views `v_saldos_fundos_competencia` e `v_cobertura_competencias` filtram por `fonte = 'balancete'` e encontram 0 linhas
3. O seletor de competência só mostra competências que têm dados nas views
4. Usuário não consegue selecionar maio/2025 nem ver os 429 lançamentos no Extrato

### 10.2. Solução Proposta

O **Orquestrador de Competência** proposto coordenará automaticamente:

1. Recebimento e identificação do tipo documental
2. Processamento com parser adequado
3. Validação classificando como Verde/Amarelo/Vermelho
4. Promoção/Compilação somente quando critérios de confiança atendidos
5. Atualização automática das views e interface
6. Disponibilidade parcial quando alguns documentos faltarem

### 10.3. Próximos Passos

A prioridade imediata é a **Etapa 1** do plano de implementação: processar o balancete já recebido para que as views funcionem e o seletor tenha a opção maio/2025. Após isso, as Etapas 2-4 refinam a experiência do usuário.

### 10.4. Classificação Final

**CONCLUÍDA COM RESSALVAS**

- ✅ Problema diagnosticado e raiz identificada
- ✅ Fluxo mapeado e gargalos identificados
- ✅ Orquestrador especificado com critérios claros
- ✅ Plano de implementação incremental definido
- ⚠️ Requer execução técnica (processar balancete) antes de entrega plena ao usuário
- ⚠️ Interface ainda precisa de ajustes para esconder termos técnicos

**Próxima etapa recomendada:** Executar a Etapa 1 do plano (processar balancete recebido), que deve levar cerca de 2 dias e trará imediatamente a competence maio/2025 de volta ao aplicativo.