# E6.7.1-A — Implementação da compilação automática de competências

**Data:** 29/11/2026
**Referência obrigatória:** `docs/RELATORIO_E6_7_1_DIAGNOSTICO_COMPILACAO.md`.
**Classificação: IMPLEMENTAÇÃO CONCLUÍDA COM RESSALVAS — aguardando avaliação.**

---

## 1. Escopo

Implementada a RPC de compilação, a tabela de registro de compilação, a RPC de status e a ação "Compilar competência" no frontend. Aplicações controladas em Local e DEV. **Não** foi executado: `db reset`, exclusão/sobrescrita de dados, importação ou processamento de outubro, staging/lançamento/compilação reais de outubro, aprovação real, deploy, commit ou push. PROD não foi acessado.

---

## 2. Resumo das alterações

| Artefato | Tipo | Finalidade |
|---|---|---|
| `supabase/migrations/20261129000800_fn_compilar_competencia.sql` | Migration | tabela `compilacao_competencia`, RPCs `fn_compilar_competencia` e `fn_status_compilacao`, grants mínimos a `app_owner` |
| `scripts/importador/tests/test_compilacao_competencia.py` | Testes | 14 cenários sintéticos em transação revertida |
| `front/src/hooks/useConciliacao.js` | Front | `compilar()`, leitura de status, estados `compilando`/`compilacao` |
| `front/src/features/conciliacao/Conciliacao.jsx` | Front | botão "Compilar competência", confirmação, badge de recompilação e resultado |
| `docs/RELATORIO_E6_7_1_A_IMPLEMENTACAO_COMPILACAO.md` | Relatório | este documento |
| `docs/diario-de-bordo/2026-11-29.md` | Diário | registro da etapa |

---

## 3. Migration aplicada

`20261129000800_fn_compilar_competencia.sql`

### 3.1 Permissões mínimas concedidas a `app_owner`

- `SELECT` em `processamento_documentos` e `processamento_itens` (antes, nenhum);
- `SELECT, INSERT, UPDATE` em `balancete_composicao`, `caixa_local_competencia` e `aplicacao_financeira_competencia` (antes, somente `SELECT`).

### 3.2 Tabela `compilacao_competencia`

Uma linha por `(condominio_id, competencia_id)` (`UNIQUE`), com: `versao`, `compilado_em`, `compilado_por`, `aprovacoes_ate`, `aprovacoes_count`, contagens (`lancamentos_compilados`, `serie_linhas`, `composicao_linhas`, `caixa_linhas`, `aplicacao_linhas`) e `pendencias` (jsonb).

RLS + FORCE RLS habilitados; `revoke` triplo de `public`/`anon`/`authenticated`; **sem** grant a `authenticated` — a leitura é feita pela RPC. Owner `app_owner`.

### 3.3 RPCs

| Função | Assinatura | Segurança |
|---|---|---|
| `fn_compilar_competencia` | `(uuid) returns jsonb` | `SECURITY DEFINER`, owner `app_owner`, `search_path = public, extensions, pg_temp`, revoke triplo, `EXECUTE` somente para `authenticated` |
| `fn_status_compilacao` | `(uuid) returns jsonb` | idem, `STABLE`, somente leitura |

---

## 4. Validações de segurança

Executadas **antes** de qualquer leitura/escrita de dados:

1. `set_config('app.rpc_nome', 'fn_compilar_competencia', true)` para a trilha técnica.
2. A competência é buscada por `id`; se não existir, o erro é `42501` — **o mesmo** de sem permissão, para não permitir enumeração.
3. `fn_e_membro(condominio_da_competencia, 'auditor')` — papel validado no banco.
4. Todo `condominio_id` escrito vem da competência (`v_cond`), nunca de parâmetro do cliente.
5. Nenhuma confiança em verificações do frontend.

Resultado: usuário sem papel e competência inexistente recebem `42501`; nenhum dado é escrito.

---

## 5. Regras financeiras implementadas

### 5.1 Série histórica

- **Lançamentos aprovados:** agrupa `lancamentos.status = 'ativo'` da competência por `(fundo, rubrica, código)`, somando créditos e débitos. Só entra o lançamento que possui `staging_lancamentos` **aprovado** com a mesma `chave_natural`. `saldo_anterior` vem da última linha compilada anterior do mesmo alias. `saldo = creditos - debitos`.
- **Balancete estruturado:** linhas de `processamento_itens.dados` com `rubrica_alias` e `saldo`, de documentos `balancete` em estado final.
- Upsert por `serie_historica_unica (condominio_id, ano, mes, bloco, rubrica_alias)` — **nenhum `delete`**.

### 5.2 Composição, caixa local e aplicações

