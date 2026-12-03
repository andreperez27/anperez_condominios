# Especificação técnica consolidada E6.7.2-B1.3 — Promoção de processamento para staging

**Data:** 30/11/2026
**Etapa:** **exclusivamente documental**. Nenhuma migration aplicada, nenhuma escrita em banco, nenhuma alteração de código, Edge Function ou Storage, nenhum processamento real, nenhum acesso a PROD.
**Referência principal a partir de agora:** este documento. Os documentos anteriores permanecem como histórico.

---

## 1. Resumo executivo

Esta especificação consolida E6.7.2-B (diagnóstico do fluxo), B1 (contrato inicial), B1.1 (decisões aprovadas) e B1.2 (rastreabilidade documental). O componente central continua sendo:

```
fn_promover_processamento_staging(p_processamento_id uuid, p_decisoes jsonb default '{}') returns jsonb
```

A promoção será a ponte transacional entre a extração da Edge Function e o staging, com decisões humanas versionadas, rastreabilidade documental, idempotência por `sha256(tupla || '#' || ocorrência)`, isolamento por condomínio e retorno estruturado inequívoco.

Decisões já tomadas: auditor e síndico promovem; aprovação/rejeição permanecem com auditor; `ambiguo` é mapeado para `desconhecido` com a origem preservada; não há limite universal de confiança; o parser do navegador será mantido temporariamente; metadados fiscais ficam em `documentos`; `documento_id` direto é a solução preferida para vínculos novos, com tabela de associação para o histórico ambíguo.

**Escopo desta especificação:** apenas documentar. A implementação depende de autorização expressa posterior.

---

## 2. Decisões consolidadas e divergências resolvidas

| Tema | Decisão adotada | Origem | Divergência resolvida |
|---|---|---|---|
| Papel na promoção | `auditor` **ou** `sindico` | B1.1 D1 | B1 havia deixado em aberto |
| Aprovação/rejeição | somente `auditor`, RPCs existentes | B1.1 D1 | — |
| `ambiguo` | vira `desconhecido` em `classificacao_origem`; original em `dados_origem.classificacao_original` | B1.1 D2 | B1.2 confirmou CHECK restritivo |
| CHECK de classificação | **não** ampliar | B1.1 D2 | — |
| Histórico de decisões | tabela `processamento_decisoes` já no bloco de estrutura | B1.1 D3 | B1 tratava `p_decisoes` como transitório |
| Confiança | sem limite fixo; inferidos financeiros exigem confirmação | B1.1 D4 | B1 sugeria 0,6 |
| Parser | Edge Function canônica; navegador mantido até equivalência | B1.1 D5 | — |
| Metadados fiscais | canônicos em `documentos`; vínculo rastreável | B1.1 D6 / B1.2 | — |
| Documento ↔ processamento | `documento_id` direto para novos; associação append-only para histórico | B1.2 | B1 assumia vínculo por `fonte_id` |
| Lançamento ← staging | `lancamentos.staging_id` nullable aditivo | B1.2 | B1 não previa FK |
| Evidência analítica | `evidencia_indicador_competencia` append-only | B1.2 | B1 não previa |

**Conflito registrado:** B1.2 recomenda `UNIQUE (condominio_id, fonte_id)` em `documentos` para desambiguar vínculos; como a cardinalidade real não foi medida, **essa constraint não faz parte da implementação autorizada** — deve ser avaliada com dados antes de qualquer migration. Adotou-se, no lugar, a associação explícita e a regra de não inferir vínculo.

---

## 3. Arquitetura de referência

```
Upload (Storage bucket documentos)
  → fn_registrar_envio_documento → fontes_importacao (hash, layout, versao, competencia_id)
  → Edge Function processar-documento → processamento_documentos / processamento_itens
  → [B1] fn_promover_processamento_staging → staging_lancamentos + pendencias + decisoes
  → [auditor] fn_aprovar_staging / fn_rejeitar_staging → lancamentos (+ staging_id)
  → fn_compilar_competencia → 4 tabelas compiladas + compilacao_execucoes
  → fn_indicadores_competencia / fn_status_compilacao → Dashboard analítico
```

Princípio inalterado: **extrato é a fonte principal**; balancete, caixa local e aplicações são complementares e não bloqueiam a análise inicial.

---

## 4. Modelo de dados (alterações previstas, não executadas)

### 4.1 Estruturas novas

