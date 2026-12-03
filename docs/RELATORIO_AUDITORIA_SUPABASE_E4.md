# RELATORIO TECNICO — AUDITORIA ESTRUTURAL DO SUPABASE (E4)

**Projeto:** ANPEREZ Condomínios  
**Fase:** E4 — Auditoria estrutural do Supabase e plano para o primeiro Dashboard remoto  
**Data:** 23/11/2026  
**Modo:** exclusivo de auditoria, analise e planejamento. SOMENTE leitura.  
**Classificacao final:** APROVADA COM RESSALVAS  
**Nenhuma alteracao remota foi realizada.** Confirmado no item 12.

---

## 1. Escopo e metodologia

### 1.1 Escopo

A E4 tem como objetivo executar uma auditoria tecnica completa do Supabase do projeto ANPEREZ Condomínios, identificando:

- o estado atual do banco remoto (`aejuoiwxzzsxmhhizwau`);
- as migrations pendentes e aplicadas;
- as tabelas, views, RPCs e permissoes existentes;
- o minimo necessario para o primeiro Dashboard financeiro funcionar no remoto, inicialmente para o Residencial Quinta da Niágara;
- o caminho mais curto e seguro para colocar o primeiro Dashboard em producao.

Esta fase **nao implementa nenhuma alteracao**. Nenhum SQL de escrita, migration, deploy, commit ou push foi executado.

### 1.2 Metodologia

- Leitura somente de arquivos versionados e de trabalho (migrations, seed, docs, codigo frontend, relatorios anteriores).
- Analise de relatorios anteriores (E1, E2, E3, E3.1, E3.2, E3.3 e relatorio de reorientacao arquitetural).
- Conferencia de assinaturas de RPCs e views usadas pelo codigo do Dashboard publicado.
- Nao houve conexao com o banco remoto (nao ha token de acesso disponível e a E4 o proibe expressamente).
- Nao houve teste invasivo, modificacao de policies, criacao de usuarios ou convites.

---

## 2. Ambiente investigado

### 2.1 Identificacao do diretorio e do repositorio

| Item | Valor |
|------|-------|
| Diretorio de trabalho | `G:\Anperez_Condominios` |
| Repositorio Git | Sim (branch `main`) |
| HEAD local (G:) | `dbb4343` — "diario: auditoria de seguranca do git (3 etapas, somente leitura) - relatorio entregue, aguardando autorizacao" |
| Remote origin | `https://github.com/andreperez27/Anperez_condominios.git` (repositorio PUBLICO antigo) |
| Ultimo commit publicado (Pages) | `13d9acf4` — "Publicar build e7640b2..." (2026-11-22 22:59Z) |
| Alteracoes no working tree (G:) | 44 entradas (42 modificadas/novas + 2 pastas novas), todas das fases B.2A-B.2D, CI e documentacao |

### 2.2 Projeto Supabase associado

| Item | Valor |
|------|-------|
| Project ref remoto | `aejuoiwxzzsxmhhizwau` |
| URL remota | `https://aejuoiwxzzsxmhhizwau.supabase.co` |
| project_id local (config.toml) | `anperez_condominios` (identificador LOCAL dos containers Docker; NAO e o project ref remoto) |
| Versao Postgres local | 17.6 (Supabase CLI 2.107.0) |

### 2.3 Ambiente local vs producao

| Item | Ambiente local | Producao (Pages) |
|------|---------------|------------------|
| Backend | Supabase local via Docker (porta 54321 API, 54322 DB) | Supabase remoto hospedado (`aejuoiwxzzsxmhhizwau`) |
| Frontend | `http://localhost:3000/` (Vite) | `https://andreperez27.github.io/anperez_condominios/` |
| Dados | Seed fictício (zero dado real) | Estrutura sem dados financeiros (0 lancamentos, 0 documentos) |
| Build publicado | Nao aplica | Commit `e7640b2` (E3 — somente E1/E2; B.2A-B.2D fora) |

### 2.4 Divergencia entre as duas copias do repositorio

Existem duas copias de trabalho:

1. **`G:\Anperez_Condominios`** (esta copia de auditoria): HEAD `dbb4343`, remote publico `Anperez_condominios.git`, NAO tem os 3 commits E1-E3.
2. **Copia canônica** (`C:\Users\andre\AppData\Local\Temp\opencode\higienizacao\fase13_1_sanitizacao`): HEAD `e7640b2` (E3), remote dev `anperez_condominios_dev.git`, TEM os 3 commits E1-E3 (`f561c22`, `0fd9c97`, `e7640b2`).

As copias divergem: historicos diferentes, nao sao simplesmente ahead/behind. O relatorio de reorientacao arquitetural classifica `G:` como "repositorio publico original, preservado/arquivado" e a worktree de higienizacao como "linha de trabalho oficial". Esta E4 foi executada sobre `G:`.

### 2.5 Divergencias entre arquivos locais, migrations versionadas e estado remoto

- O remoto tem **48 migrations aplicadas** (ultima `20261117010000`), conforme relatorio E3.3.
- Localmente existem **50 migrations**: 48 rastreadas (mesmo intervalo do remoto: `20261111000100` a `20261117010000`) + 2 nao rastreadas (novas, `20261121140000` e `20261121150000`).
- O remoto NAO recebeu as 2 migrations novas nem quaisquer migrations posteriores a `20261117010000`.

---

## 3. Auditoria das migrations

### 3.1 Quantidade total

Existem **50 arquivos de migration** em `supabase/migrations/`:

- **48 rastreadas (tracked)**: de `20261111000100_fase0_enums.sql` a `20261117010000_fase0_btg_historico_saldo_repetido.sql`.
- **2 nao rastreadas (untracked, novas na working tree)**:
  - `20261121140000_contas_mapeadas_modelo.sql` (etapa B.2A)
  - `20261121150000_contas_mapeadas_rpcs.sql` (etapa B.2B)

Ordem logica das 48 rastreadas (por dependencia de criacao):

