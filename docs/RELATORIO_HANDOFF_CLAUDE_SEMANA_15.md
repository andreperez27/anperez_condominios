# Handoff para o Claude — ANPEREZ Condomínios (semana da Fase 15)

**Data:** 21/11/2026
**Destinatario:** Claude (proxima sessao de trabalho)
**Finalidade:** transferir o estado completo dos avancos da aplicacao, dos repositorios, da ligacao entre eles e das tarefas pendentes.

Este documento e um resumo executivo. Os detalhes estao nos 39 relatorios de fase em `docs/` e no `docs/DIARIO_DE_BORDO.md` (38 entradas da Fase 15, ~402 KB).

---

## 1. O que e o produto

ANPEREZ Condomínios e uma **PWA** (React + Vite) de gestao financeira condominial, com backend **Supabase** (Postgres 17 + Auth + RLS + Storage), publicada no **GitHub Pages**. O codigo fonte e privado; o repositorio publico contem **somente o artefato compilado**.

Caracteristicas arquiteturais essenciais:

- **Multi-condominio real**, comprovado por `membros_unico_por_papel UNIQUE (condominio_id, perfil_id, papel)`: o mesmo usuario pode ter vinculos em varios condominios, com papeis different.
- **RLS FORCE + revoke triplo** em todas as tabelas de negocio. Todo usuario autenticado e `authenticated`; o papel de negocio vem de `membros` e e avaliado **por condominio**, dentro de views e funcoes.
- **Papel administrativo efetivo = `auditor`**. `admin_plataforma` existe no enum mas nao participa de nenhuma policy — nao usar.
- **Auth sem cadastro publico**: convite administrativo, confirmacao obrigatoria, `token_hash` + `verifyOtp` (funciona em outro dispositivo e resiste a scanners), PKCE para `code`, `setSession` para token implicito.
- **Base de publicacao:** `/anperez_condominios/` (Vite `base` e React Router `basename` identicos, minusculos).

---

## 2. Repositorios criados e como se ligam

| Repositorio | Visibilidade | Funcao | HEAD |
|---|---|---|---|
| `andreperez27/Anperez_condominios` | publico (antigo) | repositorio original, preservado/arquivado — **nao e mais o destino de deploy** | `dbb4343…` (clone local `G:\Anperez_Condominios`) |
| `andreperez27/anperez_condominios` | **publico** | **destino do site**: recebe somente `front/dist/` via workflow. `has_pages=true`, Pages em `legacy` / `main` / `/`, `status=built`. | `c951beb…` — `Publicar build 0b619ffd…` |
| `andreperez27/anperez_condominios_dev` | **privado** | **codigo-fonte**, historico sanitizado, documentacao e workflow. | `0b619ff…` — `feat(auth): synchronize phase 15.14C authentication flow` |

### Ligacao entre eles

```text
[DEV privado]  --git push-->  [workflow publicar.yml]  --push de dist/-->  [PUBLICO]  --> GitHub Pages
   |                                  |
   | secrets: VITE_SUPABASE_URL (Variable), VITE_SUPABASE_ANON_KEY + PAGES_DEPLOY_TOKEN (Secrets)
   +----------------------------> Supabase (projeto aejuoiwxzzsxmhhizwau)
```

- O workflow `.github/workflows/publicar.yml` (ativo, blob `0db977be…`) roda em `push` em `main` e `workflow_dispatch`: `npm ci` → `check:ambiente` → `check:segredos` → `check:producao` → `npm run build` → valida `dist/` → checkout do publico com `PAGES_DEPLOY_TOKEN` → **remove tudo exceto `.git`** e copia `front/dist/.` → commit e push em `main`.
- O run `44819355967` terminou com **sucesso no attempt 3** (os dois anteriores falharam: variaveis vazias e repo publico vazio). O build publicado e o commit `c951beb…`, com 17 arquivos.
- O GitHub Pages foi trocado manualmente de `workflow` para `legacy` e o build manual foi solicitado via `POST /pages/builds` — resolveu o 404 persistente.
- **Nomes de credenciais conferidos, valores nunca lidos/exibidos.**

### Ambiente local de trabalho

- **Linha de trabalho oficial:** `C:\Users\andre\AppData\Local\Temp\opencode\higienizacao\fase13_1_sanitizacao` (worktree sanitizada, HEAD `0b619ff…`). Ela tem **22 alteracoes locais nao commitadas** (6 codigo/CSS/manifest + 16 relatorios das fases 15.18–15.33 + diario).
- **Ambiente que o usuario usa:** `G:\Anperez_Condominios` (clone do repositorio publico, HEAD `dbb4343…`), agora com `.env.local` apontando para o **Supabase remoto** (Opcao 1, sem Docker) e `iniciar-local.bat` modificado para abrir o navegador automaticamente. Backups `.bak-20261121` preservados.
- O Docker local continua com dados sinteticos intactos (14 lancamentos, 31 rubricas, etc.) — serve como referencia, nao e mais usado pelo dia a dia.

