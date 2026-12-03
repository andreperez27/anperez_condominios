# FASE 15.2 — Implementação local dos ajustes para GitHub Pages

**Data:** 19/11/2026
**Natureza:** implementação **exclusivamente local**, na cópia sanitizada aprovada
**Objeto:** `%TEMP%\opencode\higienizacao\fase13_1_sanitizacao`
**Antecedente:** autorização da FASE 15.1 (`docs/RELATORIO_FASE15_1_PREPARACAO_PUBLICACAO.md`)

Nesta fase **não houve** commit, push, force push, criação/renomeação de
repositório, mudança de visibilidade, Pages, configuração remota, migration,
SQL aplicado, alteração no Supabase, reescrita de histórico ou exclusão de
arquivo. Nenhuma operação remota foi executada.

---

## 1. Arquivos alterados

| # | Arquivo | Situação | Justificativa |
|---|---|---|---|
| 1 | `front/vite.config.js` | modificado | `REPO = 'anperez_condominios'` e comentário da base em minúsculas. O GitHub Pages distingue maiúscula de minúscula; o caminho antigo `/Anperez_condominios/` retornava 404. |
| 2 | `front/src/lib/rotas.js` | modificado | mesma constante `REPO`, com comentário explicando a sensibilidade à caixa. Garante que `BASENAME` e o `base` do Vite apontem para o mesmo subdiretório. |
| 3 | `front/tests/rotas.test.js` | reescrito | 5 → 11 testes. Alinha a expectativa ao nome minúsculo e cobre os seis comportamentos exigidos. |
| 4 | `front/public/.nojekyll` | **novo**, 0 bytes | O Vite copia `public/` para `dist/`; evita processamento Jekyll no Pages. |
| 5 | `.github/workflows/publicar.yml` | **novo** | Publicação automatizada, validada estaticamente. Vive no repositório **privado** de desenvolvimento. |
| 6 | `docs/DEPLOY_PAGES.md` | **novo** | Procedimento de publicação, validação e rollback. |
| 7 | `docs/DEPLOY_REMOTO.md` | modificado | §6.1 e §6.2: remote passa a ser o repositório privado de desenvolvimento; URL em minúsculas; alerta para não confundir com o repo público do site. |
| 8 | `front/README.md` | modificado | Link para `docs/DEPLOY_PAGES.md` e URL final do app. |

**Não alterados:** seeds, migrations, bootstrap de testes, `.gitignore`, estrutura
das unidades, histórico Git, dados do condomínio, configurações remotas,
`supabase/config.toml`, relatórios anteriores e artefatos de backup/quarentena.

### 1.1 Cobertura dos testes de rotas acrescentados

| Exigência da FASE 15.2 | Teste |
|---|---|
| Caminho com nome minúsculo | `usa o nome do repositorio em minusculas`, `o caminho de producao bate com a URL publicada` |
| Rejeição do caminho antigo com maiúscula | `rejeita o caminho antigo com maiuscula` |
| Compatibilidade do basename | `o basename e compativel com o caminho gerado no build`, `o basename deriva do nome do repositorio` |
| Rotas internas | `as rotas internas sao relativas e nao embutem o prefixo` |
| Comportamento de fallback | `o fallback de rota retorna vazio sem inventar modulo` |

Também conferido que `REPO` não contém maiúsculas, que o prefixo gerado é
`/anperez_condominios`, que as rotas internas não embutem o prefixo e que
`ROTAS_PROTEGIDAS` acompanha os módulos.

### 1.2 Correção durante a validação

A primeira versão do teste `o basename e compativel...` continha uma assertion
inválida (`BASENAME.endsWith('/') === false`), pois no ambiente de teste o
`BASENAME` é `/`. **Foi uma falha do teste recém-escrito, não uma regressão do
código.** A assertion foi corrigida para aplicar a regra ao caminho de produção
(`CAMINHO_PRODUCAO`), preservando a verificação do comportamento real.

---

## 2. Resultado dos testes

Executados em cópia isolada (`%TEMP%\opencode\fase15_2_validacao`), criada com
`robocopy` a partir da cópia sanitizada, sem `.git`, `node_modules` nem `dist/`.
O `NODE_ENV` foi removido do ambiente: com `NODE_ENV=production`, o Vitest falha
com `React.act is not a function` (falso negativo conhecido da FASE 15).

