# Relatorio da FASE 15.32 - Preparacao da Opcao 1 (sem Docker) e aplicacao do logo

**Data:** 21/11/2026
**Classificacao:** **APROVADA COM RESSALVAS**
**Objetivo:** eliminar a dependencia de Docker no desenvolvimento local (Opcao 1: apontar o front para o Supabase remoto) e aplicar o logo do aplicativo.

Executado apenas na **worktree sanitizada** (linha de trabalho da FASE 15.14C). Nao foi alterado o repositorio `G:\Anperez_Condominios`, nem houve commit, push, publicacao ou alteracao no Supabase. Nenhum valor de chave/token foi exibido.

---

## 1. Opcao 1 — desenvolvimento sem Docker

### 1.1 O que foi feito

Criado `front/.env.local` na worktree com:

```text
VITE_SUPABASE_URL=https://aejuoiwxzzsxmhhizwau.supabase.co
VITE_SUPABASE_ANON_KEY=sb_publishable_...   (valor completo no arquivo, nao exibido)
```

A chave `sb_publishable_` foi obtida da **API oficial do Supabase** (`GET /v1/projects/{ref}/api-keys`, campo `api_key` da entrada `default` com prefixo `sb_publishable_`), usando a credencial ja existente da CLI. A URL e a chave corretas foram confirmadas pelo campo `type`/`prefix` da API. O valor nao foi graveado em nenhum relatorio.

### 1.2 Por que a chave local nao serviria

A anon key do Supabase local tem `iss: supabase-demo` e é assinada com o `JWT_SECRET` local — o projeto remoto a rejeitaria. Por isso foi buscada a chave publica **do projeto remoto**, que e compativel com a URL configurada.

### 1.3 Como usar

```powershell
cd C:\Users\andre\AppData\Local\Temp\opencode\higienizacao\fase13_1_sanitizacao\front
npm run dev
```

O app abre em `http://127.0.0.1:3000` e fala **diretamente com o Supabase de producao**. Nao e preciso iniciar Docker, rodar `supabase start` ou subir o Studio local.

### 1.4 Validacao da conexao

| Endpoint | Resultado |
|---|---|
| `GET /auth/v1/health` (com URL+chave do `.env.local`) | **HTTP 200** — `GoTrue v2.198.0` |
| `GET /rest/v1/v_meus_condominios` sem token de sessao | **HTTP 401** — **esperado e correto**: a view so e legivel por `authenticated` com sessao valida |

O 401 confirma que a chave e publica e que a protecao e feita por RLS/GRANT, nao pela chave. Apos fazer login no app, o token de sessao e enviado automaticamente e a view responde.

---

## 2. Aplicacao do logo

O arquivo `G:\Anperez_Condominios\front\dist\logo.png` (1.678.452 bytes, 1254x1254, SHA-256 `A50894A8...B8A81`) ja existia na worktree em `front/public/logo.png` — **hash identico**. Ele era publicado no `dist/`, mas **nao era referenciado** em nenhum lugar: o manifest so declarava o `favicon.svg`.

### 2.1 Arquivos alterados

| Arquivo | Alteracao |
|---|---|
| `front/src/pages/Login.jsx` | marca textual substituida por `<img className="login__marca-logo" src={`${import.meta.env.BASE_URL}logo.png`} alt="ANPEREZ Condominios" />` |
| `front/src/pages/CallbackAuth.jsx` | mesma substituicao |
| `front/src/pages/RedefinirSenha.jsx` | mesma substituicao |
| `front/src/styles/componentes.css` | `.login__marca` centralizada; nova regra `.login__marca-logo { width: 96px; height: auto; object-fit: contain; }`; regras antigas `.login__marca-nome`/`-sub` removidas |
| `front/public/manifest.webmanifest` | novo icone PNG `logo.png`, `512x512`, `purpose: any maskable`, mantido o favicon SVG como fallback |

O uso de `import.meta.env.BASE_URL` garante que o caminho funcione tanto em develop (`/logo.png`) quanto no Pages (`/anperez_condominios/logo.png`).

### 2.2 Evidencia no artefato

- `dist/logo.png` — 1.678.452 bytes.
- bundle JS contem 1 referencia a `logo.png`.
- `dist/manifest.webmanifest` declara `"src": "./logo.png", "sizes": "512x512"`.

---

## 3. Testes

| Comando | Resultado |
|---|---|
| `npm test` | **20 arquivos, 202 testes aprovados** |
| `npm run check:ambiente` | OK |
| `npm run check:segredos` | OK |
| `npm run build` | OK — `404.html` gerado |
| `npm run check:producao` | OK **com variaveis de processo sinteticas** — o script le `process.env`, nao o `.env.local`; o Vite, sim, carrega o arquivo |
| HTTP `/auth/v1/health` | 200 |
| HTTP `/rest/v1/v_meus_condominios` sem sessao | 401 (esperado) |

Nenhuma falha nova.

---

## 4. Ressalvas

1. **O `.env.local` foi escrito apenas na worktree sanitizada.** O repositorio `G:\Anperez_Condominios` continua com o `.env.local` apontando para o Supabase local (`127.0.0.1:54321`). Para usar a Opcao 1 la, e preciso copiar o arquivo (com backup do anterior) — **nao foi feito nesta fase**.
2. **Desenvolvimento aponta para producao:** qualquer alteracao de dados feita no `localhost:3000` afeta o banco real do condominio. Para testes destrutivos, usar um projeto Supabase separado (Opcao 2).
3. `check:producao` exige variaveis exportadas no shell; isso e comportamento conhecido, nao falha do `.env.local`.
4. O logo tem 1,6 MB — ocupa a maior parte do artefato publicado, mas e dado de imagem legitimo e foi mantido conforme solicitado.
5. Falta aplicar a configuracao pendente no remoto (rubricas, aliases, contas de origem, unidades, retencao e documentos esperados) para o painel mostrar a estrutura completa — discutido anteriormente, **nao executado**.

---

## 5. Conclusao

**APROVADA COM RESSALVAS.**

A Opcao 1 esta pronta na worktree: `npm run dev` funciona sem Docker, apontando para o Supabase remoto, com a chave publica correta obtida da API oficial e validada por HTTP 200 no health check. O logo foi aplicado em todas as telas de autenticacao e no manifest PWA, com evidencia no bundle e no `dist/`. Os 202 testes e o build passaram.

Ressalvas: o `.env.local` ainda precisa ser replicado para `G:\Anperez_Condominios` se esse for o ambiente que voce usa; e desenvolvimento passa a compartilhar o banco de producao.

**Aguardando autorizacao para replicar no G: (com backup) e para aplicar a configuracao pendente no remoto. Nada disso foi executado.**
