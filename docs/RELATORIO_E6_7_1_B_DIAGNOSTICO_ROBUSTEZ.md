# E6.7.1-B — Diagnóstico de robustez da compilação e análise progressiva

**Data:** 29/11/2026
**Etapa:** **exclusivamente diagnóstica e de planejamento**. Nenhuma migration criada/aplicada, nenhuma escrita em Local/DEV, nenhuma importação, aprovação, rejeição, compilação real, deploy, commit ou push. PROD não foi acessado. Nenhum `db reset`.
**Classificação: APROVADO COM RESSALVAS.**

---

## 1. Premissa arquitetural adotada

**O extrato mensal é a fonte principal; balancete, caixa local e aplicações são complementares.** O usuário deve poder enviar somente o extrato e obter uma primeira análise financeira, com origem, confiança e limitações explícitas, sem bloqueio pela ausência dos demais documentos.

Três estados, distintos e nunca inferidos uns dos outros:

| Estado | Critério |
|---|---|
| **Calculado** | Extrato aprovado e compilado; indicadores sustentados por `lancamentos` |
| **Complementado** | Pelo menos uma fonte complementar processada e compilada; ainda sem reconciliação |
| **Conciliado** | `status_competencia` conciliado/fechado e confronto extrato × balancete realizado sem divergência pendente |

Apenas lançamentos aprovados alimentam números. Classificação só é aplicada quando sustentada por mapeamento cadastrado; inferência permanece sugerida; saldo ausente nunca é inventado.

---

## 2. Auditoria da E6.7.1-A

### 2.1 O que está correto

- `fn_compilar_competencia` e `fn_status_compilacao` existem, são `SECURITY DEFINER`, owner `app_owner`, com `search_path` fixo, revoke triplo e `EXECUTE` somente para `authenticated`.
- Papel auditor e condomínio são validados no banco antes de qualquer leitura/escrita; competência inexistente e sem permissão retornam o mesmo `42501`.
- Competência canônica: `fontes_importacao.competencia_id` / `processamento_documentos.competencia_id`. `importacoes.iniciada_em` não é usado.
- Série a partir de lançamentos **com staging aprovado pela mesma chave natural** — cobre os dois caminhos de staging sem duplicar.
- Upserts por constraints únicas existentes; nenhum `delete`, ao contrário de `promocao.py`.
- Versão, data, usuário, contagens e pendências registrados; `auditoria_log` por execução.
- Reconciliação permanece separada: a compilação nunca grava `conciliado`/`fechado`.
- Local e DEV com 71/71 migrations e estrutura idêntica.

### 2.2 Falhas e limitações identificadas

#### A. Invalidação por `aprovacoes_count` é insuficiente

`fn_status_compilacao` compara `v_count > r.aprovacoes_count`. Isso **não detecta**:

| Alteração | Detectada? | Por quê |
|---|---|---|
| Nova aprovação | ✅ | contagem aumenta |
| Rejeição de item aprovado | ❌ | contagem **diminui**; condição só testa `>` |
| Alteração de decisão humana (`p_decisoes`) | ❌ | contagem igual, `aprovado_em` inalterado |
| Reclassificação de lançamento (`lancamento_rubrica`) | ❌ | não entra na assinatura |
| Mudança de fundo/rubrica | ❌ | staging atualizado sem mudar contagem |
| Alteração de competência do staging | ❌ | `aprovacoes_count` não observa `competencia_ano/mes` |
| Alteração de `dados_origem` / `processamento_itens.dados` | ❌ | não observado |
| Exclusão ou correção de lançamento | ❌ | não observado |
| Recebimento de documento complementar | ❌ | novo `processamento_documentos`/itens não altera contagem de aprovação |

Além disso, `aprovado_em` usa `now()`, que é constante dentro de uma transação — duas aprovações no mesmo `BEGIN` têm o mesmo timestamp, tornando a comparação por data frágil. **Conclusão:** `aprovacoes_count` deve ser mantido apenas como informação, não como mecanismo de invalidação.

#### B. Resultados obsoletos podem permanecer

Como a compilação só faz `INSERT ... ON CONFLICT DO UPDATE`, se uma entrada elegível desaparece ou deixa de ser elegível, a linha compilada anterior **continua** nas tabelas:

- `serie_historica_resumo`: linha de um lançamento excluído/corrigido;
- `balancete_composicao`: categoria de um item estruturado removido;
- `caixa_local_competencia`: saldo de uma fonte que passou a `erro`;
- `aplicacao_financeira_competencia`: posição de uma aplicação desativada.

Não há coluna que identifique qual execução de compilação produziu cada linha, portanto não há como remover apenas o que ficou obsoleto sem apagar histórico legítimo do importador legado. Não há triggers nas quatro tabelas (`TRIG_COMPILADAS = NENHUM`), logo tampouco invalidação orientada a eventos.

