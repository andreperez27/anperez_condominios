# RELATÓRIO — MAPEAMENTO ESTRUTURAL DE CONTAS E RUBRICAS (QUINTA DA NIÁGARA)

**Data:** 22/11/2026
**Tipo:** diagnóstico e proposta. Nada foi cadastrado, gravado em banco ou commitado.
**Classificação final:** **APROVADO PARA REVISÃO HUMANA**.

---

## 0. Escopo e premissas

- `AGENTS.md` foi lido antes deste relatório e prevalece sobre qualquer hipótese aqui descrita.
- Nenhum arquivo original foi aberto para escrita, renomeado ou movido. Nenhuma conexão de escrita ao Supabase foi usada: as referências de rubricas, aliases, fundos e contas foram obtidas com `SELECT`.
- Nenhuma migration, RPC, view, grant, policy, identificação, apelido ou conta foi criada ou alterada. Nenhum `git add`, commit ou push.
- Leitura e escrita de arquivos feitas sempre em UTF-8 por Python (`open(..., encoding="utf-8", newline="")`). Nenhum `Set-Content`/`Out-File`.
- **Não há valores monetários neste relatório.** Há contagens, datas, códigos, classes e texto de histórico sanitizado. Detalhes numéricos ficaram em `dados_trabalho\diagnostico_estrutural.json`, fora do Git.
- Fornecedores são citados apenas por natureza (por exemplo, "fornecedor de pintura"), sem razão social.
- O anexo `TABELA_CODIGOS_PARA_REVISAO.xlsx` foi localizado em `C:\Users\andre\Downloads\` (não em `dados_trabalho\`) e lido somente leitura. A coluna **"Sua decisão" está vazia nas 92 linhas**. Portanto ele foi tratado como hipótese independente, nunca como confirmação: 76 classes propostas coincidem com as medidas deste relatório e 16 divergem (a lista de divergências está em `dados_trabalho\mapa_codigos_proposto.json`).

---

## 1. T1 — Reprodução das medições (H1 a H12)

Legenda: **CONFIRMADO**, **CONFIRMADO COM RESSALVA**, **DIVERGE**. Quando um número divergiu do esperado, o resultado não foi forçado.

| Hipótese | Resultado | Número medido / causa da divergência |
|---|---|---|
| H1 Integridade e layouts | **CONFIRMADO** | 18 arquivos, 11.439 lançamentos, 92 códigos; 7 `extrato_v3` e 11 `extrato_v2` (2025-07 a 2026-05); rodapé RESUMO em texto brasileiro nos 18; crédito, débito e saldo batem nos 18; saldo final de cada mês igual ao inicial do seguinte |
| H2 Código = fundo × 1000 + sufixo | **CONFIRMADO** | 92/92 códigos obedecem aos prefixos 1, 2, 3, 10, 15, 19; nomes dos fundos 2, 3, 10, 15 e 19 aparecem nas descrições dos sufixos 003 e 500; fundo 1 deduzido por exclusão. O sétimo fundo do remoto é `APL` (Aplicação Financeira), sem prefixo próprio no extrato |
| H3 Sufixos repetidos | **CONFIRMADO** | 001 atraso, 002 cota, 003 receita avulsa, 005 acordo, 998 multa, 999 antecipação, 500 despesa do fundo, 501 destino/reclassificação; a CC usa 1006, 1098 e 1099 e tem sufixos de receita 1–199 e despesa 500–899 |
| H4 Direção pura | **CONFIRMADO** | 38 crédito, 54 débito, **0 mistos** |
| H5 Composição do boleto | **CONFIRMADO COM RESSALVA** | 1.161 boletos `RC.UN` com `RB.`; presença: `1002` 1.158, `1010` 1.130, `1050` 1.072, `1052`/`1102`/`2002`/`3002` 1.161, `15002` 640 (desde 2025-12), `19002` 50 em 26 unidades; `1050` tem 56 valores distintos contra 4 de `1002`. Ressalva: 74 boletos têm 5 ou 6 linhas, fora da faixa 7–9 alegada (464 com 7, 593 com 8, 30 com 9) |
| H6 Histórico revela o tipo | **DIVERGE no número de modelos** | 10.775 créditos confirmados, mas **27 modelos normalizados**, não 30. Causa: a normalização adotada remove pontuação, colapsa dígitos em `#` e remove acentos; com outro recorte de separadores o total pode mudar. As 9 famílias citadas aparecem, além de `RC PRO UN`. Ver tabela abaixo |
| H7 Repartição entre fundos | **CONFIRMADO COM RESSALVA** | `1001`, `2001`, `3001`: 51 linhas e 15 unidades cada; comparando data+histórico+unidade (sem valor) os conjuntos são idênticos, mas os valores diferem entre fundos. `2998` e `3998`: 178 linhas, 40 unidades, conjuntos idênticos sem valor. Ressalva: a afirmação "mesmas linhas" só vale se o valor for excluído da comparação |
| H8 Reclassificação em pares | **CONFIRMADO COM RESSALVA** | 20 pares confirmados, 41 prováveis, 0 grupos n:m no teste global do dia inteiro. Casos dirigidos fecham: 2026-05-25 (5 créditos × 5 débitos), 2026-05-05 (1 × 1), 10003×1820 em 2026-05-25, 1041×2501 em cinco datas. Ressalva: o detector global de "grupo n:m" usou critério mais estrito (soma de todas as linhas do dia), por isso reportou 0; os grupos específicos foram confirmados por medição dirigida |
| H9 Fluxos com aplicação | **CONFIRMADO** | 4 saídas (`1821`, `3500`) em 2025-05-13, 2025-07-02 e 2026-10-06; 2 entradas (`3003` em 2026-02-03, `15003` em 2026-10-06). Nenhum par no extrato |
| H10 Códigos coringa | **CONFIRMADO COM RESSALVA** | `x003` e `x500` têm naturezas distintas conforme o histórico; `3500` contém notas reais de pintura e ISS; `2501` (5 linhas) e `15501` (6 linhas) aparecem como perna de débito dos pares. Ressalva: a regra de linha sozinha classifica essas linhas como despesa de fornecedor — a natureza de reclassificação só aparece no cruzamento T4 |
| H11 ISS retido | **CONFIRMADO COM RESSALVA** | Nas cinco notas do fornecedor de pintura citadas na hipótese há ISS em linha própria; intervalo de 26 a 35 dias em quatro notas. Na NF com múltiplos ISS o intervalo chega a 70 dias porque vários ISS foram ligados à mesma nota. Para os demais fornecedores continua hipótese |
| H12 Estorno | **CONFIRMADO** | `1042` em 2026-04-13; duas linhas de `1723` em 2026-04-10 com mesmo valor e direção oposta; uma terceira linha em 2026-07-01 também tem o mesmo valor, mas está fora da data |

### 1.1 Detalhe H1 — integridade mês a mês

| Competência | Layout | Crédito | Débito | Saldo | Contínuo | Rodapé |
|---|---|---|---|---|---|---|
| 2025-05 | extrato_v3 | OK | OK | OK | OK | texto BR |
| 2025-06 | extrato_v3 | OK | OK | OK | OK | texto BR |
| 2025-07 | extrato_v2 | OK | OK | OK | OK | texto BR |
| 2025-08 | extrato_v2 | OK | OK | OK | OK | texto BR |
| 2025-09 | extrato_v2 | OK | OK | OK | OK | texto BR |
| 2025-10 | extrato_v2 | OK | OK | OK | OK | texto BR |
| 2025-11 | extrato_v2 | OK | OK | OK | OK | texto BR |
| 2025-12 | extrato_v2 | OK | OK | OK | OK | texto BR |
| 2026-01 | extrato_v2 | OK | OK | OK | OK | texto BR |
| 2026-02 | extrato_v2 | OK | OK | OK | OK | texto BR |
| 2026-03 | extrato_v2 | OK | OK | OK | OK | texto BR |
| 2026-04 | extrato_v2 | OK | OK | OK | OK | texto BR |
| 2026-05 | extrato_v2 | OK | OK | OK | OK | texto BR |
| 2026-06 | extrato_v3 | OK | OK | OK | OK | texto BR |
| 2026-07 | extrato_v3 | OK | OK | OK | OK | texto BR |
| 2026-08 | extrato_v3 | OK | OK | OK | OK | texto BR |
| 2026-09 | extrato_v3 | OK | OK | OK | OK | texto BR |
| 2026-10 | extrato_v3 | OK | OK | OK | OK | texto BR |

