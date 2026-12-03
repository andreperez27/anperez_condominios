# RELATÓRIO — E5.9 / P2.3: MOTOR DE CORRESPONDÊNCIA DOCUMENTAL

**Projeto:** ANPEREZ Condomínios
**Fase:** E5.9 / P2.3 — Implementação local autorizada
**Data:** 24/11/2026
**Classificação final:** CONCLUÍDA (aguardando avaliação)

---

## 1. Objetivo e escopo

Implementar, em TypeScript e no navegador, o motor determinístico que compara referências documentais extraídas dos históricos (P2.2) com documentos candidatos fornecidos em memória. O motor produz situação, candidatos, evidências, divergências, justificativa e necessidade de revisão humana.

**A correspondência não é vínculo.** O motor nunca confirma, rejeita ou persiste vínculo; a decisão permanece humana. Não houve banco, Storage, RPC, migration, SQL, tabela `referencia_documento` nem interface de revisão.

---

## 2. Auditoria inicial

| Item | Confirmado |
|------|-----------|
| Repositório | `G:\Anperez_Condominios` |
| Branch / HEAD | `main` / `dbb4343` |
| Entradas Git | 162 |
| P2.1/P2.2 | módulos, testes e correção NF-e × NFS-e presentes |
| Baseline | 286 aprovados / 7 falhas preexistentes / 293 total |

---

## 3. Arquitetura implementada

```
front/src/lib/reconhecimento/
├── tipos.ts          # + tipos de documento, contexto, evidência, análise e resultado
├── normalizar.ts     # inalterado nesta fase
├── extrair.ts        # inalterado nesta fase
├── padroes.ts        # inalterado nesta fase
├── estados.ts        # NOVO — 7 estados analíticos + derivação do estado final
├── corresponder.ts   # NOVO — motor de comparação (função pura)
├── reconhecer.ts     # NOVO — orquestrador histórico → extração → correspondência
└── index.ts          # API pública ampliada
```

### Separação de responsabilidades

| Conceito | Onde vive | Quem decide |
|---|---|---|
| A. Referência identificada no histórico | `ReferenciaExtraida` (P2.2) | motor de extração |
| B. Documento encontrado no conjunto | `DocumentoCandidato` (entrada em memória) | chamador |
| C. Correspondência provável | `AnaliseReferencia.estado` | motor P2.3 |
| D. Vínculo confirmado | **não existe nesta fase** | humano (fase futura) |

`vinculoConfirmado` é tipado como `false` em `AnaliseReferencia` e em `ResultadoCorrespondencia` — não há como o motor produzir `true`.

### Fluxo

```
histórico → extrairReferencias() → corresponderReferencias()
                                      ├─ deduplicação de candidatos
                                      ├─ avaliação por documento
                                      ├─ derivação do estado
                                      └─ justificativa + evidências
```

---

## 4. Entrada e saída

### Entrada

- `referencias`: saída da P2.2 (texto original, posições, tipo, número, série, exercício).
- `documentos`: `DocumentoCandidato[]` com `id`, `tipo`, `numero`, e opcionalmente `serie`, `exercicio`, `fornecedor`, `valor`, `dataEmissao` (ISO), `descricao`.
- `contexto`: `fornecedor`, `valor`, `dataLancamento` (ISO) e, no orquestrador, o histórico original.

`documentos === undefined` → apenas identifica a referência (`REFERENCIA_IDENTIFICADA`).
`documentos === []` → comparação executada contra conjunto vazio (`DOCUMENTO_NAO_ENCONTRADO`).

### Saída (`AnaliseReferencia`)

- `referencia` — objeto da P2.2 preservado integralmente;
- `estado` — situação final (inclui `AGUARDANDO_CONFIRMACAO_HUMANA`);
- `estadoAnalise` — classificação técnica (7 estados);
- `candidatos` — avaliação por documento, com evidências, divergências, campos ausentes e `documentosEquivalentes`;
- `evidencias` — evidências da própria referência;
- `divergencias` — divergências explícitas com `documentoId`;
- `indicativosIsolados` — coincidências de valor/fornecedor sem número compatível;
- `camposAusentes` — metadados não disponíveis;
- `justificativa` — texto legível para síndico/auditor;
- `exigeRevisaoHumana` e `vinculoConfirmado: false`.

---

## 5. Estados implementados

| Estado | Quando ocorre |
|---|---|
| `REFERENCIA_IDENTIFICADA` | referência extraída, sem conjunto de documentos fornecido |
| `DOCUMENTO_ENCONTRADO` | número + tipo compatíveis e ao menos uma segunda evidência independente (curta: fornecedor **e** valor) |
| `CORRESPONDENCIA_PROVAVEL` | número + tipo, mas falta segunda evidência ou há divergência; número apenas equivalente com fornecedor |
| `MULTIPLOS_CANDIDATOS` | 2+ documentos únicos com número e tipo compatíveis |
| `DOCUMENTO_NAO_ENCONTRADO` | nenhum documento com número compatível |
| `REFERENCIA_AMBIGUA` | referência genérica (`Doc:`) casando com 2+ tipos |
| `REFERENCIA_INVALIDA_INSUFICIENTE` | número com menos de 2 dígitos significativos |
| `AGUARDANDO_CONFIRMACAO_HUMANA` | estado **final** para provável, múltiplos e ambígua |

