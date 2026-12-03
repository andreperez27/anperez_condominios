# RELATÓRIO — E5.13 / P2.5b: IMPLEMENTAÇÃO DO SCHEMA E RLS DA INGESTÃO DOCUMENTAL

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.13 / P2.5b — implementação local autorizada  
**Data:** 24/11/2026  
**Ambiente:** Postgres LOCAL (127.0.0.1:54322, PostgreSQL 17.11, pgTAP instalado; container local via Docker)  
**Classificação final:** **APROVADA COM RESSALVAS** — todas as estruturas, RLS, integridade e testes novos passaram; permanece **uma falha preexistente** em `08_cobertura_funcoes.test.sql`, não introduzida nesta etapa.

---

## 1. Classificação final

**APROVADA COM RESSALVAS.** Os critérios estruturais, de RLS, de integridade, de idempotência e de compatibilidade foram atendidos. A ressalva é objetiva: a bateria completa termina com **1 falha preexistente** (`08_cobertura_funcoes.test.sql`, 24 funções de fases anteriores sem caso de cobertura). Nenhuma delas foi criada ou alterada nesta P2.5b; a função nova desta etapa foi corretamente classificada como trigger de guarda e não aparece na lista de faltantes.

---

## 2. Auditoria inicial (obrigatória)

| Verificação | Resultado |
|---|---|
| Repositório / branch / HEAD | `G:\Anperez_Condominios` / `main` / `dbb4343` |
| Entradas Git iniciais | 167 |
| Migrations existentes | 51 (última registrada: `20261123000100`) |
| `documentos` | PK `id`; `condominio_id` RESTRICT? não — CASCADE; UNIQUE `(id, condominio_id)`; sem `subtipo_documental`; trigger de auditoria; policies leitura auditor/síndico/conselho e escrita auditor |
| `anexos` | `pagina integer NOT NULL`; `documento_id` anulável; **2 registros locais, nenhum sem página, nenhuma duplicata**; sem UNIQUE `(id, condominio_id)`; sem índice único de página |
| `fontes_importacao` | Hash/caminho/versão presentes; **sem coluna de autoria**; sem trigger; policy `fontes_leitura` |
| Enums | `tipo_documento` com 7 valores; `status_anexo`; `fonte_contabil`; nenhum mudou |
| FKs compostas | Padrão P1 preservado em `documento_lancamento` |
| Funções `fn_auditoria_tecnica()` | Última definição na migration P1; lista positiva com 12 tabelas |
| Grants | Nenhuma tabela de detalhe com grant direto para `anon`/`authenticated` |

**Divergência especificação × banco:** a P2.5a previa "anexos históricos sem número de página"; o banco real tem `pagina NOT NULL` e nenhum registro nessa condição. Solução conservadora adotada: manter `NOT NULL` e criar UNIQUE com `documento_id` anulável — NULLs são tratados como distintos pelo Postgres, preservando anexos sem documento associado.

---

## 3. Estruturas criadas e modificadas

### 3.1 Novas

| Objeto | Finalidade |
|---|---|
| `public.config_subtipo_documental` | Catálogo extensível (linhas globais com `condominio_id NULL` e personalizações por condomínio), com `codigo`, `nome`, `descricao`, `tipo_principal`, `ativo` |
| `public.documentos.subtipo_documental` | Coluna opcional, sem DEFAULT — documentos antigos permanecem válidos |
| `public.fontes_importacao.enviado_por` | Autoria do envio, com `DEFAULT public.fn_usuario_atual()` — nunca recebida do frontend |
| `public.documento_extracao` | Histórico append-only de extração/OCR, com texto bruto, metadados extraídos, método, versão, página, resultado, estado e mensagem de erro |
| `uq_anexos_pagina_documento` | UNIQUE `(condominio_id, fonte_id, documento_id, pagina)` |
| `anexos_id_condominio_unico` | UNIQUE `(id, condominio_id)` — pré-condição da FK composta |
| `documento_extracao_*_fk` | FKs compostas com `documentos` e `anexos`, `ON DELETE RESTRICT` |

