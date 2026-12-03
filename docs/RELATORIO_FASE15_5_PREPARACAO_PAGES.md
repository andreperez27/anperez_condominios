# FASE 15.5 — Preparação controlada da publicação

**Data:** 19/11/2026
**Classificação:** **APROVADA COM RESSALVAS**
**Escopo:** auditoria local, builds e testes. **Nada foi publicado.**

---

## 1. Síntese

A preparação foi validada: o build é reproduzível, o base/basename estão
alinhados em minúsculas, o workflow publica exclusivamente o `dist/`, e o
artefato não contém dado real do condomínio, SQL, documentação interna,
credenciais nem histórico Git.

As ressalvas são pendências **fora do escopo desta fase** — configurar secrets no
repositório de desenvolvimento (ainda inexistente), ajustar o Supabase, criar o
token de publicação, decidir sobre o `logo.png` e corrigir falhas preexistentes
de teste/lint. Nenhuma delas impede a preparação, mas todas devem ser resolvidas
antes da primeira publicação.

---

## 2. Auditoria A — Build

| Item | Resultado |
|---|---|
| Comando | `npm run build` → `npm run check:ambiente && vite build` |
| Diretório de saída | `front/dist` (`build.outDir: 'dist'`) |
| Node homologado | `v24.16.0` (workflow pede Node 24; `engines >= 20`) |
| `base` do Vite | `/anperez_condominios/` em produção (`NODE_ENV === 'production'`); `/` no local |
| `BASENAME` do Router | `/anperez_condominios` em produção, derivado do mesmo `REPO` |
| Correspondência base/basename | **OK** — ambos usam `REPO = 'anperez_condominios'` |
| Caixa do caminho | **OK** — minúsculas; o workflow rejeita explicitamente `/Anperez_condominios/` |
| `.nojekyll` | presente na raiz do `dist/` (0 bytes) |
| Fallback `404.html` | copia exata do `index.html` (plugin `closeBundle`, `gerar404()`) |
| Integridade | 17 arquivos, 2.269.244 bytes; `index.html` e `404.html` com SHA-256 `ED4143D36B7739C3374D0D644B7EB53B023424B6D32A5AB34E2C6FFBF4BD690F` |
| Reproduzibilidade | **OK** — rebuild completo: 0 divergências de hash nos 17 arquivos |
| Sourcemap | desativado (`sourcemap: false`) |

`index.html` gerado referencia apenas caminhos absolutos sob
`/anperez_condominios/`: `favicon.svg`, `manifest.webmanifest`,
`assets/*.js`, `assets/*.css` e `<div id="root">`. O `manifest.webmanifest`
usa `start_url: "./"` e `scope: "./"` — correto para subdiretorio.

### 2.1 Observação de documentação

`front/scripts/gerar-404.mjs` contém comentários antigos com a grafia
`/Anperez_condominios` (maiúscula) nos exemplos de deep link. É **somente
comentário**: o código funcional gera a cópia do `index.html`, que está em
minúsculas, e o workflow barra a forma maiúscula. Não foi alterado — fora do
escopo desta fase. Registrado como ressalva documental (R-06).

---

## 3. Auditoria B — Workflow `.github/workflows/publicar.yml`

| Item | Constatação |
|---|---|
| Gatilho | `push` em `main` **e** `workflow_dispatch` no repositório onde o workflow vive (o futuro `anperez_condominios_dev`) |
| Destino | `repository: andreperez27/anperez_condominios`, branch `main` |
| Permissões | `permissions: contents: read` — menor privilégio; `GITHUB_TOKEN` **não** escreve em outro repositório |
| Autenticação | `token: ${{ secrets.PAGES_DEPLOY_TOKEN }}` no checkout do repositório público |
| Uso de secrets | `VITE_SUPABASE_URL` via `vars.*`; `VITE_SUPABASE_ANON_KEY` via `secrets.*`; `PAGES_DEPLOY_TOKEN` via `secrets.*` |
| Credenciais literais | **nenhuma** — nenhuma URL, chave, token ou senha gravada no arquivo |
| Concorrência | `group: publicar-pages`, `cancel-in-progress: false` — evita publicações simultâneas |
| Tratamento de falhas | `set -euo pipefail` nas etapas de shell; `cmp`, `grep`, `find` e `test` com falha explícita |
| Somente `dist/` | **sim** — `find site -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +` seguido de `cp -a front/dist/. site/`; o `.git` é preservado apenas para o commit |
| Ativação do Pages | **não** está no workflow — deve ser feita manualmente na configuração do repositório público (FASE posterior) |
| Sintaxe YAML | estrutura válida (analisador reconheceu `name`, gatilho, `permissions`, `concurrency`, `jobs`) |

### 3.1 Dependência de PAT — confirmada

