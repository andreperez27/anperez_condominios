# Relatório da FASE 15.14A - Auditoria e preparação do Supabase Auth

**Data:** 20/11/2026
**Natureza:** diagnóstico e planejamento. **Nenhuma alteração foi feita.**
**Commit de referência:** `50e31fce1413229f690b7408ceaa2d145b3aeaf0`
**Resultado:** **APROVADA COM RESSALVAS**

---

## 1. Objetivo e escopo

Investigar a configuração real do Supabase Auth do projeto usado pelo
frontend e preparar (sem executar) a correção necessária para que login,
confirmação de e-mail, recuperação de senha e redirecionamentos funcionem em
`https://andreperez27.github.io/anperez_condominios/`.

**Autorizado e executado:** leitura de código, consulta de metadados,
chamadas somente de leitura, análise de compatibilidade e preparação do plano.

**Não executado:** alteração de Site URL, Redirect URLs, cadastro,
confirmação, senha, provedores, sessão ou MFA; alteração de código;
migration; escrita no banco; deploy; commit; push.

---

## 2. Método e identificação do projeto

O projeto foi identificado por três fontes independentes, sem ler nenhum
segredo:

| Fonte | Resultado |
|---|---|
| `supabase/config.toml` versionado | ref `aejuoiwxzzsxmhhizwau` |
| Variable `VITE_SUPABASE_URL` do repo dev (comparação sem imprimir o valor) | host válido `*.supabase.co`, contém o ref, 40 caracteres |
| CLI `supabase projects list` (somente leitura) | projeto `anperez_condominios`, ref `aejuoiwxzzsxmhhizwau`, região `us-east-1`, `ACTIVE_HEALTHY`, Postgres 17.11, `linked=true` |

Consulta pública de Auth: `GET /auth/v1/settings` com a chave `anon` do
próprio projeto, mantida **apenas em memória** e nunca impressa, gravada ou
registrada. Nenhuma chave administrativa foi usada.

**Limite importante:** a CLI está autenticada e permitiu listar projetos e
chaves, mas **não expõe** leitura de Site URL, Redirect URLs, política de
senha, SMTP, rate limits ou sessão. Esses campos só existem no painel ou na
Management API (`/v1/projects/{ref}/config/auth`), que exige token
administrativo que **não** foi usado. Portanto, esses itens estão
explicitamente marcados como **NÃO VERIFICADOS** — não foram presumidos a
partir do `config.toml`.

---

## 3. Configuração encontrada no projeto remoto

### 3.1 Verificada (endpoint público `/auth/v1/settings`)

| Configuração | Valor real | Leitura |
|---|---|---|
| Cadastro público (`disable_signup`) | **`true`** | cadastro **desabilitado** |
| Confirmação de e-mail (`mailer_autoconfirm`) | **`false`** | confirmação **obrigatória** |
| Confirmação por telefone | `false` | não aplicável |
| Login por e-mail/senha (`external.email`) | **`true`** | habilitado |
| Login por telefone (`external.phone`) | `false` | desabilitado |
| Sign-in anônimo | não habilitado | desabilitado |
| Provedores habilitados | **apenas `email`** | sem OAuth social |
| SAML | `false` | desabilitado |
| Passkeys | `false` | desabilitado |
| SMS | Twilio (não usado) | irrelevante sem telefone |

**Chaves existentes no projeto:** legacy `anon` e `service_role`, além das
novas chaves publicável e secreta. O
frontend usa a legacy `anon`; a `service_role` e a chave secreta nunca entram
no bundle.

### 3.2 NÃO VERIFICADA (exige painel ou Management API)

| Configuração | Situação | Por que importa |
|---|---|---|
| **Site URL** | não verificada | define o destino dos links de e-mail |
| **Redirect URLs** (`additional_redirect_urls`) | não verificada | allow-list de retorno pós-auth |
| **Senha mínima** (`minimum_password_length`) | não verificada | política de senha real |
| **Requisitos de senha** (`password_requirements`) | não verificada | complexidade real |
| **Rate limits** (`sign_in_sign_ups`, `token_verifications`, `email_sent`) | não verificada | proteção contra força bruta/abuso |
| **SMTP customizado / remetente** | não verificada | entregabilidade dos e-mails |
| **JWT expiry / refresh rotation** | não verificada | duração e revogação de sessão |
| **MFA / TOTP** | não verificada | segundo fator para papéis sensíveis |
| **CAPTCHA** | não verificada | proteção de formulários |

