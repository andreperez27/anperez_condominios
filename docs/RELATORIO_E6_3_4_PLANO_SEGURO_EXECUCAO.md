# E6.3.4 — Consolidação das decisões arquiteturais e plano seguro de execução

**Data:** 27/11/2026 · **Tipo:** auditoria, análise e documentação, somente leitura · **Classificação final:** **CONCLUÍDA**.

## 1. Classificação final

**CONCLUÍDA.** A ressalva da E6.3.3 foi resolvida: o Supabase local voltou a estar disponível e foi consultado novamente em modo somente leitura. A auditoria local e a remota foram atualizadas; as decisões aprovadas foram consolidadas; as seis versões remotas e os dez arquivos sem registro local foram reclassificados; as nove migrations pendentes receberam pré-condições, verificações e critérios de sucesso; os planos de ambiente isolado, testes multitenant e execução futura foram definidos. Nenhuma escrita foi realizada em banco, nenhuma migration foi aplicada, nenhum ambiente de teste foi criado e nenhum commit, push ou deploy foi executado.

## 2. Resumo executivo

- Local reconfirmado: 57 arquivos de migration, 47 versões no histórico, 71 tabelas `public`, 879 colunas, 109 funções, 24 views, 20 triggers, 71 policies, 337 grants de tabela, 7 extensões e 778 lançamentos de teste.
- Remoto reconfirmado: 48 versões no histórico, 66 tabelas `public`, 800 colunas, 34 funções, 23 views, 13 triggers, 67 policies, 573 grants de tabela, 5 extensões e 0 lançamentos.
- Divergências inalteradas: 9 migrations pendentes, 6 versões remotas ausentes do histórico local, 10 arquivos locais sem registro, 5 estruturas locais ausentes no remoto e constraint `serie_historica_bloco` divergente.
- Nenhuma mudança de estado foi detectada em relação aos números e objetos do snapshot da E6.3.3. A única diferença registrada é a disponibilidade do banco local e a criação dos documentos E6.3.3/E6.3.4.
- As decisões aprovadas pelo usuário foram consolidadas: `aplicacao_financeira` como categoria genérica, instituição por atributo canônico, precedência específico → global → padrão seguro, multitenancy equivalente, testes com dois condomínios artificiais e nenhuma migration autorizada nesta etapa.

## 3. Metodologia e evidências

Comandos e acessos utilizados, todos de leitura:

- `psycopg2` com `set_session(readonly=True, autocommit=True)` no banco local (`127.0.0.1:54322`).
- `supabase db query --linked -o json -f <arquivo.sql>` com arquivos SQL temporários fora do repositório, contendo apenas `SELECT` em `information_schema`, `pg_catalog`, `supabase_migrations`, `pg_policies` e tabelas (contagens agregadas).
- Leitura dos 57 arquivos de `supabase/migrations/*.sql` e dos relatórios E6.3.3 e anteriores.
- Leitura de `git status`, `git rev-parse HEAD`, `git log`, `git branch`.
- Resultados gravados apenas em arquivos temporários fora do repositório (`C:\Users\andre\AppData\Local\Temp\opencode\audit_remote\*.json`).

Não foi executado: `db push`, `db reset`, `migration repair`, DDL, DML, carga de dados, teste com escrita, criação/início de container, alteração de `.env` ou credenciais. O Docker já estava aberto e não foi tocado.

## 4. Resultado da nova auditoria local

