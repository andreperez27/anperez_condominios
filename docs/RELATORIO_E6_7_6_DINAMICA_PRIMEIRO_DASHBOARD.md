# E6.7.6 — Dinâmica operacional até o primeiro Dashboard funcional

**Data:** 02/12/2026
**Etapa:** E6.7.6 — mapa operacional do primeiro Dashboard funcional do Residencial Quinta da Niágara.
**Ambiente:** DEV `hjaknwsxarykuvjftbte` (somente leitura); PROD `aejuoiwxzzsxmhhizwau` não acessado.
**Modo:** diagnóstico — nenhuma importação, upload, promoção, aprovação, exclusão de resíduo, alteração de mapeamento, migration, frontend ou backend; nenhum commit/push.
**Classificação: MAPA CONCLUÍDO — existe uma lacuna de interface entre a extração e a visualização; o marco zero depende de autorização.**

---

## 1. Respostas obrigatórias

### 1.1 Depois de enviar um extrato, o usuário precisa clicar em Reprocessar?

**Não, em condições normais.**

O painel **Enviar arquivos** já dispara `iniciarProcessamento(resposta.id)` logo após
`fn_registrar_envio_documento` confirmar o envio
(`front/src/components/envio/PainelEnvioDocumentos.jsx:417-433`). O botão
**Reprocessar** (`PainelEnvioDocumentos.jsx:570-577`, `useProcessamento.js:33-37`) chama
`iniciarProcessamento(fonteId, { forcar: true })` e serve para **reextrair** um documento:

* quando o processamento anterior terminou em `falha`;
* quando a referência (mapeamento/fundo/rubrica) foi corrigida e se quer reclassificar;
* quando se deseja rodar o extrator atual sobre um arquivo processado por versão anterior.

**Reprocessar NÃO é necessário para promover, aprovar nem compilar.** São operações distintas.

*Mecânica exata:* com `forcar=true`, a Edge Function **reaproveita o mesmo
`processamento_documentos`**, incrementa `tentativa`, guarda `resultado_anterior` e
**substitui** os itens extraídos (`index.ts:314-325, 502-547`). Só cria um **novo**
registro quando muda `PARSER_VERSAO` (`index.ts:31`), por causa da chave única
`(fonte_id, parser_versao, tipo_processamento)` — foi o que aconteceu em 02/12/2026
14:26Z: os documentos de 2026-10 (`parser 2026-11-29.1`) foram reprocessados com o
parser B3 (`2026-12-01.1-b3`) e **falharam** — o extrato porque usa layout `extrato_v1`
(fora do escopo do extrator canônico) e o BTG porque o SUMÁRIO não tem saldos legíveis
(`aplicacao_sumario_ilegivel`). Resultado: 2 novos registros `falha`, 2 pendências
`arquivo_ilegivel`. Reprocessar **não duplica itens** (chave natural estável) e **não cria
`lancamentos` nem staging**.

### 1.2 Sequência exata para sair de "documento enviado" e chegar ao primeiro Dashboard funcional

Hoje, **pela interface, a sequência não pode ser concluída integralmente**: promoção e
aprovação do pipeline da Edge Function não têm botão no front (só o fluxo legado
`ImportacaoExtrato.jsx` expõe aprovação, e ele pertence a outro caminho de importação).

Sequência operacional completa (com o que falta marcado):

1. **Enviar arquivos** → selecionar documento → **Enviar arquivos** (upload + registro + processamento automático).
2. Conferir em **Processamento dos documentos** o status `processado` / `processado_com_pendencias`.
3. **Promover** para staging via `fn_promover_processamento_staging` — hoje só por backend/script. **[FALTA UI]**
4. **Aprovar** staging via `fn_aprovar_staging` com `p_decisoes` humanas — hoje só por backend/script no pipeline novo. **[FALTA UI]**
5. **Compilar** na aba **Conciliação** → **Compilar competência** → **Confirmar compilação** (`Conciliacao.jsx:215-223, 444-454`).
6. Opcional mas necessário para o badge "conciliado": **Reconciliar competência** (`Conciliacao.jsx:224-232`) → `fn_reconciliar_competencia`.
7. Abrir aba **Extrato** → selecionar a competência → visualizar lançamentos.
8. Abrir **Dashboard** → selecionar a competência → cards atualizados **somente se houver também balancete processado/compilado** (saldo total e fundos vêm de `serie_historica_resumo`, não do extrato).

