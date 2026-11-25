# Baseline — `supabase test db` local (25/11/2026)

**Quando.** Antes de qualquer alteração da Etapa B e antes de versionar o
`supabase/` pendente. Comando: `supabase test db` (CLI 2.107.0, banco local).

**Resultado bruto.** `Files=29, Tests=399, Result: FAIL`, `error running
container: exit 1`.

Finalidade: registrar EXATAMENTE quais baterias já falhavam antes do trabalho
desta data, para que as falhas ao final da Etapa B possam ser comparadas.
Nenhuma falha abaixo foi causada pela Etapa B.

## Baterias verdes

`01_leitor_tabela_detalhe`, `07_matriz_funcoes`, `09_cobertura_fase1`,
`10_integridade_tenant`, `11_janela_public`, `12_conciliacao_criterios`,
`13_auditoria_hibrida`, `14_purga_acesso_log`, `15_privilegios_app_owner`,
`16_estado_competencia`, `17_meus_condominios`, `18_conciliacao_leitura`,
`19_tolerancia`, `20_inicializacao_visibilidade`, `23_envio_documentos`,
`28_ingestao_metadados`.

`05_drift_grants` — todos os checks Internos OK: lista permitida = lista real
(zero drift), anon sem privilégio, PUBLIC sem privilégio, nenhum default
privilege, app_owner sem CREATE, 16 triggers de auditoria técnica. É o guarda
de grants que a Etapa B precisa continuar verde.

`00_preparacao.test.sql`, `05_drift_grants_remoto.sql` e
`drift_entre_ambientes.sql` são auxiliares sem `plan()`: o `pg_prove` reporta
"No subtests run"/"No plan found". Não são falhas de segurança.

## Falhas diagnosticadas

| Bateria | Sintoma | Causa | Vem de migration pendente não registrada? |
|---|---|---|---|
| `02_granularidade_limiar` | `planned 12, ran 11`; 11 asserts, todos `ok` | `plan(12)` desatualizado — falta 1 assertion no arquivo | Não |
| `03_isolamento_condominios` | `planned 8, ran 7`; 7 asserts, todos `ok` | `plan(8)` desatualizado — falta 1 assertion | Não |
| `04_papeis_importador_anexos` | `planned 12, ran 15`; 15 asserts, todos `ok` (extra 13-15 marcados como falha só pelo plano) | `plan(12)` desatualizado — sobraram 3 assertions | Não |
| `06_matriz_views` | `ERROR: more than one row returned by a subquery used as an expression` em V16; aborta e derruba 40/55 | V16 faz `select qtd_fontes::int` escalar em `v_importacao_resumo`, que agrupa por `(condominio_id, fonte, status)`. Com mais de um `status` para `extrato` a subconsulta devolve 2 linhas. Isoladamente, com 1 fonte, passa 55/55. Expectativa deforma antiga (uma linha por fonte), agravada por estado de fixture deixado por execuções anteriores | Não — é a forma da asserção, não objeto novo fora da matriz |
| `08_cobertura_funcoes` | `COBERTURA DE FUNCOES FALHOU`: 24 funções sem caso em `cobertura_casos`; `track_functions = none (esperado 'all')`; funções sem `calls` no `pg_stat_user_functions` | (a) 24 funções novas das migrations pendentes não registradas na matriz de cobertura: 16 de contas mapeadas (B.2A/B.2B), 6 de `documento_lancamento` (23/11) e 2 trigger functions de P2.5b (`fn_preencher_nome_padronizado_conta_origem`, `fn_proteger_original_conta_origem`). (b) `track_functions='all'` é ligado pelo `run_tests.ps1` (ALTER SYSTEM), não pelo `supabase test db` — parte ambiental, fora do escopo de correção | **Sim**, para (a). Não, para (b) |
| `21_saldos_caixa_local`, `22_aplicacoes_cobertura` | `/tmp/fixtures/ambiente_teste.sql: No such file or directory`; 45/45 e 35/35 | O fixture é preparado pelo `run_tests.ps1`, não pelo `supabase test db` | Não — ambiental. **Não mexer** |
| `26_contas_mapeadas` | `planned 20, ran 23`; 23 asserts, todos `ok` (extra 21-23 marcados como falha só pelo plano) | `plan(20)` desatualizado depois que a migration de contas mapeadas acrescentou 3 asserts | **Sim**, mas só contagem do `plan` |
| `27_documento_lancamento` | `planned 34, ran 21`; 21 asserts, todos `ok`, cobrindo os 14 cenários do cabeçalho | `plan(34)` desatualizado — sobraram 13 contagens do rascunho | **Sim**, mas só contagem do `plan` |

## Verificação de segurança das funções novas (antes de qualquer correção)

Consultadas as ACLs no banco local: as funções de `documento_lancamento` e de
contas mapeadas são `SECURITY DEFINER`, owner `app_owner`, com
`EXECUTE` apenas para `app_owner`, `service_role` e `authenticated` — sem
`PUBLIC`, sem `anon`. A negação para leitor é feita dentro de cada função
(`fn_e_membro` / `fn_exige_admin_mapeamento` / checagem de papel explícita),
não apenas por GRANT. As duas funções de P2.5b listadas acima são trigger
functions de `postgres`, `SECURITY DEFINER = false` e sem `EXECUTE` para
`authenticated` — devem ficar na lista de exceções da matriz, não virar caso.

Nenhum objeto foi encontrado sem o grant ou o filtro de papel esperados.
Nenhuma correção de matriz vai enfraquecer verificação: só se ajustam
contagem de `plan`, forma da asserção escalar e registro de funções novas.
