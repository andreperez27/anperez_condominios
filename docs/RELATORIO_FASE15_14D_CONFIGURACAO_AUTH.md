# Relatorio da FASE 15.14D - Preparacao da configuracao manual do Supabase Auth

**Data:** 20/11/2026
**HEAD de referencia:** `50e31fce1413229f690b7408ceaa2d145b3aeaf0` (inalterado)
**Finalidade:** entregar instrucoes para o administrador configurar o Supabase Auth e executar os primeiros testes reais.
**Resultado:** **PREPARADO PARA EXECUÇÃO MANUAL — AGUARDANDO AUTORIZAÇÃO**

Nesta fase nao houve alteracao de codigo, SQL, migration, config remota, secret,
commit, push ou publicacao. Foram criados apenas este relatorio e a entrada no
diario de bordo. Nenhum e-mail foi enviado e nenhuma conta foi consultada.

---

## ETAPA 1 — Conferencia do codigo

Os dez arquivos da FASE 15.14C foram lidos um a um. A tabela abaixo é o contrato
entre o painel do Supabase e o front: é exatamente isso que o codigo espera
receber.

| Arquivo | Parametro / caminho que espera | Como trata |
|---|---|---|
| `src/lib/authUrls.js` | `CAMINHOS_AUTH`: `/login`, `/auth/callback`, `/redefinir-senha` | monta URL absoluta com `window.location.origin + BASENAME`; em producao `BASENAME = /anperez_condominios`. `destinoInternoSeguro` so aceita caminho interno |
| `src/lib/authLinks.js` | query **e** fragmento: `code`, `token_hash`, `type`, `access_token`, `refresh_token`, `error`, `error_description`, `next` | `lerParametrosAuth` le os dois lugares; `limparParametrosAuthDaUrl` remove os parametros de credencial antes da navegacao. `TIPOS_OTP = [signup, invite, magiclink, recovery, email_change, email]` |
| `src/lib/authFluxo.js` | `code`; `token_hash` + `type`; `access_token` + `refresh_token` | `code` → `exchangeCodeForSession`; `token_hash` → `verifyOtp({ token_hash, type })`; hash → `setSession`. `DESTINO_PADRAO_POR_TIPO`: `invite` e `recovery` → `/redefinir-senha` |
| `src/hooks/useFluxoDoLink.js` | `window.location.href` | le e limpa uma vez; `promessaRef` impede dupla consumacao sob `StrictMode` |
| `src/pages/CallbackAuth.jsx` | rota `/auth/callback` | mostra "Validando o link" → "Link validado" / "Nao foi possivel validar"; link de continuacao para `destino` |
| `src/pages/RedefinirSenha.jsx` | rota `/redefinir-senha`; sessao ativa | processa o link nela propria (PKCE, token_hash ou hash); exige `sessao`; `SENHA_MINIMA = 12` e confirmacao; `updateUser({ password })` |
| `src/pages/Login.jsx` | `/login` | "Esqueci minha senha" → `resetPasswordForEmail(email, { redirectTo: urlRedefinirSenha() })`; resposta generica |
| `src/lib/supabaseClient.js` | — | `persistSession: true`, `autoRefreshToken: true`, `flowType: 'pkce'`, `detectSessionInUrl: false` (callback explicito) |
| `src/lib/rotas.js` | `/auth/callback`, `/redefinir-senha` | `ROTAS_DE_LINK_AUTH`; `ROTAS_PUBLICAS_AUTH = ['/login', '/sem-vinculo', ...links]` |
| `src/App.jsx` | as mesmas rotas | rotas publicas e fora do gate de carregamento da sessao |

### 1.1 Formatos aceitos e qual usar

| Formato do link | Chamada do SDK | Funciona em outro dispositivo | Resiste a scanner | Recomendado para |
|---|---|---|---|---|
| `?token_hash=...&type=...` | `verifyOtp` | **sim** | **sim** (o token so e consumido no POST do app) | convite e recuperacao |
| `?code=...` (PKCE) | `exchangeCodeForSession` | nao (`code_verifier` fica no navegador de origem) | parcial | confirmacao de cadastro/magic link no mesmo navegador |
| `#access_token=...&refresh_token=...` | `setSession` | sim, dependendo do cliente | nao | fallback do `inviteUserByEmail` sem PKCE |

