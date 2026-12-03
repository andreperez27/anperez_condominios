# RELATORIO TECNICO — E5.2D: REVISÃO HUMANA ORIENTADA POR EVIDÊNCIAS — PILOTO 2025-05

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.2D — Revisão humana orientada por evidências  
**Data:** 23/11/2026  
**Modo:** revisão, análise e documentação. **NENHUMA gravação em banco.**  
**Classificacao:** APROVADA  

---

## 1. Resultado da auditoria inicial (ETAPA ZERO)

| Item | Valor |
|------|-------|
| Diretório canônico | `G:\Anperez_Condominios` |
| Repositório Git | Sim, branch `main` |
| HEAD | `dbb4343` |
| Remote origin | `https://github.com/andreperez27/Anperez_condominios.git` |
| Entradas no `git status` | 123 (antes da E5.2D) |
| Relatórios E5.2A/B/C | Presentes (3/3) |
| Módulos do importador | Presentes (estrutura_json, reconhecimento, gerar_json, auditar_pacote) |
| JSON do piloto | Presentes (7 arquivos em `dados_trabalho/json/2025-05/`) |
| Testes existentes | 32 aprovados |

**Divergência identificada e registrada antes de prosseguir:** o diagnóstico estrutural B.2E (`dados_trabalho/diagnostico_estrutural.json`) classifica os códigos `1050`, `1561`, `1562`, `1564`, `1592` como fundo **PINT/PA** (por prefixo). O `supabase/seed.sql`, porém, cadastra `1561` (CONSERVACAO DE PISCINA) no fundo **CC** (id `21111111...101`), com rubrica `CONSERVACAO_PISCINA`. O reconhecimento da E5.2B seguiu o seed para `1561` (CC, correto), mas os códigos `1050`, `1562`, `1564`, `1592` — não cadastrados no seed — receberam PA/PINT pela heurística de prefixo, potencialmente incorreto. Registrado como pendência de revisão (seção 4 e 8).

Nenhuma alteração foi feita em relatórios, JSON ou código para "corrigir" essa divergência — apenas documentada.

---

## 2. Revisão individual dos 33 códigos PROVÁVEIS

Legenda: **CS** = código cadastrado com status `sugerida` no seed · **PF** = reconhecido por prefixo (heurística) · **SR** = sem rubrica cadastrada · **DA** = descrição ambígua · **AD** = exige análise documental adicional.

