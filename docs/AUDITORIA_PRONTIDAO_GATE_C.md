# AUDITORIA DE PRONTIDÃO — GATE C

**ANPEREZ Condomínios · 14/11/2026 · auditoria técnica independente (diagnóstica)**

| Item | Valor |
|---|---|
| Data | 14/11/2026 |
| Objetivo | Verificar se o repositório está preparado para iniciar o Gate C |
| Natureza | **Exclusivamente diagnóstica** — nenhuma correção implementada |
| Ambientes tocados | **apenas o local** (Supabase em Docker). Nada remoto. |
| Parecer final | **APROVADO COM RESSALVAS** |

---

## 1. Resumo executivo

A auditoria **não encontrou nenhum risco P0** e **nenhuma vulnerabilidade de
segurança aberta**. O contrato de segurança do ANPEREZ Condomínios está
sólido e comprovado por medição direta no banco local:

- **0 tabelas** de negócio sem `enable row level security` **e** `force row
  level security`;
- **30 funções** `SECURITY DEFINER`, **todas** com owner `app_owner`, **todas**
  com `search_path` fixo e **nenhuma** executável por `PUBLIC` ou `anon`;
- **0 objetos** com `EXECUTE`/`SELECT` para `PUBLIC`;
- **18 views**, todas com `security_barrier = true`, sem `anon` e sem `PUBLIC`;
- **apenas 1 tabela** com `SELECT` para `authenticated` (`perfis`, o próprio
  perfil) — nenhuma tabela de detalhe é legível pelo papel autenticado;
- isolamento entre condomínios **comprovado** por execução com o JWT de cada
  persona (`42501` para condomínio alheio; 0 linhas para o outro).

O **Gate C pode começar**. As ressalvas (3 itens P1) são **procedurais e de
contrato**, não de segurança:

1. O **checklist de aceite** do `DEPLOY_REMOTO.md` está desatualizado (fala em
   "21 migrations" e "6 verificações de drift T41–T46"; hoje são **13
   pendentes** e **22 verificações T41–T59**). Quem seguir o documento ao pé
   da letra pode "aceitar" o Gate C **sem** rodar o T51 (a regressão do F-01).
2. A coluna `tolerancia_centavos` é usada pelo backend como **reais** (fator
   100). Hoje não há dado gravado e o *fallback* 0,50 equivale a R$ 0,50 — mas o
   nome vai induzir erro quando a configuração por condomínio for exposta.
3. **Não existe rotina que crie a `config_visibilidade` junto com o
   condomínio** → um condomínio novo fica sem painel até o auditor configurar
   4 papéis (a falha é fechada, mas o *onboarding* depende de passo manual).

Foram registrados ainda **6 achados P2** e **5 P3** (melhorias). Nenhuma
alteração de arquivo de código, migration, dado ou configuração foi feita nesta
auditoria — as únicas escritas foram **este relatório** e **a entrada do
diário de bordo**.

---

## 2. Estado inicial do Git

```
branch   : main
HEAD     : ad2881cd0e0af1b157f9d059298cac356301a209
mensagem : "diario: registra a publicacao no GitHub (repositorio privado, main sanitizada)"
data     : 2026-11-13 13:31:14 -0300
commits  : 3
remote   : origin https://github.com/andreperez27/Anperez_condominios.git
```

| Situação | Quantidade |
|---|---|
| Arquivos modificados | 12 |
| Arquivos não rastreados | 44 |
| Total alterado | 56 |
| Migrations no repositório | **34** (21 no hospedado + **13 pendentes**) |
| Commits/pushes nesta auditoria | **0** |

**Nenhum commit, nenhum push, nenhum deploy.** O `HEAD` é o mesmo de antes da
Fase 1.3 (a árvore de trabalho é que carrega 56 arquivos alterados das fases
anteriores, nunca commitados).

---

## 3. Escopo e limitações

### 3.1 O que foi lido

`RELATORIO_FASE1_IMPLEMENTACAO.md`, `RELATORIO_FASE1_1_POS_AUDITORIA.md`,
`RELATORIO_FASE1_2_IMPLEMENTACAO.md`, `AUDITORIA_POS_IMPLEMENTACAO_FASE1_2.md`,
`RELATORIO_FASE1_3_IMPLEMENTACAO.md`, `RELATORIO_FASE1_3D_IMPLEMENTACAO.md`,
`DIAGNOSTICO_FASE1_3D.md`, `DEPLOY_REMOTO.md`, `RELATORIO_GATE_A_BACKUP_RESTAURACAO.md`,
`SEGURANCA_RLS.md`, `DIARIO_DE_BORDO.md` (Etapas 12–15) e **todas as 34
migrations**.

### 3.2 O que foi medido (no banco local)

- assinatura, retorno, owner, `SECURITY DEFINER`, `search_path` e o `GRANT`
  efetivo das **30 funções** de produção;
- `RLS`/`FORCE RLS` de **todas** as tabelas e as policies;
- o `GRANT` efetivo de `anon`/`authenticated`/`service_role`/`app_owner` em
  **todas** as tabelas e **todas** as views;
- `pg_default_acl` do schema `public`;
- o **histórico real do hospedado** (export data-only do Gate A) comparado,
  statement a statement, com os arquivos locais;
- a **lista de grants** do hospedado comparada com a que as migrations deixam
  após o push;
- o retorno funcional das RPCs e das views com o **JWT de cada persona**;
- o **plano de execução** do corpo de `fn_resumo` e os índices disponíveis.

### 3.3 Limitações (o que **não** foi verificável)

| Limitação | Consequência |
|---|---|
| Sem acesso ao Supabase hospedado (proibido nesta etapa) | O estado **atual** do hospedado é conhecido só pelo export do Gate A (14/11/2026 14:18). Se algo mudou no hospedado desde então, não é detectável aqui |
| O `statements` do histórico é um array `text[]` gravado pelo CLI | A comparação com os arquivos locais ignora o *split* em statements e os `;` — sem isso, 21 "divergências" artificiais |
| Sem GitHub Pages publicado | O comportamento do fallback 404, do PWA e do cache do CDN **não** foi observado em produção — só deduzido do artefato de build |
| Volume de dados de produção desconhecido | A projeção de desempenho (Auditoria E) é **estimativa**, medida sobre o fixture local (14 lançamentos) |

### 3.4 Confirmação de não-intervenção

Nenhum arquivo de código, migration, seed, bootstrap ou configuração foi
alterado. Nenhum SQL remoto, nenhum `db push` (nem `--dry-run`), nenhum
`migration repair`, nenhum bootstrap remoto, nenhuma alteração de dado, secret
ou variável de ambiente, nenhum deploy, nenhum commit ou push.

---

## 4. Auditoria das migrations (Auditoria A)

### 4.1 Ordem, dependências e execução limpa

As 34 migrations formam uma cadeia linear por número de versão, sem lacunas:
`00100`…`01900` (21, no hospedado) + `02000`…`02900` (13, pendentes). A
dependência de cada pendente, extraída do próprio DDL:

| # | Migration | Depende de | Verificado |
|---|---|---|---|
| 22 | `02000` RLS de `pendencias` | `00900` (a tabela) | ✅ |
| 23 | `02100` agregados com `coalesce` | `01800` (as views) | ✅ |
| 24 | `02200` policy de UPDATE do storage | `01500` | ✅ |
| 25 | `02300` privilégios do anon no storage | `01500` | ✅ |
| 26 | `02400` privilégios em `storage.buckets` | `01500`, `01600` | ✅ |
| 27 | `02450` fecha o `EXECUTE` de PUBLIC | `01400` | ✅ |
| 28 | `02500` integridade de tenant nas RPCs | `01400`, `01700` | ✅ |
| 29 | `02550` privilégios do `app_owner` (D5) | `01200`, `01400` | ✅ |
| 30 | `02600` critérios de conciliação | `00900`, `01000`, `01100` | ✅ |
| 31 | `02650` auditoria híbrida | `01000` | ✅ |
| 32 | `02700` estado da competência | `02600` | ✅ |
| 33 | `02800` `v_meus_condominios` | `01400` (`fn_condominios_do_usuario`) | ✅ |
| 34 | `02900` histórico + pendências | `02600`, `01000`, `01200` | ✅ |

**Nenhuma migration pendente referencia objeto criado por uma migration
posterior.** A cadeia aplica do zero em banco limpo (`supabase db reset` com
**34 migrations**, verificado na Fase 1.3D).

### 4.2 DDL por migration (extraído dos arquivos)

Todas as 13 pendentes são **idempotentes** (`create table if not exists`,
`create or replace function/view`, `drop policy if exists`, `on conflict do
nothing`). Exceção a registrar: `02000`, `02200`, `02300` e `02400` não têm
`if not exists`/`or replace` em toda linha — mas são reexecutáveis porque
usam `alter table ... enable row level security` (idempotente por natureza),
`drop policy if exists` + `create policy` e `revoke` (idempotente por
natureza). A bateria confirma: **"migrations reaplicadas sem mudar o estado
(idempotentes)"**.

### 4.3 Owners, grants e revokes

Medido no banco local (estado final, após as 34):

| Objeto | Owner | Grants | Revokes |
|---|---|---|---|
| 30 funções `SECURITY DEFINER` | **`app_owner`** (30/30) | `authenticated` (21) ou `postgres` (6) ou nenhum (3) | `public`, `anon`, `authenticated` — **explícito em todas** |
| 2 tabelas novas (`config_conciliacao`, `conciliacoes_historico`, `auditoria_tecnica`) | `app_owner` | `app_owner` apenas | `anon`/`authenticated` sem privilégio |
| 18 views | `app_owner` (14) / `postgres` (4 — as novas) | `authenticated SELECT` (18) | `public`, `anon`, `authenticated` (explícito) |
| schema `public` | — | `app_owner` só `USAGE` | `anon`, `authenticated`, `service_role`, `app_owner` **sem `CREATE`** (F-01 comprovado) |

### 4.4 Compatibilidade com as 21 migrations já no hospedado

Esta é a pergunta mais delicada do Gate C, e ela foi respondida **conferindo o
histórico real**, não a documentação. O export data-only do Gate A
(`07_migrations_history_data.sql`) traz o `statements` de cada versão como
array `text[]`. Comparando com os arquivos locais:

| Resultado | Quantidade |
|---|---|
| **Idênticos** (ignorando o *split* em statements e os `;`, que é o que o CLI faz) | **15 / 21** |
| DDL idêntico, **difere só em comentário** | **5 / 21** (`00100`, `00700`, `00800`, `00900`, `01100`) |
| **DDL diferente** | **1 / 21** (`01600` — a lista de grants; o local foi editado depois do push) |

Implicação avaliada: o `supabase db push` compara **números de versão**, não
conteúdo — as 21 registradas **não serão reaplicadas** e as 13 pendentes
aplicam normalmente sobre o estado hospedado. Nenhuma das diferenças é
semântica no DDL (o `01600` é a lista de grants, e a `01900` — já aplicada —
apaga a linha dela). **Rastreabilidade, porém, não é exata** → achado **A-06**
(P2).

### 4.5 A lista de grants: o hospedado já tem linhas que o local não tem

Verificação decisiva para o drift T42 (que é *full outer join* entre a lista e
as ACLs reais → detecta "falta" **e** "sobra"):

| Momento | Linhas na lista |
|---|---|
| Hospedado hoje (Gate A) | **16** (inclui `granularidade_ordem`; sem as 4 views novas; sem as 4 linhas de `storage`) |
| Após o push das 13 pendentes | **24** (16 + 4 views + 4 linhas de `storage`) |
| Local hoje | **23** (19 `public` + 4 `storage`) — **sem** `granularidade_ordem` |

O `granularidade_ordem` é a **única** linha em que os ambientes divergem: o
hospedado tem `GRANT SELECT ON public.granularidade_ordem TO authenticated` e a
linha correspondente na lista; o local **não tem nenhuma das duas** (o
`01600` local foi editado depois do push). Em **cada** ambiente a lista e a
ACL real concordam → **o T42 passa nos dois**. O achado **A-05** é de
divergência entre ambientes, não de falha.

### 4.6 Verificação específica da `02700` (emendada)

| Item da auditoria | Veredito |
|---|---|
| Alteração coerente com a versão anterior? | ✅ A emenda só acrescenta o bloco D5 (L606–610) e um comentário; o corpo da função, os revokes e a view não foram tocados |
| Ordem de criação correta? | ✅ `fn_reconciliar_competencia` (L56) → `fn_transicionar_pendencia` (L529) → revokes/grants (L595–600) → `grant create` (L606) → `alter owner` (L608) → `revoke create` (L610) → view (L622) → revoke/grant da view (L663–665) → lista de grants (L668) |
| Owners corretos? | ✅ `fn_transicionar_pendencia` agora tem owner **`app_owner`** (era `postgres`); medido no banco: `pg_get_userbyid(proowner) = app_owner` |
| Grants/revokes explícitos? | ✅ `revoke all ... from public, anon, authenticated` + `grant execute ... to authenticated` para as duas funções; `revoke all on public.v_conciliacao_detalhe from public, anon, authenticated` + `grant select ... to authenticated` |
| Dependência de objeto posterior? | ✅ Nenhuma — usa `conciliacoes`, `status_competencia`, `config_visibilidade`, `fn_e_membro` (todas de migrations anteriores) |
| Execução em banco limpo? | ✅ `supabase db reset` aplicou as 34 sem erro; a bateria roda verde (419 verificações) |

O bloco D5 é o mesmo das `02550` e `02650` (concede `CREATE`, transfere a
propriedade, revoga — na mesma transação). A falha da migration provoke
rollback da transação inteira.

