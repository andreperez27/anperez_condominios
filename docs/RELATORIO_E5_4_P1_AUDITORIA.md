# RELATORIO — E5.4 P1: AUDITORIA DAS ESTRUTURAS DE VÍNCULO DOCUMENTO-LANÇAMENTO

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.4 P1 — Planejamento técnico do vínculo entre documentos e lançamentos  
**Data:** 23/11/2026  
**Modo:** exclusivamente auditoria e planejamento. **NENHUMA implementação.**  

---

## 1. Classificação final: APROVADA

A auditoria das estruturas existentes foi concluída. Confirmou-se que **não existe** tabela `documento_lancamento`, que as tabelas `documentos`, `anexos` e `lancamentos` já possuem RLS, índices e relações adequadas, e que a nova estrutura deve ser **complementar**, sem duplicar informações. A contagem das decisões humanas foi esclarecida (seção 8).

---

## 2. Estado do repositório

| Item | Valor |
|------|-------|
| Diretório canônico | `G:\Anperez_Condominios` |
| Branch / HEAD | `main` / `dbb4343` |
| Remote origin | `https://github.com/andreperez27/Anperez_condominios.git` |
| Entradas no Git | 135 (todas preservadas) |
| Migrations | 50 |
| Especificação E5.3 | Presente (3 documentos) |

---

## 3. Estrutura atual de `documentos`

Fonte: `20261111000900_fase0_conciliacao_documentos.sql` (linhas 83-105).

| Aspecto | Estado |
|---------|--------|
| PK | `id uuid default gen_random_uuid()` |
| Condomínio | `condominio_id uuid not null references condominios(id) on delete cascade` |
| Tipo | `tipo public.tipo_documento not null` (enum: nota_fiscal, boleto, comprovante, contrato, ata, anexo, outro) |
| Identificação | titulo (not null), numero, fornecedor, cnpj, data_documento, valor |
| Vínculos | `competencia_id → competencias`, **`lancamento_id → lancamentos`**, `fonte_id → fontes_importacao` |
| Arquivo | `hash_sha256`, `caminho` (bucket privado) |
| Unicidade | **NENHUMA constraint UNIQUE além da PK** |
| Índices | `ix_documentos_lancamento (lancamento_id) where not null`, `ix_documentos_competencia (condominio_id, competencia_id)` |
| RLS | `enable` + `force`; revoke triplo |
| Policies | `documentos_leitura` e `documentos_escrita` (papel nominal por condomínio) |

**Correção da ressalva 1 — unicidade de `documentos.lancamento_id`:** a auditoria anterior afirmou que `lancamento_id` era "uma única coluna" com limite 1:1. **Isso estava incorreto.** Verificação definitiva em todas as migrations: `documentos.lancamento_id` é FK simples `references public.lancamentos(id)` **sem constraint UNIQUE**. O que existe é o índice `ix_documentos_lancamento (lancamento_id) where lancamento_id is not null` — **índice não é restrição de unicidade**. Portanto, tecnicamente, já seria possível apontar vários documentos para o mesmo `lancamento_id` usando apenas essa coluna.

**A tabela `documento_lancamento` continua necessária, mas por outro motivo:** a coluna simples não consegue representar a **relação N:N completa com metadados próprios** — um documento comprovar vários lançamentos (exigiria duplicar a linha do documento ou sobrescrever `lancamento_id`), além de status (SUGERIDO/CONFIRMADO/REJEITADO), origem do vínculo, confiança, evidência, responsável e histórico de auditoria sem alterar o documento original. É a lacuna L1 da E5.3, reformulada: **não é uma limitação de UNIQUE, é uma limitação de rastreabilidade e cardinalidade N:N**.

## 4. Estrutura atual de `anexos`

| Aspecto | Estado |
|---------|--------|
| PK | `id uuid` |
| Condomínio | `condominio_id not null → condominios(id) on delete cascade` |
| Relações | `documento_id → documentos on delete cascade`, `lancamento_id → lancamentos on delete cascade`, `fonte_id not null → fontes_importacao` |
| Comprovante | pagina, rotulo, hash_sha256 (not null), caminho (not null) |
| Status | `status_anexo` = sugerido / vinculado / rejeitado |
| Liberação leitor | `liberado_para_leitor boolean default false`, liberado_em, liberado_por |
| Índices | `ix_anexos_lancamento`, `ix_anexos_por_condominio` |
| RLS | `enable` + `force`; revoke triplo; policies próprias |

`anexos` já é o padrão de "vínculo com status e liberação" — serve de inspiração para o modelo novo.

## 5. Estrutura atual de `lancamentos`

Fonte: `20261111000700_fase0_lancamentos.sql`.

| Aspecto | Estado |
|---------|--------|
| PK | `id uuid` |
| Condomínio | `condominio_id not null → condominios(id) on delete cascade` |
| Outros FKs | competencia_id, fundo_id, unidade_id, fonte_id, estornado_por_lancamento_id |
| Unicidade | `lancamentos_chave_unica (condominio_id, chave_natural)`, `lancamentos_posicao_unica (condominio_id, fonte_id, linha_origem, numero_ocorrencia)` |
| Check | `valor >= 0` |
| Índices | 6 índices (competência/fundo, unidade, data, classificação, grupo transferência, origem) |

