# Relatório da FASE 15.13 - Auditoria de segurança (frontend, RLS, RPCs, Auth, Storage e GitHub Pages)

**Data:** 20/11/2026
**Natureza:** auditoria técnica **somente leitura**.
**Resultado:** **APROVADA COM RESSALVAS** (a aprovação **não** autoriza publicação).

---

## 1. Objetivo e escopo

Verificar, sem alterar nada, se a superfície que será publicada no GitHub Pages
está compatível com o modelo de segurança do banco:

- frontend React/Vite e a única camada de acesso (`src/lib/api.js`,
  `src/lib/supabaseClient.js`);
- Supabase Auth (sessão, cadastro, confirmação, recuperação de senha);
- RLS, policies e helpers de papel por condomínio;
- views agregadas (filtro de tenant, limiar de agregação, colunas expostas);
- RPCs `security definer`;
- buckets e policies de Storage;
- grants de `anon` e `authenticated` e o teste de drift;
- compatibilidade do build com o subdiretório `/anperez_condominios/`.

**Fora do escopo:** alterar código, migrations, policies, RPCs, Auth ou
configurações; criar `.env`; usar `service_role`/`sb_secret_`; inserir dados
reais; escrever no banco; executar deploy; ativar Pages; commit ou push.

---

## 2. Limites e método

| Item | Situação |
|---|---|
| Docker / Supabase local | indisponíveis nesta máquina |
| `psql` | não instalado |
| Credencial de Management API (`SUPABASE_ACCESS_TOKEN`) | ausente |
| Dados de teste no projeto hospedado | proibido inserir |
| Auditoria do banco | **estática** (49 migrations + bateria pgTAP + auditor Python) |
| Auditoria do frontend | leitura integral dos fontes + execução dos gates locais |
| Auditoria do remoto | apenas leitura pública, sem chave |

Consequência honesta: os controles foram verificados **no código que os
define**. A configuração efetiva do projeto hospedado (Auth, extensões,
grants reais) **não** pôde ser lida sem credencial administrativa. Isso está
classificado como achado, não como omissão.

Consultas de leitura executadas contra o projeto remoto, **sem chave**:

| Requisição | Resposta |
|---|---|
| `GET /rest/v1/` | `401` |
| `GET /auth/v1/settings` | `401` (`No API key found in request`) |

Interpretação: a API **não** está exposta anonimamente (o `anon` precisa da
chave pública, que é esperada). O mesmo `401` impede a leitura das
configurações de Auth sem a chave, o que motiva o achado A-01.

Nenhuma escrita foi feita no banco, nenhum deploy foi disparado e nenhum
segredo foi lido, impresso ou gravado.

---

## 3. Estado do ambiente

- Projeto Supabase remoto: ref `aejuoiwxzzsxmhhizwau`
  (`https://aejuoiwxzzsxmhhizwau.supabase.co`).
- Repositório de desenvolvimento: privado, branch `main`.
- Repositório público de destino: vazio, Pages desativado.
- Workflow `Publicar site`: ativo, íntegro, `contents: read`.
- Frontend: Node >= 20; `@supabase/supabase-js@2.119.0`, `vite@8.3.8`,
  `vitest@3.2.7` (versões efetivamente instaladas).
- `npm audit --omit=dev`: **0** vulnerabilidades (17 dependências de produção).
- `npm audit` completo: **3** (2 críticas, 1 moderada), todas em
  `devDependencies` (ver A-04).
- `npm run check:ambiente`: exit `0`.
- `npm run check:segredos`: exit `0`.
- Auditor estático de migrations (`supabase/tests/audita_migrations.py`):
  49 migrations, **128** objetos com `revoke` explícito verificado, exit `0`.

---

## 4. Superfície do frontend

**Cliente único.** `src/lib/supabaseClient.js` cria o único cliente:

- `persistSession: true`, `autoRefreshToken: true`,
  `detectSessionInUrl: false`;
