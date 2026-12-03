# RELATÓRIO — AUDITORIA COMPARATIVA DO DASHBOARD (PDF 16/11/2026 × estado atual)

**Projeto:** ANPEREZ Condomínios  
**Data:** 24/11/2026  
**Modo:** somente leitura. Nenhum código, banco, migration, importação ou classificação foi alterado.  
**Referência visual:** `C:\Users\andre\Downloads\ANPEREZ Condominios.pdf` (4 páginas, gerado em 16/11/2026 às 20:06, competência outubro/2026).

> Valores financeiros reais do PDF são mascarados neste arquivo versionado (`XX.XXX,XX`), conforme `AGENTS.md`. A referência integral está no PDF local.

---

## 1. Classificação da causa

**Causa principal: perda dos dados locais de apoio ao Dashboard, não remoção de componentes.**

O PDF de 16/11 foi gerado com dados reais de outubro/2026 carregados no banco **local**. O banco local atual contém apenas **fixtures sintéticas criadas em 24/11/2026 às 21:22:10 UTC** — mesma marca temporal para competências, fontes, lançamentos, conciliações, `status_competencia` e `serie_historica_resumo`. As tabelas que alimentam saldos (`serie_historica_resumo` com competência 2026-10), `balancete_composicao`, `caixa_local_competencia` e `aplicacao_financeira_competencia` estão **vazias** para essa competência.

Em paralelo, existe um **segundo fator de apresentação**: a conta de teste `auditor@condA.test` enxerga apenas o condomínio sintético "Condominio Residencial de Testes B" (sem dados), enquanto a conta real `auditor@niagara.perez` enxerga corretamente "Residencial Quinta da Niágara". A seleção automática ingênua (`lista[0]` de `v_meus_condominios`, sem `ORDER BY`) pode abrir o painel no condomínio vazio — isso explica "sem competência selecionada" e "sem conciliação", mas **não** explica a ausência dos saldos do PDF.

---

## 2. Evidências do banco local (somente SELECT)

| Objeto | Estado atual | Consequência |
|---|---|---|
| `condominios` | 2: Quinta da Niágara (`11111111-…`) e Testes B (`99999999-…`) | Dois contextos possíveis |
| `competencias` | 2 linhas, ambas 2026-10, criadas em 24/11 21:22:10 | Competência existe, mas foi recriada |
| `fontes_importacao` | 2 linhas sintéticas (`extrato_ficticio_*.xls`), `status = detectado` | Nenhuma fonte `balancete` ou `caixa_local` |
| `lancamentos` | 14 linhas sintéticas, valores ≈ XX.XXX,XX no total | Não são os lançamentos reais do PDF |
| `serie_historica_resumo` | 2 linhas-resíduo de 2020-01 ("MATRIZ ALIAS 1/2") | `v_saldos_fundos_competencia` não produz linha para 2026-10 |
| `balancete_composicao` | 0 linhas | Grafico de despesas por categoria não tem dado |
| `caixa_local_competencia` | 0 linhas | Card de despesas locais inexistente |
| `status_competencia` | 1 linha: `extrato = importado` (fixture) | Balancete/caixa não constam como importados |
| `conciliacoes` | 2 linhas sintéticas (divergente/conciliado) | Diferente das conciliações reais do PDF |
| `v_saldos_aplicacoes` | 2 aplicações com `saldo_atual = NULL` | "sem extrato recebido até agora" |
| `v_pendencias_resumo` | 0 linhas | PDF mostrava 7 pendências |
| `v_meus_condominios` para `auditor@niagara.perez` | 1 linha: Quinta da Niágara | ID correto; problema não é mapeamento de condomínio |
| `v_meus_condominios` para `auditor@condA.test` | 1 linha: Condomínio de Testes B | Sessão de teste abre painel vazio |

---

## 3. Matriz de rastreamento dos cards

