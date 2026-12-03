# RELATORIO TECNICO — E5.2F: VALIDAÇÃO DAS CLASSIFICAÇÕES E PREPARAÇÃO DAS DECISÕES HUMANAS — 2025-05

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.2F — Validação das classificações e preparação das decisões humanas  
**Data:** 23/11/2026  
**Modo:** auditoria, análise e simulação local. **NENHUMA gravação em banco.**  
**Classificacao:** APROVADA  

---

## 1. Classificação final: APROVADA

A revisão detalhada foi concluída: os 5 códigos divergentes, Água/Gás/Caixa Local, os 3 candidatos a transferência, a associação BENFEITORIAS e os 33 códigos PROVÁVEIS foram individualmente analisados. O dossiê de decisões foi produzido, com todas as escolhas humanas pendentes. Nenhuma classificação original foi alterada.

---

## 2. Resumo executivo

| Item | Resultado |
|------|-----------|
| Ambiente (ETAPA ZERO) | Branch `main`, HEAD `dbb4343`, 129 entradas no Git; relatórios E5.2A-E e JSON presentes |
| Códigos divergentes | 5 analisados individualmente (1050, 1561, 1562, 1564, 1592) |
| Água | 67 registros: 66 créditos (10.587,61) + 1 débito (15.683,45) — sem dupla contagem |
| Gás | 66 registros: 65 créditos (10.596,98) + 1 débito (11.512,84) — sem dupla contagem |
| Caixa local | 3 débitos (773,18) — reposições, não despesas diretas |
| Transferências | 3 candidatos fortes, nenhum confirmado |
| BENFEITORIAS | Hipótese documental mantida, sem associação definitiva |
| Códigos PROVÁVEIS | 33 revisados (11 decisões no dossiê) |
| Decisões humanas | 11 no dossiê — todas `AGUARDANDO DECISÃO` |
| Testes | 48 aprovados |
| Escrita em banco | Nenhuma |

---

## 3. ETAPA ZERO — auditoria e divergências registradas

- Repositório/diretório canônicos confirmados; branch `main`, HEAD `dbb4343`, 129 entradas no Git.
- Relatórios E5.2A-E (5/5), 8 JSON originais, 2 JSON do pacote derivado, proposta E5.2D (37 registros pendentes) verificados.
- **Divergências registradas entre fontes:**
  1. **B.2E × seed** para 1050 (PA×não cadastrado), 1561 (PINT×CC), 1562/1564/1592 (PINT×não cadastrado).
  2. **Descrição idêntica, naturezas distintas**: CONSUMO DE AGUA (1052 receita × 1642 despesa) e CONSUMO DE GAS (1010 receita × 1643 despesa) — aliases duplicados no seed, não erro de classificação.
  3. **CAIXA LOCAL**: 2 aliases no seed; históricos dizem `REPOSICAO`, mas os valores fecham com as despesas do PDF.
  4. **2501**: fundo BENF no B.2E × CC no reconhecimento (herdado do seed ausente).
- Nenhuma divergência foi "corrigida" — apenas documentada no dossiê.

---

## 4. Revisão dos cinco códigos divergentes (seção 4)

| Código | Descrição | B.2E | Seed | Qtd | Débitos (R$) | Créditos (R$) | E5.2E (prefixo corrigido) | Recomendação |
|--------|-----------|------|------|----:|-------------:|--------------:|---------------------------|--------------|
| 1050 | MANUTENCOES DIVERSAS | PA | não cadastrado | 66 | 0,00 | 4.424,36 | CC | Manter pendente |
| 1561 | CONSERVACAO DE PISCINA | PINT | **CC** (sugerida, rubrica CONSERVACAO_PISCINA) | 3 | 3.922,67 | 0,00 | CC | Aceitar CC (confirmar) |
| 1562 | CONSERV. E PRODUTOS P/JARDIM | PINT | não cadastrado | 1 | 1.302,93 | 0,00 | CC | Aceitar CC (confirmar) |
| 1564 | CONSERVACAO DE BOMBAS | PINT | não cadastrado | 1 | 1.150,00 | 0,00 | CC | Aceitar CC (confirmar) |
| 1592 | MANUT. EQ. GINASTICA | PINT | não cadastrado | 2 | 970,35 | 0,00 | CC | Aceitar CC (confirmar) |