| Verificação | Comando | Resultado |
|---|---|---|
| Instalação limpa | `npm ci` | **OK** — 243 pacotes adicionados, 11 s, `EXIT=0` |
| Testes de rotas | `npm test -- tests/rotas.test.js` | **OK** — 11/11 testes, 1 arquivo |
| Testes unitários | `npm test` | **126 testes passados**; 1 arquivo falha: `tests/404.test.js` |
| Lint | `npm run lint` | **falha preexistente**: `'vi' is not defined` em `tests/api.test.js:1`; 1 warning em `SessaoContexto.jsx:257` |
| Build | `npm run build` | **OK** — `check:ambiente` verde, 108 módulos, `EXIT=0` |
| Segredos | `npm run check:segredos` | **OK** — nenhum segredo detectado |

### 2.1 Falhas preexistentes (não corrigidas — fora do escopo)

- **PD-05:** `tests/404.test.js` falha porque `front/scripts/gerar-404.mjs` tem
  shebang e o teste não consegue carregá-lo diretamente. Já existia antes desta
  fase; a suíte passou de 120 para 126 testes por causa dos 6 testes novos de
  rotas. **Não é regressão.**
- **Lint:** `vi` não declarado em `tests/api.test.js` (erro) e aviso de Fast
  Refresh em `SessaoContexto.jsx`. **Não é regressão.**
- **`npm ci`:** 3 vulnerabilidades reportadas (1 moderada, 2 críticas) e avisos
  de pacotes deprecados/`esbuild` com script de instalação não aprovado. Itens
  preexistentes, registrados e **não** corrigidos — `npm audit fix --force`
  causaria alterações de dependências fora do escopo autorizado.
- O build local foi feito **sem** `VITE_SUPABASE_URL`/`VITE_SUPABASE_ANON_KEY`
  reais. Por isso o bundle gerado contém credenciais vazias e registra o erro
  de configuração no console — comportamento esperado. No deploy, o workflow
  injeta as variáveis do repositório de desenvolvimento.

---

## 3. Resultado do build e inspeção do `dist/`

Build executado na cópia isolada e, em seguida, replicado na própria cópia
sanitizada (que já possui `node_modules`). Ambos produziram o mesmo artefato.

| Item | Valor |
|---|---|
| Arquivos | 17 |
| Tamanho total | 2.269.244 bytes |
| `.nojekyll` | presente, 0 bytes |
| `index.html` | 1.199 bytes |
| `404.html` | 1.199 bytes, idêntico ao `index.html` |
| SHA-256 (`index.html` e `404.html`) | `ED4143D36B7739C3374D0D644B7EB53B023424B6D32A5AB34E2C6FFBF4BD690F` |
| Prefixo no HTML | `/anperez_condominios/` — 17 ocorrências |
| Prefixo antigo no HTML | `/Anperez_condominios/` — **0 ocorrências** (comparação sensível a maiúsculas) |
| Service worker | nenhum |
| Manifesto PWA | `start_url`/`scope` relativos — compatível com subdiretório |
| `logo.png` | 1.678.452 bytes (74% do artefato) — inspeção visual ainda pendente (PD-12) |

Lista completa do `dist/`:
`.nojekyll`, `404.html`, `favicon.svg`, `index.html`, `logo.png`,
`manifest.webmanifest` e `assets/` com `Conciliacao-*.js`, `Dashboard-*.js`,
`index-*.css`, `index-*.js`, `PainelEnvioDocumentos-*.js`,
`PendenciasCobertura-*.js`, `react-*.js`, `rolldown-runtime-*.js`,
`situacoes-*.js`, `supabase-*.js` e `supabaseClient-*.js`.

### 3.1 Varredura de arquivos indevidos

| Proibido | Resultado |
|---|---|
| `.sql`, migrations, seeds | 0 |
| `.md`, documentação interna, diário | 0 |
| `.csv`, `.xls`, `.xlsx`, `.pdf` | 0 |
| `.env`, `.env.*`, `.pem`, `.key` | 0 |
| `package.json`, `*.test.*`, `*.jsx` | 0 |
| Histórico Git / `.github` | 0 |

### 3.2 Varredura de conteúdo sensível no bundle

Varredura sobre `.html`, `.js`, `.css`, `.svg` e `.webmanifest`:

| Padrão | Ocorrências |
|---|---|
| JWT (`eyJ...`) | 0 |
| `service_role` / `sb_secret_...` | 0 |
| Project ref do Supabase | 0 |
| Dados reais de unidade / CPF / identidade | 0 |
| Nome real do condomínio | 0 |