**Conclusao da conferencia:** os templates de convite e recuperacao devem usar
`token_hash`. O `code` nao deve aparecer nesses dois templates. O codigo aceita
os tres formatos, mas apenas `token_hash` satisfaz simultaneamente "outro
dispositivo" e "scanner de e-mail".

### 1.2 CODIGO x rota de destino — nao sao a mesma

- **Invite:** o template aponta para `/auth/callback`. O callback cria a sessao
  com `verifyOtp({ type: 'invite' })` e encaminha para `/redefinir-senha`
  (botao "Definir minha senha").
- **Reset password:** o template aponta **diretamente** para
  `/redefinir-senha`. Isso é o mesmo `redirectTo` que `Login.jsx` envia em
  `resetPasswordForEmail`, e a propria tela ja processa o `token_hash` (`type:
  'recovery'`) e mostra o formulario. Enviar o reset ao callback tambem
  funcionaria e terminaria na mesma tela, mas geraria um clique extra sem
  beneficio — por isso os modelos abaixo usam rotas diferentes.

### 1.3 Parametros obrigatorios nos links

| Parametro | Valor no Invite | Valor no Reset | Por que |
|---|---|---|---|
| `token_hash` | `{{ .TokenHash }}` | `{{ .TokenHash }}` | e o que `verifyOtp` consome |
| `type` | `invite` | `recovery` | o app valida contra `TIPOS_OTP` e escolhe o destino |
| `next` | nao usar | nao usar | opcional; se usado, precisa ser caminho interno codificado |
| `code` / `access_token` | nao usar | nao usar | formatos antigos; o app aceita, mas sao os que sofrem com scanner/PKCE |

Codificacao: `{{ .TokenHash }}` e uma string hexadecimal URL-safe; nao precisa
de escape adicional. Nos modelos abaixo o separador `&` foi escrito como
`&amp;` para o HTML ser valido — o navegador converte para `&` ao abrir o link.
Nao usar `{{ .ConfirmationURL }}` nesses templates: ele aponta para o endpoint
`verify` do Supabase e consome o token no proprio GET, que é o que scanners
fazem.

---

## ETAPA 2 — Modelos HTML completos dos templates

Copiar e colar cada bloco no painel:
**Authentication → Email Templates → Invite user / Reset password**.
Substituir o conteudo existente. Os assumtos sugeridos estao no titulo de cada bloco.

### 2.1 Invite user — assunto: `Convite para o ANPEREZ Condominios`

```html
<!doctype html>
<html lang="pt-BR">
  <head>
    <meta charset="utf-8" />
    <title>Convite para o ANPEREZ Condominios</title>
  </head>
  <body style="margin:0;padding:24px;background:#f4f6fb;font-family:Arial,Helvetica,sans-serif;color:#12203a;">
    <table role="presentation" cellpadding="0" cellspacing="0" width="100%" style="max-width:600px;margin:0 auto;background:#ffffff;border-radius:8px;">
      <tr>
        <td style="padding:24px;">
          <p style="margin:0 0 8px;font-weight:bold;color:#001030;">ANPEREZ Condominios</p>
          <h1 style="font-size:20px;margin:0 0 16px;">Voce foi convidado</h1>
          <p style="margin:0 0 16px;line-height:1.5;">
            Um administrador convidou <strong>{{ .Email }}</strong> para acessar o sistema de gestao do condominio.
          </p>
          <p style="margin:0 0 16px;line-height:1.5;">
            Use o botao abaixo para aceitar o convite e definir sua senha. O vinculo com o condominio é feito pelo administrador.
          </p>
          <p style="margin:0 0 16px;">
            <a href="{{ .SiteURL }}auth/callback?token_hash={{ .TokenHash }}&amp;type=invite"
               style="background:#001030;color:#ffffff;padding:12px 20px;text-decoration:none;border-radius:6px;display:inline-block;">
              Aceitar convite
            </a>
          </p>
          <p style="margin:0;color:#5a667a;font-size:13px;line-height:1.5;">
            Este link expira em breve e so pode ser usado uma vez. Nao o encaminhe.
            Se voce nao esperava este convite, ignore este e-mail.
          </p>
        </td>
      </tr>
    </table>
  </body>
</html>
```

