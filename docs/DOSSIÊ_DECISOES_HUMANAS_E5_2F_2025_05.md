# DOSSIÊ DE DECISÕES HUMANAS — E5.2F — PILOTO 2025-05

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.2F — Validação das classificações e preparação das decisões humanas  
**Data:** 23/11/2026  
**Competência:** 2025-05  
**Finalidade:** documento para AVALIAÇÃO DO RESPONSÁVEL PELO CONDOMÍNIO.

> **AVISO IMPORTANTE:** este dossiê contém **recomendações técnicas**, não decisões aprovadas.
> Todos os campos de decisão humana (responsável, data, escolha) permanecem
> **AGUARDANDO DECISÃO / NÃO INFORMADO**. Nenhuma alternativa aqui apresentada foi adotada.
> Nenhuma classificação original foi alterada.

---

## ÍNDICE DE DECISÕES

| ID | Assunto | Lançamentos afetados | Valor envolvido (R$) |
|----|---------|---------------------:|---------------------:|
| DEC-01 | Código 1050 — fundo divergente | 66 | 4.424,36 (créditos) |
| DEC-02 | Código 1561 — fundo divergente | 3 | 3.922,67 (débitos) |
| DEC-03 | Códigos 1562/1564/1592 — fundo divergente | 4 | 3.423,28 (débitos) |
| DEC-04 | CONSUMO DE AGUA — receita (1052) × despesa (1642) | 67 | 10.587,61 / 15.683,45 |
| DEC-05 | CONSUMO DE GÁS — receita (1010) × despesa (1643) | 66 | 10.596,98 / 11.512,84 |
| DEC-06 | CAIXA LOCAL — reposições (1723) | 3 | 773,18 (débitos) |
| DEC-07 | Isenção unidade 000162 (1002 ↔ 1702) | 2 pernas | 800,19 |
| DEC-08 | NADO AZUL parcela 2/13 (1041 ↔ 2501) | 2 pernas | 2.915,67 |
| DEC-09 | NADO AZUL parcela 1/13 (1041 ↔ 2501) | 2 pernas | 2.915,67 |
| DEC-10 | Associação CONTA BENFEITORIAS ↔ BENFEITORIAS | 4 fundos | 3.437,58 / 5.831,34 |
| DEC-11 | 28 códigos PROVÁVEIS restantes | 371 | ver relatório |

---

## DEC-01 — CÓDIGO 1050 (MANUTENCOES DIVERSAS)

- **Identificador:** DEC-01 (equivalente a DEC-COD-1050 na proposta E5.2D)
- **Lançamentos afetados:** 66 créditos
- **Situação atual:** AMBÍGUO — concealed conflict B.2E × seed
- **Evidências:**
  - Descrição no extrato: `MANUTENCOES DIVERSAS`
  - B.2E (diagnóstico estrutural): fundo **PA**, 66 ocorrências, direção crédito
  - Seed: código **1050 NÃO CADASTRADO** (apenas 1561 está no seed)
  - Reconhecimento multicamadas E5.2E: prefixo corrigido (4 dígitos, começa com 1) → **CC**; conflito registrado
  - Valores: 66 créditos, R$ 4.424,36 (valores unitários ~67,01–67,06)
- **Alternativas possíveis:**
  1. **Aceitar CC** (regra de prefixo corrigida da E5.2E) — fundo Conta Condomínio, rubrica a definir ("MANUTENCOES DIVERSAS" não tem rubrica exata no seed).
  2. **Aceitar PA** (diagnóstico B.2E) — fundo Porta Automática.
  3. **Manter pendente** — sem evidência documental decisiva.
- **Recomendação técnica:** manter **pendente** (alternativa 3). A regra corrigida é uma heurística; o diagnóstico B.2E é outra heurística. Nenhuma é evidência documental. O valor ~67,00 recorrente sugere tarifa/serviço mensal, mas não identifica o fundo.
- **Riscos:** classificar como PA pode alocar R$ 4.424,36 ao fundo errado; classificar como CC pode mascarar despesa de manutenção de outra área.
- **Impacto financeiro:** R$ 4.424,36 em créditos; muda o total por fundo, não o total consolidado.
- **Documentação pendente:** mapa de contas da administradora (versão original) ou plano de contas que defina o código 1050; extrato do fundo PA para conferir se há créditos de ~67,00.
- **Decisão aguardada:**SIM / NÃO / manter pendente — fundo: ______ | rubrica: ______ (preencher pelo responsável)

