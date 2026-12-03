# Relatório da FASE 15.14C - Implementação controlada da autenticação

**Data:** 20/11/2026
**HEAD de referência:** `50e31fce1413229f690b7408ceaa2d145b3aeaf0` (inalterado)
**Resultado:** **APROVADA COM RESSALVAS**
**Execução:** interrompida após a validação local. Nenhum commit, push, deploy,
SQL, migration ou alteração remota.

---

## 1. Revisão técnica obrigatória (ETAPA 1)

Antes de tocar em qualquer arquivo, o plano da FASE 15.14B foi revisto contra a
documentação oficial do Supabase e contra os tipos da biblioteca instalada.

### 1.1 O que a documentação e a biblioteca confirmam

- A biblioteca instalada é `@supabase/auth-js@2.119.0` (via
  `@supabase/supabase-js`). Seus tipos expõem `flowType: 'implicit' | 'pkce'`,
  `exchangeCodeForSession`, `setSession`, `verifyOtp`, `resetPasswordForEmail` e
  `updateUser`. `EmailOtpType` inclui `signup`, `invite`, `magiclink`,
  `recovery`, `email_change` e `email`.
- A documentação de **Email Templates** confirma os e-mails de autenticação
  (confirmar cadastro, convite, mágico/OTP, troca de e-mail, redefinir senha e
  reautenticação) e as variáveis de template, entre elas `{{ .SiteURL }}`,
  `{{ .ConfirmationURL }}` e `{{ .TokenHash }}`.
- A página de referência de `verifyOtp` não devolveu o corpo da referência na
  consulta (apenas a navegação do site). Por isso, a decisão foi ancorada nos
  tipos locais da biblioteca e na restrição explícita do enunciado desta fase.

### 1.2 Correção aplicada ao plano da 15.14B

O plano anterior tratava o retorno do convite como se fosse o mesmo fluxo PKCE
da confirmação de cadastro. **Isso estava errado.**

| Fluxo | Mecanismo correto | Por quê |
|---|---|---|
| Convite administrativo (`inviteUserByEmail`) | **não é PKCE**. O link vem com tokens no fragmento (`#access_token=...`) ou, com template customizado, com `token_hash` + `type=invite` | a Admin API não gera `code_challenge`; não existe `code_verifier` para trocar |
| Confirmação de e-mail / magic link | `exchangeCodeForSession(code)` quando o link é PKCE; `verifyOtp({ token_hash, type: 'signup' })` quando o template usa `token_hash` | PKCE exige mesmo navegador; `token_hash` não |
| Recuperação de senha | `resetPasswordForEmail(..., { redirectTo })` + `exchangeCodeForSession` (PKCE) ou `verifyOtp({ token_hash, type: 'recovery' })` | o link de recuperação chega na própria tela de redefinição |
| Convite/recuperação em outro dispositivo | **`token_hash` + `verifyOtp`** | o `code_verifier` do PKCE fica no navegador de origem; abrir em outro aparelho falha |
| Scanners automáticos de e-mail | **`token_hash` + `verifyOtp`** | o token só é consumido quando o app chama a API; com `ConfirmationURL`, o scanner pode consumir o `code` de uso único antes da pessoa |
| Definir senha após convite/recuperação | `updateUser({ password })` com a sessão já criada | o SDK exige sessão válida; nunca `signUp` nem escrita direta em tabela |

**Decisão:** o callback aceita os três formatos (PKCE, `token_hash` e tokens no
hash), mas o caminho recomendado — e listado como configuração manual pendente —
é trocar os templates de convite e recuperação para `token_hash`. Assim o app
funciona em qualquer dispositivo e resiste a scanners, sem depender de `code`
de uso único.

### 1.3 `detectSessionInUrl`

**Mantido `false`.** Foi acrescentado `flowType: 'pkce'` no cliente.

Justificativa: com várias rotas sob um `basename`, o parse automático tentaria
consumir o código em qualquer página que carregasse com `?code=`. O app agora
tem callback explícito (`/auth/callback` e processamento também em
`/redefinir-senha`), que controla erro, limpeza da URL e destino interno.