**Resumo:** enviar extrato não basta; é preciso promover, aprovar e compilar. Sem isso, o
Dashboard permanece "sem saldo carregado" / "sem conciliação".

---

## 2. Estado atual do DEV — resíduos que impedem o "marco zero"

| Recurso | Situação | Origem |
|---|---|---|
| Competência `2026-10` (`df53062d-…`) | 4 fontes `recebido`, 4 processamentos antigos (`parser 2026-11-29.1`, 783/73/114/90 itens) + 2 processamentos `falha` (`parser 2026-12-01.1-b3`) | E6.6.x + reprocessamento em 14:26Z |
| Competência `2025-05` (`61057269-…`) | 1 fonte (`extrato_condominio_2025-05.xls`, hash `93a128cc…`), 0 processamentos | tentativa das 13:54Z (E6.7.4) |
| Competência `2026-12` (`34f4dce7-…`) | 1 fonte (`extrato_2025-05.xls`, hash `06fe023f…`) registrada sob competência errada | reprodução da E6.7.4 |
| Objetos no Storage | 6：`2025-05/extrato` 1、`2026-10` 4、`2026-12/extrato` 1 | mesmas tentativas |
| Importações / staging / lançamentos / compilações / séries / composição / caixa / aplicações | **0 / 0 / 0 / 0 / 0 / 0 / 0 / 0** | nada foi promovido, aprovado ou compilado |
| Pendências | 40 (38 `classificacao` de 2026-10 + 2 `arquivo_ilegivel` dos reprocessamentos) | E6.6.3 + 14:26Z |
| Mapeamentos do Quinta | 19 contas origem, 31 rubricas, 7 fundos, 55 aliases — **intactos** | preservados |
| Condomínios sintéticos B3.1.3 | 3 (`...91`, `...93`, `...72`), 5 fontes cada, inativos | resíduo append-only |
| Sessões ativas | 4 do usuário real + 1 da conta de teste | login de reprodução |

**Consequência:** qualquer novo envio no condomínio real pode ser considerado "duplicata"
por `(condomínio, hash, competência)` ou reaproveitar competência/data de tentativa
anterior — exatamente o que se quer evitar.

---

## 3. Fluxograma operacional (18 etapas)

Legenda: **A** = automático; **U** = exige ação do usuário.