---

## DEC-02 — CÓDIGO 1561 (CONSERVACAO DE PISCINA)

- **Identificador:** DEC-02 (DEC-COD-1561)
- **Lançamentos afetados:** 3 débitos, R$ 3.922,67
- **Situação atual:** AMBÍGUO — divergência direta B.2E × seed (a única com mapeamento no seed)
- **Evidências:**
  - Descrição no extrato: `CONSERVACAO DE PISCINA`
  - **Seed (linha 175):** `1561 | CONSERVACAO DE PISCINA | fundo 21111111...101 = CC | rubrica CONSERVACAO_PISCINA | status sugerida | mapa_contas.yaml`
  - **B.2E:** fundo **PINT**, direção débito
  - E5.2E: prefixo corrigido (4 dígitos) → CC; conflito registrado
  - Históricos: um dos débitos é R$ 2.915,67 (par NADO AZUL, ver DEC-08/09)
- **Alternativas possíveis:**
  1. **Aceitar CC** (seed) — fundo Conta Condomínio, rubrica CONSERVACAO_PISCINA.
  2. **Aceitar PINT** (B.2E) — fundo Manutenção de Pintura (improável: a descrição diz "piscina").
  3. **Manter pendente.**
- **Recomendação técnica:** aceitar **CC + CONSERVACAO_PISCINA (alternativa 1)** — é a única alternativa com mapeamento cadastrado no seed e descrição coerente; o B.2E aparenta erro de prefixo (aplicou "15" a um código de 4 dígitos). Ainda assim, exige confirmação porque o status no seed é `sugerida`.
- **Riscos:** se houver fundo específico de piscina não mapeado, CC pode concentrar despesa que deveria estar em outro fundo.
- **Impacto financeiro:** R$ 3.922,67 em débitos; afeta o resultado do fundo CC.
- **Documentação pendente:** confirmação do mapa de contas original pelo administrador; verificar se o fundo PINT tem despesas de piscina no balancete.
- **Decisão aguardada:** confirmar fundo CC e rubrica CONSERVACAO_PISCINA? ______ (responsável/data NÃO INFORMADO)

---

## DEC-03 — CÓDIGOS 1562 / 1564 / 1592

- **Identificador:** DEC-03 (DEC-COD-1562, 1564, 1592)
- **Lançamentos afetados:** 4 débitos (1 + 1 + 2), R$ 3.423,28
- **Situação atual:** AMBÍGUO — divergência B.2E × ausência no seed
- **Evidências:**
  | Código | Descrição | Qtd | Valor (R$) | B.2E | Seed | E5.2E (prefixo corrigido) |
  |--------|-----------|----:|-----------:|------|------|---------------------------|
  | 1562 | CONSERV. E PRODUTOS P/JARDIM | 1 | 1.302,93 | PINT | não cadastrado | CC |
  | 1564 | CONSERVACAO DE BOMBAS | 1 | 1.150,00 | PINT | não cadastrado | CC |
  | 1592 | MANUT. EQ. GINASTICA | 2 | 970,35 | PINT | não cadastrado | CC |
  - Todos os códigos da família 15xx de 4 dígitos; o seed trata 1561 como CC.
  - Descrições são de manutenção (jardim, bombas, ginástica) — não mencionam pintura.
