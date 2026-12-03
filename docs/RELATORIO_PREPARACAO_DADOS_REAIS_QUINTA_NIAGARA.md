# RELATÓRIO — PREPARAÇÃO DOS DADOS REAIS DO RESIDENCIAL QUINTA DA NIÁGARA

**Data:** 22/11/2026
**Tipo:** fase exclusivamente diagnóstica e de planejamento.
**Classificação final:** **APROVADO COM RESSALVAS**.

---

## 0. Escopo, método e limites desta fase

- Nenhum dado financeiro foi inserido, importado ou excluído.
- Nenhuma migration, `db push`, `db reset`, policy, grant, RPC, usuário ou vínculo foi alterado.
- Nenhuma alteração foi feita no Supabase remoto. As consultas ao projeto `aejuoiwxzzsxmhhizwau` foram exclusivamente `SELECT` (CLI `supabase db query --linked`, com SQL de leitura).
- Nenhuma alteração foi feita no frontend, no workflow de CI nem nas alterações pendentes das fases B.2A, B.2B, B.2C e B.2D.
- As pastas `~\Desktop\condominio` e `~\Desktop\Anperez_money` foram tratadas como **somente leitura**. Nenhuma credencial, chave ou valor de token foi exibido.
- Os documentos foram lidos localmente com a biblioteca SheetJS oficial já instalada no projeto; nada foi enviado a serviço externo.
- **Valores monetários reais não são citados neste documento.** Quando necessário, usa-se a forma mascarada `XX.XXX,XX` e a contagem de linhas/códigos. Os únicos números financeiros reproduzidos são os do fixture sintético já documentado (1.030,00 / 1.080,00 / 2.803,00), citado apenas como referência de teste.
- Os arquivos desta fase foram gravados no clone de trabalho `C:\Users\andre\AppData\Local\Temp\opencode\higienizacao\fase13_1_sanitizacao`, que contém as alterações pendentes de B.2A–B.2D. A outra cópia em `G:\Anperez_Condominios` não foi sincronizada nem modificada.

---

## 1. Resumo executivo

1. **Existem dados financeiros reais disponíveis, e eles estão identificados.** O conjunto principal são 54 documentos de 18 competências (**2025-05 a 2026-10**): 18 extratos de conta corrente em `.xls`, 18 balancetes em `.pdf` e 18 relatórios de despesas locais em `.pdf`, mais 2 arquivos de reprocessamento de 2026-10. Todos os 18 extratos e todos os 36 PDFs também existem, byte a byte, na pasta somente leitura `~\Desktop\condominio` (hash SHA-256 idêntico). A procedência foi confirmada pelo arquivo `dados_trabalho\registros\recebimento.json`, que registra a origem em `app condominial\data\renamed`.
2. **O parser implementado na B.2D lê os 18 extratos reais sem erro.** Foram extraídas **11.439 linhas**, com **zero divergências** nos três controles do bloco RESUMO, detecção correta de período, competência e layouts `extrato_v2`/`extrato_v3`.
3. **O grande bloqueador é o mapeamento de contas.** Os extratos contêm **92 códigos distintos**; o catálogo do remoto tem apenas **19**, todos com status `sugerida`. Faltam **73 códigos**. O mapa antigo da gestão anterior (`mapa_contas.yaml`, 35 códigos) cobre só parte deles — **57 códigos reais não existem em nenhum dos dois catálogos**. Como a B.2D bloqueia a gravação quando há qualquer código desconhecido, **nenhum dos 18 extratos pode ser importado hoje**.
4. **O banco local não é fonte confiável de dados reais.** Ele contém 14 lançamentos sintéticos (`RB.TESTE1` … `RB.TESTE10`, `RB.TESTEM1`, `RB.TESTEM2`), 114 contas `MAP…` criadas por testes da interface e nenhum balancete/caixa/aplicação. **Não deve ser copiado para produção.**
5. **O Supabase remoto está estruturalmente pronto, mas vazio de dados financeiros.** Há 1 condomínio (o Quinta da Niágara), 16 competências, 7 fundos, 31 rubricas, 55 apelidos, 72 unidades e 1 vínculo de auditor; **zero documentos, zero fontes, zero importações, zero lançamentos, zero saldos, zero pendências e zero status de competência**. Todas as views usadas pelo dashboard retornam zero linhas. É isso — e não RLS ou autenticação — que produz "sem saldo carregado".
6. **A instalação remota está 4 migrations atrás do repositório.** Faltam `20261118120000`, `20261121130000` (RPC de importação), `20261121140000` (B.2A) e `20261121150000` (B.2B). Consequentemente, as RPCs `fn_importar_extrato_web`, `fn_consultar_contas_mapeadas` e `fn_registrar_identificacao_pendente` **não existem em produção**. A interface de importação depende delas.
7. **Não há mecanismo de reversão automática de uma importação.** O modelo tem `lancamentos.estornado_por_lancamento_id` e auditoria, mas não existe RPC de estorno/desfazer. Uma carga em produção precisa de plano de recuperação explícito (item 9.J).
8. **Vínculo de acesso correto:** 1 usuário no Auth, 1 perfil e 1 membro ativo com papel `auditor` no condomínio correto. O login e o vínculo não são a causa da tela vazia.
9. **Não existem indicadores demonstrativos escondidos no dashboard.** Os rótulos "BANCO EXEMPLO" são texto fixo mascarado no componente (`Dashboard.jsx`, linha 583), herdado da higienização do repositório público; os valores são `null`/"—", nunca números inventados.
10. **Parecer:** o plano de carga é factível, mas o sistema **não está tecnicamente preparado para receber dados reais neste momento**. Classificação: **APROVADO COM RESSALVAS**, condicionado à resolução dos bloqueadores do item 8.

---

## 2. Inventário dos arquivos encontrados

### 2.1 Diretórios examinados