### 3.2 Modificadas

- `public.fn_auditoria_tecnica()` — lista positiva ampliada para 16 tabelas, sem expor `texto_extraido`/`metadados_extraidos`.
- `public.documentos` — nova coluna e guarda de subtipo.
- `public.fontes_importacao` — nova coluna com default do banco.
- `seed.sql` — 12 linhas globais do catálogo de subtipos (configuração, não dado de negócio).
- `08_cobertura_funcoes.test.sql` — `fn_validar_subtipo_documental` incluído na lista de apoio como trigger (documentado).
- `13_auditoria_hibrida.test.sql` e `05_drift_grants.test.sql` — contagem de triggers atualizada de 12 para 16, com justificativa (B.2A, P1 e P2.5b).
- `run_tests.ps1` — teste 28 incluído na bateria.

**Não criadas:** tabelas de vínculo, referência, candidato ou decisão; RPCs de ingestão/conferência; políticas de Storage; OCR; leitor de PDF; interface.

---

## 4. Policies e permissões

| Objeto | RLS | Leitura | Escrita |
|---|---|---|---|
| `config_subtipo_documental` | ENABLE + FORCE | `condominio_id IS NULL OR fn_acessa_condominio(condominio_id)` | Nenhuma policy; `app_owner` tem SELECT/INSERT/UPDATE |
| `documento_extracao` | ENABLE + FORCE | auditor, síndico e conselho do condomínio | Nenhuma policy; `app_owner` tem SELECT/INSERT (**sem UPDATE/DELETE**) |
| `documentos` / `anexos` / `fontes_importacao` | inalteradas | inalteradas | inalteradas |

- `revoke ... from public, anon, authenticated` em todas as tabelas e funções novas.
- `fn_validar_subtipo_documental()` não é executável por `anon`/`authenticated`.
- Nenhum GRANT para `anon` ou `PUBLIC` em nenhuma migration nova (auditoria estática confirmou).
- Nenhuma policy de Storage alterada.

---

## 5. Decisões técnicas registradas

1. **Autoria sem spoofing:** `DEFAULT public.fn_usuario_atual()` resolve o autor no banco; a RPC de envio não expõe parâmetro de autoria e `authenticated` não tem INSERT direto em `fontes_importacao`. Registros históricos permanecem com `NULL`.
2. **Guarda de subtipo em vez de FK simples:** o catálogo tem linhas globais e por condomínio; uma FK simples aceitaria código de outro condomínio ou rejeitaria personalizações. A guarda valida `codigo + ativo + (global ou mesmo condomínio)`.
3. **Sem enum novo:** novo subtipo é uma linha, conforme D6.
4. **Append-only por privilégio:** `app_owner` não recebe UPDATE nem DELETE em `documento_extracao`.
5. **Auditoria sem dado sensível:** texto bruto e metadados não entram na lista positiva de `fn_auditoria_tecnica()`.
6. **Sem cascata:** todas as FKs novas usam `ON DELETE RESTRICT`.

---

## 6. Resultado dos testes

| Verificação | Resultado |
|---|---|
| `audita_migrations.py` | ✅ 55 migrations, 159 objetos com REVOKE explícito verificado |
| Aplicação das 4 migrations | ✅ aplicadas e registradas |
| Reaplicação (idempotência) | ✅ migrations reaplicadas sem mudar o estado |
| **Novo: `28_ingestao_metadados.test.sql`** | ✅ **43 ok / 0 not ok** (15 cenários obrigatórios) |
| P1: `27_documento_lancamento.test.sql` | ✅ **21 ok / 0 not ok** |
| Bateria completa (`run_tests.ps1`) | ⚠️ **626 testes, 1 falha** — `08_cobertura_funcoes.test.sql` |
| `05_drift_grants.test.sql` | ✅ 0 falhas (após atualização legítima da lista de 16 triggers) |
| `13_auditoria_hibrida.test.sql` | ✅ 12/12 asserções (agora com 14→16 triggers esperados) |

