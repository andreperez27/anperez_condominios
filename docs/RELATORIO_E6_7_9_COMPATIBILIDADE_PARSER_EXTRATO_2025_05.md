# E6.7.9 — Compatibilidade do parser com o extrato real de maio/2025

**Data:** 02/12/2026
**Ambiente:** DEV `hjaknwsxarykuvjftbte`, somente leitura. PROD `aejuoiwxzzsxmhhizwau` não acessado.
**Modo:** diagnóstico. Nenhuma alteração de parser, TypeScript, RPC, Edge Function, banco ou migration; nenhum upload, reprocessamento, reativação, exclusão ou commit/push.
**Classificação: CONCLUÍDO COM RESSALVAS** — causa raiz identificada com precisão; a solução futura não foi implementada nesta etapa, por determinação da própria etapa.

---

## 1. Causa raiz

A rejeição **não** é falta de mapeamento e **não** é incompatibilidade real de colunas. É um **defeito do detector `detectarV1` no extrator canônico TypeScript**, que ignora a existência da coluna `Descrição Conta` e decide o layout apenas pelo conteúdo da coluna `Conta`.

`supabase/functions/processar-documento/extratores/extrato.ts`:

* `acharCabecalho()` (linhas 49-79) localiza as colunas **pelo rótulo**. Com o cabeçalho real, `iCod=0`, `iDesc=1`, `iData=2`, `iHist=3`, `iDeb=4`, `iCred=5` e `layout='extrato_v3'` (linha 72).
* `detectarV1()` (linhas 81-91) conta quantas células da coluna `iCod` são **somente dígitos**. Se todas forem, devolve `true` — sem consultar `cab.layout` nem `cab.iDesc`.
* `extrairExtrato()` (linhas 201-208) chama `detectarV1()` **depois** de `acharCabecalho()` e lança `layout_extrato_v1_fora_de_escopo` antes de ler qualquer linha ou consultar `contas_origem`.

O arquivo real tem 6 colunas e cabeçalho de **v3**, mas a coluna `Conta` contém código puro (`1001`, `1002`, …). Dos 576 registros entre o cabeçalho e o `RESUMO`, 575 têm código e **todos os 575** batem com `^\d{3,5}$`; 1 linha está em branco. Logo `puros === codigos` e o extrator recusa o arquivo como se fosse v1.

O importador Python (`scripts/importador/parsers/extrato.py:118-128`) **não** tem esse defeito: `_detectar_layout()` reconhece primeiro o cabeçalho de 6 colunas e devolve `extrato_v3`; só cai em `extrato_v1` quando não há coluna de descrição. Ainda assim, ele também recusa o v1 por decisão de escopo D7 (`docs/PLANO_FASE1.md:37`, `docs/IMPORTACAO.md:102-105`).

**Prova adicional:** o catálogo do condomínio isolado contém `layouts_aceitos = [extrato_v1, extrato_v2, extrato_v3, extrato_xlsx_v1]` e `extensoes = [xls, xlsx]`, ativo. Ou seja, nem o catálogo, nem a extensão, nem o hash, nem a competência bloquearam o envio. A única barreira foi a regra do detector.

---

## 2. Layout real × layouts suportados

| Layout | Estrutura | Como o extrator TS trata | Como o importador Python trata | Situação no arquivo real |
|---|---|---|---|---|
| `extrato_v1` | 5 colunas: `Conta \| Data \| Histórico \| Débito \| Crédito`; coluna 0 com código puro, **sem** coluna de descrição | Rejeita (`detectarV1`) | Rejeita explicitamente (D7) | Não é o caso: o arquivo tem 6 colunas |
| `extrato_v2` | 5 colunas, coluna 0 = `código - DESCRIÇÃO` | Aceito: `puros = 0`, `iDesc=-1`, `layout=v2` | Aceito | Não é o caso |
| `extrato_v3` | 6 colunas: `Conta \| Descrição Conta \| Data \| Histórico \| Débito \| Crédito` | **Deveria ser aceito**, mas é recusado quando a coluna `Conta` é código puro | Aceito pelo cabeçalho, antes de olhar a coluna 0 | **É exatamente o arquivo real** |
| `extrato_xlsx_v1` | `.xlsx`, aba `contaCorrente`, 5 colunas, código puro | Também cai em `detectarV1` e é recusado | Fora do escopo D7 | Não é o caso (arquivo é `.xls`) |

Estrutura medida do arquivo (sem valores financeiros): aba `contaCorrente`, 584 linhas, 6 colunas; linha 1 `Conta Corrente`; linha 2 `Período DE: 01/05/2025 ATÉ: 31/05/2025`; linha 3 = cabeçalho v3; linhas 4-579 = corpo; linha 580 = `RESUMO`; linhas 581-584 = saldo inicial, débito total, crédito total, saldo final.

---

## 3. Campos extraíveis e limitações

### 3.1 Campos que o extrator já lê corretamente

