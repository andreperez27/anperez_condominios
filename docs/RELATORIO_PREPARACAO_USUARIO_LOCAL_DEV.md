# Preparação para criar o mesmo usuário nos ambientes Local e DEV

**Data:** 27/11/2026  
**Etapa:** auditoria e planejamento — **nenhuma escrita foi executada**  
**Classificação da auditoria: CONCLUÍDA COM RESSALVAS.**

---

## 1. Objetivo e limites

Preparar a criação, nos ambientes **Supabase Local de trabalho** e **Supabase DEV remoto (`hjaknwsxarykuvjftbte`)**, do mesmo usuário de acesso usado em PROD:

- E-mail de referência: `andre.270378@gmail.com`
- Condomínio: Residencial Quinta da Niágara
- PROD: `aejuoiwxzzsxmhhizwau` — somente leitura nesta etapa

Nesta etapa **não** foram criados usuários, alteradas senhas, inseridos registros, modificados vínculos, executadas migrations, reset/seed, sincronizações, commit/push/deploy. Nenhum container ou volume foi iniciado, parado ou reiniciado. Docker não foi tocado.

---

## 2. Situação atual do usuário nos três ambientes

| Ambiente | `auth.users` com o e-mail | `public.perfis` com o e-mail | `public.app_users` | Observação |
|---|---|---|---|---|
| Local (`127.0.0.1:54322`, projeto `anperez_testes`) | **Ausente** | **Ausente** | Tabela não existe | 9 usuários de Auth; nenhum com o e-mail informado |
| DEV (`hjaknwsxarykuvjftbte`) | **Ausente** | **Ausente** | Tabela não existe | 9 usuários de Auth: 4 artificiais da E6.5.3 + 5 fixtures de pgTAP |
| PROD (`aejuoiwxzzsxmhhizwau`) | **Não confirmável com as credenciais disponíveis** | Não confirmável | Não confirmável | A chave anon/publica não lê `auth.users` nem tabelas `public` (401/42501); a referência do usuário e do papel veio do solicitante |

A ausência no Local e no DEV foi confirmada por SQL somente leitura. Em PROD, a API REST com chave pública confirmou apenas que o projeto está acessível (`/auth/v1/settings` HTTP 200), com `disable_signup=true` e confirmação de e-mail obrigatória; não expõe usuários. **Não foi usada nem solicitada chave `service_role` de PROD.**

---

## 3. Estrutura confirmada (sem presumir nomes)

Tabelas e colunas verificadas por `information_schema`/`pg_catalog`:

- `auth.users` — `id`, `email`, `email_confirmed_at`, metadados. Não foi lido nem registrado nenhum hash de senha, token ou sessão.
- `public.perfis` — `id uuid`, `nome text`, `email text`, `criado_em timestamptz`. **Não existe `public.app_users`**; a tabela de perfil efetiva é `public.perfis`.
- `public.membros` — `id`, `condominio_id`, `perfil_id`, `papel papel_membro`, `finalidade`, `ativo`, `convidado_em`, `aceitou_em`, `criado_em`.
- `public.condominios` — `id`, `nome`, `cidade`, `uf`, `ativo`.
- `public.config_visibilidade` — `condominio_id`, `papel`, `granularidade_max`, `limiar_minimo_unidades`, `bloqueia_unidade`, `atualizado_por`.
- Enum `papel_membro`: `auditor`, `leitor`, `sindico`, `conselho_fiscal`, `admin_plataforma`.
- Relação de identidade: nos dois ambientes auditados, **`public.perfis.id = auth.users.id`** (confirmado nos usuários de referência).

### Usuários de referência já presentes no Local

| E-mail | `perfil_id = auth id` | Condomínio | Papel | Ativo |
|---|---|---|---|---|
| `auditor@niagara.perez` | `8122c0c9-5eb9-4e02-9a22-17a422ebc423` | Quinta da Niágara (`11111111-1111-1111-1111-111111111111`) | `auditor` | sim |
| `user@niagara.cond` | `109e585a-520d-4294-b13d-ef434123ab40` | Quinta da Niágara | `leitor` | sim |

Condomínio Quinta da Niágara no Local: `11111111-1111-1111-1111-111111111111`, nome `Residencial Quinta da Niágara`, ativo.

