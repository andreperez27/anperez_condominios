# RELATÓRIO — E5.8 / P2.2: EXTRAÇÃO DETERMINÍSTICA DE REFERÊNCIAS DOCUMENTAIS

**Projeto:** ANPEREZ Condomínios
**Fase:** E5.8 / P2.2 — Implementação local autorizada
**Data:** 24/11/2026
**Classificação final:** CONCLUÍDA (aguardando avaliação)

> **Atualização — correção pós-avaliação (24/11/2026):** a classificação de `NF-e` como `NFSE` foi corrigida; ver seção 11. O restante deste relatório permanece como registro da implementação original da P2.2.

---

## 1. Escopo executado

Extração e estruturação determinística de referências documentais nos históricos dos lançamentos, em TypeScript, dentro da PWA. O escopo terminou na extração: **nenhuma correspondência, nenhum vínculo, nenhuma persistência, nenhum acesso a banco ou Storage**. A P2.3 não foi iniciada.

---

## 2. Auditoria inicial

| Item | Confirmado |
|------|-----------|
| Repositório | `G:\Anperez_Condominios` |
| Branch / HEAD | `main` / `dbb4343` |
| Entradas Git | 160 |
| Arquivos da P2.1 | `tsconfig.json`, `tipos.ts`, `normalizar.ts`, `index.ts`, `normalizacao_documental.test.ts` |
| Baseline da suíte | 247 aprovados / 7 falhas preexistentes / 254 total |

---

## 3. Arquivos criados e modificados

### Criados
| Arquivo | Finalidade |
|---------|------------|
| `front/src/lib/reconhecimento/padroes.ts` | Tabela declarativa de padrões (tipo, prioridade, regex, grupo do número/exercício) |
| `front/src/lib/reconhecimento/extrair.ts` | `extrairReferencias()` — coleta, desempate, normalização e descarte classificado |
| `front/tests/extracao_referencias.test.ts` | 32 testes (ambiente `node`), incluindo históricos reais de 2025-05 |
| `docs/diario-de-bordo/2026-11-24.md` | Diário da data |
| `docs/RELATORIO_E5_8_P2_2_IMPLEMENTACAO.md` | Este relatório |

### Modificados
| Arquivo | Alteração |
|---------|-----------|
| `front/src/lib/reconhecimento/tipos.ts` | +`ReferenciaExtraida`, `MotivoDescarte`, `CandidatoDescartado`, `ResultadoExtracao` |
| `front/src/lib/reconhecimento/index.ts` | Exporta `extrairReferencias`, `PADROES`, `REGEX_NUMERO_ISOLADO` e tipos novos |
| `front/src/lib/reconhecimento/normalizar.ts` | `NF-e` reconhecida como `NFSE` (`/\bNF\s*S?\s*E\b/`) |

**Não modificados:** migrations, SQL, banco, Storage, históricos financeiros, classificações, decisões humanas, `.env.local`, arquivos `.js/.jsx` existentes. Nenhuma função duplicada: a normalização continua sendo a única implementação (`normalizarReferencia`).

---

## 4. Decisões técnicas

1. **Referência ≠ vínculo.** O resultado é apenas a descrição estruturada da ocorrência textual; não há correspondência com `documento_lancamento`.
2. **Fonte única do tipo.** O `tipo` de cada referência vem de `normalizarReferencia` (P2.1); o padrão só localiza o trecho.
3. **Separação padrões × algoritmo.** `padroes.ts` é dados declarativos; `extrair.ts` contém a lógica (coleta, sobreposição, ordem, descarte).
4. **Sobreposição por prioridade.** `NFS-e` > `Num. Doc` > `Doc` > `CONTRATO` > `OS` > `RECIBO` > `NF` > `BOLETO`; empate resolvido pela posição. Evita que `NF` case dentro de `NFS-e`.
5. **Anti-falso-positivo.** `NF` exige separador ou dígito logo após; `RB./CB.` mantêm 5–12 dígitos (comportamento idêntico ao `leitorExtrato`); número isolado nunca gera referência.
6. **Preservação byte a byte.** O histórico recebido é devolvido intacto em `historicoOriginal`; cada referência guarda o slice exato em `textoOriginal` e os índices `[posicaoInicial, posicaoFinal)`.
7. **Repetições preservadas.** Ocorrências idênticas não são deduplicadas; a ordem de aparição é mantida.
8. **Rastreabilidade dos descartes.** Datas, valores, parcelas, códigos financeiros e números sem prefixo são registrados em `descartados` com motivo, sem virar referência.
9. **Determinismo.** Regex recriada a cada chamada (sem `lastIndex` compartilhado); duas execuções produzem resultado idêntico.

---

## 5. Cobertura de testes (32 casos)

