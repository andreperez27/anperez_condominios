# RELATÓRIO — E5.11 / P2.5: AUDITORIA E ESPECIFICAÇÃO DA INGESTÃO DE METADADOS DOCUMENTAIS

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.11 / P2.5 — auditoria e especificação técnica  
**Data:** 24/11/2026  
**Modo:** exclusivamente leitura, análise e especificação. **NENHUMA implementação, migration, SQL, escrita em banco/Storage, upload, alteração de documento, lançamento ou decisão.**  
**Classificação:** **APROVADA COM RESSALVAS** — a auditoria está completa; as ressalvas são decisões de domínio/técnicas que exigem autorização antes da implementação (item 9.2).

> Conforme `AGENTS.md`, nenhum valor financeiro, número documental real ou nome de fornecedor real é citado. Exemplos reais são mascarados e permanecem em `dados_trabalho\` (fora do Git).

---

## 1. Diagnóstico da estrutura atual

### 1.1 Estado inicial

| Item | Esperado | Confirmado |
|---|---|---|
| Repositório | `G:\Anperez_Condominios` | ✅ |
| Branch / HEAD | `main` / `dbb4343` | ✅ |
| Entradas Git (após P2.4) | 165 | ✅ 165 |
| P2.1–P2.4 | concluídas/especificadas | ✅ presentes |
| `docs/DIARIO_DE_BORDO.md` | preservado | ✅ |

### 1.2 Como o upload funciona hoje

Fluxo implementado em `PainelEnvioDocumentos.jsx` + `envioDocumentos.js` + `uploadObjeto.js`:

1. `fn_listar_tipos_envio(fornecendo o condomínio)` devolve o catálogo `config_documentos_esperados` — hoje apenas 4 tipos de **arquivo**: `extrato`, `balancete`, `despesas_locais`, `extrato_aplicacao`.
2. O usuário escolhe competência e arquivos (arrastar/soltar ou toque). Validação local: extensão permitida, não vazio, ≤ 20 MB.
3. O SHA-256 é calculado **no navegador** com `crypto.subtle` antes de qualquer envio; exige contexto seguro (HTTPS/localhost).
4. `fn_consultar_envio_documento` verifica duplicata antes do envio: mesmo hash no condomínio → `duplicata`; outro arquivo no mesmo campo/competência → aviso de versão N+1.
5. Upload ao bucket `documentos` com `x-upsert: false` e caminho determinístico `{condominio}/{AAAA-MM}/{tipo}/{sha256}.{ext}`. Objeto existente é sucesso — **nunca sobrescreve**.
6. `fn_registrar_envio_documento` valida novamente papel (auditor), hash, tamanho, nome, extensão, caminho e competência; dedup atômico por hash; cria a competência se necessário; devolve `registrado`, `duplicata` ou `reprocessado`.
7. O painel não processa conteúdo — apenas guarda o arquivo.

### 1.3 Estruturas que já registram parte do que a P2.5 pede

| Requisito da P2.5 | Onde hoje | Situação |
|---|---|---|
| Hash SHA-256 | `fontes_importacao.hash_sha256`, `documentos.hash_sha256` | ✅ |
| Nome original | `fontes_importacao.nome_arquivo` | ✅ |
| Origem | `fontes_importacao.fonte`, `tipo_envio`, `layout` | ✅ |
| Condomínio | `condominio_id` em todas as tabelas | ✅ |
| Data/hora do envio | `fontes_importacao.detectado_em` | ✅ |
| **Usuário responsável pelo envio** | ❌ **nenhuma coluna em `fontes_importacao`**; não há trigger de auditoria nela | ⚠️ **LACUNA** |
| Tipo documental | `documentos.tipo` (enum com 7 valores) | ⚠️ sem NF-e/NFS-e/ordem de serviço |
| Número, fornecedor, valor, data | `documentos.numero/fornecedor/cnpj/valor/data_documento` | ⚠️ colunas existem, mas **nenhuma RPC de produção as preenche** |
| Série/exercício/subtipo | ❌ ausente | ⚠️ **LACUNA** |
| Metadados extraídos vs confirmados | ❌ ausente | ⚠️ **LACUNA central da P2.5** |
| Páginas do arquivo | `anexos.pagina`, `anexos.caminho`, `anexos.hash_sha256`, `anexos.documento_id` | ✅ estrutura pronta, sem processo de preenchimento |
| Preservação do original | Buckets sem UPDATE/DELETE em `documentos`; `x-upsert:false`; hash no nome | ✅ |
| Auditoria de escritas | `auditoria_tecnica` + `auditoria_log` | ✅ (reutilizar) |
| Auditoria de leitura/preview | `fn_gerar_url_anexo` + `acesso_log` (porteiro da URL) | ⚠️ ver §9.2 |

### 1.4 Diagnóstico dos PDFs locais (somente leitura)

Foram examinados os 18 arquivos `dados_trabalho/documentos/AAAA-MM/despesas_locais_*.pdf`:

| Métrica | Valor |
|---|---:|
| Arquivos | 18 |
| Páginas total | 160 |
| Páginas com camada de texto extraível | 89 (≈ 56%) |
| Páginas **sem texto** (imagem escaneada) | 71 (≈ 44%) |
| Arquivos com pelo menos uma página sem texto | 17 de 18 |

No piloto 2025-05, o PDF de despesas locais contém 6 páginas: 2 com texto de extrato, 2 documentos legíveis (um recibo e uma NF-e) e 2 páginas sem texto. Os demais meses repetem o padrão de páginas escaneadas intercaladas.

**Consequência técnica:** extração somente de camada textual cobre pouco mais da metade das páginas. A outra parte exige OCR local ou transcrição manual — não pode ser inventada.

### 1.5 Dependências atuais do front

`front/package.json` contém React, Supabase JS, XLSX (SheetJS) e ferramentas de build/teste. **Não há `pdfjs-dist`, `tesseract.js` nem qualquer biblioteca de PDF/OCR instalada.** O módulo `leitorExtrato.js` já lê `.xlsx` no navegador via `xlsx`, mas não há leitor de PDF.

---

## 2. Inventário do que pode ser reutilizado

| Recurso | Como reutilizar na P2.5 |
|---|---|
| `PainelEnvioDocumentos.jsx`, `envioDocumentos.js`, `uploadObjeto.js` | Base do upload; estender com o pós-processamento de metadados sem reescrever o fluxo |
| `fn_consultar_envio_documento`, `fn_registrar_envio_documento` | Mantêm dedup por hash e versão — não duplicar |
| `fontes_importacao` | Representa o **arquivo** de origem; vira o elo entre upload e documentos extraídos |
| `documentos` | Representa o **documento lógico** (NF, recibo, boleto); único lugar para os metadados confirmados |
| `anexos` | Representa as **páginas** de cada documento; já possui `documento_id`, `pagina`, `hash`, `status` |
| `documento_lancamento` + 6 RPCs P1 | Permanece intocado; ingestão **não cria vínculo** |
| `auditoria_tecnica`, `auditoria_log`, `acesso_log` | Trilhas de escrita, decisão e leitura |
| `fn_gerar_url_anexo` / `fn_anexo_acessivel` | Porteiro para visualização do original |
| `TipoDocumental` (P2.1) e `normalizarTexto` (`leitorExtrato.js`) | Vocabulário e normalização determinística reutilizados pelo extrator |
| `DocumentoCandidato` (P2.3) | Formato de saída do extrator para o motor de correspondência |
| Estruturas P2.4 | `referencia_documento_*` consomem candidatos; **nenhuma nova tabela de referência é criada aqui** |
| Padrões visuais de `components/ui/`, `SessaoContexto`, `api.js` | Conferência humana sem nova arquitetura de front |

---

## 3. Lacunas técnicas e funcionais

### 3.1 Dados

1. **Autor do envio não registrado** em `fontes_importacao` — exigência explícita da P2.5.
2. `documentos` não é populada por nenhuma RPC de produção; hoje só recebe linhas em testes.
3. Não existem colunas `serie`, `exercicio`, `subtipo_documental`, `pagina_inicio/fim` em `documentos` para representar o que o motor P2.3 compara.
4. Enum `tipo_documento` não distingue `NF` / `NF-e` / `NFS-e` nem ordem de serviço.
5. Não existe lugar para metadados **provisórios**, com método/origem/versão, nem para o estado A/B/C por campo.
6. Não existe chave de unicidade para documento extraído; duas linhas idênticas podem ser inseridas.
7. Não existe registro de tentativas de extração (inclusive as que falharam).

### 3.2 Funcionais

8. Nenhum leitor de PDF no navegador; nenhuma extração de número/fornecedor/valor/data de documento.
9. Nenhuma segmentação de PDF multipágina em vários documentos lógicos.
10. Nenhuma tela de conferência com visualização do original.
11. Nenhuma distinção visual entre dado extraído, conferido e pendente.
12. Nenhum mecanismo de reprocessamento que preserve correção humana.

### 3.3 Segurança / operação

13. Bucket `documentos` aceita PDF/XLS/XLSX/CSV, **não imagens**; bucket `anexos` aceita imagens, mas não há vínculo com extração.
14. Leitura do bucket `documentos` é **somente auditor**; síndico não consegue visualizar o original sem decisão de policy.
15. Sem OCR local, ~44% das páginas ficariam pendentes — é necessária decisão sobre biblioteca e orçamento de bundle.

---

## 4. Fluxo completo de ingestão proposto

```
F0  Auditor seleciona competência + arquivo no PainelEnvioDocumentos        [existe]
F1  SHA-256 no navegador + consulta de duplicata + upload + RPC de registro [existe]
    → linha em fontes_importacao (arquivo imutável) + objeto no Storage
