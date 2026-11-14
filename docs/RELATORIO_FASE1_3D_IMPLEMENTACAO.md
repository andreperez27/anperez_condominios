# RELATÓRIO DA FASE 1.3D — IMPLEMENTAÇÃO

**ANPEREZ Condomínios — integração do painel e módulo de Conciliação**

| Item | Valor |
|---|---|
| Data | 14/11/2026 |
| Fase | 1.3D (integração funcional local) |
| Ambiente | **100% local** (Supabase local em Docker + Vite dev server + Chrome headless via DevTools Protocol) |
| Operations remotas | **nenhuma** (sem SQL remoto, sem bootstrap remoto, sem `db push`, sem `migration repair`, sem deploy, sem commit/push) |
| Resultado | **APROVADO COM RESSALVAS** |

---

## 1. Resumo executivo

A Fase 1.3D entregou a **primeira integração funcional** do ANPEREZ
Condomínios: o painel passou a ler **dados reais** do Supabase local
respeitando o papel do usuário, e o **módulo de Conciliação** — o primeiro
módulo operacional — foi implementado de ponta a ponta (comparação por fundo,
tolerância efetiva, fontes, situação da competência, histórico append-only,
pendências e resolução humana pelo auditor).

Três princípios guiaram a fase:

1. **Nenhuma reimplementação de regra de negócio no front.** Toda decisão
   (status da conciliação, tolerância, divergência, promoção de competência,
   permissão) é do backend. A interface apresenta e dispara.
2. **Nenhum privilégio ampliado.** Onde faltava uma superfície de leitura,
   criou-se uma **view** com filtro de tenant — nunca um `GRANT` em tabela de
   detalhe.
3. **Nenhum sucesso falso.** Toda operação é considerada concluída só depois
   da **releitura** do estado (a RPC de conciliação devolve o estado por
   fundo; a de pendência devolve `void` e é conferida pela releitura).

**Números reais:** backend **419 verificações — BUILD OK** (era 408);
frontend **43/43 testes**, lint **0 erros**, build de produção **OK** com
divisão de código (o chunk principal caiu de 508 kB para **27 kB**).

**Ressalvas:** o painel depende de `config_visibilidade` por condomínio (sem
ela o `fn_resumo` recusa — o que é o comportamento correto, mas deixa o
condomínio B do fixture local sem painel); a RPC `fn_resumo` não tem filtro
de período; e a coluna `tolerancia_centavos` é usada pelo backend como
**reais** (discrepância de nome registrada, não alterada).

---

## 2. Diagnóstico inicial

O diagnóstico completo está em **`docs/DIAGNOSTICO_FASE1_3D.md`**, produzido
**antes de qualquer alteração de arquivo**. Resumo:

### 2.1 Matriz

| Componente | Fonte backend | Assinatura / retorno | Permissão (medida) | Situação no frontend | Diagnóstico |
|---|---|---|---|---|---|
| Lista de condomínios | `v_meus_condominios` | `condominio_id, nome, cidade, uf` | `SELECT` a `authenticated`; tenant dentro da view | já usada | ✅ |
| Resumo financeiro | `fn_resumo` | `(cond uuid, comp uuid = null, gran text = null)` → `condominio_id, competencia_id, granularidade, chave, rotulo, creditos, debitos, qtd_lancamentos, qtd_unidades, suprimido` | `EXECUTE` só a `authenticated`; **42501** para condomínio alheio; **42501** se a granularidade exceder a do papel; limiar aplicado | **não usada** | ⚠️ **D1, D2** |
| Papéis do usuário | `fn_papeis_do_usuario` | `(cond uuid)` → `TABLE(papel papel_membro)` | `EXECUTE` a `authenticated` | usada | ✅ |
| Conciliação | `fn_reconciliar_competencia` | `(comp uuid)` → `TABLE(fundo_id, status, diferenca_creditos, diferenca_debitos)` | **só `auditor`** (42501 `somente auditor reconcilia`), com anti-enumeração | inexistente | ⚠️ **D8** |
| Histórico | `conciliacoes_historico` | 20 colunas (2 lados, 3 diferenças, tolerância, `txid`, responsável) | **`GRANT` NENHUM** | inexistente | 🔴 **D3** |
| Pendências | `pendencias` / `v_pendencias_resumo` | tabela com 24 colunas (com `unidade_id`, `lancamento_id`…); view só com **contagem** | tabela: `GRANT` nenhum, policy = auditor/síndico/conselho (**leitor não lê**) | só a contagem | 🔴 **D4** |
| Detalhamento | `v_conciliacao_detalhe` | 19 colunas: comparados, diferenças, fontes, `tolerancia_centavos`, `situacao_competencia`, `pendencias_abertas` | `SELECT` a `authenticated`; `observacao` só para papel nominal | inexistente | ✅ (com D6, D7) |
| Cobertura | `v_cobertura_competencias` | `ano, mes, competencia_id, data_inicio, data_fim, fonte, status, observacao` | `SELECT` a `authenticated` | usada sem o `competencia_id` | ⚠️ **D1** |