Lançamentos **não têm coluna de documento** — a relação é feita de `documentos` → `lancamentos`, confirmando que a tabela N:N é o caminho correto.

## 6. Buckets e policies de Storage

| Bucket | Tamanho | Formatos | Acesso |
|--------|---------|----------|--------|
| `documentos` | 20 MB | PDF, XLS, XLSX, CSV | select/insert só auditor do próprio condomínio (prefixo do caminho); sem UPDATE/DELETE |
| `anexos` | 25 MB | PDF e imagens | leitura via `fn_anexo_acessivel(name)`; liberação individual; bloqueado por padrão |

Caminho determinístico: `{condominio}/{AAAA-MM}/{tipo}/{sha256}.{ext}` — o hash no nome garante dedup natural; reenviar o mesmo arquivo não cria novo objeto.

**Não ampliar permissões de Storage sem justificativa documentada** (restrição da E5.4). A nova tabela de vínculo só registra metadados — não muda policies.

## 7. RPCs e funções relacionadas

| Função | Finalidade | Reuso |
|--------|-----------|-------|
| `fn_listar_tipos_envio` | Lista tipos do catálogo | Sim (tipos de documento) |
| `fn_consultar_envio_documento` | Consulta situação do envio | Sim |
| `fn_registrar_envio_documento` | Registra envio com hash/caminho/dedup | Sim (anexar documento) |
| `fn_gerar_url_anexo` | URL assinada curta | Sim (visualizar) |
| `fn_anexo_acessivel` / `fn_liberar_anexo_para_leitor` | Controle de acesso | Sim |
| `fn_auditoria_tecnica()` | Trigger de escritas (jsonb antes/depois) | Sim (histórico) |
| `fn_consultar_contas_mapeadas` | Contas reconhecidas (B.2B) | Indireto |

## 8. Esclarecimento da contagem de decisões humanas (seção 9 do enunciado)

Havia aparente duplicação entre 37 (E5.2D), 11 (E5.2F) e DEC-07. **Não são decisões novas** — são as mesmas situações em dois formatos:

| Conjunto | Quantidade | Identificadores | Relação |
|----------|-----------:|-----------------|---------|
| **E5.2D** (JSON) | 37 | 33 × `DEC-COD-*` + 3 × `DEC-TRF-*` + 1 × `DEC-FUNDO-BENF` | Registros originais |
| **E5.2F** (dossiê) | 11 | `DEC-01` … `DEC-11` | **Agrupamentos/renomeações** dos 37, não novos |

Mapeamento dos agrupamentos:
- DEC-01 = DEC-COD-1050 · DEC-02 = DEC-COD-1561 · DEC-03 = DEC-COD-1562/1564/1592
- DEC-04 = DEC-COD-1052 + DEC-COD-1642 · DEC-05 = DEC-COD-1010 + DEC-COD-1643 · DEC-06 = DEC-COD-1723
- **DEC-07 = DEC-TRF-01** (isenção R$ 800,19) · DEC-08 = DEC-TRF-02 · DEC-09 = DEC-TRF-03
- DEC-10 = DEC-FUNDO-BENF · DEC-11 = os 28 `DEC-COD-*` restantes

**DEC-07 NÃO existe na proposta E5.2D** (que usa `DEC-TRF-01`) — é o mesmo caso renomeado no dossiê E5.2F. Todas permanecem `AGUARDANDO DECISAO`. Nenhuma foi duplicada ou alterada; **DEC-07 continua pendente**.

## 9. Compatibilidade (seção 7 do enunciado)

| Verificação | Resultado |
|-------------|-----------|
| Preserva documentos cadastrados | Sim (tabela nova, sem ALTER em `documentos`) |
| Preserva anexos existentes | Sim |
| Não altera lançamentos | Sim (nenhuma coluna nova em `lancamentos`) |
| Não interfere no importador | Sim (importador usa `documentos`/`fontes_importacao` inalterados) |
| Não altera classificações | Sim |
| Não interfere nas RPCs existentes | Sim (novas RPCs são aditivas) |
| Dados históricos | Compatível — `documentos.lancamento_id` existente continua funcionando; a nova tabela é complementar |

## 10. Riscos de segurança identificados

| Risco | Mitigação |
|-------|-----------|
| Vínculo entre condomínios diferentes | constraint composta/FK composta `(condominio_id, documento_id)` e `(condominio_id, lancamento_id)` + validação explícita na RPC |
| Leitor acessar documento privado | RLS na nova tabela + policies de Storage inalteradas + URL assinada por `fn_gerar_url_anexo` |
| Exclusão de documento com vínculos | `on delete cascade` na nova tabela **ou** `restrict` + status `rejeitado` (a decidir no modelo) |
| Auditoria insuficiente | trigger `fn_auditoria_tecnica` estendido com lista positiva de campos |
| Ampliação indevida de Storage | **Nenhuma** alteração de policies proposta |

