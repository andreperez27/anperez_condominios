# Relatório da FASE 15.14B - Preparação do fluxo de autenticação

**Data:** 20/11/2026
**Natureza:** inspeção e planejamento. **Nenhum arquivo foi modificado.**
**Commit de referência:** `50e31fce1413229f690b7408ceaa2d145b3aeaf0`
**Resultado:** **APROVADA COM RESSALVAS**

---

## 1. Diagnóstico do código atual

### 1.1 Cliente Supabase

`front/src/lib/supabaseClient.js` cria o único cliente:

```js
createClient(url, anonKey, {
  auth: {
    persistSession: true,
    autoRefreshToken: true,
    detectSessionInUrl: false,
  },
})
```

- **não** define `flowType` (o padrão do SDK é `implicit`, com tokens no hash);
- **não** define storage customizado (usa o storage padrão do SDK);
- **não** há `service_role`, chave secreta ou fallback administrativo;
- `AMBIENTE_LOCAL` identifica `127.0.0.1`/`localhost`.

### 1.2 Login e logout

`front/src/pages/Login.jsx`:

- e-mail + senha com `signInWithPassword` (via `entrar` do contexto);
- erro sempre genérico: "E-mail ou senha invalidos" (não enumera contas);
- após sucesso: `navigate('/', { replace: true })`;
- **não** tem link "esqueci minha senha" nem tela de cadastro.

`front/src/context/SessaoContexto.jsx`:

- `sair()` chama `supabase.auth.signOut()` e limpa condomínios, competências e
  papéis;
- a sessão é carregada por `getSession()` e acompanhada por
  `onAuthStateChange`;
- não há tratamento do evento `PASSWORD_RECOVERY` nem de `SIGNED_IN` vindo de
  callback.

### 1.3 Confirmação de e-mail

Não existe fluxo. O app:

- não lê `location.hash`, `location.search`, `access_token`, `code` nem
  `error_description`;
- não tem rota de callback;
- não tem `emailRedirectTo`/`redirectTo` em nenhuma chamada;
- com `detectSessionInUrl=false`, o SDK **não** processa o link de confirmação.

Consequência: o servidor confirma o e-mail (o token é consumido pelo endpoint
de verificação), mas o app não cria sessão e não mostra nenhuma confirmação —
o usuário cai em `/login` sem explicação.

### 1.4 Sessão, callback e PKCE

- `getSession()` na montagem do contexto;
- `onAuthStateChange` apenas atualiza `sessao`;
- **não** há `exchangeCodeForSession`, `setSession`, `verifyOtp` nem
  `PASSWORD_RECOVERY`;
- **PKCE não está configurado** (`flowType` ausente → `implicit`);
- a API instalada (`@supabase/auth-js@2.119.0`) **suporta** `flowType: 'pkce'`,
  `exchangeCodeForSession`, `setSession`, `resetPasswordForEmail` e
  `updateUser` — não há limitação de biblioteca.

### 1.5 Rotas de recuperação e redefinição

- **não existem** `/auth/callback`, `/recuperar-senha` nem `/redefinir-senha`;
- `front/src/lib/rotas.js` declara apenas os 3 módulos do menu e
  `ROTAS_PROTEGIDAS`;
- `App.jsx` declara `/login`, `/sem-vinculo`, `/`, `/controle/...` e o
  fallback `*`.

### 1.6 Proteção das rotas privadas

`App.jsx`:

- sem sessão → `Navigate to="/login"`;
- sessão sem condomínio → `Navigate to="/sem-vinculo"`;
- erro de carga → tela de erro (não confunde com "sem vínculo");
- a proteção visual é complementar: **a autoridade é o RLS/papéis no banco**.

### 1.7 Testes existentes

| Arquivo | Cobertura |
|---|---|
| `tests/sessao_condominio.test.jsx` | `getSession`/`onAuthStateChange` mockados; escolha do condomínio inicial |
| `tests/api.test.js` | mensagem para 401/403/404/42501; não vaza detalhe |
| `tests/rotas.test.js` | `REPO`/`BASENAME`/módulos (versão local modificada) |
| `tests/404.test.js` | fallback do Pages |