| Grupo | Casos | Foco |
|-------|-------|------|
| NF — formatos | 4 | `NF00244/25`, `NF 00244/25` ≡ `NF-00244/25`, zeros à esquerda, `NF 99` |
| NFS-e / NF-e | 3 | `NFS-e`, `NFSE`, `NF-E` |
| Recibos, contratos, OS, Doc | 4 | `REC`, `RECIBO`, `CONTRATO 2046`, `CONTRATO 01 ZELADOR`, `OS`, `ORDEM DE SERVICO`, `Doc:`, `Num. Doc:` |
| Boletos herdados | 2 | `RB.`/`CB.` válidos e rejeição de sequência curta |
| Múltiplas, repetidas e posições | 4 | ordem, repetições, início/meio, `ISS NF 38580` |
| Falsos positivos | 6 | datas, valores, parcelas, código financeiro, número isolado, histórico sem referência |
| Históricos reais 2025-05 | 5 | `RC.ATR…`, `UNID. 000162`, `NF` + `CONTRATO`, `Num. Doc` composto, `NF 38580` × `ISS NF 38580` |
| Vazio, nulo e preservação | 4 | vazio/nulo/espaços, byte a byte, sem duplicação, determinismo |

Todos os 32 casos conferem a rastreabilidade: `historico.slice(posicaoInicial, posicaoFinal) === textoOriginal`.

---

## 6. Validação empírica — piloto 2025-05

Execução somente-leitura sobre os 575 históricos de `dados_trabalho/json/2025-05/extrato.json`, com script temporário removido após a medição:

| Métrica | Resultado |
|---------|-----------|
| Boletos `RB.`/`CB.` extraídos | 502 (mesmo universo do leitor atual) |
| NF extraídas | 16 (curtas, longas, `ISS NF`) |
| `Doc`/`Num. Doc` extraídos | 15 |
| Contratos extraídos | 4 (inclui `Contrato:` de concessionárias) |
| Falsos positivos observados | 0 |
| `UNID. 000162` | classificado como `CODIGO_FINANCEIRO` |
| Datas `V.10/04/25` | ignoradas |
| Número isolado sem prefixo | nunca virou referência |

**Limitações registradas (fora do escopo, sem implementação):**
- Prefixo `RC.` aparece em 27 históricos reais e não é reconhecido — o escopo pediu manter apenas `RB.`/`CB.`.
- `Num. Doc: ACF_…` (identificador alfanumérico) não é extraído; apenas blocos puramente numéricos são reconhecidos.
- Em `Num. Doc` composto com hífens (`12345-14052025-00099999`), extrai-se o primeiro bloco numérico, preservando zeros à esquerda.

---

## 7. Resultados das verificações

| Verificação | Comando | Resultado |
|-------------|---------|-----------|
| Testes novos | `npx vitest run tests/extracao_referencias.test.ts` | ✅ **32/32** |
| Suíte padrão | `npx vitest run` (sem `--singleFork`) | ✅ **279 aprovados / 7 falhas / 286 total** (~19s) |
| Tipos | `npm run check:tipos` (`tsc --noEmit`, strict) | ✅ OK |
| Build | `npm run build` | ✅ OK |

**Comparação com o baseline:** 247 aprovados + 32 novos = 279. As 7 falhas são exatamente as pré-existentes de `dashboard_etapa_c.test.jsx` (`Conta Investimento BTG` / texto ausente), sem relação com a P2.2 e **não corrigidas**, conforme instrução.

---

## 8. Estado do Git

| Momento | Entradas |
|---------|----------|
| Inicial (antes da P2.2) | 160 |
| Final (depois da P2.2) | 161 |

A variação de +1 corresponde ao novo arquivo de teste; os arquivos do diretório `front/src/lib/reconhecimento/` permanecem dentro do diretório não rastreado já existente desde a P2.1. As 160 entradas preexistentes foram preservadas. Nenhum `git add`, commit, push, reset ou clean executado.

---

## 9. Confirmação de operações proibidas

Confirmo expressamente que nesta P2.2:
- ❌ Nenhuma migration criada; nenhum SQL executado.
- ❌ Nenhum acesso ou escrita no Supabase local/remoto.
- ❌ Nenhuma tabela `referencia_documento` criada; nenhuma referência gravada.
- ❌ Nenhum vínculo, RPC, correspondência ou persistência criados.
- ❌ Nenhum histórico financeiro alterado; nenhuma classificação ou decisão humana alterada.
- ❌ Nenhum valor monetário real citado em código, testes ou documentação.
- ❌ Nenhuma etapa P2.3+ iniciada.
- ❌ Nenhum commit, push, reset, clean ou deploy.

---

## 10. Consolidação final

