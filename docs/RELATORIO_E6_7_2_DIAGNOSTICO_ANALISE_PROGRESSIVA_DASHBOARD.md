# E6.7.2 — Diagnóstico da análise progressiva e integração com o Dashboard

**Data:** 30/11/2026
**Etapa:** **exclusivamente diagnóstica**. Somente leitura de código, migrations, banco Local e DEV. Nenhuma migration, escrita, compilação, processamento, aprovação, deploy, commit ou push. PROD não foi acessado; outubro/2026 não foi tocado.
**Classificação: DIAGNÓSTICO CONCLUÍDO — aguardando autorização.**

---

## 1. Resumo executivo

O núcleo de compilação está implementado e validado: `fn_compilar_competencia` é idempotente por fingerprint, atômico, versionado e rastreável; `fn_status_compilacao` expõe estado analítico, limitações e impacto das pendências. As views financeiras e os hooks do Dashboard já consomem as estruturas compiladas.

O que **falta** é a camada de sentido para o morador: o Dashboard ainda não informa, por indicador, se o número é **declarado**, **calculado** ou **verificado**, nem se o estado é **calculado**, **complementado**, **conciliado**, **pendente de documentação** ou **divergência a esclarecer**. Também falta ligar o processamento automático ao staging dentro do aplicativo e fazer a Edge Function emitir o JSONB estruturado que alimenta composição, caixa local e aplicações.

Conclusão: é possível começar com o extrato e mostrar indicadores seguros hoje; o enriquecimento progressivo já tem base de dados, mas depende de (a) dados estruturados das fontes complementares, (b) metadados analíticos por indicador e (c) textos explicativos no Dashboard.

---

## 2. Estado real da implementação

Legenda: **[I]** implementado e comprovado · **[P]** implementado parcialmente · **[S]** apenas previsto · **[X]** inexistente · **[NV]** não verificável nesta etapa.

| Componente | Situação | Evidência |
|---|---|---|
| `fn_compilar_competencia` | **[I]** | 75/75 migrations; `SECURITY DEFINER`, owner `app_owner`, `search_path=public, extensions, pg_temp`; atomicidade e idempotência provadas em Local e DEV |
| `fn_status_compilacao` | **[I]** | devolve `estado_analitico`, `resumo_declarado`, `documentos_complementares`, `limitacoes`, `impacto_pendencias`, `requer_recompilacao` |
| `compilacao_execucoes` | **[I]** | append-only, trigger, 10 campos de auditoria |
| `extrato_resumo_competencia` | **[P]** | saldo inicial/final, créditos e débitos declarados e calculados persistidos; apenas no caminho `fn_importar_extrato_web` |
| 4 tabelas compiladas | **[P]** | colunas e `geracao_id` presentes; série é alimentada por lançamentos aprovados; composição/caixa/aplicação dependem de `processamento_itens.dados` estruturado |
| `fn_fingerprint_competencia` | **[I]** | SHA-256 canonizado de 10 conjuntos de insumos |
| `fn_resumo` | **[I]** | agregado por fundo/rubrica com granularidade e limiar |
| `fn_reconciliar_competencia` | **[I]/[P]** | executa e grava conciliações; depende de `serie_historica_resumo` |
| Views financeiras (16 listadas) | **[I]/[P]** | todas presentes e com `security_barrier`; algumas dependem de dados ainda não produzidos |
| `pendencias.impacto` | **[I]** | `impede`/`limita` registrado e exposto |
| Processamento → staging no app | **[X]** | Edge Function só extrai; mapeamento existe apenas no script Python |
| JSONB estruturado de PDFs | **[X]** | Edge Function grava `{texto, valores, pagina}`; não emite chaves canônicas |
| Estado analítico por indicador no Dashboard | **[X]** | pendência registrada na E6.7.1-C/D |
| Decisão explícita para inferidos na UI | **[P]** | `p_decisoes` é enviado como `{}` |
| `fn_rejeitar_staging` na UI | **[X]** | RPC existe, sem botão |
| Configuração por condomínio | **[I]** | `config_documentos_esperados` e `config_subtipo_documental` (com fallback global explícito) |

