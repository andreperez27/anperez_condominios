# Especificação E6.7.2-B1 — Promoção de processamento para staging

**Data:** 30/11/2026
**Etapa:** **especificação técnica**. A RPC aqui descrita **não foi criada**; nenhuma migration, função, tabela, policy, componente ou dado foi alterado.
**Referência:** `docs/RELATORIO_E6_7_2_B_DIAGNOSTICO_PROCESSAMENTO_STAGING.md`.
**Classificação: CONCLUÍDO COM RESSALVAS.**

---

## 1. Arquitetura atual comprovada

Estruturas verificadas por consulta a `information_schema`, `pg_constraint`, `pg_indexes`, `pg_policies` e `information_schema.role_table_grants` no Supabase Local (e confrontadas com o diagnóstico):

- `processamento_itens`: `id`, `processamento_id`, `condominio_id`, `ordem`, `linha_origem`, `classificacao`, `codigo_conta`, `descricao_origem`, `fundo_sugerido_id`, `rubrica_sugerida_id`, `confianca`, `dados jsonb`, `chave_natural`, `criado_em`. CHECK de `classificacao` aceita **reconhecido, inferido, ambiguo, desconhecido**. UNIQUE `(processamento_id, ordem, chave_natural)`.
- `staging_lancamentos`: possui `processamento_id`, `processamento_item_id`, `classificacao_origem`, `dados_origem`, `importacao_id`, `fonte_id`, `condominio_id`, `competencia_ano/mes`, `linha_origem`, `texto_origem`, `valor`, `tipo_movimento`, `chave_natural`, `numero_ocorrencia` (default 1), `status` (default `novo`), `mensagem`. CHECK de `classificacao_origem` aceita **apenas reconhecido, inferido, desconhecido** — **não aceita `ambiguo`**.
- Índices de unicidade no staging: `(importacao_id, chave_natural)`, `(importacao_id, fonte_id, linha_origem, numero_ocorrencia)` e `UNIQUE (processamento_item_id) WHERE processamento_item_id IS NOT NULL`.
- FKs: `processamento_item_id → processamento_itens ON DELETE SET NULL`; `processamento_id → processamento_documentos ON DELETE CASCADE`.
- Policies: `processamento_itens_leitura` (SELECT com `fn_acessa_condominio`); `staging_lancamentos_leitura` (SELECT com `fn_acessa_condominio`); `staging_lancamentos_escrita` (INSERT, **sem qualificador**). **Não há policy de UPDATE nem DELETE no staging.**
- Grants: `app_owner` tem **SELECT** em `processamento_itens` e **SELECT, INSERT, UPDATE, DELETE** em `staging_lancamentos`; `service_role` tem acesso amplo; `authenticated` não tem acesso direto a `processamento_itens`.
- `fontes_importacao` tem `condominio_id`, `competencia_id`, `tipo_envio`, `hash_sha256`, `versao` — é a origem canônica de competência.
- `importacoes` tem `competencia_id` (migration 000600), usada pelo resolvedor de competência.
- `documentos` tem `fornecedor`, `cnpj`, `numero`, `data_documento`, `valor`, `subtipo_documental`, `fonte_id` — metadados fiscais existem, mas **não há vínculo direto com `processamento_itens`** (somente via `fonte_id` → `fontes_importacao`).
- `fn_importar_extrato_web` devolve `importacao_id`, `staging_ids`, `staging_ids_mapeados`, `staging_ids_pendentes`, `pendencias_mapeamento`.
- `fn_aprovar_staging(p_importacao_id uuid, p_staging_ids uuid[], p_decisoes jsonb)` usa `p_decisoes` apenas para liberar itens `inferido`; `fn_rejeitar_staging(p_importacao_id uuid, p_staging_ids uuid[], p_motivo text)` devolve `integer`.
- `fn_compilar_competencia`, `fn_status_compilacao`, `fn_indicadores_competencia`: `jsonb`.

---

## 2. Problema que a RPC resolverá

Hoje a Edge Function grava `processamento_itens` e pendências, mas **não promove nada a staging no aplicativo**. O único mapeamento implementado é o Python `integracao_staging.py`, executado fora do app. A RPC proposta será a ponte transacional, multitenant e idempotente entre a extração e o fluxo de aprovação, preservando a origem e a classificação da administradora.

---

## 3. Contrato de entrada (proposto)

