# E6.7.3 — Diagnóstico de prontidão para o primeiro extrato real (Quinta da Niágara)

**Data:** 02/12/2026
**Etapa:** E6.7.3 — diagnóstico de prontidão para importar, processar, armazenar e **visualizar** o primeiro extrato bancário real no aplicativo.
**Ambiente examinado:** DEV `hjaknwsxarykuvjftbte`; arquivos de origem em modo somente leitura.
**PROD `aejuoiwxzzsxmhhizwau`:** não acessado.
**Modo:** exclusivamente diagnóstico — nenhum `INSERT`/`UPDATE`/`DELETE`, nenhum upload de arquivo real, nenhuma promoção/aprovação real, nenhuma migration, alteração de RPC/Edge Function/frontend, commit, push ou merge.
**Classificação: SIM — o DEV está seguro para receber o primeiro extrato real. Há, porém, UMA lacuna funcional entre o processamento e a visualização (item 3).**

> Este relatório não contém valores monetários reais. Conforme `AGENTS.md`, valores são
> mascarados ou citados apenas por referência a documentos locais. Hashes e nomes de
> arquivo são identificadores, não valores financeiros.

---

## 1. Resposta objetiva (critério de conclusão)

**O DEV já está seguro para receber o primeiro extrato real do Quinta da Niágara? SIM.**

Evidências de segurança e infraestrutura estão no item 7. O condomínio, os usuários, o
bucket, as RPCs, a Edge Function e as views estão presentes e funcionando; os arquivos
originais estão íntegros e não foram alterados; PROD não foi tocado.

**Mas "receber/processar" não basta para "visualizar".** O pipeline da Edge Function
(`processar-documento`) termina em `processamento_itens`/`staging_lancamentos` e **não cria
`public.lancamentos`**. A aba Extrato lê views derivadas de `lancamentos`. Portanto,
**sem uma etapa de promoção + aprovação humana, nenhum lançamento aparece na tela** — não
é falha de leitura, é ausência de dados na tabela de destino. O backend dessa aprovação
já existe; o que falta é acioná-la a partir do fluxo novo (item 3).

---

## 2. O que já funciona — LIBERADO

### 2.1 Dados reais (origem intocada)

