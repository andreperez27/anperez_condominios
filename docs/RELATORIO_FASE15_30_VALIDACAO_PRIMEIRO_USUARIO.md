# Relatorio da FASE 15.30 - Validacao do primeiro usuario e preparacao do vinculo

**Data:** 20/11/2026
**Classificacao:** **APROVADA**
**Objetivo:** validar a conta Auth recem-criada, confirmar o condominio e preparar o SQL definitivo para criar o perfil e o vinculo do primeiro administrador — **sem executar o SQL**.

Fase **somente leitura**. Nao houve INSERT, UPDATE, DELETE, SQL de escrita, criacao de usuario, convite, envio de e-mail, alteracao de Auth/policies/configuracoes/codigo, commit, push ou publicacao. Nenhuma credencial ou token foi exibido. O e-mail do proprietario e mascarado neste documento, embora tenha sido conferido integralmente na consulta.

---

## 1. Via de leitura utilizada

Foi usado o endpoint oficial da **Supabase Management API**:

```text
POST https://api.supabase.com/v1/projects/aejuoiwxzzsxmhhizwau/database/query/read-only
```

- Autenticacao: token ja existente na credencial `Supabase CLI:supabase` do Gerenciador de Credenciais do Windows, lido em memoria e **nunca exibido**.
- Documentacao consultada: `Read only query` — `POST /v1/projects/{ref}/database/query/read-only`, corpo `{"query": "..."}`, escopo `database:read`, resposta 201.
- **Todas as consultas foram SELECT** contra `auth.users`, `public.condominios`, `public.perfis` e `public.membros`. Nenhuma consulta a dados financeiros, moradores ou documentos.

---

## 2. Validacao da conta Auth (Fase 1)

Consulta: `select id, email, email_confirmed_at, last_sign_in_at, banned_until, deleted_at from auth.users where id = '077c743e-c2a5-4e4f-8de9-bfcc95753f91'::uuid`.

| Campo | Resultado | Conclusao |
|---|---|---|
| `id` | `077c743e-c2a5-4e4f-8de9-bfcc95753f91` | **UUID confere** com o informado |
| `email` | confere com o e-mail definido (mascarado neste relatorio) | **conferido integralmente** |
| `email_confirmed_at` | `2026-11-20 22:49:56.107559+00` | **preenchido** — confirmacao obrigatoria atendida |
| `banned_until` | `null` | conta **nao bloqueada** |
| `deleted_at` | `null` | conta **nao excluida** |
| `last_sign_in_at` | `null` | ainda nao fez login — **esperado**, pois o vinculo nao existe |

**Nao foi criada outra conta, nao foi enviado convite e-mail e a conta existente nao foi modificada.**

---

## 3. Validacao do condominio (Fase 2)

Consulta: `select id, nome, ativo from public.condominios where lower(nome) = lower('Residencial Quinta da Niágara')`.

| Campo | Resultado |
|---|---|
| `id` | **`11111111-1111-1111-1111-111111111111`** |
| `nome` | `Residencial Quinta da Niágara` (confirmado tambem por igualdade exata, `length = 29`) |
| `ativo` | `true` |

Conferencias adicionais:

| Consulta | Resultado |
|---|---|
| `count(*) where ativo and lower(nome) = lower('Residencial Quinta da Niágara')` | **1** |
| `count(*) from condominios where ativo` | **1** |
| `count(*) from perfis where lower(email) = lower(<email>)` | **0** |

**Ponto importante:** o UUID retornado e o mesmo do seed (`11111111-...`). Diferente da FASE 15.29 — onde so havia evidencia local —, agora **o ID foi confirmado por consulta ao banco de producao**, com o nome exato e `ativo=true`. Portanto, e seguro utilizá-lo: nao e uma presuncao nem uma reutilizacao cega do seed. Observacao: o console PowerShell renderizou o acento de "Niágara" de forma divergente (`Niǭgara`), mas a consulta por **igualdade exata** retornou a linha e `length(nome)=29`, o que comprova o nome correto.

---

## 4. Estado atual de `perfis` e `membros` (Fase 3)

