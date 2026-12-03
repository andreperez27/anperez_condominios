# RELATÓRIO E6.7.2-B2 — Implementação e validação da RPC `fn_promover_processamento_staging`

**Data:** 30/11/2026
**Etapa:** E6.7.2-B2 — promoção de staging (RPC transacional)
**Ambientes:** Supabase Local e DEV `hjaknwsxarykuvjftbte`
**Classificação final:** **CONCLUÍDA COM RESSALVAS** (ver seção 11)

---

## 1. Objeto

RPC `public.fn_promover_processamento_staging(uuid, jsonb)`, que faz a ponte
transacional entre o processamento da Edge Function e o staging de lançamentos,
conforme a especificação consolidada:

- `docs/ESPECIFICACAO_TECNICA_E6_7_2_B1_3_PROMOCAO_STAGING.md`
- `docs/ESPECIFICACAO_E6_7_2_B1_PROMOCAO_STAGING.md`
- `docs/ADENDO_E6_7_2_B1_1_DECISOES_PROMOCAO_STAGING.md`

Migration: `supabase/migrations/20261130000700_fn_promover_processamento_staging.sql`.

---

## 2. Migration e instalação

| Item | Local | DEV `hjaknwsxarykuvjftbte` |
|---|---|---|
| Ledger de migrations | 78/78 | 78/78 |
| Assinatura | `fn_promover_processamento_staging(uuid,jsonb)` | idêntica |
| `md5(pg_get_functiondef)` | `3856feb94d2eda8b5e0f1f154967407e` | `3856feb94d2eda8b5e0f1f154967407e` |
| Tamanho da definição | 34.968 caracteres | 34.968 caracteres |
| Owner | `app_owner` | `app_owner` |
| `SECURITY DEFINER` | sim | sim |
| `search_path` | `public, extensions, pg_temp` | idêntico |
| ACL | `app_owner`, `service_role`, `authenticated` (sem `public`/`anon`) | idêntica |
| Volatilidade | `VOLATILE` | idêntica |

No DEV a migration foi aplicada por `supabase db push --linked`, com o Project
Ref confirmado antes e depois. A definição armazenada no DEV corresponde ao
arquivo da migration (comparação normalizada: só diferem caixa de palavras-chave
e quebras de linha produzidas por `pg_get_functiondef`).

No Local a migration havia sido aplicada por script (sem registro no ledger).
Nesta etapa ela foi reaplicada de forma idempotente a partir do arquivo canônico
(UTF-8 preservado) e o ledger foi reparado com
`supabase migration repair --local --status applied 20261130000700`, sem
`db reset` e sem perda de dados. Resultado: 78/78 nos dois ambientes e função
byte-a-byte equivalente.

---

## 3. Testes funcionais

Arquivo único executado nos dois ambientes:
`scripts/importador/tests/test_b2_promocao_staging.py`.

| Cenário | Local | DEV |
|---|---|---|
| 01 reconhecido promovido | PASSED | PASSED |
| 02 inferido com decisão válida | PASSED | PASSED |
| 03 inferido sem confirmação pendente | PASSED | PASSED |
| 04 desconhecido sem decisão pendente | PASSED | PASSED |
| 05 desconhecido com decisão válida | PASSED | PASSED |
| 06 ambíguo preserva classificação | PASSED | PASSED |
| 07 decisão inválida não promove | PASSED | PASSED |
| 08 item de outro processamento | PASSED | PASSED |
| 09 acesso entre condomínios | PASSED | PASSED |
| 10 sem papel autorizado | PASSED | PASSED |
| 11 sem competência canônica | PASSED | PASSED |
| 12 documento sem vínculo inequívoco | PASSED | PASSED |
| 13 tipos auxiliares não geram staging | PASSED | PASSED |
| 14 duplicatas identificadas | PASSED | PASSED |
| 15 idempotência no reprocessamento | PASSED | PASSED |
| 16 religação de registros existentes | PASSED | PASSED |
| 17 alteração de fingerprint detectada | PASSED | PASSED |
| 18 rollback integral | PASSED | PASSED |
| 19 concorrência | PASSED | PASSED |
| 20 contagens e status | PASSED | PASSED |
| 21 decisões append-only | PASSED | PASSED |
| 22 execuções append-only | PASSED | PASSED |
| 23 dados históricos preservados | PASSED | PASSED |
| 24 isolamento multitenant | PASSED | PASSED |