### 4.7 Verificação específica da `02900`

| Verificação | Veredito |
|---|---|
| `v_conciliacao_historico` | ✅ `security_barrier = true`; filtro de tenant **interno** (`h.condominio_id in (select … fn_condominios_do_usuario())`); `observacao` e `responsavel` só para papel nominal; `txid` exposto (correlação); 21 colunas |
| `v_pendencias` | ✅ `security_barrier = true`; tenant interno; **espelha a policy da tabela** (o leitor não lê nada); `id` exposto (necessário à RPC); **sem** `unidade_id`, `lancamento_id`, `documento_id`, `duplicata_id`, `importacao_id`, `staging_referencia`, `descricao` |
| Grants | ✅ `revoke all … from public, anon, authenticated` + `grant select … to authenticated` nas duas; measured: `anon` **sem** acesso, `authenticated` com acesso |
| Acesso indireto às tabelas de detalhe | ✅ **Nenhum**: as views são o **único** caminho; `conciliacoes_historico` e `pendencias` seguem **sem** `GRANT` para `authenticated` (medido: `has_table_privilege('authenticated', …) = false`) |
| Compatibilidade com a RPC de transição | ✅ A `fn_transicionar_pendencia` recebe o `id` que a view expõe; o `status` devolvido é o mesmo enum (`status_pendencia`) que a view mostra |

### 4.8 Achados de Auditoria A

| ID | Achado | Prio | Bloqueia o Gate C |
|---|---|---|---|
| **A-05** | Ambiente local e hospedado divergem: o hospedado tem `GRANT SELECT ON granularidade_ordem TO authenticated` **e** a linha na lista; o local não tem nenhuma das duas. Ambos internamente consistentes (T42 passa nos dois), mas a divergência não é detectada pelo drift, que compara *dentro* de cada ambiente | P2 | Não |
| **A-06** | 6 dos 21 arquivos locais de migrations já aplicadas divergem do texto registrado no hospedado (5 só em comentário, 1 no DDL do `01600`). Sem impacto no push (o CLI compara versão), mas quebra a rastreabilidade "repo == hospedado" | P2 | Não |
| **A-03** | As 4 views novas têm owner `postgres`; as 14 anteriores têm `app_owner`. Equivalente em segurança (ambos com `BYPASSRLS`; o filtro de tenant é interno à view) | P3 | Não |
| **A-07** | A `02450` repete o bloco `alter default privileges … revoke execute / grant execute` duas vezes (idempotente, sem efeito) | P3 | Não |

---

## 5. Auditoria de segurança (Auditoria B)

### 5.1 RLS e FORCE RLS

**0 tabelas** de negócio sem `ENABLE RLS` **ou** sem `FORCE RLS` (medido sobre
todas as tabelas de `public`). `config_visibilidade` tem as duas, com policies
`config_visibilidade_leitura`/`_escrita` restritas ao auditor.

### 5.2 Acesso efetivo por papel

| Papel | Tabelas de detalhe | Views | Funções | `CREATE` no schema |
|---|---|---|---|---|
| `anon` | **nenhuma** | **nenhuma** | **nenhuma** (0 de 30) | ❌ |
| `authenticated` | **1** (`perfis`, o próprio perfil) | 18 (todas com barreira) | 21 (as de leitura/operação) | ❌ |
| `service_role` | padrão da plataforma | — | herdado do default | ❌ |
| `app_owner` | `BYPASSRLS`, sem login | — | owner de 30 funções | ❌ (só `USAGE`) |

`anon` e `PUBLIC` **não têm nenhum privilégio** em `public` (verificado por
`has_*_privilege` em todas as tabelas e funções, e pelo T43/T43b da bateria).

### 5.3 `SECURITY DEFINER`, owner e `search_path`

- **30/30** funções privileged: owner `app_owner`, `SECURITY DEFINER`,
  `search_path` fixo (`set search_path = public, auth, extensions, pg_temp`).
- **0** funções `SECURITY DEFINER` sem `search_path` fixo.
- **0** funções executáveis por `PUBLIC`.

### 5.4 Isolamento entre condomínios (medição por persona)

| Cenário | Resultado medido |
|---|---|
| `fn_resumo` com condomínio alheio | `42501 — sem acesso ao condominio …` |
| `fn_reconciliar_competencia` por leitor/síndico | `42501 — somente auditor reconcilia` |
| `fn_transicionar_pendencia` por leitor | `42501 — somente auditor transiciona pendencia` |
| Auditor do A transicionando pendência **do B** | `42501` — **a mesma mensagem** de uma pendência inexistente (anti-enumeração preservada) |
| Leitor do B lendo `v_conciliacao_historico` do A | **0 linhas** |
| Auditor do A lendo `v_pendencias` do B | **0 linhas** |
| `v_meus_condominios` do leitor do B | só o condomínio B |

### 5.5 Vazamento por views

Todas as 18 views têm `security_barrier = true` e filtro de tenant interno.
As 4 views novas foram auditadas coluna a coluna (§4.7). A `v_serie_historica`
tem **gate de granularidade** (só devolve linhas para quem pode ver `rubrica`
ou mais fino) — é o que impede o leitor de ver o saldo acumulado.

### 5.6 Proteção das operações de conciliação e de pendência

- `fn_reconciliar_competencia` verifica o papel **antes** da existência do
  registro (anti-enumeração) e só o **auditor do condomínio da competência**.
- `fn_transicionar_pendencia` idem, com `42501` indistinguível entre
  "inexistente" e "de outro condomínio".
- Nenhuma das duas tem escrita direta autorizada: quem escreve é a função
  `SECURITY DEFINER` (owner `app_owner`), com trilha em `auditoria_log`.

### 5.7 Observação sobre `config_visibilidade` (não é falha)

`fn_atualizar_visibilidade` permite ao **auditor** alterar a granularidade e o
limiar de um papel (inclusive do leitor). Isso é **por design** (D3: a política
é do condomínio) e **não abre o detalhe**: `fn_lancamentos` — a única função
que devolve lançamento — tem uma **checagem de papel fixa** (auditor/síndico/
conselho), independente da granularidade. O efeito da configuração é sobre os
**agregados** (granularidade e limiar). Fica registrado como observação, não
como achado.

### 5.8 Achados de Auditoria B

**Nenhum achado de segurança nesta auditoria.** O único item é o F-06 já
documentado (o `service_role` herda o default da plataforma) — verificado
como **informativo** pelo T59, exatamente como a Fase 1.3 decidiu.

---

## 6. Auditoria do contrato financeiro (Auditoria C)

### 6.1 C1 — Tolerância: a discrepância de unidade é **real** e confirmada

