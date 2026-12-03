# E6.3.3 — Matriz definitiva de migrations e consolidação das decisões

**Data:** 27/11/2026 · **Tipo:** auditoria e documentação, somente leitura · **Classificação final:** **CONCLUÍDA COM RESSALVAS**.

## 1. Classificação final

**CONCLUÍDA COM RESSALVAS.** As nove migrations pendentes, as seis versões remotas ausentes do histórico local e os dez arquivos sem registro local foram analisados individualmente; a proposta financeira/multitenant foi consolidada com as decisões aprovadas; a matriz de paridade foi atualizada e separada por categoria. A ressalva é que, durante esta etapa, o banco local ficou inacessível (`127.0.0.1:54322` recusou conexão), e iniciar/interromper containers é proibido. Portanto, o estado local abaixo é o **último snapshot verificado nesta sessão**, complementado pela leitura dos arquivos de migration; o remoto foi reconfirmado agora por `SELECT` via CLI. Não houve escrita em nenhum banco.

## 2. Resumo executivo

- Números reconfirmados: 57 arquivos de migration; 47 versões no histórico local (snapshot); 48 no remoto (reconfirmado agora); 9 pendentes no remoto; 6 versões remotas ausentes do histórico local; 10 arquivos locais sem registro; nenhuma versão remota sem arquivo correspondente.
- Objetos locais ausentes no remoto: 4 tabelas de aplicação (config_subtipo_documental, contas_origem_identificacao, documento_extracao, documento_lancamento), 1 view (`v_lancamentos_com_documentos`), 79 colunas, 75 funções, 7 triggers, 4 policies, 26 índices e 45 constraints. Nenhum objeto de aplicação existe somente no remoto.
- Quatro relações locais adicionais (`iceberg_namespaces`, `iceberg_tables`, `pg_all_foreign_keys`, `tap_funky`) são de extensões/ambiente, não da aplicação.
- Remote: 573 grants vs 337 locais; a diferença é majoritariamente `service_role` da plataforma — não é defeito e não deve ser removida.
- Storage: policies `documentos_leitura`/`documentos_escrita` idênticas nos dois ambientes, com o condomínio no primeiro segmento do caminho e exigência de papel.
- A diretriz aprovada (E6.3.2) foi mantida: estrutura equivalente, dados independentes, `aplicacao_financeira` como categoria genérica, instituição como atributo canônico e BTG restrito ao Quinta da Niágara.

## 3. Metodologia e evidências

Foram consultados os quatro relatórios de referência e, em modo somente leitura:

- inventário de `supabase/migrations/*.sql` (57 arquivos);
- histórico remoto por `supabase db query --linked -o json` com `SELECT version FROM supabase_migrations.schema_migrations ORDER BY version` (48 versões);
- histórico local do snapshot capturado anteriormente nesta sessão (47 versões), pois a porta 54322 está fechada agora;
- metadados remotos reconfirmados: 105 tabelas em todos os schemas, 800 colunas `public`, 34 funções, 23 views, 13 triggers, 67 policies, 573 grants, 5 extensões e contagens agregadas de dados;
- comparação de definições por hashes MD5 de `pg_get_viewdef`, `pg_get_functiondef`, `pg_get_triggerdef`, `indexdef` e `pg_get_constraintdef`;
- leitura dos arquivos de migration para objetivo, objetos e dependências.

**Divergência registrada em relação aos relatórios anteriores:** nenhuma mudança de estado detectada no remoto; o ambiente local não pôde ser reconsultado ao vivo, então todas as afirmações locais dependem do snapshot anterior e dos arquivos. Isso fica marcado como **pendente de reverificação** quando o banco local estiver disponível, sem iniciar serviços nesta etapa.

## 4. Matriz individual das nove migrations pendentes

### 4.1 `20261121140000` — contas mapeadas: modelo SQL

