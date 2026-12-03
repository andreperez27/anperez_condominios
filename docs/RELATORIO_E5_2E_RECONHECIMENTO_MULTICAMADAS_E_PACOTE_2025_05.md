# RELATORIO TECNICO — E5.2E: RECONHECIMENTO INTELIGENTE MULTICAMADAS E PREPARAÇÃO DO PACOTE DE CARGA — 2025-05

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.2E — Reconhecimento inteligente multicamadas e preparação do pacote de carga  
**Data:** 23/11/2026  
**Modo:** implementação local, sem conexão de escrita com Supabase.  
**Classificacao:** APROVADA  

---

## 1. Classificação final: APROVADA

O reconhecimento multicamadas foi implementado e testado (48 testes aprovados). As duas confianças foram separadas, os conflitos foram identificados e preservados, as 37 decisões humanas continuam pendentes e o pacote derivado de carga foi gerado de forma rastreável e idempotente. Nenhuma escrita em banco foi realizada.

---

## 2. Resultado da auditoria inicial (ETAPA ZERO)

| Item | Valor |
|------|-------|
| Diretório canônico | `G:\Anperez_Condominios` |
| Branch / HEAD | `main` / `dbb4343` |
| Remote origin | `https://github.com/andreperez27/Anperez_condominios.git` |
| Entradas no Git (antes) | 126 |
| Relatórios E5.2A/B/C/D | 4/4 presentes |
| Módulos do importador | 24 arquivos `.py` |
| JSON originais do piloto | 7 arquivos presentes |
| Proposta de decisões E5.2D | 37 registros, todos `AGUARDANDO DECISAO` / `NAO INFORMADO` |
| Testes existentes | 32 aprovados |

**Divergências registradas antes de implementar:**
1. Diagnóstico B.2E × seed para códigos 1050/1561/1562/1564/1592 (já registrada na E5.2D).
2. Os JSON originais do piloto contêm classificações `PROVAVEL` baseadas no motor antigo (E5.2A); o novo reconhecimento multicamadas é **derivado** e não altera esses originais.

Nenhuma alteração foi feita para "corrigir" divergências — apenas documentadas.

---

## 3. Arquitetura implementada

O reconhecimento multicamadas **reutiliza** os componentes existentes (`reconhecimento.py`, `carregar_referencias.py`, `estrutura_json.py`). Não foi criada arquitetura paralela.

### Módulos novos

| Módulo | Finalidade |
|--------|------------|
| `scripts/importador/reconhecimento_multicamadas.py` | 5 camadas de evidência + duas confianças separadas (somente leitura) |
| `scripts/importador/gerar_pacote_carga_e5_2e.py` | Gera pacote derivado de carga sem modificar os JSON originais |
| `scripts/importador/tests/test_reconhecimento_multicamadas.py` | 12 cenários funcionais + 3 testes de integridade |

### Fluxo das 5 camadas

| Camada | Evidência | Comportamento |
|--------|-----------|---------------|
| 1 | Código exato | Consulta `contas_origem`; status `sugerida` **não** gera confiança plena; detecta divergência seed×B.2E |
| 2 | Descrição da conta | Apenas **alias exato**; múltiplos aliases com contextos distintos → conflito/ambiguidade. Sem equivalência por semelhança textual |
| 3 | Histórico | Fornecedor, parcelas, documento, unidade — gera evidência de natureza, **não determina fundo sozinho** |
| 4 | Contexto | Direção (débito/crédito), valor, fundo e **regra de prefixo corrigida** (distingue 1xxx/4 dígitos de 10xxx/5 dígitos) |
| 5 | Resultado | RECONHECIDO / INFERIDO / AMBÍGUO / DESCONHECIDO |

---

## 4. Regras de reconhecimento e separação das confianças

### A. Confiabilidade do código (indicador independente)

| Nível | Critério |
|-------|----------|
| `VALIDADO_SEM_CONFLITO` | Código cadastrado com status `confirmada` e sem divergência entre fontes |
| `SUGERIDO` | Código cadastrado com status `sugerida` |
| `PREFIXO` | Código não cadastrado; fundo inferido por prefixo |
| `DIVERGENTE` | Código com divergência seed × B.2E |
| `DESCONHECIDO` | Sem mapeamento e sem prefixo identificável |

### B. Confiabilidade da classificacao (indicador independente)

| Nível | Critério |
|-------|----------|
| `FUNDAMENTADA` | Evidências convergentes de ≥2 camadas, com código ou alias |
| `PARCIAL` | Evidência de uma única camada |
| `CONFLITANTE` | Evidências conflitantes registradas |
| `AUSENTE` | Nenhuma evidência disponível |

**Pontuação:** o sistema NÃO usa escores numéricos de "precisão". As confianças são **categorias auditáveis** com explicação textual em cada registro (`explicacao`), identificando quais evidências contribuíram e quais conflitos penalizaram. Nenhum percentual heurístico foi apresentado como probabilidade estatística.

**Separação demonstrada:** no cenário de teste, um código `VALIDADO_SEM_CONFLITO` com descrição incompatível gerou conflito e resultado `AMBIGUO` — a confiança do código não sobrescreve a confiança da classificação.