F2  Leitura local do arquivo no navegador (pdf.js para PDF; xlsx para planilha)
    → tentativa de extração de texto por página, SEM envio do arquivo a servidor
F3  Segmentação: cada página ou bloco com cabeçalho de documento gera um
    "documento candidato" com metadados PROVISÓRIOS (categoria A)
F4  Normalização determinística (P2.1) + classificação de tipo documental
    → número, série, exercício, emitente, data, valor, páginas, método, versão
F5  Persistência da extração (nova tabela append-only) + criação/atualização
    de linhas em documentos/anexos apenas com metadados A (não confirmados)
F6  Tela de conferência: usuário vê o original ao lado dos campos;
    confirma (B), corrige (B com justificativa) ou marca pendente/ilegível (C)
F7  Somente após conferência os metadados se tornam "confirmados" em documentos
    e ficam disponíveis como DocumentoCandidato para o motor P2.3
F8  O motor P2.3 compara com referencias_documento (P2.4) e produz sugestões
F9  Decisão humana (P2.4) decide se há vínculo em documento_lancamento (P1)
```

**Regra de ouro:** **encontrar/cadastrar/interpretar um documento não é vinculá-lo.** F0–F8 nunca escrevem em `documento_lancamento`. O vínculo continua exclusivamente em F9, com o fluxo humano da P1/P2.4.

### 4.1 Origem rastreável de cada campo

Todo campo extraído carrega:

```
{
  "valor": "...",
  "categoria": "A" | "B" | "C",
  "metodo": "camada_texto_pdfjs" | "ocr_local" | "nome_arquivo" | "manual",
  "versao_metodo": "1.0.0",
  "fonte_id": "...",
  "pagina": 4,
  "trecho_texto": "...",   // trecho curto que originou o valor, nunca o arquivo
  "confianca_qualitativa": "ALTA|MEDIA|BAIXA",
  "extraido_em": "...",
  "observacao": "..."
}
```

`confianca_qualitativa` **não é probabilidade** e nunca é exibida como percentual.

---

## 5. Modelo de estados dos metadados

### 5.1 Categoria por campo (obrigatória)

| Categoria | Significado | Regra |
|---|---|---|
| **A — extraído automaticamente** | Valor identificado pelo sistema | Registra método, versão, página e trecho; **nunca** é verdade confirmada |
| **B — conferido/corrigido por pessoa** | Valor verificado visualmente ou alterado | Registra responsável, data, valor anterior, valor novo e justificativa quando houver correção |
| **C — pendente/inconclusivo** | Ausente, ilegível, ambíguo ou conflitante | Permanece identificado como pendente; **nunca preenchido por suposição** |

Estados possíveis por campo: `EXTRAIDO`, `CONFERIDO`, `CORRIGIDO`, `PENDENTE`, `ILEGIVEL`, `AMBIGUO`, `CONFLITANTE`, `AUSENTE`.

### 5.2 Estado geral da extração (documento/fonte)

```
RECEBIDO → EM_EXTRACAO → EXTRAIDO → EM_CONFERENCIA → CONFERIDO
                          │              │                │
                          ├─ PARCIAL ────┤                ├─ REPROCESSADO
                          └─ ILEGIVEL ───┘                └─ PENDENTE_CORRECAO
