# AMBIENTE DE TESTE — "Residencial Quinta da Niágara"

**Fase:** 1 — ambiente e acesso (Etapa A) · **Data:** 15/11/2026
**Onde roda:** ambiente LOCAL (Docker + Supabase local + Vite). **Nada disso vai para o Supabase hospedado** (Gate C continua bloqueado).

Este documento é o passo a passo para deixar o ambiente local pronto para a
fase de teste: **um condomínio, dois usuários (um auditor e um leitor)**.

---

## 1. O que existe no repositório

| Arquivo | Para que serve |
|---|---|
| `supabase/bootstrap_teste.sql` | O bootstrap (NÃO é migration). Idempotente. Recebe e-mail e papel por `-v`. |
| `supabase/bootstrap/rodar_bootstrap_teste.ps1` | Atalho que roda o bootstrap no banco local. |
| `supabase/bootstrap/criar_usuarios_teste.ps1` | Atalho que cria os 2 usuários de **autenticação** (o caminho canônico continua sendo o Studio local). |
| `config/unidades.yaml` | A lista canônica das 72 unidades (só números, sem nome de morador). |

---

## 2. Passo a passo

### Passo 1 — banco local com migrations e seed

```powershell
iniciar-local.bat          # sobe Docker + Supabase local + Vite
```

Se o banco precisar ser recriado (apaga tudo, inclusive os usuários de auth):

```powershell
supabase db reset
```

> O `db reset` **apaga os usuários** criados no Studio. A ordem importa:
> `db reset` → (bateria de testes) → criar usuários → bootstrap.

### Passo 2 — criar os dois usuários de autenticação

**Studio local** (caminho canônico): <http://127.0.0.1:54323> → *Authentication* → *Users* → *Add user*.

| # | E-mail | Papel no condomínio | Senha |
|---|---|---|---|
| 1 | `<e-mail do auditor>` | `auditor` | a senha que você escolher |
| 2 | `<e-mail do leitor>` | `leitor` | a senha que você escolher |

> Os e-mails de teste desta fase foram definidos **fora do repositório** (ele
> é público). Use os mesmos e-mails nos dois comandos abaixo — o bootstrap
> os recebe por `-v` e nunca os grava em arquivo.

Atalho equivalente (mesmo resultado pela API administrativa do Supabase local):

```powershell
pwsh -File supabase\bootstrap\criar_usuarios_teste.ps1 `
    -Email1 <e-mail do usuário 1> -Senha1 <senha> `
    -Email2 <e-mail do usuário 2> -Senha2 <senha>
```

### Passo 3 — rodar o bootstrap

```powershell
pwsh -File supabase\bootstrap\rodar_bootstrap_teste.ps1 `
    -EmailUsuario1 <e-mail do usuário 1> -PapelUsuario1 <papel> `
    -EmailUsuario2 <e-mail do usuário 2> -PapelUsuario2 <papel>
```

O script imprime a conferência final (condomínio, unidades, fundos, membros,
políticas). Se o usuário ainda não existir no Studio, ele **avisa** e segue —
basta criar o usuário e rodar de novo (o bootstrap é idempotente).

### Passo 4 — entrar no app

`http://127.0.0.1:3000` (ou a porta que o Vite indicar). Entre com cada
usuário e confira o que o papel permite (seção 5).

---

## 3. O que o bootstrap cria

