# FASE 15 — Preparação final do GitHub Pages

**Data:** 19/11/2026
**Natureza:** diagnóstico final e planejamento de publicação. **Nenhuma implementação foi executada.**
**Objeto:** `%TEMP%\opencode\higienizacao\fase13_1_sanitizacao` (cópia isolada aprovada nas FASES 13.1/14/14.1)
**Objetivo:** preparar o primeiro deploy do front e liberar o desenvolvimento, sem novas auditorias gerais.

---

## 1. Resumo executivo

O front está **tecnicamente pronto para o build**: `npm run build` passa, o `404.html` é gerado corretamente, as rotas são SPA pura, o bundle não contém segredo nem dado de unidade, e a compatibilidade com Pages está resolvida — **com uma ressalva crítica**: o `base` está configurado com `Anperez_condominios` (A maiúsculo), enquanto o repositório e a URL pública usam `anperez_condominios` (minúsculo). O Pages é sensível a caixa; teste ao vivo confirmou HTTP 404 para o caminho com maiúscula. São **duas linhas** a corrigir antes de qualquer publicação.

O achado mais grave, porém, é **externo ao código local**: o repositório `andreperez27/anperez_condominios` está **público**, com Pages ativo desde 14/11, e hoje serve um *landing* Jekyll montado a partir da raiz do repositório. Por isso, `docs/`, `supabase/seed.sql`, `front/` e `AGENTS.md` estão **publicamente baixáveis agora** (HTTP 200 confirmado). Esse snapshot é anterior à sanitização final: segundo a FASE 7, contém identidade do condomínio, referências reais de unidade/documento e magnitudes financeiras plausíveis. A cópia local sanitizada (50 commits) **nunca foi enviada** — a cópia remota tem apenas 5 commits e está desatualizada desde 14/11.

Conclusão: **não publicar o código-fonte nem o histórico atual**. A via segura é publicar **somente o `dist/`**, em um repositório público de artefato, mantendo o histórico aprovado e os backups intactos e o repositório original intocado. Nada disso foi executado nesta fase; aguardo autorização.

Classificação da preparação: **pronta para implementar, com 2 bloqueios P0 e 2 P1**.

## 2. Estado inicial e preservação

| Item | Valor |
|---|---|
| HEAD | `85f8dd5022c43331f28f45fad116d93d3cae248e` |
| Árvore do HEAD | `d455cf9993c58b84b79ccbdec69b6f18bb3e70eb` |
| Branch / refs | `main` / 1 |
| Commits | 50 |
| Arquivos rastreados | 238 |
| Objetos Git | 811 |
| Remotos | **0** |
| Staging | vazio |
| `git fsck --full --strict` | limpo |
| Alterações pendentes | 2 arquivos modificados + 3 novos (documentação das FASES 14/14.1/14.2), sem commit |

Preservado: `G:\Anperez_Condominios` (sem escrita), 3 bundles e 3 ZIPs em `fase13_1_backups`, quarentena da FASE 14.1, histórico de 50 commits, evidências das fases anteriores. Nenhuma configuração remota foi alterada; as consultas à API do GitHub e ao site público foram **somente leitura**.

## 3. Escopo das verificações executadas

- Arquivos lidos: `front/vite.config.js`, `front/src/lib/rotas.js`, `front/src/main.jsx`, `front/src/App.jsx`, `front/src/lib/supabaseClient.js`, `front/src/pages/Login.jsx`, `front/index.html`, `front/package.json`, `front/README.md`, `front/.env.example`, `front/public/manifest.webmanifest`, `front/public/favicon.svg`, `front/scripts/verifica-front.mjs`, `front/scripts/gerar-404.mjs`, `front/tests/404.test.js`, `.gitignore`, `supabase/seed.sql`, `supabase/config.toml`, `docs/DEPLOY_REMOTO.md`, `docs/DIARIO_DE_BORDO.md`, `docs/RELATORIO_FASE7_PREPARACAO_PUBLICACAO.md`, `docs/AUDITORIA_PRONTIDAO_GATE_C.md`.
- Comandos locais: `npm run build`, `npm run check:segredos`, `npm run lint`, `npm test`, `npm ci --dry-run`, varreduras `git grep` no HEAD e no bundle.
- Consultas externas **somente leitura**: API pública do GitHub (repositório, Pages, branches, commits, tags) e HTTP HEAD/GET no site publicado.

