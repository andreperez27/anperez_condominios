# RELATÓRIO — MAPEAMENTO E CLASSIFICAÇÃO DOS 73 CÓDIGOS DO QUINTA DA NIÁGARA

**Data:** 22/11/2026
**Tipo:** fase exclusivamente diagnóstica. Nenhum cadastro, nenhuma escrita em banco, nenhuma alteração de documento, código ou estrutura.
**Classificação final:** **APROVADO PARA REVISÃO HUMANA**.

---

## 1. Resumo executivo

- **Recálculo confirmado:** os 18 extratos originais contêm **92 códigos distintos** em 11.439 lançamentos. **19** estão cadastrados no remoto (todos com status `sugerida`) e **73 permanecem sem cadastro**. O número 73 da fase anterior está confirmado; não houve divergência.
- **Origem dos códigos:** nenhum dos 73 é um número de conta bancária. Todos são **códigos do plano de contas da administradora** que aparecem na única aba `contaCorrente` dos extratos. A instituição financeira **não está identificada nos arquivos** — o cabeçalho traz apenas "Conta Corrente | QUINTA DE NIAGARA" e o período.
- **Natureza predominante:** 66 dos 73 são rubricas de receita ou despesa; **7 representam outra natureza** (6 transferências internas e 1 estorno) e não devem ser cadastrados como contas.
- **Confiança atribuída:** **29 ALTA**, **40 MÉDIA**, **4 BAIXA**. Os 4 de confiança baixa permanecem sem classificação definitiva.
- **Proposta de cadastro:** **62 códigos** — 27 no Grupo A (recomendado) e 35 no Grupo B (condicionado à confirmação). Os 7 do Grupo C não viram conta e os 4 do Grupo D ficam pendentes.
- **Padrões não são contas:** `RB.` (boleto/documento), `RC.UN` (referência de cobrança por unidade), `DECOB` (cobrança), `REPOSICAO DE CAIXA LOCAL` e `REMESSA DE NUMERARIO` aparecem no campo `historico` — **nenhum deles é um dos 73 códigos**. O código de caixa local é o `1723`, já cadastrado. Não foi criada conta a partir de padrão de histórico.
- **Nenhum código foi proposto como `aplicacao_financeira` ou `caixa_local`:** a aplicação é documentada à parte (PDFs BTG) e o caixa local já tem código próprio. Os códigos `3500`, `3003`, `15003`, `10003`, `1820` e `1821` são **transferências** na conta corrente, não a conta de investimento.
- **Divergências encontradas:** `1050` tem descrição diferente no mapa antigo (`TAXA DE COLETA` × `MANUTENCOES DIVERSAS` no extrato); `1820` tem descrição de transferência mas um histórico de fornecedor; `3003` mistura "Transferencia BTG" com notas de ISS; `v_contas_mapeadas` **não existe** no banco — a leitura é feita pela RPC `fn_consultar_contas_mapeadas`.
- **Encerramento:** a tabela completa está pronta para revisão humana. Nenhum código foi cadastrado. Aguardando avaliação.

---

## 2. Metodologia utilizada

1. **Reconstrução a partir do original:** os 18 arquivos `extrato_AAAA-MM.xls` foram relidos com o parser do projeto (`front/src/lib/leitorExtrato.js`) e a distribuição oficial SheetJS 0.20.3. Para cada código foram coletados: descrição original, quantidade de lançamentos, meses de ocorrência, primeiro/último mês, contagem de créditos/débitos, padrões presentes no histórico, exemplos com `linha_origem` e valores agregados (calculados localmente, **não publicados neste relatório**).
2. **Leitura dos PDFs:** os 18 balancetes e os 18 relatórios de despesas locais foram abertos com PyMuPDF (`fitz`); o texto foi normalizado (sem acento, maiusculas, espaços colapsados). Cada descrição de código foi procurada nesse texto, com registro de competência e tipo de documento. Também foi verificado se algum código de 3 a 5 dígitos aparece como token solto nos PDFs — as poucas coincidências são valores monetários, **não evidência de código**.
3. **Mapa antigo:** `~\Desktop\condominio\app condominial\config\mapa_contas.yaml` foi interpretado com PyYAML: 35 códigos com descrição e categoria, além de regras textuais e mapeamento da planilha-resumo.
4. **Estrutura atual:** foram feitas consultas `SELECT` ao Supabase remoto (`contas_origem`, `rubricas`, `fundos`, `information_schema`) e ao repositório (`contas_origem`, RPCs, enum `tipo_conta_origem`). Nenhuma escrita.
5. **Regras de confiança:**
   - **ALTA:** descrição confirmada em mais de uma fonte (extrato + balancete/PDF, ou extrato + mapa antigo com descrição igual, ou correspondência exata a rubrica existente com recorrência).
   - **MÉDIA:** indícios consistentes em uma única fonte, com descrição estável e natureza compreensível; também códigos de família confirmada por outros códigos, porém sem confirmação documental direta.
   - **BAIXA:** ocorrência única sem confirmação em outra fonte ou evidência apenas indireta.
   - Ajustes manuais foram aplicados quando a natureza era transferência/estorno com descrição enganosa (`10003`, `3003`) ou quando a família do código fornecia indício adicional (`15003`, `19999`, `2003`, `10500`, `1566`, `1743`). Nenhum grau foi elevado sem evidência textual no documento original.
6. **Critério para `tipo proposto`:** `conta_corrente` quando o código é uma linha do plano de contas da administradora com confiança ALTA/MÉDIA e natureza de rubrica; `nao_identificado` para transferências/estornos (que não devem virar conta) e para os 4 códigos de confiança BAIXA. `aplicacao_financeira` e `caixa_local` **não foram atribuídos a nenhum código desta lista**.

---

## 3. Fontes examinadas

| Fonte | Quantidade | O que foi extraído | Uso na classificação |
|---|---:|---|---|
| `dados_trabalho\documentos\AAAA-MM\extrato_AAAA-MM.xls` | 18 | Descrição original por código, histórico, linha, data, débito/crédito, padrões | Fonte primária de todos os 73 códigos |
| `dados_trabalho\documentos\AAAA-MM\balancete_AAAA-MM.pdf` | 18 | Texto normalizado; 20 descrições de rubricas identificadas | Confirmação documental de receitas e algumas despesas |
| `dados_trabalho\documentos\AAAA-MM\despesas_locais_AAAA-MM.pdf` | 18 | Históricos de "REMESSA DE NUMERARIO", "REPOSICAO DE CAIXA LOCAL", "ESTORNO", "TELEFONE", "CORREIO" | Confirmação da natureza de caixa local/estorno e de duas rubricas |
| `~\Desktop\condominio\app condominial\config\mapa_contas.yaml` | 1 | 35 códigos, descrições e categorias; regras textuais | Segunda fonte para 18 dos 73 códigos |
| `~\Desktop\condominio\app condominial\Extrato de Conta Investimento_*BTG*.pdf` | 2 | Identificação da conta de investimento (fora do extrato XLS) | Confirma que a aplicação não é nenhum dos 73 códigos |
| Supabase remoto (SELECT) | — | 19 contas, 31 rubricas, 7 fundos, views, enum `tipo_conta_origem` | Base de comparação e compatibilidade |
| `docs/RELATORIO_PREPARACAO_DADOS_REAIS_QUINTA_NIAGARA.md` | 1 | Inventário e bloqueadores da fase anterior | Contexto; os números foram recalculados, não copiados |

Os documentos originais não foram abertos para escrita, renomeados, movidos ou re-hashados.

---

## 4. Inventário dos códigos

### 4.1 Números recalculados

| Critério | Quantidade | Observação |
|---|---:|---|
| Códigos distintos nos 18 extratos | **92** | 11.439 lançamentos |
| Cadastrados no Supabase remoto | **19** | Todos `sugerida`; nenhum confirmado por humano |
| Sem cadastro no remoto | **73** | Objet desta fase |
| Presentes no `mapa_contas.yaml` | **35** | 18 estão entre os 73 sem cadastro |
| Presentes no remoto **e** no mapa antigo | 17 | — |
| Presentes em alguma estrutura anterior (remoto ou mapa) | **37** | — |
| Presentes em **nenhuma** estrutura anterior | **55** | Todos estão entre os 73 |
| Códigos do mapa antigo ausentes no remoto | 18 | `10003`, `1006`, `1015`, `1042`, `1050`, `15005`, `1521`, `15501`, `15998`, `19001`, `19998`, `2001`, `2005`, `2998`, `3001`, `3003`, `3005`, `3998` |
| Códigos do remoto ausentes no mapa antigo | 2 | `1561` e `1667` |

**Diferença em relação à fase anterior:** nenhuma. Os 73 continuam sendo os mesmos. O único refinamento é a distinção entre "18 no mapa antigo" e "55 em nenhuma estrutura anterior": os 55 correspondem aos 57 códigos ausentes do mapa antigo menos 2 (`1561` e `1667`) que já estão cadastrados no remoto. Não é uma divergência de contagem, apenas uma separação de conjuntos.

### 4.2 Relação completa dos 92 códigos (com ocorrências e período)