- header `x-application-name: anperez-condominios`;
- falha cedo e legível quando `VITE_SUPABASE_URL`/`VITE_SUPABASE_ANON_KEY`
  faltam, sem fallback para credencial administrativa;
- expõe `AMBIENTE_LOCAL` por regex restrita a `127.0.0.1`/`localhost`.

**Camada de acesso.** `src/lib/api.js` é a única porta para o PostgREST:

- lê apenas views `v_*` e chama apenas RPCs `fn_*`;
- colunas explícitas em todo `select` (nunca `select=*`);
- `limite`/`offset` sempre presentes; ordenação no servidor;
- `403`/`404`/`42501` produzem **a mesma** mensagem, sem revelar existência;
- traduz apenas recusas conhecidas, nunca o texto cru do Postgres.

**Sessão.** `SessaoContexto.jsx` carrega o usuário, os condomínios
(`v_meus_condominios`), os papéis (`fn_papeis_do_usuario`) e o papel efetivo;
`sair()` chama `signOut()` e limpa os estados. Não há leitura/escrita direta de
`localStorage`, `sessionStorage` ou `indexedDB` — a persistência é a do SDK.

**Rotas.** `App.jsx` protege as rotas declaradas em `src/lib/rotas.js`;
conta autenticada sem vínculo cai em `SemVinculo.jsx`, que oferece saída real
(`signOut()` + redirecionamento), não apenas troca de rota.

**Upload.** `uploadObjeto.js` usa `XMLHttpRequest` exclusivamente contra o
Storage do próprio projeto; `envioDocumentos.js` e `PainelEnvioDocumentos.jsx`
passam pelo mesmo cliente e pelas RPCs `fn_listar_tipos_envio`,
`fn_consultar_envio_documento` e `fn_registrar_envio_documento`.

**Higiene de código.**

- nenhum `dangerouslySetInnerHTML`, `innerHTML`, `outerHTML`, `eval(`,
  `new Function` ou `document.write` em `src/`;
- nenhuma chamada `fetch()` para host externo;
- nenhuma URL `https?://` embutida no código de produção (só a validação de
  host em `scripts/validar-producao.js` e fixtures de teste);
- um único `console.error`, sem dados de sessão.

---

## 5. Autenticação e sessão

O que **está** correto no código:

- login por e-mail/senha via SDK, sem chave administrativa no bundle;
- `signOut()` efetivo e limpeza de estado;
- conta sem papel não recebe dados: as views filtram por
  `fn_condominios_do_usuario()` e as RPCs recusam com `42501`;
- `anon` não é usado pelo app (o cliente envia o JWT do usuário após login).

O que **não** está coberto:

- **não existe** fluxo de "esqueci minha senha" no frontend
  (`resetPasswordForEmail`, tela de nova senha, `updateUser`) e
  `detectSessionInUrl: false` impede o processamento do link de recuperação
  mesmo se ele for enviado (A-02);
- a política de senha e o cadastro do projeto **remoto** não são auditáveis
  sem credencial (A-01);
- o `supabase/config.toml` versionado descreve o ambiente **local**:
  `site_url = http://127.0.0.1:3000`,
  `additional_redirect_urls = ["https://127.0.0.1:3000"]`,
  `enable_signup = true`, `enable_confirmations = false`,
  `minimum_password_length = 6`, `enable_anonymous_sign_ins = false`,
  MFA desabilitado. Esse arquivo **não** prova o estado do remoto, mas é o
  único artefato versionado que descreve Auth — e ele descreve um ambiente
  permissivo (A-01, A-03, A-10).

---

## 6. Autorização, RLS e policies

- **Todas** as tabelas de negócio têm `enable row level security` **e**
  `force row level security`. O caso de `pendencias`, cujo `enable` ficou
  comentado por engano na migration `01000`, está corrigido na `02000`.