## 4. Verificações — resultado detalhado

### 4.1 Vite `base` e Router `basename` — **BLOQUEIO P0**

| Item | Valor encontrado |
|---|---|
| `front/vite.config.js` | `const REPO = 'Anperez_condominios'`; `base = '/Anperez_condominios/'` em produção |
| `front/src/lib/rotas.js` | `export const REPO = 'Anperez_condominios'`; `BASENAME = '/Anperez_condominios'` |
| Nome real do repositório (API) | `anperez_condominios` (minúsculo) |
| URL pública canônica | `https://andreperez27.github.io/anperez_condominios/` |
| Teste ao vivo `/Anperez_condominios/` | **HTTP 404** |
| Teste ao vivo `/anperez_condominios/` | HTTP 200 |

O `check:ambiente` confirma que `base` e `basename` "batem entre si" — e batem, no valor **errado**. O verificador só testa a presença de `REPO`, não o valor. Consequência: se o `dist/` atual for publicado, `index.html` pedirá `/Anperez_condominios/assets/...` e o Pages responderá 404 para CSS e JS. O aplicativo não carrega.

Correção mínima: trocar a constante para `anperez_condominios` nos dois arquivos. Refactor opcional: `BASENAME` derivado de `import.meta.env.BASE_URL`, eliminando a duplicação.

### 4.2 Build de produção — **OK**

```
node v24.16.0 | npm 11.17.0 | vite 8.3.8
✓ 108 modules transformed
dist/index.html        1,19 kB
dist/assets/*.js       chunks separados (react, supabase, rotas lazy)
dist/404.html          1.199 bytes (cópia do index.html)
```

- `npm run build` executa `check:ambiente` antes do Vite e termina com sucesso.
- `check:ambiente`: 3 módulos declarados (3 prontos), 43 arquivos de código, 2 variáveis permitidas no `.env.example`, 1 aviso inofensivo (nenhum módulo marcado como "em desenvolvimento").
- `npm run check:segredos`: OK.
- Tamanho total do `dist/`: 2.269.244 bytes. Maior item: `logo.png`, 1.678.452 bytes (**74% do artefato**) e **sem referência no código** (apenas citado em comentário de `tokens.css`). O `favicon.svg` é genérico, sem texto identificador.
- **Não foi possível inspecionar visualmente `logo.png` nesta sessão** (modelo sem entrada de imagem). Como ele está em `public/` e vai para o `dist/`, precisa de conferência humana antes da publicação: se contiver símbolo/nome identificável, deve ser substituído por marca genérica.
- `node_modules` da cópia isolada é um *junction* para outra fase; `npm ci --dry-run` indicaria mudança de 234 pacotes e inclusão de 9 em relação ao instalado. A build é válida para o código, mas a validação final deve usar **`npm ci` em diretório limpo**.

### 4.3 Rotas e fallback 404 — **OK no artefato, não testado no ar**

- `BrowserRouter basename={BASENAME}`; rotas declaradas em `lib/rotas.js` com uma única fonte de verdade (`/`, `/controle/conciliacao`, `/controle/pendencias`, `/login`, `/sem-vinculo`, curinga).
- `gerar404Plugin()` (somente build) copia `dist/index.html` para `dist/404.html`. Os hashes SHA-256 dos dois arquivos são idênticos.
- Asset paths no `index.html` gerado são absolutos (`/Anperez_condominios/...`), exatamente o exigido para o fallback: em qualquer deep link, o Pages entrega o `404.html` e o Router resolve a rota.
- Status HTTP 404 é devolvido junto com o app — aceitável para aplicação privada, irrelevante para SEO.
- Deep link no **site atual**: HTTP 404 (o `404.html` remoto também é 404). O fallback só passa a existir depois do deploy do novo artefato.
- Não há service worker; PWA é "instalável parcial" (manifesto com `start_url`/`scope` relativos `./`, cores e ícone presentes). Não bloqueia o deploy.

### 4.4 GitHub Actions — **AUSENTE**

