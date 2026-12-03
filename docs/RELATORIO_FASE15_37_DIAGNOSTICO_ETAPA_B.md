# RELATÓRIO FASE 15.37 — DIAGNÓSTICO DA ETAPA B

Data: 21/11/2026  
Tipo: auditoria técnica somente leitura. Nenhuma implementação foi iniciada.

---

## 1. Resumo executivo

**Classificação: APROVADO COM RESSALVAS.**

A Etapa A está commitada e íntegra no Git, e o ambiente local está funcional: 46/46 asserções da RPC nova, 632 verificações do runner canônico, migrations idempotentes e `BUILD OK`.

O Supabase remoto (`anperez_condominios`, ref `aejuoiwxzzsxmhhizwau`, PostgreSQL 17.11) contém a estrutura base completa — 43 tabelas, 23 views, 13 triggers, 26 enums e 61 policies — e um único condomínio cadastrado: **Residencial Quinta da Niágara** (`11111111-1111-1111-1111-111111111111`). A estrutura de isolamento por condomínio, RLS FORCE, papéis e bucket privado `documentos` está presente e preservada.

**Ressalvas bloqueantes para uso em produção:**

1. A migration da Etapa A (`20261121130000`) **não está aplicada no remoto**. A função `fn_importar_extrato_web` **não existe** no banco remoto.
2. Falta também a migration `20261118120000` (vocabulário `aplicacao_btg` → `aplicacao_financeira` no CHECK de `serie_historica_resumo`).
3. O `app_owner` remoto **não tem** `INSERT/UPDATE` em `staging_transacoes` — o grant incluído na Etapa A só existe no banco local.
4. O remoto não possui ainda **nenhum** lançamento, fonte de arquivo, importação, pendência ou conciliação. O Quinta da Niágara tem apenas dados estruturais/configuracionais. A primeira importação real criará os primeiros fatos contábeis.
5. `contas_origem` no remoto tem 19 códigos — os mesmos do seed local. A varredura dos 18 extratos reais encontrou 92 códigos distintos, 73 ausentes desse catálogo. Como a função da Etapa A bloqueia o arquivo inteiro quando há código sem mapeamento, **será necessário decidir a fonte autoritativa do mapeamento antes de importar arquivos reais**.

Não foi possível, por decisão de escopo, executar `db push`, aplicar migrations, criar funções ou gravar dados no remoto. Nada foi alterado.

---

## 2. Estado do Git

- Worktree: `C:\Users\andre\AppData\Local\Temp\opencode\higienizacao\fase13_1_sanitizacao`
- Branch: `main`
- HEAD: `1ef06fc5dcb77c79114264ecea70401450d48f14`
- `git status --porcelain`: somente `?? docs/RELATORIO_HANDOFF_CLAUDE_SEMANA_15.md` (pré-existente, alheio à Etapa A).
- Últimos commits:
  - `1ef06fc feat(db): add fn_importar_extrato_web for browser statement import`
  - `92dc73c docs: add phase 15.34 sync report`
  - `55f5f2c docs: add phase 15.18 to 15.33 reports and diary`

A Etapa A foi confirmada pelo hash e pela mensagem exatos. Não há commits posteriores.

---

## 3. Estado da Etapa A

Arquivos do commit `1ef06fc` (6):

| Arquivo | Situação |
|---|---|
| `supabase/migrations/20261121130000_fase15_36_importar_extrato_web.sql` | adicionado |
| `supabase/tests/25_importar_extrato_web.test.sql` | adicionado (46 asserções, T81–T127 sem T115) |
| `supabase/tests/08_cobertura_funcoes.test.sql` | caso happy/negação da RPC nova |
| `supabase/tests/run_tests.ps1` | teste novo e migration na lista de idempotência |
| `docs/IMPORTACAO.md` | correção de `numero_ocorrencia`, normalização da tupla e regras de sugestão interna |
| `docs/DIARIO_DE_BORDO.md` | registro histórico da Etapa A |

Validação registrada: 46/46 asserções novas, 632 verificações no runner canônico (duas execuções seguidas), `BUILD OK`, idempotência aprovada, nenhum push e nenhum acesso remoto de escrita.

---

## 4. Arquitetura atual do frontend

### 4.1 Navegação