Local e DEV com 75/75 migrations, mesmas views, funções, RLS/FORCE RLS e grants.

---

## 3. Matriz de indicadores

Legenda de natureza: **D** declarada · **C** calculada · **V** verificada. Estado: `calc` calculado · `comp` complementado · `conc` conciliado · `pend` pendente de documentação · `div` divergência.

| # | Indicador | Finalidade para o morador | Fonte documental | Fonte efetiva | Nat. | Método | Só extrato? | Complementar | Estado | Limitação | Responsável | Situação |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | Saldo inicial | "Quanto havia no começo do mês" | Extrato | `extrato_resumo_competencia` | D | `p_resumo.saldo_inicial` | Sim | — | calc | Não preenchido pelo caminho Python | `fn_importar_extrato_web` | [P] |
| 2 | Receitas | "Quanto entrou" | Extrato | `lancamentos` | C | `sum(valor)` crédito | Sim | — | calc | Depende de aprovação | `v_resultado_bruto/liquido`, `fn_resumo` | [I] |
| 3 | Despesas | "Quanto saiu" | Extrato | `lancamentos` | C | `sum(valor)` débito | Sim | — | calc | Idem | idem | [I] |
| 4 | Movimentação líquida | "Resultado do mês" | Extrato | `lancamentos` | C | créditos − débitos | Sim, com ressalva | Transferências | calc | `ressalva` quando não há transferências identificadas | `v_resultado_liquido` | [I] |
| 5 | Saldo final | "Quanto sobrou" | Extrato | `extrato_resumo_competencia` | D | `p_resumo.saldo_final` | Sim | — | calc | Mesma de #1 | `fn_status_compilacao.resumo_declarado` | [P] |
| 6 | Evolução mensal | "Como o saldo mudou" | Extrato + histórico | `serie_historica_resumo` | C | séries por fundo/bloco | Parcial | Balancete | calc/comp | Gate de granularidade (leitor vê zero) | `v_serie_historica`, `usePainel` | [P] |
| 7 | Receitas por categoria | "De onde veio o dinheiro" | Balancete | `balancete_composicao` | C | `secao=receitas*` | Não | Balancete | comp | Exige JSONB estruturado | `v_balancete_composicao` | [P] |
| 8 | Despesas por categoria | "Onde foi gasto" | Balancete + rubricas | `balancete_composicao`, `lancamento_rubrica` | C | soma por categoria | Parcial (por código) | Balancete | calc/comp | Sem composição, mostra só códigos mapeados | `v_balancete_composicao`, `v_lancamentos_com_documentos` | [P] |
| 9 | Itens sem classificação | "O que ainda não foi entendido" | Extrato | `staging_lancamentos`, `lancamento_rubrica` | C | contagem de pendentes | Sim | — | calc | Depende de mapeamento de conta | `v_lancamentos_com_documentos`, `v_pendencias_resumo` | [I] |
| 10 | Saldos por fundo | "Saldo de cada fundo" | Balancete | `serie_historica_resumo` | C | soma por fundo, `bloco=conta`, fonte balancete | Não | Balancete | comp | View pronta; fonte deve ser balancete | `v_saldos_fundos_competencia` | [P] |
| 11 | Composição do balancete | "Detalhe contábil" | Balancete | `balancete_composicao` | C | seção/categoria/rubrica | Não | Balancete | comp | Gate de granularidade; dado estruturado ausente | `v_balancete_composicao` | [P] |
| 12 | Resultado operacional | "Receitas − despesas" | Extrato | `v_resultado_liquido` | C | agregado + transferências | Sim, com ressalva | Transferências | calc | Não é conciliado | `fn_resumo`, `v_resultado_liquido` | [I] |
| 13 | Transferências internas | "Movimentos entre contas" | Extrato | `transferencias_internas` | C | soma por status | Não | Detecção | calc/pend | Não populada automaticamente | `v_resultado_liquido`, `transferencias_internas` | [P] |
| 14 | Caixa local | "Gastos pequenos a comprovar" | Despesas locais | `caixa_local_competencia` | C | saldo = anterior + remessas − despesas | Não | Despesas locais | comp | Exige equação válida e JSONB estruturado | `v_caixa_local` | [P] |
| 15 | A comprovar | "Valor pendente de comprovação" | Despesas locais + balancete | `v_caixa_local.a_comprovar` | C | comparação com saldo do balancete | Não | Balancete + caixa | comp | Depende de #14 e do balancete | `v_caixa_local` | [P] |
| 16 | Aplicações financeiras | "Dinheiro fora da administradora" | Extrato de aplicações | `aplicacao_financeira_competencia` | C | posição por aplicação | Não | Extrato aplicações | comp | BTG é configuração local, não global | `v_saldos_aplicacoes` | [P] |
| 17 | Rendimentos | "Quanto rendeu" | Extrato de aplicações | `aplicacao_financeira_competencia.rendimentos` | D/C | valor declarado/processado | Não | Extrato aplicações | comp | originated `extrato`/`planilha_historica`/`repetido` | `v_saldos_aplicacoes` | [P] |
| 18 | Resgates | "Quanto foi resgatado" | Extrato de aplicações | `aplicacao_financeira_competencia.resgates` | D/C | valor processado | Não | Extrato aplicações | comp | Mesma de #17 | `v_saldos_aplicacoes` | [P] |
| 19 | Conciliação extrato × complementares | "Os números batem?" | Extrato + balancete | `conciliacoes`, `status_competencia` | V | tolerância do condomínio | Não | Balancete | conc/div | Exige compilação + reconciliação | `fn_reconciliar_competencia`, `v_conciliacao_detalhe` | [P] |
| 20 | Pendências documentais | "O que falta receber" | Config do condomínio | `config_documentos_esperados`, `v_documentos_competencia` | C | Expected − recebido | Sim | — | calc/pend | `tipo_envio` precisa casar com a config | `v_documentos_competencia`, `v_pendencias_resumo` | [I] |
| 21 | Estado analítico da competência | "Em que ponto está a análise" | Compilação | `compilacao_competencia`, `fn_status_compilacao` | C | fingerprint + fontes | Sim (se compilado) | — | calc/comp/conc | Não exposto por indicador no Dashboard | `fn_status_compilacao` | [I]/[P] |
| 22 | Saldo acumulado | "Saldo histórico" | Série compilada | `v_serie_historica` | C | linhas de série por bloco | Parcial | Balancete | calc/comp | Gate de granularidade e risco de somar `SALDO FINAL` | `v_serie_historica`, `usePainel` | [P] |

