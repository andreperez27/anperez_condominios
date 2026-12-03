# E6.6.2 — Motor de processamento automático de documentos

**Data:** 29/11/2026  
**Ambiente:** Supabase DEV `hjaknwsxarykuvjftbte` (`anperez_testes`)  
**Classificação final: APROVADA COM RESSALVAS.**

---

## 1. Escopo executado

Implementado e colocado em funcionamento no DEV o motor interno de processamento de documentos. **Não** foi executada compilação financeira, conciliação, aprovação de staging nem promoção de lançamentos. Local e PROD não foram modificados; nenhum commit/push/deploy de código-fonte Git foi feito (apenas deploy da Edge Function ao DEV, autorizado).

---

## 2. Auditoria técnica prévia

- `fontes_importacao`: 4 registros para `2026-10` no condomínio canônico, todos `recebido`.
- Storage `documentos`: 4 objetos com hashes idênticos aos originais.
- `fn_importar_extrato_web` grava somente staging e não aprova; `fn_aprovar_staging` exige papel e ids — mantidos intactos.
- Front já fazia upload, dedup por hash e registro via `fn_registrar_envio_documento`, mas **não disparava processamento**.
- Não existiam Edge Functions no repositório.
- `service_role` não tinha SELECT em tabelas de detalhe — foi necessário conceder grants mínimos (migration aditiva).
- Bibliotecas disponíveis: `xlsx` (browser), `pdfjs-dist` 4.10.38 (browser); `pdfplumber` no Python apenas para auditoria, não usado no fluxo do app.

---

## 3. Arquivos e componentes implementados

### Migration aplicada no DEV

| Migration | Finalidade |
|---|---|
| `supabase/migrations/20261129000100_processamento_documentos.sql` | Tabelas `processamento_documentos` e `processamento_itens`, RLS + FORCE RLS, revoke triplo, view `v_processamento_documentos` com filtro de tenant |
| `supabase/migrations/20261129000200_processamento_grants.sql` | Grants mínimos de `service_role` nas tabelas lidas/escritas pelo motor |

Ambas foram aplicadas via `supabase db push --linked`, com Project Ref confirmado. Nenhuma coluna, policy ou dado financeiro existente foi alterado.

### Edge Function

`supabase/functions/processar-documento/index.ts` — deployada no DEV (`processar-documento`, versão 10). Bibliotecas: `npm:@supabase/supabase-js@2.49.4`, `npm:xlsx@0.18.5`, `npm:pdfjs-dist@4.10.38/legacy`.

Fluxo da função: valida JWT (gateway + claims), confirma papel `auditor` no condomínio da fonte para chamadas do navegador (backend usa identidade `service_role`), valida extensão/tamanho/hash, baixa o objeto do Storage, verifica processamento equivalente por `(fonte_id, parser_versao, tipo_processamento)`, executa parser de XLS/XLSX/CSV/PDF, grava itens em `processamento_itens`, cria pendências reais em `pendencias` e atualiza status. Reprocessamento preserva `resultado_anterior`.

**Não** chama `fn_aprovar_staging`, `fn_importar_extrato_web`, `fn_compilar_competencia` nem `fn_reconciliar_competencia`.

### Frontend

- `front/src/lib/processamento.js` — `iniciarProcessamento` e `listarProcessamento` via `supabase.functions.invoke` e `v_processamento_documentos`.
- `front/src/hooks/useProcessamento.js` — acompanhamento com renovação automática enquanto há processo em andamento e ação explícita de reprocessamento.
- `front/src/components/envio/PainelEnvioDocumentos.jsx` — dispara o processamento após o registro do envio e exibe lista com arquivo, tipo, competência, estado, contagens, erros, versão do parser e botão "Reprocessar".
- `front/src/styles/envio.css` — estilos da lista.
- `front/tests/processamento.test.js` — 4 testes do cliente.

Nenhuma credencial administrativa foi adicionada ao front.

---

## 4. Resultado individual dos quatro documentos

Todos os IDs abaixo são de registros de processamento (metadados), não de lançamentos.