Fluxo esperado: clique → `/auth/callback?token_hash=...&type=invite` → tela
"Link validado" → botao "Definir minha senha" → `/redefinir-senha` →
`updateUser({ password })`.

### 2.2 Reset password — assunto: `Redefinir senha do ANPEREZ Condominios`

```html
<!doctype html>
<html lang="pt-BR">
  <head>
    <meta charset="utf-8" />
    <title>Redefinir senha do ANPEREZ Condominios</title>
  </head>
  <body style="margin:0;padding:24px;background:#f4f6fb;font-family:Arial,Helvetica,sans-serif;color:#12203a;">
    <table role="presentation" cellpadding="0" cellspacing="0" width="100%" style="max-width:600px;margin:0 auto;background:#ffffff;border-radius:8px;">
      <tr>
        <td style="padding:24px;">
          <p style="margin:0 0 8px;font-weight:bold;color:#001030;">ANPEREZ Condominios</p>
          <h1 style="font-size:20px;margin:0 0 16px;">Redefinir senha</h1>
          <p style="margin:0 0 16px;line-height:1.5;">
            Recebemos um pedido para redefinir a senha da conta <strong>{{ .Email }}</strong>.
          </p>
          <p style="margin:0 0 16px;">
            <a href="{{ .SiteURL }}redefinir-senha?token_hash={{ .TokenHash }}&amp;type=recovery"
               style="background:#001030;color:#ffffff;padding:12px 20px;text-decoration:none;border-radius:6px;display:inline-block;">
              Redefinir minha senha
            </a>
          </p>
          <p style="margin:0;color:#5a667a;font-size:13px;line-height:1.5;">
            Este link expira em breve e so pode ser usado uma vez. Nao o encaminhe.
            Se nao foi voce que pediu, ignore este e-mail — sua senha nao sera alterada.
          </p>
        </td>
      </tr>
    </table>
  </body>
</html>
```

Fluxo esperado: clique → `/redefinir-senha?token_hash=...&type=recovery` → a
propria tela valida, cria a sessao e mostra o formulario → `updateUser({
 password })` → "Senha definida".

### 2.3 Conferencias dos modelos

- `{{ .TokenHash }}` em ambos. Nenhum `{{ .ConfirmationURL }}`, nenhum
  `{{ .Token }}` (OTP de 6 digitos nao tem tela de entrada neste app).
- `type=invite` no convite e `type=recovery` na recuperacao — os dois valores
  estao em `TIPOS_OTP` e em `DESTINO_PADRAO_POR_TIPO`.
- Rotas diferentes, conforme 1.2. Ambas começam com `{{ .SiteURL }}`, que ja
  termina em `/anperez_condominios/` — **nao** escrever uma barra extra depois
  da variavel.
- `&amp;` no href é intencional e vira `&` no navegador.
- Outro dispositivo: o link é apenas HTML; quem consome o token é o
  `verifyOtp` executado no aparelho que abriu a pagina. Nao depende do
  `code_verifier`.
- Scanners: um scanner faz GET e recebe o HTML; ele nao executa o JavaScript
  que chama `verifyOtp`. Mesmo que visite a pagina, o token continua valido
  ate o app fazer o POST. **Desabilitar "email tracking" no provedor de e-mail**,
  pois isso reescreve os links e quebra o fluxo (documentacao oficial).
- Se o administrador decidir manter os templates padrao, o app ainda aceita o
  retorno, mas apenas no mesmo navegador e com risco de o token ser consumido
  antes da pessoa. Nao é a configuracao recomendada.

---

## ETAPA 3 — Redirect URLs

### 3.1 Correspondencia com o codigo

| URL | Onde é gerada no codigo | Conferencia |
|---|---|---|
| `https://andreperez27.github.io/anperez_condominios/auth/callback` | `urlCallback()` em `authUrls.js` (`origin + BASENAME + /auth/callback`); é o destino do template de Invite | **corresponde** |
| `https://andreperez27.github.io/anperez_condominios/redefinir-senha` | `urlRedefinirSenha()`; `redirectTo` de `resetPasswordForEmail` em `Login.jsx`; destino do template de Reset | **corresponde** |

Site URL (ja configurada, nao alterar):
`https://andreperez27.github.io/anperez_condominios/` — com a barra final. E é
o valor de `{{ .SiteURL }}` nos templates acima.

