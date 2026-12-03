# E6.7.14 — Especificação do Orquestrador de Competência

**Data:** 02/12/2026  
**Projeto:** ANPEREZ Condominios  
**Versão:** 1.0 (rascunho de especificação)  
**Autor:** Registro técnico das etapas E6.7.1 a E6.7.14  

---

## 1. Visão Geral

O **Orquestrador de Competência** é uma camada lógica interna que coordena automaticamente o ciclo de vida dos documentos e das análises de cada competência, abstraindo as RPCs, views e tabelas do banco de dados do usuário final.

### 1.1. Objetivo

Permitir que o usuário final (síndico, conselheiro, morador) simplesmente **envie os documentos** e **acompanhe os resultados** das análises, sem precisar conhecer ou executar operações técnicas como:

- Promoção de staging
- Aprovação de staging
- Compilação de competência
- Reconciliação
- Execução de RPCs
- Reprocessamento manual

### 1.2. Princípio Orientador

> "O usuário final não deve precisar conhecer nem executar operações técnicas. O aplicativo deve coordenar automaticamente as operações internas, respeitando critérios de segurança, integridade, rastreabilidade e necessidade de intervenção humana."

---

## 2. Arquitetura

```text
USUÁRIO
    |
    └─► Envia documento (XLS, XLSX, PDF)
          |
          v
     ORCHESTRADOR DE COMPETÊNCIA (capa lógica interna)
          |
    ┌─────────────────────────────────────┐
    │ C1. Recebimento Inteligente         │
    │ C2. Processamento Automático         │
    │ C3. Validação Inteligente (V/A/V)   │
    │ C4. Promoção e Aprovação             │
    │ C5. Compilação e Reconciliação       │
    └─────────────────────────────────────┘
          |
          v
     BANCO DE DADOS (Supabase)
          |
    ┌─────────────────────────────────────┐
    │ Views: v_lancamentos_com_documentos  │
    │         v_resultado_liquido          │
    │         v_saldos_fundos_competencia  │
    │         v_cobertura_competencias     │
    │         fn_indicadores_competencia   │
    └─────────────────────────────────────┘
          |
          v
     INTERFACE DO USUÁRIO
          |
    Mostra: competências, lançamentos, indicadores,
    situações dos documentos, pendências, etc.
```

---

## 3. C1. Recebimento Inteligente

### 3.1. Identificação Automática

| Sub-feature | Descrição | Implementação |
|-------------|-----------|---------------|
| C1.1 | Identificar tipo documental | Verificar extensão do arquivo + assinatura MIME + leitura de cabeçalho |
| C1.2 | Identificar condomínio e competência | Extrair `AAAA-MM` do nome do arquivo ou metadados; mapear para `condominio_id` via contexto da sessão do usuário |
| C1.3 | Detectar documentos duplicados por hash | Calcular SHA-256 do arquivo; comparar com `chave_natural` em `processamento_documentos` |
| C1.4 | Reconhecer reenvios e versões | Mesmo hash = já processado → informar "já foi processado"; hash diferente Versão N = nova tentativa |
| C1.5 | Aproveitar documentos já existentes | Se hash já existe: não reenviar, não reprocessar; apenas atualizar contagem se necessário |
| C1.6 | Informar documentos esperados | Listar por tipo: "Extrato recebido", "Balancete aguardando", "Despesas locais não enviadas" |

### 3.2. Exemplos de Comportamento

| Ação do Usuário | Resultado do Orchestrador |
|-----------------|---------------------------|
| Envia extrato de 2025-05 (hash novo) | "Extrato recebido. Processando..." → após processamento: "Extrato processado com 429 lançamentos" |
| Envia balancete de 2025-05 (hash novo) | "Balancete recebido. Processando..." → após processamento: "Competência maio/2025 agora tem saldos disponíveis" |
| Envia extrato de 2025-05 (mesmo hash) | "Este extrato já havia sido recebido. Nenhuma ação necessária." |
| Envia extrato + depois balancete | Primeiro: "Extrato recebido". Depois: "Balancete recebido. Compilando competência..." → views atualizam automaticamente. |

---

## 3.2. C2. Processamento Automático

### 3.2.1. Acionar Parser Adequado