**Consequência da classificação:** se aceita CC, os R$ 4.424,36 (1050) e R$ 6.344,95 (1561/1562/1564/1592) ficam no fundo Conta Condomínio; se aceita PA/PINT (B.2E), seriam alocados a Porta Automática/Manutenção de Pintura. O total consolidado não muda — apenas a distribuição por fundo.

**Evidência que falta:** mapa de contas original da administradora; verificação se 1562/1564/1592 existem como códigos de 5 dígitos no plano da administradora.

**Nota:** a regra de prefixo corrigida da E5.2E (diferenciar 1xxx de 10xxx por número de dígitos) resolveu automaticamente a divergência para CC — mas isso é uma **heurística**, não evidência documental. Por isso 1050 permanece pendente e os demais exigem confirmação.

---

## 5. Revisão de Água, Gás e Caixa Local (seção 5)

### CONSUMO DE AGUA — 67 registros (sem dupla contagem)

| Natureza | Código | Qtd | Valor (R$) | Histórico | Rubrica |
|----------|--------|----:|-----------:|-----------|---------|
| Receita | 1052 | 66 | 10.587,61 | `RC.UN.000012 RB.47895359 VC.15/05/25` — cota de unidade + boleto + vencimento | AGUA |
| Despesa | 1642 | 1 | 15.683,45 | `SABESP .` — fornecedora | DESPESA_AGUA |

Conclusão: a ambiguidade é **apenas textual** (mesma descrição). O código e o histórico distinguem receita de despesa. Recomendação: manter separado (DEC-04).

### CONSUMO DE GÁS — 66 registros (sem dupla contagem)

| Natureza | Código | Qtd | Valor (R$) | Histórico | Rubrica |
|----------|--------|----:|-----------:|-----------|---------|
| Receita | 1010 | 65 | 10.596,98 | `RC.UN.000012 RB.47895359 VC.15/05/25` | GAS |
| Despesa | 1643 | 1 | 11.512,84 | `COMGAS .` — fornecedora | DESPESA_GAS |

Conclusão: mesma lógica de água. Recomendação: manter separado (DEC-05).

### CAIXA LOCAL — 3 registros

| Data | Valor (R$) | Histórico |
|------|-----------:|-----------|
| 14/05 | 100,00 | `REPOSICAO DE CAIXA LOCAL` |
| 19/05 | 10,00 | `REPOSICAO DE CAIXA LOCAL` |
| 28/05 | 663,18 | `REPOSICAO DE CAIXA LOCAL` |

Total R$ 773,18 — idêntico aos débitos do PDF `despesas_locais_2025-05.pdf` e à categoria CAIXA LOCAL do balancete. As reposições são **contrapartidas** das despesas reais (produto de limpeza, chave seletor, escada), não gastos diretos. Recomendação: manter CAIXA_LOCAL (DEC-06); classificar como despesa ordinária geraria dupla contagem.

---

## 6. Três candidatos a transferência (seção 6)

| Caso | Data | Valor (R$) | Pernas | Evidência | Natureza provável | Alternativa | Impacto |
|------|------|-----------:|--------|-----------|-------------------|-------------|---------|
| 1 | 15/05 | 800,19 | 1002 ↔ 1702 | Histórico idêntico `VALOR REF.ISENCAO UNID. 000162`; 15 outros créditos de 800,19 de unidades distintas não formam par | Reclassificação de isenção (ambas CC) | Transferência (descartada: mesmo fundo) / pendente | Neutro no total; afeta rubrica |
| 2 | 13/05 | 2.915,67 | 1041 ↔ 2501 | `NADO AZUL PISCINAS Parcela 2/13` idêntico; parte dos 5.831,34 | Reclassificação CC↔BENF | Transferência financeira / pendente | R$ 2.915,67 por fundo |
| 3 | 27/05 | 2.915,67 | 1041 ↔ 2501 | `Doc: 1415 — NADO AZUL Parcela 1/13` idêntico | Reclassificação CC↔BENF | Transferência financeira / pendente | R$ 2.915,67 por fundo |

**Documentação necessária:** regulamento da isenção (caso 1); notas fiscais Doc 1415 e parcela 2/13 (casos 2 e 3); comprovantes de pagamento.

**Nenhuma transferência foi confirmada.** Marcar como confirmada sem documento alteraria `transferencias_internas` e poderia mascarar despesa real (regra de ouro P6 do projeto).

---

## 7. BENFEITORIAS (seção 7)