- Não existe `GRANT` por papel de negócio: todos os autenticados são
  `authenticated`. A separação é feita **dentro** das policies e funções, por
  condomínio da própria linha (`fn_e_membro`, `fn_acessa_condominio`,
  `fn_papeis_do_usuario`, `fn_condominios_do_usuario`).
- Helpers são `security definer`, `stable`, com
  `set search_path = public, auth, extensions, pg_temp` e owner `app_owner`.
- Policies de detalhe (`lancamentos`, `transferencias_internas`,
  `duplicatas_candidatas`, `anexos`, `documentos`, `competencias`,
  `status_competencia`, `conciliacoes`) exigem papel nominal ou vínculo
  explícito; `leitor` não lê tabela de detalhe.
- `acesso_log` e `auditoria_log`: `select` apenas para auditor e
  conselho fiscal do condomínio.
- `perfis` e `membros`: leitura apenas do próprio registro/condomínios.
- `config_visibilidade`, `config_retencao_acesso`, `config_conciliacao`,
  `conciliacoes_historico`, `auditoria_tecnica` e
  `config_documentos_esperados` têm RLS forçado e **nenhuma** policy de
  `authenticated`: o acesso é exclusivamente por RPC `security definer`.
  É fail-closed, mas cria dependência implícita (A-05).

---

## 7. Views agregadas e grants

Views com `security_barrier = true`, filtro de tenant explícito dentro da
view e sem coluna de identificação de morador:

`v_resumo_competencia_fundo`, `v_resumo_competencia_rubrica`,
`v_resultado_bruto`, `v_resultado_liquido`,
`v_resultado_liquido_por_fundo`, `v_cobertura_competencias`,
`v_conciliacao`, `v_conciliacao_detalhe`, `v_conciliacao_historico`,
`v_pendencias`, `v_meus_condominios`, `v_saldos_fundos_competencia`,
`v_caixa_local`, `v_balancete_composicao`, `v_saldos_aplicacoes`,
`v_documentos_competencia`, `v_serie_historica`.

Pontos confirmados:

- `v_cobertura_competencias`, `v_conciliacao_detalhe` e `v_conciliacao`
  mascaram `observacao`/`titulo`/`responsavel` para quem não é
  auditor/síndico/conselho fiscal;
- `v_meus_condominios` expõe apenas `condominio_id`, `nome`, `cidade`, `uf`
  (sem CNPJ, endereço ou morador);
- `v_documentos_competencia` aplica filtro de papel na própria view;
- `v_resultado_bruto` não subtrai transferências — a semântica contábil é a
  documentada;
- o limiar mínimo de agregação suprime células apoiadas em menos unidades que
  o limiar e devolve `suprimido = true` (nunca zero enganoso);
- `config_grants_permitidos` não é legível por `authenticated`; é a fonte do
  teste de drift;
- `authenticated` recebe `select` **somente** em views `v_*`; nenhuma tabela
  de negócio tem `grant` direto — as policies de `perfis`/`membros` existem
  como defesa adicional, mas o acesso do app é pelas views e RPCs;
- `anon` não tem privilégio algum no schema `public` (teste T43).

O auditor estático confirma 128 objetos criados com `revoke` explícito de
`public`, `anon` e `authenticated`; o teste de drift compara a lista real com
a permitida e quebra o build em divergência.

---

## 8. RPCs privilegiadas

Todas as funções `security definer` inspecionadas têm:

- `set search_path = public, auth, extensions, pg_temp`;
- owner `app_owner` (role sem login, com `BYPASSRLS`);
- `revoke` triplo e `grant execute` apenas para `authenticated`;
- validação de vínculo e de papel **por condomínio**, com
  `raise exception ... using errcode = '42501'`;
- nenhum `execute format(...)`/SQL dinâmico.

Superfícies consumidas pelo frontend:

| RPC | Validação observada |
|---|---|
| `fn_resumo` | acesso ao condomínio + política de visibilidade + granularidade máxima do papel; grava `acesso_log` (por isso é `volatile`) |
| `fn_reconciliar_competencia` | somente auditor do condomínio; recalcula e grava histórico |
| `fn_transicionar_pendencia` | somente auditor; valida transição de estado |
| `fn_papeis_do_usuario` | filtra por `fn_usuario_atual()` **e** `p_condominio_id` |
| `fn_listar_tipos_envio` | somente auditor do condomínio |
| `fn_consultar_envio_documento` / `fn_registrar_envio_documento` | auditor + consistência de hash/competência/tipo |

Nenhuma RPC de escrita é chamada por `anon`. Nenhuma função privilegiada
devolve `perfis`/`membros` de outro condomínio.

---

## 9. Storage

- Buckets `anexos` (25 MB) e `documentos` (20 MB), ambos `public = false`,
  com `allowed_mime_types` restrito.
- Policies por bucket **e** por prefixo de condomínio
  (`(storage.foldername(name))[1]` ∈ `fn_condominios_do_usuario()`).
- Leitura de `anexos` exige `fn_anexo_acessivel(name)` (papel nominal ou
  liberação individual do leitor); leitura de `documentos` exige papel
  nominal.
- Escrita/atualização/remoção exigem papel (auditor para envio/remoção).
- `authenticated` recebe `select,insert,update,delete` em `storage.objects`,
  mas o acesso é filtrado pelas policies acima; a segurança **depende** delas
  (A-06).

---

## 10. Exposição pública, segredos e dados sensíveis

- Nenhum `service_role`, `sb_secret_`, JWT administrativo ou URL de banco nos
  fontes do frontend; os gates `check:ambiente`/`check:segredos` e
  `validar-producao.js` rejeitam esses formatos.
- Nenhuma credencial literal no workflow; apenas
  `vars.VITE_SUPABASE_URL`, `secrets.VITE_SUPABASE_ANON_KEY` e
  `secrets.PAGES_DEPLOY_TOKEN`.
- `.gitignore` bloqueia `.env*.local`, `*secret*`, `*service_role*`,
  `dados_origem/`, `dados_trabalho/` e formatos de dado (`*.xls`, `*.xlsx`,
  `*.pdf`, `*.csv`), com exceções explícitas para `docs/`, migrations, testes
  e `seed.sql`.
- Nenhum dado real de morador nos arquivos versionados; o fixture é sintético.
- O repositório público recebe **somente** `dist/`; o workflow rejeita
  `.sql`, `.md`, `.csv` e afins no pacote.

---

## 11. Compatibilidade com GitHub Pages

- `vite.config.js`: `REPO = 'anperez_condominios'`,
  `base = '/anperez_condominios/'` em produção e `/` em desenvolvimento.
- `src/lib/rotas.js`: `BASENAME` idêntico ao `base` (sem divergência de
  caixa).
- `index.html`: `favicon` e `manifest` com `%BASE_URL%`; assets absolutos em
  produção.
- `scripts/gerar-404.mjs`: `404.html` é cópia do `index.html` (SPA), com
  verificação de `id="root"`.
- Workflow valida `dist/index.html`, `dist/404.html`, `dist/.nojekyll`,
  `dist/assets/`, o prefixo `/anperez_condominios/assets/` e **reprova**
  `/Anperez_condominios/` (caixa errada).
- `manifest.webmanifest` usa `start_url`/`scope`/ícones relativos (`./`),
  sem service worker/workbox: não há cache offline de resposta autenticada.
- Nenhum header de segurança é configurável no Pages; a mitigação é a
  ausência de sinks XSS e a CSP implícita do bundle (A-07).

---

## 12. Achados classificados

Legenda: **P0** bloqueia tudo; **P1** bloqueia publicação; **P2** corrigir
antes do uso real; **P3** melhoria/documentação.