| # | Código | Descrição no extrato | Fundo | Rubrica sugerida | Ocorr. | Valor total (R$) | Regra | Seed | Conf. | Risco | Decisão recomendada (não aprovada) | Categoria |
|---|--------|----------------------|-------|------------------|-------:|------------------|-------|------|-------|-------|-------------------------------------|-----------|
| 1 | 1001 | CONDOMINOS EM ATRASO | CC | ATRASO_COTA | 2 | 2.468,33 | Código exato | sugerida | 0.8 | Baixo | Manter PROVÁVEL; confirmar rubrica ATRASO_COTA | CS |
| 2 | 1002 | COTAS CONDOMINIAIS | CC | COTA_CONDOMINIAL | 66 | 52.794,62 | Código exato | sugerida | 0.8 | Baixo | Manter PROVÁVEL; alias exato no balancete reforça | CS |
| 3 | 1010 | CONSUMO DE GAS | CC | GAS | 65 | 10.596,98 | Código exato | sugerida | 0.8 | Baixo | Manter PROVÁVEL; contexto de receita (crédito) | CS |
| 4 | 1023 | CORRECAO MONETARIA | CC | CORRECAO_MONETARIA | 7 | 174,65 | Código exato | sugerida | 0.8 | Baixo | Manter PROVÁVEL | CS |
| 5 | 1026 | REND.APLIC.FINANC | CC | RENDIMENTO_APLICACAO | 1 | 132,56 | Código exato | sugerida | 0.8 | Médio | Manter PROVÁVEL; conferir se rendimento é da aplicação (rubrica no seed usa fundo APL) | CS |
| 6 | 1041 | TRANSF. REGUL. ENTRE CONTAS | CC | TRANSFERENCIA_CONTAS | 2 | 5.831,34 | Código exato | sugerida | 0.8 | **Alto** | Manter PROVÁVEL; analisar pares com 2501 (seção 5) | CS, AD |
| 7 | 1050 | MANUTENCOES DIVERSAS | **PA (?)** | (sem rubrica) | 66 | 4.424,36 | Prefixo "10" | não cadastrado | 0.6 | **Alto** | Manter PROVÁVEL; **revisar fundo** — código 4 dígitos pode ser CC (divergência B.2E × seed) | PF, SR, AD |
| 8 | 1052 | CONSUMO DE AGUA | CC | AGUA (receita) | 66 | 10.587,61 | Código exato | sugerida | 0.8 | Médio | Manter PROVÁVEL; contexto = crédito; distinto de 1642 | CS, DA |
| 9 | 1098 | MULTAS | CC | MULTAS | 7 | 192,73 | Código exato | sugerida | 0.8 | Baixo | Manter PROVÁVEL | CS |
| 10 | 1102 | TAXA DE ADMINISTRACAO | CC | TAXA_ADMINISTRACAO | 66 | 528,66 | Código exato | sugerida | 0.8 | Baixo | Manter PROVÁVEL | CS |
| 11 | 1561 | CONSERVACAO DE PISCINA | CC | CONSERVACAO_PISCINA | 3 | 3.922,67 | Código exato | sugerida | 0.8 | Médio | Manter PROVÁVEL; seed diz CC, diagnóstico B.2E diz PINT — resolver divergência | CS, AD |
| 12 | 1562 | CONSERV. E PRODUTOS P/JARDIM | **PINT (?)** | (sem rubrica) | 1 | 1.302,93 | Prefixo "15" | não cadastrado | 0.6 | **Alto** | Manter PROVÁVEL; **revisar fundo** — família 15xx do seed é CC | PF, SR, AD |
| 13 | 1564 | CONSERVACAO DE BOMBAS | **PINT (?)** | (sem rubrica) | 1 | 1.150,00 | Prefixo "15" | não cadastrado | 0.6 | **Alto** | Manter PROVÁVEL; **revisar fundo** — família 15xx do seed é CC | PF, SR, AD |
| 14 | 1592 | MANUT. EQ. GINASTICA | **PINT (?)** | (sem rubrica) | 2 | 970,35 | Prefixo "15" | não cadastrado | 0.6 | **Alto** | Manter PROVÁVEL; **revisar fundo** — família 15xx do seed é CC | PF, SR, AD |
| 15 | 1641 | CONSUMO DE LUZ | CC | ENERGIA_AREA_COMUM | 2 | 5.485,66 | Código exato | sugerida | 0.8 | Baixo | Manter PROVÁVEL | CS |
| 16 | 1642 | CONSUMO DE AGUA | CC | DESPESA_AGUA | 1 | 15.683,45 | Código exato | sugerida | 0.8 | Alto | Manter PROVÁVEL; contexto = débito; valor elevado — conferir documento | CS, DA, AD |
| 17 | 1643 | CONSUMO DE GAS | CC | DESPESA_GAS | 1 | 11.512,84 | Código exato | sugerida | 0.8 | Alto | Manter PROVÁVEL; contexto = débito; valor elevado — conferir documento | CS, AD |
| 18 | 1644 | TELEFONE | CC | (sem rubrica) | 1 | 129,99 | Prefixo | não cadastrado | 0.6 | Médio | Manter PROVÁVEL; rubrica a definir | PF, SR |
| 19 | 1649 | COMPRA DE AGUA | CC | (sem rubrica) | 1 | 119,00 | Prefixo | não cadastrado | 0.6 | Médio | Manter PROVÁVEL; rubrica a definir (possível DESPESA_AGUA) | PF, SR |
| 20 | 1662 | CUSTAS/HONORARIOS ADVOCATICIOS | CC | (sem rubrica) | 1 | 331,29 | Prefixo | não cadastrado | 0.6 | Médio | Manter PROVÁVEL; rubrica a definir | PF, SR |
| 21 | 1667 | DESPESA C/PESSOAL-TERCEIRIZADO | CC | DESPESA_PESSOAL | 4 | 32.490,19 | Código exato | sugerida | 0.8 | Médio | Manter PROVÁVEL; conferir parcelamento/valores altos | CS, AD |
| 22 | 1681 | HONORARIOS POR ADMINISTRACAO | CC | (sem rubrica) | 1 | 1.348,97 | Prefixo | não cadastrado | 0.6 | Médio | Manter PROVÁVEL; rubrica a definir (possível TAXA_ADMINISTRACAO) | PF, SR |
| 23 | 1693 | SERV. ORGANIZACAO DOCUMENTOS | CC | (sem rubrica) | 1 | 8,79 | Prefixo | não cadastrado | 0.6 | Baixo | Manter PROVÁVEL | PF, SR |
| 24 | 1702 | ISENCAO DO SINDICO | CC | (sem rubrica) | 1 | 800,19 | Prefixo | não cadastrado | 0.6 | **Alto** | Manter PROVÁVEL; analisar par com 1002 (seção 5) | PF, SR, AD |
| 25 | 1714 | CORREIO | CC | (sem rubrica) | 1 | 39,05 | Prefixo | não cadastrado | 0.6 | Baixo | Manter PROVÁVEL | PF, SR |
| 26 | 1723 | CAIXA LOCAL | CC | CAIXA_LOCAL | 3 | 773,18 | Código exato | sugerida | 0.8 | Baixo | Manter PROVÁVEL; confere com PDF caixa local (773,18) | CS |
| 27 | 1747 | CONTRATO - LEITURA DE CONSUMOS | CC | (sem rubrica) | 1 | 470,00 | Prefixo | não cadastrado | 0.6 | Médio | Manter PROVÁVEL; rubrica a definir | PF, SR |
| 28 | 1770 | CONSERV. EQUIP.SEGURANCA | CC | (sem rubrica) | 1 | 1.000,00 | Prefixo | não cadastrado | 0.6 | Médio | Manter PROVÁVEL; rubrica a definir | PF, SR |
| 29 | 1818 | GESTAO ESOCIAL MENSAL | CC | (sem rubrica) | 1 | 200,00 | Prefixo | não cadastrado | 0.6 | Médio | Manter PROVÁVEL; rubrica a definir | PF, SR |
| 30 | 19002 | COTAS DO MES SALAO DE FESTAS | SAL | SALAO_FESTAS | 1 | 364,32 | Código exato | sugerida | 0.8 | Baixo | Manter PROVÁVEL; confere com balancete (364,32) | CS |
| 31 | 2002 | COTAS DO MES BENFEITORIAS | BENF | BENFEITORIAS | 66 | 3.036,00 | Código exato | sugerida | 0.8 | Médio | Manter PROVÁVEL; ver seção 6 (BENFEITORIAS) | CS, AD |
| 32 | 3002 | COTAS DO MES FUNDO DE RESERVA | FR | FUNDO_RESERVA | 66 | 2.639,70 | Código exato | sugerida | 0.8 | Baixo | Manter PROVÁVEL; confere com balancete (2.985,91 créditos — atenção) | CS, AD |
| 33 | 3500 | FUNDO DE RESERVA DESPESAS | FR | (sem rubrica) | 1 | 3.215,68 | Prefixo "3" | não cadastrado | 0.6 | Médio | Manter PROVÁVEL; rubrica a definir; valor fecha com débito FR do balancete | PF, SR |

