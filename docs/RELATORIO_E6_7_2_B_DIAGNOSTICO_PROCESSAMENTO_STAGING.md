# E6.7.2-B — Diagnóstico técnico da integração processamento documental → staging

**Data:** 30/11/2026
**Etapa:** **exclusivamente diagnóstica**. Inspeção estática de código, migrations e consultas `SELECT` ao Supabase Local e DEV. Nenhuma escrita em banco, nenhuma alteração de código, nenhuma migration, deploy, commit ou push. PROD não foi acessado; outubro/2026 não foi processado.
**Classificação final: CONCLUÍDO COM RESSALVAS.**

---

## 1. Resumo executivo

O upload, o registro da fonte, a extração pelo Edge Function, a aprovação e a compilação existem e funcionam em suas respectivas fronteiras. **O elo ausente está entre a extração automática e o staging dentro do aplicativo**: a Edge Function grava `processamento_itens`, mas nenhuma RPC, trigger ou job converte esses itens em `staging_lancamentos`. O mapeamento já implementado (`integracao_staging.py`) é executado apenas por script Python local.

Há ainda um segundo desconecte: a extração de PDF é heurística (`texto`, `valores`) e não produz o JSONB estruturado que a compilação espera para compor balancete, caixa local e aplicações. Por isso esses indicadores seguem como espaços arquitetônicos na E6.7.2-A.

A arquitetura-alvo deve ter **um único caminho canônico** no aplicativo: extrair → promover para staging com decisão humana explícita → aprovar/rejeitar → compilar. Os dois caminhos atuais (navegador e Python) devem convergir sem duplicidade.

---

## 2. Arquitetura atual identificada

```
PainelEnvioDocumentos.jsx
  → Storage (bucket documentos)
  → fn_registrar_envio_documento (fontes_importacao + competencia)
  → Edge Function processar-documento
       → processamento_documentos / processamento_itens + pendencias
  ✗ [SEM PONTE] integracao_staging.py (somente script Python)
  → fn_importar_extrato_web (outro caminho: XLSX no navegador → staging)
  → fn_aprovar_staging / fn_rejeitar_staging (RPCs)
  → lancamentos + lancamento_rubrica + duplicatas
  → fn_compilar_competencia (fingerprint/geracao)
  → fn_status_compilacao / fn_indicadores_competencia
  → usePainel / useConciliacao / useIndicadoresAnaliticos → Dashboard
```

---

## 3. Fluxograma textual do processamento completo

| # | Etapa | Situação | Evidência |
|---|---|---|---|
| 1 | Upload do documento | **Implementado e comprovado** | `PainelEnvioDocumentos.jsx` envia ao Storage e chama `fn_registrar_envio_documento` |
| 2 | Registro e identificação | **Implementado e comprovado** | `fontes_importacao` com `competencia_id`, `tipo_envio`, `versao`; `config_documentos_esperados` por condomínio; hash/caminho para duplicata |
| 3 | Processamento | **Implementado** | Edge Function `processar-documento` (483 linhas), JWT + `fn_e_membro` auditor, `service_role` apenas no backend |
| 4 | Geração dos itens extraídos | **Implementado (parcial por formato)** | XLSX e CSV estruturados; PDF heurístico com `texto/valores` |
| 5 | Validação e normalização | **Parcialmente implementado** | `normalizar()` (NFD, sem acento, maiúsculas) e casamento por `contas_origem`; PDFs sem normalização contábil |
| 6 | Criação de staging | **Parcial / desconectado do app** | `fn_importar_extrato_web` cria staging no navegador; `integracao_staging.py` cria staging fora do app |
| 7 | Reconhecido / inferido / desconhecido | **Implementado na extração, parcial no staging** | Edge Function classifica; staging do navegador não grava `classificacao_origem` nem `dados_origem` |
| 8 | Decisões humanas | **Inexistente na interface** | `p_decisoes: {}` sempre; `fn_rejeitar_staging` sem botão |
| 9 | Aprovação / rejeição | **RPCs implementadas, UI parcial** | `fn_aprovar_staging` e `fn_rejeitar_staging` protegidas; só aprovação é chamada pelo front |
| 10 | Geração de lançamentos | **Implementado e comprovado** | `fn_aprovar_staging` insere `lancamentos`, `lancamento_rubrica`, candidatas a duplicata |
| 11 | Compilação da competência | **Implementado e comprovado** | `fn_compilar_competencia`, disparo manual, idempotente e atômico |