| ID | Sev. | Título | Dependência | Autorização |
|---|---|---|---|---|
| A-01 | P1 | Configuração de Auth do projeto remoto não auditável (signup/confirmação/Site URL) | acesso ao painel ou Management API | FASE 15.14 |
| A-02 | P2 | Sem recuperação de senha no frontend e `detectSessionInUrl=false` | código do front | FASE 15.14 |
| A-03 | P2 | Política de senha mínima 6 e MFA ausente no config versionado | decisão de produto | FASE 15.14 |
| A-04 | P2 | `npm audit`: `vitest`/`tinypool`/`@vitest/mocker` vulneráveis (dev) | atualização de dependência | FASE 15.14 |
| A-05 | P2 | RLS sem policy em `config_conciliacao`/`conciliacoes_historico` (fail-closed por dependência) | migration de teste | FASE 15.15 |
| A-06 | P2 | `storage.objects` com grant amplo a `authenticated`; segurança só nas policies | migration de teste | FASE 15.15 |
| A-07 | P2 | Sem CSP/meta de segurança (Pages não permite headers) | código do front | FASE 15.15 |
| A-08 | P3 | Comentário desatualizado em `gerar-404.mjs` (`/Anperez_condominios`) | documentação | FASE 15.15 |
| A-09 | P3 | `check:segredos` é redundante com `check:ambiente` | script | FASE 15.15 |
| A-10 | P3 | `site_url`/redirect local com `https://127.0.0.1:3000` | config local | FASE 15.15 |

### A-01 - Auth remoto não auditável (P1)

**Evidência.** `GET /auth/v1/settings` e `GET /rest/v1/` respondem `401` sem
`apikey`; não há `SUPABASE_ACCESS_TOKEN` no ambiente; o único artefato
versionado (`supabase/config.toml`) declara `enable_signup = true`,
`enable_confirmations = false`, `site_url = http://127.0.0.1:3000`,
`additional_redirect_urls = ["https://127.0.0.1:3000"]`,
`minimum_password_length = 6`.

**Risco.** Se o projeto remoto replicar esse perfil, qualquer pessoa cria
conta sem confirmação de e-mail; os links de confirmação/recuperação apontam
para `127.0.0.1` e não funcionam; há superfície para contas descartáveis,
abuso de rate limit e confusão de marca.

**Consequência.** Conta criada sem vínculo **não lê dado algum** (RLS +
`SemVinculo`), mas o cadastro aberto continua sendo abuso e um caminho de
phishing. Não é vazamento; é higiene de identidade.

**Correção.** No painel: confirmar `Site URL` =
`https://andreperez27.github.io/anperez_condominios/`, cadastrar as Redirect
URLs reais, desabilitar signup (ou mantê-lo com confirmação obrigatória e
convite), revisar SMTP e política de senha.

**Dependência.** Acesso ao painel Supabase (ou Management API).
**Autorização necessária.** FASE 15.14, com o usuário operando o painel.

### A-02 - Sem recuperação de senha (P2)

**Evidência.** Nenhuma ocorrência de `resetPasswordForEmail`, `updateUser`,
`recovery` ou tela equivalente em `front/src`; `detectSessionInUrl: false` em
`supabaseClient.js`.

**Risco.** Usuário que esquece a senha fica sem acesso; o administrador
precisa redefinir manualmente. Se alguém habilitar o envio de recuperação no
painel sem mexer no front, o link chega e **não** é processado.

**Consequência.** Indisponibilidade operacional, aumento de suporte e
tendência a senhas reutilizadas/fracas.

**Correção.** Implementar o fluxo completo (solicitar, processar o token com
`detectSessionInUrl` controlado ou exchange explícito, definir nova senha) ou
documentar formalmente que a redefinição é manual e restrita ao
administrador.

**Dependência.** Código do frontend + Redirect URLs do Auth.
**Autorização necessária.** FASE 15.14.

### A-03 - Política de senha e MFA (P2)

**Evidência.** `minimum_password_length = 6`, MFA desabilitado, sem
`password_requirements` no `config.toml`.

