# E6.7.2-B3.1.2 — Diagnóstico das falhas e resíduos

**Data:** 01/12/2026
**Etapa:** E6.7.2-B3.1.2 — diagnóstico exclusivamente de leitura
**Ambiente:** Supabase DEV `hjaknwsxarykuvjftbte` (local consultado apenas para comparação)
**PROD `aejuoiwxzzsxmhhizwau`:** não acessado
**Outubro/2026:** não processado
**Modo:** somente leitura. Nenhuma concessão, migration, RPC, Edge Function, exclusão ou dado novo.
**Evidências:** `dados_trabalho/e672_b3_1_2/diagnostico.json` e `diagnostico.txt`.

---

## 1. Escopo e método

Consultas executadas como `postgres` com `set_session(readonly=True)` no DEV e no
Local, além de leitura dos migrations e do código da Edge Function. Nenhuma
escrita foi feita em banco, Storage, código ou migrations. A chave `service_role`
foi obtida pela CLI do Supabase apenas para leitura de privilégios e para o
`storage.objects` list; ela não foi gravada.

---

## 2. Problema 1 — Aplicações: Edge Function não consulta fundos/rubricas/rubrica_aliases/competencias

### 2.1 Evidência de privilégios

`service_role` tem `rolbypassrls=true`, `rolcanlogin=false` e `rolinherit=true`.
Ainda assim, o grant de SELECT **não existe** nas quatro tabelas, em DEV e em
Local, de forma idêntica:

| Tabela | `service_role` SELECT | `app_owner` SELECT |
|---|---:|---:|
| `fundos` | false | true |
| `rubricas` | false | true |
| `rubrica_aliases` | false | true |
| `competencias` | false | true |
| `contas_origem` | true | true |
| `fontes_importacao` | true | true |
| `config_documentos_esperados` | true | true |

`authenticated` e `anon` também não têm SELECT em nenhuma delas. As políticas
RLS existentes (`fundos_leitura`, `rubricas_leitura`, `rubrica_aliases_leitura`,
`competencias_leitura`) aplicam-se apenas a `authenticated`, com filtro por
`fn_acessa_condominio(condominio_id)`.

### 2.2 Grants e default privileges

A migration `20261129000200_processamento_grants.sql` (E6.6.2) concedeu
explicitamente SELECT de `service_role` apenas em:

```
fontes_importacao, config_documentos_esperados, contas_origem,
pendencias (SELECT, INSERT), processamento_documentos (SELECT/INSERT/UPDATE/DELETE),
processamento_itens (SELECT/INSERT/UPDATE/DELETE), v_processamento_documentos (SELECT)
```

`fundos`, `rubricas`, `rubrica_aliases` e `competencias` não entraram nessa lista.
O default privilege do `postgres` para relações em `public` é
`{postgres=arwdDxtm, service_role=Dxtm}` — sem `r` (SELECT). Por isso, tabelas
novas não recebem SELECT automaticamente, mesmo para `service_role`. Funções
recebem EXECUTE por default, o que explica por que RPCs SECURITY DEFINER
funcionam mas SELECT direto não.

### 2.3 Diferença Local × DEV

Não há diferença: os dois ambientes têm exatamente o mesmo resultado para
`service_role` e `authenticated` nas quatro tabelas. O defeito não é de drift
de ambiente, mas de escopo da migration de grants.

### 2.4 Como o defeito se manifesta na Edge Function

`supabase/functions/processar-documento/index.ts` (linhas 351-370) lê
`contas_origem`, `fundos`, `rubricas`, `rubrica_aliases` e `competencias`
com o cliente `admin` (`service_role`). As consultas de `fundos`, `rubricas`,
`rubrica_aliases` e `competencias` retornam vazio, o que:

* impede `resolverAplicacaoPadrao` de encontrar o fundo de aplicação → item
  descartado como `aplicacao_sem_fundo` e `item_nao_compilavel`;
* faz o balancete classificar suas rubricas como `inferido` em vez de
  `reconhecido` (aliases não resolvidos);
* deixa `competenciaEsperada` nulo, então a pendência `competencia_divergente`
  não é gerada.

O teste `node --test` da B3 passou porque usa referências em memória
(`REFS`), não o banco.

### 2.5 Menor concessão necessária e impacto de segurança

Opções ordenadas por privilégio mínimo:

1. **Recomendada — nova RPC SECURITY DEFINER.** Criar
   `fn_referencias_processamento(p_condominio_id uuid)` (owner `app_owner`,
   `revoke` triplo, `grant execute` apenas a `authenticated`) que devolva
   exatamente as colunas necessárias (`fundos`, `rubricas`, `rubrica_aliases`,
   `competencias` filtradas por condomínio) e valide `fn_e_membro`. A Edge
   Function passaria a usar o cliente do usuário (`usuario`) para essas leituras,
   sem grant de tabela. Não altera ACL de nenhuma tabela e não quebra o teste
   de drift de grants. Exige alteração de `index.ts` e nova migration, sob
   autorização expressa.
2. **Intermediária — grant de SELECT a `authenticated`.** Conceder SELECT nas
   quatro tabelas a `authenticated`. As políticas RLS já existem e filtram por
   `fn_acessa_condominio`, e `authenticated` não tem BYPASSRLS. Mas
   `fundos`, `rubricas`, `rubrica_aliases` e `competencias` estão na lista de
   tabelas de detalhe do teste `05_drift_grants.test.sql` (T41), onde
   anon/authenticated não devem ter privilégio; a concessão exigiria
   atualização dessa lista e ampliaria a leitura de referência a todos os
   autenticados. Menos segura que a opção 1.
3. **Não recomendada — grant de SELECT a `service_role`.** Resolveria sem
   mudar código, mas `service_role` tem BYPASSRLS e leria referências de **todos**
   os condomínios em caso de vazamento de chave. Também exigiria aplicação
   idêntica em Local e DEV para não quebrar o drift entre ambientes.

**Classificação do problema 1: CONFIRMADO.** Causa raiz identificada na migration
de grants; Local e DEV idênticos; correção proposta sem concessão nesta etapa.

---

## 3. Problema 2 — Dependência de `importacoes` na promoção B2.3

### 3.1 Quem cria `importacoes`

Apenas uma função cria essa linha:
`public.fn_importar_extrato_web(p_condominio_id, p_fonte_id, p_competencia_id,
p_layout, p_periodo_inicio, p_periodo_fim, p_resumo, p_linhas)` (migrations
`20261127000300` e `20261128000100`), SECURITY DEFINER, owner `app_owner`,
EXECUTE concedido a `authenticated` e `service_role`. Ela cria
`importacoes` com status `em_andamento` e, depois, `staging_lancamentos`,
**bypassando totalmente a revisão B2.3 e os itens da B3**.

A tabela `importacoes` tem PK apenas em `id`; não existe UNIQUE em
`(fonte_id, competencia_id)`. O índice `idx_importacoes_fonte_competencia`
existe mas não é único. No DEV há 5 linhas, todas `concluida`, 4 com
`competencia_id` nulo. Não há duplicatas por `(fonte_id, competencia_id)`.

### 3.2 Comportamento da RPC B2.3

`fn_promover_processamento_staging` (linhas 438-462 da migration
`20261201000100`) resolve `v_importacao_id` juntando `importacoes` a
`fontes_importacao` filtrando por condomínio e competência; se não existir,
retorna `status='erro'` antes de inserir staging, decisões ou pendências.

Portanto, a dependência é uma **lacuna de contrato entre B3 e B2.3**, não um
defeito da RPC: a Edge Function B3 grava `processamento_documentos` e
`processamento_itens`, mas ninguém cria `importacoes` no novo fluxo.

### 3.3 Proposta de correção controlada

Criar RPC dedicada, por exemplo
`fn_registrar_importacao_processamento(p_processamento_id uuid)`:

* SECURITY DEFINER, owner `app_owner`, revoke triplo, grant execute a
  `authenticated`;
* valida `fn_e_membro(condominio_id, 'auditor')`;
* exige processamento em `processado` ou `processado_com_pendencias`;
* usa `pg_advisory_xact_lock` por `(fonte_id, competencia_id)`;
* procura importação existente não-erro para o par `(fonte_id, competencia_id)`;
* se não existir, insere com `competencia_id`, `status='concluida'`,
  `linhas_lidas = processamento.registros_extraidos`,
  `executado_por = fn_usuario_atual()`;
* não chama `fn_importar_extrato_web`, não escreve staging, não duplica
  extração.
* Adicionar índice único parcial `uq_importacoes_fonte_competencia` em
  `(fonte_id, competencia_id) where competencia_id is not null`, depois de
  confirmar a ausência de duplicatas (já confirmada).