---

## 4. Inventário de componentes

### Tabelas
`fontes_importacao`, `documentos`, `competencias`, `processamento_documentos`, `processamento_itens`, `staging_lancamentos`, `staging_transacoes`, `importacoes`, `pendencias`, `lancamentos`, `lancamento_rubrica`, `documento_lancamento`, `duplicatas_candidatas`, `transferencias_internas`, `contas_origem`, `fundos`, `rubricas`, `config_documentos_esperados`, `config_subtipo_documental`, `compilacao_competencia`, `compilacao_execucoes`, `extrato_resumo_competencia`, `indicador_catalogo`, `conciliacoes`.

Todas as 9 tabelas centrais verificadas têm **RLS + FORCE RLS idênticos em Local e DEV**.

### Funções/RPCs
`fn_registrar_envio_documento`, `fn_importar_extrato_web`, `fn_aprovar_staging`, `fn_rejeitar_staging`, `fn_compilar_competencia`, `fn_status_compilacao`, `fn_indicadores_competencia`, `fn_fingerprint_competencia`, `fn_reconciliar_competencia`, `fn_resumo`, `fn_e_membro`, `fn_acessa_condominio`, `fn_usuario_atual`, `fn_transicionar_pendencia`, `fn_resolver_subtipo_documental`.

### Edge Function
`supabase/functions/processar-documento/index.ts` — contrato de entrada `{p_fonte_id, forcar}`; saída `{id, status, reprocessado, tentativa, tipo_documento, registros_*, pendencias_criadas, observacoes}`.

### Componentes frontend
`PainelEnvioDocumentos.jsx`, `useProcessamento.js`, `lib/processamento.js`, `useImportacaoExtrato.js`, `ImportacaoExtrato.jsx`, `useConciliacao.js`, `Conciliacao.jsx`, `usePainel.js`, `Dashboard.jsx`, `useIndicadoresAnaliticos.js`, `CartaoIndicadorAnalitico.jsx`, `ExtratoTela.jsx`.

### Backend Python
`scripts/importador/integracao_staging.py`, `scripts/e6643_integrar_staging.py`, parsers legados em `scripts/importador/parsers/`.

---

## 5. Contratos JSONB existentes e lacunas

| Estrutura | Formato atual | Consumidor | Lacuna |
|---|---|---|---|
| `processamento_itens.dados` (XLSX) | `{data_lancamento, historico, documento, debito, credito}` | nenhum em produção; compilação não lê | chaves não coincidem com as esperadas para composição/saldos |
| `processamento_itens.dados` (CSV) | `{competencia_origem, campos[]}` | nenhum | sem valor/tipo separados |
| `processamento_itens.dados` (PDF) | `{pagina, valores[], texto}` | nenhum | sem rubrica, fundo, seção, categoria ou aplicação |
| `processamento_documentos.resultado` | `{tipo_documento, competencia, hash_sha256, parser_versao, observacoes, limitacoes, origem}` | UI de acompanhamento | sem resumo financeiro estruturado |
| Compilação espera (série) | `{bloco, rubrica_alias, rubrica_id, fundo_id, saldo_anterior, creditos, debitos, saldo}` | `fn_compilar_competencia` | **não produzido pela Edge Function** |
| Compilação espera (composição) | `{secao, categoria, natureza, valor, rubrica_id, fundo_id}` | idem | **não produzido** |
| Compilação espera (caixa) | `{saldo_anterior, creditos_remessas, debitos_despesas, saldo_final, saldo_balancete}` | idem | **não produzido** |
| Compilação espera (aplicação) | `{aplicacao_id, saldo_anterior, aportes, rendimentos, resgates, impostos_tarifas, saldo_final, origem}` | idem | **não produzido** |
| `fn_importar_extrato_web` | `p_resumo={saldo_inicial,debito_total,credito_total,saldo_final}`; `p_linhas[]` | RPC | resumo persistido; linhas viram staging |
| `p_decisoes` | `{[staging_id]:'aprovar'}` ou `{[staging_id]:{'decisao':'aprovar'}}` | `fn_aprovar_staging` | front envia `{}` sempre |
| `fn_indicadores_competencia` | jsonb com 15 indicadores | Dashboard analítico | 7 indicadores complementares sem valor |