### 3.2 Lista definitiva — Authentication → URL Configuration → Redirect URLs

```text
https://andreperez27.github.io/anperez_condominios/auth/callback
https://andreperez27.github.io/anperez_condominios/redefinir-senha
```

Regras para o cadastro:

- exatamente essas duas linhas, **sem** wildcard (`/*`), **sem** `localhost`,
  **sem** barra final, **sem** query ou fragmento, **sem** a raiz do repo;
- nao cadastrar `https://andreperez27.github.io/` isoladamente — a Site URL
  ja cobre a raiz e o app nao processa token nela;
- os links dos templates de 2.1/2.2 sao montados diretamente no HTML e nao
  passam pelo validador de redirect do Supabase; as URLs acima ainda sao
  necessarias porque o `resetPasswordForEmail` envia `redirectTo` e porque os
  fluxos PKCE/implicito dependem da allow-list;
- se aparecer qualquer URL antiga de `127.0.0.1`/`localhost` na lista, nao
  remover em silencio: registrar antes e decidir com o administrador. Nada
  foi alterado nesta fase.

---

## ETAPA 4 — Configuracoes de seguranca em tres categorias

### A. Necessarias para os testes atuais

| Item | Acao | Consequencia / observacao |
|---|---|---|
| Site URL | conferir que é `https://andreperez27.github.io/anperez_condominios/` | ja confirmada na 15.14A; nao alterar |
| Redirect URLs | cadastrar as **duas** exatas da secao 3.2 | sem elas, o `redirectTo` da recuperacao é recusado |
| Templates Invite/Reset | aplicar os modelos da secao 2 | sem `token_hash`, o teste em outro dispositivo e com scanner falha |
| Cadastro publico | manter `disable_signup=true` | ja confirmado no remoto; nao alterar |
| Confirmacao de e-mail | manter `mailer_autoconfirm=false` | ja confirmado; nao alterar |
| Provedor e-mail | manter habilitado | unico provider em uso |
| Conta de teste | usar **somente** conta autorizada; administrador deve vincula-la em `membros` antes do item 10 do roteiro | sem vinculo, o app mostra `/sem-vinculo` — comportamento esperado, nao falha de auth |
| Senha de teste | usar senha com **>= 12** caracteres, maiuscula, minuscula, numero e simbolo | atende tanto a politica atual (nao verificada) quanto a futura; evita bloquear o teste sem mudar o painel |
| Entrega de e-mail | conferir caixa de entrada e spam da conta de teste | mailer padrao pode atrasar; nao trocar SMTP durante o teste |
| Rate limits | **apenas conferir** os valores atuais; nao alterar e nao repetir many tentativas seguidas | limites muito baixos podem fazer o testeparecer falha de senha/token |

**Nao alterar antes dos testes:** `secure_password_change`, MFA obrigatorio,
politica de senha mais rígida, SMTP novo ou limites mais apertados. Qualquer uma
dessas mudanças pode impedir o fluxo e tornar o resultado inconclusivo.

### B. Recomendadas antes da utilizacao real

| Item | Recomendacao | Consequencia se ativado |
|---|---|---|
| Senha minima / complexidade | minimo **12**; requisitos `lower_upper_letters_digits_symbols` (ou, no minimo, `letters_digits` com 10+) | usuarios com senhas fracas precisarao trocar na primeira redefinicao; o app valida so o tamanho, o servidor valida a complexidade |
| `secure_password_change` | **true** | exige sessao recente/reautenticacao para trocar senha. O front **nao tem tela de reautenticacao** — avaliar antes de ativar ou implementar essa tela |
| SMTP | provedor proprio com remetente do dominio; desabilitar email tracking | melhora entregabilidade; tracking reescreve links e quebra os templates |
| Notificacoes de seguranca | habilitar "Password changed" e "Email address changed" | avisa o usuario sobre alteracoes na conta |
| Rate limits | revisar sign-in, verificacoes e envio de e-mails | valores muito altos facilitam forca bruta; muito baixos geram suporte |
| Sessao | JWT ~1 h, rotacao de refresh ativa, expiracao de OTP compativel com o tempo de leitura do e-mail | OTP muito curto faz o link expirar antes do clique |
| `config.toml` local | alinhar ao remoto em **perfil separado** (`enable_signup=false`, `enable_confirmations=true`, senha 12) | nunca rodar `config push` sobre o remoto sem revisao; o arquivo atual diverge |