- **Finalidade/arquivo:** `20261121140000_contas_mapeadas_modelo.sql`; criar catálogo de contas mapeadas por condomínio.
- **Objetos:** enums `tipo_conta_origem` e `status_identificacao_conta`; `fn_normalizar_identificacao_importacao`; 6 colunas novas em `contas_origem` (`nome_padronizado`, `instituicao_financeira`, `tipo_conta`, `ativo`, `atualizado_em`, `atualizado_por`); índices `ix_contas_origem_ativo`/`ix_contas_origem_nome`; funções/triggers `fn_preencher_nome_padronizado_conta_origem` e `fn_proteger_original_conta_origem`; tabela `contas_origem_identificacao` com RLS/force.
- **Dependências/ordem:** F0 (`contas_origem`, `perfis`); deve ser a **primeira** do bloco.
- **Histórico local/remoto:** ausente do histórico local (snapshot) e do remoto; objetos presentes só no local.
- **Objetos reais:** remoto tem `contas_origem` com 19 linhas, mas sem as colunas novas; não tem a tabela de identificações nem os enums/funções.
- **Multitenancy:** `contas_origem.condominio_id` e `contas_origem_identificacao.condominio_id` NOT NULL; RLS/force na tabela nova; nada é global indevidamente.
- **Efeitos:** RLS novo; 4 policies/ índices/ constraints; trg_auditoria_tecnica virá na migration 24000400; nenhum impacto em Storage.
- **Conflito:** baixo — backfill de `nome_padronizado = descricao_origem` cobre as 19 linhas remotas; `tipo_conta` e `ativo` têm defaults.
- **Repetição/parcial:** `create type` é condicional, `add column if not exists`, `drop trigger if exists`; reexecução segura, mas interrupção entre `grant create ... to app_owner` e o `revoke` pode deixar CREATE temporário.
- **Evidência:** arquivo versionado; 6 colunas locais ausentes no remoto; tabela ausente no remoto.
- **Recomendação:** **aplicar** em teste e depois remoto, após backup e reconciliação de histórico.

### 4.2 `20261121150000` — RPCs de contas mapeadas

- **Finalidade/arquivo:** `20261121150000_contas_mapeadas_rpcs.sql`; administrar contas/identificações com autorização no banco.
- **Objetos:** `fn_exige_admin_mapeamento`, `fn_auditar_mapeamento`, `fn_consultar_contas_mapeadas`, `fn_consultar_identificacoes_pendentes`, `fn_criar_conta_mapeada`, `fn_editar_conta_mapeada`, `fn_renomear_conta_mapeada`, `fn_desativar_conta_mapeada`, `fn_adicionar_identificacao_conta`, `fn_adicionar_apelido_conta`, `fn_desativar_identificacao_conta`, `fn_reativar_identificacao_conta`, `fn_registrar_identificacao_pendente`, `fn_associar_identificacao_pendente`; grants de `app_owner`/`authenticated`; trigger de auditoria.
- **Dependências/ordem:** exige 21140000; segunda do bloco.
- **Histórico:** ausente nos dois históricos; funções presentes só no local (75 funções locais ausentes no remoto incluem estas).
- **Multitenancy:** todas as RPCs recebem `p_condominio_id` e validam papel por condomínio; `SECURITY DEFINER` com `search_path` fixo.
- **Efeitos:** funções, grants e auditoria; nenhuma view/policy/Storage direta.
- **Conflito:** nenhuma assinatura conflitante no remoto; `fn_auditoria_tecnica` será redefinida depois.
- **Repetição/parcial:** `create or replace` é idempotente; grants repetíveis; atenção ao CREATE temporário de `app_owner`.
- **Evidência:** 75 funções ausentes no remoto; hashes das comuns idênticos.
- **Recomendação:** **aplicar** após 21140000.

### 4.3 `20261123000100` — vínculo documento-lançamento (P1)

- **Finalidade/arquivo:** `20261123000100_documento_lancamento.sql`; relação N:N documentada e rastreável.
- **Objetos:** tabela `documento_lancamento`; 3 índices; FKs `ON DELETE RESTRICT`; policy `documento_lancamento_leitura`; RPCs `fn_documentos_do_lancamento`, `fn_lancamentos_do_documento`, `fn_documentos_sem_lancamento`, `fn_vincular_documento`, `fn_confirmar_vinculo`, `fn_rejeitar_vinculo`; trigger de auditoria; colunas em `documentos`/`lancamentos`.
- **Dependências/ordem:** `documentos`, `lancamentos`, `fn_auditoria_tecnica`; terceira do bloco; precede a view por lançamento.
- **Histórico:** **presente no histórico local**, ausente no remoto; objetos locais presentes, remoto ausentes.
- **Multitenancy:** `condominio_id` NOT NULL; policy por papel (auditor/sindico/conselho); FKs RESTRICT protegem histórico.
- **Efeitos:** RLS/policy/trigger/grants/funções; base para a view `v_lancamentos_com_documentos`.
- **Conflito:** remoto tem `documentos` e `lancamentos` vazios; RESTRICT não bloqueia nada agora.
- **Repetição/parcial:** `create table if not exists`, `drop policy if exists`, `create or replace`; reexecução segura.
- **Evidência:** tabela/policies/RPCs ausentes no remoto; 12 colunas locais ausentes.
- **Recomendação:** **aplicar**; preservar RESTRICT.

