# E6.3.2 — Consolidação da padronização arquitetural local e remota

**Data:** 27/11/2026 · **Tipo:** análise, especificação e planejamento · **Classificação final:** **APROVADA COM RESSALVAS**.

> Este documento não autoriza implementação, escrita em banco, migration remota, commit ou push. Estado de referência: E6.3 e E6.3.1, reconfirmados nesta sessão sem alterações.

## 1. Resumo executivo

Foi adotada a diretriz permanente de que os ambientes Supabase local e remoto devem ser **estruturalmente equivalentes**, com a mesma arquitetura multitenant, regras de negócio e controles de segurança. Os dados podem ser diferentes e independentes; o BTG é uma particularidade do Residencial Quinta da Niágara e não uma regra global.

A arquitetura de referência proposta toma o **conjunto versionado de migrations do repositório** como fonte estrutural de verdade (é o superset: 57 arquivos, incluindo as nove migrations pendentes no remoto), mantém o **modelo multitenant idêntico nos dois ambientes** (já comprovado: todas as views filtram por condomínio, RLS/force nas tabelas de negócio, Storage com o condomínio no caminho) e trata as diferenças de plataforma — grants de `service_role`, extensões de desenvolvimento — como camada ambiental documentada.

Ainda existem decisões humanas bloqueantes: vocabulário da constraint `serie_historica_bloco`, reconciliação de seis versões de histórico, autorização das nove migrations e definição do papel de `instituicao_financeira`. Nada foi alterado.

## 2. Diretriz arquitetural consolidada

**Diretriz aprovada:** local e remoto compartilham a mesma arquitetura, estrutura de banco, regras de negócio e controles de segurança multitenant. Diferenças inevitáveis da plataforma Supabase são documentadas e justificadas.

Abrangência da equivalência:

- tabelas e colunas;
- constraints e índices;
- funções e RPCs;
- views e materialized views;
- triggers;
- políticas RLS;
- grants específicos da aplicação;
- estrutura de Storage e políticas de acesso;
- extensões necessárias à aplicação;
- histórico e sequência de migrations.

**Separação obrigatória:** estrutura equivalente; dados independentes. Nenhuma cópia automática de dados locais para o remoto. Nenhum condomínio é obrigado a ter os mesmos fundos, contas ou instituições financeiras de outro.

## 3. Arquitetura de referência proposta

| Camada | Referência proposta | Justificativa |
|---|---|---|
| Estrutura versionada | repositório `supabase/migrations` (57 arquivos, ordem cronológica) | único superset com as estruturas B.2A/B.2B, P1, P2.5b, Etapa B e Etapa C |
| Modelo multitenant | regras idênticas já presentes nos dois ambientes | `condominio_id`, `fn_condominios_do_usuario`, `fn_e_membro`, `fn_acessa_condominio`, RLS/force, views filtradas, Storage por caminho |
| Histórico de migrations | sequência versionada do repositório, com reconciliação documentada das 6 versões divergentes | remoto tem 48 versões; local tem 47 registros para 57 arquivos; nenhum `migration repair` foi autorizado |
| Configuração de plataforma | camada ambiental do Supabase, documentada por ambiente | grants de `service_role` e extensões variam entre local e hosted; não devem ser forçados a coincidir cegamente |
| Dados | independentes por ambiente e por condomínio | remoto não tem operação real; local tem carga de teste/outubro; BTG pertence ao condomínio `1111…` |

**Conclusão da escolha:** nem "remoto sempre correto" nem "local sempre correto". O remoto é a referência para o comportamento da plataforma e para o histórico já publicado; o local é a referência para o código versionado mais recente. A arquitetura consolidada é a união controlada dessas duas fontes, com precedência do repositório para estrutura e da plataforma para configuração ambiental.

## 4. Matriz de paridade local e remota

