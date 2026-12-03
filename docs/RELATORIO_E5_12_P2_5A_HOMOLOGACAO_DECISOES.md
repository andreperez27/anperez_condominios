# RELATÓRIO — E5.12 / P2.5a: HOMOLOGAÇÃO DAS DECISÕES TÉCNICAS D1–D9

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.12 / P2.5a — homologação, documentação e análise de impactos  
**Data:** 24/11/2026  
**Modo:** exclusivamente homologação e especificação. **NENHUMA implementação, migration, SQL, alteração de banco/Storage, OCR, leitor de PDF ou componente.**  
**Classificação final:** **APROVADA** — todas as decisões D1–D9 foram homologadas conforme autorização; as ressalvas são de execução e serão tratadas nas subfases seguintes.

---

## 1. Estado inicial e referências

| Item | Confirmado |
|---|---|
| Repositório | `G:\Anperez_Condominios` |
| Branch / HEAD | `main` / `dbb4343` |
| Entradas Git | 166 (P2.5 final) |
| Relatório P2.5 | `docs/RELATORIO_E5_11_P2_5_AUDITORIA_INGESTAO_METADADOS.md` presente |
| `docs/DIARIO_DE_BORDO.md` | preservado |

Base de referência: P2.5 (auditoria da ingestão), P2.4 (persistência/revisão), P1 (vínculo N:N) e as migrations Fase 0.

---

## 2. Matriz final D1–D9 homologada

| ID | Decisão | Situação homologada | Síntese do escopo |
|---|---|---|---|
| **D1** | OCR local | **APROVADO** | No navegador, sob demanda, seletivo por página, com progresso, sem bloquear a interface e com avaliação em dispositivos fracos |
| **D2** | Serviço externo de OCR | **NÃO APROVADO** | Nenhuma dependência obrigatória; nenhum documento financeiro enviado a terceiros; reconsideração só com nova autorização e análise de segurança/privacidade/custo/alternativas |
| **D3** | Imagens no Storage | **APROVADO COM REQUISITOS DE SEGURANÇA** | Formatos de imagem no bucket privado; MIME/extensão/tamanho/conteúdo validados; nada público; reuso da estrutura; **nenhuma policy alterada nesta etapa** |
| **D4** | Acesso do síndico | **APROVADO COM ESCOPO DEFINIDO** | Consulta restrita ao próprio condomínio com vínculo vigente; sem privilégio administrativo automático; alterações exigem permissão específica e auditoria |
| **D5** | Acesso do conselho | **APROVADO COM ESCOPO DEFINIDO** | Consulta conforme permissões; sem presunção de administração; consulta ≠ conferência ≠ decisão ≠ administração; validação no backend |
| **D6** | Vocabulário de subtipos | **APROVADO** | Tipo principal separado de subtipo; vocabulário extensível sem migration por novo valor; sem confusão com classificação financeira; valores desconhecidos/pendentes previstos |
| **D7** | Retenção do texto extraído | **APROVADO COM CONTROLE** | Texto preservado para auditoria/reprocessamento, associado a documento e página, com método/versão/data/resultado; acesso equivalente ao do documento; sem sobrescrita silenciosa; texto bruto ≠ metadado conferido |
| **D8** | Desempenho | **APROVADO COM PROCESSAMENTO SOB DEMANDA** | Priorizar seleção do usuário; evitar processamento integral; medir memória/tempo/recursos; cancelamento e retomada; não bloquear o app; limites mensuráveis validados em dispositivos de referência |
| **D9** | PDF multipágina | **APROVADO** | Original preservado; página como unidade de extração/OCR; origem por página identificável; OCR seletivo; sem cópias desnecessárias; tratar páginas em branco, giradas, com imagem e conteúdo misto |

**Decisões ainda pendentes:** nenhuma. As ressalvas abaixo são **detalhes de execução** das decisões já homologadas, não novas decisões de domínio.

---

## 3. Requisitos transversais obrigatórios