O workflow **depende** de `PAGES_DEPLOY_TOKEN`, um token com permissão de
escrita no repositório público. Ele **não existe** atualmente e **não foi
criado** nesta fase. O `GITHUB_TOKEN` padrão foi deliberadamente mantido como
somente leitura — a publicação falharia sem o token dedicado. Recomenda-se token
de escopo único, com validade curta e rotacionável (R-02).

### 3.2 Lacunas do workflow

- **R-01 (importante):** não há validação de que `VITE_SUPABASE_URL` e
  `VITE_SUPABASE_ANON_KEY` estão preenchidos. Se estiverem vazios, o build
  termina com `EXIT=0` e o app é publicado com strings vazias — o cliente
  Supabase apenas emite `console.error` em tempo de execução. A checagem deve
  ser feita antes de autorizar o primeiro disparo.
- **R-03:** `check:segredos` chama o mesmo script de `check:ambiente`; o
  argumento `--segredos` é ignorado pelo `scripts/verifica-front.mjs`. A
  varredura de segredos acontece nos dois casos, mas não é uma etapa
  independente.
- **R-04:** `npm test` e `npm run lint` não são gates — intentionalmente,
  por falhas preexistentes documentadas (vide §6).
- **R-05:** o gatilho `push` em `main` publica automaticamente a cada push no
  repositório de desenvolvimento. Para a primeira publicação, recomenda-se
  disparo manual (`workflow_dispatch`) para controlar o momento e o SHA.
- **R-07:** o artefato não é verificado quanto a padrões de segredo no bundle
  final (JWT, `sb_secret_`), apenas quanto a extensões proibidas. Como a anon
  key é pública por natureza, isso não bloqueia; reforça a necessidade do
  R-01.

---

## 4. Auditoria C — Supabase

| Item | Resultado |
|---|---|
| Cliente | único, em `front/src/lib/supabaseClient.js` |
| Variáveis usadas | `VITE_SUPABASE_URL` e `VITE_SUPABASE_ANON_KEY` (`import.meta.env`) |
| `service_role` | **ausente** — nenhuma referência no código-fonte nem no `.env.example` |
| Outras credenciais | ausentes: `DATABASE_URL`, `SUPABASE_ACCESS_TOKEN`, senha Postgres, JWT embutido |
| `.env.example` | somente as duas variáveis `VITE_*` permitidas; sem valores reais |
| `.env.local` / `.env` / `.env.production` | **inexistentes** na cópia — nenhuma credencial local contaminou o build |
| Configuração de autenticação | `signInWithPassword`, `persistSession: true`, `autoRefreshToken: true`, `detectSessionInUrl: false` — sem callback OAuth |
| Ambiente local detectado | `AMBIENTE_LOCAL` por regex em `127.0.0.1` / `localhost` |
| URL de produção prevista | projeto `aejuoiwxzzsxmhhizwau.supabase.co` (identificador público, já registrado em `docs/DEPLOY_PAGES.md`) |
| Site URL / redirects | previstos em `docs/DEPLOY_PAGES.md`: `https://andreperez27.github.io/anperez_condominios/` e `/**` |
| Alterações remotas | **nenhuma** — Supabase não foi consultado nem modificado |

**Estado das variáveis no build local:** não definidas. Consequência
confirmada por inspeção do chunk `supabaseClient`: o build incorporou strings
vazias. Isso é esperado para um build de preparação — o build de produção deve
ocorrer no CI com as variáveis configuradas. Nenhum valor de chave foi impresso
em momento algum.

### 4.1 Compatibilidade com a URL final

Não há callback OAuth, então a troca de domínio não depende de redirect de
autenticação. Ainda assim, **Site URL e Redirect URLs precisam ser ajustados**
no projeto hospedado para convites/e-mails e para a origem CORS
`https://andreperez27.github.io`. Isso está documentado, mas **não foi
executado** — depende de autorização e alteração remota no Supabase (R-08).

---

## 5. Auditoria D — Segurança e conteúdo do `dist/`

Varredura sobre os 17 arquivos do artefato (contagens; nenhum valor impresso):

| Verificação | Resultado |
|---|---|
| Extensões proibidas (`.sql`, `.md`, `.csv`, `.xls(x)`, `.pdf`, `.env*`, `.pem`, `.key`, `package.json`, testes, `.jsx`) | **0 arquivos** |
| `service_role` / `VITE_*SERVICE_ROLE` | 0 |
| JWT (`eyJ...`) | 0 |
| `DATABASE_URL` / URI Postgres com senha | 0 |
| `SUPABASE_ACCESS_TOKEN` | 0 |
| Dado real (nomes de unidade, valores monetários no formato `XX.XXX,XX`, CPF) | 0 |
| DDL / seeds (`CREATE TABLE`, `INSERT INTO`) | 0 |
| Histórico Git no `dist/` | nenhum (`.git` ausente) |
| `sb_secret_` | 1 arquivo — **falso positivo**: biblioteca `supabase-js`, que reconhece prefixos de chave (`sb_publishable_`, `sb_secret_`, `sb_temp_`) |
| `supabase.co` | 1 arquivo — **falso positivo**: lista curinga `*.supabase.co` da biblioteca, sem host de projeto real |
| Chave anon longa embutida | 0 (build local sem variáveis — vide §4) |
| URL local `127.0.0.1:54321` | 0 |