| # | Etapa | A/U | RPC / função | Tabela | Indicador na interface | Sucesso / falha |
|---|---|---|---|---|---|---|
| 1 | Seleção do documento | U | evento `onChange` do `<input>` | — | nome e tamanho do arquivo | aceito ou "formato não aceito" / "vazio" / ">20 MB" |
| 2 | Identificação do tipo | A | `fn_listar_tipos_envio` + extensão declarada pelo campo | `config_documentos_esperados` | campo "Extrato da conta corrente" etc. | extensão fora do catálogo → recusado |
| 3 | Identificação da competência | **A no modal legado; U no painel novo** | legado: leitura do `PERIODO` pelo SheetJS; painel: seletor de competência | — | "PERÍODO 2025-05-01 a 2025-05-31" / seletor | painel novo defaulta para o mês corrente — risco documentado |
| 4 | Validação do arquivo | A | `validarArquivo({nome,tamanho}, extensoes)` | — | mensagens de erro | extensão/tamanho/vazio |
| 5 | Upload Storage | A (após confirmação) | `enviarObjeto` → bucket `documentos` | `storage.objects` | barra de progresso | GET confere bytes/hash |
| 6 | Registro da fonte | A | `fn_registrar_envio_documento` | `fontes_importacao` | "recebido — aguardando importação (versão N)" / "reenviado — voltou para a fila" / "já enviado em … — nada reenviado" / "não foi possível enviar" (`PainelEnvioDocumentos.jsx:82-92`) | `status=registrado` ou `duplicata` |
| 7 | Processamento EF | A | `iniciarProcessamento` → `POST /functions/v1/processar-documento` | `processamento_documentos` | mensagem `processamento: <status>` no campo do arquivo (`PainelEnvioDocumentos.jsx:424`); se o disparo falhar: `enviado; processamento podera ser iniciado na lista abaixo` (`:431`); lista mostra tipo, status, extraídos/reconhecidos/pendências, parser, tentativa e erro (`:562-569`) | `processado` / `processado_com_pendencias` / `falha`; `ja_processado=true` se repetir sem `forcar` |
| 8 | Extração dos lançamentos | A | extrator canônico (`extrato.ts`, `balancete.ts`, `caixa.ts`, `aplicacao.ts`) | `processamento_itens` | `extraídos`, `reconhecidos`, `inferidos`, `ambiguis`, `desconhecidos` | 0 itens + erro → `falha` |
| 9 | Contas/rubricas/fundos | A | `fn_referencias_processamento` (RPC, `SECURITY DEFINER`) | colunas `fundo_sugerido_id`, `rubrica_sugerida_id` dos itens | contas reconhecidas na tela legada | sem referência → desconhecido |
| 10 | Classificação automática | A | `contrato.ts` / `orquestrador.ts` | `processamento_itens.classificacao`, `confianca` | rótulos `reconhecido`/`inferido`/`ambiguo`/`desconhecido` | confiança 0,3–1,0 |
| 11 | Ambiguidades → pendências | A | `orquestrador.ts` | `pendencias` | `pendências` na lista de processamento | pendência aberta |
| 12 | Geração do processamento | A | EF | `processamento_documentos`, `processamento_itens`, `importacoes` (via `fn_registrar_importacao_processamento`) | status + tentativa + parser | `processado` |
| 13 | Promoção para staging | **U [FALTA UI no pipeline novo]** | `fn_promover_processamento_staging(p_processamento_id, p_decisoes)` | `staging_lancamentos` (status `novo`) | retorno `promovidos`, `pendentes`, `staging_ids` | `sucesso` / `sucesso_com_pendencias` |
| 14 | Aprovação | **U** | `fn_aprovar_staging(p_importacao_id, p_staging_ids, p_decisoes)` | atualiza staging para `aprovado` | botão "Aprovar staging explicitamente" (somente legado) | `lancamentos_criados` |
| 15 | Persistência em `lancamentos` | A (consequência da aprovação) | `fn_aprovar_staging` | `public.lancamentos` (status `ativo`) | linhas na aba Extrato | `qtd_lancamentos > 0` |
| 16 | Compilação analítica | **U** | `fn_compilar_competencia` → botão **Compilar competência** → **Confirmar compilação** (`Conciliacao.jsx:215-223, 444-454`) | `serie_historica_resumo`, `balancete_composicao`, `caixa_local_competencia`, `aplicacao_financeira_competencia`, `compilacao_competencia` | badge "compilada vN" / "alterações: recompilar" (`Conciliacao.jsx:126-151`), `status_analise` | fingerprint/geração estáveis na recompilação; `status='erro'` tratado como falha (`useConciliacao.js:123-128`) |
| 16b | Reconciliação (badge "conciliado") | **U** | `fn_reconciliar_competencia` → botão **Reconciliar competência** (`Conciliacao.jsx:224-232`) | `conciliacoes` | badge de situação em `v_conciliacao_detalhe` | `conciliado` / `sem_fonte` |
| 17 | Atualização da aba Extrato | A (recarrega views) | `v_lancamentos_com_documentos`, `v_resultado_liquido`, `v_saldos_fundos_competencia`, `v_saldos_aplicacoes`, `v_pendencias_resumo`, `v_documentos_competencia` | leitura | abas Consolidado / Analítico / Classificação (`ExtratoTela.jsx:107-162, 187-305, 308-386`) | lançamentos visíveis e "lançamentos ainda não importados" desaparece |
| 18 | Atualização do Dashboard | A (recarrega views) | `v_saldos_fundos_competencia`, `v_saldos_aplicacoes`, `v_balancete_composicao`, `v_caixa_local`, `v_serie_historica`, `fn_resumo`, `fn_indicadores_competencia`, `v_conciliacao_detalhe` | leitura | cards de saldo, fundos, investimento, receitas/despesas, resultado, evolução, categorias, pendências | "sem saldo carregado" desaparece **somente com balancete compilado**; sem reconciliação o badge permanece `sem_fonte` |

