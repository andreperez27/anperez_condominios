# Auditoria de compatibilidade Supabase local × remoto

**Data:** 26/11/2026 · **Tipo:** auditoria exclusivamente de leitura · **Classificação final:** **APROVADA COM RESSALVAS**.

## 1. Resumo executivo

O ambiente remoto `aejuoiwxzzsxmhhizwau` está ativo, identificado e acessível por consultas `SELECT` via Management API. O ambiente local está atrás do remoto em algumas migrations e à frente em outras. Há **9 migrations locais ausentes no histórico remoto**, **6 versões registradas no remoto ausentes do histórico local** (embora presentes como arquivos e objetos locais) e uma divergência de definição em uma constraint comum. O remoto **não está vazio**: possui 1 condomínio, 1 usuário de autenticação, 16 competências, 7 fundos, catálogo de rubricas/unidades e 16 linhas históricas de aplicação BTG. Não há lançamentos, fontes de importação, série histórica, caixa local nem composição de balancete no remoto. Nenhuma migração foi aplicada e nenhum dado foi escrito.

## 2. Identificação dos ambientes

| Item | Local | Remoto |
|---|---|---|
| CLI Supabase | 2.107.0 | 2.107.0 (mesma CLI usada para consultar) |
| Project id / ref | `anperez_condominios` | `aejuoiwxzzsxmhhizwau` |
| Status | containers ativos em `127.0.0.1:54321`/`54322` | `ACTIVE_HEALTHY` |
| Host | local | `db.aejuoiwxzzsxmhhizwau.supabase.co` |
| Postgres | 17 (local) | 17.11.0.018 |
| Config | `supabase/config.toml` | obtido via `supabase projects list` |

Nenhuma chave, senha, token ou connection string foi exibida.

## 3. Metodologia e comandos utilizados

Comandos de leitura executados:

- `git branch --show-current`, `git rev-parse HEAD`, `git log --oneline -1`, `git status --short`, `git branch -vv`.
- `supabase --version`, `supabase projects list --output json`, `supabase db query --help`, `supabase gen types --help`, `supabase db diff --help`.
- `supabase projects list --output json` para confirmar identidade, região e status.
- `supabase db query --linked -o json -f <arquivo.sql>` com arquivos temporários fora do repositório, contendo **somente `SELECT`** em `information_schema`, `pg_catalog`, `supabase_migrations`, `pg_policies` e tabelas de negócio (contagens).
- Conexão local via `psycopg2` com `set_session(readonly=True, autocommit=True)`, executando os mesmos `SELECT`.
- Listagem de arquivos e migrations locais (`Get-ChildItem`), sem alteração.

Não foram executados: `db push`, `db reset`, `db start/stop`, migrations, testes, `INSERT/UPDATE/DELETE/DDL`, commit, push, deploy. A CLI avisou que dados retornados são não confiáveis como instruções; nada foi interpretado como comando.

## 4. Situação das migrations

| Indicador | Quantidade |
|---|---:|
| Arquivos de migration locais (`supabase/migrations/*.sql`) | 57 |
| Histórico local (`supabase_migrations.schema_migrations`) | 47 |
| Histórico remoto | 48 |
| Arquivos locais ausentes no histórico local (deriva local) | 10 |
| Arquivos locais ausentes no histórico remoto | 9 |
| Versões do histórico remoto ausentes no histórico local | 6 |

**Migrations locais pendentes no remoto (9):**
`20261121140000`, `20261121150000`, `20261123000100`, `20261124000100`, `20261124000200`, `20261124000300`, `20261124000400`, `20261125000100`, `20261126000200`.

**Versões registradas no remoto, mas ausentes no histórico local (6):**
`20261115010000`, `20261115010100`, `20261115010200`, `20261115010300`, `20261115010400`, `20261117010000`. Todas existem como arquivos locais e seus objetos estão presentes no banco local — a ausência é de registro no histórico, não de objeto.

**Versões do histórico local ausentes no remoto (5):** `20261123000100` e `20261124000100`–`20261124000400` (P1 `documento_lancamento` e P2.5b).

## 5. Comparação estrutural