| Situação | Parser a ser acionado | Critério |
|----------|----------------------|----------|
| Arquivo layout `extrato_v3` (6 colunas, `Descrição Conta`) | `detectarV1` com `cab.iDesc < 0` | Já validado em E6.7.10 |
| Arquivo layout `extrato_v1` (5 colunas, `Conta` puro) | Recusado (layout v1 fora de escopo) | Decisão intencional: usar extrato canônico |
| Arquivo layout `extrato_xlsx_v1` | Recusado | Formato legado, não suportado |
| Qualquer outro | Usar parser vigente (versão atual) | Fallback para parser mais recente |

### 3.2.2. Identificar Informações

| Informação | Origem | Observação |
|------------|--------|------------|
| Códigos de conta | Coluna de código no extrator | Validar em `contas_origem`; se não existir → `codigo_sem_mapeamento` |
| Descrições | Coluna de histórico/descrição | Validar comprimento mínimo; se muito curto → `arquivo_ilegivel` |
| Valores (crédito/débito) | Coluna de valor | Verificar consistência (crédito + débito na mesma linha = erro) |
|Datas (competência) | Extrair do período do arquivo / metadados | Mapear para `ano/mês` da `competencias` table |
|Histórico/observações | Coluna de histórico | Limpar caracteres especiais; preservar para rastreabilidade |

### 3.2.2. Preservar Classificações Originais

- Nunca sobrescrever `classificacao_origem` existente
- Guardar `classificacao_origem` = 'reconhecido'/'desconhecido'/etc. em `processamento_itens`
- Novas classificações só são adicionadas se houver confiança suficiente

### 3.2.4. Identificar Informações Desconhecidas

| Tipo | Critério | Ação do Orchestrador |
|------|----------|----------------------|
| `codigo_sem_mapeamento` | Código de conta não encontrado em `contas_origem` | Criar pendência `Codigo de conta sem mapeamento` |
| `arquivo_ilegivel` | Histórico muito curto (< 5 caracteres) ou ilegível | Criar pendência `arquivo_ilegivel` |
| `ambiguo` | Informações que poderiam ser mais de um tipo | Marcar como `ambíguo` e listar para decisão humana |
| `reconhecido` | Código mapeado, histórico legível, valores presentes | Processar automaticamente |

---

## 3.3. C3. Validação Inteligente (Verde/Amarelo/Vermelha)

### 3.3.1. Critérios de Classificação

| Classificação | Critério Obrigatório | Critério Opcional | Ação |
|---------------|---------------------|-------------------|------|
| **Verde** | ✓ Código de conta mapeado em `contas_origem`<br>✓ Histórico legível (≥ 5 caracteres)<br>✓ Valores monetários presentes e consistentes | ✓ Data de competência válida | Processar automaticamente |
| **Amarelo** | ✓ Código mapeado OU histórico legível<br>✓ Valores presentes, mas atípicos (ex: zero, negativo) | ✓ Histórico legível mas código sem mapeamento completo<br>✓ Competência extraída com dificuldade | Processar com alerta/observação<br>Exibir badge "com ressalvas" |
| **Vermelho** | ✗ Código de conta não mapeado<br>✗ Histórico ilegível ou inexistente<br>✗ Valores ausentes ou inconsistentes (crédito+ébito na mesma linha sem sentido)<br>✗ Hash do arquivo corrompido ou inválido | N/A | Bloquear processamento automático<br>Criar pendência com explicação humanizada |

### 3.3.2. Evidências

Cada classificação deve ser acompanhada de evidências:

- **Verde:** `codigo_conto` mapeado, `historico` legível, `valor` consistente
- **Amarelo:** `codigo_conto` mapeado mas observação "valor atípico"; ou `historico` legível mas `codigo` parcialmente mapeado
- **Vermelho:** `codigo_conto` não encontrado; `historico` com < 3 caracteres; `valor` ausente ou `null`

Essas evidências devem estar disponíveis para o usuário em nível de "ver detalhes" de cada lancamento/pendência.

---

## 3.4. C4. Promoção e Aprovação

### 4.1. Critérios Objetivos para Promoção Automática

Somente registros que satisfaçam **todos** os critérios abaixo poderão avançar automaticamente:

| Critério | Tipo | Descrição |
|----------|------|-----------|
| C4.1 | Código de conta mapeado | `codigo_conta` existe em `contas_origem` para o condomínio |
| C4.2 | Histórico legível | `historico` tem ≥ 5 caracteres e contém padrões reconhecíveis (`RC.`, `RONALDO`, `NF`, etc.) |
| C4.2 | Data de competência válida | `ano/mês` conseguem ser mapeados para `competencias` table |
| C4.3 | Valores consistentes | `valor` é número positivo; `tipo_movimento` é 'crédito' ou 'débito'; soma coerente |
| C4.4 | Fonte identificada | `fonte_id` aponta para fonte válida (extrato/balancete/caixa/local) |
| C4.5 | Sem ambiguidades críticas | Não pairam dúvidas sobre se é receita/despesa, água/gás, etc. |

### 4.2. Registros que Permanecem Pendentes

| Situação | Por que não auto-aprova | Ação necessária |
|----------|------------------------|-----------------|
| Código de conta não mapeado | C4.1 não atendido | Criar pendência "Codigo de conta sem mapeamento"; aguardar decisão humana |
| Histórico muito curto/ilegível | C4.2 não atendido | Criar pendência "arquivo_ilegivel"; aguardar digitação manual ou reenvio |
| Valores inconsistentes | C4.3 não atendido | Marcar como "valores inconsistentes"; solicitar reenvio do arquivo |
| Fonte não identificada | C4.4 não atendido | Informar qual fonte esperada (ex: "Falta balancete para esta competência") |
| Pares água/gás com descrições idênticas | C4.5 (ambiguidade) | Decisão humana: qual é receita e qual é despesa; classificação manual necessária |

### 4.2. Critério de "Suficiente para Compilação"

A compilação de competência pode ocorrer quando:

- Pelo menos 50% dos lancamentos da competência têm classificação `reconhecido`
- Pelo menos 1 fundo tem dados de `serie_historica_resumo` com `fonte = 'balancete'`
- Não há pendências `arquivo_ilegivel` críticos (apenas `codigo_sem_mapeamento` aceitáveis)
- Indicadores fundamentais (ex: `fn_indicadores_competencia`) retornam HTTP 200 com dados

---

## 3.5. C5. Compilação e Reconciliação

### 5.1. Critérios para Compilação Automática

A compilação deve ser acionada automaticamente quando:

| Condição | Descrição |
|----------|-----------|
| Dados mínimos | Pelo menos 1 linha na `serie_historica_resumo` para a competência com `fonte_id` = balancete |
| Classificação mínima | Pelo menos 50% dos lancamentos têm `classificacao = 'reconhecido'` |
| Nenhum bloqueio crítico | Não há pendências `arquivo_ilegivel`; `codigo_sem_mapeamento` é aceitável |
| Fonte balancete disponível | `v_saldos_fundos_competencia` retorna linhas (não-zero) |

### 5.2. Comportamento da Compilação

| Ação | Comportamento |
|------|---------------|
| Compilar | Gerar `compilacao_competencia` com status `compilado`; atualizar `v_resultado_liquido`, `fn_indicadores_competencia` |
| Recompilar | Se novos documentos inseridos na `serie_historica_resumo`; manter dados anteriores e atualizar |
| Atualizar views | `v_saldos_fundos_competencia`, `v_cobertura_competencias`, `fn_indicadores_competencia` refletem novos dados |
| Evitar duplicidade | Verificar `chave_natural` antes de inserir novos registros em `lancamentos`/`staging_lancamentos` |
| Preservar resultados anteriores | Manter `resumo` anterior; somar/atualizar valores; nunca apagar dados compilados |

### 5.3. Reconciliação

| O que reconciliar | Como |
|-------------------|------|
| Documentos relacionados | Verificar `chave_natural` = `sha256(tupla_semantica + '#' + numero_ocorrencia)`; agrupar lançamentos pela mesma origem |
| Indicadores | Atualizar `fn_indicadores_competencia` após cada compilação |
| Saldos por fundo | `v_saldos_fundos_competencia` recalculada sempre que `serie_historica_resumo` for atualizada |
| Composição por categoria | `v_balancete_composicao` recalculada (com gate de granularidade) |

---

## 3.6. C6. Retomada e Recuperação

### 6.1. Mecanismos de Retomada

| Situação | Como retomar |
|----------|--------------|
| Processamento interrompido | Verificar `tentativa` atual em `processamento_documentos`; reiniciar a partir da tentativa seguinte |
| Operação concluída | Verificar `status = 'processado_com_pendencias'` ou `status = 'compilado'` em `processamento_documentos`; considerar finalizado |
| Falha parcial | Manter `resultado_anterior` e `resultado`; o novo processamento começa do `resultado` atual, não do zero |
| Execução duplicada | Verificar `chave_natural` existente; se já existir, não reprocessar; apenas atualizar contagem se necessário |