- Nenhum arquivo em `.github/` no HEAD local (0 rastreados).
- Repositório remoto contém `.github/workflows/main.yml` com **1 byte** (newline), inerte, criado pelo commit de HEAD remoto "Create main.yml".
- API do Pages: `build_type: workflow`, `source: {branch: main, path: /}`, `status: built`. Na prática, o site servido é o Jekyll padrão gerado a partir do README — **não é o app**.
- Não existe pipeline de build do `front/` publicado. A publicação depende de uma decisão: workflow novo ou publicação manual do `dist/`.

### 4.5 Variáveis de ambiente e backend — **PENDENTE (P1)**

- `.env.example` declara apenas `VITE_SUPABASE_URL` e `VITE_SUPABASE_ANON_KEY`; `verifica-front.mjs` reprova qualquer outra variável.
- `supabaseClient.js` usa `import.meta.env`; sem variáveis, o bundle embute string vazia e o app falha em silêncio no login (há `console.error` de partida).
- **Não há `.env.local` na cópia isolada.** No repositório original existe `.env.local`, mas aponta para `http://127.0.0.1:54321` (Supabase local). O conteúdo da chave não foi lido nem copiado.
- Projeto hospedado: `aejuoiwxzzsxmhhizwau` (`https://aejuoiwxzzsxmhhizwau.supabase.co`), documentado em `docs/DEPLOY_REMOTO.md` e `docs/ESTRUTURA_REPO.md`. Consulta sem chave retornou 401 — esperado, confirma alcance.
- É necessário obter a **anon key do projeto hospedado** (pública por natureza; a proteção é RLS/grants) e injetá-la **no build**, via variáveis de repositório (Actions) ou `.env.production.local` local (fora do Git). Nunca `service_role`.
- Login é e-mail/senha (`signInWithPassword`), sem fluxo de link mágico; `detectSessionInUrl: false`. Ainda assim, o **Site URL do Auth remoto** deve passar a ser a URL final do Pages, e os redirect URLs precisam ser conferidos. `supabase/config.toml` só documenta o local (`127.0.0.1:3000`).
- CORS do Supabase aceita origens por padrão; confirmar no painel com preflight antes do deploy.

### 4.6 Credenciais e segredos — **OK no HEAD e no bundle**

| Varredura | Resultado |
|---|---|
| JWT (`eyJ...`) no HEAD | 0 |
| `service_role` com valor no HEAD | 0 (7 ocorrências são nome de papel em docs/ACL, sem valor) |
| `sb_secret_` no HEAD | 4 (literais em docs/checker, nenhum valor) |
| DSN com senha no HEAD | 6 (placeholders `<senha>`/defaults locais, nenhuma senha real) |
| Nome do condomínio no HEAD | 0 |
| CNPJ no HEAD | apenas valores fictícios/formatos (`00.000.000/0000-00`, `11.222.333/0001-44`, `55.666.777/0001-88`) |
| Bundle `dist/` | 0 JWT, 0 `service_role`, 0 `sb_secret_` real (1 arquivo contém o **literal** `sb_secret_` do `supabase-js`), 0 project ref, 0 nome do condomínio |
| Arquivos `.env` rastreados | 0; `.env.local` e `.env.*.local` no `.gitignore` |

O anexo `.git/F131_MAPA.md` e o `commit-map` continuam fora da distribuição; nenhum ZIP foi aberto para escrita.

### 4.7 Configuração do repositório GitHub (somente leitura)

| Campo | Valor |
|---|---|
| Nome / visibilidade | `anperez_condominios` / **public** |
| Default branch | `main` (única branch) |
| Commits remotos | 5 (HEAD `94569ae`, "Create main.yml") |
| Arquivos na árvore remota | 181 |
| Último push | 14/11/2026 22:48:36 Z |
| Tags / releases | 0 / 0 |
| Pages | `status: built`, `html_url: https://andreperez27.github.io/anperez_condominios/`, `cname: null`, fonte `main:/` |
| Site ao vivo | página Jekyll padrão com título do README — **não é o app** |

O `docs/DEPLOY_REMOTO.md` §6.1 determina explicitamente que o repositório deve ser **privado**. Hoje ele é público — divergência documentada e não corrigida nesta fase.

### 4.8 Dados reais na distribuição — **BLOQUEIO P0 (já exposto)**

Artefato local `dist/`: **limpo**. Não contém unidades, valores, seed, SQL, docs, nomes ou project ref.

Repositório remoto: **não limpo**. Verificação HTTP ao vivo (somente status/tamanho, sem reproduzir conteúdo):