**Quadro de recomendações de classificação (seção 4):**

| Categoria | Quantidade | Códigos |
|-----------|-----------:|---------|
| Código cadastrado com status `sugerida` (CS) | 18 | 1001, 1002, 1010, 1023, 1026, 1041, 1052, 1098, 1102, 1561, 1641, 1642, 1643, 1667, 1723, 19002, 2002, 3002 |
| Reconhecido por prefixo (PF) | 15 | 1050, 1562, 1564, 1592, 1644, 1649, 1662, 1681, 1693, 1702, 1714, 1747, 1770, 1818, 3500 |
| Sem rubrica cadastrada (SR) | 19 | 1050, 1562, 1564, 1592, 1644, 1649, 1662, 1681, 1693, 1702, 1714, 1747, 1770, 1818, 3500 (+ 1026 contexto) |
| Descrição ambígua (DA) | 3 | 1052 / 1642 (CONSUMO DE AGUA), 1643 (CONSUMO DE GAS) |
| Exige análise documental adicional (AD) | 11 | 1041, 1050, 1561, 1562, 1564, 1592, 1642, 1643, 1667, 1702, 2002, 3002 |

**Nenhum código foi promovido para CONFIRMADO. Nenhuma rubrica, fundo ou alias definitivo foi criado.**

