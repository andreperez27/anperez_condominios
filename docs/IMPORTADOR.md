# O IMPORTADOR — recepção dos documentos do condomínio

**Data:** 15/11/2026 · **Etapas:** D1 (recepção e organização) e D2 (parser,
validações e promoção)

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
| **Nada entra no painel sem conferir** | O D2 roda **sete validações cruzadas** antes de gravar qualquer coisa. Se uma falha, a competência inteira **não é gravada** e fica num arquivo de *staging*, com o motivo. |
| **O que reprova nunca chega ao painel** | A promoção acontece em **uma transação**: ou a competência inteira entra, ou nada entra. |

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

### 3.3 Processar (D2): ler, conferir e promover

```powershell
python -m scripts.importador processar `
    --documentos "dados_trabalho\documentos" `
    --condominio-id "11111111-1111-1111-1111-111111111111" `
    --ignorar 2026-10
```

| Opção | Para que serve |
|---|---|
| `--documentos` | a pasta organizada (padrão: `dados_trabalho/documentos`) |
| `--condominio-id` | o condomínio (obrigatório) |
| `--ignorar` | competência a pular (ex.: `2026-10`) — pode repetir |
| `--staging` | onde fica o que reprovou (padrão: `dados_trabalho/staging`) |
| `--json` | o relatório em JSON |

O relatório sai assim:

```
Competencia          Situacao    Detalhe
  2025-05            promovida
  2025-06            promovida
  2026-04            reprovada   a categoria CAIXA LOCAL do balancete (1.200,00) nao bate com os debitos do PDF de despesas locais (0,00)
