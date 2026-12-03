# RELATORIO TECNICO — E5.2C: AUDITORIA DETALHADA DO PACOTE FINANCEIRO 2025-05

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.2C — Auditoria detalhada do pacote financeiro 2025-05  
**Data:** 23/11/2026  
**Modo:** exclusivamente de leitura e auditoria. **NENHUMA gravação em banco.**  
**Classificacao:** APROVADA COM RESSALVAS  

---

## 1. Classificação da E5.2C

**APROVADA COM RESSALVAS.**

A auditoria detalhada confirmou a integridade dos 575 lançamentos e dos 586 registros do consolidado, identificou a origem dos 11 registros adicionais, implementou comparador local de tuplas (0 duplicidades), analisou os 3 candidatos a transferência (todos com histórico idêntico nas duas pernas) e investigou a divergência BENFEITORIAS.

**Ressalvas (pendências humanas, não bloqueantes para a auditoria):**
1. 510 registros PROVAVEL exigem revisão/classificação humana antes de qualquer carga.
2. 3 candidatos a transferência (histórico idêntico) exigem confirmação da natureza (reclassificação vs transferência).
3. Associação BENFEITORIAS × CONTA BENFEITORIAS mantida como hipótese, não confirmada.
4. Saldos da planilha-resumo não lidos (fórmulas sem cache).

---

## 2. Limites de autorização (respeitados)

- ✅ Somente leitura dos JSON da E5.2B e dos documentos originais.
- ✅ Scripts locais de análise criados (`auditar_pacote_2025_05.py`).
- ✅ Testes automatizados criados (`test_auditoria_e5_2c.py`).
- ✅ Relatório gerado; diário e relatório arquitetural atualizados.
- ❌ Nenhuma escrita no Supabase local ou remoto.
- ❌ Nenhuma carga em staging; nenhuma chamada a `fn_aprovar_staging`.
- ❌ Nenhum SQL de escrita, migration, alteração de dados financeiros.
- ❌ `processar.py` / `promocao.py` **não executados**.
- ❌ Nenhum commit, push ou deploy.
- ✅ 44 itens preexistentes preservados; working tree passou de 121 para 123 entradas.

---

## 3. Auditoria dos 575 lançamentos (seção 3)

| Verificação | Resultado |
|-------------|-----------|
| Total de lançamentos | 575 |
| Campos obrigatórios ausentes | **0** |
| Valores inválidos (≤ 0 ou NaN) | **0** |
| Datas fora da competência 2025-05 | **0** |
| Identificadores do Supabase presentes | **0** (nenhum ID inventado) |
| Débitos totais | R$ 97.651,34 |
| Créditos totais | R$ 101.952,90 |
| Códigos distintos | 50 |

**Distribuição por tipo:** 533 créditos / 42 débitos.

**Distribuição por status:** 510 PROVAVEL / 65 CONFIRMADO.

**Distribuição por fundo (inferido via reconhecimento):**

| Fundo | Lançamentos |
|-------|------------:|
| CC (Conta Condomínio) | 371 |
| PA (Porta Automática) | 66 |
| BENF (Benfeitorias) | 66 |
| FR (Fundo de Reserva) | 67 |
| PINT (Manutenção de Pintura) | 4 |
| SAL (Salão de Festas) | 1 |

**Top 15 códigos por ocorrência:** disponível em `dados_trabalho/json/2025-05/auditoria_e5_2c.json` (campo `lancamentos.top_15_codigos`).

**Conclusão:** todos os 575 lançamentos possuem identificador (linha de origem), data, código, descrição, histórico, valor, tipo de movimentação, status, confiança, origem e rastreabilidade (hash + linha + texto + ocorrência). Nenhum campo obrigatório faltante, nenhum valor ou data inválidos.

---

## 4. Auditoria dos 510 registros PROVAVEL (seção 4)

| Item | Resultado |
|------|-----------:|
| Total PROVAVEL | 510 |
| Regra: código exato com status `sugerida` no seed | 429 |
| Regra: prefixo do código (heurística) | 81 |
| Fundos inferidos | CC, PA, BENF, FR, PINT, SAL |
| Rubricas sugeridas | Presentes nos regimentos (conforme seed) |
| Casos que poderiam ser CONFIRMADO | **0** |
| Casos que devem continuar PROVAVEL | **33 códigos** (todos `sugerida` no seed ou não cadastrados) |

