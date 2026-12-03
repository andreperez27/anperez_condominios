# E6.7.2-B3.1 — Validação ponta a ponta do extrator canônico no DEV

**Data:** 01/12/2026
**Etapa:** E6.7.2-B3.1 — validação ponta a ponta da implementação B3 e da RPC B2.3
**Ambiente:** Supabase DEV `hjaknwsxarykuvjftbte` (`anperez_testes`)
**PROD `aejuoiwxzzsxmhhizwau`:** não acessado
**Outubro/2026:** não processado
**Commit, push, merge, deploy, migration e alteração de Edge Function/RPC:** não realizados
**Classificação: REPROVADA**

---

## 1. Identificação dos dados sintéticos

Todos os dados criados são artificiais, com competência **2026-09** e valores redondos
inventados. Nenhum documento real de outubro/2026 foi lido, copiado ou processado.

| Elemento | Identificador |
|---|---|
| Condomínio principal | `f6397535-339f-45e2-a1bc-407652f89030` — `COND TESTE B3.1 - SINTETICO` |
| Condomínio do segundo tenant | `de83913a-f5f5-4ed0-821f-b440c8f74278` — `COND TESTE B3.1 - OUTRO TENANT` |
| Competência sintética | `155678c5-b133-47cf-91b7-94dd96d248ca` — 2026-09 |
| Competência do outro tenant | `d6912aec-be92-43b2-8b10-09a109d84527` — 2026-09 |
| Fundo principal | `7d76809c-860b-4c98-b4f0-f5dc3fa151f6` |
| Fundo de aplicação | `01eb732c-ec3b-468d-800d-85f4c75fc15d` |
| Rubrica taxa / pessoal | `2e5fdb53-361f-4d76-993a-710e31fb009f` / `b4bd6b5f-d299-4e3b-b929-5a67d4ab68a2` |
| Conta 1001 / 1002 | `66cb426f-2290-41ab-94d5-0e0ee7477fee` / `cc0d08c3-f9fd-448a-ab3b-12d218b96edf` |

Fixtures geradas localmente, com `reportlab` e `openpyxl`, nunca a partir de arquivos reais:

| Fixture | Arquivo | Bytes | SHA-256 (prefixo) |
|---|---|---:|---|
| Extrato | `extrato_sintetico.xlsx` | 5282 | `2d44a40886b5…` |
| Balancete | `balancete_sintetico.pdf` | 1656 | `abdff54016f7…` |
| Caixa local | `caixa_sintetico.pdf` | 1523 | `d3bd8823e5c8…` |
| Aplicações | `aplicacao_sintetico.pdf` | 1693 | `cbeaf7ce4cb6…` |
| Documento inválido | `invalido_sintetico.pdf` | 1656 | (tipo fora do catálogo) |
| Arquivo corrompido | `arquivo_invalido_sintetico.pdf` | 49 | (PDF ilegível) |

O extrato sintético contém cinco linhas que exercitam, de propósito,
`reconhecido`, `desconhecido`, `inferido`, `ambiguo` e item sem valor.
O balancete e a caixa fecham aritmeticamente; a aplicação usa o mesmo desenho
numérico dos testes B3, com datas de setembro/2026.

**Resíduo prévio removido:** o DEV continha um condomínio `COND TESTE B3.1 - SINTETICO`
(`69680e69-63e8-41d0-92a4-17e07dd9f668`) e o usuário
`b2a2c947-91a4-4206-8cba-8d9c3d2383ba` (`b31-teste-18613158@example.invalid`),
criados às 18:01Z de 01/12/2026 por uma tentativa anterior deste mesmo ticket.
Foram removidos no início da execução, antes da criação dos dados acima.

## 2. Identificação do usuário de teste

| Usuário | UUID | E-mail | Papel |
|---|---|---|---|
| Principal | `0d33b8a8-7199-4d19-a33d-5559d6c375be` | `b31-teste-294a422b@example.invalid` | auditor do condomínio sintético principal |
| Outro tenant | `dd166b48-a522-4c6f-bbd6-cd6500cb9fb1` | `b31-teste-3a22f86b@example.invalid` | auditor apenas do segundo condomínio |