```
fn_promover_processamento_staging(
    p_processamento_id uuid,
    p_decisoes         jsonb default '{}'::jsonb
) returns jsonb
```

Validações obrigatórias, nesta ordem:

1. `p_processamento_id` não nulo; caso contrário `22023`.
2. Carregar `processamento_documentos`; se inexistente, `42501` (erro uniforme, sem enumeração).
3. `v_cond = processamento_documentos.condominio_id`; exigir `fn_e_membro(v_cond, 'auditor')` — a promoção **escreve staging**, portanto exige papel de operador autorizado. Alternativa a decidir: permitir `fn_acessa_condominio` para promoção e restringir apenas aprovação/rejeição.
4. `status IN ('processado','processado_com_pendencias')`; recusar `processando`, `recebido`, `falha` com `22023`.
5. Competência canônica: `coalesce(d.competencia_id, f.competencia_id)`; se ambas nulas, retornar `status: 'erro'` com aviso `competencia_nao_identificada` — **não inferir pelo nome do arquivo nem por `importacoes.iniciada_em`**.
6. `p_decisoes`: se `null`, usar `{}`; se não for objeto JSON, `22023`; chaves devem ser UUIDs de itens **do mesmo processamento e condomínio**, senão `42501` (rejeita a chamada inteira, nunca filtra silenciosamente).
7. Parâmetros futuros opcionais (compatibilidade): `p_forcar boolean default false`, `p_limite integer default null` — não necessários na primeira versão, mas o formato de retorno deve aceitar avisos de limite.

---

## 4. Contrato de saída (proposto)

Retorno `jsonb` estruturado (nunca apenas texto):

```json
{
  "status": "promovido" | "promovido_com_pendencias" | "erro",
  "processamento_id": "...",
  "condominio_id": "...",
  "competencia_id": "...",
  "importacao_id": "...",
  "analisados": 0,
  "promovidos": 0,
  "pendentes": 0,
  "rejeitados": 0,
  "ja_existentes": 0,
  "erros_item": 0,
  "staging_ids": [],
  "pendentes_ids": [],
  "avisos": [ {"codigo": "...", "mensagem": "..."} ],
  "erros": [ {"item_id": "...", "codigo": "...", "mensagem": "..."} ],
  "pode_reprocessar": true,
  "hash_insumos": "...",
  "promovido_em": "..."
}
```

`hash_insumos` deve ser SHA-256 canonizado de `(processamento_id, tentativa, ids/ordem/chave_natural/classificacao/confianca/dados, decisoes)` para permitir detectar mudanças entre chamadas sem depender de `now()`.

---

## 5. Estrutura proposta para `p_decisoes`

Objeto indexado pelo **id do item de processamento**:

```json
{
  "<item_uuid>": {
    "v": 1,
    "decisao": "confirmar" | "selecionar" | "manter_pendente" | "rejeitar" | "esclarecer",
    "codigo_conta": "1.1.01",
    "rubrica_id": "<uuid>",
    "fundo_id": "<uuid>",
    "justificativa": "texto livre",
    "decidido_por": "<uuid do perfil>",
    "decidido_em": "ISO-8601"
  }
}
```

Regras do contrato:

- `v` é a versão do contrato; versões desconhecidas geram aviso e são ignoradas (não promovem).
- `decidido_por` e `decidido_em` são **informativos**; a autoria efetiva é `fn_usuario_atual()` e `now()`, gravados no banco — o cliente não é autoridade.
- `rubrica_id` e `fundo_id`, quando informados, devem pertencer ao mesmo condomínio; caso contrário `42501`.
- `selecionar` exige `codigo_conta` válido em `contas_origem` do condomínio ou `rubrica_id`+`fundo_id` válidos.
- `rejeitar` e `esclarecer` não promovem e criam pendência com impacto `impede`/`limita`, respectivamente.
- Valores permitidos devem ser validados no banco; decisão inválida não pode silenciosamente virar "confirmar".

**Lacuna a corrigir na implementação futura:** `p_decisoes` é transitório. O banco **não possui** tabela de decisões; `pendencias.resolucao` e `auditoria_log` não registram, hoje, a associação item → decisão → usuário → versão. Recomenda-se tabela append-only `processamento_decisoes` (`processamento_item_id`, `decisao`, `codigo_conta`, `rubrica_id`, `fundo_id`, `justificativa`, `decidido_por`, `decidido_em`, `versao_contrato`) com RLS+FORCE, revoke triplo e owner `app_owner`. Isso exigirá migration própria, fora desta especificação.