| # | Migration | Finalidade resumida |
|---|-----------|---------------------|
| 00100 | `20261111000100_fase0_enums.sql` | Enums base |
| 00200 | `20261111000200_fase0_condominios_perfis_membros.sql` | Condominios, perfis, membros; roles app_owner/app_importador |
| 00250 | `20261111000250_fase0_helpers_revocacao.sql` | Helpers de revogacao dinamica |
| 00260 | `20261111000260_fase0_helper_usuario.sql` | fn_usuario_atual() |
| 00300 | `20261111000300_fase0_unidades.sql` | Unidades |
| 00400 | `20261111000400_fase0_competencias_status.sql` | Competencias e status por fonte |
| 00500 | `20261111000500_fase0_fundos_rubricas_aliases.sql` | Fundos, rubricas, aliases |
| 00600 | `20261111000600_fase0_fontes_importacao_staging.sql` | Fontes importacao e staging |
| 00700 | `20261111000700_fase0_lancamentos.sql` | Lancamentos (tabela central) |
| 00800 | `20261111000800_fase0_transferencias_duplicatas.sql` | Transferencias internas e duplicatas |
| 00900 | `20261111000900_fase0_conciliacao_documentos.sql` | Conciliacao e documentos |
| 01000 | `20261111001000_fase0_pendencias_auditoria.sql` | Pendencias e auditoria |
| 01100 | `20261111001100_fase0_serie_historica.sql` | Serie historica resumo |
| 01200 | `20261111001200_fase0_papeis_rls_grants.sql` | Papéis, RLS, grants, funcoes de papel |
| 01300 | `20261111001300_fase0_views_agregadas.sql` | Views agregadas base |
| 01400 | `20261111001400_fase0_rpcs.sql` | RPCs privilegiadas (inclui fn_resumo) |
| 01500 | `20261111001500_fase0_storage_buckets.sql` | Storage buckets |
| 01600 | `20261111001600_fase0_lista_grants_permitidos.sql` | Lista de grants permitidos |
| 01700 | `20261112001700_fase0_rpc_permissao.sql` | RPC de permissao |
| 01800 | `20261112001800_fase0_views_limiar.sql` | Views com limiar de agregacao |
| 01900 | `20261112001900_fase0_revoga_grants_permitidos.sql` | Revocacao de grants |
| 02000 | `20261113002000_fase0_rls_pendencias.sql` | RLS pendencias |
| 02100 | `20261113002100_fase0_agregados_coalesce.sql` | Agregados com coalesce |
| 02200 | `20261113002200_fase0_storage_policy_update.sql` | Policy storage |
| 02300 | `20261113002300_fase0_storage_privilegios_anon.sql` | Privilegios storage anon |
| 02400 | `20261113002400_fase0_storage_privilegios_anon_buckets.sql` | Privilegios storage buckets |
| 02450 | `20261113002450_fase0_default_privileges_public.sql` | Default privileges public |
| 02500 | `20261113002500_fase0_integridade_tenant_rpcs.sql` | Integridade tenant RPCs |
| 02550 | `20261113002550_fase0_privilegios_app_owner.sql` | Privilegios app_owner |
| 02600 | `20261113002600_fase0_conciliacao_criterios.sql` | Criterios de conciliacao |
| 02650 | `20261113002650_fase0_auditoria_hibrida.sql` | Auditoria hibrida |
| 02700 | `20261114002700_fase0_estado_competencia.sql` | Estado competencia + v_conciliacao_detalhe |
| 02800 | `20261114002800_fase0_v_meus_condominios.sql` | View meus condominios |
| 02900 | `20261114002900_fase0_v_conciliacao_leitura.sql` | View conciliacao leitura |
| 03000 | `20261114003000_fase0_catalogo_granularidade.sql` | Catalogo granularidade |
| 03010 | `20261114003010_fase0_inicializa_visibilidade.sql` | Inicializa visibilidade |
| 03100 | `20261115003100_fase0_saldos_fundos_competencia.sql` | Saldos fundos competencia |
| 03200 | `20261115003200_fase0_caixa_local.sql` | Caixa local + v_caixa_local |
| 03300 | `20261115003300_fase0_composicao_balancete.sql` | Composicao balancete + v_balancete_composicao |
| 03400 | `20261115003400_fase0_fundo_origem_aplicacao.sql` | Fundo origem aplicacao |
| 03500 | `20261115003500_fase0_aplicacao_financeira.sql` | Aplicacao financeira + v_saldos_aplicacoes/v_saldos_fundos_competencia |
| 03600 | `20261115003600_fase0_documentos_competencia.sql` | Documentos competencia + v_documentos_competencia |
| 10000 | `20261115010000_fase0_enum_status_recebido_recusado.sql` | Enum status recebido/recusado |
| 10100 | `20261115010100_fase0_documentos_bucket.sql` | Bucket documentos |
| 10200 | `20261115010200_fase0_fontes_importacao_envio.sql` | Fontes importacao envio |
| 10300 | `20261115010300_fase0_rpc_envio_documento.sql` | RPC envio documento |
| 10400 | `20261115010400_fase0_view_documentos_competencia.sql` | View documentos competencia |
| 17000 | `20261117010000_fase0_btg_historico_saldo_repetido.sql` | BTG historico saldo repetido + v_saldos_aplicacoes estendida |

### 3.2 Migrations aplicadas remotamente

Conforme o relatorio E3.3 (item "Backend remoto e dependencias"), o remoto tem **48 migrations aplicadas**, com a ultima sendo `20261117010000`. Isso corresponde exatamente ao conjunto das 48 migrations rastreadas localmente.

### 3.3 Migrations pendentes (nao aplicadas no remoto)

As 2 migrations nao rastreadas na working tree de G: **nao estao aplicadas no remoto**:

| Migration | Etapa | Existe localmente? | Aplicada no remoto? |
|-----------|-------|--------------------|---------------------|
| `20261121140000_contas_mapeadas_modelo.sql` | B.2A (modelo contas mapeadas) | SIM (untracked) | NAO |
| `20261121150000_contas_mapeadas_rpcs.sql` | B.2B (RPCs contas mapeadas) | SIM (untracked) | NAO |

### 3.4 As 4 migrations mencionadas na E4

A E4 pede confirmacao do estado de 4 migrations previamente identificadas como pendentes:

| Migration | Estado atual (G:) | Observacao |
|-----------|-------------------|------------|
| `20261118120000` | **NAO EXISTE** como arquivo local (nem tracked, nem untracked) | Nao foi criada. Nao consta na lista de 50 migrations locais. |
| `20261121130000` | **NAO EXISTE** como arquivo local (nem tracked, nem untracked) | Nao foi criada. Nao consta na lista de 50 migrations locais. |
| `20261121140000` | EXISTE (untracked, nova) | `contas_mapeadas_modelo.sql` — B.2A. Cria `contas_origem_identificacao`, colunas em `contas_origem`, enum `tipo_conta_origem`/`status_identificacao_conta`, funcao normalizacao, RLS FORCE, revoke triplo. |
| `20261121150000` | EXISTE (untracked, nova) | `contas_mapeadas_rpcs.sql` — B.2B. RPCs `fn_consultar_contas_mapeadas`, `fn_consultar_identificacoes_pendentes`, `fn_criar_conta_mapeada`, `fn_editar_conta_mapeada`, `fn_renomear_conta_mapeada`, `fn_desativar_conta_mapeada`, `fn_adicionar_identificacao_conta`, `fn_adicionar_apelido_conta`, `fn_desativar_identificacao_conta`, `fn_reativar_identificacao_conta`, `fn_registrar_identificacao_pendente`, `fn_associar_identificacao_pendente`, plus `fn_auditoria_tecnica` trigger. |

Conclusao: apenas 2 das 4 migrations mencionadas existem como arquivos. As outras 2 (`20261118120000` e `20261121130000`) **nao foram criadas** — ou foram planejadas e abandonadas, ou existem apenas na copia canônica (nao verificada nesta E4). Nenhuma delas esta aplicada no remoto.

### 3.5 Dependencias entre migrations

- `fn_resumo` (01400_rpcs) depende de `fn_usuario_atual` (00260) e das funcoes de papel (01200).
- As views com gate de granularidade (01800_views_limiar) dependem de `fn_papeis_do_usuario` (01200).
- `v_saldos_aplicacoes` e `v_saldos_fundos_competencia` (03500_aplicacao_financeira) dependem de `fundos` (00500) e `lancamentos` (00700).
- `v_conciliacao_detalhe` (02700_estado_competencia) depende de `conciliacoes` (00900) e `fundos` (00500).
- `v_documentos_competencia` (10400_view_documentos_competencia) depende de `documentos` (00900) e `competencias` (00400).
- As 2 migrations pendentes (B.2A/B.2B) dependem de `contas_origem` (00500), `condominios` (00200), `perfis` (00200), `auditoria_log` (01000) e `auditoria_tecnica` (02650).

### 3.6 Migrations que alteram tabelas financeiras, permissoes/RLS, contas mapeadas, importacao, Dashboard

- **Tabelas financeiras:** 00400, 00500, 00600, 00700, 00800, 00900, 01000, 01100, 03100, 03200, 03300, 03400, 03500, 03600, 10400, 10300, 10200, 10100, 10000.
- **Permissoes/RLS:** 01200 (papeis_rls_grants), 01300 (views_agregadas), 01500 (storage_buckets), 01600 (lista_grants_permitidos), 01700 (rpc_permissao), 01800 (views_limiar), 01900 (revoga_grants), 02000 (rls_pendencias), 02200 (storage_policy_update), 02300, 02400, 02450 (default_privileges), 02500, 02550, 02600 (auditoria_hibrida).
- **Contas mapeadas:** 20261121140000 (B.2A, modelo), 20261121150000 (B.2B, RPCs).
- **Importacao de extratos:** 00600 (staging), 00700 (lancamentos), 01000 (pendencias) — a importacao propriamente dita (parser/RPC `fn_importar_extrato_web`) NAO existe como migration; o relatorio de reorientacao cita `20261121130000` como `fn_importar_extrato_web` mas esse arquivo NAO existe.
- **Dashboard:** nao depende de migration especifica; consome views e RPC da Fase 0 (01300, 01400, 02700, 03100, 03200, 03300, 03500, 03600, 10400), todas ja aplicadas no remoto.

---

## 4. Auditoria das tabelas e estrutura financeira

O banco tem **35 tabelas**, **14 views agregadas**, **38 funções**, **53 policies RLS**, **26 enums** e **2 roles de aplicacao** (`app_owner`, `app_importador`).

### 4.1 Tabelas relevantes ao Dashboard