Não há teste de login, logout, confirmação, callback, recuperação ou
redefinição.

**Estado da suíte nesta execução:**

- `npm test`: **143 testes passam**, 12 arquivos passam, **1 arquivo falha**;
- falha: `tests/404.test.js` com `SyntaxError: Invalid or unexpected token`
  ao importar `../scripts/gerar-404.mjs` (PD-05). Executado isoladamente, o
  mesmo arquivo passa (5/5) — a falha aparece na execução completa, o que
  sugere problema de transform/cache, não de lógica do teste.

### 1.8 Compatibilidade com GitHub Pages

- `vite.config.js`: `base = '/anperez_condominios/'` em produção;
- `rotas.js`: `BASENAME = '/anperez_condominios'` em produção;
- `404.html` é cópia do `index.html`; qualquer rota profunda sobe o SPA;
- o Pages responde **HTTP 404** para `/auth/callback` e `/redefinir-senha`
  (mesmo servindo o app);
- o fragmento/query é preservado, mas não é lido pelo app hoje.

### 1.9 Estado do worktree

- HEAD `50e31fc`, sem commit desta fase;
- `front/tests/rotas.test.js` está modificado e não commitado (espera
  `anperez_condominios` e `ROTAS_PROTEGIDAS`); o código de produção
  (`src/lib/rotas.js`) está no HEAD;
- os demais modificados são documentação herdada.

---

## 2. Redirect URLs exatas necessárias

### 2.1 Tabela

| Finalidade | URL completa | Arquivo responsável | Situação atual | Alteração necessária |
|---|---|---|---|---|
| Site URL (raiz do SPA) | `https://andreperez27.github.io/anperez_condominios/` | `vite.config.js`, `src/lib/rotas.js` | **já configurada** no painel | nenhuma |
| Callback de confirmação/convite/PKCE | `https://andreperez27.github.io/anperez_condominios/auth/callback` | novo `src/pages/CallbackAuth.jsx` + `App.jsx` | rota não existe | criar rota e cadastrar a URL |
| Redefinição de senha | `https://andreperez27.github.io/anperez_condominios/redefinir-senha` | novo `src/pages/RedefinirSenha.jsx` + `App.jsx` | rota não existe | criar rota e cadastrar a URL |
| Login | `https://andreperez27.github.io/anperez_condominios/login` | `src/pages/Login.jsx` | rota existe | nenhuma (não precisa de allow list) |
| Fallback da raiz | `https://andreperez27.github.io/anperez_condominios/` | `App.jsx` (detecção de `?code`/erro) | existe, mas não processa | adicionar encaminhamento para o callback |

### 2.2 O que cadastrar manualmente no Supabase

Em **Authentication → URL Configuration → Redirect URLs**, adicionar
**exatamente**:

```text
https://andreperez27.github.io/anperez_condominios/auth/callback
https://andreperez27.github.io/anperez_condominios/redefinir-senha
```

Regras:

1. A **Site URL** continua `https://andreperez27.github.io/anperez_condominios/`.
2. Não usar `*`, `/**` nem origem ampla; a lista deve ser exata.
3. Não cadastrar `localhost` no projeto remoto.
4. A barra final importa; o caminho deve ser idêntico ao gerado pelo app.

### 2.3 Por que essas duas

- `/auth/callback` é o ponto único de troca de código/token por sessão. Ele
  cobre confirmação de e-mail, convite e qualquer fluxo futuro de OAuth.
- `/redefinir-senha` é o destino do e-mail de recuperação; a própria tela
  troca o código (ou usa a sessão já criada) e chama `updateUser`.
- A raiz permanece como Site URL porque o link padrão de confirmação do
  Supabase usa a Site URL quando nenhum redirect é informado. O app deve
  detectar `?code`/`error_description` na raiz e encaminhar para o callback.

---

## 3. Configurações manuais pendentes

