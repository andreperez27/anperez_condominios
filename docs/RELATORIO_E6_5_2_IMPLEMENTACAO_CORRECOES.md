# E6.5.2 — Implementação das quatro correções da E6.5.1 e validação em ambiente isolado

**Data:** 27/11/2026  
**Repositório:** `G:\Anperez_Condominios`, branch `main`, HEAD `3e3b5fe3862e26ede01184bf4c83f1a8e54623c2`  
**Ambiente de validação:** `G:\Anperez_E65_Testes` (`anperez_e65_testes`), portas 55721/55722/55723/55724, volumes e containers próprios  
**Classificação final: APROVADA COM RESSALVAS.**

---

## 1. Resumo executivo

As quatro correções da E6.5.1 foram implementadas em **cinco migrations novas**, aplicadas em ambiente isolado novo, sem alterar as migrations históricas. A reconstrução limpa com o conjunto versionado completo (57 históricas + 5 corretivas) executou sem GRANT manual: as migrations 8 e 9, que falharam na E6.4 com `permission denied for schema public`, passaram após a migration de preparo; a revogação deixou `app_owner` sem `CREATE` permanente.

O banco isolado foi validado com **51 testes: 51 aprovados**, incluindo os **18/18 cenários de regressão multitenant** da E6.4 (a E6.4 teve 17/18) e todos os dez cenários obrigatórios de precedência. A RPC de importação foi versionada com papel validado no banco, sem chamar aprovação automática e preservando códigos não mapeados com pendência.

As ressalvas são: (i) o frontend ainda bloqueia a confirmação quando há conta desconhecida e não expõe etapa explícita de aprovação; (ii) a bateria pgTAP do repositório não pôde ser executada no E6.5 porque depende de `seed.sql`, que não faz parte do ambiente isolado — a tentativa foi registrada e seu efeito collateral revertido por reconstrução limpa; (iii) a VM do Docker Desktop perdeu rota duas vezes por pressão de memória com três stacks Supabase, exigindo reinício autorizado e pausa temporária do E6.4, religado ao final.

---

## 2. Investigação dos arquivos históricos ausentes

| Versão citada | Evidência documental | Resultado da investigação | Conduta adotada |
|---|---|---|---|
| `20261118120000` | Citada no diário e em `docs/RELATORIO_FASE15_38_ETAPA_B0_PREPARACAO.md` como a mudança da constraint `serie_historica_bloco` para `aplicacao_financeira` no banco local | Consulta a arquivos, diários e metadados: **não existe arquivo com essa versão no repositório**. O objeto existe apenas no banco local (constraint com `aplicacao_financeira`), enquanto remoto e E6.4 ficaram com `aplicacao_btg` | Não se inventou o conteúdo histórico. A migration `20261127000100` substitui a constraint por versão compatível, sem UPDATE e sem apagar valores |
| `20261121130000` | Citada em `docs/RELATORIO_AUDITORIA_SUPABASE_E4.md` e na E6.5.1 como origem de `fn_importar_extrato_web` | A função existe somente no banco local de trabalho (owner `app_owner`, `SECURITY DEFINER`); ausente no remoto e no E6.4. O arquivo original **não existe** no repositório | Não se fingiu ser a migration histórica. A migration `20261127000300` é uma reimplementação corrigida, com finalidade e origem explícitas no cabeçalho |

Conclusão: a recuperação literal dos arquivos é impossível por inexistência comprovada; as duas correções foram feitas por migrations novas e rastreáveis, conforme autorizado.

---

## 3. Correções implementadas

### MC-01 — preparo e revogação de `CREATE` para troca de owner

- `20261124000500_app_owner_create_temporario.sql`: `grant create on schema public to app_owner;`. Posicionada antes de `20261125000100` e `20261126000200`, que contêm `alter view ... owner to app_owner`.
- `20261126000300_app_owner_create_revogacao.sql`: `revoke create on schema public from app_owner;` seguido de verificação com `has_schema_privilege`, que lança exceção se o privilégio permanecer.
- Nenhum privilégio foi concedido a `authenticated`, `anon` ou `public`, e nenhuma grant preexistente foi alterada.
- A necessidade da operação foi confirmada: sem o preparo, a reconstrução falhou exatamente na migration 8 (`logs/04_baseline_57.log`). Com as duas migrations presentes, a sequência passou sem intervenção manual (`logs/21_start_ignore_health.log`, `logs/24_start_final_limpo.log`).

### MC-02 — constraint `serie_historica_bloco` compatível