| Critério | Situação |
|----------|----------|
| Identifica 1+ referências por histórico | ✅ |
| Tipos NF, NFS-e, recibo, contrato, OS, `Doc`/`Num. Doc` | ✅ |
| Mantém RB./CB. existente | ✅ (mesma regra de 5–12 dígitos) |
| Posição inicial/final, trecho original e representação normalizada | ✅ |
| Distingue referência de número isolado | ✅ (com motivo de descarte) |
| Início, meio e fim; ordem e repetições | ✅ |
| Evita parcelas, datas, valores, unidades e códigos | ✅ |
| Histórico original byte a byte | ✅ |
| Sem banco, sem persistência, sem vínculo | ✅ |
| Testes, typecheck e build | ✅ |
| Sem regressões | ✅ (7 falhas preexistentes inalteradas) |

**Resultado: P2.2 CONCLUÍDA.** PARE — aguardando autorização expressa para a P2.3.

---

## 11. Correção pós-avaliação — distinção NF-e × NFS-e (24/11/2026)

**Motivo:** a avaliação da P2.2 identificou que `NF-e` era classificada como `NFSE`. A implementação original estava funcionalmente aprovada, mas exigia categorias distintas. Correção local e pontual, sem ampliar escopo.

### Causa
O padrão único `NF-?S?-?E` tratava o `S` como opcional, e a normalização usava `NF\s*S?\s*E`. Com isso, `NF-e` e `NFS-e` convergiam para `NFSE`.

### Alterações
| Arquivo | Alteração |
|---------|-----------|
| `front/src/lib/reconhecimento/tipos.ts` | +`NFE` em `TipoDocumental`, documentado como Nota Fiscal Eletrônica |
| `front/src/lib/reconhecimento/normalizar.ts` | Prefixos separados: `NFSE` exige o `S`; `NFE` casa sem o `S`, antes do prefixo genérico `NF` |
| `front/src/lib/reconhecimento/padroes.ts` | Dois padrões de extração (prioridade 100 `NFSE`, 99 `NFE`), com hífens/espaços tolerados |
| `front/src/lib/reconhecimento/extrair.ts` | Sem alteração — o tipo final já vinha de `normalizarReferencia` (fonte única) |
| `front/tests/extracao_referencias.test.ts` | Grupo NF-e/NFS-e ampliado de 3 para 8 casos |
| `front/tests/normalizacao_documental.test.ts` | +2 casos de normalização direta |

Nenhum consumidor dependia de `NF-e → NFSE` fora dos testes; a inclusão de `NFE` no tipo é compatível (união aditiva).

### Comportamentos preservados
- `NF`, `NFS-e`, `Doc`, `Num. Doc`, `CONTRATO`, `OS`, `RECIBO` e `RB.`/`CB.` inalterados.
- Números, séries, exercício e zeros à esquerda inalterados.
- Texto original e índices preservados.
- Múltiplas referências e repetições inalteradas.
- RB/CB, `RC.` e `Num. Doc` alfanumérico **não** foram alterados.

### Testes acrescentados (10 novos casos)
| Grupo | Casos |
|-------|-------|
| Extração NF-e/NFS-e | 8 (NF-e→`NFE`, NFS-e→`NFSE`, chaves distintas, variações de espaço/hífen, não conversão, convivência com NF/Doc, texto intacto) |
| Normalização direta | 2 (categorias distintas e variações mantendo `NFE`) |

### Resultados após a correção
| Verificação | Resultado |
|-------------|-----------|
| Testes específicos (`extracao_referencias` + `normalizacao_documental`) | ✅ **53/53** (~1,7s) |
| Suíte padrão (`npx vitest run`, sem `--singleFork`) | ✅ **286 aprovados / 7 falhas preexistentes / 293 total** (~19s) |
| `npm run check:tipos` | ✅ OK |
| `npm run build` | ✅ OK |

**Comparação:** baseline P2.2 = 279 aprovados / 286 total. Após a correção = 286 aprovados / 293 total (+7 casos líquidos). As 7 falhas permanecem exatamente as de `dashboard_etapa_c.test.jsx` (`Conta Investimento BTG` / competência sem balancete), sem regressão nova.

### Estado do Git
Inicial: 160 entradas, HEAD `dbb4343`, branch `main`. Final: **162 entradas** (as mesmas da P2.2 — nenhum arquivo novo nesta correção), HEAD `dbb4343`. Nenhum `git add`, commit, push, reset, clean ou deploy.

### Confirmação de limites
- ❌ Nenhuma implementação de `RC.`.
- ❌ Nenhuma alteração em `RB.`/`CB.`.
- ❌ Nenhuma alteração no tratamento de `Num. Doc` alfanumérico.
- ❌ Nenhuma correspondência, persistência, tabela, migration, SQL ou acesso ao Supabase.
- ❌ Nenhum histórico, classificação ou lançamento financeiro alterado.
- ❌ P2.3 não iniciada.

**Resultado: correção concluída.** PARE — aguardando nova avaliação e autorização expressa para a P2.3.
