# E6.2.2 — Investigação da reposição do caixa local

**Data:** 26/11/2026 · **Tipo:** auditoria somente leitura · **Referências:** diários de 25/11 e 26/11, `RELATORIO_E6_2_1_AUDITORIA_CONSISTENCIA.md`, relatórios da E6.1 e documentos originais.

> Valores reais são mascarados (`XX.XXX,XX`). A evidência completa, com valores e linhas, está em `dados_migracao_niagara/08_relatorios/E6_2_2_evidencias_caixa_local.json` (pasta ignorada pelo Git). Nenhum dado foi alterado.

## 1. Classificação final

**APROVADA COM RESSALVAS.** A investigação encontrou contrapartida documental sistemática: os débitos bancários `1723 / REPOSICAO DE CAIXA LOCAL` correspondem, na mesma data e valor, a créditos `REMESSA DE NUMERARIO P/ DESPESAS LOCAIS` no demonstrativo de caixa local. Isso caracteriza **transferência interna entre a conta bancária e o caixa local**, e não despesa operacional no momento da saída bancária. A despesa operacional ocorre depois, no caixa local. Nenhuma regra foi implementada e o lançamento de outubro permanece como está.

## 2. Evidências do lançamento de outubro/2026

| Fonte | Evidência |
|---|---|
| Extrato `extrato_2026-10.xls`, linha 484 | `1723 \| CAIXA LOCAL \| 13/10/2026 \| REPOSICAO DE CAIXA LOCAL \| XXX,XX \| 0,00` — débito bancário |
| RESUMO do próprio extrato | O débito entra em `DÉBITO TOTAL` junto dos demais; o arquivo fecha com saldo final `XX.XXX,XX` |
| Balancete `balancete_2026-10.pdf` | Não traz linha própria de caixa local no `RESUMO FINANCEIRO`; `saldo_caixa_local = 0,00`; débitos da Conta Condomínio `XX.XXX,XX`, iguais aos do extrato |
| Demonstrativo `despesas_locais_2026-10.pdf`, linha 13/10 | `REMESSA DE NUMERARIO P/ DESPESAS LOCAIS 0,00 XXX,XX` — crédito no caixa local, **mesma data e mesmo valor** |
| Demonstrativo `despesas_locais_2026-10.pdf`, linha 13/10 | `CONTRATAÇÃO DE CAÇAMBA PARA A REFORMA DAS ... XXX,XX` — débito no caixa local, também em 13/10 |
| Banco de dados | `lancamentos` com o débito `1723`; `caixa_local_competencia` com `creditos_remessas` e `debitos_despesas` iguais (`XX.XXX,XX`) e `saldo_final = 0,00`; `v_resultado_liquido` inclui o débito bancário |
| Contrapartida contábil | **Há contrapartida documental** (remessa no caixa local). **Não há** registro em `transferencias_internas` — nenhuma transferência foi confirmada |
| Consideração como despesa | Sim: o balancete e `v_resultado_liquido` tratam o débito bancário como saída da Conta Condomínio; a despesa propriamente dita aparece no caixa local |

Cadeia observada: **banco (débito XXX,XX) → caixa local (crédito XXX,XX) → caixa local (débito XXX,XX em despesa de caçamba)**. As duas pontas da transferência estão em documentos diferentes; o Demonstrativo de caixa local fecha com saldo zero.

## 3. Matriz histórica — 18 competências

Critério de correspondência adotado: **mesma data + mesmo valor + histórico de reposição/remessa**. Não foi associado registro apenas por valor igual.

