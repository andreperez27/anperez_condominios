# FASE 15.1 — Contenção da exposição e preparação da publicação

**Data:** 19/11/2026
**Natureza:** diagnóstico, preparação e documentação. **Nenhuma implementação, nenhuma operação remota.**
**Objeto:** `%TEMP%\opencode\higienizacao\fase13_1_sanitizacao` (cópia sanitizada aprovada)
**Antecedente:** FASE 15 — `docs/RELATORIO_FASE15_PREPARACAO_GITHUB_PAGES.md`

---

## 0. Estado e limites desta fase

| Item | Valor |
|---|---|
| HEAD | `85f8dd5022c43331f28f45fad116d93d3cae248e` |
| Árvore do HEAD | `d455cf9993c58b84b79ccbdec69b6f18bb3e70eb` |
| Commits / arquivos rastreados | 50 / 238 |
| Remotos configurados | **0** |
| Staging | vazio |
| `git fsck --full --strict` | limpo |
| Backups | 9 arquivos em `fase13_1_backups/`, íntegros (`FECHAMENTO.txt`) |
| Alterações pendentes | somente documentação das FASES 13.1, 14, 14.1, 14.2, 15 e 15.1 (sem commit) |

Nesta fase **não** houve: consulta à API do GitHub, requisição HTTP a qualquer site, push, force push, criação/renomeação de repositório, mudança de visibilidade, Pages, migration, SQL remoto, edição de código, teste ou `.gitignore`. As consultas remotas citadas são **evidências já coletadas na FASE 15**, replicadas aqui apenas como referência. A simulação de Pages descrita na §7 foi executada **localmente**, em `%TEMP%\opencode\fase15_1_sim`, sobre uma cópia do `dist/` com o prefixo reescrito — nenhum arquivo do repositório sanitizado foi tocado.

O objetivo é entregar o planejamento e a **lista exata de arquivos** para autorização. O desenvolvimento das funcionalidades só começa depois que este gate for liberado.

---

## 1. Plano de contenção do B-01

### 1.1 O que é o B-01

O repositório remoto `andreperez27/anperez_condominios` está **público**, com 5 commits de 14/11/2026, anterior à sanitização final. O Pages desse repositório serve um *landing* Jekyll a partir da raiz, e arquivos como `docs/MODELO_DADOS.md`, `docs/DIARIO_DE_BORDO.md`, `supabase/seed.sql` e `AGENTS.md` respondem HTTP 200 publicamente (medição da FASE 15). A FASE 7 já registrou que esse snapshot contém identidade do condomínio e referências reais de unidade/documento.

A cópia sanitizada de 50 commits **nunca foi enviada**. O repositório remoto e o local são histórias diferentes, sem ancestral comum.

### 1.2 Princípio

**Conter sem apagar.** Renomear e tornar privado interrompe novas descobertas, mas **não desfaz** o que já foi baixado, indexado ou copiado. A contenção é uma mitigação, não uma remediação.

### 1.3 Ações propostas (todas dependentes de autorização)

| # | Ação | Efeito | Cuidado |
|---|---|---|---|
| C1 | Congelar o repositório antigo: nenhum push, nenhuma config remota | Impede que a cópia sanitizada seja enviada por engano | Já respeitado: 0 remotos na cópia local |
| C2 | Renomear `anperez_condominios` → `anperez_condominios_arquivo` | Libera o nome original para o repositório público de artefato | GitHub mantém redirecionamento da URL antiga por algum tempo; confirmar disponibilidade do nome antes de criar o novo repo |
| C3 | Alterar visibilidade do renomeado para **Private** | Remove o acesso público ao snapshot antigo | Em conta Free, Pages de repo privado deixa de funcionar — é o desejado aqui. Forks existentes **permanecem públicos**; caches/API/raw podem manter SHAs acessíveis |
| C4 | Desativar explicitamente o Pages do repositório arquivado | Evita que o landing continue no ar durante a transição | Conferir `html_url` antes e depois |
| C5 | Opcional: marcar o repositório arquivado como *Archived* (somente leitura) | Sinaliza que é evidência, não projeto ativo | É reversível; **não** é exclusão |
| C6 | Abrir pedido de purge ao suporte do GitHub para os SHAs antigos | Tenta remover cópias em cache/API | Não alcança forks, clones, indexadores nem caches de terceiros — registrar o residual |
| C7 | Publicar o novo repositório público contendo **somente** `dist/` | Substitui o landing pelo app sem expor fonte nem histórico | Ver §4 e §8 |
| C8 | Registrar em documento interno: data/hora, SHAs antigos e novos, capturas das configurações | Rastreabilidade do incidente | Guardar fora do repositório público |

