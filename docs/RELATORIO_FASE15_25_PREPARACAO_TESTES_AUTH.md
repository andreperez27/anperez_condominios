# Relatorio da FASE 15.25 - Preparacao dos testes funcionais de autenticacao

**Data:** 20/11/2026
**Classificacao:** **APROVADA**
**Objetivo:** auditar o codigo publicado e preparar os testes funcionais reais de autenticacao, **sem enviar e-mails, criar convites, solicitar recuperacoes ou modificar contas**.

Nesta fase nao houve alteracao de codigo, SQL, Supabase, templates, secrets, configuracoes, commit, push ou deploy. Nenhum valor de senha, token, `token_hash` ou link privado foi solicitado, lido ou registrado.

---

## 1. Auditoria do codigo publicado

O codigo auditado corresponde ao build publicado (commit `c951beb0905ae7c36020483d3af9b79a67bf4cd2`, originado do HEAD Dev `0b619ffd...`).

| # | Item | Evidencia | Resultado |
|---|---|---|---|
| 1 | Fluxo de login | `Login.jsx` → `entrar(email, senha)` → `signInWithPassword`; erro sempre generico "E-mail ou senha invalidos." | **conforme** |
| 2 | Fluxo de logout | `SessaoContexto.jsx` `sair()` → `supabase.auth.signOut()` + limpa condominios/competencias/papeis | **conforme** |
| 3 | Recuperacao de senha | `resetPasswordForEmail(email, { redirectTo: urlRedefinirSenha() })`; mensagem identica independente do resultado | **conforme** |
| 4 | `token_hash` | `authFluxo.js` → `verifyOtp({ token_hash, type })`; lido de query **ou** fragmento | **conforme** |
| 5 | Parametro `type` | validado contra `TIPOS_OTP`; `invite`/`recovery` → `/redefinir-senha` | **conforme** |
| 6 | Callback PKCE | `exchangeCodeForSession(code)` quando ha `?code=`; `promessaRef` evita dupla troca no `StrictMode` | **conforme** |
| 7 | Sessoes | `getSession` + `onAuthStateChange`; `persistSession: true`, `autoRefreshToken: true`, `detectSessionInUrl: false` | **conforme** |
| 8 | Redirecionamentos | `destinoAposLink`: `next` valido → destino por tipo → `/`; `destinoInternoSeguro` bloqueia open redirect | **conforme** |
| 9 | Erros/tokens invalidos | `mensagemDeErroAuth` traduz expirado/ja usado/invalido; texto cru do servidor nao vai para a tela | **conforme** |
| 10 | Fallback `404.html` | `gerar-404.mjs` copia `index.html`; assets absolutos; Router com `basename` resolve a rota | **conforme, com ressalva** |

### 1.1 Preservacao dos parametros de URL

- `lerParametrosAuth(window.location.href)` le `code`, `token_hash`, `type`, `access_token`, `refresh_token`, `error`, `error_description` e `next` de **query e fragmento**.
- `limparParametrosAuthDaUrl()` usa `history.replaceState` — **nao recarrega** a pagina e remove apenas parametros de credencial; `next` e preservado e validado.
- A limpeza acontece **antes** de `executarFluxoAuth`, mas **apos** a leitura (`useFluxoDoLink`), entao o token nao se perde.
- Teste automatico especifico cobre href absoluto com `token_hash` + `type=invite` e com `code` (`tests/auth_links.test.js`, `tests/auth_callback.test.jsx`).

### 1.2 Compatibilidade com o fallback 404 do Pages

O `404.html` e uma **copia byte a byte** do `index.html` (sem script de redirecionamento). Isso e suficiente porque:

1. o GitHub Pages **nao redireciona** — serves o HTML do `404.html` na URL solicitada, com HTTP 404;
2. a URL completa, **inclusive `?token_hash=...&type=...`**, permanece em `window.location.href`;
3. o React Router com `basename=/anperez_condominios` resolve `/auth/callback` ou `/redefinir-senha` pelo `pathname`;
4. o hook le a `href` e extrai os parametros — a query sobrevive ao fallback.

Evidencia da FASE 15.24: `/redefinir-senha` e `/auth/callback` retornam HTTP 404, mas com o **mesmo SHA-256** do `index.html` publicado (`1534808B...F2`) e o bundle `/anperez_condominios/assets/index-DL9Bz245.js`.

**Ressalva:** o status HTTP 404 pode fazer com que alguns clientes de e-mail (inclusive o Gmail, dependendo de filtros de seguranca) sinalizem o link como problematico. Isso nao impede o SPA de funcionar, mas deve ser observado no teste D.