| # | Requisito | Mecanismo que o satisfaz (a especificar nas subfases) |
|---|---|---|
| 1 | Original preservado, nunca substituído silenciosamente | Hash no nome do objeto, `x-upsert:false`, bucket `documentos` sem UPDATE/DELETE, reenvio gera nova versão |
| 2 | Metadado extraído ≠ confirmado | Categorias A/B/C por campo; estado na tabela de extração; confirmação é ato humano explícito |
| 3 | Correção humana com histórico auditável | `auditoria_log` (antes/depois/usuário/data/justificativa) + `auditoria_tecnica` (escrita) |
| 4 | Dado ausente/ilegível/conflitante permanece pendente | Categoria C com motivo controlado; nunca preenchido por suposição |
| 5 | Identificar documento ≠ vincular | Ingestão não escreve em `documento_lancamento` |
| 6 | Vínculo segue o fluxo humano da P2.4 | `documento_lancamento` + decisão humana; RPCs P1 inalteradas |
| 7 | Reprocessamento não apaga decisão humana | Extração append-only; campos B travados; divergência gera `PENDENTE_CORRECAO` |
| 8 | Navegador em PC e celular, sem ferramentas adicionais | Módulos TS locais; dependências npm do próprio app; worker e cache do navegador |
| 9 | OCR nunca altera classificação financeira | Extração grava apenas em `documentos`/extração; fundos, rubricas e classificações intactos |

---

## 4. Análise de impacto por decisão

### D1 — OCR local

| Aspecto | Impacto |
|---|---|
| **Estruturas atuais** | Nenhuma tabela específica; `documentos`, `anexos`, `fontes_importacao` como destino dos resultados |
| **Storage** | Nenhum upload obrigatório; renderização da página em canvas pode ser mantida em memória/IndexedDB |
| **Banco / RLS / RPCs** | Nenhuma alteração; resultados persistidos pela RPC de extração prevista em P2.5b |
| **Frontend** | Novo módulo TS de OCR, carregado sob demanda; Web Worker; barra de progresso; botão de cancelamento; processamento por página |
| **Dependências** | Biblioteca WASM local (por exemplo Tesseract.js) — dependência npm do app, **não** serviço externo |
| **Riscos** | Bundle maior, CPU/memória em dispositivos fracos, lentidão em páginas densas |
| **Privacidade** | Nenhum dado sai do dispositivo; modelos baixados da origem do próprio app e cacheados |
| **Critérios de aceite** | OCR só inicia por ação do usuário; permite escolher páginas; mostra progresso; cancela em ≤ 1 s; não bloqueia navegação; falha vira categoria C, nunca valor inventado |
| **Novas estruturas** | ❌ Nenhuma no banco; ✅ novo módulo TS |
| **Subfases** | P2.5d (implementação), P2.5g (medição) |

### D2 — Serviço externo de OCR

| Aspecto | Impacto |
|---|---|
| **Estruturas atuais** | Nenhuma |
| **Storage / banco / RLS / RPCs / frontend** | Nenhuma alteração; proibição explícita de chamada de rede com conteúdo documental |
| **Dependências** | Nenhuma externa |
| **Riscos** | Se reconsiderado: confidencialidade de dados financeiros, custo, disponibilidade, dependência de terceiro, consentimento |
| **Privacidade** | Documentos financeiros não podem ser transmitidos a terceiros sem nova autorização expressa |
| **Critérios de aceite** | Nenhuma requisição de rede contendo bytes, hash de página ou texto de documento para domínio externo; testes de rede com interceptação |
| **Novas estruturas** | ❌ Nenhuma |
| **Subfases** | Nenhuma; registrada como restrição permanente até nova autorização |

### D3 — Imagens no Storage

