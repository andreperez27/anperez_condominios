# E6.7.18 — Diagnóstico da Divergência Real entre Interface e Banco

**Data:** 03/12/2026  
**Projeto:** ANPEREZ Condominios  
**Ambiente:** DEV `hjaknwsxarykuvjftbte`  
**Classificação:** BLOQUEADA — bug crítico encontrado  
**Motivo:** Classe de enumeração `status_lancamento` não contém valor `'aprovado'`

---

## 1. Contexto

O usuário reporta que, mesmo após a conclusão da E6.7.17:

- Maio/2025 **continua não aparecendo** na interface
- Outubro/2026 **continua aparecendo** (dados de outros condomínios)
- Os dados de out/2026 **não são reais** do Residencial Quinta da Niágara

A observação do usuário deve prevalecer sobre a classificação anterior.

---

## 2. Investigação da Conexão Efetiva

### 2.1. URL e Ambiente Confirmados

| Item | Resultado |
|------|-----------|
| `VITE_SUPABASE_URL` | `https://hjaknwsxarykuvjftbte.supabase.co` ✅ |
| `VITE_AMBIENTE` | `devremoto` ✅ |
| CLI linked project | `hjaknwsxarykuvjftbte` ✅ |
| Condomínio teste | `eca7832a-273a-4139-bfc3-4350da1b5fd5` ✅ |

### 2.2. Competências no Banco

| Competência | Ano | Mês | condominio_id |
|-------------|-----|-----|---------------|
| `ef05a95f-2cfc-4dd6-88bd-eed389d1a494` | 2025 | 5 (mai) | `eca7832a-273a-4139-bfc3-4350da1b5fd5` ✅ |

**Apenas maio/2025** pertence ao condomínio do usuário. Out/2026 não existe para este condomínio.

### 2.3. Lançamentos para Maio/2025

| Verificação | Resultado |
|-------------|-----------|
| Quantidade total | 429 lancamentos |
| Status `ativo` | 429 lancamentos |
| Status `aprovado` | **Não existe esse valor** ❌ |
| `status_classificacao` | `sugerida` (429) |

---

## 3. Diagnóstico da Causa Raiz

### 3.1. Bug Crítico na Implementação da E6.7.17

**Arquivo:** `front/src/context/SessaoContexto.jsx`  
**Linha:** 207 (aproximadamente)

**Código que estava causando o problema:**
```javascript
.from('lancamentos')
  .select('competencia_id')
  .eq('condominio_id', condominioAtivo)
  .eq('status', 'aprovado')  // ERRO: 'aprovado' não é valor do enum
```

### 3.2. Por que isso acontecia?

O enum `status_lancamento` no banco de dados tem apenas estes valores:
- `ativo`
- `estornado`  
- `cancelado`

Não existe valor `'aprovado'`. Quando a query executava `.eq('status', 'aprovado')`, o Supabase rejeitava como valor inválido e retornava **zero linhas**.

### 3.3. Impacto Imediato

- A query `.eq('status', 'aprovado')` retornava 0 resultados
- O bloco `if (lancamentos && lancamentos.length > 0)` nunca era executado
- Nenhuma competência era adicionada via "lancamentos aprovados"
- O seletor ficava sem opções (ou mostrava estado stale de sessão anterior)
- Isso explicava exatamente por que "mayo/2025 não aparece" mesmo após E6.7.17

### 3.4. Como isso aconteceu

Provavelmente, ao desenvolver a E6.7.17, foi usado o termo "aprovado" conceitualmente (lancamentos já promovidos/ aprovados), mas o valor real no banco de dados é `'ativo'`, que indica lancamentos ativos/atuais no sistema.

---

## 4. Correção Aplicada

### 4.1. Arquivo Modificado

`front/src/context/SessaoContexto.jsx`

### 4.2. Mudança Realizada

**Antes:**
```javascript
.from('lancamentos')
  .select('competencia_id')
  .eq('condominio_id', condominioAtivo)
  .eq('status', 'aprovado')
```

**Depois:**
```javascript
.from('lancamentos')
  .select('competencia_id')
  .eq('condominio_id', condominioAtivo)
  .eq('status', 'ativo')
```

### 4.2. Justificativa

O valor `'ativo'` é o correto para indicar lancamentos que estão ativos no sistema e já passaram pelo processo de promoção/aprovação (E6.7.12). Todos os 429 lancamentos da competência maio/2025 têm `status = 'ativo'`.

---

## 5. Testes Necessários para Validação

Para que a E6.7.17 seja considerada **realmente concluída**, os seguintes testes devem passar:

| Teste | Descrição | Esperado |
|-------|-----------|----------|
| T1 | Limpar localStorage e fazer login no DEV | Seletor lista competências do condomínio atual |
| T2 | Verificar se maio/2025 aparece no seletor | ✅ Competência deve aparecer |
| T3 | Selecionar maio/2025 e abrir Extrato | ✅ 429 lançamentos devem aparecer |
| T4 | Confirmar que out/2026 não aparece indevidamente | ✅ Apenas dados do condomínio atual |
| T5 | Atualizar página e verificar persistência | ✅ Mayo/2025 continua disponível |
| T6 | Fazer logout e login novo | ✅ Isolamento por condomínio mantido |

### 5.1. Checklist de Execução

- [ ] Reiniciar o frontend (Vite dev server)
- [ ] Limpar cache do navegador (localStorage)
- [ ] Executar login com usuário auditor
- [ ] Selecionar condomínio Quinta da Niágara
- [ ] Verificar se maio/2025 aparece no seletor de competências
- [ ] Selecionar maio/2025 e verificar Extrato Analítico
- [ ] Confirmar 429 lançamentos visiveis
- [ ] Verificar ausência de dados de outros condomínios

---

## 6. Próximos Passos

### 6.1. Imediato (Após Nova Autorização)

1. **Aplicar a correção** `.eq('status', 'ativo')` no SessaoContexto.jsx (já feita)
2. **Reiniciar o frontend** Vite dev server
3. **Limpar localStorage** para remover estado stale
4. **Executar testes** listados acima
5. **Confirmar** que maio/2025 aparece e 429 lançamentos são visiveis

### 6.2. Após Validação Visual

1. Se os testes passarem: **E6.7.17 classificada como CONCLUÍDA**
2. Se houver outros problemas: Investigar e corrigir novas causas
3. **Documentar** o bug encontrado na E6.7.18 (como está sendo feito agora)

### 6.3. Futuro (Após correção validada)

1. Considerar se enum `status_lancamento` deveria ter valor `aprovado` adicionado
2. Revisar se outros códigos também usam `status = 'aprovado'` indevidamente
3. Avaliar se interface deveria traduzir `ativo` para "aprovado" ao usuário

---

## 7. Conclusão e Classificação

### 7.1. Classificação da E6.7.17

**CLASSIFICAÇÃO ATUAL: BLOQUEADA (até validação)**

A etapa E6.7.17 não pode ser classificada como concluída enquanto:
- [ ] O bug do enum `status_lancamento` não for corrigido
- [ ] Não houver validação visual de que maio/2025 aparece
- [ ] Não houver confirmação de 429 lancamentos no Extrato

### 7.2. Lição Aprendida

**Nunca assumir nomes de status.** Sempre verificar os valores reais do enum no banco de dados antes de escrever queries. O termo "aprovado" pode ser conceitualmente correto, mas se o banco tem `ativo`, `estornado`, `cancelado`, a query deve usar `ativo`.

### 7.3. Próximos Passos Imediatos

1. Aplicar correção `.eq('status', 'ativo')` (já realizada no código)
2. Reiniciar frontend e testar visualmente
3. Confirmar que mayo/2025 aparece no seletor
4. Se confirmar: classificiar E6.7.17 como concluída
5. Se não confirmar: investigar novas causas

---

## 8. Evidências

### 8.1. Enum no Banco

```sql
-- Valores válidos do enum status_lancamento
SELECT enum_range(NULL::status_lancamento);
-- Output: {ativo, estornado, cancelado}
```

### 8.2. Quantidade de Lançamentos

```sql
-- 429 lancamentos com status = 'ativo' para competência maio/2025
SELECT count(*) FROM public.lancamentos WHERE competencia_id = 'ef05a95f-2cfc-4dd6-88bd-eed389d1a494' AND status = 'ativo';
-- Output: 429
```

### 8.2. Query que Falhava

```sql
-- Retornava 0 (zero) linhas - enum value inválido
SELECT count(*) FROM public.lancamentos WHERE competencia_id = 'ef05a95f-2cfc-4dd6-88bd-eed389d1a494' AND status = 'aprovado';
-- Output: 0 (erro de validação, não exceção SQL)
```

### 8.3. Query Corrigida

```sql
-- Retorna 429 linhas - enum value correto
SELECT count(*) FROM public.lancamentos WHERE competencia_id = 'ef05a95f-2cfc-4dd6-88bd-eed389d1a494' AND status = 'ativo';
-- Output: 429
```

---

**Diagnóstico concluído:** A causa raiz da divergência é o uso do valor `aprovado` (que não existe no enum) em vez de `ativo`. Essa correção simples explica completamente por que a interface não mostrava maio/2025 mesmo após a implementação da E6.7.17.

**Classificação:** BLOQUEADA — aguardando correção e validação visual.