| Código | Descrição original | Ocorrências | Meses | Primeiro | Último | Situação no remoto | Mapa antigo |
|---|---|---:|---:|---|---|---|---|
| `1001` | CONDOMINOS EM ATRASO | 51 | 18 | 2025-05 | 2026-10 | cadastrada (`sugerida`) | sim: CONDOMINOS EM ATRASO [ATRASO_COTA_CONDOMINIAL] |
| `1002` | COTAS CONDOMINIAIS | 1162 | 18 | 2025-05 | 2026-10 | cadastrada (`sugerida`) | sim: COTAS CONDOMINIAIS [COTA_CONDOMINIAL] |
| `1006` | RECEITA PARCELAS ACORDO | 482 | 17 | 2025-05 | 2026-10 | sem cadastro | sim: RECEITA PARCELAS ACORDO [ACORDOS] |
| `1010` | CONSUMO DE GAS | 1131 | 18 | 2025-05 | 2026-10 | cadastrada (`sugerida`) | sim: CONSUMO DE GAS [GAS] |
| `1015` | RECEITAS EVENTUAIS | 10 | 8 | 2025-07 | 2026-06 | sem cadastro | sim: RECEITAS EVENTUAIS [RECEITAS_EVENTUAIS] |
| `1023` | CORRECAO MONETARIA | 363 | 17 | 2025-05 | 2026-10 | cadastrada (`sugerida`) | sim: CORRECAO MONETARIA [CORRECAO_MONETARIA] |
| `1024` | CUSTAS PROCESSUAIS | 14 | 2 | 2025-10 | 2025-11 | sem cadastro | não |
| `1026` | REND.APLIC.FINANC | 18 | 18 | 2025-05 | 2026-10 | cadastrada (`sugerida`) | sim: REND.APLIC.FINANC [RENDIMENTO_APLICACAO] |
| `1041` | TRANSF. REGUL. ENTRE CONTAS | 9 | 4 | 2025-05 | 2026-05 | cadastrada (`sugerida`) | sim: TRANSF. REGUL. ENTRE CONTAS [TRANSFERENCIA_ENTRE_CONTAS] |
| `1042` | ESTORNO | 1 | 1 | 2026-04 | 2026-04 | sem cadastro | sim: ESTORNO [ESTORNO] |
| `1050` | MANUTENCOES DIVERSAS | 1073 | 18 | 2025-05 | 2026-10 | sem cadastro | sim: TAXA DE COLETA [MANUTENCOES_DIVERSAS] |
| `1052` | CONSUMO DE AGUA | 1162 | 18 | 2025-05 | 2026-10 | cadastrada (`sugerida`) | sim: CONSUMO DE AGUA [AGUA] |
| `1098` | MULTAS | 178 | 18 | 2025-05 | 2026-10 | cadastrada (`sugerida`) | sim: MULTAS [MULTAS] |
| `1099` | ANTECIPACOES | 25 | 7 | 2025-05 | 2026-10 | sem cadastro | não |
| `1102` | TAXA DE ADMINISTRACAO | 1162 | 18 | 2025-05 | 2026-10 | cadastrada (`sugerida`) | sim: LEITURA DE AGUA E GAS [TAXA_ADMINISTRACAO] |
| `1521` | TRIBUTOS FOLHA E FORNECEDORES | 19 | 18 | 2025-05 | 2026-10 | sem cadastro | sim: TRIBUTOS FOLHA E FORNECEDORES [TRIBUTOS_FOLHA] |
| `1561` | CONSERVACAO DE PISCINA | 26 | 17 | 2025-05 | 2026-10 | cadastrada (`sugerida`) | não |
| `1562` | CONSERV. E PRODUTOS P/JARDIM | 2 | 2 | 2025-05 | 2025-06 | sem cadastro | não |
| `1563` | CONSERVACAO PORTA AUTOMATICA | 16 | 15 | 2025-05 | 2026-10 | sem cadastro | não |
| `1564` | CONSERVACAO DE BOMBAS | 8 | 5 | 2025-05 | 2025-12 | sem cadastro | não |
| `1566` | CONSERVACAO PORT.ELETRONICO | 1 | 1 | 2026-02 | 2026-02 | sem cadastro | não |
| `1575` | EXTINT. INCENDIO/PRESSURIZACAO | 4 | 4 | 2025-08 | 2026-09 | sem cadastro | não |
| `1576` | MANUT.DEDETIZACAO/DESOBSTRUCAO | 2 | 2 | 2025-08 | 2026-07 | sem cadastro | não |
| `1582` | CONSERVACAO DE ELEVADOR | 17 | 17 | 2025-05 | 2026-10 | sem cadastro | não |
| `1583` | PECAS PARA ELEVADORES | 9 | 4 | 2025-08 | 2026-09 | sem cadastro | não |
| `1592` | MANUT. EQ. GINASTICA | 23 | 18 | 2025-05 | 2026-10 | sem cadastro | não |
| `1610` | ATESTADO AVCB | 1 | 1 | 2025-08 | 2025-08 | sem cadastro | não |
| `1621` | MATERIAL DE LIMPEZA | 26 | 18 | 2025-05 | 2026-10 | sem cadastro | não |
| `1623` | SERVICOS ELETRICOS | 2 | 2 | 2025-05 | 2026-08 | sem cadastro | não |
| `1624` | SERVICOS HIDRAULICOS | 5 | 5 | 2025-12 | 2026-09 | sem cadastro | não |
| `1634` | SUBST/INSTALACAO/REPAROS | 3 | 2 | 2026-03 | 2026-06 | sem cadastro | não |
| `1641` | CONSUMO DE LUZ | 36 | 18 | 2025-05 | 2026-10 | cadastrada (`sugerida`) | sim: CONSUMO DE LUZ [ENERGIA_AREA_COMUM] |
| `1642` | CONSUMO DE AGUA | 19 | 18 | 2025-05 | 2026-10 | cadastrada (`sugerida`) | sim: CONSUMO DE AGUA [DESPESA_AGUA] |
| `1643` | CONSUMO DE GAS | 18 | 18 | 2025-05 | 2026-10 | cadastrada (`sugerida`) | sim: CONSUMO DE GAS [DESPESA_GAS] |
| `1644` | TELEFONE | 18 | 18 | 2025-05 | 2026-10 | sem cadastro | não |
| `1647` | MANUT AREAS COMUNS | 9 | 8 | 2025-06 | 2026-05 | sem cadastro | não |
| `1648` | LEITURA DE CONSUMOS | 49 | 17 | 2025-05 | 2026-10 | sem cadastro | não |
| `1649` | COMPRA DE AGUA | 10 | 10 | 2025-05 | 2026-10 | sem cadastro | não |
| `1653` | MATERIAIS DE CONSTRUCAO/MANUT. | 11 | 7 | 2025-08 | 2026-07 | sem cadastro | não |
| `1662` | CUSTAS/HONORARIOS ADVOCATICIOS | 13 | 12 | 2025-05 | 2026-09 | sem cadastro | não |
| `1667` | DESPESA C/PESSOAL-TERCEIRIZADO | 72 | 18 | 2025-05 | 2026-10 | cadastrada (`sugerida`) | não |
| `1677` | DESPESAS COM CARTORIO | 5 | 5 | 2025-07 | 2026-09 | sem cadastro | não |
| `1681` | HONORARIOS POR ADMINISTRACAO | 18 | 18 | 2025-05 | 2026-10 | sem cadastro | não |
| `1685` | ASSEMBLEIA/REUNIAO | 6 | 6 | 2025-06 | 2026-09 | sem cadastro | não |
| `1690` | OBRIGACOES ACESSORIAS DP | 4 | 4 | 2026-01 | 2026-09 | sem cadastro | não |
| `1693` | SERV. ORGANIZACAO DOCUMENTOS | 18 | 18 | 2025-05 | 2026-10 | sem cadastro | não |
| `1702` | ISENCAO DO SINDICO | 3 | 3 | 2025-05 | 2025-07 | sem cadastro | não |
| `1712` | DESPESAS OPERACIONAIS | 3 | 3 | 2026-01 | 2026-03 | sem cadastro | não |
| `1714` | CORREIO | 16 | 16 | 2025-05 | 2026-10 | sem cadastro | não |
| `1721` | SEGURO PREDIAL | 6 | 6 | 2025-11 | 2026-04 | sem cadastro | não |
| `1723` | CAIXA LOCAL | 78 | 18 | 2025-05 | 2026-10 | cadastrada (`sugerida`) | sim: CAIXA LOCAL [CAIXA_LOCAL] |
| `1725` | CERTIFICACAO DIGITAL | 2 | 2 | 2026-04 | 2026-05 | sem cadastro | não |
| `1732` | LOCACAO DE EQUIPAMENTOS | 1 | 1 | 2025-09 | 2025-09 | sem cadastro | não |
| `1733` | AQUIS DE EQUIPAMENTOS/PECAS | 3 | 3 | 2025-06 | 2026-07 | sem cadastro | não |
| `1743` | TELEFONE / INTERNET | 1 | 1 | 2026-02 | 2026-02 | sem cadastro | não |
| `1747` | CONTRATO - LEITURA DE CONSUMOS | 5 | 4 | 2025-05 | 2026-10 | sem cadastro | não |
| `1770` | CONSERV. EQUIP.SEGURANCA | 17 | 17 | 2025-05 | 2026-10 | sem cadastro | não |
| `1772` | CONSERV.EQUIPAMENTOS DIVERSOS | 1 | 1 | 2025-07 | 2025-07 | sem cadastro | não |
| `1803` | DESCONTO REEMBOLSO | 1 | 1 | 2025-10 | 2025-10 | sem cadastro | não |
| `1818` | GESTAO ESOCIAL MENSAL | 18 | 18 | 2025-05 | 2026-10 | sem cadastro | não |
| `1820` | TRANSF.REGUL. ENTRE CONTAS | 2 | 2 | 2025-07 | 2026-05 | sem cadastro | não |
| `1821` | TRANSFERENCIAS | 1 | 1 | 2025-07 | 2025-07 | sem cadastro | não |
| `2001` | CONDOMINOS EM ATRASO | 51 | 18 | 2025-05 | 2026-10 | sem cadastro | sim: CONDOMINOS EM ATRASO [ATRASO_BENFEITORIAS] |
| `2002` | COTAS DO MES BENFEITORIAS | 1162 | 18 | 2025-05 | 2026-10 | cadastrada (`sugerida`) | sim: COTAS DO MES BENFEITORIAS [BENFEITORIAS] |
| `2003` | BENFEITORIAS RECEITAS | 1 | 1 | 2025-07 | 2025-07 | sem cadastro | não |
| `2005` | RECEITA PARCELAS ACORDO | 99 | 17 | 2025-05 | 2026-10 | sem cadastro | sim: RECEITA PARCELAS ACORDO [ACORDOS] |
| `2500` | BENFEITORIAS DESPESAS | 2 | 2 | 2025-11 | 2025-12 | sem cadastro | não |
| `2501` | DIVERSOS | 5 | 3 | 2025-05 | 2025-07 | sem cadastro | não |
| `2998` | MULTAS | 178 | 18 | 2025-05 | 2026-10 | sem cadastro | sim: MULTAS [MULTAS] |
| `2999` | COTAS RECEB.P/ANTECIPACAO | 25 | 7 | 2025-05 | 2026-10 | sem cadastro | não |
| `3001` | CONDOMINOS EM ATRASO | 51 | 18 | 2025-05 | 2026-10 | sem cadastro | sim: CONDOMINOS EM ATRASO [ATRASO_FUNDO_RESERVA] |
| `3002` | COTAS DO MES FUNDO DE RESERVA | 1162 | 18 | 2025-05 | 2026-10 | cadastrada (`sugerida`) | sim: COTAS DO MES FUNDO DE RESERVA [FUNDO_RESERVA] |
| `3003` | FUNDO DE RESERVA RECEITAS | 4 | 2 | 2026-02 | 2026-05 | sem cadastro | sim: FUNDO DE RESERVA RECEITAS [RECEITAS_FUNDO_RESERVA] |
| `3005` | RECEITA PARCELAS ACORDO | 99 | 17 | 2025-05 | 2026-10 | sem cadastro | sim: RECEITA PARCELAS ACORDO [ACORDOS] |
| `3500` | FUNDO DE RESERVA DESPESAS | 7 | 6 | 2025-05 | 2026-10 | sem cadastro | não |
| `3998` | MULTAS ARRECADADAS | 178 | 18 | 2025-05 | 2026-10 | sem cadastro | sim: MULTAS ARRECADADAS [MULTAS] |
| `3999` | COTAS RECEB P/ANTECIPACAO | 25 | 7 | 2025-05 | 2026-10 | sem cadastro | não |
| `10003` | PORTA AUTOMATICA RECEITAS | 1 | 1 | 2026-05 | 2026-05 | sem cadastro | sim: PORTA AUTOMATICA RECEITAS [PORTA_AUTOMATICA_RECEITAS] |
| `10500` | PORTA AUTOMATICA DESPESAS | 1 | 1 | 2026-04 | 2026-04 | sem cadastro | não |
| `15001` | CONDOMINOS EM ATRASO | 27 | 9 | 2026-01 | 2026-10 | sem cadastro | não |
| `15002` | COTAS DO MES MANUT. PINTURA | 641 | 10 | 2025-12 | 2026-10 | cadastrada (`sugerida`) | sim: COTAS DO MES MANUT. PINTURA [MANUT_PINTURA] |
| `15003` | MANUTENCAO PINTURA RECEITAS | 1 | 1 | 2026-10 | 2026-10 | sem cadastro | não |
| `15005` | RECEITA PARCELAS ACORDO | 44 | 7 | 2026-03 | 2026-10 | sem cadastro | sim: RECEITA PARCELAS ACORDO [ACORDOS] |
| `15500` | MANUTENCAO PINTURA DESPESAS | 12 | 5 | 2026-06 | 2026-10 | sem cadastro | não |
| `15501` | DIVERSOS | 6 | 1 | 2026-05 | 2026-05 | sem cadastro | sim: DIVERSOS [DIVERSOS] |
| `15998` | MULTAS ARRECADADAS | 104 | 11 | 2025-12 | 2026-10 | sem cadastro | sim: MULTAS ARRECADADAS [MULTAS] |
| `15999` | COTAS RECEB.P/ANTECIPACAO | 21 | 5 | 2026-06 | 2026-10 | sem cadastro | não |
| `19001` | CONDOMINOS EM ATRASO | 1 | 1 | 2026-05 | 2026-05 | sem cadastro | sim: CONDOMINOS EM ATRASO [ATRASO_SALAO_FESTAS] |
| `19002` | COTAS DO MES SALAO DE FESTAS | 51 | 17 | 2025-05 | 2026-10 | cadastrada (`sugerida`) | sim: COTAS DO MES SALAO DE FESTAS [SALAO_FESTAS] |
| `19500` | SALAO DE FESTAS DESPESAS | 3 | 3 | 2026-04 | 2026-09 | sem cadastro | não |
| `19998` | MULTAS ARRECADADAS | 7 | 6 | 2025-07 | 2026-10 | sem cadastro | sim: MULTAS ARRECADADAS [MULTAS] |
| `19999` | COTAS RECEB.P/ANTECIPACAO | 1 | 1 | 2026-07 | 2026-07 | sem cadastro | não |

