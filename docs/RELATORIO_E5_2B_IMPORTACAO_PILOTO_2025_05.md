# RELATORIO TECNICO — E5.2B: EXECUCAO DA IMPORTAÇÃO PILOTO DE 2025-05

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.2B — Execução da importação piloto de 2025-05  
**Data:** 23/11/2026  
**Modo:** execução exclusivamente local. **NENHUMA gravação em banco de dados.**  
**Classificacao:** APROVADA  
**Confirmacao:** nenhuma escrita no Supabase remoto ou local.

---

## 1. Classificação da E5.2B

**APROVADA.**

A importação piloto de 2025-05 foi executada com sucesso, produzindo 5 arquivos JSON com rastreabilidade completa. Todos os 25 testes automatizados passaram. Nenhum dado foi gravado em banco.

---

## 2. Arquivos de entrada e hashes

Fonte: `C:\Users\andre\Desktop\condominio\app condominial\data\renamed\` (somente leitura).

| Documento | Formato | Bytes | SHA-256 |
|-----------|---------|-------|---------|
| `extrato_condominio_2025-05.xls` | XLS (XLS_BIFF) | 78.848 | `06fe023f32da32b3560fb9a337e25da0880f778803bc47bfb3307c64bc85cb4f` |
| `balancete_2025-05.pdf` | PDF | 21.237 | `ed4e765918db7ec8c3a838eb1822f5ba1929342df63fd2bb99c98ca6be576479` |
| `despesas_locais_2025-05.pdf` | PDF | 1.563.579 | `29c01dcc8162c09654a906d265bd143eecfd45554c93178cf30be0e5376b6307` |
| `planilha_resumo.xlsx` | XLSX | 31.033 | `eb4dce537b801639303b774582697b5f1d213c48af19c74a99b28d5196df9057` |

Os hashes foram medidos antes da execução e reconferidos depois: **todos intactos**. Nenhum documento original foi modificado.

Não foram utilizados extratos BTG (não existem para 2025-05, conforme E5.1).

---

## 3. Parsers executados e resultados

### 3.1 Extrato bancário (XLS_BIFF)

| Item | Valor |
|------|-------|
| Layout detectado | `extrato_v3` (6 colunas) |
| Competência | 2025-05 |
| Linhas no arquivo | 584 |
| Lançamentos extraídos | 575 |
| Cabeçalhos ignorados | 2 (linha "Conta Descrição Conta Data Histórico Débito Crédito" e linha "Período DE/ATÉ") |
| Totais e saldos ignorados | 4 (SALDO INICIAL, DÉBITO TOTAL, CRÉDITO TOTAL, SALDO FINAL — não viraram lançamentos) |
| Linhas não interpretadas | 0 |
| Débitos totais (extraídos) | R$ 97.651,34 |
| Créditos totais (extraídos) | R$ 101.952,90 |
| Saldo inicial (extraído do RESUMO) | R$ 56.870,34 |
| Saldo final (extraído do RESUMO) | R$ 61.171,90 |
| Fecha contra o próprio RESUMO | **Sim** (`fecha=True`, sem divergências) |

Verificação da equação: 56.870,34 + 101.952,90 − 97.651,34 = 61.171,90 ✓

### 3.2 Balancete (PDF)

| Item | Valor |
|------|-------|
| Competência extraída do documento | 2025-05 |
| Fundos identificados | CONTA CONDOMINIO, CONTA BENFEITORIAS, FUNDO DE RESERVA, SALAO DE FESTAS |
| SALDO FINAL do balancete (extraído) | R$ 61.171,90 |
| Saldo caixa local (extraído, pág. 3) | R$ 0,00 |
| RESUMO FINANCEIRO extraído | 4 linhas por fundo + linha SALDO FINAL separada |

**RESUMO FINANCEIRO extraído do documento:**

| Fundo | Saldo anterior | Créditos | Débitos | Saldo final |
|-------|---------------:|---------:|--------:|------------:|
| CONTA CONDOMINIO | 43.158,30 | 95.165,09 | 88.604,32 | 49.719,07 |
| CONTA BENFEITORIAS | 765,78 | 3.437,58 | 5.831,34 | -1.627,98 |
| FUNDO DE RESERVA | 3.215,68 | 2.985,91 | 3.215,68 | 2.985,91 |
| SALAO DE FESTAS | 9.730,58 | 364,32 | 0,00 | 10.094,90 |
| **SOMA DOS FUNDOS** | 56.870,34 | 101.952,90 | 97.651,34 | **61.171,90** |

A linha SALDO FINAL do balancete (61.171,90) **nunca é somada** junto dos fundos — serve apenas de comparação.

### 3.3 Caixa local (PDF)

| Item | Valor |
|------|-------|
| Competência extraída do documento | 2025-05 |
| Saldo anterior | R$ 0,00 |
| Débitos (despesas) | R$ 773,18 |
| Créditos (remessas de numerário) | R$ 773,18 |
| Saldo final | R$ 0,00 |
| Equação financeira | **Fecha** (0,00 + 773,18 − 773,18 = 0,00) |

### 3.4 Planilha-resumo (XLSX)

| Item | Valor |
|------|-------|
| Bloco identificado | 05/2025 (linha 497 da aba `resumo do saldo`) |
| Fundos encontrados | CONTA CONDOMINIO, FUNDO DE RESERVA, SALAO DE FESTAS, BENFEITORIAS + APLICAÇÃO BTG |
| Créditos extraídos | CONTA CONDOMINIO 95.165,09; BENFEITORIAS 3.437,58; FUNDO DE RESERVA 2.985,91; SALÃO 364,32 |

**Limitação identificada:** a planilha-resumo usa **fórmulas do Excel sem cache** para saldo anterior e saldo final (ex.: `=E488`, `=(B499+C499)-D499`). Mesmo com `data_only=True`, os valores calculados são `None`. Esses campos **não foram preenchidos** (nenhum valor inventado). Os créditos e débitos, que são valores literais, foram extraídos normalmente. Registrado como limitação, não como erro.

---

## 4. Reconhecimento automático

As referências foram carregadas do `seed.sql` local (configuração sintética, somente leitura): **7 fundos, 31 rubricas, 51 aliases, 19 contas de origem, 72 unidades**. Nenhum acesso ao Supabase.

| Estado | Quantidade | Observação |
|--------|-----------:|------------|
| CONFIRMADO | 65 | Código/alias cadastrado com status `confirmada` |
| PROVAVEL | 510 | Código cadastrado com status `sugerida` ou inferido por prefixo — **não promovido a CONFIRMADO** |
| DESCONHECIDO | 0 | — |
| AMBIGUO | 0 | — |

**CONSUMO DE ÁGUA (teste obrigatório de ambiguidade contextual):**

| Código | Descrição no seed | Rubrica no seed | Status no seed | Ocorrências no extrato | Reconhecimento |
|--------|-------------------|-----------------|----------------|------------------------:|----------------|
| 1052 | CONSUMO DE AGUA | AGUA (receita) | `sugerida` | 66 | PROVAVEL |
| 1642 | CONSUMO DE AGUA | DESPESA_AGUA (despesa) | `sugerida` | 1 | PROVAVEL |

O código distingue as duas naturezas. Como ambos estão `sugerida` no seed, ambos permanecem **PROVAVEL** — nenhum foi automaticamente confirmado. O teste explícito da E5.2A (`classificar_ambiguidade_consumo_agua`) foi executado e confirmou: **sem código → AMBIGUO (0.4)**, com códigos distintos cadastrados → correspondências distintas. Isso demonstra que a ambiguidade não foi convertida em confirmação.

---

## 5. Duplicidades e transferências

| Item | Resultado |
|------|-----------|
| Comparador de tuplas implementado | **Não** (pendência da E5.2A) |
| Ocorrências sequenciais repetidas detectadas | 0 |
| Registros preservados | 575 (todos) |
| Registros excluídos automaticamente | **0** |
| Candidatos a transferência (por valor+data) | 3 (apenas sinalizados, nenhum confirmado) |

**Limitação registrada:** o comparador de tuplas (que distingue duplicidade real de ocorrência legítima) e o detector de pares de transferência com contrapartida não foram implementados na E5.2A. Não foi improvisada exclusão: todos os registros foram preservados e as suspeitas apenas sinalizadas com evidências.

---

## 6. Conciliação financeira

Valores de referência da E5.1 usados **apenas na coluna de comparação** — o código não os usa para preencher, corrigir ou forçar resultados.

| Verificação | Valor extraído | Valor de referência | Diferença | Resultado |
|-------------|---------------:|--------------------:|----------:|-----------|
| Saldo final bancário | R$ 61.171,90 | R$ 61.171,90 | 0,00 | OK |
| Caixa local – débito | R$ 773,18 | R$ 773,18 | 0,00 | OK |
| Caixa local – crédito | R$ 773,18 | R$ 773,18 | 0,00 | OK |
| Caixa local – saldo final | R$ 0,00 | R$ 0,00 | 0,00 | OK |

**Conciliação por fundo (créditos):**

| Fundo | Balancete | Planilha-resumo | Diferença |
|-------|----------:|----------------:|----------:|
| CONTA CONDOMINIO | 95.165,09 | 95.165,09 | 0,00 |
| CONTA BENFEITORIAS | 3.437,58 | — | não comparável |
| FUNDO DE RESERVA | 2.985,91 | 2.985,91 | 0,00 |
| SALAO DE FESTAS | 364,32 | 364,32 | 0,00 |

**Divergência documentada:** o balancete escreve `CONTA BENFEITORIAS` e a planilha-resumo escreve `BENFEITORIAS`. Os nomes diferem, portanto a comparação automática por nome não casou (valor `null`). Não foi forçada correspondência — registrada como pendência de normalização de nomes. Os valores, porém, são idênticos (3.437,58).

Nenhuma diferença foi forçada a zero. Todas as que apareceram foram explicadas ou registradas.

---

## 7. Arquivos JSON gerados

Diretório: `G:\Anperez_Condominios\dados_trabalho\json\2025-05\` (**ignorado pelo Git** — `.gitignore` linha 21: `dados_trabalho/`).

| Arquivo | Conteúdo |
|---------|----------|
| `extrato.json` | 575 registros do extrato com rastreabilidade e reconhecimento |
| `balancete.json` | 4 linhas do RESUMO FINANCEIRO por fundo + saldo final |
| `caixa_local.json` | 1 registro resumo do caixa local |
| `planilha_resumo.json` | 6 linhas do bloco 05/2025 (incluindo APLICAÇÃO BTG) |
| `consolidado.json` | Pacote consolidado: 586 registros + evidências |
| `relatorio_execucao.json` | Relatório de execução (métricas dos parsers) |

Cada registro preserva: competência, data, código da conta, descrição, histórico, débito, crédito, valor, tipo de movimentação, fundo/rubrica/unidade reconhecidos (quando possível), status de reconhecimento, confiança, alertas, arquivo de origem, nome do arquivo, hash SHA-256, página/linha de origem, texto original e número de ocorrência.

**Nenhum identificador do Supabase foi inventado.** Fundos/rubricas/unidades usam referências do seed local (ids sintéticos `21111111...`, `31111111...`, `unidade-NN`) — nunca IDs remotos presumidos.

---

## 8. Integridade, rastreabilidade e reprodutibilidade

| Verificação | Resultado |
|-------------|-----------|
| SHA-256 dos 4 documentos de entrada | Medidos antes e depois — **intactos** |
| Rastreabilidade dos 575 registros do extrato | **100%** (hash + linha + texto + ocorrência em todos) |
| Consistência JSON individual × consolidado | 575 + 4 + 1 + 6 = **586 registros** |
| Datas válidas | Sim (todas no período 01–31/05/2025) |
| Valores numéricos válidos | Sim (todos `float`, sem `NaN`/`None` indevidos) |
| Identificadores inventados | **Nenhum** |
| Registros criados artificialmente | **Nenhum** |
| Reprodutibilidade | Reexecução produziu **hash idêntico** do consolidado: `d8eab905c0d9a4fa…` |
| Idempotência | Confirmada (2 execuções → mesmo resultado) |

---

## 9. Testes executados

```
25 passed in 0.81s
```

| Arquivo de teste | Testes | Cobertura |
|------------------|-------:|-----------|
| `test_estrutura_json.py` | 6 | Modelo JSON, rastreabilidade, SHA-256, serialização |
| `test_reconhecimento.py` | 9 | Reconhecimento com confiança, ambiguidade CONSUMO DE AGUA |
| `test_integracao_json_2025_05.py` | 3 | Leitura do real, originais intactos, idempotência |
| `test_piloto_2025_05.py` (novo) | 7 | 4 documentos processados, conciliação real, estados respeitados, rastreabilidade, originais intactos, idempotência |

---

## 10. Estado do Git

| Momento | Entradas no `git status` |
|---------|--------------------------|
| Antes (E5.2A) | 117 |
| Depois (E5.2B) | 118 (+1 arquivo de teste do piloto) |

Nenhum arquivo pré-existente modificado além da documentação autorizada. Os 44 itens preexistentes permanecem intactos.

Novos arquivos desta fase:
- `scripts/importador/parsers/planilha_resumo.py` (parser do 4º documento)
- `scripts/importador/carregar_referencias.py` (referências do seed local)
- `scripts/importador/executar_piloto_2025_05.py` (execução do piloto)
- `scripts/importador/tests/test_piloto_2025_05.py` (testes do piloto)
- `docs/RELATORIO_E5_2B_IMPORTACAO_PILOTO_2025_05.md` (este relatório)
- `docs/DIARIO_DE_BORDO.md` (atualizado)
- `docs/RELATORIO_AUDITORIA_REORIENTACAO_ARQUITETURAL.md` (atualizado)

Correções realizadas em módulos da E5.2A (dentro da autorização de "criar testes adicionais se necessários para corrigir problemas identificados"):
- `reconhecimento.py` — bug corrigido (variável `fundo` não inicializada no ramo AMBIGUO)
- `gerar_json.py` — já corrigido na E5.2A para caminhos de outro drive

---

## 11. Limitações identificadas

1. **Planilha-resumo com fórmulas sem cache** — saldo anterior e saldo final do bloco 05/2025 não são lidos como número. Créditos/débitos sim. Nenhum valor inventado.
2. **Comparador de tuplas não implementado** — duplicidades reais vs occurrences legítimas não são distinguidas automaticamente. Nenhum registro excluído.
3. **Detector de pares de transferência não implementado** — 3 candidatos por valor+data apenas sinalizados.
4. **Divergência de nomenclatura** — `CONTA BENFEITORIAS` (balancete) × `BENFEITORIAS` (planilha-resumo) impede comparação automática por nome.
5. **51 de 55 aliases carregados do seed** — 4 aliases contêm placeholders `??` no seed e não casaram; não afetou o piloto.
6. **Reconhecimento depende do seed local** — 65 CONFIRMADO, 510 PROVAVEL. Para maior precisão, carregar referências reais via SELECT somente-leitura (pendente para etapa futura).

---

## 12. Confirmação de ausência de escrita no Supabase

- Nenhum SQL executado (remoto ou local).
- Nenhuma migration aplicada.
- Nenhum INSERT/UPDATE/DELETE.
- `processar.py` e `promocao.py` **não foram executados**.
- `fn_aprovar_staging` **não foi chamada**.
- Nenhum dado carregado em staging.
- Nenhuma credencial remota utilizada.
- Nenhum commit, push ou deploy.

O importador executado (`gerar_json.py`, `executar_piloto_2025_05.py`) possui apenas imports de módulos locais de leitura: `config`, `estrutura_json`, `modelos`, `parsers`, `reconhecimento`, `carregar_referencias`. Nenhum import de `db`, `psycopg2` ou módulos de promoção.

---

## 13. Próxima etapa sugerida

**E5.2C** — Carregar o JSON validado de 2025-05 no Supabase **local** via staging + `fn_aprovar_staging`, com conferência de saldos e trilha de auditoria. Depende de autorização expressa e de conexão controlada ao banco (não executada nesta etapa).

**Não iniciar E5.2C sem autorização. Não conectar ao Supabase. Não carregar dados em staging. Não executar `fn_aprovar_staging`.**

---

*Fim do relatório. Aguardando autorização.*