---

## 3. Revisão dos três candidatos a transferência (seção 5)

### Caso 1 — 15/05/2025, R$ 800,19, contas 1002 ↔ 1702

- **Natureza das contas:** 1002 = COTAS CONDOMINIAIS (créditos de cota, CC); 1702 = ISENCAO DO SINDICO (débito, CC).
- **Histórico:** `VALOR REF.ISENCAO UNID. 000162 - 05/2025` — idêntico nas duas pernas.
- **Correspondência:** crédito 1002 com o mesmo histórico da unidade 162 e débito 1702; há outros 15 créditos de 800,19 de unidades diferentes na mesma data (cotas normais), que **não** formam par.
- **Efeito:** ambas as pernas no fundo CC; valor neutro no saldo consolidado se considerado par interno.
- **Documento comprobatório:** não localizado no pacote (o PDF de despesas locais de maio não menciona isenção).
- **Possibilidade de reclassificação:** alta — parece "isenção de cota do síndico" registrada como crédito em 1002 e contrapartida em 1702, mais do que transferência entre fundos.
- **Evidência que falta:** regulamento/ata que defina a isenção e sua contabilização; conciliação com o saldo da unidade 162.
- **Decisão:** manter CANDIDATO; **não confirmar transferência**; registrar como reclassificação provável pendente (DEC-TRF-01).

### Caso 2 — 13/05/2025, R$ 2.915,67, contas 1041 ↔ 2501

- **Natureza:** 1041 = TRANSF. REGUL. ENTRE CONTAS (crédito, CC); 2501 = DIVERSOS (débito, fundo BENF no diagnóstico B.2E; fundo CC no reconhecimento da E5.2B — divergência).
- **Histórico:** `Fornecedor: NADO AZUL PISCINAS LTDA Parcela 2/13` — idêntico nas duas pernas.
- **Correspondência:** crédito e débito do mesmo valor/data/histórico; total do mês 1041 = 5.831,34 e 2501 = 5.831,34 (dois pares).
- **Efeito:** provável movimento entre CC e BENF (regularização de gasto pago por um fundo e debitado em outro).
- **Documento comprobatório:** nota fiscal/recibo do fornecedor NADO AZUL (parcela 2/13) — referenciado no histórico, mas a via original não está no pacote auditado.
- **Possibilidade de reclassificação:** alta — parece reclassificação de despesa entre fundos, não transferência financeira real.
- **Evidência que falta:** nota fiscal da parcela 2/13; comprovante de pagamento; regra de rateio entre fundos.
- **Decisão:** manter CANDIDATO; **não confirmar transferência**; registrar como reclassificação provável pendente (DEC-TRF-02).

### Caso 3 — 27/05/2025, R$ 2.915,67, contas 1041 ↔ 2501