---

## 6. Regras de promoção por situação do item

| Situação do item | Ação proposta | Observação |
|---|---|---|
| `reconhecido`, `codigo_conta` e `fundo_sugerido_id` válidos | Promover | `classificacao_origem='reconhecido'`, `status='novo'` |
| `reconhecido` sem fundo | Pendente `sem_fundo` | **Nunca** atribuir fundo automaticamente |
| `inferido` sem decisão | Pendente `decisao_requerida` | Não promover; a RPC de aprovação já exige `p_decisoes` |
| `inferido` com decisão `confirmar`/`selecionar` | Promover como **sugerido** | `classificacao_origem='inferido'`; nunca confirmar automaticamente |
| `desconhecido` sem decisão | Pendente `conta_desconhecida` | Não bloqueia os demais |
| `desconhecido` com `selecionar` válido | Promover com `classificacao_origem='inferido'` e registrar decisão | CHECK do staging não aceita `desconhecido` como "validado"; a origem real fica em `dados_origem` |
| `ambiguo` | Pendente `ambiguidade` | **CHECK do staging não aceita `ambiguo`**; mapear para `desconhecido` em `classificacao_origem` e preservar `dados_origem.classificacao_original='ambiguo'` |
| `confianca < 0.6` (mesmo reconhecido) | Pendente `baixa_confianca` | Decisão explícita pode promover como sugerido; limite configurável por condomínio (a decidir) |
| Valor/tipo/data ausentes ou inválidos | Pendente `dados_insuficientes` | Não preencher com zero |
| Duplicata (`chave_natural`) | `ja_existentes += 1` | `ON CONFLICT DO NOTHING`; nunca apagar registro anterior |
| Item já vinculado a outro staging | `ja_existentes += 1` | Unicidade parcial por `processamento_item_id` |
| Decisão de outro item/processamento/condomínio | Chamada inteira recusada `42501` | Anti-associação cruzada |

Divergências entre documentos são registradas como pendências/situações a esclarecer, **nunca** como erro da administradora ou do síndico.

---

## 7. Idempotência e reprocessamento

- **Chave do item:** `processamento_itens.id` é a identidade estável dentro do processamento; `chave_natural` do item é a chave semântica da linha extraída.
- **Chave do staging:** `sha256(tupla_semantica || '#' || numero_ocorrencia)`, com tupla = competência, conta, data, documento, tipo, valor, histórico normalizado — mesmo algoritmo de `integracao_staging.py`.
- **`numero_ocorrencia`:** contador por tupla dentro do documento (1, 2, ...), para preservar duplicatas reais como registros distintos.
- **Chamadas repetidas:** `INSERT ... ON CONFLICT (importacao_id, chave_natural) DO NOTHING` e `ON CONFLICT (processamento_item_id) WHERE ... DO NOTHING`; retornar `ja_existentes`.
- **Reprocessamento:** a Edge Function apaga e reinsere `processamento_itens`; o staging sobrevive com `processamento_item_id NULL`. A nova promoção deve **religar** (`UPDATE ... SET processamento_item_id = ... WHERE importacao_id = ... AND chave_natural = ... AND processamento_item_id IS NULL`) sem criar novo registro e sem alterar `status='aprovado'`.
- **Documento substituído:** `hash_sha256` diferente + mesma fonte gera nova tentativa; `resultado_anterior` preservado; a promoção usa a tentativa atual e não apaga histórico.
- **Falha parcial:** transação única; se qualquer item inválido gerar exceção, nada é gravado (exceto o registro de erro da execução, se adotado padrão análogo ao de compilação).

---

## 8. Estratégia transacional

1. Adquirir `pg_advisory_xact_lock(hashtextextended(p_processamento_id::text, 0))`.
2. Validar entrada e carregar processamento/fonte/competência/itens.
3. Resolver/criar `importacoes` por `(fonte_id, competencia_id)` — nunca reaproveitar `competencia_id IS NULL`.
4. Abrir bloco `BEGIN ... EXCEPTION` (subtransação) envolvendo **todas** as escritas de staging e pendências.
5. Por item: decidir, promover ou registrar pendência; acumular contagens.
6. Registrar auditoria semântica (`auditoria_log`, ação `promover_processamento`) com contagens e avisos.
7. Fechar transação; em erro, marcar execução/erro e devolver `status:'erro'` sem alterações parciais.
8. Nenhuma exclusão automática de histórico; nenhuma atualização indevida de `aprovado_em`/`aprovado_por`.

