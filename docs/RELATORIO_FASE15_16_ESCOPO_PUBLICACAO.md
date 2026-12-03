# Relatorio da FASE 15.16 - Revisao do escopo de sincronizacao e publicacao

**Data:** 20/11/2026
**Classificacao:** **APROVADA COM RESSALVAS**
**Objetivo:** classificar individualmente as alteracoes pendentes e propor o menor conjunto que produz uma versao funcional e segura no GitHub Pages.

Fase **somente de analise**. Nenhum arquivo de codigo foi alterado; nao houve commit, push, merge, rebase, alteracao no Supabase, secrets, workflow ou publicacao. Foram criados apenas este relatorio e a entrada no diario. O total passou de 48 para 49 entradas no working tree por causa do relatorio da FASE 15.15; os 48 originais estao todos classificados abaixo, e o 49o aparece no final da secao 1.

---

## 1. Classificacao dos 48 arquivos

Legenda: **A** = obrigatorio para a publicacao atual; **B** = dependencia tecnica de arquivo obrigatorio; **C** = melhoria/documentacao que pode aguardar; **D** = nao deve ser publicado.

### 1.1 Categoria A — obrigatorios (11 arquivos)

| Arquivo | Fase | Finalidade | Dependencias | Se nao incluir | Risco ao incluir |
|---|---|---|---|---|---|
| `front/src/lib/authUrls.js` | 15.14C | URLs absolutas do callback/redefinicao e validacao de `next` (open redirect) | `rotas.js` (BASENAME) | Callback nao monta destino; `next` externo poderia redirecionar | Baixo: so leitura de URL |
| `front/src/lib/authLinks.js` | 15.14C | Le query + fragmento, limpa credenciais da URL, traduz erros | nenhuma | `token_hash`/`code` nao sao lidos; tokens ficam na barra | Baixo: nao registra tokens |
| `front/src/lib/authFluxo.js` | 15.14C | `exchangeCodeForSession`, `verifyOtp`, `setSession`; escolhe destino | `supabaseClient.js`, `authLinks.js`, `authUrls.js` | Nenhum link de e-mail gera sessao | Baixo |
| `front/src/hooks/useFluxoDoLink.js` | 15.14C | Le/limpa uma vez e executa o fluxo (seguro sob `StrictMode`) | `authLinks.js`, `authFluxo.js` | Telas nao processam o link; risco de consumir o codigo 2x | Baixo |
| `front/src/pages/CallbackAuth.jsx` | 15.14C | Rota publica `/auth/callback` | hook, `App.jsx` | Link do convite volta para pagina inexistente | Baixo |
| `front/src/pages/RedefinirSenha.jsx` | 15.14C | Rota `/redefinir-senha`: convite + recuperacao, `updateUser` | hook, `supabaseClient.js`, UI | Impossivel definir senha apos convite/recuperacao | Baixo: senha minima 12, sem texto cru |
| `front/src/lib/supabaseClient.js` | 15.14C | `flowType: 'pkce'`, `detectSessionInUrl: false` | nenhuma | PKCE nao funciona; callback implicito/explicito divergente | Baixo: continua sem service_role |
| `front/src/lib/rotas.js` | 15.14C | `ROTAS_DE_LINK_AUTH`, `ROTAS_PUBLICAS_AUTH` | nenhuma | `App.jsx` nao compila (import) e gate bloquearia o callback | Baixo |
| `front/src/App.jsx` | 15.14C | Registra as duas rotas e as isenta do gate de sessao | `rotas.js`, paginas novas | Callback/redefinicao desmontados durante a troca de codigo | Baixo: rotas publicas preservadas |
| `front/src/pages/Login.jsx` | 15.14C | Link "Esqueci minha senha" + `resetPasswordForEmail` | `authUrls.js` | Nao ha como solicitar recuperacao | Baixo: resposta generica |
| `front/src/styles/componentes.css` | 15.14C | `.login__sucesso`, `.login__link-botao` | nenhuma | Telas novas sem feedback visual consistente | Nenhum: apenas CSS |

### 1.2 Categoria B — dependencias tecnicas (10 arquivos)