### 2.2 Origem do identificador da competência (D1)

`fn_resumo` exige **uuid**; não existe conversão de `AAAA-MM` para uuid. A
origem correta, medida no banco local, é
`v_cobertura_competencias.competencia_id` — uma linha por **fonte** de cada
competência, que a interface deduplica por `competencia_id`.

### 2.3 Incompatibilidades e decisões

| # | Incompatibilidade | Decisão |
|---|---|---|
| D1 | `fn_resumo` exige uuid; a interface usa `AAAA-MM` | `v_cobertura_competencias.competencia_id` como chave; **nunca** converter texto |
| D2 | O painel usava `v_resumo_competencia_fundo` (aplica o limiar, **não** a granularidade) | Trocar por `fn_resumo(..., 'fundo')` — o painel passa a respeitar o papel |
| D3 | `conciliacoes_historico` sem `GRANT` | View `v_conciliacao_historico` |
| D4 | `pendencias` sem `GRANT` e a view de resumo sem `id` | View `v_pendencias` (espelha a policy: leitor não lê) |
| D5 | `fn_transicionar_pendencia` com owner `postgres` | Corrigido **na própria `02700`** (ainda não aplicada remotamente) — owner `app_owner` |
| D6 | `fonte_*_id` e `diferenca_saldo_final` podem vir `NULL` | A tela diz "fonte ausente" / "—" em vez de 0 |
| D7 | `tolerancia_centavos` é usada como **reais** no cálculo (`abs(...) <= v_tol`, `v_tol = 0.50`) | Exibir **R$ 0,50**; discrepância de nome registrada (backend não alterado) |
| D8 | A RPC devolve só 4 colunas | A tela cruza com `v_conciliacao_detalhe` e valida o **retorno funcional** |
| D9 | A RPC de pendência devolve `void` | Sucesso = sem erro **+ releitura** |
| D10 | `config_conciliacao` vazia → tolerância do *fallback* | A tela mostra a tolerância **efetiva** (a que a view devolve) |
| D11 | `fn_resumo` não tem filtro de período | Uma chamada + filtro por competência; limitação de volume registrada |
| D12 | `v_resultado_liquido` inclui transferências nos movimentos | Transferências em **indicador separado**, nunca somadas a receitas/despesas |

---

## 3. Arquivos modificados

### Backend

| Arquivo | Alteração |
|---|---|
| `supabase/migrations/20261114002700_fase0_estado_competencia.sql` | **Emenda** (D5): a RPC nova passa a ter owner `app_owner`, com o padrão D5 (`grant create` → `alter owner` → `revoke create` na mesma transação). A migration **não** foi aplicada remotamente — é pendente. |
| `supabase/tests/00_preparacao.test.sql` | Helper `test_contar_pendencias(cond)` (a tabela `pendencias` não tem `GRANT` para `authenticated`, então o teste não pode contá-la diretamente). |
| `supabase/tests/audita_migrations.py` | Allow-list de escrita em `config_grants_permitidos`: `02900`. |
| `supabase/tests/run_tests.ps1` | Runner: inclui a migration `02900` e o teste `18`. |

### Frontend