| Tabela | Finalidade | Estrutura principal (campos chave) | Relacionamentos | Obrigatoriedade / integridade | Vínculo condomínio | Vínculo usuário | RLS | Dashboard usa? |
|--------|-----------|-----------------------------------|-----------------|------------------------------|-------------------|-----------------|-----|----------------|
| `condominios` | Cadastro do condomínio | id, nome, cnpj, endereco, cidade, uf, ativo, criado_em | PK id | id PK, cnpj unique quando preenchido | Própria entidade | — | Sim (FORCE) | Indireto (filtro condominio_id) |
| `perfis` | Extensão de auth.users | id, nome, email, criado_em | id FK auth.users | id PK | — | id = auth.users(id) | Sim | Indireto |
| `membros` | Vínculo condomínio × pessoa × papel | id, condominio_id, perfil_id, papel, ativo, convidado_em, aceitou_em, criado_em | condominio_id → condominios, perfil_id → perfis | unique (condominio_id, perfil_id, papel) | condominio_id | perfil_id | Sim | Indireto (via fn_papeis_do_usuario) |
| `unidades` | Unidades do condomínio | id, condominio_id, numero, andar, posicao, descricao, ativa, criado_em | condominio_id → condominios | unique (condominio_id, numero) | condominio_id | — | Sim | Indireto (qtd_unidades em agregados) |
| `competencias` | Meses de referência | id, condominio_id, ano, mes, data_inicio, data_fim, fechada_em, fechada_por | condominio_id → condominios | unique (condominio_id, ano, mes) | condominio_id | — | Sim | Sim (via cobertura) |
| `status_competencia` | Status por fonte da competencia | id, competencia_id, fonte, status, observacao, atualizado_em, atualizado_por | competencia_id → competencias | unique (competencia_id, fonte) | via competencia | — | Sim | Sim (v_cobertura_competencias) |
| `fundos` | Fundos financeiros | id, condominio_id, codigo, nome, natureza, prefixo_conta, ativo, fundo_origem_id | condominio_id → condominios, fundo_origem_id → fundos | unique (condominio_id, codigo) | condominio_id | — | Sim | Sim (v_saldos_fundos_competencia) |
| `rubricas` | Taxonomia canonica de receitas/despesas | id, condominio_id, codigo, nome, natureza, fundo_padrao, unidade_de_medida, ativo, criado_em | condominio_id → condominios, fundo_padrao → fundos | unique (condominio_id, codigo) | condominio_id | — | Sim | Sim (v_balancete_composicao) |
| `rubrica_aliases` | Ponte entre taxonomias | id, rubrica_id, fonte, alias, contexto, prioridade, ativo | rubrica_id → rubricas | unique (fonte, alias, contexto) | via rubrica | — | Sim | Sim (indireto) |
| `contas_origem` | Catalogo de codigos contabeis | id, condominio_id, codigo, descricao_origem, fundo_id, rubrica_id, status, origem_sugestao, ... | condominio_id → condominios, fundo_id → fundos, rubrica_id → rubricas | unique (condominio_id, codigo) | condominio_id | — | Sim | Sim (indireto) |
| `lancamentos` | Tabela central de movimentos | id, condominio_id, competencia_id, fundo_id, unidade_id, datas, valor, tipo_movimento, historico, documento, codigo_conta, descricao_conta, fonte_id, hash_arquivo, arquivo_nome, linha_origem, ..., chave_natural, status | condominio_id → condominios, competencia_id → competencias, fundo_id → fundos, unidade_id → unidades, fonte_id → fontes_importacao, grupo_transferencia_id → grupos_transferencia | unique (condominio_id, chave_natural); check valor >= 0 | condominio_id | criado_por → perfis | Sim (FORCE) | Nao diretamente (apenas via agregados) |
| `lancamento_rubrica` | Classificacao por lancamento | lancamento_id, rubrica_id, fundo_id, status, origem, confianca, justificativa, decidido_por, decidido_em | lancamento_id → lancamentos, rubrica_id → rubricas, fundo_id → fundos | PK (lancamento_id) | via lancamento | — | Sim | Nao diretamente |
| `conciliacoes` | Resultado da conciliacao por fundo | id, condominio_id, competencia_id, fundo_id, status, saldos, diferencas, observacao, conciliado_em, conciliado_por | condominio_id → condominios, competencia_id → competencias, fundo_id → fundos | unique (competencia_id, fundo_id) | condominio_id | — | Sim | Sim (v_conciliacao_detalhe) |
| `conciliacao_detalhe` | Linha a linha da conciliacao | id, conciliacao_id, rubrica_id, alias_origem, fundo_id, lado, valor, observacao | conciliacao_id → conciliacoes, rubrica_id → rubricas, fundo_id → fundos | — | via conciliacao | — | Sim | Sim (v_conciliacao_detalhe) |
| `pendencias` | Achados e pendencias | id, condominio_id, tipo, origem, gravidade, titulo, descricao, lancamento_id, conciliacao_id, documento_id, fonte_id, competencia_id, fundo_id, unidade_id, importacao_id, duplicata_id, status, resolucao, datas | condominio_id → condominios + 9 links opcionais | — | condominio_id | criada_por → perfis | Sim | Sim (v_pendencias_resumo) |
| `pendencia_anotacoes` | Anotacoes de pendencia | id, pendencia_id, autor_id, texto, criado_em | pendencia_id → pendencias, autor_id → perfis | — | via pendencia | — | Sim | Nao |
| `fontes_importacao` | Arquivos importados | id, condominio_id, fonte, nome_arquivo, hash_sha256, layout, competencia_id, status, mensagem | condominio_id → condominios, competencia_id → competencias | unique (condominio_id, hash_sha256, layout) | condominio_id | — | Sim | Indireto |
| `importacoes` | Execucoes de importacao | id, fonte_id, iniciada_em, concluida_em, status, linhas_lidas/novas/atualizadas/rejeitadas, erro, executado_por | fonte_id → fontes_importacao, executado_por → perfis | — | via fonte | — | Sim | Nao |
| `staging_lancamentos` | Area de conferencia | id, importacao_id, fonte_id, condominio_id, competencia_ano/mes, linha_origem, dados parseados, chave_natural, status, mensagem, aprovado_em/por | importacao_id → importacoes, fonte_id → fontes_importacao, condominio_id → condominios | unique (importacao_id, chave_natural) | condominio_id | — | Sim | Nao |
| `serie_historica_resumo` | Serie historica agregada (planilha-resumo) | id, condominio_id, ano, mes, bloco, rubrica_alias, rubrica_id, fundo_id, saldos, fonte_id, linha_origem, criado_em | condominio_id → condominios, rubrica_id → rubricas, fundo_id → fundos, fonte_id → fontes_importacao | unique (condominio_id, ano, mes, bloco, rubrica_alias) | condominio_id | — | Sim | Sim (v_serie_historica) |
| `config_visibilidade` | Politica de granularidade/limiar | condominio_id, papel, granularidade_max, limiar_minimo_unidades, bloqueia_unidade | condominio_id → condominios | — | condominio_id | — | Sim | Sim (gate fn_resumo) |
| `granularidade_ordem` | Ordem de granularidade | granularidade, rank | — | — | — | — | Sim | Sim (gate fn_resumo) |
| `acesso_log` | Log de acessos/escritas | id, condominio_id, usuario_id, operacao, recurso, entidade_id, detalhes, criado_em | condominio_id → condominios, usuario_id → perfis | — | condominio_id | — | Sim | Nao |
| `auditoria_log` | Log de decisoes humanas | id, condominio_id, entidade, entidade_id, acao, antes, depois, usuario_id, criado_em | condominio_id → condominios, usuario_id → perfis | — | condominio_id | — | Sim | Nao |
| `documentos` | Documentos de origem | id, condominio_id, tipo, titulo, numero, fornecedor, cnpj, data_documento, valor, competencia_id, lancamento_id, fonte_id, hash_sha256, caminho | condominio_id → condominios, competencia_id → competencias, lancamento_id → lancamentos, fonte_id → fontes_importacao | — | condominio_id | — | Sim | Sim (v_documentos_competencia) |
| `anexos` | Comprovantes escaneados | id, condominio_id, documento_id, lancamento_id, fonte_id, pagina, rotulo, hash_sha256, caminho, status, liberado_para_leitor, liberado_em, liberado_por | condominio_id → condominios, documento_id → documentos, lancamento_id → lancamentos, fonte_id → fontes_importacao | — | condominio_id | — | Sim | Nao |
| `contas_origem_identificacao` | Identificacoes/apelidos (B.2A) | id, condominio_id, conta_origem_id, identificacao_original, codigo_original, descricao_original, apelido, chave_identificacao, status, conta_sugerida_id, confianca, ... | condominio_id → condominios, conta_origem_id → contas_origem, conta_sugerida_id → contas_origem | unique (condominio_id, chave_identificacao) | condominio_id | criado_por/atualizado_por → perfis | Sim (FORCE) | Nao (Dashboard nao usa; e B.2A/B.2B) |