| Item | Resultado |
|---|---|
| Tabelas `public` | 71 (66 comuns + 5 ausentes no remoto: `config_subtipo_documental`, `contas_origem_identificacao`, `documento_extracao`, `documento_lancamento`, `v_lancamentos_com_documentos`) |
| Colunas `public` | 879 (79 ausentes no remoto) |
| Funções | 109 assinaturas; 102 `SECURITY DEFINER`; 106 com `search_path` configurado; 75 ausentes no remoto |
| Views | 24; `v_lancamentos_com_documentos` ausente no remoto |
| Definições comuns | idênticas por MD5 de `pg_get_viewdef`/`pg_get_functiondef` |
| Triggers | 20; 7 ausentes no remoto |
| Policies | 71; 4 ausentes no remoto |
| RLS/FORCE | habilitado nas tabelas de negócio; as 4 tabelas novas também |
| Constraints | 283; 45 ausentes no remoto; `serie_historica_bloco` divergente |
| Índices | 145; 26 ausentes no remoto |
| Grants de tabela | 337 (34 diferenças ligadas às tabelas novas) |
| Extensões | 7 (inclui `pgtap` e `pg_net`) |
| Storage | `documentos_leitura`/`documentos_escrita` com condomínio no primeiro segmento do caminho e exigência de papel |
| Histórico de migrations | 47 versões para 57 arquivos |
| Dados | 2 condomínios (um fixture), 778 lançamentos, 18 aplicações, 58 fontes, 105 linhas de série, 567 de composição, 18 de caixa local |

Multitenancy local: 17 tabelas com `condominio_id`; todas as views com filtro embutido; policies por `fn_acessa_condominio`/`fn_e_membro`. `config_subtipo_documental` usa `(condominio_id IS NULL) OR fn_acessa_condominio(condominio_id)` para permitir catálogo global.

## 5. Resultado da nova auditoria remota

| Item | Resultado |
|---|---|
| Identidade | `aejuoiwxzzsxmhhizwau`, `ACTIVE_HEALTHY`, Postgres 17.11 |
| Histórico de migrations | 48 versões; nenhuma versão sem arquivo local |
| Tabelas `public` | 66; nenhuma tabela de aplicação existe somente no remoto |
| Colunas `public` | 800; nenhuma coluna de aplicação existe somente no remoto |
| Funções | 34; 34 `SECURITY DEFINER` e 34 com `search_path` |
| Views | 23; `v_documentos_competencia` e `v_saldos_aplicacoes` presentes e idênticas |
| Triggers | 13; policies 67; grants 573; extensões 5 |
| RLS/FORCE | presente em todas as tabelas comuns |
| Constraint divergente | `serie_historica_bloco = ('conta','aplicacao_btg')` |
| Enum `status_fonte_arquivo` | idêntico, com `recebido`/`recusado` |
| RPCs F2 | `fn_listar_tipos_envio`, `fn_consultar_envio_documento`, `fn_registrar_envio_documento` idênticos por hash |
| Storage | policies `documentos_*` idênticas às locais |
| Dados | 1 condomínio, 1 usuário/membro, 16 competências, 7 fundos, 31 rubricas, 55 aliases, 72 unidades, 16 linhas de aplicação BTG; 0 lançamentos, 0 fontes, 0 documentos |
| Grants | 573, majoritariamente `service_role` da plataforma |

## 6. Diferenças em relação à E6.3.3

| Item | E6.3.3 | E6.3.4 | Impacto nas recomendações |
|---|---|---|---|
| Banco local | inacessível (porta 54322 recusada) | disponível e consultado | ressalva resolvida |
| Números local/remoto | snapshot + remoto | idênticos | nenhuma mudança |
| Histórico de migrations | 57/47/48, 9/6/10 | idêntico | nenhuma mudança |
| Estruturas divergentes | 5 + constraint | idêntico | nenhuma mudança |
| Storage/RLS/grants | documentado | idêntico | nenhuma mudança |
| Working tree | 135 entradas | 136 entradas (novos relatórios) | apenas documentação |

Conclusão: as recomendações da E6.3.3 permanecem válidas, agora com auditoria local ao vivo.

## 7. Consolidação das seis versões remotas ausentes do histórico local

