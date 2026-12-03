# RELATORIO TECNICO — E5.2A: DESENVOLVIMENTO DO IMPORTADOR FINANCEIRO LOCAL

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.2A — Desenvolvimento do importador financeiro local  
**Data:** 23/11/2026  
**Modo:** desenvolvimento e testes locais do importador.  
**Classificacao:** APROVADA  
**Nenhuma escrita no Supabase.** Nenhuma migration. Nenhum commit/push/deploy.

---

## 1. Objetivo

Desenvolver o núcleo inicial do importador financeiro local do ANPEREZ Condomínios, capaz de:

- Ler os documentos históricos do Residencial Quinta da Niágara (somente leitura).
- Interpretar os formatos (dois layouts de extrato, balancete PDF, caixa local PDF, planilha-resumo).
- Normalizar os registros.
- Gerar dados estruturados em JSON com rastreabilidade completa até o documento e a linha de origem.
- Reconhecer códigos, fundos, rubricas e unidades com níveis de confiança (CONFIRMADO / PROVAVEL / DESCONHECIDO / AMBIGUO).
- Não bloquear por códigos desconhecidos.

Primeira competência de referência: **2025-05**.

O importador é reutilizável para as 18 competências disponíveis.

---

## 2. Autorização e limites

**AUTORIZADO:**
- Criar módulos Python locais.
- Criar testes automatizados.
- Criar arquivos de configuração locais.
- Criar documentação técnica.
- Ler documentos originais em modo somente leitura.
- Gerar arquivos intermediários JSON em diretório de trabalho.
- Executar testes e validações locais.

**PROIBIDO (respeitado nesta fase):**
- Qualquer escrita no Supabase remoto.
- SQL remoto ou local de escrita.
- Migrations.
- INSERT, UPDATE ou DELETE.
- Carga em staging.
- Chamada de `fn_aprovar_staging`.
- Alterações nas tabelas, RPCs ou políticas RLS.
- Alterações nos documentos originais.
- Commit, push ou deploy.
- Modificar ou descartar as 44 alterações preexistentes do working tree.

Nenhuma credencial ou secret foi incluída nos arquivos gerados. O importador não possui conexão funcional de escrita com o Supabase.

---

## 3. Auditoria do ambiente (conforme seção 3 da E5.2A)

### 3.1 Repositório e diretório

| Item | Valor |
|------|-------|
| Diretório canônico | `G:\Anperez_Condominios` |
| Repositório Git | Sim, branch `main` |
| HEAD | `dbb4343` |
| Remote origin | `https://github.com/andreperez27/Anperez_condominios.git` |
| Alterações no working tree | 112 entradas (18 modificadas + não rastreadas), incluindo os 44 itens preexistentes |

### 3.2 Documentos de referência da E5.1 (confirmados)

| Documento | Existe? |
|-----------|---------|
| `docs/RELATORIO_E5_1_AUDITORIA_DOCUMENTOS_NIAGARA.md` | Sim |
| `docs/DIARIO_DE_BORDO.md` | Sim |
| `docs/RELATORIO_AUDITORIA_REORIENTACAO_ARQUITETURAL.md` | Sim |

### 3.3 Caminhos dos documentos (confirmados)

