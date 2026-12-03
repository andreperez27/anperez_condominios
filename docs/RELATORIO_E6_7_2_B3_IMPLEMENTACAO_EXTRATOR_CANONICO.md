# E6.7.2-B3 — Extrator canônico de documentos na Edge Function

**Data:** 01/12/2026
**Etapa:** E6.7.2-B3 — extrator canônico em TypeScript/Deno, no lugar do
processamento externo em Python
**Ambientes:** Supabase Local e DEV `hjaknwsxarykuvjftbte` (`anperez_testes`)
**PROD `aejuoiwxzzsxmhhizwau`:** não acessado
**Outubro/2026:** não processado
**Commit/push/merge:** não realizados

---

## 1. Objetivo, escopo e modo de execução

Implementar o extrator canônico dentro da Edge Function `processar-documento`,
com o fluxo:

```
Upload -> fonte registrada -> leitura do arquivo -> extração canônica
-> itens com dados.kind -> pendências -> (fora desta etapa) promoção -> staging
```

Escopo executado:

- extratores para `extrato_mensal`, `balancete`, `caixa_local` e `aplicações`;
- contrato JSONB canônico por tipo, com `dados.kind` como discriminador;
- validação por documento e por item, com falha isolada e pendência explicativa;
- atribuição de `chave_natural` estável por tupla semântica;
- gravação em `processamento_documentos`, `processamento_itens` e `pendencias`;
- testes automatizados com fixtures artificiais;
- prova de compatibilidade com `public.fn_compilar_competencia(uuid)` no Local;
- publicação da Edge Function apenas no DEV.

Fora de escopo, respeitado: B4, promoção/aprovação/compilação reais,
importação real, documentos de outubro/2026, alteração de dados históricos,
`supabase db reset`, commit/push/merge, deploy do frontend e qualquer acesso a
PROD.

Nenhuma migration foi criada. A B3 é toda de código na Edge Function e de
testes; o schema existente já comportava o contrato aprovado.

---

## 2. Contratos verificados antes de codar

A implementação foi precedida da leitura dos contratos efetivos, não da
suposição sobre eles.

| Contrato | Fonte verificada | O que foi confirmado |
|---|---|---|
| Contrato canônico por documento | `docs/ESPECIFICACAO_TECNICA_E6_7_2_B1_3_PROMOCAO_STAGING.md` §6 | `kind`, campos obrigatórios/opcionais e destino de cada tipo |
| Compilação | `supabase/migrations/20261130000400_compilacao_atomicidade_idempotencia.sql` (linhas 338–585) | a compilação filtra por `processamento_documentos.tipo_documento` e pelos campos de `dados`, não por `dados.kind` |
| Tabelas compiladas | migrations de `serie_historica_resumo`, `balancete_composicao`, `caixa_local_competencia`, `aplicacao_financeira_competencia` | colunas, `NOT NULL`, `CHECK` de equação e chaves de conflito |
| RPC de promoção | `supabase/migrations/20261201000100_b2_3_correcoes_promocao.sql` (linhas 640–859) | precedência `debito` > `credito`, validação de `data_lancamento`, derivação da chave natural e `v_fallback_kind` |
| Schema de processamento | `processamento_documentos` e `processamento_itens` | unicidade `(fonte_id, parser_versao, tipo_processamento)`, colunas de item e `dados jsonb` |
| Pendências | `pendencias` | enums de tipo/origem/gravidade/status, vínculo por `staging_referencia` e `processamento_id` |

Consequências diretas:

1. A Edge Function grava **`tipo_documento` coerente** com o tipo reconhecido
   (`extrato`, `balancete`, `despesas_locais`, `extrato_aplicacao`) e também
   grava `dados.kind`. A compilação usa o primeiro; o contrato usa o segundo.
2. `serie` e `composicao` só são emitidos com os campos que a compilação lê.
3. `aplicacao_id` é resolvido por fundo ativo de natureza
   `aplicacao_financeira`, nunca inventado.
4. Nenhuma função de compilação foi alterada.

---

## 3. Arquitetura: núcleo puro + borda da Edge Function

O extrator foi separado em duas camadas:

**Núcleo puro** (sem Deno, Supabase, PDF, XLSX ou npm) — testável com
`node --test` no Node 24 e executável no runtime Deno:

| Arquivo | Responsabilidade |
|---|---|
| `supabase/functions/processar-documento/util.ts` | texto, normalização, valores BR, datas, competência, SHA-256 e chave natural |
| `supabase/functions/processar-documento/contrato.ts` | tipos, `kind`, campos obrigatórios, validação, resolução de conta/rubrica/fundo |
| `supabase/functions/processar-documento/erros.ts` | `DocumentoInvalidoError` com código e detalhe |
| `supabase/functions/processar-documento/extratores/extrato.ts` | extrato mensal (planilha) |
| `supabase/functions/processar-documento/extratores/balancete.ts` | balancete (PDF textual) |
| `supabase/functions/processar-documento/extratores/caixa.ts` | conta de despesas locais (PDF textual) |
| `supabase/functions/processar-documento/extratores/aplicacao.ts` | extrato de aplicação (PDF rotulado, PDF numérico e planilha) |
| `supabase/functions/processar-documento/orquestrador.ts` | detecção de família, despacho, validação, pendências, rastreabilidade e chave natural |

**Borda** — `supabase/functions/processar-documento/index.ts`:

- autenticação JWT e validação do papel `auditor` **no banco**, contra o
  condomínio da fonte;
- download do bucket privado e conferência de `hash_sha256`;
- leitura de XLS/XLSX (`xlsx`), CSV e PDF (`pdfjs-dist`, com coordenadas);
- idempotência e reprocessamento;
- gravação dos itens e das pendências;
- resposta estruturada, sem expor séries ou valores em log.

A separação permite que a regra de negócio seja testada sem banco, sem Storage
e sem rede, e que a borda seja trocada sem reescrever a extração.

---

## 4. Extratores por tipo documental

### 4.1 Extrato mensal — `kind='lancamento'`

Porte das regras do importador Python (`parsers/extrato.py`):

- layout detectado pelo **conteúdo** do cabeçalho, nunca pela extensão;
- layouts `extrato_v2` e `extrato_v3` suportados; `extrato_v1` (código puro)
  é recusado como fora de escopo, virando pendência;
- débito e crédito são lidos separadamente, sem escolher significado pela
  coluna;
- o corpo é conferido contra o bloco `RESUMO` do próprio arquivo (autoteste de
  débitos, créditos e saldo);
- histórico normalizado separa documento, vencimento e unidade quando o padrão
  existe, sem inventar o que não está escrito;
- **somente `kind='lancamento'` é promovível ao staging**.

Campos emitidos: `codigo_conta`, `data_lancamento`, `historico`, `documento`,
`data_vencimento`, `unidade_numero`, `descricao_conta`, `valor`,
`debito`/`credito`, `tipo_movimento` e `rastreabilidade`. Valor ausente fica
ausente — nunca zero.

### 4.2 Balancete — `kind='serie'` + `kind='composicao'`

- composição de arrecadação, receitas/despesas ordinárias, extraordinárias,
  acordos, inadimplência e cotas em aberto;
- `RESUMO FINANCEIRO` por fundo gera `serie` com `bloco='conta'`,
  `rubrica_alias`, `saldo_anterior`, `creditos`, `debitos` e `saldo`;
- a linha `SALDO FINAL` é **total do documento**, não um fundo: fica em
  `declarado`, não vira `serie`;
- o saldo do caixa local declarado pelo balancete é guardado em `declarado`
  para conferência e repassado ao extrator da conta de despesas locais;
- rubrica e fundo só são preenchidos por alias ativo em `rubrica_aliases`;
  sem alias, o item fica `inferido` e o texto original é preservado.

Nenhum item de balancete vira lançamento.

### 4.3 Conta de despesas locais — `kind='caixa'`

- `saldo_anterior` e `saldo_final` vêm do resumo impresso;
- `creditos_remessas` e `debitos_despesas` são somados das linhas de movimento
  datadas;
- a equação `saldo_anterior + creditos - debitos = saldo_final` é conferida;
- devoluções são sinalizadas, mas os débitos do documento são preservados como
  estão;
- ausência de qualquer campo obrigatório fica nula e **o item não é enviado à
  compilação** (ver §5), justamente para a compilação não preencher zero.

### 4.4 Extrato de aplicação — `kind='aplicacao'`

Três caminhos, escolhidos pelo conteúdo:

1. **PDF rotulado**: sumário, movimentação da conta corrente e fundos;
   rendimentos vêm da variação nominal de `Total em fundos`; aportes e resgates
   são líquidos das movimentações internas entre conta corrente e fundos.
2. **PDF numérico** (rótulos vetorizados): leitura pela identidade contábil —
   a conta corrente é o bloco de quatro valores iguais; o total é o bloco cujo
   bruto inicial é a soma dos outros dois; `Total em fundos` precisa fechar
   `bruto - IR = líquido`; se qualquer identidade não fechar, o documento é
   recusado e não se aposta em valores.