| Arquivo | Fase | Finalidade | Dependencias | Se nao incluir | Risco ao incluir |
|---|---|---|---|---|---|
| `front/scripts/gerar-404.mjs` | 15.14C | Gera `404.html` = `index.html`; remocao do shebang corrige PD-05 | usado por `vite.config.js` | O build ainda gera o 404, mas `npm test` falha com `SyntaxError`; o teste nao e gate do workflow | Nenhum: so remove uma linha |
| `front/tests/rotas.test.js` | 15.4A/renomeacao | Ajusta `REPO` de `Anperez_condominios` para `anperez_condominios` | `rotas.js` | **O teste do HEAD falha**: `git show HEAD:...` confirma que ele ainda espera a caixa antiga, enquanto `rotas.js` no HEAD ja e minusculo | Nenhum: alinha teste ao codigo |
| `front/tests/validar-producao.test.js` | 15.6 | Testes do gate `check:producao` | `scripts/validar-producao.js` (ja no HEAD) | Cobertura do gate nao versionada junto com a implementacao | Nenhum |
| `front/tests/auth_urls.test.js` | 15.14C | URLs exatas e open redirect | `authUrls.js` | Sem regressao de seguranca no destino | Nenhum |
| `front/tests/auth_links.test.js` | 15.14C | Leitura/limpeza/erros | `authLinks.js` | Sem cobertura de token/erro | Nenhum |
| `front/tests/auth_fluxo.test.js` | 15.14C | verify/exchange/setSession, erros | `authFluxo.js` | Sem cobertura do nucleo do fluxo | Nenhum |
| `front/tests/auth_callback.test.jsx` | 15.14C | Callback, StrictMode, `next` | `CallbackAuth.jsx` | Sem cobertura de dupla troca de codigo | Nenhum |
| `front/tests/auth_redefinir.test.jsx` | 15.14C | Senha curta/diferente/sucesso/erro | `RedefinirSenha.jsx` | Sem cobertura de `updateUser` | Nenhum |
| `front/tests/auth_login.test.jsx` | 15.14C | Login e recuperacao genérica | `Login.jsx` | Sem cobertura de enumeracao de contas | Nenhum |
| `front/tests/auth_rotas.test.jsx` | 15.14C | Rotas publicas/privadas, gate | `App.jsx` | Sem cobertura do gate | Nenhum |

**Composicao de B:** `gerar-404.mjs` + `rotas.test.js` + `validar-producao.test.js` + 7 testes de autenticacao = 10 arquivos.

### 1.3 Categoria C — documentacao e melhorias (28 arquivos)

Todos os itens abaixo sao documentacao versionada do repositorio **privado de desenvolvimento**. Nenhum entra no bundle `dist/`, logo nao afetam o site publicado. Inclui-los melhora a rastreabilidade; nao inclui-los nao quebra nada.