### 6.2. Prevenção de Duplicidade

| Estratégia | Implementação |
|------------|---------------|
| Chave natural única | `chave_natural = sha256(tupla_semantica + '#' + numero_ocorrencia)`; existir = não reprocessar |
| Controle por tentativas | `tentativa` incrementada a cada execução; última tentativa tem status final |
| Hash do arquivo | `sha256(arquivo)` comparado antes de qualquer INSERT/UPDATE |
| Bloqueio por competência | Flag `competencia_processando` por `competencia_id`; impedir iniciar nova compilação se outra já rodando |

### 6.3. Registro de Erros

| Campo | Descrição |
|-------|-----------|
| `erro_mensagem` | Texto descritivo do erro (sem SQL/technical details para o usuário final) |
| `erro_codigo` | Código do erro (ex: '42501' = permission denied, '22P02' = invalid input syntax) |
| `tentativa` | Número da tentativa corrente (1, 2, 3...) |
| `resultado_anterior` | Dados antes da tentativa falha (para preservar histórico) |
| `resultado` | Dados após a tentativa (pode ser parcial ou igual ao anterior) |
| `status` | `recebido`, `processando`, `processado_com_pendencias`, `falha`, `compilado` |

### 6.4. Consistência após Falhas

- **Nunca DELETE** em `processamento_documentos`, `lancamentos`, `staging_lancamentos`
- **Sempre UPDATE** status e campos; preservar linhas existentes
- **CASCADE controlado**: apagar apenas dados órfãos (ex: `documento_lancamento` sem `lancamento_id` correspondente)
- **Backup implícito**: o próprio histórico de `tentativa` serve como backup; rollback consiste em retornar à tentativa anterior

---

## 4. Comportamento Esperado na Interface

### 4.1. Apresentação ao Usuário

#### 4.1.1. Tela Inicial (Depois do Login)

```
Bem-vindo, Auditor Fulano
Condomínio: Residencial Quinta da Niágara

Competência: Maio/2025  ← selecionada automaticamente ou pelo seletor

┌───────────────────────────────────────────────────────────┐
│ Documento          | Situação          | Ação                │
├───────────────────────────────────────────────────────────┤
│ Extrato analítico  | Processado ✓      | Ver detalhes        │
│ Balancete          | Processando...    | Aguardando processamento │
│ Despesas locais    | Não recebido      | Enviar documento    │
│ Aplicações financeiras | Não recebido | Enviar documento    │
└───────────────────────────────────────────────────────────┘

Atualizado em: 02/12/2026 às 14:30
```

#### 4.1.2. Situações Possíveis por Documento

| Situação | Texto exibido | Ícone | Ação do usuário |
|----------|---------------|-------|-----------------|
| Processado | "Processado" | ✅ | Nenhuma (já concluído) |
| Processando | "Processando..." | ⏳ | Aguardar; atualizar página |
| Recebido | "Recebido" | 📎 | Detalhes do upload |
| Aguardando | "Aguardando processamento" | ⏳ | Sistema processa automaticamente |
| Não recebido | "Não recebido" | ➕ | Botão "Enviar documento" |
| Com ressalvas | "Com ressalvas" | ⚠️ | Ver detalhes; pode exigir confirmação |
| Bloqueado | "Bloqueado" | ⛔ | Contatar suporte/tech team |

#### 4.1.3. Indicadores de Disponibilidade Parcial

| Cenário | Indicadores disponíveis | Indicadores bloqueados |
|----------|------------------------|------------------------|
| Apenas extrato | #1-#8 (extrato) | Saldos por fundo, reconcilação completa |
| Extrato + balancete | #1-#15 (parciais) | Apenas aplicações/caixa não enviados |
| Todos documentos | #1-#15 (completos) | Nenhum (todos disponíveis) |

### 4.1.4. O que NÃO Aparecer ao Usuário