**Nada disso foi alterado.** O `config.toml` **não** foi tratado como prova do
estado remoto.

---

## 4. Configuração descrita nos arquivos versionados

`supabase/config.toml` descreve apenas o ambiente **local** de
desenvolvimento:

| Campo | Valor versionado | Observação |
|---|---|---|
| `site_url` | `http://127.0.0.1:3000` | local, não produção |
| `additional_redirect_urls` | `["https://127.0.0.1:3000"]` | esquema `https` em host local |
| `enable_signup` | `true` | **divergente** do remoto (`false`) |
| `enable_confirmations` | `false` | **divergente** do remoto (`true`) |
| `minimum_password_length` | `6` | abaixo do recomendado |
| `password_requirements` | vazio | sem complexidade |
| `enable_anonymous_sign_ins` | `false` | coerente |
| `jwt_expiry` | `3600` | 1 hora |
| `enable_refresh_token_rotation` | `true` | rotação ativa |
| `refresh_token_reuse_interval` | `10` | 10 segundos |
| `secure_password_change` | `false` | alteração sem reautenticação |
| `max_frequency` | `1s` | envio de e-mail |
| `[auth.rate_limit]` | 30 sign-ins/5 min, 30 verificações/5 min, 2 e-mails/h | referência local |
| MFA/TOTP | sem bloco habilitado | desabilitado no local |
| SMTP | bloco comentado | usa o mailer padrão |
| CAPTCHA | bloco comentado | desabilitado |

Conclusão: o arquivo versionado **não representa o remoto** em cadastro e
confirmação. Ele é útil para desenvolvimento, mas é uma armadilha se algum
`supabase config push` for executado no futuro.

---

## 5. Configuração esperada para produção

| Item | Recomendação | Justificativa |
|---|---|---|
| Cadastro público | **desabilitado** (já está) | o acesso é por vínculo; convite/criação é administrativo |
| Confirmação de e-mail | **obrigatória** (já está) | garante posse do endereço antes do primeiro login |
| Site URL | `https://andreperez27.github.io/anperez_condominios/` | raiz do SPA no Pages |
| Redirect URLs | a raiz acima + `https://andreperez27.github.io/anperez_condominios/redefinir-senha` | exatas, sem wildcard |
| Senha mínima | **12** caracteres | dados financeiros; 6 é insuficiente |
| Requisitos | `lower_upper_letters_digits_symbols` (ou, no mínimo, `letters_digits` com 10+) | reduz senhas triviais |
| MFA (TOTP) | habilitado; **obrigatório para auditor e síndico** | esses papéis têm escrita/aprovação |
| Sessão | JWT 1 h; rotação de refresh ativa; reutilização curta | já é o padrão local |
| Rate limits | manter os padrões do Supabase e monitorar | proteção contra força bruta |
| SMTP | provedor próprio com remetente do domínio | evita limite e spam do mailer padrão |
| CAPTCHA | avaliar se o cadastro for reaberto | hoje o cadastro está fechado |
| `secure_password_change` | **true** | exige sessão recente para trocar senha |

---

## 6. Auditoria do frontend

### 6.1 Login

`src/pages/Login.jsx`: e-mail + senha, `signInWithPassword`, erro genérico
"E-mail ou senha invalidos" (não enumera contas), botão com estado de envio.
**Não existe** link "esqueci minha senha" nem tela de cadastro.
Após sucesso, `navigate('/', { replace: true })`.

### 6.2 Sessão

`src/context/SessaoContexto.jsx`: `getSession()` na montagem,
`onAuthStateChange` para acompanhar login/logout/refresh, carrega
condomínios (`v_meus_condominios`), competências e papéis
(`fn_papeis_do_usuario`). `sair()` chama `signOut()` e limpa o estado.
Conta sem vínculo vai para `SemVinculo`, com saída real.

### 6.3 `detectSessionInUrl`

`src/lib/supabaseClient.js` fixa **`detectSessionInUrl: false`**.
Consequência direta:

- um link de confirmação ou recuperação que chegue com
  `#access_token=…&type=recovery` **não** cria sessão e **não** é processado
  por ninguém — o app ignora o hash e mostra `/login`;
