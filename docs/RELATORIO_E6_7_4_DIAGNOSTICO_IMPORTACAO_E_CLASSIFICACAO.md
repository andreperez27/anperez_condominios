# E6.7.4 — Diagnóstico da importação pela interface e da classificação independente

**Data:** 02/12/2026
**Etapa:** E6.7.4 — investigar por que o envio do extrato de maio/2025 pela interface não produziu resultado; propor teste de classificação sem depender de mapeamentos anteriores.
**Ambiente:** DEV `hjaknwsxarykuvjftbte` (front local `http://localhost:3000` em modo `devremoto`).
**PROD `aejuoiwxzzsxmhhizwau`:** não acessado.
**Modo:** exclusivamente diagnóstico — nenhuma alteração de banco, migrations, RPCs, Edge Function ou frontend; nenhuma importação/promoção/aprovação real; nenhum commit/push. Os arquivos originais não foram modificados.
**Classificação: DUAS CAUSAS EXATAS IDENTIFICADAS — (1) bug de uma linha no fluxo legado de importação; (2) CORS da Edge Function bloqueia o processamento a partir do navegador.**

---

## 1. Causa exata da falha de importação

**O fluxo para na seleção do arquivo, no modal "Importar lançamentos", antes de qualquer requisição HTTP.**

`front/src/features/importacao/useImportacaoExtrato.js:48` chama:

```js
const invalido = validarArquivo(arquivoSelecionado, EXTENSOES)
```

`arquivoSelecionado` é um `File` do navegador, cujos campos são **`name`** e **`size`**.
Porém `front/src/lib/envioDocumentos.js:68` define o validador com chaves em português:

```js
export function validarArquivo({ nome, tamanho }, extensoesPermitidas = []) {
  const extensao = extensaoDoNome(nome)   // nome === undefined
  ...
  return { codigo: 'extensao', mensagem: `formato não aceito ...` }
}
```

Com `nome === undefined`, `extensaoDoNome()` devolve `''` e o validador recusa **qualquer** arquivo — inclusive um `.xls` válido. O erro exibido ("formato não aceito … envie um arquivo XLS, XLSX") é enganoso: o arquivo está correto; quem errou é o chamador.

**Confirmado por contraste:** o painel novo `front/src/components/envio/PainelEnvioDocumentos.jsx:195-198` chama o mesmo validador corretamente:

```js
validarArquivo({ nome: arquivo.name, tamanho: arquivo.size }, campo.extensoes)
```

E os testes `front/tests/envio_documentos.test.jsx:114-125` também passam `{ nome, tamanho }`. Ou seja, o helper e seus testes estão certos; **apenas o chamador legado ficou desatualizado** após a refatoração para chaves em português.

---

## 2. Evidências técnicas da reprodução

### 2.1 Reprodução pela interface (navegador do OpenCode)

1. Login em `http://localhost:3000` (modo `devremoto`, URL `https://hjaknwsxarykuvjftbte.supabase.co`) com a conta de teste documentada `auditor@condA.test` — membro auditor do Quinta da Niágara. A conta real `andre.270378@gmail.com` não tem senha registrada no repositório; por isso não foi usada.
2. Menu **Importar lançamentos** → modal "Importar lançamentos" → seleção de `extrato_2025-05.xls` (cópia preservada em `dados_trabalho/documentos/2025-05/`, SHA-256 `06fe023f…`).
3. Resultado imediato na tela:

```
Nao foi possivel carregar os dados
formato não aceito para este documento — envie um arquivo XLS, XLSX
```

4. **Nenhuma requisição HTTP de importação foi feita**: a lista de rede não contém `fn_consultar_envio_documento`, `fn_consultar_contas_mapeadas`, upload para Storage nem `fn_importar_extrato_web`. As únicas requisições são as consultas de painel (`v_*`, `fn_resumo`, `fn_papeis_do_usuario`), todas HTTP 200.
5. **Console do navegador sem erros na seleção do modal legado** — a falha é tratada no estado do componente, não como exceção não capturada.
6. Contraste: no modal **Enviar arquivos** (painel novo), o mesmo XLS foi aceito na seleção — apareceu `extrato_2025-05.xls` / `77 KB` —, confirmando que o formato é válido e que o defeito da seleção é exclusivo do modal legado.
7. **Segundo defeito, no painel novo:** ao abrir o painel e ao disparar o processamento, o console registrou duas falhas CORS em `POST /functions/v1/processar-documento`; as preflights `OPTIONS` responderam 200, mas os `POST` terminaram em `net::ERR_FAILED` (detalhes na seção 3.1).