### Ressalva — falha preexistente

`08_cobertura_funcoes.test.sql` exige caso de cobertura para toda função de produção. A lista de faltantes contém 24 funções criadas em fases anteriores (B.2A e P1: `fn_vincular_documento`, `fn_confirmar_vinculo`, `fn_rejeitar_vinculo`, `fn_importar_extrato_web`, `fn_consultar_contas_mapeadas`, entre outras). **Nenhuma foi criada ou modificada nesta etapa**, e a função nova `fn_validar_subtipo_documental` foi corretamente tratada como trigger de guarda (não aparece na lista). A expectativa não foi enfraquecida: apenas a lista de apoio foi documentada, seguindo o padrão já existente para `fn_auditoria_tecnica` e `fn_inicializar_visibilidade_do_condominio`.

---

## 7. Compatibilidade com P1 e P2.1–P2.4

- **P1:** 6 RPCs preservadas; teste pgTAP 21/21; `fn_documentos_do_lancamento` continua respondendo; UNIQUE e FKs compostas intactas.
- **P2.1:** `TipoDocumental` é a origem dos 12 códigos iniciais do catálogo; nenhum tipo TS alterado.
- **P2.2 / P2.3:** nenhum módulo TypeScript modificado; `DocumentoCandidato` continua sendo a saída futura da ingestão.
- **P2.4:** nenhuma tabela de referência/resultado/decisão duplicada; `documento_extracao` registra **como o metadado foi obtido**, distinto de `referencia_documento_analise` (**como a referência foi comparada**).

---

## 8. Pendências e riscos

1. `05_drift_grants_remoto.sql` permanece com 12 triggers — correto enquanto o remoto não receber as migrations; deverá ser atualizado **no deploy autorizado**.
2. O catálogo permite personalização por condomínio; futuras RPCs de conferência devem continuar validando `condominio_id` (a guarda já bloqueia código de outro condomínio em `documentos`).
3. A falha preexistente de cobertura de funções deve ser tratada em etapa própria, sem enfraquecer o teste.
4. Nenhuma RPC de ingestão/conferência foi implementada, conforme o limite da autorização.
5. Nenhuma policy de Storage foi alterada — prévia/imagens ficam para a etapa correspondente.

---

## 9. Estado do Git e confirmações

| Momento | Entradas |
|---|---|
| Inicial | 167 |
| Final | 180 (+13: 8 arquivos novos — 4 migrations, 1 teste pgTAP, 2 scripts locais e 1 relatório — e 5 arquivos preexistentes modificados: `seed.sql`, `05_drift_grants.test.sql`, `08_cobertura_funcoes.test.sql`, `13_auditoria_hibrida.test.sql`, `run_tests.ps1`) |

Branch `main`, HEAD `dbb4343`. Nenhum `git add`, commit, push, reset, clean ou deploy.

Confirmo expressamente que nesta P2.5b:

- ❌ nenhuma migration ou SQL foi executado no Supabase **remoto**;
- ❌ nenhuma credencial remota foi utilizada;
- ❌ nenhuma policy de Storage foi alterada, nenhum upload foi feito;
- ❌ nenhum documento original, lançamento, classificação ou decisão humana foi alterado;
- ❌ nenhum OCR, leitor de PDF, componente ou RPC de ingestão/conferência foi implementado;
- ✅ todas as operações ocorreram no Postgres local (127.0.0.1:54322), no container local e em arquivos versionáveis;
- ✅ `docs/DIARIO_DE_BORDO.md` foi preservado integralmente.

---

## 10. Encerramento

**P2.5b CONCLUÍDA — APROVADA COM RESSALVAS.** A estrutura de banco está pronta para a P2.5c (extrator de camada textual), com RLS, isolamento, autoria, catálogo extensível e histórico append-only de extrações comprovados por testes locais.

**PARE — aguardando nova autorização expressa. Não avançar para P2.5c, não executar OCR.**