### 1.4 Consequências avaliadas

- **Renomear:** muda a URL do Pages do repositório antigo; links externos para `.../anperez_condominios/` podem seguir redirecionando para `.../anperez_condominios_arquivo/` durante a transição. Por isso o novo repositório público deve ser criado **depois** da liberação do nome e a URL final validada no ar.
- **Tornar privado:** colaboradores atuais mantêm acesso; o histórico de 5 commits fica preservado, não apagado; forks não são afetados; o Pages é desativado em planos Free.
- **Arquivar:** somente leitura, reversível; não apaga nada; não substitui a mudança de visibilidade.
- **Não apagar:** atende à diretriz de preservar repositório original, backups, histórico aprovado e evidências.

---

## 2. Estratégia dos dois repositórios

### 2.1 Arrijo recomendado — dois repositórios funcionais + um arquivo de contenção

| Repositório | Visibilidade | Conteúdo | Papel |
|---|---|---|---|
| `anperez_condominios_arquivo` (renomeado do atual) | **privado** | 5 commits originais de 14/11, intactos | contenção do B-01 e evidência |
| `anperez_condominios_dev` (novo) | **privado** | 50 commits sanitizados, fonte, testes, workflow | desenvolvimento e histórico aprovado |
| `anperez_condominios` (novo) | **público** | somente `dist/` + `.nojekyll`, commit inicial | publicação (Pages em `main:/`) |

O par funcional é **dev (privado) → público (artefato)**. O repositório arquivado não participa do fluxo; existe apenas para não descartar evidência.

Fluxo:

```
cópia sanitizada (local)
   │  push inicial, sem force
   ▼
anperez_condominios_dev  (privado)  ← Variables + Secrets + workflow
   │  npm ci → build → dist/
   │  push do artefato com PAT de escopo único
   ▼
anperez_condominios  (público)  ← Pages em main:/
   │
   ▼
https://andreperez27.github.io/anperez_condominios/
```

### 2.2 Alternativa com apenas dois repositórios físicos

Usar o próprio repositório renomeado como repositório de desenvolvimento: criar nele um novo branch `sanitizado` com os 50 commits locais e definir esse branch como padrão, mantendo os 5 commits antigos em `arquivo-2026-11-14`. **Não é necessário force push**, porque o histórico novo é enviado para um branch novo, sem ancestral comum com o antigo.

Vantagem: dois repos no total. Desvantagem: o repo privado passa a concentrar o histórico ruim e o bom, o que dificulta auditorias futuras e aumenta o risco de alguém publicar o branch errado. **Recomendo o arrijo da §2.1.**

### 2.3 Regras de separação

1. O `origin` do repositório de desenvolvimento **nunca** deve apontar para o repositório público.
2. O repositório público não precisa de workflow, segredos, Actions nem de qualquer arquivo além do artefato — recomenda-se desativar Actions nele.
3. O token de publicação (PAT) deve ter escopo de **conteúdo de um único repositório**, validade curta e ser rotacionável.
4. Antes de cada push, conferir `git remote -v` no repo de dev e a lista de arquivos do repo público.

---

## 3. Arquivos que precisam ser alterados

**Nenhum foi alterado nesta fase.** Esta é a lista exata submetida à autorização.