### 2.2 Evidência no DEV (somente leitura)

| Achado | Dado |
|---|---|
| Competência 2025-05 | **existe** no DEV: `61057269-92ae-4d17-ba6d-cdaf4a2d7252` |
| Fonte registrada | `2fbdc81d-47e0-4e9c-8575-c0677e277475` — `extrato_condominio_2025-05.xls`, 78.848 bytes, hash `93a128cc1714…`, status `recebido`, criada em 02/12/2026 13:54:17Z pelo auditor real |
| Objeto no Storage | `11111111-…/2025-05/extrato/93a128cc…xls`, MIME `application/vnd.ms-excel` |
| Importações | **0** |
| Processamentos da fonte | **0** |
| Staging / lançamentos | **0 / 0** |

Interpretação: a tentativa das 13:54Z passou pelo painel **Enviar arquivos** (que registra a fonte no Storage) e **não chegou ao processamento**; em paralelo, a tentativa pelo modal **Importar lançamentos** parou na validação do `File`, sem chamar `fn_importar_extrato_web`. Resultado: arquivo "enviado" mas nenhum dado útil.

### 2.3 Alerta de integridade do arquivo de origem

O arquivo em `C:\Users\andre\Desktop\condominio\app condominial\data\renamed\extrato_condominio_2025-05.xls` **agora** tem SHA-256 `93a128cc17147f4910894eca3718f25800e333d9f9ca29df951bf5ef1469f31c` (MD5 `cdedc09d0ad864b03ec59a4e0b2880f2`), idêntico ao hash enviado ao DEV. Porém, no diagnóstico E6.7.4 inicial/E6.7.3 esse mesmo caminho media `06fe023f32da32b3560fb9a337e25da0880f778803bc47bfb3307c64bc85cb4f`, que segue sendo o hash das cópias preservadas em:

* `G:\Anperez_Condominios\dados_migracao_niagara\01_originais_relevantes\app condominial\data\renamed\extrato_condominio_2025-05.xls`
* `G:\Anperez_Condominios\dados_trabalho\documentos\2025-05\extrato_2025-05.xls`
* `G:\Anperez_Condominios\dados_trabalho\extratos\extrato_condominio_2025-05.xls`

Todos têm o mesmo `LastWriteTime` (30/09/2026 19:45:56) e o mesmo tamanho (78.848 bytes). **O arquivo agora presente na pasta de origem não é byte-idêntico ao original documentado.** Nada foi alterado por este diagnóstico. Recomenda-se usar a cópia preservada (`06fe023f…`) como referência canônica e esclarecer a divergência antes de qualquer carga.

---

## 3. Correção mínima necessária — PENDENTE DE AUTORIZAÇÃO

**Uma linha**, sem nova migration, RPC, tabela ou view:

```js
// front/src/features/importacao/useImportacaoExtrato.js:48
const invalido = validarArquivo(
  { nome: arquivoSelecionado.name, tamanho: arquivoSelecionado.size },
  EXTENSOES,
)
```

Acompanha recomendação de **um teste de regressão** em `front/tests/importacao_extrato.test.jsx` que passe um `File` real (os testes atuais só exercitam o helper puro com `{ nome, tamanho }`, por isso não pegaram o defeito).

Correção **não executada** — a etapa é diagnóstica.

### 3.1 Segundo bloqueador: CORS na Edge Function

O painel **Enviar arquivos** dispara o processamento com
`supabase.functions.invoke('processar-documento')`
(`front/src/lib/processamento.js:27-33`). O cliente Supabase JS instalado no front envia
o cabeçalho `x-application-name` na preflight. Porém a Edge Function declara em
`supabase/functions/processar-documento/index.ts:36-40`:

```ts
const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}
```

`x-application-name` **não** está na lista. O navegador bloqueia a requisição antes de
chegar à função:

```
Access to fetch at 'https://hjaknwsxarykuvjftbte.supabase.co/functions/v1/processar-documento'
from origin 'http://localhost:3000' has been blocked by CORS policy:
Request header field x-application-name is not allowed by
Access-Control-Allow-Headers in preflight response.
Failed to load resource: net::ERR_FAILED
```