**Nenhum indicador que depende de balancete, caixa local ou aplicações deve ser exibido como calculado quando o documento não chegou.** Hoje a ausência vira lista vazia — correta do ponto de vista de dados, mas sem explicação para o morador.

---

## 4. Análise dos cinco cenários progressivos

### A — Somente extrato
Disponíveis: #1–#5 (declared/calculated), #9, #12, #20, #21. Com ressalva: #4, #6, #22. Marcados como aguardando: #7, #8 (detalhe), #10, #11, #13–#19. **Estado: calculado.** Hoje o fluxo funciona se o extrato entrar por `fn_importar_extrato_web` e for aprovado; se entrar apenas pela Edge Function, não gera staging no app — lacuna real.

### B — Extrato + balancete
Acrescenta #7, #8, #10, #11, #22; permite #19 (confronto) e a transição para **complementado**. Depende de `processamento_itens.dados` com `secao/categoria/valor/rubrica/fundo` — hoje **não emitido** pela Edge Function. A compilação aceita o formato, mas o produto real não o produz.

### C — Extrato + balancete + despesas locais
Acrescenta #14 e #15, com validação da equação `saldo_final = anterior + remessas − despesas`. Permite confrontar retiradas do extrato com despesas documentadas. Estado: **complementado**. Mesma dependência de JSONB estruturado do cenário B.

### D — Extrato + complementares + aplicações
Acrescenta #16–#18 e movimentações conta ↔ aplicação. Deve usar `fundos.natureza='aplicacao_financeira'` e `config_documentos_esperados` do condomínio — BTG é opcional. Estado: **complementado**; **conciliado** somente após `fn_reconciliar_competencia`.