Observacao: `contas_origem_identificacao` e as colunas novas de `contas_origem` (nome_padronizado, instituicao_financeira, tipo_conta, ativo, atualizado_em, atualizado_por) sao criadas pela migration B.2A (20261121140000), ainda nao aplicada no remoto.

### 4.2 Views agregadas usadas pelo Dashboard

Todas existem nas migrations rastreadas (aplicadas no remoto):

| View | Grão | Quem pode ver | Usada pelo Dashboard? |
|------|------|---------------|----------------------|
| `v_resultado_liquido` | competencia | authenticated (SELECT) | SIM (resultadoLinhas) |
| `v_serie_historica` | ano-mes × bloco × rubrica | authenticated (SELECT; gate granularidade rubrica via fn_resumo) | SIM (serie) |
| `v_pendencias_resumo` | contagem por tipo/gravidade | leitor e todos | SIM (pendencias) |
| `v_conciliacao_detalhe` | competencia × fundo | authenticated (SELECT) | SIM (conciliacoes) |
| `v_cobertura_competencias` | competencia × fonte × status | todos | SIM (cobertura) |
| `v_saldos_fundos_competencia` | competencia × fundo × escopo | authenticated (SELECT) | SIM (saldos) |
| `v_saldos_aplicacoes` | competencia × aplicacao | authenticated (SELECT) | SIM (aplicacoes) |
| `v_caixa_local` | competencia | authenticated (SELECT) | SIM (caixaLocal) |
| `v_balancete_composicao` | competencia × secao × categoria | gate granularidade rubrica (apenas auditor) | SIM (categorias, com gate) |
| `v_documentos_competencia` | competencia × tipo_documento | authenticated (SELECT) | SIM (documentos) |
| `v_resultado_bruto` | competencia (soma tudo) | todos | Nao (Dashboard usa liquido) |
| `v_resultado_liquido_por_fundo` | competencia × fundo | todos | Nao |
| `v_resumo_competencia_fundo` | competencia × fundo | leitor e todos | Nao (Dashboard usa fn_resumo) |
| `v_resumo_competencia_rubrica` | competencia × rubrica | leitor e todos | Nao |

### 4.3 Regras de integridade observadas

- `chave_natural = sha256(tupla_semantica + '#' + numero_ocorrencia)` — idempotencia e permitem duplicatas reais.
- `unique (condominio_id, chave_natural)` em lancamentos.
- `unique (condominio_id, fonte_id, linha_origem, numero_ocorrencia)` em lancamentos (trava secundaria).
- Enum `status_transferencia` NAO tem `nao_aplicavel`; lancamento sem transferencia nao tem `grupo_transferencia_id`.
- `v_resultado_bruto` soma tudo (inclusive transferencias); `v_resultado_liquido` desconta apenas transferencias confirmadas.
- Limiar minimo de agregacao (padrao 5 para leitor, 0 para auditor) aplica-se a agregados apoiados em unidade; linhas suprimidas voltam com `suprimido = true` e valores NULL.

---

## 5. Auditoria das RPCs

### 5.1 RPCs existentes localmente (migration 01400_rpcs + outras)

| RPC | Existe localmente | Existe remotamente (per E3) | Finalidade | Parametros | Retorno | Permissao execucao | Necessaria p/ Dashboard 1o? |
|-----|-------------------|----------------------------|------------|------------|---------|--------------------|-----------------------------|
| `fn_resumo` | SIM (01400) | SIM | Agregacao controlada com limiar/granularidade | p_condominio_id uuid, p_competencia_id uuid, p_granularidade text | table (creditos, debitos, qtd_lancamentos, qtd_unidades, suprimido...) | execute to authenticated (revoke triplo antes) | SIM (principal) |
| `fn_aprovar_staging` | SIM (01400) | SIM | Aprova staging → lancamentos (atomico) | p_importacao_id, p_staging_ids, p_decisoes | jsonb | execute to authenticated | Nao |
| `fn_papeis_do_usuario` | SIM (01200) | SIM | Papeis do usuario no condomínio | p_condominio_id uuid | setof papel_membro | execute to authenticated | Indireto (gate) |
| `fn_e_membro` | SIM (01200) | SIM | Boolean papel por condomínio | p_condominio_id, p_papel | boolean | execute to authenticated | Indireto |
| `fn_usuario_atual` | SIM (0260) | SIM | Extrai sub do JWT via GUC | — | uuid | — | Indireto |
| `fn_acessa_condominio` | SIM (01200) | SIM | Verifica acesso ao condomínio | p_condominio_id | boolean | — | Indireto |
| `fn_lancamentos` | SIM (01400) | SIM | Acesso ao detalhe lancamentos | ... | ... | execute to authenticated | Nao |
| `fn_classificar_lancamento` | SIM (01400) | SIM | Classifica lancamento | ... | — | execute to authenticated | Nao |
| `fn_reconciliar_competencia` | SIM (01400) | SIM | Conciliacao por fundo | p_competencia_id | — | execute to authenticated | Nao |
| `fn_confirmar_transferencia` | SIM (01400) | SIM | Confirma/rejeita transferencia | ... | — | execute to authenticated | Nao |
| `fn_decidir_duplicata` | SIM (01400) | SIM | Decide par duplicata | ... | — | execute to authenticated | Nao |
| `fn_contestar_lancamento` | SIM (01400) | SIM | Cria contestação | ... | — | execute to authenticated | Nao |
| `fn_responder_contestacao` | SIM (01400) | SIM | Auditor acolhe/rejeita | ... | — | execute to authenticated | Nao |
| `fn_liberar_anexo_para_leitor` | SIM (01400) | SIM | Libera anexo ao leitor | ... | — | execute to authenticated | Nao |
| `fn_gerar_url_anexo` | SIM (01400) | SIM | URL assinada anexo | ... | — | execute to authenticated | Nao |
| `fn_registrar_pendencia` | SIM (01400) | SIM | Cria pendencia por regra | ... | — | execute to authenticated | Nao |
| `fn_status_competencias` | SIM (01400) | SIM | Situacao por competencia/fonte | ... | ... | execute to authenticated | Nao |
| `fn_auditoria_log` / `fn_acesso_log` | SIM | SIM | Leitura de logs por funcao | ... | ... | execute to authenticated | Nao |
| `fn_revogar_tabelas_publicas` etc. | SIM (0250) | SIM | Revogacao dinamica | — | — | — | Nao |

