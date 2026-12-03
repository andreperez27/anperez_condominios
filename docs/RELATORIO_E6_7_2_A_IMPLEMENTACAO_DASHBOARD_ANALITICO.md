# E6.7.2-A — Catálogo de indicadores e Dashboard analítico

**Data:** 30/11/2026
**Referência:** `docs/RELATORIO_E6_7_2_DIAGNOSTICO_ANALISE_PROGRESSIVA_DASHBOARD.md`.
**Classificação final: APROVADA.**

---

## 1. Arquivos criados e alterados

| Arquivo | Tipo | Finalidade |
|---|---|---|
| `supabase/migrations/20261130000500_indicadores_dashboard.sql` | migration | catálogo de 15 indicadores + RPC `fn_indicadores_competencia` |
| `front/src/hooks/useIndicadoresAnaliticos.js` | novo | carrega a RPC sem enviar `condominio_id` |
| `front/src/components/ui/CartaoIndicadorAnalitico.jsx` | novo | card reutilizável com natureza, estado, valor, fonte, limitação e detalhes |
| `front/src/features/painel/Dashboard.jsx` | alterado | nova seção "Análise da competência" |
| `front/src/styles/painel.css` | alterado | grade responsiva `.analitico__grade` e estilos do card |
| `scripts/importador/tests/test_indicadores_competencia.py` | novo | 16 testes backend com fixtures artificiais |
| `front/tests/analise_dashboard.test.jsx` | novo | 6 testes frontend (card, hook, responsividade) |

Decisão sobre a RPC: **criada**. Não havia view que entregasse simultaneamente metadados, natureza, estado analítico, limitações e pendências por indicador sem duplicar regras no front. A RPC apenas **transporta** valores que o banco já calcula (`v_resultado_bruto`, `extrato_resumo_competencia`, `lancamentos`, `v_documentos_competencia`), sem implementar fórmulas novas.

---

## 2. Indicadores implementados

Com valor sustentado pelo extrato (8):

1. **Saldo inicial** — declarada, `extrato_resumo_competencia.saldo_inicial_declarado`.
2. **Receitas identificadas** — calculada, `v_resultado_bruto.creditos`.
3. **Despesas identificadas** — calculada, `v_resultado_bruto.debitos`.
4. **Movimentação líquida** — calculada, `créditos − débitos`; explicitamente não apresentada como resultado operacional conciliado.
5. **Saldo final declarado** — declarada, distinto de saldo conciliado.
6. **Evolução mensal** — calculada, apenas competências com lançamentos efetivados; sem interpolação.
7. **Itens sem classificação** — calculada, quantidade e valor total.
8. **Pendências documentais** — calculada, lista de documentos esperados não recebidos.

Reservados arquiteturalmente, sem valor nesta etapa (7): saldos por fundo, composição do balancete, caixa local, aplicações financeiras, rendimentos, resgates e conferência com documentos. Aparecem como `disponivel=false`, `valor=null`, `estado_analitico='pendente_documentacao'`, com limitação explicativa.

---

## 3. Fontes utilizadas

- Valores declarados: `extrato_resumo_competencia` (preenchido por `fn_importar_extrato_web`).
- Valores calculados: `v_resultado_bruto` (respeita granularidade do papel), `lancamentos` e `lancamento_rubrica`.
- Documentos faltantes: `v_documentos_competencia` (alimentada por `config_documentos_esperados`, por condomínio).
- Estado: `compilacao_competencia`, `status_competencia`, `conciliacoes`.
- Pendências: `pendencias` com `impacto` (`impede`/`limita`).

Nenhum cálculo financeiro foi reimplementado no front.

---

## 4. Natureza e estados apresentados

A RPC devolve campos separados: `natureza` (`declarada`, `calculada`, `verificada`) e `estado_analitico` (`calculado`, `complementado`, `conciliado`, `pendente_documentacao`, `divergencia_esclarecer`). `verificada`/`conciliado` **nunca** são atribuídos apenas pela presença de lançamento: exigem `status_competencia` conciliado/fechado; divergência é mapeada para `divergencia_esclarecer`. O estado do catálogo `divergencia` do banco é traduzido para `divergencia_esclarecer` na saída.

---

## 5. Comportamento com extrato isolado

Com extrato aprovado e resumo declarado, o Dashboard mostra saldos declarados, entradas, saídas, movimentação líquida, itens sem classificação e pendências documentais. Os sete indicadores complementares aparecem como aguardando documento. O painel **não bloqueia**: a seção analítica é renderizada mesmo quando os cards tradicionais estão vazios.

---

## 6. Comportamento com documentos ausentes

