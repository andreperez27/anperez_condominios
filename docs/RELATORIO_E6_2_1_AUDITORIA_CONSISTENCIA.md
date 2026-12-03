# E6.2.1 — Auditoria de consistência financeira, Dashboard e Etapa C

**Data:** 26/11/2026 · **Tipo:** auditoria somente leitura · **Referências:** `docs/diario-de-bordo/2026-11-25.md` e `docs/diario-de-bordo/2026-11-26.md`.

> Valores reais do condomínio são mascarados neste documento (`XX.XXX,XX`). Nenhuma fonte de dado foi alterada.

## 1. Classificação final

**APROVADA COM RESSALVAS.** Os valores do Dashboard foram preservados, não houve dupla contagem das aplicações BTG, a Etapa C preserva os lançamentos sem classificação e nenhuma escrita foi realizada nos bancos. A diferença de `R$ XXX,XX` entre a subtração direta e o resultado informado é **numericamente atribuível a uma linha específica**, mas **não é produzida por nenhuma regra implementada**; por isso fica registrada como **pendente de esclarecimento**, sem presumir erro.

## 2. Resumo executivo

- `v_resultado_liquido` devolve, para 2026-10: créditos `XX.XXX,XX`, débitos `XX.XXX,XX`, resultado `XX.XXX,XX`, `qtd_lancamentos=778`, `transferencias_pendentes=0`, `transferencias_confirmadas=0`, `suprimido=false`.
- O resultado da view é exatamente `créditos − débitos`; não existe ajuste, filtro por conta, dedução de transferência ou influência do BTG no cálculo.
- A diferença citada (`R$ XXX,XX`) equivale à única linha de valor `XXX,XX` do arquivo: código `1723`, histórico `REPOSICAO DE CAIXA LOCAL`, débito, `linha_origem=484`, data 13/10/2026.
- BTG está em tabela própria e em bloco separado na tela; não entra nos créditos/débitos da administradora.
- A Etapa C lista os 778 lançamentos, inclusive os 778 sem classificação e os 234 com código não mapeado, sem alterar valores.

## 3. Memória de cálculo — outubro/2026

| Indicador | Fonte | Composição |
|---|---|---|
| Créditos (Extrato/Consolidado) | `v_resultado_liquido` | soma de `l.valor` com `tipo_movimento='credito'`, `status='ativo'` |
| Débitos (Extrato/Consolidado) | `v_resultado_liquido` | soma de `l.valor` com `tipo_movimento='debito'`, `status='ativo'` |
| Resultado (Extrato/Consolidado) | `v_resultado_liquido` | `créditos − débitos`, com supressão por limiar quando aplicável (aqui não suprimido) |
| Saldos por fundo (Analítico) | `v_saldos_fundos_competencia` | soma das linhas de fundo de `serie_historica_resumo` do balancete; linha `total` = soma dos fundos |
| Administradora (card) | `usePainel.saldoTotal.administradora` | `total.saldo_final` da view de saldos |
| Aplicações (card) | `usePainel.saldoTotal.aplicacoes` | soma de `saldo_atual` das aplicações com posição do mês |
| Saldo total geral | `usePainel.saldoTotal.total` | `administradora + aplicações` |
| Variação do saldo no mês | `variacaoDoMes` | `créditos − débitos` da view de saldos; decomposta em ordinário, extraordinário e movimentações |

Conferência direta (valores mascarados):

```
créditos − débitos = resultado
XX.XXX,XX − XX.XXX,XX = XX.XXX,XX   (view e front)
```

`v_saldos_fundos_competencia` (linha `total`) repete créditos e débitos da view de resultado e traz saldo final `XX.XXX,XX`. `v_saldos_aplicacoes` traz saldo anterior `XX.XXX,XX`, aportes `XX.XXX,XX`, resgates `XX.XXX,XX`, rendimento `XX,XX` e saldo final `XX.XXX,XX`. O saldo total geral exibido é `administradora + aplicações`, sem subtrair novamente as transferências.

