# E6.2.3 — Especificação das regras financeiras e consolidação banco + caixa local + BTG

**Data:** 26/11/2026 · **Tipo:** auditoria, análise e especificação · **Referências:** diários de 25/11 e 26/11, `RELATORIO_E6_2_1_AUDITORIA_CONSISTENCIA.md`, `RELATORIO_E6_2_2_INVESTIGACAO_CAIXA_LOCAL.md`, relatórios E6.1, código SQL/front e documentos originais.

> Valores reais são mascarados (`XX.XXX,XX`). A evidência completa está em `dados_migracao_niagara/08_relatorios/E6_2_2_evidencias_caixa_local.json` (pasta ignorada pelo Git). Nada foi alterado.

## 1. Diagnóstico atual

1. **Lançamento original:** 778 linhas em 2026-10, todas com rastreabilidade (fonte, hash, linha). Nenhuma classificação foi promovida (`lancamento_rubrica = 0`); 778 linhas estão "pendentes de classificação" e 234 usam códigos não mapeados em `contas_origem`.
2. **Resultado:** `v_resultado_liquido` calcula `créditos − débitos`, sem excluir reposição de caixa, sem deduzir transferências (`transferencias_internas` vazia em outubro) e sem influência do BTG.
3. **Caixa local:** `caixa_local_competencia` registra remessas e despesas iguais (`XX.XXX,XX`) e saldo zero; `v_caixa_local` mostra `a_comprovar = 0,00`.
4. **BTG:** `aplicacao_financeira_competencia` registra saldo anterior, aportes, retiradas, rendimento e saldo final; `v_saldos_aplicacoes` expõe esses campos. BTG não entra em `v_resultado_liquido`.
5. **E6.2.2:** os débitos bancários `1723 / REPOSICAO DE CAIXA LOCAL` têm contrapartida documental em `REMESSA DE NUMERARIO P/ DESPESAS LOCAIS` no caixa local, na mesma data e valor, em 17/18 competências. A natureza é transferência banco → caixa local, com despesa efetiva posterior no caixa.
6. **Diferença não resolvida:** excluir apenas o débito de `XXX,XX` de outubro reproduz o resultado citado na E6.2.1, mas deixa de fora as demais reposições de `XX,XX` — portanto não é um resultado operacional coerente. Nenhuma correção foi aplicada.

## 2. Conceitos financeiros e fórmulas

### A. Movimentação bancária

| Grandeza | Fórmula | Outubro/2026 (mascarado) |
|---|---|---|
| Créditos bancários `C_b` | `Σ l.valor` com `tipo_movimento='credito'` e `status='ativo'` | `XX.XXX,XX` |
| Débitos bancários `D_b` | `Σ l.valor` com `tipo_movimento='debito'` e `status='ativo'` | `XX.XXX,XX` |
| Reposições `R` | subconjunto de `D_b` com código `1723`/histórico equivalente e contrapartida no caixa | `XX.XXX,XX` |
| Saldo bancário `S_b` | `S_ini + C_b − D_b` | `XX.XXX,XX` |

Saídas e entradas para caixa local ou BTG são movimentações bancárias reais; permanecem nos débitos/créditos e na rastreabilidade. A transferência é uma **classificação analítica** da mesma movimentação, não uma exclusão do lançamento.

### B. Resultado operacional

```
Receitas efetivas     = créditos bancários - receitas classificadas como transferência/financeiras
Despesas efetivas     = débitos bancários - reposições de caixa - transferências - estornos documentados
                        + despesas pagas pelo caixa local
Resultado operacional = Receitas efetivas - Despesas efetivas
```

Em outubro, `R = D_caixa = XX.XXX,XX`, então:

```
RO = C_b - (D_b - R) - D_caixa = C_b - D_b = XX.XXX,XX
```

Ou seja, **o resultado operacional correto é invariante** em relação à reclassificação, desde que a reposição seja excluída do banco **e** a despesa seja incluída no caixa. Excluir somente `XXX,XX` produziria `XX.XXX,XX`, mas deixaria as outras reposições de `XX,XX` fora sem incluir suas despesas correspondentes — não é uma fórmula coerente.