| Objeto | Local | Remoto | Diferença | Classificação |
|---|---:|---:|---|---|
| Tabelas `public` | 71 | 66 | 5 estruturas ausentes no remoto | B |
| Colunas `public` | 879 | 800 | 79 colunas ausentes (B.2A, P2.5b, `enviado_por`) | B |
| Funções `public` | 109 | 34 | 75 funções ausentes no remoto | B |
| Views `public` | 24 | 23 | `v_lancamentos_com_documentos` | B |
| Triggers `public` | 20 | 13 | 7 triggers das tabelas novas | B |
| Policies `public` | 71 | 67 | 4 policies das tabelas novas | B |
| Grants de tabela | 337 | 573 | grants amplos de `service_role` no remoto | D |
| Extensões | 7 | 5 | `pg_net`/`pgtap` só no local | D |
| Migrations (arquivos) | 57 | — | 9 pendentes no remoto | C |
| Histórico de migrations | 47 | 48 | 6 versões remotas ausentes localmente; 10 arquivos sem registro local | C |
| Constraint `serie_historica_bloco` | `aplicacao_financeira` | `aplicacao_btg` | mudança local não versionada | C + E |
| RLS/force em tabelas comuns | sim | sim | nenhuma | equivalente |
| Definições de views/funções comuns | idênticas (hash) | idênticas (hash) | nenhuma | equivalente |
| Storage `documentos_*` | idênticas | idênticas | nenhuma | equivalente |

## 5. Modelo multitenant

| Elemento | Regra | Escopo |
|---|---|---|
| Condomínio | `condominios.id`; `v_meus_condominios` entrega apenas os condomínios do usuário | todas as operações |
| Usuário | `membros(condominio_id, usuario_id, papel)`; `auth.uid()` → `fn_papeis_do_usuario` → `fn_e_membro` | autorização |
| Dados de negócio | `condominio_id` NOT NULL em 17 tabelas locais / 13 remotas | isolamento |
| Views | filtro explícito `fn_acessa_condominio` ou `fn_condominios_do_usuario` dentro da view | leitura |
| Funções | `SECURITY DEFINER`, `search_path` fixo, validação de papel e tenant | escrita/leitura privilegiada |
| Storage | primeira pasta do objeto é o `condominio_id`; policies exigem vínculo e papel | documentos |
| Configurações | globais (`condominio_id IS NULL`) ou específicas por condomínio | catálogo |

Não foi encontrado acesso cruzado entre tenants. O teste formal com dois condomínios artificiais ainda deve ser executado em ambiente isolado (§9).

## 6. Padronização financeira

| Conceito | Padronização proposta | Situação atual |
|---|---|---|
| `aplicacao_financeira` | categoria genérica de aplicação fora da administradora | enum `natureza_fundo`, `tipo_conta_origem` e fundo APL já a usam nos dois ambientes |
| `instituicao_financeira` | atributo que identifica a instituição da aplicação/ conta | coluna existe em `contas_origem` no local; pendente no remoto (Fase B.2A) |
| `condominio_id` | vínculo obrigatório do proprietário da aplicação | presente em `aplicacao_financeira_competencia` e no fundo associado nos dois ambientes |
| `aplicacao_btg` | legado semântico do primeiro condomínio em `serie_historica_resumo.bloco` | remoto mantém o valor na constraint; local trocou para `aplicacao_financeira` sem migration versionada |

**Preservação histórica:** as 16 linhas remotas e 18 locais de `aplicacao_financeira_competencia` devem ser mantidas com seus `condominio_id`, `aplicacao_id`, valores e hashes. O rótulo antigo `aplicacao_btg` deve ser tratado como dado histórico/compatibilidade, não como regra global. Nenhuma alteração de constraint ou reclassificação é autorizada nesta etapa.

**Risco evitado:** transformar BTG, instituição do Quinta da Niágara, em exigência para todos os condomínios. A padronização correta é categoria genérica + instituição + tenant.

## 7. Configurações globais e específicas

| Configuração | Escopo | Precedência | Proteção | Observação |
|---|---|---|---|---|
| `config_subtipo_documental` | global quando `condominio_id IS NULL`; específico quando preenchido | específico deve prevalecer sobre global | policy de leitura `(condominio_id IS NULL) OR fn_acessa_condominio(condominio_id)`; escrita só `app_owner` | índices únicos separados para global e por condomínio; a função validadora aceita global ou do tenant, mas **não define ordem explícita de precedência** quando ambos existem — risco a corrigir em etapa futura |
| `config_documentos_esperados` | sempre por condomínio (`condominio_id NOT NULL`, `UNIQUE (condominio_id, tipo)`) | não há linha global; só substituição por tipo dentro do tenant | policies de leitura/escrita por tenant; `grant select` a `app_owner` | remoto já tem 4 tipos; local pode ter configuração estendida |
| Catálogo técnico (`granularidade_ordem`, enums) | global | — | sem `condominio_id` | equivalente nos dois ambientes |