---

## 2. Arquivos modificados

### 2.1 Criados (6 de código)

| Arquivo | Responsabilidade |
|---|---|
| `front/src/lib/authUrls.js` | URLs absolutas de login/callback/redefinição a partir da origem + `BASENAME`; `destinoInternoSeguro` contra open redirect |
| `front/src/lib/authLinks.js` | leitura de parâmetros (query **e** fragmento), limpeza da URL, tradução de erros sem expor texto cru |
| `front/src/lib/authFluxo.js` | execução do fluxo: `exchangeCodeForSession`, `verifyOtp`, `setSession`; escolha do destino por tipo de link |
| `front/src/hooks/useFluxoDoLink.js` | lê e limpa a URL uma vez e executa o fluxo uma única vez (seguro sob `StrictMode`) |
| `front/src/pages/CallbackAuth.jsx` | tela do callback com estados validando/ok/erro e link de continuação |
| `front/src/pages/RedefinirSenha.jsx` | aceitação de convite e redefinição: exige sessão, valida senha, chama `updateUser` |

### 2.2 Alterados (6)

| Arquivo | Alteração |
|---|---|
| `front/src/lib/supabaseClient.js` | `flowType: 'pkce'`; `detectSessionInUrl` continua `false`; persistência e refresh intactos |
| `front/src/lib/rotas.js` | `ROTAS_DE_LINK_AUTH` e `ROTAS_PUBLICAS_AUTH` |
| `front/src/App.jsx` | rotas `/auth/callback` e `/redefinir-senha`; o gate de carregamento da sessão **não** cobre essas duas rotas (senão o componente seria desmontado no meio da troca de código) |
| `front/src/pages/Login.jsx` | link "Esqueci minha senha", modo de recuperação, `resetPasswordForEmail` com `redirectTo`, resposta genérica |
| `front/src/styles/componentes.css` | `.login__sucesso` e `.login__link-botao` |
| `front/scripts/gerar-404.mjs` | remoção do shebang (causa do PD-05) |

### 2.3 Testes criados (7 arquivos, 54 testes)

`auth_urls.test.js`, `auth_links.test.js`, `auth_fluxo.test.js`,
`auth_callback.test.jsx`, `auth_redefinir.test.jsx`, `auth_login.test.jsx`,
`auth_rotas.test.jsx`.

Nenhuma migration, policy, RPC, grant, view, `.env`, secret, workflow ou
configuração remota foi alterada.

---

## 3. Fluxos implementados

### 3.1 Convite (administrativo)

1. O administrador cria o convite (painel/Admin API). Não existe tela de
   convite no front e o cadastro público continua desabilitado.
2. O link volta para `/auth/callback`:
   - com `token_hash` + `type=invite` → `verifyOtp` (funciona em qualquer
     dispositivo e com scanner);
   - com `#access_token` + `#refresh_token` → `setSession` (formato entregue
     pelo `inviteUserByEmail` sem PKCE).
3. O callback mostra "Link validado" e encaminha para `/redefinir-senha`.
4. A tela exige sessão e chama `updateUser({ password })`.
5. O vínculo em `membros` continua sendo feito pelo administrador; sem vínculo,
   o app mostra `/sem-vinculo`, como hoje.

### 3.2 Confirmação de e-mail

- Link com `code` (PKCE) → `exchangeCodeForSession`;
- link com `token_hash` + `type=signup` → `verifyOtp`;
- link padrão que aponta para a Site URL (raiz) **não** é processado pelo app,
  porque a raiz é uma rota protegida e o token estaria no hash. Para esse caso,
  o template precisa apontar para `/auth/callback` (configuração manual).
- Destino padrão após confirmação: `/` (ou `next` interno validado).

### 3.3 Recuperação e redefinição

1. "Esqueci minha senha" → `resetPasswordForEmail(email, { redirectTo:
   urlRedefinirSenha() })`, com **a mesma mensagem** independentemente do
   resultado (não enumera contas).
2. O link chega em `/redefinir-senha` com `code` (PKCE), `token_hash` ou tokens
   no hash; o hook da tela processa qualquer um dos três.