| Versão | Arquivo | Conteúdo/objetos | Evidência de equivalência | Histórico local/remoto | Risco de reaplicação | Estratégia recomendada |
|---|---|---|---|---|---|---|
| `20261115010000` | `...enum_status_recebido_recusado.sql` | valores `recebido`/`recusado` | enum idêntico nos dois | ausente/presente | reaplicar é no-op, mas registrar outdated | documento de equivalência |
| `20261115010100` | `...documentos_bucket.sql` | policies `documentos_*` | hash idêntico | ausente/presente | policies são `drop if exists` + create; segura, mas desnecessária | documento de equivalência |
| `20261115010200` | `...fontes_importacao_envio.sql` | colunas `tipo_envio`, `versao` e FKs | colunas presentes em ambos | ausente/presente | `add column if not exists`; segura | documento de equivalência; separar `enviado_por` |
| `20261115010300` | `...rpc_envio_documento.sql` | 3 RPCs de envio | hashes idênticos | ausente/presente | `create or replace`; segura | documento de equivalência |
| `20261115010400` | `...view_documentos_competencia.sql` | view | hash idêntico | ausente/presente | `create or replace`; segura | documento de equivalência |
| `20261117010000` | `...btg_historico_saldo_repetido.sql` | colunas de aplicação + view | colunas e view idênticos | ausente/presente | `alter table`/`create or replace`; segura | documento de equivalência |

**Não executar `migration repair`.** A estratégia é documental: registrar versão ↔ arquivo ↔ objetos ↔ hash, mantendo os históricos atuais até decisão expressa.

## 8. Consolidação dos dez arquivos sem registro local

| Grupo | Versões | Classificação | Destino |
|---|---|---|---|
| Equivalência documental (6) | `20261115010000`, `20261115010100`, `20261115010200`, `20261115010300`, `20261115010400`, `20261117010000` | migrations válidas, DDL, objetos presentes nos dois ambientes | manter fora da sequência pendente; documento de equivalência |
| Sequência pendente (4) | `20261121140000`, `20261121150000`, `20261125000100`, `20261126000200` | migrations válidas, DDL, objetos presentes só no local | aplicar na ordem das nove, com 25000100 antes de 26000200 |
| Investigação adicional | nenhuma | — | — |

Nenhum arquivo é auxiliar; nenhum foi editado, renomeado, movido ou excluído.

## 9. Decisões arquiteturais aprovadas consolidadas

1. `aplicacao_financeira` é a categoria genérica; `aplicacao_btg` é compatibilidade histórica do Quinta da Niágara, não categoria global.
2. `instituicao_financeira` é atributo/relacionamento canônico; o modelo existente já possui a coluna em `contas_origem` no local (pendente no remoto). Não criar tabela nova automaticamente.
3. Precedência de configuração: específica do condomínio → global → comportamento padrão seguro documentado; resolução determinística.
4. Estrutura e segurança multitenant equivalentes nos dois ambientes; dados independentes; local pode começar com um condomínio sem limitar a arquitetura.
5. Testes de isolamento com dois condomínios **artificiais**, em ambiente isolado; nunca com dados reais do Quinta da Niágara como segundo tenant.
6. Nenhuma das nove migrations está autorizada para aplicação nesta etapa; validar primeiro em ambiente de teste isolado; toda escrita remota depende de autorização expressa.

## 10. Matriz das nove migrations e pré-condições

