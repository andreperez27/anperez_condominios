# Adendo E6.7.2-B1.1 — Decisões consolidadas da promoção para staging

**Data:** 30/11/2026
**Etapa:** exclusivamente documental e diagnóstica. Nenhuma RPC, migration, tabela, policy, Edge Function, hook ou componente foi criado ou alterado.
**Documento base:** `docs/ESPECIFICACAO_E6_7_2_B1_PROMOCAO_STAGING.md` (histórico preservado; seção 18 acrescentada).
**Classificação: CONCLUÍDO COM RESSALVAS.**

---

## 1. Decisões aprovadas, justificativas e impactos

### D1 — Autorização de promoção
**Decisão.** Promoção para staging permitida aos papéis `auditor` e `sindico`. Conselho fiscal mantém consulta e revisão, sem promoção automática. Leitores não promovem. Promoção e aprovação de lançamentos são operações separadas.

**Justificativa.** Quem prepara a informação para revisão não precisa ser o mesmo que a efetiva como lançamento; o síndico frequentemente é quem recebe e organiza os documentos. Manter a aprovação restrita ao auditor preserva o ponto de validação financeira.

**Compatibilidade comprovada.** O enum `papel_membro` contém `auditor`, `leitor`, `sindico`, `conselho_fiscal`, `admin_plataforma`. A validação pode ser `fn_e_membro(v_cond,'auditor') OR fn_e_membro(v_cond,'sindico')`. `fn_aprovar_staging` e `fn_rejeitar_staging` permanecem com `fn_e_membro(...,'auditor')` — separação preservada sem alteração nelas.

**Impacto técnico.** A RPC de promoção terá checagem dupla de papel; a interface deve exibir o botão de promoção para auditor e síndico, e o de aprovação somente para auditor.

**Risco remanescente.** Se o síndico promover e o auditor não estiver disponível, o fluxo para na aprovação — comportamento intencional, mas que exige comunicação clara na tela.

### D2 — Classificação ambígua
**Decisão.** Mapear `ambiguo` para `desconhecido` em `staging_lancamentos.classificacao_origem`, preservando `ambiguo` em `dados_origem.classificacao_original`. Não ampliar o CHECK nesta etapa.

**Justificativa.** O CHECK atual aceita apenas `reconhecido`, `inferido`, `desconhecido`. Ampliá-lo exigiria migration e mudança semântica em todas as leituras; o mapeamento explícito mantém a origem sem alterar a constraint.

**Compatibilidade comprovada.** `processamento_itens.classificacao` aceita `ambiguo`; `staging_lancamentos.classificacao_origem` não aceita; `dados_origem` é `jsonb` livre. Nenhuma alteração de constraint necessária.

**Impacto técnico.** A promoção deve gravar `classificacao_origem='desconhecido'` e `dados_origem` com `classificacao_original='ambiguo'`, `confianca` original e motivo da ambiguidade. A pendência gerada deve dizer que a linha está preservada e aguarda decisão.

**Risco remanescente.** Relatórios que agrupam por `classificacao_origem` verão `desconhecido` e precisarão ler `dados_origem` para distinguir ambiguidade — rastreabilidade mantida, mas consulta mais complexa.

### D3 — Histórico de decisões
**Decisão.** Prever `processamento_decisoes` já na B1, com autoria, data, decisão, justificativa e histórico de revisões. Verificar reutilização de estruturas existentes antes de propor nova tabela.

**Verificação de reutilização (comprovada):**
- `pendencias` tem `resolucao`, `resolvida_por`, `resolvida_em`, `staging_referencia` (texto), `documento_id`, `fonte_id`, `impacto`. **Não serve como fonte canônica**: uma pendência é um registro único sobrescrito na resolução, não há versão da decisão, não há FK para `processamento_itens` (apenas texto em `staging_referencia`) e não guarda o valor anterior.
- `auditoria_log` tem `acao`, `antes`, `depois` (jsonb), `usuario_id`, `entidade_id` (texto), `txid`, RLS+FORCE. É o melhor registro de auditoria complementar, **mas não é estritamente append-only** (nenhum trigger de proteção foi encontrado), não tem FK para o item e não impõe unicidade/versão. Pode ser escrita junto com a tabela nova, não no lugar dela.
- `lancamento_rubrica` tem `status`, `origem`, `confianca`, `justificativa`, `decidido_por`, `decidido_em`, mas só existe **após** a aprovação e é keyed por `lancamento_id`, não por item de processamento. Não serve.
- Não existe tabela `processamento_decisoes` hoje (consulta retornou 0).