---

## 5. Análise individual

A análise linha a linha dos 73 códigos está na tabela do item 6: cada linha traz descrição original, natureza, tipo proposto, nome sugerido, ocorrências, período, confiança, evidência com arquivo/competência/linha e pendência. Esta seção registra os critérios e os casos que exigiram interpretação.

### 5.1 Famílias estruturais

O plano de contas é organizado por **fundo** no prefixo e por **função** no sufixo, padrão confirmado por descrições idênticas em prefixes diferentes:

- `1xxx` — Conta Condomínio (`CC`); `2xxx` — Benfeitorias (`BENF`); `3xxx` — Fundo de Reserva (`FR`).
- `15xxx` — Manutenção de Pintura (`PINT`); `19xxx` — Salão de Festas (`SAL`).
- `16xxx`, `17xxx`, `18xxx` — despesas específicas da Conta Condomínio (pessoal, conservação, administracao, honorários etc.).
- `10xxx` — Porta Automática (`PA`): `10003` (receitas) e `10500` (despesas).

Sufixos recorrentes: `001` = condôminos em atraso (`1001`, `2001`, `3001`, `15001`, `19001`); `002` = cotas do mês; `005` = receita de parcelas em acordo (`1006` é exceção numérica, com a mesma descrição); `98`/`998` = multas; `99`/`999` = cotas recebidas por antecipação; `500` = despesas do fundo (`10500`, `15500`, `19500`, `2500`, `3500`).

### 5.2 Casos com interpretação explícita

- **`1050` — MANUTENCOES DIVERSAS:** 1.073 créditos em 18 meses; descrição idêntica em balancete de 18 competências. O mapa antigo diz `TAXA DE COLETA` com categoria `MANUTENCOES_DIVERSAS`. A categoria confere; a descrição do mapa está desatualizada. Classificação ALTA como rubrica de receita, com pendência de reconciliação da descrição.
- **`1006`, `2005`, `3005`, `15005` — RECEITA PARCELAS ACORDO:** mesma descrição em quatro fundos, confirmada no mapa antigo e em balancetes. Padrão `MUL.DECOB UN.… RB.…` no histórico: `DECOB` é referência de cobrança e `RB.` é documento; nenhum dos dois é conta.
- **`2998`, `3998`, `15998`, `19998` — MULTAS / MULTAS ARRECADADAS:** créditos por unidade (`RC.MLT.UN.…`), presentes no mapa antigo e nos balancetes. Rubrica existente `MULTAS`.
- **`1821` — TRANSFERENCIAS:** histórico literal "TRANSFERÊNCIA PARA CONTA INVESTIMENTO"; o balancete de 2025-07 traz o rótulo "TRANSFERENCIAS". Natureza transferência, **não conta de investimento**.
- **`3500` — FUNDO DE RESERVA DESPESAS:** sete lançamentos, alguns com "TRANSFERÊNCIA PARA CONTA INVESTIMENTO" e outros com nota fiscal de pintura. Natureza mista; classificado como transferência/movimentação de fundo, com pendência de separação.
- **`3003` — FUNDO DE RESERVA RECEITAS:** quatro lançamentos; um diz "Transferencia BTG - Construserv" e três são notas de ISS/pintura. Descrição enganosa: não é conta bancária. Confiança rebaixada para MÉDIA.
- **`1820` — TRANSF.REGUL. ENTRE CONTAS:** dois lançamentos; um é claramente transferência ("TRANSF.REG.SALDO ENTRE CONTAS"), outro é pagamento a fornecedor com parcelamento. Evidência conflitante → MÉDIA, sem cadastro como conta.
- **`10003` — PORTA AUTOMATICA RECEITAS:** único lançamento, "TRANSF.REG.SALDO ENTRE CONTAS", apesar da descrição "receitas". O mapa antigo repete a descrição, mas o histórico contradiz a natureza → MÉDIA, sem cadastro como conta.
- **`15003` — MANUTENCAO PINTURA RECEITAS:** único lançamento, "TRANSFERENCIA DA CONTA APLICACAO GARAGEMEPOXI". Transferência da aplicação para o fundo; par natural de `3500`/`15500`. MÉDIA.
- **`1042` — ESTORNO:** único lançamento, "Devolucao do Caixa Despesas Locais"; confirmado no mapa antigo e no PDF de despesas locais de 2026-04. ALTA quanto à natureza, mas **não é conta**.
- **`1723` — CAIXA LOCAL (já cadastrado, fora dos 73):** 78 lançamentos com `REPOSICAO DE CAIXA LOCAL` e `REMESSA DE NUMERARIO P/ DESPESAS LOCAIS`. Confirma que a contrapartida das despesas locais é o caixa local, e que nenhum código novo deve ser criado para esse padrão.
- **`1610`, `1732`, `1772`, `1803`:** ocorrência única, sem confirmação no mapa antigo nem nos PDFs. Classificação BAIXA e tipo `nao_identificado`; devem permanecer pendentes.
- **`10500`, `1566`, `1743`, `19999`, `2003`:** ocorrência única, mas com evidência textual direta e/ou família confirmada. MÉDIA, nunca ALTA.

### 5.3 Valores

Os valores agregados por código foram calculados no processo de análise, mas **não são reproduzidos** neste relatório, em cumprimento à regra do repositório público. A tabela registra apenas a natureza (crédito ou débito, inferida da descrição e do padrão de lançamentos), a frequência e o período. Nenhuma decisão de classificação tomada nesta fase dependeu de valor monetário.