- o endpoint de verificação do Supabase ainda confirma o e-mail no servidor
  (o token é consumido antes do redirect), mas o usuário não fica logado e
  não vê nenhuma confirmação;
- para recuperação de senha, o fluxo fica **inutilizável**: não há tela para
  definir a nova senha e o token não é trocado por sessão.

Não há nenhum tratamento manual de `location.hash`, `location.search`,
`access_token`, `type=recovery` ou `error_description` no código.

### 6.4 Rotas e redirecionamento

`App.jsx` declara apenas `/login`, `/sem-vinculo`, `/`, `/controle/…` e o
fallback de módulo. **Não existe** rota de callback (`/auth/callback`) nem de
redefinição (`/redefinir-senha`). O pós-login é sempre `/`, sem preservar a
rota de origem.

### 6.5 Compatibilidade com o GitHub Pages

- `BrowserRouter basename="/anperez_condominios"` e `base` do Vite iguais;
- `404.html` é cópia do `index.html`, então rotas profundas sobem o SPA;
- o fragmento/query da URL é preservado pelo Pages, mas não é lido pelo app
  por causa de `detectSessionInUrl=false`;
- uma futura rota `/redefinir-senha` funcionaria no Pages **desde que** o
  redirect esteja na allow-list e o app processe o token.

### 6.6 Testes

Há testes de sessão/condomínio com `getSession` mockado
(`tests/sessao_condominio.test.jsx`) e testes de erro 401
(`tests/api.test.js`), mas **nenhum** teste cobre login real, logout,
confirmação de e-mail, recuperação de senha ou processamento de callback.

---

## 7. Cadastro, confirmação e convites

- **Cadastro público:** o remoto já está com `disable_signup=true`. Manter.
- **Confirmação:** `mailer_autoconfirm=false` — obrigatória. Manter.
- **Convites:** existe a tabela `public.convites` (RLS forçado, policies
  apenas para auditor) e o registro de `membros`, mas **não** existe tela nem
  RPC de convite no frontend; o `rotas.js` declara explicitamente "Nao ha
  tela de cadastro nem de convites".
- **Fluxo atual, na prática:** o administrador cria o usuário (painel Supabase
  ou Admin API) e vincula o papel em `membros`. Se criar sem confirmar, o
  usuário recebe um e-mail de confirmação cujo link depende do Site URL.
- **Recomendação:** manter cadastro fechado; não abrir signup público para
  "resolver" convite. Se o fluxo de convite for automatizado no futuro, criar
  RPC `security definer` que valide o auditor do condomínio e registre o
  convite — nunca abrir `insert` direto em `convites` para `authenticated`.
  A confirmação de e-mail deve continuar obrigatória.

---

## 8. Redirecionamentos

Endereços necessários (nenhum foi adicionado nesta fase):

| Fluxo | URL necessária | Existe hoje? |
|---|---|---|
| Login (senha) | `https://andreperez27.github.io/anperez_condominios/login` | rota existe; não depende de redirect do Auth |
| Confirmação de e-mail | `https://andreperez27.github.io/anperez_condominios/` (Site URL) | rota existe; **não processa** o token |
| Recuperação de senha | `https://andreperez27.github.io/anperez_condominios/redefinir-senha` | **rota não existe** |
| Redefinição de senha | mesma rota acima | **rota não existe** |
| Logout | `https://andreperez27.github.io/anperez_condominios/login` | rota existe |

Observações:

1. A Site URL precisa ser a raiz do Pages, com barra final.
2. As Redirect URLs devem ser **exatas**; nada de `*` ou de origem ampla.
3. Como o app usa `BrowserRouter` + fallback 404, a rota profunda
   `/redefinir-senha` é servida pelo SPA — mas o Pages devolve HTTP 404 nessa
   URL. Isso é aceitável para o navegador, mas alguns clientes de e-mail ou
   scanners podem tratar como link quebrado; alternativa é usar
   `/redefinir-senha/` ou um caminho com `index.html` explícito.
4. O fluxo atual é **implícito** (tokens no hash), pois o cliente não define
   `flowType`. Com `detectSessionInUrl=false`, o caminho recomendado é migrar
   para **PKCE** (`flowType: 'pkce'`) e criar `/auth/callback` chamando
   `exchangeCodeForSession`, em vez de ligar `detectSessionInUrl` globalmente.