Usuários criados pela Admin API do Supabase Auth, com senha sintética e e-mail
confirmado. O JWT obtido por login tem `role=authenticated`. A chave
`service_role` foi usada **apenas no backend** (Admin API e leitura de chaves
pela CLI do Supabase); nenhuma chave privilegiada foi enviada ao frontend nem
gravada em arquivo versionado.

## 3. Teste do upload

Fluxo usado: upload via API REST do Storage → `fn_registrar_envio_documento` →
Edge Function. O caminho segue o contrato `{condominio}/2026-09/{tipo}/{sha256}.{ext}`.

| Verificação | Resultado |
|---|---|
| Autenticação JWT | upload e registro com token do auditor: HTTP 200 |
| Autorização por condomínio | RPC valida `fn_e_membro(condominio_id,'auditor')` no banco |
| Bucket privado | `documentos`, `public=false`; leitura somente por política do tenant |
| Associação documento ↔ condomínio | `fonte.condominio_id` igual ao do condomínio sintético |
| Hash do arquivo | `sha256` enviado no registro; Edge Function conferiu antes de extrair |
| Integridade | GET via Storage devolveu exatamente os bytes de cada fixture |
| Idempotência | reenvio do mesmo arquivo devolveu `status=duplicata`, sem nova fonte |
| Acesso cruzado | ver seção 9 |
| `service_role` no frontend | não utilizado |

As quatro fontes registradas: `60fd3dd3-9003-42bc-8052-2003b065c048` (extrato),
`671ccd05-457c-4299-8d74-f0b4c8a3688d` (balancete),
`2efbd695-f649-4877-80e1-3638818a22b8` (caixa) e
`1f4e1337-0851-4e69-b556-bd75f4521b14` (aplicação).

## 4. Teste da Edge Function

Quatro chamadas `POST /functions/v1/processar-documento` com o JWT do auditor:

| Documento | HTTP | Status do processamento | Itens | Pendências declaradas |
|---|---:|---|---:|---|
| Extrato | 200 | `processado_com_pendencias` | 5 | `item_ambiguo`, `dados_insuficientes`, `codigo_sem_mapeamento` |
| Balancete | 200 | `processado` | 3 | nenhuma |
| Caixa local | 200 | `processado` | 1 | nenhuma |
| Aplicações | 200 | `processado_com_pendencias` | **0** | `aplicacao_sem_fundo`, `item_nao_compilavel`, `extracao_parcial` |

Os processamentos criados: extrato `8ade02ac-465c-43d6-8b37-f2b92789e591`,
balancete `0b74d9f9-27ab-4818-ada1-700bd06d96a9`, caixa
`531996db-1021-46de-845e-088c48ef5580`, aplicação
`ea9ce15d-5360-41a2-ba25-2bc4f38fc204`.

Os itens gravados correspondem ao conteúdo artificial: o extrato gerou
classificações `reconhecido`, `desconhecido`, `inferido`, `ambiguo`, `inferido`,
todas com `chave_natural` de 64 caracteres. Reprocessamento sem `forcar`
devolveu `ja_processado=true`; com `forcar=true` devolveu `reprocessado=true`,
 `tentativa=2` e as **mesmas** chaves naturais. Tratamento de erro: arquivo
PDF corrompido devolveu HTTP 422, gravou status `falha` com zero itens e não
apagou processamento anterior.

## 5. Teste dos quatro tipos documentais

| Documento | Tipo esperado | Tipo efetivamente emitido | Resultado |
|---|---|---|---|
| Extrato | `lancamento` | 5 × `lancamento` | OK |
| Balancete | `serie` e `composicao` | 1 × `serie` + 2 × `composicao` | OK |
| Caixa local | `caixa` | 1 × `caixa` | OK |
| Aplicações | `aplicacao` | **0 itens** | **FALHA — ver item 12** |

Comprovações adicionais:

* somente `kind='lancamento'` foi promovível; balancete, caixa e aplicação não
  geraram lançamento;
* a ausência efetiva de aplicação não bloqueou extração, promoção nem
  compilação do extrato, do balancete e da caixa;
* itens incompletos não viraram zero silencioso: a linha sem valor ficou sem
  `valor` e gerou pendência `dados_insuficientes`;
