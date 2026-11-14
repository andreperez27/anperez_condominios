# RELATÓRIO DO GATE A — BACKUP REMOTO E ENSAIO DE RESTAURAÇÃO

**Projeto:** ANPEREZ Condomínios · **Fase:** 1.2 (saneamento pré-DB-Push)
**Data/hora da execução:** 14/11/2026, 14:17:44 → 14:32 (-03:00)
**Pasta dos artefatos:** `G:\Anperez_Backups\gate_a_20261114_141744\`
**Ambiente de ensaio:** container descartável `anperez_restore_gatea_20261114_142041`
(imagem `public.ecr.aws/supabase/postgres:17.11.0.018`, rede `none`, volume próprio,
sem porta exposta) — **isolado do stack local do projeto e do Supabase hospedado**.

> **Nenhuma escrita no Supabase hospedado.** Nenhum `db push`, nenhum
> `migration repair`, nenhuma migration remota, nenhum bootstrap remoto, nenhuma
> alteração de usuário/papel/configuração, nenhum commit ou push no Git.

---

## 1. Resumo executivo

O backup do **schema do projeto** (`public`), do **histórico de migrations** e do
**estado de armazenamento** foi exportado do ambiente hospedado, conferido por
**SHA-256** e **restaurado com sucesso** em um banco descartável, onde estrutura,
funções, views, policies, RLS, ownerships, ACLs e dados foram **reconferidos contra a
origem**.

**Resultado da restauração (o que importa):**

| Verificação | Resultado |
|---|---|
| Estrutura restaurada sem erro | ✅ `exit_code_schema = 0`, `exit_code_data = 0`, **0 erros** |
| Objetos | tabelas **36=36**, views **14=14**, funções **27=27**, enums **26=26**, policies **53=53**, índices **45=45**, constraints **171=171** |
| RLS / FORCE | **35=35** / **36=36** (a tabela sem `enable` é `pendencias` — o defeito D-1, fiel à origem) |
| Owners | `ALTER TABLE OWNER TO` **36=36**, `ALTER FUNCTION OWNER TO` **27=27**, `ALTER VIEW OWNER TO` **14=14** |
| ACLs | `GRANT` **171=171**, `REVOKE` **27=27**, `ALTER DEFAULT PRIVILEGES` **6=6** |
| Corpos das funções | **SHA-256 idêntico** (`6a040034…2d821`) entre origem e restauração |
| Definições das views | **SHA-256 idêntico** (`a2d6f520…303f25`) entre origem e restauração |
| Dados | **16 linhas** de `config_grants_permitidos` — **ids idênticos** e **tuplas (objeto, papel, privilégios) idênticas** |
| Integridade referencial | `perfis` sem usuário correspondente: **0**; lançamentos sem condomínio: **0** |
| Lista de grants × ACL real (T42) | **0 divergências** |

**Classificação do Gate A: `APROVADO COM RESSALVAS`.**

A ressalva é de **cobertura, não de qualidade**: o backup cobre integralmente o
**schema do projeto** (estrutura, dados, funções, views, policies, RLS, triggers,
índices, constraints, enums, defaults e ownerships) e sua restauração foi **comprovada**;
**não** cobre os componentes de **plataforma** (Auth/usuários, arquivos físicos do
Storage, Vault, configurações do projeto, secrets, chaves de API e o schema interno do
Storage). Esses componentes exigem procedimento próprio (PITR/backup nativo do
Supabase, export de Storage, reemissão de chaves) e **não** são substituíveis por este
backup. O backup **não** deve ser classificado como "completo" do ponto de vista da
plataforma.

---

## 2. Estado inicial do repositório

| Item | Valor (medido antes da execução) | Referência esperada | Confere? |
|---|---|---|---|
| Branch | `main` | `main` | ✅ |
| HEAD | `ad2881cd0e0af1b157f9d059298cac356301a209` | idem | ✅ |
| Arquivos modificados | 10 | 10 | ✅ |
| Arquivos não rastreados | 22 | 23 (após o relatório e a entrada do diário) | ✅ |
| Migrations | 31 | 31 | ✅ |

Nenhum arquivo foi descartado, sobrescrito ou reorganizado. Os únicos arquivos
**criados** nesta etapa são este relatório e a entrada do diário. Os dumps foram gravados
**fora do repositório** — decision deliberada: o `.gitignore` **não** bloqueia `*.sql`
de forma geral, e um dump do banco hospedado não pode entrar no histórico do Git.

---

## 3. Identificação do projeto remoto consultado (sem credenciais)

| Item | Valor |
|---|---|
| Project ref | `aejuoiwxzzsxmhhizwau` |
| Nome do projeto | `anperez_condominios` |
| Organização | `wnjpyxzornvrvhoripdc` |
| Host (pooler) | `aws-0-us-east-1.pooler.supabase.com:5432/postgres` |
| Versão do PostgreSQL (hospedado) | **17.11.0.018** |
| Vínculo | `supabase/.temp/linked-project.json` + `project-ref` + `pooler-url` |
| Autenticação | handled pelo CLI (senha no cache do Gerenciador de Credenciais do Windows) — **nenhuma credencial impressa, exportada ou registrada** |

A confirmação de que o dump veio do projeto correto é **material**: o artefato
contém exatamente os objetos do projeto (36 tabelas, 14 views, 27 funções, 53 policies,
bucket `anexos` criado em **12/11/2026 22:17:03**, 16 linhas de lista de grants) e
nenhum objeto de outra aplicação.

---

## 4. Versões das ferramentas

| Ferramenta | Versão |
|---|---|
| Supabase CLI | **2.107.0** (o ambiente sinaliza `v3.1.0` como disponível; **não** foi atualizado, para não alterar o ambiente no meio do Gate) |
| PostgreSQL (hospedado) | 17.11.0.018 |
| `pg_dump` (CLI) | 17.11 (gerou os artefatos) |
| `pg_dump` (ensaio) | 17.11 — **mesma imagem/major do hospedado** |
| Docker Engine | 29.5.3 |
| Imagem do ensaio | `public.ecr.aws/supabase/postgres:17.11.0.018` (a mesma do hospedado) |

---

## 5. Inventário dos artefatos

| # | Arquivo | Conteúdo | Destino |
|---|---|---|---|
| 1 | `01_public_schema.sql` | Estrutura completa do schema `public`: 36 tabelas, 14 views, 27 funções, 26 enums, 53 policies, RLS (enable/force), 45 índices, 171 constraints, owners, ACLs (GRANT/REVOKE), defaults de privilégios, comentários | **RESTAURÁVEL** (validado) |
| 2 | `02_public_data.sql` | Dados do `public`: 16 linhas de `config_grants_permitidos`; as demais 35 tabelas vazias (omitidas pelo `pg_dump`) | **RESTAURÁVEL** (validado) |
| 3 | `03_storage_schema.sql` | Estrutura do schema `storage` da plataforma (tabelas, policies, defaults de privilégios) | **REFERÊNCIA** — não é restaurável isoladamente (owner `supabase_storage_admin`, objetos da plataforma) |
| 4 | `04_storage_data.sql` | Dados do `storage`: a linha do bucket `anexos` (id, `public=false`, 25.624.800 B, mime types, criado em 12/11/2026 22:17:03) | **REFERÊNCIA** (metadado do bucket; **não** os arquivos) |
| 5 | `05_migrations_history.sql` | Estrutura do schema `supabase_migrations` (a tabela `schema_migrations`) | **RESTAURÁVEL** (validado) |
| 6 | `06_roles.sql` | Papéis do projeto: `app_owner` (NOLOGIN BYPASSRLS), `app_importador` (NOLOGIN) + parametrização de `statement_timeout` dos papéis da plataforma | **RESTAURÁVEL** (validado) |
| 7 | `MANIFESTO_SHA256.csv` | Manifesto consolidado (nome, bytes, SHA-256, data/hora) | controle |

**Cobertura do inventário × itens exigidos:** estrutura do `public` ✅ · dados ✅ ·
funções ✅ · views ✅ · policies e RLS ✅ · triggers ✅ (0 no hospedado — registrado) ·
índices e constraints ✅ · enums ✅ · permissões e ownership ✅ · buckets e policies de
Storage ✅ (como referência).

---

## 6. Manifesto SHA-256

| Arquivo | Bytes | SHA-256 |
|---|---|---|
| `01_public_schema.sql` | 182.707 | `A78C987E356A02B2997A00AA53D61332B1F218F48BC43E24FE319A9656B395CA` |
| `02_public_data.sql` | 7.243 | `E228E10E9194E10CD4751A318AF9CF141D3136BBEDB5BF048AE520A7639BB2AD` |
| `03_storage_schema.sql` | 118.422 | `60C70185E77D6800A48E8EBEDB72FEFE0562D9AEF526BA533C7F882761BE5DFD` |
| `04_storage_data.sql` | 2.218 | `AA5FF870EC9E3FB57490D6B3FE7F2E764D173E9BA37DF5CD95D8682EDB0CF525` |
| `05_migrations_history.sql` | 887 | `18B99FBBB3EC9FBB964BB255A56171329ACD99B6977ECE2ADDD89FDF5AA5105B` |
| `06_roles.sql` | 591 | `C79A577A2ABE071A3FB4ED4FCD3AE65F44A17A72B7660B4355F443C81A528AA4` |

**Reverificação:** os 8 checksums foram recalculados **depois** da geração e
**novamente** após o ensaio de restauração — **8/8 conferem com o manifesto, 0 divergências**.
Nenhum arquivo vazio; nenhum truncado (todos terminam com o marcador `\restrict` +
`RESET ALL` do `pg_dump` 17.11); todos legíveis.

Os artefatos `07` e `08` têm o mesmo tamanho (266.001 B) e **SHA-256 diferentes**: a
diferença é **apenas o token aleatório `\restrict`** que o `pg_dump` 17.11 grava em
cada execução. Normalizando esse token, os dois arquivos são **idênticos** (verificado).

---

## 7. Procedimento de exportação

Comandos executados (a partir da raiz do repositório; **sem credenciais** — a conexão é
feita pelo CLI a partir do vínculo já configurado):

```
supabase db dump --linked --schema public                --file <dir>\01_public_schema.sql
supabase db dump --linked --schema public --data-only     --file <dir>\02_public_data.sql
supabase db dump --linked --schema storage                --file <dir>\03_storage_schema.sql
supabase db dump --linked --schema storage --data-only     --file <dir>\04_storage_data.sql
supabase db dump --linked --schema supabase_migrations    --file <dir>\05_migrations_history.sql
supabase db dump --linked --role-only                     --file <dir>\06_roles.sql

