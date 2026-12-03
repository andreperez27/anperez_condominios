# Relatorio da FASE 15.26 - Preparacao do primeiro administrador de producao

**Data:** 20/11/2026
**Classificacao:** **APROVADA COM RESSALVAS**
**Objetivo:** auditar a estrutura real de usuarios/membros/permissoes do projeto Supabase de producao (`aejuoiwxzzsxmhhizwau`) e preparar um procedimento seguro para criar o primeiro administrador.

Fase **somente de leitura**. Nao houve criacao de usuario, convite, envio de e-mail, SQL, alteracao de tabelas/policies/configuracoes, codigo, commit, push ou deploy. Nenhum e-mail pessoal, credencial ou token foi exibido ou registrado neste relatorio.

---

## 1. Auditoria do projeto de producao

### 1.1 Usuarios em Auth > Users

A CLI `supabase` esta autenticada e confirmou o projeto (`anperez_condominios`, ref `aejuoiwxzzsxmhhizwau`, `ACTIVE_HEALTHY`, `linked=true`). **Nao foi possivel consultar a lista de usuarios do Auth remoto** com as ferramentas disponíveis sem expor um token de acesso — a CLI permite listar projetos, mas nao expoe uma acao de leitura de usuarios, e a Management API exigiria um token que nao foi lido.

**Premissa adotada (informada pelo usuario e coherente com o erro de login observado):** nao existe nenhuma conta cadastrada no Supabase de producao. As contas da versao local (dominios `.test`) nao existem no remoto.

### 1.2 Usuario administrador

Nenhum administrador conhecido no remoto. Alem disso, **nao existe nenhuma coluna ou tabela que marque "administrador"** — o poder administrativo e expresso por uma linha em `public.membros` com `papel = 'auditor'` (ver 1.6).

### 1.3 Estrutura real das tabelas (migrations versionadas)

| Tabela / tipo | Campos relevantes | Origem |
|---|---|---|
| `public.condominios` | `id uuid`, `nome`, `cnpj`, `ativo` | migration `20261111000200` |
| `public.perfis` | `id uuid primary key references auth.users(id) on delete cascade`, `nome`, `email` (unico por `lower(email)`) | migration `20261111000200` |
| `public.membros` | `id`, `condominio_id → condominios`, `perfil_id → perfis`, `papel papel_membro`, `finalidade`, `ativo`, `convidado_em`, `aceitou_em`; unico por `(condominio_id, perfil_id, papel)` | migration `20261111000200` |
| `public.convites` | `condominio_id`, `email`, `papel`, `token_hash`, `expira_em`, `aceito_em` | migration `20261111000200` |
| `public.papel_membro` (enum) | `auditor`, `leitor`, `sindico`, `conselho_fiscal`, `admin_plataforma` | migration `20261111000100` |

O seed cria o condominio ficticio com ID `11111111-1111-1111-1111-111111111111` (`Condominio Residencial Modelo`). **Confirmar no Table Editor** que esse condominio existe no remoto antes de vincular o administrador.

### 1.4 Associacao entre `auth.uid()` e o usuario da aplicacao

O projeto nao usa `auth.uid()` diretamente nas funcoes privilegiadas: usa `public.fn_usuario_atual()` (migration `20261111000260`), que le o claim `sub` do JWT dos GUCs `request.jwt.claim.sub` / `request.jwt.claims` e devolve o **uuid do `auth.users`**. Esse uuid e exatamente `perfis.id` (FK). A cadeia e:

```text
JWT sub (auth.users.id)
   → public.perfis.id
   → public.membros.perfil_id
   → public.membros.papel (no condominio da linha)
```

### 1.5 Associacao usuario × condominio

- `public.fn_condominios_do_usuario()` — devolve os `condominio_id` de `membros` onde `perfil_id = fn_usuario_atual()` e `ativo = true`.
- `public.fn_papeis_do_usuario(condominio_id)` — devolve os papeis do usuario naquele condominio.
- `public.fn_e_membro(condominio_id, papel)` — booleano usado em policies e funcoes.
- `public.v_meus_condominios` — view `security_barrier` com id/nome/cidade/uf dos condominios do usuario; e o que o front consome para montar o seletor. Sem linha em `membros`, a view devolve vazio e o app mostra `/sem-vinculo`.