| Competência | Ocorrências `1723` (débito) | Período | Contrapartida no caixa local | Referência no balancete | Situação |
|---|---:|---|---|---|---|
| 2025-05 | 3 | 14 a 28/05 | 3 remessas, data/valor iguais | sem linha própria; saldo caixa 0 | comprovada |
| 2025-06 | 4 | 04 a 24/06 | 4 remessas iguais | idem | comprovada |
| 2025-07 | 2 | 10 e 24/07 | 2 remessas iguais | idem | comprovada |
| 2025-08 | 10 | 06 a 28/08 | 10 remessas iguais (2 com histórico `REMESSA DE NUMERARIO...` no banco) | idem | comprovada |
| 2025-09 | 3 | 01 a 25/09 | 3 remessas iguais | idem | comprovada |
| 2025-10 | 6 | 03 a 28/10 | 6 remessas iguais (1 com histórico `REMESSA DE NUMERARIO...`) | idem | comprovada |
| 2025-11 | 1 | 03/11 | 1 remessa igual | idem | comprovada |
| 2025-12 | 3 | 01 a 22/12 | 3 remessas iguais | idem | comprovada |
| 2026-01 | 3 | 14 e 22/01 | 3 remessas iguais | idem | comprovada |
| 2026-02 | 7 | 02 a 24/02 | 7 remessas iguais | idem | comprovada |
| 2026-03 | 1 | 05/03 | 1 remessa igual | idem | comprovada |
| 2026-04 | 11 | 06 a 30/04 | 11 remessas; par duplicado de `XXX,XX` em 10/04 e um `ESTORNO DE COMPROVANTE` de `XXX,XX` em 14/04 | idem | comprovada, com par duplicado e estorno |
| 2026-05 | 4 | 07 a 25/05 | 4 remessas iguais | idem | comprovada |
| 2026-06 | 2 | 02 e 11/06 | 2 remessas iguais | idem | comprovada |
| 2026-07 | 6 | 01 a 23/07 | 6 remessas iguais | idem | comprovada |
| 2026-08 | 5 | 17 a 28/08 | 5 remessas iguais | idem | comprovada |
| 2026-09 | 2 | 09 e 21/09 | 2 remessas iguais | idem | comprovada |
| 2026-10 | 5 | 13 a 22/10 | 5 remessas iguais | idem | comprovada |

Observações da matriz:

- **79 linhas** com código `1723` ou histórico equivalente; **76** são `REPOSICAO DE CAIXA LOCAL`; 3 usam outras redações (`REMESSA DE NUMERARIO...` no débito bancário e `Devolucao do Caixa Despesas Locais`, crédito `1042`).
- Soma das reposições bancárias (código `1723`, débito) = `XX.XXX,XX`. Soma das remessas registradas em `caixa_local_competencia` = `XX.XXX,XX`; a diferença de `XXX,XX` em 2026-04 é o `ESTORNO DE COMPROVANTE DE DESPESA`, não uma reposição sem contrapartida.
- Em **17 de 18 competências** a soma por competência é exatamente igual. Em 2026-04 há duas linhas idênticas em 10/04 no extrato e duas remessas idênticas no caixa local — a correspondência individual é **ambígua** (documentada em `QUALIDADE_DADOS.md` como duplicata no arquivo de origem).
- A devolução de caixa em 2026-04 (`1042`, crédito bancário `XXX,XX` em 13/04) tem contrapartida no caixa local em **14/04** (`DEVOLUCAO DO CAIXA DESPESAS LOCAIS`, débito), com data divergente em um dia — classificada como **provável**, não comprovada na mesma data.
- Nenhuma correspondência foi inferida apenas por valor igual.

## 4. Correspondências com caixa local e balancetes

- `caixa_local_competencia`: 18 linhas (uma por competência), todas com `saldo_final = 0,00` e `saldo_balancete = 0,00`; `creditos_remessas = debitos_despesas` em todas.
- `serie_historica_resumo`: **nenhuma linha** com rubrica/alias contendo "CAIXA"; o balancete não destaca o caixa local no resumo financeiro, apenas informa `saldo_caixa_local = 0,00`.
- `v_caixa_local`: espelha a tabela de apoio; `a_comprovar = 0,00`.
- Não há registro em `transferencias_internas` para essas movimentações; as colunas `transferencias_pendentes`/`transferencias_confirmadas` de `v_resultado_liquido` permanecem zero.

## 5. Regras financeiras atualmente implementadas