---

## 3. Estado atual do Supabase (projeto `aejuoiwxzzsxmhhizwau`)

| Item | Estado |
|---|---|
| Site URL | `https://andreperez27.github.io/anperez_condominios/` |
| Redirect URLs | `/auth/callback` e `/redefinir-senha` cadastradas |
| Templates Invite/Reset | configurados com `{{ .TokenHash }}` (`type=invite` / `type=recovery`) |
| SMTP | Gmail configurado |
| Cadastro publico / confirmacao | desabilitado / obrigatoria |
| Auth do primeiro usuario | `077c743e-c2a5-4e4f-8de9-bfcc95753f91`, e-mail confirmado, habilitado |
| Perfil + vinculo | criados: `perfis` 1 linha; `membros` **1 vinculo**, `papel=auditor`, `ativo=true`, finalidade preenchida, `condominio_id=11111111-…` |
| Condominio | **Residencial Quinta da Niágara**, ID real `11111111-1111-1111-1111-111111111111`, ativo, unico |
| Configuracao aplicada nesta semana | rubricas 31, aliases 55, contas de origem 19, unidades 72, retencao 1, documentos esperados 4; ja existiam fundos 7, competencias 16, visibilidade 4 |
| **Lancamentos** | **0 — painel sem saldos/graficos** |

---

## 4. Como esta o application flow (validado)

1. Usuario entra em `/login` → `signInWithPassword` → sessao persistida.
2. `SessaoContexto` le `v_meus_condominios` e escolhe o condominio ativo (sem seletor quando ha um so).
3. `App.jsx` exige sessao e condominio; sem vinculo redireciona para `/sem-vinculo`.
4. Links de e-mail: `/auth/callback?token_hash=…&type=invite` → `verifyOtp` → `/redefinir-senha` → `updateUser({password})`.
5. Recuperacao: `/login` → "Esqueci minha senha" → `resetPasswordForEmail` com `redirectTo` para `/redefinir-senha`.
6. Parametros de credencial sao lidos de query **e fragmento**, limpos com `history.replaceState`, e `next` e validado contra open redirect.
7. Fallback `404.html` e copia do `index.html`: rotas profundas retornam **HTTP 404**, mas servem o SPA (hash identico), e o Router resolve a rota.
8. O painel abriu apos o bootstrap — confirmando login, sessao e vinculo funcionando.

---

## 5. Resultados de validacao

| Verificacao | Resultado |
|---|---|
| `npm test` (front) | **202/202** aprovados, 0 falhas |
| `npm run build` | OK — `404.html` gerado, logo e assets no bundle |
| `check:ambiente` / `check:segredos` | OK |
| `check:producao` | OK com variaveis de processo (o script nao le `.env.local`; o Vite sim) |
| pgTAP isolamento (`03`) | 7/7 |
| pgTAP `v_meus_condominios` (`17`) | ok |
| Bateria pgTAP completa local | FAIL por fixtures/estado local divergentes — nao regressoes desta fase |
| HTTP raiz do site | **200** |
| HTTP `/redefinir-senha` e `/auth/callback` | **404** com conteudo SPA (esperado) |
| Erro de lint preexistente | `vi is not defined` em `tests/api.test.js` + aviso de fast-refresh |

---

## 6. Tarefas pendentes (priorizadas)

### P1 — Dados financeiros no painel (bloqueante para uso real)
- **Nenhum lancamento foi importado** no remoto. Saldos e graficos ficam vazios ("—").
- O **importador Python ainda nao foi implementado** (conforme `AGENTS.md` — Fase 2 nao iniciada).
- Precisa: parser local de extratos/balancetes → staging → aprovacao → `lancamentos`, com `chave_natural = sha256(tupla + '#' + numero_ocorrencia)`.
- **Nao usar dado real do condominio em docs versionados.**

### P1 — Testes funcionais de Auth (matriz da FASE 15.25)
- Conta de producao ja existe e o primeiro login funcionou. Faltam executar: logout, recuperacao com conta controlada, abrir e-mail no Gmail, definir nova senha, novo login, convite (item G).
- **Nao compartilhar senhas, tokens ou links privados.**