3. Senha mínima local de 12 caracteres e confirmação igual; o servidor valida
   complexidade.
4. `updateUser({ password })`; sucesso mostra "Senha definida", erro mostra
   mensagem traduzida, sem texto cru do servidor.

### 3.4 Erros, links expirados e limpeza da URL

- Erros conhecidos (expirado, já usado, inválido) viram frases fixas; qualquer
  outro erro vira mensagem genérica.
- `error_description` do link **não** é exibido nem registrado.
- `code`, `token_hash`, `access_token`, `refresh_token`, `type`, `error`,
  `error_description` etc. são removidos da URL por `history.replaceState`
  **antes** da navegação. `next` permanece (não é credencial) e é validado.
- `next` externo, `//host`, `javascript:`, `..` e barra invertida são recusados.

---

## 4. Testes executados e resultados

| Comando | Resultado |
|---|---|
| `npm test` (suíte completa) | **20 arquivos, 202 testes aprovados** — antes eram 13 arquivos, 143 testes e 1 falha |
| `npx vitest run tests/404.test.js` | **5/5 aprovados** (PD-05 resolvido) |
| `npm run build` | **OK** — 114 módulos, `dist/index.html` com assets em `/anperez_condominios/assets/`, `404.html` idêntico ao `index.html` |
| `npm run check:producao` | **OK com valores sintéticos** (URL `https://<ref>.supabase.co` e chave `sb_publishable_` de exemplo). Sem as variáveis no ambiente, falha corretamente com "ausente" — nenhum secret foi lido |
| `npm run lint` | **1 erro e 1 aviso preexistentes**: `vi is not defined` em `tests/api.test.js` e `react-refresh/only-export-components` em `SessaoContexto.jsx`. Nenhum arquivo novo introduziu erro de lint |

Cobertura nova: convite válido, convite expirado, convite em outro dispositivo
(tratado pelo caminho `token_hash`, testado no fluxo), recuperação, redefinição
(senha curta, senhas diferentes, sucesso, erro do servidor), código PKCE, link
implicito, `next` externo, erros na URL, dupla execução sob `StrictMode`, rotas
públicas/privadas e regressão de login/logout.

**Importante:** compilação e testes não provam que os e-mails reais chegam nem
que os links do Supabase estão corretos. Isso depende das configurações manuais
da seção 6 e de teste com conta de teste em produção.

---

## 5. Problemas encontrados

| ID | Problema | Tratamento |
|---|---|---|
| C-03 / PD-05 | `tests/404.test.js` falhava com `SyntaxError: Invalid or unexpected token` ao importar `scripts/gerar-404.mjs` | **Causa identificada:** o `#!/usr/bin/env node` no início do `.mjs` importado pelo Vitest. O arquivo é executado com `node scripts/gerar-404.mjs` e importado pelo plugin do Vite — o shebang não é necessário. Removido; teste isolado e suíte completa passam |
| — | `check:producao` falha localmente sem `VITE_SUPABASE_URL`/`VITE_SUPABASE_ANON_KEY` | Comportamento correto do gate. Validado com valores sintéticos; nenhuma credencial foi consultada |
| — | Lint com erro preexistente em `tests/api.test.js` | Não alterado (fora do escopo e não introduzido nesta fase) |
| — | `App.jsx` desmontava as rotas de link durante a carga da sessão | Corrigido com `ROTAS_DE_LINK_AUTH`: o gate de sessão não cobre callback/redefinição |
| — | Risco de dupla troca de código no `StrictMode` | Corrigido com `promessaRef` no hook; teste específico confirma uma única chamada |

Riscos residuais:

- **Scanners de e-mail:** se o administrador mantiver o template padrão com
  `{{ .ConfirmationURL }}`, o link pode ser consumido por scanner antes da
  pessoa. Mitigação: templates com `token_hash` (seção 6).
- **Outro dispositivo:** PKCE exige o mesmo navegador; `token_hash` resolve.
- **HTTP 404 no Pages:** rotas profundas são servidas pelo `404.html`, mas o
  status HTTP é 404. Aceitável para SPA; testar no cliente de e-mail real.