* itens complementares sem campo obrigatório não foram enviados à compilação;
* o balancete classificou suas rubricas como `inferido` no DEV, enquanto nos
  testes locais com alias resolvido foram `reconhecido` — mesmo efeito da
  limitação de grants descrita no item 12.

## 6. Teste de promoção

A RPC exige uma linha em `importacoes` para a fonte. A Edge Function não cria
essa linha, então foi criada uma importação sintética (`b20a9c59-…`) antes da
chamada; a dependência está registrada como limitação no item 12.

Primeira chamada com decisões sobre três itens:

```
status=sucesso_com_pendencias
analisados=5  promovidos=1  pendentes=4  ja_existentes=0
reconhecidos=1 inferidos=2 desconhecidos=1 ambiguos=1
staging_ids=[c775bae1-209b-4e52-a31b-abb55d1104d1]
execucao_id=59108f33-a794-4af0-b65d-d6df91a16da9
fingerprint=db7a75b739c5140b0700627075fd8633662525ffce2c5a3cf147a2b9f325b55b
pendencias_ids=4 ids
```

A segunda chamada idêntica devolveu a mesma execução, o mesmo `staging_ids` e
o mesmo fingerprint. Foram gravadas três decisões no histórico e sete
pendências vinculadas ao processamento, com motivos `sem_fundo`,
`sem_decisao`, `dados_insuficientes` e pendências do extrator.

As decisões iniciais estavam incompletas (`selecionar` sem `fundo_id` e
`confirmar` no item ambíguo sem `codigo_conta`), por isso dois itens ficaram
pendentes — comportamento correto da RPC, não aprovação automática. No
complemento, com decisões completas, a RPC devolveu `sucesso_com_pendencias`,
`promovidos=3`, `pendentes=2` e três `staging_ids`:

```
ea81e273-2f34-46f5-83c2-2eb12673a90f  origem=reconhecido
e3c55cad-39b8-4665-a256-eb6434736fb2  origem=inferido
e0f9daa0-193d-4409-a4af-1cb543dd9d93  origem=desconhecido  (item ambiguo)
```

Assim, a regra D2 foi efetivamente comprovada: item `ambiguo` promovido com
decisão entrou no staging como `classificacao_origem='desconhecido'`.

## 7. Teste de compilação

Executada somente para a competência sintética `155678c5-…`:

```
status=compilado_com_pendencias   versao=1   idempotente (2a chamada)=true
geracao_id=13d10cac-2adb-4ccc-9506-2cd841d964e6 (inalterado na 2a chamada)
serie_linhas=1  composicao_linhas=2  caixa_linhas=1  aplicacao_linhas=0
lancamentos_compilados=0   status_analise=complementado
pendencia=[{motivo: staging_pendente_excluido, quantidade: 1}]
```

As tabelas compiladas receberam 1 linha de `serie_historica_resumo`, 2 de
`balancete_composicao` e 1 de `caixa_local_competencia`; nenhuma linha de
`aplicacao_financeira_competencia`. Não houve dupla contagem nem criação de
lançamentos: a promoção não aprova staging e a compilação não aprovou itens
automaticamente. A rastreabilidade das linhas aponta para as fontes sintéticas.

## 8. Testes negativos

| Cenário | Resultado |
|---|---|
| Sem token na Edge Function | 401 |
| Usuário de outro condomínio na Edge Function | 403 `sem permissao neste condominio` |
| Leitura de objeto do Storage por outro tenant | 400 (negado pela política) |
| Registro de fonte em outro condomínio | 42501/401, nenhuma fonte criada |
| Promoção por outro tenant | HTTP 200, `status=nao_autorizado`, sem efeito |
| Tipo documental inválido | 400 `tipo desconhecido no catalogo` |
| Arquivo PDF corrompido | 422 `falha na leitura do arquivo`, status `falha`, zero itens |
| Documento duplicado | `status=duplicata`, sem nova fonte |
| Reprocessamento | `ja_processado=true` e, com `forcar=true`, `reprocessado=true` |
| `p_decisoes` do tipo array | `processamento_invalido`, `decisoes_tipo_invalido`, sem staging |
| Decisão de item de outro processamento | 403 (42501), sem efeito |
| Competência inexistente na compilação | 403 (42501), sem nova compilação |