| Documento | ID do processamento | Estado | Registros extraídos | Reconhecidos | Inferidos | Desconhecidos | Pendências |
|---|---|---|---|---|---|---|---|
| `extrato_2026-10.xls` | `5374d225-5cc9-498c-9040-9b7879cd18c4` | `processado_com_pendencias` | 783 | 544 | 0 | 239 | 38 |
| `balancete_2026-10.pdf` | `c0f429ea-c54b-4291-8056-2a5bc94935a0` | `processado` | 73 | 0 | 73 | 0 | 0 |
| `despesas_locais_2026-10.pdf` | `879637a0-a6b2-49cb-bdb0-4ad2c7d4d623` | `processado` | 114 | 0 | 114 | 0 | 0 |
| `Extrato BTG ... Outubro 2026.pdf` | `9dfe3881-feac-4dc9-a1ee-d2f645d72d47` | `processado` | 90 | 0 | 90 | 0 | 0 |

Observações:
- XLS: cabeçalho identificado na linha 3; 783 linhas de dados; 38 códigos distintos sem mapeamento viraram pendências de classificação.
- Balancete: 3 páginas, 87 linhas de texto, 73 linhas com valores extraídas como **inferidas**.
- Despesas locais: 8 páginas, 366 linhas de texto, 114 linhas inferidas.
- BTG: 10 páginas, 190 linhas de texto, 90 linhas inferidas.
- Nenhum valor financeiro real está registrado neste relatório.

---

## 5. Testes executados

| Teste | Resultado |
|---|---|
| Front (`npm test`) | **29 arquivos aprovados**, incluindo 4 novos testes de processamento |
| `check:segredos` | aprovado |
| Project Ref confirmado antes de cada operação remota | aprovado |
| Quatro documentos processados sem novo upload | aprovado |
| Idempotência (segunda chamada sem `forcar`) | aprovado — retorno `ja_processado`, mesmo ID, nenhuma duplicação |
| Reprocessamento com `forcar` | aprovado — mesmo ID, `resultado_anterior` preservado, tentativas incrementadas |
| Chamada sem JWT válido | aprovado — HTTP 401 |
| Fonte inexistente | aprovado — HTTP 404/401 conforme credencial |
| Isolamento com login do usuário | aprovado — `v_processamento_documentos` retornou 4 registros, todos de `11111111-...`; `v_meus_condominios` retornou somente `Residencial Quinta da Niágara` |
| Preservação de A/B/C | aprovado — presentes e inalterados |
| Ausência de compilação/conciliação | aprovado — `lancamentos`, `serie_historica_resumo`, `staging_lancamentos`, `balancete_composicao`, `caixa_local_competencia`, `aplicacao_financeira_competencia` e `transferencias_internas` permanecem com **0** linhas |
| Documentos originais | preservados no Storage e em disco |

Testes **não executados** (registrados como pendentes, não aprovados): PDF digitalizado com OCR, PDF protegido/senha, arquivo inválido enviado pela interface e csv com formatos alternativos.

---

## 6. Ausência de aprovação e de financeiro

Nenhuma chamada a `fn_aprovar_staging`, `fn_importar_extrato_web`, `fn_compilar_competencia` ou `fn_reconciliar_competencia` foi feita nesta etapa. Os registros em `processamento_itens` são extração estruturada, com classificação `reconhecido`/`inferido`/`desconhecido`, e **não** são lançamentos. As pendências criadas são de classificação/processamento, não aprovações.

---

## 7. Ressalvas e pendências

1. OCR não está disponível na Edge Function; documentos digitalizados são marcados como limitação/pendência, sem serviço externo obrigatório.
2. A extração de PDFs é textual/heurística; linhas com valores são classificadas como **inferidas**, nunca como fatos confirmados.
3. A versão deployada da função é a anterior à última ajuste cosmético de contagem de pendências (tentativas de deploy retornaram 500); o contador foi corrigido por atualização pontual de metadado no DEV via SQL, com Ref confirmado. A lógica de processamento e idempotência é a validada nos testes.
4. `processamento_itens` não cria vínculo direto com `documentos`/`lancamentos` nesta fase — isso pertence à compilação (próxima etapa).
5. Integração da tela foi testada por suite unitária; o clique real de reprocessamento na UI não foi exercitado em navegador nesta etapa.

---

## 8. Ambientes e Git

- **DEV:** migrations e função deployadas; 4 processamentos; 1060 itens extraídos; 38 pendências de classificação; A/B/C intactos.
- **Local:** inalterado.
- **PROD:** somente leitura em etapas anteriores; nenhuma operação nesta etapa.
- **Git:** branch `main`, HEAD `3e3b5fe`, sem commit, push, merge, rebase, deploy de código ou sincronização; alterações preexistentes preservadas.

**Classificação final: APROVADA COM RESSALVAS** — motor funcional e documentos processados no DEV, sem compilação, conciliação ou aprovação financeira.