### 3.1 Obrigatórios — corrigem o bloqueio P0 B-02

| Arquivo | Alteração |
|---|---|
| `front/vite.config.js` | Linha 14: `const REPO = 'anperez_condominios'`. Linha 11 do comentário: `/anperez_condominios/`. Nada mais. |
| `front/src/lib/rotas.js` | Linha 17: `export const REPO = 'anperez_condominios'`. O `BASENAME` já deriva da constante, então não muda. |
| `front/tests/rotas.test.js` | Linha 6: `expect(REPO).toBe('anperez_condominios')`. Sem isso, o teste quebrou após a correção. |

### 3.2 Novos — necessários para o deploy

| Arquivo | Alteração |
|---|---|
| `front/public/.nojekyll` | Arquivo vazio. O Vite copia `public/` para `dist/`, então o `.nojekyll` chega ao artefato sem passo extra no workflow. |
| `.github/workflows/publicar.yml` | **No repositório privado de dev**, não no público. Conteúdo proposto na §6. |
| `docs/DEPLOY_PAGES.md` | Novo: procedimento de publicação, validação e rollback (§7 a §9), com comandos copiáveis e o campo "último bom". |

### 3.3 Documentação — alinhar ao modelo de dois repositórios

| Arquivo | Alteração |
|---|---|
| `docs/DEPLOY_REMOTE.md` | §6.1 e §6.2: o remote é o repositório **privado de desenvolvimento**, não o público; URL em minúsculas; acrescentar link para `DEPLOY_PAGES.md`. |
| `front/README.md` | Acrescentar link para `docs/DEPLOY_PAGES.md` e a URL final do app. |

### 3.4 Opcionais / adiados — **não executar agora**

| Arquivo | Motivo |
|---|---|
| `front/tests/404.test.js` |Strings com a caixa antiga. Alinhar quando PD-05 for resolvido (o shebang de `gerar-404.mjs` já quebra a suíte hoje). |
| `front/scripts/gerar-404.mjs` | Comentários com `/Anperez_condominios`; cosmético. |
| `front/.env.example` | Já contém apenas as duas variáveis permitidas. Nenhuma mudança necessária. |
| `front/scripts/verifica-front.mjs` | Continua exigindo a constante `REPO`; funciona com o valor minúsculo. Melhoria para derivar de `import.meta.env.BASE_URL` fica para depois do primeiro deploy. |

### 3.5 Fora do Git / configuração remota (também dependem de autorização)

- `front/.env.production.local` na cópia isolada (URL + anon key do projeto hospedado) — apenas para build local de validação; **nunca versionar**.
- GitHub: renomear/visibilidade/Pages do repo antigo; criar os dois repositórios; Variables e Secrets; token de publicação.
- Supabase: Site URL e redirect URLs.

### 3.6 Explicitamente **não** alterar

Migrations, `supabase/seed.sql`, bootstrap, `.gitignore`, pendências PD-01 a PD-06, logo, histórico Git, backups e repositório original.

---

## 4. Configuração de produção

| Item | Estado | Ajuste necessário |
|---|---|---|
| `base` do Vite (produção) | `/Anperez_condominios/` | `/anperez_condominios/` |
| `BASENAME` do Router | `/Anperez_condominios` | passa a `/anperez_condominios` automaticamente |
| `index.html` gerado | 8 referências absolutas com caixa errada | regenerar com a caixa correta |
| `404.html` | cópia byte a byte do `index.html` (SHA `1853A750…`) | preservar a igualdade após o rebuild |
| Assets no HTML | absolutos (`/<repo>/assets/...`) | já correto; é o que garante deep links |
| `.nojekyll` | ausente no `dist/` | adicionar em `front/public/` |
| Manifesto PWA | `start_url`/`scope` = `./` | já correto para subdiretório |
| Service worker | nenhum | não bloqueia; atualização depende do CDN |
| Runtime | Node v24.16.0, npm 11.17.0, Vite 8.3.8 | fixar Node 24 no workflow (`engines: >=20`) |
| Instalação | `node_modules` da cópia é junction; `npm ci --dry-run` apontou 234 pacotes divergentes | usar **`npm ci`** em runner limpo |
| Artefato | 16 arquivos, 2.269.244 bytes; `logo.png` sozinho tem 1.678.452 bytes (74%) | inspecionar o logo antes de publicar |
| Variáveis de build | ausentes na cópia isolada | injetar no passo de build do workflow |