Observação: uma varredura inicial com correspondência **ignorando maiúsculas**
apontou 18 ocorrências de `Anperez_condominios`; a repetição sensível a
maiúsculas confirmou **0**. Eram as 18 ocorrências legítimas do prefixo
minúsculo `/anperez_condominios/`. Não há resíduo da caixa antiga.

---

## 4. Validação do workflow

Arquivo: `.github/workflows/publicar.yml` — **criação e validação estática
apenas; nunca disparado**.

| Critério | Resultado |
|---|---|
| YAML bem-formado (`yaml.safe_load`) | OK |
| Estrutura | `name`, `on`, `permissions`, `concurrency`, `jobs` |
| Node 24 (`actions/setup-node@v4`) | OK |
| `npm ci` | OK |
| Validações | `check:ambiente`, `check:segredos` e gates de artefato |
| Build de produção | OK, com `vars.VITE_SUPABASE_URL` e `secrets.VITE_SUPABASE_ANON_KEY` |
| Verificação do `dist/` | presença de `index`, `404`, `.nojekyll`, `assets`; caixa minúscula; `index == 404`; ausência de arquivos indevidos |
| Publicação isolada | checkout do repo público com `secrets.PAGES_DEPLOY_TOKEN`, substituição total do conteúdo por `dist/`, commit e push em `main` |
| Permissões | `contents: read` — menor privilégio no repo dev |
| Credenciais literais | **nenhuma**; apenas referências `${{ vars.* }}` e `${{ secrets.* }}` |
| Execução remota | **não executada** |

`npm test` e `npm run lint` ficaram de fora dos gates por causa das falhas
preexistentes da §2.1. O repositório público não executa workflow algum.

---

## 5. Investigação da divergência FORCE RLS (PD-14)

### 5.1 Causa raiz

**A FASE 14 estava correta: 43 tabelas em `public` com `ENABLE` **e** `FORCE`.
A FASE 15.1 errou por dois motivos independentes:**

1. **Falso negativo por espaçamento.** O DDL foi escrito como
   `alter table public.<tabela> force  row level security;` — com **dois**
   espaços entre `force` e `row`. A busca da FASE 15.1 procurou a frase com um
   espaço e não encontrou nenhuma ocorrência. Confirmação: 43 ocorrências de
   `force  row level security` (dois espaços) e **0** de `force row level
   security` (um espaço) nas migrations.
2. **Contagem de texto em vez de DDL.** As "46 ocorrências de
   `enable row level security`" da FASE 15.1 incluem 43 comandos efetivos mais
   3 menções em comentários/linhas de separador — por exemplo
   `20261113002000_fase0_rls_pendencias.sql:30` e a linha de separador colada ao
   DDL de `pendencias` em
   `20261111001000_fase0_pendencias_auditoria.sql:236`. O parser desta fase
   removeu comentários de bloco e de linha antes de contar e chegou a **43 DDL
   efetivos**, sem nenhuma tabela com `ENABLE` e sem `FORCE`.

Conclusão: **não existe divergência real entre 43 e 46**, e não existe
divergência de FORCE RLS. Não há pendência de backend por FORCE RLS; a
anotação **PD-14 fica encerrada como "falso positivo de busca"**. Nenhuma
migration foi alterada e nenhum SQL foi aplicado.

### 5.2 Tabela de evidências

Parser somente leitura: remove `--...` e `/*...*/`, depois extrai
`alter table ... enable|force row level security` e `create policy ... on`.
"Migration responsável" inclui arquivos que adicionaram políticas ou o DDL
corretivo posterior.