| Card do PDF | Componente | Consulta / função | View/tabela | Dados hoje | Motivo da ausência |
|---|---|---|---|---|---|
| Saldo total | `CartaoSaldoTotal.jsx` | `saldoTotalDoMes` (`lib/painel.js`) | `v_saldos_fundos_competencia` ← `serie_historica_resumo` | nenhum para 2026-10 | Sem fonte `balancete` e sem série histórica da competência |
| Saldos por fundo | `CartaoFundo.jsx` | `usePainel` → `v_saldos_fundos_competencia` | `serie_historica_resumo` | 0 linhas | Mesma causa; `fundosVisiveis()` não recebe nada |
| Aplicação financeira | `CartaoContaInvestimento` em `Dashboard.jsx` | `usePainel` → `v_saldos_aplicacoes` | `aplicacao_financeira_competencia` | 2 linhas com `saldo_atual = NULL` | Posição da competência não carregada |
| Receitas ordinárias | `CardIndicador` | `fn_resumo(...,'fundo')` / `v_resultado_liquido` | `lancamentos` | 14 lançamentos sintéticos | Dados reais substituídos por fixture |
| Despesas ordinárias | `CardIndicador` | idem | `lancamentos` | idem | idem |
| Despesas locais | `CartaoFundo`/`caixaLocal` | `usePainel` → `v_caixa_local` | `caixa_local_competencia` | 0 linhas | Tabela vazia |
| Resultado ordinário | `CardIndicador` | `variacaoDoMes` / `v_resultado_liquido` | `lancamentos` | fixture | Mesma causa |
| Variação do saldo | `CartaoVariacao.jsx` | `variacaoDoMes` | saldos + caixa + aplicações | sem base | Componente preservado; faltam entradas |
| Evolução histórica | `GraficoLinha.jsx` | `evolucaoDoSaldo` | `v_serie_historica` | 2 linhas de 2020-01 | Série real não está carregada |
| Despesas por categoria | `GraficoBarra.jsx` | `despesasPorCategoria` | `v_balancete_composicao` ← `balancete_composicao` | 0 linhas | Tabela vazia; card é ocultado pelo gate |
| Situação das conciliações | `Dashboard.jsx` + `Badge` | `v_conciliacao_detalhe` | `conciliacoes` | 2 fixtures | Conciliações reais ausentes |
| Alertas | `Dashboard.jsx` | `conciliacoesDivergentes` + `semFonte` | `v_conciliacao_detalhe` | fixture divergente | Não reflete o PDF |
| Pendências de análise | `v_pendencias_resumo` | `usePainel` | `pendencias` | 0 linhas | PDF mostrava 7 |
| Cobertura documental | `PainelEnvioDocumentos`/checklist | `v_documentos_competencia`, `v_cobertura_competencias` | `fontes_importacao` | 4 fontes `sem_fonte` | Nenhum balancete/caixa recebido |

---

## 4. Auditoria do frontend

| Item | Resultado |
|---|---|
| Componentes preservados | `CartaoSaldoTotal`, `CartaoFundo`, `CartaoVariacao`, `GraficoLinha`, `GraficoBarra`, `CardIndicador`, `Badge`, `Tabela`, `SeletorCompetencia` — **nenhum removido** |
| Componentes substituídos | Nenhum indicador foi substituído. `ExtratoAbas.jsx` foi **acrescentado** ao painel; não substitui cards |
| Consultas alteradas | Nenhuma consulta de indicador foi alterada; `usePainel.js` continua com as mesmas 11 consultas e o gate `fn_resumo` |
| Campos que deixaram de ser consumidos | Nenhum. `aplicacao_nome` passou a ser consumido (antes havia rótulo fixo "BANCO EXEMPLO") |
| Condições que passaram a ocultar cards | `mesIncompleto` (preexistente no working tree) evita "sem movimento" quando falta balancete/caixa — não oculta cards por si só; `despesasPorCategoria` permanece com gate de dados vazios |
| Seleção de condomínio | Alteração recente ordena a lista e preserva a última escolha; com usuário real (um condomínio) não altera o resultado. Com usuário de teste, agora tende a escolher "Condominio Residencial de Testes B" por ordem alfabética — ainda vazio |

**Conclusão do front:** as alterações recentes não removeram lógica de indicador. O problema é de **dados ausentes no banco local** e, para sessões de teste, de **contexto de condomínio**.

---

## 5. Investigação da seleção

- Condomínio correto do PDF: `11111111-1111-1111-1111-111111111111` (Quinta da Niágara).
- Usuário real `auditor@niagara.perez` → `v_meus_condominios` devolve exatamente esse condomínio. ✅
- Competência outubro/2026 existe: `bf34b743-76ca-470d-aa39-85b935c4dacc`. ✅
- A consulta do front usa o `competencia.id` do contexto, nunca converte `"AAAA-MM"` em UUID por suposição. ✅
- O frontend **não** trata ausência de conciliação como ausência de dados: o badge "sem conciliação" é calculado à parte (`temConciliacoes`). O que faz os cards ficarem vazios é a ausência de `v_saldos_fundos_competencia`, `v_caixa_local` e `v_balancete_composicao`. ⚠️

---

## 6. Plano de recuperação (sem execução nesta etapa)

1. **Restaurar dados locais de 2026-10** a partir de backup anterior a 24/11/2026 21:22:10, ou executar a carga local proposta na Frente C usando os JSON/PDF íntegros de `dados_trabalho/json/2025-05/` e os arquivos de 2026-10 da origem (com autorização expressa).
2. Validar, após a restauração: `serie_historica_resumo` com 4 fundos + linha de total, `balancete_composicao`, `caixa_local_competencia`, `aplicacao_financeira_competencia`, `status_competencia` e `fontes_importacao` com `balancete`/`caixa_local` `importado`.
3. Confirmar no navegador com a conta real `auditor@niagara.perez` e competência 2026-10; comparar com o PDF sem alterar expectativas de testes.
4. Manter as quatro abas do Extrato e a correção do rótulo da conta de investimento já implementadas.
5. Não promover classificações, não chamar `fn_aprovar_staging`, não tocar no Supabase remoto.

---

## 7. Confirmações

Nenhum arquivo de código foi alterado nesta auditoria; nenhum SQL de escrita, migration, importação, alteração de classificação ou decisão; nenhum commit/push/deploy. `docs/DIARIO_DE_BORDO.md` preservado.

**PARE — aguardando autorização para a recuperação dos dados.**
