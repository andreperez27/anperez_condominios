# E6.7.2-B3.1.3 — Validação ponta a ponta após as correções B3.1.3 (DEV)

**Data:** 01/12/2026
**Etapa:** E6.7.2-B3.1.3 — revalidação ponta a ponta do fluxo Upload → Storage →
Edge Function → processamento → promoção → compilação, após as duas RPCs e a
correção da Edge Function autorizadas.
**Ambiente:** Supabase DEV `hjaknwsxarykuvjftbte` (`anperez_testes`)
**PROD `aejuoiwxzzsxmhhizwau`:** não acessado
**Outubro/2026 real:** não processado — a competência usada é sintética
(`2026-10`) e os documentos são fixtures geradas localmente
**Commit, push, merge:** não realizados
**Classificação: APROVADA — 0 falhas no executor**

> A B3.1 continua **REPROVADA** como está registrada em
> `docs/RELATORIO_E6_7_2_B3_1_VALIDACAO_PONTA_A_PONTA_DEV.md`. Este relatório
> documenta a **revalidação** posterior às correções B3.1.3.

---

## 1. O que mudou desde a B3.1 (reprovada)

| Defeito apontado na B3.1 | Correção B3.1.3 | Efeito observado |
|---|---|---|
| Aplicações geravam **0 itens**: a borda lia `fundos`, `rubricas`, `rubrica_aliases` e `competencias` com `service_role`, sem SELECT | RPC `fn_referencias_processamento(uuid, uuid)` (SECURITY DEFINER, owner `app_owner`) | Aplicação gerou **1 item `aplicacao`**; rubricas do balancete passaram a `reconhecido`; `aplicacao_linhas=1` na compilação |
| A RPC B2.3 exige `importacoes` prévia para `(fonte, competencia)`; a Edge Function não criava essa linha | RPC `fn_registrar_importacao_processamento(uuid)` + índice único parcial `uq_importacoes_fonte_competencia` | A importação foi criada **automaticamente pela borda** após o processamento (`bb55780d-…`, `status=concluida`) e consumida pela promoção |
| `resolverAplicaoPadrao` recebia referências vazias | `index.ts` passa as referências reais (contas/fundos/rubricas/aliases) | `aplicacao_id` resolvido pelo fundo de natureza `aplicacao_financeira` |

**Nenhum grant de SELECT foi concedido a `service_role`.** As quatro tabelas de
referência seguem sem SELECT para `service_role` (item 8).

## 2. Identificação dos dados sintéticos

Todos os dados são artificiais, com valores redondos inventados e datas de
outubro/2026 em um condomínio sintético. Nenhum documento real foi lido,
copiado ou processado.

| Elemento | Identificador |
|---|---|
| Condomínio principal | `0621c90a-4681-48de-b25c-46c34d539af5` — `COND TESTE B3.1 - SINTETICO` — CNPJ `00.000.000/0002-72` |
| Condomínio do segundo tenant | `14c74f22-8889-44de-ba89-7dfaafe3acb5` — `COND TESTE B3.1 - OUTRO TENANT` — CNPJ `00.000.000/0003-53` |
| Competência sintética | `0355f982-519a-4abe-b0e4-1797fb33d0aa` — 2026-10 |
| Competência do outro tenant | `c290fd2b-bac6-4df6-aa11-324537c6a5fa` — 2026-10 |
| Fundo principal | `f837b1ff-40b3-4a4c-8d4c-054bbd16192b` |
| Fundo de aplicação | `a44f4424-261a-41e7-898e-4a0fb903ec35` |
| Rubrica taxa / pessoal | `ba1f187b-9184-4060-81bc-df48290d1153` / `a9121164-9c22-4d12-8275-7133dbca29fd` |
| Conta 1001 / 1002 | `e59d31f5-a654-4b73-a3dc-00fa0a238038` / `c47a8a72-669f-4659-a59f-d8fc8f2ec6dc` |

Fixtures geradas localmente com `reportlab` e `openpyxl`, nunca a partir de
arquivos reais:

| Fixture | Arquivo | Bytes | SHA-256 (prefixo) |
|---|---|---:|---|
| Extrato | `extrato_sintetico.xlsx` | 5283 | `7468ddf43f5e18a7…` |
| Balancete | `balancete_sintetico.pdf` | 1655 | `3f445c3b68892779…` |
| Caixa local | `caixa_sintetico.pdf` | 1522 | `b8a9aeddbc557b8e…` |
| Aplicações | `aplicacao_sintetico.pdf` | 1693 | `4f3443b588da48fa…` |
| Arquivo corrompido | `arquivo_invalido_sintetico.pdf` | 49 | (PDF ilegível) |

O extrato sintético contém cinco linhas que exercitam, de propósito,
`reconhecido`, `desconhecido`, `inferido`, `ambiguo` e item sem valor.

| Usuário | UUID | E-mail | Papel |
|---|---|---|---|
| Principal | `7b872377-f913-41aa-98fa-f3beffdd53c9` | `b31-teste-4ea6ce1f@example.invalid` | auditor do condomínio sintético principal |
| Outro tenant | `bb9ad988-362c-40e2-a13f-87264a601f11` | `b31-teste-7d4b8f2c@example.invalid` | auditor apenas do segundo condomínio |

Usuários criados pela Admin API do Supabase Auth, com senha sintética e e-mail
confirmado; JWT obtido por login com `role=authenticated`. A chave
`service_role` foi usada **apenas no backend**.

## 3. Teste do upload, Storage e registro

Fluxo: upload pela API REST do Storage → `fn_registrar_envio_documento` →
Edge Function. Caminho no contrato
`{condominio}/2026-10/{tipo}/{sha256}.{ext}`.

| Verificação | Resultado |
|---|---|
| Upload + registro com JWT do auditor | HTTP 200, `status=registrado` nas quatro fontes |
| Integridade do objeto | GET devolveu exatamente os bytes de cada fixture |
| Hash conferido pela Edge Function | antes da extração |
| Idempotência do registro | reenvio do mesmo hash devolveu `status=duplicata`, sem nova fonte |
| Isolamento do bucket | `documentos` privado; leitura por outro tenant negada (item 7) |
| `service_role` no frontend | não utilizado |

Fontes registradas: extrato `d99cb438-e019-4000-85a8-f2634892b195`, balancete
`62ad9bb5-d5e2-4014-8fb0-85a6cae9bbfc`, caixa `2d610d00-a2ed-4a32-a913-f3ab4dbd8f61`,
aplicações `02a575d3-ae83-4c8d-a119-d4d5be4d13cb`.

## 4. Teste da Edge Function

Quatro chamadas `POST /functions/v1/processar-documento` (função **versão 13**,
`status=ACTIVE` no DEV):

| Documento | HTTP | Status do processamento | Itens | `kind` emitido |
|---|---:|---|---:|---|
| Extrato | 200 | `processado_com_pendencias` | 5 | `lancamento` ×5 |
| Balancete | 200 | `processado` | 3 | `serie` ×1 + `composicao` ×2 |
| Caixa local | 200 | `processado` | 1 | `caixa` ×1 |
| Aplicações | 200 | `processado` | **1** | `aplicacao` ×1 |

Processamentos criados: extrato `02dac1c7-6a46-4d2b-89ea-8ea3b337f0ed`,
balancete `3d2b2fe9-6063-4f2c-8bd7-a71d8febd6ca`, caixa
`aab5ef2c-a5ea-4cf2-9879-afd18ee793a4`, aplicações
`2e2c2cd9-e0dc-4d28-9301-01cd5c8819dc`.

* As classificações do extrato foram `reconhecido`, `desconhecido`, `inferido`,
  `ambiguo`, `inferido` — todas com `chave_natural` de 64 caracteres.
* O balancete classificou 2 de 3 itens como `reconhecido` (antes, na B3.1, eram
  `inferido`, por falta de acesso às rubricas e aliases).
* Reprocessamento sem `forcar` devolveu `ja_processado=true`; com `forcar=true`
  devolveu `reprocessado=true`, `tentativa=2` e as **mesmas** chaves naturais.
* Arquivo PDF corrompido devolveu HTTP 422 `falha na leitura do arquivo`,
  gravou processamento com status `falha` e zero itens.

## 5. Registro automático da importação (B3.1.3)

Após o processamento concluído, a borda chamou
`fn_registrar_importacao_processamento(p_processamento_id)`:

```
importacao_id = bb55780d-21f3-4e15-998f-474bc0705f2c
status        = concluida
fonte_id      = d99cb438-e019-4000-85a8-f2634892b195
```

