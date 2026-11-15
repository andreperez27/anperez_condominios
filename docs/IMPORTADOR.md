# O IMPORTADOR — recepção dos documentos do condomínio

**Data:** 15/11/2026 · **Etapa:** D1 (recepção e organização)

O importador é um **pacote Python de linha de comando** (sem interface
gráfica). Ele lê uma pasta de entrada, identifica cada arquivo **pelo
conteúdo**, organiza os documentos por competência e registra a recepção no
Postgres local.

---

## 1. Regras que ele cumpre (e por quê)

| Regra | Como |
|---|---|
| **Nenhum documento real entra no repositorio** | Os arquivos vêm de uma pasta externa (ou de `dados_origem/`, que o `.gitignore` bloqueia). Os testes usam **amostras sintéticas geradas por script**. |
| **A identidade vem do CONTEÚDO** | O tipo é reconhecido pelo formato do documento (o título do PDF, o cabeçalho da planilha) — **nunca pelo nome do arquivo** e **sem nome de condomínio no código**. |
| **A competência vem do PERÍODO escrito no documento** | O balancete escreve `Período 01/10/2026 até 31/10/2026` (sem o "de:"); a conta de despesas locais escreve `Período de: ...`. As duas formas são aceitas e só vale um **mês cheio** (do dia 1 ao último dia). |
| **Nada é sobrescrito** | Duplicata exata (mesmo SHA-256) é ignorada; mesmo tipo e mesmo mês com conteúdo diferente vira **versão 2** (`__v2`), sinalizada para revisão. |
| **A cobertura reflete a realidade** | O arquivo recebido é registrado em `fontes_importacao` com status `detectado` — no enum do banco, esse é o estado "recebido, ainda não importado" (é o que a view `v_documentos_competencia` mostra). |

---

## 2. Instalação

```powershell
pip install -r scripts\requirements.txt
```

O que as bibliotecas fazem: `pdfplumber` (os PDFs), `xlrd` (o extrato `.xls`),
`openpyxl` (`.xlsx`), `psycopg2-binary` (o Postgres local), `pytest` (os
testes) e `reportlab` (as amostras sintéticas).

---

## 3. Como usar

### 3.1 Receber os documentos

```powershell
$env:DATABASE_URL = "postgresql://postgres:postgres@127.0.0.1:54322/postgres"

python -m scripts.importador receber `
    --entrada "C:\caminho\dos\documentos" `
    --condominio-id "11111111-1111-1111-1111-111111111111"
```

| Opção | Para que serve |
|---|---|
| `--entrada` | a pasta com os documentos recebidos (obrigatório) |
| `--documentos` | onde organizar (padrão: `dados_trabalho/documentos`) |
| `--condominio-id` | o condomínio — sem ele, os arquivos são organizados mas **não** são registrados |
| `--dsn` | a conexão (ou a variável `DATABASE_URL`) |
| `--json` | o relatório em JSON |
| `--sem-mover` / `--sem-registro` | só identificar / só organizar |

O relatório mostra o que aconteceu com cada arquivo:

```
  [OK      ] balancete_2026-10.pdf  ->  balancete / 2026-10  ->  balancete_2026-10.pdf
  [DUPLICAT] outro_balancete.pdf   ->  balancete / 2026-10  ->  balancete_2026-10.pdf
  [ERRO    ] papel.pdf              ->  ? / ?   nao foi possivel ler o texto do PDF
```

### 3.2 Onde os documentos ficam

```
dados_trabalho/documentos/
  2026-10/
    balancete_2026-10.pdf
    despesas_locais_2026-10.pdf
    extrato_2026-10.xls
    extrato_aplicacao_2026-10.pdf
    extrato_2026-10__v2.pdf        <- versao 2 (mesmo tipo e mes, conteudo diferente)
```

O nome original e o SHA-256 ficam no banco (`fontes_importacao`); o
`caminho_relativo` é sempre **relativo** (o caminho absoluto da máquina não
entra no banco).

---

## 4. Os tipos reconhecidos

| Tipo | Como é reconhecido | `fonte` no banco | `layout` |
|---|---|---|---|
| `extrato` | planilha com o cabeçalho de conta corrente | `extrato` | `extrato_v1` |
| `balancete` | PDF com o título "Balancete Mensal" | `balancete` | `balancete_v1` |
| `despesas_locais` | PDF com o título "Conta Despesas Locais" | `caixa_local` | `caixa_local_v1` |
| `extrato_aplicacao` | PDF de extrato da conta de investimento | `extrato` | `extrato_aplicacao_v1` |

O **catálogo de documentos esperados** (quais tipos cada condomínio espera)
fica na tabela `config_documentos_esperados` — é **dado**, não código: um
tipo novo é uma linha nova, sem migration.

---

## 5. Os testes

```powershell
python -m pytest scripts/testes -q
```

As amostras sintéticas são **geradas por script** (`gerar_amostras.py`), com
a mesma estrutura dos documentos reais (o balancete com 3 páginas, a conta de
despesas locais com a página 1, o extrato com o cabeçalho de conta
corrente) e **valores fictícios**:

```powershell
python -m scripts.testes.gerar_amostras <pasta>
```

O teste que toca o banco só roda com `DATABASE_URL` configurado; sem ele, ele
é pulado (o resto da bateria continua).

---

## 6. O que ainda NÃO existe (as próximas etapas)

| Etapa | O que falta |
|---|---|
| **D2** | O parser do balancete e da conta de despesas locais, as validações cruzadas e a promoção para as tabelas do painel. |
| **E** | O parser do extrato `.xls`, a conciliação, a classificação das transferências, os comprovantes e o OCR. |

Nada disso é inventado aqui: o D1 só **recebe, organiza e registra**.
