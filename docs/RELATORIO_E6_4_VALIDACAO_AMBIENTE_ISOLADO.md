# E6.4 — Validação do ambiente isolado, nove migrations e testes multitenant

**Data:** 27/11/2026 · **Classificação final:** **APROVADA COM RESSALVAS**.

## 1. Classificação final

**APROVADA COM RESSALVAS.** O ambiente isolado foi comprovadamente independente, as nove migrations foram aplicadas na ordem correta, a estrutura final corresponde à referência nos objetos de aplicação, 17 dos 18 testes multitenant passaram, o Storage respeitou o isolamento e a integridade referencial foi preservada. As ressalvas são: (i) as migrations 8 e 9 exigiram concessão temporária de `CREATE` no schema `public` para `app_owner`, porque o conjunto versionado não inclui esse preparo antes do `ALTER VIEW ... OWNER TO`; (ii) a precedência específica-sobre-global não está implementada deterministicamente; (iii) o vocabulário aprovado `aplicacao_financeira` não está registrado em migration versionada — o ambiente isolado ficou com o legado `aplicacao_btg`. Nenhuma correção foi aplicada.

## 2. Ambiente utilizado e estratégia de isolamento

| Item | Valor |
|---|---|
| Diretório | `G:\Anperez_E64_Testes` (fora do repositório) |
| Project id | `anperez_e64_testes` |
| Containers | `supabase_*_anperez_e64_testes` |
| Portas | API 55621, DB 55622, shadow 55620, pooler 55629, Studio 55623, Inbucket 55624 |
| Analytics | desabilitado (ambiente Windows) |
| Volumes | `supabase_db_anperez_e64_testes`, `supabase_storage_anperez_e64_testes`, `supabase_edge_runtime_anperez_e64_testes` |
| Credenciais | geradas pela CLI para o projeto isolado; não registradas neste relatório |
| Descarte futuro | `supabase stop --workdir G:\Anperez_E64_Testes --no-backup` e remoção do diretório — **não executado** |

Não foram reutilizados volumes ou diretórios do Supabase de trabalho. Não foi usado `docker compose down`, `docker system prune`, `docker volume prune`, `--all` ou qualquer limpeza global. Antes da criação, as portas 54321–54324/54327 e 55421–55424 estavam em uso pelos projetos existentes; as portas 556xx estavam livres. O Docker já estava aberto e não foi iniciado, parado ou reiniciado.

## 3. Versões das ferramentas

- Supabase CLI: **2.107.0**.
- PostgreSQL do ambiente isolado: **17.6**.
- Extensões iniciais: `pg_net 0.20.3`, `pg_stat_statements 1.11`, `pgcrypto 1.3`, `plpgsql 1.0`, `supabase_vault 0.3.1`, `uuid-ossp 1.1`.
- Execução em Windows; aviso da CLI sobre Analytics foi tratado desabilitando esse serviço apenas no projeto isolado.

## 4. Snapshot inicial e evidência de backup

- Arquivos de migration versionados: **57**; hashes SHA-256 em `G:\Anperez_E64_Testes\logs\migration_hashes.json`.
- Estado inicial: 0 tabelas, 0 colunas, 0 funções, 0 views, histórico vazio.
- Backup: `G:\Anperez_E64_Testes\snapshots\00_inicial.sql` — 264.715 bytes, SHA-256 `8f45917a123ac7efc08e8719cf6127b136fd75fde7e700719d9010857d7ced54`.
- Backup final: `G:\Anperez_E64_Testes\snapshots\02_final.sql` — 1.397.067 bytes, SHA-256 `CF343426582C8A89A804066BCDBACE060B708270BF5893FF0DE2368FC6BF6F55`.

## 5. Situação das seis versões equivalentes

As versões `20261115010000`, `20261115010100`, `20261115010200`, `20261115010300`, `20261115010400` e `20261117010000` foram **realmente aplicadas** no ambiente isolado a partir de seus arquivos versionados, como parte da linha de base de 48 migrations. O log `logs/00_baseline.log` registra cada uma. Não foi usado `migration repair`, não foi simulada aplicação e não foi criada linha artificial no histórico. A equivalência documental da E6.3.4 foi confirmada: enum `status_fonte_arquivo`, policies `documentos_*`, colunas `tipo_envio`/`versao`, RPCs de envio, `v_documentos_competencia` e colunas BTG estão presentes e idênticos.