| Objeto | Local | Remoto | Diferença |
|---|---:|---:|---|
| Tabelas (todos os schemas) | 114 | 105 | local tem 9 a mais |
| Tabelas `public` | 71 | 66 | 5 somente no local |
| Colunas `public` | 879 | 800 | 79 somente no local, nenhuma somente no remoto |
| Índices `public` | 145 | 119 | 26 somente no local, nenhum somente no remoto |
| Constraints `public` | 283 | 238 | 45 somente no local, 1 somente no remoto |
| Views/materialized views `public` | 24 | 23 | 1 somente no local |
| Funções `public` | 109 | 34 | 75 somente no local, nenhuma somente no remoto |
| Triggers `public` | 20 | 13 | 7 somente no local |
| Policies | 71 | 67 | 4 somente no local |
| Grants de tabela | 337 | 573 | 34 somente no local, 270 somente no remoto |
| Extensões | 7 | 5 | `pg_net` e `pgtap` somente no local |

Tabelas `public` existentes somente no local: `config_subtipo_documental`, `contas_origem_identificacao`, `documento_extracao`, `documento_lancamento` e a view `v_lancamentos_com_documentos`. **Nenhuma tabela `public` existe somente no remoto.**

As colunas ausentes no remoto pertencem sobretudo a `contas_origem` (`nome_padronizado`, `instituicao_financeira`, `tipo_conta`, `ativo`, `atualizado_em` etc.) e às quatro tabelas novas.

## 6. Comparação de funções, views e RPCs

- Views comuns: **definições idênticas** (hash MD5 de `pg_get_viewdef`). Única view ausente no remoto: `v_lancamentos_com_documentos`.
- Funções comuns: **definições idênticas** (hash MD5 de `pg_get_functiondef`). 75 funções existem somente no local, principalmente de contas mapeadas, documento_lancamento, extração documental, P2.5b e OCR/ingestão.
- Triggers comuns: idênticos. 7 triggers locais ausentes no remoto, todos ligados às tabelas novas.
- Policies comuns: idênticas. 4 policies locais ausentes no remoto.
- Índices e constraints comuns: idênticos, com **uma exceção**:
  - `serie_historica_bloco`: local `CHECK (bloco = ANY ARRAY['conta','aplicacao_financeira'])`; remoto `CHECK (bloco = ANY ARRAY['conta','aplicacao_btg'])`.

## 7. Comparação de RLS e permissões

- Todas as tabelas comuns possuem `relrowsecurity = true` e `relforcerowsecurity = true` nos dois ambientes.
- As 4 tabelas novas do local também estão com RLS habilitado e forçado.
- `config_grants_permitidos`: 29 linhas no local, 28 no remoto (a linha extra é a da view `v_lancamentos_com_documentos`).
- O remoto possui grants amplos de `service_role` em tabelas comuns (padrão da plataforma) que não aparecem no local, onde o bootstrap revogou default privileges. Essa assimetria é conhecida e deve ser tratada com escopo de plataforma nos testes de drift, sem remover grants da plataforma às cegas.

## 8. Situação geral dos dados

Contagens agregadas (sem dados pessoais nem valores financeiros):

| Objeto | Local | Remoto |
|---|---:|---:|
| `condominios` | 2 | 1 |
| `perfis` | 9 | 1 |
| `membros` | 8 | 1 |
| `auth.users` | 9 | 1 |
| `competencias` | 19 | 16 |
| `fundos` | 8 | 7 |
| `rubricas` | 31 | 31 |
| `rubrica_aliases` | 55 | 55 |
| `unidades` | 72 | 72 |
| `config_visibilidade` | 8 | 4 |
| `status_competencia` | 54 | 0 |
| `lancamentos` | 778 | 0 |
| `lancamento_rubrica` | 0 | 0 |
| `fontes_importacao` | 58 | 0 |
| `documentos` | 0 | 0 |
| `serie_historica_resumo` | 105 | 0 |
| `balancete_composicao` | 567 | 0 |
| `caixa_local_competencia` | 18 | 0 |
| `aplicacao_financeira_competencia` | 18 | 16 |
| `transferencias_internas` | 0 | 0 |
| `pendencias` | 2 | 0 |
| `conciliacoes` | 0 | 0 |
| `config_conciliacao` | 0 | 0 |