Regras propostas: (1) configuração global é só leitura para `authenticated`; (2) escrita apenas por `app_owner`/auditor com validação de tenant; (3) linha específica sobrescreve a global no mesmo `codigo`/`tipo`; (4) linha global nunca é apagada por decisão de tenant; (5) validação futura deve ordenar explicitamente específico antes de global.

## 8. Reconciliação das migrations

| Item | Situação atual | Dependências | Origem | Solução proposta | Impacto local | Impacto remoto | Riscos | Critérios de aceite |
|---|---|---|---|---|---|---|---|---|
| 9 migrations pendentes | ausentes no histórico remoto | ordem do E6.3 | trabalho local posterior à ultima publicação | aplicar em teste, depois no remoto com autorização | nenhum (já aplicadas localmente) | cria 5 tabelas, colunas, funções, view | quebra de ordem; grants | objetos criados e contagens preservadas |
| 6 versões remotas ausentes do histórico local | objetos e arquivos presentes nos dois lados | nenhuma | aplicação por procedimento diverso | documento de equivalência; sem `migration repair` | nenhum | nenhum | push pular versões | reconciliação aprovada por escrito |
| 10 arquivos sem registro local | 6 divergência de registro + 4 pendências remotas | B.2A/B.2B/Etapa B/C | histórico local incompleto | mesmo documento de equivalência | nenhum | aplicação das 4 pendentes | duplicidade | histórico e arquivos mapeados |
| Constraint divergente | local genérico, remoto legado | decisão semântica | mudança local não versionada | decidir vocabulário; migration futura se necessário | mudança versionada futura | mudança controlada futura | regra global do primeiro tenant | decisão registrada antes de migrar |
| 5 estruturas ausentes | tabelas/view locais sem remoto | P1/P2.5b/Etapa B | migrations pendentes | aplicar junto das 9 | nenhum | novas tabelas/policies/triggers | RLS/grants | policies e RLS idênticos ao local |
| Colunas B.2A/P2.5b | 79 colunas locais ausentes no remoto | B.2A, P2.5b | migrations pendentes | aplicar `21140000`, `21150000`, `24000200` | `contas_origem` já tem backfill | 19 linhas recebem colunas com defaults | backfill e FKs | contagens e valores preservados |

**Ordem das 9 migrations:** `21140000 → 21150000 → 23000100 → 24000100 → 24000200 → 24000300 → 24000400 → 25000100 → 26000200`.

## 9. Segurança e isolamento

Critérios obrigatórios para os dois ambientes:

1. Toda tabela com `condominio_id` deve ter RLS `enable` + `force` e policy com `fn_acessa_condominio` ou `fn_e_membro`.
2. Toda view deve filtrar tenant dentro da definição (owner com BYPASSRLS).
3. Toda RPC `SECURITY DEFINER` deve ter `search_path` fixo, validar papel **por condomínio** e não confiar em parâmetro do front para identidade.
4. Storage deve usar o condomínio como primeiro segmento do caminho e exigir vínculo/papel.
5. Grantes de `anon`/`public` devem ser revogados; `authenticated` recebe apenas o necessário.
6. Configurações globais são somente leitura para `authenticated`.

**Teste formal a especificar (não executar agora):** em banco isolado com dois condomínios artificiais A e B e dois usuários, um por condomínio: (i) inserir uma linha de negócio em A e outra em B; (ii) como usuário A, consultar views, chamar RPCs e tentar ler `storage.objects` de B; (iii) confirmar zero linhas ou erro `42501`; (iv) repetir invertendo A/B; (v) confirmar que tentativas de escrita em B falham. O teste deve rodar somente no banco de testes, nunca no banco de trabalho ou no remoto de produção.

## 10. Plano de implementação por etapas