---

## 9. Segurança e multitenancy

- `SECURITY DEFINER`, owner `app_owner`, `set search_path = public, extensions, pg_temp`.
- `revoke all ... from public, anon, authenticated` + `grant execute ... to authenticated`.
- `condominio_id` gravado no staging vem **sempre** do `processamento_documentos`; nenhum campo do cliente é autoridade.
- `fn_e_membro(v_cond, 'auditor')` antes de qualquer escrita (ou `fn_acessa_condominio`, se o usuário decidir permitir promoção a qualquer membro — decisão pendente).
- Itens e decisões são validados quanto ao pertencimento ao mesmo processamento/condomínio; qualquer id alheio recusa a chamada inteira com `42501`.
- FKs e RLS/FORCE existentes permanecem; **não** ampliar grants a `authenticated` nas tabelas de detalhe.
- `service_role` continua restrito ao backend/Edge Function; nunca no frontend.
- Mesma migration/devem ser aplicável em Local e DEV; PROD fora de escopo.

---

## 10. Pseudocódigo da futura RPC

```
fn_promover_processamento_staging(p_processamento_id, p_decisoes):
    set_config('app.rpc_nome','promover_processamento_staging',true)
    pg_advisory_xact_lock(hashtextextended(p_processamento_id::text,0))

    d := select * from processamento_documentos where id = p_processamento_id
    if d is null or not fn_e_membro(d.condominio_id,'auditor'): raise 42501
    if d.status not in ('processado','processado_com_pendencias'): raise 22023

    competencia := coalesce(d.competencia_id, f.competencia_id)
    if competencia is null: return erro 'competencia_nao_identificada'

    validar p_decisoes (objeto; chaves = itens do mesmo processamento/condominio)
    importacao := resolver_importacao(f.fonte_id, competencia)   # nunca competencia nula

    begin
        hash_insumos := sha256(canonico(d, itens, decisoes))
        if existe execucao com mesmo hash e concluida: return idempotente sem gravar

        for item in itens order by ordem:
            decisao := p_decisoes[item.id]
            classificacao := avaliar(item, decisao)
            if classificacao = 'promover':
                tupla := tupla_semantica(item, competencia)
                occ := contador_por_tupla[tupla] + 1
                chave := sha256(tupla || '#' || occ)
                insert staging (... processamento_item_id, classificacao_origem,
                                dados_origem, chave_natural, numero_ocorrencia, status='novo')
                  on conflict (importacao_id, chave_natural) do nothing
                  on conflict (processamento_item_id) where ... do nothing
                if conflito: religar se processamento_item_id is null; ja_existentes++
            else:
                insert pendencia especifica (motivo, impacto, item, fonte, competencia)
                pendentes++ / rejeitados++ conforme decisao

        insert auditoria_log ('promover_processamento', contagens, hash_insumos)
        update execucao -> concluida
        return jsonb estruturado
    exception when others then
        registrar erro, devolver status='erro', nada parcial
    end
```

---

## 11. Alterações necessárias no banco (futuras)

| Alteração | Motivo |
|---|---|
| Criar `fn_promover_processamento_staging` | ponte processamento → staging |
| Criar `processamento_decisoes` (append-only) | persistir histórico de decisões humanas |
| Grant mínimo de `SELECT` a `app_owner` em tabelas de insumo ainda não garantidas | execução da RPC `SECURITY DEFINER` |
| Opcional: ampliar CHECK de `staging_lancamentos.classificacao_origem` | aceitar `ambiguo` explicitamente, se o usuário decidir; alternativa é mapear para `desconhecido` |
| Opcional: tabela de limite de confiança por condomínio | parametrizar `0.6` sem código fixo |

Nenhuma dessas alterações foi feita nesta etapa.

---

## 12. Alterações necessárias no frontend (futuras)