### 5.2 RPCs ausentes no remoto (per E3.3)

Conforme E3.3, estas RPCs **nao existem no remoto**:

| RPC | Onde esta prevista | Necessaria p/ Dashboard 1o? |
|-----|-------------------|-----------------------------|
| `fn_consultar_contas_mapeadas` | 20261121150000 (B.2B, pendente) | NAO |
| `fn_importar_extrato_web` | 20261121130000 (arquivo NAO existe) | NAO |
| `fn_registrar_identificacao_pendente` | 20261121150000 (B.2B, pendente) | NAO |

### 5.3 RPCs realmente necessarias para o primeiro Dashboard

Apenas **`fn_resumo`** (chamada duas vezes: granularidade `fundo` para dados e `rubrica` como gate de acesso a categorias). Ela ja existe no remoto.

Todas as demais leituras do Dashboard sao via **views agregadas** (`lerView`), nao RPCs. As 11 views usadas pelo Dashboard ja existem no remoto (aplicadas nas 48 migrations).

**Conclusao:** o Dashboard nao depende de nenhuma RPC ausente. As migrations pendentes (B.2A/B.2B) nao sao necessarias para o primeiro Dashboard.

---

## 6. Auditoria de autenticacao e RLS

### 6.1 Estrutura de autenticacao

- Login via Supabase Auth (GoTrue). JWT com claim `sub`.
- Todos os autenticados sao o role `authenticated`; nao ha GRANT separado por papel.
- A diferenca leitor × auditor acontece **dentro** das views e funcoes, via `fn_papeis_do_usuario(p_condominio_id)` / `fn_e_membro(p_condominio_id, 'auditor')`.
- O helper `fn_usuario_atual()` le o claim `sub` do JWT via GUC de sessao (replica `auth.uid()`), porque o `search_path` local nao inclui `auth`.

### 6.2 Isolamento por condomínio

- Todas as tabelas de negocio tem `condominio_id` e `FORCE ROW LEVEL SECURITY`.
- Policies filtram por `condominio_id` avaliado contra o papel do usuario **no condomínio da própria linha**.
- `app_owner` tem `BYPASSRLS` explícito; o filtro de tenant dentro de cada funcao/view de `app_owner` e a **unica** protecao contra acesso cruzado.
- Teste de isolamento (T03): leitor do condA nao ve dados do condB — aprovado localmente.

### 6.3 Policies e permissoes

- `authenticated`: NAO tem GRANT em nenhuma tabela de detalhe. Tem GRANT SELECT em 14 views agregadas + `config_grants_permitidos`.
- `anon`: NAO tem privilégio nenhum.
- Todas as funcoes `SECURITY DEFINER`: revoke triplo (public, anon, authenticated) + grant execute to authenticated.
- Owner das funcoes/views privilegiadas = `app_owner`.
- Default privileges revogados (duas formas: global e in schema public) no bootstrap.

### 6.4 Risco de acesso cruzado

- Baixo, desde que o filtro de tenant esteja presente em todas as funcoes/views de `app_owner` (verificado nas migrations).
- Nao houve teste invasivo na E4 (proibido). Os testes locais (pgTAP + e2e) validaram isolamento.

### 6.5 Seguranca do frontend publicado

- O bundle publicado aponta para `https://aejuoiwxzzsxmhhizwau.supabase.co` com chave anon publicavel (correto, chave anon e publica por natureza).
- Nenhum segredo, service_role ou token exposto no bundle (verificado em E3.3).
- `.env.local` nao e versionado (`.gitignore`).

### 6.6 Pendencias de seguranca (nao testadas nesta E4)

- `pgaudit`: nao confirmado se disponivel no plano remoto. Sem ele, a leitura nominal do auditor nao entra no `acesso_log` (limite honesto registrado no MODELO_DADOS).
- Login remoto com credencial autorizada nao foi validado (limite registrada em E3.3).

---

## 7. Dashboard — minimo necessario (ponto mais importante da E4)

O codigo do Dashboard publicado (`front/src/features/painel/Dashboard.jsx` + hook `usePainel`) consome exatamente as seguintes superfícies de dados:

### 7.1 A. Essenciais (indispensaveis para o primeiro Dashboard funcionar)

| Dado / Estrutura | Fonte (banco) | Usado para |
|------------------|---------------|------------|
| `fn_resumo(condominio_id, null, 'fundo')` | RPC | Agregado creditos/debitos por competencia (evolucao do saldo) |
| `v_resultado_liquido` | View | Creditos, debitos, resultado, qtd_lancamentos, suprimido da competencia |
| `v_pendencias_resumo` | View | Contagem de pendencias abertas/em analise |
| `v_conciliacao_detalhe` | View | Situacao das conciliacoes por fundo, diferencas, alertas |
| `v_cobertura_competencias` | View | O que falta importar por competencia/fonte (competencia incompleta) |
| `v_saldos_fundos_competencia` | View | Saldo por fundo (saldo anterior, creditos, debitos, saldo_final) + linha total |
| `v_saldos_aplicacoes` | View | Posicao da conta de investimento (BANCO EXEMPLO) |
| `v_caixa_local` | View | Despesas locais (a comprovar) |
| `v_documentos_competencia` | View | Checklist de documentos por competencia (extrato aplicacao, status) |
| `fn_resumo(condominio_id, null, 'rubrica')` | RPC | Gate de granularidade para `acessoRubricas` (categorias) |
| `condominios` + `membros` + `perfis` | Tabelas | Identificacao do condomínio ativo e papeis do usuario (via SessaoContexto) |

Todas essas estruturas **existem no remoto** (aplicadas nas 48 migrations). Nenhuma depende das migrations pendentes B.2A/B.2B.

### 7.2 B. Complementares (melhoram, nao impedem o primeiro uso)