| Fonte | Denominação | Créditos (R$) | Débitos (R$) | Saldo final (R$) |
|-------|-------------|--------------:|-------------:|-----------------:|
| Balancete | CONTA BENFEITORIAS | 3.437,58 | 5.831,34 | -1.627,98 |
| Planilha-resumo | BENFEITORIAS | 3.437,58 | (fórmula) | (fórmula) |
| Extrato (prefixo 2) | 2001, 2002, 2005, 2501, 2998, 2999 | 3.437,58 | 5.831,34 | — |

**Parecer:** a associação **não pode ser confirmada** nesta fase. A coincidência de valores é forte, mas nenhum documento declara explicitamente "CONTA BENFEITORIAS = BENFEITORIAS". Os débitos de 5.831,34 correspondem aos dois pares 1041↔2501, cuja natureza também está pendente. **Deve continuar pendente (DEC-10).**

---

## 8. Outras classificações pendentes (seção 8)

Os 33 códigos PROVÁVEIS da E5.2D foram revisados e consolidados em 11 decisões no dossiê. Pontos de atenção:

- **1642 (R$ 15.683,45)** e **1643 (R$ 11.512,84)**: históricos `SABESP .` e `COMGAS .` identificam faturas de concessionárias. **O valor elevado não é prova de erro** — exige conferência da fatura, não reclassificação automática.
- **1667 (R$ 32.490,19)**: 4 débitos com NFs 38580/38788 (VEDRAGA SERVIÇOS). Conferir notas.
- **1026 (REND.APLIC.FINANC)**: rubrica no seed usa fundo APL, mas reconhecimento usa CC — divergência adicional a confirmar.
- **Códigos sem rubrica cadastrada**: 1644, 1649, 1662, 1681, 1693, 1714, 1747, 1770, 1818, 3500 — manter PROVÁVEL até definição de rubrica.

Nenhuma situação foi duplicada: os códigos já tratados em DEC-01 a DEC-10 não reaparecem como novas decisões.

---

## 9. Simulação de impacto (seção 11)

**Situação atual (pacote derivado E5.2E, inalterado):**

| Situação | Qtd | Valor (R$) |
|----------|----:|-----------:|
| RECONHECIDO | 0 | 0,00 |
| INFERIDO | 366 | 138.679,87 |
| AMBÍGUO | 209 | 60.924,37 |
| DESCONHECIDO | 0 | 0,00 |
| Elegíveis para carga | 0 | — |

**Cenários hipotéticos (simulação LOCAL separada, não aplicada):**

| Cenário (se aprovado pelo usuário) | Lançamentos afetados | Efeito estimado |
|------------------------------------|---------------------:|-----------------|
| Confirmar 1561/1562/1564/1592 como CC | 7 | Reduz ambiguidade em 7; valores R$ 6.344,95 alocados a CC |
| Confirmar 1050 como CC | 66 | Reduz ambiguidade em 66; R$ 4.424,36 em CC |
| Separar Água por código (1052/1642) | 67 | Reduz ambiguidade em 67; R$ 10.587,61 receita AGUA, R$ 15.683,45 despesa DESPESA_AGUA |
| Separar Gás por código (1010/1643) | 66 | Reduz ambiguidade em 66; R$ 10.596,98 receita GAS, R$ 11.512,84 despesa DESPESA_GAS |
| Confirmar CAIXA_LOCAL | 3 | Reduz ambiguidade em 3; R$ 773,18 mantidos no caixa local |
| Confirmar 3 transferências/reclassificações | 6 pernas | Remove 3 candidatos; R$ 800,19 + 5.831,34 reclassificados |
| Confirmar associação BENFEITORIAS | 4 fundos | Alias CONTA BENFEITORIAS → BENF; R$ 3.437,58 / 5.831,34 em BENF |
| **Tudo aprovado (cenário extremo)** | **209** | **0 AMBÍGUO; 575 INFERIDO/RECONHECIDO; ainda exigiria confirmação dos 18 códigos `sugerida` para RECONHECIDO** |

**Permaneceria pendente:** mesmo no cenário extremo, os 18 códigos com status `sugerida` no seed exigiriam decisão humana para atingir RECONHECIDO, mantendo a política conservadora de 0 elegíveis até aprovação expressa.

**Impacto na conciliação:** nenhum cenário altera os totais (débitos 97.651,34 / créditos 101.952,90 / saldo 61.171,90); apenas a distribuição por fundo/rubrica. A simulação está separada do pacote original e do pacote derivado — nenhum foi modificado.