## 6. Resultado individual das nove migrations

| # | Versão | SHA-256 (início) | Resultado | Evidência/observação |
|---:|---|---|---|---|
| 1 | `20261121140000` | `4af7…` (hash completo no JSON) | aplicada | enums, colunas de `contas_origem`, tabela `contas_origem_identificacao`; log `01_...log` |
| 2 | `20261121150000` | ver JSON | aplicada | RPCs de contas mapeadas; log `02_...log` |
| 3 | `20261123000100` | ver JSON | aplicada | `documento_lancamento`, FKs RESTRICT, RPCs de vínculo; log `03_...log` |
| 4 | `20261124000100` | ver JSON | aplicada | `config_subtipo_documental`, validação e policy; log `04_...log` |
| 5 | `20261124000200` | ver JSON | aplicada | `fontes_importacao.enviado_por` e FK; log `05_...log` |
| 6 | `20261124000300` | ver JSON | aplicada | `documento_extracao`, append-only; log `06_...log` |
| 7 | `20261124000400` | ver JSON | aplicada | `fn_auditoria_tecnica` ampliada; log `07_...log` |
| 8 | `20261125000100` | ver JSON | aplicada **após recuperação** | falhou primeiro com `permission denied for schema public` em `ALTER VIEW ... OWNER TO app_owner`; log `08_...log`; reaplicada após `grant create ... to app_owner` temporário; log `08_..._retry.log`; `revoke` posterior |
| 9 | `20261126000200` | ver JSON | aplicada **após recuperação** | mesmo preparo temporário; colunas `classificacao_pendente` e `conta_mapeada` confirmadas; log `09_...log`; `revoke` posterior |

Todas as versões estão no histórico do ambiente isolado: **57 versões, 57 arquivos, zero duplicatas**. Os arquivos originais não foram editados. A sequência foi exatamente a definida na E6.3.3/E6.3.4.

Durante a execução, duas interrupções do script de verificação ocorreram por limitação do verificador (`to_regclass` não localiza tipos/funções), não por falha das migrations; os logs e o estado final confirmam que as migrations 1 e 2 foram aplicadas com sucesso. Nenhuma migration foi pulada.

## 7. Matriz de validação estrutural

| Objeto | Isolado | Referência local | Situação |
|---|---:|---:|---|
| Histórico de migrations | 57 | 47 | isolado contém a união versionada; local tem deriva de registro |
| Tabelas `public` | 71 | 71 | equivalente |
| Colunas `public` | 879 | 879 | equivalente |
| Funções | 58 | 109 | diferença: 50 helpers `test_*` + `fn_importar_extrato_web` existem só no local, fora do conjunto versionado |
| Views | 24 | 24 | equivalente |
| Triggers | 20 | 20 | equivalente |
| Policies | 71 | 71 | equivalente |
| Constraints | 283 | 283 | quantidade equivalente; conteúdo divergente em `serie_historica_bloco` |
| Índices | 145 | 145 | equivalente |
| Grants | 347 | 337 | diferença de 10 concedidos a papéis de serviço no ambiente isolado |
| Extensões | 6 | 7 | `pgtap` presente só no local |
| Storage policies | `documentos_leitura`, `documentos_escrita` | idênticas | equivalente |
| View `v_lancamentos_com_documentos` | com `classificacao_pendente`/`conta_mapeada` | idêntica | equivalente |
| `contas_origem.instituicao_financeira` | presente | presente | equivalente |
| `natureza_fundo` | `principal`, `fundo`, `aplicacao_financeira` | idêntico | equivalente |

