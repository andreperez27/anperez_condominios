# E6.7.2-B1.2 — Diagnóstico de rastreabilidade documental e modelo de vínculos

**Data:** 30/11/2026
**Etapa:** **exclusivamente diagnóstica e documental**. Nenhuma migration aplicada, nenhuma escrita em Local/DEV, nenhum acesso a PROD, nenhum processamento de documento real.
**Classificação final: CONCLUÍDA COM RESSALVAS.**

---

## 1. Resumo executivo

O modelo atual distingue corretamente **identidade do arquivo** (`fontes_importacao` por hash+layout), **identidade do processamento** (`processamento_documentos` por fonte+parser+tipo) e **identidade do staging** (chave natural + item). Falta uma **identidade inequívoca do documento original** ligada ao processamento: `documentos` e `processamento_documentos` só se encontram por `fonte_id`, e não há UNIQUE que garanta uma relação 1:1.

Também é frágil o vínculo **staging → lançamento**: não existe FK direta; a ligação é feita por `(condominio_id, chave_natural)` e `(fonte_id, linha_origem, numero_ocorrencia)`. Isso permite rastrear na maioria dos casos, mas **não prova** qual linha de staging originou determinado lançamento. A compilação guarda `fonte_id`, `linha_origem` e `geracao_id`, porém não uma evidência documental estruturada por indicador.

Conclusão: o modelo é **suficiente para a operação atual**, mas **insuficiente para auditoria integral** sem um vínculo direto documento ↔ processamento e um registro explícito da evidência que sustentou cada lançamento/indicador.

---

## 2. Metodologia

- Consultas `SELECT` a `information_schema`, `pg_constraint`, `pg_indexes`, `pg_trigger`, `pg_policies`, `pg_class` no Supabase Local.
- Leitura das migrations versionadas e da Edge Function `processar-documento`.
- Leitura dos hooks/componentes que fazem upload (`uploadObjeto.js`, `useProcessamento.js`, `usePainel.js`).
- Nenhuma consulta foi executada em PROD; nenhum dado real foi lido para processamento.

---

## 3. Estrutura encontrada (por componente)

| Componente | Chave primária | FKs relevantes | UNIQUE | Observação |
|---|---|---|---|---|
| `documentos` | `id` | `condominio_id`, `competencia_id`, `fonte_id`, `lancamento_id` | `(id, condominio_id)` (redundante) | **Sem UNIQUE em `fonte_id`**; uma fonte pode ter vários documentos |
| `fontes_importacao` | `id` | `condominio_id`, `competencia_id`, `tipo_envio` | `(condominio_id, hash_sha256, layout)` | Identidade do arquivo; `competencia_id` fora do UNIQUE |
| `processamento_documentos` | `id` | `condominio_id`, `fonte_id`, `competencia_id` | `(fonte_id, parser_versao, tipo_processamento)` | **Sem `documento_id`**; versão do parser controla reprocessamento |
| `processamento_itens` | `id` | `processamento_id` (CASCADE), `condominio_id` | `(processamento_id, ordem, chave_natural)` | `dados jsonb` guarda a extração bruta |
| `staging_lancamentos` | `id` | `importacao_id`, `fonte_id`, `condominio_id` (CASCADE), `processamento_id` (CASCADE), `processamento_item_id` (**SET NULL**) | `(importacao_id, chave_natural)`, `(importacao_id, fonte_id, linha_origem, numero_ocorrencia)`, `UNIQUE(processamento_item_id)` parcial | Rastreabilidade do processamento existe |
| `importacoes` | `id` | `fonte_id`, `competencia_id`, `executado_por` | nenhuma declarada | Várias importações por fonte/competência possíveis |
| `lancamentos` | `id` | `condominio_id`, `competencia_id`, `fonte_id`, `fundo_id`, `unidade_id`, `grupo_transferencia_id` | `(condominio_id, chave_natural)`, `(condominio_id, fonte_id, linha_origem, numero_ocorrencia)` | **Sem FK para staging** |
| `anexos` | `id` | `documento_id`, `lancamento_id`, `fonte_id`, `condominio_id` | `(id, condominio_id)` | Guarda `hash_sha256`, `caminho`, `pagina`, `status`; não é escrito pelo fluxo atual |
| `compilacao_execucoes` | `id` | `condominio_id`, `competencia_id` | — | Append-only por trigger; `geracao_id`, fingerprint, contagens |
| `indicador_catalogo` | `codigo` | nenhuma | PK textual | Campo `regra` guarda **nome de view/função como texto**, sem FK |