- **Local:** `24 passed in 3.57s`.
- **DEV:** `24 passed in 87.68s (0:01:27)`, `0 failed`, `0 skipped`.

Conexão com o DEV: `psycopg2` direto em
`db.hjaknwsxarykuvjftbte.supabase.co:5432`, usuário `postgres`. A senha foi
digitada pelo usuário no próprio terminal via `Read-Host -AsSecureString`, ficou
apenas em memória e trafegou por `PGPASSWORD`; foi limpa no `finally`. Nenhuma
credencial foi gravada em arquivo versionado, exibida em log ou reutilizada de
PROD. O executor está em `scripts/e672_b2_testes_dev.ps1` e o log em
`dados_trabalho/e672_b2/testes_dev.log` (fora do Git).

A suite falha por desenho quando a conexão remota não abre
(`B2_TEST_DB_REMOTO=1`), para que indisponibilidade não vire `skip` silencioso.
O executor também reprova a execução se houver qualquer `SKIPPED`.

---

## 4. Concorrência e rollback

O cenário 19 foi reescrito para usar **duas sessões independentes** e provar a
serialização sem deixar resíduo:

1. A fixture é commitada (necessário para visibilidade entre sessões).
2. A sessão A chama a RPC e, ainda dentro da transação, segura o lock advisory
   com `pg_sleep(0.8)`.
3. A sessão B chama a RPC 50 ms depois e só conclui após A liberar o lock
   (duração de B ≥ 0,5 s comprovada por asserção).
4. Ambas veem exatamente 1 linha de staging na própria transação e revertem.
5. Ao final, `staging_lancamentos` e `promocao_execucoes` do processamento
   sintético estão em zero.

Motivo da reversão: `promocao_execucoes` e `processamento_decisoes` são
append-only e recusam `DELETE`. Commitar a promoção sintética deixaria resíduo
permanente e não removível — exatamente o que a etapa proíbe. A prevenção de
duplicidade com commit concorrente não é demonstrável nesse formato; ela é
coberta pelos cenários 14–17 (duplicidade, idempotência, religação e
fingerprint), todos aprovados nos dois ambientes.

O cenário 18 comprova que chamada não autorizada não escreve staging. O rollback
integral em erro no meio do bloco protegido é garantido pela subtransação
`begin ... exception` da própria função e foi exercitado pelos cenários de erro
(07, 11, 20) sem deixar escrita parcial.

---

## 5. Idempotência

Cenários 14–17 aprovados nos dois ambientes:

- duas execuções com o mesmo fingerprint não criam nova execução concluída
  redundante;
- itens já promovidos são reconhecidos como `ja_existentes` (duplicados ou
  religados);
- alteração de valor no item muda `hash_insumos`/fingerprint e força reprocessamento;
- `promocao_execucoes` permanece consistente.

---

## 6. Segurança e multitenancy

- Promovem: `auditor` e `síndico` (cenários 01–08 e 20).
- Não promovem: `conselho_fiscal` e `leitor` (cenários 09, 10 e 24).
- Auditor de outro condomínio recebe `nao_autorizado`; nenhum dado cruza tenants.
- `SECURITY DEFINER` com `search_path` fixo, owner `app_owner`, revoke triplo e
  `EXECUTE` apenas para `authenticated`.
- Nenhum `service_role` na lógica; nenhuma SQL dinâmica.
- Decisões e execuções protegidas por triggers append-only.

---

## 7. Comparação estrutural Local × DEV

Comparação somente-leitura dos objetos envolvidos na B2:

| Categoria | Resultado |
|---|---|
| Função (assinatura, owner, SECURITY DEFINER, search_path, ACL, md5) | **IGUAL** |
| RLS e FORCE RLS (18 tabelas) | **IGUAL** |
| Constraints (106) | **IGUAL** |
| Índices (64) | **IGUAL** |
| Triggers (9, incluindo os append-only) | **IGUAL** |
| Grants de tabela | 4 diferenças pré-existentes (ver 7.1) |
| Extensões | 2 diferenças pré-existentes (ver 7.2) |

### 7.1 Diferença pré-existente de grants

O Local tem `INSERT`/`UPDATE` de `app_owner` em `fundos` e `rubricas`; o DEV não.
A origem é `supabase/bootstrap/00-zerar_privilegios_padrao.sql` (bootstrap do
Local). Não é efeito da B2 e não foi alterada para não forçar igualdade
artificial. Já registrada no relatório da B1.

### 7.2 Diferença pré-existente de extensões

