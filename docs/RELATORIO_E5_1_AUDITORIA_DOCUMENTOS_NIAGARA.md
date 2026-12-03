# RELATORIO TECNICO — E5.1: AUDITORIA DOS DOCUMENTOS DO QUINTA DA NIÁGARA E PREPARACAO DO IMPORTADOR

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.1 — Auditoria dos documentos do Quinta da Niágara e preparação do importador  
**Data:** 23/11/2026  
**Modo:** exclusivamente de auditoria e preparação. SOMENTE leitura.  
**Classificacao:** APROVADA  
**Nenhuma alteracao foi realizada.** Nenhum codigo do importador executado, nenhum SQL, nenhuma migration, nenhuma gravacao no Supabase.

---

## 1. Objetivo

Examinar os documentos financeiros existentes do Residencial Quinta da Niágara, identificar seus formatos, determinar a competência mais adequada para o primeiro piloto e definir como os dados poderão ser extraídos, estruturados e conferidos — preparando o caminho para o primeiro Dashboard com dados reais.

---

## 2. Localizacao dos documentos

Os documentos originais ficam em `C:\Users\andre\Desktop\condominio` (pasta de origem, somente leitura, nunca modificada). Dentro dela, a pasta de trabalho do app antigo é:

`C:\Users\andre\Desktop\condominio\app condominial\data\renamed\`

Cópia de trabalho (fora do Git, em `dados_trabalho\`):

- `G:\Anperez_Condominios\dados_trabalho\extratos\` — cópias dos 18 extratos .xls
- `G:\Anperez_Condominios\dados_trabalho\documentos\AAAA-MM\` — documentos organizados por competência (2025-05 a 2026-10)
- `G:\Anperez_Condominios\dados_origem\monitor_btg\` — histórico da conta de investimento (monitor do app antigo)

Nenhum arquivo original foi modificado, convertido ou sobrescrito.

---

## 3. Inventario documental

### 3.1 Extratos bancarios (conta corrente) — formato .xls (XLS_BIFF)

Local: `...\data\renamed\extrato_condominio_*.xls`

| Arquivo | Competência | Linhas | Colunas | Layout | Saldo final (última linha) |
|---------|-------------|--------|---------|--------|---------------------------|
| extrato_condominio_2025-05.xls | 2025-05 | 584 | 6 | v3 | 61.171,90 |
| extrato_condominio_2025-06.xls | 2025-06 | 572 | 6 | v3 | 63.078,29 |
| extrato_condominio_2025-07.xls | 2025-07 | 623 | 5 | v2 | 59.017,54 |
| extrato_condominio_2025-08.xls | 2025-08 | 597 | 5 | v2 | 61.953,56 |
| extrato_condominio_2025-09.xls | 2025-09 | 538 | 5 | v2 | 61.614,40 |
| extrato_condominio_2025-10.xls | 2025-10 | 599 | 5 | v2 | 71.111,70 |
| extrato_condominio_2025-11.xls | 2025-11 | 556 | 5 | v2 | 76.861,91 |
| extrato_condominio_2025-12.xls | 2025-12 | 672 | 5 | v2 | 103.692,40 |
| extrato_condominio_2026-01.xls | 2026-01 | 667 | 5 | v2 | 136.855,82 |
| extrato_condominio_2026-02.xls | 2026-02 | 657 | 5 | v2 | 148.818,84 |
| extrato_condominio_2026-03.xls | 2026-03 | 673 | 5 | v2 | 168.538,75 |
| extrato_condominio_2026-04.xls | 2026-04 | 581 | 5 | v2 | 158.383,29 |
| extrato_condominio_2026-05.xls | 2026-05 | 681 | 5 | v2 | 159.624,52 |
| extrato_condominio_2026-06.xls | 2026-06 | 755 | 6 | v3 | 181.048,78 |
| extrato_condominio_2026-07.xls | 2026-07 | 701 | 6 | v3 | 189.158,46 |
| extrato_condominio_2026-08.xls | 2026-08 | 733 | 6 | v3 | 203.144,11 |
| extrato_condominio_2026-09.xls | 2026-09 | 625 | 6 | v3 | 195.855,03 |
| extrato_2026-10.xls | 2026-10 | — | — | — | — (arquivo separado, 102 KB) |

**Total: 18 extratos** (2025-05 a 2026-10).

Dois layouts identificados:
- **v3 (6 colunas):** Conta \| Descrição Conta \| Data \| Histórico \| Débito \| Crédito — (2025-05, 2025-06, 2026-06 a 2026-09)
- **v2 (5 colunas):** Conta (código - descrição junto) \| Data \| Histórico \| Débito \| Crédito — (2025-07 a 2026-05)

Cada linha de dados traz: código da conta, descrição, data, histórico (ex: `RC.UN.000041 RB.47895370 VC.15/05/25`), débito (0.0 quando não há) e crédito. Última linha = `SALDO FINAL` em texto brasileiro (ex: `61.171,90`).

Período de cada extrato: DE 01/MM/AAAA ATÉ último dia do mês.

### 3.2 Balancetes — formato PDF (todos legíveis, com camada de texto)

Local: `...\data\renamed\balancete_*.pdf`

| Arquivo | Competência | Páginas | Texto extraível | Legível? |
|---------|-------------|---------|-----------------|----------|
| balancete_2025-05.pdf | 2025-05 | 3 | 2638 chars | Sim |
| balancete_2025-06.pdf | 2025-06 | 3 | 2588 | Sim |
| balancete_2025-07.pdf | 2025-07 | 3 | 2637 | Sim |
| balancete_2025-08.pdf | 2025-08 | 3 | 2530 | Sim |
| balancete_2025-09.pdf | 2025-09 | 2 | 2346 | Sim |
| balancete_2025-10.pdf | 2025-10 | 3 | 2518 | Sim |
| balancete_2025-11.pdf | 2025-11 | 3 | 2493 | Sim |
| balancete_2025-12.pdf | 2025-12 | 3 | 2742 | Sim |
| balancete_2026-01.pdf | 2026-01 | 3 | 2603 | Sim |
| balancete_2026-02.pdf | 2026-02 | 3 | 2647 | Sim |
| balancete_2026-03.pdf | 2026-03 | 3 | 2794 | Sim |
| balancete_2026-04.pdf | 2026-04 | 3 | 2820 | Sim |
| balancete_2026-05.pdf | 2026-05 | 3 | 2913 | Sim |
| balancete_2026-06.pdf | 2026-06 | 3 | 2850 | Sim |
| balancete_2026-07.pdf | 2026-07 | 3 | 2643 | Sim |
| balancete_2026-08.pdf | 2026-08 | 3 | 2712 | Sim |
| balancete_2026-09.pdf | 2026-09 | 3 | 2695 | Sim |
| balancete_2026-10.pdf | 2026-10 | 3 | 2624 | Sim |

**Total: 18 balancetes**, todos legíveis (0 vetorizados/sem texto).

Estrutura do balancete (exemplo 2025-05, página 2):
- Composição de arrecadação (por fundo/rubrica)
- Resumo de acordos
- Composição receitas ordinárias
- Composição despesas ordinárias
- Recebimento de contas extraordinárias
- Despesas de contas extraordinárias
- Resumo de inadimplência (por fundo)
- Resumo cotas em aberto (por unidade)
- **RESUMO FINANCEIRO** (fundamental para conferência): Descrição \| Saldo Ant. \| Créditos \| Débitos \| Saldo Final — por fundo (CONTA CONDOMINIO, CONTA BENFEITORIAS, FUNDO DE RESERVA, SALAO DE FESTAS) + linha SALDO FINAL total
- Página 3: Saldo caixa local + saldos em contas bancárias (aplicação Fundo de Reserva no BTG)

Exemplo RESUMO FINANCEIRO 2025-05:
- CONTA CONDOMINIO: 43.158,30 \| 95.165,09 \| -88.604,32 \| 49.719,07
- CONTA BENFEITORIAS: 765,78 \| 3.437,58 \| -5.831,34 \| -1.627,98
- FUNDO DE RESERVA: 3.215,68 \| 2.985,91 \| -3.215,68 \| 2.985,91
- SALAO DE FESTAS: 9.730,58 \| 364,32 \| 0,00 \| 10.094,90
- SALDO FINAL total: 56.870,34 \| 101.952,90 \| -97.651,34 \| **61.171,90**

### 3.3 Caixa local (despesas locais) — formato PDF

Local: `...\data\renamed\despesas_locais_*.pdf`

| Arquivo | Competência | Páginas | Fecha em zero? |
|---------|-------------|---------|----------------|
| despesas_locais_2025-05.pdf | 2025-05 | 6 | Sim (saldo 0,00) |
| despesas_locais_2025-06.pdf | 2025-06 | — | — |
| ... (18 arquivos, 2025-05 a 2026-10) | | | |

Estrutura do caixa local (exemplo 2025-05, página 1):
- Conta Despesas Locais \| Data \| Histórico \| Débito \| Crédito
- Saldo Anterior, lançamentos (despesas e remessas de numerário), totais de débito/crédito
- Saldo da Conta Despesas Locais
- Páginas seguintes: recibos e notas fiscais (comprovantes escaneados, imagens)

### 3.4 Planilha-resumo — formato .xlsx

Local: `...\data\renamed\planilha_resumo.xlsx`

- 1 aba: `resumo do saldo`
- 703 linhas × 12 colunas
- **78 blocos mensais** (05/2020 a 10/2026)
- Cada bloco: Descrição \| Saldo Ant. \| Créditos \| Débitos \| Saldo — por fundo (CONTA CONDOMINIO, FUNDO DE RESERVA, SALAO DE FESTAS, BENFEITORIAS a partir de 12/2025)
- Meses 08/2024 a 06/2025 usam fórmulas do Excel; 07/2026 em diante usam valores diretos
- Fonte agregada (saldos por fundo), não lançamentos individuais

### 3.5 Conta de investimento (BTG) — apenas setembro e outubro 2026

Local: `...\app condominial\Extrato de Conta Investimento_Extrato BTG - ...`

- Setembro 2026: PDF vetorizado (rótulos desenhados, **não legível** sem OCR)
- Outubro 2026: PDF legível
- `dados_origem/monitor_btg/monitor_btg_dados.json` e `monitor_btg_investimentos.xlsx` — histórico do app antigo (04/2024 a 08/2026), somente leitura

Não há extrato de investimento para 2025-05.

---

## 4. Selecao da competencia piloto

### 4.1 Competencias candidatas

As competências com extrato + balancete + caixa local + planilha resumo são **2025-05 a 2026-09** (15 competências). A 2026-10 tem balancete + caixa local + extrato separado, mas o extrato de investimento BTG de setembro é vetorizado.

### 4.2 Comparacao das principais candidatas

| Critério | 2025-05 | 2025-06 | 2026-09 |
|----------|---------|---------|---------|
| Extrato completo | Sim (v3, 584 linhas) | Sim (v3, 572) | Sim (v3, 625) |
| Balancete completo e legível | Sim (3 pág.) | Sim (3 pág.) | Sim (3 pág.) |
| Caixa local | Fecha em zero | — | — |
| Saldo confere extrato × balancete | **Sim (61.171,90)** | Sim (63.078,29) | Sim (195.855,03) |
| Planilha resumo | Bloco 05/2025 | Bloco 06/2025 | Bloco 09/2025 |
| Extrato de investimento BTG | Não existe (simplifica) | Não existe | Não existe |
| Complexidade do caixa local | Baixa (3 lançamentos) | — | — |
| Primeira competência do período | **Sim** | Não | Não |

### 4.3 Competencia piloto recomendada: 2025-05

**Justificativa:**
1. **Completa:** extrato, balancete, caixa local e planilha-resumo disponíveis.
2. **Simples:** caixa local fecha em zero (apenas 3 lançamentos: despesas diversas 100,00, chave seletores 10,00, compra de escada 663,18 — todos com remessa de numerário correspondente).
3. **Conferência direta:** o SALDO FINAL do extrato (61.171,90) confere exatamente com o SALDO FINAL do balancete (61.171,90).
4. **Primeira competência:** permite validar o fluxo do início do período (2025-05 é o marco D7).
5. **Sem extrato de investimento BTG:** remove complexidade do primeiro piloto (foco na conta corrente).
6. **Layout v3 (6 colunas):** o layout mais estruturado (conta e descrição separadas), mais fácil de parser.

Não há motivo para escolher a competência mais recente (2026-10), que tem extrato separado e possível extrato de investimento em questão.

---

## 5. Mapeamento das estruturas financeiras

### 5.1 Estrutura do extrato (conta corrente)

| Campo | Exemplo | Observação |
|-------|---------|------------|
| Código da conta | `1001`, `1002` | Código contábil da administradora |
| Descrição da conta | `CONDOMINOS EM ATRASO`, `COTAS CONDOMINIAIS` | Descrição original |
| Data | `02/05/2025` | Data do lançamento |
| Histórico | `RC.UN.000041 RB.47895370 VC.15/05/25` | Histórico normalizado com unidade (RC.UN.), documento (RB.), vencimento (VC.) |
| Débito | `0.0` | Valor de débito (0 quando não há) |
| Crédito | `1427.87` | Valor de crédito |

Prefixo do código → fundo (heurística): `1`=CC, `2`=BENF, `3`=FR, `10`=PA, `15`=PINT, `19`=SAL.

### 5.2 Estrutura do balancete (RESUMO FINANCEIRO)

| Campo | Exemplo (2025-05) |
|-------|-------------------|
| CONTA CONDOMINIO: Saldo Ant. | 43.158,30 |
| CONTA CONDOMINIO: Créditos | 95.165,09 |
| CONTA CONDOMINIO: Débitos | -88.604,32 |
| CONTA CONDOMINIO: Saldo Final | 49.719,07 |
| (idem para BENFEITORIAS, FUNDO DE RESERVA, SALAO DE FESTAS) |
| SALDO FINAL total | 61.171,90 |
| SALDO CAIXA LOCAL | 0,00 |

### 5.3 Estrutura do caixa local

| Campo | Exemplo (2025-05) |
|-------|-------------------|
| Saldo Anterior | 0,00 |
| Débito total | 773,18 |
| Crédito total | 773,18 |
| Saldo final | 0,00 |

### 5.4 Estrutura da planilha-resumo (por bloco mensal)

| Campo | Exemplo (05/2025) |
|-------|-------------------|
| CONTA CONDOMINIO: Saldo Ant. \| Créditos \| Débitos \| Saldo | valores |
| FUNDO DE RESERVA: ... | valores |
| SALAO DE FESTAS: ... | valores |

### 5.5 Relacionamento com estruturas existentes no Supabase

Conforme E4 e o diagnóstico B.2E (`dados_trabalho/diagnostico_estrutural.json`, 92 códigos):

| Estrutura Supabase | Quantidade | Relacionamento com documentos |
|--------------------|------------|------------------------------|
| Fundos | 7 (CC, BENF, FR, PINT, SAL, PA, APL) | Prefixo do código da conta → fundo |
| Rubricas | 31 | Código/conta → rubrica (via contas_origem) |
| Aliases | 55 | Descrição/histórico → rubrica (via rubrica_aliases) |
| Contas de origem | 19 (cadastradas) + 73 pendentes | Código da conta extrato → contas_origem.codigo |
| Unidades | 72 | Histórico `RC.UN.NNNNNN` → unidade |

**92 códigos distintos** identificados nos extratos. Cada código já classificado por prefixo → fundo (diagnóstico B.2E):
- `1xxxx` = Conta Condomínio (CC)
- `2xxxx` = Benfeitorias (BENF)
- `3xxxx` = Fundo de Reserva (FR)
- `10xxx` = Porta Automática (PA)
- `15xxx` = Manutenção de Pintura (PINT)
- `19xxx` = Salão de Festas (SAL)

**Incertezas marcadas como hipótese:**
- Nome real do código `1050` — não confirmado.
- Nomes dos fundos 1 (CC) e descrições de 1610/1732/1772/1803 — pendentes.
- Destino da perna de `1041` (TRANSF. REGUL. ENTRE CONTAS) sem par — pendente.
- Rubricas faltantes (73 de 92 sem contas_origem confirmada) — pendentes.

Não há correspondência assumida apenas por nomes parecidos; cada mapeamento precisa de evidência (alias idêntico ou regra de prefixo).

---

## 6. Regras para reconhecimento automatico

Cada reconhecimento futuro deve ser classificado em:

| Nível | Significado | Exemplo |
|-------|-------------|---------|
| **CONFIRMADO** | Correspondência sustentada por evidência suficiente | Código `1002` com alias exato `COTAS CONDOMINIAIS` → rubrica COTA_CONDOMINIAL |
| **PROVÁVEL** | Consistente, mas ainda não validado | Prefixo `1001` → fundo CC (regra de prefixo, fallback) |
| **DESCONHECIDO** | Sem evidência suficiente | Código `1050` sem alias nem rubrica |
| **AMBÍGUO** | Duas ou mais interpretações possíveis | `CONSUMO DE AGUA` = receita (1052) ou despesa (1642) — depende do contexto |

### 6.1 Regras propositas (não inventar classificações)

1. **Prefixo do código → fundo:** `1`→CC, `2`→BENF, `3`→FR, `10`→PA, `15`→PINT, `19`→SAL. Heurística de fallback (ambiguidade 1/10/15/19 documentada).
2. **Código exato → contas_origem:** se o código está nas 19 contas de origem cadastradas, usa fundo/rubrica dela (status `sugerida`, a confirmar).
3. **Alias exato → rubrica:** se descrição/histórico casa com um alias em `rubrica_aliases` (fonte `extrato`), usa a rubrica do alias (com `contexto` para desambiguar CONSUMO DE AGUA).
4. **Palavra-chave no histórico:** `RC.` → receita, `TRANSF.` → transferência, etc.
5. **Direção por débito/crédito:** colunas Débito/Crédito do extrato definem tipo_movimento.

### 6.2 Princípio de autonomia

- A importação **não deve depender do reconhecimento de todos os 92 códigos**.
- Códigos desconhecidos (73 de 92) viram pendência (`classificacao` ou `classificacao_sugerida`), mas a linha continua processada.
- Só erro estrutural (layout ilegível, resumo incompleto) bloqueia o arquivo.
- Nunca transformar PROVÁVEL/DESCONHECIDO/AMBÍGUO em CONFIRMADO automaticamente.

---

## 7. Proposta de formato do importador (nao implementado)

### 7.1 Princípios

- Ler documentos originais em **somente leitura** (pasta antiga, nunca modificar).
- Extrair registros, preservar dados originais.
- Normalizar datas, valores e descrições.
- Identificar competência pelo período do documento.
- Tentar reconhecer códigos, contas, fundos e rubricas com nível de confiança.
- Identificar duplicidades e transferências/estornos.
- Gerar registros estruturados.
- Produzir relatório de validação.
- Permitir conferência **antes** de qualquer gravação remota.

### 7.2 Formato intermediário

Recomendado: **JSON** por registro, pois permite:
- Campos opcionais (débito ou crédito, não ambos).
- Metadados de rastreabilidade (arquivo, hash, linha, página).
- Nível de confiança e classificação (CONFIRMADO/PROVÁVEL/DESCONHECIDO/AMBÍGUO).
- Estrutura hierárquica (arquivo → competência → lançamentos).

CSV também é viável, mas menos adequado para metadados variados e níveis de confiança.

### 7.3 Rastreabilidade (obrigatória)

Cada registro deve guardar:
- `arquivo_origem` (nome)
- `hash_arquivo` (SHA-256 do arquivo)
- `linha_origem` (linha na planilha/página no PDF)
- `texto_origem` (linha bruta, para conferência sem reabrir o arquivo)
- `numero_ocorrencia` (para linhas idênticas no mesmo arquivo)

### 7.4 Fluxo (futuro, não implementado)

1. Ler documento → extrair linhas brutas
2. Parser por layout (detecção automática: v2/v3 extrato, balancete PDF, caixa local PDF, planilha-resumo)
3. Normalizar (datas, valores, descrições sem acento)
4. Reconhecer (código → fundo/rubrica, com confiança)
5. Detectar duplicidades (chave_natural) e transferências
6. Gerar registros intermediários (JSON)
7. Relatório de validação (diferenças, pendências, não reconhecidos)
8. Conferência humana → aprovação via `fn_aprovar_staging` (RPC existente no Supabase)

---

## 8. Conferencia financeira

### 8.1 Documentos fontes primarias para a primeira competencia (2025-05)

| Informação | Fonte primária | Fonte de confirmação |
|------------|----------------|----------------------|
| Saldo inicial (por fundo) | Balancete RESUMO FINANCEIRO (Saldo Ant.) | Planilha-resumo (Saldo Ant. do mês anterior) |
| Total de receitas (créditos) | Extrato (soma créditos) | Balancete RESUMO FINANCEIRO (Créditos por fundo) |
| Total de despesas (débitos) | Extrato (soma débitos) | Balancete RESUMO FINANCEIRO (Débitos por fundo) |
| Transferências | Extrato (histórico `TRANSF.`) | Balancete (despesas/receitas extraordinárias) |
| Movimentações de fundos | Balancete (receitas/despesas extraordinárias) | Extrato (códigos 2xxx/3xxx) |
| Caixa local | Despesas locais PDF (saldo final) | — |
| Saldo final | Extrato (SALDO FINAL) | Balancete (SALDO FINAL total) |
| Quantidade de lançamentos | Extrato (contagem de linhas) | — |
| Duplicidades | Extrato (mesma tupla em linhas distintas) | — |

### 8.2 Regras de conferencia para 2025-05

1. **Saldo final:** Extrato (61.171,90) = Balancete SALDO FINAL (61.171,90). ✓ já conferido.
2. **Por fundo:** Créditos e débitos do extrato (agrupados por prefixo→fundo) = Créditos e Débitos do balancete RESUMO FINANCEIRO (por fundo).
3. **Caixa local:** Saldo Anterior + Créditos (remessas) - Débitos (despesas) = Saldo Final (0,00). ✓ já conferido.
4. **Conciliação extrato × balancete por fundo:** diferença deve ser 0,00 por fundo; qualquer diferença vira pendência (`divergencia`).
5. **Não forçar diferenças a zero:** toda diferença é explicada, rastreada ou classificada como pendência.

### 8.3 Exemplo de conferência 2025-05 (já verificado)

| Item | Extrato | Balancete | Diferença |
|------|---------|-----------|-----------|
| SALDO FINAL total | 61.171,90 | 61.171,90 | 0,00 |
| Caixa local saldo final | 0,00 | 0,00 (página 3) | 0,00 |

---

## 9. Compatibilidade com o Supabase existente

Utilizando somente resultados da E4 e arquivos locais:

| Item Supabase | Estado (E4) | Compatibilidade com importador |
|---------------|-------------|-------------------------------|
| `fn_aprovar_staging` | Existe (remoto) | RPC para aprovar staging → lançamentos (atomico) |
| `staging_lancamentos` | Existe | Tabela de conferência antes de gravar em `lancamentos` |
| `lancamentos` | Existe | Tabela central com `chave_natural` (idempotência) |
| `contas_origem` | 19 cadastradas + 73 pendentes | Catálogo de códigos da administradora |
| `rubricas` / `rubrica_aliases` | 31 / 55 | Mapeamento descrição → rubrica |
| `fundos` | 7 | Prefixo do código → fundo |
| `unidades` | 72 | Histórico `RC.UN.NNNNNN` → unidade |
| `competencias` / `status_competencia` | Existe | Competência por fonte (extrato/balancete/caixa_local) |
| `pendencias` | Existe | Códigos desconhecidos → pendência `classificacao` |
| RLS / `app_owner` | FORCE RLS, BYPASSRLS | Filtro de tenant obrigatório nas RPCs |
| Idempotência | `chave_natural` única | Reimportação não duplica |
| Auditoria | `auditoria_log` | Toda aprovação/classificação gera rastro |

**Não executar:**
- Chamadas de escrita no Supabase
- Migrations
- SQL remoto
- Envio de documentos ao banco
- Inserções reais

O importador futuro gravaria via `staging_lancamentos` + `fn_aprovar_staging` (RPC existente), respeitando RLS e idempotência.

---

## 10. Autonomia e intervencao humana

O sistema deve processar o máximo automaticamente e solicitar intervenção humana somente diante de dúvida real, ambiguidade ou falta de evidência.

| Situação | Tratamento |
|----------|------------|
| Código reconhecido (19 contas de origem) | Processa automaticamente, status `sugerida` |
| Código com alias exato | Processa automaticamente, rubrica confirmada |
| Código desconhecido (73 de 92) | Linha processada, pendência criada, **não bloqueia** |
| Histórico ambíguo (CONSUMO DE AGUA receita/despesa) | Classificação `PROVÁVEL` ou `AMBÍGUO`, pendência para humano |
| Duplicidade real (mesma tupla) | Ambas as linhas inseridas, marcadas como candidatas |
| Erro estrutural (layout ilegível) | Arquivo bloqueado com motivo, restante processado |
| Classificação humana | Via `fn_classificar_lancamento`, com `auditoria_log` |

**Não criar lista de tarefas que exija cadastrar previamente todos os 92 códigos.** Não bloquear a competência inteira por causa de uma rubrica desconhecida. Registros reconhecidos avançam; casos duvidosos são apresentados separadamente.

---

## 11. Proibicoes respeitadas nesta etapa

- Código do importador: **não executado**
- Scripts de escrita: **não executados**
- SQL: **não executado**
- Migrations: **não aplicadas**
- INSERT/UPDATE/DELETE: **não realizados**
- Carga no staging: **não realizada**
- Carga no Supabase: **não realizada**
- Alterações de tabelas/RPCs/RLS: **não realizadas**
- Alterações em dados financeiros: **não realizadas**
- Commits/Push/Deploy: **não realizados**

Esta etapa produz conhecimento, documentação e planejamento apenas.

---

## 12. Riscos

| Risco | Nível | Mitigação |
|-------|-------|-----------|
| 73 de 92 códigos sem rubrica confirmada | Médio | Processar como pendência, não bloquear |
| Extrato BTG setembro 2026 vetorizado (sem OCR) | Baixo para piloto 2025-05 | Piloto foca na conta corrente; BTG é fase futura |
| Layouts mistos (v2/v3) nos extratos | Médio | Detecção automática de layout por número de colunas |
| Valores em texto brasileiro vs numérico | Médio | Parser trata tipo da célula; bloco RESUMO em texto BR |
| Duplicatas reais (linhas idênticas) | Médio | `chave_natural` com número de ocorrência; ambas inseridas |
| Transferências internas (dupla contagem) | Médio | `v_resultado_bruto` não subtrai; `transferencias_internas.status` confirma |
| Dado real exposto | Médio | Documentos ficam em `dados_trabalho/` (fora do Git); nunca versionados |

---

## 13. Pendencias

- Desenvolver o importador Python (fase futura, não iniciada aqui)
- Validar a convenção de sinal do caixa local com primeiro mês real com adiantamento (`T-PENDENTE-01`)
- Obter extrato de investimento BTG legível para competências posteriores (setembro 2026 é vetorizado)
- Confirmar nomes dos códigos `1050`, `1610`, `1732`, `1772`, `1803` e destino da perna de `1041`
- Cadastrar as 73 contas de origem pendentes (ou processar como pendência automática)

---

## 14. Proxima etapa sugerida

**E5.2** — Desenvolver o importador Python local (somente leitura dos documentos, geração de registros intermediários JSON, relatório de validação), começando pela competência piloto 2025-05, com conferência de saldos (extrato × balancete × caixa local) e carga via staging + `fn_aprovar_staging` no Supabase local.

**Não iniciar E5.2 sem autorização expressa. Não implementar o importador. Não realizar nenhuma gravação no Supabase.**

---

## 15. Confirmacao de nenhuma alteracao

Esta E5.1 foi executada exclusivamente em modo de auditoria e preparação. Confirmo que:
- Nenhum código do importador foi executado.
- Nenhum script de escrita foi rodado.
- Nenhum SQL foi executado.
- Nenhuma migration foi aplicada.
- Nenhum INSERT/UPDATE/DELETE foi realizado.
- Nenhuma carga no staging ou Supabase foi feita.
- Nenhuma tabela, RPC ou RLS foi alterada.
- Nenhum dado financeiro foi alterado.
- Nenhum commit, push ou deploy foi realizado.
- Nenhum arquivo original foi modificado.

Apenas leitura de arquivos locais e produção de documentação/planejamento.