- **Natureza:** idêntica ao Caso 2.
- **Histórico:** `Doc: 1415 - Fornecedor: NADO AZUL PISCINAS LTDA - Parcela 1/13` — idêntico nas duas pernas.
- **Correspondência:** mesmo par 1041 ↔ 2501; segundo dos dois pares que somam 5.831,34.
- **Documento comprobatório:** histórico cita "Doc: 1415"; nota fiscal não está no pacote auditado.
- **Evidência que falta:** nota fiscal Doc 1415, parcela 1/13; comprovante de pagamento.
- **Decisão:** manter CANDIDATO; **não confirmar transferência**; registrar como reclassificação provável pendente (DEC-TRF-03).

**Conclusão dos três casos:** a coincidência de data, valor e histórico é forte, mas **não basta** para classificar como transferência confirmada. Todos dependem de documento comprobatório e de decisão humana.

---

## 4. Análise da associação BENFEITORIAS (seção 6)

| Documento | Denominação | Créditos | Débitos | Saldo final |
|-----------|-------------|---------:|--------:|------------:|
| Balancete | `CONTA BENFEITORIAS` | 3.437,58 | 5.831,34 | -1.627,98 |
| Planilha-resumo | `BENFEITORIAS` | 3.437,58 | (fórmula) | (fórmula) |
| Extrato (prefixo 2) | 2001, 2002, 2005, 2501, 2998, 2999 | 3.437,58 | 5.831,34 | — |

**Respostas às perguntas do enunciado:**

1. **Há evidência suficiente de que as duas denominações representam o mesmo fundo?**  
   Há evidência *forte*, mas **não conclusiva**. Os créditos são idênticos nos três documentos (3.437,58) e os débitos do balancete (5.831,34) casam exatamente com os débitos do extrato no prefixo 2 — que, por sua vez, correspondem aos dois pares 1041↔2501. A regra de prefixo do seed mapeia `2` → BENF. Porém, nenhum documento diz explicitamente "CONTA BENFEITORIAS = BENFEITORIAS". **Não foi criada associação definitiva.**

2. **Os lançamentos identificados são transferências, reclassificações ou outra natureza?**  
   A hipótese mais consistente é **reclassificação de despesa entre fundos** (CC ↔ BENF), com contrapartida em 1041. Transferência financeira real não pode ser afirmada sem o comprovante de pagamento e a nota fiscal.

3. **Qual documento comprova a relação?**  
   O histórico cita "Doc: 1415" e "Fornecedor NADO AZUL PISCINAS — Parcela 1/13 e 2/13". A nota fiscal correspondente **não está no pacote**; seria o documento comprobatório.

4. **Quais dúvidas permanecem?**  
   - Equivalência nominal das duas denominações.
   - Fundo correto de 2501 (CC no reconhecimento, BENF no diagnóstico B.2E).
   - Natureza exata dos pares 1041↔2501.
   - Ausência da nota fiscal Doc 1415 e do recibo da parcela 2/13.

**Parecer:** manter como **HIPÓTESE DOCUMENTAL**, sem associação definitiva (registro DEC-FUNDO-BENF).

---

## 5. Evidências disponíveis e ausentes

**Disponíveis:**
- 7 JSON do piloto (extrato, balancete, caixa local, planilha-resumo, consolidado, relatório de execução, auditoria E5.2C).
- Diagnóstico estrutural B.2E (92 códigos).
- Seed.sql (19 contas de origem, 31 rubricas, 55 aliases, 7 fundos, 72 unidades).
- Balancete com RESUMO FINANCEIRO e saldo bancário.
- Planilha-resumo com créditos/débitos por fundo.
- PDF do caixa local de 2025-05.

**Ausentes:**
- Nota fiscal Doc 1415 (NADO AZUL, parcela 1/13) e recibo da parcela 2/13.
- Regulamento/ata que defina a isenção do síndico (código 1702).
- Documento que comprove explicitamente a equivalência CONTA BENFEITORIAS ↔ BENFEITORIAS.
- Valores calculados (cache) dos saldos da planilha-resumo.
- Confirmação humana das 18 contas `sugerida` e das 15 contas por prefixo.

---

## 6. Decisões que dependem do usuário