### 4.4 `20261124000100` — catálogo de subtipos documentais (P2.5b)

- **Finalidade/arquivo:** `20261124000100_p2_5b_subtipo_documental.sql`.
- **Objetos:** `config_subtipo_documental` (8 colunas), coluna `documentos.subtipo_documental`, `fn_validar_subtipo_documental`, trigger, policy `config_subtipo_documental_leitura`, índices global/por condomínio, grants a `app_owner`.
- **Dependências/ordem:** `documentos`; quarta do bloco; `fn_auditoria_tecnica` será estendida na 24000400.
- **Histórico:** presente localmente, ausente no remoto; objeto ausente no remoto.
- **Multitenancy:** linha com `condominio_id NULL` = catálogo global; linha preenchida = específica; policy explícita `(condominio_id IS NULL) OR fn_acessa_condominio(...)`.
- **Efeitos:** RLS/policy/trigger/índices; nenhum Storage direto.
- **Conflito:** índices únicos separados evitam colisão global × tenant; risco de precedência ambígua se ambos existirem — decisão futura, não alteração aqui.
- **Repetição/parcial:** estruturas `if not exists`/`drop policy if exists`; segura.
- **Evidência:** 8 colunas e tabela ausentes no remoto; policy local com OR global.
- **Recomendação:** **aplicar**, com decisão posterior sobre precedência global/específica.

### 4.5 `20261124000200` — autoria do envio (P2.5b)

- **Finalidade/arquivo:** `20261124000200_p2_5b_enviado_por.sql`.
- **Objetos:** coluna `fontes_importacao.enviado_por` + FK para `perfis` + índice `ix_fontes_enviado_por`; default `fn_usuario_atual()`.
- **Dependências/ordem:** `fontes_importacao`, `perfis`; quinta do bloco.
- **Histórico:** presente localmente, ausente no remoto; coluna e FK **confirmadamente ausentes** no remoto.
- **Multitenancy:** FK para perfil do próprio ambiente; `fontes_importacao.condominio_id` já isola.
- **Efeitos:** constraint e índice novos; nenhuma policy/Storage.
- **Conflito:** remoto tem 1 perfil e 0 fontes; sem conflito de dados.
- **Repetição/parcial:** `add column if not exists` e `drop constraint if exists`; segura.
- **Evidência:** comparação de colunas mostra `enviado_por` só no local.
- **Recomendação:** **aplicar**.

### 4.6 `20261124000300` — histórico de extração documental (P2.5b)

- **Finalidade/arquivo:** `20261124000300_p2_5b_documento_extracao.sql`.
- **Objetos:** tabela `documento_extracao` (16 colunas), 2 índices, RLS/force, policy `documento_extracao_leitura`, grants a `app_owner`, coluna em `anexos`.
- **Dependências/ordem:** `anexos`, `documentos`; sexta do bloco.
- **Histórico:** presente localmente, ausente no remoto; objeto ausente no remoto.
- **Multitenancy:** `condominio_id` NOT NULL; leitura restrita a auditor/sindico/conselho; append-only.
- **Efeitos:** RLS/policy/índices/constraints; integra-se ao Storage via `anexos`, sem alterar policies de Storage.
- **Conflito:** remoto não tem objetos nem dados de extração; baixo.
- **Repetição/parcial:** idempotente por `if not exists`/`drop policy if exists`.
- **Evidência:** tabela e 16 colunas só no local.
- **Recomendação:** **aplicar**.

### 4.7 `20261124000400` — auditoria das estruturas P2.5b