### 5.1 `logo.png` — pendência de inspeção encerrada com ressalva

- 1.678.452 bytes; 1254×1254; PNG válido; **74% do tamanho total do artefato**.
- Não é referenciado em nenhum componente, folha de estilo ou HTML da aplicação.
  A única menção é um **comentário** em `tokens.css` explicando que a paleta
  foi derivada da imagem.
- Contém chunk privado `caBX` com manifesto **C2PA** (23.654 bytes):
  `softwareAgent = ChatGPT / gpt-image`, `OpenAI Media Service API`,
  `digitalSourceType = trainedAlgorithmicMedia`, carimbo de tempo
  `2026-11-11T23:06:43Z` e certificado SSL.com. **Não há segredo nem dado do
  condomínio** no chunk.

Ressalva R-09: o arquivo é desnecessário em runtime e carrega metadatos de
proveniência de terceiros. Recomenda-se decidir, antes da publicação, entre
removê-lo do `public/`, substituí-lo por versão otimizada sem proveniência, ou
mantê-lo com consentimento explícito. **Não foi alterado nesta fase.**

---

## 6. Resultado de builds e testes

| Comando | Saída |
|---|---|
| `npm ci` | **OK**, `EXIT=0`; 243 pacotes instalados |
| `npm run check:ambiente` | **OK**, `EXIT=0`; 3 módulos (3 prontos), 43 arquivos de código; 1 aviso (nenhum módulo "em desenvolvimento") |
| `npm run check:segredos` | **OK**, `EXIT=0`; mesmo resultado do anterior (vide R-03) |
| `npm run build` | **OK**, `EXIT=0`; 108 módulos transformados, 447 ms; 0 divergências de hash vs. artefato anterior |
| `npm test` | **126 testes passados**, mas `EXIT=1` — 1 suíte falha: `tests/404.test.js`, `SyntaxError: Invalid or unexpected token` na linha 5 (PD-05, preexistente) |
| `npm run lint` | **EXIT=1** — 1 erro preexistente: `'vi' is not defined` em `tests/api.test.js:1`; 1 aviso `react-refresh/only-export-components` em `SessaoContexto.jsx:257` |
| `npm audit` | 3 vulnerabilidades: 2 críticas (`vitest`, `tinypool`) e 1 moderada (`@vitest/mocker`) — **todas em devDependencies de teste**, ausentes do bundle e não executadas pelo workflow; correção exige upgrade major do Vitest (R-10) |

As falhas de teste e lint são conhecidas e estão documentadas desde a FASE 15.2.
Não foram corrigidas — fora do escopo.

---

## 7. Secrets necessários e disponibilidade (sem valores)

| Nome | Tipo | Onde deve ser configurado | Estado atual |
|---|---|---|---|
| `VITE_SUPABASE_URL` | Variable | repo `anperez_condominios_dev` | **não configurado** — repo de dev inexistente |
| `VITE_SUPABASE_ANON_KEY` | Secret | repo `anperez_condominios_dev` | **não configurado** |
| `PAGES_DEPLOY_TOKEN` | Secret | repo `anperez_condominios_dev` | **não configurado / token não criado** |
| `service_role`, senha do banco, `SUPABASE_ACCESS_TOKEN` | — | — | **proibidos**; nenhum previsto |

Variáveis locais (`VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`,
`SUPABASE_ACCESS_TOKEN`, `SUPABASE_SERVICE_ROLE_KEY`) **não estão definidas** no
ambiente. Nenhum valor foi impresso, copiado ou registrado.

Repositório público `andreperez27/anperez_condominios`: sem variables e sem
secrets configurados — correto, pois ele não executa o workflow.

---

## 8. Estado dos repositórios (somente leitura)

| Repositório | Estado medido |
|---|---|
| `andreperez27/anperez_condominios` | público, `size: 0`, `has_pages: false`, `/commits` → 409 (vazio), sem README |
| `andreperez27/anperez_condominios_arquivo` | privado, `pushed_at` `2026-11-14T22:48:36Z`, Pages 404 — intacto |
| `andreperez27/anperez_condominios_dev` | inexistente (404) |