#### C. Saldo inicial/final do extrato é descartado

`fn_importar_extrato_web` **valida** `p_resumo.saldo_inicial`, `debito_total`, `credito_total` e `saldo_final` e os usa apenas para conferência cruzada — **não persiste nenhum desses valores**. Com somente o extrato, o aplicativo não consegue exibir o saldo inicial/final declarado pelo documento, embora o dado tenha chegado ao banco.

#### D. Resultado "líquido" pode sugerir precisão inexistente

`v_resultado_liquido` subtrai `transferencias_internas` com status `sugerida`/`confirmada`. Hoje não há detecção/população automática dessas transferências a partir do extrato (consulta local retornou zero linhas). Exibir `transferencias_pendentes = 0` sem ressalva pode ser interpretado como "não há transferências", quando na verdade "ainda não foram detectadas".

#### E. `v_saldos_fundos_competencia` tem risco de dupla contagem

A view exige `fontes_importacao.fonte = 'balancete'` e `serie_historica_resumo.bloco = 'conta'`, e seu ramo `TOTAL` soma **todas** as linhas da competência — incluindo a linha `SALDO FINAL`, que já é a soma dos fundos. O front já evita esse erro em `v_serie_historica` filtrando `bloco`, mas a view de saldos precisa de verificação/filtragem equivalente antes de ser usada como conclusão definitiva.

#### F. Ausência dos três estados

Não há campo que distinga `calculado` / `complementado` / `conciliado`. Hoje, a presença de `compilacao_competencia` é o único sinal, e ela não diz quais fontes sustentaram o resultado.

---

## 3. Estratégia recomendada de invalidação

### 3.1 Assinatura de conteúdo (recomendada como primária)

Substituir `aprovacoes_count` como critério authoritative por um **fingerprint determinístico** de todos os insumos relevantes da competência, recalculado a cada leitura de status e armazenado a cada compilação:

```
fingerprint = sha256( jsonb_canonical({
    lancamentos: [id, fundo_id, valor, tipo_movimento, status, chave_natural,
                  status_classificacao, origem_classificacao, competencia_id],
    lancamento_rubrica: [lancamento_id, rubrica_id, fundo_id, status, origem, confianca],
    staging: [id, status, fundo_sugerido_id, rubrica_sugerida_id, classificacao_origem,
              aprovado_em, chave_natural, valor, dados_origem_digest],
    transferencias: [id, status, valor, fundo_origem_id, fundo_destino_id],
    pendencias: [id, tipo, status, competencia_id],
    fontes: [id, status, competencia_id, tipo_envio, versao],
    processamento_documentos: [id, status, tipo_documento, competencia_id, resultado_digest],
    processamento_itens: [id, classificacao, dados_digest],
    competencia: [ano, mes]
}) )
```

Vantagens: cobre **todos** os cenários da seção 2.2.A, inclusive exclusões; não depende de `now()`; não exige triggers; é auditável (a assinatura antiga fica registrada na execução anterior). Custo: recomputar sobre as linhas da competência — aceitável no volume atual.

`fn_status_compilacao` passa a devolver `requer_recompilacao = (fingerprint_atual <> fingerprint_compilado)`. `aprovacoes_count` permanece como contagem informativa.

### 3.2 Invalidação por eventos (complementar, futura)

Se o volume crescer, criar tabela `compilacao_invalidacao (condominio_id, competencia_id, tabela, operacao, ocorrido_em)` alimentada por triggers `AFTER INSERT/UPDATE/DELETE` nas tabelas de insumo. O status passa a comparar `max(ocorrido_em)` com `compilado_em`. Mais barato na leitura, porém mais peças para manter e maior risco de esquecer uma tabela — por isso não recomendado como primeira solução.

---

## 4. Tratamento de resultados obsoletos

Solução transacional e rastreável:

1. Acrescentar `geracao_id uuid` às quatro tabelas compiladas (`serie_historica_resumo`, `balancete_composicao`, `caixa_local_competencia`, `aplicacao_financeira_competencia`), com FK para a execução de compilação e índice por `(condominio_id, ano/mes ou competencia_id, geracao_id)`.
2. Tornar o histórico de execuções **append-only**: uma nova tabela `compilacao_execucoes` com `id`, `condominio_id`, `competencia_id`, `versao`, `fingerprint`, `compilado_em`, `compilado_por`, contagens, `status_analise`, `pendencias`. `compilacao_competencia` continua como estado atual (última execução) para compatibilidade.
3. Dentro de **uma única transação** na recompilação:
   - `DELETE FROM <tabela> WHERE geracao_id IN (SELECT id FROM compilacao_execucoes WHERE competencia_id = X AND condominio_id = Y)` — apaga **somente** o que esta compilação produziu antes;
   - insere/upserta o conjunto atual com `geracao_id = nova execução`;
   - grava a nova execução com o fingerprint.