### C. Melhorias que podem ficar para depois

| Item | Por que ficar para depois |
|---|---|
| MFA / TOTP | o front nao tem tela de inscricao nem de challenge. Ativar MFA obrigatorio no painel **bloquearia o login** de todos os usuarios, inclusive auditors/sindicos. Implementar a UI e a politica por papel antes de exigir |
| Exigir MFA para auditor e sindico | depende do item anterior; a separacao por papel ja existe no banco, mas o segundo fator ainda nao tem interface |
| Templates de Confirm signup / Magic link / Change email com `token_hash` | cadastro publico esta fechado; nao é necessario para os testes atuais |
| Testes end-to-end automatizados (Playwright) com caixa de teste | os testes atuais usam mocks do SDK; cobrem logica, nao entrega real |
| Monitoramento de entregabilidade e alerta de falha de e-mail | util em producao, nao bloqueia o piloto |
| Revisao de `next`/deep links apos o login | o callback ja valida `next`; nao ha demanda atual |

---

## ETAPA 5 — Roteiro de testes manuais

**Pre-requisitos:** configuracoes A aplicadas; conta de teste autorizada e
vinculada em `membros`; navegador limpo (ou aba anonima) e um segundo
dispositivo disponivel; sem uso de dado real do condominio. **Nao registrar
tokens/links com `token_hash` em arquivo, chat ou ticket** — anotar apenas
data/hora, conta de teste, resultado e mensagem curta.

### 1. Convite de usuario

1. No painel: **Authentication → Users → Invite user**, informar o e-mail da
   conta de teste autorizada. Nao usar conta real.
2. Conferir na lista de usuarios que o convite foi criado e que o e-mail foi
   enviado.
3. Registrar a hora do envio.

**Esperado:** usuario criado com status de convite; e-mail recebido em ate
alguns minutos (verificar spam).

**Se falhar:** conferir SMTP/mailer e templates antes de repetir; nao disparar
varios convites seguidos por causa de rate limit.

### 2. Aceitacao do convite

1. Abrir o e-mail em **outro dispositivo** (ou aba anonima) — é o teste que
   prova que nao depende de `code_verifier`.
2. Antes de clicar, conferir que o href começa com
   `https://andreperez27.github.io/anperez_condominios/auth/callback?token_hash=` e
   contem `type=invite` (o `&amp;` aparece como `&` na barra).
3. Clicar.

**Esperado:** tela "Validando o link" → "Link validado" e botao "Definir minha
senha"; a barra de enderecos fica sem `token_hash`/`type`.

**Se falhar:** se aparecer "Nao foi possivel validar", conferir se o link foi
aberto em outro aparelho (bom) e se o template usa `type=invite`; link ja
usado/expirado deve ser descartado e um novo convite solicitado.

### 3. Definicao da senha

1. Clicar em "Definir minha senha".
2. Preencher senha com >= 12 caracteres (maiuscula, minuscula, numero,
   simbolo) e confirmacao identica.
3. Clicar em "Salvar senha".

**Esperado:** tela "Senha definida" e link "Ir para o painel". Senha curta ou
diferente é recusada antes de chamar o servidor.

**Se falhar:** mensagem generica "Nao foi possivel alterar a senha..." indica
que o servidor rejeitou a complexidade — usar senha mais forte; nao alterar a
politica só para o teste.

### 4. Primeiro login

1. Clicar em "Ir para o painel" (ou abrir `/login`).
2. Informar e-mail e a senha recem-definida; clicar em "Entrar".
3. Recarregar a pagina e conferir que a sessao persistiu.

**Esperado:** painel carrega se a conta de teste tiver vinculo em `membros`;
sem vinculo, `/sem-vinculo` — esperado. Recarregamento mantem a sessao
(`persistSession`/`autoRefreshToken`).

**Se falhar:** "E-mail ou senha invalidos" é generica por design; conferir
senha e status do usuario no painel antes de supor bug.

### 5. Solicitacao de recuperacao