# releitura de confirmacao (somente leitura) do historico, data-only:
supabase db dump --linked --schema supabase_migrations --data-only --file <dir>\07_migrations_history_data.sql
supabase db dump --linked --schema supabase_migrations --data-only --file <dir>\08_migrations_history_data_releitura.sql
```

> **Por que a exportação data-only do histórico é indispensável:** o dump
> **estrutural** do schema `supabase_migrations` (`05`, 887 B) contém a definição da
> tabela `schema_migrations` e **nenhum dado** — ele **não** permite saber se o
> histórico está populado. Foi essa diferença entre `05` e `07` que revelou a
> premissa errada do plano.

Todos com **código de saída 0** (§13). Cada exportação foi verificada por **tamanho**,
**leitura**, **contagem de objetos** e **checksum** — não apenas pela criação do arquivo.

---

## 8. Procedimento de restauração (reprodutível)

**Ambiente descartável** (nunca o projeto remoto, nunca o banco local do projeto):

```
docker run -d --name anperez_restore_gatea_20261114_142041 \
  -e POSTGRES_PASSWORD=<senha local descartavel> \
  -e POSTGRES_DB=anperez_restore -e POSTGRES_HOST_AUTH_METHOD=trust \
  --network none -v anperez_restore_gatea_20261114_142041_data:/var/lib/postgresql/data \
  public.ecr.aws/supabase/postgres:17.11.0.018