| Arquivo | Fase | Finalidade | Dependencias | Se nao incluir | Risco ao incluir |
|---|---|---|---|---|---|
| `docs/DEPLOY_REMOTO.md` | 15.4A/15.8 | Esclarece que o push vai para o dev, nao para o publico | nenhuma | Guia de push permanece com remote antigo | Nenhum |
| `docs/DEPLOY_PAGES.md` | 15.5 | Procedimento completo de Pages, variaveis e rollback | nenhuma | Procedimento so existe em relatorios | Nenhum |
| `docs/DIARIO_DE_BORDO.md` | 14 a 15.16 | Historico/decisoes (1162 linhas novas) | nenhuma | Perde-se o "por que" das decisoes | Revisar antes: historical longo |
| `docs/RELATORIO_FASE13_1_SANITIZACAO_FINAL.md` | 14.1 | Correcao documental de contagens de CNPJ/token | nenhuma | Relatorio com numeros antigos | Nenhum |
| `front/README.md` | 15.5 | Link para `DEPLOY_PAGES.md` e secao Publicacao | `DEPLOY_PAGES.md` | README sem orientacao de deploy | Nenhum |
| `docs/RELATORIO_FASE14_1_FECHAMENTO_RESSALVAS.md` | 14.1 | Fechamento de ressalvas operacionais | nenhuma | — | Nenhum |
| `docs/RELATORIO_FASE14_2_DIAGNOSTICO_GENERALIZACAO.md` | 14.2 | Diagnostico do cadastro de unidades | nenhuma | — | Nenhum |
| `docs/RELATORIO_FASE14_AUDITORIA_INDEPENDENTE_FINAL.md` | 14 | Auditoria final do candidato sanitizado | nenhuma | — | Nenhum |
| `docs/RELATORIO_FASE15_PREPARACAO_GITHUB_PAGES.md` | 15 | Preparacao final do Pages | nenhuma | — | Nenhum |
| `docs/RELATORIO_FASE15_1_PREPARACAO_PUBLICACAO.md` | 15.1 | Contencao e preparacao | nenhuma | — | Nenhum |
| `docs/RELATORIO_FASE15_2_IMPLEMENTACAO_LOCAL.md` | 15.2 | Ajustes locais para Pages | nenhuma | — | Nenhum |
| `docs/RELATORIO_FASE15_3_CONTENCAO_REMOTA.md` | 15.3 | Contencao do repo exposto | nenhuma | — | Nenhum |
| `docs/RELATORIO_FASE15_4A_RENOMEACAO.md` | 15.4A | Renomeacao controlada (bloqueada) | nenhuma | — | Nenhum |
| `docs/RELATORIO_FASE15_4B_CRIACAO_PRODUCAO.md` | 15.4B | Criacao do repo publico | nenhuma | — | Nenhum |
| `docs/RELATORIO_FASE15_5_PREPARACAO_PAGES.md` | 15.5 | Preparacao da publicacao | nenhuma | — | Nenhum |
| `docs/RELATORIO_FASE15_6_VALIDACAO_WORKFLOW.md` | 15.6 | Protecao do workflow | nenhuma | — | Nenhum |
| `docs/RELATORIO_FASE15_7_CRIACAO_DEV.md` | 15.7 | Criacao do repo dev | nenhuma | — | Nenhum |
| `docs/RELATORIO_FASE15_8_TRANSFERENCIA_DEV.md` | 15.8 | Transferencia para o dev | nenhuma | — | Nenhum |
| `docs/RELATORIO_FASE15_9_AUTENTICACAO_DEPLOY.md` | 15.9 | Autenticacao de deploy | nenhuma | — | Nenhum |
| `docs/RELATORIO_FASE15_10_DIVERGENCIA_WORKFLOW.md` | 15.10 | Divergencia local/remota | nenhuma | — | Nenhum |
| `docs/RELATORIO_FASE15_11_SYNC_WORKFLOW.md` | 15.11 | Sync minima do workflow | nenhuma | — | Nenhum |
| `docs/RELATORIO_FASE15_12_CONFIGURACAO_SECRETS.md` | 15.12 | Configuracao de secrets/variables | nenhuma | — | Nenhum |
| `docs/RELATORIO_FASE15_13_AUDITORIA_SEGURANCA_SUPABASE.md` | 15.13 | Auditoria de seguranca | nenhuma | — | Nenhum |
| `docs/RELATORIO_FASE15_14A_AUDITORIA_AUTH.md` | 15.14A | Auditoria de Auth | nenhuma | — | Nenhum |
| `docs/RELATORIO_FASE15_14B_PREPARACAO_AUTH.md` | 15.14B | Plano de Auth | nenhuma | — | Nenhum |
| `docs/RELATORIO_FASE15_14C_IMPLEMENTACAO_AUTH.md` | 15.14C | Ficha tecnica da implementacao | nenhuma | Menos rastreabilidade | Nenhum |
| `docs/RELATORIO_FASE15_14D_CONFIGURACAO_AUTH.md` | 15.14D | Templates e configuracao manual pendente | nenhuma | Instrucoes de painel se perdem do repo | Nenhum |
| `docs/RELATORIO_FASE15_15_AUDITORIA_SINCRONIZACAO.md` | 15.15 | Auditoria pre-sync (49o arquivo) | nenhuma | — | Nenhum |

### 1.4 Categoria D — nao deve ser publicado

**No repositorio dev: nenhum arquivo.** Todos sao codigo-fonte ou documentacao higienizada, e o destino da sincronizacao e privado.

**Se o destino fosse o repositorio publico (o que nao e o plano): os 28 arquivos da categoria C**, pois contêm historico operacional, nomes de secrets, procedimentos de deploy e endpoints internos. O workflow publica **somente** `front/dist/` — documentacao nunca vai para o site.

**49o arquivo:** `docs/RELATORIO_FASE15_16_ESCOPO_PUBLICACAO.md` (este relatorio) tambem e C.

---

## 2. Analise especial

### 2.1 Renomeacao para minusculas

**Ja esta no HEAD.** Evidencia:

```text
git show HEAD:front/src/lib/rotas.js        -> export const REPO = 'anperez_condominios'
git show HEAD:front/vite.config.js          -> const REPO = 'anperez_condominios'
git show HEAD:front/tests/rotas.test.js     -> expect(REPO).toBe('Anperez_condominios')
```

Ou seja: codigo e build ja usam o prefixo correto `/anperez_condominios/`; **o teste e que ficou desatualizado** e falha no HEAD. O arquivo pendente `front/tests/rotas.test.js` corrige essa divergencia. Ele nao muda o build nem o caminho publicado — apenas alinha a suíte. Por isso e B, nao A.

