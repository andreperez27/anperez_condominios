# E6.7.10 — Correção do parser para o extrato real de maio/2025

**Data:** 02/12/2026
**Ambiente:** trabalho local. Nenhuma Edge Function foi executada contra o documento real, nenhum upload, nenhum reprocessamento e nenhuma alteração em DEV/PROD.
**Classificação: CONCLUÍDA COM RESSALVAS** — correção aplicada e comprovada por testes automatizados; a importação real continua aguardando autorização específica. A ressalva é uma falha **preexistente e não relacionada** na bateria Python de piloto.

---

## 1. Correção aplicada

Arquivo: `supabase/functions/processar-documento/extratores/extrato.ts:203`.

```diff
-  if (detectarV1(linhas, cab, indiceResumo)) {
+  if (cab.iDesc < 0 && detectarV1(linhas, cab, indiceResumo)) {
     throw new DocumentoInvalidoError(
       'layout_extrato_v1_fora_de_escopo',
       'layout extrato_v1 (codigo puro) esta fora do escopo; o arquivo vira pendencia',
     )
   }
```

`acharCabecalho()` já identifica o cabeçalho de 6 colunas como `extrato_v3` quando existe `Descrição Conta`. Agora a recusa por código puro só ocorre quando **não** há essa coluna — preservando a decisão D7 para o `extrato_v1` verdadeiro e para o `extrato_xlsx_v1`. Nenhuma regra de classificação, inferência, promoção ou aprovação foi tocada.

## 2. Testes novos

Arquivo: `supabase/functions/processar-documento/testes/extrator.test.ts` (22 → 28 testes).

| # | Teste | Prova |
|---|---|---|
| 23 | `extrato_v3` com código puro e coluna de descrição — fixture canônica de 2025-05, **somente leitura** | `valido=true`, `erro=null`, competência `2025-05`, 575 itens, presença de reconhecidos e desconhecidos, sem `divergencia_resumo_extrato` |
| 24 | `extrato_v1` verdadeiro (5 colunas, sem descrição) | continua `valido=false`, erro `layout_extrato_v1_fora_de_escopo`, zero itens |
| 25 | `extrato_v2` (`código - DESCRIÇÃO`) | continua aceito; código `1001` e descrição extraídos corretamente |
| 26 | Preservação dos originais — fixture canônica | `descricao_origem`, `historico`, `data_lancamento` e `texto_origem` idênticos à linha lida do arquivo |
| 27 | Código desconhecido | item `9999` classificado `desconhecido`, extração não bloqueada, pendência `codigo_sem_mapeamento` criada |
| 28 | RESUMO | divergência injectada em fixture sintética gera `divergencia_resumo_extrato` com `valido=true` e itens preservados |

A fixture real é lida de `dados_trabalho/documentos/2025-05/extrato_2025-05.xls` via `xlsx` de `front/node_modules`, sem escrita; o arquivo não foi modificado. Se a cópia canônica não existir, os testes 23/26 são `skip` com aviso explícito — os demais 26 testes são sempre executados.

## 3. Validações executadas

| Comando | Resultado |
|---|---|
| `node --test supabase/functions/processar-documento/testes/extrator.test.ts` | **28/28**, 0 falhas, 0 skips, ~1,3 s |
| `node --experimental-strip-types --check` nos dois arquivos TS alterados | OK |
| `npm test` (front, vitest) | **33 arquivos, 393/393** testes, 0 falhas |
| `npm run lint` (front) | **0 erros**; 1 aviso preexistente em `src/context/SessaoContexto.jsx:279` (`react-refresh/only-export-components`) |
| `npm run build` (front) | OK — `check:ambiente` verde, 130 módulos, `dist/404.html` gerado (1.281 bytes) |
| Subconjunto Python sem banco (`test_estrutura_json`, `test_integracao_json_2025_05`, `test_piloto_2025_05`, `test_reconhecimento`, `test_reconhecimento_multicamadas`) | **40 passaram, 1 falhou** — ver ressalva abaixo |