- `front/src/main.jsx:3,6,11-15` — `BrowserRouter` com `basename`, envolvendo `SessaoContexto` e `App`.
- `front/src/lib/rotas.js:19,22-25` — `REPO = 'anperez_condominios'`; `BASENAME` espelha o `base` do Vite em `front/vite.config.js:15-16`.
- `front/src/lib/rotas.js:38-42` — três módulos: Dashboard (`/`), Conciliação (`/controle/conciliacao`) e Pendências (`/controle/pendencias`). Comentário em `:36`: papel no menu é cosmético; o banco é a autoridade.
- `front/src/App.jsx:62-109` — rotas protegidas e `React.lazy` em `:13-20,113-182`.
- `front/src/components/layout/MenuLateral.jsx:24-34` — `NavLink` só para módulos com `entrega === 'pronto'`.
- `front/src/pages/ModuloEmDesenvolvimento.jsx:7-31` — tela genérica para módulos não implementados.

### 4.2 Telas e funcionalidades existentes

- **Dashboard** (`front/src/features/painel/Dashboard.jsx:74-504`): saldo total, cartões por fundo, receitas/despesas ordinárias, despesas locais, resultado, variação, conta de investimento, gráficos e modal de composição.
- **Conciliação** (`front/src/features/conciliacao/Conciliacao.jsx:32-396`): botão "Reconciliar competencia", tabelas de comparação, pendências e histórico, modal de resolução.
- **Pendências e cobertura** (`front/src/features/pendencias/PendenciasCobertura.jsx:55-291`): checklist dos 4 documentos por competência e tabela de pendências.
- **Painel de envio** (`front/src/components/envio/PainelEnvioDocumentos.jsx:92-654`): seleção de competência/tipo, hash SHA-256 no navegador (`front/src/lib/envioDocumentos.js:35-42`), upload para Storage (`front/src/lib/uploadObjeto.js:19-72`, `x-upsert: false`, `:33`) e registro via RPC.
- **Não existem** telas próprias de receitas, despesas, movimentações, contas bancárias ou importações. Esses temas aparecem apenas como seções do Dashboard.

### 4.3 Autenticação e autorização

- `front/src/context/SessaoContexto.jsx:13-46` — sessão Supabase, `getSession`/`onAuthStateChange`.
- `:63-67` — condomínios vêm da view `v_meus_condominios`.
- `:185-190` — papéis vêm de `fn_papeis_do_usuario({p_condominio_id})`.
- Helpers locais: `eAuditor = papeis.includes('auditor')` em `Dashboard.jsx:102` e `PendenciasCobertura.jsx:67`; `podeReconciliar` em `Conciliacao.jsx:40`.
- `front/src/lib/api.js:6-14,31-84` — tradução de recusas; 403 e 404 com a mesma mensagem; erro cru do Postgres nunca é exibido.
- Não há chamada a `fn_e_membro` no front: a autoridade é o banco, via RPCs/views.

### 4.4 Padrão visual

- Tokens em `front/src/styles/tokens.css:14-95` (azuis ANPEREZ, dourado de acento, superfícies, semânticos, tipografia, espaçamento de 4px, raios/z-index).
- Estilos em `global.css`, `componentes.css`, `painel.css`, `envio.css`.
- Componentes reutilizáveis em `front/src/components/ui/`: `Botao`, `Badge`, `Campo`, `Card`, `CardIndicador`, `CartaoFundo`, `CartaoSaldoTotal`, `Estados`, `Icone`, `Modal`, `Seletor`, `Tabela` (colunas `{chave, rotulo, numerica?, largura?}` em `Tabela.jsx:7-37`).
- Layout em `front/src/components/layout/`; gráficos próprios em `front/src/components/graficos/` sem biblioteca de terceiros.

### 4.5 Dependências

`front/package.json:18-35`: `@supabase/supabase-js`, React 19, React Router 7; desenvolvimento: Vite 8, Vitest 3, Testing Library, ESLint, jsdom. **Não há leitor de planilha nem de PDF instalado** (nenhum `xlsx`/SheetJS, `pdfjs`, `exceljs`, `papaparse`).

---

## 5. Arquitetura do banco de dados

### 5.1 Inventário comparativo