- Sem balancete: saldos por fundo e composição ficam indisponíveis, sem valor.
- Sem caixa local: caixa local e "a comprovar" ficam indisponíveis.
- Sem aplicações: aplicações, rendimentos e resgates ficam indisponíveis; BTG não é citado como requisito — a limitação fala em instituição configurável por condomínio.
- Saldo inicial/final ausente: `valor=null`, `disponivel=false` — **nunca zero**.
- Ausência de documento complementar é descrita como limitação, não como erro.

---

## 7. Testes e resultados

Backend:
```
python -m pytest scripts/importador/tests -q
133 passed
```
Os 16 testes novos cobriram: saldos declarados presentes e ausentes, créditos/débitos, itens sem classificação, sem balancete, sem caixa local, sem aplicações (BTG opcional), calculado mas não conciliado, declarado mas não verificado, pendência `limita`, pendência `impede`, evolução sem interpolação, isolamento entre condomínios (inclusive recusa `42501` para usuário sem vínculo) e valor ausente diferente de zero.

Frontend:
```
npm test -- --run
31 arquivos, 374 testes aprovados
```
Os 6 testes novos verificaram: exibição de nome/valor/natureza/estado/limitação, valor ausente sem conversão em zero, expansão de detalhes com `aria-expanded`, atributos `data-natureza`/`data-estado`, carregamento da RPC sem `condominio_id` e tratamento de erro de comunicação. A responsividade foi comprovada por verificação do CSS (`repeat(auto-fit, minmax(260px, 1fr))` e `@media (max-width: 600px)`).

---

## 8. Aplicação de migrations

`20261130000500_indicadores_dashboard.sql` aplicada no Local e no DEV. Ledger: **76/76** em ambos (`máx 20261130000500`). Nenhum `db reset`.

---

## 9. Validação Local × DEV

| Item | Local | DEV |
|---|---|---|
| Ledger | 76 / `20261130000500` | 76 / `20261130000500` |
| Indicadores no catálogo | 15 | 15 |
| `indicador_catalogo` RLS + FORCE | sim | sim |
| `fn_indicadores_competencia` | `app_owner`, `SECURITY DEFINER` | idem |
| Grants indevidos no catálogo | 0 | 0 |
| Lançamentos históricos | 778 | 4 |

---

## 10. Verificação de segurança

- RPC deriva o condomínio da competência e valida com `fn_acessa_condominio`; nenhum `condominio_id` do cliente é aceito.
- `SECURITY DEFINER`, owner `app_owner`, `search_path=public, extensions, pg_temp`, revoke triplo e `EXECUTE` somente para `authenticated`.
- Catálogo com RLS + FORCE RLS, revoke triplo, **sem** grants a `anon`/`authenticated`.
- Nenhum `service_role` no front; nenhuma permissão ampla acrescentada para testes.
- Teste de isolamento confirmou recusa `42501` a usuário sem vínculo e ausência de valores do outro condomínio.

---

## 11. Ressalvas

1. Os sete indicadores complementares são apenas espaços arquitetônicos — não calculam nada, conforme autorização. A emissão estruturada de balancete/caixa/aplicações depende de etapa futura com deploy.
2. A integração processamento → staging continua fora do app (script Python), sem alteração nesta etapa.
3. `p_decisoes` e a interface de rejeição permanecem sem implementação.
4. O card tradicional de "Saldo total" do Dashboard segue presente; a nova seção é aditiva e não substitui os cards existentes.
5. Front alterado no working tree; nenhum deploy foi executado.

---

## 12. Estado de PROD

PROD não foi acessado nem modificado. Nenhuma credencial de PROD foi utilizada.

---

## 13. Estado de outubro/2026

Nenhum documento real de outubro foi processado, importado, aprovado, rejeitado, compilado ou reconciliado. Nenhum staging ou lançamento real foi criado. Todos os testes usaram condomínios e competências sintéticos em transação revertida; após a execução, zero condomínios sintéticos, zero execuções de compilação e nenhuma alteração nos dados históricos (778 no Local, 4 no DEV, 5 registros de staging no DEV).

---

## 14. Estado do Git

HEAD `3e3b5fe`. Nenhum commit, push, merge ou deploy. Migration e arquivos de código/testes permanecem no working tree.

---

## 15. Classificação final

**APROVADA.**

- Dashboard funciona com extrato isolado ✅
- Indicadores com origem rastreável ✅
- Natureza e estado separados e apresentados corretamente ✅
- Valores ausentes não transformados em zero ✅
- Nenhum indicador complementar inventado ✅
- Pendências explicadas em linguagem acessível ✅
- Local e DEV validados (76/76) ✅
- Testes aprovados (133 backend + 374 frontend) ✅
- Nenhuma regressão crítica ✅

**Não foi iniciada a E6.7.2-B. PARE — aguardando nova autorização do usuário.**