---

## 6. Tabela de classificação (73 códigos)

| Código | Descrição original | Natureza identificada | Tipo proposto | Nome padronizado sugerido | Ocorrências | Período | Confiança | Evidência | Pendência |
|---|---|---|---|---|---:|---|---|---|---|
| `10003` | PORTA AUTOMATICA RECEITAS | transferência interna | `nao_identificado` | PORTA AUTOMATICA RECEITAS | 1 | 2026-05 a 2026-05 (1 m) | MÉDIA | extrato_2026-05.xls, aba contaCorrente, linha 594; mapa antigo: PORTA AUTOMATICA RECEITAS [PORTA_AUTOMATICA_RECEITAS] | NÃO cadastrar como conta; não contabilizar como receita/despesa; vincular a transferência interna; ocorrência única: confirmar recorrência |
| `1006` | RECEITA PARCELAS ACORDO | rubrica de receita | `conta_corrente` | RECEITA PARCELAS ACORDO | 482 | 2025-05 a 2026-10 (17 m) | ALTA | extrato_2025-05.xls, aba contaCorrente, linha 72; PDF: 2025-05:balancete, 2025-06:balancete, 2025-07:balancete; mapa antigo: RECEITA PARCELAS ACORDO [ACORDOS] | confirmar fundo e rubrica |
| `1015` | RECEITAS EVENTUAIS | rubrica de receita | `conta_corrente` | Receitas eventuais | 10 | 2025-07 a 2026-06 (8 m) | ALTA | extrato_2025-07.xls, aba contaCorrente, linha 170; PDF: 2025-07:balancete, 2025-08:balancete, 2025-10:balancete; mapa antigo: RECEITAS EVENTUAIS [RECEITAS_EVENTUAIS]; rubrica: RECEITAS_EVENTUAIS | confirmar vínculo com rubrica RECEITAS_EVENTUAIS |
| `1024` | CUSTAS PROCESSUAIS | rubrica de receita | `conta_corrente` | CUSTAS PROCESSUAIS | 14 | 2025-10 a 2025-11 (2 m) | ALTA | extrato_2025-10.xls, aba contaCorrente, linha 183; PDF: 2025-10:balancete, 2025-11:balancete | confirmar fundo e rubrica |
| `1042` | ESTORNO | estorno | `nao_identificado` | ESTORNO | 1 | 2026-04 a 2026-04 (1 m) | ALTA | extrato_2026-04.xls, aba contaCorrente, linha 147; PDF: 2026-04:balancete, 2026-04:despesas_locais; mapa antigo: ESTORNO [ESTORNO] | NÃO cadastrar como conta; confirmar estorno; ocorrência única: confirmar recorrência |
| `1050` | MANUTENCOES DIVERSAS | rubrica de receita | `conta_corrente` | MANUTENCOES DIVERSAS | 1073 | 2025-05 a 2026-10 (18 m) | ALTA | extrato_2025-05.xls, aba contaCorrente, linha 167; PDF: 2025-05:balancete, 2025-06:balancete, 2025-07:balancete; mapa antigo: TAXA DE COLETA [MANUTENCOES_DIVERSAS] (DIVERGENTE) | reconciliar descrição divergente do mapa antigo |
| `10500` | PORTA AUTOMATICA DESPESAS | rubrica de despesa | `conta_corrente` | PORTA AUTOMATICA DESPESAS | 1 | 2026-04 a 2026-04 (1 m) | MÉDIA | extrato_2026-04.xls, aba contaCorrente, linha 564 | ocorrência única: confirmar recorrência |
| `1099` | ANTECIPACOES | rubrica de receita | `conta_corrente` | Antecipacoes | 25 | 2025-05 a 2026-10 (7 m) | ALTA | extrato_2025-05.xls, aba contaCorrente, linha 306; PDF: 2025-05:balancete, 2025-08:balancete, 2026-06:balancete; rubrica: ANTECIPACOES | confirmar vínculo com rubrica ANTECIPACOES |
| `15001` | CONDOMINOS EM ATRASO | rubrica de receita | `conta_corrente` | CONDOMINOS EM ATRASO | 27 | 2026-01 a 2026-10 (9 m) | ALTA | extrato_2026-01.xls, aba contaCorrente, linha 579; PDF: 2025-05:balancete, 2025-06:balancete, 2025-07:balancete | confirmar fundo e rubrica |
| `15003` | MANUTENCAO PINTURA RECEITAS | transferência interna | `nao_identificado` | MANUTENCAO PINTURA RECEITAS | 1 | 2026-10 a 2026-10 (1 m) | MÉDIA | extrato_2026-10.xls, aba contaCorrente, linha 747 | NÃO cadastrar como conta; não contabilizar como receita/despesa; vincular a transferência interna; ocorrência única: confirmar recorrência |
| `15005` | RECEITA PARCELAS ACORDO | rubrica de receita | `conta_corrente` | RECEITA PARCELAS ACORDO | 44 | 2026-03 a 2026-10 (7 m) | ALTA | extrato_2026-03.xls, aba contaCorrente, linha 653; PDF: 2025-05:balancete, 2025-06:balancete, 2025-07:balancete; mapa antigo: RECEITA PARCELAS ACORDO [ACORDOS] | confirmar fundo e rubrica |
| `1521` | TRIBUTOS FOLHA E FORNECEDORES | rubrica de despesa | `conta_corrente` | Tributos folha e fornecedores | 19 | 2025-05 a 2026-10 (18 m) | ALTA | extrato_2025-05.xls, aba contaCorrente, linha 374; mapa antigo: TRIBUTOS FOLHA E FORNECEDORES [TRIBUTOS_FOLHA]; rubrica: TRIBUTOS_FOLHA | confirmar vínculo com rubrica TRIBUTOS_FOLHA |
| `15500` | MANUTENCAO PINTURA DESPESAS | rubrica de despesa | `conta_corrente` | MANUTENCAO PINTURA DESPESAS | 12 | 2026-06 a 2026-10 (5 m) | MÉDIA | extrato_2026-06.xls, aba contaCorrente, linha 730 | confirmar fundo e rubrica |
| `15501` | DIVERSOS | rubrica de despesa | `conta_corrente` | Diversos | 6 | 2026-05 a 2026-05 (1 m) | ALTA | extrato_2026-05.xls, aba contaCorrente, linha 660; mapa antigo: DIVERSOS [DIVERSOS]; rubrica: DIVERSOS | confirmar vínculo com rubrica DIVERSOS |
| `1562` | CONSERV. E PRODUTOS P/JARDIM | rubrica de despesa | `conta_corrente` | CONSERV. E PRODUTOS P/JARDIM | 2 | 2025-05 a 2025-06 (2 m) | MÉDIA | extrato_2025-05.xls, aba contaCorrente, linha 378 | confirmar fundo e rubrica |
| `1563` | CONSERVACAO PORTA AUTOMATICA | rubrica de despesa | `conta_corrente` | CONSERVACAO PORTA AUTOMATICA | 16 | 2025-05 a 2026-10 (15 m) | MÉDIA | extrato_2025-05.xls, aba contaCorrente, linha 379 | confirmar fundo e rubrica |
| `1564` | CONSERVACAO DE BOMBAS | rubrica de despesa | `conta_corrente` | CONSERVACAO DE BOMBAS | 8 | 2025-05 a 2025-12 (5 m) | MÉDIA | extrato_2025-05.xls, aba contaCorrente, linha 380 | confirmar fundo e rubrica |
| `1566` | CONSERVACAO PORT.ELETRONICO | rubrica de despesa | `conta_corrente` | CONSERVACAO PORT.ELETRONICO | 1 | 2026-02 a 2026-02 (1 m) | MÉDIA | extrato_2026-02.xls, aba contaCorrente, linha 368 | ocorrência única: confirmar recorrência |
| `1575` | EXTINT. INCENDIO/PRESSURIZACAO | rubrica de despesa | `conta_corrente` | EXTINT. INCENDIO/PRESSURIZACAO | 4 | 2025-08 a 2026-09 (4 m) | MÉDIA | extrato_2025-08.xls, aba contaCorrente, linha 384 | confirmar fundo e rubrica |
| `1576` | MANUT.DEDETIZACAO/DESOBSTRUCAO | rubrica de despesa | `conta_corrente` | MANUT.DEDETIZACAO/DESOBSTRUCAO | 2 | 2025-08 a 2026-07 (2 m) | MÉDIA | extrato_2025-08.xls, aba contaCorrente, linha 385 | confirmar fundo e rubrica |
| `1582` | CONSERVACAO DE ELEVADOR | rubrica de despesa | `conta_corrente` | Conservacao de elevador | 17 | 2025-05 a 2026-10 (17 m) | ALTA | extrato_2025-05.xls, aba contaCorrente, linha 381; rubrica: CONSERVE_ELEVADOR | confirmar vínculo com rubrica CONSERVE_ELEVADOR |
| `1583` | PECAS PARA ELEVADORES | rubrica de despesa | `conta_corrente` | PECAS PARA ELEVADORES | 9 | 2025-08 a 2026-09 (4 m) | MÉDIA | extrato_2025-08.xls, aba contaCorrente, linha 387 | confirmar fundo e rubrica |
| `1592` | MANUT. EQ. GINASTICA | rubrica de despesa | `conta_corrente` | MANUT. EQ. GINASTICA | 23 | 2025-05 a 2026-10 (18 m) | MÉDIA | extrato_2025-05.xls, aba contaCorrente, linha 382 | confirmar fundo e rubrica |
| `15998` | MULTAS ARRECADADAS | rubrica de receita | `conta_corrente` | MULTAS ARRECADADAS | 104 | 2025-12 a 2026-10 (11 m) | ALTA | extrato_2025-12.xls, aba contaCorrente, linha 654; mapa antigo: MULTAS ARRECADADAS [MULTAS] | confirmar fundo e rubrica |
| `15999` | COTAS RECEB.P/ANTECIPACAO | rubrica de receita | `conta_corrente` | COTAS RECEB.P/ANTECIPACAO | 21 | 2026-06 a 2026-10 (5 m) | MÉDIA | extrato_2026-06.xls, aba contaCorrente, linha 740 | confirmar fundo e rubrica |
| `1610` | ATESTADO AVCB | rubrica de despesa | `nao_identificado` | ATESTADO AVCB | 1 | 2025-08 a 2025-08 (1 m) | BAIXA | extrato_2025-08.xls, aba contaCorrente, linha 393 | confirmação humana obrigatória |
| `1621` | MATERIAL DE LIMPEZA | rubrica de despesa | `conta_corrente` | Material de limpeza | 26 | 2025-05 a 2026-10 (18 m) | ALTA | extrato_2025-05.xls, aba contaCorrente, linha 384; rubrica: MATERIAL_LIMPEZA | confirmar vínculo com rubrica MATERIAL_LIMPEZA |
| `1623` | SERVICOS ELETRICOS | rubrica de despesa | `conta_corrente` | SERVICOS ELETRICOS | 2 | 2025-05 a 2026-08 (2 m) | MÉDIA | extrato_2025-05.xls, aba contaCorrente, linha 387 | confirmar fundo e rubrica |
| `1624` | SERVICOS HIDRAULICOS | rubrica de despesa | `conta_corrente` | Servicos hidraulicos | 5 | 2025-12 a 2026-09 (5 m) | ALTA | extrato_2025-12.xls, aba contaCorrente, linha 384; rubrica: SERVICOS_HIDRAULICOS | confirmar vínculo com rubrica SERVICOS_HIDRAULICOS |
| `1634` | SUBST/INSTALACAO/REPAROS | rubrica de despesa | `conta_corrente` | SUBST/INSTALACAO/REPAROS | 3 | 2026-03 a 2026-06 (2 m) | MÉDIA | extrato_2026-03.xls, aba contaCorrente, linha 386 | confirmar fundo e rubrica |
| `1644` | TELEFONE | rubrica de despesa | `conta_corrente` | TELEFONE | 18 | 2025-05 a 2026-10 (18 m) | ALTA | extrato_2025-05.xls, aba contaCorrente, linha 392; PDF: 2025-06:despesas_locais, 2025-09:despesas_locais, 2026-01:despesas_locais | confirmar fundo e rubrica |
| `1647` | MANUT AREAS COMUNS | rubrica de despesa | `conta_corrente` | MANUT AREAS COMUNS | 9 | 2025-06 a 2026-05 (8 m) | MÉDIA | extrato_2025-06.xls, aba contaCorrente, linha 382 | confirmar fundo e rubrica |
| `1648` | LEITURA DE CONSUMOS | rubrica de despesa | `conta_corrente` | Leitura de consumos | 49 | 2025-05 a 2026-10 (17 m) | ALTA | extrato_2025-05.xls, aba contaCorrente, linha 393; rubrica: LEITURA_CONSUMOS | confirmar vínculo com rubrica LEITURA_CONSUMOS |
| `1649` | COMPRA DE AGUA | rubrica de despesa | `conta_corrente` | Compra de agua | 10 | 2025-05 a 2026-10 (10 m) | ALTA | extrato_2025-05.xls, aba contaCorrente, linha 397; rubrica: DESPESA_AGUA | confirmar vínculo com rubrica DESPESA_AGUA |
| `1653` | MATERIAIS DE CONSTRUCAO/MANUT. | rubrica de despesa | `conta_corrente` | MATERIAIS DE CONSTRUCAO/MANUT. | 11 | 2025-08 a 2026-07 (7 m) | MÉDIA | extrato_2025-08.xls, aba contaCorrente, linha 406 | confirmar fundo e rubrica |
| `1662` | CUSTAS/HONORARIOS ADVOCATICIOS | rubrica de despesa | `conta_corrente` | CUSTAS/HONORARIOS ADVOCATICIOS | 13 | 2025-05 a 2026-09 (12 m) | MÉDIA | extrato_2025-05.xls, aba contaCorrente, linha 398 | confirmar fundo e rubrica |
| `1677` | DESPESAS COM CARTORIO | rubrica de despesa | `conta_corrente` | DESPESAS COM CARTORIO | 5 | 2025-07 a 2026-09 (5 m) | MÉDIA | extrato_2025-07.xls, aba contaCorrente, linha 424 | confirmar fundo e rubrica |
| `1681` | HONORARIOS POR ADMINISTRACAO | rubrica de despesa | `conta_corrente` | HONORARIOS POR ADMINISTRACAO | 18 | 2025-05 a 2026-10 (18 m) | MÉDIA | extrato_2025-05.xls, aba contaCorrente, linha 403 | confirmar fundo e rubrica |
| `1685` | ASSEMBLEIA/REUNIAO | rubrica de despesa | `conta_corrente` | ASSEMBLEIA/REUNIAO | 6 | 2025-06 a 2026-09 (6 m) | MÉDIA | extrato_2025-06.xls, aba contaCorrente, linha 392 | confirmar fundo e rubrica |
| `1690` | OBRIGACOES ACESSORIAS DP | rubrica de despesa | `conta_corrente` | OBRIGACOES ACESSORIAS DP | 4 | 2026-01 a 2026-09 (4 m) | MÉDIA | extrato_2026-01.xls, aba contaCorrente, linha 400 | confirmar fundo e rubrica |
| `1693` | SERV. ORGANIZACAO DOCUMENTOS | rubrica de despesa | `conta_corrente` | SERV. ORGANIZACAO DOCUMENTOS | 18 | 2025-05 a 2026-10 (18 m) | MÉDIA | extrato_2025-05.xls, aba contaCorrente, linha 404 | confirmar fundo e rubrica |
| `1702` | ISENCAO DO SINDICO | rubrica de despesa | `conta_corrente` | ISENCAO DO SINDICO | 3 | 2025-05 a 2025-07 (3 m) | MÉDIA | extrato_2025-05.xls, aba contaCorrente, linha 405 | confirmar fundo e rubrica |
| `1712` | DESPESAS OPERACIONAIS | rubrica de despesa | `conta_corrente` | DESPESAS OPERACIONAIS | 3 | 2026-01 a 2026-03 (3 m) | ALTA | extrato_2026-01.xls, aba contaCorrente, linha 402; PDF: 2025-05:balancete, 2025-06:balancete, 2025-07:balancete | confirmar fundo e rubrica |
| `1714` | CORREIO | rubrica de despesa | `conta_corrente` | CORREIO | 16 | 2025-05 a 2026-10 (16 m) | ALTA | extrato_2025-05.xls, aba contaCorrente, linha 406; PDF: 2026-04:despesas_locais | confirmar fundo e rubrica |
| `1721` | SEGURO PREDIAL | rubrica de despesa | `conta_corrente` | SEGURO PREDIAL | 6 | 2025-11 a 2026-04 (6 m) | MÉDIA | extrato_2025-11.xls, aba contaCorrente, linha 378 | confirmar fundo e rubrica |
| `1725` | CERTIFICACAO DIGITAL | rubrica de despesa | `conta_corrente` | CERTIFICACAO DIGITAL | 2 | 2026-04 a 2026-05 (2 m) | MÉDIA | extrato_2026-04.xls, aba contaCorrente, linha 394 | confirmar fundo e rubrica |
| `1732` | LOCACAO DE EQUIPAMENTOS | rubrica de despesa | `nao_identificado` | LOCACAO DE EQUIPAMENTOS | 1 | 2025-09 a 2025-09 (1 m) | BAIXA | extrato_2025-09.xls, aba contaCorrente, linha 372 | confirmação humana obrigatória |
| `1733` | AQUIS DE EQUIPAMENTOS/PECAS | rubrica de despesa | `conta_corrente` | AQUIS DE EQUIPAMENTOS/PECAS | 3 | 2025-06 a 2026-07 (3 m) | MÉDIA | extrato_2025-06.xls, aba contaCorrente, linha 400 | confirmar fundo e rubrica |
| `1743` | TELEFONE / INTERNET | rubrica de despesa | `conta_corrente` | TELEFONE / INTERNET | 1 | 2026-02 a 2026-02 (1 m) | MÉDIA | extrato_2026-02.xls, aba contaCorrente, linha 398 | ocorrência única: confirmar recorrência |
| `1747` | CONTRATO - LEITURA DE CONSUMOS | rubrica de despesa | `conta_corrente` | CONTRATO - LEITURA DE CONSUMOS | 5 | 2025-05 a 2026-10 (4 m) | MÉDIA | extrato_2025-05.xls, aba contaCorrente, linha 410 | confirmar fundo e rubrica |
| `1770` | CONSERV. EQUIP.SEGURANCA | rubrica de despesa | `conta_corrente` | CONSERV. EQUIP.SEGURANCA | 17 | 2025-05 a 2026-10 (17 m) | MÉDIA | extrato_2025-05.xls, aba contaCorrente, linha 411 | confirmar fundo e rubrica |
| `1772` | CONSERV.EQUIPAMENTOS DIVERSOS | rubrica de despesa | `nao_identificado` | CONSERV.EQUIPAMENTOS DIVERSOS | 1 | 2025-07 a 2025-07 (1 m) | BAIXA | extrato_2025-07.xls, aba contaCorrente, linha 432 | confirmação humana obrigatória |
| `1803` | DESCONTO REEMBOLSO | rubrica de despesa | `nao_identificado` | DESCONTO REEMBOLSO | 1 | 2025-10 a 2025-10 (1 m) | BAIXA | extrato_2025-10.xls, aba contaCorrente, linha 425 | confirmação humana obrigatória |
| `1818` | GESTAO ESOCIAL MENSAL | rubrica de despesa | `conta_corrente` | GESTAO ESOCIAL MENSAL | 18 | 2025-05 a 2026-10 (18 m) | MÉDIA | extrato_2025-05.xls, aba contaCorrente, linha 412 | confirmar fundo e rubrica |
| `1820` | TRANSF.REGUL. ENTRE CONTAS | transferência interna | `nao_identificado` | TRANSF.REGUL. ENTRE CONTAS | 2 | 2025-07 a 2026-05 (2 m) | MÉDIA | extrato_2025-07.xls, aba contaCorrente, linha 434 | NÃO cadastrar como conta; não contabilizar como receita/despesa; vincular a transferência interna |
| `1821` | TRANSFERENCIAS | transferência interna | `nao_identificado` | TRANSFERENCIAS | 1 | 2025-07 a 2025-07 (1 m) | ALTA | extrato_2025-07.xls, aba contaCorrente, linha 435; PDF: 2025-07:balancete | NÃO cadastrar como conta; não contabilizar como receita/despesa; vincular a transferência interna; ocorrência única: confirmar recorrência |
| `19001` | CONDOMINOS EM ATRASO | rubrica de receita | `conta_corrente` | CONDOMINOS EM ATRASO | 1 | 2026-05 a 2026-05 (1 m) | ALTA | extrato_2026-05.xls, aba contaCorrente, linha 671; PDF: 2025-05:balancete, 2025-06:balancete, 2025-07:balancete; mapa antigo: CONDOMINOS EM ATRASO [ATRASO_SALAO_FESTAS] | ocorrência única: confirmar recorrência |
| `19500` | SALAO DE FESTAS DESPESAS | rubrica de despesa | `conta_corrente` | SALAO DE FESTAS DESPESAS | 3 | 2026-04 a 2026-09 (3 m) | MÉDIA | extrato_2026-04.xls, aba contaCorrente, linha 575 | confirmar fundo e rubrica |
| `19998` | MULTAS ARRECADADAS | rubrica de receita | `conta_corrente` | MULTAS ARRECADADAS | 7 | 2025-07 a 2026-10 (6 m) | ALTA | extrato_2025-07.xls, aba contaCorrente, linha 617; mapa antigo: MULTAS ARRECADADAS [MULTAS] | confirmar fundo e rubrica |
| `19999` | COTAS RECEB.P/ANTECIPACAO | rubrica de receita | `conta_corrente` | COTAS RECEB.P/ANTECIPACAO | 1 | 2026-07 a 2026-07 (1 m) | MÉDIA | extrato_2026-07.xls, aba contaCorrente, linha 695 | ocorrência única: confirmar recorrência |
| `2001` | CONDOMINOS EM ATRASO | rubrica de receita | `conta_corrente` | CONDOMINOS EM ATRASO | 51 | 2025-05 a 2026-10 (18 m) | ALTA | extrato_2025-05.xls, aba contaCorrente, linha 413; PDF: 2025-05:balancete, 2025-06:balancete, 2025-07:balancete; mapa antigo: CONDOMINOS EM ATRASO [ATRASO_BENFEITORIAS] | confirmar fundo e rubrica |
| `2003` | BENFEITORIAS RECEITAS | rubrica de receita | `conta_corrente` | BENFEITORIAS RECEITAS | 1 | 2025-07 a 2025-07 (1 m) | MÉDIA | extrato_2025-07.xls, aba contaCorrente, linha 506 | ocorrência única: confirmar recorrência |
| `2005` | RECEITA PARCELAS ACORDO | rubrica de receita | `conta_corrente` | RECEITA PARCELAS ACORDO | 99 | 2025-05 a 2026-10 (17 m) | ALTA | extrato_2025-05.xls, aba contaCorrente, linha 481; PDF: 2025-05:balancete, 2025-06:balancete, 2025-07:balancete; mapa antigo: RECEITA PARCELAS ACORDO [ACORDOS] | confirmar fundo e rubrica |
| `2500` | BENFEITORIAS DESPESAS | rubrica de despesa | `conta_corrente` | BENFEITORIAS DESPESAS | 2 | 2025-11 a 2025-12 (2 m) | MÉDIA | extrato_2025-11.xls, aba contaCorrente, linha 459 | confirmar fundo e rubrica |
| `2501` | DIVERSOS | rubrica de despesa | `conta_corrente` | Diversos | 5 | 2025-05 a 2025-07 (3 m) | ALTA | extrato_2025-05.xls, aba contaCorrente, linha 485; rubrica: DIVERSOS | confirmar vínculo com rubrica DIVERSOS |
| `2998` | MULTAS | rubrica de receita | `conta_corrente` | Multas | 178 | 2025-05 a 2026-10 (18 m) | ALTA | extrato_2025-05.xls, aba contaCorrente, linha 487; PDF: 2025-05:balancete, 2025-06:balancete, 2025-07:balancete; mapa antigo: MULTAS [MULTAS]; rubrica: MULTAS | confirmar vínculo com rubrica MULTAS |
| `2999` | COTAS RECEB.P/ANTECIPACAO | rubrica de receita | `conta_corrente` | COTAS RECEB.P/ANTECIPACAO | 25 | 2025-05 a 2026-10 (7 m) | MÉDIA | extrato_2025-05.xls, aba contaCorrente, linha 494 | confirmar fundo e rubrica |
| `3001` | CONDOMINOS EM ATRASO | rubrica de receita | `conta_corrente` | CONDOMINOS EM ATRASO | 51 | 2025-05 a 2026-10 (18 m) | ALTA | extrato_2025-05.xls, aba contaCorrente, linha 496; PDF: 2025-05:balancete, 2025-06:balancete, 2025-07:balancete; mapa antigo: CONDOMINOS EM ATRASO [ATRASO_FUNDO_RESERVA] | confirmar fundo e rubrica |
| `3003` | FUNDO DE RESERVA RECEITAS | transferência interna | `nao_identificado` | FUNDO DE RESERVA RECEITAS | 4 | 2026-02 a 2026-05 (2 m) | MÉDIA | extrato_2026-02.xls, aba contaCorrente, linha 554; mapa antigo: FUNDO DE RESERVA RECEITAS [RECEITAS_FUNDO_RESERVA] | NÃO cadastrar como conta; não contabilizar como receita/despesa; vincular a transferência interna |
| `3005` | RECEITA PARCELAS ACORDO | rubrica de receita | `conta_corrente` | RECEITA PARCELAS ACORDO | 99 | 2025-05 a 2026-10 (17 m) | ALTA | extrato_2025-05.xls, aba contaCorrente, linha 564; PDF: 2025-05:balancete, 2025-06:balancete, 2025-07:balancete; mapa antigo: RECEITA PARCELAS ACORDO [ACORDOS] | confirmar fundo e rubrica |
| `3500` | FUNDO DE RESERVA DESPESAS | transferência interna | `nao_identificado` | FUNDO DE RESERVA DESPESAS | 7 | 2025-05 a 2026-10 (6 m) | MÉDIA | extrato_2025-05.xls, aba contaCorrente, linha 568 | NÃO cadastrar como conta; não contabilizar como receita/despesa; vincular a transferência interna |
| `3998` | MULTAS ARRECADADAS | rubrica de receita | `conta_corrente` | MULTAS ARRECADADAS | 178 | 2025-05 a 2026-10 (18 m) | ALTA | extrato_2025-05.xls, aba contaCorrente, linha 569; mapa antigo: MULTAS ARRECADADAS [MULTAS] | confirmar fundo e rubrica |
| `3999` | COTAS RECEB P/ANTECIPACAO | rubrica de receita | `conta_corrente` | COTAS RECEB P/ANTECIPACAO | 25 | 2025-05 a 2026-10 (7 m) | MÉDIA | extrato_2025-05.xls, aba contaCorrente, linha 576 | confirmar fundo e rubrica |