A promoção consumiu esse mesmo `importacao_id`. A pre-condição que, na B3.1,
exigia criar a importação manualmente deixou de ser um bloqueio.

## 6. Teste de promoção e regra D2

**Primeira promoção** — decisões incompletas de propósito (sem `fundo_id`), para
exercitar o caminho de pendência:

```
status=sucesso_com_pendencias   analisados=5  promovidos=1  pendentes=4
ja_existentes=0  rejeitados=0
execucao_id=4df35b1e-ca08-4eac-ad4b-62a7ab3576fa
fingerprint=55d21d771695b6ae3b130373bbd521efe108599f2b1baf5ab9a7234f4a855f2a
importacao_id=bb55780d-21f3-4e15-998f-474bc0705f2c
staging_ids=[3856d894-dbb6-4168-b084-8ebc8cf550a3]
pendencias_ids=4 ids
```

A **segunda chamada idêntica** devolveu a mesma `execucao_id`, o mesmo
`staging_ids` e o mesmo `fingerprint` — idempotência da RPC B2.3 preservada.
Foram gravadas 3 decisões no histórico e 7 pendências vinculadas ao
processamento, com motivos `sem_fundo`, `sem_decisao` e `dados_insuficientes`.

**Terceira promoção — regra D2**, com decisões completas (`codigo_conta` +
`fundo_id`):

```
status=sucesso_com_pendencias   promovidos=2  ja_existentes=1  pendentes=2
execucao_id=8bf114da-44d8-491c-90f7-8ab4050a94b0
fingerprint=a8343809f2da806575dfb9bab2bf8ba446e253b58c613e9bf8fda8508b731591
```

| Staging | `classificacao_origem` | `dados_origem.classificacao_original` | Decisão aplicada | Conta | Fundo |
|---|---|---|---|---|---|
| `3856d894-dbb6-4168-b084-8ebc8cf550a3` | `reconhecido` | — | `confirmar` | 1001 | `f837b1ff…` |
| `0176b414-3b7e-4309-a245-0db74fd634c6` | `inferido` | — | `selecionar` | 1002 | `f837b1ff…` |
| `290cb37a-c2fb-454c-b7ac-7937186c3dfd` | **`desconhecido`** | **`ambiguo`** | `confirmar` | 1001 | `f837b1ff…` |

**Regra D2 comprovada:** o item de classificação `ambiguo` entrou no staging com
`classificacao_origem='desconhecido'`, preservando `'ambiguo'` em
`dados_origem.classificacao_original`, e **nunca** como `reconhecido`. O item
`desconhecido` com conta escolhida por auditor entrou como `inferido`, também
sem virar `reconhecido`. Nenhum item pendente foi promovido sem decisão.

## 7. Teste de compilação

Executada **somente** para a competência sintética `0355f982-…` (2026-10):

```
status=compilado_com_pendencias   versao=1
status_analise=complementado
serie_linhas=1  composicao_linhas=2  caixa_linhas=1  aplicacao_linhas=1
lancamentos_compilados=0
geracao_id=9364b7b1-7f1e-4064-b296-65395de7adcd
execucao_id=cbaf1ca4-c984-4acf-bfc3-5ded1e0bf721
pendencias=[{motivo: staging_pendente_excluido, quantidade: 3}]
```

A **segunda chamada** devolveu `idempotente=true`, o **mesmo** `geracao_id` e
`versao=1`; as contagens das tabelas compiladas não mudaram.

| Tabela | Linhas |
|---|---:|
| `serie_historica_resumo` | 1 |
| `balancete_composicao` | 2 |
| `caixa_local_competencia` | 1 |
| `aplicacao_financeira_competencia` | **1** |

O contraste com a B3.1 é direto: `aplicacao_linhas` era `0` e agora é `1`.
`lancamentos_compilados=0` porque a promoção não é aprovação — o staging
permanece `novo` e a compilação não aprovou nada por conta própria.

## 8. Testes negativos e evidências de segurança