**Pontos de parada hoje:** etapa 13 e 14 não têm botão no painel de processamento da Edge
Function (etapa 7). O fluxo legado (Importar lançamentos) faz 13→14→15 por outra via.

---

## 4. Processamento × promoção × aprovação × compilação

| Operação | O que faz | Não faz | Quem executa | Tabela afetada |
|---|---|---|---|---|
| **Processamento** | Lê o arquivo, extrai itens, classifica, cria pendências, registra importação | Não cria `lancamentos`, não promove, não aprova, não compila | Edge Function (automática após envio; manual via Reprocessar) | `processamento_documentos`, `processamento_itens`, `pendencias`, `importacoes` |
| **Promoção** | Converte itens elegíveis em `staging_lancamentos` com status `novo` | Não aprova, não cria `lancamentos`, não compila | RPC `fn_promover_processamento_staging` | `staging_lancamentos`, `processamento_decisoes`, `pendencias`, `promocao_execucoes` |
| **Aprovação** | Transforma staging `novo` em `lancamentos` (`ativo`) e cria classificações sugeridas | Não compila saldos | RPC `fn_aprovar_staging` (humano, auditor) | `lancamentos`, `lancamento_rubrica`, `staging_lancamentos` |
| **Compilação** | Consolida lançamentos aprovados + balancete + caixa + aplicações em tabelas analíticas | Não cria lançamentos, não aprova staging | RPC `fn_compilar_competencia` (botão na Conciliação) | tabelas analíticas + `compilacao_competencia` |

**Regra de ouro:** processar ≠ promover ≠ aprovar ≠ compilar. O Dashboard só enxerga o
resultado depois da aprovação **e** da compilação.

---

## 5. Dependências reais dos cards (front → view → tabela base → documento)

Todo o Dashboard e as três abas do Extrato vêm de `usePainel`
(`front/src/hooks/usePainel.js:46-351`) e `useIndicadoresAnaliticos`
(`useIndicadoresAnaliticos.js:12-47`); o front **não recalcula** agregados do banco
(`front/src/lib/painel.js:6-10`). As views e funções finalmente aplicadas estão nas
migrations indicadas abaixo.