1. Sair (`logout`) e abrir `/login`.
2. Clicar em "Esqueci minha senha", informar o e-mail de teste e clicar em
   "Enviar instrucoes".
3. Repetir com e-mail inexistente autorizado para teste e comparar as telas.

**Esperado:** a mesma mensagem "Se este e-mail estiver cadastrado..." nos dois
casos — a interface nao revela se a conta existe.

**Se falhar:** mensagem diferente entre os casos é vazamento de enumeracao e
deve ser corrigida antes da liberacao.

### 6. Recebimento do e-mail

1. Conferir o e-mail de recuperacao na conta de teste (e no spam).
2. Conferir que o href começa com
   `https://andreperez27.github.io/anperez_condominios/redefinir-senha?token_hash=`
   e contem `type=recovery` — **rota diferente do convite**.
3. Abrir em outro dispositivo ou aba anonima.

**Esperado:** e-mail entregue; link aponta para `/redefinir-senha`, nao para
`/auth/callback`; abrir em outro aparelho nao gera erro de code.

**Se falhar:** se o link veio com `?code=` ou `#access_token=`, o template nao
foi aplicado; se o link foi reescrito pelo provedor, desabilitar email
tracking.

### 7. Redefinicao da senha

1. Na tela "Definir senha", informar nova senha forte e confirmacao.
2. Clicar em "Salvar senha".

**Esperado:** "Senha definida" e sessao ativa. Nao aparece "Link invalido ou
expirado".

**Se falhar:** "Link invalido ou expirado" significa que o `verifyOtp` nao
criou sessao (token consumido, expirado ou `type` errado) — gerar novo link.

### 8. Login com a nova senha

1. Sair e entrar com a **nova** senha.
2. Tentar entrar com a **antiga** senha.

**Esperado:** nova senha funciona; antiga falha com mensagem generica.

**Se falhar:** conferir se a senha antiga ainda funciona — isso indicaria que o
`updateUser` nao foi persistido.

### 9. Reutilizacao de link expirado / ja usado

1. Clicar novamente no link do item 6 (ja consumido).
2. Gerar um novo link e, em seguida, tentar o link antigo.
3. Opcional: alterar um caractere do `token_hash` em um link novo (sem
   compartilhar/colar em lugar nenhum) e abrir.

**Esperado:** mensagens fixed: "Este link ja foi usado", "Este link expirou" ou
"Este link e invalido" — sempre genericas, sem texto cru do servidor e sem
expor se a conta existe.

**Se falhar:** link antigo ainda aceito é falha de seguranca; interromper os
testes e reportar.

### 10. Acesso a rotas protegidas

1. **Sem sessao:** abrir `/` e `/controle/conciliacao` — devem ir para
   `/login`.
2. **Com sessao e sem vinculo:** abrir `/` — deve ir para `/sem-vinculo`.
3. **Com sessao e com vinculo:** abrir `/`, `/controle/conciliacao` e
   `/controle/pendencias` — devem carregar sem erro.
4. Clicar em "Sair" e repetir o item 1.

**Esperado:** nenhuma rota privada aparece sem sessao; apos logout, recarregar
pagina nao mantem acesso; separacao por condominio preservada (a conta de
teste ve somente o condominio ao qual está vinculada).

**Se falhar:** nao contornar com alteracao de RLS ou grant; registrar e parar.

### Encerramento do roteiro

Ao final, registrar em local **fora do Git**: data, conta de teste, resultados
dos 10 itens, mensagens de erro vistas e horarios. Nao anexar os links de
e-mail. Havendo qualquer falha de seguranca (itens 5, 9 ou 10), interromper e
reportar antes de continuar.

---

## Entrega e estado

- Arquivos criados nesta fase: `docs/RELATORIO_FASE15_14D_CONFIGURACAO_AUTH.md` e a entrada no `docs/DIARIO_DE_BORDO.md`.
- Nenhum arquivo de codigo, teste, migration, `.env`, workflow ou configuracao foi modificado.
- Nenhuma chamada ao Supabase, SQL, secret, commit, push ou deploy foi executada.
- HEAD permanece `50e31fc`; alteracoes da 15.14C continuam locais e nao commitadas.
- Templates e URLs acima sao **instrucoes**: nao foram aplicados ao projeto remoto.

**Aguardando autorizacao expressa para qualquer alteracao posterior.**