| Arquivo | Alteração |
|---|---|
| `front/src/lib/api.js` | Tradução das recusas conhecidas do backend (por papel) para mensagens claras — **sem vazar o erro cru**; normalização do status HTTP. |
| `front/src/lib/situacoes.js` | **Novo.** A nomenclatura dos estados, tomada dos enums do backend (`status_conciliacao`, `status_fonte`, `status_pendencia`, `gravidade_pendencia`). |
| `front/src/lib/painel.js` | **Novo.** As transformações puras do painel (agrupar por competência, composição de despesas, saldo acumulado, resumo da conciliação) — testáveis sem React. |
| `front/src/context/SessaoContexto.jsx` | Carrega as **competências** do condomínio ativo (a origem do uuid) e mantém a competência selecionada. |
| `front/src/hooks/usePainel.js` | Reescrito: `fn_resumo` (granularidade e limiar do papel), `v_resultado_liquido` (com transferências separadas), `v_serie_historica` (saldo acumulado, com gate de granularidade), `v_cobertura_competencias`, `v_pendencias_resumo`, `v_conciliacao_detalhe`. |
| `front/src/hooks/useConciliacao.js` | **Novo.** Leituras da conciliação + `reconciliar()` (com **verificação do retorno funcional**) + `transicionar()` (com releitura). |
| `front/src/features/painel/Dashboard.jsx` | Reescrito: saldo acumulado, receitas, despesas, resultado do mês, lançamentos, transferências internas (indicador próprio), evolução, composição, conciliações, alertas, pendências e cobertura. |
| `front/src/features/conciliacao/Conciliacao.jsx` | **Novo.** A tela do módulo. |
| `front/src/components/layout/SeletorCompetencia.jsx` | **Novo.** Seletor de competência (rótulo `AAAA-MM`, valor uuid). |
| `front/src/components/layout/Layout.jsx` | Seletor de competência ao lado do de condomínio. |
| `front/src/App.jsx` | Rota real da conciliação; `React.lazy` por rota (divisão de código). |
| `front/src/lib/rotas.js` | Conciliação passa de "em desenvolvimento" para **pronto**. |
| `front/src/styles/componentes.css` | `.acoes`, `.aviso--ok`, `.aviso--erro`, `textarea` nos campos. |
| `front/vite.config.js` | Divisão de código: `supabase` e `react` em chunks próprios; o bloco `esbuild` ficou restrito ao Vitest. |
| `front/tests/*` | Novos: `painel.test.js`, `api.test.js`, `conciliacao.test.jsx`; `rotas.test.js` ajustado. |

### Documentação

| Arquivo | Alteração |
|---|---|
| `docs/DIAGNOSTICO_FASE1_3D.md` | **Novo.** O diagnóstico de integração (Etapa A). |
| `docs/DEPLOY_REMOTO.md` | Pendentes do push: **12 → 13** (a `02900`), nas três Occorrências. |
| `docs/DIARIO_DE_BORDO.md` | **Etapa 15** (esta fase). |

---

## 4. Componentes implementados

| Componente | Responsabilidade |
|---|---|
| `features/conciliacao/Conciliacao.jsx` | Tela do módulo: fontes, resumo da comparação, comparação por fundo, pendências, histórico, ação de reconciliar e resolução de pendência |
| `hooks/useConciliacao.js` | Dados + as duas operações, com verificação de retorno e releitura |
| `hooks/usePainel.js` | Dados do painel (agregados do banco, por papel) |
| `lib/painel.js` | Transformações puras (testáveis) |
| `lib/situacoes.js` | Nomenclatura dos estados (do backend) |
| `lib/api.js` | Casca do PostgREST + tradução de recusas |
| `components/layout/SeletorCompetencia.jsx` | Seleção de competência |
| `context/SessaoContexto.jsx` | Sessão, condomínios, competências e papéis |

---

## 5. Funções e views integradas