| Campo | Origem | Cobertura medida |
|---|---|---|
| `codigo_conta` | coluna `Conta` (`texto()`, sem conversão) | 575 linhas; 50 códigos distintos, 3 a 5 dígitos |
| `descricao_conta` | coluna `Descrição Conta` (`limparTexto()`, preserva acentos) | 575 linhas |
| `data_lancamento` | coluna `Data` (`dataBR`) | 575 linhas em `dd/mm/aaaa` |
| `historico` | coluna `Histórico` (`limparTexto`) | 575 linhas |
| `valor` / `tipo_movimento` | colunas `Débito` e `Crédito` (numéricas) | 575 linhas; **0** com débito e crédito simultâneos |
| `unidade_numero` | regex da coluna `Histórico` | 531 linhas |
| `documento` | regex `RB`/`CB` no histórico | 502 linhas |
| `vencimento` | regex `V.` no histórico | 33 linhas |
| `linha_origem`, `texto_origem` | linha inteira preservada | 575 linhas |
| `competencia` | fallback `PERIODO` da linha 2 | `2025-05` (confere com a fonte) |

**Autoteste passaria:** as somas do corpo fecham com os quatro rótulos do próprio `RESUMO` (débitos, créditos e equação saldo inicial + créditos − débitos = saldo final — valores mascarados, conforme a regra do repositório). Não há linhas com data ausente, histórico ausente ou valor ausente além da linha em branco, que é ignorada pelo extrator.

### 3.2 Classificação estimada após a correção do detector

| Classe | Linhas | Critério |
|---|---:|---|
| `reconhecido` | 429 | 18 dos 19 códigos de `contas_origem` aparecem no arquivo; todos com `fundo_id` e `rubrica_id` preenchidos |
| `desconhecido` | 146 | 32 códigos distintos presentes no arquivo e ausentes em `contas_origem`; viram 32 pendências `codigo_sem_mapeamento` (uma por código, via `orquestrador.ts:213-229`) |
| `inferido` | 0 | não há linha sem código de conta |
| `ambíguo` | 0 | não há débito+crédito simultâneo nem descrição ambígua |

Com `p_decisoes = {}`, `fn_promover_processamento_staging` promove somente `reconhecido` com fundo, data, valor, tipo e código válidos (`20261201000100_b2_3_correcoes_promocao.sql:775-795`). Os 146 desconhecidos ficam pendentes — sem decisão humana automatizada.

### 3.3 Limitações secundárias (não bloqueantes)

1. `normalizarHistorico()` usa `/\bV\.?(\d{2}\/\d{2}\/\d{2,4})/`: captura 33 ocorrências de `V.`, mas **não** captura as 461 ocorrências de `VC.` nem as 27 de `RC.`. O histórico original continua preservado em `historico` e `texto_origem`; apenas o campo derivado `data_vencimento` fica nulo nesses casos.
2. `documento` só reconhece `RB`/`CB` (502 linhas); `RC.` (27 linhas) não vira campo derivado, mas permanece no texto original.
3. `periodoDeTexto()` (`util.ts:29-30`) não tolera o `:` depois de `ATÉ`. O `periodoDaPlanilha()` do extrato tem fallback que varre as datas da linha e devolve `2025-05`; por isso a competência está correta, mas a regex principal mereceria ajuste futuro.
4. `scripts/importador/config.py:60` registra `extrato_v1` como layout padrão do tipo; o caminho da Edge Function não usa esse valor (usa `enviado:extrato` e detecta pelo conteúdo), então não é a causa nem bloqueia a retomada.

---

## 4. Estrutural ou mapeamento?

**Estrutural no detector, não no mapeamento.** A exceção é lançada em `extrato.ts:203-208`, antes de qualquer leitura de linha e antes de `contaPorCodigo()`. O processamento gravou `registros_extraidos = 0` e `registros_desconhecidos = 0` — se fosse falta de mapeamento, haveria itens extraídos e classificados como `desconhecido`. A pendência criada foi `arquivo_ilegivel` (não `codigo_sem_mapeamento`), com `staging_referencia = <processamento>:documento:invalido`.

Além disso, 429 linhas **já** têm código mapeado com fundo e rubrica. Portanto, corrigida a detecção, a maior parte do arquivo é promovível sem tocar nos mapeamentos.

---

## 5. Menor solução técnica recomendada (não implementada)

Alterar **apenas** a condição de recusa em `extratores/extrato.ts`, preservando a decisão D7 para o v1 verdadeiro:

```ts
if (cab.iDesc < 0 && detectarV1(linhas, cab, indiceResumo)) {
  throw new DocumentoInvalidoError(
    'layout_extrato_v1_fora_de_escopo',
    'layout extrato_v1 (codigo puro) esta fora do escopo; o arquivo vira pendencia',
  )
}
```

Equivalentemente, fazer `detectarV1()` devolver `false` quando `cab.iDesc >= 0`. Nada mais muda: `acharCabecalho()` já isola as colunas pelo rótulo, a classificação por `contaPorCodigo()` já distingue reconhecido/desconhecido, e `classificarPorProblemas()` já encaminha ambiguidades sem promoção automática. Divergências do `RESUMO` continuam como pendência `divergencia_resumo_extrato` com `valido=true` e `limitacoes=true` — não como erro.