| Cenário | Resultado |
|---|---|
| Sem token na Edge Function | HTTP 401 `sessao ausente` |
| Usuário de outro condomínio na Edge Function | HTTP 403 `sem permissao neste condominio` |
| Leitura de objeto do Storage por outro tenant | HTTP 400, corpo `{"statusCode":"404","error":"not_found","message":"Object not found","code":"NoSuchKey"}` — negação pela policy (RLS), sem revelar o objeto |
| Registro de fonte em outro condomínio | HTTP 403 (42501), nenhuma fonte criada |
| Promoção por outro tenant | HTTP 200 com `status=nao_autorizado`, sem efeito |
| Tipo documental inválido | HTTP 400 (22023) `tipo desconhecido no catalogo do condominio` |
| Arquivo PDF corrompido | HTTP 422, processamento `falha`, zero itens |
| Documento duplicado | `status=duplicata`, sem nova fonte |
| `p_decisoes` como array | `status=processamento_invalido`, `decisoes_tipo_invalido`, sem staging |
| Decisão de item de outro processamento | HTTP 403 (42501), sem efeito |
| Competência inexistente na compilação | HTTP 403 (42501), sem nova compilação |

| Controle | Evidência |
|---|---|
| RPC de promoção | `SECURITY DEFINER=true`, owner `app_owner`, `search_path=public, extensions, pg_temp` |
| Grants da RPC | `anon` **sem** EXECUTE; `authenticated` **com** EXECUTE |
| `pendencias` | `relrowsecurity=true`, `relforcerowsecurity=true` |
| `fundos` / `rubricas` / `rubrica_aliases` / `competencias` | **sem SELECT para `service_role`** |
| `contas_origem` | ainda **com SELECT para `service_role`** — ver item 11 |
| Append-only | decisões, execuções de promoção e de compilação protegidas por trigger |
| Falhas sem resíduo parcial | contagens de staging e decisões iguais antes/depois dos testes negativos |

## 9. Estado dos registros preexistentes

Os cinco registros de `staging_lancamentos` de 27/11/2026 foram preservados
integralmente:

```
160d4a65-77ed-49bf-a6e3-738338fc2e49
c72040e9-b8d0-4b02-87a2-f467d50bb62a
7632c3ba-d445-4e06-8f70-43c02d7f49f4
f12f9c5d-4d61-4421-ad22-68fbff56231c
a923cadd-95ce-4ffa-8703-52ea42b994d8
```

`staging_lancamentos` no DEV ao final: **5 linhas, todas preexistentes** — as 3
linhas sintéticas desta execução foram removidas na limpeza. Os condomínios
Artificial A/B/C, Residencial de Testes B e Residencial Quinta da Niágara
permaneceram intactos.

## 10. Resultado da limpeza e resíduos

A limpeza removeu os **5 objetos sintéticos do Storage** pela Storage API (sem
delete direto em `storage.objects`, bloqueado por trigger) e as linhas das
tabelas sem proteção: `staging_lancamentos`, `pendencias`, `importacoes`,
`compilacao_competencia`, tabelas compiladas, `config_documentos_esperados`,
`contas_origem`, `rubrica_aliases`, `membros`, `competencias` e o condomínio do
segundo tenant.

**A exclusão foi interrompida, sem forçar remoção**, porque cinco tabelas são
append-only por desenho e bloqueiam `DELETE` por trigger:

* `processamento_itens`, `processamento_decisoes`, `processamento_documentos`:
  `fn_proteger_append_only()`;
* `promocao_execucoes`: `fn_proteger_promocao_execucoes()`;
* `compilacao_execucoes`: `fn_proteger_compilacao_execucoes()`.

Por cascata, `fontes_importacao`, `rubricas`, `fundos` e o perfil do usuário
também não puderam ser removidos. Não houve `ALTER TABLE`, desativação de
trigger nem `session_replication_role`.

**Encerramento lógico** (mesmo padrão do B3.1.2): `membros.ativo=false`,
`fontes_importacao.status='recusado'` e revogação de `auth.sessions` /
`auth.refresh_tokens`. Estado final verificado no DEV:

| Item | Estado final |
|---|---|
| Fontes sintéticas | 15 no total (3 execuções), **todas `recusado`** |
| Membros sintéticos ativos | **0** |
| Sessões de usuários `b31-teste-*` | **0** |
| Objetos sintéticos no Storage | **0** |
| Condomínios sintéticos no banco | 3 (histórico append-only, isolados, sem membros ativos) |

## 11. Limitações e pendências