```

**Preparação (a ser executada ANTES da restauração):**

1. Base nova com **owner `postgres`** (como no hospedado):
   `create database anperez_restore owner postgres;`
2. Papéis do projeto (cluster-wide):
   `create role app_owner nologin bypassrls;` · `create role app_importador nologin;` · `grant app_owner to postgres;`
3. Schema `extensions` + `pgcrypto` e `pgtap` (o dump referencia `extensions.digest`).
4. Schema `auth` + **stub** de `auth.users` — o dump declara a FK
   `public.perfis.id → auth.users.id` e o componente Auth **não é exportável**.
5. ACL do schema `public` reproduzindo o hospedado:
   `grant usage, create on schema public to app_owner;` · `grant usage on schema public to app_importador;`
   (é o que o bootstrap remoto concede — e é o que permite `ALTER … OWNER TO`, que exige
   `CREATE` do novo owner no schema).
6. **Restauração em transação única:**
   `psql -v ON_ERROR_STOP=1 --single-transaction -f 01_public_schema.sql`
   `psql -v ON_ERROR_STOP=1 --single-transaction -f 02_public_data.sql`
   `psql -v ON_ERROR_STOP=1 --single-transaction -f 05_migrations_history.sql`
   `psql -v ON_ERROR_STOP=1 --single-transaction -f 07_migrations_history_data.sql`

> **Duas condições observadas durante o ensaio (documentadas para reprodução):**
> (a) sem `CREATE` na base, o `CREATE SCHEMA IF NOT EXISTS "public"` do dump falha
> ("permission denied for database") — no hospedado a base é do `postgres`, o que
> resolve; (b) sem `CREATE` no schema `public` para o `app_owner`, o
> `ALTER FUNCTION … OWNER TO "app_owner"` falha — exatamente a razão do padrão
> "grant → altera → revoke" (D5) e do `grant create` do bootstrap remoto.
> Ambas são pré-requisitos do procedimento, não defeitos do dump.

---

## 9. Resultado de cada validação

| # | Validação exigida | Resultado | Evidência |
|---|---|---|---|
| 1 | A estrutura pode ser restaurada | ✅ | `exit_code_schema = 0`, 0 erros; 36 tabelas, 14 views, 27 funções, 26 enums, 53 policies, 45 índices, 171 constraints |
| 2 | As tabelas estão presentes | ✅ | 36/36 (`relkind='r'`), owner `postgres` em todas |
| 3 | Os dados foram recuperados | ✅ | 16/16 linhas de `config_grants_permitidos`; 0 nas demais 35 tabelas (igual à origem) |
| 4 | As constraints foram preservadas | ✅ | 171/171 (`pg_constraint`), FKs inclusive `perfis_id_fkey → auth.users` |
| 5 | Os índices foram preservados | ✅ | 45/45 (`pg_index`) |
| 6 | As funções foram recuperadas | ✅ | 27/27; **SHA-256 dos corpos idêntico**; 20 owner `app_owner` + 7 `postgres` |
| 7 | As views foram recuperadas | ✅ | 14/14, todas com `security_barrier=true`; **SHA-256 das definições idêntico** |
| 8 | As policies e o RLS foram preservados | ✅ | 53/53 policies; enable 35/36, force 36/36 (fiel à origem: `pendencias` sem enable) |
| 9 | Os triggers foram recuperados | ✅ | 0 no hospedado → 0 restaurados (fiel); a auditoria local confirmou que a Fase 1.2 **criará** 12 triggers no push (fora deste Gate) |
| 10 | As permissões e ownerships podem ser reconstruídos | ✅ | `ALTER TABLE/FUNCTION/VIEW OWNER TO` 36/27/14; `GRANT` 171; `REVOKE` 27; `ALTER DEFAULT PRIVILEGES` 6; ACL de funções: `anon`=0, `PUBLIC`=0, `authenticated`=21, `service_role`=27; ACL de tabelas: `anon`=0 SELECT, `authenticated`=2 SELECT |
| — | Consistência da lista de grants (T42) | ✅ | **0 divergências** entre a ACL real e `config_grants_permitidos` |
| — | Integridade referencial | ✅ | `perfis` sem `auth.users`: 0; lançamentos sem condomínio: 0; papéis inválidos na lista: 0 |
| — | `security_barrier` nas views | ✅ | 14/14 |
| — | Histórico de migrations restaurado | ✅ | `exit 0` para estrutura e dados; **21 versões** na base restaurada (`20261111000100`…`20261112001900`), idênticas à origem |

---

## 10. Comparação entre origem e restauração

Método: **re-dump** da base restaurada com o mesmo `pg_dump` (17.11) e comparação com o
dump de origem, por contagem de objetos, por conjunto de nomes e por **hash do
conteúdo**.

| Dimensão | Origem | Restauração | Igual? |
|---|---|---|---|
| Tabelas | 36 | 36 | ✅ (mesmos nomes) |
| Views | 14 | 14 | ✅ (mesmos nomes) |
| Funções | 27 | 27 | ✅ (mesmos nomes) |
| Enums | 26 | 26 | ✅ |
| Policies | 53 | 53 | ✅ |
| Índices | 45 | 45 | ✅ |
| Constraints | 171 | 171 | ✅ |
| `ENABLE ROW LEVEL SECURITY` | 35 | 35 | ✅ |
| `FORCE ROW LEVEL SECURITY` | 36 | 36 | ✅ |
| `ALTER TABLE … OWNER TO` | 36 | 36 | ✅ |
| `ALTER FUNCTION … OWNER TO` | 27 | 27 | ✅ |
| `ALTER VIEW … OWNER TO` | 14 | 14 | ✅ |
| `GRANT` | 171 | 171 | ✅ |
| `REVOKE` | 27 | 27 | ✅ |
| `ALTER DEFAULT PRIVILEGES` | 6 | 6 | ✅ |
| **Hash dos corpos das funções** | `6a040034…2d821` | `6a040034…2d821` | ✅ **idêntico** |
| **Hash das definições das views** | `a2d6f520…303f25` | `a2d6f520…303f25` | ✅ **idêntico** |
| Dados: ids de `config_grants_permitidos` | 16 | 16 | ✅ **conjuntos idênticos** |
| Dados: tuplas (objeto, papel, privilégios) | 16 | 16 | ✅ **idênticas** |
| Histórico: versões registradas | 21 | 21 | ✅ **idênticas** (mesma faixa `20261111000100`…`20261112001900`) |

Única diferença observada: a **sequência** `acesso_log_id_seq` aparece como
`CREATE SEQUENCE` no re-dump e como `ALTER SEQUENCE … OWNED BY` no dump de origem — é
**artefato do formato de saída do `pg_dump`**, não diferença de estado (a sequência
existe nos dois lados, com o mesmo owner e o mesmo default `nextval`).

**Diferenças de formato (não de conteúdo)** entre os dumps: o CLI do Supabase emite
identificadores entre aspas e nomes de argumento nas assinaturas
(`LANGUAGE "sql"`, `RETURNS TABLE("id" bigint, …)`), enquanto o `pg_dump` direto emite
sem aspas (`LANGUAGE sql`). As comparações por hash foram feitas **depois** da
normalização (aspas e nomes de argumento), e ainda assim resultaram idênticas.

---

## 11. Componentes não cobertos

| Componente | Coberto? | Observação |
|---|---|---|
| Schema do projeto (`public`) — estrutura, dados, ACLs, RLS, owners | ✅ | restaurado e validado |
| `supabase_migrations` (histórico) | ✅ | exportado (estrutura `05` + **dados `07`/`08`**): **21 versões** registradas (`20261111000100`…`20261112001900`) — restauradas e conferidas |
| Papéis do projeto (`app_owner`, `app_importador`) | ✅ | exportados e recriados no ensaio |
| **Auth (usuários, `auth.users`, sessões, identidades)** | ❌ | **não exportável** com segurança (o dump traz apenas a **FK** `perfis.id → auth.users.id`); exige export de usuários ou rely no backup nativo/PITR da plataforma |
| **Storage — arquivos físicos dos buckets** | ❌ | o bucket `anexos` está **vazio** (0 objetos); mesmo com objetos, os arquivos vivem no provedor de objetos, não no PostgreSQL |
| Storage — schema interno e metadados | ⚠️ referência | `03`/`04` são **referência**, não restauráveis isoladamente (owner `supabase_storage_admin`) |
| **Vault / secrets / variáveis de ambiente** | ❌ | fora do PostgreSQL do projeto |
| **Chaves de API (`anon`, `service_role`)** | ❌ | geradas pela plataforma; reemissão é procedimento separado |
| Configurações do projeto (Auth/Storage/Realtime/GraphQL) | ❌ | fora do banco; exigem export/recriação pela API de management |
| `pg_cron`, extensões da plataforma, `authenticator` | ⚠️ | presentes no ambiente de destino (imagem da plataforma); não fazem parte do dump |
| Logs do servidor / `pg_stat_*` | ❌ | não são estado do projeto |

**Não há dado de negócio no ambiente hospedado** (todas as tabelas de negócio com 0
linhas) — o backup de dados é, hoje, essencialmente a lista de configuração de grants.

---

## 12. Problemas encontrados (durante o ensaio)

| # | Problema | Origem | Como foi resolvido | Efeito no backup |
|---|---|---|---|---|
| P1 | `CREATE SCHEMA IF NOT EXISTS "public"` → "permission denied for database" | o `postgres` do descartável não é o dono da base (é o `supabase_admin`) | transferida a propriedade da base para `postgres`, como no hospedado | nenhum (procedimento) |
| P2 | `ALTER FUNCTION … OWNER TO "app_owner"` → "permission denied for schema public" | o `app_owner` foi criado sem `CREATE` no schema | reproduzido o ACL do hospedado (`grant usage, create on schema public to app_owner`, o que o bootstrap remoto concede) | nenhum (procedimento) |
| P3 | `type "criterio_duplicata" already exists` | tentativa anterior de restauração deixou objetos (o `pg_dump` não é atômico) | base recriada + restauração com `--single-transaction` | nenhum (procedimento) |
| P4 | `schema "auth" does not exist` | o dump declara a FK `perfis.id → auth.users.id` | criado o stub `auth.users` (FK) + `extensions`/pgcrypto | nenhum — **é a dependência de plataforma que o backup não cobre** |
| P5 | Docker Desktop caiu 3 vezes durante a execução | instabilidade do ambiente | o container descartável foi reiniciado e o ensaio refeito do zero | nenhum |
| P6 | `pg_dump` de dados avisa "circular foreign-key constraints on lancamentos" | o dump de dados usa `session_replication_role = replica` | sem impacto (a restauração aplicou os dados com `--single-transaction` e 0 erros) | informativo |
| **P7** | **O histórico remoto de migrations NÃO está vazio** (21 versões registradas) — premissa do V4 (D-10), do V4.1 (§5.1), do relatório da Fase 1.2 (item 19), da auditoria pós-implementação e da Etapa 12 do diário | o dump usado antes era **estrutural** (sem `--data-only`), que não traz dados | exportado o histórico **data-only** (artefatos `07`/`08`) e restaurado no ensaio (21/21) | **o backup passou a cobrir o histórico**; **o Gate B (repair) torna-se desnecessário** |
| **P8** | O `docs/DEPLOY_REMOTO.md` não documenta o procedimento de backup/restauração | lacuna pré-existente | registrado aqui; a correção é documental e fica para a fase de implantação | nenhum |

---

## 13. Evidências dos códigos de saída

| Operação | Comando (resumido) | Código de saída | Evidência |
|---|---|---|---|
| Dump estrutura `public` | `db dump --linked --schema public` | **0** | "Dumped schema to …" · 182.707 B |
| Dump dados `public` | `db dump --linked --schema public --data-only` | **0** | 7.243 B |
| Dump estrutura `storage` | `db dump --linked --schema storage` | **0** | 118.422 B |
| Dump dados `storage` | `db dump --linked --schema storage --data-only` | **0** | 2.218 B (bucket `anexos`) |
| Dump histórico | `db dump --linked --schema supabase_migrations` | **0** | 887 B |
| Dump de papéis | `db dump --linked --role-only` | **0** | 591 B |
| Preparação do ambiente | `psql -f restore_prep.sql` | **0** | schemas/papéis/extensões/stub `auth.users` |
| **Restauração da estrutura** | `psql -v ON_ERROR_STOP=1 --single-transaction -f 01_public_schema.sql` | **0** | **0 erros** |
| **Restauração dos dados** | `psql -v ON_ERROR_STOP=1 --single-transaction -f 02_public_data.sql` | **0** | **0 erros** |
| Re-dump da base restaurada | `pg_dump --schema=public` (+`--data-only`) | **0** | 233.867 B / 13.066 B |
| Validações (10 pontos) | `psql -f validacao.sql` | **0** | todas as contagens conferidas |
| Verificação de integridade dos artefatos | `Get-FileHash` (SHA-256) + leitura | **0** | 6/6 checksums conferem; 0 vazios |

---

## 14. Limitações conhecidas

1. **O backup não é um backup completo da plataforma**: Auth (usuários), arquivos do
   Storage, Vault/secrets, chaves de API e configurações do projeto **não** estão
   cobertos (item 11). Um disaster recovery completo exige também o **backup nativo /
   PITR da plataforma** e a reemissão de chaves.
2. **O schema `storage` é referência, não restaurável isoladamente** (owner da
   plataforma); o ensaio validou apenas `public` (+ `supabase_migrations` + papéis).
3. **A FK para `auth.users` exige um stub** no ambiente de destino — a restauração de
   `public` **sem** o schema `auth` (ou sem o stub) **não** conclui.
4. **O `pg_dump` do CLI não é atômico**: uma restauração interrompida deixa objetos
   parciais. O procedimento usa `--single-transaction` para evitar isso.
5. **Pre-requisitos de privilege** para a restauração: a base precisa ter um owner com
   `CREATE` e o `app_owner` precisa de `CREATE` no schema `public` (para as transferências
   de propriedade).
6. **Sem verificação de aplicação**: o ensaio valida o estado do banco, **não** o
   funcionamento do front nem do Storage API (que vive fora do PostgreSQL).
7. O backup **não** contém WAL nem permite recuperação ponto-a-tempo — é um dump
   lógico pontual (14/11/2026 14:18).
8. **Risco residual de sincronização**: entre o dump (14:18) e um eventual push, o
   ambiente hospedado pode mudar; qualquer escrita remota nesse intervalo **não** está
   neste backup.
9. **Documentos que carregam a premissa superada** ("histórico vazio") e precisarão de
   correção textual: `PLANO_EXECUTIVO_FASE1_2_V4.md` (D-10), `..._V4_1.md` (§5.1),
   `docs/RELATORIO_FASE1_2_IMPLEMENTACAO.md` (item 19),
   `docs/AUDITORIA_POS_IMPLEMENTACAO_FASE1_2.md` (§14, item 5) e a Etapa 12 do diário.
   Nenhum deles afeta código, migrations ou o estado do banco — é correção
   documental, a fazer na próxima etapa autorizada.

---

## 15. Conclusão do Gate A

> ## APROVADO COM RESSALVAS
>
> **Backup concluído** — 6 artefatos + manifesto, com checksums conferidos duas vezes.
> **Backup estruturalmente válido** — sem arquivos vazios/truncados, contagens de
> objetos conferidas contra o dump de origem.
> **Backup com dados recuperáveis** — as 16 linhas de configuração foram restauradas
> com ids e conteúdo idênticos.
> **Restauração comprovada** — em banco descartável, com `exit_code = 0` e 0 erros;
> estrutura, funções (hash idêntico), views (hash idêntico), policies, RLS, owners,
> ACLs, índices, constraints e dados conferidos **objeto a objeto contra a origem**.
>
> **Ressalvas (não bloqueiam o Gate A):** os componentes de **plataforma** (Auth,
> arquivos do Storage, Vault/secrets, chaves de API, configurações do projeto) **não**
> estão cobertos — o backup do schema do projeto está provado, o backup *da plataforma*
> não existe e depende do procedimento nativo da Supabase. O schema `storage` foi
> exportado como **referência**, não restaurado. E o `DEPLOY_REMOTO.md` **não documenta
> este procedimento** (lacuna documental a corrigir na fase de implantação).
>
> **Recomendação:** o Gate A está satisfeito para o que se propunha (proteger o estado
> atual antes de qualquer alteração). Antes do **Gate B/ bootstrap remoto**, recomenda-se:
> (a) **descartar o Gate B (`migration repair`)**: as 21 versões da Fase 0 **já estão
> registradas** no ambiente hospedado — o `db push --dry-run` deve listar **10**
> pendentes, não 8; (b) registrar o procedimento de restauração no `DEPLOY_REMOTO.md`;
> (c) planejar separadamente a cobertura de Auth/Storage/chaves (PITR + reemissão);
> (d) manter os artefatos em armazenamento externo ao repositório, com o manifesto ao
> lado; (e) corrigir a premissa "histórico vazio" nos documentos listados no item 14.9.
>
> **Nenhuma escrita remota foi realizada; nenhum bootstrap remoto, nenhum
> `migration repair` e nenhum `db push` foram executados. A execução do Gate A termina
> aqui.**

---

### Apêndice — como inspecionar os artefatos

```powershell
# manifesto
Import-Csv G:\Anperez_Backups\gate_a_20261114_141744\MANIFESTO_SHA256.csv | Format-Table

# reverificar todos os checksums
Get-ChildItem G:\Anperez_Backups\gate_a_20261114_141744\*.sql |
  ForEach-Object { "{0}  {1}" -f (Get-FileHash $_.FullName -Algorithm SHA256).Hash, $_.Name }

# inspecionar a base restaurada (container descartável)
docker exec anperez_restore_gatea_20261114_142041 psql -U postgres -d anperez_restore -c "\dt public.*"

# descartar o ambiente do ensaio (quando não for mais preciso)
docker rm -f anperez_restore_gatea_20261114_142041
docker volume rm anperez_restore_gatea_20261114_142041_data
```