| Card / indicador (linha em `Dashboard.jsx`) | Superfície de banco | Tabelas base | Documento | Pré-requisito |
|---|---|---|---|---|
| **Saldo total** (faixa 273-285, `CartaoSaldoTotal.jsx:16-60`) | `v_saldos_fundos_competencia` + `v_saldos_aplicacoes` (`usePainel.js:136-148`) | `serie_historica_resumo` (bloco `conta`, fonte `balancete`), `fontes_importacao`, `fundos`, `aplicacao_financeira_competencia` | **Balancete** (+ aplicação para a parte de investimento) | processar + **compilar** |
| **Cards por fundo** (343-358) | `v_saldos_fundos_competencia` | `serie_historica_resumo` + `fontes_importacao` (`fonte='balancete'`, `status<>'erro'`) | Balancete | processar + **compilar** |
| **Conta de investimento**, aportes, resgates, rendimentos, aviso de atraso (360-371) | `v_saldos_aplicacoes` + `v_documentos_competencia` | `aplicacao_financeira_competencia`, `fundos` (natureza `aplicacao_financeira`) | Extrato de aplicação (BTG) | processar + **compilar** |
| **Receitas / Despesas ordinárias** (375-384) | `v_saldos_fundos_competencia` (fundo CC) | `serie_historica_resumo` | Balancete | compilar |
| **Despesas locais** (385-394) | `v_caixa_local` (`usePainel.js:150-154`) | `caixa_local_competencia` | Despesas locais (PDF) | processar + **compilar** |
| **Resultado ordinário / Variação do mês** (395-404) | `variacaoDoMes` sobre `v_saldos_fundos_competencia` + `v_saldos_aplicacoes` | as mesmas | Balancete (+ aplicação) | compilar |
| **Evolução do saldo total** (411-427) | `evolucaoDoSaldo` sobre as mesmas duas views | as mesmas | Balancete(s) e aplicação(ões) de **várias** competências | compilar várias competências |
| **Despesas por categoria** (429-439) | `v_balancete_composicao` + `fn_resumo('rubrica')` | `balancete_composicao`, `config_visibilidade` | Balancete | compilar + granularidade `rubrica` |
| **Situação das conciliações / Alertas / Badge** (441-502) | `v_conciliacao_detalhe` | `conciliacoes`, `status_competencia`, `pendencias`, `serie_historica_resumo` | Extrato + balancete | aprovar, compilar e **reconciliar** (`fn_reconciliar_competencia`) |
| **Pendências e cobertura** (504-540) | `v_pendencias_resumo` + `v_cobertura_competencias` | `pendencias`, `competencias`, `status_competencia` | qualquer documento/ausência | nenhuma para aparecer; aprovar/compilar/reconciliar muda o status |
| **Créditos/Débitos/Resultado (Extrato Consolidado)** | `v_resultado_liquido` (`usePainel.js:106-110`) | `lancamentos` (`status='ativo'`), `transferencias_internas` | **Extrato da conta corrente** | **aprovar staging**; não exige compilação |
| **Lançamentos detalhados (Extrato Analítico)** | `v_lancamentos_com_documentos` (`usePainel.js:169-173`) | `lancamentos`, `documento_lancamento`, `lancamento_rubrica`, `contas_origem` | Extrato + anexos | aprovar staging; papel auditor/síndico/conselho |
| **Análise da competência — indicadores #1–#8** | `fn_indicadores_competencia` (`useIndicadoresAnaliticos.js:25-27`) | `extrato_resumo_competencia`, `v_resultado_bruto`, `lancamentos`, `v_documentos_competencia`, `pendencias` | Extrato + resumo declarado | #1/#5/#6/#8 com extração; #2/#3/#4/#7 exigem aprovação |
| **Indicadores #9–#15** | mesma RPC | `v_saldos_fundos_competencia`, `v_balancete_composicao`, `v_caixa_local`, `v_saldos_aplicacoes`, `conciliacoes`, `compilacao_competencia` | Balancete, caixa, aplicação | **compilar** (+ reconciliar para #15). Hoje `disponivel=false`, valor `NULL`, estado `pendente_documentacao` (`20261130000500_indicadores_dashboard.sql:350-354`) |

**Correção importante:** o **saldo total e os cards por fundo NÃO vêm do extrato** — vêm de
`serie_historica_resumo` com `fonte='balancete'`. O extrato alimenta `lancamentos` →
`v_resultado_liquido` / `fn_resumo` / Extrato Consolidado e os indicadores #1–#8.

**A planilha-resumo não é um quinto arquivo:** seus valores declarados entram no JSON
`p_resumo` da importação do extrato e são persistidos em `extrato_resumo_competencia`
(`20261130000200_compilacao_robusta.sql:790, 978-1004`).