1. **`contas_origem` ainda tem SELECT para `service_role`.** É um grant
   pré-existente da Fase 0 (`20261129000200_processamento_grants.sql`), fora do
   escopo da B3.1.3. A borda **não** lê a tabela diretamente — a RPC
   `fn_referencias_processamento` devolve as contas —, portanto o grant está
   redundante. Removê-lo é uma decisão de segurança a ser autorizada
   separadamente (impacta a lista de grants da Fase 0).
2. **Resíduos append-only permanecem.** Exatamente o comportamento previsto: o
   histórico de promoção e compilação não pode ser apagado. O encerramento
   lógico deixa o tenant sintético inerte.
3. **`supabase test db` completo não foi executado** nesta etapa; a validação
   usou HTTP, SQL direto no DEV e o núcleo puro do extrator
   (`node --test …/testes/extrator.test.ts` → 22/22, executado antes do deploy).
4. **Correções aplicadas ao executor de validação**, não ao produto: o `kind`
   da aplicação é `aplicacao` (não `aplicao`); a compilação devolve
   `status_analise` (não `estado_analitico`); as colunas de RLS em `pg_class`
   são `relrowsecurity` / `relforcerowsecurity`; o Storage nega cross-tenant
   com **HTTP 400** e corpo `NoSuchKey` (o executor aceitava só 403/404); e a
   regra D2 só se comprova com decisão completa (`codigo_conta` + `fundo_id`).
5. **Descoberta de infraestrutura:** `condominios.cnpj` tem **índice único
   parcial** (`uq_condominios_cnpj`, `cnpj is not null`). Ele não aparece em
   `pg_constraint` — apenas em `pg_indexes` —, o que motivou um diagnóstico
   anterior incorreto ("não há UNIQUE"). Como o encerramento lógico preserva o
   condomínio sintético, cada execução precisa de um CNPJ novo: o executor
   agora calcula dois CNPJS sintéticos com dígitos verificadores válidos e
   escolhe os dois ainda livres em tempo de execução.
6. **Uma execução foi abortada** por essa colisão de CNPJ (antes da correção do
   executor); ela não gravou documento, não processou e não promotions, e seus
   dois usuários órfãos foram encerrados logicamente e revogados.

## 12. Estado do Git

* Branch `main`, HEAD `3e3b5fe3862e26ede01184bf4c83f1a8e54623c2` (inalterado).
* **Nenhum** commit, push, merge ou tag.
* Permaneecem sem versionar: as duas migrations B3.1.3, a Edge Function
  (`supabase/functions/` está untracked), o executor
  `scripts/e672_b3_1_3_validacao_dev.py`, este relatório e a seção do diário.
* **Aguardando autorização específica para versionar.**

## 13. Confirmação de PROD intocado e outubro/2026 não processado

Nenhuma conexão, leitura, migration, deploy ou chamada foi feita ao projeto
`aejuoiwxzzsxmhhizwau`. Nenhum documento real de outubro/2026 foi lido,
enviado, processado, promovido, aprovado ou compilado: as competências usadas
foram 2026-10 **sintéticas**, criadas exclusivamente para esta validação, e os
quatro processamentos preexistentes do Quinta da Niágara não foram alterados.

---

## Classificação final

**APROVADA.** O fluxo completo Upload → Storage → registro → Edge Function →
processamento → promoção → compilação funciona ponta a ponta no DEV com dados
100% sintéticos, **0 falhas** no executor.

* As duas correções da B3.1.3 foram comprovadas: a aplicação voltou a produzir
  item (`aplicacao_linhas=1`) **sem** qualquer grant de SELECT novo para
  `service_role`, e a importação passou a ser registrada automaticamente pela
  borda.
* A regra D2 foi comprovada com decisão completa: `ambiguo` → staging com
  `classificacao_origem='desconhecido'` e `'ambiguo'` preservado em
  `dados_origem.classificacao_original`.
* Idempotência confirmada na borda, na promoção e na compilação.
* Isolamento multitenant confirmado, inclusive no Storage (negação por policy
  com HTTP 400 `NoSuchKey`).
* Resíduos encerrados logicamente; registros preexistentes preservados.

**Pare por aqui.** Não iniciar B3.2 nem B4. Aguardar autorização específica
para versionar (commit/push/merge) e para a pendência do item 11.1.