| Dado | Fonte | Observacao |
|------|-------|------------|
| `v_serie_historica` | View | Saldo acumulado / evolucao longa (gate granularidade rubrica; leitor recebe 0 linhas) |
| `v_balancete_composicao` | View | Despesas por categoria no grafico (gate granularidade rubrica; leitor ve AvisoAcessoRestrito) |
| `v_saldos_fundos_competencia` linha `escopo='total'` | View | Composicao do saldo total (modal) |

### 7.3 C. Futuras funcionalidades (nao pertencem ao primeiro Dashboard)

| Dado | Fonte | Observacao |
|------|-------|------------|
| Contas mapeadas / identificacoes | `contas_origem_identificacao`, `contas_origem` (B.2A) | Tela Contas Mapeadas; nao e lida pelo Dashboard |
| Importacao de extrato | `staging_lancamentos`, `fn_importar_extrato_web` (nao existe) | Tela Importacao; nao e lida pelo Dashboard |
| `fn_consultar_contas_mapeadas` | B.2B (pendente) | Tela Contas Mapeadas |

### 7.4 Pode o Dashboard funcionar sem B.2A–B.2D?

**SIM.** O Dashboard consome apenas views e `fn_resumo` da Fase 0, todas já aplicadas no remoto. As migrations pendentes (B.2A/B.2B) e a importacao inteligente (B.2D) nao sao prerequisito para o primeiro Dashboard.

### 7.5 Pode usar dados já existentes no remoto, sem nova arquitetura?

**Parcialmente.** A estrutura existe e esta vazia (0 lancamentos, 0 documentos). O remoto tem 1 condominio (provavelmente Quinta da Niágara, ja cadastrado), 1 membro, 19 contas de origem (sugeridas). Nao ha dados financeiros reais. Para exibir dados reais, e necessario importar os dados do Niágara (extratos, balancetes, caixa local) — mas isso e uma questao de **carga de dados**, nao de arquitetura. A area de conferencia (staging) ja existe no banco.

---

## 8. Primeiro carregamento dos dados do Quinta da Niágara

### 8.1 Estado atual do remoto quanto ao Niágara

- 1 condominio cadastrado (identidade do seed: UUID fixo `11111111-...` no seed local; no remoto foi cadastrado manualmente via SQL controlado, per diário).
- 0 lancamentos, 0 documentos, 0 importacoes.
- 19 contas de origem (status `sugerida`), 7 fundos, 31 rubricas, 55 aliases (configuracao do seed aplicada no remoto).
- Nenhum dado financeiro real (saldos, movimentos, inadimplencia).

### 8.2 Documentos existentes (pasta antiga, somente leitura, nao versionada)

- 18 extratos `.xls` (2025-05 a 2026-10, decisao D7: so a partir de 2025-05).
- 12 extratos `.xls` de 2023-07 a 2024-06 (layout antigo, parser lê errado — fora do escopo inicial).
- 18 balancetes PDF.
- 18 contas de despesas locais PDF (caixa local).
- 1 planilha-resumo (78 blocos, 2020-05 a 2026-10) -> serie historica agregada.
- 3 balancetes PDF avulsos (2025-01, 2025-07, 2026-04).
- `documento_criptografado.pdf` (fora por enquanto, pendencia).
- `extrato_2025-01.xlsx` (4o layout, nao lido pelo pipeline atual).

### 8.3 Estrategia de carga segura (proposta, nao executada)

Princípio: o sistema faz o maximo automaticamente e pede intervencao humana somente diante de duvida real, ambiguidade ou falta de evidencia.

1. **Preservacao dos dados originais:** staging separada de lancamentos; nada sobrescreve; arquivo original mantido fora do banco (hash + nome + linha guardados).
2. **Identificacao automática:** deteccao de layout (3 layouts extrato + balancete + caixa local + planilha-resumo); chave_natural com numero de ocorrencia para idempotencia.
3. **Classificacao com nível de confiança:** contas_origem com status `sugerida`/`confirmada`; confianca numerica; rubrica por palavra-chave/prefixo de fundo.
4. **Registros desconhecidos sem bloqueio:** codigo sem rubrica vira pendencia (`classificacao` ou `classificacao_sugerida`), linha continua processada; so erro estrutural (layout ilegível, resumo invalido) bloqueia.
5. **Prevencao de duplicidades:** chave_natural unica + trava secundaria (fonte_id, linha_origem, numero_ocorrencia); duplicatas reais sao inseridas e marcadas como candidatas, nunca descartadas em silencio.
6. **Idempotencia:** reimportacao do mesmo arquivo gera mesma chave_natural (ocorrencia determinística) -> ON CONFLICT atualiza.
7. **Rastreabilidade:** cada lancamento guarda arquivo_origem, hash_arquivo, arquivo_nome, linha_origem, pagina, texto_origem.
8. **Conferencia de saldos:** total de creditos/debitos lido contra o bloco RESUMO do extrato; conciliacao por fundo vs balancete (diferenca R$ 0,00 = criterio de aceite).
9. **Relatorio de divergencias:** pendencias do tipo `divergencia`, `classificacao`, `duplicata`, `competencia_sem_fonte`, `arquivo_ilegivel`, `senha_necessaria`.
10. **Correçao humana:** fn_classificar_lancamento, fn_decidir_duplicata, fn_confirmar_transferencia com auditoria_log completo (quem, quando, antes/depois).

Nao tratar o cadastramento manual dos 92 códigos como requisito para iniciar. Os 92 códigos (ou 73 mapeados) sao reaproveitaveis como regras automaticas (prefixo → fundo, sufixo → função, regras de linha por historico normalizado), com sinalizacao do que exige validação humana.

---

## 9. Caminho mais curto para o primeiro Dashboard

### 9.1 O que ja esta pronto?

1. **Estrutura do banco remoto:** 48 migrations aplicadas, incluindo todas as views e `fn_resumo` que o Dashboard consome.
2. **Dashboard publicado:** codigo ja existe no repositorio; o build publicado (E3.3) inclui Login, Dashboard, Conciliação, Pendências.
3. **Segurança/RLS:** implementada e testada localmente (86 testes verdes: 53 pgTAP + 33 e2e).
4. **Condominio Niágara cadastrado no remoto:** 1 condominio, 1 membro, 19 contas de origem, configuracao de visibilidade.
5. **Area de conferencia (staging):** existe no banco, pronta para receber importacoes.