Vocabulário financeiro: `aplicacao_financeira` está presente como categoria genérica na view/enum; a constraint `serie_historica_bloco` do ambiente isolado ficou com o valor legado `('conta','aplicacao_btg')`, enquanto o banco de trabalho usa `('conta','aplicacao_financeira')`. A mudança aprovada **não está versionada**. BTG permanece exclusivo do Quinta da Niágara nos dados reais; no ambiente isolado não foram carregados dados BTG reais.

## 8. Resultado dos testes multitenant

Foram criados três condomínios artificiais (A, B e C), usuários `userA`, `userB`, `userAB` e `userNone`, com perfis e vínculos artificiais. Resultado: **17 aprovados, 1 falha** (`logs/testes_multitenant.json`).

| # | Cenário | Resultado |
|---:|---|---|
| 1 | userA lê dados de A | aprovado |
| 2 | userA não lê dados de B | aprovado |
| 3 | userB lê dados de B | aprovado |
| 4 | userB não lê dados de A | aprovado |
| 5 | userA não insere em B | aprovado |
| 6 | userA não altera/exclui dados de B | aprovado |
| 7 | usuário sem vínculo não acessa dados | aprovado |
| 8 | userAB acessa somente A e B (não C) | aprovado |
| 9 | views respeitam isolamento | aprovado |
| 10 | funções respeitam isolamento | aprovado |
| 11 | Storage impede acesso cruzado | aprovado |
| 12 | caminho de Storage de B não aparece para userA | aprovado |
| 13 | config global visível quando não há específica | aprovado |
| 14 | config específica prevalece sobre global | **falhou** |
| 15 | config específica de B não interfere em A | aprovado |
| 16 | `fn_e_membro` de B como userA retorna falso | aprovado |
| 17 | `fn_acessa_condominio` de B como userA retorna falso | aprovado |
| 18 | usuário sem vínculo: `fn_condominios_do_usuario` vazio | aprovado |

Para os testes de leitura/escrita em tabelas base, foi necessário conceder `SELECT`/DML a `authenticated` no ambiente isolado como parte do harness; os grants foram revogados ao final. Views, funções e Storage foram testados sem essa concessão adicional.

## 9. Resultado dos testes de Storage

Os objetos artificiais foram criados com caminho `{condominio_id}/2026-10/extrato/hash.xls`. `userA` visualizou somente o objeto do condomínio A; `userB`, somente o de B; `userAB`, os dois; nenhum acesso a C. Tentativas de filtro por caminho de B falharam conforme esperado. As policies `documentos_*` usam o primeiro segmento do caminho como `condominio_id` e exigem papel via `fn_papeis_do_usuario`.

## 10. Resultado dos testes de configurações

- Global: `ONLY_GLOBAL` e `OVERRIDE` com `condominio_id NULL` ficaram visíveis para os usuários autenticados.
- Específico: cada condomínio recebeu `OVERRIDE` e `ONLY_SPECIFIC`; `userA` não viu a configuração específica de B.
- Precedência: a validação `fn_validar_subtipo_documental` aceita `(condominio_id IS NULL) OR (condominio_id = documento.condominio_id)` para o mesmo `codigo`, mas **não possui `ORDER BY` ou regra determinística de escolha**. Portanto a decisão aprovada de "específico prevalece sobre global" não está implementada. Isso foi registrado como falha do cenário 14 e não foi corrigido.

## 11. Resultado dos testes de integridade

- Tentativa de excluir um documento com vínculo em `documento_lancamento` foi bloqueada pela FK `ON DELETE RESTRICT`.
- 3 lançamentos artificiais com 3 chaves naturais distintas — nenhuma duplicação.
- Histórico: 57 versões únicas, primeira `20261111000100`, última `20261126000200`.
- Classificação estática de reaplicação: as 9 migrations usam `create or replace`, `create ... if not exists`, `drop ... if exists` ou `on conflict do nothing`, sendo **reaplicáveis** em princípio. Porém, as migrations 8 e 9 alteram o owner da view e dependem de `CREATE` no schema para `app_owner`; sem o preparo temporário, falham. Não foram reaplicadas apenas para testar idempotência.
- Compatibilidade com registros artificiais: nenhum conflito de chave, constraint ou grant.