| # | Versão | Pré-condições | Objetos afetados | Verificação anterior | Verificação posterior | Critério de sucesso | Falhas possíveis | Recuperação | Backup | Isolada? |
|---:|---|---|---|---|---|---|---|---|---|---|
| 1 | `20261121140000` | F0 pronto; remoto com 19 linhas em `contas_origem`; backup | enums, 6 colunas, 2 índices, 2 funções/triggers, tabela `contas_origem_identificacao` | `contas_origem` sem colunas novas; sem enums | colunas com backfill; RLS/force na tabela nova; enums presentes | 19 linhas com `nome_padronizado` preenchido | default/CREATE de `app_owner`; coluna já existente | rollback do backup; reexecutar DDL idempotente | sim | não — início da sequência |
| 2 | `20261121150000` | item 1 | 14 RPCs, grants, auditoria | enums/tabela presentes | assinaturas e hashes idênticos ao local; `authenticated` só onde permitido | funções consultáveis e com papel por tenant | grant a papel errado; `owner` inválido | reaplicar `create or replace` e grants | sim | não |
| 3 | `20261123000100` | `documentos`, `lancamentos`, `fn_auditoria_tecnica` | tabela `documento_lancamento`, 3 índices, FKs RESTRICT, policy, 6 RPCs | tabela ausente | tabela/policy/RPCs presentes; FKs RESTRICT; leitura por papel | vínculo N:N criado sem perda de histórico | FK RESTRICT bloqueando exclusões; ordem antes da view | rollback + reaplicar | sim | não |
| 4 | `20261124000100` | item 3 | `config_subtipo_documental`, coluna em `documentos`, validação, policy | tabela ausente | policy com global/tenant; trigger válido | catálogo global e específico aceitos | colisão de códigos; precedência ambígua | rollback; decisão de precedência | sim | não |
| 5 | `20261124000200` | `perfis`, `fontes_importacao` | coluna `enviado_por`, FK, índice | coluna ausente | coluna/FK presentes; default `fn_usuario_atual()` | FK válido com 1 perfil remoto | default sem sessão; FK inválida | rollback + reaplicar | sim | não |
| 6 | `20261124000300` | itens 3/4 | `documento_extracao`, 2 índices, policy, trigger | tabela ausente | RLS/force; policy por papel; append-only | histórico de extração criado | índice único conflitante | rollback + reaplicar | sim | não |
| 7 | `20261124000400` | itens 3, 4, 6 | redefinição de `fn_auditoria_tecnica` + triggers | função versão anterior | hashes idênticos; triggers nas tabelas novas | auditoria cobre 16 tabelas | aplicar antes das tabelas → falha | reaplicar por último | sim | não — último do bloco |
| 8 | `20261125000100` | item 3 | view `v_lancamentos_com_documentos`, grant, `config_grants_permitidos` | view ausente | view presente; leitor zero linhas; drift T42 atualizado | view criada com filtro de tenant | aplicar sem P1 → falha | rollback + reaplicar | sim | não |
| 9 | `20261126000200` | item 8; `lancamento_rubrica`, `contas_origem` | recria view com `classificacao_pendente`/`conta_mapeada` | view sem colunas derivadas | colunas presentes; indicadores distintos | view final idêntica ao local | ordem invertida sobrescreve versão final | reaplicar por último | sim | não |

Sequência obrigatória: `21140000 → 21150000 → 23000100 → 24000100 → 24000200 → 24000300 → 24000400 → 25000100 → 26000200`.

## 11. Plano do ambiente isolado (não executar agora)

1. Criar projeto Supabase descartável separado, com `project_id` explícito e portas próprias, fora do banco de trabalho e do remoto de produção.
2. Registrar snapshot verificável da estrutura de referência (tabelas/colunas/views/funções/policies/grants) e hashes dos 9 arquivos de migration.
3. Aplicar as 9 migrations em ordem no ambiente isolado, apenas em etapa futura autorizada.
4. Verificar integridade estrutural: contagens de objetos e hashes de definição contra o ambiente local.
5. Verificar idempotência: reaplicar uma migration selecionada e confirmar ausência de erro e de duplicidade.
6. Validar RLS/FORCE, policies, funções, views e triggers.
7. Validar Storage e policies `documentos_*`.
8. Executar testes com dois condomínios artificiais.
9. Descartar o ambiente ao final; nunca promover dados dele para produção.

**Critérios de aceite do ambiente isolado:** nenhuma conexão com banco de trabalho ou remoto; migrations aplicadas sem erro; estrutura idêntica à referência; testes de isolamento aprovados; snapshot final registrado.

## 12. Plano de testes multitenant (conceitual, não executado)

Condomínios artificiais A e B; usuário `userA` vinculado somente a A, `userB` somente a B, e opcionalmente `userAB` se compatível com o modelo de papéis.

