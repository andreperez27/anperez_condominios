# E6.7.5 — Correções da importação pela interface e conclusão dos testes

**Data:** 02/12/2026
**Etapa:** E6.7.5 — correção autorizada dos dois defeitos da E6.7.4 e validação no DEV.
**Ambiente:** DEV `hjaknwsxarykuvjftbte`; front local `http://localhost:3000` em modo `devremoto`.
**PROD `aejuoiwxzzsxmhhizwau`:** não acessado.
**Escopo executado:** duas alterações de código (1 linha no front, 1 linha na Edge Function), 1 teste de regressão novo, deploy da Edge Function **exclusivamente no DEV**, testes automatizados e validação no navegador.
**Não executado:** nova importação real, promoção/aprovação, alteração de mapeamentos, migrations, RPCs, tabelas, commit/push/merge.
**Classificação: PRONTA — a interface está pronta para receber o extrato real de maio/2025, mediante autorização expressa.**

> Observação de caminho: a solicitação citou `scripts/hooks/useImportacaoExtrato.js`.
> O arquivo efetivo no repositório é `front/src/features/importacao/useImportacaoExtrato.js`;
> foi esse o arquivo corrigido.

---

## 1. Correção do modal legado (E6.7.4, causa 1)

`front/src/features/importacao/useImportacaoExtrato.js:46-54` — a chamada ao validador puro agora converte o `File` do navegador para as chaves esperadas pelo helper:

```js
const invalido = validarArquivo(
  { nome: arquivoSelecionado.name, tamanho: arquivoSelecionado.size },
  EXTENSOES,
)
if (invalido) { setErro(invalido.mensagem); return }
```

O restante do fluxo (hash, leitura no navegador, consulta de duplicata, contas mapeadas, conferência, confirmação e aprovação) permanece intacto. `front/src/lib/envioDocumentos.js` **não foi alterado** — o painel novo e os testes existentes já chamavam o helper com `{ nome, tamanho }`, portanto a compatibilidade das demais chamadas foi preservada.

### 1.1 Teste de regressão

Novo arquivo `front/tests/validacao_arquivo_importacao.test.jsx`. Diferente de `importacao_extrato.test.jsx` (que mockava `validarArquivo: () => null`), o novo teste usa o **validador real** envolvido por um espião e objetos `File` reais:

| Cenário | Resultado esperado | Resultado |
|---|---|---|
| `extrato_condominio_2025-05.xls` | aceito; espião recebe `{ nome, tamanho }` e `['xls','xlsx']` | PASS |
| `extrato.xlsx` | aceito pela mesma regra | PASS |
| `extrato.pdf` | recusado; nenhum RPC e nenhum upload | PASS |
| arquivo vazio | recusado; nenhum RPC e nenhum upload | PASS |
| 21 MB | recusado com o `tamanho` correto; nenhum RPC e nenhum upload | PASS |

**Resultado: 5/5 aprovados.**

---

## 2. Correção do CORS da Edge Function (E6.7.4, causa 2)

`supabase/functions/processar-documento/index.ts:36-40`:

```ts
const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-application-name',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}
```

### 2.1 Cabeçalhos efetivamente usados pelo cliente

Capturados no navegador (`supabase-js/2.119.0; runtime=web`):

| Cabeçalho da requisição | Valor observado | Está liberado? |
|---|---|---|
| `apikey` | chave anon pública | sim |
| `authorization` | JWT `authenticated` (redacionado) | sim |
| `content-type` | `application/json` | sim |
| `x-application-name` | `anperez-condominios` | **sim (acrescentado)** |
| `x-client-info` | `supabase-js/2.119.0; runtime=web` | sim |

`Access-Control-Expose-Headers` do gateway já cobre os cabeçalhos de resposta usuais; nenhum outro cabeçalho personalizado foi observado.

### 2.2 Testes da Edge Function no navegador

| Teste | Evidência | Resultado |
|---|---|---|
| `OPTIONS` | HTTP 200 | PASS |
| `POST` com JWT e `p_fonte_id` inexistente | **HTTP 404** (`state=completed`, sem `net::ERR_FAILED`) — resposta de erro do backend recebida pelo front e convertida em mensagem amigável | PASS |
| Sem token (`apikey` apenas) | HTTP 401 `{"erro":"sessao ausente"}` | PASS |
| Console | **zero** mensagens CORS / `Access-Control` / `ERR_FAILED` | PASS |
| Cabeçalho de resposta | `access-control-allow-headers: authorization, x-client-info, apikey, content-type, x-application-name` | PASS |

### 2.3 Deploy

```
supabase functions deploy processar-documento --project-ref hjaknwsxarykuvjftbte --no-verify-jwt --use-api
→ Deployed Functions on project hjaknwsxarykuvjftbte: processar-documento
→ versão 14, status ACTIVE, verify_jwt=False
```

Nenhum outro projeto recebeu deploy.

---

## 3. Testes automatizados e evidências consolidadas

| Suite | Comando | Resultado |
|---|---|---|
| Front — regressão nova | `npm --prefix front test -- --run tests/validacao_arquivo_importacao.test.jsx` | **5/5** |
| Front — suíte completa | `npm --prefix front test` | **379/379** em 32 arquivos |
| Núcleo da Edge Function | `node --test supabase/functions/processar-documento/testes/extrator.test.ts` | **22/22** |

Nenhuma falha, nenhum teste pulado.

