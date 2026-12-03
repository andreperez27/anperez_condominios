# E6.7.11 — Publicação controlada no DEV e reprocessamento do extrato existente

**Data:** 02/12/2026
**Projeto:** Supabase DEV `hjaknwsxarykuvjftbte`. PROD `aejuoiwxzzsxmhhizwau` não foi acessado.
**Classificação: CONCLUÍDA COM RESSALVAS** — critério de sucesso atingido: extrato real de 2025-05 processado no DEV, sem novo upload, com histórico preservado e sem promoção/aprovação/compilação. Ressalvas: primeira tentativa de deploy retornou HTTP 500 e foi repetida com sucesso; o ID de usuário no texto da autorização tinha dois dígitos transpostos.

---

## 1. Identificadores utilizados

| Recurso | ID |
|---|---|
| Projeto DEV | `hjaknwsxarykuvjftbte` (CLI vinculada, confirmada antes do deploy) |
| Condomínio isolado | `eca7832a-273a-4139-bfc3-4350da1b5fd5` |
| Competência | `ef05a95f-2cfc-4dd6-88bd-eed389d1a494` (2025-05) |
| Usuário auditor | `963c986a-cf2f-4a7e-ad2b-a60b8e70ff56` |
| Fonte existente | `a55df7b3-51de-4273-818e-f0eae18f72ff` |
| Processamento anterior | `0d606dfc-99d8-4c1f-8699-d90b889e7f1b` |
| Novo processamento | `60ddf88f-97b1-4a2a-a3e6-ad7eba3a66ec` |
| Parser publicado | `2026-12-02.1-e6710` |

**Correção de identificador:** a autorização trouxe o usuário como `...adb2-a60b8e70ff56`. Consulta somente leitura prévia confirmou que **nenhum** usuário com esse ID existe; o único auditor do condomínio é `...ad2b-a60b8e70ff56`, exatamente o usado nas etapas E6.7.7/E6.7.10. Foi utilizado o usuário existente e verificado — nenhum usuário foi criado, e nenhuma outra identidade foi alterada.

## 2. Etapa A — preparação e deploy

1. Repositório conferido: alteração da E6.7.10 presente (`if (cab.iDesc < 0 && detectarV1(linhas, cab, indiceResumo))`).
2. `PARSER_VERSAO` atualizada de `2026-12-01.1-b3` para `2026-12-02.1-e6710` em `index.ts:31`.
3. Testes do extrator após a mudança: **28/28**; checagem sintática Node OK.
4. `supabase/.temp/project-ref` = `hjaknwsxarykuvjftbte`; a CLI estava autenticada e a função `processar-documento` era a versão 14, `verify_jwt=false`.
5. Primeiro deploy: HTTP 500 do Management API (`Function deploy failed due to an internal error`), sem aplicação parcial — a lista de funções continuava na versão 14.
6. Segunda tentativa, idêntica e com `--debug`: sucesso.

Comando utilizado:

```
supabase functions deploy processar-documento --project-ref hjaknwsxarykuvjftbte --no-verify-jwt --use-api
```

Função publicada: **versão 15**, `status=ACTIVE`, `verify_jwt=false`, hash `1093d38b…` (antes `55f49957…`). Nenhum outro projeto recebeu deploy.

## 3. Etapa B — reprocessamento

Executado por `scripts/e6711_reprocessar_dev.py`, com escopo restrito:

* reutilizou condomínio, usuário, competência e fonte existentes;
* reativou somente condomínio, vínculo e senha do **mesmo** usuário (identidade única preservada); novo JWT obtido e `fn_e_membro(cond, 'auditor')` confirmado;
* chamou a Edge Function com `p_fonte_id = a55df7b3-…` e **`forcar=false`**;
* **nenhum upload**, nenhuma nova fonte, nenhum `forcar=true`;
* Edge Function: HTTP 200, `status = processado_com_pendencias`, `reprocessado = false`;
* novo registro de processamento com o parser `2026-12-02.1-e6710`, distinto do anterior.