Regras de variáveis:

- `VITE_SUPABASE_URL` → **Repository Variable** do repo dev (é uma URL pública).
- `VITE_SUPABASE_ANON_KEY` → **Repository Secret** do repo dev (a chave é pública por natureza, mas secret evita vazamento em logs; ela acaba embutida no bundle — a proteção é RLS).
- **Nunca**: `service_role`, `SUPABASE_ACCESS_TOKEN`, `DATABASE_URL`, senha, `PAT` de publicação em qualquer variável `VITE_*`.
- O PAT de publicação fica apenas como secret do repo dev e não aparece no artefato.

---

## 5. Estratégia Supabase

### 5.1 Dados do projeto

| Item | Valor / ação |
|---|---|
| Project ref | `aejuoiwxzzsxmhhizwau` |
| URL | `https://aejuoiwxzzsxmhhizwau.supabase.co` |
| Anon key | obter em Dashboard → Settings → API → Project API keys; guardar como secret do repo dev |
| Service role | **nunca** no front, nunca em `VITE_*`, nunca no bundle |
| Site URL | `https://andreperez27.github.io/anperez_condominios/` |
| Redirect URLs | `https://andreperez27.github.io/anperez_condominios/**`; manter `http://127.0.0.1:3000/**` para desenvolvimento |
| CORS | confirmar que a origem `https://andreperez27.github.io` é aceita (preflight no ar) |

### 5.2 Compatibilidade com o domínio do Pages

O cliente usa `persistSession: true`, `autoRefreshToken: true` e `detectSessionInUrl: false`. O login é `signInWithPassword` — **não** há fluxo de callback OAuth nem link mágico. Portanto a troca de domínio local → Pages não depende de callback de autenticação; mesmo assim, Site URL e redirects devem ser atualizados para não quebrar e-mails, convites e futuros fluxos. O `docs/DEPLOY_REMOTO.md` §7.1 também exige cadastro público desativado, confirmação de e-mail, senha mínima de 12 caracteres e JWT de 3600 s — conferir no painel.

### 5.3 RLS — verificação local limitada

Verificação **somente leitura**, restrita ao necessário para responder ao item "Políticas RLS" da FASE 15.1; não é uma nova auditoria:

- `enable row level security`: 46 ocorrências nas migrations.
- `revoke all on table ... from public/anon/authenticated`: 18 arquivos.
- `revoke all on function ...`: 14 arquivos.
- 13 funções `SECURITY DEFINER`, todas com `set search_path`.
- **Divergência observada:** não encontrei `FORCE ROW LEVEL SECURITY` efetivo nas migrations — apenas menções em comentários (`20261111001200_fase0_papeis_rls_grants.sql`, linhas 31/33), enquanto o `AGENTS.md` exige FORCE RLS em tabelas de negócio. Registrar como **pendência de backend (PD-14)**. Não bloqueia o deploy do artefato estático e **não reabre** a FASE 14.2.
- Nenhuma migration, seed ou SQL foi aplicado ao remoto; `supabase/config.toml` continua com `site_url = "http://127.0.0.1:3000"` (configuração local) e `project_id = "anperez_condominios"` (identificador de container, não o project ref).

---

## 6. Workflow proposto

Arquivo: `.github/workflows/publicar.yml` no **repositório privado de dev**. Não publicar este arquivo no repositório do site.

