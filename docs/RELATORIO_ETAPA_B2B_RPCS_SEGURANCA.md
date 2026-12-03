# RELATÓRIO — ETAPA B.2B: RPCs, SEGURANÇA, RLS E AUDITORIA

Data: 21/11/2026  
Escopo: somente B.2B. Não foram executadas B.2C, B.2D nem B.2E. Nenhuma alteração no Supabase remoto.

**Classificação: APROVADO COM RESSALVAS.**

---

## 1. Arquivos alterados ou criados

```
?? supabase/migrations/20261121150000_contas_mapeadas_rpcs.sql   (criado)
?? supabase/tests/26_contas_mapeadas.test.sql                   (criado)
 M supabase/tests/05_drift_grants.test.sql
 M supabase/tests/08_cobertura_funcoes.test.sql
 M supabase/tests/13_auditoria_hibrida.test.sql
 M supabase/tests/run_tests.ps1
 M docs/DIARIO_DE_BORDO.md
?? docs/RELATORIO_ETAPA_B2B_RPCS_SEGURANCA.md                   (este relatório)
```

Estado herdado, não alterado: relatórios 15.37/15.38/15.39, B2A, handoff, `RELATORIO_DIAGNOSTICO_DADOS_LOCAIS.md` e `RELATORIO_RESTAURACAO_AMBIENTE_LOCAL.md`. HEAD permanece `1ef06fc`; nenhum commit ou push.

---

## 2. RPCs implementadas

Todas são `SECURITY DEFINER`, com `set search_path = public, pg_temp`, dono `app_owner`, `revoke triplo` e `grant execute` somente a `authenticated`.

| RPC | Parâmetros (resumo) | Retorno | Autorização | Erros principais |
|---|---|---|---|---|
| `fn_consultar_contas_mapeadas` | `condominio_id, filtro, limite, offset` | `jsonb` com `total`/`linhas` | qualquer membro (`fn_acessa_condominio`) | `42501` sem vínculo; `22023` paginação |
| `fn_consultar_identificacoes_pendentes` | `condominio_id, limite, offset` | `jsonb` | auditor ou síndico | `42501`; `22023` |
| `fn_criar_conta_mapeada` | código, descrição, fundo, rubrica, nome, instituição, tipo | `jsonb` com id/código/nome | auditor ou síndico | `23505` código; `22023` fundo/rubrica |
| `fn_editar_conta_mapeada` | conta, fundo, rubrica, instituição, tipo | `jsonb` antes/depois | auditor ou síndico | `42501`; `22023` |
| `fn_renomear_conta_mapeada` | conta, nome padronizado | `jsonb` anterior/novo | auditor ou síndico | `42501`; `22023` |
| `fn_desativar_conta_mapeada` | conta | `jsonb` com qtd. de identificações | auditor ou síndico | `42501`; `22023` |
| `fn_adicionar_identificacao_conta` | conta, identificação, código, descrição, apelido | `jsonb` com id/chave/status | auditor ou síndico | `23505` chave/apelido; `22023` |
| `fn_adicionar_apelido_conta` | conta, apelido, identificação original | `jsonb` anterior/novo | auditor ou síndico | `23505` conflito; `22023` |
| `fn_desativar_identificacao_conta` | identificação | `jsonb` status | auditor ou síndico | `42501`; `22023` |
| `fn_reativar_identificacao_conta` | identificação | `jsonb` status | auditor ou síndico | `23505` conflito de chave/apelido; `22023` |
| `fn_registrar_identificacao_pendente` | código, descrição, identificação, competência, sugestão, confiança | `jsonb` id/duplicata | auditor ou síndico | `22023`; dedup sem duplicar |
| `fn_associar_identificacao_pendente` | identificação pendente, conta | `jsonb` antes/depois | auditor ou síndico | `23505` conflito; `22023` |

Auxiliares internos, **sem EXECUTE para `authenticated`**: `fn_exige_admin_mapeamento`, `fn_auditar_mapeamento`, `fn_normalizar_identificacao_importacao`, `fn_proteger_original_conta_origem`, `fn_preencher_nome_padronizado_conta_origem`.

---

## 3. Segurança, grants e RLS