| Consulta | Resultado | Conclusao |
|---|---|---|
| `select ... from public.perfis where id = '077c743e-...'::uuid` | **vazio** | **ainda nao existe perfil** |
| `select ... from public.membros where perfil_id = '077c743e-...'::uuid` | **vazio** | **ainda nao existe vinculo** |
| `count(*) from perfis where lower(email) = lower(<email>)` | 0 | sem conflito com o indice unico de e-mail |

Estrutura conferida nas migrations: `perfis.id` e PK/FK para `auth.users(id)`; `membros` tem FK `perfil_id → perfis(id)` e `condominio_id → condominios(id)`, coluna `papel` do enum `papel_membro`, `finalidade`, `ativo`, `aceitou_em`, `convidado_em`, e constraint `unique (condominio_id, perfil_id, papel)`. Compativel com o SQL preparado.

---

## 5. SQL definitivo (NAO EXECUTADO)

Versao final, com o `condominio_id` **real confirmado** e verificacao redundante do nome (fail-safe: se o nome nao bater, nao insere):

```sql
-- ============================================================================
-- PRIMEIRO ADMINISTRADOR — SQL DEFINITIVO (FASE 15.30)
-- NAO EXECUTADO. Substituir <email-controlado> pelo e-mail definido.
-- Executar no SQL Editor do Supabase como postgres/supabase_admin.
-- ============================================================================

-- Etapa 1: perfil (id = UUID do auth.users)
insert into public.perfis (id, nome, email)
select u.id, 'Administrador', u.email
from auth.users u
where u.id = '077c743e-c2a5-4e4f-8de9-bfcc95753f91'::uuid
  and lower(u.email) = lower('<email-controlado>')
on conflict (id) do nothing;

-- Etapa 2: vinculo unico com o condominio correto
insert into public.membros (
    condominio_id, perfil_id, papel, finalidade, ativo, aceitou_em
)
select
    '11111111-1111-1111-1111-111111111111',  -- ID real confirmado em producao
    p.id,
    'auditor',
    'Administração do Residencial Quinta da Niágara',
    true,
    now()
from public.perfis p
join public.condominios c
  on c.id = '11111111-1111-1111-1111-111111111111'::uuid
where p.id = '077c743e-c2a5-4e4f-8de9-bfcc95753f91'::uuid
  and lower(c.nome) = lower('Residencial Quinta da Niágara')
  and c.ativo
on conflict (condominio_id, perfil_id, papel) do nothing;

-- Etapa 3: conferencia (somente leitura) — deve devolver exatamente 1 linha
select c.id as condominio_id, c.nome as condominio, p.email,
       m.papel, m.ativo, m.finalidade, m.aceitou_em
from public.membros m
join public.perfis p      on p.id = m.perfil_id
join public.condominios c on c.id = m.condominio_id
where p.id = '077c743e-c2a5-4e4f-8de9-bfcc95753f91'::uuid;
```

### 5.1 Revalidacao do SQL

| Item | Resultado |
|---|---|
| Integridade referencial | `perfis.id = auth.users.id`; `membros.perfil_id → perfis`; `condominio_id → condominios` — **correto** |
| Compatibilidade com migrations | colunas e enum `auditor` conferidos — **correto** |
| Papel | `auditor` — **correto** |
| `ativo` / `aceitou_em` | `true` / `now()` — **correto** |
| Finalidade | preenchida conforme informado — **correto** |
| Protecao contra duplicidade | `on conflict ... do nothing` em ambos — **correto** |
| Falha parcial | statements independentes e idempotentes — **seguro** |
| Identificacao do condominio | ID real + nome exato + `ativo` — **inequivoca** |
| Ausencia de vinculos adicionais | o SQL so insere o vinculo com aquele condominio — **correto** |
| RLS | executado como `postgres` no SQL Editor; app apenas le via helpers — **correto** |

Se a Etapa 3 devolver **0 linhas**, parar. Se devolver **mais de uma**, parar.

---

## 6. Condicoes para o primeiro login (Fase 5)

