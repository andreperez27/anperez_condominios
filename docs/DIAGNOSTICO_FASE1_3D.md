# DIAGNÓSTICO DE INTEGRAÇÃO — FASE 1.3D

**ANPEREZ Condomínios · 14/11/2026 · anterior a qualquer alteração de arquivo**

Este documento é a **Etapa A** da Fase 1.3D. Ele registra o que foi
verificado no backend (local) e no frontend **antes** de implementar, para
que as incompatibilidades encontradas fossem conhecidas — e não descobertas
depois de codar.

**Nenhum arquivo de código foi alterado antes deste diagnóstico.**

---

## 1. Estado do repositório no início da fase

```
branch: main
HEAD:   ad2881cd0e0af1b157f9d059298cac356301a209 (2026-11-13 13:31:14 -0300)
        "diario: registra a publicacao no GitHub (repositorio privado, main sanitizada)"
12 arquivos modificados + 40 nao rastreados (herdado da Fase 1.3)
33 migrations | nenhum commit | nenhum push
```

Ambiente: Supabase **local** (Docker) + Vite dev server. Nenhuma operação no
ambiente hospedado.

---

## 2. Método de verificação

Não se presumiu disponibilidade de função por existir migration. Para cada
superfície foram medidos, **no banco local**:

1. a assinatura e o tipo de retorno (`pg_get_function_arguments` /
   `pg_get_function_result`);
2. o *owner* e o `SECURITY DEFINER`;
3. o `GRANT EXECUTE`/`GRANT SELECT` efetivo por papel
   (`has_function_privilege` / `has_table_privilege`);
4. as *policies* de RLS aplicáveis;
5. o **retorno funcional real**, executado com o `JWT` de cada persona
   (`set_config('request.jwt.claims', ...)`), inclusive dos casos de erro.

---

## 3. Matriz de diagnóstico

| Componente | Fonte backend | Assinatura / retorno | Permissão (medida) | Situação no frontend | Diagnóstico |
|---|---|---|---|---|---|
| Lista de condomínios | `v_meus_condominios` | `SELECT` → `condominio_id, nome, cidade, uf` | `GRANT SELECT` a `authenticated`; filtro de tenant dentro da view (`exists fn_condominios_do_usuario`) | **Já usada** (`SessaoContexto`) | ✅ compatível |
| Resumo financeiro | `fn_resumo` | `(p_condominio_id uuid, p_competencia_id uuid DEFAULT NULL, p_granularidade text DEFAULT NULL)` → `condominio_id, competencia_id, granularidade, chave, rotulo, creditos, debitos, qtd_lancamentos, qtd_unidades, suprimido` | `EXECUTE` só a `authenticated`; **42501** se o condomínio não for do usuário; **42501** se a granularidade pedidas exceder a do papel; limiar de `config_visibilidade` aplicado | ❌ **não usada** — o painel usa `v_resumo_competencia_fundo` | ⚠️ **D1, D2** |
| Papéis do usuário | `fn_papeis_do_usuario` | `(p_condominio_id uuid)` → `TABLE(papel papel_membro)` | `EXECUTE` a `authenticated` | ✅ usada (mas o retorno era lido como texto, não como `{ papel }` — já corrigido na Fase 1.3) | ✅ compatível |
| Conciliação | `fn_reconciliar_competencia` | `(p_competencia_id uuid)` → `TABLE(fundo_id, status status_conciliacao, diferenca_creditos, diferenca_debitos)` | **só `auditor`** do condomínio da competência (42501 `somente auditor reconcilia`); anti-enumeração (papel antes da existência) | ❌ inexistente | ⚠️ **D8** |
| Histórico | `conciliacoes_historico` | tabela: `conciliacao_id, competencia_id, fundo_id, status, fontes, os dois lados, 3 diferenças, tolerancia, observacao, txid, responsavel, criado_em` | **`GRANT` NENHUM** para `authenticated` (nem `SELECT`) — leitura direta proibida pela arquitetura | ❌ inexistente | 🔴 **D3 (bloqueante)** |
| Pendências | tabela `pendencias` + `v_pendencias_resumo` | tabela: 24 colunas (inclui `unidade_id`, `lancamento_id`, `documento_id`) · view: só **contagem** por tipo/gravidade/status | tabela: `GRANT` nenhum · policy de SELECT: `auditor` OU `sindico` OU `conselho_fiscal` (**leitor não lê**) · view: `GRANT SELECT` a `authenticated` | só a contagem é usada | 🔴 **D4 (bloqueante)** |
| Detalhamento | `v_conciliacao_detalhe` | `SELECT` → 19 colunas: valores comparados, 3 diferenças, `fonte_extrato_id`, `fonte_balancete_id`, `tolerancia_centavos`, `situacao_competencia`, `pendencias_abertas` | `GRANT SELECT` a `authenticated`; filtro de tenant; `observacao` só para papel nominal | ❌ inexistente | ✅ pronto (com D6, D7) |
| Cobertura | `v_cobertura_competencias` | `SELECT` → `ano, mes, competencia_id, data_inicio, data_fim, fechada_em, fonte, status, observacao` (4 fontes por competência) | `GRANT SELECT` a `authenticated`; filtro de tenant | usada, mas **sem** usar o `competencia_id` (uuid) | ⚠️ **D1** |
| Resultado do período | `v_resultado_liquido` | `SELECT` → `creditos, debitos, resultado, qtd_lancamentos, qtd_unidades, suprimido, transferencias_pendentes, transferencias_confirmadas` | `GRANT SELECT` a `authenticated`; **aplica o limiar** de `config_visibilidade` | usada | ✅ compatível |
| Fontes | `fontes_importacao` | tabela com `nome_arquivo`, `caminho_relativo`, `hash_sha256` | `GRANT` nenhum; policy `fn_acessa_condominio` | ❌ (o front não deve ler caminho de arquivo) | ⚠️ ver §6 |