**Leitura da coluna "Tipo proposto":** `conta_corrente` significa "código do plano de contas da administradora", conforme o comentário do enum `tipo_conta_origem` — **não** significa conta bancária independente. `nao_identificado` aparece nos 7 códigos de outra natureza e nos 4 de confiança baixa; nesses casos a natureza está registrada na coluna própria.

---

## 7. Relacionamentos identificados

1. **Pares por fundo (mesma descrição, prefixo diferente):** `1001`/`2001`/`3001`/`15001`/`19001` (atraso); `1006`/`2005`/`3005`/`15005` (acordos); `1099`/`2999`/`3999`/`15999`/`19999` (antecipações); `2998`/`3998`/`15998`/`19998` (multas). Isso reforça a classificação por família e permite ao auditor revisar um grupo de uma vez.
2. **Transferências entre conta corrente e aplicação:** `1821` ("TRANSFERÊNCIA PARA CONTA INVESTIMENTO") é a saída; `3003` traz "Transferencia BTG" como entrada; `3500`/`15003` representam a perna do fundo de reserva/pintura. A evidência é o **texto do histórico**, não a igualdade de valores — nenhum par foi inferido apenas por valor igual.
3. **Transferências regulamentares:** `1041` (já cadastrado) e `1820` usam o mesmo rótulo; `10003` e `1820` compartilham "TRANSF.REG.SALDO ENTRE CONTAS".
4. **Caixa local:** `1723` (já cadastrado) concentra `REPOSICAO DE CAIXA LOCAL` e `REMESSA DE NUMERARIO`. O estorno `1042` é a devolução desse caixa. Não há código novo de caixa local entre os 73.
5. **Documento e unidade:** `RB.#######` (boleto), `RC.UN.000000` (cobrança por unidade), `RC.MLT.UN.`, `DECOB`, `ANTEC.UN.`, `V.`/`VC.` (vencimento) e `ISS NF` são **referências no histórico**, presentes em milhares de linhas de receita. Não viraram contas, apelidos ou identificações nesta fase.
6. **Relação com fundos de investimento:** os PDFs BTG mostram a conta de investimento como documento separado. Nenhum código do extrato XLS é a aplicação; `3003` e `15003` são apenas transferências envolvendo-a.
7. **Rubricas existentes reaproveitáveis:** 16 dos 73 têm correspondência direta com rubrica cadastrada (por exemplo `1582` → `CONSERVE_ELEVADOR`, `1621` → `MATERIAL_LIMPEZA`, `1624` → `SERVICOS_HIDRAULICOS`, `1648` → `LEITURA_CONSUMOS`, `1649` → `DESPESA_AGUA`). Os demais precisarão de rubrica nova ou de decisão de agregação em rubrica existente — **sem criação nesta fase**.