| Objeto | Local | Remoto | Observação |
|---|---:|---:|---|
| Tabelas base em `public` | 43 | 43 | igual |
| Views | 23 | 23 | igual |
| Triggers | 13 | 13 | igual |
| Enums | 26 | 26 | igual |
| Policies | 61 | 61 | igual |
| Funções de produção | 35 | 34 | a diferença é `fn_importar_extrato_web` (presente só no local; o local também tem helpers `test_*` de testes) |
| Migrations registradas | 50 | 48 | 2 pendentes no remoto |

### 5.2 Tabelas relevantes encontradas no remoto

Condomínios/usuários/permissões: `condominios`, `perfis`, `membros`, `convites`, `config_visibilidade`, `granularidade_ordem`, `config_retencao_acesso`.

Financeiro: `competencias`, `fundos`, `rubricas`, `rubrica_aliases`, `contas_origem`, `unidades`, `lancamentos`, `lancamento_rubrica`, `serie_historica_resumo`, `serie_historica_anotacoes`, `aplicacao_financeira_competencia`, `caixa_local_competencia`, `balancete_composicao`.

Importação/arquivos: `fontes_importacao`, `importacoes`, `staging_lancamentos`, `staging_transacoes`, `staging_duplicatas`, `duplicatas_candidatas`, `status_competencia`, `config_documentos_esperados`, `documentos`, `anexos`.

Pendências/auditoria/conciliação: `pendencias`, `pendencia_anotacoes`, `contestacoes`, `auditoria_log`, `auditoria_tecnica`, `acesso_log`, `conciliacoes`, `conciliacao_detalhe`, `conciliacoes_historico`, `config_conciliacao`, `transferencias_internas`, `grupos_transferencia`.

Views presentes: `v_balancete_composicao`, `v_caixa_local`, `v_cobertura_competencias`, `v_conciliacao`, `v_conciliacao_detalhe`, `v_conciliacao_historico`, `v_contestacoes`, `v_documentos_competencia`, `v_duplicatas_candidatas`, `v_importacao_resumo`, `v_lancamentos_com_duplicata`, `v_meus_condominios`, `v_pendencias`, `v_pendencias_resumo`, `v_resultado_bruto`, `v_resultado_liquido`, `v_resultado_liquido_por_fundo`, `v_resumo_competencia_fundo`, `v_resumo_competencia_rubrica`, `v_saldos_aplicacoes`, `v_saldos_fundos_competencia`, `v_serie_historica`, `v_transferencias_internas`.

### 5.3 Proteções existentes no remoto

- RLS **habilitado e FORÇADO** nas 15 tabelas críticas verificadas (`lancamentos`, `fontes_importacao`, `staging_lancamentos`, `staging_transacoes`, `pendencias`, `membros`, etc.), com as mesmas contagens de policies do local.
- Policies relevantes (tradução literal das expressões):
  - `lancamentos_leitura`: auditor **ou** síndico **ou** conselho_fiscal do próprio `condominio_id`.
  - `lancamentos_escrita`: `fn_e_membro(condominio_id, 'auditor')`.
  - `fontes_leitura` / `staging_*_leitura`: `fn_acessa_condominio(condominio_id)`.
  - `membros_leitura_proprio`: `perfil_id = fn_usuario_atual()`.
- Unicidades presentes: `lancamentos_chave_unica (condominio_id, chave_natural)`, `lancamentos_posicao_unica (condominio_id, fonte_id, linha_origem, numero_ocorrencia)`, `staging_chave_unica`, `staging_posicao_unica`, `fontes_unica`, `fontes_hash_unico_envio (condominio_id, hash_sha256) where tipo_envio is not null`, `duplicatas_par_unico` e os CHECKs `duplicatas_par_canonico` / `duplicatas_linhas_distintas`.
- FKs de `lancamentos`, `fontes_importacao`, `staging_lancamentos` e `duplicatas_candidatas` para `condominios`, `perfis`, `competencias`, `fundos`, `unidades` e entre si — todas presentes.
- Enums necessários presentes: `status_fonte_arquivo` (inclui `recebido` e `recusado`), `status_staging`, `status_importacao`, `tipo_pendencia` (inclui `conferencia_importacao`).
- `extensions.digest(text,text)` e `pg_input_is_valid(text,text)` existem no remoto (PostgreSQL 17.11).
- Bucket `documentos` existe e é privado (`public = false`); policies `documentos_leitura` e `documentos_escrita` filtram por `fn_condominios_do_usuario()` e papel `auditor`.

---

## 6. Auditoria do Supabase remoto

### 6.1 Migrations

