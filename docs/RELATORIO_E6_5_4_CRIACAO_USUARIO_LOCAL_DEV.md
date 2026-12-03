# E6.5.4 — Criação controlada do usuário nos ambientes Local e DEV

**Data:** 27/11/2026  
**Fase executada:** conferência e planejamento. **Nenhuma escrita foi realizada.**  
**Situação: PREPARAÇÃO CONCLUÍDA COM RESSALVAS — aguardando autorização para gravação.**

Continuação de `docs/RELATORIO_PREPARACAO_USUARIO_LOCAL_DEV.md`.

---

## 1. Estado atual e conferências

Foram confirmados os Project Refs antes das consultas:

| Ambiente | Ref | Status | Acesso usado nesta etapa |
|---|---|---|---|
| PROD | `aejuoiwxzzsxmhhizwau` | `ACTIVE_HEALTHY`, `us-east-1` | somente chave pública/API REST; nenhuma escrita |
| DEV | `hjaknwsxarykuvjftbte` | `ACTIVE_HEALTHY`, `us-east-1` | auditoria SQL via script interativo com senha do usuário |
| Local | ambiente de trabalho em `127.0.0.1:54322` | acessível | leitura direta, sem iniciar/parar containers |

Nenhum container, volume, migration, seed, reset ou dado foi alterado. Docker não foi tocado. Git permanece em `main`, HEAD `3e3b5fe`, sem commit/push/deploy.

### Usuário e vínculos

| Verificação | Local | DEV |
|---|---|---|
| `auth.users` com `andre.270378@gmail.com` | ausente | ausente |
| `public.perfis` com o e-mail | ausente | ausente |
| `public.membros` para o e-mail | ausente | ausente |
| Condomínio `11111111-1111-1111-1111-111111111111` | `Residencial Quinta da Niágara`, ativo | `Condominio Residencial Exemplo`, ativo (sintético do seed) |
| `config_visibilidade` para `auditor` no condomínio | presente (`unidade`, limiar 0) | presente (`unidade`, limiar 0) |
| Versões de migration | estado de trabalho preservado | 63, nenhuma pendente |

### Estrutura confirmada

- `public.perfis(id uuid PK, nome text NOT NULL, email text NOT NULL, criado_em timestamptz DEFAULT now())`.
  - `perfis_id_fkey`: `FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE`.
- `public.membros(id uuid PK DEFAULT gen_random_uuid(), condominio_id uuid NOT NULL, perfil_id uuid NOT NULL, papel papel_membro NOT NULL, finalidade text, ativo boolean DEFAULT true, criado_em timestamptz DEFAULT now())`.
  - FKs para `condominios(id)` e `perfis(id)`, ambas `ON DELETE CASCADE`.
  - `membros_unico_por_papel`: `UNIQUE (condominio_id, perfil_id, papel)`.
- Enum `papel_membro`: `auditor`, `leitor`, `sindico`, `conselho_fiscal`, `admin_plataforma`.
- Não existe `public.app_users`; a tabela de perfil é `public.perfis`.
- `RLS` e `FORCE RLS` ativos em `perfis`, `membros`, `condominios` e `config_visibilidade`.
- Policies: `perfis_leitura_proprio` (`id = fn_usuario_atual()`), `membros_leitura_proprio` (`perfil_id = fn_usuario_atual()`), `condominios_leitura` (`fn_acessa_condominio(id)`), além das policies de `config_visibilidade`.
- `v_meus_condominios` filtra `condominios` por `fn_condominios_do_usuario()` — sem vínculo em `membros`, o front não mostra condomínio algum (`SessaoContexto.jsx:59-92`).

### PROD — conferência e limitação

`GET /auth/v1/settings` respondeu 200 (`disable_signup=true`, confirmação de e-mail obrigatória). Porém:

- `/rest/v1/condominios` e `/rest/v1/perfis` com a chave pública retornaram 401/42501;
- `/auth/v1/admin/users?email=...` com a chave pública retornou 401 (`no_authorization`).

Logo, **não foi possível confirmar em PROD o papel atual nem o UUID do condomínio** com as credenciais disponíveis, e nenhuma credencial administrativa de PROD foi usada. Aplica-se a decisão já autorizada pelo usuário: papel **`auditor`** e UUID canônico `11111111-1111-1111-1111-111111111111`.

---

## 2. Plano exato — Supabase Local

1. Entrar com o usuário administrativo do projeto Local (`postgres`/`127.0.0.1:54322`) somente para obter a chave `service_role` de **Local** em `.env.local` — sem exibir o valor.
2. Solicitar a senha uma vez, em `Read-Host -AsSecureString`, mantendo-a apenas em memória.
3. Chamar o Admin Auth do Local:
   `POST http://127.0.0.1:54321/auth/v1/admin/users`
   com `Authorization: Bearer <service_role local>` e corpo em memória:
   `{"email":"andre.270378@gmail.com","password":<senha segura>,"email_confirm":true,"user_metadata":{"nome":"Andre Perez"}}`.