```

- `PARCIAL`: alguns campos A, outros C.
- `ILEGIVEL`: nenhum campo utilizável; exige transcrição manual.
- `PENDENTE_CORRECAO`: após reprocessamento, há divergência entre nova extração e valor conferido — **o valor humano prevalece** até nova decisão.
- O estado geral vive em **um único lugar** (tabela de extração), não duplicado em `documentos`.

### 5.3 Transições e reprocessamento

| Situação | Comportamento |
|---|---|
| Nova extração sem correção humana | Atualiza campos A e o ponteiro para a extração corrente |
| Nova extração com campo já conferido (B) | **Não sobrescreve**; registra divergência e marca `PENDENTE_CORRECAO` |
| Campo C na nova extração, antes era A | Passa a C; valor antigo A permanece no histórico da extração anterior |
| Usuário corrige campo C | Passa a B com justificativa obrigatória |
| Usuário confirma campo A | Passa a B com responsável/data |
| Usuário marca campo como pendente | Passa a C, mesmo que exista valor extraído |

---

## 6. Proposta de interface para conferência humana

### 6.1 Layout

- **Desktop:** dois painéis — à esquerda, visualizador do PDF/página (canvas via pdf.js) com zoom e navegação entre páginas; à direita, grade de campos.
- **Celular:** visualizador em cima (altura reduzida) e grade de campos em baixo, com rolagem independente e botões grandes de toque.
- Cada campo mostra: rótulo, valor extraído, badge da categoria (A/B/C), método/versão, página de origem e trecho que gerou o valor.

### 6.2 Ações por campo

| Ação | Efeito |
|---|---|
| **Confirmar** | A → B; registra usuário/data |
| **Corrigir** | A/B → B; exige valor novo **e justificativa**; mostra valor anterior |
| **Marcar pendente** | qualquer → C; exige motivo controlado (ilegível, ambíguo, conflitante, ausente) |
| **Ver original** | abre a página exata que originou o campo, destacando o trecho |
| **Aceitar reprocessamento** | só aparece quando há divergência; compara lado a lado e exige decisão explícita |

### 6.3 Regras da tela

1. Nenhum campo é confirmado automaticamente ao abrir a tela.
2. "Salvar" com campos C é permitido — pendência é estado legítimo.
3. Correção sem justificativa é bloqueada.
4. A tela exibe explicitamente: "Conferir metadados não vincula o documento a lançamento".
5. Navegação por teclado, rótulos acessíveis, contraste e foco visível (padrão já usado em `components/ui/`).
6. Se a página não tem camada de texto, mostrar aviso claro e oferecer OCR local (se autorizado) ou digitação manual — nunca inventar valor.
7. Registrar no `acesso_log` cada abertura de visualização do original (porteiro `fn_gerar_url_anexo`).

### 6.4 Papéis

| Papel | Pode enviar | Pode conferir/corrigir | Pode visualizar original |
|---|---|---|---|
| Auditor | ✅ (hoje) | ✅ | ✅ |
| Síndico | ❌ (hoje) | ⚠️ decisão pendente | ⚠️ exige policy/RPC de visualização |
| Conselho fiscal | ❌ | ❌ | ⚠️ decisão pendente |
| Leitor | ❌ | ❌ | ❌ |

---

## 7. Integridade, idempotência e auditoria

### 7.1 Arquivo

- SHA-256 calculado no navegador e validado novamente na RPC — **já existe**.
- Mesmo conteúdo, nomes diferentes → `duplicata` pelo hash; nenhum reenvio.
- Mesmo nome, conteúdos diferentes → hashes distintos → nova versão; o arquivo antigo permanece intacto.
- Caminho determinístico com hash no nome + `x-upsert:false` + bucket sem UPDATE/DELETE → original nunca alterado ou substituído silenciosamente.

### 7.2 Documento lógico

- Chave de dedup recomendada: `(condominio_id, fonte_id, tipo, numero, serie, pagina_inicio)`, com `coalesce` para nulos. Um PDF com duas notas gera duas linhas distintas mesmo compartilhando hash de arquivo.
- Reenvio do mesmo arquivo não duplica documentos: upsert pela chave.
- Reprocessamento gera **nova linha de extração**, nunca apaga a anterior.

### 7.3 Auditoria

| Evento | Onde registra |
|---|---|
| Upload / duplicata / reenvio | `fontes_importacao` + RPC existente |
| Escrita de linhas de documento/extração | `auditoria_tecnica` (lista positiva ampliada) |
| Confirmação/correção de metadado | `auditoria_log` com `antes/depois`, usuário, data e justificativa no jsonb |
| Visualização do original | `acesso_log` via `fn_gerar_url_anexo` |
| Reprocessamento | nova extração + `auditoria_tecnica`; divergência explícita |

Nenhuma linha é excluída. Correções são sempre novas versões de metadado + evento de auditoria.

### 7.4 Documentos incompletos/ilegíveis

- São aceitos e marcados C — nunca descartados.
- O extrator registra o motivo controlado e a página.
- O documento fica indisponível como candidato confiável até conferência humana; pode ser exibido como "metadados pendentes".

---

## 8. Integração com P1, P2.1–P2.4

| Etapa | Integração |
|---|---|
| **P1** | `documento_lancamento` permanece intocado. A ingestão cria/atualiza `documentos` e `anexos`; vínculo só na decisão humana posterior |
| **P2.1** | `TipoDocumental` é o vocabulário de `subtipo_documental`; `normalizarTexto` é a função única de normalização |
| **P2.2** | Mesmas regras de não inventar dado, preservar texto original e descartar números sem âncora |
| **P2.3** | Extrator de metadados produz `DocumentoCandidato[]` em memória; o motor continua puro e sem banco |
| **P2.4** | `referencia_documento_candidato` recebe o ID do documento após a extração; nenhuma tabela nova de referência/candidato/decisão é criada na P2.5 |
| **Auditoria** | Mesmas trilhas; apenas a lista positiva de `fn_auditoria_tecnica` é ampliada na implementação |

**Distinção importante:** `documento_extracao` (proposta) registra **como o metadado foi obtido**; `referencia_documento_analise` (P2.4) registra **como uma referência do histórico foi comparada a candidatos**. São conceitos diferentes — não fundir.

---

## 9. Matriz de riscos e decisões pendentes

### 9.1 Riscos

| Risco | Impacto | Mitigação |
|---|---|---|
| OCR local pesado em celular antigo | UI travada / bateria | Web Worker, carregamento sob demanda, cancelamento, limite de páginas por vez, modelos em cache |
| ~44% das páginas sem texto | Metadados insuficientes | Marcar C; OCR opcional; transcrição manual; nunca supor |
| PDF com vários documentos | Candidato errado | Segmentação explícita por página/cabeçalho + conferência humana |
| Número do arquivo confundido com número do documento | Falso positivo | Só aceitar número com âncora de tipo/nome no texto; registrar trecho de origem |
| Valor de parcela/unidade confundido com valor documental | Falso positivo | Exigir rótulo (`VALOR`, `R$`, `TOTAL`) e consistência com data/emitente; valor isolado nunca confirma |
| Correção humana sobrescrita por reprocessamento | Perda de confiança | Campos B travados; divergência explícita; nova decisão necessária |
| Autor do envio ausente | Falha de rastreabilidade | Ampliar `fontes_importacao` com `enviado_por` |
| Síndico sem acesso ao original | Conferência incompleta | Decisão de policy/RPC (item 9.2) |
| Serviço externo de OCR | Confidencialidade, custo, disponibilidade | **Não adotar por padrão**; alternativa local/manual; opt-in com autorização |
| Duplicação com P2.4 | Estruturas redundantes | Reutilizar `documentos`, `anexos`, `fontes_importacao` e tabelas P2.4; uma única tabela nova de extração |

### 9.2 Decisões que dependem de autorização humana

| # | Decisão | Recomendação |
|---|---|---|
| D1 | Adotar biblioteca local de OCR (Tesseract.js/WASM) | Sim, **opcional e sob demanda**, após medir bundle e desempenho; nunca obrigatório |
| D2 | Usar serviço externo de OCR | **Não recomendar**; se inevitável, exigir opt-in, minimização de dados, contrato/consentimento e alternativa manual |
| D3 | Incluir imagens no bucket `documentos` | Decidir separadamente; alternativa: bucket `anexos` já aceita imagens |
| D4 | Permitir que síndico/confelho visualizem o original | Decidir policy ou RPC de visualização; hoje só auditor |
| D5 | Permitir que síndico confirme/corrija metadados | Decidir papel; hoje upload é auditor-only |
| D6 | Vocabulário de `subtipo_documental` | Usar os 9 valores de `TipoDocumental` (P2.1) |
| D7 | Retenção do texto bruto extraído | Texto é dado sensível; reter apenas trechos curtos por padrão |
| D8 | Orçamento de desempenho no celular | Definir limite (ex.: ≤ 2 páginas por vez, worker, timeout) |
| D9 | Identidade de documento em PDF multipágina | Confirmação humana obrigatória da segmentação |

### 9.3 Viabilidade do reconhecimento no navegador

| Necessidade | Viabilidade | Observação |
|---|---|---|
| Texto de PDF com camada textual | ✅ Alta | `pdfjs-dist` com worker; lazy-load; já validado indiretamente pelos 89 páginas com texto no acervo |
| PDF digitalizado | ⚠️ Parcial | Renderizar página em canvas → OCR local; 71 páginas sem texto no acervo |
| OCR de imagens | ⚠️ Depende de D1 | Tesseract.js funciona offline após cache, mas aumenta bundle e uso de CPU |
| API nativa `TextDetector` | ❌ Não confiável | Suporte limitado a poucos navegadores; não usar como única via |
| Processamento local | ✅ | Nenhum dado sai do dispositivo; coerente com a arquitetura P2.1–P2.3 |
| Servidor/Python/Docker | ❌ | Proibido e desnecessário; nenhuma dependência obrigatória |

**Conclusão:** é tecnicamente viável cumprir a P2.5 integralmente no navegador. A única ressalva é o custo de OCR local em dispositivos fracos — mitigate com chamada sob demanda e transcrição manual como alternativa. Nenhum serviço externo é necessário.

---

## 10. Roteiro de implementação por subfases

| Subfase | Escopo | Critérios objetivos de aceite |
|---|---|---|
| **P2.5a** | Decisões D1–D9 + especiação aprovada | Todas as decisões registradas; nenhuma implementação |
| **P2.5b** | Ampliação de schema: `enviado_por` em `fontes_importacao`; `serie`, `exercicio`, `subtipo_documental`, páginas em `documentos`; tabela `documento_extracao` append-only; RLS/RLS FORCE/revoke triplo; índice único de documento | pgTAP: RLS, FKs compostas, drift de grants, idempotência de upsert, nenhuma deleção |
| **P2.5c** | Módulo TS de extração de PDF com camada textual (`pdfjs-dist`), sem OCR | Testes com fixtures sintéticos e com os PDFs locais em modo leitura; 100% dos campos com método/versão/página; nenhum campo sem origem |
| **P2.5d** | OCR local sob demanda (se D1 aprovado) | Funciona em worker; cancelável; sem chamada de rede com dados do documento; degrade para C se falhar |
| **P2.5e** | RPCs de persistência/consulta + tela de conferência (A/B/C) | Toda correção gera `auditoria_log` com antes/depois/justificativa; nenhum campo B sobrescrito por reprocessamento |
| **P2.5f** | Integração com P2.4: candidatos disponíveis ao motor e às referências | `DocumentoCandidato[]` gerado somente de documentos com metadados conferidos ou explicitamente aceitos; nenhum vínculo criado |
| **P2.5g** | Validação com acervo local + medição em celular | Relatório com cobertura de campos por página, tempo de processamento e lista de pendências; nenhuma escrita remota sem autorização |

**Dependência crítica:** P2.5b deve preceder P2.5e; P2.5c pode ser desenvolvida em paralelo, pois é módulo puro e não persiste nada.

---

## 11. Estado do Git e limites observados

| Momento | Entradas |
|---|---|
| Inicial (P2.4 final) | 165 |
| Final | 166 (+1 relatório; diário já existia como entrada) |

Branch `main`, HEAD `dbb4343`. Nenhum `git add`, commit, push, reset, clean ou deploy. Nenhuma migration/SQL executada, nenhuma tabela/RPC/policy/função criada ou alterada, nenhum upload ou alteração em Storage, nenhum documento/lançamento/decisão alterado, nenhum arquivo de implementação modificado.

`docs/DIARIO_DE_BORDO.md` preservado integralmente.

---

## 12. Encerramento

**Classificação: APROVADA COM RESSALVAS.** A auditoria cumpriu integralmente os 10 entregáveis. As ressalvas são duas: (1) a cobertura de extração depende de OCR local para ~44% das páginas do acervo, e (2) várias decisões de domínio/papel (D1–D9) exigem autorização expressa antes da implementação. Nenhuma delas foi tomada nesta etapa.

**PARE — aguardando nova avaliação e autorização expressa. Não avançar para a implementação da P2.5.**