- **Alternativas possíveis:** (1) CC (prefixo corrigido, coerente com 1561 do seed); (2) PINT (B.2E); (3) manter pendente.
- **Recomendação técnica:** aceitar **CC (alternativa 1)** para todos, com rubricas a definir (nenhuma rubrica exata no seed para jardim/bombas/ginástica). A descrição não sustenta PINT. Ainda assim, exige confirmação.
- **Riscos:** alocação indevida no fundo PINT se houver regra específica da administradora não documentada.
- **Impacto financeiro:** R$ 3.423,28 em débitos no fundo CC.
- **Documentação pendente:** mapa de contas original; confirmar se 1562/1564/1592 existem como códigos de 5 dígitos (15002 etc.) no plano da administradora.
- **Decisão aguardada:** fundo ______ | rubricas ______ (NÃO INFORMADO)

---

## DEC-04 — CONSUMO DE AGUA (1052 × 1642)

- **Identificador:** DEC-04
- **Lançamentos afetados:** 67 (66 créditos + 1 débito), **sem dupla contagem**
- **Situação atual:** AMBÍGUO — dois aliases com contextos distintos no seed
- **Evidências:**
  | Grupo | Código | Qtd | Valor total (R$) | Histórico típico | Rubrica seed |
  |-------|--------|----:|-----------------:|------------------|--------------|
  | Receita | 1052 | 66 | 10.587,61 | `RC.UN.000012 RB.47895359 VC.15/05/25` (cota de unidade + boleto + vencimento) | AGUA |
  | Despesa | 1642 | 1 | 15.683,45 | `SABESP .` (fornecedor) | DESPESA_AGUA |
  - O código **distingue** as duas naturezas: 1052 = cobrança de consumo de água dos condôminos (receita); 1642 = fatura da SABESP (despesa).
  - A descrição `CONSUMO DE AGUA` é idêntica nas duas pernas — por isso a camada 2 gerou conflito de aliases.
- **Alternativas possíveis:** (1) manter separado por código (1052→AGUA receita, 1642→DESPESA_AGUA despesa); (2) unificar em uma rubrica única (perde a distinção receita/despesa); (3) manter pendente.
- **Recomendação técnica:** aceitar **alternativa 1** — o histórico (`RC.UN.` vs `SABESP .`) e a direção (crédito vs débito) sustentam a distinção. A ambiguidade é apenas textual (mesma descrição), não contábil. Ainda assim, exige confirmação porque ambos os códigos têm status `sugerida`.
- **Riscos:** unificar as rubricas distorceria receitas e despesas em R$ 10.587,61 e R$ 15.683,45.
- **Impacto financeiro:** se mantido separado, nenhum; se unificado, R$ 26.271,06 mal alocados.
- **Documentação pendente:** fatura SABESP de maio/2025 (comprovante dos R$ 15.683,45); confirmação do mapa de contas para 1052 e 1642.
- **Decisão aguardada:** manter classificação separada por código? ______

---

## DEC-05 — CONSUMO DE GÁS (1010 × 1643)

- **Identificador:** DEC-05
- **Lançamentos afetados:** 66 (65 créditos + 1 débito), sem dupla contagem
- **Situação atual:** AMBÍGUO — dois aliases com contextos distintos
- **Evidências:**
  | Grupo | Código | Qtd | Valor total (R$) | Histórico típico | Rubrica seed |
  |-------|--------|----:|-----------------:|------------------|--------------|
  | Receita | 1010 | 65 | 10.596,98 | `RC.UN.000012 RB.47895359 VC.15/05/25` | GAS |
  | Despesa | 1643 | 1 | 11.512,84 | `COMGAS .` (fornecedor) | DESPESA_GAS |
- **Alternativas:** (1) manter separado por código; (2) unificar; (3) manter pendente.
- **Recomendação técnica:** aceitar **alternativa 1** (mesma lógica de DEC-04). O histórico `COMGAS .` e a direção débito identificam a despesa; `RC.UN.` identifica cobrança de unidade.
- **Riscos:** unificar distorceria R$ 22.109,82 entre receita e despesa.
- **Impacto financeiro:** nenhum se mantido separado.
- **Documentação pendente:** fatura COMGAS de maio/2025; confirmação do mapa de contas.
- **Decisão aguardada:** manter classificação separada por código? ______

---

## DEC-06 — CAIXA LOCAL (CÓDIGO 1723)