| Camada | O que foi medido |
|---|---|
| **Armazenamento** | `config_coniliacao.tolerancia_centavos numeric(6,2) NOT NULL DEFAULT 0.50` — o **nome** diz "centavos" |
| **Uso (comparações)** | `v_tol` entra em `abs(diferença) <= v_tol` (3 lugares) e em `abs(saldo − (saldo_anterior + créditos − débitos)) <= v_tol`. As diferenças e os saldos são `numeric` **em reais** → a comparação é **em reais** |
| **Gravação no histórico** | `conciliacoes_historico.tolerancia numeric(6,2)` recebe o **mesmo** `v_tol` (reais) — a inconsistência de unidade está ** propagada ao histórico** |
| **Frontend** | A tela mostra a **tolerância efetiva** que a view devolve, formatada como **R$** (`moeda(0.50)` → "R$ 0,50"). **Nenhuma conversão** é feita no front (o front não converte centavos) |
| **Comportamento da RPC** | `fn_reconciliar_competencia` lê `coalesce(cc.tolerancia_centavos, 0.50)` e compara em reais. O `fallback` 0,50 = **R$ 0,50** |
| **Fator 100 — risco** | Se alguém cadastrar `50` acreditando "centavos" (R$ 0,50), o sistemaHINGIRÁ **R$ 50,00** de tolerância: umFunds divergente de até R$ 50 passaria como "conciliado". É um erro **100× mais permissivo** |
| **Compatibilidade com o existente** | **Nenhuma linha** em `config_conciliacao` (a tabela está vazia) e **nenhuma** linha de `conciliacoes_historico` com tolerância gravada no estado local atual → **zero dado em risco**. Todos os registros históricos que vierem a existir gravam `v_tol` (reais), o que torna a interpretação futura inequívoca **se** a coluna for lida como reais |

**Exemplos numéricos** (comparação `abs(dif) <= 0.50`, que é a semântica
efetiva):

| Diferença | Com a semântica atual (0,50 = R$ 0,50) | Se fosse lida como centavos (0,50 = R$ 0,005) |
|---|---|---|
| **R$ 0,50** | **dentro** da tolerância → conciliado | fora → divergente |
| **R$ 1,00** | fora → divergente | fora → divergente |
| **R$ 10,00** | fora → divergente | fora → divergente |

Ou seja: a ambiguidade **só muda o resultado na faixa de R$ 0,01 a R$ 0,50** —
e apenas na direção de "dentro" quando o valor é exatamente R$ 0,50. Com
valores grandes (R$ 1,00 e R$ 10,00) as duas leituras coincidem. Ainda assim,
o **risco real** é o oposto: um valor **configurado** como `50` (pensando em
centavos) amplia a tolerância 100×.

**Achado C-01 (P1)** — não bloqueia o Gate C (não há configuração gravada nem
dado histórico em risco; o *fallback* 0,50 corresponde ao valor pretendido,
R$ 0,50), mas **precisa ser decidido antes de expor a configuração por
condomínio**: renomear a coluna para `tolerancia_reais` (mudança de contrato,
quebra o histórico) ou documentar o nome como "centavos" por convenção e
gravá-la em centavos de verdade (que exige converter a leitura e a gravação —
impacto no histórico já gravado).

### 6.2 C2 — Transferências internas

| Verificação | Resultado medido |
|---|---|
| As duas pontas entram em créditos/debitos? | **Sim**: a transferência confirmada tem origem = débito R$ 50,00 e destino = crédito R$ 50,00; ambos entram no agregado |
| O **resultado** é distorcido? | **Não**: `credito_das_destinos = 50,00` e `debito_das_origens = 50,00` → efeito líquido **0**; `resultado = creditos − debitos` ✓ |
| O frontend soma transferência em receita/despesa? | **Não**: a `v_resultado_liquido` expõe `transferencias_pendentes` e `transferencias_confirmadas` em **colunas separadas**, e o painel as mostra em **indicador próprio** ("Transferências internas"), fora de "Receitas"/"Despesas" |
| Ficam disponíveis? | **Sim**, nas duas colunas da view (0 pendentes / R$ 50,00 confirmadas no estado local) |
| Bruto × líquido | **Iguais** (1.080,00 / 50,00 nos dois) — a view "líquido" **não subtrai** a transferência; ela a **exibe** |

**Achado C-02 (P2)** — os **totais brutos** de receitas e despesas incluem as
duas pontas da transferência interna (o líquido não). O painel não pode
excluí-las sem somar no cliente (proibido pela arquitetura). O rótulo atual
("Receitas") não diz isso. **Recomendação**: rotular como "Receitas (movimentos
do período)" e/ou, em fase posterior, criar no backend um agregado
`creditos_sem_transferencias` (não implementado nesta auditoria).

### 6.3 C3 — Conciliação

| Verificação | Evidência |
|---|---|
| Comparação entre fontes | `fn_reconciliar_competencia` escolhe a fonte mais recente de extrato e de balancete da competência e compara **por item** (`extrato_rub` × `balancete_rub`), com o máximo de diferença por item (`v_max_dif_item`) |
| Diferenças por fundo | `v_conciliacao_detalhe`: BENFEITORIAS `conciliado` (0,00 / 0,00); CONTA CONDOMÍNIO `divergente` (−R$ 50,00 / R$ 0,00) |
| Tolerância efetiva | `tolerancia_centavos = 0.50` (R$ 0,50) devolvida pela view |
| Estados da competência | `status_competencia` por fonte: `extrato → importado`; `balancete → sem_fonte` (o estado da conciliação) |
| Transições permitidas | `fn_transicionar_pendencia` aceita `em_analise`, `resolvida`, `ignorada` — e **recusa** qualquer outra (`42501`) |
| Histórico *append-only* | `conciliacoes_historico` recebe uma linha por fundo e por execução; verificado com `txid` e `criado_em` (a re-execução **acrescenta**, não substitui) |
| Fundos sem fonte | Status `sem_fonte` com a observação explicando **qual** fonte falta ("falta extrato da competencia/fundo") — e a tela mostra "—" no lugar de 0 |
| Bloqueio de promoção indevida | A promoção exige: todos os fundos `conciliado`/`nao_aplicavel` **e** nenhuma pendência de divergência aberta |
| Rebaixamento após nova divergência | Implementado na `02700` (o bloco de estado grava `importado` quando há divergência) — validado pelo teste 16 (T3) |

**Achados de Auditoria C**: C-01 (P1) e C-02 (P2), acima.

---

## 7. Análise de `config_visibilidade` (Auditoria D)

### 7.1 Estrutura

```
config_visibilidade
  condominio_id            uuid    NOT NULL  FK → condominios(id) ON DELETE CASCADE
  papel                    papel_membro NOT NULL
  granularidade_max        text    NOT NULL  FK → granularidade_ordem(granularidade)
  limiar_minimo_unidades   integer NOT NULL  DEFAULT 5   CHECK (>= 0)
  bloqueia_unidade         boolean NOT NULL  DEFAULT true
  atualizado_em            timestamptz NOT NULL DEFAULT now()
  atualizado_por           uuid    FK → perfis(id)
  PRIMARY KEY (condominio_id, papel)
```

### 7.2 Como é consultada