**Conclusão:** o contrato de saída da Edge Function e o contrato de entrada da compilação são incompatíveis. Hoje apenas os testes injetam o formato estruturado esperado.

---

## 6. Matriz de funcionalidades

| Funcionalidade | Situação |
|---|---|
| Upload e registro idempotente | **Implementado e comprovado** |
| Extração XLSX/CSV com reconhecimento por `contas_origem` | **Implementado e comprovado** |
| Extração PDF textual heurística | **Implementado (limitado)** |
| Classificação reconhecido/inferido/desconhecido na extração | **Implementado e comprovado** |
| Pendências por código desconhecido e limitação | **Implementado e comprovado** |
| Reprocessamento com `resultado_anterior` | **Implementado e comprovado** |
| Staging a partir do navegador (`fn_importar_extrato_web`) | **Implementado e comprovado** |
| Staging a partir da Edge Function no aplicativo | **Inexistente** (somente script Python) |
| `classificacao_origem` / `dados_origem` no staging do navegador | **Inexistente** |
| Decisão humana explícita para inferidos (`p_decisoes`) | **RPC pronta; UI inexistente** |
| Rejeição pela interface | **Inexistente** (RPC pronta) |
| Aprovação com fundo/rubrica obrigatórios e auditoria | **Implementado e comprovado** |
| Compilação idempotente/atômica por fingerprint | **Implementado e comprovado** |
| JSONB estruturado de documentos complementares | **Inexistente** |
| Conciliação automática | **Inexistente** (RPC manual) |
| Fornecedores / documentos fiscais no modelo de extração | **Inexistente** |
| Estado `ambiguo` em `processamento_itens` | **Previsto, mas nunca atribuído** (contador sempre zero) |

---

## 7. Problemas por criticidade

### Críticos
1. **Ponte processamento → staging ausente no aplicativo.** O usuário envia o extrato pelo painel, a Edge Function extrai, mas nada promove os itens a staging sem executar Python externo. Impacto: o teste de outubro pelo usuário não fecha o ciclo no app.
2. **Contrato JSONB incompatível para complementares.** Mesmo que o processamento rode, balancete/caixa/aplicações não geram os dados que a compilação consome. Impacto: indicadores complementares ficam vazios.
3. **`p_decisoes` vazio.** Itens inferidos não podem ser aprovados pela interface atual (a RPC exige decisão explícita). Impacto: linhas inferidas ficam presas.

### Altos
4. **Dois caminhos de staging concorrentes** (navegador e Python), com esquemas diferentes: o navegador não grava `classificacao_origem`/`dados_origem` nem `importacoes.competencia_id`; o Python grava. Impacto: rastreabilidade desigual e risco de duplicidade.
5. **Sem rejeição na interface**, embora `fn_rejeitar_staging` exista. Impacto: o único destino para um item recusado é deixá-lo pendente.
6. **Reprocessamento apaga `processamento_itens`**; a preservação do staging depende da FK `on delete set null` e da religação pelo script Python. No app, não há religação.

### Médios
7. **Classificação original da administradora não propagada** pelo caminho do navegador.
8. **Fornecedores e documentos fiscais não modelados** na extração — histórico e documento são texto livre.
9. **`ambiguo` é contabilizado mas nunca produzido**; ambiguidade real aparece como `inferido` com confiança baixa.
10. **`observacoes`/`limitacoes` são texto livre** na `resultado`, sem ligação com pendências específicas além do `staging_referencia`.

### Baixos
11. Orientação de formato e limites (20 MB) já tratados, mas sem feedback estruturado por tipo de documento complementar.

---

## 8. Riscos