- **Identificador:** DEC-06
- **Lançamentos afetados:** 3 débitos, R$ 773,18
- **Situação atual:** AMBÍGUO — 2 aliases para "CAIXA LOCAL" no seed
- **Evidências:**
  | Data | Valor (R$) | Histórico |
  |------|-----------:|-----------|
  | 14/05/2025 | 100,00 | `REPOSICAO DE CAIXA LOCAL` |
  | 19/05/2025 | 10,00 | `REPOSICAO DE CAIXA LOCAL` |
  | 28/05/2025 | 663,18 | `REPOSICAO DE CAIXA LOCAL` |
  - Total R$ 773,18 — **idêntico** aos débitos do PDF `despesas_locais_2025-05.pdf` e à categoria CAIXA LOCAL do balancete.
  - O PDF mostra que as despesas reais foram: 100,00 (produto de limpeza), 10,00 (chave seletor), 663,18 (escada) — as remessas são contrapartidas.
  - Os históricos dizem `REPOSICAO`, não "despesa": são reposições de numerário, não gastos diretos.
- **Alternativas possíveis:** (1) manter como CAIXA_LOCAL (reposições = contrapartida do caixa local); (2) classificar como despesa ordinária; (3) manter pendente.
- **Recomendação técnica:** manter **CAIXA_LOCAL (alternativa 1)** — os valores fecham exatamente com o PDF e o balancete. A ambiguidade é apenas de aliases duplicados no seed, não de natureza.
- **Riscos:** classificar como despesa ordinária geraria dupla contagem (as despesas já estão no caixa local).
- **Impacto financeiro:** R$ 773,18 (já conciliado com o PDF; nenhum efeito se mantido).
- **Documentação pendente:** PDF `despesas_locais_2025-05.pdf` (já disponível) — basta conferência humana.
- **Decisão aguardada:** confirmar CAIXA_LOCAL? ______

---

## DEC-07 — ISENÇÃO UNIDADE 000162 (1002 ↔ 1702)

- **Identificador:** DEC-07 (DEC-TRF-01)
- **Lançamentos afetados:** 2 pernas, R$ 800,19
- **Situação atual:** CANDIDATO FORTE a transferência/reclassificação — **não confirmado**
- **Evidências:**
  - Crédito 1002 `COTAS CONDOMINIAIS` — histórico `VALOR REF.ISENCAO UNID. 000162 - 05/2025`
  - Débito 1702 `ISENCAO DO SINDICO` — mesmo histórico
  - Há outros 15 créditos de R$ 800,19 na mesma data de unidades diferentes (cotas normais) — **não formam par**
  - Ambos no fundo CC
- **Alternativas:** (1) reclassificação interna (isenção de cota do síndico: crédito em 1002, contrapartida em 1702); (2) transferência entre fundos (descartada — ambos CC); (3) manter pendente.
- **Recomendação técnica:** alternativa 1 (reclassificação), mas **manter pendente** até documento comprobatório.
- **Riscos:** marcar como transferência confirmada alteraria `transferencias_internas` sem base documental.
- **Impacto financeiro:** neutro no saldo total (ambas as pernas CC); afeta o resultado por rubrica.
- **Documentação pendente:** regulamento/ata que concede a isenção ao síndico; comprovante do crédito na unidade 162.
- **Decisão aguardada:** natureza ______ (preencher pelo responsável)

---

## DEC-08 — NADO AZUL PARCELA 2/13 (1041 ↔ 2501)

- **Identificador:** DEC-08 (DEC-TRF-02)
- **Lançamentos afetados:** 2 pernas, R$ 2.915,67
- **Situação atual:** CANDIDATO FORTE — não confirmado
- **Evidências:**
  - Crédito 1041 `TRANSF. REGUL. ENTRE CONTAS` e débito 2501 (fundo BENF no B.2E, CC no reconhecimento) — mesmo histórico `Fornecedor: NADO AZUL PISCINAS LTDA Parcela 2/13`
  - Parte de um total de R$ 5.831,34 (dois pares de 2.915,67)
  - Código 1561 (conservação de piscina) também tem débito de 2.915,67