| Consumidor | Uso |
|---|---|
| `fn_resumo` | `join fn_papeis_do_usuario(cond) on papel` → a **granularidade máxima** (a mais fina entre os papéis do usuário); se não houver linha → `v_gran_max IS NULL` → **`42501 — sem politica de visibilidade no condominio`** |
| `fn_resumo` | `max(cv.limiar_minimo_unidades)` entre os papéis do usuário (o **mais permissivo** vence) → células com menos unidades que o limiar são suprimidas (`creditos`/`debitos` = `NULL` + `suprimido = true`) |
| `v_resumo_competencia_fundo` / `_rubrica`, `v_resultado_liquido` | o **limiar** (célula pequena → `NULL`) |
| `v_resumo_competencia_rubrica`, `v_serie_historica` | o **gate de granularidade** (sem linha para quem não pode ver `rubrica`) |

### 7.3 Existe rotina de inicialização?

**Não.** Medido: **0 triggers** em `condominios`, `membros` e `perfis`; **0
funções** que criem condomínio. O único caminho de escrita é
`fn_atualizar_visibilidade(p_condominio_id, p_papel, p_granularidade_max, p_limiar)`:

- exige **auditor** do condomínio (`42501` caso contrário);
- valida a granularidade contra `granularidade_ordem` (`22023` se desconhecida);
- grava com `on conflict (condominio_id, papel) do update` (idempotente);
- registra em `auditoria_log`.

### 7.4 A criação de um condomínio garante a configuração?

**Não.** Estado medido:

| Condomínio | Linhas de `config_visibilidade` | Membros | Consequência |
|---|---|---|---|
| Condominio Residencial Exemplo (A) | **4** (um por papel) | 4 | painel e conciliação funcionam |
| Condominio Residencial de Testes B | **0** | 2 | `fn_resumo` → `42501`; o painel mostra o erro "Este condomínio ainda não tem política de visibilidade configurada" |

### 7.5 A ausência causa falha controlada?

**Sim — fechada.** O `fn_resumo` recusa (`42501`); as views que dependem do
limiar devolvem **zero linhas** (o `left join` sem linha de política); o
usuário **não** recebe dado parcial nem permissão indevida. Não há caminho em
que a falta de configuração **conceda** acesso.

### 7.6 Risco de permissões incorretas quando a configuração não existe

**Nenhum risco de abertura.** O pior caso é o **fechamento**: um condomínio
sem política fica **sem painel** (usuário legítimo é impedido). E, como
`fn_lancamentos` tem checagem de papel **fixa**, nem a granularidade
configurada abre o detalhe.

O risco residual é de **exposição indevida** se a configuração existir para
**alguns** papéis e o usuário tiver um papel sem linha: o `join` com
`fn_papeis_do_usuario` não produz linha → `v_gran_max IS NULL` → recusa
(fechado, não aberto) ✓.

### 7.7 Recomendação arquitetural (não implementada)

Para que **todo** condomínio nasça com política, sem depender de passo manual:

**Opção A (recomendada) — trigger de `INSERT` em `condominios`:**

```sql
create or replace function public.fn_inicializar_visibilidade()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  insert into public.config_visibilidade (condominio_id, papel, granularidade_max,
                                          limiar_minimo_unidades, bloqueia_unidade)
  select new.id, p.papel, 'fundo', 5, true
    from unnest(enum_range(null::public.papel_membro)) p(papel)
   where p.papel <> 'admin_plataforma'
  on conflict do nothing;
  return new;
end $$;
```

- herda o padrão de owner (`app_owner`), `search_path` fixo, revoke triplo;
- dispara **automaticamente** → nenhum condomínio nasce sem política;
- mantém a **falha fechada** (o `fn_resumo` já recusa enquanto não houver
  linha);
- o auditor continua podendo ajustar depois por `fn_atualizar_visibilidade`.

**Opção B — RPC `fn_criar_condominio(...)`**, que cria condomínio + política
+membros numa transação (mais explícito, mas exige mudar o caminho de
criação de condomínio, que hoje é manual).

**Opção C — manter como está** e tornar a inicialização parte do **checklist**
de criação de condomínio (mais barata, mas depende de disciplina humana).

**Achado D-01 (P1)** — o item 7.4 é a causa raiz; o *fail-closed* já mitiga o
risco de segurança, mas o produto continua sem painel até a configuração ser
feita.

---

## 8. Análise de desempenho (Auditoria E)

### 8.1 O que `fn_resumo` faz, medido

- **1 chamada** por carga do painel (medido em `acesso_log`: `fn_resumo` = 1
  chamada) — **sem N+1**.
- O corpo agrega **todos** os lançamentos ativos do condomínio, com `left join`
  em `lancamento_rubrica` e agrupamento por competência/fundo/rubrica/unidade.
- **Volume no estado local**: 14 lançamentos, 2 fundos, 1 competência, 11
  unidades → a RPC devolve **2 linhas**.
- **Plano medido** (`EXPLAIN ANALYZE`): `Hash Left Join` + `Seq Scan` em
  `lancamentos` (14 linhas — o planeador escolhe seq scan por tabela
  minúscula). Com dados reais, o filtro por `condominio_id` usará
  `ix_lancamentos_comp_fundo (condominio_id, competencia_id, fundo_id)`.

### 8.2 O problema

`fn_resumo` **não tem filtro de período**: `p_competencia_id = NULL` traz
**todas** as competências do condomínio. O custo cresce **linearmente com o
histórico**. Projeção para um condomínio real (200 unidades × 12 meses ×
~8 lançamentos/unidade/mês ≈ **19.200 lançamentos**):

| Cenário | Competências | Linhas devolvidas | JSON ≈ |
|---|---|---|---|
| 1 ano de histórico | 12 | 15 fundos × 12 = **180** | ~25 kB |
| 5 anos | 60 | 15 × 60 = **900** | ~120 kB |
| 10 anos | 120 | 15 × 120 = **1.800** | ~250 kB |

O impacto é **no volume transferido e no tempo de agregação**, não no número
de chamadas (1 por carga).

### 8.3 Alternativas (comparadas — nenhuma implementada)

| # | Alternativa | Vantagem | Risco | Impacto no contrato |
|---|---|---|---|---|
| **1** | **Parâmetros de período na RPC** (`p_competencia_de`/`p_competencia_ate`) | Menos linhas e menos agregação; reusa a função já auditada | Acoplamento do front ao formato de período; o `null` continua significando "tudo" | **Mudança de assinatura** (com default = hoje, mantém compatibilidade) |
| **2** | **RPC específica para o painel** (`fn_painel(cond, de, ate, granularidade)`) | Cada tela tem o contrato que precisa; sem poluir a `fn_resumo` | Duas funções com regra parecida (risco de divergirem) | Nova função → cobertura, grants, lista, auditoria estática, teste |
| **3** | **View pré-agregada** (`v_resumo_12m`) | Sem RPC; o planeador faz o filtro | Não respeita a granularidade por papel (a view só aplica o limiar — exatamente o problema **D2** que a `fn_resumo` resolveu) | Quebraria a garantia de papel do painel |
| **4** | **Paginação / carregamento incremental** no front | Baixa a primeira carga | Não resolve a agregação no banco (o trabalho continua sendo o mesmo); complexidade no front | Nenhum no backend; mais complexidade no front |