| Caminho público | Resultado |
|---|---|
| `/anperez_condominios/docs/MODELO_DADOS.md` | 200 — 74.926 bytes |
| `/anperez_condominios/docs/DIARIO_DE_BORDO.md` | 200 — 146.300 bytes |
| `/anperez_condominios/supabase/seed.sql` | 200 — 20.909 bytes |
| `/anperez_condominios/front/vite.config.js` | 200 |
| `/anperez_condominios/AGENTS.md` | 200 |
| `/anperez_condominios/404.html` | 404 |

A FASE 7 já registrou que esse snapshot (14/11, 5 commits) contém: identidade do condomínio no `MODELO_DADOS` e cidade real no seed, 14 referências reais de unidade/documento e magnitudes monetárias plausíveis (valores exatos já substituídos). Essa exposição **precede esta fase** e não foi causada por ela.

Na cópia local sanitizada: nome do condomínio 0 ocorrências, seed e CNPJ fictícios, mas a estrutura real de 72 unidades permanece em `config/unidades.yaml`, `supabase/seed.sql`, `supabase/bootstrap_teste.sql` e `docs/DEPLOY_REMOTO.md`, além de 25 referências numéricas de unidade em `docs/` (PD-01). **Publicar o fonte ou o histórico local exportaria essa estrutura.** Publicar só o `dist/` não.

### 4.9 Histórico Git — **atenção especial**

- Local: 50 commits, START `ff0061f` ("historico reiniciado com estado sanitizado"), HEAD `85f8dd5`. Nunca enviado (0 remotes).
- Remoto: 5 commits, START `7252e22` com a mesma mensagem, HEAD `94569ae`. É um histórico anterior, publicado em 14/11.
- São histórias **diferentes**, não um mesmo histórico com 45 commits a mais. O push do histórico local exigiria force push e reescrita remota — **não autorizado**.
- A FASE 7 §5.7 já registra a limitação: após force push, SHAs antigos podem continuar acessíveis por cache/API/raw; exige pedido de purge ao suporte do GitHub; forks, clones e indexadores não são alcançáveis.
- Nenhuma reescrita foi feita nesta fase. Os backups (`fase13_1_backups/FECHAMENTO.txt`, hashes conferidos na FASE 14.1) continuam íntegros.

### 4.10 Qualidade de testes (contexto, não bloqueio de deploy)

| Comando | Resultado |
|---|---|
| `npm run build` | ✅ OK |
| `npm run check:ambiente` | ✅ OK (1 aviso) |
| `npm run check:segredos` | ✅ OK |
| `npm test` | ⚠️ 120 passed / 1 suíte falha: `tests/404.test.js` — `SyntaxError` ao importar `gerar-404.mjs` com shebang (PD-05) |
| `npm run lint` | ❌ 1 erro preexistente: `tests/api.test.js:1` — `vi` não definido; 1 aviso em `SessaoContexto.jsx` |
| `npm ci --dry-run` | ⚠️ instalado diverge do lockfile (234 pacotes mudariam) — validar com instalação limpa |
| pgTAP | não executado (PD-04) |
| pytest | não executado nesta fase (sem relação com o deploy do front) |

Rodar `npm test` com `NODE_ENV=production` produz 58 falsas falhas (`React.act is not a function`); o baseline válido é o da linha acima, sem `NODE_ENV`.

## 5. Bloqueios encontrados

| ID | Severidade | Bloqueio | Por que impede |
|---|---|---|---|
| **B-01** | **P0** | Repositório remoto público servindo docs/seed reais desde 14/11 | Exposição atual de identidade e referências do condomínio; não é risco hipotético |
| **B-02** | **P0** | `base`/`basename` com caixa errada (`Anperez_condominios`) | todo asset do bundle daria 404 no Pages |
| **B-03** | **P1** | Ausência de workflow/procedimento de deploy; Pages hoje serve Jekyll da raiz | não há caminho reproduzível para substituir o landing pelo app |
| **B-04** | **P1** | Variáveis de produção (`VITE_SUPABASE_URL`/`ANON_KEY` do remoto) não definidas na cópia isolada | build "limpo" gera app que não consegue falar com o Supabase |
| **B-05** | **P2** | Publicar fonte/histórico expõe a estrutura de 72 unidades e 25 referências em docs | conflito com a diretriz da FASE 15; a alternativa é publicar só `dist/` |
| **B-06** | **P2** | `npm test` e `npm run lint` vermelhos | não devem ser usados como gate de CI antes de PD-05 e da correção do lint |
| **B-07** | **P3** | `logo.png` (1,67 MB, 74% do bundle) sem referência no código e não inspecionado visualmente | pode conter identificação e desperdiça banda |