- Migrations registradas no remoto: **48**.
- Migrations no repositório: **50**.
- Pendentes no remoto:
  - `20261118120000_fase0_serie_historica_bloco_aplicacao_financeira.sql`
  - `20261121130000_fase15_36_importar_extrato_web.sql`
- Migrations apenas no remoto: nenhuma.

Efeito concreto da pendência `20261118120000`: o CHECK remoto de `serie_historica_resumo` ainda é
`CHECK ((bloco = ANY (ARRAY['conta'::text, 'aplicacao_btg'::text])))`,
enquanto o local é
`CHECK ((bloco = ANY (ARRAY['conta'::text, 'aplicacao_financeira'::text])))`.
As colunas da view `v_saldos_aplicacoes` são idênticas (22 colunas).

### 6.2 Funções

A função `fn_importar_extrato_web` **não existe no remoto**: `to_regprocedure(...)` retornou nulo e a contagem de funções com nome contendo `importar` é zero. No local:

- assinatura: `fn_importar_extrato_web(uuid,uuid,uuid,text,date,date,jsonb,jsonb)`
- retorno: `jsonb`
- `SECURITY DEFINER`, dono `app_owner`
- `search_path = public, extensions, pg_temp`
- `EXECUTE` para `authenticated`; nenhum para `anon`/`public`

As funções de apoio usadas pela Etapa A existem no remoto: `fn_aprovar_staging(uuid,uuid[],jsonb)`, `fn_e_membro`, `fn_usuario_atual`, `fn_registrar_envio_documento`, `fn_consultar_envio_documento`, `fn_listar_tipos_envio`, `fn_resumo`, `fn_reconciliar_competencia`, entre outras. Todas são `SECURITY DEFINER`; nenhuma concede EXECUTE a `anon` ou `PUBLIC`.

### 6.3 Permissões remotas relevantes

| Verificação | Resultado |
|---|---|
| `app_owner` pode fazer login (`rolcanlogin`) | `f` |
| `app_owner` tem `INSERT` em `staging_lancamentos` | `t` |
| `app_owner` tem `INSERT` em `staging_transacoes` | **f** |
| `authenticated` tem `SELECT` direto em `lancamentos` | `f` (correto; leitura só por views/RPCs) |
| `anon` / `PUBLIC` com EXECUTE em funções públicas | `f` em todas |

---

## 7. Auditoria específica — Residencial Quinta da Niágara

### 7.1 Cadastro

| Campo | Valor |
|---|---|
| ID | `11111111-1111-1111-1111-111111111111` |
| Nome | `Residencial Quinta da Niágara` |
| Ativo | `true` |
| Criado em | 2026-11-17 18:07:05 UTC |
| Atualizado em | 2026-11-17 18:07:05 UTC |

É o **único** condomínio cadastrado no remoto.

### 7.2 Usuário e acesso

- `auth.users`: 1 registro; `perfis`: 1; `membros`: 1.
- O único vínculo é `membros(condominio_id = Quinta da Niágara, papel = 'auditor', ativo = true, finalidade = 'Administração do Residencial Quinta da Niágara')`.
- Nenhum e-mail ou dado pessoal foi consultado ou exibido.
- Isolamento: além das policies por `condominio_id`, as funções auxiliares `fn_condominios_do_usuario()`, `fn_e_membro(...)` e `fn_acessa_condominio(...)` derivam o usuário de `fn_usuario_atual()` (JWT). Como há um único condomínio e um único membro, não foi possível observar um caso real de acesso cruzado; a estrutura, porém, filtra por condomínio em toda leitura/escrita relevante.

### 7.3 Dados financeiros existentes (contagens)

| Tabela | Registros do condomínio |
|---|---:|
| `competencias` | 16 (anos 2025–2026) |
| `fundos` | 7 |
| `rubricas` | 31 |
| `contas_origem` | 19 |
| `unidades` | 72 |
| `config_documentos_esperados` | 4 |
| `config_visibilidade` | 4 |
| `config_retencao_acesso` | 1 |
| `config_conciliacao` | 0 |
| `aplicacao_financeira_competencia` | 16 |
| `acesso_log` | 66 |
| `auditoria_tecnica` | 19 |
| `membros` | 1 |