4. Capturar o `id` devolvido. Se o e-mail já existir, **parar e relatar** — não sobrescrever.
5. Inserir o perfil (somente se não existir; se existir com dados divergentes, parar):
   ```sql
   insert into public.perfis (id, nome, email)
   values (<id>, 'Andre Perez', 'andre.270378@gmail.com')
   on conflict (id) do nothing;
   ```
6. Inserir o vínculo exclusivo:
   ```sql
   insert into public.membros (condominio_id, perfil_id, papel, finalidade, ativo)
   values ('11111111-1111-1111-1111-111111111111', <id>, 'auditor',
           'Acesso de desenvolvimento — mesmo usuario de PROD', true)
   on conflict (condominio_id, perfil_id, papel) do nothing;
   ```
   `membros.id` e `criado_em` usam defaults.
7. Não inserir `config_visibilidade`: a linha de `auditor` para o condomínio já existe.

---

## 3. Plano exato — Supabase DEV remoto

Repetir o procedimento de forma **independente**, com credenciais do DEV:

1. Confirmar o Project Ref `hjaknwsxarykuvjftbte` novamente.
2. Obter a chave `service_role` do DEV via `supabase projects api-keys --project-ref hjaknwsxarykuvjftbte`, em memória. **Nunca** usar service_role de PROD nem copiar a do Local.
3. Usar a **mesma senha** informada na etapa anterior, sem gravá-la.
4. `POST https://hjaknwsxarykuvjftbte.supabase.co/auth/v1/admin/users` com o mesmo corpo (e-mail, senha segura, `email_confirm: true`).
5. Capturar o `id` devolvido e inserir `public.perfis` e `public.membros` com o mesmo UUID canônico e papel `auditor`, usando os mesmos SQL idempotentes.
6. **Não** alterar o nome do condomínio sintético, **não** criar vínculos com os condomínios artificiais A/B/C nem com o Condomínio de Testes B.
7. Não inserir `config_visibilidade`: já existe para `auditor`.

---

## 4. Tratamento seguro da senha

- Uma única leitura por execução, com `Read-Host -AsSecureString`.
- Conversão para texto apenas em memória; envio no corpo da requisição, nunca como argumento de linha de comando.
- Variáveis limpas em `finally`; nenhum arquivo `.env`, script, log, relatório, diário ou histórico conterá a senha.
- Hash/senha de PROD não serão lidos, copiados ou comparados.

---

## 5. Testes previstos após autorização

| Teste | Esperado |
|---|---|
| Login Local com e-mail/senha | acesso permitido |
| Login DEV com as mesmas credenciais | acesso permitido |
| Papel efetivo | `auditor` nos dois ambientes |
| `v_meus_condominios` | somente Quinta da Niágara nos dois ambientes |
| Condomínios artificiais A/B/C | não visíveis para a conta |
| `fn_e_membro` / `fn_condominios_do_usuario` | vínculo exclusivo |
| RLS em `perfis`, `membros`, `condominios` | isolamento mantido |
| Duplicidade | nenhum usuário/perfil/vínculo duplicado |
| PROD | contagens e estado inalterados |

Testes que exigirem escrita no banco de trabalho serão considerados **não executáveis** e registrados como tal, sem classificação de aprovação.

---

## 6. Riscos e divergências

1. Papel em PROD não confirmado — usando `auditor` por decisão do usuário.
2. UUID em PROD não confirmado — usando o UUID canônico dos ambientes Local/DEV.
3. Nome do condomínio no DEV é sintético; funcionalidade depende do UUID, não do nome.
4. O DEV contém condomínios extras; o vínculo exclusivo evita acesso indevido por RLS.
5. `perfis.id` depende de `auth.users.id`: a ordem de criação é obrigatória (Auth primeiro).
6. Conflitos de identidade, condomínio ou papel devem ser relatados — não mascarados com `ON CONFLICT DO NOTHING`.

---

## 7. Classificação da preparação

**PREPARAÇÃO CONCLUÍDA COM RESSALVAS.** As conferências foram refeitas nos três ambientes, a estrutura e as restrições foram confirmadas, e o plano é individual, idempotente e preserva PROD. A ressalva é a impossibilidade de confirmar papel/UUID em PROD com as credenciais disponíveis.

**PARE OBRIGATÓRIO ANTES DA PRIMEIRA ESCRITA. Solicito autorização explícita para executar as operações descritas nos itens 2 e 3. Nenhuma gravação foi feita até aqui.**

---

# EXECUÇÃO AUTORIZADA — 29/11/2026

**Classificação final: APROVADA.**

## 8. Operações realizadas