---

## 4. Origem correta do identificador da competência

`fn_resumo` exige `p_competencia_id` **uuid**. Não há conversão textual→uuid
possível (o id é gerado por `gen_random_uuid()`).

**Origem medida:** `v_cobertura_competencias.competencia_id` — view já
autorizada, com filtro de tenant, que devolve **4 linhas por competência**
(uma por `fonte_contabil`: `extrato`, `balancete`, `caixa_local`,
`planilha_resumo`), cada uma com o `status` da fonte (`importado`,
`sem_fonte`, …) e a `situacao_competencia` da fonte `balancete`.

Medido no condomínio A (competência 2026-10):

```
ano  mes  competencia_id                        fonte           status
2026 10   02d66efb-022e-4874-9890-917c135e5d3c  extrato         importado
2026 10   02d66efb-022e-4874-9890-917c135e5d3c  balancete       sem_fonte
2026 10   02d66efb-022e-4874-9890-917c135e5d3c  caixa_local     sem_fonte
2026 10   02d66efb-022e-4874-9890-917c135e5d3c  planilha_resumo sem_fonte
```

→ A lista de competências da interface deve **deduplicar por
`competencia_id`** e usar esse uuid como chave; o `status` por fonte fica
para a tela de conciliação.

---

## 5. Matriz de permissões (medida no banco local)

Políticas de `config_visibilidade` vigentes:

| Condomínio | Papel | `granularidade_max` | `limiar_minimo_unidades` | `bloqueia_unidade` |
|---|---|---|---|---|
| A | `auditor` | `unidade` | 0 | não |
| A | `leitor` | `fundo` | 5 | sim |
| A | `sindico` | `unidade` | 1 | não |
| A | `conselho_fiscal` | `unidade` | 1 | não |

Superfícies por papel (o que cada papel **recebe de volta**):

| Superfície | leitor | auditor | síndico | conselho_fiscal |
|---|---|---|---|---|
| `fn_resumo` | agregado com granularidade `fundo`, limiar 5 | granularidade plena, limiar 0 | granularidade plena, limiar 1 | granularidade plena, limiar 1 |
| `v_conciliacao_detalhe` | status + diferenças (**sem** `observacao`) | + `observacao` | + `observacao` | + `observacao` |
| `fn_reconciliar_competencia` | ❌ 42501 | ✅ | ❌ 42501 | ❌ 42501 |
| `fn_transicionar_pendencia` | ❌ 42501 | ✅ | ❌ 42501 | ❌ 42501 |
| `pendencias` (leitura) | ❌ (policy nega) | ✅ | ✅ | ✅ |

Confirmado por execução: `fn_resumo` com condomínio alheio →
`ERROR: sem acesso ao condominio …` (**42501**).

---

## 6. Incompatibilidades identificadas