## 6. Arquivos que precisam de alteração

| Arquivo | Mudança | Obrigatoriedade | Executado? |
|---|---|---|---|
| `front/vite.config.js` | `REPO = 'anperez_condominios'` (minúsculo) | **sim** | não |
| `front/src/lib/rotas.js` | `REPO = 'anperez_condominios'` (minúsculo) | **sim** | não |
| `.github/workflows/pages.yml` | workflow de build/deploy, **se** a opção por Actions for escolhida | condicional | não |
| `front/public/.nojekyll` | evitar processamento Jekyll do artefato, se a publicação for por branch | condicional | não |
| `front/tests/404.test.js` | alinhar fixture minúscula (cosmético; PD-05 continua em aberto) | não | não |
| `front/README.md` / `docs/DEPLOY_REMOTO.md` | documentar o procedimento de publicação e retorno | **sim** (documentação) | não |
| `front/.env.production.local` | URL e anon key do Supabase hospedado | **sim**, fora do Git | não |
| Repositório remoto | visibilidade / arquivo de artefato / Pages | **sim** (decisão) | não |

Nenhum arquivo de código, SQL, migration, config, teste, seed ou pendência foi alterado nesta fase.

## 7. Alterações mínimas propostas (não aplicadas)

1. **Corrigir a caixa do nome do repositório** nas duas constantes (`vite.config.js` e `rotas.js`). Duas linhas. Atualizar o comentário do cabeçalho do vite para `localhost` / `/anperez_condominios/`.
2. **Gerar o bundle com as variáveis de produção** injetadas no ambiente de build; nunca versioná-las.
3. **Escolher a estratégia de publicação da §8** e registrar a decisão no diário antes de qualquer push.
4. **Documentar publicação e retorno** com comandos copiáveis, incluindo o SHA do deploy anterior.
5. **Opcional, após o primeiro deploy:** fazer `BASENAME` derivar de `import.meta.env.BASE_URL` (acaba com a duplicação) e ajustar `verifica-front.mjs`, que hoje exige a constante `REPO`.
6. **Não tocar** em PD-01..PD-06, migrations, seed, bootstrap, `.gitignore` nem histórico.

## 8. Estratégia de publicação

### 8.1 Princípio

**Publicar somente o produto estático.** O `dist/` não contém dados do condomínio, SQL, documentação, histórico nem segredos. O código-fonte, o histórico de 50 commits, os backups e a cópia original permanecem fora da distribuição pública.

### 8.2 Opções

| Opção | Descrição | Vantagem | Desvantagem |
|---|---|---|---|
| **A — recomendada** | Renomear o repositório atual para `anperez_condominios_arquivo` e torná-lo **privado**; criar novo repositório público `anperez_condominios` contendo **apenas o `dist/`** em um commit inicial, com `.nojekyll`; Pages no `main:/` | Mantém a URL e o `base`; preserva o histórico antigo como arquivo privado; não reescreve histórico nem faz force push; distribuição limpa | Exige renomear/tornar privado o repo antigo; pedido de purge dos SHAs antigos ainda é necessário |
| **B** | Manter o repositório antigo como arquivo privado e criar repositório público com **outro nome** (ex.: `andreperez27.github.io` na raiz, ou `anperez-condominios`) | Não depende de liberar o nome antigo; URL do usuário é mais limpa | Muda a URL; exige ajustar `base` e o Site URL do Auth |
| **C** | Reaproveitar o repositório atual fazendo force push de um commit órfão só com `dist/` | Uma URL, nenhum novo repo | Destrutivo; SHAs antigos ficam em cache; mistura "arquivo histórico" com "site"; **menos recomendada** |

### 8.3 Passos da opção A (somente após autorização)