## 4. Etapa C — contagens reais e validação

| Métrica | Valor real | Projeção E6.7.9 |
|---|---:|---:|
| Extraídos | **575** | ~575 |
| Reconhecidos | **429** | 429 |
| Inferidos | **0** | 0 |
| Ambiguos | **0** | 0 |
| Desconhecidos | **146** | 146 |
| Itens em `processamento_itens` | 429 reconhecidos + 146 desconhecidos | — |
| Códigos não mapeados | 32 | 32 |

Validações executadas e aprovadas:

* **Códigos e descrições originais preservados:** 5 linhas da cópia canônica confrontadas com `codigo_conta`, `descricao_origem`, `dados.historico` e `texto_origem` gravados — idênticas.
* **Sem inferência ou decisão automática:** 0 inferidos, 0 ambíguos, 0 linhas em `processamento_decisoes` para o novo processamento.
* **RESUMO:** débitos, créditos e equação do saldo final conferem com o bloco `RESUMO` do próprio arquivo; nenhuma pendência `divergencia_resumo_extrato`. Valores financeiros não foram impressos nem versionados.
* **Pendências novas:** 32 do tipo `classificacao`, título `Codigo de conta sem mapeamento` (uma por código não mapeado).
* **Histórico preservado:** processamento antigo permanece `falha`, parser `2026-12-01.1-b3`, tentativa 1; sua pendência `arquivo_ilegivel` permanece `aberta` com `staging_referencia` original.
* **Ponto de parada:** `staging_lancamentos = 0`, `lancamentos = 0`, `fontes_importacao = 1`. Nenhuma RPC de promoção, aprovação, compilação ou reconciliação foi chamada.
* A Edge Function registrou 1 `importacoes` como parte do próprio processamento — não é promoção nem aprovação.

## 5. Estado anterior × posterior

| Item | Antes | Depois |
|---|---|---|
| Condomínio / membro | inativos | inativos (reativados apenas durante a execução) |
| Sessões / refresh tokens | 0 / 0 | 0 / 0 |
| Identidades do usuário | 1 | 1 |
| Processamentos da fonte | 1 (`falha`) | 2 (`falha` + `processado_com_pendencias`) |
| Pendências do condomínio | 1 (`arquivo_ilegivel`) | 33 (1 antiga + 32 novas) |
| Storage | 1 objeto (`06fe023f…`) | 1 objeto, inalterado |
| Fontes | 1 | 1 |
| Staging / lançamentos | 0 / 0 | 0 / 0 |

Encerramento: condomínio e vínculo desativados, sessões e refresh tokens revogados. Fonte, objeto Storage, ambos os processamentos e todas as pendências preservados.

## 6. Confirmação de ambiente

Todas as operações remotas usaram a CLI vinculada ao DEV; o deploy declarou `--project-ref hjaknwsxarykuvjftbte` e o log do `--debug` mostrou `POST https://api.supabase.com/v1/projects/hjaknwsxarykuvjftbte/functions/deploy`. PROD permaneceu intocado. Não houve migration, alteração de tabela/RPC/RLS, commit, push, merge, upload, reprocessamento de outra fonte, promoção ou aprovação.

Evidências: `dados_trabalho/e6711/evidencia.json`, `dados_trabalho/e6711/relatorio.txt`.

## 7. Ressalvas e próxima etapa

* Deploy exigiu duas tentativas por erro transitório 500 do Management API.
* O ID de usuário na autorização estava com dígitos transpostos; foi usado o usuário real verificado, sem criação de identidade.
* Os 146 desconhecidos seguem como pendências de classificação; decisões humanas são necessárias antes de promover.
* **PARADA OBRIGATÓRIA cumprida.** Próxima etapa depende de autorização expressa para: promover somente os 429 reconhecidos com `p_decisoes = {}`, aprovar o staging permitido, compilar, reconciliar e conferir Extrato/Dashboard. Não reprocessar fontes de outros condomínios.