### C. Resultado final (CAMADA 5)

- **Nunca** promove INFERIDO/AMBÍGUO/DESCONHECIDO a RECONHECIDO automaticamente.
- RECONHECIDO exige código validado **e** classificação fundamentada, sem conflitos.

---

## 5. Tratamento de conflitos

O caso de teste obrigatório (divergência seed × B.2E para 1050, 1561, 1562, 1564, 1592) foi implementado e testado:

- Todos os 5 códigos retornam `confiabilidade_codigo=DIVERGENTE` e situação `AMBIGUO`.
- A divergência **não foi resolvida por decisão automática** — permanece registrada em `conflitos` com a origem de cada sugestão.

Outros conflitos detectados no piloto:
| Tipo | Quantidade de registros | Origem |
|------|------------------------:|--------|
| Divergência seed × B.2E | 73 | códigos 1050/1561/1562/1564/1592 |
| CONSUMO DE AGUA com 2 aliases | 67 | rubricas AGUA (receita) e DESPESA_AGUA (despesa) |
| CONSUMO DE GAS com 2 aliases | 66 | rubricas GAS e DESPESA_GAS |
| CAIXA LOCAL com 2 aliases | 3 | aliases duplicados no seed |

Todos foram preservados como `AMBIGUO`, sem escolha silenciosa.

---

## 6. Aprendizado com correções humanas (projeto, não implementado)

Foi projetada (não implementada) uma estrutura onde uma decisão humana validada poderá originar: alias, regra por histórico, regra contextual, associação código↔rubrica, associação código↔fundo ou regra específica para fornecedor/documento.

Cada regra futura deverá conter: identificador, origem, critério de aplicação, evidência, responsável pela validação, data de validação, abrangência, situação, histórico de alterações e possibilidade de reversão.

**Garantias do projeto:**
- Regras humanas são **diferentes** de sugestões automáticas.
- Uma sugestão do sistema **não** vira regra validada sem confirmação humana.
- **Nenhum** aprendizado autônomo ou alteração automática de regras foi implementado nesta fase.
- O histórico dos documentos e lançamentos originais é preservado (o pacote derivado é novo; os originais não são modificados).

Os 37 registros da proposta E5.2D permanecem `AGUARDANDO DECISAO` — nenhuma recomendação foi transformada em regra validada.

---

## 7. Testes executados (seção 8)

```
48 passed in 1.11s
```

**12 cenários funcionais (seção 8):**

| # | Cenário | Resultado |
|---|---------|-----------|
| 1 | Código confiável + descrição compatível | RECONHECIDO (código válido em cenário de teste) |
| 2 | Código com status sugerido | Nunca RECONHECIDO |
| 3 | Código desconhecido + descrição reconhecível | INFERIDO (alias exato) |
| 4 | Código desconhecido + histórico reconhecível | Evidência gerada; fundo não determinado só por histórico |
| 5 | Código com conflito seed × B.2E | AMBIGUO, não resolvido |
| 6 | Histórico sugere, mas não comprova | Evidência de natureza apenas |
| 7 | Fornecedor em mais de uma rubrica | AGUA × DESPESA_AGUA preservados |
| 8 | Evidências insuficientes | DESCONHECIDO |
| 9 | Evidências contraditórias | AMBIGUO com conflito |
| 10 | Correção humana não aprovada | Continua AMBIGUO; 37 decisões pendentes |
| 11 | Correção aprovada em teste | RECONHECIDO (escopo isolado, fixture não alterado) |
| 12 | Regra validada reversível | Reversão demonstrada sem perda do original |

**Testes de integridade (3):** pacote com 575 lançamentos; hashes dos originais preservados; IDs locais estáveis e não-Supabase; nenhum ID inventado.

**Testes anteriores (32 da E5.2A-D):** mantidos e aprovados.

**Separação de responsabilidades dos testes:**
- **Funcionais:** cenários 1-12 (regras e output do reconhecedor).
- **Integridade:** pacote/IDs/hashes/originais.
- **Avaliação da qualidade do reconhecimento:** os contadores RECONHECIDO/INFERIDO/AMBÍGUO do piloto são apresentados como **diagnóstico descritivo**, não como prova independente de precisão do classificador (os próprios dados do piloto foram usados para construir o reconhecedor).

---

## 8. Pacote derivado de carga (seção 9)

Gerado em `dados_trabalho/json/2025-05/pacote_carga/` (ignorado pelo Git):

| Arquivo | Conteúdo |
|---------|----------|
| `pacote_carga_2025-05.json` | 575 itens derivados, rastreáveis, com classificação original preservada |
| `resumo_elegibilidade_2025-05.json` | Contadores, situações e política de elegibilidade |

Cada item contém: `id_local` estável (ex.: `2025-05-L4-1001-1`), documento de origem, hash, linha, código/descrição/histórico/data/valor/natureza originais, fundo e rubrica sugeridos, **confiabilidade do código**, **confiabilidade da classificação**, situação, evidências, regras aplicadas, conflitos, necessidade de revisão e pendência de decisão humana.