### C. Transferências internas

Uma transferência é um par com: condomínio, competência, data(s), valor, histórico/código de origem, documento comprobatório, contrapartida e evidência. Tipos:

| Tipo | Lado banco | Lado destino |
|---|---|---|
| Banco → caixa local | débito `1723`, `REPOSICAO DE CAIXA LOCAL` | crédito `REMESSA DE NUMERARIO...` no caixa |
| Caixa local → banco | crédito `1042`, `DEVOLUCAO DO CAIXA...` | débito `DEVOLUCAO DO CAIXA...` no caixa |
| Banco → BTG | débito `3500`, transferência para conta investimento | `aportes` em `aplicacao_financeira_competencia` |
| BTG → banco | crédito `15003`, transferência da aplicação | `resgates` em `aplicacao_financeira_competencia` |
| Entre contas bancárias | débito em uma conta, crédito em outra | ambas em `lancamentos` |

Transferências **não** alteram patrimônio consolidado e **não** são receita/despesa operacional.

### D. Caixa local

```
S_caixa_fim = S_caixa_ini + remessas + estornos - despesas - devoluções
```

Outubro: `0 + XX.XXX,XX + 0 − XX.XXX,XX − 0 = 0`. Conciliação: cada remessa deve ser ligada a um débito bancário `1723` por **data + valor + histórico/documento**, nunca por valor isolado.

## 3. Tratamento do caixa local

Regra de reconhecimento proposta (somente especificação):

1. **Remessa bancária:** débito `1723` com histórico `REPOSICAO DE CAIXA LOCAL` ou `REMESSA DE NUMERARIO...`.
2. **Recebimento no caixa:** linha do demonstrativo com `REMESSA DE NUMERARIO P/ DESPESAS LOCAIS`, mesma data e valor, com fonte/hash do PDF.
3. **Despesa efetiva:** linha subsequente do demonstrativo (ex.: `CONTRATAÇÃO DE CAÇAMBA...`), com valor e data; é ela que entra nas despesas operacionais do caixa.
4. **Devolução:** crédito bancário `1042` + débito no demonstrativo `DEVOLUCAO DO CAIXA DESPESAS LOCAIS`.
5. **Estorno:** linha `ESTORNO DE COMPROVANTE DE DESPESA` no demonstrativo; exige revisão antes de compensar.
6. **Pares ambíguos:** quando há duas remessas idênticas na mesma data ou quando a data diverge, criar pendência de validação manual com ambas as candidatas — **sem escolher automaticamente**.

Evidências exigidas: `condominio_id`, `competencia_id`, datas, valor, histórico original, `codigo_conta`, `tipo_movimento`, `fonte_id`/hash, `linha_origem` e referência textual no demonstrativo de caixa.

O reconhecimento automático deve gerar **sugestão fundamentada**, não transferência confirmada: `status='sugerida'`, `regra='valor_data_historico'`, `confianca` proporcional à quantidade de evidências, `justificativa` com ids/hashes das fontes.

## 4. Tratamento das transferências internas

Reutilizar `transferencias_internas` (`status_transferencia = sugerida|confirmada|rejeitada`), `grupos_transferencia`, `staging_transacoes`, `pendencias`, `auditoria_log` e `fn_confirmar_transferencia` (somente auditor). Regras:

- Nenhuma confirmação automática.
- Coincidência de valor isolada nunca é evidência suficiente.
- Para cada sugestão, registrar regra, confiança, justificativa e origem documental.
- `v_resultado_liquido` continua informando `transferencias_pendentes`/`confirmadas`; somente `confirmada` pode influenciar cálculo futuro, e ainda assim sem apagar o lançamento original.
- Ambiguidade não cabe no enum atual: representar com `pendencias` (`tipo='validacao_manual'` ou `duplicata`, `status='aberta'`), sem inventar status novo nesta especificação.

## 5. Tratamento BTG

```
S_BTG_fim = S_BTG_ini + aportes + rendimentos - resgates - impostos
```

Outubro: `XX.XXX,XX + XX.XXX,XX + XX,XX − XX.XXX,XX − 0 = XX.XXX,XX`.