---

## 9. Segurança

| Tema | Situação | Avaliação |
|---|---|---|
| Senha mínima | remoto não verificado; local = 6 | **insuficiente**; recomendar 12 |
| Complexidade | local vazio | recomendar `lower_upper_letters_digits_symbols` |
| Confirmação de e-mail | remoto = obrigatória | **adequado** |
| Cadastro indevido | remoto = fechado | **adequado** |
| Convites | tabela fechada, fluxo manual | adequado; automatizar só via RPC |
| MFA | local desabilitado; remoto não verificado | **lacuna** para auditor/síndico |
| Rate limit | local 30/5 min; remoto não verificado | verificar e manter |
| Sessão | JWT 1 h, rotação de refresh, reuso 10 s (local) | adequado; confirmar no remoto |
| Redirect aberto | allow-list não verificada | **risco** se houver wildcard; usar lista exata |
| `secure_password_change` | local `false` | recomendar `true` |
| Token no hash | fluxo implícito | migrar para PKCE reduz exposição |
| Enumeração de contas | erro de login genérico | **adequado** |
| `service_role`/`sb_secret_` no front | ausentes | **adequado** |

---

## 10. Plano de correção

### A. Ações manuais no painel Supabase (exigem autorização; nada foi feito)

| ID | Configuração atual | Recomendada | Procedimento |
|---|---|---|---|
| B-01 | Site URL/Redirect **não verificados** | raiz do Pages + `/redefinir-senha` | Authentication → URL Configuration: ler os valores; depois definir Site URL e adicionar as duas Redirect URLs exatas |
| B-04 | Senha mínima **não verificada**; local 6 | 12 + complexidade | Authentication → Providers → Email: ajustar "Minimum password length" e "Password requirements" |
| B-05 | MFA **não verificado**; local desabilitado | TOTP habilitado; obrigatório para auditor/síndico | Authentication → Multi-Factor: habilitar TOTP e definir política |
| B-06 | SMTP/rate limits **não verificados** | SMTP próprio; limites padrão | Authentication → Emails/SMTP e Rate Limits: conferir remetente, limites e `secure_password_change` |
| B-07 | Sessão **não verificada** | JWT 1 h + rotação | Authentication → Sessions: conferir expiração e rotação |

> Se o acesso ao painel não estiver disponível, **interromper aqui** e
> informar os valores lidos nos itens acima. Não há como obter esses campos
> por endpoint público.

### B. Alterações futuras no frontend (exigem autorização)

| ID | Alteração | Detalhe |
|---|---|---|
| B-02 | Fluxo de recuperação de senha | link "Esqueci minha senha" em `Login.jsx`; `resetPasswordForEmail` com `redirectTo` para `/redefinir-senha` |
| B-02 | Rota e tela de redefinição | `/redefinir-senha`: processar o token (PKCE `exchangeCodeForSession` ou leitura explícita do hash) e chamar `updateUser({ password })` |
| B-02 | Callback de confirmação | `/auth/callback` (ou tratar na raiz) para trocar o código por sessão e mostrar confirmação |
| B-02 | `flowType: 'pkce'` | manter `detectSessionInUrl=false` e processar o `code` explicitamente na rota de callback |
| B-11 | Preservar rota de origem | guardar `from` no redirecionamento pós-login (melhoria de UX, não de segurança) |
| B-10 | Testes de Auth | cobrir login, logout, sessão expirada, callback e redefinição com mocks do SDK |

### C. Alterações futuras em arquivos de configuração (exigem autorização)

| ID | Arquivo | Alteração |
|---|---|---|
| B-03 | `supabase/config.toml` | alinhar o local ao remoto **depois** de confirmar o painel: `enable_signup=false`, `enable_confirmations=true`, `site_url`/redirects de produção em um perfil separado, senha 12 |
| B-08 | `supabase/config.toml` | corrigir `additional_redirect_urls` de `https://127.0.0.1:3000` para `http://127.0.0.1:3000` |
| B-03 | documentação | registrar que `config.toml` é local e **não** deve ser aplicado ao remoto sem revisão |

### D. Testes necessários após as correções