- **Alternativas:** (1) reclassificação CC ↔ BENF (gasto de piscina pago por um fundo e debitado em outro); (2) transferência financeira; (3) manter pendente.
- **Recomendação técnica:** alternativa 1, mas **manter pendente** sem nota fiscal.
- **Riscos:** confirmação indevida criaria transferência interna que pode mascarar despesa real.
- **Impacto financeiro:** R$ 2.915,67 por fundo; neutro no total se for reclassificação.
- **Documentação pendente:** nota fiscal da parcela 2/13; comprovante de pagamento.
- **Decisão aguardada:** natureza ______

---

## DEC-09 — NADO AZUL PARCELA 1/13 (1041 ↔ 2501)

- **Identificador:** DEC-09 (DEC-TRF-03)
- **Lançamentos afetados:** 2 pernas, R$ 2.915,67
- **Situação atual:** CANDIDATO FORTE — não confirmado
- **Evidências:**
  - Crédito 1041 e débito 2501 — histórico `Doc: 1415 - Fornecedor: NADO AZUL PISCINAS LTDA - Parcela 1/13`
  - Segundo par que compõe os R$ 5.831,34
- **Alternativas / recomendação / riscos / impacto:** idênticos a DEC-08.
- **Documentação pendente:** nota fiscal Doc 1415, parcela 1/13; comprovante de pagamento.
- **Decisão aguardada:** natureza ______

---

## DEC-10 — ASSOCIAÇÃO CONTA BENFEITORIAS ↔ BENFEITORIAS

- **Identificador:** DEC-10 (DEC-FUNDO-BENF)
- **Situação atual:** HIPÓTESE DOCUMENTAL — não confirmada
- **Evidências:**
  - Balancete: `CONTA BENFEITORIAS`, créditos 3.437,58, débitos 5.831,34, saldo final -1.627,98
  - Planilha-resumo: `BENFEITORIAS`, créditos 3.437,58 (saldos ilegíveis — fórmulas sem cache)
  - Extrato prefixo 2: créditos 3.437,58, débitos 5.831,34 (códigos 2001, 2002, 2005, 2501, 2998, 2999)
  - Os débitos 5.831,34 correspondem exatamente aos dois pares 1041↔2501 (DEC-08/09)
- **Perguntas respondidas:**
  1. Mesmo fundo? Evidência forte, **não conclusiva** (nenhum documento declara a equivalência explicitamente).
  2. Natureza dos lançamentos? Provável reclassificação CC ↔ BENF.
  3. Documento que comprova? Nota fiscal Doc 1415 / recibo parcela 2/13 — ausentes do pacote.
  4. Dúvidas: fundo correto de 2501 (CC vs BENF); equivalência nominal; natureza exata dos pares.
- **Alternativas:** (1) confirmar associação e criar alias; (2) rejeitar; (3) manter pendente.
- **Recomendação técnica:** **manter pendente (alternativa 3)** até documento comprobatório.
- **Riscos:** criar alias definitivo por coincidência de valores viola a regra "não criar equivalência só por semelhança".
- **Impacto financeiro:** R$ 3.437,58 (créditos) e R$ 5.831,34 (débitos) alocados ao fundo BENF.
- **Documentação pendente:** regulamento do condomínio; notas fiscais NADO AZUL; plano de contas original.
- **Decisão aguardada:** confirmar, rejeitar ou manter pendente? ______

---

## DEC-11 — 28 CÓDIGOS PROVÁVEIS RESTANTES

Os demais códigos da proposta E5.2D (33 menos os 5 divergentes já tratados em DEC-01/02/03) permanecem PROVÁVEIS. Pontos de atenção:

| Código | Descrição | Qtd | Valor (R$) | Atenção |
|--------|-----------|----:|-----------:|---------|
| 1642 | CONSUMO DE AGUA | 1 | 15.683,45 | Valor elevado — histórico `SABESP .` (tratado em DEC-04) |
| 1643 | CONSUMO DE GAS | 1 | 11.512,84 | Valor elevado — histórico `COMGAS .` (tratado em DEC-05) |
| 1667 | DESPESA C/PESSOAL-TERCEIRIZADO | 4 | 32.490,19 | Históricos com NFs 38580/38788 — VEDRAGA; valores altos exigem conferência |
| 1041 | TRANSF. REGUL. ENTRE CONTAS | 2 | 5.831,34 | Tratado em DEC-08/09 |
| 1702 | ISENCAO DO SINDICO | 1 | 800,19 | Tratado em DEC-07 |
| 1002 | COTAS CONDOMINIAIS | 66 | 52.794,62 | Confere com balancete; aguardando confirmação da rubrica |
| 1001 | CONDOMINOS EM ATRASO | 2 | 2.468,33 | Rubrica ATRASO_COTA sugerida |
| 1010 | CONSUMO DE GAS | 65 | 10.596,98 | Tratado em DEC-05 |
| 1026 | REND.APLIC.FINANC | 1 | 132,56 | Rubrica RENDIMENTO_APLICACAO (fundo APL no seed, reconhecimento CC) |
| 1052 | CONSUMO DE AGUA | 66 | 10.587,61 | Tratado em DEC-04 |
| 1098 | MULTAS | 7 | 192,73 | — |
| 1102 | TAXA DE ADMINISTRACAO | 66 | 528,66 | — |
| 1641 | CONSUMO DE LUZ | 2 | 5.485,66 | — |
| 1644 | TELEFONE | 1 | 129,99 | Sem rubrica cadastrada |
| 1649 | COMPRA DE AGUA | 1 | 119,00 | Sem rubrica (possível DESPESA_AGUA) |
| 1662 | CUSTAS/HONORARIOS ADVOCATICIOS | 1 | 331,29 | Sem rubrica |
| 1681 | HONORARIOS POR ADMINISTRACAO | 1 | 1.348,97 | Sem rubrica |
| 1693 | SERV. ORGANIZACAO DOCUMENTOS | 1 | 8,79 | Sem rubrica |
| 1714 | CORREIO | 1 | 39,05 | Sem rubrica |
| 1723 | CAIXA LOCAL | 3 | 773,18 | Tratado em DEC-06 |
| 1747 | CONTRATO - LEITURA DE CONSUMOS | 1 | 470,00 | Sem rubrica |
| 1770 | CONSERV. EQUIP.SEGURANCA | 1 | 1.000,00 | Sem rubrica |
| 1818 | GESTAO ESOCIAL MENSAL | 1 | 200,00 | Sem rubrica |
| 19002 | COTAS DO MES SALAO DE FESTAS | 1 | 364,32 | Confere com balancete |
| 2002 | COTAS DO MES BENFEITORIAS | 66 | 3.036,00 | Relacionado a DEC-10 |
| 3002 | COTAS DO MES FUNDO DE RESERVA | 66 | 2.639,70 | Confere com balancete |
| 3500 | FUNDO DE RESERVA DESPESAS | 1 | 3.215,68 | Fecha com débito FR do balancete |

**Nota sobre valores elevados:** o valor de R$ 15.683,45 (1642) e R$ 11.512,84 (1643) **não é prova de erro** — os históricos (`SABESP .`, `COMGAS .`) indicam faturas de concessionárias, coerentes com o porte do condomínio. A recomendação é conferir as faturas, não reclassificar por valor.

---

## REGISTRO DE DECISÕES — CAMPO A PREENCHER PELO RESPONSÁVEL

Para cada decisão acima, o responsável deverá preencher:

| Campo | Valor neste dossiê |
|-------|--------------------|
| Decisão tomada | **AGUARDANDO DECISÃO** |
| Alternativa escolhida | **NÃO INFORMADO** |
| Justificativa | **NÃO INFORMADO** |
| Responsável | **NÃO INFORMADO** |
| Data da decisão | **NÃO INFORMADO** |
| Grau de certeza | **NÃO INFORMADO** |
| Reversível | Sim (registro novo, sem apagar o anterior) |

Nenhuma recomendação técnica deste dossiê foi registrada como decisão aprovada.

---

**FIM DO DOSSIÊ — aguardando decisões expressas do responsável pelo condomínio.**