`pg_net` e `pgtap` existem apenas no Local (stack local e bateria pgTAP). Não
afetam a RPC.

---

## 8. Volumes de dados (preservados, não igualados)

| Tabela | Local | DEV |
|---|---|---|
| `condominios` | 4 | 5 |
| `lancamentos` | 778 | 4 |
| `processamento_documentos` | 2 | 4 |
| `processamento_itens` | — | 1.060 |
| `pendencias` | — | 41 |
| `staging_lancamentos` | 0 | 5 (pré-existentes) |
| `promocao_execucoes` | 0 | 0 |
| `processamento_decisoes` | 0 | 0 |

As 5 linhas de `staging_lancamentos` do DEV foram criadas em **27/11/2026
20:15**, têm `processamento_id` nulo e pertencem ao condomínio sintético de
testes `aaaaaaaa-…1`. Não são resíduo desta etapa.

Nenhum volume foi alterado para "igualar" os ambientes.

---

## 9. Resíduos sintéticos

Verificação final no DEV (somente leitura):

| Verificação | Resultado |
|---|---|
| Condomínios sintéticos (`COND B2`, `COND B2 B`, `COND ISO`) | **0** |
| Perfis sintéticos (`b2-*@example.invalid`, `b2b@`, `leitor@`, `iso@`) | **0** |
| `promocao_execucoes` | **0** |
| `processamento_decisoes` | **0** |
| Staging órfão (sem condomínio) | **0** |
| Auditoria órfã | **0** |

No Local, a versão antiga do cenário 19 havia commitado 3 fixtures
(3 condomínios, 3 execuções, 3 stagings, 3 linhas de auditoria). O resíduo foi
removido com escopo estritamente sintético (trigger append-only desabilitado
apenas durante a limpeza, no Local) e a suite foi reexecutada: 24/24 e zero
resíduos.

---

## 10. Estado do Git e preservação

- Branch `main`, HEAD `3e3b5fe3862e26ede01184bf4c83f1a8e54623c2`.
- Nenhum commit, push, merge ou deploy.
- Alterações preexistentes preservadas (229 itens no `git status`).
- PROD `aejuoiwxzzsxmhhizwau` **não acessado**.
- Documentos reais de outubro/2026 **não processados**; nenhum staging real
  criado, nenhuma aprovação/rejeição real, nenhuma compilação.
- Nenhum `supabase db reset`.

---

## 11. Ressalvas e classificação

**Classificação: CONCLUÍDA COM RESSALVAS.**

Critérios de aceite atendidos: migration aplicada nos dois ambientes; estrutura
da B2 alinhada; 24/24 nos dois ambientes; concorrência com sessões independentes
comprovada; idempotência coberta; segurança multitenant aprovada; zero resíduo
sintético; PROD e outubro/2026 intocados.

Ressalvas não críticas:

1. **Asserções fracas herdadas da suite do Local** em alguns cenários:
   - 02: o nome fala de "inferido com decisão", mas o corpo testa a promoção
     automática de `reconhecido`;
   - 06, 12, 16, 23: terminam em `assert True` ou tautologia;
   - 14, 17: usam `or` com condição sempre verdadeira;
   - 21 e 22: verificam apenas que a contagem não diminui, sem tentar
     `UPDATE`/`DELETE` e esperar a exceção do trigger;
   - 18: cobre ausência de escrita em `nao_autorizado`, não uma falha no meio da
     transação.

   Esses cenários foram executados e aprovados nos dois ambientes, mas provam
   menos do que o nome sugere. Recomenda-se endurecer as asserções em etapa
   própria (B2.1 ou antes da B3), com nova execução nos dois ambientes.

2. **Concorrência sem commit**: a prova de "sem duplicidade sob commit
   concorrente" não é possível sem deixar resíduo permanente nas tabelas
   append-only. O cenário 19 prova serialização por lock e ausência de escrita
   commitada; a duplicidade é coberta pelos cenários 14–17.

3. **Diferenças estruturais pré-existentes fora do escopo** (grants de
   `fundos`/`rubricas` e extensões `pg_net`/`pgtap`), documentadas e não
   alteradas.

4. **Ledger do Local reparado**: a migration já estava aplicada por script e
   foi registrada no ledger nesta etapa. Não houve reaplicação destrutiva.

---

## 12. Próximo passo

Aguardar avaliação do relatório e autorização expressa. **A E6.7.2-B3 não foi
iniciada.**