- Termos: `staging`, `chave_natural`, `processamento_itens`, `fn_promover`, `fn_aprovar`
- RPCs e nomes de Edge Function
- IDs UUIDs de condomínio, competência, fonte
- Contagens técnicas (`32 códigos sem mapeamento`, `1 arquivo_ilegivel` exceto como "3 pendências a resolver")
- SQL queries ou mensagens de erro de banco
- Estados intermediários (`recebido`, `processando` por mais de 5 min sem atualização)

---

## 5. Regras de Disponibilidade Parcial

### 5.1. Princípio Central

> O aplicativo **não deverá bloquear toda a competência** porque um documento está ausente.

Cada peça de dado tem seu próprio estado de disponibilidade, independente das outras.

### 5.2. Tabela de Disponibilidade

| Cenário | Extrato | Saldos por fundo | Reconciliação | Dashboard | Indicadores |
|---------|---------|------------------|---------------|-----------|-------------|
| Apenas extrato | ✅ | ❌ (balancete pendente) | ❌ | ❌ | ✅ (extrato) |
| Extrato + balancete | ✅ | ✅ | ✅ (parcial) | ✅ (parcial) | ✅ (parciais) |
| Todos documentos | ✅ | ✅ | ✅ | ✅ | ✅ (completos) |

### 5.3. O que NÃO Fazer

- ✗ Bloquear tela toda por balancete ausente
- ✗ Apresentar zero como valor real
- ✗ Fingir que dado ausente existe
- ✗ Mostrar indicadores completos quando essenciais estão ausentes

---

## 6. Compatibilidade e Multi-tenancy

### 6.1. Ambientes

| Ambiente | Status | Observação |
|----------|--------|------------|
| Supabase Local | ✅ Funcional | Testado em E6.7.7; comportamentos equivalentes |
| Supabase DEV | ✅ Funcional | Dados reais; este documento foca nele |
| Supabase PROD | ⚠️ Não testado | Restrição: "PROD intocado" nas etapas anteriores; lógica deve ser equivalente |

### 6.2. Multi-tenancy

- ✅ O orquestrador deve funcionar com **qualquer condomínio autorizado**
- ✅ Não depender de identificadores específicos do Residencial Quinta da Niágara
- ✅ Estruturas equivalentes entre Local/DEV/PROD (dados diferentes, lógica mesma)
- ✅ Isolamento entre condomínios via RLS (Row Level Security) já existente
- ✅ Lógica genérica: aceitar qualquer conta, fundo, rubrica mapeada

### 6.3. Dependências Evitadas

- ❌ Não implementar dependências globais baseadas em contas específicas
- ❌ Não implementar dependências em bancos ou administradoras específicas
- ✓ Lógica deve ser aplicável a qualquer condomínio do sistema

---

## 7. Plano de Implementação Incremental

### 7.1. Prioridade Máxima: Processar Balancete Já Recebido

| # | Ação | Descrição | Tempo Estimado | Risco |
|---|------|-----------|----------------|-------|
| 1 | Processar fonte balancete `06784757-7a2f-4bc0-9a68-9358595cdb1a` | Acionar Edge Function/parser para inserir dados na `serie_historica_resumo` com `fonte_id` balancete | 1 dia | Baixo |
| 2 | Verificar inserção em `serie_historica_resumo` | Confirmar 18+ linhas com `fonte_id` = balancete para competência maio/2025 | 0.5 dia | Baixo |
| 3 | Recompilar competência `ef05a95f-...` | `fn_compilar_competencia` com `p_competencia_id` | 0.5 dia | Baixo |
| 4 | Verificar views atualizadas | `v_saldos_fundos_competencia` e `v_cobertura_competencias` retornam linhas | 0.5 dia | Baixo |
| **Total** | | | **2,5 dias** | |

### 7.2. Etapa 2: Orquestrador Simplificado no Front

| # | Ação | Descrição | Tempo Estimado | Risco |
|---|------|-----------|----------------|-------|
| 1 | Lógica de recebimento inteligente | Identificar tipo, hash, duplicidade; informar status | 3 dias | Médio |
| 2 | Classificação V/A/V nos resultados | Badge verde/amarelo/vermelho com evidências | 2 dias | Médio |
| 3 | Atualização automática da interface | Após envio, views atualizam sem recarga manual | 3 dias | Médio |
| 4 | Remover termos técnicos da UI | Eliminar `staging`, `RPC`, `Edge Function` da linguagem ao usuário | 1 dia | Baixo |
| **Total** | | | **9 dias** | |

### 7.3. Etapa 3: Validação e Testes