**Decisão de modelagem:** `estadoAnalise` guarda a classificação técnica; `estado` aplica a revisão humana. Assim os 8 estados existem sem perder a classificação original.

---

## 6. Regras de correspondência

1. **Número compatível** exige igualdade exata do número normalizado (zeros preservados). Números apenas numericamente equivalentes (ex.: `00244` × `244`) são tratados como **similares** — no máximo `CORRESPONDENCIA_PROVAVEL`.
2. **Tipo** deve ser igual. `NF`, `NFE` e `NFSE` são categorias distintas; tipo incompatível gera divergência e impede correspondência.
3. **Segunda evidência independente** = fornecedor, valor ou data. Número e tipo são condição base, não contagem.
4. **Referência curta** (≤ 2 dígitos significativos, ex.: `NF 99`) exige fornecedor **e** valor compatíveis.
5. **Fornecedor** compara contexto explícito ou presença do nome no histórico (texto normalizado, mínimo de 4 caracteres).
6. **Valor** usa tolerância de R$ 0,01.
7. **Data** compara `dataEmissao` (documento) com `dataLancamento` (contexto): mesmo dia/alta, mesmo mês/média, mês diferente/divergência; formatos fora de ISO são ignorados.
8. **Exercício e série** só são comparados quando ambos os lados declaram; divergência é registrada.
9. **Duplicatas** são agrupadas por assinatura; `documentosEquivalentes` preserva os IDs e evita falsa ambiguidade.
10. **Coincidência isolada** de valor/fornecedor sem número vira `indicativosIsolados` e **nunca** confirma correspondência.

### Revisão da matriz (documentada)

A matriz E5.6.1 previa `REFERENCIA_INVALIDA_INSUFICIENTE` para valor coincidente com número diferente (M8). Nesta implementação, uma referência com número válido que não encontra documento é classificada como `DOCUMENTO_NAO_ENCONTRADO`, com a coincidência registrada em `indicativosIsolados`. Motivo: a referência não é inválida; o número apenas não corresponde. A regra anti-Valor permanece garantida (nunca há confirmação). `REFERENCIA_INVALIDA_INSUFICIENTE` ficou reservada a números com menos de 2 dígitos significativos.

---

## 7. Exemplos (fixtures fictícios)

### 7.1 Correspondência encontrada

```
histórico: "NF 1234"
contexto:  fornecedor "FORNECEDOR FICTICIO ALFA LTDA", valor 100, data 2026-09-15
documento: id d1, tipo NF, número 1234, mesmo fornecedor, mesmo valor, mesma data
→ estado: DOCUMENTO_ENCONTRADO
→ evidências independentes: 3 (fornecedor, valor, data)
→ vínculoConfirmado: false
```

### 7.2 Ambiguidade entre múltiplos candidatos

```
histórico: "NF 777"
documentos: d1 (NF 777, fornecedor ALFA), d2 (NF 777, fornecedor BETA)
contexto: fornecedor ALFA
→ estado: AGUARDANDO_CONFIRMACAO_HUMANA
→ estadoAnalise: MULTIPLOS_CANDIDATOS
→ d1: fornecedor FAVORAVEL; d2: fornecedor CONTRARIA
```

### 7.3 Referência genérica ambígua

```
histórico: "Doc: 1415"
documentos: d1 (NF 1415), d2 (NFS-e 1415)
→ estadoAnalise: REFERENCIA_AMBIGUA
```

### 7.4 Coincidência isolada de valor

```
histórico: "NF 5555"
documento: d1 (NF 9999, valor 100)
contexto: valor 100
→ estadoAnalise: DOCUMENTO_NAO_ENCONTRADO
→ indicativosIsolados: valor coincidente — insuficiente
```

---

## 8. Testes

Arquivo: `front/tests/correspondencia_documental.test.ts` — **28 testes**, ambiente `node`.

| Grupo | Casos |
|---|---|
| 1–4. Número/tipo e divergências | encontrado, fornecedor divergente, valor divergente, data divergente |
| 5–6. Tipos e números repetidos | NF-e × NFS-e, números iguais em fornecedores diferentes |
| 7. Referência curta | `NF 99` com fornecedor só, com fornecedor+valor, só número |
| 8–10. Candidatos e ambiguidade | múltiplos, conjunto vazio, números diferentes, `Doc:` ambíguo |
| 11–14. Evidências insuficientes | número isolado, valor isolado, fornecedor isolado, metadados ausentes |
| 15–16. Incompatibilidade e duplicata | tipo incompatível, documento duplicado |
| 17–18. Múltiplas referências/candidatos | ordem das referências, 3 candidatos |
| 19–22. Determinismo e preservação | duas execuções, histórico byte a byte, sem vínculo automático, compatibilidade com P2.2 |
| 23–25. Complementares | sem documentos, número de 1 dígito, zeros à esquerda |