1. **Confirmação:** criar usuário de teste com e-mail controlado; abrir o
   link; confirmar que a conta fica confirmada e que o app mostra a sessão
   (ou orienta o login) sem erro.
2. **Recuperação:** solicitar recuperação; abrir o link em janela anônima;
   definir nova senha; entrar com a nova senha; confirmar que a antiga falha.
3. **Redirect:** tentar `redirect_to` fora da allow-list e confirmar recusa.
4. **Senha fraca:** tentar senha com 6 caracteres e confirmar rejeição.
5. **Sessão:** aguardar expiração do access token e confirmar refresh
   automático; simular refresh inválido e confirmar ida ao login.
6. **MFA:** habilitar TOTP em conta de teste e confirmar exigência no login.
7. **Produção:** repetir 1–3 na URL real do Pages, nunca em localhost.
8. **Regressão:** `npm test`, `npm run build`, `check:producao` e a bateria
   pgTAP continuam verdes.

---

## 11. Encerramento

### Parecer

**APROVADA COM RESSALVAS.** O diagnóstico remoto confirmou dois pontos
positivos relevantes: **cadastro público desabilitado** e **confirmação de
e-mail obrigatória**, coerentes com um sistema de acesso por vínculo. O
frontend está íntegro no que existe: login por senha com erro genérico,
sessão com refresh e logout efetivo, sem credencial administrativa.

As ressalvas são concretas:

1. **Site URL e Redirect URLs não verificados** (B-01) — sem eles, nenhum
   link de e-mail é confiável em produção.
2. **`detectSessionInUrl=false` sem rota de callback** (B-02) — confirmação
   não cria sessão e recuperação de senha é impossível hoje.
3. **Política de senha, MFA, SMTP e rate limits não verificados** (B-04 a
   B-07) — o `config.toml` local é permissivo e não pode ser presumido.
4. **Divergência entre `config.toml` e remoto** (B-03) — risco de um
   `config push` futuro reabrir cadastro e desligar confirmação.

### Ações manuais necessárias (para o usuário, no painel)

Ler e informar, **sem colar tokens**:

1. Authentication → URL Configuration: **Site URL** e **Redirect URLs**.
2. Authentication → Providers → Email: **Enable sign ups**, **Confirm
   email**, **Minimum password length**, **Password requirements**,
   **Secure password change**.
3. Authentication → Rate Limits: limites de sign-in, verificações e e-mails.
4. Authentication → Emails/SMTP: remetente e se há SMTP customizado.
5. Authentication → Sessions: expiração do JWT e rotação do refresh token.
6. Authentication → Multi-Factor: TOTP habilitado ou não.

### Alterações que dependerão de autorização posterior

- definir Site URL e Redirect URLs (B-01);
- ajustar senha mínima/complexidade (B-04);
- habilitar MFA e definir obrigatoriedade (B-05);
- revisar SMTP/rate limits/`secure_password_change` (B-06/B-07);
- implementar recuperação de senha, callback e rota `/redefinir-senha`
  (B-02);
- alinhar `config.toml` ao remoto (B-03/B-08);
- adicionar testes de Auth (B-10).

### Achados desta fase

| ID | Sev. | Resumo |
|---|---|---|
| B-01 | P1 | Site URL/Redirect URLs não verificados |
| B-02 | P1 | `detectSessionInUrl=false` + ausência de callback/redefinição |
| B-03 | P2 | `config.toml` divergente do remoto (signup/confirmação) |
| B-04 | P2 | Senha mínima 6 no local; remoto não verificado |
| B-05 | P2 | MFA desabilitado/não verificado |
| B-06 | P2 | SMTP e rate limits não verificados |
| B-07 | P3 | Sessão não verificada |
| B-08 | P3 | Redirect local com `https` em `127.0.0.1` |
| B-09 | P3 | Chaves `publishable`/`secret` coexistem com legacy |
| B-10 | P3 | Sem teste automatizado de Auth |
| B-11 | P3 | Pós-login sempre em `/`, sem rota de origem |

Nenhum código, migration, policy, RPC, configuração de Auth, secret,
variable, workflow ou repositório foi alterado. Nenhuma escrita no banco,
deploy, commit ou push.

**Execução interrompida. Aguardo as leituras do painel e autorização para a
FASE 15.14B.**