4. Linhas legadas (`geracao_id IS NULL`), produzidas por `promocao.py`, **nunca são apagadas** — preservam histórico legítimo.

Isso garante que o conjunto compilado reflita exatamente os insumos elegíveis atuais, sem perda de histórico e sem mistura de origens.

---

## 5. Matriz de indicadores com extrato isolado

| Indicador | Estado | Origem / ressalva |
|---|---|---|
| Total de receitas identificadas | **Calculado** | `v_resultado_bruto` a partir de `lancamentos` aprovados |
| Total de despesas identificadas | **Calculado** | idem |
| Movimentação líquida (créditos − débitos) | **Calculado** | idem |
| Evolução dos lançamentos por dia/conta | **Calculado** | `v_lancamentos_com_documentos` |
| Despesas por classificação, com confiança | **Calculado com ressalvas** | `lancamento_rubrica` + `staging_lancamentos.confianca`; rubrica vinda de `contas_origem` |
| Quantidade/valor sem classificação | **Calculado** | `v_lancamentos_com_documentos.classificacao_pendente` |
| Pendências documentais | **Calculado** | `v_documentos_competencia` mostra `nao_recebido` por `config_documentos_esperados` |
| Saldo inicial e final do extrato | **Indisponível** | `p_resumo` é validado mas **não persistido** (falha C) |
| Resultado líquido com transferências | **Com ressalvas** | `transferencias_internas` não é detectada automaticamente (falha D) |
| Saldo por fundo | **Aguardando balancete** | `v_saldos_fundos_competencia` filtra `fonte = 'balancete'` |
| Composição contábil por categoria | **Aguardando balancete** | `v_balancete_composicao` |
| Caixa local / "a comprovar" | **Aguardando despesas locais** | `v_caixa_local` |
| Aplicações, resgates, rendimentos | **Aguardando extrato de aplicações** | `v_saldos_aplicacoes` |
| Confronto extrato × balancete / divergências | **Aguardando balancete + reconciliação** | `v_conciliacao_detalhe` |
| Classificação "conciliada" | **Aguardando reconciliação** | nunca inferida de lançamento aprovado |

**Nunca inventar:** saldo final sem resumo persistido, fundo para código não mapeado, rubrica sem mapeamento, comprovação sem documento.

---

## 6. Enriquecimento progressivo

| Documento complementar | O que acrescenta | Indicador afetado | Cuidado anti-duplicidade |
|---|---|---|---|
| **Balancete** | saldos por fundo, linha `SALDO FINAL`, composição por seção/categoria, rubricas | `v_saldos_fundos_competencia`, `v_balancete_composicao`, `v_serie_historica` | Filtrar `SALDO FINAL` somas; usar `fonte_id` do balancete e não somar linha de total com linhas de fundo |
| **Despesas locais** | saldo anterior, remessas, despesas, comprovantes, adiantamento mais antigo | `v_caixa_local`, `a_comprovar` | Não transformar em lançamento de conta corrente; validar equação `saldo_final = anterior + remessas − despesas` |
| **Extrato de aplicações (BTG)** | aplicações, resgates, rendimentos, saldos e movimentação entre conta e aplicação | `v_saldos_aplicacoes`, bloco `aplicacao_financeira` | Usar `fundos.natureza = 'aplicacao_financeira'`; transferências via `transferencias_internas`/`grupo_transferencia_id` para não contar duas vezes; **configuração por condomínio** (`config_documentos_esperados`, `config_subtipo_documental`), nunca obrigatoriedade global de BTG |

Regras de transição: cada documento recebido dispara apenas a compilação da competência correspondente; o estado avança de `calculado` para `complementado` na primeira fonte complementar válida; para `conciliado` somente após `fn_reconciliar_competencia`. A presença de um novo documento **deve** alterar o fingerprint (seção 3.1), sinalizando recompilação.

---

## 7. Modelo de relatório de pendências

As colunas existentes em `pendencias` (`tipo`, `origem`, `gravidade`, `titulo`, `descricao`, `documento_id`, `fonte_id`, `competencia_id`, `staging_referencia`, `status`, `resolucao`) já permitem pendências específicas. Sugere-se padronizar o texto:

```
[O que falta] Extrato de aplicações de 2026-10.
[Por quê]Sem ele não é possível apurar rendimentos e saldos das aplicações.
[Indicador afetado] Saldo de aplicações e resultado complementado.
[Documento que resolve] extrato_aplicacao (configurado para este condomínio).
[Impacto] LIMITA a conclusão; não impede o resultado calculado do extrato.
```