### P2 — Sincronizar as 22 alteracoes locais da worktree para o Dev
- Inclui as melhorias de logo (Login/Callback/Redefinir/CSS/manifest) e os relatorios 15.18–15.33.
- Fazer `git add` por arquivo, revisar `git diff --cached`, commit + push em `main` do Dev — **somente com autorizacao**.
- Isso fara o workflow gerar um novo build com o logo visivel no site.

### P2 — Configuracoes manuais pendentes do Supabase
- Senha minima 12 + complexidade, `secure_password_change=true`, MFA para auditor/sindico, rate limits, sessao/JWT, rotacao do `PAGES_DEPLOY_TOKEN`, notificacoes de seguranca, email tracking desligado.
- Ver relatorio `RELATORIO_FASE15_14D_CONFIGURACAO_AUTH.md`.

### P3 — Usuario master multi-condominio (adiado por decisao)
- Arquitetura ja suporta multiplos vinculos, papeis por condominio, seletor e revogacao por vinculo (`ativo=false`).
- Faltam: politica efetiva de plataforma (nao usar `admin_plataforma` como atalho), persistencia da selecao entre sessoes, tela administrativa de vinculos.

### P3 — Higiene
- Corrigir erro de lint preexistente (`vi` em `tests/api.test.js`) e avaliar gates de `npm test`/`lint` no workflow.
- Atualizar comentario desatualizado do workflow sobre PD-05.
- Nao commitar os backups `.bak-20261121` do `G:`.

---

## 7. Riscos conhecidos

| Risco | Mitigacao |
|---|---|
| Desenvolvimento aponta para o banco de producao (Opcao 1) | nao fazer testes destrutivos localmente; se precisar, criar projeto Supabase separado (Opcao 2) |
| Rotas profundas retornam HTTP 404 (SPA servido) | cliente de e-mail pode avisar; comportamento aceito |
| Chave administrativa ja esteve configurada como anon (corrigida) | rotacionar se ainda nao foi |
| Repo publico recebe somente `dist/` | nunca versionar dado do condominio; `.gitignore` bloqueia formatos |
| 22 alteracoes locais nao sincronizadas | risco de perda se a worktree temporaria for limpa — **sincronizar cedo** |

---

## 8. Comandos uteis

```powershell
# Worktree oficial (codigo + relatorios)
cd C:\Users\andre\AppData\Local\Temp\opencode\higienizacao\fase13_1_sanitizacao
git status --porcelain
npm test --prefix front

# Ambiente do usuario (sem Docker, abre navegador sozinho)
G:\Anperez_Condominios\iniciar-local.bat

# Verificacoes remotas somente leitura
gh api repos/andreperez27/anperez_condominios/pages
gh api repos/andreperez27/anperez_condominios_dev/actions/runs/44819355967
curl.exe -s -o NUL -w "%{http_code}" https://andreperez27.github.io/anperez_condominios/
```

---

## 9. Arquivos de referencia

- `docs/DIARIO_DE_BORDO.md` — historia completa e fonte da verdade sobre decisoes.
- `docs/RELATORIO_FASE15_14C_IMPLEMENTACAO_AUTH.md` — codigo de autenticacao.
- `docs/RELATORIO_FASE15_18_SINCRONIZACAO.md` — commit/push dos 51 arquivos.
- `docs/RELATORIO_FASE15_24_ACIONAMENTO_PAGES.md` — build manual e Pages.
- `docs/RELATORIO_FASE15_28_AUDITORIA_MULTI_CONDOMINIO.md` — arquitetura e RLS.
- `docs/RELATORIO_FASE15_30_VALIDACAO_PRIMEIRO_USUARIO.md` e `15_31` — bootstrap do administrador.
- `docs/RELATORIO_FASE15_32_ENV_REMOTO_E_LOGO.md` e `15_33` — Opcao 1, logo e bat.
- `docs/RELATORIO_FASE15_14D_CONFIGURACAO_AUTH.md` — configuracoes manuais pendentes.
- `docs/RELATORIO_FASE15_25_PREPARACAO_TESTES_AUTH.md` — matriz A–G de testes manuais.

---

## 10. Estado final

- Site: **no ar**, raiz HTTP 200, build `built`, commit publicado `c951beb…`.
- Auth: **funcionando** — primeiro administrador entrou no painel.
- Codigo: **sincronizado** no Dev ate a Fase 15.17; fases 15.18–15.33 locais e nao commitadas.
- Dados: **estrutura pronta**, **lancamentos pendentes**.
- Proximo passo natural: sincronizar as alteracoes locais (logo + relatorios) e implementar/executar a importacao dos lancamentos — sempre com autorizacao expressa.