3. **Planilha/CSV**: colunas canônicas de resumo ou linhas de extrato com
   `SALDO ANTERIOR`/`SALDO FINAL` e movimentos datados.

`aplicacao_id` só é preenchido quando existe fundo ativo de natureza
`aplicacao_financeira` (preferência por nome `APLICACAO FINANCEIRA`, depois
código `APL`). Sem fundo, o item **não é emitido** e vira pendência
`aplicacao_sem_fundo` com o texto original.

---

## 5. Orquestrador, validação e pendências

O orquestrador:

1. **Detecta a família** pelo `tipo_envio` declarado e, quando o tipo é
   desconhecido, pelo conteúdo (cabeçalho de planilha ou texto do PDF). Tipo
   declarado e conteúdo divergentes não são mascarados.
2. **Despacha** para o extrator específico. Toda falha de leitura vira
   `DocumentoInvalidoError` com código estável; nenhuma exceção crua escapa.
3. **Valida cada item** contra o contrato do seu `kind`, acumulando problemas
   em vez de interromper o documento.
4. **Classifica** o item em `reconhecido`, `inferido`, `ambiguo` ou
   `desconhecido`, com confiança e justificativa.
5. **Acrescenta rastreabilidade** em `dados.rastreabilidade`: linha de origem,
   página, seção, texto original, justificativa, confiança, classificação
   original e nome do arquivo.
6. **Gera pendências por item**, deduplicadas por código e referência, com
   gravidade e página/ordem quando aplicável.
7. **Compara a competência** do documento com a competência da fonte e registra
   `competencia_divergente` sem bloquear a extração.
8. **Descarta itens complementares não compiláveis**: item `serie`,
   `composicao`, `caixa` ou `aplicacao` com campo obrigatório ausente não é
   emitido; a pendência `item_nao_compilavel` preserva o texto de origem. Isso
   evita que a compilação converta ausência em zero (`coalesce(..., 0)`) ou
   ignore o item em silêncio.
9. **Atribui a chave natural** `sha256(sha256(tupla_semantica) + '#' +
   ocorrencia)`, com ocorrência por tupla dentro do documento, para que linhas
   realmente idênticas sejam preservadas e o reprocessamento gere as mesmas
   chaves.

Itens `kind='lancamento'` **não** são descartados por dados incompletos: eles
seguem para a revisão humana com classificação pendente, que é o fluxo B2.3.

---

## 6. Persistência, promoção e staging

- `processamento_documentos` recebe `tipo_documento` coerente, `parser_versao`,
  `tipo_processamento='extracao'`, status, contagens, `resultado` resumido e
  `resultado_anterior` em reprocessamento.
- `processamento_itens` recebe um item por linha, com `dados` (incluindo
  `kind`), classificação, código de conta, fundo/rubrica sugeridos, confiança e
  `chave_natural`.
- `pendencias` recebe as pendências com `staging_referencia` determinística,
  `processamento_id`, fonte, competência e gravidade.
- **Somente `kind='lancamento'` pode ir ao staging.** A promoção continua
  exclusivamente por `public.fn_promover_processamento_staging(uuid, jsonb)`;
  a Edge Function não chama a RPC, não grava em `staging_lancamentos`, não
  grava em `lancamentos` e não compila.

A chave natural do item serve à rastreabilidade e à estabilidade do
reprocessamento. Ela **não** substitui a chave derivada pela RPC de promoção,
que continua sendo a fonte de verdade do staging.

---

## 7. Segurança

| Controle | Situação |
|---|---|
| Autenticação | JWT do usuário; token ausente/inválido -> 401 |
| Autorização | papel `auditor` validado por `fn_e_membro(condominio_id, 'auditor')` no banco |
| Isolamento multitenant | `service_role` só no backend e **toda** consulta filtrada por `condominio_id` |
| Vínculo documento↔condomínio | verificado pelo `condominio_id` da fonte; referências sempre do mesmo tenant |
| Storage | bucket privado; download autenticado pelo backend; nenhum caminho público |
| Integridade | `hash_sha256` do arquivo conferido antes de qualquer extração |
| Segredos | `anon`/`service_role` apenas em variáveis de ambiente da Edge Function; nada no frontend |
| Logs | a função não registra valores financeiros nem dados pessoais; a resposta ao auditor traz contagens, códigos de pendência e observações técnicas |
| RLS/FORCE | nenhuma tabela, função ou view alterada; nada de `revoke`/`grant` novo |

O deploy manteve `verify_jwt = true`, como na versão anterior.