| Superfície | Uso na interface | Onde |
|---|---|---|
| `v_meus_condominios` | Seletor de condomínio (com nome) | `SessaoContexto` |
| `v_cobertura_competencias` | Lista de competências (uuid) e **fontes por competência** | `SessaoContexto`, `usePainel`, `useConciliacao` |
| `fn_resumo` | Receitas, despesas, evolução, composição (por papel) | `usePainel` |
| `v_resultado_liquido` | Resultado do mês, lançamentos, transferências | `usePainel` |
| `v_serie_historica` | Saldo acumulado (com gate de granularidade) | `usePainel` |
| `v_pendencias_resumo` | Contagem de pendências | `usePainel` |
| `v_conciliacao_detalhe` | Comparação por fundo, tolerância, situação | `usePainel`, `useConciliacao` |
| `v_conciliacao_historico` (nova) | Histórico append-only | `useConciliacao` |
| `v_pendencias` (nova) | Detalhe das pendências (com `id`) | `useConciliacao` |
| `fn_papeis_do_usuario` | Papéis no condomínio ativo | `SessaoContexto` |
| `fn_reconciliar_competencia` | Executar a conciliação | `useConciliacao` |
| `fn_transicionar_pendencia` | Resolver/ignorar/analisar pendência | `useConciliacao` |

---

## 6. Matriz de permissões

### 6.1 Backend (medido no banco local, com o JWT de cada persona)

| Cenário | Resultado medido |
|---|---|
| Auditor do A reconcilia | ✅ 7 fundos devolvidos (o estado por fundo) |
| Leitor do A reconcilia | ❌ `somente auditor reconcilia` (**42501**) |
| Síndico do A reconcilia | ❌ `somente auditor reconcilia` (**42501**) |
| Leitor do A transiciona pendência | ❌ `somente auditor transiciona pendencia` (**42501**) |
| Auditor do A transiciona pendência **do B** | ❌ `somente auditor transiciona pendencia` (**42501**) — **a mesma mensagem** de uma pendência inexistente (anti-enumeração) |
| Auditor do A lê pendências do B pela view | **0 linhas** (filtro de tenant) |
| Leitor do B lê o histórico do A | **0 linhas** |
| `fn_resumo` com condomínio alheio | ❌ `sem acesso ao condominio …` (**42501**) |
| Leitor lê `v_pendencias` | **0 linhas** (a view espelha a policy da tabela) |
| `anon` lê as views novas | ❌ **sem `GRANT`** (medido: `has_table_privilege('anon') = false`) |

### 6.2 Frontend (verificado no navegador, uma persona por vez)

| Persona | Menu | Botão "Reconciliar" | Pendências | Painel |
|---|---|---|---|---|
| `auditor@condA` | 16 módulos | **sim** | vê + **resolve** | dados do A |
| `sindico@condA` | 8 módulos | **não** (com a explicação) | vê (sem ação de resolver) | dados do A |
| `leitor@condB` | 6 módulos | **não** (com a explicação) | **nenhuma** (o banco não devolve) | **erro**: condomínio B sem `config_visibilidade` |

> O botão aparecer ou não é **cosmético**: quem o hide é o banco (42501), como
> a matriz 6.1 prova. O frontend apenas evita uma operação que seria
> recusada.

---

## 7. Testes executados e resultados

### 7.1 Backend (`supabase/tests/run_tests.ps1`)

```
OK: 14 teste(s) em 01_leitor_tabela_detalhe.test.sql
OK: 11 teste(s) em 02_granularidade_limiar.test.sql
OK:  7 teste(s) em 03_isolamento_condominios.test.sql
OK: 15 teste(s) em 04_papeis_importador_anexos.test.sql
OK: 55 teste(s) em 06_matriz_views.test.sql
OK: 76 teste(s) em 07_matriz_funcoes.test.sql
OK: 17 teste(s) em 09_cobertura_fase1.test.sql
OK: 15 teste(s) em 10_integridade_tenant.test.sql
OK:  7 teste(s) em 11_janela_public.test.sql
OK: 14 teste(s) em 12_conciliacao_criterios.test.sql
OK: 12 teste(s) em 13_auditoria_hibrida.test.sql
OK:  8 teste(s) em 14_purga_acesso_log.test.sql
OK: 11 teste(s) em 15_privilegios_app_owner.test.sql
OK: 17 teste(s) em 16_estado_competencia.test.sql
OK:  8 teste(s) em 17_meus_condominios.test.sql
OK: 11 teste(s) em 18_conciliacao_leitura.test.sql     <-- NOVO
OK: 22 verificacao(oes) de drift em 05_drift_grants.test.sql
OK: auditoria estatica das migrations
OK: todos em UTF-8 valido, sem BOM, sem mojibake; .ps1 em ASCII puro.
OK: 33 verificacao(oes) no e2e
OK: 14 verificacao(oes) no e2e de storage
OK: 48 verificacao(oes) de cobertura de funcoes
OK: migrations reaplicadas sem mudar o estado (idempotentes)
Total de testes: 419
BUILD OK
```