### E — Inclusão/substituição de documento
O fingerprint já cobre inclusão, alteração e remoção em `fontes`, `processamento_documentos`, `processamento_itens`, `staging`, `lancamentos`, `pendencias`, `transferencias` e `extrato_resumo`. A inclusão altera o fingerprint → `requer_recompilacao=true` → nova geração transacional → linhas obsoletas da geração anterior removidas → legado preservado. **Lacuna:** nada dispara a compilação automaticamente; o usuário precisa clicar em "Compilar competência".

---

## 5. Diagnóstico do Dashboard

Componentes reais: `front/src/features/painel/Dashboard.jsx`, `front/src/features/extrato/ExtratoTela.jsx`, `front/src/features/conciliacao/Conciliacao.jsx`, hooks `usePainel.js` e `useConciliacao.js`.

| Card / bloco | Valor exibido | Natureza hoje | Estado hoje | O que falta |
|---|---|---|---|---|
| Card de saldo por fundo (`Dashboard.jsx`) | `v_saldos_fundos_competencia` | implícita (calculada) | implícito | selo "calculado / aguardando balancete" e texto para morador |
| Evolução do saldo total | `v_serie_historica` | implícita | implícito | aviso de gate e de `SALDO FINAL` |
| Despesas por categoria | `v_balancete_composicao` | implícita | implícito | aviso quando vazio por ausência de balancete |
| Situação das conciliações | `v_conciliacao_detalhe` | verificada (implícita) | implícito | explicitar que só é verificada após reconciliação |
| Alertas | `v_conciliacao_detalhe` | — | divergência implícita | linguagem neutra já parcial; falta "qual documento esclarece" |
| Pendências e cobertura | `v_documentos_competencia`, `v_pendencias_resumo` | calculada | pendente implícito | impacto `impede`/`limita` e indicador afetado |
| Extrato consolidado | `fn_resumo`, `v_resultado_liquido` | calculada | calculado | já exibe `ressalva` de transferências (E6.7.1-B) — único caso com natureza explícita |
| Conciliação | badge `fn_status_compilacao.estado_analitico` | — | explícito | já implementado na E6.7.1-B, mas restrito a esta tela |

**Risco visual:** números declarados (saldo inicial/final) e calculados aparecem com o mesmo estilo dos verificados. A única ressalva explícita hoje é a de transferências no Extrato consolidado.

---

## 6. Dependências entre documentos e indicadores

```
upload → fn_registrar_envio_documento (fonte + competência)
       → Edge Function processar-documento (processamento_documentos/itens)
       → [LACUNA] integração -> staging (hoje só script Python)
       → fn_aprovar_staging (lancamentos + classificação sugerida)
       → fn_compilar_competencia (fingerprint → 4 tabelas compiladas + execução)
       → fn_reconciliar_competencia (conciliacoes + status_competencia)
       → views → usePainel / useConciliacao → Dashboard / Extratos
```

- **Exige recompilação:** nova aprovação, rejeição, reclassificação, troca de fundo/rubrica, alteração de competência, alteração de `dados_origem`, exclusão/correção de lançamento, recebimento de documento complementar, alteração em `p_resumo`.
- **Pode permanecer válido:** linhas legadas (`geracao_id IS NULL`), resultados de outras competências/condomínios, histórico de execuções (inclusive erros).
- **Obsoleto:** linhas da geração anterior que não derivam mais dos insumos elegíveis — removidas transacionalmente pela RPC.
- **Rastreabilidade:** `fonte_id` e `linha_origem` nas tabelas compiladas; `geracao_id` → `compilacao_execucoes`; `dados_origem` no staging; `documento_lancamento` para evidência.

---

## 7. Regras de atualização e invalidação

1. Fingerprint canonizado cobre todas as alterações listadas acima — ["I"] comprovado nos 19 cenários da E6.7.1-B e nos 7 da E6.7.1-D.
2. Idempotência: fingerprint igual + última compilação concluída + sem erro posterior → retorna estado atual, sem nova geração.
3. Nova tentativa após erro é sempre permitida e preserva o histórico de falhas.
4. Concorrência: `pg_advisory_xact_lock` por `(condominio_id, competencia_id)`.
5. **Lacuna:** a compilação não é disparada automaticamente após aprovação nem após recebimento de documento; depende de ação explícita.