| Estrutura | Finalidade | Regras |
|---|---|---|
| `processamento_decisoes` | histórico append-only de decisões humanas | `processamento_item_id`, `condominio_id`, `versao_contrato`, `decisao`, `codigo_conta`, `rubrica_id`, `fundo_id`, `justificativa`, `decidido_por`, `decidido_em`, `decisao_anterior_id` (auto-FK para revisões); RLS+FORCE, revoke triplo, owner `app_owner`, trigger anti-update/delete |
| `processamento_documento_vinculo` | compatibilidade histórica documento ↔ processamento | `processamento_id`, `documento_id`, `condominio_id`, `criterio`, `confianca`, `criado_em`; append-only |
| `promocao_execucoes` | histórico de execuções da promoção | `id`, `condominio_id`, `processamento_id`, `fingerprint`, `status`, `contagens jsonb`, `erro`, `usuario_id`, `iniciado_em`, `concluido_em`; append-only |
| `evidencia_indicador_competencia` | evidência analítica por indicador | `condominio_id`, `competencia_id`, `indicador_codigo`, `natureza`, `estado`, `documento_id`, `fonte_id`, `processamento_id`, `processamento_item_id`, `staging_id`, `lancamento_id`, `geracao_id`; append-only |

### 4.2 Colunas aditivas

| Tabela | Coluna | Regra |
|---|---|---|
| `processamento_documentos` | `documento_id uuid NULL` | FK simples para `documentos(id)` + FK composta `(documento_id, condominio_id)` → `documentos(id, condominio_id)`; UNIQUE parcial `(documento_id, parser_versao, tipo_processamento) WHERE documento_id IS NOT NULL` |
| `lancamentos` | `staging_id uuid NULL` | FK composta `(staging_id, condominio_id)` → `staging_lancamentos(id, condominio_id)`; UNIQUE `(id, condominio_id)` adicionado em staging (seguro, pois `id` já é PK); `ON DELETE SET NULL`; UNIQUE parcial `(staging_id) WHERE staging_id IS NOT NULL` |

**Nenhum backfill por inferência.** Registros históricos ficam com `NULL` e são resolvidos pela tabela de vínculo/view, se determinístico; caso contrário, permanece pendência `documento_nao_vinculado`.

### 4.3 View de resolução

`v_processamento_documento_resolvido`: prefere `processamento_documentos.documento_id`; se nulo, usa `processamento_documento_vinculo` com `confianca` máxima e `criterio` determinístico; se houver mais de um candidato com a mesma confiança, devolve `documento_id NULL` e `ambigu=true`.

---

## 5. Contrato definitivo da RPC

### 5.1 Assinatura e parâmetros

```sql
fn_promover_processamento_staging(
    p_processamento_id uuid,
    p_decisoes         jsonb default '{}'::jsonb
) returns jsonb
```

- `p_processamento_id`: obrigatório; nulo ou inválido → `processamento_invalido`.
- `p_decisoes`: `null` é tratado como `{}`; tipo não-objeto → `processamento_invalido`.
- Parâmetros futuros não alteram a assinatura nesta versão.

### 5.2 Estrutura de `p_decisoes`

```json
{
  "<processamento_item_id>": {
    "v": 1,
    "decisao": "confirmar" | "selecionar" | "manter_pendente" | "rejeitar" | "esclarecer",
    "codigo_conta": "1.1.01",
    "rubrica_id": "<uuid>",
    "fundo_id": "<uuid>",
    "justificativa": "texto",
    "decidido_por": "<uuid informativo>",
    "decidido_em": "ISO-8601 informativo"
  }
}
```

- `v` desconhecida → aviso `versao_decisao_nao_suportada`, decisão ignorada (nunca promove).
- `decidido_por`/`decidido_em` são informativos: autoria e data efetivas vêm de `fn_usuario_atual()` e `now()`.
- `rubrica_id`/`fundo_id` devem pertencer ao condomínio do processamento; caso contrário `42501`.
- `selecionar` exige conta válida em `contas_origem` ou rubrica+fundo válidos.
- `rejeitar`/`esclarecer` não promovem; criam pendência com impacto `impede`/`limita`.
- Toda decisão aceita é gravada em `processamento_decisoes` e `auditoria_log`.

### 5.3 Validações e autorização (ordem fixa)