### 1.3 Limitacoes identificadas (nao sao falhas)

- O login sempre navega para `/`; o parametro `next` **nao** e usado na tela de login (apenas no callback). Nao ha demanda atual para preservar destino pos-login.
- A senha minima local e 12 caracteres; complexidade adicional e validada pelo servidor. A tela mostra mensagem generica se o servidor recusar.
- Nao ha tela de MFA/TOTP no front — configuracao pendente listada na FASE 15.14D.

---

## 2. Testes automatizados

| Comando | Resultado |
|---|---|
| Testes de autenticacao (7 arquivos: `auth_urls`, `auth_links`, `auth_fluxo`, `auth_callback`, `auth_redefinir`, `auth_login`, `auth_rotas`) | **7 arquivos, 54 testes aprovados** — 0 falhas |
| `npm test` (suíte completa) | **20 arquivos, 202 testes aprovados** — 0 falhas |
| `npm run build` | **OK** — `404.html` gerado (1199 bytes, copia do `index.html`) |
| `npm run check:ambiente` | **OK** |
| `npm run check:segredos` | **OK** |
| `npm run check:producao` | **OK com valores SINTETICOS** — nenhum secret real lido |
| `npm run lint` | **1 erro e 1 aviso preexistentes**: `'vi' is not defined` em `tests/api.test.js` e `react-refresh/only-export-components` em `SessaoContexto.jsx`. Nenhum arquivo de auth introduziu erro |

**Falhas novas: nenhuma.** Nao foi executada correcao automatica de dependencias.

---

## 3. Matriz de testes manuais

**Regras gerais:** usar **somente conta de teste controlada pelo usuario**. **Nao compartilhar** senhas, tokens, `token_hash`, codigos ou links privados — observar localmente e registrar apenas "ok/falhou" e a mensagem curta exibida na tela. Nunca colar links de e-mail em documentos, chat ou tickets. Interromper a sequencia na primeira falha de seguranca.

### A. Login com conta existente

| Campo | Instrucao |
|---|---|
| Procedimento | Abrir `https://andreperez27.github.io/anperez_condominios/login`; informar e-mail e senha da conta de teste; clicar em **Entrar** |
| Resultado esperado | Painel carrega; recarregar a pagina mantem a sessao |
| Evidencia | Tela do dashboard com seletor de condominio/competencia; URL permanece `/anperez_condominios/` |
| Aprovacao | Login bem-sucedido e sessao persistida apos F5 |
| Interrupcao | Se aparecer erro generico, conferir a conta no painel Supabase (sem ler tokens) e parar; nao tentar recuperacao ainda |

### B. Logout e encerramento da sessao

| Campo | Instrucao |
|---|---|
| Procedimento | Na interface autenticada, acionar **Sair**; em seguida, tentar abrir `/anperez_condominios/controle/conciliacao` diretamente |
| Resultado esperado | Sessao encerrada; rota protegida redireciona para `/login` |
| Evidencia | Tela de login; recarregamento nao restaura o acesso |
| Aprovacao | Acesso negado apos logout |
| Interrupcao | Se a rota protegida abrir apos logout, parar imediatamente — falha de seguranca |

### C. Recuperacao de senha (conta controlada)

| Campo | Instrucao |
|---|---|
| Procedimento | Em `/login`, clicar em **Esqueci minha senha**, informar o e-mail da conta de teste e clicar em **Enviar instrucoes**. Repetir com e-mail nao cadastrado (autorizado para teste) e comparar as telas |
| Resultado esperado | **Mesma** mensagem: "Se este e-mail estiver cadastrado, enviaremos as instrucoes..." |
| Evidencia | Ausencia de diferenca visual/tempo que revele se a conta existe |
| Aprovacao | Respostas identicas |
| Interrupcao | Se as mensagens divergirem, parar — vazamento de enumeracao de contas |

### D. Abertura do link no Gmail

| Campo | Instrucao |
|---|---|
| Procedimento | Abrir o e-mail recebido no Gmail na conta de teste; observar o **destino do botao** antes de clicar; clicar uma unica vez; observar se o navegador avisa sobre pagina 404 |
| Resultado esperado | Link aponta para `.../anperez_condominios/redefinir-senha?...` (recuperacao) ou `.../auth/callback?...` (convite); a pagina abre com o app e mostra "Validando o link" → "Definir senha" |
| Evidencia | Tela "Definir senha" ou mensagem clara de erro; **HTTP 404 no navegador e esperado**, desde que o conteudo seja o app (nao a pagina padrao do GitHub) |
| Aprovacao | App carrega e interpreta os parametros da URL |
| Interrupcao | Se aparecer a pagina padrao "There isn't a GitHub Pages site here" ou "Site not found", **nao clicar novamente**; parar e reportar |