```yaml
name: Publicar site

on:
  push:
    branches: [main]
  workflow_dispatch:

permissions:
  contents: read

jobs:
  publicar:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - uses: actions/setup-node@v4
        with:
          node-version: 24
          cache: npm
          cache-dependency-path: front/package-lock.json

      - name: Instalar e compilar
        working-directory: front
        env:
          VITE_SUPABASE_URL: ${{ vars.VITE_SUPABASE_URL }}
          VITE_SUPABASE_ANON_KEY: ${{ secrets.VITE_SUPABASE_ANON_KEY }}
        run: |
          npm ci
          npm run build

      - name: Conferir artefato
        working-directory: front
        run: |
          npm run check:segredos
          grep -q '/anperez_condominios/assets/' dist/index.html
          if grep -q '/Anperez_condominios/' dist/index.html; then
            echo 'ERRO: base com caixa errada'; exit 1
          fi
          cmp -s dist/index.html dist/404.html || { echo 'ERRO: 404 divergente'; exit 1; }
          if find dist -type f \( -name '*.sql' -o -name '*.md' -o -name '*.csv' \
              -o -name '*.xlsx' -o -name '*.pdf' -o -name '.env*' \) | grep -q .; then
            echo 'ERRO: arquivo indevido no dist'; exit 1
          fi

      - name: Baixar repositório publico
        uses: actions/checkout@v4
        with:
          repository: andreperez27/anperez_condominios
          token: ${{ secrets.PAGES_DEPLOY_TOKEN }}
          path: site
          clean: true

      - name: Substituir conteudo por dist/
        run: |
          find site -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
          cp -a front/dist/. site/
          test -f site/.nojekyll

      - name: Commit e push
        run: |
          git -C site add -A
          if git -C site diff --cached --quiet; then
            echo 'Sem alteracoes no artefato'
            exit 0
          fi
          git -C site -c user.name='github-actions[bot]' \
                     -c user.email='41898282+github-actions[bot]@users.noreply.github.com' \
                     commit -m "Publicar build $GITHUB_SHA"
          git -C site push origin HEAD:main
```

Observações:

- `GITHUB_TOKEN` do repo dev **não** consegue gravar em outro repositório; por isso o PAT `PAGES_DEPLOY_TOKEN`.
- `permissions: contents: read` é o mínimo no repo dev; o PAT é o único credential com escrita, e só no repo público.
- O repositório público não executa workflow nenhum — recomenda-se desativar Actions nele.
- Alternativa mais simples, se não quiser PAT: build local em cópia isolada e push manual do `dist/`. Nesse caso não há Variables/Secrets em Actions e o procedimento da §8 vira uma sequência de comandos locais.
- Não incluir gates de `npm test` / `npm run lint` enquanto PD-05 e o erro do ESLint não forem corrigidos.

---

## 7. Testes de validação

### 7.1 Evidência já obtida nesta fase — simulação local do Pages

Copiei o `dist/` para `%TEMP%\opencode\fase15_1_sim\site`, reescrevi o prefixo para minúsculo e servi o conteúdo com um servidor HTTP local que reproduz a regra do Pages (sobe `index.html` para diretórios; entrega `404.html` com status 404 para caminhos desconhecidos). Resultado:

| Requisição | Status | Conteúdo |
|---|---|---|
| `/anperez_condominios/` | 200 | app, assets minúsculos |
| `/anperez_condominios/index.html` | 200 | app |
| `/anperez_condominios/404.html` | 200 | app |
| `/anperez_condominios/favicon.svg`, `manifest.webmanifest`, asset JS | 200 | ok |
| `/anperez_condominios/controle/conciliacao` | 404 | `404.html` com app e assets minúsculos |
| `/anperez_condominios/login` | 404 | idem |
| `/Anperez_condominios/` (caixa errada) | 404 | sem app |

Conclusão: **o mecanismo estático está correto** — com o prefixo minúsculo, a raiz e todos os assets carregam e os deep links recebem o HTML do app com caminhos absolutos válidos. O que a simulação **não** prova é a renderização final pelo React Router; isso depende do navegador e entra no checklist pós-deploy. Confirmado também que, com a caixa errada, não há app algum.