1. `set_config('app.rpc_nome','promover_processamento_staging',true)`.
2. Lock: `pg_advisory_xact_lock(hashtextextended(p_processamento_id::text, 0))`.
3. Carregar processamento; inexistente → `nao_autorizado` (uniforme, anti-enumeração).
4. `v_cond = processamento_documentos.condominio_id`; exigir `fn_e_membro(v_cond,'auditor') OR fn_e_membro(v_cond,'sindico')`; senão `nao_autorizado`.
5. Status do processamento em `('processado','processado_com_pendencias')`; senão `processamento_invalido`.
6. Competência canônica `coalesce(d.competencia_id, f.competencia_id)`; ambas nulas → `processamento_invalido` com aviso `competencia_nao_identificada`.
7. Validar decisões: chaves devem ser itens do mesmo processamento/condomínio; id alheio → `42501` (chamada inteira recusada).
8. Resolver `importacao_id` por `(fonte_id, competencia_id)`, nunca reaproveitar `competencia_id IS NULL`.
9. Resolver `documento_id` pela view; ambíguo → `NULL` + pendência `documento_nao_vinculado`, sem bloquear os demais.

### 5.4 Retorno estruturado

Status possíveis (mutuamente exclusivos): `sucesso`, `sucesso_com_pendencias`, `sem_itens_promoviveis`, `processamento_invalido`, `nao_autorizado`, `erro`.

Campos obrigatórios:

```
status, processamento_id, condominio_id, competencia_id, documento_id, importacao_id,
analisados, reconhecidos, inferidos, desconhecidos, ambiguos,
promovidos, pendentes, rejeitados, duplicados, ja_existentes, religados, erros_item,
staging_ids, pendentes_ids, avisos, erros, pode_reprocessar, fingerprint, execucao_id, promovido_em
```

**Contagens sem ambiguidade:**

- `analisados` = total de itens lidos.
- `reconhecidos`/`inferidos`/`desconhecidos`/`ambiguos` = classificação **de origem**, soma = `analisados`.
- `promovidos + pendentes + rejeitados + ja_existentes + erros_item` = `analisados` (classes de destino mutuamente exclusivas).
- `duplicados` e `religados` são **subconjuntos** de `ja_existentes` (um mesmo item não é contado duas vezes como destino).
- `avisos` e `erros` são listas de objetos `{codigo, mensagem, item_id?}` — nunca texto livre como único retorno.

O frontend deve tratar **somente** `sucesso` e `sucesso_com_pendencias` como promoção efetivada; qualquer outro status é falha ou ausência de efeito.

### 5.5 Transação, concorrência e erro

- Uma única transação por chamada; lock advisory por processamento.
- Execução registrada em `promocao_execucoes` **antes** do bloco protegido; todos os DELETE/INSERT/UPDATE de staging e pendências dentro de `BEGIN ... EXCEPTION`.
- Em exceção: nada é gravado nos resultados; execução é marcada `erro` com mensagem; retorno `status='erro'`.
- Nenhuma exclusão de histórico; nenhuma alteração de `aprovado_em`/`aprovado_por`; nenhuma substituição de `dados_origem` de registros aprovados.

---

## 6. Contrato JSONB canônico por documento

O campo discriminador `dados.kind` (convenção, sem coluna nova) define o destino:

| `kind` | Tipo documental | Campos obrigatórios | Opcionais | Destino |
|---|---|---|---|---|
| `lancamento` | extrato mensal | `data_lancamento`, `valor` ou `debito`/`credito`, `historico` | `documento`, `data_vencimento`, `unidade_numero` | `staging_lancamentos` |
| `serie` | balancete | `bloco`, `rubrica_alias`, `saldo_anterior`, `creditos`, `debitos`, `saldo` | `rubrica_id`, `fundo_id` | compilação (`serie_historica_resumo`) |
| `composicao` | balancete | `secao`, `categoria`, `natureza`, `valor` | `rubrica_id`, `fundo_id` | compilação (`balancete_composicao`) |
| `caixa` | despesas locais | `saldo_anterior`, `creditos_remessas`, `debitos_despesas`, `saldo_final` | `saldo_balancete`, `data`, `documento` | compilação (`caixa_local_competencia`) |
| `aplicacao` | extrato de aplicações | `aplicacao_id`, `saldo_anterior`, `saldo_final` | `aportes`, `rendimentos`, `resgates`, `impostos_tarifas`, `origem` | compilação (`aplicacao_financeira_competencia`) |