A Edge Function poderia invocar essa RPC ao final de um processamento válido,
ou o auditor poderia chamá-la antes da promoção. A segunda opção é mais
conservadora e evita criar importação para documentos que não serão promovidos.

**Classificação do problema 2: CONFIRMADO.** Lacuna de integração entre B3 e
B2.3; RPC existente não é adequada por reimportar e contornar a promoção.

---

## 4. Problema 3 — Resíduos sintéticos

### 4.1 Isolamento do condomínio sintético

O condomínio sintético `f6397535-339f-45e2-a1bc-407652f89030` tem 5 fontes,
5 processamentos, 9 itens, 2 pendências, 6 decisões, 2 execuções de promoção,
3 staging, 1 execução de compilação, 1 `auditoria_log`, 1 membro, 1 competência,
2 fundos, 2 rubricas, 2 contas e 5 `config_documentos_esperados`.

A verificação de referências cruzadas mostrou **zero** linhas sintéticas
apontando para objetos do Quinta da Niágara (fontes, processamentos, staging,
pendências, importações, decisões, competências). As contagens históricas do
Quinta permanecem: 4 processamentos, 1060 itens, 38 pendências, 0 decisões,
0 execuções de promoção, 0 staging, 4 processamentos. Nenhuma linha em
`documentos` ou `lancamentos` sintéticos.

### 4.2 Situação dos usuários e acesso

* Usuário de teste: `0d33b8a8-7199-4d19-a33d-5559d6c375be`
  (`b31-teste-294a422b@example.invalid`), confirmado, perfil existente,
  membro `auditor, ativo=true` do condomínio sintético.
* O segundo usuário (`dd166b48-…`) e o segundo condomínio foram removidos na
  limpeza inicial; o primeiro permaneceu porque `processamento_decisoes` e
  `perfis` são referenciados por FK.
* `auth.identities`: 0; `auth.sessions`: 6 (acesso ainda aberto).
* `auditoria_log`: 1 linha sintética.

### 4.3 Storage

Zero objetos remanescentes com prefixo sintético, confirmado tanto por consulta
a `storage.objects` quanto pela Storage API (`list` retornou `[]`).

### 4.4 Possibilidade de encerramento lógico seguro

Tabelas append-only (triggers bloqueiam UPDATE/DELETE):
`processamento_decisoes` (`trg_decisoes_append_only`),
`promocao_execucoes` (`trg_promocao_execucoes_append_only`),
`compilacao_execucoes` (`trg_compilacao_execucoes_append_only`).

`processamento_itens` e `processamento_documentos` não têm trigger próprio, mas
são bloqueados em cascata pela FK de `processamento_decisoes`. Por isso,
`fontes_importacao`, `fundos`, `rubricas`, `perfis` e `condominios` também não
podem ser removidos enquanto essas linhas existirem, sem desabilitar triggers
(proibido).

Tabelas já removíveis, sem trigger: `membros`, `competencias`,
`config_documentos_esperados`, `contas_origem`, `pendencias`,
`staging_lancamentos`, `importacoes`, `auditoria_log`,
`compilacao_competencia`, tabelas compiladas, Storage.

Encerramento lógico proposto, sem exclusão:
1. `update public.membros set ativo=false where condominio_id=... and perfil_id=...`;
2. revogar/invalidate as 6 sessões do usuário de teste pela Admin API;
3. marcar as 5 fontes sintéticas como `status='recusado'` (quando permitido)
   para impedir reprocessamento;
4. registrar os IDs dos registros append-only em um inventário de resíduo
   conhecido, tratando-os como histórico imutável;
5. não tocar no Quinta da Niágara nem em seus usuários.

### 4.5 Riscos de interferência em futuras validações

* Contagens globais de `staging_lancamentos` serão 8 em vez de 5, e de
  `pendencias` 43 em vez de 41, até que a limpeza seja autorizada.
* Views agregadas (`v_pendencias`, `v_processamento_documentos`,
  `v_importacao_resumo`) e testes que enumeram linhas incluirão os 5
  processamentos sintéticos se não filtrarem por condomínio.
* Scripts de limpeza baseados em nome (`COND TESTE B3.1 - SINTETICO`) podem
  colidir com o histórico append-only se tentarem recriar e excluir.
* Se um usuário futuro reutilizar o mesmo e-mail, a FK de
  `processamento_decisoes.decidido_por` bloqueará a exclusão do perfil.
* O grant de referência (problema 1) não afeta dados, mas afeta o resultado da
  B3.1 e deve ser resolvido antes de uma nova validação de aplicações.