**Tabelas com zero registros:** `lancamentos`, `lancamento_rubrica`, `fontes_importacao`, `importacoes`, `staging_lancamentos`, `staging_transacoes`, `staging_duplicatas`, `duplicatas_candidatas`, `pendencias`, `pendencia_anotacoes`, `contestacoes`, `conciliacoes`, `conciliacao_detalhe`, `conciliacoes_historico`, `status_competencia`, `serie_historica_resumo`, `serie_historica_anotacoes`, `balancete_composicao`, `caixa_local_competencia`, `documentos`, `anexos`, `convites`, `grupos_transferencia`, `transferencias_internas`.

`storage.objects` não contém objetos em nenhum bucket. Não há extratos importados, hashes, lotes, chaves naturais, registros de staging nem pendências de importação no remoto.

### 7.4 Catálogo de documentos esperados

| Tipo | Extensões | Layouts aceitos |
|---|---|---|
| `extrato` | `xls`, `xlsx` | `extrato_v1`, `extrato_v2`, `extrato_v3`, `extrato_xlsx_v1` |
| `balancete` | `pdf` | `balancete_v1` |
| `despesas_locais` | `pdf` | `caixa_local_v1` |
| `extrato_aplicacao` | `pdf`, `xls`, `xlsx`, `csv` | `extrato_aplicacao_v1` |

### 7.5 Integridade e isolamento

FKs, CHECKs, unicidades e índices listados no item 5.3 estão presentes e coerentes. Os vínculos com `condominio_id` existem nas tabelas de negócio; as exceções (`importacoes`, `lancamento_rubrica`, `status_competencia`, `conciliacao_detalhe`, `pendencia_anotacoes`) são filhas e herdam o tenant por FK — exatamente como no local. Nenhuma inconsistência foi encontrada e nada foi corrigido.

---

## 8. Compatibilidade entre Etapa A e remoto

| Pergunta | Resposta |
|---|---|
| A migration da Etapa A está apenas no Git ou também aplicada remotamente? | **Apenas no Git/local.** `20261121130000` não está em `schema_migrations` no remoto. |
| A função `fn_importar_extrato_web` existe no remoto? | **Não.** |
| A estrutura remota contém todas as dependências necessárias? | **Sim, exceto o grant.** Todas as tabelas/colunas/enums/funções de apoio usadas pela função existem; falta `INSERT/UPDATE` de `app_owner` em `staging_transacoes`. |
| As permissões necessárias estão corretamente configuradas? | **Parcialmente.** Models RLS/policies corretos; `authenticated` tem EXECUTE nas funções de envio; falta o grant acima e a própria função. |
| A função respeita o isolamento do Quinta da Niágara? | **Sim, por construção.** Ela exige `fn_e_membro(p_condominio_id,'auditor')` antes de qualquer leitura, filtra fonte e competência por `condominio_id`, e usa o condomínio da fonte na promoção (via `fn_aprovar_staging`). |
| É possível utilizá-la com o usuário autenticado da aplicação? | **Ainda não no remoto**, por não existir lá. Localmente, sim: o único membro é auditor e a função é executável por `authenticated`. |
| Existe algum impedimento para a futura interface? | Sim: os itens 1–5 do resumo executivo precisam de decisão/ação antes de gravar dados reais. |
| É necessário algum ajuste antes da Etapa B? | **Sim.** Definir deploy das duas migrations pendentes, o grant e a estratégia de `contas_origem`. Não foi feita nenhuma alteração. |

---

## 9. Fluxo proposto de importação (diagnóstico, sem implementação)

### 9.1 Entrada de arquivos

- **Extrato da conta corrente:** `.xls` / `.xlsx` — formato preferencial. O `.xls` BIFF8 exige leitor específico; `.xlsx` é mais robusto e semplifica a leitura. CSV é viável como entrada secundária, mas perde formatação e numeração de linha original; PDF não deve ser usado para extrato nesta etapa.
- **Balancete e despesas locais:** PDF — fora do escopo desta fatia; exigiria `pdf.js` e outro contrato.
- **Extrato BTG:** PDF/planilha — fora do escopo desta fatia.
- Leitor recomendado para `.xls`/`.xlsx`: distribuição oficial SheetJS `0.20.3` (tarball `https://cdn.sheetjs.com/xlsx-0.20.3/xlsx-0.20.3.tgz`), importado dinamicamente. O pacote npm `xlsx` parou na 0.18.5 (2022) e é afetado por CVE-2023-30533 e CVE-2024-22363.