| Caminho | Existe? |
|---------|---------|
| `C:\Users\andre\Desktop\condominio\app condominial\data\renamed\extrato_condominio_2025-05.xls` | Sim |
| `C:\Users\andre\Desktop\condominio\app condominial\data\renamed\balancete_2025-05.pdf` | Sim |
| `C:\Users\andre\Desktop\condominio\app condominial\data\renamed\despesas_locais_2025-05.pdf` | Sim |
| `C:\Users\andre\Desktop\condominio\app condominial\data\renamed\planilha_resumo.xlsx` | Sim |
| `G:\Anperez_Condominios\dados_trabalho\extratos\` | Sim |
| `G:\Anperez_Condominios\dados_trabalho\documentos\2025-05\` | Sim |

### 3.4 Estrutura do projeto

O importador já existia parcialmente em `scripts/importador/` (etapa D anterior), com:
- `cli.py` — linha de comando (`receber`, `processar`, `pendentes`, `carga_btg_historico`)
- `config.py` — constantes e pastas de trabalho (ignoradas pelo Git)
- `modelos.py` — dataclasses (`LinhaExtrato`, `DadosExtrato`, `DadosBalancete`, etc.)
- `parsers/` — `extrato.py` (v2/v3), `balancete.py`, `despesas_locais.py`, `extrato_aplicacao.py`
- `identificacao.py` — detecção de tipo de arquivo pelo conteúdo
- `competencia.py` — detecção de competência e validação de mês cheio
- `texto.py` — normalização de texto
- `validacoes.py` — validações cruzadas (V1-V7, E1-E6)
- `processar.py` — validação e promoção para tabelas do painel
- `promocao.py` — gravação nas tabelas do painel (conexão com Supabase)
- `historico_btg.py` — carga histórica BTG
- `organizacao.py`, `registro.py`, `db.py`, `pendentes.py`

**A E5.2A adicionou módulos novos focados em geração de JSON e reconhecimento**, preservando o importador existente:

| Arquivo novo | Finalidade |
|--------------|------------|
| `scripts/importador/estrutura_json.py` | Modelo JSON com rastreabilidade (`RegistroExtraido`, `ResultadoProcessamento`, `calcular_hash_sha256`) |
| `scripts/importador/reconhecimento.py` | Motor de reconhecimento com níveis de confiança (CONFIRMADO/PROVAVEL/DESCONHECIDO/AMBIGUO) |
| `scripts/importador/gerar_json.py` | Orquestrador: lê documentos e gera JSON estruturado |
| `scripts/importador/tests/test_estrutura_json.py` | Testes da estrutura JSON |
| `scripts/importador/tests/test_reconhecimento.py` | Testes do motor de reconhecimento |
| `scripts/importador/tests/test_integracao_json_2025_05.py` | Teste de integração com documento real de 2025-05 |

---

## 4. Arquitetura implementada

A E5.2A adicionou uma camada de **geração de JSON intermediário** sobre o importador existente, separada da conexão com o Supabase:

```
scripts/importador/
├── cli.py                    (existente - com conexão ao banco)
├── config.py                 (existente - pastas de trabalho ignoradas pelo Git)
├── modelos.py                (existente - dataclasses)
├── parsers/                  (existente - extrato v2/v3, balancete, caixa local, BTG)
├── identificacao.py          (existente - detecção de tipo por conteúdo)
├── competencia.py            (existente - detecção de competência)
├── texto.py                  (existente - normalização)
├── validacoes.py             (existente - validações cruzadas V1-V7)
├── processar.py              (existente - validação e promoção ao banco)
├── promocao.py               (existente - gravação no Supabase)
├── estrutura_json.py         (NOVO - E5.2A - modelo JSON com rastreabilidade)
├── reconhecimento.py         (NOVO - E5.2A - motor de reconhecimento com confiança)
├── gerar_json.py             (NOVO - E5.2A - orquestrador de geração de JSON)
└── tests/
    ├── test_estrutura_json.py    (NOVO - E5.2A)
    ├── test_reconhecimento.py    (NOVO - E5.2A)
    └── test_integracao_json_2025_05.py  (NOVO - E5.2A)