### 3.1 Validação no navegador — modal legado

| Ação | Observação |
|---|---|
| Selecionar XLS de 2025-05 (cópia preservada) | O erro antigo "formato não aceito" **desapareceu**. O fluxo avançou até a consulta RPC e retornou `este arquivo já foi enviado neste condomínio e competência — nada foi reenviado` (o hash já está registrado no DEV desde a reprodução da E6.7.4) — prova de que a validação passou |
| Selecionar XLSX sintético (`extrato_sintetico_e675.xlsx`, hash novo) | Prévia exibida: `PERÍODO 2026-10-01 a 2026-10-31`, `LAYOUT extrato_v2`, `LINHAS 2`, `CRÉDITOS 300,00`, `DÉBITOS 1.500,00`, `SALDO FINAL 4.000,00`, 2 linhas reconhecidas e botão **Confirmar importação** presente (desabilitado apenas porque o RESUMO sintético diverge — comportamento correto) |
| Selecionar PDF inválido | Mensagem `formato não aceito para este documento — envie um arquivo XLS, XLSX`; nenhuma confirmação de importação; nenhuma requisição RPC/upload nova |

Nenhum arquivo real foi importado em nenhum desses testes.

---

## 4. Competência do extrato — documento, sem alterar código

**Necessidade:** na E6.7.4, o painel **Enviar arquivos** registrou `extrato_2025-05.xls` sob a competência default **2026-12** (`34f4dce7-…`). O modal legado, por outro lado, infere a competência do conteúdo. Deixar o painel novo sem validação permite associar um extrato de maio/2025 a dezembro/2026 e poluir a competência errada.

**Solução mínima proposta (não implementada nesta etapa):**

1. No `PainelEnvioDocumentos.jsx`, antes de `processarEnvio`, ler a competência do arquivo selecionado com o mesmo mecanismo já existente no front (`leitorExtrato.js` / SheetJS, rótulo `PERIODO` nas primeiras linhas).
2. Comparar com a competência escolhida no seletor.
3. Se divergirem, **bloquear o envio** com mensagem explícita:
   `O arquivo parece ser de 2025-05, mas a competência selecionada é 2026-12. Ajuste a competência antes de enviar.`
4. Fallback mais simples, caso se queira evitar leitura de conteúdo: extrair `AAAA-MM` do nome do arquivo quando presente e exigir confirmação explícita em caso de divergência.

A lógica automática de identificação **não foi alterada** nesta etapa, conforme a restrição.

---

## 5. Preservação de dados

Verificado por SQL somente leitura ao final:

| Item | Estado |
|---|---|
| Contas mapeadas, rubricas, fundos, aliases | **inalterados** (19 / 31 / 7 / 55 na Niágara) |
| Fonte de teste `2fbdc81d-…` (13:54Z) | preservada, `recebido` |
| Competência 2026-12 `34f4dce7-…` | preservada |
| Fonte `96ec65a0-…` criada na reprodução da E6.7.4 | preservada |
| Importações / staging / lançamentos | **0 / 0 / 0** — nenhuma alteração |
| Arquivos originais | não modificados |
| Git | HEAD `3e3b5fe3862e26ede01184bf4c83f1a8e54623c2`; sem commit, push ou merge |

Não houve nova importação real, promoção, aprovação ou compilação.

---

## 6. Autorizações adicionais necessárias para a próxima etapa

| Ação | Classificação |
|---|---|
| Importar efetivamente o XLS de maio/2025 pela interface e conferir os lançamentos na aba Extrato | **PENDENTE DE AUTORIZAÇÃO** |
| Aprovar staging e compilar a competência 2025-05 | **PENDENTE DE AUTORIZAÇÃO** |
| Decidir os 15 códigos não mapeados e as ambiguidades água/gás | **PENDENTE DE AUTORIZAÇÃO** |
| Validação de competência antes do envio no painel novo (item 4) | **PENDENTE DE AUTORIZAÇÃO — não bloqueia o piloto pelo modal legado** |
| Encerramento lógico dos resíduos da reprodução da E6.7.4 | **PENDENTE DE AUTORIZAÇÃO** |
| Esclarecer a divergência do XLS na pasta de origem (`93a128cc…` × `06fe023f…`) | **PENDENTE DE AUTORIZAÇÃO** |

---

## 7. Classificação final

| Item | Classificação |
|---|---|
| Correção do modal legado + teste de regressão | **LIBERADO — executado e aprovado** |
| Correção do CORS + deploy no DEV (v14) | **LIBERADO — executado e aprovado** |
| Suítes front (379) e núcleo EF (22) | **LIBERADO — sem regressões** |
| Navegador: XLS/XLSX aceitos, inválido recusado, sem envio indevido | **LIBERADO — aprovado** |
| Navegador: OPTIONS/POST/401/erros sem CORS | **LIBERADO — aprovado** |
| Validação de competência antes do envio | **PENDENTE DE AUTORIZAÇÃO** (documentada) |
| Importação real de 2025-05 + visualização na aba Extrato | **PENDENTE DE AUTORIZAÇÃO** — próxima etapa |

**A interface está pronta para receber o extrato real de maio/2025.** Os dois defeitos que impediam a importação foram corrigidos e comprovados por testes automatizados e pelo navegador; o backend está no DEV na versão 14 e responde sem bloqueio CORS.

**PARE — aguardando autorização expressa para a importação real. Não abrir novas frentes de desenvolvimento.**