| Item | Avaliacao |
|---|---|
| `fn_usuario_atual()` | le o claim `sub` do JWT — devolvera o UUID `077c743e-...` |
| `fn_condominios_do_usuario()` | retornara `11111111-...` **apos** o vinculo ser gravado |
| `v_meus_condominios` | retornara o condominio com nome, cidade e UF — o seletor nao aparece (1 condominio) |
| `fn_e_membro(cond, 'auditor')` | true apos o vinculo — habilita escrita e RPCs |
| `SessaoContexto` | escolhe `lista[0].id`; com um unico condominio, nao ha `/sem-vinculo` |
| RLS | policies por `condominio_id` e papel, sem confiar no frontend |
| Conta Auth | confirmada, nao bloqueada, nao excluida — **sem impedimento de login** |

**Unico bloqueio restante para o login util:** a ausencia do perfil e do vinculo, que sera resolvida pelo SQL da secao 5 na etapa autorizada.

---

## 7. Riscos e pendencias

| ID | Item | Severidade | Status |
|---|---|---|---|
| E-01 | UUID do condomínio | ~~ALTO~~ **RESOLVIDO** | confirmado em producao: `11111111-...` |
| E-02 | Nome exato | ~~ALTO~~ **RESOLVIDO** | igualdade exata + length 29 |
| E-03 | Duplicidade | **RESOLVIDO** | 1 condominio ativo, 1 com esse nome |
| E-04 | Perfil/vinculo ausentes | **PENDENTE** | proxima etapa, com autorizacao |
| E-05 | Conflito de e-mail em `perfis` | **RESOLVIDO** | 0 linhas |

Riscos restantes: baixo — o SQL e idempotente e falha com seguranca; a conta esta valida. Nenhum risco CRITICO ou ALTO.

---

## 8. Procedimento para execucao (NAO EXECUTADO)

### A. Criacao do usuario — **concluido antes desta fase**
Conta existente em `auth.users`, UUID `077c743e-...`, e-mail confirmado, habilitada.

### B. Identificacao do condominio — **concluido nesta fase**
`id = 11111111-...`, nome exato, ativo, unico.

### C. Criacao do vinculo — **pendente**
Executar o SQL da secao 5 no SQL Editor (somente com autorizacao explicita).

### D. Validacao — **pendente**
1. Rodar a query de conferencia: exatamente 1 linha, `papel=auditor`, `ativo=true`.
2. Confirmar que nao existem vinculos para outros condominios.
3. Fazer login no app publicado.
4. Confirmar que o painel carrega, sem redirecionamento para `/sem-vinculo`.

---

## 9. Resultado dos testes

| Verificacao | Resultado |
|---|---|
| Consulta `auth.users` por UUID+e-mail | **localizada, confirmada, habilitada** |
| Consulta `condominios` por nome | **1 linha**, ativa, ID confirmado |
| Contagem de condominios ativos | **1** |
| Consulta `perfis` por ID | **vazia** |
| Consulta `perfis` por e-mail | **0 linhas** |
| Consulta `membros` por perfil | **vazia** |
| Escrita remota | **nenhuma** |

---

## 10. Conclusao

**APROVADA.**

Todas as validacoes passaram: a conta Auth existe, o e-mail confere, a confirmacao esta registrada, a conta esta habilitada, o condominio Residencial Quinta da Niágara existe em producao com ID `11111111-...`, nome exato, `ativo=true` e sem duplicidade; e ainda **nao** existem perfil nem vinculo para o usuario. O SQL definitivo foi preparado com o ID real confirmado, finalidade preenchida, papel `auditor`, protecao contra duplicidade e fail-safe.

**Nenhuma alteracao remota foi executada. A criacao do perfil e do vinculo depende de autorizacao explicita do proprietario.**

---

## Entrega final

- **Conta localizada:** sim — UUID `077c743e-c2a5-4e4f-8de9-bfcc95753f91`.
- **E-mail confirmado:** sim — `email_confirmed_at` preenchido.
- **Condominio localizado:** sim — Residencial Quinta da Niágara.
- **UUID real do condominio:** `11111111-1111-1111-1111-111111111111` (confirmado por consulta remota).
- **Perfil existente:** nao.
- **Vinculo existente:** nao.
- **SQL completo:** secao 5.
- **Arquivos criados:** este relatorio e a entrada no diario.
- **Pendencias:** executar o SQL e validar o primeiro login (proxima etapa autorizada).
- **Alteracao remota executada:** **nenhuma**.