---

## 8. Idempotência e reprocessamento

- Unicidade `(fonte_id, parser_versao, tipo_processamento)` em
  `processamento_documentos`; o mesmo documento, com a mesma versão de parser,
  não cria segundo processamento.
- Reprocessamento explícito (`forcar=true`) atualiza o registro, incrementa
  `tentativa`, guarda `resultado_anterior` e zera `concluido_em`/`erro`.
- Antes de apagar os itens antigos, o backend tira um snapshot completo; se a
  inserção do novo lote falhar, os itens anteriores são restaurados
  (rollback compensatório) e o processamento fica `falha`.
- Documento inválido **não apaga** os itens anteriores; apenas registra a
  pendência e o status `falha`.
- As chaves naturais são determinísticas pela tupla semântica + ocorrência, sem
  hash do arquivo; reprocessar o mesmo conteúdo produz as mesmas chaves.
- Pendências são deduplicadas por `staging_referencia`; a consulta de
  existência usa `limit(1)`, sem depender de unicidade que a tabela não tem.

A limitação de reprocessamento do staging da B2.3 permanece e está registrada
no §9.

---

## 9. Limitação B2.3 preservada

`staging_lancamentos` tem índice único parcial em `processamento_item_id`. Se
um item já foi promovido e o documento é reprocessado, o item antigo é apagado
e recriado com outro `id`; uma nova promoção do mesmo fato pode criar segundo
staging. Além disso, uma nova decisão humana sobre item já promovido pode ir
ao histórico sem atualizar o staging.

Nada disso foi contornado: a unicidade não foi removida, o staging não é
sobrescrito em silêncio e a B3 não mexe na RPC. A limitação continua registrada
como **dependência obrigatória antes da B4**.

---

## 10. Testes automatizados

### 10.1 Núcleo puro (Node 24)

```bash
node --test supabase/functions/processar-documento/testes/extrator.test.ts
```

**22/22 aprovados**, com fixtures 100% sintéticas (nomes, contas e valores
redondos fictícios). Cobertura dos cenários exigidos:

| # | Cenário | Evidência |
|---|---|---|
| 01 | extrato isolado | `kind='lancamento'`, competência e chave de 64 caracteres |
| 02 | extrato + balancete | `lancamento`, `serie` e `composicao` no mesmo lote |
| 03 | todos os documentos | os cinco `kind` presentes |
| 04 | ausência de BTG | extrato, balancete e caixa continuam válidos |
| 05 | dados incompletos | valor fica ausente (não zero) e gera `dados_insuficientes` |
| 06 | documento inválido | zero itens e `documento_invalido` |
| 07 | competência divergente | pendência sem bloquear |
| 08 | duplicidade real | tuplas iguais, ocorrências e chaves diferentes |
| 09 | reprocessamento | mesmas chaves para o mesmo conteúdo |
| 10 | extração parcial | balancete sem resumo continua válido com `extracao_parcial` |
| 11 | ambiguidade | débito e crédito simultâneos -> `ambiguo` |
| 12 | classificação original | `reconhecido`/`desconhecido` preservados |
| 13 | rastreabilidade | linha, página, seção, texto e justificativa |
| 14 | separação lançamento × complementares | só `lancamento` é promovível |
| 15 | contrato da compilação | campos de `serie`, `composicao`, `caixa` e `aplicacao` |
| 16 | ausência de dupla contagem | complementares não geram lançamento |
| 17 | falha de leitura | zero itens (rollback lógico) |
| 18 | caixa que não fecha | `equacao_invalida` |
| 19 | aplicação sem fundo | item fora da compilação + pendência |
| 20 | `SALDO FINAL` do balancete | fica em `declarado`, não vira `serie` |
| 21 | aplicação: aportes/resgates/rendimentos | separação correta |
| 22 | tipo desconhecido | detecção pelo conteúdo |

### 10.2 Compatibilidade com a compilação (Python + Local)

```bash
python -m pytest scripts/importador/tests/test_b3_extrator_compilacao.py -q
```

**2/2 aprovados**, em transação revertida:

- os itens exatamente no formato emitido pelo extrator são consumidos por
  `fn_compilar_competencia`;
- `serie_linhas=1`, `composicao_linhas=1`, `caixa_linhas=1`,
  `aplicacao_linhas=1`;
- os valores gravados nas quatro tabelas compiladas conferem;
- a compilação **não** cria `lancamentos` nem `staging_lancamentos`;
- a segunda compilação é idempotente e não duplica linhas.

### 10.3 Regressão B2

