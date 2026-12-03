# RELATORIO — AUDITORIA DA ARQUITETURA ATUAL (FASE E5.3)

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.3 — Especificação da Central de Documentos, Evidências e Inteligência Autônoma  
**Data:** 23/11/2026  
**Modo:** exclusivamente análise e planejamento. **NENHUMA implementação.**  

---

## 1. Escopo

Auditar a arquitetura existente (frontend, tabelas, Storage, RLS, migrations, importador, reconhecedor multicamadas, aba Contas Mapeadas) para especificar duas novas capacidades:

1. Central de Documentos e Comprovantes.
2. Histórico de Evidências e Inteligência de Classificação.

Esta fase **não implementa nada**. Nenhuma migration, SQL, escrita em banco, alteração de código, commit ou deploy foi realizado.

---

## 2. Estado do repositório (ETAPA ZERO)

| Item | Valor |
|------|-------|
| Diretório canônico | `G:\Anperez_Condominios` |
| Branch / HEAD | `main` / `dbb4343` |
| Remote origin | `https://github.com/andreperez27/Anperez_condominios.git` |
| Entradas no `git status` | 132 (todas preservadas) |
| Migrations | 50 arquivos |
| Relatórios E5.2A-F | Presentes |
| Dossiê E5.2F | Presente (11 decisões pendentes) |

---

## 3. Estruturas existentes identificadas

### 3.1 Tabelas de documentos (reutilizáveis)

| Tabela | Campos-chave | Finalidade |
|--------|-------------|------------|
| `public.documentos` | id, condominio_id, tipo (`tipo_documento`), titulo, numero, fornecedor, cnpj, data_documento, valor, competencia_id, **lancamento_id**, fonte_id, hash_sha256, caminho | Cadastro de documentos com vínculo opcional a lançamento |
| `public.anexos` | id, condominio_id, documento_id, **lancamento_id**, fonte_id, pagina, rotulo, hash_sha256, caminho, status (`sugerido`/`vinculado`/`rejeitado`), liberado_para_leitor | Comprovantes escaneados, vinculados a documento e/ou lançamento |
| `public.fontes_importacao` | condominio_id, nome_arquivo, hash_sha256, layout, tipo_envio, caminho_storage, versao, status | Arquivos de origem recebidos |

**Relações já existentes:** `documentos.lancamento_id → lancamentos`, `anexos.lancamento_id → lancamentos`, `anexos.documento_id → documentos`.
**Um documento pode comprovar vários lançamentos?** A coluna `lancamentos_id` em `documentos` é **única** (1:1). Para N:N é necessária tabela de vínculo — lacuna identificada.

### 3.2 Enum `tipo_documento` (reutilizável)

`nota_fiscal`, `boleto`, `comprovante`, `contrato`, `ata`, `anexo`, `outro` — cobre todos os tipos pedidos na especificação (NF, recibo, comprovante, boleto, contrato, ata, outros). Recibo pode usar `comprovante`. Ordem de serviço pode usar `outro` ou novo valor (a decidir).

### 3.3 Storage (reutilizável)

| Bucket | Conteúdo | Policies |
|--------|----------|----------|
| `documentos` | PDF/XLS/XLSX/CSV, 20 MB, privado | select/insert apenas **auditor do próprio condomínio** (prefixo do caminho = condomínio); **sem UPDATE/DELETE** (versão 2 = objeto novo) |
| `anexos` | Comprovantes escaneados, 25 MB, privado | leitura via `fn_anexo_acessivel(name)`; bloqueado por padrão para o leitor; liberação individual pelo auditor |

Caminho determinístico: `{condominio}/{AAAA-MM}/{tipo}/{sha256}.{ext}` — o nome do objeto é o hash (dedup natural).

### 3.4 RPCs existentes (reutilizáveis)

| RPC | Finalidade |
|-----|------------|
| `fn_listar_tipos_envio(p_condominio_id)` | Lista tipos do catálogo |
| `fn_consultar_envio_documento(...)` | Consulta situação do envio (nao_enviado/duplicata/versao_n) |
| `fn_registrar_envio_documento(...)` | Registra envio com hash, tamanho, caminho determinístico, dedup atômico |
| `fn_liberar_anexo_para_leitor` / `fn_anexo_acessivel` | Controle de acesso a anexos |
| `fn_gerar_url_anexo` | URL assinada de curta duração |
| `fn_consultar_contas_mapeadas` (B.2B) | Base para "contas já reconhecidas" |

Todas com `revoke` triplo + `grant execute to authenticated`, owner `app_owner`.

### 3.5 Auditoria (base para Histórico de Evidências)

| Tabela | Campos | Uso |
|--------|--------|-----|
| `auditoria_tecnica` | operacao (insert/update/delete), tabela, entidade_id, antes/depois (jsonb), txid, origem (rpc/direto/sistema), rpc_nome | Trilha técnica automática por trigger |
| `auditoria_log` | entidade, acao, antes/depois, usuario_id, txid | Trilha semântica (decisões humanas) |

A correlação por `txid` permite reconstruir "quem decidiu o quê, quando, e em qual transação".

### 3.6 RLS e isolamento

- Todas as tabelas de negócio: `enable` + `force row level security`, `revoke` triplo.
- Filtro de tenant explícito em funções/views por `fn_papeis_do_usuario`, `fn_e_membro`, `fn_condominios_do_usuario`.
- Storage: prefixo do caminho = condomínio do usuário.
- Papel `sindico` já existe em `membros` e é usado em policies (leitura nominal, contestação, anexos).