**Recomendação**: a **Opção 1** (parâmetros opcionais de período na `fn_resumo`,
com `NULL` = hoje) é a de menor risco e maior benefício; a Opção 2 é a melhor
se o painel precisar de formatos diferentes (saldo acumulado, evolução de 12
meses, competência selecionada). A Opção 3 está **descartada** (quebraria a
granularidade por papel). A Opção 4 é complementar, não alternativa.

**Achado E-01 (P2)** — não bloqueia o Gate C (o volume atual é irrisório e a
RPC escala linearmente até dezenas de milhares de lançamentos).

---

## 9. Auditoria do frontend (Auditoria F)

### 9.1 Preparação para o GitHub Pages

| Item | Estado | Evidência |
|---|---|---|
| `base` do Vite | ✅ `/Anperez_condominios/` em produção, `/` em desenvolvimento | `front/vite.config.js` L13–14 |
| `basename` do Router | ✅ `/Anperez_condominios` em produção | `front/src/lib/rotas.js` L11–16 (`REPO` + `import.meta.env.PROD`) — **mesma constante** do `base` |
| Rotas internas | ✅ 16 módulos, 5 grupos, uma fonte de verdade (`lib/rotas.js`) | verificado |
| **Fallback de navegação** | ❌ **AUSENTE** — não há `404.html` em `front/public/` | GitHub Pages serve o 404 do site em rota desconhecida → **um link profundo recarregado (`/Anperez_condominios/controle/conciliacao`) dá 404** |
| Service Worker | ❌ **ausente** | sem cache, sem offline, sem controle de versão |
| PWA | ⚠️ o manifesto existe (`start_url`/`scope` relativos `./` ✓, `theme_color` ✓, `lang: pt-BR` ✓) mas **sem SW** o "instalável" é parcial | `front/public/manifest.webmanifest` |
| Atualização de versão | ⚠️ sem SW, depende do cache do CDN do GitHub Pages (que é agressivo) | — |
| Sessão e autenticação | ✅ `supabase-js` persiste em `localStorage` (`sb-<ref>-auth-token`), funciona em subdiretório | verificado em execução local |
| Segredos no bundle | ✅ **nenhum** — 1 JWT com `role=anon` (pública por natureza); 0 `service_role`; 0 `sb_secret_` | varredura do `dist/` |
| Divisão de código | ✅ `index` 27 kB + `react` 257 kB + `supabase` 216 kB + `Dashboard` 13,8 kB + `Conciliacao` 11,2 kB (rotas com `React.lazy`) | build de produção |
| Móveis | ✅ layout de 390 px verificado (menu sobreposto com *backdrop*, indicadores em 2 colunas) | captura de execução local |

### 9.2 Recomendação de *code splitting*

O bundle inicial baixa `index` (27 kB) + `react` (257 kB) + `supabase`
(216 kB) ≈ **500 kB** (≈146 kB gzip). Duas palancas:

1. **`supabase-js` carrega o `RealtimeClient` (WebSocket) que o app não usa** —
   confirmado por varredura do chunk (`RealtimeClient`, `WebSocket`). Se a
   aplicação não pretende tempo real (hoje não há), dá para reduzir esse chunk
   substancialmente usando um cliente HTTP enxuto para o PostgREST + o Auth.
2. **`react` (257 kB)** é majoritariamente `react-dom` (o renderizador) — não dá
   para reduzir sem trocar de biblioteca de renderização. Alternativa menor:
   carregar o `supabase-js` **em paralelo** (já é um chunk separado) e adiar o
   `Dashboard`/`Conciliacao` (já é `React.lazy`).

**Achados**: **F-01 (P1, não bloqueia o Gate C — bloqueia a publicação do
front)**: falta o `404.html` de fallback. **F-02 (P3)**: sem service worker.
**F-03 (P3)**: `front/public/logo.png` (1,6 MB) é publicado e não é usado pelo
app. **F-04 (P3)**: `RealtimeClient` no bundle sem uso.

---

## 10. Revisão documental do Gate C (Auditoria G)

### 10.1 Backup e restauração