A preflight `OPTIONS` responde 200, mas os `POST` falham (`net::ERR_FAILED`). Isso
explica por que a tentativa das 13:54Z deixou a fonte registrada no Storage **sem
nenhum processamento**. A validação B3.1.3 chamou a Edge Function por HTTP direto
(`requests.post`), sem preflight de navegador — por isso o defeito não apareceu antes.

Correção mínima (também **não executada**): acrescentar `x-application-name` ao
`Access-Control-Allow-Headers` em `index.ts:38` e fazer redeploy da função no DEV.
Alternativa menos recomendável: configurar o cliente front para não enviar o cabeçalho.

---

## 4. Inventário das contas mapeadas (Parte 2)

### 4.1 Visão geral do DEV

| Tabela | Niágara | Outros condomínios | Total |
|---|---:|---:|---:|
| `contas_origem` | **19** | 3 (código `1002` em A/B/C) | 22 |
| `rubricas` | **31** | 2 em cada um dos 3 condomínios sintéticos B3.1.3 | 37 |
| `fundos` | **7** | 9 | 16 |
| `rubrica_aliases` | **55** | 0 | 55 |
| `contas_origem_identificacao` | 0 | 0 | 0 |
| `lancamento_rubrica` (classificação manual) | **0** | 0 | 0 |
| `auditoria_tecnica` (inserts) | 19 (27/11/2026) | demais em testes | 96 registros |

Não existe tabela `public.classificacoes`. Não há mapeamento com `ativo=false`, nem conta `confirmada`: **22/22 são `sugerida`** e `origem_sugestao='mapa_contas.yaml'`. Nenhuma decisão humana gravada (`decidido_por`, `justificativa` nulos).

### 4.2 Contas de origem do Quinta da Niágara (19) — todas `sugerida`

| Código | Descrição original = nome padronizado | Fundo | Rubrica |
|---|---|---|---|
| 1001 | CONDOMINOS EM ATRASO | CC | ATRASO_COTA |
| 1002 | COTAS CONDOMINIAIS | CC | COTA_CONDOMINIAL |
| 1010 | CONSUMO DE GAS | CC | GAS |
| 1023 | CORRECAO MONETARIA | CC | CORRECAO_MONETARIA |
| 1026 | REND.APLIC.FINANC | CC | RENDIMENTO_APLICACAO |
| 1041 | TRANSF. REGUL. ENTRE CONTAS | CC | TRANSFERENCIA_CONTAS |
| 1052 | CONSUMO DE AGUA | CC | AGUA |
| 1098 | MULTAS | CC | MULTAS |
| 1102 | TAXA DE ADMINISTRACAO | CC | TAXA_ADMINISTRACAO |
| 15002 | COTAS DO MES MANUT. PINTURA | PINT | MANUT_PINTURA |
| 1561 | CONSERVACAO DE PISCINA | CC | CONSERVACAO_PISCINA |
| 1641 | CONSUMO DE LUZ | CC | ENERGIA_AREA_COMUM |
| 1642 | CONSUMO DE AGUA | CC | DESPESA_AGUA |
| 1643 | CONSUMO DE GAS | CC | DESPESA_GAS |
| 1667 | DESPESA C/PESSOAL-TERCEIRIZADO | CC | DESPESA_PESSOAL |
| 1723 | CAIXA LOCAL | CC | CAIXA_LOCAL |
| 19002 | COTAS DO MES SALAO DE FESTAS | SAL | SALAO_FESTAS |
| 2002 | COTAS DO MES BENFEITORIAS | BENF | BENFEITORIAS |
| 3002 | COTAS DO MES FUNDO DE RESERVA | FR | FUNDO_RESERVA |

Fundos (7): `CC` (prefixo `1`), `APL`, `BENF` (`2`), `FR` (`3`), `PA` (`10`), `PINT` (`15`), `SAL` (`19`).

Aliases (55): `extrato` 36, `balancete` 11, `planilha_resumo` 8, **`caixa_local` 0**. Todos `ativo=true`, `prioridade=100`.

### 4.3 Mapeamentos "globais" / que podem afetar outros condomínios

* Código `1002` aparece em **4 condomínios** (Niágara + A/B/C). Nos três sintéticos está `sugerida`, sem `rubrica_id`.
* `rubrica_aliases` é a única tabela de mapeamento **sem `condominio_id`**; o escopo é obtido por junção com `rubricas`. **Nunca** excluir aliases diretamente sem verificar a rubrica pai.
* Fundos `CC`/`APL` e rubricas `1`/`2` repetidos em vários condomínios.
* Por isso, a estratégia de teste isolado **não pode** apagar nem alterar mapeamentos globais — deve usar outro condomínio ou outro banco.