| Aspecto | Impacto |
|---|---|
| **Estruturas atuais** | Bucket `documentos` (privado, 20 MB, hoje PDF/XLS/XLSX/CSV); bucket `anexos` (privado, 25 MB, já aceita PNG/JPEG/WebP); `config_documentos_esperados.extensoes_aceitas`; `fn_registrar_envio_documento` |
| **Storage** | Ampliar `allowed_mime_types` do bucket `documentos` com `image/png`, `image/jpeg`, `image/webp`; manter `public=false` e 20 MB. **Nenhuma policy alterada** |
| **Banco / RLS** | Nenhuma tabela nova; linhas do catálogo podem receber extensões de imagem; RLS atual permanece |
| **RPCs** | `fn_registrar_envio_documento` continua validando extensão declarada contra o catálogo; validação de conteúdo (assinatura de bytes) ocorre no front antes do upload |
| **Frontend** | `validarArquivo` passa a aceitar as extensões; leitura dos primeiros bytes para conferir assinatura; mensagens de erro em pt-BR |
| **Dependências** | Definir quais tipos do catálogo aceitam imagem (pode ser feito por linha de configuração, sem migration de enum) |
| **Riscos** | Arquivo com extensão falsa; imagem muito grande; policies frouxas; vazamento se bucket virar público |
| **Privacidade** | Bucket permanece privado e por condomínio; sem URL pública |
| **Critérios de aceite** | MIME/extensão/tamanho/assinatura validados; `public=false` preservado; policies `documentos_leitura`/`documentos_escrita` inalteradas; mesmo arquivo com outro nome é duplicata; mesmo nome, outro conteúdo gera nova versão |
| **Novas estruturas** | ❌ Nenhuma; apenas configuração de bucket e catálogo |
| **Subfases** | P2.5b (configuração), P2.5e (tela/validação) |

> Reuso recomendado: páginas e prévias podem usar o bucket `anexos`, que **já aceita imagens** e cuja leitura é controlada por `fn_anexo_acessivel` — evita cópias e novos objetos.

### D4 — Acesso do síndico

| Aspecto | Impacto |
|---|---|
| **Estruturas atuais** | `documentos_leitura`, `anexos_leitura`, `documento_lancamento_leitura` já permitem síndico; `fn_anexo_acessivel` permite síndico; Storage do bucket `documentos` **não** permite síndico |
| **Storage** | Decisão futura: permitir prévia do original ao síndico via bucket `anexos` (já autorizado) ou via RPC porteira — **nenhuma policy alterada agora** |
| **Banco / RLS** | Nenhuma alteração de RLS; consulta já amparada por `fn_e_membro(condominio_id,'sindico')` |
| **RPCs** | Leitura de documentos e vínculos já disponível; escrita continua restrita conforme permissões atuais |
| **Frontend** | Exibir documentos ao síndico somente do condomínio ativo; sem botões de envio/confirmação/rejeição |
| **Dependências** | Nenhuma para consulta; para escrita futura é necessária autorização específica |
| **Riscos** | Confundir consulta com administração; vazamento entre condomínios por troca de contexto |
| **Privacidade** | Dados apenas do condomínio com vínculo vigente; validação no backend |
| **Critérios de aceite** | Testes com JWT de síndico: SELECT permitido no próprio condomínio, negado em outro; nenhuma RPC de escrita executável; nenhuma policy alterada nesta etapa |
| **Novas estruturas** | ❌ Nenhuma |
| **Subfases** | P2.5e (tela), P2.5g (validação de papéis) |

### D5 — Acesso do conselho

| Aspecto | Impacto |
|---|---|
| **Estruturas atuais** | Mesmas de D4; `fn_e_membro(condominio_id,'conselho_fiscal')` já é usado nas policies de leitura |
| **Storage / banco / RLS / RPCs** | Nenhuma alteração nesta etapa |
| **Frontend** | Modo consulta; sem ações de conferência, decisão ou administração |
| **Dependências** | Definir futuramente se "conferência" será permissão distinta de "consulta" |
| **Riscos** | Presunção de privilégio a partir da tela; acesso implícito a evidências sensíveis |
| **Privacidade** | Validação no backend (RLS + RPC), nunca apenas ocultar botão no front |
| **Critérios de aceite** | Testes com JWT de conselho: leitura no próprio condomínio; negação em outro; nenhuma escrita; diferenciação explícita entre consulta e decisão na interface |
| **Novas estruturas** | ❌ Nenhuma |
| **Subfases** | P2.5e, P2.5g |

### D6 — Vocabulário de subtipos