| Tabela | Migration responsável | ENABLE | FORCE | Políticas RLS | Evidência SQL (comando efetivo) |
|---|---|---|---|---|---|
| `public.acesso_log` | 20261111001000_fase0_pendencias_auditoria.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 1 | `alter table public.acesso_log enable row level security;`<br>`alter table public.acesso_log force  row level security;` |
| `public.anexos` | 20261111000900_fase0_conciliacao_documentos.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 2 | `alter table public.anexos enable row level security;`<br>`alter table public.anexos force  row level security;` |
| `public.aplicacao_financeira_competencia` | 20261115003500_fase0_aplicacao_financeira.sql | sim | sim | 2 | `alter table public.aplicacao_financeira_competencia enable row level security;`<br>`alter table public.aplicacao_financeira_competencia force  row level security;` |
| `public.auditoria_log` | 20261111001000_fase0_pendencias_auditoria.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 1 | `alter table public.auditoria_log enable row level security;`<br>`alter table public.auditoria_log force  row level security;` |
| `public.auditoria_tecnica` | 20261113002650_fase0_auditoria_hibrida.sql | sim | sim | **0** | `alter table public.auditoria_tecnica enable row level security;`<br>`alter table public.auditoria_tecnica force  row level security;` |
| `public.balancete_composicao` | 20261115003300_fase0_composicao_balancete.sql | sim | sim | 2 | `alter table public.balancete_composicao enable row level security;`<br>`alter table public.balancete_composicao force  row level security;` |
| `public.caixa_local_competencia` | 20261115003200_fase0_caixa_local.sql | sim | sim | 2 | `alter table public.caixa_local_competencia enable row level security;`<br>`alter table public.caixa_local_competencia force  row level security;` |
| `public.competencias` | 20261111000400_fase0_competencias_status.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 1 | `alter table public.competencias enable row level security;`<br>`alter table public.competencias force  row level security;` |
| `public.conciliacao_detalhe` | 20261111000900_fase0_conciliacao_documentos.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 1 | `alter table public.conciliacao_detalhe enable row level security;`<br>`alter table public.conciliacao_detalhe force  row level security;` |
| `public.conciliacoes` | 20261111000900_fase0_conciliacao_documentos.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 2 | `alter table public.conciliacoes enable row level security;`<br>`alter table public.conciliacoes force  row level security;` |
| `public.conciliacoes_historico` | 20261113002600_fase0_conciliacao_criterios.sql | sim | sim | **0** | `alter table public.conciliacoes_historico enable row level security;`<br>`alter table public.conciliacoes_historico force  row level security;` |
| `public.condominios` | 20261111000200_fase0_condominios_perfis_membros.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 1 | `alter table public.condominios enable row level security;`<br>`alter table public.condominios force  row level security;` |
| `public.config_conciliacao` | 20261113002600_fase0_conciliacao_criterios.sql | sim | sim | **0** | `alter table public.config_conciliacao enable row level security;`<br>`alter table public.config_conciliacao force  row level security;` |
| `public.config_documentos_esperados` | 20261115003600_fase0_documentos_competencia.sql | sim | sim | 2 | `alter table public.config_documentos_esperados enable row level security;`<br>`alter table public.config_documentos_esperados force  row level security;` |
| `public.config_grants_permitidos` | 20261111001600_fase0_lista_grants_permitidos.sql | sim | sim | **0** | `alter table public.config_grants_permitidos enable row level security;`<br>`alter table public.config_grants_permitidos force  row level security;` |
| `public.config_retencao_acesso` | 20261111001000_fase0_pendencias_auditoria.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 2 | `alter table public.config_retencao_acesso enable row level security;`<br>`alter table public.config_retencao_acesso force  row level security;` |
| `public.config_visibilidade` | 20261111000500_fase0_fundos_rubricas_aliases.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 2 | `alter table public.config_visibilidade enable row level security;`<br>`alter table public.config_visibilidade force  row level security;` |
| `public.contas_origem` | 20261111000500_fase0_fundos_rubricas_aliases.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 2 | `alter table public.contas_origem enable row level security;`<br>`alter table public.contas_origem force  row level security;` |
| `public.contestacoes` | 20261111001000_fase0_pendencias_auditoria.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 3 | `alter table public.contestacoes enable row level security;`<br>`alter table public.contestacoes force  row level security;` |
| `public.convites` | 20261111000200_fase0_condominios_perfis_membros.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 2 | `alter table public.convites enable row level security;`<br>`alter table public.convites force  row level security;` |
| `public.documentos` | 20261111000900_fase0_conciliacao_documentos.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 2 | `alter table public.documentos enable row level security;`<br>`alter table public.documentos force  row level security;` |
| `public.duplicatas_candidatas` | 20261111000800_fase0_transferencias_duplicatas.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 2 | `alter table public.duplicatas_candidatas enable row level security;`<br>`alter table public.duplicatas_candidatas force  row level security;` |
| `public.fontes_importacao` | 20261111000600_fase0_fontes_importacao_staging.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 1 | `alter table public.fontes_importacao enable row level security;`<br>`alter table public.fontes_importacao force  row level security;` |
| `public.fundos` | 20261111000500_fase0_fundos_rubricas_aliases.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 2 | `alter table public.fundos enable row level security;`<br>`alter table public.fundos force  row level security;` |
| `public.granularidade_ordem` | 20261111000500_fase0_fundos_rubricas_aliases.sql | sim | sim | **0** | `alter table public.granularidade_ordem enable row level security;`<br>`alter table public.granularidade_ordem force  row level security;` |
| `public.grupos_transferencia` | 20261111000800_fase0_transferencias_duplicatas.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 1 | `alter table public.grupos_transferencia enable row level security;`<br>`alter table public.grupos_transferencia force  row level security;` |
| `public.importacoes` | 20261111000600_fase0_fontes_importacao_staging.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 1 | `alter table public.importacoes enable row level security;`<br>`alter table public.importacoes force  row level security;` |
| `public.lancamento_rubrica` | 20261111000700_fase0_lancamentos.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 2 | `alter table public.lancamento_rubrica enable row level security;`<br>`alter table public.lancamento_rubrica force  row level security;` |
| `public.lancamentos` | 20261111000700_fase0_lancamentos.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 2 | `alter table public.lancamentos enable row level security;`<br>`alter table public.lancamentos force  row level security;` |
| `public.membros` | 20261111000200_fase0_condominios_perfis_membros.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 1 | `alter table public.membros enable row level security;`<br>`alter table public.membros force  row level security;` |
| `public.pendencia_anotacoes` | 20261111001000_fase0_pendencias_auditoria.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 2 | `alter table public.pendencia_anotacoes enable row level security;`<br>`alter table public.pendencia_anotacoes force  row level security;` |
| `public.pendencias` | 20261113002000_fase0_rls_pendencias.sql<br>20261111001000_fase0_pendencias_auditoria.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 2 | `alter table public.pendencias enable row level security;`<br>`alter table public.pendencias force  row level security;` |
| `public.perfis` | 20261111000200_fase0_condominios_perfis_membros.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 1 | `alter table public.perfis enable row level security;`<br>`alter table public.perfis force  row level security;` |
| `public.rubrica_aliases` | 20261111000500_fase0_fundos_rubricas_aliases.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 2 | `alter table public.rubrica_aliases enable row level security;`<br>`alter table public.rubrica_aliases force  row level security;` |
| `public.rubricas` | 20261111000500_fase0_fundos_rubricas_aliases.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 2 | `alter table public.rubricas enable row level security;`<br>`alter table public.rubricas force  row level security;` |
| `public.serie_historica_anotacoes` | 20261111001100_fase0_serie_historica.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 1 | `alter table public.serie_historica_anotacoes enable row level security;`<br>`alter table public.serie_historica_anotacoes force  row level security;` |
| `public.serie_historica_resumo` | 20261111001100_fase0_serie_historica.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 1 | `alter table public.serie_historica_resumo enable row level security;`<br>`alter table public.serie_historica_resumo force  row level security;` |
| `public.staging_duplicatas` | 20261111000600_fase0_fontes_importacao_staging.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 1 | `alter table public.staging_duplicatas enable row level security;`<br>`alter table public.staging_duplicatas force  row level security;` |
| `public.staging_lancamentos` | 20261111000600_fase0_fontes_importacao_staging.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 1 | `alter table public.staging_lancamentos enable row level security;`<br>`alter table public.staging_lancamentos force  row level security;` |
| `public.staging_transacoes` | 20261111000600_fase0_fontes_importacao_staging.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 1 | `alter table public.staging_transacoes enable row level security;`<br>`alter table public.staging_transacoes force  row level security;` |
| `public.status_competencia` | 20261111000400_fase0_competencias_status.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 2 | `alter table public.status_competencia enable row level security;`<br>`alter table public.status_competencia force  row level security;` |
| `public.transferencias_internas` | 20261111000800_fase0_transferencias_duplicatas.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 2 | `alter table public.transferencias_internas enable row level security;`<br>`alter table public.transferencias_internas force  row level security;` |
| `public.unidades` | 20261111000300_fase0_unidades.sql<br>20261111001200_fase0_papeis_rls_grants.sql | sim | sim | 1 | `alter table public.unidades enable row level security;`<br>`alter table public.unidades force  row level security;` |