**Risco.** Senhas curtas em um sistema com dados financeiros; ausência de
segundo fator para papéis de auditor/síndico.

**Consequência.** Maior probabilidade de comprometimento de conta; o impacto
é limitado pelo RLS/papel, mas o papel de auditor tem escrita.

**Correção.** Elevar o mínimo (12+), exigir complexidade, avaliar MFA
obrigatório para auditor/síndico.

**Dependência.** Configuração do Auth (remoto e local).
**Autorização necessária.** FASE 15.14.

### A-04 - Vulnerabilidades em dependências de desenvolvimento (P2)

**Evidência.** `npm audit` completo: `tinypool` (crítico, protótipo/
RCE em worker), `vitest` (crítico), `@vitest/mocker` (moderado, path
traversal). Produção permanece em **0**. Correção disponível: `vitest@5.1.1`
(major).

**Risco.** Execução de testes com mocks/redirects não confiáveis, ou cadeia
de suprimentos em CI que rode `vitest`. O bundle publicado não contém essas
dependências.

**Consequência.** Risco de execução de código no ambiente de teste/CI, não
no navegador do usuário.

**Correção.** Atualizar `vitest` para a versão corrigida (major), rodar a
suíte e revalidar o lockfile.

**Dependência.** Atualização de dependência + CI.
**Autorização necessária.** FASE 15.14.

### A-05 - RLS sem policy em tabelas internas (P2)

**Evidência.** `config_conciliacao` e `conciliacoes_historico` têm
`enable`/`force row level security`, nenhuma policy e grants apenas para
`app_owner`.

**Risco.** Hoje é fail-closed (nenhum autenticado lê direto). O risco é de
**regressão**: uma policy nova, um grant novo ou uma view futura pode abrir a
tabela sem que o teste perceba, porque o comportamento esperado é "sem
policy".

**Consequência.** Exposição silenciosa de critérios de conciliação e
histórico caso o desenho mude.

**Correção.** Adicionar teste pgTAP explícito de "tabela fechada para
`authenticated`/`anon`" e comentário na migration indicando que a ausência de
policy é intencional.

**Dependência.** Nova migration de teste.
**Autorização necessária.** FASE 15.15.

### A-06 - Grant amplo em `storage.objects` (P2)

**Evidência.** `revoke all` seguido de
`grant select,insert,update,delete on storage.objects to authenticated`;
buckets privados e policies por prefixo/papel.

**Risco.** A proteção real é a policy. Qualquer policy removida, ampliada ou
com `foldername` mal interpretado transforma o grant em acesso amplo ao
bucket.

**Consequência.** Leitura/escrita indevida de anexos e documentos de outro
condomínio, se a policy regredir.

**Correção.** Teste de regressão que tente ler/escrever caminho de outro
tenant e caminho sem prefixo; manter o grant mínimo necessário (avaliar
remover `update`/`delete` de `storage.objects` se o app não usa).

**Dependência.** Teste pgTAP/e2e de Storage.
**Autorização necessária.** FASE 15.15.

### A-07 - Ausência de CSP (P2)

**Evidência.** `index.html` não define
`Content-Security-Policy`; GitHub Pages não permite headers HTTP
customizados.

**Risco.** Se um XSS for introduzido no futuro, não há segunda barreira. Hoje
não há sink (`dangerouslySetInnerHTML`, `eval`, etc.) nem dependência de
produção vulnerável.

**Consequência.** Defesa em profundidade ausente, não explorável no estado
atual.

**Correção.** Adicionar `<meta http-equiv="Content-Security-Policy">`
compatível com o Supabase (`connect-src` para o projeto + Storage) e com o
bundle do Vite; validar em produção.

**Dependência.** Build/Pages.
**Autorização necessária.** FASE 15.15.

### A-08 - Comentário desatualizado no gerador de 404 (P3)

**Evidência.** `scripts/gerar-404.mjs` cita
`/Anperez_condominios`; o repositório e o `base` reais são
`/anperez_condominios`.