| Aspecto | Impacto |
|---|---|
| **Estruturas atuais** | `tipo_documento` enum (7 valores) permanece como **tipo principal**; `TipoDocumental` (P2.1) com 9 valores é a base do subtipo |
| **Storage** | Nenhum |
| **Banco / RLS** | Novo catálogo `config_subtipo_documental` (linhas globais e/ou por condomínio) + coluna `documentos.subtipo_documental text`; **sem novo enum** — novo valor é uma linha, sem migration |
| **RPCs** | RPC de leitura do catálogo com validação de papel; RPC de persistência valida subtipo ativo |
| **Frontend** | Seletor de subtipo dependente do tipo principal; opção `INDETERMINADO` sempre disponível |
| **Dependências** | Não confundir com rubrica/fundo/código contábil — catálogo sem colunas financeiras |
| **Riscos** | Subtipo usado como classificação financeira; valores duplicados por grafia |
| **Privacidade** | Catálogo é configuração, não dado de condomínio; linhas por condomínio protegidas por RLS |
| **Critérios de aceite** | Incluir os 9 valores iniciais (abaixo); adicionar novo subtipo sem migration; `INDETERMINADO` nunca é promovido automaticamente; nenhuma coluna financeira no catálogo |
| **Novas estruturas** | ✅ Catálogo + coluna (P2.5b) |
| **Subfases** | P2.5b (schema/seed), P2.5e (seletor) |

#### Proposta inicial de vocabulário (subtipos)

| Código | Rótulo | Tipo principal | Observação |
|---|---|---|---|
| `NF` | Nota fiscal (genérica) | `nota_fiscal` | Equivale a `NF` da P2.1 |
| `NFE` | Nota fiscal eletrônica (produtos) | `nota_fiscal` | Equivale a `NFE` |
| `NFSE` | Nota fiscal de serviços eletrônica | `nota_fiscal` | Equivale a `NFSE` |
| `CUPOM` | Cupom fiscal | `nota_fiscal` | Novo; pode ser adicionado como linha |
| `RECIBO` | Recibo | `comprovante` | Equivale a `RECIBO` |
| `BOLETO` | Boleto bancário | `boleto` | Equivale a `BOLETO` |
| `COMPROVANTE_PAGAMENTO` | Comprovante de pagamento | `comprovante` | Genérico, sem classificação financeira |
| `CONTRATO` | Contrato | `contrato` | Equivale a `CONTRATO` |
| `ATA` | Ata | `ata` | Novo; ata de assembleia/gestão |
| `ORDEM_SERVICO` | Ordem de serviço | `outro` | Equivale a `ORDEM_SERVICO`; não altera enum |
| `DOC_GENERICO` | Documento genérico (`Doc:`) | `outro` | Equivale a `DOC_GENERICO` |
| `INDETERMINADO` | Não identificado / pendente | `outro` | Valor desconhecido, sem inventar classe |

O tipo principal `anexo` do enum existente continua reservado a arquivos sem classificação documental própria.

### D7 — Retenção do texto extraído

| Aspecto | Impacto |
|---|---|
| **Estruturas atuais** | `documentos` (metadados confirmados), `anexos` (página), `fontes_importacao` (arquivo), `auditoria_tecnica`/`auditoria_log` |
| **Storage** | Nenhum upload adicional; texto bruto é dado no banco, não arquivo |
| **Banco / RLS** | Nova tabela `documento_extracao` **append-only**: `texto_bruto`, `metadados_extraidos`, `metodo`, `versao_extrator`, `executado_em`, `resultado`, `pagina`, `documento_id`, `fonte_id`, `condominio_id`, `chave_execucao`. RLS `ENABLE`+`FORCE`, revoke triplo, sem DELETE, `ON DELETE RESTRICT` |
| **RPCs** | RPC de gravação valida o tenant e integra com `auditoria_tecnica`; leitura restrita aos mesmos papéis de `documentos` |
| **Frontend** | Painel mostra "texto bruto" separado de "metadados conferidos"; nunca edita texto bruto |
| **Dependências** | D6 (subtipo) e D9 (página) para associar corretamente a extração |
| **Riscos** | Texto pode conter dados pessoais; retenção longa; exposição a papel indevido |
| **Privacidade** | Mesmo nível de acesso do documento original; sem log público; retenção enquanto o documento existir |
| **Critérios de aceite** | Toda extração tem método/versão/data/página/resultado; reexecução cria nova linha; nenhuma linha antiga alterada; texto bruto nunca sobrescreve metadado B; testes de RLS por papel |
| **Novas estruturas** | ✅ `documento_extracao` (P2.5b) |
| **Subfases** | P2.5b, P2.5c/d (gravação), P2.5e (visualização) |