```

#### As sete validações cruzadas

| # | O que é conferido |
|---|---|
| **V1** | A soma dos saldos finais dos fundos da administradora = a linha `SALDO FINAL` do balancete (a **comparação** — a linha nunca é somada junto dos fundos). |
| **V2** | Os créditos da Conta Condomínio = o total das receitas ordinárias. |
| **V3** | Os débitos da Conta Condomínio = o total das despesas ordinárias. |
| **V4** | O total das receitas extraordinárias = os créditos dos demais fundos. |
| **V5** | O total das despesas extraordinárias = os débitos dos demais fundos. |
| **V6** | A categoria `CAIXA LOCAL` das despesas ordinárias = os débitos do PDF de despesas locais. |
| **V7** | O saldo anterior de **cada fundo** = o saldo final do mesmo fundo na competência anterior. |

**Sobre a V6:** a conta de despesas locais tem movimentos que **não são
despesa** (a "DEVOLUÇÃO DO CAIXA" — o dinheiro que volta ao caixa local). O
balancete também os exclui da categoria `CAIXA LOCAL`, então a conferência
compara os débitos **sem as devoluções**. Os valores **brutos** continuam
gravados em `caixa_local_competencia` (o CHECK de fechamento depende deles).

**Sobre a V4/V5:** a saída do Fundo de Reserva para a conta de investimento
("TRANSFERÊNCIA PARA CONTA INVESTIMENTO") é um débito do fundo, e o balancete
a classifica como despesa extraordinária. A regra confere com o documento, mas
a transferência **não é despesa do condomínio** — é mudança de lugar. Por isso
o painel mostra o aviso "o resultado extraordinário inclui movimentações entre
contas ainda não classificadas" até a Etapa E existir.

#### O que a promoção grava

| Tabela | O que vai |
|---|---|
| `serie_historica_resumo` | Uma linha por fundo (o `RESUMO FINANCEIRO` do balancete) e a linha `SALDO FINAL` (o total do documento, que serve de comparação). |
| `balancete_composicao` | As categorias, por seção (receitas/despesas ordinárias e extraordinárias). |
| `caixa_local_competencia` | O resumo da conta de despesas locais (saldo anterior, remessas, débitos e saldo final). |
| `status_competencia` | O balancete e a conta de despesas locais como `importado`. |
| `fontes_importacao.status` | O arquivo como `importado`. |

O fundo de cada linha é casado pelo **nome normalizado** (sem acento,
maiúsculas): "CONTA BENFEITORIAS" no balancete casa com "Conta Benfeitorias"
no cadastro. É por isso que o `seed.sql` traz os **nomes de exibição**.

#### O extrato da conta de investimento (o BTG)

A conta do BTG tem duas partes — a **conta corrente remunerada** e os
**fundos de investimento** — e o painel trata as duas como **uma conta só**
(a aplicação "Aplicação Financeira", a vinculada ao Fundo de Reserva). O que
o documento diz vira uma linha em `aplicacao_financeira_competencia`:

| Campo | De onde vem |
|---|---|
| `saldo_anterior` | o saldo **líquido** total do Sumário no início do mês |
| `saldo_final` | o saldo **líquido** total do Sumário no fim do mês |
| `aportes` | créditos da conta corrente **−** os resgates internos |
| `resgates` | débitos da conta corrente **−** as aplicações internas |
| `rendimentos` | a variação nominal dos fundos (a linha "Total em fundos") |
| `impostos_tarifas` | zero — os valores do documento são **líquidos** |

O **resgate interno** (o fundo virou conta corrente) e a **aplicação
interna** (a conta corrente virou fundo) são dinheiro que mudou de lugar
**dentro** da conta: não são aporte nem resgate da aplicação. É essa
separação que faz a equação fechar:

```
saldo_final = saldo_anterior + aportes + rendimentos − resgates − impostos
```

(essa mesma equação é o CHECK do banco: `aplicacao_financeira_equacao`).

**As validações do documento** (todas dentro do próprio PDF):

| # | O que é conferido |
|---|---|
| **E1** | O Sumário fecha: conta corrente + fundos = total (no início e no fim do mês). |
| **E2** | A conta corrente fecha: saldo anterior + créditos − débitos = saldo final. |
| **E3** | A posição da conta corrente = o saldo final da movimentação. |
| **E4** | Os resgates internos (vistos na conta corrente) = o total de resgates dos fundos. |
| **E5** | As aplicações internas (vistos na conta corrente) = o total de aplicações dos fundos. |
| **E6** | A equação da aplicação (o `saldo_final` bate com a conta). |

**Um PDF sem rótulos legíveis tem um SEGUNDO leitor (pela identidade contábil).**
O BTG às vezes emite o extrato com os rótulos **vetorizados** (desenhados, não
escritos): só os números saem como texto. Nesse caso o parser usa o **layout
numérico** (`_parse_layout_numerico`), que NÃO depende de rótulo nenhum — ele
procura, por identidade contábil:

* a página do **Sumário** (a com percentuais, ≥12 números e nenhuma data) e
  nela os três blocos de quatro valores: a **conta corrente** é o bloco com os
  4 valores IGUAIS, o **total** é o que fecha bruto inicial = conta + fundos,
  e os **fundos** são o que sobra;
* a linha **"Total em fundos"** (a que fecha bruto − IR = líquido E cujos
  bruto/líquido batem com o Sumário);
* a **competência** pela data mais recente do documento (`dd/mm/aa`).

A leitura só é aceita se **TODAS as conferências fecharem**: a conta corrente
não pode ter mudado no mês (neste layout as movimentações dela não se leem) e
a variação dos fundos tem de bater com a variação do patrimônio. Em qualquer
divergência — ou se os blocos não são encontrados — o documento fica
`recusado`, com a mensagem pedindo **uma nova emissão**. Nunca se chuta valor:
o número só entra se a identidade o provar. (Prova real: o extrato de set/2026,
vetorizado, foi lido por essa via e o resultado — 99.428,81 — é exatamente o
saldo anterior que o extrato de out/2026, rotulado, mostra.)

> **O monitor da conta BTG.** O app antigo mantinha
> `Planilhas/monitor_btg_investimentos.xlsx` (script `monitor_btg.py`). A cópia
> versionável do script está em `scripts/monitor_btg.py` (adaptado para ler os
> PDFs de `dados_origem/` e gravar em `dados_trabalho/monitor_btg/`) e o
> histórico já processado (set e out/2026) foi copiado para
> `dados_origem/monitor_btg/` — fora do Git. Ele serve de **conferência
> cruzada**: os números do monitor batem com os do importador (99.428,81 e
> 41.082,01). A fonte de verdade da posição no painel segue sendo o extrato
> lido pelo importador — o monitor é derivado.

---

### 3.3b Pendentes (F2): os documentos enviados pelo aplicativo

O auditor pode enviar os documentos do mês pelo app (botão **Enviar documentos** no Dashboard, visível só para ele, ou o atalho **Enviar** em cada documento faltante da tela Pendências). O envio apenas **guarda** os documentos no bucket privado `documentos` — ele não processa nada: quem lê o conteúdo é o importador:

```powershell
python -m scripts.importador pendentes `
    --condominio-id "11111111-1111-1111-1111-111111111111"
```