### 4.4 O que interfere na classificação do primeiro extrato

1. **Zero contas confirmadas.** No reconhecimento legado, código exato só devolve `CONFIRMADO` se `status='confirmada'`; com `sugerida` devolve `PROVÁVEL` (confiança 0,8). Logo, nada é classificado automaticamente como confirmado.
2. **Água/gás duplicados por descrição.** `1052` (receita → AGUA) × `1642` (despesa → DESPESA_AGUA); `1010` × `1643`. Os aliases usam contexto `receita:1052`, `despesa:1642` etc., todos com prioridade 100. O desempate depende só do contexto.
3. **Contexto inalcançável no extrato real.** O mecanismo reconhece apenas a regex `(receita|despesa):(\d+)` no histórico; os históricos reais de maio/2025 são do tipo `RC.UN.…` ou nome de concessionária. Sem o código exato, a camada 2 vê 2 aliases com contexto e devolve **AMBÍGUO**.
4. **15 dos 33 códigos do piloto não estão mapeados**: 1050, 1562, 1564, 1592, 1644, 1649, 1662, 1681, 1693, 1702, 1714, 1747, 1770, 1818, 3500. Caem na heurística de prefixo (`1` → CC), conflitando com diagnósticos estruturais anteriores (DEC-01/DEC-03).
5. **Código de 5 dígitos:** `15002` e `19002` começam com `1`; sem mapeamento explícito, caíriam em CC em vez de PINT/SAL.
6. **Divergência de fundo:** `1026` está em CC na conta, mas a rubrica `RENDIMENTO_APLICACAO` tem `fundo_padrao=APL`.
7. **Aliases duplicados semanticamente** (`COTAS RECEB P/ANTECIPACAO` × `COTAS RECEB.P/ANTECIPACAO`, `TRANSF. REGUL. ENTRE CONTAS` × `TRANSF.REGUL. ENTRE CONTAS` × `TRANSFERENCIAS`) e alias com encoding corrompido (`APLICA??O BANCO EXEMPLO`).
8. **Sem aliases `caixa_local`:** reposições (código 1723) dependem só do mapeamento por código.
9. **Nenhum override humano** (`lancamento_rubrica=0`, `contas_origem_identificacao=0`).

---

## 5. Estratégia segura para testar sem mapeamentos anteriores (Parte 3)

**Regra inviolável:** não apagar nem alterar mapeamentos existentes; não remover mapeamentos globais; nada de `DELETE`/`UPDATE` em `contas_origem`, `rubricas`, `rubrica_aliases`.

### Camada 0 — teste puro, sem banco (pode ser feito mediante autorização, sem risco)

Executar o núcleo puro da Edge Function (`node --test supabase/functions/processar-documento/testes/extrator.test.ts`) com uma fixture representativa de 2025-05, **sem passar referências** (`contas=[], fundos=[], rubricas=[], aliases=[]`). Medir, por linha: `codigo_conta`, `descricao_conta`, `historico`, valor e `tipo_movimento`, `classificacao`, `confianca`, e pendências geradas. É revertível por natureza (nenhum estado persistido) e responde honestamente "o extrator interpreta um extrato novo sem memória?".

### Camada 1 — cenário isolado no DEV (reversível, requer autorização)

Criar um **condomínio sintético de teste** (ex.: `TESTE CLASSIFICACAO INDEPENDENTE`) com:

* nenhuma `contas_origem`, nenhum alias e nenhuma rubrica;
* somente os fundos mínimos necessários para gravar staging;
* o mesmo XLS de 2025-05 enviado via **Enviar arquivos** (Edge Function).

Comparar as contagens de `reconhecido`/`inferido`/`ambiguo`/`desconhecido` e as confianças com a execução no Quinta mapeado. Reversibilidade: **encerramento lógico** (membros `ativo=false`, fontes `recusado`, sessões revogadas), sem excluir nada — o histórico append-only permanece. Nenhum mapeamento do Quinta ou global é tocado.

### Camada 2 — banco de testes separado (mais limpo, requer autorização)

Usar um projeto Supabase de testes local (`G:\Anperez_Testes`) com migrations aplicadas e **sem seed**: é um "estado zero" real, sem impacto em DEV/PROD. A vantagem é não deixar resíduo nenhum no DEV; a desvantagem é exigir aplicação de migrations e carregamento do XLS no ambiente de testes.

