# RELATÓRIO — E5.10 / P2.4: AUDITORIA E ESPECIFICAÇÃO DA PERSISTÊNCIA E REVISÃO HUMANA

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.10 / P2.4 — auditoria e especificação técnica  
**Data:** 24/11/2026  
**Modo:** exclusivamente leitura, análise e especificação. **NENHUMA implementação, migration, SQL, escrita em banco, Storage, vínculo ou tela.**  
**Classificação final:** CONCLUÍDA (aguardando avaliação)

> Conforme `AGENTS.md`, nenhum valor real, número documental real ou nome de fornecedor real do condomínio é citado neste documento. Formas reais são mascaradas (`XX`, `DDMMXXXX`) e a fonte local é indicada. Os fatos diagnósticos ficam em `dados_trabalho\` (fora do Git).

---

## 1. Diagnóstico da arquitetura atual

### 1.1 Estado inicial confirmado

| Item | Esperado | Confirmado |
|------|----------|------------|
| Repositório | `G:\Anperez_Condominios` | ✅ `G:/Anperez_Condominios` |
| Branch | `main` | ✅ `main` |
| HEAD | `dbb4343` | ✅ `dbb4343 diario: auditoria de seguranca do git...` |
| Entradas Git | 164 | ✅ 164 |
| P2.1 / P2.2 / P2.3 | concluídas | ✅ presentes, 81/81 testes próprios |
| Baseline de testes | 286 aprovados / 7 falhas / 293 | ✅ preservada |
| `docs/DIARIO_DE_BORDO.md` | preservado | ✅ não alterado |

Não foi executado nenhum comando destrutivo do Git. Todas as alterações locais foram preservadas.

### 1.2 Método da auditoria

- Leitura das migrations Fase 0, da migration P1 (`20261123000100_documento_lancamento.sql`), de `seed.sql`, das policies RLS e dos testes pgTAP.
- Leitura dos relatórios E5.3 (auditoria + especificações), E5.4 (auditoria + implementação P1), E5.5, E5.6/P2, E5.6.1 (arquitetura + persistência/matrizes), E5.7, E5.8 e E5.9.
- Leitura dos tipos e da API publicada em `front/src/lib/reconhecimento/`.
- Análise **somente de leitura** dos JSON do piloto 2025-05 e extração de texto dos PDF locais (sem OCR de imagens, sem gravação).
- Nenhuma conexão com Supabase local ou remoto; nenhuma consulta a Storage.

### 1.3 Conclusão do diagnóstico

A base existente é **sólida para vínculos, auditoria e isolamento**, mas **não possui atualmente**:

1. caminho de persistência para referências extraídas;
2. caminho de persistência para resultados de correspondência com evidências;
3. estrutura de decisão humana com histórico e reversão;
4. mecanismo de consulta de documentos candidatos ao motor;
5. processo que transforme um PDF enviado em linhas de `documentos` com metadados por documento.

Além disso, existem **três caminhos de associação** documentos↔lançamentos (`documentos.lancamento_id`, `anexos.lancamento_id` e `documento_lancamento`), o que exige uma regra explícita de fonte única de verdade para o vínculo confirmado.

---

## 2. Inventário de estruturas

### A. Já implementadas — reutilizar

| Estrutura | O que oferece | Uso na P2.4+ |
|---|---|---|
| `public.documentos` | `id`, `condominio_id`, `tipo`, `titulo`, `numero`, `fornecedor`, `cnpj`, `data_documento`, `valor`, `competencia_id`, `lancamento_id`, `fonte_id`, `hash_sha256`, `caminho` | Base dos documentos candidatos; **sem duplicar** |
| `public.anexos` | Páginas, `hash_sha256`, `caminho`, `status`, liberação individual para leitor | Base das páginas de cada documento; **não é vínculo confirmado** |
| `public.documento_lancamento` | N:N, `status` SUGERIDO/CONFIRMADO/REJEITADO, `origem_vinculo`, `confianca`, `evidencia`, `confirmado_por/em`, FKs compostas, RESTRICT | **Único mecanismo de vínculo** a ser usado |
| `public.lancamentos` | `historico` original, `valor`, `data_lancamento`, rastreabilidade, `chave_natural` | Origem da referência e contexto da correspondência |
| `public.fontes_importacao` | Hash, arquivo, versão, competência, `caminho_storage` | Origem do PDF enviado; dedup por hash |
| `public.config_documentos_esperados` | Catálogo configurável por condomínio (tipos de arquivo esperados) | Catálogo de **arquivos**, não de notas fiscais individualizadas |
| `public.auditoria_tecnica` | Trilha técnica de escritas, jsonb antes/depois, `txid`, `origem`, `rpc_nome` | Estender lista positiva com as tabelas novas |
| `public.auditoria_log` | Trilha semântica com usuário, entidade, ação, antes/depois | Registrar decisões humanas (já é usada por 8+ RPCs) |
| `public.condominios`, `public.perfis`, `fn_e_membro`, `fn_acessa_condominio`, `fn_usuario_atual` | Identidade, papéis por condomínio | Base de RLS e das RPCs |
| Buckets `documentos` e `anexos` | Caminho determinístico por condomínio, hash no nome; leitura restrita | **Nenhuma alteração de policy proposta** |
| 6 RPCs P1 | `fn_vincular_documento`, `fn_confirmar_vinculo`, `fn_rejeitar_vinculo`, `fn_documentos_do_lancamento`, `fn_lancamentos_do_documento`, `fn_documentos_sem_lancamento` | Reutilizar sem modificar nesta etapa |
| Motor P2.1–P2.3 (TS) | Normalização, extração e correspondência determinísticas, locais, sem vínculo | Componentes 1 e 4 da arquitetura |

### B. Especificadas, mas ainda não implementadas

| Estrutura | Onde | Situação |
|---|---|---|
| `referencia_documento` | E5.6.1 / `PERSISTENCIA_E_MATRIZES_E5_6_1.md` | Somente especificada |
| Histórico de reprocessamentos e decisões humanas | E5.6.1 §3.4, E5.3 parte D | Somente regras descritas |
| `evidencia_classificacao` | E5.3 parte B | Especificada para **classificação** (fundo/rubrica), não para correspondência — não fundir com a nova estrutura |
| Tela de central/revisão | E5.3 / roteiro P3 | Não implementada |

### C. Ausentes

| Lacuna | Impacto |
|---|---|
| Ingestão de metadados por documento a partir de PDFs enviados | Upload registra apenas `fontes_importacao`; `documentos` não é populado por RPC de produção |
| Consulta de documentos candidatos para o motor | O P2.3 recebe candidatos em memória; falta a porta de leitura do banco |
| Tabelas de referência, análise, candidato e decisão | Nada persistido hoje |
| RPCs de persistência, consulta e decisão | Nenhuma escrita possível além das P1 |
| Colunas `serie`, `exercicio`, `subtipo_documental` em `documentos` | O motor compara série/exercício e distingue NF/NFE/NFSE; o banco não armazena isso |
| Diferenciação NF / NF-e / NFS-e no banco | `tipo_documento` enum tem apenas `nota_fiscal` |
| OCR/manifestação de páginas escaneadas | Documentos em imagem não viram candidatos com metadados |
| Interface de revisão e painel de evidências | Nenhuma tela |

### D. Precisam de ampliação (em fases futuras, não nesta)

| Estrutura | Ampliação recomendada | Motivo |
|---|---|---|
| `documentos` | `serie`, `exercicio`, `subtipo_documental`, índices `(condominio_id, tipo, numero)` e `(condominio_id, numero)` | Suporte aos campos comparados pelo motor |
| `documento_lancamento` | `unique (id, condominio_id)` | Permitir FK composta da tabela de decisões |
| `fn_auditoria_tecnica()` | Incluir as 4 tabelas novas na lista positiva de campos | Rastreabilidade sem expor evidências completas |
| `fn_vincular_documento` / `fn_confirmar_vinculo` / `fn_rejeitar_vinculo` | Decidir se síndico também poderá escrever | Requisito da revisão humana (hoje só auditor) |
| `fn_auditoria_log` leitura | Novo RPC de timeline para síndico | `fn_auditoria_log` hoje é só auditor/conselho |

---

## 3. Lacunas e não duplicações

### 3.1 O que NÃO deve ser recriado

- ❌ Nova tabela de documentos, anexos ou vínculos.
- ❌ Segundo mecanismo de vínculo (`documento_lancamento` é o único).
- ❌ Cópia de arquivo ou novo bucket.
- ❌ Nova trilha de auditoria (`auditoria_tecnica` + `auditoria_log` bastam).
- ❌ Coluna de estado de vínculo em `referencia_documento` (pertence a `documento_lancamento`).
- ❌ Campo `confianca` preenchido como probabilidade pelo motor P2.3.

### 3.2 Fontes de verdade por estado

| Estado | Dono único |
|---|---|
| Classificação técnica da análise | `referencia_documento_analise.estado_analise` |
| Situação da revisão humana | `referencia_documento.situacao_revisao` |
| Estado do vínculo | `documento_lancamento.status` |
| Histórico das decisões | `referencia_documento_decisao` (append-only) |
| Trilha técnica de escritas | `auditoria_tecnica` |
| Trilha semântica da decisão | `auditoria_log` |

`documentos.lancamento_id` e `anexos.lancamento_id` permanecem como **metadados legados de associação de arquivo/página**, não como vínculo confirmado. A interface e os RPCs devem sempre consultar `documento_lancamento`.

---

## 4. Modelo de dados recomendado

### 4.1 Enums novos (proposta — não executada)

```
tipo_documental_referencia:
  NF | NFE | NFSE | RECIBO | BOLETO | CONTRATO | ORDEM_SERVICO | DOC_GENERICO | INDETERMINADO