**Nenhum ID do Supabase foi inventado** (ids locais usam apenas competência + linha + código + ocorrência).

### Distribuição por situação (mutuamente exclusivas — sem dupla contagem)

| Situação | Quantidade | Valor total (R$) |
|----------|-----------:|-----------------:|
| RECONHECIDO | 0 | 0,00 |
| INFERIDO | 366 | 138.679,87 |
| AMBÍGUO | 209 | 60.924,37 |
| DESCONHECIDO | 0 | 0,00 |
| **Total** | **575** | **199.604,24** |

A soma dos débitos e créditos originais permanece **97.651,34 / 101.952,90** — os valores do pacote derivado são os mesmos do extrato, sem alteração.

### Elegibilidade para carga futura

| Critério | Resultado |
|----------|-----------|
| Total elegível | **0** |
| Total não elegível | **575** |
| Motivo: necessita revisão humana | 575 |
| Motivo: situação de reconhecimento não segura | 209 |

**Política explícita:** nenhum registro é elegível automaticamente. Como nenhum código do seed tem status `confirmada`, nenhum lançamento atinge RECONHECIDO; todos exigem decisão humana antes de qualquer carga futura. Registros com mais de uma pendência são contados uma única vez na situação principal; as pendências adicionais ficam em `conflitos` e `motivos_nao_elegivel`.

Nenhum dado foi enviado ao banco nesta fase.

---

## 9. Conciliação e integridade revalidadas (seção 10)

| Verificação | Resultado |
|-------------|-----------|
| 575 lançamentos originais | Preservados (hash do JSON original inalterado) |
| 586 registros do consolidado | Preservados (hash `d8eab905c0d9a4fa` inalterado) |
| Hashes dos 4 documentos originais | Intactos (`06fe023f32da`, `ed4e765918db`, `29c01dcc8162`, `eb4dce537b80`) |
| Rastreabilidade individual | 100% (hash + linha + texto em todos os itens) |
| Débitos | R$ 97.651,34 (confere) |
| Créditos | R$ 101.952,90 (confere) |
| Saldo inicial bancário | R$ 56.870,34 (confere) |
| Saldo final bancário | R$ 61.171,90 (confere) |
| Caixa local | 773,18 / 773,18 / 0,00 (confere) |
| Conciliação por fundo | 3 fundos comparáveis, todos sem diferença |

Nenhum dado foi alterado para forçar conciliação.

---

## 10. Arquivos criados e modificados

**Criados:**
- `scripts/importador/reconhecimento_multicamadas.py`
- `scripts/importador/gerar_pacote_carga_e5_2e.py`
- `scripts/importador/tests/test_reconhecimento_multicamadas.py`
- `dados_trabalho/json/2025-05/pacote_carga/pacote_carga_2025-05.json` (fora do Git)
- `dados_trabalho/json/2025-05/pacote_carga/resumo_elegibilidade_2025-05.json` (fora do Git)
- `docs/RELATORIO_E5_2E_RECONHECIMENTO_MULTICAMADAS_E_PACOTE_2025_05.md`

**Modificados:** `docs/DIARIO_DE_BORDO.md`, `docs/RELATORIO_AUDITORIA_REORIENTACAO_ARQUITETURAL.md`

**Não modificados:** JSON originais do piloto, proposta de decisões E5.2D, documentos originais, módulos existentes do importador.

---

## 11. Estado completo do Git

| Momento | Entradas |
|---------|----------|
| Antes da E5.2E | 126 |
| Depois da E5.2E | 129 (+3 novas entradas: 2 módulos e 1 relatório; o 4º arquivo entrou em `scripts/importador/tests/`, já existente como entrada única) |

Todas as alterações preexistentes (incluindo os 44 itens originais) foram preservadas. Nenhum commit, push ou deploy.

---

## 12. Confirmação expressa de nenhuma escrita em banco

Confirmo que nesta E5.2E:
- ❌ Nenhuma escrita no Supabase local ou remoto.
- ❌ Nenhum registro inserido em staging.
- ❌ `fn_aprovar_staging` não foi chamada.
- ❌ `processar.py` / `promocao.py` não foram executados.
- ❌ Nenhuma migration criada ou aplicada; nenhum SQL de escrita.
- ❌ Nenhum documento original, JSON original ou classificação original modificado.
- ❌ Nenhuma decisão humana inventada; 37 decisões continuam pendentes.
- ❌ Nenhuma transferência confirmada; nenhuma associação BENFEITORIAS definitiva criada.
- ❌ Nenhum commit, push ou deploy.

---

## 13. Encerramento

**Classificação: APROVADA.**

O reconhecimento multicamadas está implementado e testado, com duas confianças separadas, conflitos preservados e um pacote derivado rastreável. Nenhum lançamento é elegível para carga sem revisão humana anterior.

**PARE AO FINAL DA E5.2E.** Não iniciei E5.3. Não conectei para escrita ao Supabase. Não executei carga piloto. Aguardando avaliação e autorização expressa.