* Origem oficial: `C:\Users\andre\Desktop\condominio\app condominial\data\renamed\`.
* **18 competências** (2025-05 a 2026-10) possuem conjunto completo: extrato XLS,
  balancete PDF e caixa local PDF. Nenhum arquivo faltando, nenhuma assinatura corrompida.
* **2025-05** (piloto documentado E5.1 → E5.2F):

| Arquivo | Bytes | SHA-256 (prefixo) | Situação |
|---|---:|---|---|
| `extrato_condominio_2025-05.xls` | 78.848 | `06fe023f32da…` | idêntico ao hash registrado na documentação |
| `balancete_2025-05.pdf` | 21.237 | `ed4e765918db…` | idêntico |
| `despesas_locais_2025-05.pdf` | 1.563.579 | `29c01dcc8162…` | idêntico |
| `planilha_resumo.xlsx` | 31.033 | `eb4dce537b80…` | idêntico |

  As cópias de trabalho em `G:\Anperez_Condominios\dados_trabalho\documentos\2025-05\`
  têm SHA-256 idêntico às origens. Assinaturas válidas: XLS = OLE2/BIFF, PDFs = `%PDF-1.4`.
* O extrato de 2025-05 foi integralmente validado: 584 linhas → 575 lançamentos, 2
  cabeçalhos e 4 linhas de total/saldo ignorados, 0 linhas não interpretadas; RESUMO
  fecha; 0 duplicatas; rastreabilidade por hash + linha + texto + ocorrência.
* **2026-10 já está no DEV**: 4 fontes com status `recebido`, 4 objetos no Storage,
  4 processamentos concluídos (extrato 783 itens — 544 `reconhecido` + 239 `desconhecido`;
  balancete 73; despesas locais 114; BTG 90) e 38 pendências de classificação.
  Hashes dos prefixos batem com `docs/RELATORIO_E6_6_1_PREPARACAO_IMPORTACAO_OUTUBRO_2026.md`.
  **0 importações, 0 staging, 0 lançamentos, 0 compilações** — interrupção por
  design da E6.6.2, não por erro (`docs/RELATORIO_E6_6_3_DIAGNOSTICO_INTEGRACAO_OUTUBRO_2026.md`).

### 2.2 Preparação do DEV

| Verificação | Evidência | Classificação |
|---|---|---|
| Condomínio | `11111111-1111-1111-1111-111111111111` — Residencial Quinta da Niágara, CNPJ `11.222.333/0001-44` | LIBERADO |
| Usuários | 4 membros ativos: `auditor` (Andre Perez), `auditor`, `leitor` e `sindico` (contas de teste) | LIBERADO |
| Competência | Apenas `2026-10` (`df53062d-…`); **não existe 2025-05** | VER item 4 |
| Storage | bucket `documentos`, `public=false`, limite 20 MB, MIMEs aceitos incluem `application/vnd.ms-excel`, `application/vnd.openxmlformats-officedocument.spreadsheetml.sheet`, PDF e CSV | LIBERADO |
| Policies | leitura somente para auditor do próprio condomínio (`storage.foldername(name)[1]`); escrita por política própria | LIBERADO |
| Catálogo de documentos | extrato aceita `xls`/`xlsx` (layouts `extrato_v1/v2/v3` e `extrato_xlsx_v1`); balancete e caixa aceitam `pdf`; aplicação aceita `pdf/xls/xlsx/csv` | LIBERADO |
| RPCs presentes | `fn_registrar_envio_documento`, `fn_referencias_processamento`, `fn_registrar_importacao_processamento`, `fn_promover_processamento_staging`, `fn_aprovar_staging`, `fn_rejeitar_staging`, `fn_compilar_competencia`, `fn_usuario_atual`, `fn_e_membro` — todas `SECURITY DEFINER`, owner `app_owner` | LIBERADO |
| Edge Function | `processar-documento` **versão 13**, `ACTIVE`; lê XLS/XLSX via `npm:xlsx@0.18.5`, PDF e CSV; valida extensão contra o catálogo | LIBERADO |
| Referências reais | 19 contas de origem ativas, 72 unidades cadastradas no Quinta | LIBERADO |
| Dados de apoio | 38 pendências `classificacao`; 544 itens reconhecidos do extrato real com `fundo_sugerido_id`, código, valor e data preenchidos | LIBERADO |

### 2.3 Fluxo de importação, etapa por etapa

| # | Etapa | Estado | Comentário |
|---|---|---|---|
| 1 | Recebimento | OK | `fn_registrar_envio_documento` valida tipo, extensão, hash e cria a competência se não existir |
| 2 | Upload | OK | bucket privado, política por condomínio; integridade conferida por GET/hash |
| 3 | Identificação da competência | OK | ano/mês extraídos do extrato; no DEV, ausência de 2025-05 é tratada pela RPC (cria) — ver ressalva da UI legada no item 4 |
| 4 | Extração das movimentações | OK | 783 itens do extrato real já extraídos; 575 lançamentos validados no piloto 2025-05 |
| 5 | Créditos e débitos | OK | RESUMO conferido; `tipo_movimento` e `valor` gravados nos itens |
| 6 | Contas e rubricas | OK | 544 reconhecidos via `fn_referencias_processamento` (B3.1.3) |
| 7 | Classificação automática | OK | `reconhecido`/`inferido`/`desconhecido`/`ambiguo`, com rastreabilidade |
| 8 | Ambiguidades → pendências | OK | 239 desconhecidos preservados + 38 pendências de classificação |
| 9 | Promoção | OK no backend | `fn_promover_processamento_staging` grava staging `novo`; **não é acionada pela UI do pipeline novo** |
| 10 | Persistência | **INTERROMPIDA** | `public.lancamentos` continua com 0 linhas até a aprovação |
| 11 | Disponibilização na interface | **INTERROMPIDA** | views leem `lancamentos`, não staging |

---

## 3. O que ainda não funciona — BLOQUEADOR

### 3.1 A lacuna real: o pipeline da Edge Function não chega à tela Extrato

Rastreamento confirmado por código:

* `front/src/features/extrato/ExtratoTela.jsx:52` — único provedor de dados é `usePainel`.
* `front/src/hooks/usePainel.js:106-110,169-173` — lê `v_resultado_liquido` e
  `v_lancamentos_com_documentos`.
* `supabase/migrations/20261126000200_v_lancamentos_classificacao_pendente.sql:65` —
  `v_lancamentos_com_documentos` faz `from public.lancamentos l`.
* `supabase/migrations/20261130000300_views_indicadores.sql:25-29` — `v_resultado_liquido`
  faz `FROM lancamentos l ... WHERE l.status = 'ativo'`.
* `supabase/migrations/20261130000800_fn_compilar_competencia.sql:205-210,255-259` —
  a compilação de lançamentos exige staging `aprovado`; registrar pendência
  `lancamento_sem_aprovacao_de_staging` quando não há.
* `supabase/functions/processar-documento/index.ts:9-11` — a Edge Function declara que
  **não** cria lançamentos, não compila e não aprova staging.
* `supabase/migrations/20261201000100_b2_3_correcoes_promocao.sql:879-899` — a promoção
  grava `status='novo'`, `aprovado_em=null`.
* `front/src/components/envio/PainelEnvioDocumentos.jsx:551-553` — aviso explícito na
  tela: "Isto NÃO aprova lançamentos e NÃO compila saldos."
* `fn_promover_processamento_staging` **não aparece em nenhum arquivo de `front/src`**.
  `fn_aprovar_staging` aparece apenas em `useImportacaoExtrato.js:224`, no fluxo legado.

**Consequência:** após processar um extrato pela Edge Function, o usuário vê apenas o
*status do processamento* no painel de envio. A aba Extrato continua mostrando
"lançamentos ainda não importados". **Não é necessário criar tabela, view ou RPC nova** —
basta executar a promoção e a aprovação já existentes.

### 3.2 Aprovação exige decisão humana para parte dos itens

`fn_aprovar_staging` (`20261129000700_aprovacao_staging_segura.sql:98-137`) só insere em
`lancamentos` quando o item tem `fundo_sugerido_id`, `valor`, `tipo_movimento`,
`data_lancamento` e `codigo_conta`; itens `inferido` exigem `p_decisoes[item]='aprovar'`.

Diagnóstico dos 4 processamentos reais já no DEV:

| Processamento | Total | Com fundo/código/valor/data | Aprováveis sem decisão |
|---|---:|---:|---:|
| Extrato | 783 | 544 (`reconhecido`) | **544** |
| Extrato — `desconhecido` | 239 | 0 fundo | 0 — exigem mapeamento/decisão |
| Balancete | 73 | 0 | 0 — `inferido`, sem valor/código |
| Despesas locais | 114 | 0 | 0 — `inferido` |
| Extrato BTG | 90 | 0 | 0 — `inferido` |

Portanto, **é possível mostrar lançamentos reais já agora** (os 544 reconhecidos),
desde que se autorize promover + aprovar esse subconjunto. Os demais devem permanecer
como pendências — aprovar sem decisão violaria a regra de não converter `inferido` em
confirmado (`docs/RELATORIO_E6_6_3_...`, §4).

### 3.3 Pré-requisito específico do piloto 2025-05 na UI legada

`front/src/features/importacao/useImportacaoExtrato.js:138-142` aborta a importação se a
competência (ano/mês do extrato) não estiver na lista carregada no front:

```
competência não encontrada para este mês — a importação foi bloqueada
```

O DEV só tem `2026-10`. Assim, para usar o fluxo legado com 2025-05 é preciso **criar a
competência 2025-05 no DEV antes** (operação de escrita, fora do escopo deste diagnóstico).
O fluxo da Edge Function não tem essa restrição: `fn_registrar_envio_documento` cria a
competência automaticamente (`2026... fn_registrar_envio_documento`, trecho "a competência
(cria se não existir)").

---

## 4. O que NÃO é bloqueador e pode ficar para depois — MELHORIA POSTERIOR / PENDENTE

| Item | Classificação | Justificativa |
|---|---|---|
| Grant de SELECT em `contas_origem` para `service_role` | **NÃO BLOQUEADOR** | A Edge Function não lê a tabela diretamente; `fn_referencias_processamento` (owner `app_owner`, `SECURITY DEFINER`) devolve as contas. O grant é pré-existente da Fase 0 e redundante. Removê-lo impacta a lista de grants versionada e exige autorização específica — `PENDENTE DE AUTORIZAÇÃO`, sem efeito no primeiro extrato. |
| UI de promoção/aprovação do pipeline da Edge Function | **MELHORIA POSTERIOR (B4)** — mas **BLOQUEADOR para tornar o fluxo repetível pela interface** | Para o *primeiro* extrato basta chamar as RPCs por backend; para o uso cotidiano, um botão no painel de processamento que chame `fn_promover_processamento_staging` e `fn_aprovar_staging` resolve. Nenhuma nova RPC/tabela/view. |
| BTG/OCR de setembro/2026 | MELHORIA POSTERIOR | PDF vetorizado exige OCR externo, fora do escopo; 2025-05 não tem BTG. |
| Duplicidade de 2026-04 (`Balancetes\Abril_26\`) | MELHORIA POSTERIOR | Conjunto alternativo com nomes/MD5 diferentes; documentado em `INVENTARIO_DADOS.md`/`QUALIDADE_DADOS.md`. |
| Fórmulas sem cache da planilha-resumo 2025-05 | MELHORIA POSTERIOR | Saldos anterior/final não lidos; nenhum valor inventado. |
| 37 decisões E5.2D + 11 decisões E5.2F (`DEC-01`…`DEC-11`) | PENDENTE DE AUTORIZAÇÃO | Não impedem o primeiro teste: é possível aprovar apenas o subconjunto reconhecido. |
| `supabase test db` completo | MELHORIA POSTERIOR | Não executado nesta etapa, conforme restrição de diagnóstico. |

---

## 5. Competência recomendada para o piloto

**Recomendada: `2025-05`.**

Critérios:

1. É o piloto já documentado ponta a ponta (E5.1 → E5.2F + preparação de dados reais), com
   hashes reconferidos neste diagnóstico (4/4 idênticos).
2. Conjunto completo: extrato XLS, balancete PDF, caixa local PDF e planilha-resumo.
3. Conciliação fecha em todas as frentes; caixa local tem apenas 3 reposições e saldo zero;
   saldo do balancete confere com o do extrato.
4. Layout `extrato_v3`, o mais estruturado; 0 linhas não interpretadas; 0 duplicatas.
5. Sem BTG — evita a dependência de OCR.
6. Gate de segurança explícito: o pacote E5.2F tem **0 elegíveis** para carga sem decisão
   humana, o que preserva `lancamentos`/`staging` e obriga revisão consciente.

**Alternativa mais curta, porém condicionada: `2026-10`** — já está carregada e extraída
no DEV (544 itens reconhecidos aptos à aprovação), sem necessidade de upload. Por outro
lado, não tem conciliação produzida, depende do BTG e,o usuário declarou que outubro/2026
real ainda não foi processado — portanto **exige autorização expressa específica**.

---

## 6. Riscos de importar dados reais

| Risco | Avaliação | Mitigação existente |
|---|---|---|
| Alteração dos arquivos originais | Nula nesta etapa | Pasta tratada como somente leitura; hashes reconferidos antes e depois do diagnóstico |
| Vazamento de valores reais em documentos versionados | Real se não houver cuidado | `AGENTS.md` exige mascaramento; este relatório não cita valores monetários |
| Dado real em serviço hospedado (DEV Supabase) | Atenção | O DEV já contém 4 documentos reais de 2026-10 desde a E6.6.x; qualquer novo upload de dado real deve ser **autorizado expressamente** |
| Duplicação de lançamentos | Baixa | `chave_natural` + `numero_ocorrencia`; `on conflict (condominio_id, chave_natural)`; `fn_registrar_envio_documento` devolve `duplicata` para hash repetido; reprocessamento da EF gera as mesmas chaves (validado na B3.1.3) |
| Reprocessamento | Seguro | EF idempotente (`ja_processado`/`reprocessado`, `tentativa`), staging único por `processamento_item_id`, compilação idempotente por fingerprint |
| Preservação do dado original | Garantida | `processamento_itens`, decisões e execuções são append-only por trigger; views com `security_barrier=true`; RLS + FORCE |
| Falha parcial | Controlada | RPCs transacionais; EF registra `status='falha'` com zero itens e mantém o processamento anterior; 38 pendências preservadas |
| Integridade monetária | Conferida | `numeric(14,2)`; RESUMO do extrato validado (débitos, créditos, saldo inicial/final); 2025-05 fecha; `v_resultado_bruto` suprime célula pequena |
| Aprovação indevida de `inferido` | Real se aprovado em bloco | `fn_aprovar_staging` exige `p_decisoes[item]='aprovar'` para `inferido`; regra D2 mantém `ambiguo` como `desconhecido` |
| Isolamento DEV × PROD | Confirmado | Nenhuma conexão ou chamada ao PROD nesta etapa; PROD permanece intacto |
| LGPD (unidade ↔ situação financeira) | Atenção | 72 unidades; `v_resultado_bruto` aplica limiar mínimo de agregação; não expor detalhes por unidade sem papel |

---

## 7. Evidências de segurança (resumo)

| Controle | Evidência observada |
|---|---|
| Original intocado | 4 SHA-256 de 2025-05 idênticos aos documentados; assinaturas válidas; nenhum arquivo modificado |
| Isolamento | Apenas `hjaknwsxarykuvjftbte` acessado; PROD `aejuoiwxzzsxmhhizwau` nunca contactado |
| Autenticação/autorização | 4 membros ativos com papéis; RPCs validam `fn_e_membro` por condomínio; bucket com policy de auditor |
| RLS | `relrowsecurity=true` e `relforcerowsecurity=true` nas tabelas de negócio verificadas |
| Append-only | decisões, execuções de promoção e de compilação protegidas por trigger |
| Views | 26 views `v_*` com `security_barrier=true` |
| Duplicatas | 0 chaves naturais duplicadas no DRY-RUN dos 18 extratos; 38 pendências íntegras |
| Integridade | 584 linhas → 575 lançamentos em 2025-05, 0 não interpretadas, RESUMO conferido |

---

## 8. Alterações mínimas necessárias

### Caminho A — resultado funcional sem alterar código (recomendado para o primeiro extrato)

1. **Autorizar** a criação da competência `2025-05` no DEV (escrita única, fora deste diagnóstico).
2. Usar o modal **Importação de Extrato** já existente com o XLS de 2025-05 — a leitura é
   local no navegador (SheetJS 0.20.3, `front/src/lib/leitorExtrato.js:197-218`) e o
   registro usa `fn_registrar_envio_documento`.
3. Conferir o RESUMO exibido; confirmar a importação (`fn_importar_extrato_web` → staging).
4. Revisar/resolver as classificações pendentes; acionar **"Aprovar staging explicitamente"**
   (`ImportacaoExtrato.jsx:155-163`) → `fn_aprovar_staging` cria `lancamentos`.
5. Na aba **Conciliação**, compilar 2025-05 (`fn_compilar_competencia`, já exposta em
   `useConciliacao.js:107-160`).
6. Abrir a aba **Extrato**, selecionar 2025-05 — os lançamentos aparecem.

**Nenhuma alteração de código.** Cuidado: este caminho usa o importador legado
(`fn_importar_extrato_web`), não a Edge Function B3.

### Caminho B — usar o pipeline novo (Edge Function B3.1.3)

1. Enviar o extrato pelo **Painel de Envio de Documentos** (o registro cria a competência
   automaticamente) ou reaproveitar os 4 documentos de 2026-10 já presentes no DEV.
2. Edge Function processa → itens + pendências + importação automática (B3.1.3).
3. Chamar `fn_promover_processamento_staging(p_processamento_id, p_decisoes)` — hoje
   somente por backend/script.
4. Chamar `fn_aprovar_staging(p_importacao_id, p_staging_ids, p_decisoes)` como auditor —
   hoje somente por backend/script.
5. Compilar e abrir a aba Extrato.
6. Para tornar repetível pelo usuário: **uma única alteração de front** — um botão no painel
   de processamento que encadeie os passos 3 e 4 com `staging_ids`/`pendentes_ids`
   devolvidos pela promoção. Sem novas tabelas, views, RPCs ou migrations.

---

## 9. Sequência mais curta até a visualização

**Caminho A (zero código, 6 passos, recomendado para o primeiro resultado funcional):**
competência 2025-05 → importar XLS pela UI legada → aprovar staging → compilar → abrir aba Extrato.

**Caminho B (pipeline novo, 4 passos de backend + 1 ajuste de UI):**
processar via Edge Function → promover → aprovar → compilar → visualizar; ajuste de UI opcional
para o primeiro teste, necessário para o uso cotidiano.

**Não fazer:** criar tabela/view nova, fazer a tela ler `staging_lancamentos`, conceder SELECT
a `service_role`, desabilitar trigger append-only ou tocar PROD.

---

## 10. Classificação consolidada

| Item | Classificação |
|---|---|
| Condomínio, membros, bucket, policies, catálogo, RPCs, Edge Function v13, views | **LIBERADO** |
| Integridade dos arquivos originais e hashes 2025-05/2026-10 | **LIBERADO** |
| Extração/classificação do extrato real (783 itens; 544 reconhecidos) e pendências | **LIBERADO** |
| Reprocessamento, idempotência, isolamento, RLS, append-only | **LIBERADO** |
| Aprovação de staging e criação de `lancamentos` | **LIBERADO no backend**; **BLOQUEADOR na UI do pipeline novo** |
| Aba Extrato exibindo lançamentos do pipeline da Edge Function | **BLOQUEADOR** (item 3.1) |
| Upload/importação/aprovação/compilação com dado real | **PENDENTE DE AUTORIZAÇÃO** |
| Criação da competência 2025-05 no DEV (necessária apenas na UI legada) | **PENDENTE DE AUTORIZAÇÃO** |
| Remoção do grant de `contas_origem` para `service_role` | **PENDENTE DE AUTORIZAÇÃO — não bloqueador** |
| Decisões humanas E5.2D/E5.2F e mapeamento dos 239 desconhecidos | **PENDENTE DE AUTORIZAÇÃO** |
| Botão de promoção/aprovação no painel de processamento (B4) | **MELHORIA POSTERIOR** (bloqueador apenas para uso cotidiano pela UI) |
| BTG/OCR, duplicidade 2026-04, fórmulas sem cache, bateria pgTAP completa | **MELHORIA POSTERIOR** |

---

## 11. Estado final e encerramento

* Nenhuma operação de escrita foi executada em banco, Storage, arquivos originais,
  frontend, migrations, RPCs ou Edge Function.
* Nenhum upload de arquivo real, nenhuma promoção/aprovação/compilação real.
* Git HEAD permanece `3e3b5fe3862e26ede01184bf4c83f1a8e54623c2`; sem commit, push ou merge.
* PROD não acessado.

**PARE — aguardando autorização expressa para executar o caminho A ou B com dados reais.**