- `20261127000100_serie_historica_bloco_compat.sql`: recria a constraint com `conta`, `aplicacao_financeira` (canônico) e `aplicacao_btg` (legado explícito).
- Sem UPDATE, sem remoção de registros e sem tornar BTG obrigatório para outros condomínios.
- Compatibilidade de consumo verificada por leitura: `front/src/lib/painel.js:96-99` trata qualquer bloco diferente de `conta` como aplicação, portanto aceita os dois vocabulários sem alteração de código.

### MC-03 — precedência determinística no banco

- `20261127000200_config_subtipo_precedencia.sql`: cria `fn_resolver_subtipo_documental(uuid, text)` como `SECURITY DEFINER`, owner `app_owner`, `search_path = public, pg_temp`, com validação de acesso ao condomínio via `fn_acessa_condominio` antes de resolver.
- Ordem: específica do condomínio → global (`condominio_id is null`) → conjunto vazio. A função retorna `SETOF` justamente para que ausência de configuração resulte em conjunto **vazio**, e não em uma linha composta de nulos (defeito encontrado e corrigido durante a validação).
- `fn_validar_subtipo_documental` e a trigger `trg_validar_subtipo_documental` passam a usar a função centralizada. A tabela `config_subtipo_documental` não recebeu novas colunas, grants a `authenticated` ou estrutura redundante.
- Erros encontrados e corrigidos antes da aprovação: `RETURN QUERY` em função de tipo composto (42804) e o registro composto nulo que burlava a trigger; a versão final está no arquivo versionado e foi revalidada do zero.

### MC-04 — `fn_importar_extrato_web` versionada e segura

- `20261127000300_fn_importar_extrato_web.sql`: reimplementação com `SECURITY DEFINER`, owner `app_owner`, `search_path = public, extensions, pg_temp`, validação de papel (`fn_e_membro(p_condominio_id, 'auditor')`) **antes** de qualquer leitura de fonte/competência, e fonte/competência filtradas pelo mesmo `condominio_id` do condomínio autorizado. O front não é fonte de autoridade.
- EXECUTE restrito: `authenticated` e `service_role`; revogado de `public` e `anon`.
- Códigos não mapeados: `LEFT JOIN` em `contas_origem`, linha gravada em `staging_lancamentos` com `fundo_sugerido_id`/`rubrica_sugerida_id` nulos e pendência `classificacao` criada com `staging_referencia` para evitar duplicação na reimportação. O arquivo não é rejeitado.
- Importação **não** chama `fn_aprovar_staging`; o retorno expõe `staging_ids`, `codigos_nao_mapeados` e contagens, deixando a aprovação como operação separada e explicitamente autorizada.
- Foi necessário conceder `USAGE` no schema `extensions` a `app_owner` (o cálculo do hash usa `extensions.digest`); a grant é restrita a um papel sem login e foi documentada na migration. A grant de DML ao owner da `SECURITY DEFINER` é a mínima para staging, pendências e importações.

---

## 4. Arquivos criados

| Migration | SHA256 |
|---|---|
| `supabase/migrations/20261124000500_app_owner_create_temporario.sql` | `c03b6e8b615a91f1099fb8b0a4d36e3d7b93091538714107dfcd5d48fd0eb459` |
| `supabase/migrations/20261126000300_app_owner_create_revogacao.sql` | `beb066b51165463ff35c42cc012cfae12683f2b018e2a2d3e67f3fc639862a0d` |
| `supabase/migrations/20261127000100_serie_historica_bloco_compat.sql` | `a9510b95a1f9ff61955c77b3a147098a3592198f828dc8976c078dacee94db69` |
| `supabase/migrations/20261127000200_config_subtipo_precedencia.sql` | `1a75d906f85fb8db367191a7c7feb5ce6b47c479a7136ee516d34c786ba96097` |
| `supabase/migrations/20261127000300_fn_importar_extrato_web.sql` | `6c666d4a28de7bdc46f09de21ce4db55e1a58b598e8ce0b00566872840c5db0c` |