- RLS `ENABLE` + `FORCE` preservados na tabela `contas_origem_identificacao`; nenhuma policy de escrita direta.
- `revoke all ... from public, anon, authenticated` em todas as funções novas; `grant execute ... to authenticated` apenas nas 12 RPCs.
- `app_owner` recebeu `SELECT, INSERT, UPDATE` em `contas_origem` e `contas_origem_identificacao` — necessário porque as RPCs rodam como esse dono. Nenhum privilégio foi dado a `anon`, `public` ou ao frontend.
- Correção necessária descoberta nos testes: `fn_normalizar_identificacao_importacao` (B.2A) teve EXECUTE revogado de todos; as RPCs falhavam com `permission denied`. Concedido EXECUTE **somente a `app_owner`** nesta migration, sem alterar a B.2A.
- Nenhuma RPC de mapeamento concede acesso a `fn_importar_extrato_web`, `fn_aprovar_staging` ou `lancamentos`. Operações financeiras continuam exigindo auditor.

### `nao_identificado`

O valor do enum `tipo_conta_origem` é **sentinela de "ainda não classificado"**, não uma conta validada. Foi verificado nos testes: registrar uma identificação com `conta_sugerida_id` apontando para conta `nao_identificado` mantém a identificação como `pendente`; somente `fn_associar_identificacao_pendente` (ação humana explícita) muda o status para `ativa`.

---

## 4. Auditoria

- `fn_auditoria_tecnica()` foi estendida (sem nova tabela) com `when 'contas_origem_identificacao'`, cobrindo `conta_origem_id`, `apelido`, `status`, sugestão, frequência e desativação.
- Trigger `trg_auditoria_tecnica` criado na tabela nova; total passou de 12 para 13 triggers, com ajuste correspondente nos testes `13_auditoria_hibrida` e `05_drift_grants`.
- Cada RPC grava em `auditoria_log` com `entidade`, `entidade_id`, `acao` (`criar_mapeamento`, `renomear_mapeamento`, `desativar_identificacao`, `reativar_identificacao`, etc.), `antes`, `depois`, `usuario_id` e `txid` (default).
- Dados originais preservados: `codigo` e `descricao_origem` protegidos por trigger; `lancamentos.historico` e `texto_origem` não são tocados.

---

## 5. Testes executados

- Bateria canônica completa (`run_tests.ps1`): **679 verificações, BUILD OK**.
- Teste novo `26_contas_mapeadas.test.sql`: 20 asserções (contadas 23 linhas `ok` pelo runner), cobrindo auditor, síndico, leitor, sem vínculo, cross-tenant, fundo alheio, código duplicado, normalização da chave, duplicidade de identificação, apelido conflitante, desativação/reativação (inclusive conflitante), `nao_identificado`, associação explícita, desativação de conta, auditoria semântica/técnica, proteção de originais e escrita direta negada.
- Ad-hoc em transação com rollback: exploração manual das mesmas regras, com `ROLLBACK` confirmado (0 registros persistidos).
- `audita_migrations.py`: 52 migrations, 148 objetos, todos com REVOKE explícito — OK.
- `varre_encoding.py`: 219 arquivos, UTF-8 válido — OK.

Ajustes de teste necessários:

- `08_cobertura_funcoes.test.sql`: casos happy/negation para as 12 RPCs; auxiliares internos isentados da "cobertura obrigatória" por não terem EXECUTE público.
- A prova de `pg_stat_user_functions` mostrou-se instável para funções criadas após o reset de estatísticas do runner. As 12 RPCs foram excluídas **apenas dessa prova de contador**, mantendo casos reais de execução e negação na 08 e asserções reais na 26. Nenhum teste de segurança foi removido.

---

## 6. Estado do banco

- **Local (Docker opcional):** migrations `20261121140000` e `20261121150000` aplicadas e validadas; idempotência aprovada pelo runner. Nenhum dado real utilizado.
- **Remoto:** nenhuma migration aplicada, nenhum grant alterado, nenhum dado consultado ou modificado nesta etapa.

---

## 7. Riscos e pendências

| Item | Situação |
|---|---|
| Deploy das migrations B.2A/B.2B no remoto | pendente, exige autorização |
| CI com testes de banco sem Docker local | pendente (B.2E) |
| Prova de `pg_stat` instável no runner | contornada com testes reais na 26; registrar decisão |
| `tipo_conta` (vocabulário proposto) | aceito implicitamente na B.2A, sujeito a revisão final |
| Arquivos untracked alheios | não alterados |

---

## Parecer

**APROVADO COM RESSALVAS.** Banco, RPCs, RLS e auditoria implementados e validados localmente com bateria completa; restam decisões operacionais de deploy e CI, fora do escopo desta subetapa.

Aguardando avaliação antes de iniciar B.2C.