- **Finalidade/arquivo:** `20261124000400_p2_5b_auditoria.sql`.
- **Objetos:** reescrita de `fn_auditoria_tecnica()` para incluir as tabelas novas e ligar triggers; nenhum mecanismo novo.
- **Dependências/ordem:** exige 23000100, 24000100 e 24000300; **deve ser aplicada por última dentro do bloco P1/P2.5b**.
- **Histórico:** presente localmente, ausente no remoto; função remota é a versão anterior.
- **Multitenancy:** não altera escopo; apenas amplia trilha de auditoria.
- **Efeitos:** função e triggers; sem mudança de RLS/Storage direta.
- **Conflito:** se aplicada antes das tabelas, falha por dependência; se reaplicada depois, substitui a definição anterior de forma idempotente.
- **Evidência:** trigger `trg_auditoria_tecnica` existe em 7 tabelas locais e 13 no remoto (diferença de 7).
- **Recomendação:** **aplicar por último do bloco**.

### 4.8 `20261125000100` — view por lançamento com documentos

- **Finalidade/arquivo:** `20261125000100_v_lancamentos_com_documentos.sql` (Etapa B).
- **Objetos:** view `v_lancamentos_com_documentos`; owner `app_owner`; `revoke` triplo; `grant select` a `authenticated`; entrada em `config_grants_permitidos`.
- **Dependências/ordem:** exige `documento_lancamento` (23000100); oitava do bloco; antecede 26000200.
- **Histórico:** ausente do histórico local (snapshot) e do remoto; view existe só no local na definição intermediária.
- **Multitenancy:** `fn_acessa_condominio` e `fn_e_membro` dentro da view; leitor recebe zero linhas.
- **Efeitos:** view, grants e lista de grants (drift T42); nenhuma policy/Storage.
- **Conflito:** se aplicada isoladamente sem P1, falha; se preceder 26000200, deixa a versão sem colunas derivadas.
- **Repetição/parcial:** `create or replace` + revoke/grant repetíveis; segura.
- **Evidência:** view ausente no remoto; `config_grants_permitidos` local tem 1 linha a mais.
- **Recomendação:** **aplicar em sequência**, não pular; consolidar com a seguinte.

### 4.9 `20261126000200` — colunas derivadas na view (Etapa C)

- **Finalidade/arquivo:** `20261126000200_v_lancamentos_classificacao_pendente.sql`.
- **Objetos:** recria `v_lancamentos_com_documentos` com `classificacao_pendente` e `conta_mapeada`; mantém owner/revoke/grant.
- **Dependências/ordem:** exige a view anterior, `lancamento_rubrica` e `contas_origem`; **última** da sequência.
- **Histórico:** ausente dos dois históricos; definição final presente só no local.
- **Multitenancy:** mesmos filtros da view anterior; colunas derivadas não criam estado.
- **Efeitos:** view e grants; habilita indicadores de classificação e mapeamento no front.
- **Conflito:** aplicada antes de 25000100 não causa erro, mas pode ser sobrescrita se a ordem for invertida depois.
- **Repetição/parcial:** `create or replace` idempotente.
- **Evidência:** colunas presentes no snapshot local; 16 colunas da view ausentes no remoto.
- **Recomendação:** **aplicar por último**.

### 4.10 Quadro-resumo das recomendações

| Versão | Recomendação | Ordem |
|---|---|---|
| `20261121140000` | aplicar | 1 |
| `20261121150000` | aplicar | 2 |
| `20261123000100` | aplicar | 3 |
| `20261124000100` | aplicar | 4 |
| `20261124000200` | aplicar | 5 |
| `20261124000300` | aplicar | 6 |
| `20261124000400` | aplicar (por último do bloco P1/P2.5b) | 7 |
| `20261125000100` | aplicar em sequência | 8 |
| `20261126000200` | aplicar por último | 9 |

## 5. Investigação das seis versões remotas ausentes do histórico local

