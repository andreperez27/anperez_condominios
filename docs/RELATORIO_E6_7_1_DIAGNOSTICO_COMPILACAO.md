# E6.7.1 — Diagnóstico e planejamento da compilação automática de competências

**Data:** 29/11/2026
**Etapa:** **somente diagnóstico e planejamento**. Nenhuma alteração, migration, escrita, importação, aprovação, compilação real, deploy, commit ou push. PROD não foi acessado. Nenhum `db reset`.
**Classificação: DIAGNÓSTICO CONCLUÍDO — aguardando autorização para a E6.7.2.**

---

## 1. Objetivo

Mapear o percurso completo dos dados, identificar onde o fluxo está interrompido ou depende de intervenção manual, definir as regras de uma compilação automática de competência e recomendar o mecanismo de disparo, com rastreabilidade, isolamento e validação humana preservados.

---

## 2. Arquitetura atual e fluxo de dados

### 2.1 Percurso mapeado

| # | Etapa | Componente | Estado atual |
|---|---|---|---|
| 1 | Upload no frontend | `PainelEnvioDocumentos.jsx` → Storage + `fn_registrar_envio_documento` | **Funciona**. Cria competência e `fontes_importacao` com `competencia_id`, `tipo_envio`, `versao` e detecta duplicata por hash/caminho. |
| 2 | Registro da fonte | `fontes_importacao`, `documentos` | **Funciona**. Idempotente por caminho/hash. |
| 3 | Processamento | `iniciarProcessamento()` → Edge Function `processar-documento` | **Funciona**. Chamada automaticamente após o upload e também manual (`reprocessar`). Grava `processamento_documentos` / `processamento_itens` e pendências. **Não** gera staging. |
| 4 | Identificação/classificação | Edge Function + `contas_origem` | **Parcial**. Classifica `reconhecido` / `inferido` / `desconhecido`; PDFs ficam genéticos (`inferido`). |
| 5 | Geração de staging | `fn_importar_extrato_web` (navegador) **ou** `scripts/e6643_integrar_staging.py` (backend) | **Dois caminhos paralelos**. O app usa o da RPC no navegador; o mapeamento novo do processamento automático só é executado pelo script Python, **não está ligado ao app**. |
| 6 | Aprovação/rejeição humana | `fn_aprovar_staging` / `fn_rejeitar_staging` | **Funciona**. Papel auditor, tenant da fonte, ids da própria importação, decisão explícita para inferidos, fundo obrigatório, auditoria. |
| 7 | Geração de lançamentos | `fn_aprovar_staging` → `lancamentos` + `lancamento_rubrica` + `duplicatas_candidatas` | **Funciona**. Idempotente por `(condominio_id, chave_natural)`. |
| 8 | Compilação da competência | `fn_compilar_competencia` | **AUSENTE**. Não existe no banco nem em nenhuma migration. O que existe é `fn_reconciliar_competencia`, que **lê** a série compilada, mas não a produz. |
| 9 | Atualização das estruturas de consulta | `serie_historica_resumo`, `balancete_composicao`, `caixa_local_competencia`, `aplicacao_financeira_competencia` | **Somente via importador Python legado** (`scripts/importador/promocao.py`), que faz `delete` + `insert` por competência. Fora do fluxo do app e potencialmente destrutivo. |
| 10 | Exibição no Dashboard/Extratos | `usePainel.js`, `ExtratoTela.jsx`, `Conciliacao.jsx` | **Parcial**: indicadores derivados de `lancamentos` aparecem; indicadores derivados das tabelas compiladas ficam vazios até a compilação. |

### 2.2 Pontos de interrupção