- Após `iniciarProcessamento`, chamar `fn_promover_processamento_staging` e exibir contagens/avisos.
- Tela de decisões: listar itens inferidos/desconhecidos/ambíguos/baixa confiança com opções `confirmar`, `selecionar`, `manter_pendente`, `rejeitar`, `esclarecer`.
- Enviar `p_decisoes` montado a partir dessa tela; **nunca** `{}` quando houver inferidos.
- Botão de rejeição usando `fn_rejeitar_staging` com motivo.
- Exibir `staging_ids_mapeados` / `staging_ids_pendentes` devolvidos pelo importador e os ids promovidos pela nova RPC.
- Manter o fluxo progressivo: extrato isolado já pode ser promovido, aprovado e compilado; complementares apenas enriquecem.

---

## 13. Matriz de testes (futuros)

1. Processamento XLSX sintético → itens reconhecidos promovidos.
2. Inferido sem decisão → pendente; com decisão → promovido como sugerido.
3. Código desconhecido → pendente, demais promovidos.
4. Item ambíguo → pendente, `dados_origem` preserva `ambiguo`.
5. Baixa confiança → pendente até decisão.
6. Fundo ausente → pendente, sem atribuição automática.
7. Decisão `selecionar` com conta/rubrica de outro condomínio → `42501`.
8. Decisão de item de outro processamento → `42501`.
9. Chamada repetida sem mudança → `ja_existentes`, nenhum duplicado.
10. Duplicatas reais → ocorrências 1 e 2, chaves distintas.
11. Reprocessamento (itens apagados/reinseridos) → religação, aprovação preservada.
12. Falha simulada no meio da promoção → nada gravado, erro registrado.
13. Competência nula na fonte e no processamento → erro sem inferência.
14. Dois condomínios e duas competências → isolamento total.
15. Usuário sem papel auditor → `42501`.
16. Compatibilidade Local × DEV (mesma assinatura, RLS, grants).

Todos com fixtures artificiais e transação revertida; nenhum documento real de outubro.

---

## 14. Critérios objetivos de aceite

- RPC existe, protegida, com retorno estruturado. ✅ a validar na implementação
- Promoção de reconhecidos com fundo/rubrica válidos.
- Inferidos e desconhecidos nunca promovidos sem decisão válida.
- Classificação original preservada em `classificacao_origem`/`dados_origem`.
- Itens ambíguos e de baixa confiança permanecem pendentes.
- Determinismo de chave natural e `numero_ocorrencia`.
- Chamadas repetidas e reprocessamento sem duplicidade e sem perda de aprovação.
- Nenhuma associação cruzada entre condomínios/processamentos.
- Histórico de decisões persistido e auditável.
- Extrato isolado suficiente; complementares não bloqueiam.
- Mesma estrutura em Local e DEV; PROD intocado.

---

## 15. Dependências e riscos

- **Dependência:** as chaves canônicas de `dados` para balancete/caixa/aplicações dependem da Edge Function (subetapa B2). Sem elas, a promoção só cobre extrato.
- **Risco:** dois caminhos de staging ainda coexistem até a subetapa B4; duplicidade controlada por índices, mas com chaves naturais divergentes.
- **Risco:** `classificacao_origem` não aceita `ambiguo` — decisão de mapeamento necessária.
- **Risco:** `p_decisoes` transitório sem tabela de histórico — rastreabilidade incompleta se não houver a tabela proposta.
- **Risco:** reprocessamento apaga itens; sem a religação correta, staging aprovado pode perder o vínculo com o item novo.

---

## 16. Questões que exigem decisão do usuário

> **Atualização E6.7.2-B1.1:** as seis questões listadas abaixo foram respondidas pelo usuário e consolidadas em `docs/ADENDO_E6_7_2_B1_1_DECISOES_PROMOCAO_STAGING.md`. O texto original permanece como histórico do raciocínio; a seção 18 registra o estado consolidado.

1. A promoção deve exigir papel `auditor` ou basta `fn_acessa_condominio` (qualquer membro)?
2. `ambiguo` deve ser mapeado para `desconhecido` no staging ou o CHECK deve ser ampliado?
3. Criar a tabela append-only de decisões humanas na mesma subetapa B1 ou separar?
4. Limite de confiança: fixo `0.6`, configurável por condomínio ou sem limite (toda inferência exige decisão)?
5. O caminho do navegador (`fn_importar_extrato_web`) será mantido como alternativa ou substituído pela promoção?
6. Como tratar `fornecedor`, `cnpj`, `numero` e `data_documento` de `documentos`: promover como metadados do staging ou manter apenas em `documentos`?