---

## 8. Grupos A, B, C e D

### Grupo A — cadastro recomendado (27 códigos)

Critério: confiança ALTA, natureza de rubrica de receita ou despesa, descrição confirmada em pelo menos duas fontes.

`1006`, `1015`, `1024`, `1050`, `1099`, `15001`, `15005`, `1521`, `15501`, `1582`, `15998`, `1621`, `1624`, `1644`, `1648`, `1649`, `1712`, `1714`, `19001`, `19998`, `2001`, `2005`, `2501`, `2998`, `3001`, `3005`, `3998`.

Detalhamento exigido (instituição permanece sem valor porque o extrato não a identifica):

| Código | Nome padronizado sugerido | Instituição | Tipo | Justificativa | Documentos que comprovam |
|---|---|---|---|---|---|
| `1006` | RECEITA PARCELAS ACORDO | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 482 lançamentos e 17 competências; confirmada em balancete/despesas locais | extrato_2025-05.xls, aba contaCorrente, linha 72; 2025-05:balancete, 2025-06:balancete, 2025-07:balancete |
| `1015` | Receitas eventuais | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 10 lançamentos e 8 competências; confirmada em balancete/despesas locais; correspondência com rubrica RECEITAS_EVENTUAIS | extrato_2025-07.xls, aba contaCorrente, linha 170; 2025-07:balancete, 2025-08:balancete, 2025-10:balancete |
| `1024` | CUSTAS PROCESSUAIS | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 14 lançamentos e 2 competências; confirmada em balancete/despesas locais | extrato_2025-10.xls, aba contaCorrente, linha 183; 2025-10:balancete, 2025-11:balancete |
| `1050` | MANUTENCOES DIVERSAS | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 1073 lançamentos e 18 competências; confirmada em balancete/despesas locais; divergência a reconciliar no mapa antigo | extrato_2025-05.xls, aba contaCorrente, linha 167; 2025-05:balancete, 2025-06:balancete, 2025-07:balancete |
| `1099` | Antecipacoes | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 25 lançamentos e 7 competências; confirmada em balancete/despesas locais; correspondência com rubrica ANTECIPACOES | extrato_2025-05.xls, aba contaCorrente, linha 306; 2025-05:balancete, 2025-08:balancete, 2026-06:balancete |
| `15001` | CONDOMINOS EM ATRASO | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 27 lançamentos e 9 competências; confirmada em balancete/despesas locais | extrato_2026-01.xls, aba contaCorrente, linha 579; 2025-05:balancete, 2025-06:balancete, 2025-07:balancete |
| `15005` | RECEITA PARCELAS ACORDO | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 44 lançamentos e 7 competências; confirmada em balancete/despesas locais | extrato_2026-03.xls, aba contaCorrente, linha 653; 2025-05:balancete, 2025-06:balancete, 2025-07:balancete |
| `1521` | Tributos folha e fornecedores | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 19 lançamentos e 18 competências; correspondência com rubrica TRIBUTOS_FOLHA | extrato_2025-05.xls, aba contaCorrente, linha 374 |
| `15501` | Diversos | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 6 lançamentos e 1 competências; correspondência com rubrica DIVERSOS | extrato_2026-05.xls, aba contaCorrente, linha 660 |
| `1582` | Conservacao de elevador | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 17 lançamentos e 17 competências; correspondência com rubrica CONSERVE_ELEVADOR | extrato_2025-05.xls, aba contaCorrente, linha 381 |
| `15998` | MULTAS ARRECADADAS | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 104 lançamentos e 11 competências | extrato_2025-12.xls, aba contaCorrente, linha 654 |
| `1621` | Material de limpeza | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 26 lançamentos e 18 competências; correspondência com rubrica MATERIAL_LIMPEZA | extrato_2025-05.xls, aba contaCorrente, linha 384 |
| `1624` | Servicos hidraulicos | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 5 lançamentos e 5 competências; correspondência com rubrica SERVICOS_HIDRAULICOS | extrato_2025-12.xls, aba contaCorrente, linha 384 |
| `1644` | TELEFONE | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 18 lançamentos e 18 competências; confirmada em balancete/despesas locais | extrato_2025-05.xls, aba contaCorrente, linha 392; 2025-06:despesas_locais, 2025-09:despesas_locais, 2026-01:despesas_locais |
| `1648` | Leitura de consumos | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 49 lançamentos e 17 competências; correspondência com rubrica LEITURA_CONSUMOS | extrato_2025-05.xls, aba contaCorrente, linha 393 |
| `1649` | Compra de agua | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 10 lançamentos e 10 competências; correspondência com rubrica DESPESA_AGUA | extrato_2025-05.xls, aba contaCorrente, linha 397 |
| `1712` | DESPESAS OPERACIONAIS | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 3 lançamentos e 3 competências; confirmada em balancete/despesas locais | extrato_2026-01.xls, aba contaCorrente, linha 402; 2025-05:balancete, 2025-06:balancete, 2025-07:balancete |
| `1714` | CORREIO | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 16 lançamentos e 16 competências; confirmada em balancete/despesas locais | extrato_2025-05.xls, aba contaCorrente, linha 406; 2026-04:despesas_locais |
| `19001` | CONDOMINOS EM ATRASO | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 1 lançamentos e 1 competências; confirmada em balancete/despesas locais | extrato_2026-05.xls, aba contaCorrente, linha 671; 2025-05:balancete, 2025-06:balancete, 2025-07:balancete |
| `19998` | MULTAS ARRECADADAS | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 7 lançamentos e 6 competências | extrato_2025-07.xls, aba contaCorrente, linha 617 |
| `2001` | CONDOMINOS EM ATRASO | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 51 lançamentos e 18 competências; confirmada em balancete/despesas locais | extrato_2025-05.xls, aba contaCorrente, linha 413; 2025-05:balancete, 2025-06:balancete, 2025-07:balancete |
| `2005` | RECEITA PARCELAS ACORDO | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 99 lançamentos e 17 competências; confirmada em balancete/despesas locais | extrato_2025-05.xls, aba contaCorrente, linha 481; 2025-05:balancete, 2025-06:balancete, 2025-07:balancete |
| `2501` | Diversos | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 5 lançamentos e 3 competências; correspondência com rubrica DIVERSOS | extrato_2025-05.xls, aba contaCorrente, linha 485 |
| `2998` | Multas | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 178 lançamentos e 18 competências; confirmada em balancete/despesas locais; correspondência com rubrica MULTAS | extrato_2025-05.xls, aba contaCorrente, linha 487; 2025-05:balancete, 2025-06:balancete, 2025-07:balancete |
| `3001` | CONDOMINOS EM ATRASO | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 51 lançamentos e 18 competências; confirmada em balancete/despesas locais | extrato_2025-05.xls, aba contaCorrente, linha 496; 2025-05:balancete, 2025-06:balancete, 2025-07:balancete |
| `3005` | RECEITA PARCELAS ACORDO | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 99 lançamentos e 17 competências; confirmada em balancete/despesas locais | extrato_2025-05.xls, aba contaCorrente, linha 564; 2025-05:balancete, 2025-06:balancete, 2025-07:balancete |
| `3998` | MULTAS ARRECADADAS | não identificada no extrato (administradora) | `conta_corrente` | descrição estável em 178 lançamentos e 18 competências | extrato_2025-05.xls, aba contaCorrente, linha 569 |