Não foi rodada a bateria pgTAP nem testes Python com `psycopg2`, porque exigem banco e poderiam alterar dados — fora do escopo desta etapa. Não há lint específico para Edge Function no repositório (Deno ausente); a checagem sintática com Node 24 supriu essa função.

### Ressalva — falha Python preexistente

`scripts/importador/tests/test_piloto_2025_05.py::test_originais_intactos` espera que `~\Desktop\condominio\app condominial\data\renamed\extrato_condominio_2025-05.xls` tenha o hash `06fe023f…`. O arquivo realmente presente nessa pasta de origem tem hash `93a128cc…` (já documentado em `RELATORIO_E6_7_6_DINAMICA_PRIMEIRO_DASHBOARD.md`), enquanto a **cópia canônica** em `dados_trabalho/documentos/2025-05/extrato_2025-05.xls` tem `06fe023f…`, intacta. A falha é de expectativa do teste em relação à origem, não foi introduzida nesta etapa e não envolve os arquivos alterados. Os outros 40 testes do subconjunto passaram.

## 4. `PARSER_VERSAO` — avaliação (não alterada)

* Versão atual: `2026-12-01.1-b3` (`index.ts:31`). A fonte `a55df7b3-…` tem **1** processamento com essa versão, status `falha`, tentativa 1 (consulta somente leitura no DEV).
* Chave de unicidade: `(fonte_id, parser_versao, tipo_processamento)` (`20261129000100_processamento_documentos.sql:46`).
* **Com bump de versão:** `index.ts:293-299` não encontra `anterior` e cria um **novo** `processamento_documentos` para a mesma fonte; o registro `falha` e a pendência `arquivo_ilegivel` permanecem intactos. É o caminho que preserva o histórico.
* **Sem bump e com `forcar: true`:** reaproveita a mesma linha, incrementa `tentativa` para 2, grava `resultado_anterior` e substitui os itens (`index.ts:314-325, 502-547`); a pendência antiga fica órfã e o status `falha` é sobrescrito.
* Impacto global: após deploy, todos os condomínios passam a aceitar v3 com código puro; arquivos antes recusados só mudam se houver **reprocessamento explícito**.

**Decisão:** não incrementar `PARSER_VERSAO` nesta etapa. Justificativa registrada: o bump só faz sentido acompanhado do deploy autorizado e da retomada da importação; alterá-lo agora não teria efeito sem deploy e violaria a restrição de não publicar. Recomenda-se `2026-12-02.1-e6710` na etapa de importação.

## 5. Recomendação para a próxima etapa

1. Autorizar deploy da Edge Function com a correção e `PARSER_VERSAO = 2026-12-02.1-e6710`.
2. Reativar somente o condomínio `eca7832a-…`, o vínculo de auditor `963c986a-…` e a autenticação do mesmo usuário; obter novo JWT.
3. Chamar a Edge Function com o `p_fonte_id` existente (`a55df7b3-…`), **sem novo upload** — a função baixa o objeto pelo `caminho_relativo` e valida o SHA-256.
4. Conferir ~575 itens, 429 reconhecidos, 146 desconhecidos (32 códigos), autoteste sem divergência e competência `2025-05`.
5. Promover com `p_decisoes = {}` (só reconhecidos), aprovar, compilar, reconciliar e verificar as views do Extrato/Dashboard.
6. Enviar balancete e despesas locais de 2025-05 em etapa separada; BTG permanece fora.
7. Não reprocessar fontes de outros condomínios.

## 6. Restrições cumpridas

Nenhuma execução da Edge Function contra o documento real, nenhum reprocessamento, upload, reativação, alteração de dados em DEV/PROD, migration, RPC ou tabela, deploy, commit, push ou merge. Os documentos originais não foram modificados (hash da cópia canônica reconferido: `06fe023f…`).