| Item | Estado | Evidência |
|---|---|---|
| Localização | ✅ `G:\Anperez_Backups\gate_a_20261114_141744\` | 8 artefatos + manifesto |
| Checksums | ✅ **reconferidos agora: 8/8 íntegros** (SHA-256) | `MANIFESTO_SHA256.csv` |
| Limitações de cobertura | ✅ documentadas (§4.9 do `DEPLOY_REMOTO`): Auth/usuários, arquivos do Storage, Vault/secrets, chaves de API e configurações fora do PostgreSQL **não** são cobertos | tabela da §4.9 |
| Procedimento de restauração | ✅ reproduzível, com os pré-requisitos descobertos no ensaio (owner com `CREATE`, `app_owner` com `CREATE` no schema, stub de `auth.users`) | §4.9 |
| Ensaio | ✅ restaurado num container descartável, com conferência objeto a objeto | `RELATORIO_GATE_A_BACKUP_RESTAURACAO.md` |

### 10.2 O procedimento do Gate C está coerente com o Gate A?

**Em parte.** O que está correto:

- o histórico real (21 versões) e o estado do hospedado (§0.2);
- a contagem de pendentes — **corrigida para 13** com a `02900` (as três
  ocorrências: §0.2, §4.2, §4.4.1);
- o `db push` **sem** `--include-all` e **sem** `migration repair` às cegas;
- o bootstrap do `app_owner` (§3.2) e o padrão D5 dos privilégios temporários;
- o drift remoto (§5.1) e o e2e (§5.3);
- os critérios de interrupção ("se o dry-run listar outra contagem, **pare**");
- a ordem de aplicação e a nota de falha parcial (§4.4).

**O que está desatualizado** (achado **G-01, P1**):

| Onde | Diz | Realidade |
|---|---|---|
| §5.1 (tabela do drift) | "**O que ele verifica (T41–T46)**" — 6 verificações | **22 verificações (T41–T59)**; o arquivo `05_drift_grants_remoto.sql` **já contém** T47–T59, mas o texto não os descreve |
| §5.4 (checklist de aceite) | "aplicou as **21** migrations" | **13 pendentes** (34 no total) |
| §5.4 | "As **6** verificações de drift de grants verdes (T41–T46)" | **22** (T41–T59) |

**Impacto**: quem seguir o documento ao pé da letra executa o arquivo certo
(§5.1 manda colar `05_drift_grants_remoto.sql` **inteiro** — que já tem
T51–T59), mas o **critério de aceite** (§5.4) seria considerado satisfeito com
apenas 6 verificações — **sem** o T51 (a regressão do F-01: `app_owner` com
`CREATE` permanente) e sem T52–T58 (o estado da Fase 1.2). **Não bloqueia a
execução técnica; bloqueia a completude do procedimento.**

### 10.3 As 13 pendentes: a contagem está garantida?

**Não** — e o documento já exige a reconferência ("se listar 10, 12, 21 ou
qualquer outra contagem, **pare**"). O que esta auditoria acrescenta:

- as **13** versões pendentes estão **registradas** em §4.4.1, com dependências;
- todas as 4 que inserem na lista de grants usam `on conflict … do nothing`
  → **idempotentes** contra a lista que já existe no hospedado;
- o **efeito na lista** foi simulado: hospedado 16 → **24** linhas após o push
  (16 + 4 views + 4 linhas de `storage`), contra 23 no local — a diferença é
  a linha `granularidade_ordem` (**A-05**), que **não** quebra o T42.

**Critérios de interrupção** (o que precisa ser verificado antes, durante e
depois de uma futura operação remota):

| Momento | Verificação | Critério de parada |
|---|---|---|
| **Antes** | `supabase status`/`migration list --linked`; dry-run | listar ≠ 13 → **parar** |
| **Antes** | backup novo (o do Gate A é de 14/11 14:18; se o hospedado mudou desde então, ele **não** representa o estado atual) | checksum diferente do esperado → **parar** |
| **Antes** | bootstrap remoto (F-01) executado e conferido | `app_owner` ainda com `CREATE` → **parar** |
| **Durante** | cada migration aplicada sem erro; o CLI retoma da próxima em caso de falha | erro em qualquer migration → **parar**, avaliar rollback (§4.9) |
| **Depois** | drift remoto T41–T59 (22 verificações) | qualquer falha → **parar** e reavaliar |
| **Depois** | `select count(*) from public.lancamentos` = 0; nenhum condomínio de teste; `config_grants_permitidos` com as 24 linhas esperadas | ≠ 0 → **parar** |
| **Depois** | e2e com usuários reais (§5.3) + limpeza (§5.3.5) | qualquer falha → **parar** |

**Plano de recuperação**: o §4.4 registra que uma falha no meio deixa o banco
parcial e que o CLI retoma; o §4.9 traz o backup e o procedimento de
restauração. **Falta no documento** uma frase explícita de **quando** restaurar
(o critério de "restaurar o backup" vs. "corrigir a migration e retomar") —
recomendação de melhoria (P3).

---

## 11. Tabela consolidada de achados

| ID | Prio | Descrição | Evidência | Arquivo / objeto | Consequência | Recomendação | Bloqueia o Gate C? |
|---|---|---|---|---|---|---|---|
| **G-01** | **P1** | Checklist de aceite e tabela do drift desatualizados: "21 migrations" e "6 verificações (T41–T46)" | `DEPLOY_REMOTO.md` §5.1 e §5.4 | `docs/DEPLOY_REMOTO.md` | O Gate C pode ser "aceito" sem rodar T51–T59 (o T51 detecta a regressão do F-01) | Atualizar §5.1 (22 verificações) e §5.4 (13 pendentes / 34 total) | **Não** (procedural) |
| **C-01** | **P1** | `tolerancia_centavos` é usada como **reais** (fator 100) | `v_tol` comparado com `abs(diferença)` em 3 pontos; `numeric(6,2) DEFAULT 0.50` | `02600`, `02700`, `config_conciliacao` | Um valor configurado como `50` (pensando em centavos) amplia a tolerância 100× | Decidir antes de expor a configuração: renomear (quebra o histórico) ou assumir "reais" e documentar | **Não** (nenhum dado gravado) |
| **D-01** | **P1** | Não há rotina que crie a `config_visibilidade` junto com o condomínio | 0 triggers em `condominios`/`membros`/`perfis`; 0 funções que criem condomínio; B tem 0 linhas e 2 membros | `config_visibilidade`, `fn_atualizar_visibilidade` | Condomínio novo fica sem painel até 4 chamadas manuais do auditor (a falha é fechada, mas o produto não funciona) | Trigger de `INSERT` em `condominios` (Opção A da §7.7) ou RPC `fn_criar_condominio` | **Não** (mas é pré-requisito do onboarding real) |
| **C-02** | P2 | Totais brutos de receitas/despesas incluem as duas pontas da transferência interna (o líquido não) | medido: origem = débito 50,00 / destino = crédito 50,00; bruto = líquido = 1.080/50 | `v_resultado_liquido`, painel | O rótulo "Receitas" não diz que inclui transferência | Rotular ("movimentos do período") ou criar agregado sem transferências no backend | Não |
| **E-01** | P2 | `fn_resumo` não tem filtro de período: agrega toda a história em 1 chamada | 1 chamada por painel (sem N+1); projeção: 900 linhas / ~120 kB em 5 anos | `fn_resumo` | Volume transferido e tempo de agregação crescem linearmente | Parâmetros opcionais de período na RPC (Opção 1 da §8.3) | Não |
| **A-05** | P2 | Local e hospedado divergem em 1 grant (`granularidade_ordem`) | hospedado: `GRANT SELECT … TO authenticated` + linha na lista; local: nenhum dos dois | `config_grants_permitidos`, `granularidade_ordem` | Os ambientes não são idênticos; o drift (que compara dentro de cada ambiente) não vê | Documentar; decidir se o local deve recriar o estado do hospedado | Não |
| **A-06** | P2 | 6 dos 21 arquivos locais de migrations aplicadas divergem do texto hospedado | 15 idênticos, 5 só em comentário, 1 no DDL (`01600`) | `supabase/migrations/00100`…`01900` | "repo == hospedado" não é literalmente verdade | Registrar no `DEPLOY_REMOTO.md` | Não |
| **F-01** | P1 | Não há `404.html` → link profundo recarregado dá 404 no GitHub Pages | `front/public/` = favicon, manifest, logo | `front/public/` | A navegação por URL da SPA quebra no refresh | Gerar `404.html` que redireciona para o `index.html` preservando o caminho | **Não** (bloqueia a publicação do front) |
| **A-03** | P3 | As 4 views novas têm owner `postgres` (as 14 anteriores, `app_owner`) | medido em `pg_class.relowner` | `02700`, `02800`, `02900` | Nenhuma (equivalência de segurança) | Uniformizar o owner | Não |
| **A-07** | P3 | Bloco `alter default privileges` repetido na `02450` | L75–79 e L87–91 | `02450` | Nenhuma (idempotente) | Remover a duplicata | Não |
| **F-02** | P3 | Sem service worker: sem offline e sem controle de versão de cache | nenhum `sw.js` no repositório | `front/` | A "instalabilidade" é parcial (coerente com o §7.6 do `DEPLOY_REMOTO`, que declara a PWA desativada) | Avaliar quando houver PWA de verdade | Não |
| **F-03** | P3 | `front/public/logo.png` (1,6 MB) publicado e não usado pelo app | listagem de `front/public` | `front/public/logo.png` | Peso do artefato publicado | Mover para fora de `public/` ou otimizar | Não |
| **F-04** | P3 | O chunk `supabase` (216 kB) carrega o `RealtimeClient` (WebSocket) sem uso | varredura do chunk | `node_modules/@supabase` | ~1/3 do chunk é código morto | Cliente HTTP enxuto (PostgREST + Auth) | Não |
| **G-02** | P3 | O documento não diz **quando** restaurar o backup (vs. corrigir e retomar) | §4.4 e §4.9 | `DEPLOY_REMOTO.md` | Decisão sob pressão | Acrescentar o critério explícito | Não |

### 11.1 Classificação do que **não** é achado

| Item | Situação |
|---|---|
| Vazamento por view | **Não reproduzido** — nenhuma view expõe dado de outro condomínio (medido por persona) |
| Função executável por `PUBLIC`/`anon` | **Não reproduzido** — 0 de 30 |
| Tabela de detalhe legível pelo autenticado | **Não reproduzido** — apenas `perfis` (o próprio perfil) |
| Escalada via `config_visibilidade` | **Não reproduzido** — `fn_lancamentos` tem checagem de papel fixa |
| Risco do `service_role` | **Confirmado como conhecido e aceito** (F-06 da Fase 1.2): herdado do default da plataforma, verificado de forma informativa pelo T59 |
| Execução das migrations em banco limpo | **Confirmado** — 34 migrations, `db reset` OK, 419/419 verde |

---

## 12. Correções obrigatórias antes do Gate C

| Ordem | Ação | Arquivo | Achado |
|---|---|---|---|
| 1 | Atualizar a §5.1 (22 verificações: T41–T59) e a §5.4 (13 pendentes / 34 total; checklist com T51–T59) do `DEPLOY_REMOTO.md` | `docs/DEPLOY_REMOTO.md` | G-01 |
| 2 | Decidir a semântica da tolerância (renomear a coluna **ou** documentar "reais" e converter a leitura/gravação) antes de expor a configuração por condomínio | `02600`/`02700` + nova migration | C-01 |
| 3 | Criar a rotina de inicialização da `config_visibilidade` (trigger em `condominios` ou RPC de criação) | nova migration | D-01 |
| 4 | Gerar o `404.html` de fallback do GitHub Pages (para a publicação do front, não para o Gate C) | `front/public/404.html` | F-01 |

**Nenhuma delas é pré-requisito técnico para o `db push`**: as 13 pendentes são
independentes, idempotentes e já foram validadas em banco limpo. As ações 1–3
são de **procedimento e de contrato**; a 4 é de **publicação**.

---

## 13. Melhorias que podem ficar para fases posteriores

| Achado | Melhoria |
|---|---|
| C-02 | Agregado no backend sem transferências (ou rótulo mais preciso no painel) |
| E-01 | Filtro de período na `fn_resumo` (ou RPC específica do painel) |
| A-05 | Reconciliar o estado do `granularidade_ordem` entre local e hospedado |
| A-06 | Registrar no `DEPLOY_REMOTO.md` que 6 arquivos locais divergem do histórico hospedado (só comentários + a lista de grants) |
| A-03 | Uniformizar o owner das views (`app_owner`) |
| A-07 | Remover o bloco duplicado da `02450` |
| F-02 | Service worker + estratégia de atualização de versão |
| F-03 | Tirar o `logo.png` de 1,6 MB do `public/` |
| F-04 | Cliente HTTP enxuto (sem `RealtimeClient`) |
| G-02 | Critério explícito de "restaurar o backup" vs. "corrigir e retomar" |

---

## 14. Parecer final

# APROVADO COM RESSALVAS

**Aprovado** porque: as 34 migrations formam uma cadeia coerente, idempotente
e executável do zero; o histórico real do hospedado foi conferido statement a
statement contra os arquivos locais (15 idênticos, 5 só em comentário, 1
divergência de DDL sem efeito no push); o contrato de segurança foi medido e
está **sem nenhum achado**; o isolamento entre condomínios foi comprovado por
execução com o JWT de cada persona; o backup do Gate A foi reconferido
**8/8 íntegro**; e as 13 pendentes estão tecnicamente prontas — nenhuma
correção é pré-requisito para o `db push`.

**Com ressalvas** porque três itens P1 precisam de decisão antes do Gate C
ser executado com o procedimento atual: o **checklist de aceite** (§5.4) pode
ser considerado satisfeito **sem** as verificações T51–T59 — o que retiraria do
Gate C justamente a checagem da regressão do F-01; a **tolerância** tem nome
e semântica divergentes (fator 100), o que induzirá erro no primeiro
condomínio que configurar o valor; e o **onboarding** de condomínio depende de
passo manual para a `config_visibilidade`.

### Resposta objetiva ao critério de conclusão

| # | Pergunta | Resposta |
|---|---|---|
| 1 | O banco local está coerente com as migrations? | **Sim** — 34 migrations aplicadas do zero, 419/419 verde, auditoria estática OK, encoding OK, idempotência OK |
| 2 | As 13 pendentes estão preparadas para aplicação? | **Sim** — ordem e dependências conferidas, idempotentes, sem dependência de objeto posterior, `on conflict` nas 4 inserções da lista; **a contagem deve ser reconfirmada no dry-run** (o documento já exige) |
| 3 | Existe algum risco de segurança não resolvido? | **Não** — nenhum achado de segurança; o `service_role` é o único item, já conhecido e aceito (F-06) |
| 4 | O contrato financeiro é inequívoco? | **Parcialmente** — o resultado e a conciliação são inequívocos; a **unidade da tolerância** é ambígua (C-01) e os totais brutos incluem transferências (C-02) |
| 5 | Novos condomínios podem ser inicializados com segurança? | **Com segurança, sim** (falha fechada: sem política, sem acesso); **com produto, não** — falta a rotina de inicialização (D-01) |
| 6 | O painel e a conciliação estão preparados para dados reais? | **Sim**, no que é possível medir localmente; com a ressalva de volume (E-01) e de que o condomínio de teste B não tem política (D-01) |
| 7 | O procedimento de backup e recuperação é suficiente? | **Sim para o escopo do banco** (8/8 íntegro, restauração ensaiada); **não** para Auth, Storage (arquivos), Vault/secrets e chaves de API — limitações já documentadas |
| 8 | O Gate C pode começar sem correções prévias? | **Sim** — tecnicamente, sim. **Proceduralmente**, o §5.4 deve ser atualizado antes (G-01), para que a aceitação inclua T51–T59 |

---

*Auditoria realizada em 14/11/2026, exclusivamente em ambiente local.
Nenhuma correção foi implementada durante a auditoria; nenhuma operação
remota foi executada; nenhum commit ou push foi feito.*