Acompanhar, na mesma etapa futura, dois testes sintéticos hoje ausentes (`testes/extrator.test.ts` usa apenas v2 com `código - descrição`):

* v3 com código puro na coluna 0 → aceito, com data/histórico/débito/crédito nas colunas corretas;
* v1 de 5 colunas sem `Descrição Conta` → continua recusado.

---

## 6. Avaliação de regressão

| Alovo | Efeito esperado |
|---|---|
| `extrato_v2` (`código - descrição`) | Nenhum: `puros = 0`, já aceito hoje |
| `extrato_v3` com descrição colada no código | Nenhum: `iDesc >= 0`, continua aceito |
| `extrato_v3` com código puro (caso real) | Passa a ser aceito — é a correção pretendida |
| `extrato_v1` verdadeiro (5 colunas, sem descrição) | Continua recusado: `iDesc < 0` mantém D7 |
| `extrato_xlsx_v1` (5 colunas, código puro) | Continua recusado pelo mesmo critério |
| Balancete, caixa local e aplicação | Nenhum: não usam `extrato.ts` |
| Chave natural, dedup, promoção, aprovação, compilação | Nenhum: a mudança é só no gate de detecção |
| Outros condomínios | Nenhuma reação automática: arquivos antes recusados só mudam de comportamento se houver **reprocessamento explícito** |

Risco a controlar: existe um extrato de 2026-10 no condomínio real que falhou com o mesmo motivo (`RELATORIO_E6_7_6_DINAMICA_PRIMEIRO_DASHBOARD.md:35-38`). Depois da correção ele se tornaria processável **se** alguém o reprocessar. Não reprocessar nada fora do condomínio isolado.

---

## 7. Estratégia de retomada com a fonte e o upload existentes

1. **Não reenviar o arquivo.** `fn_consultar_envio_documento` agora responderia `duplicata` para o mesmo hash; a Edge Function já baixa o objeto pelo `fonte.caminho_relativo` e valida o SHA-256 antes de ler (`index.ts:279-290`). O objeto `eca7832a-…/2025-05/extrato/06fe023f….xls` está intacto.
2. **Publicar a correção com `PARSER_VERSAO` novo** (hoje `2026-12-01.1-b3`). Com versão nova, `index.ts:293-299` não encontra `anterior`, cria **um novo** `processamento_documentos` para a mesma fonte e mantém o registro `falha` anterior intacto — rastreabilidade append-only, sem sobrescrever a pendência `arquivo_ilegivel`. Alternativa: sem bump, usar `forcar: true` reaproveita a mesma linha, incrementa `tentativa` para 2 e guarda `resultado_anterior`; porém altera o registro original e deixa a pendência antiga órfã. **Recomenda-se o bump de versão.**
3. **Reativar somente o condomínio isolado e o vínculo de auditor**, restabelecer a autenticação do mesmo usuário e obter novo JWT — em etapa expressamente autorizada, como na retomada anterior.
4. **Chamar a Edge Function apenas com `p_fonte_id`**, sem upload, e conferir: ~575 itens extraídos, 429 reconhecidos, 146 desconhecidos, autoteste sem divergência, competência `2025-05`.
5. **Promover com `p_decisoes = {}`** (só reconhecidos), aprovar o staging permitido, compilar, reconciliar e verificar `v_lancamentos_com_documentos`, `v_resultado_liquido`, `v_saldos_fundos_competencia`, `v_cobertura_competencias` e `fn_indicadores_competencia`.
6. **Balancete e despesas locais ainda não foram enviados** — são necessários para saldos/Dashboard e exigem upload próprio; não entram nesta retomada do extrato.
7. **Encerramento:** desativar condomínio e vínculo e revogar sessões ao final, preservando fontes, processamentos, pendências e evidências.

### Preservação dos dados da administradora

O extrator lê `Descrição Conta` com `limparTexto()` (mantém acentos) e `Histórico` sem reescrita; guarda `texto_origem` e `linha_origem` em cada item e no bloco `dados.rastreabilidade` (`orquestrador.ts:168-177`). A classificação `desconhecido` é um rótulo do sistema, não uma alteração do dado original. Nenhuma inferência vira decisão humana automática: ela permanece pendente até classificação explícita.

---

## 8. Restrições cumpridas

Somente leitura: nenhuma alteração de parser/TypeScript/RPC/Edge Function/banco, nenhuma migration, nenhum reprocessamento, upload, reativação, exclusão ou modificação de pendência; PROD não acessado; nenhum commit, push ou merge. Evidências consultadas: `dados_trabalho/e677_marco_zero/evidencia_retomada.json`, `relatorio_retomada.txt` e registros DEV via `supabase db query --linked`.

## 9. Ressalvas

* A causa raiz está provada, mas a correção não foi aplicada nesta etapa (restrição explícita).
* Os três ajustes secundários de extração (`VC.`, `RC.`, regex `ATÉ:`) não bloqueiam o extrato de 2025-05, mas limitam campos derivados; não devem ser misturados à correção mínima sem testes próprios.
* As contagens de reconhecidos/desconhecidos são projeções determinísticas do arquivo e dos mapeamentos atuais; só serão confirmadas após reprocessamento autorizado.