- **Integridade:** dupla criação de staging se os dois caminhos forem usados para a mesma fonte; os índices únicos evitam duplicata estrita, mas as chaves naturais são construídas de forma diferente.
- **Duplicidade:** transferências, aplicações e resgates podem ser contados duas vezes se `transferencias_internas` não for alimentado de forma coordenada.
- **Rastreabilidade:** linha compilada → `fonte_id`/`linha_origem`/`geracao_id` está correta apenas para o caminho Python; no navegador falta `dados_origem`.
- **Segurança:** `service_role` existe apenas dentro da Edge Function (nunca no front); RLS/FORCE idênticos em Local/DEV; RPCs derivam condomínio do servidor; nenhuma associação cruzada foi encontrada.
- **Progressividade:** exigir os quatro documentos antes de aprovar impediria a análise inicial com extrato — a arquitetura atual do `fn_indicadores_competencia` já evita isso.

---

## 9. Diferenças entre navegador, Edge Function e Python

| Aspecto | Navegador (`fn_importar_extrato_web`) | Edge Function | Python (`e6643_integrar_staging.py`) |
|---|---|---|---|
| Onde roda | Supabase (RPC) | Supabase Edge | Máquina local |
| Parse | XLSX no próprio JS | XLSX/CSV/PDF no Deno | não faz parse; lê `processamento_itens` |
| Cria staging | **Sim** | **Não** | **Sim** |
| Persiste resumo declarado | **Sim** (`extrato_resumo_competencia`) | Não | Não |
| `classificacao_origem` / `dados_origem` | Não grava | Grava em `processamento_itens` | Grava no staging |
| `importacoes.competencia_id` | Não grava | não aplicável | Grava |
| Chamado pelo app | Sim | Sim | **Não** |
| Rastreabilidade até compilação | Parcial | Parcial | Completa |

Risco principal: manter três produtores de staging com contratos diferentes. A arquitetura final deve eliminar a dependência do Python.

---

## 10. Proposta de arquitetura de integração

1. **Fonte única de extração:** a Edge Function continua sendo o único extrator; passa a emitir `dados` estruturado por tipo documental, conforme contrato da compilação.
2. **Nova RPC `fn_promover_processamento_staging(p_processamento_id, p_decisoes)`**: lê `processamento_itens`, aplica regras por tipo documental, grava `staging_lancamentos` com `classificacao_origem`, `dados_origem`, `importacao_id` e `competencia_id` derivados da fonte, e cria pendências para desconhecidos/ambíguos. Idempotente por `processamento_item_id` e `chave_natural`. Tenant validado pelo condomínio da fonte.
3. **Decisões humanas na UI:** lista de itens inferidos/desconhecidos com `p_decisoes` explícitas e botão de rejeição usando `fn_rejeitar_staging`.
4. **Um único caminho de staging:** desativar gradualmente o parser do navegador; quando o usuário enviar o extrato, o app deve processar → promover → aprovar.
5. **Complementares não bloqueiam:** balancete/caixa/aplicações entram como enriquecimento; o extrato isolado já sustenta aprovação, compilação e indicadores calculados.
6. **Recompilação controlada:** `fn_compilar_competencia` já reage ao fingerprint; basta dispará-la após aprovação/recebimento de documento.

---

## 11. Contrato de dados proposto

**`processamento_itens.dados` (canônico por tipo):**
- `extrato`: `{data_lancamento, historico, documento, debito, credito}`.
- `balancete`: `{bloco, rubrica_alias, rubrica_id, fundo_id, saldo_anterior, creditos, debitos, saldo}` e itens de composição `{secao, categoria, natureza, valor, rubrica_id, fundo_id}`.
- `despesas_locais`: `{saldo_anterior, creditos_remessas, debitos_despesas, saldo_final, saldo_balancete, documento, data}`.
- `extrato_aplicacao`: `{aplicacao_id, saldo_anterior, aportes, rendimentos, resgates, impostos_tarifas, saldo_final, origem}`.

**Staging (campos de rastreabilidade obrigatórios):** `importacao_id`, `fonte_id`, `condominio_id`, `competencia_ano/mes`, `processamento_id`, `processamento_item_id`, `classificacao_origem`, `dados_origem`, `chave_natural`, `numero_ocorrencia`, `status`.