| Indicador | Regra | Caixa local entra? |
|---|---|---|
| `v_resultado_liquido` | soma créditos e débitos de `lancamentos` ativos; `resultado = créditos − débitos` | Sim, como débito bancário; não há exclusão de `1723` |
| `v_saldos_fundos_competencia` | soma `serie_historica_resumo` do balancete por fundo | Indiretamente: o débito bancário compõe os débitos da Conta Condomínio |
| `v_caixa_local` | `caixa_local_competencia` (remessas, despesas, saldo) | Sim, em bloco próprio, separado do resultado |
| `v_saldos_aplicacoes` | `aplicacao_financeira_competencia` (BTG) | Não |
| `v_resultado_liquido_por_fundo` / `fn_resumo` | lê `lancamentos`, sem tratar reposição de caixa como transferência | Sim, como débito |

Não existe hoje regra que classifique reposição de caixa como transferência interna; o script `scripts/diagnostico/analise_estrutural_quinta_niagara.py` a rotula como `CAIXA_LOCAL`, mas é diagnóstico e não alimenta views.

## 6. Possíveis tratamentos contábeis

A. **Movimentação financeira bancária:** débito real na conta; deve permanecer rastreável com fonte, hash e linha de origem — é o que existe hoje.

B. **Despesa/receita operacional:** a despesa ocorre no caixa local (ex.: caçamba em 13/10), não no momento da reposição. O balancete atual, porém, já registra a saída bancária como débito da Conta Condomínio.

C. **Transferência interna:** há evidência documental (remessa na mesma data/valor); o modelo já tem `transferencias_internas`, mas nenhum par foi registrado. Uma proposta futura poderia criar a sugestão preservando o lançamento original — **somente com autorização**.

D. **Variação do saldo consolidado:** uma transferência entre conta bancária e caixa local é neutra no patrimônio; descontá-la do resultado bancário e simultaneously incluí-la como despesa do caixa contaria a despesa uma vez, não duas. Hoje ela conta uma vez (no banco) e as despesas do caixa não entram em `v_resultado_liquido`.

## 7. Impacto potencial nos indicadores — simulações

As contas abaixo são **simulações analíticas**, não cálculos implementados:

- **Simulação 1 (exclusão da reposição do resultado bancário):** `resultado_simulado = créditos − (débitos − R$ XXX,XX)`, que reproduz o valor citado na E6.2.1. Isso não altera saldo bancário nem caixa; apenas muda a classificação do resultado operacional.
- **Simulação 2 (registro como transferência interna):** criaria `transferencias_internas` com origem/destino entre Conta Condomínio e caixa local; `transferencias_pendentes`/`confirmadas` deixariam de ser zero. Sem decisão humana, nada disso foi feito.
- **Simulação 3 (soma das despesas do caixa ao resultado):** duplicaria a despesa, pois a saída bancária já está em `débitos`. **Não recomendado.**
- **Simulação histórica:** excluir todas as reposições de `débitos` afetaria as 18 competências; o total simulado é `XX.XXX,XX`, sem recálculo de views.

## 8. Recomendação fundamentada

1. Preservar o lançamento bancário original e sua rastreabilidade — nenhuma exclusão artificial.
2. Registrar a natureza como **transferência interna banco → caixa local**, com base na contrapartida documental, mas **somente após decisão humana**, criando sugestões em `transferencias_internas` sem confirmá-las automaticamente.
3. Manter as despesas do caixa local fora de `v_resultado_liquido` para não duplicar; se o resultado operacional deva incluí-las, excluir a reposição bancária na mesma regra — decisão a ser tomada explicitamente.
4. Tratar os casos ambíguos de 2026-04 (par duplicado e estorno) como pendência separada, sem parear automaticamente.
5. Renomear os rótulos do cartão BTG, conforme recomendação anterior, em etapa própria.

## 9. Pendências que dependem de decisão humana

- Confirmar se a reposição deve ser reclassificada como transferência interna ou mantida como débito operacional do banco.
- Decidir se o resultado informado deve ser recalculado; **não corrigir artificialmente**.
- Decidir o tratamento do par duplicado e do estorno de 2026-04.
- Decidir a criação da tabela de movimentações da aplicação BTG e a renomeação dos rótulos.
- Publicação remota permanece bloqueada.

**PARE — aguardando autorização para qualquer implementação de regra ou correção.**