| Versão | Arquivo/objeto | Conteúdo × banco | Origem provável | Risco de `migration repair` | Reconciliação segura (não executada) |
|---|---|---|---|---|---|
| `20261115010000` | `...enum_status_recebido_recusado.sql`; valores `recebido`/`recusado` em `status_fonte_arquivo` | enum idêntico nos dois ambientes | aplicada por procedimento direto na preparação F2 | apagar/adicionar registro pode mascarar aplicação real e fazer push pular/reaplicar | documento de equivalência: versão ↔ arquivo ↔ enum ↔ hash |
| `20261115010100` | `...documentos_bucket.sql`; policies `documentos_leitura`/`documentos_escrita` | policies idênticas por hash nos dois | mesma preparação F2 | idem | equivalência documentada; preservar policies |
| `20261115010200` | `...fontes_importacao_envio.sql`; colunas `tipo_envio`, `versao`, FKs | colunas presentes em ambos; `enviado_por` pertence à P2.5b, não a esta | aplicação direta | idem | equivalência; separar claramente `enviado_por` da pendente 24000200 |
| `20261115010300` | `...rpc_envio_documento.sql`; 3 RPCs de envio | hashes idênticos nos dois | aplicação direta | idem | equivalência; manter grants de `authenticated` |
| `20261115010400` | `...view_documentos_competencia.sql` | view idêntica por hash | aplicação direta | idem | equivalência; depende de `v_cobertura_competencias` |
| `20261117010000` | `...btg_historico_saldo_repetido.sql`; colunas de aplicação e `v_saldos_aplicacoes` | colunas e view presentes/iguais em ambos | aplicação direta na fase BTG | idem | equivalência; vincular ao histórico de 16 linhas BTG do remoto |

**Conclusão:** não há arquivo faltante nem objeto divergente para essas seis versões. A divergência é apenas de registro no histórico local. **Nenhum `migration repair` foi executado ou recomendado para execução imediata.**

## 6. Investigação dos dez arquivos sem registro no histórico local

| Versão | Migration válida? | Operações estruturais? | Objetos locais | Objetos remotos | Incorporada? | Destino proposto |
|---|---|---|---|---|---|---|
| `20261115010000` | sim | sim (enum) | sim | sim | não | manter fora da sequência pendente; documentar equivalência |
| `20261115010100` | sim | sim (policies) | sim | sim | não | documentar equivalência |
| `20261115010200` | sim | sim (colunas/FKs) | sim | sim | não | documentar equivalência |
| `20261115010300` | sim | sim (RPCs) | sim | sim | não | documentar equivalência |
| `20261115010400` | sim | sim (view) | sim | sim | não | documentar equivalência |
| `20261117010000` | sim | sim (colunas/view) | sim | sim | não | documentar equivalência |
| `20261121140000` | sim | sim (modelo) | sim | não | não | aplicar no remoto (posição 1) |
| `20261121150000` | sim | sim (RPCs) | sim | não | não | aplicar no remoto (posição 2) |
| `20261125000100` | sim | sim (view) | sim (definição intermediária) | não | substituída pela 26000200, mas necessária na ordem | aplicar antes de 26000200 |
| `20261126000200` | sim | sim (view final) | sim | não | não | aplicar por último |

Nenhum dos dez é arquivo auxiliar; todos são migrations válidas com DDL. Nenhum foi renomeado, movido, excluído ou editado nesta etapa.

## 7. Proposta de compatibilidade financeira e multitenant

- **Categoria genérica:** `aplicacao_financeira` é a categoria canônica (enum `natureza_fundo`, enum `tipo_conta_origem`, fundo APL nos dois ambientes).
- **Instituição:** usar o atributo canônico `instituicao_financeira` em `contas_origem`/cadastro da aplicação; não criar tabela nova automaticamente.
- **Propriedade:** `condominio_id` NOT NULL em `aplicacao_financeira_competencia` e no fundo associado; `aplicacao_id → fundos.id` do mesmo condomínio.
- **Legado:** manter `aplicacao_btg` como rótulo histórico/compatibilidade em `serie_historica_resumo.bloco` e no código do importador; não transformar em regra global; não alterar a constraint nesta etapa.
- **BTG:** restrito ao Quinta da Niágara; as 16 linhas remotas e 18 locais pertencem ao condomínio `1111…`.
- **Configurações:** globais (`condominio_id IS NULL`, somente leitura para `authenticated`) e específicas por condomínio; específica prevalece sobre global; linha global não é apagada por tenant. Registrar explicitamente a precedência na validação futura de `config_subtipo_documental`, hoje ambígua quando ambos os registros existem.
- **Isolamento:** RLS/force em tabelas com `condominio_id`; views com filtro embutido; RPCs com validação de papel por condomínio; Storage com condomínio no caminho e papel.

## 8. Matriz atualizada de paridade local × remoto