**419/419 — BUILD OK** (era 408 na Fase 1.3: **+11** do teste 18).
**Reprovados: 0.** `supabase db reset` OK com **34 migrations**.

### 7.2 Frontend

| Verificação | Resultado |
|---|---|
| `npm test` (Vitest) | **43/43** (era 18: +7 do painel, +8 da API/situações, +10 da conciliação) |
| `npm run lint` | **0 erros** (1 aviso `react-refresh`, cosmético) |
| `npm run build` | **OK** |
| `npm run check:ambiente` | **OK** (base, basename, rotas, manifesto, segredos) |
| `npm run check:segredos` | **OK** |
| Varredura do bundle | **nenhum segredo** |

### 7.3 Teste de isolamento (pgTAP novo `18_conciliacao_leitura.test.sql`)

11 asserções: histórico visível ao auditor **e** ao leitor do próprio
condomínio; `txid` em toda linha; pendências visíveis ao auditor e **zero** para
o leitor; `observacao`/`responsavel` ocultos do leitor; **isolamento**: leitor do
B não vê nem o histórico nem as pendências do A; **nenhuma coluna de
identificação** exposta; `anon`/`PUBLIC` sem acesso.

---

## 8. Testes de isolamento entre condomínios

| Cenário | Onde | Resultado |
|---|---|---|
| Usuário sem vínculo não acessa dados | `SemVinculo.jsx` + `v_meus_condominios` | ✅ redireciona para "sem vínculo por enquanto" |
| Usuário do A não acessa o condomínio B | `fn_resumo` / views | ✅ `42501` / 0 linhas |
| Usuário sem permissão de conciliação | `fn_reconciliar_competencia` | ✅ `42501` para leitor e síndico |
| Auditor executa as operações permitidas | RPCs | ✅ conciliação e resolução de pendência |
| Usuário somente leitura consulta sem modificar | `v_pendencias` (leitor) | ✅ 0 pendências; sem botão de ação |
| Sessão expirada | `api.js` | ✅ mensagem "Sua sessao expirou" (`401`) |
| Erro de RPC | `api.js` | ✅ mensagem clara, **sem** sucesso falso |
| Duplo acionamento | tela | ✅ o botão fica desabilitado durante a operação (`executando`) |

---

## 9. Evidências da execução local

Executado com **Chrome headless via DevTools Protocol** (sem dependência
externa), contra o Supabase local, com as personas reais.

### 9.1 Painel do auditor do A

```
Condominio Residencial Exemplo · outubro de 2026        [provisorio]
SALDO ACUMULADO   R$ 2.803,00   (acumulado ate a competencia)
RECEITAS           R$ 1.080,00
DESPESAS           R$  50,00
RESULTADO DO MES   R$ 1.030,00
LANCAMENTOS        14
TRANSFERENCIAS INTERNAS  R$ 0,00 pendentes / R$ 50,00 confirmadas
Evolucao mensal    out/2026
Composicao de despesas   CONTA CONDOMINIO
Situacao das conciliacoes   CONTA CONDOMINIO divergente -R$ 50,00 | BENFEITORIAS conciliado
Alertas            1 divergencia(s) e 0 fundo(s) sem fonte
Pendencias e cobertura    2 pendencia(s) em aberto; cobertura por fonte
```

**Erros de console: nenhum.**

### 9.2 Módulo de Conciliação (auditor)

Antes: fontes (`extrato importado`, `balancete sem_fonte`, …), tolerância
**R$ 0,50**, comparação por fundo com os dois lados, 2 pendências em aberto e
o botão "Reconciliar competencia".

Depois de executar (verificação do retorno funcional):

```
Conciliacao executada: 0 fundo(s) conciliado(s), 0 divergente(s), 7 sem fonte.
Historico: 7 linhas (uma por fundo), todas com txid e a tolerancia aplicada.
```