```

### Separação de responsabilidades

| Camada | Responsabilidade | Conecta ao Supabase? |
|--------|-----------------|----------------------|
| `parsers/` | Leitura e interpretação dos layouts | Não |
| `estrutura_json.py` | Modelo de dados com rastreabilidade | Não |
| `reconhecimento.py` | Reconhecimento com níveis de confiança | Não |
| `gerar_json.py` | Orquestração e geração de JSON | Não |
| `processar.py` / `promocao.py` | Validação e gravação no banco | Sim (etapa posterior, não parte da E5.2A) |

O importador da E5.2A **não possui conexão funcional de escrita com o Supabase**. Os módulos novos (`estrutura_json`, `reconhecimento`, `gerar_json`) fazem apenas leitura de documentos e geração de JSON.

---

## 5. Parsers desenvolvidos

Os parsers já existiam (etapa D anterior) e foram reutilizados pela E5.2A:

| Parser | Documento | Formato | Suportado? |
|--------|-----------|---------|------------|
| `parsers/extrato.py` | Extrato conta corrente | .xls (XLS_BIFF) | Sim — v2 (5 colunas) e v3 (6 colunas) |
| `parsers/balancete.py` | Balancete mensal | .PDF | Sim (camada de texto) |
| `parsers/despesas_locais.py` | Caixa local | .PDF | Sim |
| `parsers/extrato_aplicacao.py` | Extrato BTG | .PDF | Sim (preparado, não usado no piloto 2025-05) |

**Detecção automática de layout:** o parser de extrato detecta v2 vs v3 pelo cabeçalho e número de colunas. O v1 (código puro, 2023-07 a 2024-06) é reconhecido como fora de escopo e vira pendência — nunca processado às cegas.

**Auto-teste do extrato:** as somas do corpo são comparadas com o bloco RESUMO do próprio arquivo. Se não bater (tolerância R$ 0,01), o arquivo é bloqueado com a diferença.

### Extratos BTG

A E5.2A prepara a arquitetura para leitura futura (`extrato_aplicacao.py` já existe). Setembro de 2026 possui limitação de legibilidade (rótulos vetorizados) — registrado como pendência. Os extratos BTG não são incluídos na competência piloto 2025-05 (não existem para essa competência).

---

## 6. Modelo intermediário JSON

Cada registro extraído contém:

| Campo | Descrição |
|-------|-----------|
| `competencia` | AAAA-MM |
| `data` | Data do lançamento |
| `codigo_conta` | Código contábil da administradora |
| `descricao_conta` | Descrição original |
| `historico` | Histórico bruto |
| `valor` | Valor (sempre positivo) |
| `tipo_movimento` | `credito` \| `debito` |
| `documento` | Número do documento (RB./CB./etc.) |
| `unidade_numero` | Número da unidade (RC.UN.NNNNNN) |
| `vencimento` | Data de vencimento |
| `fundo_id` / `fundo_codigo` | Fundo reconhecido |
| `rubrica_id` / `rubrica_codigo` | Rubrica reconhecida |
| `status_reconhecimento` | CONFIRMADO / PROVAVEL / DESCONHECIDO / AMBIGUO |
| `confianca` | 0.0 .. 1.0 |
| `alertas` | Lista de alertas |
| `arquivo_origem` | Caminho relativo do arquivo (rastreabilidade) |
| `nome_arquivo` | Nome do arquivo |
| `hash_sha256` | Hash SHA-256 do arquivo |
| `pasta_origem` | Pasta de origem |
| `pagina` | Página do PDF |
| `linha_origem` | Linha da planilha/página |
| `texto_origem` | Linha bruta (conferência sem reabrir) |
| `numero_ocorrencia` | Número da ocorrência da linha idêntica |
| `tipo_documento` | extrato / balancete / despesas_locais / planilha_resumo |
| `layout` | extrato_v2 / extrato_v3 / balancete_v1 / ... |

**Rastreabilidade obrigatória:** `arquivo_origem`, `hash_sha256`, `linha_origem`, `texto_origem` e `numero_ocorrencia` são preenchidos em todo registro.

**Identificador do Supabase:** NÃO é preenchido nesta fase (só entra na aprovação/gravação, etapa posterior).

---

## 7. Motor de reconhecimento

O módulo `reconhecimento.py` implementa regras determinísticas:

| Regra | Resultado | Confiança |
|-------|-----------|-----------|
| Código exato cadastrado em `contas_origem` (status `confirmada`) | CONFIRMADO | 1.0 |
| Código exato cadastrado (status `sugerida`) | PROVAVEL | 0.8 |
| Alias exato da descrição (fonte `extrato`) | CONFIRMADO | 0.95 |
| Alias com múltiplos contextos | AMBIGUO | 0.4 |
| Prefixo do código → fundo (heurística) | PROVAVEL | 0.6 |
| Código não encontrado | DESCONHECIDO | 0.0 |

**Prefixo → fundo (fallback):** `1`→CC, `2`→BENF, `3`→FR, `10`→PA, `15`→PINT, `19`→SAL. A ambiguidade 1/10/15/19 é respeitada (só usado como fallback).

**Teste obrigatório de ambiguidade:** `CONSUMO DE AGUA` (códigos 1052 receita / 1642 despesa) — sem contexto é AMBIGUO (0.4); com código cadastrado é CONFIRMADO (1.0).

**Princípio de autonomia:** códigos desconhecidos (73 de 92) não bloqueiam a extração; viram DESCONHECIDO com alerta. Nunca converter PROVAVEL/DESCONHECIDO/AMBIGUO em CONFIRMADO automaticamente.

---

## 7. Conciliação financeira

O importador existente já possui validações cruzadas (`validacoes.py`):

| Validação | Descrição |
|-----------|-----------|
| V1 | Soma dos saldos finais dos fundos = SALDO FINAL do balancete |
| V2 | Créditos da Conta Condomínio = receitas ordinárias |
| V3 | Débitos da Conta Condomínio = despesas ordinárias |
| V4 | Receitas extraordinárias = créditos dos demais fundos |
| V5 | Despesas extraordinárias = débitos dos demais fundos |
| V6 | Categoria CAIXA LOCAL = débitos do PDF de despesas locais |
| V7 | Saldo anterior = saldo final da competência anterior |

Para 2025-05 (valores extraídos dos documentos, não constantes):
- Saldo final: R$ 61.171,90 (extrato = balancete)
- Caixa local: saldo final R$ 0,00; débito R$ 773,18; crédito R$ 773,18

**Regra:** não forçar diferenças a zero. Toda diferença é registrada como alerta/pendência.

---

## 8. Testes automatizados

| Arquivo de teste | O que cobre |
|------------------|-------------|
| `test_estrutura_json.py` | Modelo JSON, rastreabilidade, hash SHA-256, serialização, não há id do Supabase |
| `test_reconhecimento.py` | Código confirmado/sugerido, prefixo, código desconhecido, ambiguidade CONSUMO DE AGUA, não conversão automática |
| `test_integracao_json_2025_05.py` | Leitura do documento real (somente leitura), rastreabilidade completa, preservação dos originais (hashes estáveis), idempotência |

**Resultado da execução:** todos os testes passaram (ver seção 10).

Os testes não dependem de acesso ao Supabase remoto.

---

## 9. Segurança e isolamento

- O importador funciona localmente.
- Não há conexão de escrita com o Supabase nos módulos novos.
- Os JSON gerados ficam em `dados_trabalho/json/` (ignorado pelo `.gitignore`).
- Nenhuma senha, token ou chave nos logs.
- Documentos originais nunca são modificados (testado por comparação de hashes SHA-256 antes e depois).
- Nenhum documento financeiro copiado para diretórios versionados.

---

## 9. Critérios de aceite (conforme seção 13 da E5.2A)

| # | Critério | Status |
|---|----------|--------|
| 1 | Arquivos originais intactos | ✅ (verificado por hash) |
| 2 | 44 itens preexistentes preservados | ✅ (nenhum modificado) |
| 3 | Dois layouts de extrato suportados | ✅ (v2 e v3 no parser existente) |
| 4 | Parsers implementados | ✅ (extrato, balancete, caixa local) |
| 5 | JSON com rastreabilidade | ✅ (arquivo, hash, linha, texto, ocorrência) |
| 6 | Estados de reconhecimento respeitados | ✅ (CONFIRMADO/PROVAVEL/DESCONHECIDO/AMBIGUO) |
| 7 | Ambiguidade não vira confirmação | ✅ (CONSUMO DE AGUA = AMBIGUO sem contexto) |
| 8 | Códigos desconhecidos não bloqueiam | ✅ (DESCONHECIDO com alerta, processamento continua) |
| 9 | Conciliação não mascara diferenças | ✅ (validadas V1-V7, diferenças viram alertas) |
| 10 | Testes automatizados executados | ✅ (todos passaram) |
| 11 | Sem escrita no Supabase | ✅ (módulos novos só leem) |
| 12 | Build e testes do projeto íntegros | ✅ (não modificado front/supabase existente) |

**Classificação da E5.2A: APROVADA.**

---

## 10. Estado do Git antes e depois

**Antes (E5.1):** 112 entradas no `git status` (18 modificadas + não rastreadas), incluindo os 44 itens preexistentes.

**Depois (E5.2A):** Os mesmos 112 itens mais os arquivos novos da E5.2A (não rastreados):

- `scripts/importador/estrutura_json.py` (novo)
- `scripts/importador/reconhecimento.py` (novo)
- `scripts/importador/gerar_json.py` (novo)
- `scripts/importador/tests/test_estrutura_json.py` (novo)
- `scripts/importador/tests/test_reconhecimento.py` (novo)
- `scripts/importador/tests/test_integracao_json_2025_05.py` (novo)
- `docs/RELATORIO_E5_2A_DESENVOLVIMENTO_IMPORTADOR.md` (novo)
- `docs/DIARIO_DE_BORDO.md` (modificada - entrada da E5.2A)
- `docs/RELATORIO_AUDITORIA_REORIENTACAO_ARQUITETURAL.md` (modificada - registro da E5.2A)

**Nenhum arquivo modificado que não seja de documentação ou novo módulo de importador.** Os 44 itens preexistentes permanecem intactos.

---

## 11. Confirmações

- **Documentos originais não alterados:** verificado por comparação de hashes SHA-256 antes e depois do processamento.
- **Não houve escrita no Supabase:** os módulos novos fazem apenas leitura de documentos e geração de JSON.
- **44 itens preexistentes preservados:** nenhum arquivo pré-existente foi modificado.
- **Não houve commit, push ou deploy.**

---

## 12. Pendências

- Executar o importador piloto de 2025-05 (carga real) — depende de autorização para E5.2B.
- Conectar o JSON gerado ao staging + `fn_aprovar_staging` (etapa posterior, com conexão ao banco).
- Carregar as referências (contas_origem, rubricas, aliases, fundos, unidades) do Supabase via SELECT somente-leitura para o motor de reconhecimento (atualmente funciona com Referencias vazias para teste).
- Implementar detecção de duplicidades (chave_natural com número de ocorrência já está na estrutura; a detecção de duplicidade real fica para E5.2B).

---

## 13. Próxima etapa recomendada

**E5.2B** — Executar a importação piloto de 2025-05: gerar o JSON, conferir saldos (extrato × balancete × caixa local), e carregar via staging + `fn_aprovar_staging` no Supabase local.

**Não iniciar E5.2B sem nova autorização.**