**Risco.** Confusão em manutenção futura. O workflow já reprova a caixa
errada, então não há impacto em produção hoje.

**Correção.** Corrigir o comentário.

**Dependência.** Nenhuma. **Autorização.** FASE 15.15.

### A-09 - `check:segredos` redundante (P3)

**Evidência.** `check:ambiente` e `check:segredos` executam o mesmo
`verifica-front.mjs`; a flag `--segredos` não altera o resultado observado
(ambos exit `0`, mesma saída).

**Risco.** Falsa sensação de dois gates independentes.

**Correção.** Diferenciar o escopo (por exemplo, `--segredos` só a varredura
de valores) ou remover o script duplicado.

**Dependência.** Nenhuma. **Autorização.** FASE 15.15.

### A-10 - Redirect local inconsistente (P3)

**Evidência.** `additional_redirect_urls = ["https://127.0.0.1:3000"]`
enquanto `site_url` é `http://127.0.0.1:3000`.

**Risco.** O link de confirmação/recuperação local pode não casar com a URL
permitida, dependendo do cliente.

**Correção.** Alinhar o esquema (`http`) ou remover o redirect redundante.

**Dependência.** Config local. **Autorização.** FASE 15.15.

---

## 13. Parecer, sequência mínima e pendências herdadas

### Parecer

**APROVADA COM RESSALVAS.** O que foi auditado no código está consistente:
frontend sem segredo administrativo e sem sink XSS; RLS forçado em todas as
tabelas de negócio; helpers e RPCs com `search_path` fixo, owner
`app_owner`, validação de tenant/papel e `revoke` triplo; views com
`security_barrier`, filtro de tenant, limiar de agregação e ocultação de
texto livre; Storage privado com policy por prefixo; `anon` sem privilégio;
drift de grants coberto por teste; build compatível com o subdiretório e com
o fallback 404 do Pages.

As ressalvas são de **verificação remota** e de **defesa em profundidade**,
não de falha comprovada no código. **A aprovação não autoriza publicação.**

### Sequência mínima de correções antes de publicar

1. **A-01 (R-08):** confirmar no painel o `Site URL`, as Redirect
   URLs, o cadastro e a confirmação de e-mail do projeto remoto; alinhar com
   `https://andreperez27.github.io/anperez_condominios/`.
2. **A-02:** decidir e implementar a recuperação de senha (ou formalizar a
   redefinição manual).
3. **Herdados bloqueantes:** desativar Actions no repositório público,
   rotacionar o PAT de deploy e confirmar que ele só escreve no repositório
   público.
4. **A-04:** atualizar `vitest` e revalidar a suíte.
5. **A-07:** avaliar CSP por `meta` antes de considerar o site "endurecido".
6. **A-05 / A-06:** adicionar os testes de regressão antes de qualquer
   mudança futura de policy ou de Storage.

### Pendências herdadas (permanecem)

| ID | Situação | Bloqueia publicação? |
|---|---|---|
| R-08 | Site URL/Redirect/CORS remotos não confirmados | **sim** |
| R-09 | `logo.png` com 1.678.452 B e metadados C2PA | sim (imagem a substituir) |
| R-12 | Pages do repositório público desativado | sim (ativar só no deploy) |
| R-03 | `check:segredos` não é gate independente (ver A-09) | não |
| PD-05 | `tests/404.test.js` com `SyntaxError` | sim (teste quebrado) |
| — | Actions habilitadas no repositório público | **sim** |
| — | PAT de deploy não rotacionado | **sim** |

### Encerramento

Nenhum código, migration, policy, RPC, configuração de Auth, secret,
variable, workflow ou repositório foi alterado. Nenhuma escrita no banco,
nenhum deploy, nenhum commit e nenhum push. O único efeito desta fase é este
relatório e a entrada correspondente em `docs/DIARIO_DE_BORDO.md`.

**Execução interrompida. A FASE 15.14 não foi antecipada.**
