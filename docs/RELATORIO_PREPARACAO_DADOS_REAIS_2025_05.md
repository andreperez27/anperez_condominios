# RELATÓRIO — PREPARAÇÃO DOS DADOS REAIS DE 2025-05 (QUINTA DA NIÁGARA)

**Projeto:** ANPEREZ Condomínios  
**Fase:** Frente C do plano paralelo — auditoria e preparação local  
**Data:** 24/11/2026  
**Classificação:** **APROVADA** para preparação; **carga não autorizada**

> Os valores financeiros reais foram conferidos em `dados_trabalho\json\2025-05\` e permanecem mascarados neste documento (`XX.XXX,XX`), conforme `AGENTS.md`. Nenhum dado real foi gravado em banco.

---

## 1. O que foi validado

Reexecução somente leitura sobre os JSON e PDFs do piloto:

| Verificação | Resultado |
|---|---|
| Lançamentos do extrato | **575** |
| Linhas do arquivo | 584 (2 cabeçalhos, 4 totais, 0 não interpretadas) |
| Créditos / débitos | **XX.XXX,XX / XX.XXX,XX** — equação fecha |
| Saldo inicial → saldo final | **XX.XXX,XX → XX.XXX,XX** — equação fecha |
| Caixa local | **XX.XXX,XX** crédito e débito, saldo **0,00** — equação fecha |
| Consolidado | 586 = 575 + 4 + 1 + 6; `consolidado_duplica_extrato = false`; 0 registros artificiais |
| Reconhecimento original | 65 CONFIRMADO, 510 PROVAVEL, 0 AMBÍGUO, 0 DESCONHECIDO |
| Pacote derivado E5.2E | 366 INFERIDO, 209 AMBÍGUO, 0 RECONHECIDO, **0 elegíveis para carga** |
| Duplicatas | 0 |
| Candidatos a transferência | 3, nenhum confirmado |
| Hashes dos 4 documentos originais | **4/4 íntegros** |
| Hashes dos 6 JSON | **6/6 idênticos** aos registrados |

## 2. Origem e situação dos dados

- **Dados financeiros originais:** extratos XLS, balancete PDF, caixa local PDF e planilha-resumo XLSX em `dados_trabalho/documentos/2025-05/` e na origem somente leitura.
- **Dados importados/preparados:** JSON em `dados_trabalho/json/2025-05/` (não versionados).
- **Dados conciliados:** resumo financeiro por fundo e caixa local, já validados.
- **Classificações analíticas:** 366 inferidas e 209 ambíguas — **não confirmadas**.
- **Decisões humanas:** 37 da proposta E5.2D e 11 do dossiê E5.2F (inclusive DEC-07), todas pendentes.

## 3. Caminho seguro para o Dashboard

O painel lê `v_saldos_fundos_competencia` (de `serie_historica_resumo` + fontes `balancete`) e `v_caixa_local` (de `caixa_local_competencia`). Essas superfícies **não dependem de `lancamentos`** e, portanto, podem expor saldos conciliados sem promover classificações.

`promocao.py` já grava apenas `serie_historica_resumo`, `balancete_composicao`, `caixa_local_competencia`, `status_competencia` e o status das fontes — **não toca** `lancamentos`, `lancamento_rubrica`, `staging_lancamentos` e não chama `fn_aprovar_staging`.

### Plano de carga local (proposto, NÃO executado)

1. Recalcular 4/4 hashes dos documentos e 6/6 hashes dos JSON; abortar se divergirem.
2. Exigir 575 lançamentos, equações fechando, 0 duplicatas, 0 elegíveis e decisões pendentes preservadas.
3. Registrar `fontes_importacao` para balancete e caixa local do condomínio correto (unicidade por `(condominio_id, hash, layout)`).
4. Gravar, em transação única: +1 competência 2025-05, +5 linhas de `serie_historica_resumo` (4 fundos + linha de comparação), +N de `balancete_composicao`, +1 `caixa_local_competencia`, +2 `status_competencia`, 2 atualizações de fonte.
5. Verificar pós-carga: `lancamentos` inalterado, `staging_lancamentos` vazio, nenhuma nova decisão/classificação.
6. Critérios de aceite: hashes idênticos, equações fechando, soma dos fundos = saldo final, 0 promoções. Qualquer divergência → rollback.

## 4. Estado atual do banco local

- 2 condomínios, 2 competências (ambas 2026-10), 14 lançamentos **sintéticos**, `staging_lancamentos = 0`, `fontes_importacao = 2`.
- **Não existe competência 2025-05 nem dado real carregado.** Por isso o Dashboard não pode exibir os valores reais enquanto a carga local autorizada não for executada.

## 5. Falhas preexistentes e pendências

- 7 falhas conhecidas em `dashboard_etapa_c.test.jsx` (rótulo "BTG" × "BANCO EXEMPLO") — não alteradas.
- Fórmulas da planilha-resumo sem cache.
- 37 + 11 decisões humanas pendentes; nenhuma promoção automática.
- 3 pares de transferência e associação BENFEITORIAS permanecem como hipóteses.

## 6. Confirmações

Nenhuma chamada a `fn_aprovar_staging`, nenhuma importação definitiva, nenhuma alteração em banco local/remoto, classificação, decisão humana ou Storage. Nenhum commit/push/deploy.

**PARE — aguardando autorização expressa para qualquer carga.**