**RLS + FORCE RLS confirmados** em: `documentos`, `fontes_importacao`, `processamento_documentos`, `processamento_itens`, `staging_lancamentos`, `importacoes`, `lancamentos`, `compilacao_execucoes`, `auditoria_log`, `indicador_catalogo`, `anexos`.

**Triggers encontrados:** `trg_auditoria_tecnica` em `documentos` e `lancamentos`; `trg_validar_subtipo_documental` em `documentos`; `trg_compilacao_execucoes_append_only` em `compilacao_execucoes`. Não há trigger de append-only em `auditoria_log`.

**Policies relevantes:** leitura de `documentos`/`lancamentos` para auditor, síndico e conselho; escrita somente auditor; leitura de processamento/staging por `fn_acessa_condominio`; escrita de staging via INSERT com `fn_e_membro`? — na verdade a policy `staging_lancamentos_escrita` tem `WITH CHECK (fn_acessa_condominio(condominio_id))` (INSERT), sem UPDATE/DELETE.

**Storage:** bucket `documentos`, path em `fontes_importacao.caminho_relativo`/`caminho_storage`; políticas `documentos_leitura` e `documentos_escrita` em `storage.objects` (definição completa não auditada nesta etapa).

**Tabelas de auditoria/evidência:** `auditoria_log` (semântica), `auditoria_tecnica` (trigger), `acesso_log`, `compilacao_execucoes`, `anexos`, `documento_lancamento`.

---

## 4. Mapa de relacionamentos

| Ligação | Classificação | Evidência |
|---|---|---|
| Upload → Storage → Fonte | **Implementada** | `uploadObjeto.js` envia ao bucket; `fn_registrar_envio_documento` cria `fontes_importacao` com hash/versão |
| Fonte → Processamento | **Implementada** | FK `processamento_documentos.fonte_id`; UNIQUE por fonte+parser+tipo |
| Processamento → Item | **Implementada** | FK `processamento_itens.processamento_id` CASCADE |
| Item → Staging | **Implementada (estrutural)** | FKs `processamento_id` e `processamento_item_id` em staging; vínculo real gravado apenas pelo script Python |
| Staging → Lançamento | **Parcial / indireta** | Sem FK; correspondência por `(condominio_id, chave_natural)` e posição |
| Lançamento → Documento fiscal | **Parcial** | `documento_lancamento` e `documentos.lancamento_id` existem, mas sem vínculo automático com a linha do extrato |
| Processamento → Documento original | **Indireta e ambígua** | Ambos ligam-se apenas a `fontes_importacao`; sem `documento_id` |
| Compilação → Evidência documental | **Parcial** | `fonte_id`, `linha_origem`, `geracao_id` nas tabelas compiladas; sem tabela de evidência por indicador |
| Indicador → View de origem | **Indireta** | `indicador_catalogo.regra` é texto |

---

## 5. Diagnóstico por componente

### 5.1 Identidade do arquivo
`fontes_importacao` UNIQUE `(condominio_id, hash_sha256, layout)`. Reenvio do mesmo arquivo no mesmo condomínio é tratado como duplicata (caminho/hash). O mesmo arquivo enviado para competência diferente gera nova fonte, porque `competencia_id` não participa do UNIQUE — correto.

### 5.2 Identidade do documento
`documentos.id` é a chave; `fonte_id` é FKs, mas **sem UNIQUE**. Não há garantia de que uma fonte corresponda a um único documento. Não foi possível verificar, nesta etapa, como as linhas de `documentos` são criadas: nenhum `INSERT` em `documentos` foi encontrado nas migrations nem nos componentes atuais (o upload escreve somente em Storage e `fontes_importacao`). **Ponto não verificável.**

### 5.3 Identidade do processamento
`processamento_documentos` UNIQUE `(fonte_id, parser_versao, tipo_processamento)`. Reprocessamento com nova versão do parser cria nova linha; com a mesma versão, reaproveita e incrementa `tentativa`, preservando `resultado_anterior`. Correto e rastreável.