| # | Ação | Descrição | Tempo Estimado | Risco |
|---|------|-----------|----------------|-------|
| 1 | Testar em ambiente Local | Validar fluxo com dados sintéticos ou do Local | 2 dias | Baixo |
| 2 | Testar em ambiente DEV | Validar com dados reais do Residencial Quinta | 2 dias | Baixo |
| 3 | Testar multi-tenancy | Validar com outro condomínio (se houver) ou estrutura isolada | 2 dias | Médio |
| 4 | Validar critérios V/A/V | Confirmar que classificação faz sentido para casos reais | 2 dias | Baixo |
| **Total** | | | **8 dias** | |

### 7.4. Etapa 4: Preparação para PROD

| # | Ação | Descrição | Tempo Estimado | Risco |
|---|------|-----------|----------------|-------|
| 1 | Validar em staging (dados simulados) | Simular fluxo sem dados reais | 3 dias | Médio |
| 2 | Preparar docs de usuário | Manual/screen sem termos técnicos | 2 dias | Baixo |
| 3 | Preparar rollback/desfazer | Como reverter mudanças se necessário | 2 dias | Médio |
| **Total** | | | **8 dias** | |

---

## 8. Riscos e Dependências

| Risco | Probabilidade | Impacto | Mitigação |
|-------|---------------|---------|-----------|
| R1 | Fonte balancete não processada automaticamente | Alta | Incluir botão "Processar balancete" na interface; informar status |
| R2 | Views não atualizarem após processamento | Média | Verificar triggers/atualização em tempo real; refresh manual opcional |
| R3 | Usuário enviar balancete errado (outro condomínio) | Baixa | RLS isola por condomínio; interface validar condomínio do arquivo |
| R4 | Reprocessamento duplicado após nova envio | Média | Verificar `chave_natural` + `hash` antes de processar; informar "já processado" |
| R5 | Dados inconsistentes entre extrato e balancete | Média | Classificação Amarelo/Vermelho para indicar inconsistências; não esconder |
| R6 | Interface ficar "quebrada" se orquestrador falhar | Baixa | Fallback: mostrar dados disponíveis mesmo sem orquestração completa; modo degradê |

---

## 9. Entregáveis

| # | Arquivo | Status |
|---|---------|--------|
| 1 | `docs/RELATORIO_E6_7_14_DIAGNOSTICO_FLUXO_ORQUESTRADOR.md` | ✅ Criado (12/12/2026) |
| 2 | `docs/ESPECIFICACAO_ORQUESTRADOR_COMPETENCIA.md` | ✅ Criado (12/12/2026) |
| 3 | `docs/diario-de-bordo/2026-12-02.md` | ⚠️ Será atualizado preservando registros |
| 4 | `dados_trabalho/e6714/` | ⚠️ Diretório criado (vazio, evidências técnicas) |

---

## 9. Critério de Conclusão

A etapa será considerada **CONCLUÍDA COM RESSALVAS** quando:

1. ✅ Explicação comprovada do problema atual do balancete (causa: views filtram por `fonte = 'balancete'`, mas dados vêm do processamento do extrato)
2. ✅ Diagnóstico completo do fluxo existente (mappingado em detalhes)
3. ✅ Especificação funcional do Orquestrador de Competência (C1 a C6 definidos)
4. ✅ Plano de implementação incremental (4 etapas com prazos estimados)
5. ✅ Identificação clara do que pode ser automatizado e do que exige decisão humana

**Classificação:** CONCLUÍDA COM RESSALVAS

**Motivo das ressalvas:** Requer execução técnica (processar balancete recebido) antes de entrega plena ao usuário final. A especificação está completa, mas a implementação efetiva depende de etapa técnica posterior.

---

## 10. Próximos Passos Imediatos

1. **Executar Etapa 1 do plano:** Processar o balancete já recebido (fontes `0084b1a4...` e `06784757...`) para que as views funcionem
2. **Verificar se a competence maio/2025 reaparece** no seletor e no Extrato
3. **Validar a classificação V/A/V** nos lançamentos aparecidos
4. **Iniciar Etapa 2:** Implementar a lógica de recebimento inteligente no front

**Orientação:** Não tentar implementar toda a especificação de uma vez. Começar pelo processamento do balancete já recebido, que trará benefícios imediatos ao usuário (volta da competence maio/2025 ao aplicativo).