- **`config.toml` local divergente:** `enable_signup=true` e
  `enable_confirmations=false` no arquivo versionado, ao contrário do remoto.
  Não aplicar `supabase config push` sem revisão.
- **Fluxos reais não testados:** nenhum e-mail foi enviado nesta fase.

---

## 6. Configurações manuais pendentes (administrador)

Nada abaixo foi alterado nesta fase.

### 6.1 Redirect URLs — Authentication → URL Configuration

Site URL já corrigida: `https://andreperez27.github.io/anperez_condominios/`.

Adicionar **exatamente** (sem wildcard, sem `localhost`):

```text
https://andreperez27.github.io/anperez_condominios/auth/callback
https://andreperez27.github.io/anperez_condominios/redefinir-senha
```

### 6.2 Templates de e-mail — Authentication → Email Templates

Para funcionar em outro dispositivo e resistir a scanners, trocar os links dos
templates de **Invite user** e **Reset password** para `token_hash`:

```html
<!-- Convite -->
<a href="{{ .SiteURL }}auth/callback?token_hash={{ .TokenHash }}&type=invite">Aceitar convite</a>

<!-- Recuperação -->
<a href="{{ .SiteURL }}redefinir-senha?token_hash={{ .TokenHash }}&type=recovery">Redefinir senha</a>
```

`{{ .SiteURL }}` já termina com `/anperez_condominios/`, por isso não vai outra
barra. Confirmar também o template de **Confirm signup** — pode apontar para
`{{ .SiteURL }}auth/callback?token_hash={{ .TokenHash }}&type=signup`.
Se o administrador preferir manter `{{ .ConfirmationURL }}`, o app continua
funcionando **somente no mesmo navegador** (PKCE/implicito). Por isso a
alteração dos templates é necessária para o fluxo em outro aparelho.

### 6.3 Convite administrativo

Ao usar `inviteUserByEmail`, informar `redirect_to` igual à URL do callback.
Lembrar: esse método não suporta PKCE; o app já trata o formato implicito.
Depois, vincular o usuário ao condomínio em `membros`.

### 6.4 Parâmetros de segurança

| Item | Recomendação |
|---|---|
| Cadastro público | manter **desabilitado** |
| Confirmação de e-mail | manter **obrigatória** |
| Senha mínima | **12** caracteres |
| Requisitos de senha | `lower_upper_letters_digits_symbols` (ou mínimo 10 com letras e dígitos) |
| `secure_password_change` | **true** |
| MFA/TOTP | habilitar; exigir para auditor e síndico |
| Rate limits | conferir sign-in, verificações e e-mails |
| Sessão | JWT 1 h, rotação de refresh ativa |
| SMTP | provedor próprio com remetente do domínio, se o mailer padrão não for suficiente |

---

## 7. Parecer final

**APROVADA COM RESSALVAS.**

A implementação está completa e coerente com a arquitetura: cadastro fechado,
acesso por convite administrativo, RLS e separação por condomínio intactos,
nenhuma chave administrativa no front, nenhuma migration e nenhuma alteração
remota. A suíte local está verde (202 testes), o build gera o prefixo correto do
Pages e o PD-05 foi corrigido na causa.

As ressalvas são operacionais:

1. as **Redirect URLs ainda não foram cadastradas** (6.1) — sem elas, os links
   de e-mail não voltam para o app;
2. os **templates de convite/recuperação** precisam ser ajustados para
   `token_hash` (6.2); sem isso, o fluxo fica limitado ao mesmo navegador e
   vulnerável a scanners;
3. os fluxos **reais de e-mail não foram testados** em produção;
4. senha, MFA, SMTP e sessão do remoto seguem **não verificados** (6.4);
5. o erro de lint preexistente em `tests/api.test.js` permanece.

Nenhum arquivo de configuração remota, secret, banco ou repositório foi
alterado. HEAD continua `50e31fc`; nenhum commit, push ou deploy.

**Execução interrompida. Aguardo autorização expressa para a próxima etapa**
(cadastro das configurações manuais pelo administrador e teste dos fluxos reais
com conta de teste).
