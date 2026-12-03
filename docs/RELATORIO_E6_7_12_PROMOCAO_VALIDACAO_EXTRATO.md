# E6.7.12 — Promoção controlada e validação funcional do Extrato

**Data:** 02/12/2026
**Projeto:** Supabase DEV `hjaknwsxarykuvjftbte`. PROD não acessado.
**Classificação: CONCLUÍDA COM RESSALVAS** — critério de sucesso atingido: 429 lançamentos reconhecidos visíveis no Extrato, 146 desconhecidos preservados como pendências e rastreabilidade integral. Ressalvas: duas asserções equivocadas do script de validação foram corrigidas durante a execução e a renderização da interface no navegador não foi acionada (foi validada a camada de views que a alimenta).

---

## 1. Assinaturas conferidas antes da escrita

Consultadas em `pg_proc` no próprio DEV:

| RPC | Parâmetros | Retorno |
|---|---|---|
| `fn_promover_processamento_staging` | `p_processamento_id uuid, p_decisoes jsonb` | `jsonb` |
| `fn_aprovar_staging` | `p_importacao_id uuid, p_staging_ids uuid[], p_decisoes jsonb` | tabela com 5 contagens |
| `fn_compilar_competencia` | `p_competencia_id uuid` | `jsonb` |
| `fn_reconciliar_competencia` | `p_competencia_id uuid` | tabela por fundo |

Nenhum nome ou formato foi presumido.

## 2. Estado inicial (antes da promoção)

| Item | Valor |
|---|---|
| Processamento autorizado | `60ddf88f-…`, parser `2026-12-02.1-e6710`, `processado_com_pendencias` |
| Extraídos / reconhecidos / desconhecidos | 575 / 429 / 146 |
| Inferidos / ambíguos | 0 / 0 |
| Staging / lançamentos | 0 / 0 |
| Pendências | 32 códigos sem mapeamento + 1 `arquivo_ilegivel` do processamento antigo |

Tudo conferiu; não houve divergência que exigisse interrupção.

## 3. Promoção e aprovação

* `fn_promover_processamento_staging(p_processamento_id, p_decisoes => {})` → `promovidos=429`, `pendentes=146`, 429 `staging_ids`, 0 decisões registradas. O staging ficou **somente** com `classificacao_origem='reconhecido'`; nenhum desconhecido entrou.
* `fn_aprovar_staging(p_importacao_id, p_staging_ids, p_decisoes => {})` → `lancamentos_criados=429`, `duplicatas_criadas=0`, `atualizados=0`, `pendencias_criadas=0`.
* Nenhum lançamento com código fora de `contas_origem` foi criado. Staging final: 429 `aprovado`.

## 4. Compilação, reconciliação e totais

* `fn_compilar_competencia` → HTTP 200, `status=compilado`.
* `fn_reconciliar_competencia` → 7 fundos, todos `sem_fonte` — esperado, pois ainda não há balancete de 2025-05.
* Rastreabilidade: 429 `chave_natural` distintas em `lancamentos`, todas presentes no staging; 0 duplicatas.
* **Conferência dos totais (sem forçar fórmulas):**

| Conferência | Resultado |
|---|---|
| Reconhecidos + desconhecidos = RESUMO do extrato | OK (créditos e débitos) |
| Reconhecidos = lançamentos aprovados | OK (créditos e débitos) |
| Lançamentos = série histórica compilada | OK (créditos e débitos) |
| Autoteste do processamento contra o RESUMO | OK, sem `divergencia_resumo_extrato` |

Os totais compilados cobrem somente os 429 reconhecidos; a diferença até o RESUMO integral corresponde exatamente aos 146 desconhecidos. Valores monetários não são reproduzidos neste documento.

## 5. Validação funcional do Extrato

| Verificação | Resultado |
|---|---|
| `v_lancamentos_com_documentos` (condomínio + competência) | **429** |
| `v_resultado_liquido.qtd_lancamentos` | **429** |
| 5 linhas da cópia canônica confrontadas na view | código, data e histórico presentes (datas normalizadas de `dd/mm/aaaa` para ISO) |
| `v_cobertura_competencias` | `importado` + 3 `sem_fonte` (balancete, caixa, aplicação) |
| `fn_indicadores_competencia` | HTTP 200, `estado_analitico=calculado` |
| `v_pendencias` | 179 abertas |
| `v_saldos_fundos_competencia` | 0 linhas — correto: a view exige fonte `balancete`, ainda ausente |

Composição das 179 pendências abertas: **146** `Item aguardando classificacao` (uma por linha desconhecida), **32** `Codigo de conta sem mapeamento` (uma por código) e **1** `arquivo_ilegivel` do processamento `0d606dfc-…`, preservada.

## 6. Dashboard — escopo parcial

Verificado que não há dados de `balancete_composicao`, `caixa_local_competencia` nem `aplicacao_financeira_competencia` para 2025-05. O Dashboard permanece parcial por desenho; **não é declarado validado**. Nenhum valor ausente foi preenchido com dado fictício.

## 7. Estado final

| Item | Antes | Depois |
|---|---|---|
| Condomínio / membro | inativos | inativos |
| Sessões / refresh tokens | 0 / 0 | 0 / 0 |
| Lançamentos | 0 | 429 |
| Staging aprovado | 0 | 429 |
| Pendências | 33 | 179 |
| Processamentos da fonte | 2 | 2 |
| Compilações | 0 | 1 |
| Fontes / objetos Storage | 1 / 1 | 1 / 1 |

Fonte, objeto Storage, ambos os processamentos, a pendência antiga e todas as evidências foram preservados. Nada foi apagado.

## 8. Isolamento e ressalvas

Todas as operações remotas usaram a CLI vinculada ao DEV. Não houve acesso a PROD, reprocessamento, upload, migration, alteração de RPC/tabela/RLS, criação de usuário/condomínio, mapeamento novo, decisão humana simulada, commit, push ou merge. Evidências: `dados_trabalho/e6712/evidencia.json`, `relatorio.txt`, `evidencia_validacao.json`, `relatorio_validacao.txt`.

Ressalvas:

1. A primeira execução do script de validação falhou por uma asserção própria que esperava linhas em `v_saldos_fundos_competencia`; a view depende de balancete. Corrigida a expectativa, a validação passou.
2. A comparação com a planilha inicialmente usou datas em formato BR; a coluna `date` do banco devolve ISO. Corrigida a normalização, as 5 linhas conferiram.
3. Ocorreram 502 transitórios do Management API da CLI; em um deles a reativação temporária chegou a ficar pendente de encerramento e foi imediatamente desativada e com sessões revogadas antes de prosseguir.
4. A renderização da interface no navegador não foi acionada; a validação funcional cobriu as views e RPCs que alimentam a aba Extrato.

## 9. Próxima etapa

Somente com nova autorização: enviar balancete e despesas locais de 2025-05, processar, promover/aprovar o que for elegível, recompilar e reconciliar para concluir o Dashboard. Decidir humanamente os 32 códigos sem mapeamento antes de qualquer promoção dos 146 itens pendentes.