## 11. Complementação — conceito do Extrato Consolidado (E5.4 P1)

### 11.1 A aba EXTRATO não é uma reprodução do extrato bancário

O Extrato do ANPEREZ Condomínios deve ser o **extrato consolidado pelo aplicativo**, com informações suficientes para síndico e auditor compreenderem cada movimentação:

| Campo | Origem |
|-------|--------|
| Data | Extrato original (preservado) |
| Histórico original | Extrato original (preservado) |
| Conta bancária | Metadados do extrato / fonte |
| Código da conta | Extrato original |
| Descrição da conta | Extrato original |
| Débito/crédito | Extrato original |
| Valor | Extrato original |
| Saldo | Extrato original |
| **Classificação original da administradora** | Documentos/extrato — preservada e identificável |
| **Classificação analítica do aplicativo** | Reconhecedor multicamadas (E5.2E) — separada |
| **Documentos vinculados** | Nova tabela `documento_lancamento` |
| **Evidências** | Camada de evidências (E5.3) |
| **Alertas e possíveis não conformidades** | Análise de não conformidade (seção 11.3) |

### 11.2 Separação obrigatória de três conceitos

| Conceito | Natureza | Regra |
|----------|----------|-------|
| **A. Classificação da administradora** | Informação original recebida | Preservada, nunca substituída |
| **B. Classificação analítica do aplicativo** | Interpretação fundamentada (situação + evidências próprias) | Registrada separadamente |
| **C. Resultado da auditoria** | Conclusão humana ou situação de análise | Não modifica retroativamente a informação original |

Uma sugestão do aplicativo **jamais** substitui automaticamente a classificação da administradora.

### 11.3 Possíveis não conformidades — tratamento cauteloso

O sistema deve identificar situações merecedoras de análise: despesa em conta aparentemente inadequada; receita em rubrica incompatível com histórico; movimentação lançada inicialmente em conta geral; estorno posterior; relançamento em outra conta; reclassificação após solicitação; divergência histórico/documento/classificação; repetição de erros.

**Regra crítica:** divergência **não significa erro**. É comum a administradora lançar inicialmente na conta Condomínio e, depois de solicitação do síndico/auditor, estornar e relançar na conta específica. O aplicativo deve reconhecer isso como **possível sequência de reclassificação**, **sem** classificar o primeiro lançamento como erro definitivo.

Mecanismo de análise de estornos/relançamentos: valores iguais ou compatíveis, datas próximas, histórico semelhante, mesmo fornecedor, contas de origem/destino, débito/crédito correspondentes, documentos associados, sequência cronológica. Resultado = **hipótese fundamentada**, com evidências e grau de certeza **qualitativo** (não probabilístico), sem associação definitiva por coincidência de valores.

### 11.4 Relatório de não conformidades (a especificar na implementação)

Situações: POSSÍVEL NÃO CONFORMIDADE · EM ANÁLISE · NÃO CONFIRMADA · CONFIRMADA · REGULARIZADA PELA ADMINISTRADORA · RECLASSIFICAÇÃO IDENTIFICADA. **Não confundir** regularização pela administradora com correção feita pelo aplicativo.

### 11.5 Destaques visuais e acessibilidade

Notação visual consistente (negrito, cor, ícone, indicador de pendência) com legenda clara, sem transmitir "erro confirmado" quando houver apenas suspeita. Acessível em dispositivos móveis; clique na movimentação abre as evidências.

### 11.6 Regra de preservação

O aplicativo não altera histórico original, não substitui classificação da administradora, não exclui lançamentos, não oculta estornos e não reescreve movimentações para conciliação artificial. Todas as análises são registradas separadamente com rastreabilidade.

### 11.7 Integração com a P1

As evidências documentais da tabela `documento_lancamento` fundamentam **tanto** a identificação de documentos **quanto** a análise de classificação e não conformidade. A interface do Extrato é **fase separada** — a P1 entrega apenas o núcleo de dados (tabela + RPCs), sem ampliar escopo sem avaliação de impactos.

---

## 12. Ressalvas anteriores — resolução

| # | Ressalva | Resolução |
|---|----------|-----------|
| 1 | Suposta unicidade de `documentos.lancamento_id` | **Corrigida:** não há UNIQUE; é apenas índice. Tabela N:N justificada por rastreabilidade/cardinalidade, não por unicidade (seção 3) |
| 2 | Estratégia definitiva anti-cross-tenant | **FK composta** `(id, condominio_id)` nas tabelas pai + FKs compostas na tabela nova; precedente em `fontes_importacao` (seção 1.2 do modelo) |
| 3 | Integridade das novas relações no banco | FKs com `on delete cascade`, UNIQUE do vínculo, CHECKs de enum, RLS force, trigger de auditoria, validação na RPC (seção 5 do modelo) |

## 13. Confirmação

Nenhuma implementação, migration, SQL, escrita em banco, alteração de Storage, envio de documento, carga, commit, push ou deploy foi realizado. Nenhum arquivo existente foi removido ou reorganizado.