Estado local preservado: HEAD `85f8dd5022c43331f28f45fad116d93d3cae248e`,
árvore `d455cf9993c58b84b79ccbdec69b6f18bb3e70eb`, 50 commits, 238 arquivos
rastreados, 0 remotos, staging vazio. O `dist/` é ignorado pelo Git
(`.gitignore:66`).

---

## 9. Pendências

| ID | Pendência | Bloqueia a preparação? | Bloqueia a publicação? |
|---|---|---|---|
| R-01 | Validar preenchimento das `VITE_*` antes do build de produção | não | **sim** |
| R-02 | Criar `PAGES_DEPLOY_TOKEN` de escopo único e configurá-lo como secret | não | **sim** |
| R-03 | Tornar `check:segredos` uma checagem independente (flag hoje ignorada) | não | não |
| R-04 | Corrigir PD-05 (`tests/404.test.js`) e o erro de lint (`vi`) | não | não |
| R-05 | Usar `workflow_dispatch` para o primeiro disparo | não | recomendado |
| R-06 | Corrigir comentários com grafia maiúscula em `gerar-404.mjs` | não | não |
| R-07 | Checar segredos também no bundle final | não | não |
| R-08 | Ajustar Site URL, redirects e CORS no Supabase | não | **sim** |
| R-09 | Decidir sobre `logo.png` (1,6 MB, não usado, com C2PA) | não | recomendado |
| R-10 | Atualizar Vitest (vulnerabilidades dev-only) | não | não |
| R-11 | Criar o repositório privado `anperez_condominios_dev` e configurar variables/secrets | não | **sim** |
| R-12 | Ativar o GitHub Pages (Deploy from a branch: `main` / root) | não | **sim** |
| PD-13 | Purge dos SHAs antigos do repositório exposto | não | não |

---

## 10. Plano técnico para a primeira publicação

1. **Autorização expressa** para a fase de publicação, com o SHA do código-fonte
   a ser publicado.
2. Criar `andreperez27/anperez_condominios_dev` privado e enviar os 50 commits
   sanitizados como push inicial — sem force push.
3. Configurar no repo de dev: Variable `VITE_SUPABASE_URL`, Secrets
   `VITE_SUPABASE_ANON_KEY` e `PAGES_DEPLOY_TOKEN`. **Validar R-01** antes de
   seguir: o build deve falhar se as `VITE_*` estiverem vazias.
4. Ajustar no Supabase: Site URL, Redirect URLs e CORS para a URL final do
   Pages (R-08). Nenhuma migration, seed ou SQL.
5. Decidir sobre `logo.png` (R-09).
6. Disparar o workflow preferencialmente por `workflow_dispatch` (R-05),
   registrando o SHA do commit publicado.
7. Ativar o Pages no repositório público: `Deploy from a branch`, `main`,
   `(root)`. Manter Actions desativadas no repo público.
8. Validar: app carrega (não o Jekyll); assets 200; deep link recarrega pelo
   `404.html`; favicon/manifest no subdiretório; login e persistência de
   sessão; leitor barrado em granularidade e tabelas de detalhe; console sem
   erros; teste em navegador novo para descartar cache.
9. Registrar o SHA publicado como "último bom" e abrir o purge de SHAs antigos.

---

## 11. Critérios para autorizar a próxima fase

A publicação **só** deve ser autorizada quando:

- o repositório de desenvolvimento privado existir e contiver os 50 commits;
- as três credenciais estiverem configuradas **e validadas como não vazias**
  (R-01, R-02, R-11);
- o Supabase estiver ajustado para a URL final (R-08);
- uma decisão tiver sido tomada sobre `logo.png` (R-09);
- o modo de disparo e o SHA alvo estiverem definidos (R-05);
- a autorização cobrir explicitamente: criação do repo de dev, push inicial,
  configuração de secrets, ativação do Pages e publicação do `dist/`.

---

## 12. Evidências

Diretório: `%TEMP%\opencode\fase15_5_evidencias\`

`npm_ci.txt`, `check_ambiente.txt`, `check_segredos.txt`, `npm_test.txt`,
`npm_lint.txt`, `npm_build.txt`, `npm_audit.txt`, `repo-publico.txt`.
As demais inspeções (hashes, varreduras, metadados do PNG e estado dos
repositórios) foram executadas em modo somente leitura e resumidas acima.
Nenhuma evidência contém valor de secret, token, chave ou dado do condomínio.

---

## 13. Encerramento

**Classificação: APROVADA COM RESSALVAS.** A preparação está validada e o
artefato está tecnicamente pronto. As ressalvas R-01, R-02, R-08, R-11 e R-12
são pré-condições da publicação, não desta fase.

Nenhuma publicação, ativação do Pages, criação de repositório, push, commit,
PAT, alteração de secret ou alteração no Supabase foi executada. Documentação
gravada **sem commit e sem push**. Execução interrompida.
