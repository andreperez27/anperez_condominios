# E6.6.3 — Diagnóstico da integração dos dados de outubro/2026

**Data:** 29/11/2026  
**Etapa:** diagnóstico e planejamento. **Nenhuma escrita foi executada.**  
**Classificação: APROVADA COM RESSALVAS.**

---

## 1. Situação atual

O ambiente DEV (`hjaknwsxarykuvjftbte`, Project Ref confirmado) contém, para o condomínio `11111111-1111-1111-1111-111111111111` (Residencial Quinta da Niágara) e a competência `2026-10`:

- Competência `2026-10` criada.
- 4 fontes de importação com status `recebido` (extrato XLS, balancete PDF, despesas locais PDF, extrato BTG PDF).
- 4 objetos no Storage com os respectivos arquivos.
- 4 processamentos de documentos concluídos via Edge Function `processar-documento`:
  - Extrato: 783 linhas extraídas, 544 reconhecidas, 239 desconhecidas, 38 pendências de classificação.
  - Balancete: 73 linhas inferidas.
  - Despesas locais: 114 linhas inferidas.
  - Extrato BTG: 90 linhas inferidas.
- **0 lançamentos**, **0 staging**, **0 série histórica**, **0 balancete composição**, **0 caixa local**, **0 aplicações financeiras**, **0 transferências internas**.

O Dashboard e os Extratos Analíticos não mostram outubro/2026 porque **os dados pararam na camada de processamento (extração estruturada) e nunca chegaram às tabelas de lançamento nem às views agregadas**. Não houve interrupção por erro; houve interrupção por design: a E6.6.2 foi limitada à extração, sem compilação nem aprovação de lançamentos.

---

## 2. Fluxo completo dos dados (estado atual vs. desejado)

| Etapa | Estrutura | Estado em outubro/2026 | Bloqueio |
|---|---|---|---|
| Documento enviado | `fontes_importacao`, Storage `documentos` | 4 fontes, 4 objetos, `recebido` | Nenhum |
| Processamento automático | `processamento_documentos`, `processamento_itens` | 4 processamentos concluídos | Nenhum |
| Extração estruturada | `processamento_itens` (classificação reconhecido/inferido/desconhecido) | 1060 itens extraídos | Nenhum |
| Pendências | `pendencias` | 38 pendências de classificação (códigos não mapeados do extrato) | Nenhum |
| Staging | `staging_lancamentos` | **0 linhas** | **INTERROMPIDO** |
| Aprovação | `fn_aprovar_staging` | Não chamada | **INTERROMPIDO** |
| Lançamentos financeiros | `lancamentos` | **0 linhas** | **INTERROMPIDO** |
| Série histórica / compilação | `serie_historica_resumo`, `balancete_composicao`, etc. | **0 linhas** | **INTERROMPIDO** |
| Dashboard / Extratos Analíticos | Views agregadas (`v_saldos_fundos_competencia`, `v_resultado_liquido`, etc.) | Sem dados de outubro | **INTERROMPIDO** |

**Ponto exato de interrupção:** entre a extração estruturada (`processamento_itens`) e a criação de lançamentos (`lancamentos`). Não há camada de staging aprovada nem aprovação de staging. O fluxo foi intencionalmente interrompido na E6.6.2 por restrição de escopo (não autorizar aprovação nem compilação financeira).

---

## 3. Estruturas necessárias para Dashboard e Extratos Analíticos

Com base na auditoria do código front (`usePainel.js`, `useConciliacao.js`, `Conciliacao.jsx`, `Painel.jsx`):

### Dashboard usa:
- `v_saldos_fundos_competencia` — saldo por fundo (requer `lancamentos` + `fundos` + `serie_historica_resumo`).
- `v_resultado_liquido` — resultado da competência (requer `lancamentos` aprovados).
- `v_serie_historica` — evolução histórica (requer `serie_historica_resumo`).
- `v_cobertura_competencias` — quais competências têm dados (requer lançamentos e aplicações).
- `v_pendencias_resumo` — pendências abertas (requer `pendencias`).

### Extratos Analíticos usam:
- `lancamentos` diretamente, filtrado por `condominio_id`, `competencia_id`, `fundo_id`, `codigo_conta`, `historico`.
- `documentos` e `anexos` para comprovantes.
- `v_documentos_competencia` para visualização agregada.
- `pendencias` para itens em aberto.

**Conclusão:** outubro não aparece porque não há lançamentos nem séries para outubro. Não é problema de filtro nem de permissão: o dado simplesmente não existe nas tabelas de destino.

---

## 4. Pendências de classificação

O extrato XLS gerou 239 linhas com código de conta não mapeado (`desconhecido`), das quais 38 foram registradas como pendências de classificação. Essas linhas estão preservadas em `processamento_itens` com `fundo_sugerido_id IS NULL` e não avançaram para staging.

**Não aproximar esses dados como confirmados.** Cada desconhecido requer:
- Mapeamento da conta para `contas_origem` (se existir no plano de contas).
- Ou criação de nova conta de origem (requer aprovação de síndico/auditor).
- Ou descarte explícito com justificativa.