| Objeto | Resultado |
|---|---|
| `condominios` | 1 linha: **Residencial Quinta da Niágara** (Santo André/SP). O `cnpj` fica **vazio** — o CNPJ real não entra no ambiente de teste nem no Git (o repositório é público). |
| `fundos` | 5 **ativos**: Conta Condomínio (CC), Conta Benfeitorias (BENF), Fundo de Reserva (FR), Manutenção de Pintura (PINT), Salão de Festas (SAL). |
| `fundos` (inativos) | **Porta Automática** (PA) e Aplicação Financeira (APL) — mantidos, mas **inativos** (o balancete tem 5 fundos; PA está fora do escopo deste ambiente). |
| `rubricas` | A rubrica **RENDIMENTO_APLICACAO** (receita) passa a ter como fundo padrão a **Conta Condomínio** — ela apontava para o fundo APL, que agora está inativo, e uma rubrica apontando para fundo inativo quebraria a classificação por fundo. A conta de origem `1026 REND.APLIC.FINANC` já apontava para o fundo CC (o rendimento é creditado na conta corrente). O bootstrap **falha** se sobrar rubrica em fundo inativo. |
| `unidades` | 72, só os **números** de `config/unidades.yaml`. `descricao` vazia (nenhum nome de morador). |
| `config_visibilidade` | As 4 políticas dos papéis de negócio (mesma linha de base do gatilho da migration `03000`/`03010`). |
| `perfis` + `membros` | 2 usuários, com o **papel** informado e a **finalidade** preenchida (base da minimização LGPD). |

**Por que o condomínio do seed é reaproveitado:** o seed já traz o catálogo
completo (31 rubricas, 55 aliases, 19 contas de origem) e o índice único dos
aliases é por rubrica — duplicar o catálogo para um condomínio novo seria
frágil. O bootstrap, portanto, *transforma* o condomínio de configuração no
condomínio de teste (mesmo id, nome e rótulos certos). O ambiente de teste
fica com **um único condomínio**.

---

## 4. Regras de negócio que o bootstrap garante (por código, não por comentário)

- **A rubrica CAIXA_LOCAL (conta contábil 1723) NÃO tem fundo próprio.** O
  caixa local é o *rastreio do adiantamento/reembolso do síndico*, não uma
  conta: o dinheiro está na Conta Condomínio. O bootstrap **falha** se
  existir um fundo "CAIXA LOCAL".
- **Nenhuma rubrica pode apontar para um fundo inativo** (o bootstrap falha
  se sobrar uma).
- **Nenhum dado real:** sem CNPJ, sem e-mail, sem nome de morador, sem valor.
  Os e-mails e papéis entram por `-v` e **nunca ficam no arquivo**.
- **Idempotente:** rodar duas vezes produz o mesmo estado (verificado por
  hash de estado no teste da Etapa A).

> **Dependência do seed (pendência aberta):** o bootstrap reaproveita o
> condomínio do seed — que é quem carrega o **catálogo** (31 rubricas,
> 55 aliases, 19 contas de origem). No Supabase **hospedado o seed não roda**
> (o `db push` só aplica migrations). Portanto, **antes do Gate C**, o
> catálogo precisa de um **caminho versionado próprio** (migration de
> catálogo, ou bootstrap remoto equivalente), senão o condomínio de teste
> nasce sem taxonomia.

---

## 5. O que cada papel enxerga (prova de isolamento)

| | Auditor | Leitor |
|---|---|---|
| Entra no app | ✅ | ✅ |
| Vê o condomínio no cabeçalho | ✅ | ✅ |
| `fn_resumo` com granularidade **fundo** | ✅ | ✅ |
| `fn_resumo` com granularidade **unidade** | ✅ | ❌ **42501** (`granularidade unidade nao permitida (permitida ate fundo)`) |
| `fn_resumo` com granularidade **rubrica** | ✅ | ❌ **42501** |
| `fn_lancamentos` (leitura nominal) | ✅ | ❌ **42501** (`sem permissao para ler lancamentos deste condominio`) |
| `SELECT` direto em `lancamentos` / `unidades` / `pendencias` | ❌ sem privilégio (nenhum papel tem `SELECT` direto em tabela de detalhe) | ❌ sem privilégio |
| `v_serie_historica` (gate de granularidade) | ✅ | 0 linhas |
| Módulos do menu | 16 (inclui *Relatórios*, *Auditoria*, *Importação*, *Unidades*, *Configurações*) | 6 (Dashboard, Receitas, Despesas, Extratos e balancetes, Conciliação, Pendências e cobertura) |