- `balancete_composicao`: itens com `secao`, `categoria`, `natureza`, `valor`; upsert por `(competencia_id, secao, categoria)`.
- `caixa_local_competencia`: item com `saldo_anterior`, `creditos_remessas`, `debitos_despesas`, `saldo_final`; **só grava se a equação fechar**; upsert por `(competencia_id)`.
- `aplicacao_financeira_competencia`: item com `aplicacao_id`, saldos e movimentações; exige que a aplicação pertença ao condomínio, tenha natureza `aplicacao_financeira` e esteja ativa, e valida a equação da constraint; upsert por `(competencia_id, aplicacao_id)`.

**Nenhum fundo é atribuído automaticamente.** Onde não há `fundo_id`, a linha não é criada e a pendência é devolvida.

### 5.3 Classificação original e inferidos

A compilação não muda `status_classificacao` nem `origem_classificacao` de `lancamentos`, não confirma rubricas sugeridas e não transforma inferidos em fatos. Linhas inferidas aprovadas são contabilizadas e sinalizadas em `pendencias` como `classificacao_inferida_compilada_como_sugerida`.

### 5.4 Exclusões

Ficam de fora e são reportados: `staging_sem_fundo_nao_compilado`, `staging_pendente_excluido`, `staging_rejeitado_excluido`, `lancamento_aprovado_sem_fundo`, `lancamento_sem_aprovacao_de_staging`, `caixa_local_equacao_invalida` e `aplicacao_sem_estrutura_valida`.

### 5.5 Competência canônica

Todas as consultas usam `fontes_importacao.competencia_id` (via `staging_lancamentos.fonte_id` e `processamento_documentos.competencia_id`). `importacoes.iniciada_em` não é usado.

---

## 6. Dois caminhos de staging

A compilação não distingue a origem: exige apenas staging aprovado com a mesma `chave_natural`. Testes cobriram:

- caminho Python (E6.6.4.3): `classificacao_origem` e `dados_origem` preenchidos;
- caminho `fn_importar_extrato_web` (navegador): sem esses campos.

Ambos geraram lançamentos e foram compilados **sem duplicidade**.

---

## 7. Idempotência, versionamento e invalidação

- Recompilar não duplica linhas (todas as escritas são `on conflict do update`).
- `compilacao_competencia.versao` incrementa a cada execução; data, usuário e contagens são registrados.
- `auditoria_log` registra cada compilação com as contagens e pendências.
- `aprovacoes_count` (número de staging aprovado) e `aprovacoes_ate` (timestamp) registram o limite considerado.
- `fn_status_compilacao` devolve `requer_recompilacao: true` quando há mais aprovações do que as consideradas na última compilação (comparação por contagem, robusta a transações com o mesmo `now()`).
- Reprocessamento documental preserva a aprovação (FK `on delete set null` da E6.6.4.3) e a recompilação religa pela chave natural.

---

## 8. Reconciliação

A RPC **não** chama `fn_reconciliar_competencia` e nunca grava `status_conciliacao` ou `status_fonte = 'conciliado'/'fechado'`. No máximo registra `'importado'` para a fonte extrato — e `on conflict do nothing`, para não regredir estados já avançados.

Sequência mantida: **aprovar → compilar → reconciliar → fechar**. O teste 13 confirmou que `fn_reconciliar_competencia` executa normalmente depois da compilação.

---

## 9. Interface

`useConciliacao.js`:
- `compilar()` chama `fn_compilar_competencia` com `p_competencia_id` e só aceita o retorno se ele confirmar a competência;
- monta mensagem com versão, contagens e pendências;
- `carregar()` passa a ler `fn_status_compilacao` junto com as views;
- expõe `compilando`, `compilacao` e `compilar`.

`Conciliacao.jsx`:
- badge `compilada vN`, `nao compilada` ou `novas aprovacoes: recompilar`;
- botão "Compilar competência" **somente para auditor**, com Modal de confirmação;
- mensagem de resultado com registros considerados e pendências;
- botão "Reconciliar competência" desabilitado enquanto compila;
- nenhuma escrita direta do front nas tabelas compiladas — apenas RPC.

---

## 10. Testes

### 10.1 Backend — 14 cenários, 91 testes no total

```
python -m pytest scripts/importador/tests -q
91 passed
```

| # | Cenário | Resultado |
|---|---|---|
| 1 | Compilação inicial | ✅ |
| 2 | Recompilação idempotente | ✅ |
| 3 | Reprocessamento documental | ✅ |
| 4 | Alteração de decisão / novas aprovações | ✅ |
| 5 | Item sem fundo | ✅ |
| 6 | Item inferido (sugerido) | ✅ |
| 7 | Item pendente | ✅ |
| 8 | Item rejeitado | ✅ |
| 9 | Isolamento entre condomínios | ✅ |
| 10 | Usuário sem autorização (42501) | ✅ |
| 11 | Competência inexistente (42501) | ✅ |
| 12 | Dois caminhos de staging sem duplicidade | ✅ |
| 13 | Compilação seguida de reconciliação | ✅ |
| 14 | Estruturas compostas alimentadas | ✅ |