| # | Cenário | Resultado esperado |
|---:|---|---|
| 1 | `userA` lê dados do próprio condomínio | linhas visíveis |
| 2 | `userA` tenta ler dados de B via tabelas/views | zero linhas |
| 3 | `userA` tenta escrever em B | bloqueio por RLS/policy (`42501` ou 0 linhas afetadas) |
| 4 | `userA` tenta ler `storage.objects` de B | zero objetos |
| 5 | `userA` chama RPCs com `p_condominio_id` de B | erro de permissão |
| 6 | Leitura de config_subtipo global (`condominio_id NULL`) | visível |
| 7 | Leitura de config_subtipo específica de A/B | somente a do próprio tenant |
| 8 | Configuração específica e global com mesmo código | específica prevalece |
| 9 | Consultas indiretas (views/RPCs que agregam outro tenant) | nenhum vazamento |
| 10 | Usuário sem vínculo | zero linhas ou erro de autorização |

Os testes devem usar apenas dados sintéticos e rodar no ambiente isolado.

## 13. Plano de execução futura

| Etapa | Operação | Pré-requisito | Critério de aceite | Autorização |
|---:|---|---|---|---|
| 1 | Auditoria final e aprovação documental | E6.3.4 aceita | relatório aprovado | usuário |
| 2 | Backup verificável de local e remoto | etapa 1 | hashes e contagens registrados | usuário |
| 3 | Reconciliação documental do histórico | etapa 1 | equivalência das 6 versões/10 arquivos assinada | usuário |
| 4 | Preparação do ambiente isolado | etapas 2–3 | ambiente descartável pronto | usuário |
| 5 | Validação das 9 migrations | etapa 4 | estrutura idêntica à referência | usuário |
| 6 | Testes multitenant | etapa 5 | 10 cenários aprovados | usuário |
| 7 | Auditoria estrutural final | etapa 6 | drift zero não justificado | usuário |
| 8 | Preparação de eventual aplicação remota | etapa 7 | plano migration por migration | usuário |
| 9 | Autorização específica de escrita remota | etapa 8 | autorização expressa por escrito | usuário |
| 10 | Aplicação remota e validação | etapa 9 | dados preservados; estrutura/segurança equivalentes | usuário |

Nenhuma etapa foi iniciada nesta entrega.

## 14. Riscos e dependências

| Risco | Dependência | Mitigação |
|---|---|---|
| Histórico divergente | decisão sobre 6 versões/10 arquivos | documento de equivalência; sem `migration repair` |
| Ordem das 9 migrations | P1/auditoria/view | sequência do §10 |
| Constraint `serie_historica_bloco` | decisão semântica | não alterar sem autorização |
| Backfill em `contas_origem` | 19 linhas remotas | migration já prevê backfill e defaults |
| Grants de plataforma | distinção local/remoto | não remover `service_role` |
| Precedência de config_subtipo | validação futura | específico antes de global, deterministicamente |
| Dados locais | decisão de dados | não copiar automaticamente |
| Ambiente isolado | autorização | não criar agora |

## 15. Autorizações ainda necessárias

1. Aprovação do relatório E6.3.4.
2. Aprovação do documento de equivalência de histórico (6 versões, 10 arquivos).
3. Decisão sobre o vocabulário da constraint `serie_historica_bloco`.
4. Confirmação de `instituicao_financeira` como atributo canônico.
5. Definição da precedência determinística de configurações.
6. Autorização para criar ambiente isolado e aplicar as 9 migrations nele.
7. Autorização para executar testes com dois condomínios artificiais.
8. Autorização específica para qualquer escrita no Supabase remoto.

## 16. Declaração de escrita

**Nenhuma escrita foi realizada.** Não houve SQL de escrita, migration, `db push`, `db reset`, `migration repair`, criação de ambiente de teste, carga/cópia de dados, alteração de schema/RLS/policies/grants/Storage, teste que escreva no banco de trabalho ou remoto, sincronização, commit, push, merge, rebase, deploy, alteração de `.env` ou credenciais. O Docker já estava aberto e não foi iniciado, parado ou reiniciado.

**PARE — aguardando avaliação e autorização expressa. Não aplicarei migrations, não criarei ambiente de teste e não iniciarei sincronização sem autorização.**