### 5.4 Staging → Lançamento
Não existe `lancamentos.staging_id`. A RPC `fn_aprovar_staging` insere o lançamento com `chave_natural` e posição vindos do staging; a volta ao staging é feita por igualdade desses valores. Se houver duas linhas de staging com a mesma tupla na mesma importação (ocorrências 1 e 2), a chave inclui o número da ocorrência — ainda assim a ligação é **lógica, não referencial**. Risco: uma correção de `chave_natural` no staging após aprovação quebraria a rastreabilidade retroativa.

### 5.5 Evidências fiscais
`documentos` tem `fornecedor`, `cnpj`, `numero`, `data_documento`, `valor`, `subtipo_documental`. `anexos` acrescenta `hash_sha256`, `caminho` e `pagina`. Não há vínculo automático entre uma linha extraída do extrato e uma nota fiscal; `documento_lancamento` é o mecanismo disponível para associar manualmente.

### 5.6 Compilação e indicadores
`compilacao_competencia` guarda fingerprint, geração, versão e contagens; `compilacao_execucoes` é append-only; as tabelas compiladas guardam `fonte_id`/`linha_origem`/`geracao_id`. Não há tabela que relacione `(competencia_id, indicador, documento_id, lancamento_id, geracao_id)` — a evidência de um indicador é reconstruída por consulta, não registrada.

---

## 6. Lacunas e riscos

1. **CRÍTICO — documento ↔ processamento ambíguo:** uma fonte pode ter vários documentos e vários processamentos; não há como provar qual documento original sustentou cada processamento.
2. **CRÍTICO — staging ↔ lançamento sem FK:** rastreabilidade por igualdade de chave, não por referência.
3. **ALTO — evolução de competência não verificável na fonte:** `competencia_id` da fonte e do processamento podem divergir se a competência for corrigida; não há constraint de igualdade.
4. **ALTO — compilação sem evidência estruturada por indicador.**
5. **MÉDIO — `anexos` e `documentos` não escritos pelo fluxo atual:** podem conter dados legados sem ligação com o processamento automático.
6. **MÉDIO — `auditoria_log` sem proteção append-only:** histórico semântico pode ser alterado.
7. **BAIXO — `documentos` UNIQUE `(id, condominio_id)` é redundante** e não auxilia a rastreabilidade.

---

## 7. Alternativas de modelagem

### Alternativa 1 — Acrescentar `documento_id` em `processamento_documentos`
**Vantagens:** vínculo direto, 1:1 por processamento; permite FK composta `(documento_id, condominio_id)` garantindo mesmo tenant; simples de consultar.
**Riscos:** linhas históricas ficariam com `NULL` (não se pode adivinhar o documento); se uma fonte tiver vários documentos, é preciso regra determinística de resolução.
**Viabilidade:** migration aditiva, sem exclusão; `documento_id` nullable + UNIQUE parcial `(documento_id, parser_versao, tipo_processamento) WHERE documento_id IS NOT NULL`.

### Alternativa 2 — Manter relação indireta por `fonte_id`
**Vantagens:** nenhuma migration; funciona hoje.
**Riscos:** ambígua quando há mais de um documento por fonte ou mais de um processamento por fonte; não atende ao requisito de auditoria integral.
**Viabilidade:** insuficiente como modelo final.

### Alternativa 3 — Estrutura intermediária de associação
`processamento_documento_vinculo (processamento_id, documento_id, condominio_id, criterio, confianca, criado_em)` append-only.
**Vantagens:** suporta múltiplos documentos por processamento, registros históricos ambíguos e revisões sem apagar nada; permite vínculo determinístico ou probabilístico com `criterio`.
**Riscos:** mais uma tabela, mais consultas; exige view de resolução para não criar duas fontes de verdade.
**Viabilidade:** adequada como camada de compatibilidade.

### Recomendação
**Alternativa 1 como fonte canônica para vínculos novos + Alternativa 3 para o histórico ambíguo**, com uma view `v_processamento_documento_resolvido` que prefere `documento_id` direto e cai para o vínculo intermediário quando `documento_id IS NULL`. A Alternativa 2 é mantida apenas como fallback transitório, não como modelo final. Nenhuma exclusão ou backfill adivinhado.

---

## 8. Proposta de modelo recomendado (não implementado)