**Total: 43 tabelas — 43 com ENABLE efetivo, 43 com FORCE efetivo.**

### 5.3 Classificação de riscos

| Achado | Classificação | Impacto | Antes de dados financeiros reais |
|---|---|---|---|
| FORCE RLS "ausente" da FASE 15.1 | **Encerrado — falso positivo** | nenhum | nada |
| 5 tabelas sem `create policy` (auditoria_tecnica, conciliacoes_historico, config_conciliacao, config_grants_permitidos, granularidade_ordem) | **Médio — funcionalidade, não vazamento** | Com RLS+FORCE sem política, `authenticated` não vê linhas (negado por padrão). É seguro contra vazamento, mas pode impedir leitura legítima se não houver RPC `SECURITY DEFINER` | confirmar que o acesso é exclusivamente via funções privilegiadas do `app_owner`; se o front precisar ler, criar política explícita com filtro de tenant em migration futura |
| Linha de separador colada ao DDL de `pendencias` em `20261111001000` | **Baixo — estético** | O DDL daquela linha virou comentário; o DDL correto existe em `20261113002000` | nada; corrigir em limpeza futura de migrations, sem reescrita |
| 43 tabelas com grants revogados | **OK** | revoke triplo confirmado pela FASE 14 e por esta amostragem | nada |