### 1.6 Campo que identifica o administrador

**`public.membros.papel = 'auditor'`.** As policies concedem ao `auditor` escrita em praticamente todas as tabelas de negocio e leitura em todas; `leitor` tem acesso apenas a agregados. O valor `admin_plataforma` existe no enum, mas esta marcado como "futuro" e **nao e usado em nenhuma policy** — nao deve ser atribuido.

### 1.7 Politicas RLS

- Todas as tabelas de negocio usam `enable row level security` **e** `force row level security`.
- `revoke` triplo (`public`, `anon`, `authenticated`) em todas; somente grants explicitamente permitidos permanecem.
- `perfis`: policy `perfis_leitura_proprio` — `id = fn_usuario_atual()`.
- `membros`: policy `membros_leitura_proprio` — `perfil_id = fn_usuario_atual()`. **Nao ha policy de INSERT/UPDATE** para `authenticated` — a escrita so e possivel pelo `app_owner` (BYPASSRLS) ou pelo `postgres`.
- `condominios`: `condominios_leitura` via `fn_acessa_condominio(id)`.
- `convites`: leitura/escrita somente para `auditor` do condominio.
- views agregadas: `security_barrier = true`, filtro de tenant interno, sem colunas de identificacao.

### 1.8 RPC ou procedimento seguro para o primeiro administrador

**Nao existe.** A busca nas migrations encontrou apenas helpers de **leitura** (`fn_e_membro`, `fn_papeis_do_usuario`, `fn_condominios_do_usuario`, `fn_usuario_atual`) e **nenhum** `insert into public.perfis` / `public.membros`. O unico procedimento de vinculacao e `supabase/bootstrap_teste.sql`, que roda **localmente** via psql e:

1. localiza o usuario em `auth.users` pelo e-mail;
2. insere em `public.perfis` (`id = auth.users.id`);
3. insere em `public.membros` com papel, `finalidade`, `ativo = true` e `aceitou_em = now()`.

Esse script e a referencia da estrutura, mas **nao pode ser aplicado ao remoto sem adaptacao** (usa `current_setting('anperez.*')`, ID fixo e credencial local).

---

## 2. Auditoria do bootstrap

**Conclusao:** o projeto nao possui um procedimento de inicializacao do primeiro administrador no ambiente remoto. O que existe e um fluxo de convite do proprio Supabase Auth (ja configurado no front e nos templates da FASE 15.14D) **mais** uma vinculacao manual privilegiada em `perfis`/`membros`.

Proposta segura, usando apenas a estrutura real encontrada:

### Etapa 1 — criar a conta de autenticacao

- No Supabase Studio: **Authentication → Users → Invite user**, com um **e-mail controlado pelo administrador**.
- Isso cria a linha em `auth.users` e envia o convite com o template configurado (`{{ .TokenHash }}`, `type=invite`), que leva ao callback do app e permite definir a senha.
- Alternativa se o e-mail nao puder ser recebido: **Add user** com confirmacao manual e senha definida pelo proprio administrador no Studio. Nao compartilhar a senha.
- Resultado: `auth.users` com e-mail confirmado (`email_confirmed_at` preenchido) — necessario porque `mailer_autoconfirm=false`.

### Etapa 2 — vincular ao condominio (SQL privilegiado)

Executar no **SQL Editor do Supabase** (como `postgres`/`supabase_admin`), apos confirmar o UUID do usuario e o ID do condominio:

```sql
-- Substituir <email-controlado> pelo e-mail da conta criada na Etapa 1.
insert into public.perfis (id, nome, email)
select u.id, 'Administrador', u.email
from auth.users u
where lower(u.email) = lower('<email-controlado>')
on conflict (id) do nothing;

insert into public.membros (
    condominio_id, perfil_id, papel, finalidade, ativo, aceitou_em
)
select '11111111-1111-1111-1111-111111111111',
       p.id,
       'auditor',
       'Administracao e auditoria da contabilidade do condominio',
       true,
       now()
from public.perfis p
where lower(p.email) = lower('<email-controlado>')
on conflict (condominio_id, perfil_id, papel) do update
    set ativo = excluded.ativo,
        finalidade = excluded.finalidade;
```

Este SQL **nao foi executado** nesta fase. Ele nao desabilita RLS, nao cria role, nao concede privilege e nao altera policies — apenas grava nas duas tabelas de associacao usando a credencial administrativa legitima do banco.