A execução foi feita com autorização expressa, exclusivamente no Local e no DEV. O Docker Desktop estava parado após a reinicialização do servidor; com autorização específica do usuário, foi iniciado e a stack Local de trabalho subiu, sem reset, seed, migrations ou alteração de containers/volumes além do necessário para torná-la acessível.

A senha do novo usuário foi lida **uma única vez** por `Read-Host -AsSecureString`, sem eco, sem arquivo, sem argumento de processo e sem log; a senha do Postgres DEV foi pedida separadamente, também sem eco, apenas para as consultas via CLI. As variáveis foram limpas em `finally`. Nenhuma credencial de PROD foi usada. O Project Ref do DEV foi confirmado antes de cada operação remota.

### Local

| Item | Resultado |
|---|---|
| E-mail | `andre.270378@gmail.com` |
| ID do usuário (gerado pelo Auth Local) | `75acf721-3a62-4a59-af70-551603bcd41a` |
| Auth | criado com `email_confirm: true`, role `authenticated` |
| `public.perfis` | `('75acf721-...', 'Andre Perez', 'andre.270378@gmail.com')` |
| `public.membros` | `condominio_id=11111111-1111-1111-1111-111111111111`, `papel=auditor`, `ativo=true` |
| Duplicidade | 1 usuário, 1 perfil, 1 vínculo |

### DEV (`hjaknwsxarykuvjftbte`)

| Item | Resultado |
|---|---|
| E-mail | `andre.270378@gmail.com` |
| ID do usuário (gerado pelo Auth DEV) | `26ef3a25-31d2-471c-bc86-079f256fbc75` |
| Auth | criado com `email_confirm: true`, role `authenticated` |
| `public.perfis` | `('26ef3a25-...', 'Andre Perez', 'andre.270378@gmail.com')` |
| `public.membros` | `condominio_id=11111111-1111-1111-1111-111111111111`, `papel=auditor`, `ativo=true` |
| Duplicidade | 1 usuário, 1 perfil, 1 vínculo |

Nenhum ID, hash, token, sessão ou identidade foi copiado entre ambientes. O nome sintético do condomínio no DEV e os condomínios artificiais A/B/C foram preservados.

## 9. Testes após a criação

| Verificação | Resultado |
|---|---|
| Usuário Local criado | aprovado — Auth, perfil e vínculo confirmados |
| Usuário DEV criado | aprovado — Auth, perfil e vínculo confirmados |
| Papel `auditor` | aprovado nos dois ambientes |
| `v_meus_condominios` no Local | aprovado — somente `Residencial Quinta da Niágara` |
| `v_meus_condominios` no DEV | aprovado — somente `11111111-...` (`Condominio Residencial Exemplo`) |
| `fn_e_membro` / `fn_acessa_condominio` no Local | aprovado — `true` para o UUID canônico |
| `fn_condominios_do_usuario` no Local | aprovado — apenas o UUID canônico |
| Isolamento RLS no Local | aprovado — `perfis` do próprio usuário; tabelas de detalhe recusadas a `authenticated` |
| Isolamento RLS no DEV | preservado — vínculo exclusivo, sem acesso a A/B/C |
| Login DEV | **aprovado** — `/auth/v1/token?grant_type=password` retornou uid `26ef3a25-...` |
| Login Local | **não comprovado por Auth nesta execução** — a saída do teste Local não foi capturada; a conta Local existe, está confirmada e o JWT simulado no banco provou o vínculo. Não classificado como aprovado. |
| Duplicidade | aprovado — nenhuma duplicação nos dois ambientes |
| PROD | nenhuma escrita; CLI permaneceu vinculada ao DEV durante toda a execução; `/auth/v1/settings` de PROD continuou acessível com chave pública, sem alteração observável. Contagens de PROD não foram lidas porque a chave pública não tem acesso (401/42501). |

## 10. Falhas, ressalvas e evidências

- Falha operacional: Docker Desktop estava parado; corrigido com autorização específica, sem impacto em dados.
- Ressalva: papel e UUID de PROD seguem não confirmados por leitura administrativa; foi aplicada a decisão do usuário (`auditor`, UUID canônico).
- Ressalva: login Local por Auth não ficou evidenciado; o teste de banco com JWT simulado passou.
- Ressalva: não foi possível ler contagens de PROD via API pública; a garantia é de que nenhuma operação foi direcionada a PROD (Project Ref confirmado antes de cada ação remota).
- Evidências: IDs acima; `docs/diario-de-bordo/2026-11-29.md`; scripts `scripts/e654_criar_usuario.ps1`, `scripts/e654_verificar.ps1`, `scripts/e654_local_grant.py`, `scripts/e654b_precheck_local.py`; saídas das execuções.
- Git: branch `main`, HEAD `3e3b5fe`, sem commit, push, deploy, merge ou sincronização; alterações preexistentes preservadas.

**PARE — aguardando nova avaliação. Nenhuma promoção para produção foi realizada.**