### Critérios de avaliação do teste independente

| Dimensão | O que medir | Situação atual |
|---|---|---|
| Código da conta | linha com código exato → rubrica/fundo corretos | depende de `contas_origem` |
| Descrição da conta | alias por fonte com descrição idêntica | 36 aliases no extrato |
| Histórico | contexto `receita:NNNN`/`despesa:NNNN` | **não casa** com histórico real |
| Fornecedor | nome de concessionária no histórico | **não é campo extraído** pelo extrator — lacuna a documentar |
| Crédito/débito | valor + `tipo_movimento` inferidos | OK (validado na B3.1.3) |
| Rubricas | rubrica sugerida + confiança | depende de alias/contexto |
| Fundos | fundo sugerido por prefixo/rubrica | risco `1/10/15/19` |
| Ambiguidades | contagem de `ambiguo`/`desconhecido` e pendências | mecanismo existe |
| Grau de confiança | confiança por item e agregada | presente no contrato (`confianca`) |

---

## 6. Experiência do usuário (Parte 4)

| Item | Modal "Importar lançamentos" (legado) | Painel "Enviar arquivos" (novo) |
|---|---|---|
| Confirmação de recebimento do arquivo | **Não** — falha na seleção; nada é enviado | Sim: nome, tamanho e status do arquivo |
| Indicação de processamento | **Não** — erro imediato e genérico | Parcial: status do envio aparece, mas o disparo do processamento falha por CORS e o usuário não entende por quê |
| Quantidade de lançamentos identificados | Não exposta | Sim: `extraídos`, `reconhecidos`, `inferidos`, `ambiguis`, `desconhecidos`, `pendências` |
| Quantidade de pendências | Não exposta | Sim (coluna `pendencias_criadas`) |
| Mensagem de erro compreensível | **Não** — diz "formato não aceito" para um XLS válido; não explica que o chamador passou o objeto errado | Sim, com aviso explícito de que processamento não aprova nem compila |
| Possibilidade de consultar resultado | Só após importação bem-sucedida (botão "Aprovar staging") | Sim: lista "Processamento dos documentos" com status e botão "Reprocessar" |
| Identificação da competência | Automática, lida do conteúdo do extrato | **Manual** — usa o valor default do seletor (2026-12), sem inferir do arquivo |

**Conclusão:** o usuário fica sem resposta útil no caminho legado. A correção de uma linha resolve o bloqueio, mas a mensagem de erro do validador continua genérica — vale melhorar o texto para dizer "não foi possível ler o nome do arquivo" quando `nome` estiver ausente (MELHORIA POSTERIOR). No caminho novo, o usuário vê o processamento, mas ainda **não vê lançamentos na aba Extrato** (lacuna já documentada em E6.7.3: falta promoção + aprovação).

---

## 7. Sequência recomendada para o piloto (após autorizações)

1. **Corrigir** `useImportacaoExtrato.js:48` (uma linha) e adicionar teste de regressão com `File` real; **e** acrescentar `x-application-name` ao CORS da Edge Function (`index.ts:38`) com redeploy no DEV, para que o painel novo consiga processar.
2. **Decidir a origem do XLS**: usar a cópia preservada `dados_trabalho/documentos/2025-05/extrato_2025-05.xls` (hash `06fe023f…`) como canônica; esclarecer a divergência do arquivo na pasta de origem antes de qualquer carga.
3. Abrir **Importar lançamentos** → selecionar o XLS → conferir RESUMO → confirmar (`fn_importar_extrato_web` → staging + importação).
4. Revisar as pendências de classificação; decidir os 15 códigos ausentes e os pares água/gás.
5. Aprovar staging (`fn_aprovar_staging`) → cria `public.lancamentos`.
6. Compilar a competência na aba **Conciliação** (`fn_compilar_competencia`).
7. Abrir a aba **Extrato** → selecionar 2025-05 → visualizar os lançamentos.
8. Para exercitar a Edge Function B3: usar **Enviar arquivos** (já registra e dispara processamento, **após a correção do CORS**), **selecionando explicitamente 2025-05 no seletor de competência** — ele defaulta para o mês corrente — e, em seguida, promover + aprovar via backend; UI para isso é a pendência B4.

---

## 8. Autorizações adicionais necessárias

