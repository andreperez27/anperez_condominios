# BLINDAGEM DOS TESTES — AMBIENTO EXCLUSIVO

**Data:** 26/11/2026 · **Branch:** `main` · **Tipo:** blindagem (sem dado real)

## 1. Segundo ambiente local

| Item | Valor |
|---|---|
| Projeto | `G:\Anperez_Testes` (`project_id = "anperez_testes"`) |
| API / DB / shadow / Studio / Inbucket | `55421` / `55422` / `55420` / `55423` / `55424` |
| Container do banco | `supabase_db_anperez_testes` |
| Marcador | `public.test_marcador_ambiente` (`ambiente = anperez_testes`), migration `20261126000000_test_marcador_ambiente.sql` **somente no projeto de testes** |
| Testes | `G:\Anperez_Testes\supabase\tests` é *junction* para `G:\Anperez_Condominios\supabase\tests` — sem copia desatualizada |

`supabase\tests\bateria_testes.ps1` chama obrigatoriamente
`supabase --workdir G:\Anperez_Testes test db`, com a trava como primeiro
arquivo. `supabase\tests\run_tests.ps1` usa por padrão
`supabase_db_anperez_testes` e rejeita qualquer container cujo nome não
contenha `anperez_testes`. O banco de trabalho
(`supabase_db_anperez_condominios`, porta `54322`) não é alcançado por nenhum
dos dois comandos.

## 2. Correções

- `08_cobertura_funcoes.test.sql`: todo o arquivo entre `begin;` e `rollback;`.
  As estatísticas de `pg_stat_user_functions` sobrevivem ao rollback, então a
  prova de execução continua válida sem escrita persistente.
- `00_preparacao.test.sql`: `test_limpar_dados()` agora exclui **somente** os
  condomínios sintéticos A (`1111…`) e B (`9999…`), com filtro em toda
  exclusão. Não há mais `delete from public.x` solto.
- `run_tests.ps1`: removida a chamada de limpeza/fixtures fora de transação
  que rodava antes de cada bateria.
- `00_guarda_testes.sql`: primeira leitura da bateria, **somente SELECT**.
  Aborta se o marcador estiver ausente/diferente ou se existir qualquer linha
  fora dos condomínios A/B (condomínios, competências, lançamentos,
  documentos, fontes, série histórica, contas de origem, unidades e rubricas).

## 3. Resultado das baterias — somente no banco de testes

### `bateria_testes.ps1` (`supabase test db`)

```
Files=32, Tests=479, Result: FAIL
```

Trava `00_guarda_testes.sql`: **ok**. Falhas remaining são as conhecidas do
baseline `docs/BASELINE_TESTES_DB_25_11_2026.md`:

| Bateria | Situação |
|---|---|
| `02_granularidade_limiar` | `plan(12)` / 11 asserts — conhecido |
| `03_isolamento_condominios` | `plan(8)` / 7 asserts — conhecido |
| `04_papeis_importador_anexos` | asserts extras 13–15 — conhecido |
| `08_cobertura_funcoes` | 20 funções sem caso + `fn_transicionar_pendencia` sem chamada — conhecido; `track_functions` agora **ligado** |
| `21_saldos_caixa_local`, `22_aplicacoes_cobertura` | `/tmp/fixtures/ambiente_teste.sql` ausente no `supabase test db` — ambiental |
| `26_contas_mapeadas` | asserts extras 21–23 — conhecido |
| `30_lancamentos_sem_classificacao` | **ok** (teste novo, 10/10) |

Verdes: `01`, `05` (drift), `06`, `07`, `09`–`20`, `23`, `27`, `28`, `29`,
`30`. Nenhuma falha nova.

### `run_tests.ps1` (bateria completa, no container de testes)

Todas as suítes pgTAP terminaram **OK**, incluindo `21` (45 testes), `22`
(48), `28` (43) e `05_drift_grants` (22 verificações, "todas as verificações
de drift passaram"). A auditoria estática das migrations falhou por estado
pré-existente e a varredura de encoding (que percorre `node_modules`) ficou
lenta; o processo foi interrompido apenas nessa etapa, sem afetar banco ou
testes.

## 4. Isolamento e segurança

- `.gitignore`: `dados_trabalho/`, `dados_migracao_niagara/`, `*.xls*`,
  `*.pdf`, `*.csv`, `*.dump`, `*.bak`, `*.sql.bak`, `backups/`, `.env*.local`,
  `*secret*`, `*service_role*`.
- `git ls-files`: nenhum arquivo com extensão de dado/chave versionado; nenhum
  caminho `Anperez_Backups`, `dados_trabalho`, `.env.local` ou `service_role`
  aparece no histórico (`git log --all --name-only`).
- Banco de trabalho antes/depois da blindagem (somente SELECT):
  `condominios=2`, `competencias=2`, `lancamentos=14`, `contas_origem=133`,
  sem tabela `test_marcador_ambiente`.
- Nenhum `db reset`, `stop`/`start`, escrita remota ou teste no banco de
  trabalho; nenhum push.

## 5. `config_conciliacao` (verificação somente leitura)

`fn_reconciliar_competencia` lê `coalesce(cc.tolerancia_reais, 0.50)` — ou
seja, **tabela vazia não impede a conciliação**: o fallback é R$ 0,50. A
tabela é criada pela migration `20261113002600`, com RLS e sem GRANT para
`authenticated`; nenhuma migration nem `seed.sql` a popula — apenas o helper
de teste `00_preparacao.test.sql` insere linha. O campo
`exige_conferencia_detalhe` existe, mas **não é lido** pela RPC. A RPC exige
apenas: membro auditor, competência existente e fontes extrato/balancete.
Atenção: a checagem por item usa `JOIN` interno com `contas_origem`; códigos
não mapeados ficam fora dessa checagem (não altera valores, mas pode ocultar
divergência por item).