No DEV existe o mesmo UUID `11111111-...`, mas com nome sintético `Condominio Residencial Exemplo` (originado do `seed.sql`) e `config_visibilidade` já contém os quatro papéis de negócio, inclusive `auditor` (`granularidade_max=unidade`, `limiar=0`, sem bloqueio de unidade).

### Como o login é vinculado ao condomínio

- `fn_usuario_atual()` lê o claim JWT (`request.jwt.claim.sub` / `request.jwt.claims`) e devolve o UUID do usuário.
- `fn_condominios_do_usuario()`, `fn_e_membro(condominio_id, papel)` e `fn_acessa_condominio(condominio_id)` derivam os vínculos de `public.membros`.
- `public.v_meus_condominios` filtra `condominios` por `fn_condominios_do_usuario()`.
- RLS: `perfis_leitura_proprio` (`id = fn_usuario_atual()`), `membros_leitura_proprio` (`perfil_id = fn_usuario_atual()`), `condominios_leitura` (`fn_acessa_condominio(id)`).
- Frontend: `front/src/context/SessaoContexto.jsx:59-92` consulta `v_meus_condominios`, ordena a lista e define `condominioAtivo` (com preferência salva no `localStorage`); todas as RPCs recebem `p_condominio_id` a partir desse estado. Portanto, **sem linha em `membros` o usuário não vê nenhum condomínio**, mesmo com login válido.
- `config_visibilidade` controla granularidade/limiar por papel; a trigger `fn_inicializar_visibilidade_do_condominio()` cria as quatro linhas padrão quando o condomínio é inserido. Para um condomínio pré-existente, é preciso garantir a linha do papel escolhido.

---

## 4. Diferenças encontradas

1. **Nome do condomínio:** Local = `Residencial Quinta da Niágara`; DEV = `Condominio Residencial Exemplo` (sintético), ambos com o mesmo UUID canônico `11111111-...`.
2. **Condomínios extras no DEV:** A, B e C (artificiais) e Condomínio de Testes B. O seletor do front mostra todos os condomínios do usuário; se o novo usuário for vinculado somente ao `11111111-...`, os demais não aparecerão para ele.
3. **Auth:** PROD tem cadastro desabilitado; DEV permite cadastro (`disable_signup=false`) e exige confirmação de e-mail. Local já possui usuários de teste com papéis variados.
4. **Perfil:** não há `app_users`; o perfil é `public.perfis` com `id` igual ao de `auth.users`.
5. **PROD não auditável em profundidade** com a chave pública disponível — ressalva principal desta auditoria.

---

## 5. Procedimento recomendado (a executar somente após autorização)

### 5.1 Decisões prévias necessárias
- Confirmar em PROD, por leitura autorizada, o papel exato do e-mail de referência (`auditor`, `sindico` etc.) e o UUID do condomínio. Se não for possível, o solicitante deverá confirmar o papel desejado. **Sugestão funcional: `auditor`**, papel dos usuários de referência `auditor@niagara.perez` e necessário para importação/aprovação — mas isso **não** foi confirmado em PROD.
- Confirmar se o UUID canônico do Quinta da Niágara em PROD é `11111111-1111-1111-1111-111111111111`. Local e DEV usam esse UUID.
- Decidir se o nome do condomínio no DEV será ajustado para `Residencial Quinta da Niágara` (UPDATE de 1 linha) ou se permanecerá sintético. Isso exige autorização explícita; a funcionalidade não depende do nome, apenas do UUID e do vínculo.

### 5.2 Criação do usuário Auth (sem copiar nada de PROD)
Para cada ambiente (Local e DEV):

1. Pedir a senha **uma única vez** em terminal interativo com `Read-Host -AsSecureString`, mantendo-a apenas em memória, sem eco, sem arquivo, sem log e sem histórico.
2. Obter a chave `service_role` **do próprio ambiente** em memória:
   - Local: já existe em `.env.local` (não versionado), uso restrito ao localhost.
   - DEV: `supabase projects api-keys --project-ref hjaknwsxarykuvjftbte`, usando somente a chave de serviço do DEV.
   - **Nunca usar a chave de PROD.**
3. Chamar o endpoint administrativo oficial de cada projeto:
   `POST https://<ref>.supabase.co/auth/v1/admin/users`
   com corpo contendo `email`, `password` (da entrada segura), `email_confirm: true` e, se aplicável, `app_metadata`/`user_metadata` mínimos (somente `nome`).