### 2.2 Fases 14 e 15

As fases 14/15.1-15.13 produziram quase exclusivamente documentacao e configuracao remota (repo dev, secrets, workflow). O workflow `.github/workflows/publicar.yml` **ja esta commitado no HEAD** e e identico ao remoto — nao faz parte dos 48 pendentes. O unico codigo pendente dessas fases e `front/tests/validar-producao.test.js` (15.6) e a correcao de `rotas.test.js` (15.4A).

### 2.3 FASE 15.14C

E o unico bloco de codigo funcional pendente: 11 arquivos A + 8 arquivos de teste B + `gerar-404.mjs` (B). Representa 11 dos 12 itens do escopo minimo funcional (o 12o e o proprio `gerar-404.mjs`, que ja existe no HEAD).

### 2.4 Templates e fluxo de autenticacao

Os templates de e-mail **nao sao arquivos do repositorio**: moram no painel do Supabase e foram entregues no `RELATORIO_FASE15_14D.md` (categoria C). O codigo correspondente (A) aceita `token_hash` + `type` via `verifyOtp`, `code` via PKCE e tokens no fragmento via `setSession`. Nada nos templates depende de arquivo pendente alem dos proprios A.

### 2.5 Compatibilidade com GitHub Pages

- `base` do Vite e `BASENAME` do Router: ja no HEAD, minúsculos.
- `404.html`: gerado por `gerar-404.mjs` no `closeBundle`; o build local produz copia identica ao `index.html` (SHA `DD844759...`).
- O repositorio publico esta **vazio** (Fase 15.15), com Pages em `workflow` / `main /`. Isso e independente do escopo de arquivos: publicar qualquer conjunto resolvera o 404.

### 2.6 Configuracao e validacao de producao

- `scripts/verifica-front.mjs`, `scripts/validar-producao.js` e `.github/workflows/publicar.yml`: ja no HEAD.
- `front/tests/validar-producao.test.js`: pendente, B.
- `front/README.md`, `docs/DEPLOY_PAGES.md`: pendentes, C.
- Os nomes de Variable/Secret estao corretos no workflow e confirmados no dev (Fase 15.15); valores nao foram lidos.

---

## 3. Escopo minimo funcional

### 3.1 Conjunto minimo recomendado — 11 arquivos (categoria A)

```text
front/src/lib/authUrls.js
front/src/lib/authLinks.js
front/src/lib/authFluxo.js
front/src/hooks/useFluxoDoLink.js
front/src/pages/CallbackAuth.jsx
front/src/pages/RedefinirSenha.jsx
front/src/lib/supabaseClient.js
front/src/lib/rotas.js
front/src/App.jsx
front/src/pages/Login.jsx
front/src/styles/componentes.css
```

Atende aos 7 requisitos:

| Requisito | Como e atendido |
|---|---|
| 1. Abrir pelo Pages | HEAD ja tem base/404; `index.html` com `/anperez_condominios/assets/` |
| 2. Tela de login | `Login.jsx` + CSS (A); rota publica ja no HEAD |
| 3. Conectar ao Supabase | `supabaseClient.js` (A) com URL/anon key do workflow; sem service_role |
| 4. Callback | `CallbackAuth.jsx` + `App.jsx` + `rotas.js` + `authUrls/Links/Fluxo/hook` (A) |
| 5. Recuperacao/redefinicao | `Login.jsx` + `RedefinirSenha.jsx` + `authFluxo.js` (A) |
| 6. Caminho `/anperez_condominios/` | ja no HEAD (`vite.config.js` e `rotas.js`); `authUrls.js` nao duplica o prefixo |
| 7. Sem credenciais privilegiadas | nenhum arquivo A introduz service_role/sb_secret; `check:segredos` OK |

### 3.2 Conjunto minimo "saudavel" — 21 arquivos (A + B)

Adiciona `gerar-404.mjs` e os 9 testes que mantem a suíte verde e registram as regressoes de seguranca. **Recomendado**: sem `rotas.test.js`, a suíte remote falha; sem os testes de auth, perde-se a evidencia automatizada dos fluxos que estao sendo publicados. O custo e zero para o bundle (arquivos de teste nao entram no build).

### 3.3 Conjunto completo recomendado — 49 arquivos (A + B + C)

Inclui toda a documentacao. **Recomendado quando o destino for o repo dev privado**, pois mantem o historico de decisoes junto ao codigo. Nao altera o site publicado.

**D = nenhum arquivo** neste destino.

---

## 4. Validacao (evidencias re-executadas nesta fase)

