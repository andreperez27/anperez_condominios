# Relatório E6.7.7 — Fluxo promoção → aprovação → interface

**Data:** 02/12/2026
**Projeto:** ANPEREZ Condomínios — DEV `hjaknwsxarykuvjftbte`
**Classificação:** **PRONTA COM RESSALVAS** para o primeiro teste real, mediante autorização expressa.

---

## 1. Modo e escopo

Implementação **somente no front**, com testes **somente com dados sintéticos e mocks**.
Não houve acesso ao PROD, não houve escrita no banco DEV, não houve upload, importação,
promoção, aprovação, rejeição ou compilação com dado real. Nenhuma migration, tabela,
view, RPC ou Edge Function foi criada ou alterada. Nenhum sistema de mapeamento,
fonte, competência ou processamento anterior foi excluído ou limpo. Sem commit, push,
merge ou deploy.

Foram reutilizadas **apenas RPCs existentes**:

| RPC | Uso na interface |
|---|---|
| `fn_registrar_importacao_processamento` | garante a importação `(fonte, competência)` antes da promoção (idempotente) |
| `fn_promover_processamento_staging` | copia itens elegíveis para `staging_lancamentos` |
| `fn_aprovar_staging` | transforma staging elegível em `lancamentos` |
| `fn_rejeitar_staging` | rejeição explícita com motivo, registrada em `auditoria_log` |

Nenhuma RPC nova foi criada: a necessidade de decisão por item é atendida pelos
parâmetros `p_decisoes` das RPCs já existentes.

---

## 2. O que foi implementado

### 2.1 Visão geral dos documentos processados

`front/src/components/envio/PainelEnvioDocumentos.jsx` — seção **Processamento dos
documentos**, alimentada por `v_processamento_documentos` via `useProcessamento`
(filtro explícito por `condominio_id`). Cada linha mostra tipo, status, versão do
parser, tentativa e erro quando houver.

### 2.2 Contagens

A linha de cada processamento passou a exibir:

- `extraídos`
- **identificados** = reconhecidos + inferidos (soma apresentada sem conflitar com as parcelas)
- `reconhecidos`, `inferidos`, `ambiguos`, `desconhecidos`
- `pendências`

### 2.3 Ação de promover

Botão **Promover para staging** chama `promoverProcessamento()`, que:

1. registra a importação de forma idempotente;
2. chama `fn_promover_processamento_staging`;
3. só marca sucesso para `status in ('sucesso','sucesso_com_pendencias')`;
4. trata `sem_itens_promoviveis` como **sem efeito**, não como falha de comunicação;
5. não inventa sucesso em `nao_autorizado`, `processamento_invalido` ou `erro`.

### 2.4 Ação de aprovar

Botão **Aprovar staging** chama `fn_aprovar_staging` somente com os `staging_ids`
devolvidos pela própria promoção. O retorno em forma de tabela é normalizado e
apresentado com: criados, atualizados, duplicatas, transferências e pendências.

### 2.5 Itens que exigem decisão humana

A tela mostra o aviso com a quantidade de `ambiguos + desconhecidos` e afirma
explicitamente que **não são aprovados automaticamente**. Além disso, a lista de
`staging_ids` devolvida pela promoção é exibida como itens numerados com caixa de
seleção. Marcar um item envia `p_decisoes = { '<staging_id>': 'aprovar' }` na
aprovação — decisão humana explícita, inclusive para itens `inferido`. Itens não
marcados seguem a regra da RPC (inferidos permanecem pendentes).

### 2.6 Rejeição

Campo de motivo + botão **Rejeitar selecionados** chamam `fn_rejeitar_staging`
apenas para os itens marcados. A RPC grava a quantidade e o motivo em
`auditoria_log`. O botão fica desabilitado sem seleção e a tela exige motivo não vazio.

### 2.7 Indicadores de sucesso e falha

- `role="status"` para promoção, aprovação e rejeição.
- `role="alert"` para erros e para os `erros`/`erros_item` devolvidos pela RPC.
- `avisos`, `fingerprint` e `execucao_id` exibidos como rastro.
- Contagem de itens que permaneceram pendentes (`pendentes_ids`/`pendencias_ids`).
- Texto explícito de que a aprovação **não** compila saldos.

### 2.8 Atualização automática da interface

- `front/src/lib/atualizacaoFluxo.js` — evento local `anperez:fluxo-importacao-atualizado`.
- `usePromocaoAprovacao` dispara o evento após aprovação/rejeição bem-sucedidas e
  chama `recarregarProcessamento` após promoção, aprovação e rejeição.
- `usePainel` e `useIndicadoresAnaliticos` assinam o evento e recarregam as telas
  abertas. Nenhum valor é recalculado no navegador.

---

## 3. Regras de segurança observadas

| Regra | Como foi atendida |
|---|---|
| Não aprovar item ambíguo automaticamente | `ambiguo`/`desconhecido` viram pendência na RPC; a UI apenas informa a quantidade |
| Preservar classificações originais | Nenhuma classificação é reescrita no front; `p_decisoes` só transporta a escolha humana |
| Não duplicar lançamentos | Idempotência da chave natural na RPC; `ja_existentes`/`religados` exibidos; botões desabilitados durante a operação |
| Isolamento multitenant | Listagem filtrada por `condominio_id`; nenhuma chamada envia `p_condominio_id` — o banco deriva o tenant |
| Registrar decisões humanas | Decisões enviadas nas RPCs; registro em `processamento_decisoes` e `auditoria_log` pelo banco |
| Identificar aprovados / recusados / pendentes | Contagens e rastros devolvidos pelas RPCs + lista de itens pendentes na tela |