Regras comuns:

- `valor` inválido/ausente → pendência `dados_insuficientes`, nunca zero.
- Fundo/rubrica ausentes → pendência; nunca atribuição automática.
- BTG é opcional e configurado por condomínio via `config_documentos_esperados`/`config_subtipo_documental`.
- **Somente `kind='lancamento'` vira staging.** Demais tipos alimentam a compilação e podem gerar pendências, evitando duplicação de documentos auxiliares em lançamentos.
- O extrator canônico é a Edge Function; o parser do navegador permanece temporariamente até testes de equivalência de chaves e resumo declarado.

---

## 7. Fluxo operacional

1. Usuário envia extrato; `fn_registrar_envio_documento` cria fonte.
2. Edge Function processa; itens com `dados.kind` e classificação original.
3. Usuário (auditor/síndico) revisa inferidos/ambíguos e envia `p_decisoes`.
4. RPC promove itens válidos, registra decisões e pendências, devolve contagens.
5. Auditor aprova itens elegíveis com `fn_aprovar_staging` (inferidos exigem `p_decisoes`); pode rejeitar com `fn_rejeitar_staging`.
6. Lançamentos recebem `staging_id` e mantêm `chave_natural`/`numero_ocorrencia`.
7. Usuário compila a competência; geração nova, fingerprint, evidência registrada.
8. Dashboard mostra indicadores com natureza/estado e pendências.

Promoção **não** é aprovação: o retorno `sucesso` significa apenas "itens disponíveis para revisão".

---

## 8. Regras de autorização

| Ação | Auditor | Síndico | Conselho | Leitor |
|---|---|---|---|---|
| Consultar documentos/processamento/staging | sim | sim | sim | sim (conforme views e gates) |
| Promover para staging | **sim** | **sim** | não | não |
| Decidir item (p_decisoes) | **sim** | **sim** (promoção) | não | não |
| Aprovar staging | **sim** | não | não | não |
| Rejeitar staging | **sim** | não | não | não |

Todas as decisões são validadas no banco; `SECURITY DEFINER`, owner `app_owner`, `set search_path = public, extensions, pg_temp`, revoke triplo, grant `EXECUTE` somente a `authenticated`. RLS+FORCE preservados. Nenhum `service_role` no front.

---

## 9. Idempotência e reprocessamento

- Chave natural: `sha256(tupla_semantica || '#' || numero_ocorrencia)`, com tupla canônica de competência, conta, data, documento, tipo, valor e histórico normalizado.
- UNIQUE existentes: `(importacao_id, chave_natural)`, `(importacao_id, fonte_id, linha_origem, numero_ocorrencia)`, `UNIQUE(processamento_item_id) WHERE ... NOT NULL`.
- Chamada repetida: `ON CONFLICT DO NOTHING` → `ja_existentes`; nunca apagar registro anterior.
- Reprocessamento: itens apagados/reinseridos deixam `processamento_item_id NULL`; nova promoção **religa** por `chave_natural` sem criar novo staging e sem alterar `status='aprovado'`.
- Documento substituído: `hash_sha256` diferente gera nova versão de processamento; `resultado_anterior` preservado; decisões anteriores mantidas em `processamento_decisoes`.
- Conflitos são devolvidos em `avisos`/`erros` com `item_id` e código; o usuário decide, nunca o sistema silenciosamente.

---

## 10. Tratamento de erros e auditoria

- `nao_autorizado`: processamento inexistente, papel inválido, item/decisão de outro condomínio.
- `processamento_invalido`: parâmetro ausente, status inadequado, competência indeterminada, JSON inválido.
- `sem_itens_promoviveis`: processamento válido sem itens do tipo `lancamento`.
- `erro`: falha interna; execução registrada com mensagem; rollback integral.
- `sucesso_com_pendencias`: pelo menos um item promovido **e** pendências/rejeições registradas.
- Auditoria: `promocao_execucoes`, `processamento_decisoes`, `auditoria_log`, `auditoria_tecnica` (quando aplicável).

---

## 11. Rastreabilidade e evidências

Cadeia: `documentos` → `fontes_importacao` → `processamento_documentos` → `processamento_itens` → `staging_lancamentos` → `lancamentos` → `compilacao_execucoes` → tabelas compiladas → `indicador_catalogo`.