**Decisões humanas:** `p_decisoes = { [staging_id]: 'aprovar' | 'rejeitar' | {'decisao':'aprovar'|'rejeitar', 'justificativa': text} }`. Nenhuma aprovação sem decisão explícita para inferidos; rejeição sempre com motivo opcional mas auditado.

---

## 12. Sequência recomendada de subetapas

| Subetapa | Escopo |
|---|---|
| **E6.7.2-B1** | Contrato canônico de `processamento_itens.dados` e RPC de promoção `fn_promover_processamento_staging` |
| **E6.7.2-B2** | Emissão estruturada pela Edge Function e deploy autorizado |
| **E6.7.2-B3** | Interface de decisões (`p_decisoes`) e rejeição |
| **E6.7.2-B4** | Unificação do caminho do navegador ao fluxo de processamento |
| **E6.7.2-B5** | Alimentação de `transferencias_internas` e evitamento de dupla contagem |
| **E6.7.2-B6** | Testes de ponta a ponta com documentos artificiais e aceite do usuário |

---

## 13. Testes necessários

1. Upload → processamento → promoção → aprovação → compilação com extrato sintético.
2. Código desconhecido preservado como pendente sem bloquear os demais.
3. Item inferido sem decisão → não aprovado; com decisão → aprovado como sugerido.
4. Rejeição com motivo → auditoria e status `rejeitado`.
5. Reprocessamento com staging aprovado → preservação e religação pela chave natural.
6. Reenvio do mesmo documento → sem novo processamento (ou nova tentativa controlada).
7. Documento complementar recebido → fingerprint muda, recompilação controlada, legado preservado.
8. Dois condomínios artificiais → nenhum vazamento.
9. Duas competências → isolamento.
10. Usuário sem papel → `42501` em todas as RPCs.
11. JSONB estruturado inválido → pendência, não exceção global.
12. Falha parcial na promoção → rollback integral.

---

## 14. Critérios objetivos de aceite

- Fluxo completo rastreado de ponta a ponta ✅ (nesta etapa).
- Estruturas existentes identificadas ✅.
- Lacunas demonstradas com evidência de código ✅.
- Contrato de dados especificado ✅.
- Decisões humanas analisadas ✅.
- Riscos de duplicidade e reprocessamento documentados ✅.
- Compatibilidade multitenant avaliada (RLS/FORCE idênticos em Local e DEV) ✅.
- Progressividade preservada: extrato isolado já alimenta análise ✅.
- Complementares enriquecem sem bloquear ✅.
- Nenhuma operação proibida executada ✅.

---

## 15. Ressalvas e decisões que dependem do usuário

1. A Edge Function foi inspecionada como código-fonte; **não foi executada nem deployada**. O comportamento em runtime no DEV não foi verificado nesta etapa.
2. Não foi possível confirmar, por análise estática, se todos os PDFs reais produzem texto legível — a extração é dependente de `pdfjs-dist` e de OCR ausente.
3. Decisão do usuário necessária: se o caminho do navegador será **substituído** pela Edge Function ou mantido como alternativa complementar.
4. Decisão do usuário necessária: se instituições financeiras específicas (BTG) devem ser cadastradas por condomínio ou apenas inferidas pelo tipo de documento.
5. Decisão do usuário necessária: escopo de `fornecedores` e `documentos fiscais` — não há modelo hoje.
6. Nenhuma implementação foi iniciada; as subetapas B1–B6 dependem de autorização expressa.

---

## 16. Confirmação final

- **Nenhuma escrita em banco** foi executada: somente `SELECT` em Local e DEV.
- **Nenhuma alteração de código**, migration, policy, view ou Edge Function.
- **Nenhum** `fn_aprovar_staging`, `fn_rejeitar_staging`, compilação, reconciliação, importação ou processamento real foi executado.
- **PROD não foi acessado**; documentos reais de outubro/2026 não foram lidos para processamento.
- **Git:** HEAD `3e3b5fe`; nenhum commit, push, merge ou deploy.
- **Local e DEV permaneceram intactos:** 76/76 migrations, mesmos RLS/FORCE nas 9 tabelas centrais, nenhum dado sintético persistido.

**Não foi iniciada a implementação da E6.7.2-B. PARE E AGUARDE NOVA AUTORIZAÇÃO EXPRESSA DO USUÁRIO.**