> **Por que "sem fonte"?** É o comportamento **correto** do backend: o fixture
> local não tem uma fonte `balancete` registrada para a competência, então a
> comparação não tem contra o que ser. A tela mostra isso explicitamente
> (nunca 0 nem um número inventado) — é exatamente o caso D6 do diagnóstico.

### 9.3 Resolução de pendência (auditor)

Modal → justificativa obrigatória → confirmar → **"Pendencia atualizada."**
Confirmado no banco:

```
tipo=classificacao  status=resolvida
resolucao = "Conferencia manual concluida: divergencia justificada pelo auditor."
resolvida_em = 2026-11-14 19:59:58  resolvida_por preenchido

auditoria_log: entidade=pendencia acao=transicionar
  antes  = {"tipo":"classificacao","status":"aberta"}
  depois = {"status":"resolvida","resolucao":"Conferencia manual concluida..."}
```

> A competência **não** foi promovida: resolver pendência não promove (e a
> tela diz isso no próprio modal).

### 9.4 Isolamento (leitor do B)

O leitor do B vê **apenas** o condomínio B, o menu restrito ao seu papel, **nenhuma**
pendência, **nenhum** histórico e **nenhum** botão de reconciliar. Zero erros
de console.

---

## 10. Problemas encontrados e soluções

| # | Problema | Como foi achado | Solução |
|---|---|---|---|
| 1 | `fn_transicionar_pendencia` com owner `postgres` (regra: `app_owner`) | medição do owner no diagnóstico | Emenda na `02700` (ainda não aplicada remotamente) com o padrão D5 |
| 2 | Sem superfície de leitura para o histórico e o detalhe das pendências | diagnóstico (D3/D4) | Migration `02900` com duas views (tenant filter, sem coluna de identificação) |
| 3 | O painel usava uma view que **não** aplica a granularidade por papel | diagnóstico (D2) | `fn_resumo` no lugar de `v_resumo_competencia_fundo` |
| 4 | A RPC de conciliação devolve `void`? Não — devolve 4 colunas; mas a de pendência devolve `void` | leitura da assinatura | Sucesso só após a releitura |
| 5 | **Bug real:** o eixo da evolução mostrava o **uuid** da competência | execução local (texto "undefined/2b9dfb23") | O hook passa o período `AAAA-MM` (mapeado pela cobertura) |
| 6 | **Bug real:** a mensagem da conciliação não contava os fundos "sem fonte" | execução local | Mensagem reescrita com as três contagens |
| 7 | O condomínio B não tem `config_visibilidade` → o painel mostra erro | execução local com o leitor B | **Mantido**: é o comportamento correto do backend; a mensagem diz exatamente o que falta |
| 8 | O Vitest precisa do runtime JSX automático (esbuild), mas o build usa oxc | build vs. teste | O bloco `esbuild` ficou restrito ao Vitest (`process.env.VITEST`) |
| 9 | Bundle de 508 kB em um chunk só | build | `manualChunks` (`supabase`, `react`) + `React.lazy` por rota → chunk principal **27 kB** |
| 10 | Docker Desktop caiu 3 vezes durante a fase | console | Re-start do serviço e repetição; nenhuma falha mascarada |

---

## 11. Pendências e limitações

1. **14 dos 16 módulos continuam "em desenvolvimento"** — apenas o painel e a
   Conciliação existem. Os outros não foram tocados (por decisão de escopo).
2. **`fn_resumo` não tem filtro de período**: devolve todas as competências do
   condomínio. Hoje é o suficiente (uma chamada, filtro no cliente); com
   condomínios grandes isso vira volume. **Dependência técnica:** um
   parâmetro de período na RPC (ou uma view pré-agregada) seria o caminho —
   não foi feito nesta fase porque muda o contrato do backend.
3. **O painel exige `config_visibilidade` por condomínio.** Sem a linha, o
   `fn_resumo` recusa (42501) e o painel mostra o erro. O condomínio B do
   fixture local está nessa situação — é um dado de teste incompleto, não um
   defeito do front.
4. **`tolerancia_centavos` é usada como reais** no cálculo do backend
   (discrepância de nome, D7). A tela exibe R$ 0,50 (semântica efetiva).
   Corrigir o nome é mudança de contrato → **não** feita nesta fase.