- `documento_id` direto quando inequívoco; view de resolução para histórico; nunca escolher por `fonte_id` isolado.
- `lancamentos.staging_id` liga o lançamento ao staging de origem; lançamentos históricos ficam `NULL`.
- `evidencia_indicador_competencia` registra, por indicador, documento, fonte, processamento, item/lançamento, geração, natureza (declarada/calculada/verificada) e estado.
- Ausência de evidência gera pendência, **nunca valor zero**.

---

## 12. Integração frontend (escopo posterior)

- Listar processamentos concluídos (`v_processamento_documentos`) e itens por classificação.
- Tela de decisões com as cinco ações do contrato; enviar `p_decisoes` montado, nunca `{}` quando houver inferidos.
- Botão promover (auditor/síndico) com resultado estruturado: contagens, ids, avisos e erros.
- Diferenciar visualmente: processado, promovido, aprovado, lançamento criado e dado considerado na compilação.
- Botão rejeitar (auditor) com motivo.
- Consultar histórico de decisões e execuções.
- Tratar `status:'erro'` como falha, sem mensagem verde de sucesso — padrão já aplicado em `useConciliacao.compilar()`.

---

## 13. Matriz de testes (para a futura implementação)

Legenda: **U** unitário, **I** integração, **DB** banco, **S** segurança, **F** frontend.

| ID | Cenário | Preparação | Ação | Resultado esperado | Invariantes | Tipo |
|---|---|---|---|---|---|---|
| T01 | Processamento sem documento vinculado | processamento com `documento_id NULL` e nenhum vínculo | promover | itens válidos promovidos; pendência `documento_nao_vinculado`; `documento_id NULL` | nenhum vínculo inventado | I/DB |
| T02 | Documento vinculado inequivocamente | `documento_id` preenchido | promover | staging com `documento_id` correto | FK composta respeitada | DB |
| T03 | Documento histórico com vínculo indireto | vínculo na tabela de associação | promover | resolução pela view; `criterio` registrado | sem backfill | DB |
| T04 | Fonte compartilhada por dois documentos | 2 documentos, 1 fonte | promover | sem escolha por `fonte_id`; ambiguidade → pendência | não duplicar | DB |
| T05 | Decisão inválida (`v` desconhecida) | item inferido | promover com `v:99` | aviso; item permanece pendente | nunca promover por decisão inválida | I/F |
| T06 | Usuário sem permissão | perfil leitor | promover | `nao_autorizado` | nenhuma escrita | S |
| T07 | Associação entre condomínios | item/decisão de outro condomínio | promover | `42501` | chamada inteira recusada | S |
| T08 | Item duplicado | mesma chave natural | promover 2× | 2ª chamada `ja_existentes`, sem novo staging | UNIQUE respeitada | DB |
| T09 | Reprocessamento idêntico | itens apagados/reinseridos | promover | `religados`, aprovação preservada | sem novo lançamento | I |
| T10 | Processamento simultâneo | 2 conexões | promover | lock advisory serializa; sem geração redundante | 1 execução concluída | DB |
| T11 | Falha no meio da promoção | JSONB com `fundo_id` inválido | promover | `erro`, rollback integral, execução registrada | geração anterior intacta | DB |
| T12 | Histórico preservado | staging aprovado prévio | falha + nova tentativa | aprovação e `aprovado_em` inalterados | sem apagar histórico | DB |
| T13 | Lançamento sem staging histórico | lançamento legado | consultar cadeia | `staging_id NULL`, sem erro | compatibilidade | DB |
| T14 | Evidência analítica ausente | indicador sem evidência | consultar indicadores | valor `NULL`, pendência; nunca zero | não inventar | F/DB |
| T15 | Documento complementar ausente | só extrato | promover + compilar | indicadores calculados; complementares pendentes | análise não bloqueada | I |
| T16 | BTG ausente | condomínio sem config | promover | sem exigência de BTG | config por condomínio | S/I |
| T17 | Erro de comunicação | RPC rejeitada | front promover | falha, sem badge de sucesso | padrão `useConciliacao` | F |
| T18 | Retorno `status:'erro'` | mock com erro | front promover | `ok:false`, mensagem preservada | nenhum falso sucesso | F |
| T19 | Ambiguidade | item `ambiguo` | promover | `classificacao_origem='desconhecido'`, original em `dados_origem` | CHECK respeitado | DB |
| T20 | Inferido sem decisão | item `inferido` | promover sem decisão | pendente | nunca aprovar inferido automaticamente | DB |
| T21 | `selecionar` com conta de outro condomínio | decisão externa | promover | `42501` | isolamento | S |
| T22 | Rejeição | decisão `rejeitar` | promover + aprovar | item `rejeitado`, auditoria | aprovação não efetiva | I |
| T23 | Mesmo arquivo em competências diferentes | 2 fontes | promover | rastreabilidade distinta | identidade de arquivo preservada | DB |
| T24 | Mesmo documento reenviado | fonte duplicata | registrar | `duplicata`, sem novo processamento | idempotência de upload | I |