### Grupo B — cadastro condicionado à confirmação (35 códigos)

Critério: confiança MÉDIA, natureza de rubrica de receita ou despesa, descrição e natureza compreensíveis, mas sem confirmação documental dupla.

**Lista exata do Grupo B (35 códigos):**

`10500`, `15500`, `1562`, `1563`, `1564`, `1566`, `1575`, `1576`, `1583`, `1592`, `15999`, `1623`, `1634`, `1647`, `1653`, `1662`, `1677`, `1681`, `1685`, `1690`, `1693`, `1702`, `1721`, `1725`, `1733`, `1743`, `1747`, `1770`, `1818`, `19500`, `19999`, `2003`, `2500`, `2999`, `3999`.

A lista é exatamente a diferença entre os 73 e os grupos A, C e D: 73 − 27 − 7 − 4 = **35**. A tabela do item 6 contém a classificação individual de cada um. Os códigos de confiança MÉDIA cuja natureza é transferência (`10003`, `15003`, `1820`, `3003`, `3500`) estão no Grupo C e não entram nesta lista.

### Grupo C — não cadastrar como conta (7 códigos)

| Código | Descrição | Natureza | Confiança da natureza | Por que não é conta |
|---|---|---|---|---|
| `10003` | PORTA AUTOMATICA RECEITAS | transferência interna | MÉDIA | Histórico "TRANSF.REG.SALDO ENTRE CONTAS" contradiz "receitas" |
| `1042` | ESTORNO | estorno | ALTA | "Devolucao do Caixa Despesas Locais"; é reversão, não rubrica |
| `15003` | MANUTENCAO PINTURA RECEITAS | transferência interna | MÉDIA | "TRANSFERENCIA DA CONTA APLICACAO GARAGEMEPOXI" |
| `1820` | TRANSF.REGUL. ENTRE CONTAS | transferência interna | MÉDIA | Duas naturezas no histórico; uma delas é pagamento a fornecedor |
| `1821` | TRANSFERENCIAS | transferência interna | ALTA | "TRANSFERÊNCIA PARA CONTA INVESTIMENTO" |
| `3003` | FUNDO DE RESERVA RECEITAS | transferência interna / despesa | MÉDIA | "Transferencia BTG" misturada com notas de ISS |
| `3500` | FUNDO DE RESERVA DESPESAS | transferência / movimentação de fundo | MÉDIA | "TRANSFERÊNCIA PARA CONTA INVESTIMENTO" e nota de pintura |