### D8 — Desempenho

| Aspecto | Impacto |
|---|---|
| **Estruturas atuais** | Nenhuma |
| **Storage / banco / RLS / RPCs** | Nenhuma alteração |
| **Frontend** | Web Worker para pdf.js/OCR; progresso por página; botão cancelar; retomada a partir da última página concluída; cache de modelos; lotes pequenos |
| **Dependências** | D1 (OCR), D9 (página como unidade) |
| **Riscos** | Travamento da UI, consumo de bateria, falha em dispositivos antigos, perda de progresso |
| **Privacidade** | Cache local no dispositivo; sem envio externo |
| **Critérios de aceite (metas propostas — validar em P2.5g)** | Dispositivos de referência: celular Android básico (≈4 GB RAM), notebook comum (≈8 GB) e Safari iOS. Texto: ≤ 2 s para 10 páginas; OCR: ≤ 30 s por página; lote padrão ≤ 5 páginas; cancelamento ≤ 1 s; bloqueio da thread principal < 100 ms; pico de memória ≤ 150 MB. Números são **metas a medir**, não resultados atuais |
| **Novas estruturas** | ❌ Nenhuma |
| **Subfases** | P2.5c/d (implementação), P2.5g (medição e ajuste) |

### D9 — PDF multipágina

| Aspecto | Impacto |
|---|---|
| **Estruturas atuais** | `anexos` já possui `documento_id`, `pagina`, `hash_sha256`, `caminho`, `status`; `documentos.fonte_id` aponta para o arquivo |
| **Storage** | Padrão sem cópia: `anexos.caminho` aponta para o objeto original e `pagina` identifica a página; se for necessário persistir imagens de página, usar o bucket `anexos` (já aceita imagens) — nunca duplicar o PDF |
| **Banco / RLS** | Nenhuma tabela nova; recomendado índice único `(condominio_id, fonte_id, documento_id, pagina)` em `anexos` |
| **RPCs** | Nenhuma alteração obrigatória; `fn_gerar_url_anexo` continua porteiro e registra `acesso_log` |
| **Frontend** | Visualizador por página; seleção de páginas para OCR; marcação de origem por campo; tratamento de página em branco/girada/mista como categoria C |
| **Dependências** | D1, D7, D8 |
| **Riscos** | Página associada ao documento errado; perda de referência de origem; duplicação de objetos |
| **Privacidade** | Prévia passa pelo porteiro; sem URL pública |
| **Critérios de aceite** | Original byte-idêntico após processamento; cada metadado aponta para página de origem; OCR seletivo por página; nenhuma cópia do PDF; páginas problemáticas marcadas C com motivo |
| **Novas estruturas** | ❌ Nenhuma (apenas índice) |
| **Subfases** | P2.5b (índice), P2.5c/d (extração por página), P2.5e (visualizador) |

---

## 5. Impacto consolidado por camada

| Camada | Mudanças homologadas (a executar nas subfases) | O que **não** muda |
|---|---|---|
| **Storage** | MIME de imagem no bucket `documentos`; uso preferencial do bucket `anexos` para páginas | Buckets continuam privados; policies e caminho determinístico inalterados; sem UPDATE/DELETE em `documentos` |
| **Banco** | `enviado_por` em `fontes_importacao`; `serie`, `exercicio`, `subtipo_documental`, páginas em `documentos`; catálogo de subtipos; `documento_extracao`; índice em `anexos` | Nenhuma tabela de vínculo, referência ou decisão nova; nenhum enum alterado; nenhuma classificação financeira |
| **RLS** | RLS FORCE + revoke triplo nas tabelas novas; lista positiva de `fn_auditoria_tecnica` ampliada | Matriz atual de leitura de `documentos`/`anexos`/vínculos preservada |
| **RPCs** | RPCs de extração, catálogo e conferência; validação de imagens | 6 RPCs P1 e RPCs de envio existentes não modificadas nesta etapa |
| **Frontend** | Extrator TS, OCR sob demanda, worker, visualizador por página, tela A/B/C | Nenhuma alteração em classificação, extrato ou painéis existentes |
| **Auditoria** | Eventos de extração, conferência, reprocessamento e prévia | Mesmas trilhas (`auditoria_tecnica`, `auditoria_log`, `acesso_log`) |