| Categoria | Elementos | Situação | Ação futura |
|---|---|---|---|
| **1. Estrutural a resolver** | 4 tabelas, 1 view, 79 colunas, 75 funções, 7 triggers, 4 policies, 26 índices, 45 constraints, 9 migrations | presentes só no local | aplicar as 9 migrations em teste e depois remoto, com backup e autorização |
| **2. Ambiental justificável** | grants de `service_role` (270 diferenças), extensões `pg_net`/`pgtap`, 4 relações de extensão (`iceberg_*`, `pg_all_foreign_keys`, `tap_funky`) | divergência de plataforma/desenvolvimento | documentar; não remover grants de plataforma |
| **3. Histórico de migrations** | 9 pendentes, 6 versões remotas sem registro local, 10 arquivos sem registro local, constraint local não versionada | divergência de registro | documento de equivalência; sem `migration repair` sem autorização |
| **4. Dados independentes** | 778 lançamentos locais, 18 aplicações locais vs 16 remotas, 2 condomínios locais vs 1 remoto, fontes/série/caixa/balancete locais | dados diferentes por decisão | não copiar automaticamente; cada ambiente evolui por decisão |
| **5. Pendências de decisão** | constraint `serie_historica_bloco`, precedência de config_subtipo, `instituicao_financeira` canônica, reconciliação de histórico | sem consenso final | decisão humana antes de qualquer migration corretiva |

Storage é equivalente: policies idênticas e escopo por condomínio nos dois ambientes.

## 9. Riscos e dependências

| Risco | Dependência | Mitigação |
|---|---|---|
| Ordem incorreta das 9 migrations | P1 antes da view; auditoria por último | seguir a sequência do §4.10 |
| Histórico divergente | decisão sobre 6 versões/10 arquivos | equivalência documentada; nunca repair automático |
| Constraint com rótulo do primeiro tenant | decisão semântica | não alterar sem autorização |
| Backfill de `contas_origem` | 19 linhas remotas | migration já faz `nome_padronizado = descricao_origem` e defaults |
| Grants de plataforma removidos | distinção local/remoto | classificar como diferença D; preservar |
| Carga automática de dados locais | decisão de dados | excluir do plano |
| Precedência de subtipo global/específica | validação futura | explicitar ordem antes de usar em produção |

## 10. Decisões ainda necessárias

1. Aprovar a reconciliação documental das 6 versões remotas e dos 10 arquivos locais sem registro.
2. Decidir o vocabulário definitivo de `serie_historica_resumo.bloco`.
3. Autorizar a aplicação das 9 migrations (primeiro em banco isolado, depois no remoto).
4. Confirmar `instituicao_financeira` como atributo canônico.
5. Definir precedência explícita entre configuração global e específica.
6. Autorizar o teste de isolamento com dois condomínios artificiais em ambiente isolado.
7. Autorizar qualquer escrita no Supabase remoto.

## 11. Sequência recomendada para a próxima etapa

1. Registrar decisões do usuário sobre os itens 1, 2, 4 e 5 do §10.
2. Produzir documento de equivalência de histórico (sem alterar `schema_migrations`).
3. Preparar migrations corretivas em arquivos novos, **sem aplicá-las ao banco de trabalho**.
4. Aplicar as 9 migrations em banco de testes; validar RLS, funções, views, triggers, policies e grants.
5. Executar teste de isolamento com dois tenants no banco de testes.
6. Fazer backup verificável do remoto e submeter plano migration por migration para autorização.
7. Somente após autorização expressa, aplicar no remoto e validar estrutura/segurança.
8. Atualizar diário e matriz final após cada etapa.

## 12. Declaração de escrita

**Nenhuma escrita foi realizada.** Não houve SQL de escrita, migration, `db push`, `db reset`, `db pull` com gravação, `migration repair`, alteração de dados, criação/alteração/exclusão de objetos SQL, teste que escreva no banco de trabalho, sincronização, commit, push, merge, rebase, deploy, alteração de credenciais ou `.env`. O banco local estava inacessível e **não foi iniciado ou interrompido**; o remoto foi consultado apenas por `SELECT` via CLI.

**Classificação final: CONCLUÍDA COM RESSALVAS.** As ressalvas são a impossibilidade de reconsultar o banco local ao vivo nesta etapa e as decisões humanas pendentes listadas no §10.

**PARE — aguardando avaliação e autorização expressa. Não iniciarei migrations nem sincronização sem autorização.**