| Elemento | Regra proposta |
|---|---|
| Documento | `documentos.id`; metadados fiscais permanecem canônicos aqui |
| Arquivo | `fontes_importacao(hash_sha256, layout, caminho_relativo, versao)` |
| Versão do documento | `processamento_documentos.parser_versao` + `tentativa` + `resultado_anterior` |
| Upload | `fontes_importacao.id` + `enviado_por` + `detectado_em` |
| Fonte | `fontes_importacao` com `competencia_id` |
| Processamento | `processamento_documentos` com `documento_id` novo (nullable) |
| Itens | `processamento_itens` com UNIQUE existente |
| Decisões | `processamento_decisoes` append-only (B1) |
| Staging | `staging_lancamentos` com `processamento_item_id` e `dados_origem` |
| Lançamento | acrescentar `lancamentos.staging_id uuid NULL REFERENCES staging_lancamentos(id)` (aditivo) |
| Evidência da compilação | nova `evidencia_indicador_competencia (condominio_id, competencia_id, indicador_codigo, documento_id, lancamento_id, fonte_id, geracao_id)` append-only |
| Índices | FKs e `(condominio_id, competencia_id)` nas tabelas novas |
| Integridade | FK composta `(documento_id, condominio_id)` quando aplicável; RLS + FORCE; revoke triplo |
| Histórico | colunas novas nullable; nenhum `UPDATE` em registros antigos; append-only nas tabelas de decisão/evidência |

---

## 9. Cenários de teste (a especificar na B1.3)

1. Mesmo documento enviado duas vezes → duplicata, sem novo processamento.
2. Mesmo arquivo em duas competências → duas fontes distintas, rastreáveis.
3. Arquivos diferentes com conteúdo idêntico → distinção por hash+layout.
4. Documento retificado após processamento → vínculo novo, histórico preservado.
5. Documento substituído após promoção → staging anterior intacto, origem do lançamento inalterada.
6. Reprocessamento após atualização do extrator → nova tentativa, `resultado_anterior` preservado.
7. Dois processamentos simultâneos do mesmo documento → lock advisory, sem duplicidade.
8. Falha transacional na promoção → rollback integral, erro registrado.
9. Documento com mais de uma fonte → vínculo explícito escolhido por regra determinística.
10. Mais de um documento na competência → nenhum indicador misturado.
11. Tentativa de associar documento de outro condomínio → `42501`.
12. Tentativa de acessar processamento de outro condomínio → `42501`.
13. Preservação da origem de lançamentos já aprovados após reprocessamento.

---

## 10. Impacto sobre `fn_promover_processamento_staging`

A RPC prevista na B1 deve:

- derives `condominio_id` do processamento e validar auditor/síndico;
- gravar `documento_id` no staging **somente quando a resolução for inequívoca**; caso contrário, deixar nulo e criar pendência `documento_nao_vinculado`;
- não escolher por `fonte_id` sozinho quando houver mais de um documento candidato;
- gravar a evidência em `processamento_decisoes` e, quando a tabela de evidência existir, em `evidencia_indicador_competencia`;
- preservar `dados_origem` com hash do arquivo, Versão do parser e classificação original;
- usar FK composta para impedir referência cruzada entre condomínios.

---

## 11. Ressalvas e pontos não verificáveis

1. **Não foi possível verificar como `documentos` é populado** — nenhum `INSERT` foi encontrado em migrations ou no front; pode haver fluxo legado fora do repositório.
2. A cardinality real `documentos.fonte_id` (quantos documentos por fonte existem hoje) **não foi medida**; a recomendação de UNIQUE depende dessa medição.
3. As políticas completas de `storage.objects` não foram auditadas, apenas seus nomes.
4. A definição exata de `documento_lancamento` (relação documento ↔ lançamento) não foi aprofundada além da FK.
5. Cenários de concorrência e falha foram **descritos**, não executados.
6. Nenhuma alteração foi feita em Local/DEV/PROD; o diagnóstico é estático.

---

## 12. Conclusão e classificação

**CONCLUÍDA COM RESSALVAS.** O mapa de vínculos está suficientemente definido para avançar à **E6.7.2-B1.3 — Especificação técnica final consolidada da promoção para staging**, desde que a B1.3 registre explicitamente: (a) vínculo direto `documento_id` com fallback por associação histórica, (b) `staging_id` em `lancamentos`, (c) tabela de evidência por indicador, e (d) as ressalvas acima como decisões a validar.

**Não foi iniciada a B1.3 nem qualquer implementação. PARE E AGUARDE NOVA AUTORIZAÇÃO DO USUÁRIO.**