| Item | Valor atual / observação | Ação manual |
|---|---|---|
| Redirect URLs | vazias (informado no contexto) | adicionar as duas URLs da seção 2.2 |
| Site URL | já configurada | nenhuma |
| Cadastro público | desabilitado (verificado na 15.14A) | manter |
| Confirmação de e-mail | obrigatória (verificada) | manter |
| Senha mínima | não verificada; local = 6 | definir **12** |
| Requisitos de senha | não verificados | `lower_upper_letters_digits_symbols` (ou mínimo 10 com letras e dígitos) |
| `secure_password_change` | local `false` | definir `true` |
| MFA/TOTP | não verificado; local desabilitado | habilitar e exigir para auditor/síndico |
| SMTP | não verificado; local usa o mailer padrão | configurar provedor próprio e remetente |
| Rate limits | não verificados | conferir sign-in, verificações e e-mails |
| Sessão | não verificada; local 1 h + rotação | conferir expiração e rotação |
| Criação de usuários | administrativa | definir se o admin usa `email_confirm` ou `inviteUserByEmail` com `redirect_to` para o callback |

---

## 4. Plano de implementação

### 4.1 Decisão sobre `detectSessionInUrl`

**Manter `detectSessionInUrl: false`** e adicionar **`flowType: 'pkce'`**,
com callback explícito.

Justificativa:

1. O app é uma SPA com `base` em subdiretório e várias rotas; com
   `detectSessionInUrl=true`, qualquer página que carregue com `?code=` ou
   hash de auth tentaria consumir o token antes de a rota de callback rodar.
2. O callback explícito permite tratar `error_description`, link expirado,
   `next` interno e estados de carregamento/erro com previsibilidade.
3. Mantém o comportamento atual (menor mudança de superfície) e evita que um
   token seja processado em uma rota inesperada.
4. O callback é necessário de qualquer forma para a recuperação de senha.

Custo: mais código no callback. Benefício: controle e menos acoplamento
implícito.

**Compatibilidade com links implícitos:** como a criação de usuários é
administrativa, um `inviteUserByEmail`/link gerado pelo Admin API sem
`code_challenge` pode chegar no formato implícito (`#access_token=...`).
O callback deve suportar **os dois formatos**:

- `?code=...` → `exchangeCodeForSession(code)`;
- `#access_token=...&refresh_token=...` → `setSession({ access_token, refresh_token })`;
- `?error=...&error_description=...` (ou no hash) → mostrar erro.

### 4.2 Arquivos novos

| Arquivo | Responsabilidade |
|---|---|
| `src/lib/authUrls.js` | montar URLs absolutas a partir de `window.location.origin` + `BASENAME`: `urlCallback()`, `urlRedefinirSenha()`, `urlLogin()`; validar `next` interno |
| `src/pages/CallbackAuth.jsx` | processar `?code`/hash/erro; trocar por sessão; limpar a URL; navegar para `next` seguro ou `/` |
| `src/pages/RedefinirSenha.jsx` | processar `?code` (se veio direto), exigir sessão, validar senha, chamar `updateUser({ password })`, confirmar e voltar ao login/painel |

### 4.3 Arquivos alterados

| Arquivo | Alteração |
|---|---|
| `src/lib/supabaseClient.js` | adicionar `flowType: 'pkce'`; manter `detectSessionInUrl: false` |
| `src/lib/rotas.js` | declarar `ROTAS_PUBLICAS = ['/login', '/sem-vinculo', '/auth/callback', '/redefinir-senha']` (ou equivalente) e manter `ROTAS_PROTEGIDAS` |
| `src/App.jsx` | adicionar as duas rotas públicas; na raiz, detectar `?code`/`error_description`/hash de auth e encaminhar para `/auth/callback` preservando a query/hash |
| `src/pages/Login.jsx` | link "Esqueci minha senha"; estado de envio; mensagem genérica ("Se o e-mail existir, enviaremos as instruções") |
| `src/context/SessaoContexto.jsx` | opcional: expor `recuperarSenha(email)`/`definirNovaSenha(senha)` ou manter a lógica nas páginas; o mínimo é não quebrar o fluxo atual |

### 4.4 Fluxos

**Confirmação de e-mail**

1. O admin cria o usuário (painel/Admin API) sem confirmar, ou usa
   `inviteUserByEmail` com `redirect_to` para o callback.
2. O e-mail chega com link para o Site URL (padrão) ou para o callback.
3. A raiz detecta `?code`/hash e encaminha para `/auth/callback`.
4. O callback troca o código/token por sessão, limpa a URL e mostra
   "E-mail confirmado" com botão para o painel.