```bash
python -m pytest scripts/importador/tests/test_b2_promocao_staging.py \
                   scripts/importador/tests/test_b3_extrator_compilacao.py -q
```

**49/49 aprovados** (47 da B2 + 2 da B3).

### 10.4 Runtime da Edge Function

- `node --check` no `index.ts`: sem erro de sintaxe;
- `supabase functions serve processar-documento` no Local: o runtime Deno
  empacotou a função e respondeu;
- `POST` sem sessão -> **401 `sessao ausente`**;
- `POST` com JWT sintético e fonte inexistente -> **404 `fonte nao encontrada`**,
  provando que o bundle carregou, o `supabase-js` inicializou e o caminho de
  leitura do tenant executou. Nenhum documento foi lido ou gravado.

---

## 11. Aplicação em Local e DEV

**Local:** a função foi servida pelo runtime local e respondeu aos testes de
fumaça do §10.4. Nenhum dado foi gravado.

**DEV `hjaknwsxarykuvjftbte`:** a função `processar-documento` passou de
**versão 10** para **versão 11**, `status = ACTIVE`, `verify_jwt = true`,
`ezbr_sha256` alterado de `2dd2ea1f…` para `388f468f…`.

O primeiro deploy pelo empacotador Docker falhou com `413 request entity too
large` (bundle de 32,02 MB, por causa de `pdfjs-dist`/`xlsx`). O deploy foi
refeito com `--use-api` (empacotamento no servidor), que é o caminho suportado
para esse tamanho. A versão 10 permaneceu `ACTIVE` durante a tentativa que
falhou; não houve indisponibilidade.

Após o deploy, um `POST` com a chave `anon` (JWT válido, sem usuário) devolveu
**401 `sessao invalida`**. Isso prova que a versão 11 inicializou no runtime do
DEV e executou o código novo, sem erro de importação ou de boot. A chamada não
leu documento, não gravou e não processou nada.

Nenhum SQL foi executado no DEV nesta etapa: não houve upload, processamento,
promoção, aprovação ou compilação. Nenhuma migration foi aplicada porque
nenhuma foi criada.

---

## 12. Resultados, resíduos e evidências

| Verificação | Local | DEV |
|---|---|---|
| Função `processar-documento` | servida e respondendo | versão 11, `ACTIVE`, 401 no smoke test |
| `lancamentos` | 778 (inalterado) | não consultado por SQL nesta etapa |
| `staging_lancamentos` | 0 | 5 registros históricos de 27/11/2026 preservados |
| Condomínio sintético `COND B3` | 0 | 0 |
| Processamentos da B3 | 0 | 0 |
| Migrations criadas | 0 | 0 |
| Dados de outubro/2026 | não processados | não processados |
| PROD | não acessado | não acessado |

Os fixtures do pytest rodam em transação revertida; os do Node não tocam banco.
Não há resíduo sintético.

---

## 13. Classificação e ressalvas

**Classificação: APROVADA COM RESSALVAS.**

O extrator canônico está implementado, testado e publicado em DEV, e a
compatibilidade com a compilação foi provada com fixtures sintéticas. As
ressalvas são:

1. **Sem execução ponta a ponta em DEV com documento sintético.** Não existe
   documento autorizado para upload nem usuário/token sintético de teste; a
   validação em DEV ficou limitada a deploy `ACTIVE`, ao smoke test `401
   sessao invalida` (que prova o boot do código novo) e ao empacotamento
   verificado no runtime local. A primeira execução real deve ser feita pelo
   usuário, com documento autorizado, preferencialmente no Local.
2. **PDF sem camada de texto (digitalizado) não é suportado.** Não há OCR
   externo; o documento vira pendência `arquivo_ilegivel`. Isso é decisão de
   escopo, não falha silenciosa.
3. **Limitação B2.3 de item já promovido** permanece e é dependência
   obrigatória antes da B4.
4. **Deploy por `--use-api`.** O bundle Docker excede o limite de upload; o
   caminho suportado é o empacotamento no servidor. Isso deve ser observado em
   futuros deploys.

---

## 14. Confirmações finais

- PROD `aejuoiwxzzsxmhhizwau` **intocado**: nenhuma conexão, migration, deploy
  ou leitura.
- **Outubro/2026 não processado**: nenhum documento real, nenhuma importação,
  nenhuma promoção, nenhuma compilação real.
- Nenhum dado histórico alterado; nenhum `supabase db reset`.
- Nenhum commit, push, merge ou deploy do frontend.
- B4 **não iniciada**.

**PARE — aguardando avaliação e autorização.**