**Classificação do problema 3: CONFIRMADO.** Resíduo isolado, sem vínculo com
o Quinta, sem objetos no Storage; limpeza segura parcialmente impossível por
desenho append-only; encerramento lógico viável sem exclusão.

---

## 5. Proposta de correção controlada

| Ordem | Ação | Ambiente | Risco |
|---:|---|---|---|
| 1 | Criar RPC `fn_referencias_processamento` (SECURITY DEFINER, owner `app_owner`, revoke triplo, grant a `authenticated`) com filtro de tenant e `fn_e_membro`; alterar a Edge Function para usar o cliente do usuário nessas leituras. | Local → DEV | Baixo: sem grant de tabela, sem BYPASSRLS |
| 2 | Criar RPC `fn_registrar_importacao_processamento` com índice único parcial em `(fonte_id, competencia_id) where competencia_id is not null`; a Edge Function (ou o auditor) a invoca antes da promoção. | Local → DEV | Baixo: idempotente, FKs existentes |
| 3 | Encerramento lógico dos resíduos (membro inativo, sessões revogadas, fontes recusadas) e registro dos IDs append-only. | DEV | Baixo: apenas UPDATEs em tabelas sem trigger, sem exclusão |
| 4 | Reexecutar a validação B3.1 com os três tipos que já funcionam e, após a correção 1, também a aplicação, em competência sintética nova (2026-10) para não colidir com os resíduos. | Local → DEV | Médio: cria novos resíduos, exigirá o mesmo encerramento |

A concessão direta de SELECT a `service_role` (opção 3 do problema 1) não é
recomendada por bypassar RLS; se adotada, deve ser aplicada em Local e DEV
simultaneamente para não quebrar o drift entre ambientes.

## 6. Classificação dos problemas

| Problema | Classificação |
|---|---|
| 1 — Grants de `service_role` em `fundos`, `rubricas`, `rubrica_aliases`, `competencias` | **CONFIRMADO — defeito de grant/escopo da migration E6.6.2, não de drift; Local e DEV idênticos** |
| 2 — Dependência de `importacoes` na promoção B2.3 | **CONFIRMADO — lacuna de contrato entre B3 e B2.3; RPC correta, fluxo incompleto** |
| 3 — Resíduos sintéticos append-only | **CONFIRMADO — isolados, sem vínculo com o Quinta, sem objetos no Storage; limpeza segura parcialmente impossível por desenho** |

## 7. Evidências principais

* Privilégios: `has_table_privilege('service_role', 'public.fundos', 'SELECT')=false`,
  idem para `rubricas`, `rubrica_aliases` e `competencias`; `true` para
  `contas_origem`, `fontes_importacao`, `config_documentos_esperados`.
* Default privilege em `public`: `{postgres=arwdDxtm, service_role=Dxtm}` (sem `r`).
* Roles: `service_role` com `rolbypassrls=true`, `rolcanlogin=false`;
  `authenticated` com `rolbypassrls=false`.
* Políticas RLS de leitura em `fundos`, `rubricas`, `rubrica_aliases` e
  `competencias` existem para `authenticated`, com filtro por
  `fn_acessa_condominio(condominio_id)` ou `fn_e_membro`.
* `importacoes`: 5 linhas, 0 duplicatas por `(fonte_id, competencia_id)`,
  4 com `competencia_id` nulo; nenhum trigger; criador único
  `fn_importar_extrato_web`.
* Resíduos: 9 itens, 6 decisões, 2 execuções de promoção, 3 staging, 1 execução
  de compilação, 1 `auditoria_log`, 6 sessões; 0 objetos no Storage; 0 linhas
  sintéticas referenciando o Quinta da Niágara.
* Triggers bloqueantes: `trg_decisoes_append_only`,
  `trg_promocao_execucoes_append_only`, `trg_compilacao_execucoes_append_only`.

## 8. Estado do Git e confirmações

* Branch `main`, HEAD `3e3b5fe3862e26ede01184bf4c83f1a8e54623c2` (inalterado).
* Nenhuma alteração em migrations, RPCs, Edge Function, testes ou código de
  produção. Apenas novos arquivos de diagnóstico em
  `dados_trabalho/e672_b3_1_2/` e o script `scripts/e672_b3_1_2_diagnostico.py`.
* PROD não acessado; outubro/2026 não processado; nenhum commit, push, merge
  ou deploy.

**Aguardar autorização expressa para implementação. Não iniciar correção.**