Outros arquivos de entrega: `docs/RELATORIO_E6_5_2_IMPLEMENTACAO_CORRECOES.md` (este) e atualização de `docs/diario-de-bordo/2026-11-27.md`. Evidências em `G:\Anperez_E65_Testes\logs\` e `G:\Anperez_E65_Testes\snapshots\`.

---

## 5. Dependências e ordem

1. MC-01a (`20261124000500`) — **antes** das migrations 8 e 9 (`20261125000100`, `20261126000200`).
2. MC-01b (`20261126000300`) — **depois** da migration 9, para revogar imediatamente.
3. MC-02 (`20261127000100`) — independente; depende apenas da tabela `serie_historica_resumo` da Fase 0.
4. MC-03 (`20261127000200`) — depende de `config_subtipo_documental` (`20261124000100`) e de `fn_acessa_condominio`.
5. MC-04 (`20261127000300`) — depende de `staging_lancamentos`, `staging_transacoes`, `pendencias`, `importacoes`, `fontes_importacao`, `competencias`, `contas_origem`, `config_documentos_esperados`, `fn_aprovar_staging` e `fn_e_membro`.

A antecipação de MC-01a é intencional e documentada: uma migration posterior não poderia corrigir retroativamente a falha das migrations 8/9 em uma reconstrução limpa.

---

## 6. Resultado dos testes

Bateria em `G:\Anperez_E65_Testes\logs\testes_multitenant.json`, repetida em `testes_multitenant_repeticao.json`: **51/51 aprovados nas duas execuções**.

| Grupo | Casos | Resultado |
|---|---|---|
| A — permissões e owner da view (MC-01) | 19–21 | 3/3 |
| B — constraint (MC-02) | 22–26 | 5/5 |
| C — configurações e precedência (MC-03) | 27–37 | 11/11 |
| D — RPC (MC-04) | 38–51 | 14/14 |
| E — regressão multitenant | 1–18 | **18/18** |

Cobertura MC-04: autorizado, sem vínculo, outro condomínio, manipulação de `condominio_id` (fonte de B enviada como A), código mapeado, código não mapeado (staging + pendência de classificação), arquivo misto, importação sem aprovação, aprovação separada, aprovação indevida por outro condomínio, `search_path`, grants EXECUTE, owner/SECURITY DEFINER e acesso cruzado a staging.

Cobertura MC-03: dez cenários obrigatórios (mesmo código com específica e global; A e B com configurações diferentes; só global; só específica; inexistente; usuário com dois vínculos; usuário sem vínculo; específica inativa com fallback global; ausência válida), mais trigger aceitando e rejeitando subtipo.

---

## 7. Evidências e hashes

- Reconstrução sem correções: `logs/04_baseline_57.log` — falha reproduzida na migration 8 (`permission denied for schema public`).
- Sequência final: `logs/24_start_final_limpo.log`; histórico com 62 versões, de `20261111000100` a `20261127000300`.
- Estrutura final: 71 tabelas, 879 colunas, 60 funções, 24 views, 20 triggers, 65 policies, 283 constraints, 145 índices (`logs/snapshot_final.json`).
- Owner da view `v_lancamentos_com_documentos`: `app_owner`; `has_schema_privilege('app_owner','public','CREATE') = false`.
- Constraint final: `CHECK ((bloco = ANY (ARRAY['conta','aplicacao_btg','aplicacao_financeira'])))`.
- Snapshot final: `snapshots/02_final.sql`, 1.455.968 bytes, SHA256 `935b7bfe4c686a3b454a925ab4d5035f2ffc1d0c4135e49322a30a54c7f56152`.
- Hashes de todas as migrations: `logs/migration_hashes.json`.
- Versões: Supabase CLI 2.107.0, Docker 29.9.3, PostgreSQL 17.6, Python 3.14.3.

---

## 8. Problemas e ressalvas

1. **Frontend não acompanhou a RPC.** `front/src/features/importacao/useImportacaoExtrato.js:129-133` ainda bloqueia `confirmar` quando existe conta desconhecida, e `:196-198` comunica "importação concluída" sem etapa de aprovação. A RPC já preserva a linha e abre pendência, mas o fluxo de UI não a utiliza. Ajuste de UX não foi incluído nesta etapa; recomendação: permitir a importação com pendências e adicionar ação explícita de aprovação em etapa posterior, com autorização própria.
2. **pgTAP não executado com sucesso.** A bateria depende de `supabase/seed.sql` e de fixtures ausentes no E6.5; a execução abortou no meio e deixou um `grant create` temporário sem revoke (`00_preparacao.test.sql:30`). O ambiente foi reconstruído do zero após o incidente; o resultado de pgTAP **não** é apresentado como aprovação. Os testes obrigatórios A–E foram executados diretamente no banco e passaram.
3. **Infraestrutura.** A VM Linux do Docker Desktop perdeu rota (`192.168.65.7:2376: no route to host`) com 7,7 GB de RAM e apenas ~0,7 GB livres, afetando temporariamente os três bancos. Com autorização, o Docker foi reiniciado e o E6.4 pausado (`supabase stop`, backup em volume) durante a validação. O health check do Storage do CLI estourou o tempo limite em algumas reconstruções; a validação final usou `--ignore-health-check` e o container ficou `healthy`. Ao final, o E6.5 foi parado com backup em volume para liberar memória e permitir a restauração completa do E6.4.
4. **Grants de harness.** Para simular `authenticated`, os testes concederam SELECT/DML em tabelas base; todos os grants foram revogados ao final de cada execução. Nenhum grant de produção foi alterado.
5. **`fn_aprovar_staging` não foi alterada.** Linhas sem mapeamento ficam com `fundo_sugerido_id` nulo e, como `lancamentos.fundo_id` é `NOT NULL`, só podem ser aprovadas depois do mapeamento da conta. Comportamento documentado, não alterado.

---

## 9. Comparação com a E6.4

| Item | E6.4 | E6.5.2 |
|---|---|---|
| Migrations aplicadas | 57 (48 + 9, com GRANT manual nas 8/9) | 62 (57 + 5 corretivas), sequência versionada sem GRANT manual |
| Regression multitenant | 17/18 | **18/18** |
| Precedência de subtipo | ambígua (`OR` sem ordem) | determinística no banco, 11/11 casos |
| `serie_historica_bloco` | `('conta','aplicacao_btg')` | `('conta','aplicacao_btg','aplicacao_financeira')` |
| `fn_importar_extrato_web` | ausente do conjunto versionado | versionada, sem aprovação automática, com pendência para código não mapeado |
| Estrutura (tabelas/colunas/views/triggers/constraints/índices) | 71/879/24/20/283/145 | 71/879/24/20/283/145 |

---

## 10. Estado dos ambientes e preservação

- **E6.4 preservado:** diretório `G:\Anperez_E64_Testes` com 82 arquivos e 18 logs; snapshots inalterados — `00_inicial.sql` SHA256 `8F45917A123AC7EFC08E8719CF6127B136FD75FDE7E700719D9010857D7CED54`, `02_final.sql` SHA256 `CF343426582C8A89A804066BCDBACE060B708270BF5893FF0DE2368FC6BF6F55`. Volumes `supabase_db_anperez_e64_testes`, `supabase_storage_anperez_e64_testes` e `supabase_edge_runtime_anperez_e64_testes` preservados. Nenhuma correção foi aplicada nele. Foi pausado temporariamente para liberar memória e **restaurado ao final**: 57 versões no histórico, constraint original `('conta','aplicacao_btg')` e todos os containers `healthy` (inclusive `db` e `storage`).
- **E6.5:** isolado, com containers, volumes e portas próprios; somente ele recebeu as correções. Dados artificialmente criados (condomínios A/B/C, usuários, lançamentos e documentos de teste) estão identificados como artificiais. Ao final da validação foi parado com backup em volume (`supabase stop`, sem `--no-backup`) para devolver a memória ao E6.4; snapshots, hashes, logs e evidências permanecem em disco.
- **Local de trabalho (54322):** 2 condomínios, 19 competências, 778 lançamentos, 133 contas, 58 fontes, 105 série histórica, 567 composição, 18 caixa local, 18 aplicações — inalterado.
- **Remoto `aejuoiwxzzsxmhhizwau`:** 1 condomínio, 16 competências, 16 aplicações, 0 lançamentos, 0 fontes — inalterado. Somente leitura autorizada.
- **Git:** nenhum commit, push, merge, rebase, deploy ou sincronização. HEAD permanece `3e3b5fe`; branch `main` à frente de `origin/main` por 51 commits e atrás por 1. O working tree já continha modificações anteriores (`docs/diario-de-bordo/2026-11-26.md`, `iniciar-local.bat`) que **não** foram tocadas nesta etapa.

---

## 11. Encerramento

**Classificação: APROVADA COM RESSALVAS.** Todas as correções exigidas estão versionadas e reproduzidas no ambiente isolado, com 51/51 testes aprovados e 18/18 na regressão multitenant. As ressalvas são de integração de frontend, limitação da bateria pgTAP no ambiente isolado e indisponibilidade temporária da VM do Docker por memória — nenhuma delas invalida os resultados das correções no banco.

**PARE — aguardando nova avaliação e autorização expressa. Nenhuma migration foi aplicada no Supabase local de trabalho ou remoto e nenhuma sincronização Git foi iniciada.**