### E. Definicao de nova senha

| Campo | Instrucao |
|---|---|
| Procedimento | Na tela "Definir senha", preencher nova senha (>= 12 caracteres, com maiuscula, minuscula, numero e simbolo) e confirmacao; clicar em **Salvar senha** |
| Resultado esperado | "Senha definida" e link "Ir para o painel" |
| Evidencia | Ausencia de erro "Link invalido ou expirado"; URL sem `token_hash`/`type` |
| Aprovacao | Confirmacao de senha definida |
| Interrupcao | Se o servidor recusar a complexidade, usar senha mais forte **uma vez**; se ainda falhar, parar |

### F. Novo login com a senha atualizada

| Campo | Instrucao |
|---|---|
| Procedimento | Sair (se estiver autenticado), abrir `/login` e entrar com a **nova** senha; depois tentar com a **antiga** |
| Resultado esperado | Nova senha funciona; antiga falha com mensagem generica |
| Evidencia | Painel carrega apenas com a nova senha |
| Aprovacao | Nova senha aceita e antiga rejeitada |
| Interrupcao | Se a antiga ainda funcionar, parar — `updateUser` nao persistiu |

### G. Convite de usuario controlado (somente apos A-F aprovados)

| Campo | Instrucao |
|---|---|
| Procedimento | O administrador cria o convite no painel Supabase para e-mail de teste autorizado; o convidado abre o link em **outro dispositivo ou aba anonima** e define a senha |
| Resultado esperado | `/auth/callback` valida o convite → "Definir minha senha" → `/redefinir-senha` → "Senha definida"; apos vinculo administrativo em `membros`, o painel carrega |
| Evidencia | Mensagens "Link validado" e "Senha definida"; sem vínculo, `/sem-vinculo` e esperado |
| Aprovacao | Convite aceito em outro dispositivo e senha definida |
| Interrupcao | Se aparecer "Link invalido ou expirado", nao reenviar convite automaticamente; parar e reportar |

**Nao usar links reais de recuperacao/convite de usuarios do condominio.**

---

## 4. Riscos encontrados

| ID | Risco | Impacto | mitigacao observada |
|---|---|---|---|
| T-01 | Rotas profundas retornam HTTP 404 (fallback do Pages) | clientes de e-mail podem sinalizar link | SPA e servido com hash identico ao `index.html`; observar no teste D |
| T-02 | `token_hash` em outro dispositivo depende do template correto | convite/recuperacao podem falhar fora do navegador de origem | template configurado no Supabase (informado no contexto); validar no teste G |
| T-03 | Complexidade de senha maior que 12 no servidor | teste E pode falhar na primeira tentativa | usar senha forte; mensagem generica sem texto cru |
| T-04 | Conta de teste sem vinculo em `membros` | apos definir senha, `/sem-vinculo` e esperado | nao interpretar como falha de autenticacao |
| T-05 | Erro de lint preexistente (`vi` em `tests/api.test.js`) | ruido em CI | fora do escopo; nao corrigido |
| T-06 | Workflow sem gates de `npm test`/`lint` | regressao poderia passar | preexistente; nao alterado |

---

## 5. Sequencia recomendada

1. **A** (login) → **B** (logout) — valida sessao e rotas protegidas, sem e-mail.
2. **C** (recuperacao) → **D** (abrir e-mail) → **E** (definir senha) → **F** (novo login) — unico bloco que envia e-mail; executar somente com autorizacao e conta controlada.
3. **G** (convite) — somente se A-F aprovados; cria conta nova e exige vinculo administrativo.
4. Apos cada etapa, registrar apenas resultado e mensagem curta; **nao compartilhar** links, tokens ou senhas.
5. Se qualquer etapa falhar, parar e reportar antes de continuar.

---

## 6. Parecer final

**APROVADA.**

A auditoria do codigo publicado confirmou os 10 itens solicitados, com atencao especial a preservacao de `token_hash`, `type`, `code` e demais parametros atraves do fallback 404 do Pages — que foram lidos antes da limpeza da URL e entregues ao Router corretamente. Os testes automatizados estao verdes (54 de autenticacao, 202 no total), build e checks aprovados; a unica falha e o erro de lint preexistente. A matriz A-G esta pronta para execucao pelo usuario, sem exposicao de credenciais.

**Nenhum e-mail foi enviado, nenhuma conta foi modificada e nenhuma configuracao remota foi alterada. Aguardo orientacao antes de qualquer teste que envie e-mails ou modifique dados remotos.**