O isolamento é do **banco**, não da interface: a interface apenas esconde o
que o papel não permite.

---

## 6. Como desfazer

```powershell
supabase db reset      # volta tudo ao seed (o condomínio volta ao nome de configuração)
```

O bootstrap nunca é migration: ele **não** entra no `supabase db push` e
**não** vai para o ambiente hospedado.

---

## 7. Etapa B — dados de apoio ao painel (saldos, composição e caixa local)

### 7.1 O que existe agora no banco

| Objeto | O que é |
|---|---|
| `v_saldos_fundos_competencia` | Saldo por fundo e competência (lado balancete): saldo anterior, créditos, débitos e saldo final. Uma linha por fundo ativo (`escopo='fundo'`) e uma linha de total (`escopo='total'`) que é a **soma dos 5 fundos**. |
| `caixa_local_competencia` | Espelho do PDF "Conta Despesas Locais" por competência: `saldo_anterior`, `creditos_remessas`, `debitos_despesas`, `saldo_final` (dado de origem, com CHECK de fechamento), `saldo_balancete` e `data_adiantamento_aberto_mais_antigo` (derivado pelo importador). |
| `v_caixa_local` | Números do caixa local + **"a comprovar"** + a idade do adiantamento em aberto mais antigo. |
| `balancete_composicao` + `v_balancete_composicao` | Composição do balancete (receitas/despesas ordinárias e extraordinárias, por categoria). **Só o auditor lê** (mesmo gate de granularidade da `v_serie_historica`); o leitor vê só os totais, derivados da view por fundo. |

**A regra do saldo total:** o saldo total é a **soma dos 5 fundos**. A linha
`SALDO FINAL` do RESUMO FINANCEIRO do balancete serve de **comparação** e
**nunca** é somada junto com os fundos (o teste `S9` prova isso: somar
duplicaria o total).

**O caixa local não entra no saldo total** — ele é o rastreio do
adiantamento/reembolso do síndico, não uma conta. Aparece no painel apenas no
cartão "A comprovar".

### 7.2 A fixture fictícia

`supabase/fixtures/ambiente_teste.sql` (100% fictícia, **fora** de
`migrations/`) monta 3 competências (2026-08, 2026-09 e 2026-10) com:

- as 5 linhas de fundo do RESUMO FINANCEIRO + a linha `SALDO FINAL`;
- a composição do balancete (4 seções, por categoria);
- a conta de despesas locais, com **dois meses de adiantamento em aberto**
  (agosto: R$ 500,00 · setembro: R$ 300,00 · outubro: R$ 0,00 — "tudo
  comprovado");
- o status de cada competência por fonte (o **extrato** fica `sem_fonte` de
  propósito: a Etapa B traz só o lado balancete).

Para carregar no ambiente de uso:

```powershell
docker cp supabase\fixtures\ambiente_teste.sql <container>:/tmp/f.sql
docker exec <container> psql -U postgres -d postgres -v ON_ERROR_STOP=1 -f /tmp/f.sql
```

É **idempotente** (ids fixos + `on conflict do nothing`): pode recarregar
sem duplicar nada. Na bateria de testes, a fixture é carregada dentro da
transação do teste 21 e revertida no fim (nada sobra no banco).

### 7.3 O que a fixture garante (e a bateria verifica)

| Relação | Teste |
|---|---|
| Soma dos 5 saldos finais = `SALDO FINAL` do resumo (nos 3 meses) | `S8` |
| A linha `SALDO FINAL` não entra na soma | `S9` |
| O caixa local não entra no saldo total | `S11`, `S12` |
| Créditos da Conta Condomínio = total de receitas ordinárias | `C1` |
| Débitos da Conta Condomínio = total de despesas ordinárias | `C2` |
| Receitas extraordinárias = créditos dos 4 fundos ≠ Conta Condomínio | `C3` |
| Despesas extraordinárias = débitos dos 4 fundos ≠ Conta Condomínio | `C4` |
| Categoria "CAIXA LOCAL" = débitos do caixa local do mês | `C5` |
| O leitor lê os totais mas **não** a composição por categoria | `A1`, `A3` |
| O condomínio alheio vê **0** linhas | `A8`, `A9`, `A10` |
| Grants e RLS das tabelas e views novas | `G1`…`G4` |

### 7.4 A convenção de sinal do caixa local (pendente de validação)

A convenção adotada é a do PDF: `saldo_final = saldo_anterior +
creditos_remessas - debitos_despesas`. O sinal **não** é assumido pelo código
(um saldo negativo é aceito). A leitura de "quanto falta comprovar" usa a
convenção documentada, mas ela só pode ser **confirmada com um mês real que
tenha adiantamento** — por isso há um teste **marcado** (`T-PENDENTE-01`) na
bateria: ele fica registrado como pendente, sem reprovar o build.

---

## 8. Etapa C — as telas iniciais

### 8.1 O que o Dashboard mostra (3 linhas)

1. **Saldo** — o "Saldo total" (as contas na administradora **+** as aplicações, com
   o valor de cada parte no rodapé do card e a composição ao clicar), um card
   por fundo (saldo final em destaque; saldo anterior, créditos e débitos no
   detalhe) e o "A comprovar (caixa local)": **neutro** com "tudo
   comprovado" em zero, **alerta** (ícone + texto, nunca só cor) acima de
   zero, com a idade do adiantamento em aberto mais antigo.
2. **Mês** — Receitas ordinárias (créditos da Conta Condomínio), Despesas
   ordinárias (débitos da Conta Condomínio), Despesas locais (os débitos do
   caixa local, com o % das despesas ordinárias) e o Resultado ordinário; ao
   lado, a "Variação do saldo no mês" (resultado ordinário + resultado
   extraordinário + movimentações entre contas, que são neutras).
3. **Gráficos** — a evolução do saldo total (3 meses) e as Despesas por
   categoria (da composição do balancete). **Quem não passa no gate de
   granularidade vê o aviso de acesso restrito, sem nenhum dado.**

### 8.2 A regra do saldo total (e as aplicações)

O Fundo de Reserva tem **duas contas**: a conta do fundo na administradora e uma
conta de investimento administrada pelo síndico. O BTG não aparece no
extrato nem no balancete da administradora.

| Card | O que mostra |
|---|---|
| Saldo total | **Contas na administradora** (que conferem com o balancete) **+ Aplicações** (que vêm do extrato do síndico) — os dois separados |
| Fundo de Reserva | As duas contas (administradora + aplicação) e o total |
| Variação do saldo no mês | Resultado ordinário + resultado extraordinário + movimentações entre contas (neutras) |

A invariante do balancete **segue igual**: a soma dos 5 fundos da administradora é
comparada com a linha `SALDO FINAL` — nunca somada com ela.

**Uma aplicação cujo extrato do mês não chegou** não entra no saldo do mês:
o painel mostra a **última posição**, com o mês dela e um alerta ("sem
extrato desde ago/2026 — N meses em atraso"). Uma aplicação que **nunca**
recebeu extrato tem posição **desconhecida** (nunca zero).

### 8.3 As telas do menu

| Tela | O que é |
|---|---|
| **Dashboard** | o painel de 3 linhas |
| **Conciliação** | a conciliação por fundo (os Lançamentos e as Transferências internas ficam aqui) |
| **Pendências e cobertura** | o checklist dos **4 documentos** de cada mês (extrato, balancete, despesas locais e o extrato da conta de investimento) + as pendências abertas |

O checklist é lido do que **realmente existe** em `fontes_importacao`: o
documento que não chegou aparece como "não recebido" — nenhum status é
inventado. A falta do **extrato da conta de investimento** é **pendência de
auditoria**.

O **leitor** vê só o *status* dos documentos (a data de recebimento e a
origem do arquivo são restritas ao papel nominal).

### 8.4 O seletor de competência

Lista **só as competências que têm dado** (saldo do balancete importado ou
documentos recebidos); o padrão é a mais recente.

### 8.5 Extrato Analítico — lançamento é o dado base

**Regra de projeto (atualização do plano da Etapa C).** O extrato
(`lancamentos`) é a fonte única do que a tabela mostra. Classificação
(`lancamento_rubrica`) e mapeamento de contas (`contas_origem`) são **camadas
de análise**, não pré-requisito de leitura. Nenhuma classificação manual foi
feita até agora; a reimportação não perde trabalho do usuário.

A tabela do **Extrato Analítico** da competência selecionada deve:

1. listar **todos os lançamentos ativos da competência**, independentemente
   de existir classificação ou de o código de conta estar mapeado;
2. agrupar por conta **quando houver código mapeado**, mantendo os lançamentos
   com código não mapeado em um grupo próprio, **"Sem conta mapeada"** — sem
   descartá-los e sem inventar rubrica;
3. mostrar **subtotal de débito e de crédito por grupo** e o total da
   competência calculado sobre os lançamentos, nunca sobre classificações;
4. exibir um indicador discreto de **"pendente de classificação"**
   **separado** do indicador de documento (`v_lancamentos_com_documentos`):
   documento ausente e classificação ausente são estados distintos e não se
   substituem;
5. manter valor, saldo e totais **idênticos** com ou sem classificação. A
   ausência de classificação nunca altera número — apenas o rótulo neutro.

Superfícies de leitura já conferidas: `fn_resumo` usa `LEFT JOIN` com
`lancamento_rubrica`/`rubricas` (sem perda; o grupo `sem_rubrica` aparece na
granularidade `rubrica`); `v_resultado_liquido` e os agregados de saldo não
dependem de classificação. `v_lancamentos_com_documentos` não faz `JOIN` com
classificação nem com mapeamento — apenas subconsultas em
`documento_lancamento`. A exceção conhecida é
`v_resumo_competencia_rubrica`, que usa `JOIN` interno e por isso exclui
lançamentos sem classificação; ela **não** alimenta o Dashboard nem o Extrato
e não deve ser usada como fonte destes números.



### 8.6 Atualização do plano da Etapa C — dois blocos no Extrato Analítico

Esta seção **atualiza e complementa a 8.5**. A tela do Extrato Analítico passa
a ter **dois blocos financeiros separados**, mais a tabela detalhada:

**(a) Saldos por fundo da administradora** — como hoje, com o total próprio
de `R$ XX.XXX,XX` (valor real mascarado neste documento versionado). É o lado
balancete/Conta Condomínio e não inclui a aplicação financeira.

**(b) Bloco "Aplicações financeiras (BTG)"** — separado, com `saldo anterior`,
`aportes`, `retiradas` (o campo `resgates` do banco, rotulado de forma a não
confundir com resgates internos entre fundos), `rendimento` e `saldo final`.
O saldo final do BTG é `R$ XX.XXX,XX`. **Nenhum valor deste bloco entra nos
totais de créditos e débitos do bloco (a)**: as duas pontas da transferência
(saída no Fundo de Reserva da administradora e entrada na conta BTG) não
podem ser somadas duas vezes.

**Saldo total geral** — mostrado à parte, como `administradora + aplicações`,
com o rótulo explicando que as transferências entre elas são internas e não
alteram o total.

**Tabela de lançamentos detalhados** — abaixo dos dois blocos: todos os
lançamentos ativos da competência, independentemente de classificação,
agrupados por conta quando houver código mapeado; os não mapeados ficam no
grupo "Sem conta mapeada". Cada grupo tem subtotal de débito e de crédito.
Coluna de documento com ícone verde (confirmado), lupa (visualizar) e ação
de anexar; indicador discreto de **classificação pendente**, separado do
indicador de documento.

**Competência sem lançamentos importados** — o Extrato Consolidado deve
dizer explicitamente **"lançamentos ainda não importados"**, em vez de um
traço. O traço sugere dado zerado; a frase distingue "ausência de carga" de
"valor zero".