5. **A `v_pendencias` expõe `titulo` e `resolucao`** (texto livre) — restrito
   ao papel nominal, como `observacao` em `v_conciliacao`. `descricao` e as
   colunas de identificação **não** são expostas.
6. **Sem tela de configuração** de `config_visibilidade`/`config_conciliacao`
   (módulos ainda em desenvolvimento).
7. **O front não tem tratamento fino de 403 vs. 404** por tela: a mensagem é
   a mesma por decisão de não revelar existência. O código HTTP continua
   disponível no `ErroApi` para refinar depois.
8. **O Docker Desktop instability** (3 quedas) obrigou a reiniciar o daemon
   local; o resultado final vem de execuções completas.

---

## 12. Avaliação de segurança

| Item | Avaliação |
|---|---|
| Segredo no bundle | **Nenhum** (varredura do `dist/` e do `.env.example`) |
| `service_role` | **Ausente** do código, das variáveis e do bundle |
| Superfície de leitura ampliada? | **Não** — nenhuma tabela de detalhe ganhou `GRANT`; as duas views novas têm filtro de tenant e `revoke` triplo |
| Isolamento entre condomínios | **Comprovado** no backend (42501) e no navegador (leitor do B) |
| Escalada de privilégio pela interface | **Não** — as operações são RPCs com checagem de papel no servidor; esconder o botão é cosmético |
| Escrita no front | Nenhuma escrita direta: só `fn_reconciliar_competencia` e `fn_transicionar_pendencia`, com trilha de auditoria |
| Promoção de competência por resolver pendência | **Não** — a RPC não promove; a tela diz isso |
| Anti-enumeração | Preservada (pendência inexistente e pendência alheia devolvem a **mesma** mensagem) |
| Rollback | O `status_competencia` rebaixado (F-03) e o histórico append-only preservados |

---

## 13. Estado do Git

```
branch: main
HEAD:   ad2881cd0e0af1b157f9d059298cac356301a209 (inalterado desde 13/11/2026)
```

- **Nenhum commit e nenhum push** (proibido nesta fase).
- **34 migrations** no repositório (21 no hospedado + **13 pendentes**).
- Arquivos modificados: 16 · não rastreados: 47 (o `front/` inteiro, as
  migrations `02700`–`02900`, os testes `16`–`18` e os documentos).
- `.env.local`, `node_modules/` e `dist/` continuam fora do Git.

---

## 14. Confirmação explícita: nenhuma operação remota

**Nada foi executado no Supabase hospedado.** Concretamente, nesta fase:

- ❌ nenhum SQL remoto (o SQL Editor do projeto hospedado não foi aberto);
- ❌ nenhum bootstrap remoto (`01-zerar_privilegios_remoto.sql` só foi
  **editado**, nunca executado no hospedado);
- ❌ nenhum `supabase db push` (nem `--dry-run`);
- ❌ nenhum `supabase migration repair`;
- ❌ nenhuma alteração de dado real, secret ou configuração remota;
- ❌ nenhum deploy no GitHub Pages;
- ❌ nenhum commit nem push.

O único ambiente alterado foi o **local** (Supabase em Docker) e a **árvore de
trabalho** do repositório. O **Gate C permanece pendente e independente**.

---

## Veredito

# APROVADO COM RESSALVAS

**Aprovado** porque: o painel usa dados reais do Supabase local e respeita o
papel efetivo; o seletor lista os condomínios autorizados **com nome**; o
isolamento entre condomínios está comprovado no backend e no navegador; a tela
de Conciliação executa o fluxo real (comparação, tolerância, fontes, situação,
histórico, pendências, reconciliação e resolução humana) sem sucesso falso;
as permissões são impostas pelo **backend**; os testes anteriores continuam
passando (419/419) e os novos estão aprovados; build, lint e testes do
frontend estão verdes; nenhum segredo está exposto.

**Ressalvas:** 14 módulos ainda não existem; o `fn_resumo` não tem filtro de
período; o painel exige `config_visibilidade` por condomínio; a coluna da
tolerância tem nome incoerente com a semântica; e o Docker Desktop instability
exigiu reinícios durante a execução.

**A Fase 1.3D foi entregue. O Gate C não foi iniciado e aguarda avaliação e
autorização independentes.**