5. Se o link estiver expirado/inválido, mostra mensagem clara e link para
   solicitar novo e-mail ou entrar.

**Recuperação de senha**

1. Em `/login`, o usuário informa o e-mail e clica em "Esqueci minha senha".
2. `resetPasswordForEmail(email, { redirectTo: urlRedefinirSenha() })`.
3. Mensagem genérica, independentemente de o e-mail existir.
4. O link chega em `/redefinir-senha?code=...` (PKCE) ou com hash.
5. A tela troca o código por sessão (se necessário), exibe o formulário de
   nova senha e chama `updateUser({ password })`.
6. Sucesso → mensagem e link para `/login`; erro → mensagem sem detalhe
   sensível.

**Convite**

1. Continua **administrativo** (não há tela de convite).
2. O admin usa `inviteUserByEmail` com `redirect_to` para
   `/redefinir-senha` (ou `/auth/callback?next=/redefinir-senha`).
3. O convidado define a senha na mesma tela.
4. O vínculo em `membros` continua sendo feito pelo administrador; o front
   não escreve em `convites`/`membros`.

### 4.5 Tratamento de erros e sessão expirada

- **Callback:** `error_description`, `code` ausente, code inválido/expirado,
  falha de rede → mensagem única e link para `/login`.
- **Redefinição:** sem sessão → "Link inválido ou expirado"; senha fraca →
  mensagem local antes de chamar o servidor; erro do servidor → mensagem
  genérica.
- **Sessão expirada:** `api.js` já traduz 401 para "Sua sessao expirou. Entre
  novamente."; o `App` já redireciona sem sessão. Melhoria opcional: ao
  receber `SIGNED_OUT`, limpar estados e mostrar aviso no login.
- **Nunca** registrar token, code, hash ou `error_description` completo em
  console/log.

### 4.6 Ordem de implementação sugerida

1. `authUrls.js` + testes de URL (local e produção).
2. `supabaseClient.js` com `flowType: 'pkce'`.
3. `CallbackAuth.jsx` + rota + encaminhamento da raiz.
4. `RedefinirSenha.jsx` + rota.
5. Link e estado de recuperação em `Login.jsx`.
6. Testes de fluxo e ajuste da documentação.

### 4.7 O que **não** muda

- Nenhuma migration, policy, RPC, grant ou view.
- Nenhuma alteração de RLS ou de separação por condomínio.
- Nenhum `service_role`/chave secreta no front.
- Nenhuma alteração no workflow de publicação.

---

## 5. Testes necessários

### 5.1 Automatizados (frontend)

| Teste | O que valida |
|---|---|
| `tests/authUrls.test.js` | URL absoluta correta com `BASE_URL`/`BASENAME`; `next` externo é rejeitado |
| `tests/auth_callback.test.jsx` | `?code` chama `exchangeCodeForSession`; hash chama `setSession`; `error_description` mostra erro; URL é limpa |
| `tests/auth_redefinir.test.jsx` | sem sessão mostra link inválido; senha curta é recusada; senha válida chama `updateUser` |
| `tests/auth_login.test.jsx` | "Esqueci minha senha" chama `resetPasswordForEmail` com `redirectTo` correto; mensagem é genérica |
| `tests/rotas.test.js` | `/auth/callback` e `/redefinir-senha` são públicas e não colidem com módulos |
| `tests/sessao_condominio.test.jsx` | continua passando (regressão) |

### 5.2 Gates

- `npm test` — **antes**, corrigir PD-05 (falha do `404.test.js` na suíte);
- `npm run build` — confirma `base`/`404.html`;
- `npm run check:producao` — confirma URL/chave pública;
- `npm run check:ambiente` — sem segredos.

### 5.3 Testes manuais (com usuário de teste, sem dado real)

1. **Confirmação:** criar usuário de teste, abrir o link, confirmar sessão e
   mensagem.
2. **Recuperação:** solicitar, abrir em janela anônima, definir senha, entrar
   com a nova e confirmar que a antiga falha.