1. Registrar decisão no diário; confirmar que os bundles/ZIPs e `G:\Anperez_Condominios` estão íntegros.
2. Aplicar as duas linhas do `base` minúsculo e fazer build com as variáveis de produção em cópia isolada.
3. Conferir o bundle (§10.1) e guardar o SHA-256 do `index.html` e do `404.html`.
4. No GitHub: renomear `anperez_condominios` → `anperez_condominios_arquivo`, marcar como **privado**, desativar Pages desse repo.
5. Criar `anperez_condominios` público; fazer o commit inicial somente com `dist/` + `.nojekyll`; configurar Pages em `main:/`.
6. Ajustar Site URL e redirect URLs do Auth no Supabase para a URL final.
7. Rodar o plano de validação (§10). Guardar o SHA do commit publicado como "último bom".
8. Abrir pedido de purge ao suporte do GitHub para os SHAs do repositório antigo, conforme FASE 7 §5.7.

### 8.4 Procedimento de retorno (rollback)

| Situação | Ação |
|---|---|
| Build inválido | Voltar ao último SHA bom do repositório de artefato (`git revert` ou `git reset --hard <sha>` + push) e republicar; o Pages reconstrói |
| Deploy com dados indevidos | Desativar Pages do repositório público imediatamente, corrigir o artefato em cópia isolada, republicar e pedir purge de cache |
| Erro de autenticação/backend | Reverter Site URL/redirect URLs no Auth; revisar variáveis de build; **nunca** trocar anon key por service_role |
| Perda do repositório de artefato | Recriar a partir do `dist/` arquivado em `fase13_1_backups`/cópia isolada; nada depende do histórico do site |
| Perda do código-fonte | Restaurar de `fase13_1_backups/*.bundle`, `*.zip` ou `G:\Anperez_Condominios`; nenhum deploy modify essas fontes |

## 9. Plano de validação

### 9.1 Antes do deploy

- [ ] `npm ci` em diretório **limpo** (sem junction), depois `npm run build` com `VITE_SUPABASE_URL`/`VITE_SUPABASE_ANON_KEY` de produção.
- [ ] `index.html` e `404.html` com referências **minúsculas** `/anperez_condominios/...`; hashes iguais entre os dois.
- [ ] `check:ambiente` e `check:segredos` verdes.
- [ ] Varredura do `dist/`: 0 JWT, 0 `service_role`, 0 project ref, 0 número de unidade, 0 nome do condomínio, 0 arquivo `.sql/.md/.xlsx/.pdf`.
- [ ] Conferência humana do `logo.png`; se identificável, substituir por marca genérica antes de publicar.
- [ ] SHA-256 do artefato registrado no diário.

### 9.2 Depois do deploy

- [ ] `https://<site>/` carrega o app (não o Jekyll).
- [ ] Todos os assets retornam 200; nenhuma requisição para `/Anperez_condominios/`.
- [ ] Recarregar `/anperez_condominios/controle/conciliacao` e `/anperez_condominios/login` renderiza a tela correta (fallback 404).
- [ ] Rota inválida mostra "em desenvolvimento" sem tela em branco.
- [ ] Login com usuário do Supabase hospedado; sessão persiste; alternância de condomínio e papéis funciona.
- [ ] Painel carrega dados agregados; leitor não alcança granularidade/linha proibida.
- [ ] `manifest.webmanifest`, favicon e PWA instalável respondem no subdiretório.
- [ ] Nenhum erro no console do navegador; CORS/Auth sem 401 inesperado.
- [ ] Cache do CDN invalidado/reconferido em navegador novo.
- [ ] SHA do commit publicado anotado como "último bom".

### 9.3 Critérios de aceite da FASE 15

| Critério | Situação agora | Como fica verde |
|---|---|---|
| Build de produção funciona | ✅ | manter `npm ci` limpo |
| Caminhos do Pages corretos | ❌ (caixa) | duas linhas minúsculas |
| Rotas compatíveis com estático | ✅ no artefato | validar deep links no ar |
| Sem dado real na distribuição | ✅ no `dist/`; ❌ no repo remoto atual | opção A + purge |
| Sem segredo exposto | ✅ | manter variáveis fora do Git |
| Procedimento de publicação documentado | ❌ | §8 desta + diário, após decisão |
| Procedimento de retorno documentado | ❌ | §8.4 desta, após decisão |

## 10. Riscos