---

## 8. Multitenancy

- `config_documentos_esperados` é por condomínio (`condominio_id`, `tipo`, `layouts_aceitos`, `pendencia_auditor`, `ordem`).
- `config_subtipo_documental` aceita `condominio_id` nulo como fallback global — regra explícita de precedência já versionada.
- `fundos.natureza` inclui `aplicacao_financeira`; a view `v_saldos_aplicacoes` filtra por essa natureza, não por instituição fixa. **BTG não é requisito global.**
- 15 tabelas de negócio verificadas com RLS + FORCE RLS em Local e DEV; views com `security_barrier` e `fn_condominios_do_usuario()`.
- `fn_compilar_competencia` e `fn_status_compilacao` derivam o condomínio da competência e validam `fn_e_membro`; nenhum parâmetro do cliente define tenant.
- Não há regra que dependa do nome "Quinta da Niágara" no código — apenas dados de configuração do DEV.

---

## 9. Lacunas técnicas e funcionais

1. **JSONB estruturado ausente** — a extração de PDF da Edge Function produz `{texto, valores, pagina}`; sem `secao/categoria/valor/saldo/aplicacao_id`, composição, caixa local e aplicações não são preenchidas no fluxo real. Impacto: morador não vê composição nem caixa.
2. **Processamento → staging desconectado do app** — o mapeamento está em Python local; o app segue usando `fn_importar_extrato_web`. Impacto: extrato enviado pelo painel não chega ao staging automático.
3. **Metadados por indicador inexistentes no Dashboard** — natureza e estado aparecem só no badge da Conciliação. Impacto: morador pode tratar valor declarado como verificado.
4. **Pendências sem referência ao indicador** — `pendencias` tem `documento_id`, `fonte_id`, `competencia_id`, `impacto`, mas não um campo "indicador afetado"; a descrição é livre.
5. **`p_decisoes` vazio no front** — itens inferidos dependem de decisão humana explícita, mas a UI sempre envia `{}`. Impacto: linhas inferidas ficam pendentes sem caminho de decisão.
6. **`fn_rejeitar_staging` sem UI**.
7. **Saldos declarados só no caminho do navegador**.
8. **Nenhum disparo automático de compilação/reconciliação** após aprovação ou recebimento de documento.
9. **Textos explicativos por card inexistentes** para o público leigo.

---

## 10. Riscos identificados

- **Falsa sensação de verificação:** declarado/calculado exibidos como se conciliados.
- **Dupla contagem:** `SALDO FINAL` somado a fundos; transferências e resgates contados como despesas.
- **Zeros enganosos:** gate de granularidade devolve zero linhas para o leitor — parece "sem dados" quando há dados suprimidos.
- **Resultados obsoletos:** se a compilação não for chamada após uma alteração, as views mostram estado antigo com fingerprint defasado (detectável por `requer_recompilacao`).
- **Bloqueio desnecessário:** exigir balancete/aplicações antes de mostrar o resultado do extrato.
- **Divergência estigmatizada:** sem linguagem neutra, o morador pode interpretar divergência como erro da administradora.

---

## 11. Proposta de arquitetura

Manter o banco como fonte única de verdade analítica e acrescentar uma camada de **metadados de apresentação**, sem duplicar números:

1. **Catálogo de indicadores** (tabela ou view de configuração): `codigo`, `rotulo`, `finalidade_morador`, `natureza` (declarada/calculada/verificada), `estado_analitico`, `fonte_documental`, `view_origem`, `competencia`, `limitacao`, `texto_explicativo`, `documento_que_resolve`.
2. **RPC `fn_indicadores_competencia(p_competencia_id)`**: cruza o catálogo com `fn_status_compilacao`, `v_documentos_competencia`, `v_resultado_*`, `v_saldos_*`, `v_pendencias` e devolve, por indicador: valor (ou `null`), natureza, estado, fonte, limitação e texto. Nunca preenche valor quando a fonte não existe.
3. **Componente React `CartaoIndicadorAnalitico`**: selo de natureza/estado, texto acessível e aviso de pendência; usado nos cards do Dashboard e do Extrato.
4. **Enriquecimento progressivo:** a presença de cada fonte complementar altera o estado de `calculado` para `complementado`; `conciliado` só após reconciliação bem-sucedida; divergência explícita quando houver.
5. **Configuração por condomínio:** documentos esperados e instituições via `config_documentos_esperados` / `config_subtipo_documental`; ausência não bloqueia o núcleo.
6. **Integração futura:** Edge Function passa a emitir JSONB estruturado e uma RPC passa a promover itens aprovados ao staging — ambas exigem deploy autorizado.