---

## 14. Plano de implementação (autorização futura)

| Bloco | Escopo | Saída |
|---|---|---|
| **B1 — Estrutura e rastreabilidade** | `documento_id`, `processamento_documento_vinculo`, `processamento_decisoes`, `promocao_execucoes`, `lancamentos.staging_id`, `evidencia_indicador_competencia`, view de resolução, grants/RLS/triggers | migration estrutural em Local e DEV |
| **B2 — RPC de promoção** | `fn_promover_processamento_staging`, contrato de decisões, idempotência, concorrência, retorno estruturado | RPC protegida e testada |
| **B3 — Contrato do extrator** | `dados.kind` e campos canônicos na Edge Function; parser do navegador em compatibilidade; deploy autorizado | extração equivalente |
| **B4 — Interface** | decisões, promoção, pendências, aprovação/rejeição, histórico | front integrado |
| **B5 — Validação** | testes das seções 13, Local × DEV, LOAD/segurança | aceite |

Ordem obrigatória: B1 → B2 → B3 → B4 → B5. Nenhum bloco foi executado.

---

## 15. Riscos residuais

1. Cardinalidade real de documentos por fonte não medida — UNIQUE adicional em `documentos` fica condicionado a medição.
2. `auditoria_log` não é append-only por trigger — tabelas próprias compensam.
3. Enquanto os dois parsers coexistirem, divergência de chave natural pode duplicar — testes de equivalência mitigam.
4. `lancamentos.staging_id` aditivo não cobre lançamentos históricos — esperado e documentado.
5. Tabela de evidência por indicador aumenta volume de dados — índices por `(condominio_id, competencia_id, geracao_id)` são necessários.
6. Síndico pode promover, mas não aprovar — exige comunicação clara para não parecer fluxo travado.

---

## 16. Decisões ainda pendentes de aprovação

1. Autorizar a implementação do bloco B1 com as estruturas propostas.
2. Confirmar a FK composta `(documento_id, condominio_id)` e a UNIQUE parcial em `processamento_documentos`.
3. Confirmar `lancamentos.staging_id` com `ON DELETE SET NULL` e UNIQUE parcial.
4. Confirmar a tabela `evidencia_indicador_competencia` no B1 (ou diferir para B3).
5. Autorizar medição da cardinalidade `documentos.fonte_id` antes de propor UNIQUE.
6. Autorizar deploy da Edge Function no B3 e testes de equivalência do parser.

---

## 17. Encerramento e respostas objetivas

**1. A especificação está suficientemente completa para iniciar a implementação?** Sim, para o bloco B1, ressalvadas as decisões de autorização da seção 16. Os blocos B2–B5 dependem da execução dos anteriores.

**2. Quais decisões ainda dependem de aprovação?** As seis listadas na seção 16, especialmente autorização do B1, das FKs compostas, da tabela de evidência e do deploy futuro.

**3. Quais riscos permanecem?** Os seis da seção 15 — nenhum compromete a integridade se as restrições propostas forem aplicadas na ordem definida.

**4. Qual deve ser a primeira etapa de implementação?** **B1 — Estrutura e rastreabilidade**, com a migration aditiva das tabelas/colunas e os testes estruturais em Local e DEV.

**Estado final:** somente arquivos Markdown foram alterados/criados; nenhuma migration aplicada; nenhum dado escrito; PROD não acessado; outubro/2026 não processado; Git HEAD `3e3b5fe`, sem commit, push, merge ou deploy; Local e DEV permanecem 76/76.

**Classificação: CONCLUÍDA. Não foi iniciada a implementação de B1, B2, B3, B4 ou B5. PARE E AGUARDE NOVA AUTORIZAÇÃO EXPRESSA DO USUÁRIO.**