**Evidências utilizadas nas sugestões:**
- Código cadastrado em `contas_origem` com status `sugerida` → fundo/rubrica do seed, mas **nunca promovido a CONFIRMADO** (exige decisão humana).
- Prefixo do código → fundo (heurística de fallback, com alerta explícito no registro).

**Conflitos:** nenhum conflito de classificação detectado entre registros do mesmo código.

**Conclusão:** nenhuma classificação foi promovida automaticamente nesta auditoria. Os 510 registros PROVAVEL estão identificados e prontos para revisão humana (item de pendência).

---

## 5. Auditoria dos 586 registros consolidados (seção 5)

A diferença entre 575 e 586 é de **11 registros**, integralmente explicados:

| Origem | Registros | Natureza |
|--------|----------:|----------|
| Extrato | 575 | Lançamentos (corpo do extrato) |
| Balancete | 4 | Linhas do RESUMO FINANCEIRO por fundo (**não são lançamentos**) |
| Caixa local | 1 | Registro resumo (saldo anterior/débito/crédito/saldo final) |
| Planilha-resumo | 6 | Linhas do bloco 05/2025 (**não são lançamentos**) |
| **Total** | **586** | Soma das partes |

**Demonstração de não duplicação:** o total declarado no consolidado (586) é exatamente igual à soma das partes (575+4+1+6), e o pacote **não replica** os registros completos do extrato — ele contém contadores e evidências. O campo `consolidado_duplica_extrato=False` confirma. Nenhum lançamento do extrato foi duplicado.

Os 11 registros adicionais são: resumos de outros documentos (balancete, caixa local, planilha-resumo), não duplicações nem registros artificiais.

---

## 6. Duplicidades e transferências (seção 6)

### 6.1 Comparador local de tuplas

Implementado em `auditar_pacote_2025_05.py` com critério **(data, valor, histórico, código_conta, documento)**.

| Resultado | Valor |
|-----------|-------|
| Duplicados candidatos | **0** |
| Registros excluídos | **0** |

Nenhuma movimentação foi eliminada. O número de ocorrência (`numero_ocorrencia`) já preserva linhas idênticas sem exclusão.

### 6.2 Os 3 candidatos a transferência (E5.2B) — analisados

Todos os três têm **histórico exatamente idêntico nas duas pernas**, mesmo valor e mesma data — evidência mais forte que apenas valor+data:

| # | Data | Valor | Código crédito | Código débito | Fundos | Histórico idêntico nas duas pernas | Situação |
|---|------|-------|----------------|---------------|--------|-----------------------------------|----------|
| 1 | 2025-05-15 | 800,19 | 1002 | 1702 | CC / CC | `VALOR REF.ISENCAO UNID. 000162 - 05/2025` | Candidato forte — natureza "isenção" a confirmar |
| 2 | 2025-05-13 | 2.915,67 | 1041 | 2501 | CC / CC | `Fornecedor: NADO AZUL PISCINAS - Parcela 2/13` | Candidato forte — provável reclassificação CC↔BENF |
| 3 | 2025-05-27 | 2.915,67 | 1041 | 2501 | CC / CC | `Doc: 1415 - NADO AZUL PISCINAS - Parcela 1/13` | Candidato forte — provável reclassificação CC↔BENF |

**Evidências adicionais coletadas:**
- Caso 1: há 15 créditos de 800,19 de outras unidades (código 1002) na mesma data — o par real é o crédito 1002 com **o mesmo histórico de isenção** da unidade 162 e o débito 1702.
- Casos 2 e 3: conta 1041 (`TRANSF. REGUL. ENTRE CONTAS`) credita e conta 2501 (benfeitorias) debita, com o **mesmo histórico do fornecedor**; os totais do mês casam (1041 = 5.831,34; 2501 = 5.831,34). Há ainda um débito 1561 de 2.915,67 (parcela 3/13) que **não** forma par.

**Conclusão:** são candidatos fortes a reclassificação/transferência interna, mas **nenhum foi classificado como transferência confirmada** — a natureza exige confirmação humana com base na documentação de origem.

---

## 7. Divergência BENFEITORIAS (seção 7)

| Documento | Nome usado | Créditos | Débitos | Saldo final |
|-----------|-----------|---------:|--------:|------------:|
| Balancete | `CONTA BENFEITORIAS` | 3.437,58 | 5.831,34 | -1.627,98 |
| Planilha-resumo | `BENFEITORIAS` | 3.437,58 | — (fórmula) | — (fórmula) |
| Extrato (prefixo 2) | códigos 2001, 2002, 2005, 2501, 2998, 2999 | 3.437,58 | 5.831,34 | — |