3. **Convite:** convidar usuário de teste, definir senha pelo link.
4. **Redirect não autorizado:** tentar `redirect_to` externo e confirmar
   recusa do Supabase.
5. **Senha fraca:** tentar 6 caracteres e confirmar rejeição.
6. **Expiração:** aguardar/forçar refresh inválido e confirmar ida ao login.
7. **Produção:** repetir 1–3 na URL real do Pages.

---

## 6. Segurança

| Requisito | Situação com o plano |
|---|---|
| Cadastro público desabilitado | **preservado**; nenhuma chamada de `signUp` é adicionada |
| RLS existente | **intacto**; nenhuma migration/policy alterada |
| Separação por condomínio/usuário | **intacta**; o front continua lendo views/RPCs filtradas |
| Ausência de `service_role` no frontend | **preservada**; só a anon key pública |
| Ausência de exposição de tokens | callback limpa a URL após trocar; nada é logado; PKCE evita token de longa duração no hash |
| Redirecionamentos restritos | allow list exata no Supabase + validação de `next` interno no cliente |

Riscos residuais:

- **Scanner de e-mail:** um scanner que abrir o link PKCE primeiro pode
  consumir o `code` (uso único) e fazer o usuário falhar. Mitigação: testar
  com o provedor real; se ocorrer, preferir `token_hash` + `verifyOtp` ou
  orientar o usuário a solicitar novo link.
- **Outro dispositivo:** PKCE exige o `code_verifier` no mesmo navegador;
  abrir o link no celular quando solicitado no desktop falha. Documentar.
- **`next` aberto:** sem validação, um `?next=https://evil` viraria open
  redirect; o plano inclui rejeitar qualquer destino que não comece com `/`
  e não pertença ao app.
- **HTTP 404 do Pages:** as rotas profundas funcionam via `404.html`, mas o
  status é 404; alguns clientes de e-mail exibem aviso. Aceitável para SPA,
  mas deve ser testado.
- **`config.toml` divergente:** não aplicar `config push` sem revisão
  (B-03 da 15.14A).

---

## 7. Riscos e pendências

| ID | Sev. | Pendência |
|---|---|---|
| C-01 | P1 | Redirect URLs ainda vazias no painel; sem elas, os links de e-mail não voltam para o app |
| C-02 | P1 | `detectSessionInUrl=false` sem callback: confirmação não cria sessão e recuperação é inviável hoje |
| C-03 | P2 | PD-05: `tests/404.test.js` falha com `SyntaxError` na suíte completa (isolado passa) |
| C-04 | P2 | Senha mínima/requisitos, MFA, SMTP, rate limits e sessão não verificados no remoto |
| C-05 | P2 | `config.toml` local divergente do remoto (signup/confirmação) |
| C-06 | P2 | Ausência de testes de Auth no front |
| C-07 | P3 | Worktree com `front/tests/rotas.test.js` modificado e não commitado |
| C-08 | P3 | Rotas profundas no Pages respondem HTTP 404 (funciona via `404.html`) |
| C-09 | P3 | Chaves novas (`publishable`/`secret`) coexistem com as legacy; o front usa a legacy `anon` |

---

## 8. Parecer final

**APROVADA COM RESSALVAS.**

O plano é compatível com a arquitetura atual: mantém cadastro fechado, RLS,
separação por condomínio, ausência de credencial administrativa no front e
allow list exata. A implementação é enxuta (3 arquivos novos e 5 alterações)
e não exige migration nem alteração de banco.

As ressalvas são operacionais e de verificação:

1. as **Redirect URLs ainda estão vazias** e precisam ser cadastradas
   manualmente (seção 2.2);
2. o fluxo de recuperação/confirmação **não existe** no front e depende da
   implementação planejada (C-02);
3. a suíte completa está **vermelha por PD-05** (C-03), o que precisa ser
   resolvido antes de tratar o build como gate confiável;
4. senha, MFA, SMTP e sessão do remoto continuam **não verificados** (C-04).

Nenhum arquivo foi modificado, nenhuma SQL/migration foi executada, nenhuma
configuração remota foi alterada, nenhum commit/push/deploy foi feito e
nenhuma credencial foi alterada.

**Execução interrompida. Aguardo autorização expressa para a implementação.**