- **Aportes/retiradas:** transferências entre administradora e aplicação; não são receita nem despesa.
- **Rendimentos:** resultado financeiro real, exibido separadamente do resultado operacional.
- **Patrimônio consolidado:** `S_banco + S_caixa + S_BTG` = `XX.XXX,XX + 0 + XX.XXX,XX = XX.XXX,XX`.
- `variacaoDoMes` já cancela aportes e resgates (`movimentacoes = resgates − aportes`), evitando dupla contagem; manter BTG fora de `v_resultado_liquido`.
- Rótulos: "Aportes da administradora" e "Retiradas para a administradora" no lugar de "Resgates".

## 6. Caso especial — abril/2026

- Duas remessas de `XXX,XX` em 10/04 no banco e duas linhas idênticas no demonstrativo: **par duplicado**; a correspondência individual é ambígua.
- `ESTORNO DE COMPROVANTE DE DESPESA` de `XXX,XX` em 14/04 no caixa explica por que `creditos_remessas` do caixa (`XX.XXX,XX`) excede os débitos bancários de reposição (`XX.XXX,XX`) em `XXX,XX`.
- `DEVOLUCAO DO CAIXA` de `XXX,XX`: crédito bancário em 13/04 e débito no caixa em 14/04 — data divergente em um dia, correspondência **provável**.
- Representação proposta: uma pendência de validação manual por grupo, com as duas remessas, o estorno e a devolução listados como candidatas, `confianca` baixa e nenhuma confirmação.

## 7. Impacto nas telas (proposta, não implementada)

| Tela | Organização proposta |
|---|---|
| Dashboard | Saldo total geral (administradora + caixa + BTG); resultado operacional separado de rendimento financeiro; variação do saldo com aportes/resgates neutros |
| Extrato Consolidado | Créditos/débitos bancários; "lançamentos ainda não importados" quando vazio; indicadores de transferência sugerida/confirmada |
| Extrato Analítico | Bloco (a) saldos por fundo da administradora; bloco (b) Aplicações financeiras (BTG); saldo total geral à parte; tabela detalhada agrupada por conta com "Sem conta mapeada" e indicadores separados |
| Aplicações Financeiras | Seção própria com aportes, retiradas, rendimento, saldo; tabela de movimentações individuais quando implementada |
| Caixa Local | Remessas, despesas, devoluções, estornos, saldo inicial/final e status de conciliação por remessa |
| Relatórios históricos | Valores existentes preservados; simulações identificadas como tal; nunca misturadas com dados oficiais |

## 8. Matriz de regras e estados

| Estado | Evidências exigidas | Resultado | Revisão humana | Efeito nos indicadores | Reversão | Auditoria |
|---|---|---|---|---|---|---|
| Reconhecimento automático | data + valor + histórico + fonte + contrapartida no demonstrativo | Sugestão `sugerida`, `confianca` alta | Não para sugerir; sim para confirmar | Nenhum até confirmação | Sim, por decisão | `auditoria_log` + `justificativa` |
| Correspondência provável | data divergente em até 1 dia, histórico equivalente, valor igual | Sugestão com `confianca` média | Obrigatória | Nenhum até confirmação | Sim | pendência aberta |
| Transferência sugerida | par completo com origem/destino | `status='sugerida'` | Obrigatória | Informada em `v_resultado_liquido` (`transferencias_pendentes`) | Sim | `fn_confirmar_transferencia` |
| Transferência confirmada | decisão de auditor + justificativa | `status='confirmada'` | Já realizada | Pode influenciar resultado operacional, sem apagar lançamento | Sim, nova decisão | `auditoria_log` |
| Transferência rejeitada | decisão de auditor | `status='rejeitada'` | Já realizada | Nenhum | Sim, nova decisão | `auditoria_log` |
| Transferência ambígua | duas ou mais contrapartidas possíveis | Pendência `validacao_manual`/`duplicata` | Obrigatória | Nenhum | Sim | pendência + candidatas |

## 9. Estruturas existentes reutilizáveis