---

## 10. Registro e futura aplicação das decisões (seção 10)

A arquitetura futura deverá permitir: aprovar classificação, rejeitar sugestão, corrigir fundo/rubrica, confirmar/rejeitar transferência, confirmar/rejeitar associação, manter pendente, justificar, identificar responsável, registrar data e reverter com rastreabilidade.

**Escopo definido por decisão:** um lançamento, um código, um alias, um fornecedor, uma regra contextual, uma competência — ou todas as competências **somente** com autorização expressa e comprovada.

**Nenhuma decisão foi aplicada retroativamente nesta fase.** A estrutura de registro já existe no pacote derivado (`pendente_decisao_humana`) e na proposta E5.2D (37 registros com campos pendentes).

---

## 11. Testes e integridade (seção 9)

```
48 passed in ~1s (suíte completa do importador)
```

| Verificação | Resultado |
|-------------|-----------|
| 575 lançamentos originais | Preservados |
| 586 registros do consolidado | Preservados (hash inalterado) |
| Hashes dos 4 documentos originais | Intactos |
| Hashes dos JSON originais | Intactos |
| Rastreabilidade individual | 100% |
| Débitos / créditos | 97.651,34 / 101.952,90 |
| Saldo inicial / final | 56.870,34 / 61.171,90 |
| Caixa local | 773,18 / 773,18 / 0,00 |
| Classificações originais | Inalteradas (0 promoções) |
| Decisões humanas | 37 pendentes (E5.2D) + 11 no dossiê E5.2F |

Nenhum script de escrita foi criado — apenas `auxiliar_analise_e5_2f.py` (somente leitura).

---

## 12. Arquivos criados e modificados

**Criados:**
- `docs/DOSSIÊ_DECISOES_HUMANAS_E5_2F_2025_05.md` (11 decisões para avaliação)
- `docs/RELATORIO_E5_2F_VALIDACAO_CLASSIFICACOES_2025_05.md` (este relatório)
- `scripts/importador/auxiliar_analise_e5_2f.py` (somente leitura)

**Modificados:** `docs/DIARIO_DE_BORDO.md`, `docs/RELATORIO_AUDITORIA_REORIENTACAO_ARQUITETURAL.md`

**Não modificados:** JSON originais, pacote derivado E5.2E, proposta E5.2D, documentos originais, módulos existentes.

---

## 13. Estado do Git

| Momento | Entradas |
|---------|----------|
| Antes da E5.2F | 129 |
| Depois da E5.2F | 132 (+3 novas entradas: dossiê, relatório e script auxiliar de leitura) |

Todas as alterações preexistentes (incluindo os 44 itens originais) foram preservadas.

---

## 14. Confirmação de ausência de escrita em banco

Confirmo que nesta E5.2F:
- ❌ Nenhuma escrita no Supabase local ou remoto.
- ❌ Nenhum registro em staging; `fn_aprovar_staging` não chamada.
- ❌ `processar.py`/`promocao.py` não executados.
- ❌ Nenhuma migration, SQL de escrita, commit, push ou deploy.
- ❌ Nenhum documento original, JSON original, pacote derivado ou classificação original modificado.
- ❌ Nenhuma transferência confirmada; nenhuma associação BENFEITORIAS definitiva; nenhuma promoção automática.
- ❌ Nenhuma decisão humana inventada — todas as escolhas no dossiê estão `AGUARDANDO DECISÃO`.

---

## 15. Encerramento

**Classificação: APROVADA.**

**Decisões que dependem do usuário:** 11 decisões no dossiê (DEC-01 a DEC-11), mais as 37 da proposta E5.2D que permanecem pendentes.

**Documentos que ainda precisam ser fornecidos:**
- Mapa de contas original da administradora (define 1050, 1562, 1564, 1592)
- Faturas SABESP e COMGAS de maio/2025
- Notas fiscais Doc 1415 e parcela 2/13 (NADO AZUL)
- Regulamento/ata da isenção do síndico (unidade 162)
- Regulamento do condomínio (equivalência BENFEITORIAS)
- Notas fiscais 38580/38788 (VEDRAGA, código 1667)

**Impactos financeiros identificados:** nenhum altera os totais; apenas distribuição por fundo/rubrica (ver simulação, seção 9).

**PARE AO FINAL DA E5.2F.** Não iniciei E5.2G. Não preparei staging. Não executei carga. Aguardando avaliação e decisões expressas do usuário.
