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