1. **Processamento → staging (principal).** A Edge Function extrai e classifica, mas não promove itens para `staging_lancamentos`. O backend implementing `integracao_staging.py` existe e foi testado, mas não é invocado por nenhuma RPC, trigger ou job. O app, hoje, só produz staging pelo caminho alternativo `fn_importar_extrato_web` (parser no navegador).
2. **Lançamentos → compilação (principal).** Não há `fn_compilar_competencia`. Aprovar gera lançamentos, mas não atualiza série, saldos, caixa, composição nem aplicações.
3. **Duplicidade de caminhos de staging.** `fn_importar_extrato_web` grava staging sem preencher `classificacao_origem` / `dados_origem`; o mapeamento do processamento preenche. A compilação precisa tratar os dois formatos sem transformar inferência em fato.
4. **`importacoes` divergente.** A RPC do navegador insere em `importacoes` sem `competencia_id` (coluna adicionada na E6.6.4.4 e nullable); o mapeamento Python preenche. A competência canônica para a compilação deve ser sempre `fontes_importacao.competencia_id`, nunca `iniciada_em` nem a coluna da importação.
5. **Importador legado destrutivo.** `promocao.py` remove linhas da competência antes de reinserir. Não é seguro reutilizá-lo como "compilação" dentro do app.

---

## 3. Componentes existentes reutilizáveis

### 3.1 Tabelas de apoio à compilação (todas com RLS + FORCE RLS em Local e DEV)

| Tabela | Papel | Observação |
|---|---|---|
| `serie_historica_resumo` | saldo por fundo/rubrica e linha "SALDO FINAL" | `ano, mes, bloco, rubrica_alias, rubrica_id, fundo_id, saldo_anterior, creditos, debitos, saldo, fonte_id, linha_origem` |
| `balancete_composicao` | composição por seção/categoria | `secao, categoria, natureza, valor, rubrica_id, fundo_id, fonte_id, linha_origem` |
| `caixa_local_competencia` | conta de despesas locais | saldos, remessas, despesas, `saldo_balancete`, adiantamento mais antigo |
| `aplicacao_financeira_competencia` | posição das aplicações | saldo anterior, aportes, rendimentos, resgates, impostos, `origem`, `data_ultima_atualizacao` |
| `status_competencia` | máquina de estados por `(competencia_id, fonte)` | `sem_fonte → importado → conciliado → fechado` |
| `conciliacoes` / `conciliacao_detalhe` / `conciliacoes_historico` | resultado da reconciliação | escrita por `fn_reconciliar_competencia` |
| `pendencias` | pendências de classificação/validação | alimentada por aprovação e reconciliação |
| `lancamentos` / `lancamento_rubrica` / `documento_lancamento` | fatos efetivados e sua evidência | base do resultado bruto/líquido |

### 3.2 Funções

| Função | Existe? | Papel |
|---|---|---|
| `fn_compilar_competencia` | **NÃO** | planejada desde a E6.6.1, nunca implementada |
| `fn_reconciliar_competencia(uuid)` | Sim | compara extrato × balancete, grava conciliações e `status_competencia`. **Lê** `serie_historica_resumo` — depende da compilação |
| `fn_resumo(...)` | Sim | agregado do Dashboard, derivado de `lancamentos` |
| `fn_aprovar_staging` / `fn_rejeitar_staging` | Sim | aprovação humana, com as garantias da E6.6.4.4 |
| `fn_importar_extrato_web` | Sim | staging via navegador, com `staging_ids_mapeados` |
| `fn_registrar_envio_documento` | Sim | upload idempotente, cria competência e fonte |
| `fn_transicionar_pendencia` | Sim | muda estado de pendência (auditor) |

### 3.3 Views e suas fontes

| View | Origem | Disponível hoje sem compilação? |
|---|---|---|
| `v_resultado_bruto`, `v_resultado_liquido`, `v_resultado_liquido_por_fundo` | `lancamentos`, `competencias`, `transferencias_internas`, `config_visibilidade` | **Sim** |
| `fn_resumo` (RPC) | `lancamentos` | **Sim** |
| `v_lancamentos_com_documentos` | `lancamentos`, `documento_lancamento`, `lancamento_rubrica`, `contas_origem` | **Sim** |
| `v_processamento_documentos` | `processamento_documentos` | **Sim** |
| `v_documentos_competencia` | `fontes_importacao`, `competencias`, `config_documentos_esperados` | **Sim** |
| `v_pendencias_resumo` | `pendencias` | **Sim** |
| `v_serie_historica` | `serie_historica_resumo` | **Não** |
| `v_saldos_fundos_competencia` | `serie_historica_resumo`, `fontes_importacao` | **Não** |
| `v_caixa_local` | `caixa_local_competencia`, `competencias` | **Não** |
| `v_balancete_composicao` | `balancete_composicao`, `config_visibilidade` | **Não** |
| `v_saldos_aplicacoes` | `aplicacao_financeira_competencia`, `fundos`, `competencias` | **Não** |
| `v_conciliacao_detalhe`, `v_cobertura_competencias` | `conciliacoes`, `status_competencia`, `config_conciliacao` | Só após reconciliação |