### 5.1 Conjunto mínimo para um Dashboard funcional e coerente

1. **Extrato de M** — obrigatório para receitas/despesas/resultado, Extrato Consolidado/Analítico, indicadores #1–#8 e pendências de classificação.
2. **Balancete de M** — obrigatório para saldo total, cards por fundo, composição, variação e evolução. Sem ele, `serie_historica_resumo` não existe.
3. **Despesas locais de M** — para o card "Despesas locais".
4. **Extrato de aplicação de M** — para "Conta de investimento", rendimentos/resgates e a parte de aplicação no saldo total. **Não existe em 2025-05**; e o parser B3 falha no BTG de 2026-10 (`aplicacao_sumario_ilegivel`).
5. **Aprovação explícita de staging** (para `lancamentos` ativos).
6. **Compilação explícita de M** (para as 4 tabelas analíticas).
7. **Reconciliação explícita** (`fn_reconciliar_competencia`) para o badge "conciliado".
8. **Competências anteriores (M-1, …)** com balancete/aplicação para `saldo_anterior` e evolução com pelo menos 2 pontos.

**Importar apenas um extrato NÃO alimenta todos os cards.** Ficam vazios/incorretos: saldo
total, cards por fundo, conta de investimento, despesas locais, resultado ordinário,
variação, evolução, despesas por categoria, conciliações e os indicadores #9–#15.

### 5.2 O que a compilação exige

* **Auditor** da competência (`20261130000400_compilacao_atomicidade_idempotencia.sql:68-71`).
* **Lançamentos:** só os `status='ativo'` que possuem staging `aprovado` com a mesma chave natural (`:217-220, 267-270`) — exige aprovação prévia.
* **Balancete, caixa e aplicação:** vêm de `processamento_itens` com processamento `processado`/`processado_com_pendencias` e `dados` estruturados (`:347-351, 395-399, 445-449, 517-521`). **Não exigem aprovação de staging**, só processamento prévio e estrutura válida.
* Não grava `conciliado`/`fechado` — isso é de `fn_reconciliar_competencia`.

---

## 6. Estratégia de "marco zero" sem apagar nada

Princípio: não reaproveitar fontes/competências/processamentos de tentativas anteriores, mas
**não excluir** nada.

### 6.1 Isolamento recomendado (depende de autorização)

1. Criar um **condomínio sintético de teste** explícito, ex.: `NIAGARA TESTE 2025-05 — E6.7.6`,
   com CNPJ sintético livre e competência **2025-05** nova.
2. **Copiar** (não mover) os mapeamentos atuais da Niágara para esse condomínio: fundos,
   rubricas, aliases e contas origem. O condomínio original fica intacto para comparação.
3. Enviar os documentos canônicos de 2025-05 (extrato v3, balancete, caixa local) **por
   esse condomínio**, com o painel novo, selecionando explicitamente 2025-05.
4. Ao final: **encerramento lógico** (membros `ativo=false`, fontes `recusado`, sessões
   revogadas), sem `DELETE`.
5. Para testar classificação sem mapeamentos: criar um **segundo** condomínio isolado com
   os mesmos documentos, porém **sem contas origem e sem aliases** — comparação A/B direta.
   Nenhum mapeamento global é removido.

### 6.2 Por que não reaproveitar o que já existe

* A competência 2025-05 real já tem uma fonte com hash `93a128cc…` (arquivo divergente).
* A competência 2026-12 tem o mesmo XLS de maio/2025 registrado por engano.
* A competência 2026-10 tem 4 fontes e 6 processamentos, incluindo 2 falhas com o parser novo.
* O bucket já contém 6 objetos; reenvio com mesmo hash cai em `duplicata`.

---

## 7. Situação do DEV — síntese