## 4. A diferença de `R$ XXX,XX`

Investigação:

1. **Critérios do resultado líquido:** não há critérios diferentes. A definição instalada de `v_resultado_liquido` calcula `resultado = creditos - debitos`. `transferencias_pendentes` e `transferencias_confirmadas` são colunas informativas, **não** descontadas do resultado.
2. **Contas/categorias excluídas:** nenhuma. Não há `WHERE codigo_conta <> ...` na view; todas as linhas `status='ativo'` entram.
3. **Aplicações BTG:** não influenciam créditos, débitos ou resultado — vivem em `aplicacao_financeira_competencia` e são lidas por `v_saldos_aplicacoes`.
4. **Transferências:** `transferencias_internas` não tem linhas em 2026-10; as duas colunas de transferência da view são zero.
5. **Ajuste/filtro específico:** nenhum na view, nas funções do painel ou nos componentes. `fn_resumo` usa `LEFT JOIN` com classificação, mas não é fonte do resultado do Consolidado e não foi chamado nesta auditoria (ele grava em `acesso_log`).
6. **Valores exibidos x views:** `usePainel` lê `v_resultado_liquido` com `lerView` e filtra por `condominio_id`; `totais.resultado` é exatamente `resultadoLinha.resultado`.Não há reconciliação divergente entre front e view.

**Origem numérica da diferença:** a única linha de valor `XXX,XX` em 2026-10 é o débito `1723 / CAIXA LOCAL`, histórico `REPOSICAO DE CAIXA LOCAL`, `linha_origem=484`, fonte `extrato_2026-10.xls`. Ela está `ativa` e é incluída em `débitos`. Se esse débito fosse excluído, `créditos − (débitos − XXX,XX)` produziria exatamente o resultado informado. O script diagnóstico `scripts/diagnostico/analise_estrutural_quinta_niagara.py` classifica esse histórico como `CAIXA_LOCAL` (não como despesa), mas **essa classificação não é usada por nenhuma view financeira**.

**Conclusão:** a diferença é explicável pela presença dessa linha, porém **não há regra implementada que a exclua do resultado**. Portanto, o valor informado não é reproduzível pelo código atual. Registrado como **pendente de esclarecimento**, sem tratar como erro e sem alterar nada.

## 5. Matriz de consistência

| Tela / indicador | Origem | Valor conferido | Situação |
|---|---|---|---|
| Consolidado — créditos/débitos/resultado | `v_resultado_liquido` | igual à view | coerente |
| Analítico — saldos por fundo e total | `v_saldos_fundos_competencia` | total `XX.XXX,XX`; créditos/débitos iguais aos do Consolidado | coerente |
| Analítico — bloco BTG | `v_saldos_aplicacoes` | saldo final `XX.XXX,XX`, separado | coerente |
| Dashboard — saldo total geral | `saldoTotalDoMes` | administradora + aplicações | coerente |
| Dashboard — variação | `variacaoDoMes` | créditos − débitos da view de saldos | coerente |
| Extrato detalhado | `v_lancamentos_com_documentos` | 778 linhas, todas `SEM_DOCUMENTO` | coerente |

Não foi encontrada divergência entre os valores retornados pelas views e o que os componentes leem.

## 6. Auditoria BTG

- Aportes, resgates/retiradas, rendimentos e saldo final estão em `aplicacao_financeira_competencia` e `v_saldos_aplicacoes`; a equação fecha (`saldo anterior + aportes + rendimentos − retiradas = saldo final`).
- As movimentações BTG **não** entram em `v_resultado_liquido` nem nos créditos/débitos do Analítico; o bloco da tela é separado e o saldo total geral os soma uma única vez.
- Rótulos do Analítico: "Aportes da administradora", "Retiradas para a administradora", "Rendimento" — coerentes com a regra. **Ressalva:** o cartão do Dashboard mantém os rótulos antigos "Aportes" e "Resgates"; a proposta de renomeação não foi aplicada.
- Coerência Dashboard/Consolidado/Analítico preservada; nenhuma dupla contagem detectada.