Todas essas views têm `security_barrier`, filtro de tenant interno e `SELECT` concedido apenas a `authenticated` — igual em Local e DEV.

---

## 4. Regras de negócio necessárias para a compilação

1. **Elegibilidade.** Somente registros de uma competência cuja fonte não esteja em erro, com `condominio_id` da própria competência, e que estejam efetivados: `staging_lancamentos.status = 'aprovado'` e/ou `lancamentos.status = 'ativo'` com fundo e rubrica resolvidos.
2. **Exclusão explícita.** Nunca compilar `novo`, `duplicado_candidato`, `conflito`, `erro_parse` ou `rejeitado`; nunca aprovar pendente durante a compilação; nunca transformar inferência em fato confirmado.
3. **Classificação original.** Preservar `classificacao_origem` (`reconhecido` / `inferido`) e `dados_origem` do staging; manter `lancamento_rubrica.status = 'sugerida'` e `origem = 'importacao'`. Inferido compilado continua sugerido e auditado, nunca "confirmado".
4. **Decisões humanas.** A compilação não altera `p_decisoes`, não muda status de staging e não cria lançamentos. Ela apenas consolida o que já foi decidido.
5. **Idempotência.** Recompilar a mesma competência não duplica linhas nem altera `criado_em`. Substituir por chave natural determinística (`condominio_id, competencia_id, fonte_id, linha_origem, rubrica_alias/bloco`), com `on conflict do update` — **sem `delete` destrutivo** como no importador legado.
6. **Reprocessamento seguro.** Recomputar apenas a competência informada; se um documento for reprocessado, a recompilação deve relegar a nova tupla sem apagar aprovações (já garantido pela FK `on delete set null` da E6.6.4.3).
7. **Rastreabilidade.** Toda linha compilada deve guardar `fonte_id` e `linha_origem`; quando originada do processamento automático, o vínculo `processamento_item_id` em staging e o JSONB `dados_origem` permitem chegar ao documento e ao parser.
8. **Isolamento.** `condominio_id` vem sempre da competência; validação `fn_e_membro(condominio, 'auditor')` antes de qualquer leitura/escrita; nenhum parâmetro do cliente define tenant.
9. **Consistência Local × DEV.** A mesma migration em ambos; nenhuma regra dependente de dado específico de ambiente.

---

## 5. Alternativas de disparo avaliadas

| Alternativa | Segurança | Confiabilidade | Desempenho | Idempotência | Manutenção | Veredito |
|---|---|---|---|---|---|---|
| **Trigger AFTER UPDATE em `staging_lancamentos` / `lancamentos`** | Difícil: dispara no meio da RPC de aprovação, antes de todas as linhas e lançamentos estarem consistentes; exige SECURITY DEFINER com validação de tenant | Baixa: transação parcial, erros não chegam ao usuário | Boa | Possível, mas frágil | Baixa (lógica escondida) | **Não recomendado** |
| **RPC `fn_compilar_competencia` chamada explicitamente (auditor)** | Alta: papel e tenant validados no banco; transação atômica e erro visível | Alta: o usuário vê o resultado e pode repetir | Adequada ao volume | Natural | Alta: uma função versionada, testável | **Recomendado** |
| **Edge Function orquestrando aprovação + compilação** | Alta, mas exige deploy e novo código secreto | Boa | Boa | Depende da RPC | Média | **Futuro**, não agora |
| **Processo assíncrono (fila / pg_cron)** | Alta se bem isolado, mas consistência eventual | Média: usuário não vê erro imediato | Boa para volumes grandes | Natural | Baixa (mais peças) | **Não necessário** no volume atual |
| **Importador Python `promocao.py`** | Fora do modelo de permissões do app | Baixa: faz `delete` + `insert` destrutivos | Boa | Não | Baixa | **Não reutilizar** |

### Recomendação técnica