4. Capturar o `id` devolvido. **Não** copiar `identities`, tokens, sessões, `encrypted_password`, nem qualquer linha de `auth.users` de PROD.

### 5.3 Registros de aplicação (somente Local e DEV)
Com o `id` retornado, executar (idempotente, sem duplicação):

```sql
insert into public.perfis (id, nome, email)
values (<id>, 'Andre Perez', 'andre.270378@gmail.com')
on conflict (id) do nothing;

insert into public.membros (condominio_id, perfil_id, papel, finalidade, ativo)
values (
  '11111111-1111-1111-1111-111111111111',
  <id>,
  '<papel autorizado>',
  'Acesso de desenvolvimento — mesmo usuario de PROD',
  true
)
on conflict (condominio_id, perfil_id, papel) do nothing;

insert into public.config_visibilidade
    (condominio_id, papel, granularidade_max, limiar_minimo_unidades, bloqueia_unidade)
values (
  '11111111-1111-1111-1111-111111111111',
  '<papel autorizado>',
  'unidade', 0, false
)
on conflict (condominio_id, papel) do nothing;
```

A última instrução só é necessária se o papel escolhido não tiver linha (o `auditor` já existe nos dois ambientes). Nenhuma tabela financeira, documento ou dado real será copiado.

### 5.4 Estratégia da senha igual nos três ambientes
A senha será digitada pelo usuário **during execution**, uma vez, em entrada segura (`Read-Host -AsSecureString`). O mesmo valor será usado nos dois `POST /auth/v1/admin/users`. A variável será limpa em `finally`. A senha não entrará em `.env`, script, log, relatório, diário ou comando com argumento visível. Não se tentará recuperar ou comparar a senha existente em PROD.

---

## 6. Riscos identificados

1. **Papel de PROD desconhecido:** se for `sindico`/`admin_plataforma`, a sugestão de `auditor` estaria errada. Exige confirmação antes da escrita.
2. **UUID do condomínio em PROD não confirmado:** Local e DEV usam `11111111-...`; se PROD usar outro UUID, o vínculo deverá ser ajustado.
3. **Condomínios extras no DEV:** vínculo somente ao Quinta evita acesso indevido; o seletor do front não deve mostrar A/B/C para esse usuário.
4. **RLS/FORCE RLS:** as policies de `perfis`, `membros` e `condominios` dependem de `fn_usuario_atual()`; inserções administrativas devem ser feitas como `postgres`/service_role, nunca com o JWT do novo usuário.
5. **Confirmação de e-mail:** DEV exige confirmação; o uso de `email_confirm: true` evita depender de e-mail externo.
6. **PROD:** qualquer escrita em PROD está fora de escopo; nem a chave, nem o usuário, nem tokens de PROD serão copiados.
7. **Duplicação:** todas as inserções usam `on conflict ... do nothing`; se o e-mail já existir, o procedimento deve parar e reportar, não sobrescrever.

---

## 7. Testes previstos (após autorização)

1. Login Local com e-mail e senha definidos — sessão válida via Supabase Auth.
2. Login DEV remoto com as mesmas credenciais.
3. `v_meus_condominios` devolve **somente** o Residencial Quinta da Niágara nos dois ambientes.
4. `fn_e_membro(<condominio>, <papel>)` e `fn_condominios_do_usuario()` retornam o vínculo esperado.
5. Acesso às funcionalidades permitidas pelo papel (painel, importação/aprovação se auditor).
6. Tentativa de acesso a A/B/C e a outros condomínios retorna vazio/é recusada por RLS.
7. Leitura de `perfis`/`membros` pelo próprio usuário funciona; por outro usuário, não.
8. Contagens de PROD antes/depois permanecem idênticas; nenhuma escrita em PROD.

---

## 8. Classificação da auditoria

**CONCLUÍDA COM RESSALVAS.** A estrutura real foi confirmada e o plano é seguro e reproduzível; a ressalva é a impossibilidade de confirmar, somente com a chave pública disponível, a existência do e-mail e o papel exato em PROD. Essa confirmação deve ser feita por leitura autorizada antes de qualquer escrita nos ambientes Local e DEV.

**PARE — aguardando autorização explícita. Nenhuma escrita foi executada nesta etapa.**