---

## 6. Dependências e subfases seguintes

| Subfase | Depende de | Escopo habilitado pelas decisões |
|---|---|---|
| **P2.5b — schema e RLS** | D3, D4, D5, D6, D7, D9 | Colunas, catálogo, extração, índice, MIME, RLS, auditoria — **sem policy alterada** |
| **P2.5c — extrator de camada textual** | D8, D9 | pdf.js em worker, por página, sem OCR, sem persistência |
| **P2.5d — OCR local sob demanda** | D1, D2 (proibição), D8, D9 | Tesseract.js/WASM local, seletivo, cancelável |
| **P2.5e — RPCs e tela de conferência** | D4, D5, D6, D7, D9 | Categorias A/B/C, visualização do original, justificativa, reprocessamento seguro |
| **P2.5f — integração com P2.4** | D5, D7 | `DocumentoCandidato[]` a partir de metadados conferidos; nenhum vínculo automático |
| **P2.5g — validação e medição** | D1, D8, D9 | Medições em dispositivos de referência, testes de papel/tenant, acervo local |

**Ordem recomendada:** P2.5b → P2.5c → (P2.5d em paralelo após decisão de bundle) → P2.5e → P2.5f → P2.5g.

---

## 7. Ressalvas de execução (não são decisões pendentes)

1. **D3:** a ampliação de MIME no bucket `documentos` exige migration em P2.5b; nenhuma policy muda. Validar assinatura de bytes no front, pois o banco não acessa o conteúdo do objeto.
2. **D4/D5:** consulta já amparada no banco; prévia do original pelo síndico/conselho pode ser feita pelo bucket `anexos` ou por RPC porteira — decisão de implementação em P2.5e.
3. **D6:** o catálogo de subtipos deve ser configurado por linhas (seed/RPC), sem novo enum. `INDETERMINADO` não é classificação financeira.
4. **D7:** texto bruto contém dados pessoais; o prazo de retenção acompanha o documento e deve ser revisitado se houver política de privacidade própria.
5. **D8:** as metas numéricas são propostas e precisam ser confirmadas por medição em P2.5g antes de virarem critérios definitivos.
6. **D9:** páginas em branco, giradas ou com conteúdo misto viram categoria C; correção de orientação é feita em memória, nunca no arquivo original.

---

## 8. Estado do Git e limites observados

| Momento | Entradas |
|---|---|
| Inicial (P2.5 final) | 166 |
| Final | 167 (+1 relatório; diário já existia como entrada) |

Branch `main`, HEAD `dbb4343`. Nenhum `git add`, commit, push, reset, clean ou deploy. Nenhuma migration/SQL executada; nenhuma tabela, RPC, policy ou função alterada; nenhum upload, alteração em Storage, documento, lançamento, classificação ou decisão humana; nenhum componente, OCR ou leitor de PDF implementado. Somente o relatório e o diário foram escritos.

`docs/DIARIO_DE_BORDO.md` preservado integralmente.

---

## 9. Encerramento

**Classificação final: APROVADA.** As decisões D1–D9 estão homologadas nos termos da autorização, com impactos, dependências, riscos, critérios de aceite e necessidade de novas estruturas documentados para cada uma. Não resta decisão de domínio pendente; apenas ressalvas de execução, tratadas no roteiro P2.5b–P2.5g.

**PARE — aguardando autorização expressa antes de iniciar a P2.5b (schema e RLS).**