Ou pelo atalho pronto (na raiz do repositório, dá dois cliques e aguarda tecla no fim):

```bat
processar_envios.bat
```

O `.bat` não tem credencial: o importador lê `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY` e `DATABASE_URL` do `.env.local` na raiz (ou do ambiente, que ganha). O `--dsn` explícito, quando informado, tem prioridade sobre tudo.

O que ele faz:

1. Lista as fontes com status `recebido` (os envios pela web) — e só elas.
2. Baixa cada objeto do bucket `documentos` no caminho `{condominio}/{AAAA-MM}/{tipo}/{sha256}.{ext}`.
3. Confere pelo **conteúdo** (nunca pelo nome): o hash SHA-256 tem de bater; o tipo detectado tem de casar com o campo do envio; o período interno tem de casar com a competência escolhida.
4. Em qualquer divergência (ou se o objeto não existe no bucket) → status `recusado` com o motivo; o arquivo **continua no bucket** para correção.
5. Balancete e despesas locais válidos seguem o fluxo existente (validar → promover, na mesma transação e com as mesmas travas).
6. **Extrato da conta de investimento (o BTG)**: tem leitura própria (o PDF não passa pelo detector genérico). O documento é lido, conferido pelas equações da conta e promovido para a aplicação (a posição da conta de investimento, uma linha por competência). Um PDF **sem rótulos legíveis** (os vetorizados) é lido pelo **layout numérico** (pela identidade contábil — ver §3.3); se a identidade não fechar, é **recusado com o motivo** — sem OCR não se chuta valor: o certo é pedir uma nova emissão ao banco.
7. **Extrato da conta corrente** (a planilha `.xls`): o conteúdo continua **não lido** (a leitura da planilha é a ETAPA E). Fica como `recebido`, com a mensagem clara no registro; aparece na cobertura como "recebido (leitura pendente)" — nunca como importado.
8. O importador NÃO apaga objetos do bucket, não loga conteúdo de arquivo e falha em um arquivo não perde os demais.

**A chave de serviço** (`SUPABASE_SERVICE_ROLE_KEY`), que ignora o RLS, fica só no `.env.local` (fora do Git e **fora de qualquer `VITE_`** — a checagem automática `python scripts/verificar_chaves.py` falha o build se ela aparecer no front ou no repositório). O importador filtra sempre pelo condomínio explicitamente (`--condominio-id`, obrigatório).

**Para a chave assinada de leitura** (o auditor abrir o documento): a leitura é pela URL assinada de curta duração — gerada pela Storage API a partir de uma sessão do auditor; a API pública não lê o bucket; o leitor não grava nem lê.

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
corrente, o **extrato do BTG** no formato real — Sumário, movimentação dos
fundos e da conta corrente — e uma amostra **ilegível**, que é o PDF com os
rótulos vetorizados) e **valores fictícios**:

```powershell
python -m scripts.testes.gerar_amostras <pasta>
```

O teste que toca o banco só roda com `DATABASE_URL` configurado; sem ele, ele
é pulado (o resto da bateria continua).

Os testes do D2 (`test_parsers.py` e `test_validacoes.py`) cobrem o parser do
balancete, o da conta de despesas locais, o **fechamento** da conta, cada
validação cruzada — inclusive os cenários que **reprovam** (com o motivo
conferido) — e o do extrato do BTG (a equação da aplicação, as seis
validações do documento e a **recusa** do PDF ilegível).

---

### 3.4 A carga histórica do BTG (`carga_btg_historico`)

A planilha do app antigo (`~\Desktop\condominio\Planilha controle do
condominio.xlsx`, **somente leitura**) traz o histórico da conta de
investimento de 04/2024 a 08/2026. O comando lê a aba `resumo do saldo`,
gera o seed (FORA do Git) e a Auditoria, e carrega o banco:

    python -m scripts.importador carga_btg_historico \
        --extratos dados_origem/documentos \
        --condominio-id <uuid>            # DRY-RUN: nada e' gravado
    # ... conferido o relatorio ...
    python -m scripts.importador carga_btg_historico \
        --extratos dados_origem/documentos \
        --condominio-id <uuid> --aplicar  # grava (2025-05 a 2026-08)

Regras que ele cumpre:

- **As épocas da planilha**: em 04-05/2024 o rendimento está em C; de
  06/2024 em diante, o rendimento está em D e C é a **movimentação
  líquida** do fundo. A coluna G (`TOTAL FUNDO RESERVA`) é ignorada
  (inconsistente).
- **A composição não é inventada**: só vira `aportes`/`resgates` o
  movimento **confirmado por fonte** (as linhas `TRANSFERÊNCIA PARA CONTA
  INVESTIMENTO` nos extratos da conta corrente — as abas `extrato M*` da
  própria planilha e os extratos reais de `--extratos`). Sem fonte, o
  valor fica em `movimentacao_liquida` (aportes/resgates NULL) com aviso
  na Auditoria.
- **Célula vazia = NULL**, nunca zero.
- **A equação é do banco**: a linha que não fecha o CHECK
  `aplicacao_financeira_equacao` é recusada (a pre-verificação espelha o
  cálculo e avisa no relatório), vai para a Auditoria e **nada é
  corrigido sozinho**.
- **O seed completo** (29 competências, 04/2024 a 08/2026) fica em
  `dados_trabalho/btg_historico/`; o banco recebe SOMENTE 2025-05 a
  2026-08 — de 09/2026 em diante o dado vem exclusivamente do extrato
  real do BTG.

**A regra do saldo repetido (a partir de 2026-11):** mês sem extrato do
BTG gera a linha de saldo repetido (`linha_repetida_btg`, para o
consolidador mensal futuro): saldo final da última competência real,
movimento todo NULL, `origem='repetido'`, `competencia_origem` e
`data_ultima_atualizacao` — e a `v_saldos_aplicacoes` IGNORA essas
linhas: a repetição é computada por ela (a "última posição conhecida"),
nunca contada como dado real.

---

## 6. O que ainda NÃO existe (as próximas etapas)

| Etapa | O que falta |
|---|---|
| **E** | O parser do extrato `.xls` da conta corrente, a conciliação, a classificação das transferências entre contas, os comprovantes e o OCR. |
| **36** | A decisão do auditor sobre as 11 ocorrências da carga histórica (o CSV em `dados_trabalho/btg_historico/auditoria_btg_historico.csv`) — em especial 2026-06, que o banco recusou por a equação não fechar; e a aplicação da migration + carga no Supabase REMOTO (aguardando aprovação). |

O D1 **recebe, organiza e registra**; o D2 **lê, confere e promove**. Tudo
isso ainda é local: nada vai para o Supabase hospedado.