| Local | Conteúdo | Uso nesta fase |
|---|---|---|
| `G:\Anperez_Condominios\dados_trabalho\documentos` | 18 pastas `AAAA-MM`, 3 arquivos por pasta (54 arquivos: 18 `.xls`, 36 `.pdf`) | Cópia de trabalho dos documentos reais; lida sem alteração |
| `G:\Anperez_Condominios\dados_trabalho\reprocessar\2026-10` | 2 PDFs (balancete e despesas locais) | Reprocessamento local de 2026-10 |
| `G:\Anperez_Condominios\dados_trabalho\registros` | `recebimento.json` (55 entradas), `pendentes.json` (2), `processamento.json` (1) | Rastreabilidade da origem e do processamento local |
| `G:\Anperez_Condominios\dados_trabalho\btg_historico` | `seed_btg_historico.csv`, `auditoria_btg_historico.csv`, `carga_btg_historico.json` | Histórico sintético/derivado da aplicação, carga local |
| `G:\Anperez_Condominios\dados_origem\monitor_btg` | `monitor_btg_investimentos.xlsx`, `monitor_btg_dados.json` | Monitor de investimentos copiado do app antigo |
| `G:\Anperez_Condominios\documentos_recebidos` | vazio | Nada a inventariar |
| `G:\Anperez_Condominios\consolidado_mensal`, `config` | sem documentos financeiros novos | Nada a inventariar |
| `~\Desktop\condominio` | 407 arquivos, ~117 MB, incluindo os mesmos 54 documentos e 2 PDFs BTG | Origem somente leitura; confrontada por hash |
| `~\Desktop\condominio\app condominial\config\mapa_contas.yaml` | 35 códigos contábeis | Catálogo parcial da gestão anterior |
| `~\Desktop\Anperez_money` | referência de padrão | Não lido para dados nem copiado |

### 2.2 Classificação exigida — Fonte / Competência / Tipo / Confiabilidade / Situação

| Fonte | Competência | Tipo de dado | Confiabilidade | Situação |
|---|---|---|---|---|
| `documentos\AAAA-MM\extrato_AAAA-MM.xls` (18 arquivos) | 2025-05 a 2026-10 | Extrato da conta corrente; 11.439 lançamentos; saldos do RESUMO | **Alta** — hash idêntico ao original em `~\Desktop\condominio`; 18/18 analisados, 0 divergências | Disponível e pronto para ser usado como fonte de carga, após mapeamento de 73 códigos |
| `documentos\AAAA-MM\balancete_AAAA-MM.pdf` (18) | 2025-05 a 2026-10 | Saldos por fundo, créditos, débitos e "SALDO FINAL" | **Alta** — 36/36 PDFs com hash idêntico à origem | Disponível; leitura PDF ainda fora do escopo do importador |
| `documentos\AAAA-MM\despesas_locais_AAAA-MM.pdf` (18) | 2025-05 a 2026-10 | Conta "a comprovar", despesas locais, detalhe da conta 1723 | **Alta** — mesma procedência | Disponível; parser PDF fora do escopo; necessário para a pendência de descrição |
| `reprocessar\2026-10\*.pdf` (2) | 2026-10 | Versão reprocessada de balancete e despesas locais | **Alta** | Disponível; usar apenas a versão mais recente, com registro de versão |
| `~\Desktop\condominio\app condominial\Extrato de Conta Investimento_Extrato BTG - Setembro de 2026 .pdf` | 2026-09 | Extrato da aplicação (sindico) | **Alta** — PDF original na pasta somente leitura | **Fora do conjunto copiado**; consta como "promovido" em `pendentes.json`, mas o arquivo não está em `dados_trabalho\documentos` |
| `~\Desktop\condominio\app condominial\Extrato de Conta Investimento_Extrato BTG - Outubro de 2026.pdf` | 2026-10 | Extrato da aplicação (sindico) | **Alta** | **Fora do conjunto copiado**; idem |
| `dados_origem\monitor_btg\monitor_btg_investimentos.xlsx` + `monitor_btg_dados.json` | histórico (2024-04 em diante) | Posição e evolução da aplicação; origem `planilha_historica` | **Média/alta** — derivado da planilha do app antigo; exige conferência com os PDFs BTG | Disponível para a ETAPA 36; ainda não carregado no remoto |
| `dados_trabalho\btg_historico\seed_btg_historico.csv` | 2024-04 em diante | Série histórica derivada, com `data_ultima_atualizacao` | **Média** — arquivo de carga local, não documento bancário | Usar como insumo, nunca como prova contábil |
| `~\Desktop\condominio\app condominial\config\mapa_contas.yaml` | — | 35 códigos e categorias da gestão anterior | **Média** — cobre 35 dos 92 códigos reais | Referência parcial; insuficiente para a carga |
| `dados_trabalho\registros\recebimento.json` | 2025-05 a 2026-10 | Manifesto de recebimento: 54 "organizado" + 1 "erro" | **Alta** para procedência | O item com erro é `planilha_resumo.xlsx` ("não foi possível ler a planilha") |
| Banco local Supabase (Docker) | — | 14 lançamentos, 133 contas | **Baixa / sintético** | Não usar como fonte; ver item 4 |
| `supabase\seed.sql` e fixtures | 2025-05 etc. | 1.030,00 / 1.080,00 / 2.803,00 e afins | **Sintético — conhecido** | Somente testes; nunca tratar como real |

### 2.3 Arquivos necessários que ainda faltam no conjunto de trabalho