| Ação | Classificação |
|---|---|
| Correção de uma linha no front + teste de regressão | **PENDENTE DE AUTORIZAÇÃO** (bloqueia o modal legado) |
| Correção do CORS da Edge Function + redeploy no DEV | **PENDENTE DE AUTORIZAÇÃO** (bloqueia o processamento pelo painel novo) |
| Importação real do XLS de 2025-05 no DEV | **PENDENTE DE AUTORIZAÇÃO** |
| Aprovação de staging e compilação com dado real | **PENDENTE DE AUTORIZAÇÃO** |
| Decisões humanas sobre 15 códigos ausentes e ambiguidades água/gás | **PENDENTE DE AUTORIZAÇÃO** |
| Cenário isolado (Camada 1) ou banco de testes (Camada 2) | **PENDENTE DE AUTORIZAÇÃO** — opcional para o primeiro extrato |
| Esclarecer/substituir o arquivo divergente em `~\Desktop\condominio` | **PENDENTE DE AUTORIZAÇÃO** — não foi tocado |
| Melhorar mensagem de erro do validador | **MELHORIA POSTERIOR** |
| Remover grant de `contas_origem` para `service_role` | **PENDENTE — não bloqueador** |

---

## 9. Classificação consolidada

| Item | Classificação |
|---|---|
| Causa 1 — falha no modal legado (chaves `nome`/`tamanho` × `File.name`/`File.size`) | **BLOQUEADOR — identificado** |
| Causa 2 — CORS da Edge Function (`x-application-name` ausente) | **BLOQUEADOR — identificado** |
| Competência 2025-05, bucket, RPCs, mapeamentos existentes | **LIBERADO** |
| Painel "Enviar arquivos" — seleção, hash e registro | **LIBERADO** |
| Painel "Enviar arquivos" — disparo do processamento | **BLOQUEADO pelo CORS** |
| Modal "Importar lançamentos" conectado às RPCs | **CONECTADO, MAS INALCANÇÁVEL** pelo bug |
| Inventário de mapeamentos (19 contas sugeridas, 31 rubricas, 7 fundos, 55 aliases, 0 manuais) | **LIBERADO** |
| Classificação automática "sem memória" | **BLOQUEADOR** se depender só de mapeamentos — exige cenário isolado |
| Aba Extrato exibindo lançamentos do Extrato 2025-05 | **BLOQUEADOR** (aprovação não executada) |
| Grant `contas_origem`/`service_role`, BTG/OCR, aliases duplicados | **MELHORIA POSTERIOR / PENDENTE — não bloqueador** |

---

## 10. Estado final

* Nenhuma escrita em tabelas de negócio, Storage, frontend, migrations, RPCs ou Edge Function.
* Nenhuma importação/promoção/aprovação/compilação. Não houve upload **intencional** de
  dado real; o registro ocorrido durante a reprodução está documentado no item 2 abaixo.
* **Efeitos colaterais da reprodução — registrar com transparência:**
  1. O login na interface com a conta de teste `auditor@condA.test` criou uma sessão de
     autenticação no DEV (comportamento padrão do Supabase Auth).
  2. Durante a reprodução no painel **Enviar arquivos**, foi criada a competência
     `34f4dce7-d666-4e7a-8e8f-161a4e2467b3` (**2026-12**, valor default do seletor) e a
     fonte `96ec65a0-c484-461e-8cc5-60acea1f8a84` (`extrato_2025-05.xls`, 78.848 bytes,
     SHA-256 `06fe023f…`, status `recebido`, 02/12/2026 14:05:00Z, `enviado_por` =
     conta de teste da reprodução). A origem exata do clique não pôde ser determinada — o
     navegador do OpenCode é compartilhado com o usuário. **Não houve processamento**
     (CORS), nem importação, staging, pendência ou lançamento novo. Nenhum arquivo
     original foi alterado. Nenhuma limpeza foi executada nesta etapa (a restrição
     proibia `DELETE`/`UPDATE`); recomenda-se encerramento lógico desses resíduos
     mediante autorização.
  3. Esse evento também revelou um risco de UX: o painel novo **não infere a competência a
     partir do arquivo** — ele enviou um XLS de 2025-05 sob a competência default
     2026-12. O modal legado, ao contrário, lê `competencia` do conteúdo do extrato.
* Arquivos originais preservados; hashes conferidos; divergência do XLS de origem documentada, sem alteração.
* Git HEAD `3e3b5fe3862e26ede01184bf4c83f1a8e54623c2`; sem commit ou push.
* PROD não acessado.

**PARE — aguardando autorização expressa para as duas correções mínimas e para o piloto com dados reais.**