Separação de papéis (ADENDO D1): a promoção é permitida a auditor e síndico na RPC e
o código da UI já distingue `podePromover` de `podeAprovar`; aprovação e rejeição são
exclusivas do auditor. Ver ressalva R1 sobre o ponto de entrada do modal.

---

## 4. Competência do documento

`competenciaDoArquivo()` lê o bloco `PERIODO` do extrato (XLS/XLSX) e, nos demais
formatos, procura `AAAA-MM` no nome do arquivo. Antes de qualquer hash/upload, a
competência lida é comparada com o seletor; divergência bloqueia o envio com
mensagem explícita (ex.: *"a competência selecionada é 2026-12, mas o arquivo declara
2025-05"*). A competência do uuid nunca é inferida de texto.

**Evidência:** teste `bloqueia arquivo com competência diferente da selecionada antes
do envio` — o campo não entra em "calculando assinatura" e nenhuma RPC é chamada.

---

## 5. Dashboard — sequência e indicadores

Sequência necessária, já refletida nos textos da interface:

1. Enviar arquivos → 2. processar (Edge Function) → **3. Promover** → **4. Aprovar** →
5. compilar a competência (aba Conciliação) → 6. reconciliar → 7. Extrato → 8. Dashboard.

A aprovação cria `lancamentos`; a compilação e a reconciliação é que fecham saldos e
séries. Por isso a tela diz explicitamente que os indicadores só são definitivos após
compilação e reconciliação, e o Dashboard já exibe `importado (não conciliado)` /
`provisório` quando faltam essas etapas. Nenhum indicador incompleto é rotulado como
resultado final.

---

## 6. Testes e evidências

Executados em `G:\Anperez_Condominios\front`:

| Comando | Resultado |
|---|---|
| `npm test` | **393/393** em 33 arquivos (antes: 379; +14 novos casos E6.7.7) |
| `npm run lint` | 0 erros; 1 aviso pré-existente em `SessaoContexto.jsx:279` |
| `npm run check:ambiente` | OK — base, basename, rotas e ausência de segredos |
| `npm run build` | OK — 130 módulos, `dist/` gerado, `404.html` gerado |

Casos novos em `front/tests/promocao_aprovacao_ui.test.jsx`:

- promoção com registro prévio de importação;
- `sem_itens_promoviveis` sem falso sucesso;
- decisões humanas encaminhadas na promoção e na aprovação;
- rejeição com motivo e recusa sem seleção;
- avisos, erros, rastro e itens pendentes exibidos;
- nenhum `p_condominio_id` enviado nas RPCs (isolamento);
- `ja_existentes`/`religados` sem duplicação aparente;
- contagens, aviso de decisão, clique em Promover/Aprovar, atualização da interface;
- marcação explícita de item de staging altera `p_decisoes`;
- rejeição pela interface com botão desabilitado até seleção;
- bloqueio de competência divergente.

Evidências regionais já existentes e não alteradas: `front/tests/processamento.test.js`
(filtro por condomínio/competência), `front/tests/importacao_extrato.test.jsx`
(aplicação explícita no fluxo legado), `front/tests/compilacao_tratamento.test.jsx`
(tratamento do resultado da compilação). A idempotência e o contrato das RPCs são
cobertos pela bateria Python `scripts/importador/tests/test_b2_promocao_staging.py`
(49/49 com `test_b3_extrator_compilacao.py`, registrada em 01/12) — não reexecutada
nesta etapa porque nenhuma RPC foi alterada.

---

## 7. Ressalvas

**R1 — Ponto de entrada do síndico.** Embora a RPC de promoção aceite auditor e
síndico e o código já separe `podePromover` de `podeAprovar`, o único ponto de entrada
da seção de processamento é o modal **Enviar arquivos**, reservado ao auditor em
`front/src/lib/rotas.js`. Para expor a promoção ao síndico seria necessário acrescentar
uma ação de menu (mudança de navegação), não autorizada nesta etapa. Na prática, hoje
somente o auditor alcança a tela — o que é seguro, mas mais restrito que o contrato D1.

**R2 — Itens individuais antes da promoção.** O front não lê `processamento_itens`
(tabela de detalhe com grant restrito). A identificação por item só fica disponível
depois da promoção, por meio dos `staging_ids` devolvidos pela RPC. Não foi criada
view/RPC nova para expor o detalhe — isso exigiria autorização específica.

**R3 — Validação em navegador com dado real não executada.** A conferência foi feita
com testes automatizados e mocks sintéticos. Não houve login, upload, promoção nem
aprovação com documento real nesta etapa, conforme a restrição.

**R4 — `sem_itens_promoviveis` e reprocessamento.** A RPC devolve
`pode_reprocessar` quando não há itens elegíveis; a UI mostra a mensagem de "sem
efeito", mas não transforma isso em sugestão automática de reprocessamento.

---

## 8. Conclusão

A interface está **pronta para o primeiro teste real com ressalvas**: as quatro
operações do fluxo (promover, aprovar explicitamente, rejeitar com motivo e
acompanhar pendências) estão disponíveis, com isolamento, rastro e atualização
automática. O marco zero depende de autorização expressa para executar, no DEV e com
documento real, a sequência Enviar → processar → promover → aprovar → compilar →
reconciliar → conferir Extrato/Dashboard.

**PARE — aguardando autorização expressa. Não iniciar importação/aprovação com dado
real, não iniciar B4 adicional, não fazer commit ou push.**