| Verificacao | Resultado |
|---|---|
| `npm test` | **20 arquivos, 202 testes aprovados** — nenhuma falha |
| `npm run check:ambiente` | **OK** — base/basename, rotas, ausencia de segredos |
| `npm run check:segredos` | **OK** |
| `npm run check:producao` | **OK com valores SINTETICOS**; nenhum secret real lido |
| `npm run build` | **OK** — `404.html` gerado (1199 bytes, copia do `index.html`) |
| `dist/index.html` e `dist/404.html` | SHA-256 identicos: `DD844759D962504BB4A8D2D07E0C6B8623AC0D3BC98610ECE40866433748277E` |
| Prefixo no `dist` | `/anperez_condominios/assets/`; nenhuma ocorrencia de caixa errada |
| `service_role` / `sb_secret_` / JWT real em `front/src` e `front/dist` | **0** ocorrencias com valores reais; apenas comentarios de advertencia e regexes dos validadores |
| Dados privados do condominio | 0 CPF-formatados nos docs; e-mails presentes sao sinteticos (`@test`, `@email.com`) conforme auditoria da FASE 13.1 |
| `.env.local` na worktree | **ausente** (nunca lido) |
| Workflow | `.github/workflows/publicar.yml` no HEAD, identico ao remoto (`0db977be...`); nao pendente; nao executado |
| Compatibilidade com o workflow | artefato atende a todos os `test -f`/`grep`/`cmp` da etapa "Verificar artefato" |

Falhas preexistentes (nao introduzidas): erro de lint `vi` em `tests/api.test.js`, aviso de fast-refresh em `SessaoContexto.jsx` e `check:segredos` sem ser gate real. Nao foram corrigidas nesta fase.

---

## 5. Riscos

| ID | Risco | Mitigacao |
|---|---|---|
| E-01 | Sincronizar só os 11 arquivos A deixa `rotas.test.js` desatualizado no remoto (teste falha no HEAD) | Incluir os arquivos B, no minimo `rotas.test.js` |
| E-02 | `git add .` incluiria 49 arquivos sem revisao | Usar `git add` por arquivo, com a lista da secao 3 |
| E-03 | Valores de Variable/Secret nao validados nesta fase (restricao) | O proprio `check:producao` do workflow valida no disparo |
| E-04 | Workflow nao roda `npm test`/`lint`; comentario sobre PD-05 desatualizado | Medida futura com autorizacao; nao bloqueia a publicacao |
| E-05 | Repo publico vazio e unico run falho por secrets vazios na epoca | Acompanhar o proximo run; nao publicar manualmente |
| E-06 | Documentacao operacional no repo dev | Destino e privado; se mudar para publico, categoria C vira D |
| E-07 | Templates de e-mail dependem de configuracao manual no Supabase | RELATORIO 15.14D (C) contem os modelos; nao é bloqueio para o build |

---

## 6. Plano de sincronizacao (NAO EXECUTADO)

1. **Escolher o conjunto**: recomendado o **completo (49 arquivos)** para o repo dev privado; se o objetivo for estritamente o site, o **minimo saudavel (21 arquivos)**.
2. Revisar `git diff` e, apos o `add`, `git diff --cached`.
3. `git add` por arquivo, nunca `git add .`.
4. Commit local com mensagem descritiva (ex.: `auth: callback, convite e recuperacao com token_hash; alinha testes e documentacao de deploy`).
5. `git push origin main` para `andreperez27/anperez_condominios_dev` — somente com autorizacao expressa.
6. Acompanhar o workflow; se falhar, inspecionar o novo run sem ler valores de secrets.
7. Apos publicar: validar raiz do site e `/redefinir-senha` sem token, e so depois executar os testes reais de e-mail da FASE 15.14D.

---

## 7. Parecer final

**APROVADA COM RESSALVAS.**

A analise individual dos 48 arquivos mostra que apenas **11 sao obrigatorios** para o build/funcionalidade, **10 sao dependencias tecnicas** (principalmente testes que evitam regressao e o teste de rotas desatualizado no HEAD) e **28 sao documentacao** do repo privado. Nenhum arquivo deve ser excluido por seguranca neste destino.

O conjunto minimo funcional atende aos 7 requisitos, e todos os testes/build/gates passaram no estado local. As ressalvas sao: escopo final ainda depende de decisao do administrador, valores de secrets nao foram validados (restricao), o teste de rotas do HEAD esta desatualizado e o workflow nao executa `npm test`/`lint`.

**Nada foi alterado nesta fase. Aguardo autorizacao expressa para qualquer sincronizacao ou publicacao.**