Todos os documentos são **fixtures fictícios** identificados no arquivo; nenhum documento real foi criado.

### Resultados

| Verificação | Resultado |
|---|---|
| Teste P2.3 | ✅ **28/28** |
| Testes P2.1 + P2.2 + P2.3 | ✅ **81/81** |
| Suíte padrão (sem `--singleFork`) | ✅ **314 aprovados / 7 falhas preexistentes / 321 total** (~21s) |
| `npm run check:tipos` | ✅ OK |
| `npm run build` | ✅ OK (`404.html` 1183 bytes) |

As 7 falhas são exatamente as de `dashboard_etapa_c.test.jsx` (`Conta Investimento BTG` / competência sem balancete), inalteradas. Baseline 286/293 + 28 = 314/321.

---

## 9. Limitações conhecidas

1. **Tipagem estrita:** `NF` não casa automaticamente com `NFE`/`NFSE`. Se o piloto real mostrar históricos genéricos `NF` apontando para NFS-e, será preciso decidir uma política de família documental.
2. **Semelhança de número** cobre apenas zeros à esquerda; não há distância de edição (evita falsos positivos).
3. **Fornecedor por histórico** depende de o nome constar literalmente no texto; grafias diferentes não casam.
4. **Data** usa apenas `dataEmissao` do documento × `dataLancamento` do contexto, em ISO; sem janela em dias.
5. **Valor** só é comparado se o contexto o fornecer; o motor não extrai valores do histórico.
6. **Sem persistência/revisão:** nenhum resultado é gravado; a revisão humana e a interface entram em fase posterior.
7. **`Doc:` genérico** é ambíguo por natureza; exige contexto adicional.

---

## 10. Arquivos criados e modificados

### Criados
| Arquivo | Finalidade |
|---|---|
| `front/src/lib/reconhecimento/corresponder.ts` | Motor de comparação |
| `front/src/lib/reconhecimento/estados.ts` | Estados analíticos e derivação do estado final |
| `front/src/lib/reconhecimento/reconhecer.ts` | Orquestrador extração → correspondência |
| `front/tests/correspondencia_documental.test.ts` | 28 testes |
| `docs/RELATORIO_E5_9_P2_3_IMPLEMENTACAO.md` | Este relatório |

### Modificados
| Arquivo | Alteração |
|---|---|
| `front/src/lib/reconhecimento/tipos.ts` | Tipos de documento, contexto, evidência, análise e resultado; `EvidenciaCorrespondencia` ampliada |
| `front/src/lib/reconhecimento/index.ts` | Exporta a API da P2.3 |
| `docs/diario-de-bordo/2026-11-24.md` | Registro da P2.3 |

`normalizar.ts`, `extrair.ts` e `padroes.ts` **não** foram alterados. Nenhum arquivo `.js/.jsx` existente foi modificado. `docs/DIARIO_DE_BORDO.md` preservado integralmente.

---

## 11. Estado do Git e confirmações

| Momento | Entradas |
|---|---|
| Inicial | 162 |
| Final | 163 |

A variação de +1 é o novo arquivo de teste; os módulos novos ficam dentro do diretório `front/src/lib/reconhecimento/`, já não rastreado. Branch `main`, HEAD `dbb4343`. Nenhum `git add`, commit, push, reset, clean ou deploy.

Confirmo que nesta P2.3:
- ❌ nenhuma migration/SQL/tabela criada;
- ❌ nenhum acesso/escrita no Supabase ou Storage;
- ❌ nenhum vínculo em `documento_lancamento`;
- ❌ nenhuma persistência de correspondência;
- ❌ nenhum documento, lançamento, classificação ou decisão humana alterado;
- ❌ nenhuma interface de revisão humana;
- ❌ P2.4 não iniciada.

---

## 12. Pendências para a próxima etapa

1. Política de compatibilidade entre `NF` genérica e `NFE`/`NFSE`, após diagnóstico com dados reais.
2. Definição de janela de data (ex.: emissão até N dias antes do lançamento).
3. Extração de valor do histórico para reduzir dependência do contexto.
4. Persistência/revisão humana (tabela `referencia_documento`, RPC, interface) — **exige autorização e migration próprias**.
5. Diagnóstico de precisão sobre o piloto 2025-05 quando houver documentos reais disponíveis.

**Resultado: P2.3 CONCLUÍDA.** PARE — aguardando avaliação e autorização expressa para a P2.4.