### 7.2 Antes do deploy

- [ ] `npm ci` em diretório limpo (sem junction) e Node 24.
- [ ] Build com as duas variáveis de produção injetadas.
- [ ] `REPO = 'anperez_condominios'` nos dois arquivos e no teste; nenhuma ocorrência de `Anperez_condominios` em `front/vite.config.js`, `front/src/lib/rotas.js`, `front/tests/rotas.test.js` ou no HTML gerado.
- [ ] `check:ambiente` e `check:segredos` verdes.
- [ ] `index.html` e `404.html` idênticos (SHA-256), com referências minúsculas.
- [ ] Varredura do `dist/`: 0 JWT, 0 `service_role`, 0 project ref, 0 `.sql/.md/.csv/.xlsx/.pdf`, 0 `.env`, 0 dado de unidade.
- [ ] `.nojekyll` presente.
- [ ] Inspeção humana do `logo.png` (1,67 MB, 74% do artefato).
- [ ] SHA-256 do artefato registrado no diário.

### 7.3 Depois do deploy

- [ ] `https://andreperez27.github.io/anperez_condominios/` mostra o app, não o Jekyll.
- [ ] Todos os assets retornam 200; nenhuma requisição ao caminho com maiúscula.
- [ ] Recarga direta de `/controle/conciliacao`, `/pendencias` e `/login` renderiza a tela correta.
- [ ] Rota inexistente mostra a tela "em desenvolvimento" sem página em branco.
- [ ] Login com usuário do Supabase hospedado; sessão persiste após recarregar.
- [ ] Alternância de condomínio e papéis; leitor barrado em granularidade e tabelas de detalhe.
- [ ] `manifest.webmanifest`, favicon e PWA respondem no subdiretório.
- [ ] Console sem erros inesperados; Auth/CORS sem 401 de origem.
- [ ] Teste em navegador novo (cache do CDN) e SHA do commit anotado como "último bom".

---

## 8. Procedimento de publicação

Ordem sugerida; cada etapa depende da autorização e de registro prévio no diário.

1. **Gate:** autorizar a lista da §3; confirmar backups, quarentena e `G:\Anperez_Condominios` intactos.
2. **Código:** aplicar as três correções obrigatórias da §3.1 e criar `front/public/.nojekyll`.
3. **Build:** `npm ci` em cópia limpa + `npm run build` com as variáveis de produção. Conferir a §7.2 e guardar o SHA-256 do `index.html`.
4. **Contenção:** renomear o repositório antigo para `anperez_condominios_arquivo`, torná-lo privado, desativar o Pages e marcá-lo como arquivado (C2 a C5).
5. **Repositório dev:** criar `anperez_condominios_dev` privado e enviar os 50 commits sanitizados como push inicial — **sem force push e sem reescrita**.
6. **Repositório público:** criar `anperez_condominios` público com o nome recém-liberado; primeiro commit contendo **apenas** `dist/` + `.nojekyll`; Pages em `main:/`. Alternativamente, disparar o workflow da §6 a partir do repo dev.
7. **Supabase:** configurar Site URL, redirects e conferir cadastro desativado/senha mínima; obter a anon key e registrá-la como secret.
8. **Validar:** executar a §7.3. Se falhar, aplicar a §9 antes de qualquer anúncio.
9. **Registrar:** SHA do commit publicado como "último bom", data/hora e evidências no diário; abrir pedido de purge dos SHAs antigos (C6).
10. **Liberar desenvolvimento:** só então iniciar os ciclos curtos (funcionalidade → teste → validação → diário → commit autorizado).

Se o nome `anperez_condominios` não for liberado imediatamente após o rename, publicar provisoriamente em `andreperez27.github.io` (raiz) ou outro nome, ajustando `base`/`BASENAME`, Site URL e redirects — e migrar depois. Isso não altera a estratégia de separação.