O balancete (73 linhas), despesas locais (114) e BTG (90) estão classificados como **inferidos** — não devem ser promovidos a lançamentos sem decisão humana, pois não há validação cruzada com documentos de origem (extrato).

---

## 5. Divergências identificadas

| Item | Extrato (código mapeado) | Extrato (não mapeado) | Balancete | Despesas locais | BTG |
|---|---|---|---|---|---|
| Linhas extraídas | 544 | 239 | 73 | 114 | 90 |
| Status | Pendentes (38 códigos) | Pendentes | Inferido | Inferido | Inferido |
| Pode virar lançamento? | Após mapeamento + aprovação | Não, sem mapeamento | Não, sem aprovação | Não, sem aprovação | Não, sem aprovação |

Divergências a serem tratadas na próxima fase (não agora):
- Saldos do balancete vs. somas do extrato (não calculadas nesta etapa).
- Remessas de numerário vs. caixa local (não vinculadas).
- Aplicações BTG vs. lançamentos de conta corrente (não vinculadas).

---

## 6. Compatibilidade DEV × Local

| Item | DEV | Local |
|---|---|---|
| Estrutura `processamento_documentos`/`processamento_itens` | Aplicada (E6.6.2) | Não aplicada (não está no Local) |
| 4 documentos de outubro | Carregados | Não carregados |
| Migrations | 63 aplicadas | 63 aplicadas (base) |
| Funções RPC | Igual (exceto processamento) | Igual |
| Views agregadas | Igual | Igual |
| Policies RLS | Igual | Igual |
| Contas mapeadas do Quinta da Niágara | 19 ativas | 133 ativas (dados reais) |

**Para reproduzir no Local:** aplicar as 2 migrations de processamento, carregar os 4 documentos de outubro e reexecutar o processamento. Não há necessidade de alterar migrations existentes.

---

## 7. Riscos de duplicidade

- O extrato XLS já foi processado com hash `3a70caa8f5d9...`. O processamento é idempotente por `(fonte_id, parser_versao, tipo_processamento)`; reprocessar não duplica itens.
- As 38 pendências de classificação já existem em `pendencias` com `staging_referencia` vinculada ao processamento. Reprocessar não duplica pendências.
- Não há lançamentos em outubro, portanto não há risco de lançamentos duplicados.
- Importação futura deve usar a mesma chave de hash e não duplicar itens já processados.

---

## 8. Plano recomendado de implementação (próxima fase)

**Fase A — Mapeamento de contas (decidido pelo usuário):**
1. Revisar os 239 códigos não mapeados do extrato.
2. Mapear códigos existentes em `contas_origem` ou criar novas contas (requer decisão de síndico/auditor).
3. Reprocessar o extrato com `forcar=true` para gerar novas pendências/itens conforme mapeamento atualizado.

**Fase B — Aprovação de staging (decidida pelo usuário):**
1. Decidir quais itens extraídos (reconhecidos e inferidos com confiança adequada) promovem para staging.
2. Chamar `fn_aprovar_staging` com `p_staging_ids` explícitos — **apenas após decisão humana**.
3. Verificar lançamentos criados em `lancamentos`.

**Fase C — Compilação (próxima etapa E6.6.4+):**
1. Implementar `fn_compilar_competencia` (não existe ainda).
2. Calcular série histórica, balancete composição, caixa local, aplicações financeiras.
3. Validar contra os documentos originais (saldos, totais por competência).

**Fase D — Conciliação (próxima etapa E6.6.4+):**
1. Estender `fn_reconciliar_competencia` para consumir os novos blocos.
2. Comparar extrato × balancete × despesas locais × BTG.
3. Exibir divergências com evidências; não aprovar automaticamente.

---

## 9. Critérios de aceite (para aprovação da próxima fase)

- [ ] Extrato de outubro com contas mapeadas vira lançamentos aprovados.
- [ ] Códigos não mapeados permanecem como pendências, não como lançamentos.
- [ ] Dashboard exibe outubro/2026 após compilação.
- [ ] Extratos Analíticos exibem lançamentos de outubro.
- [ ] Reprocessamento do extrato não duplica lançamentos nem pendências.
- [ ] Isolamento multitenant mantido (A/B/C não veem dados do Quinta da Niágara).
- [ ] Nenhum dado financeiro registrado neste relatório de diagnóstico.

---

## 10. Conclusão

**Classificação: APROVADA COM RESSALVAS.**  
A causa da ausência de outubro no Dashboard é conhecida e documentada: o fluxo foi interrompido propositalmente entre extração e staging, conforme escopo da E6.6.2. Não há perda de dados; os 4 documentos estão processados e rastreados. O plano de implementação para a próxima fase está definido.

**Não houve alteração indevida em nenhum banco.** Local e PROD permanecem intocados. Nenhum commit, push, deploy ou sincronização Git foi realizado.