### 9.2 O que falta no Supabase?

- **Dados financeiros reais:** 0 lancamentos, 0 documentos. O banco esta vazio de dados do Niágara.
- (Opcional, para Contas Mapeadas/Importacao): as 2 migrations pendentes B.2A/B.2B nao estao aplicadas.

### 9.3 O que precisa ser corrigido antes?

Nada e estritamente **necessário** para o primeiro Dashboard vazio funcionar (a estrutura ja existe). Para dados reais:
- Importador (codigo Python) ainda nao existe — e necessario para carregar extratos/balancetes do Niágara.
- Credencial de teste para validar login remoto (pendente).

### 9.4 Quais migrations sao realmente necessarias?

Para o **primeiro Dashboard** (mesmo vazio): **nenhuma das pendentes**. As 48 ja aplicadas bastam.

Para **Contas Mapeadas / Importacao de extrato** (etapas futuras): `20261121140000` (B.2A) e `20261121150000` (B.2B). As outras 2 mencionadas (`20261118120000`, `20261121130000`) nao existem como arquivo.

### 9.5 Quais migrations podem ser adiadas?

Todas as pendentes (B.2A, B.2B e as 2 inexistentes) podem ser adiadas apos o primeiro Dashboard. Elas nao bloqueiam o Dashboard.

### 9.6 O Dashboard pode funcionar antes da importação inteligente?

**SIM.** O Dashboard ja esta publicado e funciona com a estrutura existente. Sem dados, exibe "sem movimento" e "competencia incompleta" — estados corretos, nao erros. A importacao inteligente (B.2D) e uma etapa posterior.

### 9.7 Podemos carregar inicialmente uma amostra controlada dos dados do Niágara?

**Sim, e recomendado.** Estrategia de menor risco:
1. Importar **uma competência** (ex: 2025-05, a primeira com extrato + balancete + caixa local).
2. Validar conferencia: total extrato vs RESUMO, conciliacao por fundo vs balancete (diferenca R$ 0,00).
3. Expandir para as 18 competências (2025-05 a 2026-10) progressivamente.
4. Manter a planilha-resumo (78 blocos) como serie historica agregada em paralelo.

### 9.8 Caminho de menor risco para visualizar dados reais no Dashboard

1. **Não aplicar migrations ainda** (manter o remoto como esta; as 48 aplicadas sao suficientes para o Dashboard).
2. **Desenvolver o importador** (fase futura, codigo local) que leia os arquivos antigos (somente leitura) e grave via staging + RPC `fn_aprovar_staging` (ja existente no remoto).
3. **Carga piloto de um mês** do Niágara, validando conferencia de saldos.
4. **Expansão progressiva** para as 18 competências.
5. **Aplicar migrations B.2A/B.2B** somente quando houver necessidade de Contas Mapeadas/Identificacoes (etapa posterior, com backup e autorização).

---

## 10. Filosofia arquitetural (confirmada na E4)

A E4 confirma que a arquitetura segue o princípio: **maximo automático, intervencao humana somente diante de duvida real**. O modelo ja prevê:

- Classificacao sugerida + confirmada (nao inventa).
- Duplicatas candidatas (nao descarta).
- Registros desconhecidos como pendencia (nao bloqueia).
- Idempotencia via chave_natural.
- `v_resultado_bruto` como padrao (nao esconde dinheiro).

Nada disso precisa ser alterado na E4.

---

## 11. Riscos e ressalvas

| Risco | Nivel | Mitigacao |
|-------|-------|-----------|
| Duas copias do repositorio divergem (G: vs copia canonica) | Medio | Reconciliar antes de qualquer deploy/commit (etapa E0 do relatorio de reorientacao) |
| Remoto sem dados financeiros (vazio) | Alto (para Dashboard com dados reais) | Carga piloto controlada, um mes de cada vez |
| `pgaudit` possivelmente indisponível no plano remoto | Baixo | Leitura nominal do auditor nao entra no acesso_log; limite registrada |
| Login remoto nao validado com credencial autorizada | Medio | Obter credencial de teste antes de validar ponta-a-ponta |
| Migrations `20261118120000` e `20261121130000` nao existem como arquivo | Baixo | Nao sao necessarias para o Dashboard; investigar se estao na copia canonica |
| Repositorio publico com dados reais mascarados (40 valores, 3 NFs, 115 nomes de arquivo) | Medio | Confirmar que o repositorio permanece privado; sanitizar se tornar publico |

---

## 12. Confirmacao de nenhuma alteracao remota

Esta E4 foi executada exclusivamente em modo de **auditoria, analise e planejamento**. Confirmo que:

- Nenhum SQL de alteracao foi executado no banco remoto.
- Nenhum INSERT, UPDATE ou DELETE foi realizado.
- Nenhuma migration foi criada, alterada ou aplicada.
- Nenhuma tabela, view, funcao ou RPC foi criada ou alterada.
- Nenhuma policy de RLS foi modificada.
- Nenhum usuario ou convite foi criado ou alterado.
- Nenhum segredo foi alterado.
- Nenhum deploy foi executado.
- Nenhum commit ou push foi realizado.
- Nenhum arquivo de código foi alterado ou excluido.

Apenas consultas de leitura de arquivos locais foram realizadas.

---

## 13. Classificacao final da E4

**APROVADA COM RESSALVAS.**

Justificativa: a estrutura do Supabase remoto esta completa para o primeiro Dashboard (todas as views e `fn_resumo` ja aplicadas), o codigo do Dashboard ja esta publicado, e nao e necessario aplicar migrations pendentes para o Dashboard funcionar. As ressalvas são: (a) o remoto esta vazio de dados financeiros reais (precisa de importacao), (b) duas copias do repositorio divergem e precisam ser reconciliadas, (c) login remoto nao validado com credencial autorizada, (d) `pgaudit` nao confirmado.

## 14. Proxima fase sugerida

**E5 (sugerida, nao iniciada nesta E4):** desenvolvimento do importador local e carga piloto de uma competência dos dados reais do Quinta da Niágara, seguida de validacao de conferencia de saldos. Aplicacao das migrations B.2A/B.2B somente se e quando Contas Mapeadas/Importacao forem necessarias.

---

*Fim do relatorio. Aguardando autorizacao para iniciar E5. Nenhuma alteracao remota foi realizada.*