1. Os **dois PDFs de extrato da conta de investimento (BTG) de 2026-09 e 2026-10**, listados em `pendentes.json` e presentes em `~\Desktop\condominio\app condominial\`, mas ausentes em `dados_trabalho\documentos\`. São necessários para os cartões "Conta Investimento" e para a regra que impede saldo desatualizado de entrar no total.
2. **Planilha de RESUMO legível** (`planilha_resumo.xlsx`): o manifesto registra falha de leitura. Se ela contiver saldos de abertura anteriores a 2025-05, é necessária para a competência inicial.
3. **Competências 2026-09 e 2026-10 no Supabase remoto**: os documentos existem, mas o banco remoto só tem competências até 2026-08.
4. **Mapa de contas completo ou decisão de classificação para 73 códigos** (57 deles ausentes até do `mapa_contas.yaml`).
5. **Comprovação do saldo de abertura de 2025-05** (saldo inicial do extrato) e a origem do saldo anterior, se houver competências anteriores a 2025-05.

---

## 3. Origem e confiabilidade dos dados

### 3.1 Cadeia de procedência comprovada

- `dados_trabalho\registros\recebimento.json` registra `pasta_entrada = C:\Users\andre\Desktop\condominio\app condominial\data\renamed` e `pasta_documentos = G:\Anperez_Condominios\dados_trabalho\documentos`.
- Foram comparados os hashes SHA-256 dos 18 extratos e dos 36 PDFs com todos os arquivos `.xls`/`.xlsx`/`.pdf` de `~\Desktop\condominio`: **18/18 e 36/36 idênticos**. Nenhum arquivo foi editado, reescrito ou "melhorado".
- Cada entrada do manifesto traz `hash_sha256`, `nome_original`, `nome_novo`, `tipo`, `competencia` e `versao`. Isso permite reconstruir a origem de cada documento sem suposições.
- A leitura dos extratos foi feita com o mesmo parser do projeto (`front\src\lib\leitorExtrato.js`), que usa SheetJS 0.20.3 oficial. Resultado: 18/18 arquivos com layout detectado, período dentro da competência do nome do arquivo, RESUMO completo e **0 divergências** nos três controles (créditos, débitos, saldo inicial + créditos − débitos = saldo final).

### 3.2 O que é real, o que é derivado e o que é sintético

| Classe | O que inclui | Como foi determinado |
|---|---|---|
| **Real (documento)** | 18 extratos XLS, 36 PDFs, 2 PDFs BTG | Hash idêntico ao acervo somente leitura e manifesto de recebimento |
| **Derivado confiável** | Monitor BTG, `seed_btg_historico.csv`, `auditoria_btg_historico.csv` | Gerados a partir da planilha do app antigo; úteis, mas não substituem o extrato |
| **Sintético conhecido** | `supabase\seed.sql`, fixtures pgTAP, 1.030,00 / 1.080,00 / 2.803,00 | Documentado como fixture; usado apenas em testes |
| **Sintético involuntário** | 14 lançamentos `RB.TESTE*`, 114 contas `MAP*` no banco local | Históricos "data_lancamento" e campos de origem (`interface_contas_mapeadas`) identificados por consulta |
| **Desconhecido / não comprovado** | Saldo anterior a 2025-05; códigos sem descrição no extrato; conteúdo da `planilha_resumo.xlsx` ilegível | Não há documento conferido; registrar como pendência, não inventar |

### 3.3 Codificação dos documentos — dado crítico para a carga

- 11.439 linhas extraídas; **92 códigos distintos**.
- Apenas **19** aparecem no catálogo remoto (`contas_origem`, todas `sugerida`).
- **73 códigos não estão cadastrados** no remoto. Exemplos presentes em todos ou quase todos os meses: `1006`, `1050`, `1521`, `1592`, `1621`, `1644`, `1681`, `1693`, `1818`, `2001`, `2998`, `3001`, `3998`. A lista completa dos 73 está no Apêndice A deste relatório e deve ser transcrita para a fila de mapeamento (item 9.C).
- O `mapa_contas.yaml` da gestão anterior tem 35 códigos, todos presentes nos extratos, mas **57 dos 92 não existem nem nele**. Códigos como `1644`, `1681`, `1693`, `1818`, `2998`, `3998` exigem decisão humana de classificação.
- O catálogo local tem 133 códigos, mas 114 são `MAP…` sintéticos; **a cobertura local dos códigos reais também é de apenas 19 de 92**. Ou seja, copiar o catálogo local não resolve o bloqueador.

---

## 4. Estado do banco local (Supabase Docker)

Consultas `SELECT` executadas no container já em execução (`supabase_db_anperez_condominios`, `--local`):

| Objeto | Contagem / estado | Classificação |
|---|---|---|
| `condominios` | 2 — `11111111-…` (Residencial Quinta da Niágara) e `99999999-…` (Condomínio Residencial de Testes B) | Real o primeiro, sintético o segundo |
| `fundos` | 8 | Taxonomia local, divergente do remoto (7) |
| `rubricas` / `rubrica_aliases` | 31 / 55 | Taxonomia local |
| `contas_origem` | 133: 19 `sugerida` (`mapa_contas.yaml`) + 114 `confirmada` (`interface_contas_mapeadas`, códigos `MAP…`) | 19 herdadas do seed; 114 sintéticas |
| `competencias` | 2 | Insuficiente para os 18 meses |
| `lancamentos` | **14**, criados em 21/11/2026, históricos `RC.UN.000021 RB.TESTE4`, `RB.TESTEM1`, `TRANSFERENCIA PARA BENFEITORIAS`, etc. | **Sintético — comprovado** |
| `documentos` / `fontes_importacao` / `importacoes` / `staging_lancamentos` | 0 / 2 / 1 / 0 | Sem dado financeiro real |
| `balancete_composicao` / `caixa_local_competencia` / `aplicacao_financeira_competencia` | 0 / 0 / 0 | Nada carregado |
| `serie_historica_resumo` | 2 | Derivado de teste |
| Migrations registradas | 42, última `20261115003600` | Divergente do repositório (52 arquivos) e do remoto (48) |

**Conclusão:** o banco local contém estrutura e fixtures. Os 14 lançamentos **não são dados reais** e não devem ser promovidos, migrados nem usados como referência de saldo. O registro dokumental anterior (`docs/RELATORIO_DIAGNOSTICO_DADOS_LOCAIS.md`) apontava 70 contas; o estado atual é 133, incluindo 114 contas criadas pela interface B.2C — evidência de que o catálogo local é volátil e não é fonte de verdade.

---

## 5. Estado do Supabase remoto

Projeto vinculado: `aejuoiwxzzsxmhhizwau`. Todas as consultas foram de leitura.

### 5.1 Cadastro e estrutura

| Objeto | Resultado |
|---|---|
| Condomínios | **1**: `11111111-1111-1111-1111-111111111111`, "Residencial Quinta da Niágara", Santo Andre/SP, ativo, criado em 17/11/2026 |
| Unidades | 72 |
| Fundos | 7: `APL`, `BENF`, `CC`, `FR`, `PA`, `PINT`, `SAL` |
| Rubricas / apelidos | 31 / 55 |
| Competências | **16**: 2025-05 a 2026-08 (`fechada_em` nulo em todas) |
| `config_documentos_esperados` | 4 tipos ativos: extrato, balancete, despesas_locais, extrato_aplicacao (este com `pendencia_auditor`) |
| Buckets Storage | `anexos` e `documentos`, ambos privados, **0 objetos** |
| Usuários/vínculos | 1 usuário em `auth.users`, 1 perfil, 1 membro ativo `auditor` com finalidade "Administração do Residencial Quinta da Niágara" |

### 5.2 Dados financeiros — o que falta

| Objeto | Contagem remota |
|---|---|
| `documentos` | **0** |
| `fontes_importacao` | **0** |
| `importacoes` | **0** |
| `lancamentos` | **0** |
| `lancamento_rubrica`, `staging_lancamentos`, `staging_transacoes` | 0 / 0 / 0 |
| `balancete_composicao`, `caixa_local_competencia`, `aplicacao_financeira_competencia` | 0 / 0 / 0 |
| `contas_origem` | 19, **todas `sugerida`** |
| `contas_origem_identificacao` | **não existe** (tabela da B.2A) |
| `pendencias`, `duplicatas_candidatas`, `transferencias_internas`, `contestacoes` | 0 / 0 / 0 / 0 |
| `status_competencia` | 0 |
| Views do painel (`v_saldos_fundos_competencia`, `v_saldos_aplicacoes`, `v_caixa_local`, `v_resultado_liquido`, `v_cobertura_competencias`, `v_documentos_competencia`, `v_pendencias_resumo`) | **todas com 0 linhas** |

**Não há nenhum registro financeiro real no remoto.** Há apenas estrutura, taxonomia parcial e o vínculo de acesso.

### 5.3 Migrations e RPCs

- Migrations aplicadas: **48**, última `20261117010000`.
- Faltam, em relação ao repositório: `20261118120000` (série histórica — bloqueio aplicação financeira), `20261121130000` (`fn_importar_extrato_web`), `20261121140000` (B.2A), `20261121150000` (B.2B).
- RPCs **presentes**: `fn_consultar_envio_documento`, `fn_registrar_envio_documento`, `fn_aprovar_staging`, `fn_resumo`, `fn_e_membro`.
- RPCs **ausentes e necessárias para a importação**: `fn_importar_extrato_web`, `fn_consultar_contas_mapeadas`, `fn_registrar_identificacao_pendente` (e as demais 11 RPCs de mapeamento da B.2B).
- Consequência direta: o botão "Importar extrato" da interface, se usado hoje contra o remoto, falharia ainda na consulta de contas mapeadas — **antes** de qualquer gravação.

---

## 6. Diagnóstico do dashboard

### 6.1 De onde vêm os números

| Elemento da tela | Origem (banco) | Como é calculado no front |
|---|---|---|
| Seletor de competência | `v_cobertura_competencias` + `v_saldos_fundos_competencia` (`SessaoContexto.jsx`, L111–160) | Só aparece a competência que tem documento **ou** saldo |
| "Saldo total" | `v_saldos_fundos_competencia` (linha `escopo='total'`) + `v_saldos_aplicacoes` (linhas `ativas`) | `saldoTotalDoMes()` em `front\src\lib\painel.js`: `administradora + aplicações ativas`; `null` se não há saldo |
| Cartões por fundo | `v_saldos_fundos_competencia` | Agrupamento das linhas do mês; fundo zerado fica oculto, mas entra na soma |
| Receitas/despesas ordinárias | `v_saldos_fundos_competencia`, linha do fundo `CC` (`creditos`, `debitos`) | Leitura direta; `null` quando a linha não existe |
| Despesas locais | `v_caixa_local.debitos_despesas` | Leitura direta |
| Resultado e contagem de lançamentos | `v_resultado_liquido` | `fn_resumo` com granularidade `fundo` |
| Série e evolução | `v_serie_historica` (com gate de granularidade) + `v_saldos_*` | `saldoAcumulado()`, `evolucaoDoSaldo()` |
| Categorias | `v_balancete_composicao` (gate `fn_resumo` com granularidade `rubrica`) | `despesasPorCategoria()` |
| Badge de competência / conciliação | `v_conciliacao_detalhe.situacao_competencia` e `status` | Mapa `SITUACAO_COMPETENCIA` / `SITUACAO_CONCILIACAO` em `front\src\lib\situacoes.js` |
| Conta de investimento | `v_saldos_aplicacoes` + `v_documentos_competencia` | `CartaoContaInvestimento` em `Dashboard.jsx` (L546–663) |

O front **não recalcula agregado do banco** e **nunca inventa zero**: `moeda(null)` retorna "—" (`front\src\lib\formato.js`).

### 6.2 Explicação das mensagens observadas

| Mensagem na tela | Causa exata no código | Situação no remoto |
|---|---|---|
| **"Saldo total" / "sem saldo carregado"** | `CartaoSaldoTotal.jsx` L34–36: aparece quando `administradora === null`, ou seja, quando `v_saldos_fundos_competencia` não tem linha `escopo='total'` para a competência | 0 linhas na view → mensagem correta, não é defeito |
| **"Conta Investimento BANCO EXEMPLO"** | Rótulo fixo em `Dashboard.jsx` L583, mantido mascarado quando o repositório foi higienizado para publicação | É apenas o nome do cartão; não há conta "Banco Exemplo" no banco. O fundo `APL` existe, mas sem posição |
| **"sem extrato recebido até agora"** | `CartaoContaInvestimento` L653–655 e `AvisoAplicacoes` L725–730: sem `saldo_atual` e sem `saldo_ultima_posicao` | Nenhuma aplicação carregada e nenhum documento `extrato_aplicacao` |
| **"Competência incompleta" / "sem fonte" / "importado (não conciliado)"** | `situacoes.js`: `sem_fonte` (alerta), `importado` (provisório), `conciliado`, `fechado`; o badge vem de `v_conciliacao_detalhe` | `status_competencia` = 0 e `v_conciliacao_detalhe` = 0; o seletor nem chega a listar competências |
| **"provisório"** | `Dashboard.jsx` L205–211: há conciliações, mas nem todas estão `conciliado`/`nao_aplicavel` | decorre da ausência de documentos e conciliações |

### 6.3 O que pode ser exibido sem dados importados

Somente estados vazios e avisos: "Sem movimento no período", "—" nos indicadores, "sem saldo carregado", "sem extrato recebido", "Sem série de saldos", "Nenhum fundo conciliado nesta competência", "sem conciliação". **Não há número demonstrativo sendo exibido como se fosse real.**

---

## 7. Diagnóstico da importação (B.2A – B.2D)

### 7.1 Fluxo implementado

1. No Dashboard (auditor), botão "Importar extrato" abre a tela (`Dashboard.jsx` L517–520).
2. `useImportacaoExtrato.js`: valida extensão/tamanho, calcula SHA-256 no navegador, consulta `fn_consultar_envio_documento` (duplicata/versão).
3. Lê o arquivo com SheetJS (`leitorExtrato.js`): detecta `extrato_v2`/`extrato_v3`, período, bloco RESUMO e linhas; compara créditos, débitos e saldo final com tolerância de R$ 0,01.
4. `fn_consultar_contas_mapeadas`: casamento **exato** por `codigo_conta` contra contas ativas. Reconhecidas/desconhecidas são mostradas na conferência.
5. Identificações desconhecidas só viram pendência após ação explícita (`fn_registrar_identificacao_pendente`); nenhuma conta é criada automaticamente.
6. "Confirmar importação" fica desabilitado se houver desconhecidas ou divergência no RESUMO (`useImportacaoExtrato.js` L127–143).
7. Após confirmação: upload para o bucket `documentos` (`x-upsert: false`) → `fn_registrar_envio_documento` → `fn_importar_extrato_web` (L149–195).
8. A RPC valida papel por condomínio, fonte `recebido`/`extrato` com `FOR UPDATE`, competência do mesmo condomínio, período dentro do mês, layout aceito, RESUMO numérico, linhas completas, **todos os códigos mapeados**, recálculo do RESUMO no banco; grava `staging_lancamentos` com `chave_natural = sha256(tupla#ocorrência)`, sugere transferências internas, abre pendência para conta `1723` e promove tudo na mesma transação via `fn_aprovar_staging`.

### 7.2 Validação prática contra os extratos reais

| Verificação | Resultado |
|---|---|
| Arquivos lidos | 18/18 |
| Layout detectado | `extrato_v3` em 2025-05/06, 2026-06 a 2026-10; `extrato_v2` de 2025-07 a 2026-05 |
| Período | 01 a último dia do mês, coerente com a competência do arquivo, em 18/18 |
| Linhas extraídas | 11.439 |
| Divergências de RESUMO | **0** |
| Códigos distintos | 92 |
| Códigos reconhecidos pelo catálogo remoto | 19 |
| Códigos bloqueantes | **73** |
| Resultado líquido do fluxo hoje | **Nenhum arquivo passaria da conferência** — todos têm pelo menos um código desconhecido |

### 7.3 Segurança, RLS, auditoria e reversibilidade

- B.2A cria `contas_origem_identificacao` com `enable` + `force row level security`, policy de leitura por_MEMBRO, `revoke` triplo e nenhuma policy de escrita direta.
- B.2B cria 12 RPCs `SECURITY DEFINER`, `search_path = public, pg_temp`, owner `app_owner`, `revoke` triplo e `grant execute` somente a `authenticated`; papel de administração de mapeamento avaliado por condomínio.
- A auditoria reaproveita `auditoria_log` e `auditoria_tecnica` (trigger na tabela nova); `fn_importar_extrato_web` registra `app.rpc_nome`, usa `fn_usuario_atual()` e grava `importacoes` com contadores.
- O RPC de importação não retorna valores de lançamentos em mensagens de erro; lista apenas códigos faltantes (boa prática de não vazamento).
- `nao_identificado` é sentinela de "não classificado", não conta validada.
- **Reversibilidade:** o modelo prevê `lancamentos.estornado_por_lancamento_id` e trilha de auditoria, mas **não há RPC de estorno, desfazer ou apagar importação**. A recuperação depende de procedimento manual controlado (item 9.J).
- **Não presumir disponibilidade em produção:** 4 migrations pendentes (item 5.3) tornam o fluxo inoperante no remoto mesmo depois de resolvido o mapeamento.

### 7.4 Outras ressalvas já registradas nas fases anteriores

- Reconhecimento usa apenas código exato; apelidos não retornam a identificação original correspondente.
- IDs de identificações ativas e listagem de fundos não têm RPC própria (B.2C).
- Erro de lint pré-existente (`vi` não definido em `front\tests\api.test.js`) e aviso em `SessaoContexto.jsx`.
- Correção das imagens do CI e workflow de testes aguardam autorização para commit/push; nada disso foi alterado nesta fase.

---

## 8. Bloqueadores

| ID | Bloqueador | Impacto | Pré-requisito para resolver |
|---|---|---|---|
| **B1** | 73 códigos de conta dos extratos não existem em `contas_origem` (57 não existem nem no mapa antigo) | Nenhum extrato passa da conferência; a RPC rejeita o arquivo inteiro | Curadoria humana: classificar cada código em fundo/rubrica/tipo, usando descrição original e o bloco RESUMO |
| **B2** | 4 migrations ausentes no remoto, incluindo `fn_importar_extrato_web` e as RPCs B.2B | A tela de importação falha antes de gravar | Autorização explícita para publicar B.2A–B.2D e aplicar as migrations no remoto, com backup e janela controlada |
| **B3** | Competências 2026-09 e 2026-10 não existem no remoto | Dois meses de documentos não podem ser importados nem exibidos | Criar as duas competências como parte do plano de carga, com período 01/09–30/09 e 01/10–31/10 |
| **B4** | PDFs de extrato da aplicação (BTG) de 2026-09/10 não estão no conjunto de trabalho | Cartão de investimento e posição consolidada ficam sem fonte | Copiar os dois PDFs da origem somente leitura para a pasta de trabalho e registrar hash/versão |
| **B5** | Balancete, caixa local e histórico da aplicação não foram carregados no remoto | Mesmo após importar extratos, saldos por fundo, despesas locais e aplicação podem ficar incompletos | Estender o importador/parse de PDF ou carga controlada dessas tabelas, com a mesma disciplina de validação |
| **B6** | Ausência de RPC de estorno/desfazer de importação | Não há reversão automática se a carga estiver errada | Definir procedimento de recuperação e, se desejado, implementar RPC de estorno em fase separada |
| **B7** | Banco local contém 14 lançamentos e 114 contas sintéticas | Risco de "restaurar" dados de teste como se fossem reais | Manter o remoto como único destino; nunca copiar o banco local para produção |
| **B8** | Alterações B.2A–B.2D e correção do CI ainda não commitadas/publicadas | O código validado localmente não é o mesmo que está em produção | Autorização para commit/push e novo run do CI (fora desta fase) |

**Não é bloqueador:** autenticação, vínculo de auditor, RLS ou filtro de condomínio. Todos foram verificados e estão corretos.

---

## 9. Plano de carga inicial (somente planejado — NADA executado)

### A. Inventário
- Usar os 18 extratos XLS de `dados_trabalho\documentos\AAAA-MM\extrato_AAAA-MM.xls` como fonte dos lançamentos; os 18 balancetes e 18 PDFs de despesas locais como fonte de conferência; os 2 PDFs BTG como fonte da aplicação; o monitor BTG/`btg_historico` apenas para o histórico anterior ao extrato.
- Registrar, antes de qualquer carga, `hash_sha256`, tamanho, nome original e competência de cada arquivo em `documentos`/`fontes_importacao`, exatamente como o manifesto local já faz.
- Não usar: banco local, fixtures, `planilha_resumo.xlsx` ilegível, dados de `~\Desktop\Anperez_money`.

### B. Período
- Competência inicial: **2025-05**; final: **2026-10** (18 competências).
- Criar no remoto apenas as competências ausentes (**2026-09 e 2026-10**) e conferir o período (`data_inicio`, `data_fim`) com o cabeçalho `PERIODO` de cada extrato.
- Manter `fechada_em` nulo até a conciliação ser aprovada; não fechar competências automaticamente.

### C. Contas
1. Extrair a lista dos 92 códigos e as descrições originais correspondentes (o parser já preserva `descricao_conta` e `texto_origem`).
2. Classificar os 73 códigos faltantes com o responsável pelo condomínio: fundo (`CC`, `FR`, `BENF`, `PINT`, `SAL`, `PA`), rubrica e tipo (`conta_corrente`, `aplicacao_financeira`, `caixa_local`, `nao_identificado`).
3. Usar as RPCs B.2B (`fn_criar_conta_mapeada`, `fn_adicionar_identificacao_conta`, `fn_adicionar_apelido_conta`) para criar mapeamentos **explícitos**; nunca inferir fundo por prefixo numérico.
4. Confirmar ou corrigir as 19 contas `sugerida` existentes. `nao_identificado` só é aceito como situação transitória, com pendência aberta.
5. Só depois disso habilitar a conferência da B.2D; o critério de aceite é **zero desconhecidas nos 18 arquivos**.

### D. Saldos iniciais
- Para cada competência, usar `SALDO INICIAL` do bloco RESUMO como abertura e conferir a continuidade: saldo final do mês M deve igualar saldo inicial do mês M+1, dentro da tolerância de R$ 0,01.
- Para 2025-05, procurar comprovante anterior à série; se não houver, registrar a abertura como `XX.XXX,XX` proveniente do documento, com pendência de origem — nunca inventar saldo zero.
- A linha "SALDO FINAL" do balancete é **comparação**, não pode ser somada com os fundos (regra já implementada no painel).

### E. Movimentações
- Ordem sugerida: primeiro mapeamento (C), depois carga mês a mês, de 2025-05 a 2026-10, um extrato por vez, pela RPC `fn_importar_extrato_web`.
- Cada linha gera `staging_lancamentos` → `lancamentos` com `chave_natural` calculada no banco; `numero_ocorrencia` preserva linhas idênticas reais dentro do mesmo arquivo.
- Transferências internas entram apenas como **sugestão** (`staging_transacoes`, confiança 0,5); a conta `1723` gera pendência de descrição, a ser resolvida com o PDF de despesas locais — o `historico` original não pode ser sobrescrito.
- Aplicações: carregar posições a partir dos PDFs BTG e, para o histórico anterior, da série derivada, marcando `posicao_origem` (`extrato`, `planilha_historica`, `repetido`). A posição desatualizada **nunca** entra no saldo total do mês.

### F. Fundos e categorias
- Usar os 7 fundos já cadastrados no remoto como destino; não criar fundos novos sem decisão.
- Cada `contas_origem` aponta para fundo e rubrica; a rubrica é a única fonte de categoria para `v_balancete_composicao` e para o gráfico de despesas.
- Respeitar o gate de granularidade: a composição por rubrica só aparece para papéis autorizados; o leitor continua vendo apenas fundo e com limiar mínimo de unidades.

### G. Conciliação
- Três níveis de conferência, todos antes de marcar competência como conciliada:
  1. **Por arquivo:** soma de créditos e débitos das linhas × RESUMO; saldo inicial + créditos − débitos × saldo final (já feito pelo parser e refeito no banco).
  2. **Por fundo:** créditos/débitos de `v_saldos_fundos_competencia` × balancete em PDF, incluindo a linha "SALDO FINAL" apenas como comparação.
  3. **Por competência:** `v_resultado_liquido` × `fn_resumo`, e a cadeia de saldos entre meses.
- O status de competência só muda para `conciliado`/`fechado` após aprovação documentada; até lá permanece `importado (não conciliado)`.

### H. Duplicidade
- Hash do arquivo + condomínio + competência em `fn_consultar_envio_documento`/`fn_registrar_envio_documento`: o mesmo arquivo não é reenviado; versões novas recebem `versao` incremental.
- `chave_natural = sha256(tupla + '#' + numero_ocorrencia)`, com a tupla contendo competência, data, conta, valor, tipo, documento e histórico normalizado. O texto gravado permanece original; a normalização só existe dentro do hash.
- Duplicatas reais são **inseridas e marcadas** em `duplicatas_candidatas`, nunca descartadas em silêncio.
- A pendência da conta `1723` usa `(condomínio, competência, tipo, chave_natural)` para não duplicar em reimportações.

### I. Validação
- Antes: inventário com hashes e contagem de linhas (já apurado: 18 arquivos, 11.439 linhas, 92 códigos, 0 divergências).
- Durante: contadores devolvidos pela RPC (`linhas_lidas`, `lancamentos_criados`, `lancamentos_atualizados`, `duplicatas_criadas`, `pendencias_criadas`, `internas_sugeridas`, `pendencias_descricao_1723`) confrontados com o parser.
- Depois: consultas somente leitura às views do painel para conferir que o saldo exibido corresponde ao RESUMO do extrato e ao balancete; amplitude de datas igual ao período do documento; nenhum número "—" onde deveria haver dado.
- Critério de aceite do piloto: **um mês** carregado, zero desconhecidas, zero divergências, saldo do painel idêntico ao RESUMO e ao balancete, e nenhuma pendência não explicada.

### J. Recuperação
- Fazer backup lógico do projeto antes da carga (schema + dados), em local fora do Git e sem credenciais versionadas.
- Carregar em lotes de uma competência; se um lote falhar, a RPC faz rollback da transação inteira — não deixar carga parcial.
- Se o erro for detectado depois: parar a sequência, preservar `auditoria_log`/`auditoria_tecnica`, identificar a `importacao_id` e a `fonte_id` e seguir procedimento manual de estorno/remoção aprovado, com novo hash de arquivo para a reimportação. **Não executar `db reset`, truncate ou delete amplo.**
- Manter a última competência boa como ponto de retomada; reprocessar apenas a partir dela.
- Registrar no diário o que foi carregado, o que foi revertido e por quê — sem valores reais.

---

## 10. Estratégia de conciliação

| Entrada | Contra-quem conferir | Critério |
|---|---|---|
| RESUMO do extrato XLS | Soma das linhas lidas pelo parser | |diferença| ≤ R$ 0,01 (já 0 nos 18 arquivos) |
| Saldo final do extrato M | Saldo inicial do extrato M+1 | continuidade da cadeia, tolerância R$ 0,01 |
| Saldo final da aplicação | PDF BTG da competência | posição do mês; se ausente, classificar como desatualizada e **fora** do saldo total |
| Créditos/débitos por fundo | Balancete PDF | total dos fundos = "SALDO FINAL" do balancete (linha usada só como comparação) |
| Despesas locais | PDF de despesas locais | `v_caixa_local.saldo_final` × `saldo_balancete`; "a comprovar" coerente com a pendência da conta 1723 |
| Resultado do mês | `v_resultado_liquido` × `fn_resumo` | mesmos créditos, débitos e quantidade de lançamentos |
| Transferências internas | Extrato + sugestões em `staging_transacoes` | sugestões não confirmadas continuam sinalizadas; nunca subtraídas do resultado bruto |
| Documentos recebidos | `documentos` × `v_documentos_competencia` | 4 tipos esperados por competência; ausência gera badge "sem fonte" |
| Painel | Extratos e balancetes originais | "Saldo total" = administradora + aplicações ativas; nenhuma célula suprimida vira zero |

A conciliação é concluída por competência, com evidência documental arquivada. O painel passa a exibir "conciliado" somente quando todas as fontes da competência estiverem nesse estado.

---

## 11. Riscos

| Risco | Impacto | Probabilidade | Mitigação |
|---|---|---|---|
| Mapeamento incorreto dos 73 códigos | Classificação errada de receita/despesa, saldos coerentes mas categoria errada | Alta | Curadoria com responsável do condomínio; começar pelos códigos presentes em todos os meses; revisar descrições originais |
| Publicar B.2A–B.2D sem validar drift de grants | Testes de segurança quebrados / ACL inesperada | Média | Rodar bateria canônica e o teste T42 com as imagens corrigidas antes da carga |
| Carga em produção sem backup | Perda ou mistura de dados sem recuperação | Média | Backup lógico prévio; carga por lote; rollback transacional da RPC |
| Copiar banco local por engano | 14 lançamentos sintéticos e 114 contas `MAP…` entram no painel | Média | Manter `.env.local` apontando para o remoto; nunca promover dados locais; documentar a separação |
| Competências 09/10 ausentes | Dois meses de extratos rejeitados pela RPC | Alta se não tratado | Criar competências no plano B, com período validado pelo cabeçalho |
| Extrato de aplicação fora do conjunto | Cartão de investimento vazio ou desatualizado | Alta | Copiar os 2 PDFs BTG e registrar hashes antes da carga |
| `historico` sobrescrito pela descrição do PDF | `chave_natural` muda e duplicatas aparecem | Média | Manter regra atual: PDF alimenta pendência, nunca a linha contábil |
| Posição repetida da aplicação contada como saldo do mês | Saldo total inflado | Média | View `v_saldos_aplicacoes` já calcula `desatualizada` e `repetido`; não alterar |
| Carga sem reversão automática | Correção demorada e manual | Alta | Plano J; avaliar RPC de estorno em fase futura |
| Exposição de valor real em docs versionados | Vazamento em repositório público | Baixa se disciplina mantida | Máscara `XX.XXX,XX` neste relatório; valores reais só no banco e em `dados_trabalho\` (fora do Git) |

---

## 12. Próximas fases recomendadas

1. **Fase de autorização e publicação (bloqueante B2/B8):** avaliar e autorizar commit/push das alterações B.2A–B.2D e da correção do CI; executar novo run do workflow; só então aplicar as 4 migrations pendentes no remoto, com backup prévio.
2. **Fase de curadoria de contas (B1):** levantar os 92 códigos com descrições e frequência, classificar os 73 faltantes com o condomínio e registrar via RPCs B.2B. Critério de saída: zero desconhecidas nos 18 arquivos.
3. **Fase de completude de competências e documentos (B3/B4):** criar 2026-09 e 2026-10; trazer os 2 PDFs BTG para a pasta de trabalho; tentar recuperar/substituir `planilha_resumo.xlsx`.
4. **Fase de carga piloto:** importar **uma** competência (sugestão: 2025-05) em ambiente controlado, validar contadores, RESUMO, saldo do painel e conciliação (item 9.I). Só avançar após aceite.
5. **Fase de carga histórica:** repetir mês a mês até 2026-10, com conferência de continuidade de saldo e registro de versões.
6. **Fase de aplicações e séries:** aplicar a ETAPA 36 (histórico BTG, `posicao_origem`, regra do saldo repetido) e carregar balancete/caixa local, instrumentando o parse de PDF se necessário (B5).
7. **Fase de conciliação e fechamento:** confrontar os três níveis do item 10, resolver pendências (especialmente conta `1723`) e marcar competências como conciliadas/fechadas.
8. **Fase de reversibilidade (B6):** avaliar RPC de estorno controlado e testes de recuperação, mantendo auditoria íntegra.
9. **Atualização documental:** registrar em `docs\` o que foi carregado e as decisões de mapeamento, sempre com valores mascarados.

---

## 13. Classificação final e estado da fase

**Classificação: APROVADO COM RESSALVAS.**

O sistema **não está tecnicamente preparado para receber dados reais neste momento**, embora o plano seja factível e as fontes estejam identificadas e íntegras. Os bloqueadores B1 a B6 precisam ser resolvidos, nessa ordem, antes de qualquer carga. Não foi feita nenhuma importação, alteração de banco, migration, modificação de frontend, commit ou push. As alterações pendentes de B.2A, B.2B, B.2C, B.2D e da correção das imagens do CI permanecem integralmente preservadas.

**Pare ao final desta fase e aguarde avaliação.**

---

## Apêndice A — códigos dos extratos ausentes do catálogo remoto

Formato: `código (quantidade de competências em que aparece, de 18)`. A ordem de prioridade para curadoria deve começar pelos que aparecem em todos os meses.

```text
1006 (17)  1015 (8)   1024 (2)   1042 (1)   10003 (1)  1050 (18)
10500 (1)  1099 (7)   15001 (9)  15003 (1)  15005 (7)  1521 (18)
15500 (5)  15501 (1)  1562 (2)   1563 (15)  1564 (5)   1566 (1)
1575 (4)   1576 (2)   1582 (17)  1583 (4)   1592 (18)  15998 (11)
15999 (5)  1610 (1)   1621 (18)  1623 (2)   1624 (5)   1634 (2)
1644 (18)  1647 (8)   1648 (17)  1649 (10)  1653 (7)   1662 (12)
1677 (5)   1681 (18)  1685 (6)   1690 (4)   1693 (18)  1702 (3)
1712 (3)   1714 (16)  1721 (6)   1725 (2)   1732 (1)   1733 (3)
1743 (1)   1747 (4)   1770 (17)  1772 (1)   1803 (1)   1818 (18)
1820 (2)   1821 (1)   19001 (1)  19500 (3)  19998 (6)  19999 (1)
2001 (18)  2003 (1)   2005 (17)  2500 (2)   2501 (3)   2998 (18)
2999 (7)   3001 (18)  3003 (2)   3005 (17)  3500 (6)   3998 (18)
3999 (7)
```

Códigos que aparecem em todos os 18 meses e devem ser resolvidos primeiro: `1050`, `1521`, `1592`, `1621`, `1644`, `1681`, `1693`, `1818`, `2001`, `2998`, `3001`, `3998`.