---

## 17. Confirmação final

Esta etapa foi **exclusivamente de especificação**. Nenhuma RPC foi criada; nenhuma migration aplicada; nenhuma tabela, função, view, policy, Edge Function, hook ou componente foi alterado; nenhum processamento, staging, aprovação, rejeição, lançamento, compilação ou reconciliação foi executado. Somente consultas `SELECT` e leitura de arquivos.

Git: HEAD `3e3b5fe`, sem commit, push, merge ou deploy. Local, DEV e PROD permaneceram sem alterações (76/76 migrations). Documentos reais de outubro/2026 não foram acessados nem processados.

**Não foi iniciada a implementação da E6.7.2-B1. PARE E AGUARDE NOVA AUTORIZAÇÃO EXPRESSA DO USUÁRIO.**

---

## 18. Consolidação das decisões (E6.7.2-B1.1)

As decisões do usuário foram incorporadas sem apagar o histórico acima:

- **D1:** promoção permitida a `auditor` e `sindico`; conselho fiscal e leitores apenas consultam/revisam; promoção separada da aprovação.
- **D2:** `ambiguo` mapeado para `desconhecido` no staging, com `dados_origem.classificacao_original` preservado; CHECK não ampliado.
- **D3:** tabela append-only `processamento_decisoes` prevista **já na B1**; `pendencias` e `auditoria_log` são insuficientes como fonte canônica (detalhado no adendo).
- **D4:** sem limite universal de confiança; inferidos que afetam classificação financeira exigem confirmação humana; reconhecidos seguem as regras; confiança permanece rastreável.
- **D5:** extrator canônico na Edge Function; parser do navegador mantido até testes de equivalência; migração gradual, sem dois caminhos permanentes.
- **D6:** metadados fiscais canônicos em `documentos`; vínculo rastreável documento → fonte → processamento → item → staging; sem duplicação.

Contrato consolidado, impactos, riscos remanescentes e pendências: `docs/ADENDO_E6_7_2_B1_1_DECISOES_PROMOCAO_STAGING.md`. Esta seção não altera o texto das seções anteriores.

---

## 19. Diagnóstico de rastreabilidade (E6.7.2-B1.2)

Resultado completo: `docs/RELATORIO_E6_7_2_B1_2_RASTREABILIDADE_DOCUMENTAL.md`. Síntese para a B1.3:

- **Alternativa 1 (recomendada para dados novos):** acrescentar `documento_id` nullable em `processamento_documentos`, com FK composta `(documento_id, condominio_id)` e UNIQUE parcial `(documento_id, parser_versao, tipo_processamento) WHERE documento_id IS NOT NULL`. Migration aditiva, sem backfill adivinhado.
- **Alternativa 3 (compatibilidade histórica):** tabela append-only `processamento_documento_vinculo` para registros antigos ou ambíguos, com view `v_processamento_documento_resolvido` que prefere o vínculo direto.
- **Alternativa 2 (rejeitada como modelo final):** manter apenas a relação por `fonte_id`, insuficiente para auditoria integral.
- **Lacuna crítica adicional:** não existe FK de `lancamentos` para `staging_lancamentos`; recomenda-se `lancamentos.staging_id` nullable e uma tabela `evidencia_indicador_competencia` append-only por indicador.
- **Impacto na RPC:** a promoção deve gravar `documento_id` somente quando inequívoco; caso contrário, pendência `documento_nao_vinculado`; nunca escolher documento por `fonte_id` isolado; usar FK composta para impedir referência cruzada.
- **Não verificável:** como `documentos` é populado e a cardinalidade real de documentos por fonte — a decisão de UNIQUE depende dessa medição.

Esta seção acrescenta informações e não apaga o histórico das seções 1–18.

---

## 20. Referência consolidada (E6.7.2-B1.3)

A especificação técnica consolidada passou a ser `docs/ESPECIFICACAO_TECNICA_E6_7_2_B1_3_PROMOCAO_STAGING.md`. Ela integra este documento, o adendo de decisões (B1.1) e o diagnóstico de rastreabilidade (B1.2), resolve as divergências registradas e define o plano de implementação em blocos B1–B5.

Este arquivo permanece como histórico das decisões e do raciocínio original; em caso de conflito, prevalece a especificação consolidada de B1.3. Nenhuma implementação foi iniciada.