Propor coluna aditiva `impacto text` com CHECK (`'impede' | 'limita'`), para que o front diferencie "bloqueia a conclusão" de "apenas restringe o detalhe". A lista de documentos esperados vem de `config_documentos_esperados` (já usa `pendencia_auditor` e `ordem`), evitando pendências genéricas.

---

## 8. Plano de testes sintéticos (14 cenários)

1. Somente extrato mensal → indicadores calculados; complementares "aguardando".
2. Extrato + balancete → composição e saldos por fundo.
3. Extrato + despesas locais → caixa local e "a comprovar".
4. Extrato + aplicações → posição de aplicações.
5. Recebimento progressivo dos quatro documentos → estados calculado → complementado; fingerprint muda a cada documento.
6. Nova aprovação após compilação → `requer_recompilacao = true`.
7. Rejeição após compilação → **detectada** (cenário que hoje falha).
8. Reclassificação após compilação → detectada e refletida.
9. Mudança de fundo/rubrica → detectada; valores realocados sem duplicata.
10. Alteração de `dados_origem` → detectada.
11. Remoção de fonte anteriormente elegível → linha obsoleta removida; histórico de execuções preservado.
12. Recompilação sem duplicidade.
13. Isolamento entre dois condomínios artificiais.
14. Comparação estrutural Local × DEV.

Todos com fixtures artificiais e transação revertida, se a implementação for autorizada. Outubro/2026 permanece reservado ao upload manual.

---

## 9. Migrations e componentes que poderão precisar de alteração

| Componente | Alteração prevista |
|---|---|
| `compilacao_competencia` | colunas `fingerprint`, `status_analise`, `geracao_id`; manter `aprovacoes_count` como informativo |
| `compilacao_execucoes` (nova) | histórico append-only por execução |
| 4 tabelas compiladas | coluna `geracao_id` + FK + índice para remoção seletiva de obsoletos |
| `fn_compilar_competencia` | calcular fingerprint, remover apenas próprias linhas obsoletas, gravar execução, definir `status_analise` |
| `fn_status_compilacao` | comparar fingerprint, devolver estado calculado/complementado/conciliado e pendências resumidas |
| `fn_importar_extrato_web` | **persistir `p_resumo`** (nova tabela `extrato_resumo_competencia` ou coluna em `importacoes`) para expor saldo inicial/final |
| `pendencias` | coluna `impacto` (`impede`/`limita`) |
| `v_saldos_fundos_competencia` | revisar ramo `TOTAL` para não somar `SALDO FINAL` com linhas de fundo |
| Front (`usePainel`, `useConciliacao`, `Conciliacao`) | exibir estado analítico, origem, confiança, limitações e pendências específicas |

Nenhuma dessas alterações foi executada nesta etapa.

---

## 10. Riscos e critérios de aceite

### Riscos

1. Fingerprint mal definido pode gerar recompilações desnecessárias (falso positivo) — mitigar com canonização JSONB estável (`sort_keys`).
2. `geracao_id` nulo em linhas legadas exige DELETE restritivo; um filtro amplo apagaria histórico legítimo.
3. Persistir `p_resumo` muda o comportamento de uma RPC usada pelo front — exige migration, não deploy de Edge Function, mas deve ser testado.
4. `v_saldos_fundos_competencia` pode estar duplicando o total hoje; corrigir a view pode alterar números já exibidos.
5. BTG é específico do condomínio: torná-lo obrigatório global quebraria a premissa de progressividade.

### Critérios de aceite para a implementação futura

- Os 14 cenários sintéticos passam, inclusive rejeição e reclassificação após compilação.
- `fn_status_compilacao` detecta **todas** as alterações listadas na seção 2.2.A.
- Recompilação remove somente linhas obsoletas da própria compilação, preservando legado.
- Com extrato isolado, o Dashboard mostra indicadores calculados e marca os demais como aguardando, sem inventar saldos.
- Saldo inicial/final do extrato passa a ser exibido com origem declarada.
- Três estados (`calculado`, `complementado`, `conciliado`) visíveis e não confundíveis.
- Local e DEV com a mesma estrutura; PARE antes de qualquer implementação.

---

## 11. Encerramento

**APROVADO COM RESSALVAS.** A implementação da E6.7.1-A é sólida na segurança, na idempotência básica e na separação compilação/reconciliação, mas a invalidação por `aprovacoes_count` **não cobre** rejeição, reclassificação, troca de fundo/rubrica, alteração de insumos, exclusão de lançamento nem recebimento de documentos complementares; recompilações podem deixar resultados obsoletos; e o resumo do extrato (saldos) é validado e descartado. A estratégia recomendada — assinatura de conteúdo + limpeza transacional por geração + persistência do resumo — está descrita acima.

**Não foi iniciada a implementação da E6.7.1-B nem avançado para a E6.7.2. Aguardando autorização expressa do usuário. PARE.**