Implementar **`fn_compilar_competencia(p_competencia_id uuid)` como RPC `SECURITY DEFINER`, owner `app_owner`, `search_path = public, pg_temp`, revoke triplo e grant somente a `authenticated`**, com papel `auditor` validado no banco e competência do condomínio do chamador. O front passa a ter uma ação explícita "Compilar competência" (ao lado de "Reconciliar"), executada **após** a aprovação e **antes** da reconciliação.

A sequência recomendada é: `aprovar staging → compilar competência → reconciliar competência → fechar competência`. Cada etapa é uma RPC independente, auditável e repetível. Isso mantém a validação humana nos pontos que realmente exigem decisão (o que aprovar, quando compilar, quando reconciliar) e evita o risco de compilar dados ainda inconsistentes.

Sinalização automática leve (sem gravar resultados) pode ser acrescentada depois, por trigger que apenas marque `status_competencia` como "pronto para compilar" — **não** para disparar a compilação em si.

---

## 6. Dashboard e Extratos após a compilação

| Informação | Fonte | Quando aparece |
|---|---|---|
| Resultado financeiro, receitas/despesas | `fn_resumo`, `v_resultado_bruto/liquido` | Já aparece após a aprovação |
| Extrato Analítico por lançamento | `v_lancamentos_com_documentos` | Já aparece |
| Checklist de documentos, pendências | `v_documentos_competencia`, `v_pendencias_resumo` | Já aparece |
| Saldo por fundo | `v_saldos_fundos_competencia` | **Após compilação** |
| Série histórica / saldo acumulado | `v_serie_historica` | **Após compilação** |
| Caixa local ("a comprovar") | `v_caixa_local` | **Após compilação** |
| Composição do balancete | `v_balancete_composicao` (com gate de granularidade) | **Após compilação** |
| Aplicações financeiras | `v_saldos_aplicacoes` | **Após compilação** |
| Divergências extrato × balancete | `v_conciliacao_detalhe` | **Após reconciliação** |
| Evidências de cada apontamento | `v_documentos_competencia`, `dados_origem`, `auditoria_log`, `documento_lancamento` | Disponíveis conforme cada etapa |

**Ressalva importante:** a existência de lançamentos **não** significa que os indicadores estejam conciliados. Divergência só é apontada por `fn_reconciliar_competencia`, que compara extrato e balancete dentro da tolerância do condomínio e registra `status_conciliacao`.

---

## 7. Plano de testes (somente dados artificiais)

| # | Cenário | Verificação |
|---|---|---|
| 1 | Competência sintética com 2 condomínios | isolamento e `fn_e_membro` |
| 2 | Aprovação de itens artificiais com fundo/rubrica mapeados | compilação gera as 4 estruturas |
| 3 | Compilação repetida 3× | idempotência; sem duplicata, sem mudança em `criado_em` |
| 4 | Reprocessamento do documento | aprovação preservada; recompilação relegada pela chave natural |
| 5 | Alteração de decisão humana | recompilação reflete nova decisão sem apagar auditoria |
| 6 | Item sem fundo | fora da compilação, com pendência |
| 7 | Item inferido com/sem decisão explícita | compilado como sugerido, nunca confirmado |
| 8 | Item pendente e rejeitado | nunca entra na compilação |
| 9 | Dois condomínios artificiais | nenhum vazamento entre tenants |
| 10 | Usuário sem papel auditor | `42501`, nenhuma escrita |
| 11 | Equivalência estrutural Local × DEV | mesmas colunas, constraints, RLS, grants e assinatura da RPC |
| 12 | Aprovação sem compilação | views compiladas continuam vazias; resultado bruto preenchido |
| 13 | Compilação + reconciliação | `v_conciliacao_detalhe` preenchido; divergência dentro da tolerância |

Execução prevista com `pytest` e transações **sempre revertidas**, sem tocar nos dados históricos do Local nem no DEV.

---

## 8. Proteção dos documentos reais de outubro/2026

Nenhuma ação desta etapa leu ou processou os quatro documentos reais de outubro para fins de importação. O usuário fará pessoalmente o upload pela interface. A E6.7.2 **não deve**:

- usar os arquivos reais em scripts ou fixtures;
- reprocessar os documentos já registrados no DEV;
- criar staging real de outubro;
- aprovar/rejeitar staging real;
- gerar lançamentos reais;
- executar compilação real de outubro;
- antecipar o teste do usuário na interface.