### 9.2 Arquitetura de processamento

| Etapa | Onde | Por quê |
|---|---|---|
| Hash SHA-256 e consulta de duplicata | Navegador + `fn_consultar_envio_documento` | Já implementado no painel de envio; evita upload redundante. |
| Leitura do `.xls` e extração de linhas/RESUMO | Navegador (SheetJS, `await import`) | Nenhum servidor próprio; dados sensíveis não saem do dispositivo antes da confirmação. |
| Cálculo de totais e checagem prévia do RESUMO | Navegador | Feedback imediato; **não é a autoridade**. |
| Pré-visualização/confirmação | Frontend | Ação humana explícita. |
| Upload do original | Storage `documentos` | Rastreabilidade; caminho determinístico já existente. |
| Registro da fonte | `fn_registrar_envio_documento` | Dedup por hash e versão N+1 já implementados. |
| Tupla, `numero_ocorrencia`, `chave_natural`, validação final, staging, promoção e pendências | `fn_importar_extrato_web` (SQL, Etapa A) | Uma única transação; o banco é a única fonte de verdade das regras críticas. |

Não há necessidade de Python, servidor próprio ou Edge Function para esta fatia. Edge Function só se justificaria no futuro se a extração de PDF se tornar obrigatória e pesada demais para dispositivos limitados.

### 9.3 Pré-visualização

Reaproveitar `Botao`, `Card`, `Tabela`, `Badge`, `Estados`, `Modal` e os tokens existentes. A tela deve mostrar:

- período lido do cabeçalho e competência selecionada;
- contagem de linhas lidas e ignoradas;
- totais de créditos e débitos, saldos inicial/final e o resultado das três validações do RESUMO (0,01);
- colunas por linha: data, histórico, documento, valor, crédito/débito, conta, fundo sugerido, rubrica sugerida;
- marcadores: duplicata candidata, linha interna **sugerida** (ainda somando nos totais), conta `1723` com "descrição pendente", conta sem mapeamento (bloqueante);
- lista de códigos sem mapeamento, quando houver;
- botão "Gravar" desabilitado enquanto houver bloqueio.

### 9.4 Confirmação

Somente após clique explícito: upload → `fn_registrar_envio_documento` → `fn_importar_extrato_web`. O front envia as linhas brutas, o RESUMO, o layout detectado, o período e os ids de fonte/competência. Todas as decisões de integridade (período, mapeamento, RESUMO, duplicidade, chave natural, fundo não nulo, promoção) permanecem no banco. Se o banco recusar, a exceção reverte a transação inteira; o front traduz a mensagem sem exibir SQL cru.

### 9.5 Pós-importação

- Mostrar o retorno JSON da RPC: linhas lidas, criadas, atualizadas, duplicatas, pendências, internas sugeridas e pendências `1723`.
- Recarregar `fn_resumo`, `v_resultado_liquido`, `v_resultado_liquido_por_fundo`, `v_documentos_competencia` e `v_pendencias_resumo`.
- Histórico disponível via `importacoes`, `fontes_importacao`, `v_importacao_resumo`, `auditoria_log` e `auditoria_tecnica` — todos já existem no remoto, mas hoje vazios.

---

## 10. Riscos e proteções