| Fase | Objetivo | Operações | Restrições | Critérios de aceite |
|---|---|---|---|---|
| A — Consolidação arquitetural | aprovar modelo comum e vocabulário | decidir constraint, histórico e `instituicao_financeira` | nenhuma escrita | decisões registradas no diário |
| B — Padronização do local | preparar correções sem tocar no banco de trabalho | escrever migrations corretivas e aplicar em banco isolado | banco de trabalho intacto | estrutura e segurança validadas no isolado |
| C — Validação de paridade | comparar local vs arquitetura aprovada | checar migrations, RLS, funções, views, grants | somente leitura | zero divergências não documentadas |
| D — Preparação do remoto | backup e plano por migration | backup verificável, ordem, autorizações específicas | sem push | backup com hash e plano aprovado |
| E — Migração remota | aplicar estrutura | migration por migration, com validação entre etapas | autorização expressa; sem carga de dados | estrutura e seguridad preservadas |
| F — Governança contínua | impedir novas divergências | fluxo obrigatório de mudanças | — | toda mudança versionada e testada antes de publicar |

## 11. Governança de futuras migrations

Fluxo obrigatório:

1. desenvolver respeitando a arquitetura multitenant;
2. criar migration versionada;
3. testar em ambiente isolado;
4. validar RLS e isolamento com dois tenants;
5. revisar compatibilidade local/remoto e drift;
6. solicitar aprovação para commit;
7. solicitar autorização específica para publicação remota.

Nenhuma funcionalidade será considerada concluída se funcionar apenas para o Quinta da Niágara e comprometer outros tenants. Nenhuma alteração será aplicada diretamente em banco sem migration correspondente — foi exatamente isso que gerou a divergência da constraint.

## 12. Riscos e dependências

| Risco | Dependência | Mitigação |
|---|---|---|
| Constraint com rótulo do primeiro tenant | decisão semântica | aprovar vocabulário antes de qualquer migration corretiva |
| Histórico divergente | decisão de reconciliação | documento de equivalência; nunca `migration repair` sem autorização |
| Grants de plataforma removidos por engano | distinção local/remoto | classificar como diferença D e preservar |
| Carga automática de dados locais | decisão de dados | excluir do plano; estrutura ≠ dados |
| `config_subtipo_documental` com precedência ambígua | implementação futura | definir ordem específico → global na validação |
| Teste de isolamento não executado | ambiente de testes | especificar e executar na Fase B/C, nunca em produção |

## 13. Decisões pendentes

1. Vocabulário oficial de `serie_historica_resumo.bloco`: `aplicacao_financeira` ou `aplicacao_btg`.
2. Reconciliação formal das 6 versões remotas ausentes do histórico local e dos 10 arquivos sem registro.
3. Autorização para aplicar as 9 migrations pendentes (teste primeiro, remoto depois).
4. Definição de `instituicao_financeira` como atributo canônico das aplicações.
5. Precedência explícita entre subtipo global e específico.
6. Autorização para o teste de isolamento com dois tenants artificiais.
7. Autorização para qualquer escrita no Supabase remoto.

## 14. Critérios de aceite

- Modelo estrutural comum aprovado e registrado.
- Matriz de paridade sem diferenças não classificadas.
- Histórico de migrations reconciliado por documento, sem registros artificiais.
- Constraint com vocabulário decidido antes de qualquer aplicação.
- Cinco estruturas, colunas B.2A/P2.5b e RPCs presentes nos dois ambientes.
- RLS/force, policies, views e Storage equivalentes.
- Grants de plataforma preservados.
- Dados locais não copiados automaticamente.
- Teste de isolamento com dois tenants aprovado em ambiente isolado.

## 15. Classificação final

**APROVADA COM RESSALVAS.** A diretriz arquitetural, a referência proposta, a matriz de paridade, o modelo multitenant, a padronização financeira, as configurações, a reconciliação de migrations, a segurança e o plano por fases foram consolidados. As ressalvas são as decisões humanas pendentes e a ausência de implementação — que não foi autorizada. **Nenhum banco foi alterado; nenhuma migration foi aplicada; nenhum commit, push, merge, rebase ou deploy foi realizado.**

**PARE — aguardando avaliação e autorização expressa para a próxima etapa.**