| Item | Estado |
|---|---|
| Dados financeiros (`lancamentos`, staging, importações, compilações, séries, composição, caixa, aplicações) | **todos zerados** |
| `status_competencia` | **0 linhas** — `v_cobertura_competencias` devolve `sem_fonte` e `v_conciliacao_detalhe` fica `sem_fonte` |
| Dashboard | vazio — "sem saldo carregado" / "sem conciliação"; indicadores #9–#15 indisponíveis (`disponivel=false`) |
| Processamentos | 4 antigos (`2026-11-29.1`) + 2 falhas (`2026-12-01.1-b3`) |
| Pendências | 40 (38 classificação + 2 arquivo_ilegivel) |
| Mapeamentos | preservados (19/31/7/55) |
| Edge Function | versão 14, `ACTIVE`, CORS corrigido |
| Git | HEAD `3e3b5fe…`, sem commit/push |

---

## 8. Procedimento recomendado para o primeiro teste prático (após autorização)

1. Autorizar o condomínio isolado e a cópia dos mapeamentos.
2. Usar as cópias canônicas de `dados_trabalho/documentos/2025-05/` (hash `06fe023f…`), não o arquivo divergente da pasta de origem.
3. Enviar extrato + balancete + caixa local no painel **Enviar arquivos**, com competência 2025-05 selecionada explicitamente.
4. Conferir os 3 processamentos (status `processado`/`processado_com_pendencias`).
5. Promover os itens reconhecidos (backend, decisões completas) — incluir as decisões para os 15 códigos não mapeados e água/gás.
6. Aprovar staging como auditor (`fn_aprovar_staging`).
7. Compilar a competência na aba **Conciliação** → **Compilar competência** → **Confirmar compilação**.
8. Reconciliar a competência (botão **Reconciliar competência**) para o badge "conciliado".
9. Conferir: aba Extrato com lançamentos; Dashboard com saldo por fundo (do balancete), receitas/despesas/resultado (dos lançamentos), composição do balancete e despesas locais.
10. Registrar as limitações do piloto: **sem BTG em 2025-05**, o card de aplicações fica vazio; sem competência anterior compilada, "Evolução do saldo" tem apenas um ponto.
11. Encerrar logicamente o condomínio de teste.

---

## 9. Classificação

| Item | Classificação |
|---|---|
| Fluxo até extração (etapas 1–12) | **LIBERADO** — front/EF/RPCs prontos e testados |
| Promoção e aprovação no pipeline da Edge Function | **BLOQUEADOR de interface** — falta botão (B4); backend pronto |
| Compilação | **LIBERADO** — botão existe na Conciliação; não é automática |
| Reconciliação (badge "conciliado") | **LIBERADO** — botão existe na Conciliação; também não é automática |
| Aba Extrato e Dashboard | **LIBERADO** — leem as views corretas, mas exigem `lancamentos` aprovados **e** balancete/caixa/aplicação processados e compilados |
| Documentos 2026-10 com parser B3 | **BLOQUEADOR para reprocessamento** — extrato v1 e BTG ilegível |
| Balancete/caixa/BTG de 2025-05 via parser B3 | **PENDENTE DE VALIDAÇÃO** — o piloto documentado cobre o extrato; o processamento dos complementares precisa ser conferido |
| Resíduos do DEV (3 competências, 6 fontes, 6 processamentos, 40 pendências) | **PENDENTE DE AUTORIZAÇÃO** para isolamento; nada foi apagado |
| Teste A/B sem mapeamentos | **PENDENTE DE AUTORIZAÇÃO** — cenário isolado proposto |
| Correção da validação de competência no painel novo | **PENDENTE DE AUTORIZAÇÃO** — não bloqueia se o piloto usar o modal legado |

---

## 10. Encerramento

Nenhuma operação de escrita foi executada nesta etapa. Nenhum resíduo foi removido, nenhum
mapeamento alterado, nenhuma importação realizada, PROD não acessado, Git sem commit/push.

**PARE — aguardando avaliação e autorização para o cenário isolado e para o primeiro teste prático.**