### Etapa 3 — primeiro acesso

- Abrir `https://andreperez27.github.io/anperez_condominios/login` e entrar com a conta criada.
- O front deve carregar o painel. Se aparecer `/sem-vinculo`, a vinculacao da Etapa 2 nao foi gravada (ou o `condominio_id` esta errado).

### Etapa 4 — verificacao das permissoes

No SQL Editor (leitura):

```sql
select c.nome, m.papel, m.ativo, m.finalidade
from public.membros m
join public.perfis p on p.id = m.perfil_id
join public.condominios c on c.id = m.condominio_id
where lower(p.email) = lower('<email-controlado>');
```

Criterio: exatamente uma linha ativa com `papel = auditor` e `finalidade` preenchida. No app: painel carrega, modulo de conciliacao e pendencias acessiveis, e nenhuma tela de "sem vinculo".

---

## 3. Proposta operacional resumida

| Item | Definicao |
|---|---|
| Operacao | 1 convite de usuario no Auth + 2 INSERTs privilegiados (`perfis`, `membros`) |
| Quem podera acessar | apenas o titular do e-mail controlado, com papel `auditor` no condominio |
| Dados necessarios | e-mail controlado, UUID do usuario em `auth.users`, ID do condominio no Table Editor |
| Vinculacao | `perfis.id = auth.users.id`; `membros.perfil_id = perfis.id`; `membros.papel = 'auditor'` |
| Verificacao | query de conferencia acima + primeiro login sem `/sem-vinculo` |
| Reversao | remover a linha de `membros` → remover `perfis` → (ultimo recurso) remover o usuario em `auth.users`. A FK `perfis.id → auth.users` e `on delete cascade`, entao remover o usuario apaga perfil e membro automaticamente. Nao ha outras tabelas dependendo deste usuario antes do primeiro acesso |

---

## 4. Riscos

| ID | Risco | Mitigacao |
|---|---|---|
| B-01 | Nao existe RPC de bootstrap — exige SQL privilegiado no painel | usar SQL Editor com conta admin; revisar o SQL antes de executar; nunca desabilitar RLS |
| B-02 | `admin_plataforma` parece "administrador", mas nao tem policy | usar `auditor`, que e o papel administrativo real |
| B-03 | Condominio do seed pode nao existir no remoto | confirmar em Table Editor antes do INSERT; se nao existir, criar o condominio como configuracao (sem dado real) |
| B-04 | Convite depende do SMTP configurado | verificar recebimento; se falhar, usar Add user com confirmacao manual |
| B-05 | E-mail/senha errados geram mensagem generica no app | confirmar `email_confirmed_at` no Studio antes do primeiro login |
| B-06 | Reversao em cascata | comecar pela linha de `membros`; so remover o usuario como ultimo recurso |

---

## 5. Sequencia recomendada

1. Confirmar no painel: condominio existe, Auth > Users vazio (conforme informado).
2. Criar a conta (convite ou Add user) com e-mail controlado.
3. Confirmar que `email_confirmed_at` esta preenchido.
4. Executar os INSERTs de `perfis` e `membros` com papel `auditor`.
5. Conferir a query de verificacao.
6. Fazer o primeiro login no app e confirmar que o painel carrega.
7. Somente depois, retomar os testes A/B da FASE 15.25 e seguir a matriz.

---

## 6. Parecer final

**APROVADA COM RESSALVAS.**

A auditoria identificou a estrutura real: `auth.users` → `perfis.id` → `membros.perfil_id`, com o papel administrativo expresso por `membros.papel = 'auditor'`; RLS FORCE e revoke triplo protegem as tabelas; helpers de leitura associam usuario, papel e condominio. **Nao existe RPC de bootstrap** — o primeiro administrador exige um convite/Add user no Auth seguido de dois INSERTs privilegiados, para os quais o SQL foi preparado e **nao executado**.

Ressalva: nao foi possivel consultar diretamente a quantidade de usuarios no Auth remoto sem expor um token; a informacao do usuario (nenhuma conta de producao) foi adotada como premissa, coherente com o erro de login observado.

**Nada foi criado, enviado ou alterado. Aguardo autorizacao expressa antes de qualquer criacao de usuario ou alteracao remota.**