---

## 9. Procedimento de rollback

| Situação | Ação |
|---|---|
| Build inválido ou assets 404 | Voltar ao último SHA bom do repositório de artefato (`git revert` ou `git reset --hard <sha>` + push), ou re-executar o workflow do repo dev naquele SHA; o Pages reconstrói |
| Dado indevido no artefato | Desativar Pages do repositório público imediatamente, corrigir em cópia isolada, republicar e pedir purge de cache |
| Erro de autenticação/backend | Reverter Site URL e redirects no Auth; revisar variáveis de build; **nunca** substituir anon key por service_role |
| PAT vazado ou expirado | Revogar no GitHub, emitir novo token de escopo único, atualizar o secret e re-disparar o workflow |
| Repo de artefato perdido | Recriar a partir do `dist/` arquivado na cópia isolada; nada depende do histórico do site |
| Fonte perdida | Restaurar de `fase13_1_backups/*.bundle`, `*.zip` ou `G:\Anperez_Condominios` |
| Publicação no repo errado | Parar o workflow, desativar Pages daquele repo e revisar `git remote -v` do repo dev antes de tentar de novo |
| Exposição antiga (B-01) | Não há rollback possível: mitigação é visibilidade privada + purge, com residual permanently documentado |

Todo rollback deve ser registrado no diário com SHA anterior, SHA novo e motivo.

---

## 10. Pendências que podem ser resolvidas depois

**Adiadas por determinação expressa — não tocar nesta fase:**

- **PD-01** — generalização completa do cadastro de unidades (estrutura real de 72 unidades ainda presente em fontes locais).
- **PD-02** — `.gitignore` (`!scripts/**/*.csv`).
- **PD-03** — manifesto dos ZIPs/backups.
- **PD-04** — pgTAP.
- **PD-05** — correção do teste 404 (shebang em `gerar-404.mjs`).
- **PD-06** — limpeza de objetos Git.

**Registradas na FASE 15 e mantidas:**

- **PD-07** — decidir visibilidade/estratégia dos repositórios (resolvida em princípio por este relatório, depende de autorização).
- **PD-08** — obter/injetar URL e anon key do Supabase hospedado.
- **PD-09** — criar o procedimento de deploy e executar o primeiro deploy.
- **PD-10** — ajustar Site URL/redirect URLs/CORS.
- **PD-11** — corrigir lint (`vi` em `api.test.js`) e, depois, PD-05.
- **PD-12** — inspecionar/otimizar `logo.png` e validar `npm ci` em clone limpo.
- **PD-13** — pedir purge de SHAs antigos e documentar o residual.

**Nova:**

- **PD-14** — divergência `FORCE ROW LEVEL SECURITY`: comentários nas migrations prometem, mas não há cláusula efetiva (§5.3). Pendência de backend; não bloqueia o deploy estático e não reabre a FASE 14.2.

---

## 11. Gate de autorização

Solicito autorização **expressa** para:

1. Aplicar as alterações dos itens **3.1 e 3.2** (5 arquivos: 3 edições e 2 criações locais).
2. Aplicar as alterações de documentação do item **3.3** (2 arquivos).
3. Somente **depois**: executar as etapas remotas 4 a 8 da §8, uma a uma, com registro no diário.

**Não farei** sem autorização: push, force push, criação/renomeação de repositório, mudança de visibilidade, Pages, configuração de Secrets/Variables remotas, alteração no Supabase, reescrita de histórico, exclusão de arquivos ou início da FASE 16.

---

## 12. Declaração

Nesta FASE 15.1: nenhum arquivo rastreado foi modificado; nenhum commit, remote, push ou configuração remota foi criado; nenhuma migration ou SQL foi executado; nenhuma operação remota foi realizada; os backups, a quarentena, a cópia original e o histórico aprovado permanecem intactos. As únicas escritas são este relatório e o registro no diário, ambos sem commit. O `front/dist/` permanece como artefato ignorado gerado na FASE 15.