| ID | Risco | Severidade | Mitigação |
|---|---|---|---|
| R-01 | Exposição remota já existente não some com o novo deploy | **P0** | tornar repo antigo privado + purge; reconhecer que forks/clones não são recuperáveis |
| R-02 | Esquecer a correção da caixa e publicar 404 em cascata | **P0** | checar `index.html` gerado antes do push |
| R-03 | Variáveis de produção ausentes → app "morto" no Pages | P1 | injetar no build; validar login no ar |
| R-04 | Site URL do Auth desatualizada | P1 | configurar antes de convidar usuários |
| R-05 | Publicar o fonte por hábito (`git push` do repo de código) | P1 | usar repositório de artefato separado; remoto do código nunca apontar para o site |
| R-06 | Cache/GC do GitHub mantendo SHAs antigos acessíveis | P1 | pedido de purge; documentar residual |
| R-07 | Testes/lint vermelhos virarem gate de CI | P2 | não incluir gates até PD-05 e correção do ESLint |
| R-08 | `logo.png` identificável ou desperdício de banda | P2 | inspeção humana; substituir/otimizar |
| R-09 | Divergência de dependências (junction/`npm ci`) | P2 | build final em clone limpo |
| R-10 | `404.html` devolve status 404 | P3 | aceitável para app privado; monitorar |
| R-11 | Sem service worker, atualização depende do CDN | P3 | fora do escopo do primeiro deploy |

## 11. Pendências

**Adiadas, conforme determinado (PD-01 a PD-06):** generalização do cadastro de unidades; `!scripts/**/*.csv`; manifesto dos ZIPs; pgTAP isolado; correção do teste 404; limpeza de objetos Git.

**Novas, registradas para decisão autorizada:**

| ID | Pendência |
|---|---|
| PD-07 | Decidir a visibilidade do repositório remoto e a estratégia A/B/C |
| PD-08 | Obter/injetar URL e anon key do Supabase hospedado no build |
| PD-09 | Criar o procedimento de deploy (Actions ou manual) e o deploy real |
| PD-10 | Ajustar Site URL/redirect URLs do Auth e CORS para a URL final |
| PD-11 | Corrigir lint (`vi` em `api.test.js`) e, depois, PD-05 |
| PD-12 | Inspecionar/otimizar `logo.png`; validar `npm ci` em clone limpo |
| PD-13 | Pedir purge de SHAs antigos ao GitHub e registrar o residual |

## 12. Recomendação final

1. **Aprovar a opção A** (repositório antigo arquivado/privado + novo repositório público somente com `dist/`), preservando backups, histórico e cópia original.
2. **Autorizar as duas linhas do `base` minúsculo** como primeira alteração de código.
3. **Não publicar fonte, SQL, seed, docs nem histórico**; não fazer force push; não reescrever histórico.
4. **Tratar a exposição atual como incidente aberto**: enquanto não houver decisão, o repositório remoto continua público e servindo arquivos reais.
5. Executar o build final com dependências limpas e variáveis de produção, validar o bundle e o ar, e registrar o "último bom".
6. Só depois disso, iniciar os ciclos curtos de desenvolvimento (uma funcionalidade → teste → validação → diário → commit autorizado).
7. **Não iniciar FASE 16, não implementar funcionalidades e não publicar sem autorização expressa.**

## 13. Declaração de não implementação

Nesta fase:

- **nenhum** arquivo de código, SQL, migration, teste, configuração, seed, fixture ou `.gitignore` foi alterado;
- **nenhum** commit, branch, tag, remote, push, force push ou publicação foi executado;
- **nenhuma** configuração remota ou do Pages foi alterada (todas as consultas foram somente leitura);
- **nenhuma** migration ou SQL foi executado;
- **nenhum** arquivo foi movido, renomeado ou excluído;
- `G:\Anperez_Condominios`, os 6 backups e a quarentena da FASE 14.1 permanecem intactos;
- o `front/dist/` foi **regenerado pelo build de diagnóstico** — artefato ignorado pelo Git, não rastreado (0 arquivos em `git ls-files front/dist`);
- HEAD (`85f8dd5…`), árvore (`d455cf9…`), 50 commits e 0 remotos permanecem inalterados.

As únicas escritas rastreáveis são este relatório e o registro de conclusão no `docs\DIARIO_DE_BORDO.md`, ambos sem commit.