| Risco | Impacto | Probabilidade | Proteção recomendada |
|---|---|---|---|
| Importar no condomínio errado | Alto | Baixa | `fn_e_membro(p_condominio_id,'auditor')` antes de qualquer leitura; fonte e competência filtradas por tenant; seletor de condomínio do `SessaoContexto`. |
| Duplicação de lançamentos | Alto | Média | `chave_natural = sha256(tupla + '#' + numero_ocorrencia)`, `lancamentos_chave_unica`, dedup de arquivo por hash, `on conflict do update`. |
| Valores invertidos / crédito como débito | Alto | Média | Conversão pelo tipo da célula (corpo numérico, RESUMO texto BR) e validação cruzada das três contas com tolerância 0,01. |
| Transferência classificada como despesa | Médio | Média | Sugestões internas ficam `sugerida` em `staging_transacoes`; `v_resultado_bruto` não subtrai sugestões; conferência humana. |
| Linhas internas interpretadas incorretamente | Médio | Média | Regras da Etapa A: 1723 fora, REPOSICAO fora, 1820/1821 por código; conferência mostra a contagem. |
| Arquivo incompleto | Alto | Média | RESUMO obrigatório; ausência bloqueia; verificação das três contas. |
| Data inválida | Médio | Média | `pg_input_is_valid(...,'date')` no banco; mensagem controlada em português. |
| Histórico ambíguo | Médio | Alta | Normalização apenas para a tupla (`btrim` + colapso de espaços); texto original preservado em `lancamentos.historico`. |
| Falha de leitura de PDF | Médio | Alta (futuro) | PDF está fora desta fatia; quando entrar, usar leitor específico e validação de página/aba. |
| Reimportação do mesmo arquivo | Alto | Alta | Hash dedupado antes do upload; staging/lançamentos com `on conflict`; pendências `1723` dedupadas por `staging_referencia = chave_natural`. |
| Alterações concorrentes | Médio | Baixa | `for update` na fonte; transação única; `x-upsert: false` no Storage. |
| Acesso cruzado entre condomínios | Alto | Baixa | RLS FORCE + policies por `condominio_id` + funções `SECURITY DEFINER` com checagem de papel por condomínio. |
| Importação parcial | Alto | Média | Uma única transação na RPC; qualquer exceção reverte tudo. |
| Falha no processamento | Médio | Média | Pré-visualização antes da gravação; retorno JSON com contadores; auditoria. |
| Arquivo malformado / layout desconhecido | Alto | Média | Detecção por conteúdo; `extrato_v1` e `extrato_xlsx_v1` recusados explicitamente; sem gravação parcial. |
| Código de conta sem mapeamento | Alto | **Alta com dados reais** | A função bloqueia o arquivo e devolve só a lista de códigos; exige decisão sobre `contas_origem` antes de importar. |

---

## 11. Proposta de subfases da Etapa B

### B.1 — Preparação da arquitetura e contrato de dados
- **Objetivo:** fixar o contrato `p_resumo`/`p_linhas`, o layout detectado e a ordem hash → leitura → conferência → confirmação.
- **Arquivos prováveis:** `docs/IMPORTACAO.md`, `front/src/lib/importacaoExtrato.js` (novo), tipos/constantes de layout.
- **Dependências:** Etapa A commitada; decisão sobre deploy remoto e `contas_origem`.
- **Riscos:** contrato divergente entre front e SQL.
- **Testes:** testes unitários do contrato e da normalização de layout.
- **Critério:** contrato documentado e validado contra a assinatura de `fn_importar_extrato_web`.

### B.2 — Interface de seleção e leitura do arquivo
- **Objetivo:** integrar SheetJS oficial ao painel existente e ler `.xls`/`.xlsx` no navegador.
- **Arquivos prováveis:** `front/src/components/envio/PainelEnvioDocumentos.jsx`, `front/src/lib/envioDocumentos.js`, `front/package.json`, `front/src/styles/envio.css`.
- **Dependências:** B.1; decisão de versão/vendor do SheetJS.
- **Riscos:** bundle grande, CVEs do npm `xlsx`, leitura de BIFF8.
- **Testes:** Vitest com fixtures sintéticos; import dinâmico; sem dados reais versionados.
- **Critério:** arquivo sintético lido com contagem de linhas e RESUMO extraídos.

### B.3 — Pré-visualização e validação
- **Objetivo:** tela de conferência com linhas, totais, duplicatas, internas e pendências.
- **Arquivos prováveis:** `front/src/components/importacao/ConferenciaExtrato.jsx` (novo), `Tabla`/`Badge`/`Estados`, CSS.
- **Dependências:** B.2.
- **Riscos:** muitas linhas, performance em dispositivos limitados.
- **Testes:** renderização com fixtures; estados de bloqueio; mensagens em pt-BR.
- **Critério:** conferência mostra todos os campos exigidos e bloqueia a gravação quando há divergência.

### B.4 — Integração com a função SQL
- **Objetivo:** chamar `fn_consultar_envio_documento`, `fn_registrar_envio_documento` e `fn_importar_extrato_web` na ordem aprovada.
- **Arquivos prováveis:** `front/src/lib/api.js`, painel de envio, novo componente de conferência.
- **Dependências:** migration da Etapa A aplicada no remoto; grant de `app_owner`.
- **Riscos:** RPC ausente no remoto; erro cru do Postgres.
- **Testes:** mocks de RPC; testes de integração no Docker.
- **Critério:** chamada bem-sucedida com dados sintéticos no local e retorno JSON interpretado.