Nos casos de falha acima, staging, decisões e execuções não mudaram entre as
contagens antes e depois.

## 9. Evidências de segurança

| Controle | Evidência |
|---|---|
| Autenticação | 401 sem token; JWT `authenticated` nas chamadas válidas |
| Autorização por condomínio | Edge Function valida `fn_e_membro` no banco; outro tenant recebe 403 |
| Isolamento Storage | bucket `documentos` privado; leitura por outro tenant negada |
| Vínculo documento ↔ condomínio | caminho e `fonte.condominio_id` do mesmo tenant |
| Hash | conferido pela Edge Function antes da extração |
| `service_role` | apenas backend; claim confirmado; nada no frontend |
| RPC de promoção | `SECURITY DEFINER=true`, owner `app_owner`, `search_path=public, extensions, pg_temp` |
| Grants da RPC | `anon` sem EXECUTE; `authenticated` com EXECUTE |
| `pendencias` | `RLS=true`, `FORCE=true` |
| Append-only | decisões, execuções de promoção e compilação protegidas por trigger |
| Falhas sem resíduo parcial | contagens antes/depois dos testes negativos iguais |

## 10. Resultado da limpeza

A limpeza removeu com sucesso os objetos do Storage pela Storage API (sem
delete direto em `storage.objects`, que é bloqueado por trigger) e os dados em
tabelas sem proteção: `staging_lancamentos`, `pendencias`, `importacoes`,
`compilacao_competencia`, tabelas compiladas, `config_documentos_esperados`,
`contas_origem`, `rubrica_aliases`, `membros`, `competencias` e o condomínio do
segundo tenant.

**A exclusão foi interrompida, sem forçar remoção**, porque quatro tabelas são
append-only por desenho e bloqueiam `DELETE` por trigger:

* `processamento_itens`, `processamento_decisoes`, `processamento_documentos`:
  `fn_proteger_append_only()`;
* `promocao_execucoes`: `fn_proteger_promocao_execucoes()`;
* `compilacao_execucoes`: `fn_proteger_compilacao_execucoes()`.

Por cascata, `fontes_importacao`, `rubricas`, `fundos` e o perfil do usuário
também não pôde ser removidos com segurança. O comando de exclusão foi
interrompido ao encontrar o primeiro bloqueio, sem `ALTER TABLE`, sem
desabilitar trigger e sem `session_replication_role`.

Resíduos sintéticos **documentados** no condomínio principal:

| Tabela | Linhas residuais |
|---|---:|
| `fontes_importacao` | 5 |
| `processamento_documentos` | 5 |
| `processamento_itens` | 9 |
| `pendencias` | 2 |
| `processamento_decisoes` | 6 |
| `promocao_execucoes` | 2 |
| `staging_lancamentos` | 3 |
| `importacoes` | 1 |
| `compilacao_execucoes` | 1 |
| `auth.users` / `perfis` do testador | 1 |

Os IDs dos três staging residuais são `ea81e273-…`, `e3c55cad-…` e
`e0f9daa0-…`. Nenhum objeto sintético permaneceu no Storage.

## 11. Estado dos registros preexistentes

Os cinco registros de staging de 27/11/2026 foram preservados integralmente:

```
160d4a65-77ed-49bf-a6e3-738338fc2e49
c72040e9-b8d0-4b02-87a2-f467d50bb62a
7632c3ba-d445-4e06-8f70-43c02d7f49f4
f12f9c5d-4d61-4421-ad22-68fbff56231c
a923cadd-95ce-4ffa-8703-52ea42b994d8
```

Contagens basais → finais: `fontes_importacao` 14 → 19,
`processamento_documentos` 4 → 9, `processamento_itens` 1060 → 1069,
`pendencias` 41 → 43, `lancamentos` 4 → 4, `decisoes` 0 → 6,
`execucoes_promocao` 0 → 2, `compilacoes` 0 → 0. As diferenças são
exatamente os resíduos sintéticos do item 10. Os quatro processamentos e os
1060 itens originais do Quinta da Niágara permanecem intactos.

## 12. Limitações identificadas