Todas as decisões estão registradas na proposta `dados_trabalho/json/2025-05/proposta_decisoes_e5_2d.json` (**37 registros**: 33 códigos + 3 transferências + 1 associação BENFEITORIAS), com campos humanos preenchidos como `AGUARDANDO DECISAO` / `NAO INFORMADO`.

**Lista resumida (decisões que dependem do usuário):**

| ID | Decisão necessária |
|----|--------------------|
| DEC-COD-1001 … DEC-COD-3002 (33) | Confirmar ou corrigir a classificação de cada código PROVÁVEL |
| DEC-COD-1050, 1562, 1564, 1592 | **Prioridade:** resolver divergência de fundo (PA/PINT × CC) |
| DEC-COD-1561 | Resolver divergência B.2E (PINT) × seed (CC) |
| DEC-TRF-01 | Confirmar natureza do par 1002↔1702 (isenção) |
| DEC-TRF-02, DEC-TRF-03 | Confirmar natureza dos pares 1041↔2501 (reclassificação?) |
| DEC-FUNDO-BENF | Confirmar associação CONTA BENFEITORIAS ↔ BENFEITORIAS |

**Nenhuma recomendação do OpenCode foi transformada em decisão humana aprovada.**

---

## 7. Proposta de estrutura de registro das decisões

Campos de cada registro (conforme seção 7 do enunciado):

| Campo | Valor nesta fase |
|-------|------------------|
| `id` | DEC-COD-*, DEC-TRF-*, DEC-FUNDO-BENF |
| `competencia` | 2025-05 |
| `tipo` | classificacao_codigo / transferencia_ou_reclassificacao / associacao_fundo |
| `relacionado` | código ou lançamento |
| `situacao_original` | PROVAVEL / CANDIDATO FORTE / HIPOTESE |
| `decisao_humana` | **AGUARDANDO DECISAO** |
| `recomendacao_opencode_nao_aprovada` | texto da recomendação (não aprovada) |
| `justificativa_humana` | **NAO INFORMADO** |
| `evidencia_utilizada` | descrita em cada registro |
| `responsavel` | **NAO INFORMADO** |
| `data_decisao` | **NAO INFORMADO** |
| `grau_certeza` | **NAO INFORMADO** |
| `revisavel` | `true` |
| `impacto_regras_futuras` | descrito em cada registro |

A estrutura permite reversão e auditoria: uma decisão humana futura preenche os campos pendentes sem alterar os JSON originais do piloto.

---

## 8. Recomendações para evolução do reconhecimento automático (seção 8)

**Regras determinísticas (podem gerar CONFIRMADO):**
1. Código exato cadastrado com status `confirmada` no seed (já implementado).
2. Alias exato sem conflito de contexto (já implementado).
3. Correspondência exata entre descrição do extrato e alias da mesma fonte (`extrato`).

**Heurísticas (nunca geram CONFIRMADO sozinhas):**
4. Prefixo do código → fundo — **deve ser corrigido**: usar número de dígitos para desambiguar 1xxx (4 dígitos → CC) de 10xxx (5 dígitos → PA), 15xxx (5 dígitos → PINT) e 19xxx (5 dígitos → SAL). A implementação atual casa "10" dentro de "1050" e "15" dentro de "1562", gerando PA/PINT incorretos.
5. Palavra-chave no histórico (RC.UN → unidade; TRANSF. → transferência candidata).
6. Contexto de débito/crédito para desambiguar CONSUMO DE AGUA (1052 receita × 1642 despesa).

**Aprendizado com correções humanas (arquitetura recomendada, NÃO implementada):**
- Tabela de decisões humanas versionada (a estrutura proposta na seção 7).
- Cada correção gera um registro novo com autor, data, evidência e grau de certeza — **nunca sobrescreve** o dado original.
- Regras aprendidas são derivadas das decisões confirmadas e ficam separadas das regras determinísticas do seed.
- Histórico de alterações permite reversão: uma decisão pode ser marcada como `revisada` sem apagar a anterior.
- Ambiguidades permanecem explícitas até decisão humana (CONSUMO DE AGUA é o caso de teste).