`lancamentos`, `lancamento_rubrica`, `contas_origem`, `rubricas`, `fundos`, `competencias`, `fontes_importacao`, `transferencias_internas`, `grupos_transferencia`, `staging_transacoes`, `pendencias`, `duplicatas_candidatas`, `documentos`, `documento_lancamento`, `serie_historica_resumo`, `balancete_composicao`, `caixa_local_competencia`, `aplicacao_financeira_competencia`, `config_conciliacao`, `conciliacoes`, `status_competencia`.

Views: `v_resultado_liquido`, `v_resultado_liquido_por_fundo`, `v_saldos_fundos_competencia`, `v_caixa_local`, `v_saldos_aplicacoes`, `v_conciliacao_detalhe`, `v_pendencias_resumo`, `v_lancamentos_com_documentos`, `v_cobertura_competencias`.

RPCs/helpers: `fn_confirmar_transferencia`, `fn_registrar_pendencia`, `fn_reconciliar_competencia`, `fn_e_membro`, `fn_condominios_do_usuario`, `fn_acessa_condominio`. Segurança: RLS/force, `revoke` triplo, `config_grants_permitidos`, `auditoria_log`.

## 10. Estruturas novas eventualmente necessárias

1. `movimentacoes_caixa_local`: linha por item do demonstrativo (data, tipo remessa/despesa/devolução/estorno, valor, descrição, documento/hash, `fonte_id`, `linha_origem`, `chave_natural`).
2. `movimentacoes_aplicacao`: linha por movimento BTG (já proposta na E6.2 anterior), em seção própria.
3. Representação de transferência com destino fora de `lancamentos` (caixa local/BTG): tabela dedicada ou extensão controlada, sem enfraquecer as constraints atuais de `transferencias_internas`.
4. Views derivadas: `v_resultado_operacional`, `v_patrimonio_consolidado`, `v_conciliacao_caixa_local`, `v_transferencias_por_competencia`.
5. Status adicional para ambiguidade, se aprovado — exigiria migration e testes de drift.

Todas com `enable/force RLS`, `revoke` triplo, filtro de tenant, entrada em `config_grants_permitidos` e pgTAP no banco de testes.

## 11. Plano de implementação por fases

1. **Decisão do usuário:** natureza da reposição e se o resultado operacional deve ser recalculado.
2. **Estrutura caixa local:** criar `movimentacoes_caixa_local`, carregar 18 competências com dry-run e hash, sem tocar em `lancamentos`.
3. **Motor de sugestão:** reconhecer pares com evidência, gravar sugestões e pendências; nada confirmado automaticamente.
4. **Revisão humana:** RPCs para confirmar/rejeitar com justificativa e `auditoria_log`.
5. **Views de resultado operacional e patrimônio:** separando banco, caixa e BTG sem dupla contagem.
6. **Telas:** Dashboard, Consolidado, Analítico, Caixa Local e Aplicações, com rótulos claros.
7. **Validação:** bateria no banco de testes, drift, gateway de contagens, backup/rollback.
8. **Publicação remota:** somente com autorização expressa e janela controlada.

## 12. Riscos e decisões do usuário

- **Risco de dupla contagem:** excluir só `XXX,XX` e manter demais reposições/despesas gera resultado incoerente.
- **Risco de ocultar dado original:** nunca apagar/alterar lançamento para produzir resultado desejado.
- **Risco de confirmação automática:** pares com mesmo valor, mas sem data/histórico/documento, não devem ser confirmados.
- **Risco de ambiguidade em abril/2026:** par duplicado, estorno e devolução com data divergente.
- **Risco de schema:** `transferencias_internas` exige dois lançamentos e dois fundos; caixa local e BTG têm contrapartidas fora de `lancamentos`.
- **Decisões pendentes:** natureza contábil da reposição; recálculo do resultado; tratamento de abril/2026; novas tabelas; rótulos BTG; publicação remota.

**Classificação: APROVADO COM RESSALVAS.** A especificação está completa; a implementação depende de decisões humanas e autorização expressa.

**PARE — aguardando avaliação e autorização para iniciar qualquer fase.**