estado_analise_referencia: os 7 estados técnicos do P2.3
estado_reconhecimento_referencia: os 8 estados do P2.3 (inclui AGUARDANDO_CONFIRMACAO_HUMANA)

situacao_revisao_referencia:
  PENDENTE | CONFIRMADA | REJEITADA | SEM_DOCUMENTO | INVALIDA | DESVINCULADA

tipo_decisao_referencia:
  CONFIRMAR
  REJEITAR_SUGESTAO
  INDICAR_SEM_DOCUMENTO
  MARCAR_INVALIDA
  SOLICITAR_NOVA_ANALISE
  DESVINCULAR_DOCUMENTO
  REVERTER_CONFIRMACAO
  SUBSTITUIR_DOCUMENTO
```

Os nomes dos tipos e estados replicam `TipoDocumental`, `EstadoAnalise` e `EstadoReconhecimento` de `front/src/lib/reconhecimento/tipos.ts`. A concordância TS↔SQL deve ser verificada por teste de drift.

### 4.2 `referencia_documento` — estado atual da referência

| Coluna | Finalidade |
|---|---|
| `id uuid PK` | Identificador da referência |
| `condominio_id uuid NOT NULL` | Escopo; FK a `condominios`, `ON DELETE RESTRICT` |
| `lancamento_id uuid NOT NULL` | Lançamento de origem; **FK composta** `(lancamento_id, condominio_id)` a `lancamentos`, RESTRICT |
| `chave_referencia text NOT NULL` | `tipo\|numero\|serie\|exercicio` — identidade lógica estável |
| `tipo_documental ... NOT NULL` | Tipo reconhecido |
| `texto_origem text NOT NULL` | Trecho **exato** do histórico; nunca reescrito |
| `posicao_inicial int`, `posicao_final int` | Índices no histórico (final exclusivo); `check (posicao_final > posicao_inicial)` |
| `numero text NOT NULL`, `serie text`, `exercicio smallint` | Campos normalizados |
| `numero_ocorrencia int NOT NULL DEFAULT 1` | Ordem entre referências idênticas no mesmo histórico |
| `extraido_em timestamptz`, `versao_extrator text` | Rastreabilidade da extração |
| `ultima_analise_id uuid` | Aponta para a análise corrente |
| `estado_analise`, `estado` | Classificação técnica e situação final do motor |
| `situacao_revisao ... NOT NULL DEFAULT 'PENDENTE'` | Estado atual da revisão humana |
| `decisao_atual_id uuid` | Última decisão efetiva (histórico em tabela própria) |
| `vigente boolean DEFAULT true`, `desativada_em` | Reprocessamento pode retirar uma referência sem apagá-la |
| `criado_em`, `atualizado_em` | Auditoria |

**UNIQUE recomendado:** `(condominio_id, lancamento_id, chave_referencia, numero_ocorrencia)`.

#### Avaliação da restrição proposta pela E5.6.1

`(condominio, lancamento, referencia_normalizada, posição)`:

- ✅ **Atende à idempotência** enquanto o histórico e o extrator forem estáveis: reprocessar o mesmo lançamento na mesma posição atualiza a linha existente.
- ✅ **Não impede ocorrências legítimas repetidas**: a mesma referência em posições diferentes gera linhas distintas. Isso é necessário no piloto (um número de `Doc` aparece 3×; dois números de `NF` aparecem 2× cada).
- ⚠️ **Fragilidade**: se uma nova versão do extrator mudar limites de token ou normalização, a posição pode mudar e a mesma referência lógica vira uma linha nova, deixando a antiga órfã.
- **Recomendação**: manter posição como atributo auditado (com índice), mas usar a chave estável `chave_referencia + numero_ocorrencia` para a UNIQUE. Assim a posição pode ser atualizada em vez de gerar duplicata. A ocorrência também resolve o caso de duas referências idênticas no mesmo histórico.

**Regras de reprocessamento:**

- `ON CONFLICT` atualiza: `texto_origem`, posições, `extraido_em`, `versao_extrator`, `estado_analise`, `estado`, `ultima_analise_id`, `atualizado_em`.
- **Nunca** atualiza: `situacao_revisao`, `decisao_atual_id`.
- Referências do lote que não apareceram mais são marcadas `vigente = false` — nunca excluídas.

### 4.3 `referencia_documento_analise` — histórico de execuções

| Coluna | Finalidade |
|---|---|
| `id uuid PK`, `condominio_id`, `referencia_id` | FK composta `(referencia_id, condominio_id)` RESTRICT |
| `origem text CHECK IN ('extracao_inicial','reprocessamento','reanalise_solicitada')` | Motivo da execução |
| `versao_regras text NOT NULL`, `executado_em timestamptz` | Rastreabilidade do motor |
| `chave_execucao uuid NOT NULL` | Idempotência de requisição; `UNIQUE (condominio_id, referencia_id, chave_execucao)` |
| `estado_analise`, `estado` | Estado técnico e situação final proposta na execução |
| `justificativa text NOT NULL` | Texto legível do motor |
| `evidencias jsonb`, `divergencias jsonb`, `indicativos_isolados jsonb`, `campos_ausentes text[]` | Evidências em nível de referência |
| `exigiu_revisao boolean`, `hash_resultado text` | Auditoria do resultado |

**Append-only:** nenhuma atualização e nenhum `DELETE`. Cada reprocessamento grava uma nova análise e aponta `referencia_documento.ultima_analise_id` para ela.

### 4.4 `referencia_documento_candidato` — histórico de candidatos

| Coluna | Finalidade |
|---|---|
| `id uuid PK`, `condominio_id`, `analise_id` | FK composta `(analise_id, condominio_id)` RESTRICT |
| `documento_id uuid NULL` | ID do documento avaliado; **sem FK**, para não bloquear exclusão e porque candidato é sugestão (E5.6.1) |
| `documento_snapshot jsonb NOT NULL` | Metadados do documento no momento da análise (tipo, número, série, exercício, fornecedor, valor, data, título, caminho). **Sem conteúdo de arquivo** |
| `numero_exato boolean`, `tipo_compativel boolean`, `compatibilidade CHECK ('EXATA','PROVAVEL','INCOMPATIVEL')` | Classificação técnica |
| `evidencias_favoraveis jsonb`, `evidencias_contrarias jsonb`, `campos_ausentes text[]`, `divergencias jsonb` | Reconstrução integral da justificativa |
| `documentos_equivalentes jsonb` | IDs agrupados como duplicatas pelo motor |
| `justificativa text NOT NULL` | Explicação do candidato |

A RPC de persistência deve validar, **antes do insert**, que todo `documento_id` não nulo pertence ao `condominio_id` informado. Se não pertencer, a requisição é recusada com `42501` (mensagem genérica, anti-enumeração).

### 4.5 `referencia_documento_decisao` — decisões humanas (append-only)

| Coluna | Finalidade |
|---|---|
| `id uuid PK`, `condominio_id`, `referencia_id` | FK composta RESTRICT |
| `analise_id uuid` | Análise apresentada ao decisor; FK composta |
| `decisao_anterior_id uuid` | Encadeamento da decisão anterior (self-FK) |
| `tipo tipo_decisao_referencia NOT NULL` | Ação humana |
| `situacao_anterior`, `situacao_nova` | Antes/depois legíveis |
| `documento_anterior_id`, `documento_novo_id` | Documentos envolvidos (FK composta, RESTRICT, nullable) |
| `vinculo_id uuid` | Vínculo P1 gerado/afetado; FK composta após `unique (id, condominio_id)` em `documento_lancamento` |
| `justificativa text NOT NULL` | Obrigatória, `check (length(btrim(justificativa)) >= 5)` |
| `usuario_id uuid NOT NULL` | `perfis(id)` — responsável |
| `criado_em timestamptz NOT NULL DEFAULT now()` | Data/hora exata |

**CHECKs de coerência:**

- `CONFIRMAR`, `SUBSTITUIR_DOCUMENTO` → `documento_novo_id` e `vinculo_id` obrigatórios.
- `DESVINCULAR_DOCUMENTO`, `REVERTER_CONFIRMACAO` → `vinculo_id` obrigatório, `documento_novo_id` nulo.
- `INDICAR_SEM_DOCUMENTO`, `MARCAR_INVALIDA`, `SOLICITAR_NOVA_ANALISE` → sem documento e sem vínculo novos.
- `REJEITAR_SUGESTAO` → sem vínculo novo; pode referenciar `analise_id` e um documento candidato rejeitado.

Cada inserção atualiza `referencia_documento.situacao_revisao` e `decisao_atual_id` **na mesma transação**. Uma reversão nunca altera a linha anterior: cria nova decisão apontando para a anterior.

### 4.6 Regras comuns a todas as tabelas novas

- `enable row level security` **e** `force row level security`.
- `revoke all ... from public, anon, authenticated` (revoke triplo).
- Nenhuma policy de escrita direta: escrita somente por RPCs `SECURITY DEFINER`.
- `ON DELETE RESTRICT` em todas as FKs — nenhuma cascata.
- `grant select, insert, update` a `app_owner`; **nenhum `DELETE`**.
- `fn_auditoria_tecnica()` estendida com lista positiva: ids, tipos, estados, versões e flags — **não** jsonb de evidência integral.
- `auditoria_log` recebe uma entrada semântica por decisão, com `entidade='referencia_documento_decisao'`, `acao` igual ao tipo de decisão e `antes/depois` contendo o identificador da decisão (a justificativa integral fica na tabela de decisões).

---

## 5. Fluxo de revisão e confirmação humana

### 5.1 Ações disponíveis

| # | Ação do síndico/auditor | Tipo de decisão | Efeito no vínculo P1 | Situação final |
|---|---|---|---|---|
| 1 | Confirmar correspondência | `CONFIRMAR` | `fn_vincular_documento(... 'manual' ...)` → CONFIRMADO | `CONFIRMADA` |
| 2 | Rejeitar uma sugestão | `REJEITAR_SUGESTAO` | Se houver SUGERIDO, `fn_rejeitar_vinculo`; se não houver, nenhum | `PENDENTE` se restarem candidatos; `REJEITADA` se for decisão global |
| 3 | Selecionar outro documento | `SUBSTITUIR_DOCUMENTO` (ou `CONFIRMAR` se não houver vínculo) | Rejeita o anterior e cria/confirma o novo | `CONFIRMADA` |
| 4 | Indicar que nenhum documento corresponde | `INDICAR_SEM_DOCUMENTO` | Nenhum (ou rejeita SUGERIDO) | `SEM_DOCUMENTO` |
| 5 | Marcar referência inválida | `MARCAR_INVALIDA` | Nenhum | `INVALIDA` |
| 6 | Solicitar nova análise | `SOLICITAR_NOVA_ANALISE` | Nenhum | Situação anterior preservada + nova análise |
| 7 | Registrar justificativa | Campo obrigatório em todas as decisões | — | — |

### 5.2 Ordem operacional da confirmação

1. A RPC verifica condomínio e papel (`auditor` ou `síndico`, decisão de domínio pendente — ver §8.3).
2. Verifica que a referência e a análise pertencem ao condomínio (FK composta + `WHERE condominio_id = p_condominio_id`).
3. Verifica que o documento selecionado pertence ao condomínio.
4. Verifica se já existe vínculo `(documento_id, lancamento_id)`:
   - sem vínculo → `fn_vincular_documento(p_condominio_id, documento_id, lancamento_id, 'manual', justificativa)`;
   - vínculo SUGERIDO → `fn_confirmar_vinculo` (ou upsert manual, conforme política);
   - vínculo CONFIRMADO com outro documento → `fn_rejeitar_vinculo` no anterior + `fn_vincular_documento` no novo.
5. Insere a decisão com `decisao_anterior_id`, `situacao_anterior/nova`, documento e `vinculo_id`.
6. Atualiza `referencia_documento` na mesma transação.
7. Grava `auditoria_log`; `auditoria_tecnica` registra as escritas por trigger.

**Nenhum vínculo é criado pelo motor P2.3.** O motor apenas classifica; o vínculo é ato humano.

### 5.3 RPCs P1 reaproveitadas — compatibilidade

| RPC | Compatibilidade | Observação |
|---|---|---|
| `fn_vincular_documento` | ✅ | `p_origem='manual'` gera CONFIRMADO com responsável/data; `on conflict` evita duplicar par |
| `fn_confirmar_vinculo` | ✅ | Só SUGERIDO→CONFIRMADO; hoje nada cria SUGERIDO, mas fica disponível se política futura criar |
| `fn_rejeitar_vinculo` | ✅ | Único caminho de desvinculação lógica; usado em rejeição, desvínculo, reversão e substituição |
| `fn_documentos_do_lancamento` | ✅ | Leitura dos vínculos efetivos (SUGERIDO/CONFIRMADO); oculta REJEITADO |
| `fn_lancamentos_do_documento` | ✅ | Leitura inversa; útil para evitar documento usado em lançamento errado |
| `fn_documentos_sem_lancamento` | ✅ | Auditor; ajuda a find documentos órfãos como candidatos |

**Limitações das RPCs P1:**

- Todas as escritas exigem `auditor`; o enunciado pede que síndico também possa decidir. Resolver em fase futura com autorização expressa, sem alterar P1 nesta etapa.
- Não há colunas `rejeitado_por/rejeitado_em` em `documento_lancamento`; a nova tabela de decisões registra o responsável, e a trilha técnica registra a escrita.
- `confianca numeric(4,3)` existe, mas o motor não produz probabilidade: manter `NULL`.

---

## 6. Política de reversão e histórico

| Operação | O que muda no vínculo | O que muda na referência | O que NÃO muda |
|---|---|---|---|
| Rejeitar sugestão | SUGERIDO → REJEITADO (se existir) | `situacao_revisao` = REJEITADA (ou PENDENTE se houver outras sugestões) | Análises e decisões anteriores |
| Desvincular documento | CONFIRMADO → REJEITADO (`fn_rejeitar_vinculo`) | `DESVINCULADA` | Histórico da confirmação original |
| Reverter confirmação | CONFIRMADO → REJEITADO | `DESVINCULADA` (ou `PENDENTE` se nova análise disponível) | Decisão `CONFIRMAR` permanece na timeline |
| Substituir documento | Anterior → REJEITADO; novo → CONFIRMADO | `CONFIRMADA` com `decisao_atual_id` novo | Vínculo antigo (linha REJEITADA preservada) |
| Novo documento encontrado depois | Nenhum automático | Nova análise + `SOLICITAR_NOVA_ANALISE`; humano decide | Vínculo atual até decisão humana |
| Reprocessar referência | **Nenhum** | Nova análise append-only; decisão humana intacta | `situacao_revisao`, `decisao_atual_id`, vínculos REJEITADO |

**Diferenças importantes:**

- **Rejeitar sugestão** é juízo sobre uma hipótese; **desvincular** é ação sobre um vínculo confirmado; **reverter confirmação** é desfazer a própria decisão (mesmo efeito técnico, intenção auditável distinta).
- **Substituir** nunca apaga a linha antiga de `documento_lancamento`; cria-se uma nova decisão e um novo vínculo. O par antigo permanece REJEITADO.
- **Reprocessar** nunca reativa vínculo REJEITADO e nunca transforma PROVÁVEL em CONFIRMADO.
- `ON DELETE RESTRICT` impede exclusão física de documento ou lançamento com vínculo/referência/decisão. Desfazer é sempre `UPDATE` de status + nova decisão.

---

## 7. Isolamento e segurança

### 7.1 RLS

Todas as tabelas novas: `ENABLE` + `FORCE` + revoke triplo.

| Tabela | Leitura (`SELECT`) | Escrita |
|---|---|---|
| `referencia_documento` | auditor, síndico, conselho fiscal do condomínio | somente RPC |
| `referencia_documento_analise` | auditor, síndico, conselho fiscal | somente RPC |
| `referencia_documento_candidato` | auditor, síndico, conselho fiscal | somente RPC |
| `referencia_documento_decisao` | auditor, síndico, conselho fiscal | somente RPC |

Leitor (`leitor`) permanece sem acesso — mesmo padrão de `documentos` e `documento_lancamento`. Evidências contêm fornecedor/valor/data; portanto recebem a mesma restrição dos documentos.

### 7.2 FKs compostas e anti-cross-tenant

```
referencia_documento (lancamento_id, condominio_id) → lancamentos(id, condominio_id)  RESTRICT
referencia_documento_analise (referencia_id, condominio_id) → referencia_documento(id, condominio_id) RESTRICT
referencia_documento_candidato (analise_id, condominio_id) → referencia_documento_analise(id, condominio_id) RESTRICT
referencia_documento_decisao (referencia_id, condominio_id) → referencia_documento(id, condominio_id) RESTRICT
referencia_documento_decisao (vinculo_id, condominio_id) → documento_lancamento(id, condominio_id) RESTRICT
referencia_documento_decisao (documento_novo_id, condominio_id) → documentos(id, condominio_id) RESTRICT
```

Pré-condição: `unique (id, condominio_id)` em `documento_lancamento` (ampliação D). `documentos` e `lancamentos` já possuem essa unicidade desde a P1.

### 7.3 RPCs

Padrão obrigatório para toda RPC nova:

```
security definer
set search_path = public, pg_temp
owner = app_owner
perform set_config('app.rpc_nome', '<nome>', true)
if not fn_acessa_condominio(p_condominio_id) then raise 42501
if not fn_e_membro(p_condominio_id, '<papel>') then raise 42501   -- papel por condomínio
validação explícita de condomínio em todo SELECT (WHERE condominio_id = p_condominio_id)
mensagem única para "inexistente" e "cross-tenant" (anti-enumeração)
revoke all from public, anon, authenticated + grant execute to authenticated
sem SQL dinâmico, sem DELETE
```

### 7.4 Limite de confiança

O motor roda no navegador; a RPC recebe o resultado como JSON. O banco **não pode verificar** a classificação produzida, portanto:

- classificação e evidências são **advisory**;
- a única decisão autoritativa é a humana, registrada em `referencia_documento_decisao`;
- a RPC valida estrutura, vínculos e tenant, mas não "confia" no estado para criar vínculo;
- nenhum campo recebido do cliente pode virar `CONFIRMADO`.

### 7.5 Storage

Nenhuma policy nova. URLs de documentos continuam restritas ao caminho do condomínio e, quando aplicável, a `fn_gerar_url_anexo` / `fn_anexo_acessivel`. Nenhuma evidência persistida contém binário.

---

## 8. Pendências de domínio

### 8.1 NF genérica, NF-e e NFS-e

- Manter `NF`, `NFE`, `NFSE` como categorias distintas; **nenhuma conversão automática**.
- Regra estrita atual: tipo diferente → divergência e sem correspondência.
- Evidência real: **todas** as referências `NF` do piloto usam o prefixo genérico, enquanto existem documentos NF-e no pacote; há referências a serviços (leitura de água, administração, honorários) sob o mesmo prefixo `NF`. Portanto a regra estrita gera falsos negativos.
- **Política recomendada (decisão pendente):** permitir compatibilidade **apenas** no sentido `NF` (genérica) → `NFE`/`NFSE` (específica), classificando-a sempre como `CORRESPONDENCIA_PROVAVEL` com evidência informativa explícita "tipo genérico × específico", nunca `DOCUMENTO_ENCONTRADO`. Manter `NFE` ↔ `NFSE` incompatíveis e `NF` ↔ `NF` exato.
- No banco: `tipo_documento` enum atual não distingue NF-e/NFS-e. Recomenda-se `documentos.subtipo_documental` (texto controlado) em vez de alterar o enum existente.

### 8.2 Janela de datas

- Regra atual: mesmo dia = alta; mesmo mês = média; mês diferente = divergência.
- Evidência real: há referências a serviços **do mês anterior** pagas no mês corrente, parcelamentos com "Parcela X/Y" e documentos emitidos em data anterior ao lançamento. A regra de "mês diferente = divergência" produziria divergências legítimas.
- **Recomendação:** janela configurável e versionada, usada como **evidência informativa**, nunca como prova:
  - mesmo dia → alta;
  - até ~30 dias antes → média;
  - até ~90 dias antes → baixa;
  - emissão posterior ao lançamento → baixa (documento anexado depois);
  - fora da janela → divergência **fraca**, jamais suficiente para confirmar ou desconfirmar sozinha.
- Parcelamentos: vincular o documento à parcela pelo histórico, não exigir emissão no mês de cada parcela.

### 8.3 Extração de valores

- O motor usa `lancamentos.valor` como contexto; **não extrai valor do histórico**.
- Evidência real: os históricos do piloto geralmente não contêm o valor — ele está na coluna `valor`. Números presentes no texto são datas, números documentais, unidades, parcelas ou códigos.
- **Recomendação:** não implementar extração. Se no futuro for autorizada, exigir âncora explícita (`R$`, "VALOR") e excluir tokens que já são data, número documental, parcela, unidade ou código financeiro. Nunca usar valor isolado.

### 8.4 Padrão `RC.`

- 27 ocorrências reais, todas em lançamentos de **crédito de unidades**, com estrutura do tipo `RC.ATR.UN.XXXXXX RC.XXXXXXXX V.DD/MM/AA` ou `RC.UN.XXXXXX RB.XXXXXXXX VC.DD/MM/AA`.
- Não há fornecedor, não há descrição de produto e os números acompanham `RB.`/`CB.` e datas de vencimento — padrão de **identificador bancário de cobrança**, não de recibo comercial.
- **Recomendação:** manter `RC.` fora do extrator, como candidato descartado `CODIGO_FINANCEIRO`, conforme a P2.2. Para reconsiderar, seria necessário um documento de recibo com o mesmo identificador `RC.` e decisão de domínio explícita. **Nenhuma implementação nesta etapa.**

### 8.5 `Num. Doc` alfanumérico

- Exemplos reais (mascarados): `000849xx-DDMMXXXX-XXXXXX` (concessionária), `ACF_1706_XXXXXX`, `XXXXX-`.
- O extrator atual reconhece preferencialmente dígitos; tokens com `_` ou hífen internos podem ser recortados de forma incorreta.
- **Especificação futura (não implementar agora):**
  1. exigir âncora `Doc:` / `Num. Doc:` — nunca capturar número solto;
  2. capturar token contínuo `[A-Za-z0-9][A-Za-z0-9._/-]{2,}` sem espaços;
  3. chave de comparação: maiúsculas, remover separadores `[._/-]`, preservando `texto_origem` byte a byte;
  4. rejeitar tokens que sejam data, valor monetário, parcela, unidade, `RC.`, `RB.`, `CB.`;
  5. exigir mínimo de 3 caracteres significativos;
  6. fixtures sintéticos em testes; **não versionar valores reais**.

---

## 9. Diagnóstico com documentos reais (2025-05)

Fonte: `dados_trabalho/json/2025-05/extrato.json`, `dados_trabalho/documentos/2025-05/` e relatórios E5.2B/E5.2C. Somente leitura. **Valores e números mascarados.**

### 9.1 Referências nos históricos

| Item | Quantidade | Interpretação |
|---|---:|---|
| Lançamentos no extrato | 575 | Base do piloto |
| Históricos com `RB.` | 502 | Identificadores bancários — **não** referências documentais |
| Históricos com `RC.` | 27 | Identificadores de cobrança — **não** recibos (ver §8.4) |
| Históricos com `NF` (genérico) | 16 | Referências documentais candidatas |
| Históricos com `Doc:` / `Num. Doc:` | 16 | Referências documentais candidatas |
| Menções a "Contrato" | 5 | 3 com número de contrato, 2 genéricas; não devem virar referência automática |
| `NFE` / `NFSE` explícitos | 0 | Reforça a pendência §8.1 |

Total de ocorrências candidatas a referência: **32** (16 `NF` + 16 `Doc`), abrangendo **28 números distintos** (14 + 14).

### 9.2 Ocorrências repetidas e fornecedores

- Um número `Doc` aparece **3×** (históricos com parcelas diferentes e uma linha repetida).
- Dois números `NF` aparecem **2×** cada: uma linha é a nota e a outra é o ISS correspondente, com **valores diferentes** — o motor não pode uni-las apenas pelo número.
- Uma referência curta `NF XX` aparece com **dois nomes de pessoas/fornecedores no mesmo histórico** — evidência real de que "fornecedor compatível" pode ser ambíguo; reforça a exigência de fornecedor **e** valor para número curto.
- Há um número `NF` citado dentro de um histórico que também menciona um contrato; e um número `Doc` alfanumérico com `_`.
- **Nenhum caso real de mesmo número com fornecedores diferentes** foi encontrado no piloto; a regra permanece como proteção necessária, validada por fixtures sintéticos na P2.3.

### 9.3 Documentos disponíveis

| Arquivo | Conteúdo útil |
|---|---|
| `extrato_2025-05.xls` | 575 lançamentos (já analisados) |
| `balancete_2025-05.pdf` | Resumo financeiro; não é comprovante individual |
| `despesas_locais_2025-05.pdf` | 6 páginas: 2 de extrato de caixa, **2 documentos legíveis** (um recibo e uma NF-e) e 3 páginas com imagem sem texto extraível |

Os dois documentos legíveis têm fornecedor, número, valor e data de emissão reconhecíveis. **Seus valores e números não são reproduzidos aqui.** Ambos correspondem, por valor, a duas linhas do extrato de caixa local — mas **essas linhas não contêm referência documental no histórico**.

### 9.4 Conclusões do diagnóstico

1. **Nenhuma das 32 referências do piloto tem documento candidato no pacote local.** O resultado esperado do motor seria `DOCUMENTO_NAO_ENCONTRADO`, não por falha do motor, mas por ausência do acervo de notas.
2. Os 2 documentos disponíveis **não têm referência no histórico** — o fluxo referência→documento não os alcança; seria necessário o fluxo inverso documento→lançamento (fora do escopo atual).
3. A qualidade de metadados dos 2 documentos legíveis é suficiente para número/fornecedor/valor/data; as 3 páginas escaneadas exigiriam OCR.
4. `documentos` não é populada por nenhuma RPC de produção — o upload grava apenas `fontes_importacao`. Portanto a busca de candidatos está bloqueada.
5. **O piloto serve para validar extração e arquitetura, mas não para medir precisão da correspondência.** Para isso é necessário acervo documental com metadados por documento (subfase de ingestão).

---

## 10. Arquitetura proposta

### 10.1 Componentes

| # | Componente | Estado | Natureza |
|---|---|---|---|
| 1 | Extração da referência | ✅ Existe (P2.2) | TS local, determinístico |
| 2 | Persistência da referência | 🆕 Necessário | RPC + `referencia_documento` |
| 3 | Busca de documentos candidatos | 🆕 Necessário | RPC de leitura sobre `documentos` + ingestão (item 3a) |
| 3a | Ingestão/metadados por documento | 🆕 Necessário (pré-requisito) | PDF → linhas em `documentos` + páginas em `anexos` |
| 4 | Motor de correspondência | ✅ Existe (P2.3) | TS local, sem vínculo |
| 5 | Persistência dos resultados | 🆕 Necessário | `_analise` + `_candidato`, append-only |
| 6 | Revisão humana | 🆕 Necessário | `_decisao` + RPC de decisão + tela futura |
| 7 | Confirmação do vínculo | ♻️ Reusa P1 | `documento_lancamento` + RPCs existentes |
| 8 | Auditoria e histórico | ♻️ Reusa + amplia | `auditoria_tecnica`, `auditoria_log`, `_decisao` |
| 9 | Reprocessamento | 🆕 Necessário | Nova análise + upsert de referência; decisão preservada |

### 10.2 Fluxo operacional completo

```
1. Importador grava lançamentos (histórico original preservado)        [existe]
2. PWA lê histórico do lançamento                                      [existe]
3. extrairReferencias() → referências com posições                     [existe — P2.2]
4. RPC persistir referências (upsert estável, vigente=true)            [novo]
5. RPC buscar candidatos no condomínio (documentos + metadados)        [novo — depende da ingestão 3a]
6. corresponderReferencias() → estados, evidências, divergências       [existe — P2.3]
7. RPC registrar análise + candidatos (append-only)                    [novo]
8. Revisão: síndico/auditor vê evidências e justificativa               [nova tela]
9. Decisão humana → RPC única → histórico + transição de situação      [novo]
10. Confirmação → fn_vincular_documento / fn_confirmar_vinculo          [existe — P1]
11. Trilhas: auditoria_tecnica + auditoria_log + timeline de decisões  [reuso + ampliação]
12. Reprocessamento → nova análise; nada apaga decisão ou vínculo       [novo]
```

**Ponto crítico:** a confirmação do vínculo é o único ato que muda `documento_lancamento`, e ele é humano. Nenhuma etapa automática escreve `CONFIRMADO`.

---

## 11. Proposta de implementação por subfases

| Subfase | Escopo | Dependência | Entrega |
|---|---|---|---|
| **P2.5** | Ingestão de documentos: extrair metadados por documento dos PDFs enviados, popular `documentos` e páginas em `anexos`; sem classificação automática | Autorização | Acervo de candidatos consultável |
| **P2.6** | Schema: enums, 4 tabelas, FKs compostas, RLS FORCE, revoke triplo, auditoria, pgTAP | P2.5 (para FK de documento) | Persistência segura |
| **P2.7** | RPCs de persistência/consulta/decisão + integração TS (chamadas ao banco) | P2.6 | Fluxo ponta a ponta sem tela |
| **P2.8** | Tela de revisão, painel de evidências e timeline; confirmação via RPCs P1 | P2.7 | Revisão humana operacional |
| **P2.9** | Validação com piloto 2025-05, testes de reversão/cross-tenant/drift; decisões de domínio (§8) | P2.8 + decisões | Aceite |
| **P3** | Central de documentos e evidências do roteiro E5.5 | P2.9 | Integração com Extrato Analítico |

A ordem de P2.5 e P2.6 pode ser invertida se a ingestão depender das tabelas de referência; a decisão é técnica e deve ser tomada na autorização da subfase.

---

## 12. Riscos e critérios de aceite

### 12.1 Riscos

| Risco | Mitigação |
|---|---|
| Cliente forjar estado/evidência | Estado é advisory; só decisão humana cria vínculo; validação estrutural na RPC |
| Duplo caminho de vínculo (`documentos.lancamento_id`, `anexos.lancamento_id`) | Regra de fonte única: `documento_lancamento`; campos legados não usados pela revisão |
| Situação de revisão divergir de status do link | RPC única grava ambos na mesma transação; teste de reconciliação |
| Cross-tenant por ID errado | FK composta em todas as relações + filtro explícito em toda RPC + mensagem anti-enumeração |
| Reprocessamento apagar decisão | Tabelas append-only; `ON CONFLICT` nunca toca campos de revisão |
| Rejeição silenciosamente revertida | Nenhuma reprocessamento cria vínculo; reativação só por nova decisão humana |
| PDF com vários documentos e páginas escaneadas | Ingestão por documento + anexos por página; OCR como decisão futura |
| `NF` genérico×específico gerando falsos negativos | Política de família_PROVAVEL (decisão pendente) |
| Excesso de permissão para síndico | Papel avaliado por condomínio; testes de 42501 para leitor e para outro condomínio |
| Exposição de evidências a leitor | Mesma matriz de leitura de `documentos`; Storage inalterado |
| `confianca` interpretada como probabilidade | Manter `NULL`; nunca exibir pontuação como probabilidade |

### 12.2 Critérios de aceite para a futura implementação

1. Toda referência extraída é persistível com texto original e posições byte-idênticos.
2. Reprocessar o mesmo lote não duplica referências nem decisões.
3. Ocorrências legítimas repetidas permanecem como linhas distintas.
4. Toda análise guarda estado técnico, estado final, versão de regras e justificativa reconstrutível.
5. Candidatos guardam evidências favoráveis/contrárias, campos ausentes e divergências.
6. Toda decisão registra usuário, condomínio, timestamp, decisão anterior, nova decisão, justificativa e documento/vínculo quando aplicável.
7. Confirmação gera vínculo em `documento_lancamento` — nenhum outro mecanismo.
8. Desvincular/reverter/substituir preserva linhas antigas e a timeline.
9. Nenhuma operação automática promove correspondência a confirmado.
10. RLS FORCE + revoke triplo + FKs compostas + testes pgTAP de cross-tenant e drift de grants.
11. Nenhuma policy de Storage alterada; nenhum arquivo duplicado.
12. Tipos TS e enums SQL permanecem sincronizados (teste de drift).
13. Nenhuma escrita remota sem autorização expressa; nenhum commit/push nesta etapa.

---

## 13. Estado do Git e limites observados

| Momento | Entradas |
|---|---|
| Inicial (informado e confirmado) | 164 |
| Final | 165 (+1 relatório; diário já existia como entrada e foi modificado) |

Branch `main`, HEAD `dbb4343`. Nenhum `git add`, commit, push, reset, clean ou deploy. Nenhuma migration, SQL, tabela, RPC, policy, função do banco, arquivo TypeScript, tela, vínculo, documento, lançamento, classificação ou decisão humana foi criado ou alterado. Nenhum acesso ao Supabase (local ou remoto) ou ao Storage.

`docs/DIARIO_DE_BORDO.md` preservado integralmente (última modificação em 23/11/2026 19:59:49).

---

## 14. Encerramento

**P2.4 CONCLUÍDA.** A auditoria identificou o que pode ser reutilizado (`documentos`, `anexos`, `documento_lancamento`, 6 RPCs P1, trilhas de auditoria, motor TS P2.1–P2.3), o que falta (ingestão de metadados, consulta de candidatos, persistência de referências/análises/decisões), o que precisa de ampliação (`documentos`, `documento_lancamento`, `fn_auditoria_tecnica`, papel do síndico nas RPCs P1) e o que não deve ser duplicado (vínculo, arquivos, auditoria). O modelo proposto preserva histórico, impede reprocessamento de apagar decisão humana e mantém isolamento por condomínio em tabelas e RPCs.

**PARE — aguardando avaliação e autorização expressa para a próxima subfase. Não iniciar implementação da persistência sem nova autorização.**