Esses códigos devem ser tratados pelo modelo de transferências internas/estornos, não por `contas_origem` com `tipo_conta = conta_corrente`.

### Grupo D — permanecer pendente (4 códigos)

| Código | Descrição original | Ocorrência | Motivo |
|---|---|---:|---|
| `1610` | ATESTADO AVCB | 1 (2025-08) | Sem confirmação no mapa antigo nem nos PDFs |
| `1732` | LOCACAO DE EQUIPAMENTOS | 1 (2025-09) | Idem; fornecedor compartilhado com `1621`, mas insuficiente |
| `1772` | CONSERV.EQUIPAMENTOS DIVERSOS | 1 (2025-07) | Idem; descrição genérica |
| `1803` | DESCONTO REEMBOLSO | 1 (2025-10) | Idem; natureza de desconto não confirmada |

---

## 9. Códigos que exigem confirmação humana

1. **Grupo B (35 códigos):** confirmar fundo, rubrica e se o nome padronizado sugerido (derivado da descrição original) é o desejado. Priorizar os que aparecem em todos os 18 meses: `1563`, `1582`, `1592`, `1621`, `1644`, `1681`, `1693`, `1770`, `1818`.
2. **Grupo D (4 códigos):** `1610`, `1732`, `1772`, `1803` — decisão binária: classificar com base em nova evidência ou manter `nao_identificado`.
3. **Grupo C (7 códigos):** confirmar a perna de contrapartida de cada transferência e se `1042` deve ser registrado como estorno. Em especial:
   - `1820`: o histórico de fornecedor indica que a descrição pode estar errada.
   - `3003` e `3500`: separar a perna de investimento da perna de despesa de pintura.
   - `10003` e `15003`: confirmar direção (entrada ou saída) da transferência.
4. **Divergência `1050`:** confirmar se a descrição correta é `MANUTENCOES DIVERSAS` (extrato/balancete) ou `TAXA DE COLETA` (mapa antigo).
5. **Rubricas:** 16 códigos podem reaproveitar rubricas existentes; para os demais é preciso decidir entre criar rubrica ou agregar em rubrica existente. **Nada disso foi feito nesta fase.**
6. **`instituicao_financeira`:** como o extrato não identifica o banco, confirmar com o condomínio se algum desses códigos deve receber valor nesse campo. A recomendação técnica é manter `NULL`.
7. **`v_contas_mapeadas`:** a view citada na solicitação **não existe** no banco nem no repositório. Confirmar se a interface deve continuar usando apenas `fn_consultar_contas_mapeadas` (B.2B) ou se será criada uma view em fase própria.
8. **Competências:** `15001`, `15003`, `15005`, `15500`, `15998`, `15999`, `19001`, `19500`, `19998`, `19999` só aparecem a partir de 2026 — confirmar se correspondem a fundos criados nesse ano e se os fundos `PINT`/`SAL` do remoto atendem.

---

## 10. Compatibilidade com a arquitetura do aplicativo

| Elemento | Situação atual | Compatibilidade da proposta |
|---|---|---|
| `contas_origem` (remoto) | Colunas: `codigo`, `descricao_origem`, `fundo_id`, `rubrica_id`, `status`, `origem_sugestao`, `justificativa`, `decidido_por`, `decidido_em`, `criado_em` | Os 62 códigos propostos cabem como linhas com `codigo` exatamente como no extrato e `descricao_origem` preservada |
| B.2A (pendente no remoto) | Acrescenta `nome_padronizado`, `instituicao_financeira`, `tipo_conta` (enum), `ativo`, `atualizado_em`, `atualizado_por` | Os nomes sugeridos na tabela podem ir para `nome_padronizado`; `instituicao_financeira` fica sem valor; `tipo_conta` recebe `conta_corrente` nos 62 e `nao_identificado` nos 11 restantes |
| `contas_origem_identificacao` | Tabela nova da B.2A, com RLS `ENABLE`/`FORCE` e sem escrita direta | Não é necessária para os 62 códigos exatos; serve para apelidos/identificações futuras. Nenhuma identificação foi registrada nesta fase |
| `v_contas_mapeadas` | **Não existe** nem no remoto nem no repositório | A leitura da tela é feita por `fn_consultar_contas_mapeadas` (B.2B). Registrar a ausência como pendência de decisão; não criar view sem autorização |
| RPCs de Contas Mapeadas | 12 RPCs na B.2B, ainda não aplicadas no remoto | Cadastro futuro deve usar `fn_criar_conta_mapeada`, `fn_criar_conta_mapeada` + `fn_adicionar_identificacao_conta`/`fn_adicionar_apelido_conta`, todas com autorização por condomínio (`fn_exige_admin_mapeamento`) |
| Normalização determinística | `fn_normalizar_identificacao_importacao` (`upper` + `translate` sem acento + colapso de espaços) | Nomes e descrições sugeridos respeitam essa forma; a descrição original permanece intacta |
| Reconhecimento exato | A B.2D casa `codigo_conta` com `contas_origem` ativas | Os 62 códigos propostos, uma vez cadastrados com `ativo = true`, destravam a conferência; os 11 restantes continuam sinalizando pendência |
| Papéis | Auditor e síndico podem administrar mapeamentos; leitor não | Proposta compatível: alterações via RPC com auditoria em `auditoria_log`/`auditoria_tecnica` |

**Não foi alterado nenhum código, view, RPC, grant ou policy.**

---

## 11. Riscos de classificação incorreta

| Risco | Códigos mais expostos | Consequência | Mitigação |
|---|---|---|---|
| Transferência tratada como receita/despesa | `10003`, `15003`, `1820`, `1821`, `3003`, `3500` | Saldo "fecha", mas resultado ordinário errado e dupla contagem | Grupo C: não cadastrar como conta; vincular a transferências internas com texto do histórico como evidência |
| Estorno tratado como conta | `1042` | Devolução de caixa local viraria rubrica | Grupo C; confirmação no PDF de despesas locais de 2026-04 |
| Descrição desatualizada do mapa antigo | `1050` | Nome padronizado incorreto | Confronto com 18 balancetes; pendência explícita |
| Prefixo inferido como conta bancária | toda a família `1xxx`/`2xxx`/`3xxx` | Criação de "contas" que são só rubricas | Tipo `conta_corrente` no sentido de "administradora", nunca "banco"; `instituicao_financeira` vazia |
| Padrões do histórico virarem contas | `RB.`, `RC.UN`, `DECOB`, `REPOSICAO` | Centenas de contas espúrias | Nenhum padrão foi transformado em código; `1723` já cobre caixa local |
| Confiança elevada sem segunda fonte | Grupos B e D | Cadastro irreversible com nome errado | 40 MÉDIA e 4 BAIXA ficam condicionados/pendentes |
| Rubrica existente reutilizada por semelhança | `1566`/`1583`/`1747` | Despesa alocada em categoria errada | Vínculo só proposto quando descrição é idêntica; demais aguardam decisão |
| Valores iguais inferidos como transferência | pares `3003`/`1821` | Transferência inventada | Nenhum par foi inferido por valor; apenas por texto do histórico |

---

## 12. Recomendações para a próxima fase

1. Submeter a tabela do item 6 ao auditor/síndico para revisão linha a linha, começando pelo Grupo A (27) e pelos 9 códigos de alta recorrência do Grupo B.
2. Decidir, antes de qualquer cadastro, o destino dos 7 códigos do Grupo C (transferências/estorno) — idealmente no modelo de transferências internas, não em `contas_origem`.
3. Manter os 4 códigos do Grupo D como pendentes; buscar evidência adicional nos PDFs originais ou junto à administradora.
4. Só depois das confirmações: publicar as migrations B.2A/B.2B, cadastrar os códigos aprovados via RPCs, com `origem_sugestao` indicando a fonte da proposta (`extrato + balancete`, `extrato + mapa antigo`, `extrato`) e `justificativa` registrando a evidência.
5. Criar rubricas faltantes em migration/seed separada, após decisão humana, sem automação por prefixo.
6. Reexecutar a contagem de "desconhecidas" nos 18 extratos após o cadastro. Critério de aceite: **zero códigos desconhecidos** antes de iniciar a carga piloto.
7. Decidir sobre `v_contas_mapeadas`: manter apenas a RPC ou criar view em fase própria.
8. Registrar no diário, na fase seguinte, quais códigos foram aprovados, quais foram rejeitados e por quê — sem valores monetários.

---

## 13. Encerramento e números finais

| Métrica | Quantidade |
|---|---:|
| Códigos analisados | **73** |
| Confiança ALTA | **29** |
| Confiança MÉDIA | **40** |
| Confiança BAIXA | **4** |
| Não representam conta (transferência/estorno) | **7** |
| Permanecem desconhecidos (sem classificação definitiva) | **4** |
| Proposta de cadastro — Grupo A | **27** |
| Proposta de cadastro — Grupo B | **35** |
| Total de cadastros propostos | **62** |
| Tipos propostos: `conta_corrente` / `nao_identificado` / `aplicacao_financeira` / `caixa_local` | **62 / 11 / 0 / 0** |

**Pendências que dependem da confirmação humana:** os 35 códigos do Grupo B; os 4 do Grupo D; os 7 do Grupo C (contrapartidas e natureza); a divergência de descrição de `1050`; a necessidade de novas rubricas; o campo `instituicao_financeira`; e a decisão sobre `v_contas_mapeadas`.

**Nenhum código foi cadastrado, nenhuma identificação ou apelido foi registrado, nenhuma migration/SQL de escrita foi executada, nenhum documento foi modificado e nenhum commit/push foi feito.** As alterações pendentes de B.2A, B.2B, B.2C, B.2D e das correções posteriores permanecem intactas.

**Classificação: APROVADO PARA REVISÃO HUMANA.**

**Não iniciar a fase seguinte e não cadastrar nenhum código sem a avaliação da tabela completa.**