**Investigação:**
- Os créditos são **idênticos** (3.437,58) nos três documentos.
- Os débitos do balancete (5.831,34) casam exatamente com os débitos do extrato no prefixo 2 (5.831,34) — que, por sua vez, correspondem aos dois pares 1041↔2501 analisados acima.
- A regra de prefixo do seed mapeia `2` → BENF, reforçando a correspondência.

**Conclusão:** a coincidência de valores é consistente com a hipótese de que `CONTA BENFEITORIAS` (balancete) e `BENFEITORIAS` (planilha-resumo) designam o mesmo fundo. **Não foi criada associação definitiva apenas pela coincidência de valores** — registrada como hipótese documental pendente de confirmação humana (campo `associacao_definitiva_criada=False`).

---

## 8. Conciliação financeira revalidada (seção 8)

| Verificação | Valor extraído | Referência E5.1 | Diferença | Resultado |
|-------------|---------------:|----------------:|----------:|-----------|
| Saldo final bancário | 61.171,90 | 61.171,90 | 0,00 | OK |
| Caixa local – débito | 773,18 | 773,18 | 0,00 | OK |
| Caixa local – crédito | 773,18 | 773,18 | 0,00 | OK |
| Caixa local – saldo final | 0,00 | 0,00 | 0,00 | OK |

**Por fundo (créditos balancete × planilha-resumo):** 3 fundos comparáveis (CONTA CONDOMINIO, FUNDO DE RESERVA, SALÃO DE FESTAS), todos com diferença 0,00. BENFEITORIAS não comparável por divergência de nome (vide seção 7). **Divergências numéricas: nenhuma.**

- Extrato fecha contra o próprio RESUMO: **Sim**
- Equação do caixa local fecha: **Sim**
- Saldo inicial do extrato: 56.870,34; saldo final: 61.171,90; saldo final do balancete: 61.171,90

**Nenhuma conciliação foi forçada.** Todas as diferenças (apenas nomenclatura) foram documentadas.

---

## 9. Testes e integridade (seção 9)

| Verificação | Resultado |
|-------------|-----------|
| Hashes dos 4 documentos originais | Intactos (comparados com E5.2B) |
| Hashes dos 6 JSON gerados | Registrados em `auditoria_e5_2c.json` |
| Integridade das referências de origem | 100% dos registros com hash + linha + texto |
| Consistencia individual × consolidado | 575 + 4 + 1 + 6 = 586 ✓ |
| Reprodutibilidade | Hash do consolidado estável entre execuções (E5.2B) |
| Registros artificiais | 0 |

**Testes automatizados:** `32 passed in 1.65s` (25 da E5.2A/E5.2B + 7 novos da E5.2C).

---

## 10. Arquivos gerados

- `docs/RELATORIO_E5_2C_AUDITORIA_PACOTE_2025_05.md` — este relatório
- `scripts/importador/auditar_pacote_2025_05.py` — script de auditoria (somente leitura)
- `scripts/importador/tests/test_auditoria_e5_2c.py` — 7 testes de auditoria
- `dados_trabalho/json/2025-05/auditoria_e5_2c.json` — evidências completas (ignorado pelo Git)
- `docs/DIARIO_DE_BORDO.md` e `docs/RELATORIO_AUDITORIA_REORIENTACAO_ARQUITETURAL.md` — atualizados

---

## 11. Conclusões e recomendações

**Conclusão geral:** o pacote financeiro 2025-05 é íntegro, rastreável e conciliado. Não há duplicidades, registros artificiais, valores inválidos ou diferenças financeiras não explicadas. Os 11 registros adicionais do consolidado são resumos legítimos de outros documentos.

**Recomendações antes de qualquer carga (E5.2D):**
1. Submeter os 510 registros PROVAVEL (33 códigos) à revisão humana para classificação.
2. Confirmar a natureza dos 3 candidatos a transferência (isenção e reclassificações CC↔BENF).
3. Confirmar a associação `CONTA BENFEITORIAS` ↔ `BENFEITORIAS` com evidência documental.
4. Obter extrato da planilha-resumo com valores calculados (ou derivar saldos das competências anteriores) se os saldos forem necessários.
5. Carregar as referências reais (contas_origem, rubricas, aliases) via SELECT somente-leitura para aumentar a precisão do reconhecimento.

**Não iniciar E5.2D sem autorização. Não carregar dados em staging. Não conectar ao Supabase para escrita.**

---

*Fim do relatório. Aguardando autorização.*