1. **Defeito de integração — aplicação não processada no DEV.** A Edge Function
   lê `fundos`, `rubricas`, `rubrica_aliases` e `competencias` com
   `service_role`, mas essas tabelas **não têm grant de SELECT para
   `service_role`** no DEV (e também no Local). Consequências observadas:
   `aplicacao_id` não resolvido, item de aplicação descartado com
   `item_nao_compilavel`, `aplicacao_linhas=0`, rubricas do balancete classificadas
   como `inferido` e competência esperada não conferida. O extrator puro aprovou
   a mesma fixture no Node (22/22 da B3 e verificação local específica), então
   o problema é de acesso a dados na borda, não da regra de extração.
   **Não foi corrigido nesta etapa**, conforme a autorização.
2. **Pré-condição de promoção não documentada no fluxo.** A RPC B2.3 exige
   `importacoes` prévia para `(fonte, competencia)`; sem ela devolve
   `status='erro'`. A Edge Function B3 não cria essa linha. Foi preciso criar
   importação sintética para validar a promoção.
3. **Limpeza incompleta por append-only**, conforme item 10: resíduos
   sintéticos permanecem no DEV e não foram forçados.
4. **Resposta de compilação usa chaves diferentes** entre o caminho normal
   (`status_analise`) e o atalho idempotente (`estado_analitico`). O valor
   `complementado` foi confirmado nas duas rotas; a checagem inicial do
   executor usou a chave errada e gerou uma falha de instrumentação, não do
   produto.
5. **Executor corrigido durante a execução.** O rascunho
   `scripts/e672_b3_1_e2e_dev.py` tinha três defeitos de teste: fixture de
   extrato em formato v1 (recusado pelo extrator), decisões com chave `"1"` em
   vez de UUID de item e limpeza que não cobria staging/compilação/Storage. O
   validador usado foi `scripts/e672_b3_1_validacao_dev.py`, com esses pontos
   corrigidos e fixtures conferidas no núcleo puro antes do upload.
6. **Segundo teste de registro cross-tenant** não pôde usar o usuário do outro
   tenant porque ele foi removido na limpeza; a tentativa com `anon` devolveu
   401. A negação efetiva de acesso cruzado já estava comprovada na execução
   principal (Edge Function 403, Storage 400, promoção `nao_autorizado`).
7. **`supabase test db` completo não foi executado**; a validação usou HTTP,
   SQL direto no DEV e o núcleo puro do extrator.

## 13. Estado do Git

* Branch `main`, HEAD `3e3b5fe3862e26ede01184bf4c83f1a8e54623c2` (inalterado).
* Nenhum commit, push, merge, deploy, migration nova ou alteração de Edge
  Function/RPC/migration existente.
* Arquivos novos, todos **untracked**: este relatório, a seção do diário,
  `scripts/e672_b3_1_validacao_dev.py`, `scripts/e672_b3_1_complemento_dev.py`
  e os rascunhos de diagnóstico em `dados_trabalho/e672_b3_1/` (pasta ignorada
  pelo Git).

## 14. Confirmação de PROD intocado

Nenhuma conexão, leitura, migration, deploy ou chamada foi feita ao projeto
`aejuoiwxzzsxmhhizwau`. O `git status`, as URLs e as credenciais usadas
apontam exclusivamente para `hjaknwsxarykuvjftbte` e para o banco local.

## 15. Confirmação de outubro/2026 não processado

Nenhum documento real de outubro/2026 foi lido, enviado, processado, promovido,
aprovado ou compilado. Todas as competências usadas são 2026-09, criadas
exclusivamente para esta validação. Os quatro processamentos preexistentes do
Quinta da Niágara não foram alterados.

---

## Classificação final

**REPROVADA.** Upload, Storage, autenticação, isolamento multitenant,
persistência de itens, promoção B2.3 (inclusive D2), idempotência e compilação
foram efetivamente testados e funcionaram. Entretanto:

* um dos quatro tipos documentais (aplicações) **não gerou itens** no DEV, por
  falta de grant de SELECT da Edge Function às tabelas de referência;
* a compilação, em consequência, não consumiu dados de aplicação;
* restaram resíduos sintéticos que não puderam ser removidos sem forçar
  exclusão de tabelas append-only.

Pare por aqui. Não iniciar B3.2 nem B4. Aguardar nova autorização.