---

## 12. Proposta de divisão em subetapas

| Subetapa | Escopo | Dependência |
|---|---|---|
| **E6.7.2-A** | Catálogo de indicadores + RPC `fn_indicadores_competencia` (metadados, sem alterar números) | Nenhuma |
| **E6.7.2-B** | Card "Análise da competência" no Dashboard com natureza/estado/texto acessível | A |
| **E6.7.2-C** | Painel de pendências com impacto, indicador afetado e documento que resolve | A |
| **E6.7.2-D** | Alimentação progressiva e configuração de instituições por condomínio (BTG opcional) | A, B |
| **E6.7.2-E** | Integração processamento → staging na aplicação e decisão explícita para inferidos (`p_decisoes`) | autorização de deploy |
| **E6.7.2-F** | Conciliação com linguagem neutra e estado `divergencia a esclarecer` | B, C |

---

## 13. Critérios de aceite por subetapa

- **A:** RPC devolve os 22 indicadores com `valor=null` quando a fonte não existe; nenhum indicador dependente de balancete é marcado como calculado com extrato isolado; natureza e estado são campos distintos.
- **B:** cada card do Dashboard exibe natureza, estado, competência, fonte e limitação; saldo declarado nunca aparece com visual de verificado.
- **C:** toda pendência nomeia o documento que a resolve e o indicador afetado; `impede` e `limita` têm tratamento visual diferente.
- **D:** incluir balancete altera apenas os indicadores por ele sustentados; o estado muda de `calculado` para `complementado`; ausência de BTG não bloqueia nada.
- **E:** extrato enviado pelo painel gera staging e pode ser aprovado sem script externo; itens inferidos só avançam com decisão explícita.
- **F:** divergência exibe "o que foi identificado / o que falta / por que / qual documento esclarece", sem acusação; estado `conciliado` só após reconciliação.

---

## 14. Testes necessários

Com dados artificiais e transação revertida:

1. Somente extrato → indicadores calculados disponíveis; complementares `null` com pendência.
2. Extrato + balancete → composição e saldos por fundo passam a existir; estado `complementado`.
3. Extrato + despesas locais → caixa local e "a comprovar" preenchidos.
4. Extrato + aplicações → aplicações, rendimentos e resgates preenchidos.
5. Inclusão/substituição de documento → fingerprint muda, `requer_recompilacao=true`, geração anterior preservada até nova conclusão.
6. Dois condomínios com configurações diferentes → BTG opcional em um, ausente no outro, sem bloqueio.
7. Leitor com granularidade limitada → zero linhas com aviso, não zero interpretado como dado.
8. Valor declarado × calculado divergentes → ambos exibidos separadamente, sem substituição silenciosa.
9. Divergência de reconciliação → texto neutro e estado `div`.
10. Concorrência de aprovação + compilação → sem duplicidade e sem geração redundante.

---

## 15. Confirmação de escrita

Nenhuma escrita foi executada nesta etapa. Todas as consultas foram `SELECT` (pg_catalog, information_schema e tabelas de configuração). Nenhuma migration criada/aplicada (75/75 em Local e DEV), nenhum `db reset`, nenhuma compilação, processamento, aprovação, rejeição, staging ou lançamento. PROD não foi acessado; outubro/2026 permanece reservado ao upload manual pelo usuário. Git: HEAD `3e3b5fe`, sem commit, push, merge ou deploy.

**PARE E AGUARDE NOVA AUTORIZAÇÃO DO USUÁRIO.**