| # | Incompatibilidade | Gravidade | Decisão |
|---|---|---|---|
| **D1** | `fn_resumo` exige `competencia_id` **uuid**; a interface trabalha com `AAAA-MM` | alta | Usar `v_cobertura_competencias.competencia_id` (dedup) como chave; **nunca** converter texto em uuid |
| **D2** | O painel usa `v_resumo_competencia_fundo`, que aplica o **limiar** mas **não** a **granularidade** por papel | alta | Trocar o painel por `fn_resumo(..., 'fundo')` — passa a respeitar o papel (o leitor passa a ver `unidade` bloqueada e o limiar correto) |
| **D3** | `conciliacoes_historico` **sem `GRANT`** — o requisito "consultar o histórico" não é atendível | bloqueante | View nova `v_conciliacao_historico` (tenant filter, `observacao` só para papel nominal) |
| **D4** | `pendencias` **sem `GRANT`** e `v_pendencias_resumo` sem `id` — a transição de pendência exige o `id` | bloqueante | View nova `v_pendencias` (replica a policy: leitor não lê; `titulo` só para papel nominal) |
| **D5** | `fn_transicionar_pendencia` ficou com **owner `postgres`** (a regra do projeto é `app_owner`) | média | Corrigir **na própria migration `02700`** (ainda não aplicada remotamente) — evita criar uma migration nova |
| **D6** | `v_conciliacao_detalhe` traz `fonte_extrato_id`/`fonte_balancete_id` **NULL** quando a fonte não está registrada e `diferenca_saldo_final` **NULL** | média | A tela deve dizer explicitamente "fonte ausente" / "diferença não calculada" em vez de mostrar 0 |
| **D7** | A coluna se chama `tolerancia_centavos`, mas o cálculo compara com valores **em reais** (`abs(...) <= v_tol`, com `v_tol = 0.50`) | média | **Exibir como R$ 0,50** (semântica efetiva) e registrar a discrepância de nome — sem alterar a semântica do backend nesta fase |
| **D8** | `fn_reconciliar_competencia` devolve só 4 colunas (sem `observacao`, sem tolerância, sem `competencia_id`) | média | A tela cruza o retorno da RPC com `v_conciliacao_detalhe` e valida o **retorno funcional** (o `status` por fundo devolvido), não apenas o HTTP 200 |
| **D9** | `fn_transicionar_pendencia` devolve `void` | baixa | Sucesso = ausência de erro **+ releitura** do estado da pendência |
| **D10** | `config_conciliacao` está vazia → a tolerância vem do *fallback* `0.50` | baixa | A tela mostra a tolerância **efetiva** (a que a view devolve), nunca uma configurada |
| **D11** | `fn_resumo` não tem filtro de período: devolve **todas** as competências | média | Uma chamada + filtragem por competência no cliente; limitação de volume documentada |
| **D12** | `v_resultado_liquido` soma **todos** os lançamentos ativos; transferências internas aparecem como movimento nos dois lados | média | Mostrar `transferencias_pendentes`/`confirmadas` em **indicador separado** — nunca somá-las a receitas/despesas |

---

## 7. Dependências técnicas (a criar, com justificativa)

Uma única migration é tecnicamente necessária e está justificada acima:

**`20261114002900_fase0_v_conciliacao_leitura.sql`** — duas superfícies de
leitura para o módulo de conciliação:

1. `v_conciliacao_historico` — histórico de conciliação por fundo e execução
   (`status`, os dois lados comparados, as 3 diferenças, `tolerancia`,
   `txid`, `responsavel`, `criado_em`); `observacao` apenas para papel
   nominal; filtro de tenant dentro da view.
2. `v_pendencias` — detalhe das pendências do condomínio **com `id`** (para a
   transição), **sem** as colunas de identificação (`unidade_id`,
   `lancamento_id`, `documento_id`, `duplicata_id`, `importacao_id`,
   `staging_referencia`); `titulo` apenas para papel nominal; leitor não vê
   nada (espelha a policy da tabela).

Regras a obedecer: `security_barrier = true`, filtro de tenant dentro da
view, `revoke` **triplo** (`public`, `anon`, `authenticated`) + `grant select`
a `authenticated`, entrada em `config_grants_permitidos`, allow-list em
`audita_migrations.py`, e testes pgTAP próprios.

**Não** será concedido acesso direto às tabelas — isso violaria a arquitetura
do projeto ("o front nunca lê tabela de detalhe").

---

## 8. Riscos de escopo

| Risco | Como será tratado |
|---|---|
| Entender o módulo de conciliação exigia reimplementar regra de negócio no front | Não: toda a decisão (status, tolerância, divergência, promoção de competência) é do backend; o front **apresenta** |
| Tela de conciliação "puxar" dados de outro condomínio por manipulação de URL | Nenhum parâmetro de condomínio é aceito do front: o condomínio vem do **contexto de sessão** e o backend filtra por tenant |
| Duplo acionamento da reconciliação | Botão desabilitado durante a operação + verificação do retorno funcional (o `status` devolvido precisa refletir a execução) |
| Sucesso falso (HTTP 200 sem efeito) | A tela **rele** os dados depois da operação e compara (status por fundo, situação da competência, pendências) |

---

## 9. Conclusão do diagnóstico

O backend tem **tudo** o que a tela de conciliação precisa, exceto duas
superfícies de leitura (histórico e detalhe de pendência) — D3 e D4. Nenhuma
funcionalidade precisa ser reimplementada no front, e nenhum privilégio
precisa ser ampliado.

Os itens D1, D2, D5, D6, D7, D8, D9, D11 e D12 são ajustes de integração
(no front ou, no caso de D5, na migration `02700` ainda não aplicada).