**Conclusão.** Criar `processamento_decisoes` append-only na B1, com trigger de proteção análogo ao de `compilacao_execucoes`, RLS + FORCE RLS, revoke triplo, owner `app_owner`, e gravar também `auditoria_log` para trilha semântica.

**Impacto técnico.** A RPC de promoção passa a ter duas escritas de rastreio: a tabela de decisões (canônica, consultável pela UI) e `auditoria_log` (trilha geral). A tabela deve guardar `versao_contrato`, `decisao`, `codigo_conta`, `rubrica_id`, `fundo_id`, `justificativa`, `decidido_por`, `decidido_em`, `processamento_item_id`, `condominio_id`.

**Risco remanescente.** Mais uma tabela de detalhe a proteger; qualquer grant indevido a `authenticated` quebraria a regra de menor privilégio — a leitura deve ocorrer por RPC.

### D4 — Confiança
**Decisão.** Não adotar limite universal de 0,6. Inferidos que afetam classificação financeira exigem confirmação humana. Reconhecidos seguem as regras de promoção já especificadas. `confianca` permanece como informação rastreável.

**Justificativa.** Um número fixo de confiança não é auditável nem configurável por condomínio e pode excluir correções legítimas ou liberar inferências arriscadas. A natureza da classificação (inferida) é o critério seguro.

**Compatibilidade comprovada.** `staging_lancamentos.confianca` é `numeric` anulável e `dados_origem` é jsonb — ambos podem guardar o valor sem nova coluna. `fn_aprovar_staging` já exige `p_decisoes` para `classificacao_origem='inferido'`.

**Impacto técnico.** A RPC de promoção não compara `confianca` com constantes; apenas a copia para o staging e para `dados_origem`. A tela de decisões mostra a confiança como informação, não como critério de liberação.

**Risco remanescente.** Evoluções futuras que queiram usar limiares precisarão de configuração por condomínio — deve ser migration separada, não regra embutida na B1.

### D5 — Parser
**Decisão.** Caminhar para um extrator canônico na Edge Function. Não remover o parser do navegador antes de testes de equivalência e cobertura. Especificar migração gradual, sem dois caminhos permanentes concorrentes.

**Justificativa.** A Edge Function já é o ponto de autorização, idempotência e rastreabilidade; o parser do navegador hoje é o único que grava o resumo declarado e o staging no app. Substituí-lo sem equivalência comprovada poderia perder dados ou duplicar fatos.

**Compatibilidade comprovada.** `fn_importar_extrato_web` grava `extrato_resumo_competencia` e staging com `classificacao_origem` nula; a promoção futura grava staging com `classificacao_origem` e `dados_origem`. As chaves naturais precisam ser idênticas para que a idempotência evite duplicatas entre os dois caminhos.

**Impacto técnico.** A migração gradual deve: (1) manter ambos os caminhos por um período; (2) exigir que a Edge Function emita o mesmo resumo declarado e as mesmas chaves; (3) executar testes de equivalência com documentos artificiais; (4) só então desativar o parser do navegador.

**Risco remanescente.** Enquanto os dois caminhos coexistirem, há risco de duplicidade se as chaves divergirem. Mitigação: contrato de chave natural idêntico e índices únicos existentes. A alteração da Edge Function exige **deploy**, não autorizado nesta etapa.

### D6 — Metadados fiscais
**Decisão.** Manter dados fiscais canônicos em `documentos`. Estabelecer vínculos rastreáveis entre documento, processamento, item e staging. Evitar duplicação. Preservar referências de auditoria da origem.

**Verificação comprovada.** `documentos` tem `id`, `condominio_id`, `tipo`, `titulo`, `numero`, `fornecedor`, `cnpj`, `data_documento`, `valor`, `competencia_id`, `fonte_id`, `hash_sha256`, `caminho`, `subtipo_documental`, com FK de `fonte_id` para `fontes_importacao`. `processamento_documentos` também referencia `fontes_importacao` e `competencias`; `processamento_itens` referencia o processamento; `staging_lancamentos` referencia `processamento_id` e `processamento_item_id`. RLS+FORCE em `documentos` e `pendencias`.