## 12. Problemas encontrados

1. Migrations 8 e 9 falharam sem `grant create on schema public to app_owner` temporário.
2. Precedência de configuração global/específica não determinística.
3. Constraint `serie_historica_bloco` versionada ainda com `aplicacao_btg`, divergente da decisão aprovada.
4. `fn_importar_extrato_web` existe no banco de trabalho, mas não no conjunto versionado — diferença não investigada nesta etapa.
5. Funções `test_*` do banco de trabalho não pertencem ao conjunto versionado; ausência no ambiente isolado é esperada.

## 13. Diferenças em relação às decisões aprovadas

| Decisão | Situação |
|---|---|
| `aplicacao_financeira` genérico | categoria presente no enum/view, mas não registrada na constraint versionada |
| Instituição por atributo canônico | coluna `instituicao_financeira` presente; nenhuma tabela redundante criada |
| Precedência específica → global → padrão | **não implementada**; validação apenas verifica existência |
| BTG restrito ao Quinta da Niágara | respeitado; nenhum dado BTG real foi copiado para o isolado |
| Multitenancy equivalente | confirmado em tabelas, views, funções, policies e Storage |
| Testes com dois condomínios artificiais | executados com A, B e C artificiais |

## 14. Recomendações de correção (não aplicadas)

1. Criar migration futura que conceda `CREATE` temporário a `app_owner` antes de `ALTER VIEW ... OWNER TO` e revogue ao final, cobrindo as migrations 8 e 9.
2. Versionar a mudança do vocabulário da constraint para `aplicacao_financeira`, com compatibilidade histórica para `aplicacao_btg`.
3. Tornar a resolução de `config_subtipo_documental` determinística: específico primeiro, depois global; se nenhum existir, comportamento padrão documentado.
4. Decidir se `fn_importar_extrato_web` deve entrar no conjunto versionado ou permanecer como extensão local documentada.
5. Não remover grants de `service_role` da plataforma; tratar diferença de grants/extensões como ambiental.

## 15. Estado do ambiente de teste

O ambiente `anperez_e64_testes` permanece **em execução e descartável**, com os três condomínios artificiais e os logs/backup acima. Não foi descartado nesta etapa para permitir auditoria dos resultados. O descarte futuro deve usar apenas `supabase stop --workdir G:\Anperez_E64_Testes --no-backup` e remoção do diretório — com autorização específica.

## 16. Evidências e logs

- `G:\Anperez_E64_Testes\logs\migration_hashes.json`
- `G:\Anperez_E64_Testes\logs\snapshot_inicial.json`
- `G:\Anperez_E64_Testes\logs\00_baseline.log`
- `G:\Anperez_E64_Testes\logs\01_...log` a `09_...log` (inclui `08_...log` com a falha original e `08_..._retry.log`)
- `G:\Anperez_E64_Testes\logs\aplicacao_nove.json`
- `G:\Anperez_E64_Testes\logs\validacao_estrutural.json`
- `G:\Anperez_E64_Testes\logs\tenants_artificiais.json`
- `G:\Anperez_E64_Testes\logs\testes_multitenant.json`
- `G:\Anperez_E64_Testes\logs\integridade.json`
- `G:\Anperez_E64_Testes\snapshots\00_inicial.sql` e `02_final.sql`

## 17. Confirmação de ambientes protegidos

- Supabase local de trabalho: **inalterado** — 2 condomínios, 19 competências, 778 lançamentos, 133 contas de origem, 58 fontes, 105 série histórica, 567 composição, 18 caixa local, 18 aplicações.
- Supabase remoto `aejuoiwxzzsxmhhizwau`: **inalterado** — 1 condomínio, 16 competências, 7 fundos, 16 aplicações BTG, 0 lançamentos, 0 fontes, 0 documentos.
- Git: nenhum commit, push, merge, rebase, reset, clean ou deploy; HEAD permanece `3e3b5fe`.
- Nenhum arquivo de migration, `.env` ou credencial do repositório foi alterado.

**PARE — aguardando avaliação e autorização expressa para qualquer aplicação remota.**