## 7. Auditoria da Etapa C

- Migration `20261126000200` instalada: a view por lançamento expõe `classificacao_pendente` e `conta_mapeada` (colunas confirmadas no catálogo).
- `usePainel` lê a view e agrupa por conta; `ExtratoTela` mostra os dois blocos financeiros, o saldo total geral e a tabela detalhada.
- Contagens em 2026-10: 778 lançamentos na view; **778** com `classificacao_pendente`; **544** com `conta_mapeada`; **778** sem documento. `lancamento_rubrica` está vazio — nenhuma classificação promovida.
- Códigos não mapeados aparecem no grupo "Sem conta mapeada"; valores e subtotais vêm de `l.valor`, não de classificação.
- Ausência de documento é exibida como ação "anexar", não como irregularidade; o indicador de classificação pendente é distinto e separado.
- Nenhuma regra da Etapa C altera saldo, valor ou total.

## 8. Divergências conhecidas

| Item | Evidência | Interferência |
|---|---|---|
| Conta `15500` | 5 débitos somando `XX.XXX,XX`; diferença de `XX,XX` na linha ISS NF 32 | Já incluída nos totais; não corrigida |
| BTG 2025-07 | Saldo final de 2025-06 `XX.XXX,XX`; saldo anterior de 2025-07 `XX.XXX,XX` | Divergência de `XX,XX` preservada, sem correção |
| 2026-04 / 2026-05 | Divergências de `XX.XXX,XX` na comparação com `planilha_resumo.xlsx` | Registradas, sem alteração |
| 2 pendências fixture | Condomínio `1111…`, competência 2026-10, sem `lancamento_id`/`fonte_id`, criadas em 25/11 | Aparecem em `v_pendencias_resumo`; **não** afetam indicadores financeiros |

## 9. Auditoria do Git

- Branch `main`; HEAD local `3e3b5fe`; `origin/main` = `94569ae` (`Create main.yml`); merge-base `ddaf8ef`.
- Situação: `ahead 51, behind 1`. Os 51 commits locais são works de front, migrations, auditorias e diários; o commit remoto ausente é apenas `Create main.yml`.
- Arquivos modificados/não rastreados relevantes: `iniciar-local.bat` modificado de etapa anterior (não tocado nesta auditoria), `docs/diario-de-bordo/2026-11-23.md` e vários documentos/ scripts antigos ainda não versionados.
- Risco: eventual sincronização exigiria integrar o commit remoto (`Create main.yml`); como ele toca apenas workflow do GitHub, o risco de conflito com os arquivos financeiros é baixo, mas **nenhum merge, rebase, reset, commit ou push foi executado**.

## 10. Riscos e pendências

- Pendente de esclarecimento: resultado informado `XX.XXX,XX` não reproduzível pelas regras implementadas; linha `1723 / REPOSICAO DE CAIXA LOCAL` é a candidata numérica.
- Rótulo "Resgates" no cartão do Dashboard ainda pode ser confundido com resgates internos entre fundos.
- Divergências conhecidas permanecem registradas e sem correção.
- Publicação remota, migrations e carga dos demais extratos continuam bloqueadas.

## 11. Recomendações para a próxima fase

1. Confirmar com o usuário se o resultado desejado deve excluir a reposição de caixa local; só após decisão, avaliar alteração de regra — **não** nesta etapa.
2. Renomear os rótulos do cartão do Dashboard para "Aportes da administradora" e "Retiradas para a administradora", se autorizado.
3. Manter a tabela de movimentações da aplicação em seção própria, separada do Extrato Analítico, quando implementada.
4. Antes de qualquer sincronização, inspecionar `Create main.yml` e decidir a estratégia de integração, sem descartar trabalho local.
5. Preservar os diários e os dumps; não publicar dados reais no repositório.

**PARE — aguardando avaliação e autorização da próxima etapa.**