**Impacto técnico.** A promoção não deve copiar `fornecedor`/`cnpj`/`numero` para o staging; deve registrar a referência ao documento (por `fonte_id` e, se necessário, um `documento_id` explícito em migration futura) e manter `dados_origem` com o texto bruto que sustenta a origem.

**Risco remanescente.** Um `fonte_id` pode estar associado a mais de um registro em `documentos` (não há constraint de unicidade declarada para `fonte_id`); a cadeia documento → processamento é, portanto, **indireta** e pode ser ambígua. Recomenda-se avaliar, na B1, um `documento_id` explícito em `processamento_documentos` ou uma view de resolução determinística.

---

## 2. Contrato consolidado da RPC

```
fn_promover_processamento_staging(
    p_processamento_id uuid,
    p_decisoes         jsonb default '{}'::jsonb
) returns jsonb
```

- **Autorização:** `fn_e_membro(condominio,'auditor') OR fn_e_membro(condominio,'sindico')`; conselho fiscal e leitores recebem `42501`; aprovação/rejeição continuam auditor.
- **Validações:** processamento existente e em estado final; competência canônica `coalesce(d.competencia_id, f.competencia_id)`; decisões com chaves pertencentes ao mesmo processamento/condomínio.
- **Promoção:** reconhecidos com fundo/rubrica válidos promovem; inferidos e desconhecidos exigem decisão válida; `ambiguo` mapeado para `desconhecido` com origem em `dados_origem`; sem limite de confiança; fundo nunca atribuído automaticamente.
- **Decisões:** `p_decisoes[id] = {v, decisao, codigo_conta, rubrica_id, fundo_id, justificativa, decidido_por, decidido_em}`; autoria efetiva do banco; versão desconhecida é ignorada com aviso; toda decisão é gravada em `processamento_decisoes` e `auditoria_log`.
- **Saída:** `status`, `processamento_id`, `condominio_id`, `competencia_id`, `importacao_id`, contagens (`analisados`, `promovidos`, `pendentes`, `rejeitados`, `ja_existentes`, `erros_item`), `staging_ids`, `pendentes_ids`, `avisos`, `erros`, `pode_reprocessar`, `hash_insumos`, `promovido_em`.
- **Segurança:** `SECURITY DEFINER`, owner `app_owner`, `search_path = public, extensions, pg_temp`, revoke triplo, grant só a `authenticated`; nenhum `condominio_id` do cliente; lock advisory por processamento; transação única.
- **Idempotência:** `sha256(tupla + '#' + numero_ocorrencia)`, `ON CONFLICT DO NOTHING`, religação por `chave_natural` no reprocessamento, sem apagar histórico.

---

## 3. Riscos remanescentes consolidados

1. Dois caminhos de staging até a migração gradual da D5 — chaves naturais precisam ser idênticas.
2. Cadeia documento → processamento indireta (D6) — possível ambiguidade por `fonte_id`.
3. `auditoria_log` não é tecnicamente append-only; a tabela de decisões precisa de trigger próprio.
4. Separação síndico (promoção) × auditor (aprovação) pode gerar filas de espera — exige texto claro na UI.
5. Nenhuma alteração de Edge Function ou deploy foi autorizada; a emissão estruturada continua pendente.

---

## 4. Pendências que ainda exigem autorização

- Implementar a B1: migration da RPC, tabela `processamento_decisoes`, grants e testes.
- Definir se `documento_id` explícito será acrescentado em `processamento_documentos` para desambiguar a cadeia da D6.
- Definir o formato final do JSONB estruturado da Edge Function e autorizar deploy na B2.
- Autorizar testes de equivalência entre parser do navegador e Edge Function antes de desativar o primeiro.
- Definir a tela de decisões e o texto explicativo por situação na B3.

---

## 5. Confirmação final

Nenhuma RPC, migration, tabela, função, policy, view, Edge Function, hook ou componente foi criado ou alterado. Nenhum processamento documental, staging, aprovação, rejeição, lançamento, compilação ou reconciliação foi executado. Somente leitura estática e consultas `SELECT` ao Supabase Local.

Git: HEAD `3e3b5fe`, sem commit, push, merge ou deploy. Local (76/76), DEV (76/76) e PROD permaneceram sem alterações. Documentos reais de outubro/2026 não foram acessados nem processados.

**Não foi iniciada a implementação da B1. PARE E AGUARDE NOVA AUTORIZAÇÃO EXPRESSA DO USUÁRIO.**