---

## 9. Local × DEV — verificação de compatibilidade

| Item | Local | DEV | Igual? |
|---|---|---|---|
| Migrations registradas | 70 / máx `20261129000700` | 70 / máx `20261129000700` | ✅ |
| `fn_compilar_competencia` | ausente | ausente | ✅ |
| `fn_reconciliar_competencia` | presente | presente | ✅ |
| 15 tabelas de negócio verificadas | todas RLS + FORCE RLS | todas RLS + FORCE RLS | ✅ |
| 9 views consultadas | `SELECT` só para `authenticated` | idem | ✅ |
| Enums `status_fonte`, `status_conciliacao`, `status_staging` | iguais | iguais | ✅ |
| Colunas de `config_documentos_esperados` | iguais | iguais | ✅ |
| Dados | 778 lançamentos, 567 composições, 105 série | 4 lançamentos, 3 série, 0 composição | **Diferente (esperado)** — histórico de cada ambiente |

Conclusão: os dois ambientes podem operar com a **mesma estrutura**; a diferença é apenas volume de dados históricos, não schema nem segurança.

---

## 10. Migrations previstas (a implementar na E6.7.2, não nesta etapa)

1. `fn_compilar_competencia(p_competencia_id uuid)` — RPC de consolidação idempotente, com papel auditor, tenant da competência, escrita nas quatro tabelas compiladas e em `status_competencia` quando aplicável.
2. Tabela de auditoria de compilação (ex.: `compilacao_log`), se necessário para rastrear quem compilou e quando — com RLS + FORCE RLS, revoke triplo e entrada na lista de grants permitidos.
3. Opcional: coluna `classificacao_origem` nas tabelas compiladas, para preservar explicitamente a origem administradora/inferida.
4. Ajuste no front: botão "Compilar competência" na tela de conciliação, desabilitado para não auditors e chamado somente após aprovação.

Nenhuma dessas migrations foi criada ou aplicada nesta etapa.

---

## 11. Riscos e ressalvas

1. **Duplicidade de caminhos de staging** — o app ainda produz staging pelo parser do navegador; o mapeamento do processamento automático não está ligado ao app. A compilação deve tratar ambos sem duplicar fatos.
2. **Perda de classificação no caminho do navegador** — `fn_importar_extrato_web` não preenche `classificacao_origem` nem `dados_origem`; só o caminho Python preenche.
3. **Importações sem competência declarada** — a RPC do navegador omite `importacoes.competencia_id`; a compilação deve usar sempre `fontes_importacao.competencia_id`.
4. **Importador legado destrutivo** — `promocao.py` faz `delete` por competência; não pode ser usado dentro do app.
5. **pgTAP local** — ainda apresenta falhas pré-existentes por volume acumulado; a validação da E6.7.2 dependerá dos testes próprios com dados sintéticos.
6. **Gate de granularidade** — `v_balancete_composicao` e `v_serie_historica` suprimem dados para papéis sem permissão; ausência de linhas não significa ausência de dados.
7. **Compilação não é reconciliação** — saldos compilados podem divergir; a divergência é apontada somente pela reconciliação.

---

## 12. Critérios objetivos de aceite para a E6.7.2

- `fn_compilar_competencia` existe, com revoke triplo, grant somente a `authenticated`, `SECURITY DEFINER`, owner `app_owner` e `search_path` fixo.
- Mesma assinatura e mesmos objetos em Local e DEV (70+N migrations alinhadas).
- Compilação repetida não duplica linhas nem altera auditoria.
- Itens pendentes/rejeitados/inferidos sem decisão nunca são promovidos.
- Classificação original e dados de origem permanecem rastreáveis até a linha compilada.
- Nenhum vazamento entre condomínios artificiais.
- Testes com dados sintéticos passam em transação revertida.
- Outubro/2026 continua reservado para upload manual pelo usuário.

---

## 13. Encerramento

Diagnóstico completo, componentes reutilizáveis identificados, estratégia de compilação definida (RPC explícita do auditor), mecanismos de atualização do Dashboard e dos Extratos mapeados, plano de testes com dados artificiais elaborado e compatibilidade Local × DEV confirmada.

**Nenhuma alteração foi executada. Aguardando autorização para implementar a E6.7.2. PARE.**