### 3.7 Importador e reconhecimento (reutilizáveis)

| Módulo | Reuso para E5.3 |
|--------|-----------------|
| `scripts/importador/reconhecimento_multicamadas.py` | Motor de 5 camadas (código, descrição, histórico, contexto, resultado) — base para "inteligência de classificação" |
| `scripts/importador/reconhecimento.py` | Regras determinísticas (código exato, alias, prefixo) |
| `scripts/importador/carregar_referencias.py` | Carrega fundos/rubricas/aliases/contas do seed |
| `scripts/importador/parsers/*` | Extração de extrato, balancete, caixa local, planilha-resumo, BTG |
| `scripts/importador/gerar_pacote_carga_e5_2e.py` | Pacote derivado com duas confianças separadas |

### 3.8 Frontend (reutilizável)

| Componente | Reuso |
|------------|-------|
| `features/contas/ContasMapeadas.jsx` + `useContasMapeadas.js` | Padrão de tela administrativa com RPCs; base para "central" |
| `components/envio/PainelEnvioDocumentos.jsx` | Já faz upload, SHA-256 no navegador, progresso, validação de tipo/tamanho |
| `lib/uploadObjeto.js`, `lib/envioDocumentos.js` | Upload e hash reutilizáveis |
| `lib/api.js` | `lerView`/`chamarRpc` com mensagens neutras (403/404 indistinguíveis) |
| `features/importacao/ImportacaoExtrato.jsx` | Padrão de conferência antes de gravar |
| `leitorExtrato.js` | Leitura de extrato no navegador (padrão para detecção de NF no histórico) |

---

## 4. Lacunas identificadas (novas estruturas necessárias)

| # | Lacuna | Impacto |
|---|--------|---------|
| L1 | `documentos.lancamento_id` é 1:1 — não permite um documento comprovar vários lançamentos nem vários documentos por lançamento de forma rastreável | Tabela de vínculo N:N necessária |
| L2 | Sem tabela de **gestões do síndico** (nome, início, fim, ata de eleição) | Regra de isenção DEC-07 não pode ser validada |
| L3 | Sem extração automática de referência de NF no histórico (`NF00244/25`) | Botão VISUALIZAR/ANEXAR DOCUMENTO inexistente |
| L4 | Sem tabela de **evidências por classificação** (origem de cada informação) | Histórico de evidências precisa ser montado ad-hoc |
| L5 | Sem tabela de **regras aprendidas com decisões humanas** com escopo/abrangência/reversão | Sugestões não viram regras validadas de forma auditável |
| L6 | `tipo_documento` não tem valor específico para "ordem de serviço" (usa `outro`) | Decisão: adicionar valor ou usar `outro` |
| L7 | Sem vínculo entre gestão e vigência de documentos | Reutilização mensal da ata não implementada |

---

## 5. Impactos na arquitetura atual

| Área | Impacto |
|------|---------|
| **Tabelas** | +3 a 5 novas (vinculo documento-lançamento, gestões, documentos_gestao, evidencias_classificacao, regras_humanas) — NENHUMA duplica as existentes |
| **Storage** | Reutiliza buckets `documentos`/`anexos`; pode exigir ALTER para permitir imagens (JPEG/PNG) — a decidir |
| **RPCs** | +5 a 8 novas (vincular documento, buscar documento por referência, listar evidências, gestão vigente, aprovar/rejeitar decisão, reverter decisão) |
| **RLS** | Todas as novas com `enable` + `force`, revoke triplo, filtro por condomínio |
| **Frontend** | Nova aba/rota "Central de Documentos" e painel de evidências no Extrato Analítico; reutiliza padrões de ContasMapeadas e PainelEnvio |
| **Importador** | Reconhecedor multicamadas passa a consultar documentos/gestões como fontes adicionais de evidência (sem alterar classificações originais) |
| **Auditoria** | Reusa `auditoria_tecnica` + `auditoria_log`; decisões humanas geram registros semânticos |

---

## 6. Princípio de independência do mapa da administradora (diretriz 2)

A especificação das novas capacidades **não pode** depender do mapa de contas da administradora como fonte única. O reconhecimento deve combinar:

1. Código da movimentação (camada 1 — quando validado).
2. Descrição/histórico bancário (camadas 2 e 3).
3. Aliases e contas reconhecidas (B.2A/B.2B + feedback humano).
4. Fornecedores e prestadores (novo: vínculo com documentos).
5. Notas fiscais e comprovantes (nova Central).
6. Balancetes e documentos históricos (já no Storage).
7. Padrões de movimentações anteriores (reconhecedor multicamadas).
8. Decisões humanas confirmadas (nova tabela de regras humanas).

O mapa da administradora (`contas_origem`, seed) será **fonte complementar**, não autoridade. Quando não houver evidência suficiente: identificação pendente, sem inventar classificação — exatamente o comportamento já implementado na E5.2E (0 RECONHECIDO, 0 elegíveis).

---

## 7. Classificação da auditoria: APROVADA

A arquitetura atual foi integralmente examinada. As funcionalidades reutilizáveis foram identificadas (seção 3) e as lacunas mapeadas (seção 4). Nenhuma estrutura duplicada será proposta — as especificações seguintes (Central de Documentos, Histórico de Evidências, Gestões) apoiam-se no que já existe.

**Confirmação:** nenhuma implementação, escrita em banco, migration, SQL, commit ou deploy foi realizado nesta fase.