**Importante:** uma correção humana não deve alterar silenciosamente o histórico dos documentos ou dos lançamentos originais. **Nenhum aprendizado automático foi implementado nesta fase.**

---

## 9. Testes e validações (seção 9)

```
32 passed in 3.41s
```

| Verificação | Resultado |
|-------------|-----------|
| Integridade dos 575 lançamentos | ✅ (0 campos faltando, 0 valores inválidos) |
| Preservação dos 586 registros do consolidado | ✅ (hash `d8eab905c0d9a4fa` inalterado) |
| Ausência de duplicações | ✅ (0 duplicados, 0 excluídos) |
| Hashes dos documentos originais | ✅ (4/4 intactos) |
| Rastreabilidade | ✅ (hash + linha + texto em todos os registros) |
| Conciliação bancária | ✅ (saldo final 61.171,90, diferença 0,00) |
| Conciliação do caixa local | ✅ (773,18 / 773,18 / 0,00) |
| Preservação das classificações originais | ✅ (65 CONFIRMADO / 510 PROVAVEL inalterados) |
| Ausência de promoções automáticas | ✅ (0 códigos promovidos) |

Script auxiliar de leitura criado: `scripts/importador/auxiliar_revisao_e5_2d.py` e `scripts/importador/auxiliar_decisoes_e5_2d.py` (ambos somente leitura, exceto pela gravação do arquivo NOVO de proposta em `dados_trabalho/`, permitida).

---

## 10. Limitações encontradas

1. Notas fiscais dos pares 1041↔2501 ausentes do pacote.
2. Regulamento da isenção do síndico (1702) ausente.
3. Divergência B.2E × seed para códigos 1050/1561/1562/1564/1592 não resolvida.
4. Saldos da planilha-resumo ilegíveis (fórmulas sem cache).
5. 33 códigos permanecem PROVÁVEIS — revisão humana pendente.
6. Nenhum documento comprova explicitamente CONTA BENFEITORIAS ↔ BENFEITORIAS.

---

## 11. Estado final do Git

| Momento | Entradas |
|---------|----------|
| Antes da E5.2D | 123 |
| Depois da E5.2D | 126 (+3 arquivos novos) |

Novos arquivos:
- `docs/RELATORIO_E5_2D_REVISAO_HUMANA_2025_05.md`
- `scripts/importador/auxiliar_revisao_e5_2d.py`
- `scripts/importador/auxiliar_decisoes_e5_2d.py`
- `dados_trabalho/json/2025-05/proposta_decisoes_e5_2d.json` (fora do Git)

Nenhum arquivo preexistente modificado além da documentação autorizada (diário e relatório arquitetural). 44 itens preexistentes preservados. Nenhum commit, push ou deploy.

---

## 12. Confirmação expressa de nenhuma escrita em banco

Confirmo que nesta E5.2D:
- ❌ Nenhuma conexão de escrita com Supabase local ou remoto foi estabelecida.
- ❌ Nenhum dado foi inserido em staging.
- ❌ `fn_aprovar_staging` não foi chamada.
- ❌ `processar.py` / `promocao.py` não foram executados.
- ❌ Nenhuma migration foi criada ou aplicada.
- ❌ Nenhum SQL de escrita foi executado.
- ❌ Nenhum documento original ou JSON original do piloto foi modificado.
- ❌ Nenhuma classificação original foi alterada.
- ❌ Nenhuma associação definitiva foi criada.
- ❌ Nenhum lançamento foi excluído.

---

## 13. Classificação final: **APROVADA**

A revisão humana orientada por evidências foi concluída: os 33 códigos foram individualmente analisados, os 3 candidatos a transferência foram avaliados, a associação BENFEITORIAS recebeu parecer fundamentado, as incertezas foram identificadas e nenhuma decisão humana foi inventada.

**PARE — E5.2D concluída. Não iniciar E5.2E. Não preparar carga em staging. Não executar carga piloto. Aguardando avaliação do relatório e autorização expressa para a próxima etapa.**