Todos usam `COND E671A A/B`, competência sintética, `auth.users`/`perfis`/`membros` artificiais e transação **sempre revertida**. Após a execução: zero condomínios sintéticos, zero compilações residuais, 778 lançamentos e 4 lançamentos inalterados em Local e DEV, respectivamente.

### 10.2 Frontend

```
npm test -- --run
29 arquivos, 362 testes aprovados
```

Inclui a transformação dos arquivos alterados (`useConciliacao.js`, `Conciliacao.jsx`). Nenhum teste de deploy executado.

### 10.3 Compatibilidade Local × DEV

| Item | Local | DEV |
|---|---|---|
| Migrations | 71 / `20261129000800` | 71 / `20261129000800` |
| `fn_compilar_competencia` / `fn_status_compilacao` | presentes, owner `app_owner`, `SECURITY DEFINER` | idem |
| `compilacao_competencia` | RLS + FORCE RLS | idem |
| `aprovacoes_count` | presente | presente |
| Dados | 778 lançamentos históricos | 4 lançamentos históricos |

Estrutura idêntica; a diferença é apenas volume histórico.

---

## 11. Integridade, PROD e outubro

- **Multitenant:** `condominio_id` sempre da competência; `fn_e_membro` validado antes de qualquer escrita; teste com dois condomínios confirmou zero vazamento.
- **PROD:** nenhuma conexão ou alteração.
- **Outubro/2026:** nenhum documento real processado, nenhum staging criado, nenhum lançamento, aprovação ou compilação real. Nada foi antecipado ao teste do usuário na interface.
- **Git:** HEAD `3e3b5fe`; sem commit, push, merge ou deploy.

---

## 12. Pendências e ressalvas

1. **Dados estruturados ainda não produzidos pela Edge Function.** A extração atual de PDFs (balancete, despesas locais, BTG) é heurística (`dados = {texto, valores}`) e não emite as chaves canônicas descritas na migration. Consequentemente, `balancete_composicao`, `caixa_local_competencia` e `aplicacao_financeira_competencia` ficarão vazias até que o processamento gere esse JSONB estruturado. Os testes injetam dados sintéticos estruturados e provam que o caminho funciona. **Nenhum deploy foi feito nesta etapa.**
2. **`v_saldos_fundos_competencia` e `v_serie_historica`** dependem das linhas de série compiladas; linhas 'conta' derivadas de lançamentos aparecem no resultado bruto/líquido, mas a view de saldos por fundo é alimentada pelas linhas cuja fonte é balancete — sujeita ao item 1.
3. **Interface sem deploy.** As alterações estão no working tree; o usuário precisará rodar o app normalmente (`iniciar-dev.bat`) para vê-las. Nenhum deploy de Edge Function foi autorizado ou executado.
4. **pgTAP local** segue com as falhas pré-existentes por volume acumulado; as validações desta etapa foram feitas com pytest em dados sintéticos.
5. **Novo ticket de grants:** `compilacao_competencia` não tem grants a `authenticated`/`anon`, portanto não entra na lista de drift; se no futuro um grant for acrescentado, a lista permitida deverá ser atualizada na mesma migration.

---

## 13. Critérios de aceite

| Critério | Status |
|---|---|
| RPC implementada e protegida | ✅ |
| Compilação idempotente | ✅ |
| Dois caminhos de staging tratados | ✅ |
| Atualização dos indicadores validada | ✅ (resultado bruto/líquido e estruturas com dados estruturados) |
| Recompilação segura | ✅ |
| Necessidade de recompilação identificável | ✅ `fn_status_compilacao` + badge |
| Interface integrada à RPC | ✅ |
| Testes sintéticos aprovados | ✅ 91 backend + 362 front |
| Local e DEV estruturalmente compatíveis | ✅ 71/71 |
| PROD e outubro/2026 preservados | ✅ |

---

## 14. Encerramento

**IMPLEMENTAÇÃO CONCLUÍDA COM RESSALVAS.** A compilação está implementada, protegida, idempotente, versionada, auditável e integrada à interface. A ressalva material é que a extração automática de PDFs ainda precisa emitir o JSONB estruturado para que composição, caixa local e aplicações sejam preenchidas fora dos testes — o que exigiria alteração e deploy da Edge Function, não autorizados nesta etapa.

**Não iniciar a E6.7.2. Encerrar a execução e aguardar avaliação e autorização do usuário.**