### B.5 — Confirmação e processamento
- **Objetivo:** upload e gravação somente após clique explícito, com rollback em caso de recusa.
- **Arquivos prováveis:** painel de envio, `uploadObjeto.js`, componente de conferência.
- **Dependências:** B.4.
- **Riscos:** upload sem gravação, ou gravação sem upload.
- **Testes:** fluxo feliz, duplicata, falha isolada, duplo clique.
- **Critério:** nenhuma gravação sem confirmação; transação revertida em caso de erro.

### B.6 — Relatório e histórico
- **Objetivo:** exibir contadores do retorno e linkar histórico de importações.
- **Arquivos prováveis:** Dashboard, tela de pendências, `v_importacao_resumo`.
- **Dependências:** B.5.
- **Riscos:** histórico vazio no remoto gerar confusão.
- **Testes:** renderização dos contadores e do estado vazio.
- **Critério:** resumo pós-importação e consulta de histórico funcionando.

### B.7 — Testes de segurança, isolamento e idempotência
- **Objetivo:** validar papel, tenant, duplicidade e sobreposição no fluxo completo.
- **Arquivos prováveis:** `supabase/tests/`, `front/tests/`, `run_tests.ps1`.
- **Dependências:** B.1–B.6.
- **Riscos:** regressão das 632 verificações; drift de grants.
- **Testes:** pgTAP + Vitest + runner canônico + drift + e2e local.
- **Critério:** bateria completa passando, sem dados reais versionados.

---

## 12. Dependências

1. Decisão sobre aplicar, no remoto, `20261118120000` e `20261121130000` (fora desta fase).
2. Decisão sobre a fonte autoritativa de `fundo_id`/`rubrica_id` para os 73 códigos ausentes de `contas_origem`.
3. Decisão sobre SheetJS: tarball oficial 0.20.3 com hash fixado no lockfile (recomendado) ou vendorização local.
4. Confirmação de que o usuário auditor remoto é o único autorizado e que novos usuários seguirão o mesmo padrão `membros` + RLS.
5. Definição de como lidar com os 4 documentos (esta fase cobre somente o extrato `.xls`/`.xlsx`).

---

## 13. Critérios de aceitação da Etapa B (propostos)

- Fluxo completo com arquivo sintético: hash → consulta → leitura → conferência → confirmação → registro → importação.
- RESUMO divergente, layout desconhecido, período fora da competência e código sem mapeamento bloqueiam a gravação com mensagem clara em pt-BR.
- Reimportação do mesmo arquivo e reemissão com linha extra não duplicam lançamentos nem pendências.
- Linhas internas permanecem `sugerida` e continuam nos totais; conta `1723` gera pendência `conferencia_importacao`.
- Nenhum dado real em arquivo versionado; nenhum segredo exibido; nenhuma operação proibida executada.
- Bateria local completa passando; remoto permanece intacto nesta fase.

---

## 14. Limitações desta auditoria

- Não foi executada nenhuma escrita no Supabase remoto; por isso não foi possível validar a RPC em produção.
- Não foi possível testar o fluxo com o usuário final autenticado via API REST (isso exigiria sessão/token, que não foram lidos nem exibidos). A verificação foi feita por metadados, policies e contagens.
- Não foram consultados e-mails, documentos pessoais nem valores monetários individualizados.
- A divergência de vocabulário em `serie_historica_resumo` foi identificada por metadados de constraint; nenhuma linha foi lida ou alterada.

---

## 15. Parecer final

**APROVADO COM RESSALVAS.**

A base técnica é sólida e compatível: o remoto tem toda a estrutura necessária, o isolamento por condomínio está preservado e a função da Etapa A foi corretamente desenhada para ser a única autoridade de integridade. O front já possui o fluxo de envio, o contexto de sessão, os componentes visuais e os testes que permitem acrescentar a leitura e a conferência sem reestruturação da arquitetura.

A Etapa B **não deve começar** antes que sejam decididos: (a) o deploy das duas migrations pendentes e do grant de `app_owner`, e (b) a estratégia de mapeamento de contas para os códigos ausentes. Nenhuma dessas ações foi executada nesta fase.

---

*Relatório gerado em 21/11/2026. Nenhuma operação de escrita, migration, commit ou push foi realizada.*