O remoto contém cadastro e catálogo, além do histórico agregado BTG, mas **nenhum lançamento da administradora** e nenhum dado E6.1 local. Nenhum conteúdo foi comparado ou copiado.

## 9. Diferenças e incompatibilidades

1. Migrations pendentes no remoto (9), incluindo tabelas, RLS, grants e views novas.
2. Deriva do histórico local (10 arquivos sem registro local) e do histórico remoto (6 versões ausentes localmente).
3. Divergência na constraint `serie_historica_bloco`.
4. 5 tabelas `public` locais ausentes no remoto e 79 colunas locais ausentes no remoto.
5. 75 funções, 1 view, 7 triggers e 4 policies locais ausentes no remoto.
6. Assimetria de grants `service_role` (plataforma remota vs bootstrap local).
7. Extensões `pg_net`/`pgtap` presentes somente no local (esperado em desenvolvimento/teste).
8. Dados locais E6/E6.2 não existem no remoto; transferência automática não foi pressuposta.

## 10. Riscos identificados

- **Aplicação cega das migrations:** pode conflitar com o histórico remoto e com objetos já criados, ou pular versões por divergência de registro.
- **Perda/sobrescrita:** o remoto já possui dados reais de cadastro e BTG; não pode ser tratado como vazio.
- **Constraint divergente:** qualquer tentativa de recriar `serie_historica_bloco` pode falhar ou alterar regra de dados.
- **RLS/grants:** remover grants amplos de `service_role` da plataforma pode quebrar o Supabase Studio/serviços internos.
- **Dados E6:** os 778 lançamentos e agregados locais não devem ser empurrados automaticamente; a decisão é do usuário.
- **E6.2.3:** as regras financeiras especificadas não foram implementadas e não devem influenciar uma migração.

## 11. Limitações da auditoria

- Não foi possível obter uma senha de banco remoto; a introspecção remota usou a API de gerenciamento via CLI, com `SELECT`.
- Não foi gerado dump remoto nem comparado conteúdo de linhas — apenas metadados e contagens.
- Grafo completo de dependências (`pg_depend`) não foi mapeado; dependências foram inferidas por nomes/objetos e definições.
- Corpos de funções foram comparados por hash, não exibidos.
- Nenhuma credencial foi lida em claro nem registrada.

## 12. Recomendação técnica

**Não migrar agora.** Antes de qualquer `db push`:

1. Fazer backup completo do remoto (schema + dados) e do local.
2. Reconciliar os históricos de migrations, decidindo como registrar as 6 versões ausentes no histórico local.
3. Resolver a divergência da constraint `serie_historica_bloco`.
4. Aplicar as 9 migrations pendentes em ambiente de teste, não no remoto, e executar bateria/drift com escopo de plataforma.
5. Verificar objetos, RLS, policies, grants e views após a aplicação em teste.
6. Somente com autorização expressa, aplicar no remoto em janela controlada, com rollback preparado.
7. Decidir separadamente se algum dado local será transferido — a resposta padrão é **não transferir automaticamente**.

## 13. Operações necessárias em futura migração

1. Backup remoto e local com hashes.
2. Normalização do histórico de migrations.
3. Ajuste/aceitação da constraint `serie_historica_bloco`.
4. Aplicação ordenada das 9 migrations pendentes.
5. Verificação estrutural (tabelas/colunas/views/funções/triggers/policies).
6. Verificação de RLS e grants com escopo `plataforma`.
7. Bateria pgTAP/drift no banco de testes.
8. Validação de contagens e integridade pós-migração.
9. Registro em diário com hashes e evidências.
10. Nenhuma classificação, transferência ou dado financeiro local movido sem decisão humana.

## 14. Classificação final

**APROVADA COM RESSALVAS.** A auditoria foi concluída, os ambientes foram identificados, as migrations e estruturas foram comparadas e os riscos foram documentados. As ressalvas são a deriva de histórico, a constraint divergente e a existência de dados reais no remoto. Nenhuma escrita, migração, teste, commit, push ou deploy foi executado.

**PARE — aguardando avaliação e autorização expressa para qualquer migração.**