### 1.2 Detalhe H6 — modelos de crédito medidos

| Modelo normalizado (dígitos -> #) | Códigos |
|---|---|
| `RC UN # RB # VC # # #` | 1002, 1010, 1015, 1050, 1052, 1102, 15002, 19002, 2002, 3002 |
| `RC PRO UN # RB # VC # # #` | 1002, 1010, 1050, 1052, 1102, 15002, 2002, 3002 |
| `RC ATR UN # RC # V # # #` | 1001, 15001, 19001, 2001, 3001 |
| `RC MLT UN # RC # V # # #` | 1098, 15998, 19998, 2998, 3998 |
| `ANTEC UN # RB # V # # #` | 1099, 15999, 19999, 2999, 3999 |
| `MUL DECOB UN # # # # RB #` | 1006, 15005, 2005, 3005 |
| `RC DECOB # RB # VC # # #` | 1006, 15005, 2005, 3005 |
| `RC ATR UN # CB # V # # #` | 1001, 15001, 2001, 3001 |
| `RC MLT UN # CB # V # # #` | 1098, 15998, 2998, 3998 |
| `ISS NF # fornecedor de pintura ABC LTDA` | 1041, 3003 |
| `VALOR REF ISENCAO UNID # # #` | 1002 |
| `COR MON DECOB # # # # RB #` | 1023 |
| `RENDIMENTOS APLICACAO FINANCEIRA # #` | 1026 |
| `FORNECEDOR fornecedor de piscina LTDAPARCELA # #` | 1041 |
| `DOC # FORNECEDOR fornecedor de piscina LTDA PARCELA # #` | 1041 |
| `# FORNECEDOR fornecedor de piscina PISCINAPARCELA # #` | 1041 |
| `DOC # FORNECEDOR fornecedor de piscinaPISCINAS LTDA PARCELA # #` | 1041 |
| `DOC # FORN fornecedor de piscina PISCINALTDA PARCELAS # # # # E # #` | 2003 |
| `CUSTAS # RB # VC # # #` | 1024 |
| `TRANSFERENCIA banco da aplicacao fornecedor de pintura` | 3003 |
| `DEVOLUCAO DO CAIXA DESPESAS LOCAIS` | 1042 |
| `REALIZACAO DE ASSEMBLEIA ORDINARIAOU EXTRAORDINARIA DIGITAL NF #` | 1041 |
| `fornecedor de pintura ABC LTDA NF # SERVICOS PINTURA PREDIAL` | 1041 |
| `# # FORNECEDOR fornecedor de pintura ABC LTDA` | 1041 |
| `fornecedor de pintura ABC LTDANF # SERVICOS PINTURA PREDIAL` | 3003 |
| `TRANSF REG SALDO ENTRE CONTAS` | 10003 |
| `TRANSFERENCIA DA CONTA APLICACAO servico de epoxi` | 15003 |

### 1.3 Detalhe H11 e H12

| Nota | Linhas da nota | Linhas de ISS | ISS com nota anterior | Dias (mín–máx) |
|---|---:|---:|---:|---|
| NF A | 1 | 1 | 1 | 26–26 |
| NF B | 1 | 5 | 5 | 31–70 |
| NF C | 1 | 1 | 1 | 35–35 |
| NF D | 1 | 1 | 1 | 35–35 |
| NF E | 1 | 1 | 1 | 31–31 |

| Data | Linhas de `1723` com o mesmo valor e direção oposta |
|---|---:|
| 2026-04-10 | 2 |
| 2026-07-01 | 1 |

---

## 2. T2 — Prefixo contra fontes independentes

Comparação feita entre a soma das linhas de **cota do mês** de cada prefixo no extrato e os totais de arrecadação do balancete; e entre essa mesma soma e a coluna de crédito da planilha-resumo do app antigo. Células sem linha correspondente na fonte são `N/A`.

- Balancete: **81 OK**, **0 DIVERGE**, **9 N/A** (PINT em 8 competências e SAL em 1, em que a rubrica não aparece).
- Planilha-resumo (78 blocos mensais de 2020-05 a 2026-10; traz só CONTA CONDOMINIO, FUNDO DE RESERVA e SALÃO DE FESTAS): comparando com a cota do mês, **11 OK / 43 DIVERGE / 36 N/A**. Comparando a coluna de crédito da planilha com o **total de créditos do prefixo**, **36 OK / 18 DIVERGE / 36 N/A** — as 18 divergências são todas de `CC`.
- Interpretação: a planilha antiga parece registrar o total de créditos do fundo, não apenas a cota; mesmo assim a conta condomínio não fecha em nenhum mês, o que reforça a ressalva da H7 (valores por fundo diferem entre fontes). **Não foi forçado nenhum OK.**

| Mês | CC bal | BENF bal | FR bal | PA bal | PINT bal | SAL bal | CC plan | FR plan | SAL plan |
|---|---|---|---|---|---|---|---|---|---|
| 2025-05 | OK | OK | OK | N/A | N/A | OK | DIVERGE | DIVERGE | OK |
| 2025-06 | OK | OK | OK | N/A | N/A | OK | DIVERGE | DIVERGE | OK |
| 2025-07 | OK | OK | OK | N/A | N/A | OK | DIVERGE | DIVERGE | DIVERGE |
| 2025-08 | OK | OK | OK | N/A | N/A | OK | DIVERGE | DIVERGE | OK |
| 2025-09 | OK | OK | OK | N/A | N/A | OK | DIVERGE | DIVERGE | DIVERGE |
| 2025-10 | OK | OK | OK | N/A | N/A | OK | DIVERGE | DIVERGE | OK |
| 2025-11 | OK | OK | OK | N/A | N/A | OK | DIVERGE | DIVERGE | OK |
| 2025-12 | OK | OK | OK | N/A | OK | OK | DIVERGE | DIVERGE | DIVERGE |
| 2026-01 | OK | OK | OK | N/A | OK | OK | DIVERGE | DIVERGE | OK |
| 2026-02 | OK | OK | OK | N/A | OK | OK | DIVERGE | DIVERGE | OK |
| 2026-03 | OK | OK | OK | N/A | OK | OK | DIVERGE | DIVERGE | OK |
| 2026-04 | OK | OK | OK | N/A | N/A | OK | DIVERGE | DIVERGE | OK |
| 2026-05 | OK | OK | OK | N/A | OK | OK | DIVERGE | DIVERGE | DIVERGE |
| 2026-06 | OK | OK | OK | N/A | OK | OK | DIVERGE | DIVERGE | OK |
| 2026-07 | OK | OK | OK | N/A | OK | N/A | DIVERGE | DIVERGE | DIVERGE |
| 2026-08 | OK | OK | OK | N/A | OK | OK | DIVERGE | DIVERGE | DIVERGE |
| 2026-09 | OK | OK | OK | N/A | OK | OK | DIVERGE | DIVERGE | OK |
| 2026-10 | OK | OK | OK | N/A | OK | OK | DIVERGE | DIVERGE | DIVERGE |

---

## 3. T3 — Regras de linha

Protótipo em `scripts/diagnostico/analise_estrutural_quinta_niagara.py`, função `classificar_linha()`. A regra usa somente o histórico normalizado (sem acento, maiúculas, pontuação removida, dígitos substituídos por `#`); **valor nunca entra na decisão**.

| Saida | Linhas |
|---|---:|
| `RECEITA_BOLETO` | 8719 |
| `RECEITA_MULTA` | 971 |
| `DESPESA_FORNECEDOR` | 511 |
| `RECEITA_ACORDO` | 422 |
| `CORRECAO_MONETARIA` | 363 |
| `RECEITA_ATRASO` | 181 |
| `RECEITA_ANTECIPACAO` | 97 |
| `CAIXA_LOCAL` | 78 |
| `ISS_RETIDO` | 69 |
| `RENDIMENTO` | 18 |
| `FLUXO_APLICACAO_SAIDA` | 4 |
| `ESTORNO` | 2 |
| `FLUXO_APLICACAO_ENTRADA` | 2 |
| `REGULARIZACAO` | 2 |
| **INDETERMINADA** | **0** |

**Alvo atingido: zero `INDETERMINADA` nos 11.439 lançamentos / 92 códigos.** Os 10 resíduos da primeira execução foram: variante `RC PRO UN` (7 linhas de boleto), `DESC REEMB` (1 estorno), fornecedor abreviado `FORN` (1 despesa) e `DOC # FORN ...` (1 despesa). Todos foram absorvidos por regras explícitas, sem inventar classe nova.

---

## 4. T4 — Pares, fluxos e resíduos

Busca implementada no mesmo protótipo, com três critérios distintos:

- **par confirmado:** histórico normalizado idêntico, valor idêntico ao centavo, mesmo dia, direções opostas e fundos diferentes (prefixo mais longo): 20.
- **par provável:** mesmo valor, token comum de documento/fornecedor, até 35 dias, direções opostas: 41.
- **grupo n:m:** soma dos créditos igual à soma dos débitos na mesma data, com texto compatível. O teste global retornou 0; os casos dirigidos da hipótese H8 fecharam (5×5 em 2026-05-25 e 1×1 em 2026-05-05).
- **sem par:** fluxos com a aplicação e o resíduo de 2026-05-15.

| Tipo | Quantidade |
|---|---:|
| par confirmado | 20 |
| par provavel | 41 |
| grupo n:m global | 0 |
| fluxo com aplicacao (sem par) | 6 |
| residuo 1041 sem destino | 1 |

Residuos (codigo, data, texto sanitizado, sem valor):

- `1821` / `3500` — 4 linhas, saida para a conta de investimento, sem par no extrato.
- `3003` / `15003` — 2 linhas, entrada da aplicacao, sem par no extrato.
- `1041` — 1 linha em 2026-05-15, texto `REALIZACAO DE ASSEMBLEIA ... NF #`, sem destino encontrado.

**Nenhum par foi aceito apenas por valor igual.** Onde o texto divergia (NF `140/467` versus `140467`), o casamento usou normalização de documento e a soma do grupo; onde não havia texto de destino, a linha ficou como resíduo.

---

## 5. T5 — Tabela de proposta (92 códigos)

Colunas: `codigo`, `fundo_prefixo`, `fundo_sigla`, `sufixo`, `funcao_sufixo`, `direcao`, `descricao_extrato`, `classe_proposta`, `natureza_padrao`, `regra_de_linha`, `rubrica_existente_sugerida`, `alias_existente`, `nome_padronizado_sugerido`, `confianca_fundo_natureza`, `confianca_nome_rubrica`, `evidencia`, `pendencia`.

O mesmo conteúdo, em UTF-8 com separador `;`, está em `docs/MAPA_CODIGOS_PROPOSTO_QUINTA_NIAGARA.csv`.

**Regras aplicadas:**

- Rubrica existente só foi vinculada quando há descrição idêntica ou alias idêntico — nunca por semelhança. 50 dos 92 códigos receberam rubrica/alias existente; os demais ficaram com `confianca_nome_rubrica = BAIXA` e nome a confirmar.
- Códigos `x003`, `x500`, `x501`, de regularização, transferência, estorno e caixa **não têm rubrica fixa**: a classe vem da regra de linha (T3).
- As 31 rubricas atuais não cobrem todas as funções medidas; as faltantes estão listadas no item 8 e **não foram criadas**.
- `instituicao_financeira` permanece sem proposta: o extrato não identifica banco.

| codigo | fundo_prefixo | fundo_sigla | sufixo | funcao_sufixo | direcao | descricao_extrato | classe_proposta | natureza_padrao | regra_de_linha | rubrica_existente_sugerida | alias_existente | nome_padronizado_sugerido | confianca_fundo_natureza | confianca_nome_rubrica | evidencia | pendencia |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 10003 | 10 | PA | 3 | receita avulsa do fundo | credito | PORTA AUTOMATICA RECEITAS | REGULARIZACAO_ENTRE_FUNDOS | transferencia | sim |  |  | PORTA AUTOMATICA RECEITAS | ALTA | BAIXA | extrato_2026-05.xls L594; sufixo 3; mapa_contas.yaml | regra de linha obrigatoria; nome/rubrica a confirmar; criar rubrica se aprovado |
| 1001 | 10 | PA | 1 | atraso | credito | CONDOMINOS EM ATRASO | RECEITA_ATRASO | receita | nao | ATRASO_COTA | ATRASO_COTA | CONDOMINOS EM ATRASO | ALTA | ALTA | extrato_2025-05.xls L4; sufixo 1; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 1002 | 10 | PA | 2 | cota do mes | credito | COTAS CONDOMINIAIS | RECEITA_BOLETO_UNIDADE | receita | nao | COTA_CONDOMINIAL | COTA_CONDOMINIAL | COTAS CONDOMINIAIS | ALTA | ALTA | extrato_2025-05.xls L6; sufixo 2; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 1006 | 10 | PA | 6 | acordo (numeracao propria da CC) | credito | RECEITA PARCELAS ACORDO | RECEITA_ACORDO | receita | nao | ACORDOS | ACORDOS | RECEITA PARCELAS ACORDO | ALTA | ALTA | extrato_2025-05.xls L72; sufixo 6; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 1010 | 10 | PA | 10 | catalogo detalhado da CC | credito | CONSUMO DE GAS | RECEITA_OUTRAS | receita | nao | GAS | GAS/DESPESA_GAS | CONSUMO DE GAS | ALTA | ALTA | extrato_2025-05.xls L92; sufixo 10; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 1015 | 10 | PA | 15 | catalogo detalhado da CC | credito | RECEITAS EVENTUAIS | RECEITA_OUTRAS | receita | nao | RECEITAS_EVENTUAIS | RECEITAS_EVENTUAIS | RECEITAS EVENTUAIS | ALTA | ALTA | extrato_2025-07.xls L170; sufixo 15; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 1023 | 10 | PA | 23 | catalogo detalhado da CC | credito | CORRECAO MONETARIA | RECEITA_CORRECAO_MONETARIA | receita | nao | CORRECAO_MONETARIA | CORRECAO_MONETARIA | CORRECAO MONETARIA | ALTA | ALTA | extrato_2025-05.xls L157; sufixo 23; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 1024 | 10 | PA | 24 | catalogo detalhado da CC | credito | CUSTAS PROCESSUAIS | RECEITA_OUTRAS | receita | nao |  |  | CUSTAS PROCESSUAIS | ALTA | BAIXA | extrato_2025-10.xls L183; sufixo 24; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1026 | 10 | PA | 26 | catalogo detalhado da CC | credito | REND.APLIC.FINANC | RENDIMENTO_APLICACAO | receita | nao | RENDIMENTO_APLICACAO | RENDIMENTO_APLICACAO | REND.APLIC.FINANC | ALTA | ALTA | extrato_2025-05.xls L164; sufixo 26; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 1041 | 10 | PA | 41 | catalogo detalhado da CC | credito | TRANSF. REGUL. ENTRE CONTAS | RECEITA_OUTRAS | receita | nao | TRANSFERENCIA_CONTAS | TRANSFERENCIA_CONTAS | TRANSF. REGUL. ENTRE CONTAS | ALTA | ALTA | extrato_2025-05.xls L165; sufixo 41; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 1042 | 10 | PA | 42 | catalogo detalhado da CC | credito | ESTORNO | ESTORNO | estorno | sim |  |  | ESTORNO | ALTA | BAIXA | extrato_2026-04.xls L147; sufixo 42; mapa_contas.yaml | regra de linha obrigatoria; nome/rubrica a confirmar; criar rubrica se aprovado |
| 1050 | 10 | PA | 50 | catalogo detalhado da CC | credito | MANUTENCOES DIVERSAS | RECEITA_BOLETO_UNIDADE | receita | nao |  |  | MANUTENCOES DIVERSAS | ALTA | BAIXA | extrato_2025-05.xls L167; sufixo 50; mapa_contas.yaml | nome real pendente (mapa antigo divergente); nome/rubrica a confirmar; criar rubrica se aprovado |
| 10500 | 10 | PA | 500 | despesa do fundo | debito | PORTA AUTOMATICA DESPESAS | DESPESA_FUNDO_CORINGA | despesa | sim |  |  | PORTA AUTOMATICA DESPESAS | ALTA | BAIXA | extrato_2026-04.xls L564; sufixo 500; regra estrutural | regra de linha obrigatoria; nome/rubrica a confirmar; criar rubrica se aprovado |
| 1052 | 10 | PA | 52 | catalogo detalhado da CC | credito | CONSUMO DE AGUA | RECEITA_OUTRAS | receita | nao | AGUA | DESPESA_AGUA/AGUA | CONSUMO DE AGUA | ALTA | ALTA | extrato_2025-05.xls L233; sufixo 52; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 1098 | 10 | PA | 98 | multa | credito | MULTAS | RECEITA_MULTA | receita | nao | MULTAS | MULTAS | MULTAS | ALTA | ALTA | extrato_2025-05.xls L299; sufixo 98; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 1099 | 10 | PA | 99 | antecipacao | credito | ANTECIPACOES | RECEITA_ANTECIPACAO | receita | nao | ANTECIPACOES | ANTECIPACOES | ANTECIPACOES | ALTA | ALTA | extrato_2025-05.xls L306; sufixo 99; regra estrutural | nenhuma; rubrica existente vinculada por descricao identica |
| 1102 | 1 | CC | 102 | catalogo detalhado da CC | credito | TAXA DE ADMINISTRACAO | RECEITA_BOLETO_UNIDADE | receita | nao | TAXA_ADMINISTRACAO | TAXA_ADMINISTRACAO | TAXA DE ADMINISTRACAO | ALTA | ALTA | extrato_2025-05.xls L308; sufixo 102; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 15001 | 15 | PINT | 1 | atraso | credito | CONDOMINOS EM ATRASO | RECEITA_ATRASO | receita | nao | ATRASO_COTA | ATRASO_COTA | CONDOMINOS EM ATRASO | ALTA | ALTA | extrato_2026-01.xls L579; sufixo 1; regra estrutural | nenhuma; rubrica existente vinculada por descricao identica |
| 15002 | 15 | PINT | 2 | cota do mes | credito | COTAS DO MES MANUT. PINTURA | RECEITA_BOLETO_UNIDADE | receita | nao | MANUT_PINTURA | MANUT_PINTURA | COTAS DO MES MANUT. PINTURA | ALTA | ALTA | extrato_2025-12.xls L587; sufixo 2; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 15003 | 15 | PINT | 3 | receita avulsa do fundo | credito | MANUTENCAO PINTURA RECEITAS | TRANSFERENCIA_COM_APLICACAO | transferencia | sim |  |  | MANUTENCAO PINTURA RECEITAS | ALTA | BAIXA | extrato_2026-10.xls L747; sufixo 3; regra estrutural | regra de linha obrigatoria; nome/rubrica a confirmar; criar rubrica se aprovado |
| 15005 | 15 | PINT | 5 | acordo | credito | RECEITA PARCELAS ACORDO | RECEITA_ACORDO | receita | nao | ACORDOS | ACORDOS | RECEITA PARCELAS ACORDO | ALTA | ALTA | extrato_2026-03.xls L653; sufixo 5; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 1521 | 15 | PINT | 521 | catalogo detalhado da CC | debito | TRIBUTOS FOLHA E FORNECEDORES | DESPESA_FUNDO_CORINGA | despesa | nao | TRIBUTOS_FOLHA | TRIBUTOS_FOLHA | TRIBUTOS FOLHA E FORNECEDORES | ALTA | ALTA | extrato_2025-05.xls L374; sufixo 521; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 15500 | 15 | PINT | 500 | despesa do fundo | debito | MANUTENCAO PINTURA DESPESAS | DESPESA_FUNDO_CORINGA | despesa | sim |  |  | MANUTENCAO PINTURA DESPESAS | ALTA | BAIXA | extrato_2026-06.xls L730; sufixo 500; regra estrutural | regra de linha obrigatoria; nome/rubrica a confirmar; criar rubrica se aprovado |
| 15501 | 15 | PINT | 501 | diversos / destino de reclassificacao | debito | DIVERSOS | DESTINO_RECLASSIFICACAO | despesa | sim | DIVERSOS | DIVERSOS | DIVERSOS | ALTA | ALTA | extrato_2026-05.xls L660; sufixo 501; mapa_contas.yaml | regra de linha obrigatoria; nenhuma; rubrica existente vinculada por descricao identica |
| 1561 | 15 | PINT | 561 | catalogo detalhado da CC | debito | CONSERVACAO DE PISCINA | DESPESA_FUNDO_CORINGA | despesa | nao | CONSERVACAO_PISCINA | CONSERVACAO_PISCINA | CONSERVACAO DE PISCINA | ALTA | ALTA | extrato_2025-05.xls L375; sufixo 561; regra estrutural | nenhuma; rubrica existente vinculada por descricao identica |
| 1562 | 15 | PINT | 562 | catalogo detalhado da CC | debito | CONSERV. E PRODUTOS P/JARDIM | DESPESA_FUNDO_CORINGA | despesa | nao |  |  | CONSERV. E PRODUTOS P/JARDIM | ALTA | BAIXA | extrato_2025-05.xls L378; sufixo 562; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1563 | 15 | PINT | 563 | catalogo detalhado da CC | debito | CONSERVACAO PORTA AUTOMATICA | DESPESA_FUNDO_CORINGA | despesa | nao | CONSERVE_PORTA | CONSERVE_PORTA | CONSERVACAO PORTA AUTOMATICA | ALTA | ALTA | extrato_2025-05.xls L379; sufixo 563; regra estrutural | nenhuma; rubrica existente vinculada por descricao identica |
| 1564 | 15 | PINT | 564 | catalogo detalhado da CC | debito | CONSERVACAO DE BOMBAS | DESPESA_FUNDO_CORINGA | despesa | nao |  |  | CONSERVACAO DE BOMBAS | ALTA | BAIXA | extrato_2025-05.xls L380; sufixo 564; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1566 | 15 | PINT | 566 | catalogo detalhado da CC | debito | CONSERVACAO PORT.ELETRONICO | DESPESA_FUNDO_CORINGA | despesa | nao |  |  | CONSERVACAO PORT.ELETRONICO | ALTA | BAIXA | extrato_2026-02.xls L368; sufixo 566; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1575 | 15 | PINT | 575 | catalogo detalhado da CC | debito | EXTINT. INCENDIO/PRESSURIZACAO | DESPESA_FUNDO_CORINGA | despesa | nao |  |  | EXTINT. INCENDIO/PRESSURIZACAO | ALTA | BAIXA | extrato_2025-08.xls L384; sufixo 575; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1576 | 15 | PINT | 576 | catalogo detalhado da CC | debito | MANUT.DEDETIZACAO/DESOBSTRUCAO | DESPESA_FUNDO_CORINGA | despesa | nao |  |  | MANUT.DEDETIZACAO/DESOBSTRUCAO | ALTA | BAIXA | extrato_2025-08.xls L385; sufixo 576; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1582 | 15 | PINT | 582 | catalogo detalhado da CC | debito | CONSERVACAO DE ELEVADOR | DESPESA_FUNDO_CORINGA | despesa | nao | CONSERVE_ELEVADOR | CONSERVE_ELEVADOR | CONSERVACAO DE ELEVADOR | ALTA | ALTA | extrato_2025-05.xls L381; sufixo 582; regra estrutural | nenhuma; rubrica existente vinculada por descricao identica |
| 1583 | 15 | PINT | 583 | catalogo detalhado da CC | debito | PECAS PARA ELEVADORES | DESPESA_FUNDO_CORINGA | despesa | nao |  |  | PECAS PARA ELEVADORES | ALTA | BAIXA | extrato_2025-08.xls L387; sufixo 583; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1592 | 15 | PINT | 592 | catalogo detalhado da CC | debito | MANUT. EQ. GINASTICA | DESPESA_FUNDO_CORINGA | despesa | nao |  |  | MANUT. EQ. GINASTICA | ALTA | BAIXA | extrato_2025-05.xls L382; sufixo 592; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 15998 | 15 | PINT | 998 | multa | credito | MULTAS ARRECADADAS | RECEITA_MULTA | receita | nao | MULTAS | MULTAS | MULTAS ARRECADADAS | ALTA | ALTA | extrato_2025-12.xls L654; sufixo 998; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 15999 | 15 | PINT | 999 | antecipacao | credito | COTAS RECEB.P/ANTECIPACAO | RECEITA_ANTECIPACAO | receita | nao | ANTECIPACOES | ANTECIPACOES | COTAS RECEB.P/ANTECIPACAO | ALTA | ALTA | extrato_2026-06.xls L740; sufixo 999; regra estrutural | nenhuma; rubrica existente vinculada por descricao identica |
| 1610 | 1 | CC | 610 | catalogo detalhado da CC | debito | ATESTADO AVCB | DESPESA_RUBRICA_CC | despesa | nao |  |  | ATESTADO AVCB | ALTA | BAIXA | extrato_2025-08.xls L393; sufixo 610; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1621 | 1 | CC | 621 | catalogo detalhado da CC | debito | MATERIAL DE LIMPEZA | DESPESA_RUBRICA_CC | despesa | nao | MATERIAL_LIMPEZA | MATERIAL_LIMPEZA | MATERIAL DE LIMPEZA | ALTA | ALTA | extrato_2025-05.xls L384; sufixo 621; regra estrutural | nenhuma; rubrica existente vinculada por descricao identica |
| 1623 | 1 | CC | 623 | catalogo detalhado da CC | debito | SERVICOS ELETRICOS | DESPESA_RUBRICA_CC | despesa | nao | CONCESSAO_SERVICOS | CONCESSAO_SERVICOS | SERVICOS ELETRICOS | ALTA | ALTA | extrato_2025-05.xls L387; sufixo 623; regra estrutural | nenhuma; rubrica existente vinculada por descricao identica |
| 1624 | 1 | CC | 624 | catalogo detalhado da CC | debito | SERVICOS HIDRAULICOS | DESPESA_RUBRICA_CC | despesa | nao | SERVICOS_HIDRAULICOS | SERVICOS_HIDRAULICOS | SERVICOS HIDRAULICOS | ALTA | ALTA | extrato_2025-12.xls L384; sufixo 624; regra estrutural | nenhuma; rubrica existente vinculada por descricao identica |
| 1634 | 1 | CC | 634 | catalogo detalhado da CC | debito | SUBST/INSTALACAO/REPAROS | DESPESA_RUBRICA_CC | despesa | nao |  |  | SUBST/INSTALACAO/REPAROS | ALTA | BAIXA | extrato_2026-03.xls L386; sufixo 634; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1641 | 1 | CC | 641 | catalogo detalhado da CC | debito | CONSUMO DE LUZ | DESPESA_RUBRICA_CC | despesa | nao | ENERGIA_AREA_COMUM | ENERGIA_AREA_COMUM | CONSUMO DE LUZ | ALTA | ALTA | extrato_2025-05.xls L388; sufixo 641; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 1642 | 1 | CC | 642 | catalogo detalhado da CC | debito | CONSUMO DE AGUA | DESPESA_RUBRICA_CC | despesa | nao | AGUA | DESPESA_AGUA/AGUA | CONSUMO DE AGUA | ALTA | ALTA | extrato_2025-05.xls L390; sufixo 642; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 1643 | 1 | CC | 643 | catalogo detalhado da CC | debito | CONSUMO DE GAS | DESPESA_RUBRICA_CC | despesa | nao | GAS | GAS/DESPESA_GAS | CONSUMO DE GAS | ALTA | ALTA | extrato_2025-05.xls L391; sufixo 643; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 1644 | 1 | CC | 644 | catalogo detalhado da CC | debito | TELEFONE | DESPESA_RUBRICA_CC | despesa | nao |  |  | TELEFONE | ALTA | BAIXA | extrato_2025-05.xls L392; sufixo 644; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1647 | 1 | CC | 647 | catalogo detalhado da CC | debito | MANUT AREAS COMUNS | DESPESA_RUBRICA_CC | despesa | nao | MANUT_COMUM | MANUT_COMUM | MANUT AREAS COMUNS | ALTA | ALTA | extrato_2025-06.xls L382; sufixo 647; regra estrutural | nenhuma; rubrica existente vinculada por descricao identica |
| 1648 | 1 | CC | 648 | catalogo detalhado da CC | debito | LEITURA DE CONSUMOS | DESPESA_RUBRICA_CC | despesa | nao | LEITURA_CONSUMOS | LEITURA_CONSUMOS | LEITURA DE CONSUMOS | ALTA | ALTA | extrato_2025-05.xls L393; sufixo 648; regra estrutural | nenhuma; rubrica existente vinculada por descricao identica |
| 1649 | 1 | CC | 649 | catalogo detalhado da CC | debito | COMPRA DE AGUA | DESPESA_RUBRICA_CC | despesa | nao | DESPESA_AGUA |  | COMPRA DE AGUA | ALTA | ALTA | extrato_2025-05.xls L397; sufixo 649; regra estrutural | nenhuma; rubrica existente vinculada por descricao identica |
| 1653 | 1 | CC | 653 | catalogo detalhado da CC | debito | MATERIAIS DE CONSTRUCAO/MANUT. | DESPESA_RUBRICA_CC | despesa | nao |  |  | MATERIAIS DE CONSTRUCAO/MANUT. | ALTA | BAIXA | extrato_2025-08.xls L406; sufixo 653; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1662 | 1 | CC | 662 | catalogo detalhado da CC | debito | CUSTAS/HONORARIOS ADVOCATICIOS | DESPESA_RUBRICA_CC | despesa | nao |  |  | CUSTAS/HONORARIOS ADVOCATICIOS | ALTA | BAIXA | extrato_2025-05.xls L398; sufixo 662; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1667 | 1 | CC | 667 | catalogo detalhado da CC | debito | DESPESA C/PESSOAL-TERCEIRIZADO | DESPESA_RUBRICA_CC | despesa | nao | DESPESA_PESSOAL | DESPESA_PESSOAL | DESPESA C/PESSOAL-TERCEIRIZADO | ALTA | ALTA | extrato_2025-05.xls L399; sufixo 667; regra estrutural | nenhuma; rubrica existente vinculada por descricao identica |
| 1677 | 1 | CC | 677 | catalogo detalhado da CC | debito | DESPESAS COM CARTORIO | DESPESA_RUBRICA_CC | despesa | nao |  |  | DESPESAS COM CARTORIO | ALTA | BAIXA | extrato_2025-07.xls L424; sufixo 677; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1681 | 1 | CC | 681 | catalogo detalhado da CC | debito | HONORARIOS POR ADMINISTRACAO | DESPESA_RUBRICA_CC | despesa | nao |  |  | HONORARIOS POR ADMINISTRACAO | ALTA | BAIXA | extrato_2025-05.xls L403; sufixo 681; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1685 | 1 | CC | 685 | catalogo detalhado da CC | debito | ASSEMBLEIA/REUNIAO | DESPESA_RUBRICA_CC | despesa | nao |  |  | ASSEMBLEIA/REUNIAO | ALTA | BAIXA | extrato_2025-06.xls L392; sufixo 685; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1690 | 1 | CC | 690 | catalogo detalhado da CC | debito | OBRIGACOES ACESSORIAS DP | DESPESA_RUBRICA_CC | despesa | nao |  |  | OBRIGACOES ACESSORIAS DP | ALTA | BAIXA | extrato_2026-01.xls L400; sufixo 690; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1693 | 1 | CC | 693 | catalogo detalhado da CC | debito | SERV. ORGANIZACAO DOCUMENTOS | DESPESA_RUBRICA_CC | despesa | nao |  |  | SERV. ORGANIZACAO DOCUMENTOS | ALTA | BAIXA | extrato_2025-05.xls L404; sufixo 693; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1702 | 1 | CC | 702 | catalogo detalhado da CC | debito | ISENCAO DO SINDICO | DESPESA_RUBRICA_CC | despesa | nao |  |  | ISENCAO DO SINDICO | ALTA | BAIXA | extrato_2025-05.xls L405; sufixo 702; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1712 | 1 | CC | 712 | catalogo detalhado da CC | debito | DESPESAS OPERACIONAIS | DESPESA_RUBRICA_CC | despesa | nao |  |  | DESPESAS OPERACIONAIS | ALTA | BAIXA | extrato_2026-01.xls L402; sufixo 712; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1714 | 1 | CC | 714 | catalogo detalhado da CC | debito | CORREIO | DESPESA_RUBRICA_CC | despesa | nao |  |  | CORREIO | ALTA | BAIXA | extrato_2025-05.xls L406; sufixo 714; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1721 | 1 | CC | 721 | catalogo detalhado da CC | debito | SEGURO PREDIAL | DESPESA_RUBRICA_CC | despesa | nao |  |  | SEGURO PREDIAL | ALTA | BAIXA | extrato_2025-11.xls L378; sufixo 721; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1723 | 1 | CC | 723 | catalogo detalhado da CC | debito | CAIXA LOCAL | CAIXA_LOCAL | caixa | sim | CAIXA_LOCAL | CAIXA_LOCAL/CAIXA_LOCAL | CAIXA LOCAL | ALTA | ALTA | extrato_2025-05.xls L407; sufixo 723; mapa_contas.yaml | regra de linha obrigatoria; nenhuma; rubrica existente vinculada por descricao identica |
| 1725 | 1 | CC | 725 | catalogo detalhado da CC | debito | CERTIFICACAO DIGITAL | DESPESA_RUBRICA_CC | despesa | nao |  |  | CERTIFICACAO DIGITAL | ALTA | BAIXA | extrato_2026-04.xls L394; sufixo 725; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1732 | 1 | CC | 732 | catalogo detalhado da CC | debito | LOCACAO DE EQUIPAMENTOS | DESPESA_RUBRICA_CC | despesa | nao |  |  | LOCACAO DE EQUIPAMENTOS | ALTA | BAIXA | extrato_2025-09.xls L372; sufixo 732; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1733 | 1 | CC | 733 | catalogo detalhado da CC | debito | AQUIS DE EQUIPAMENTOS/PECAS | DESPESA_RUBRICA_CC | despesa | nao |  |  | AQUIS DE EQUIPAMENTOS/PECAS | ALTA | BAIXA | extrato_2025-06.xls L400; sufixo 733; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1743 | 1 | CC | 743 | catalogo detalhado da CC | debito | TELEFONE / INTERNET | DESPESA_RUBRICA_CC | despesa | nao |  |  | TELEFONE / INTERNET | ALTA | BAIXA | extrato_2026-02.xls L398; sufixo 743; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1747 | 1 | CC | 747 | catalogo detalhado da CC | debito | CONTRATO - LEITURA DE CONSUMOS | DESPESA_RUBRICA_CC | despesa | nao |  |  | CONTRATO - LEITURA DE CONSUMOS | ALTA | BAIXA | extrato_2025-05.xls L410; sufixo 747; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1770 | 1 | CC | 770 | catalogo detalhado da CC | debito | CONSERV. EQUIP.SEGURANCA | DESPESA_RUBRICA_CC | despesa | nao |  |  | CONSERV. EQUIP.SEGURANCA | ALTA | BAIXA | extrato_2025-05.xls L411; sufixo 770; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1772 | 1 | CC | 772 | catalogo detalhado da CC | debito | CONSERV.EQUIPAMENTOS DIVERSOS | DESPESA_RUBRICA_CC | despesa | nao |  |  | CONSERV.EQUIPAMENTOS DIVERSOS | ALTA | BAIXA | extrato_2025-07.xls L432; sufixo 772; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1803 | 1 | CC | 803 | catalogo detalhado da CC | debito | DESCONTO REEMBOLSO | DESPESA_RUBRICA_CC | despesa | nao |  |  | DESCONTO REEMBOLSO | ALTA | BAIXA | extrato_2025-10.xls L425; sufixo 803; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1818 | 1 | CC | 818 | catalogo detalhado da CC | debito | GESTAO ESOCIAL MENSAL | DESPESA_RUBRICA_CC | despesa | nao |  |  | GESTAO ESOCIAL MENSAL | ALTA | BAIXA | extrato_2025-05.xls L412; sufixo 818; regra estrutural | nome/rubrica a confirmar; criar rubrica se aprovado |
| 1820 | 1 | CC | 820 | catalogo detalhado da CC | debito | TRANSF.REGUL. ENTRE CONTAS | REGULARIZACAO_ENTRE_FUNDOS | transferencia | sim | TRANSFERENCIA_CONTAS | TRANSFERENCIA_CONTAS | TRANSF.REGUL. ENTRE CONTAS | ALTA | ALTA | extrato_2025-07.xls L434; sufixo 820; regra estrutural | regra de linha obrigatoria; nenhuma; rubrica existente vinculada por descricao identica |
| 1821 | 1 | CC | 821 | catalogo detalhado da CC | debito | TRANSFERENCIAS | TRANSFERENCIA_COM_APLICACAO | transferencia | sim | TRANSFERENCIA_CONTAS | TRANSFERENCIA_CONTAS | TRANSFERENCIAS | ALTA | ALTA | extrato_2025-07.xls L435; sufixo 821; regra estrutural | regra de linha obrigatoria; nenhuma; rubrica existente vinculada por descricao identica |
| 19001 | 19 | SAL | 1 | atraso | credito | CONDOMINOS EM ATRASO | RECEITA_ATRASO | receita | nao | ATRASO_COTA | ATRASO_COTA | CONDOMINOS EM ATRASO | ALTA | ALTA | extrato_2026-05.xls L671; sufixo 1; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 19002 | 19 | SAL | 2 | cota do mes | credito | COTAS DO MES SALAO DE FESTAS | RECEITA_BOLETO_UNIDADE | receita | nao | SALAO_FESTAS | SALAO_FESTAS | COTAS DO MES SALAO DE FESTAS | ALTA | ALTA | extrato_2025-05.xls L578; sufixo 2; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 19500 | 19 | SAL | 500 | despesa do fundo | debito | SALAO DE FESTAS DESPESAS | DESPESA_FUNDO_CORINGA | despesa | sim |  |  | SALAO DE FESTAS DESPESAS | ALTA | BAIXA | extrato_2026-04.xls L575; sufixo 500; regra estrutural | regra de linha obrigatoria; nome/rubrica a confirmar; criar rubrica se aprovado |
| 19998 | 19 | SAL | 998 | multa | credito | MULTAS ARRECADADAS | RECEITA_MULTA | receita | nao | MULTAS | MULTAS | MULTAS ARRECADADAS | ALTA | ALTA | extrato_2025-07.xls L617; sufixo 998; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 19999 | 19 | SAL | 999 | antecipacao | credito | COTAS RECEB.P/ANTECIPACAO | RECEITA_ANTECIPACAO | receita | nao | ANTECIPACOES | ANTECIPACOES | COTAS RECEB.P/ANTECIPACAO | ALTA | ALTA | extrato_2026-07.xls L695; sufixo 999; regra estrutural | nenhuma; rubrica existente vinculada por descricao identica |
| 2001 | 2 | BENF | 1 | atraso | credito | CONDOMINOS EM ATRASO | RECEITA_ATRASO | receita | nao | ATRASO_COTA | ATRASO_COTA | CONDOMINOS EM ATRASO | ALTA | ALTA | extrato_2025-05.xls L413; sufixo 1; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 2002 | 2 | BENF | 2 | cota do mes | credito | COTAS DO MES BENFEITORIAS | RECEITA_BOLETO_UNIDADE | receita | nao | BENFEITORIAS | BENFEITORIAS | COTAS DO MES BENFEITORIAS | ALTA | ALTA | extrato_2025-05.xls L415; sufixo 2; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 2003 | 2 | BENF | 3 | receita avulsa do fundo | credito | BENFEITORIAS RECEITAS | REGULARIZACAO_ENTRE_FUNDOS | transferencia | sim |  |  | BENFEITORIAS RECEITAS | ALTA | BAIXA | extrato_2025-07.xls L506; sufixo 3; regra estrutural | regra de linha obrigatoria; nome/rubrica a confirmar; criar rubrica se aprovado |
| 2005 | 2 | BENF | 5 | acordo | credito | RECEITA PARCELAS ACORDO | RECEITA_ACORDO | receita | nao | ACORDOS | ACORDOS | RECEITA PARCELAS ACORDO | ALTA | ALTA | extrato_2025-05.xls L481; sufixo 5; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 2500 | 2 | BENF | 500 | despesa do fundo | debito | BENFEITORIAS DESPESAS | DESPESA_FUNDO_CORINGA | despesa | sim |  |  | BENFEITORIAS DESPESAS | ALTA | BAIXA | extrato_2025-11.xls L459; sufixo 500; regra estrutural | regra de linha obrigatoria; nome/rubrica a confirmar; criar rubrica se aprovado |
| 2501 | 2 | BENF | 501 | diversos / destino de reclassificacao | debito | DIVERSOS | DESTINO_RECLASSIFICACAO | despesa | sim | DIVERSOS | DIVERSOS | DIVERSOS | ALTA | ALTA | extrato_2025-05.xls L485; sufixo 501; regra estrutural | regra de linha obrigatoria; nenhuma; rubrica existente vinculada por descricao identica |
| 2998 | 2 | BENF | 998 | multa | credito | MULTAS | RECEITA_MULTA | receita | nao | MULTAS | MULTAS | MULTAS | ALTA | ALTA | extrato_2025-05.xls L487; sufixo 998; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 2999 | 2 | BENF | 999 | antecipacao | credito | COTAS RECEB.P/ANTECIPACAO | RECEITA_ANTECIPACAO | receita | nao | ANTECIPACOES | ANTECIPACOES | COTAS RECEB.P/ANTECIPACAO | ALTA | ALTA | extrato_2025-05.xls L494; sufixo 999; regra estrutural | nenhuma; rubrica existente vinculada por descricao identica |
| 3001 | 3 | FR | 1 | atraso | credito | CONDOMINOS EM ATRASO | RECEITA_ATRASO | receita | nao | ATRASO_COTA | ATRASO_COTA | CONDOMINOS EM ATRASO | ALTA | ALTA | extrato_2025-05.xls L496; sufixo 1; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 3002 | 3 | FR | 2 | cota do mes | credito | COTAS DO MES FUNDO DE RESERVA | RECEITA_BOLETO_UNIDADE | receita | nao | FUNDO_RESERVA | FUNDO_RESERVA | COTAS DO MES FUNDO DE RESERVA | ALTA | ALTA | extrato_2025-05.xls L498; sufixo 2; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 3003 | 3 | FR | 3 | receita avulsa do fundo | credito | FUNDO DE RESERVA RECEITAS | TRANSFERENCIA_COM_APLICACAO | mista | sim |  |  | FUNDO DE RESERVA RECEITAS | ALTA | BAIXA | extrato_2026-02.xls L554; sufixo 3; mapa_contas.yaml | regra de linha obrigatoria; nome/rubrica a confirmar; criar rubrica se aprovado |
| 3005 | 3 | FR | 5 | acordo | credito | RECEITA PARCELAS ACORDO | RECEITA_ACORDO | receita | nao | ACORDOS | ACORDOS | RECEITA PARCELAS ACORDO | ALTA | ALTA | extrato_2025-05.xls L564; sufixo 5; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 3500 | 3 | FR | 500 | despesa do fundo | debito | FUNDO DE RESERVA DESPESAS | DESPESA_FUNDO_CORINGA | mista | sim |  |  | FUNDO DE RESERVA DESPESAS | ALTA | BAIXA | extrato_2025-05.xls L568; sufixo 500; regra estrutural | regra de linha obrigatoria; nome/rubrica a confirmar; criar rubrica se aprovado |
| 3998 | 3 | FR | 998 | multa | credito | MULTAS ARRECADADAS | RECEITA_MULTA | receita | nao | MULTAS | MULTAS | MULTAS ARRECADADAS | ALTA | ALTA | extrato_2025-05.xls L569; sufixo 998; mapa_contas.yaml | nenhuma; rubrica existente vinculada por descricao identica |
| 3999 | 3 | FR | 999 | antecipacao | credito | COTAS RECEB P/ANTECIPACAO | RECEITA_ANTECIPACAO | receita | nao | ANTECIPACOES | ANTECIPACOES | COTAS RECEB P/ANTECIPACAO | ALTA | ALTA | extrato_2025-05.xls L576; sufixo 999; regra estrutural | nenhuma; rubrica existente vinculada por descricao identica |

---

## 6. T6 — Reagrupamento e divergências em relação ao relatório anterior

### 6.1 Novo agrupamento

| Grupo | Quantidade | Critério |
|---|---:|---|
| REGISTRAR | 27 | Rubrica/alias existente, sem regra de linha |
| REGISTRAR COM REGRA DE LINHA | 14 | Coringa, regularização, transferência, estorno ou caixa |
| REGISTRAR COM NOME A CONFIRMAR | 32 | Sem rubrica idêntica; fundo e natureza confirmados |
| CONFERIR JA CADASTRADO | 19 | Já presentes no remoto, todos `sugerida` |
| **Total** | **92** | — |

Diferença em relação ao relatório anterior: os 11 códigos dos antigos grupos C e D **não ficam mais de fora**. Eles entram como "REGISTRAR COM REGRA DE LINHA", junto de outros 3 da mesma família, exatamente para que o critério de aceite "zero códigos desconhecidos" possa ser atendido.

### 6.2 Divergências tratadas

| # | Item | Veredito (T1–T4) | Correção proposta |
|---|---|---|---|
| 1 | Grupos C/D sem cadastro × zero desconhecidos | **CONFIRMADO** | Registrar os 92; os 11 antigos C/D passam a ter classe própria e regra de linha, não ficam pendentes |
| 2 | `3500` no Grupo C | **RELATIVIZADO** | É despesa de fundo (nota e ISS reais) e também tem fluxo de aplicação; classe `DESPESA_FUNDO_CORINGA` com regra de linha |
| 3 | `2003` no B e `3003`, `10003`, `15003` no C | **CONFIRMADO** | Mesma família `x003`; tratados juntos, com a natureza decidida pelo histórico |
| 4 | `2501`/`15501` como `DIVERSOS` ALTA | **REFUTADO** | T4 confirma que são perna de débito de reclassificação; classe `DESTINO_RECLASSIFICACAO` |
| 5 | `1820` com "descrição errada" | **REFUTADO** | É a perna de débito da regularização; o texto de fornecedor é a despesa original, não erro de descrição |
| 6 | `1050` com ALTA | **RELATIVIZADO** | Fundo e natureza permanecem ALTA; o nome segue pendente (mapa antigo diverge) |
| 7 | Evidência de `15001`/`19001` em balancete de 2025-05 | **RELATIVIZADO** | Esses códigos só aparecem mais tarde no extrato; evidência passa a ser histórico `RC.ATR.UN` + sufixo 001 |
| 8 | Seções 9/12 citam `1582`, `1621`, `1644` como Grupo B | **CONFIRMADO** | Estão no Grupo A. Os do B com 17–18 meses são `1563`, `1592`, `1681`, `1693`, `1770`, `1818` |
| 9 | `conta_corrente` para rubricas | **CONFIRMADO** | A tela de Contas Mapeadas exibirá rubricas como contas correntes; ver opções T7 |
| 10 | Fundo inferido só pelo prefixo | **CONFIRMADO** | H2 vale para 92/92; a pendência passa a ser nome/rubrica, não fundo |

---

## 7. T7 — Opções para `tipo_conta_origem` (sem aplicar)

| Opção | Descrição | Prós | Contras | Impacto em B.2B / B.2D |
|---|---|---|---|---|
| **A** | Manter `conta_corrente` e acrescentar coluna de classe em `contas_origem` | Não mexe no enum; classe legível em tabela | Nova coluna + migration + ajuste na tela; mistura "tipo" e "classe" | RPCs de escrita precisam aceitar a coluna; conferência B.2D continua comparando só código |
| **B** | Acrescentar valores ao enum: `conta_plano_administradora`, `regularizacao`, `transferencia_aplicacao`, `estorno` | Barato agora, antes da B.2A ser aplicada; reflete a semântica medida na tela | Exige revisar testes de enum, drift de grants e a listagem de papéis; muda contrato da interface | `fn_criar_conta_mapeada`/`fn_editar_conta_mapeada` passam a receber novos valores; B.2D continua reconhecendo por código exato, sem mudança de regra |
| **C** | Manter enum e guardar classe em tabela de regras separada | Separa estado de regra; flexível | Nova tabela com RLS `ENABLE`/`FORCE`, revoke triplo, auditoria e tenant — mais caro e mais risco | B.2B precisaria de RPCs novas; B.2D precisaria consultar a regra para mostrar a classe |

**Recomendação: Opção B**, aplicada antes da B.2A, com os quatro valores propostos e os 92 códigos registrados. Mantê-los fora de `contas_origem` deixaria as linhas correspondentes permanentemente como **"desconhecidas"** na conferência da B.2D — o que contradiz o critério de aceite. Com a Opção B, os 14 códigos de regra de linha entram com tipo próprio e a conferência continua bloqueando apenas o que realmente não tem mapeamento.

**Não foi aplicada nenhuma opção.**

---

## 8. T8 — Decisões abertas ao usuário

1. **Nome real do `1050`:** o extrato diz `MANUTENCOES DIVERSAS`, o mapa antigo diz `TAXA DE COLETA`. É preciso um boleto de exemplo de unidade para confirmar o rótulo. A natureza (componente variável do boleto) e o fundo já estão confirmados.
2. **Nome do fundo 1:** deduzido por exclusão (`CC`), sem registro documental do nome completo. Confirmar "Conta Condomínio".
3. **Nomes dos 4 códigos sem classificação definitiva do relatório anterior:** `1610`, `1732`, `1772`, `1803`.
4. **Destino da linha `1041` de 2026-05-15:** há crédito sem perna de destino; a despesa de origem é de assembleia. Para onde foi?
5. **Opção T7 (A, B ou C).**
6. **Rubricas faltantes:** confirmar a lista de funções sem rubrica e decidir entre criar rubrica ou agregar em rubrica existente.
7. **Campo `instituicao_financeira`:** manter vazio para todos os 92? A recomendação técnica é sim, porque o extrato não identifica o banco.
8. **`v_contas_mapeadas`:** continua sendo apenas `fn_consultar_contas_mapeadas` (B.2B) ou será criada uma view em fase própria?
9. **Anexo de revisão:** a coluna "Sua decisão" está vazia. Se ela for preenchida em `dados_trabalho\TABELA_CODIGOS_PARA_REVISAO.xlsx`, a próxima fase deve incorporar as decisões antes de qualquer cadastro.
10. **Falso positivo do verificador:** confirmar que o código `15003` pode permanecer literal no mapa (ele é identificador contábil, não valor sensível) ou definir uma forma de mascará-lo sem perder a correspondência com o extrato.

---

## 9. Verificações finais

- **Sanitização:** varredor de dado real executado arquivo a arquivo nos entregáveis novos. Os quatro scripts de `scripts/diagnostico/` e a entrada do diário retornaram **zero**. O relatório e o CSV retornaram **uma ocorrência cada**, a mesma nos dois: o verificador classifica o código contábil `15003` como número de conta real (padrão `15003`). Trata-se de **falso positivo**: `15003` é um código do plano de contas lido do extrato, necessário no mapa, e não um valor monetário. Nenhumarazão social, NF, valor ou nome de arquivo sensível resta nos arquivos novos. A camada 1 (arquivos) foi executada; as camadas 2 e 3 (patch/blobs do Git) dependem de commit, que não foi autorizado. O `DIARIO_DE_BORDO.md` contém ocorrências antigas, anteriores a esta fase, fora da entrada aqui registrada.
- **Testes existentes:** `npm run test` em `front\` — 22 arquivos, 240 testes, **233 aprovados e 7 falhas**, todas em `tests/dashboard_etapa_c.test.jsx` (rótulo "Conta Investimento banco da aplicacao" esperado pelo teste contra código existente). Nenhuma alteração de frontend foi feita nesta fase; as falhas são do working tree recebido.
- **Build:** `npm run build` — **OK**, concluído em 1,54 s.
- **Git:** nenhum `add`, commit ou push. Comparação com o estado inicial desta fase: nenhuma linha de status desapareceu e surgiu apenas uma nova (`?? docs/RELATORIO_MAPEAMENTO_ESTRUTURAL_QUINTA_NIAGARA.md`). O CSV é ignorado pelo `.gitignore` (`*.csv`); os scripts estão em `scripts/diagnostico/`. O diário já estava modificado antes desta fase e recebeu somente o novo registro. Todas as demais alterações pré-existentes permanecem intactas.

---

## 10. Classificação e encerramento

A regra estrutural foi **verificada nos dados originais**, não aceita às cegas: 8 hipóteses confirmadas (2 com ressalva), 3 confirmadas com ressalva e 1 divergente no detalhe (H6), sem consequência para o mapa de códigos. O mapa proposto cobre 92 códigos, com 14 regras de linha e zero linhas indeterminadas.

**Classificação: APROVADO PARA REVISÃO HUMANA.**

Nenhum código, identificação ou apelido foi cadastrado. Nenhuma permissão, RPC, view ou policy foi alterada. Nenhum valor monetário foi gravado em arquivo versionado. Ressalva única: o verificador de dado real aponta o identificador `15003` nos dois entregáveis de mapa; a decisão está no item 10 de T8.

**Parar aqui. Não iniciar a fase seguinte nem cadastrar qualquer código sem a avaliação humana da tabela completa.**