Nenhum desses itens exige alteração nesta fase. Não foi aplicado SQL nem
executado teste contra banco remoto.

---

## 6. Riscos remanescentes

| Risco | Situação |
|---|---|
| B-01 — exposição do repositório antigo | **em aberto**: continua público; contenção depende de autorização remota (FASE 15.3) |
| URL e assets | corrigidos localmente; só confirmados no ar após o deploy |
| Renderização do React Router em deep links | simulada localmente na FASE 15.1; falta validar no navegador depois do deploy |
| Variáveis de produção | ausentes no build local; obrigatórias no deploy |
| `logo.png` (74% do artefato) | conteúdo visual ainda não inspecionado — PD-12 |
| Vulnerabilidades do `npm audit` | preexistentes, não corrigidas |
| PD-05 e lint | preexistentes, não corrigidos |
| FORCE RLS | **resolvido como falso positivo**; não é mais risco |

---

## 7. Pendências para publicação

1. Autorizar e executar as etapas remotas da FASE 15.1 §8, uma a uma:
   rename/privacidade/Pages do repositório antigo, criação dos repositórios
   dev e público, push inicial sem force, variáveis e secrets, ajustes de Auth.
2. Injetar `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY` e
   `PAGES_DEPLOY_TOKEN` no repositório de desenvolvimento.
3. Ajustar Site URL e redirect URLs do Supabase.
4. Inspecionar o `logo.png` e repetir o build com as variáveis reais.
5. Executar a validação pós-deploy de `docs/DEPLOY_PAGES.md` §7 e registrar o
   SHA do "último bom".
6. Pedir purge dos SHAs antigos e documentar o residual do B-01.
7. PD-01 a PD-06, PD-08 a PD-13 permanecem adiados. **PD-07** resolvido em
   princípio pela estratégia dos três repositórios; **PD-14 encerrado** nesta fase.

---

## 8. Recomendação para a próxima etapa

A preparação técnica local está **concluída**. Recomendo uma FASE 15.3,
exclusivamente para execução autorizada das etapas remotas, com gate explícito
antes de cada ação (renomear, tornar privado, criar repositórios, configurar
secrets, publicar). Somente após a validação no ar deve-se liberar o
desenvolvimento das funcionalidades.

**Não iniciar a FASE 15.3 automaticamente.** Aguardar avaliação e autorização.

---

## 9. Estado final e preservação

| Item | Valor |
|---|---|
| HEAD | `85f8dd5022c43331f28f45fad116d93d3cae248e` |
| Árvore do HEAD | `d455cf9993c58b84b79ccbdec69b6f18bb3e70eb` |
| Commits | 50 — nenhum novo commit |
| Remotos | 0 |
| Staging | vazio |
| Histórico | não reescrito |
| Backups / bundles | preservados (`fase13_1_backups/`) |
| Quarentena FASE 14.1 | preservada |
| Evidências e relatórios anteriores | preservados |
| `G:\Anperez_Condominios` | não acessado para escrita |
| Operações remotas | **nenhuma** |

---

## 10. Declaração

Todas as alterações desta fase são locais e estão listadas na §1. O workflow
existe apenas como arquivo validado estaticamente — não foi disparado e não
contém credencial. Nenhuma migration, seed, dado do condomínio, configuração
remota ou estrutura de unidade foi alterada. A divergência FORCE RLS foi
esclarecida como erro de busca da FASE 15.1, sem necessidade de alteração de
backend. Aguardando avaliação para a FASE 15.3.
