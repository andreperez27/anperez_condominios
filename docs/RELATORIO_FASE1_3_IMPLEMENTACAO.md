# RELATÓRIO DA FASE 1.3 — IMPLEMENTAÇÃO

**ANPEREZ Condomínios — saneamento técnico + fundação do frontend**

| Item | Valor |
|---|---|
| Data | 14/11/2026 |
| Fase | 1.3 (1.3B documentação, 1.3A backend, 1.3C frontend) |
| Ambiente | **100% local** (Supabase local em Docker + Vite dev server) |
| Operations remotas | **nenhuma** (sem `db push`, sem bootstrap remoto, sem `migration repair`, sem deploy, sem commit/push) |
| Resultado | **APROVADO COM RESSALVAS** |

---

## 1. Resumo executivo

A Fase 1.3 foi executada nas três frentes previstas e todas produziram
resultado verificável:

- **1.3B (documentação):** as premissas históricas superadas pelo Gate A foram
  corrigidas **sem apagar o registro original** — cada documento afetado
  recebeu uma nota datada com *o que era conhecido na época*, *a descoberta
  posterior*, *a evidência* e *a situação atual*.
- **1.3A (backend):** os quatro achados (F-01, F-02, F-03, F-06) foram
  implementados, mais uma migration de apoio à interface (`02800`). A bateria
  completa subiu de **373 → 408 verificações**, com **BUILD OK**.
- **1.3C (frontend):** foi entregue a **fundação visual** — app estático
  (React + Vite), identidade ANPEREZ derivada da logo, navegação em 5 grupos
  com 16 módulos, painel inicial funcionando contra o Supabase **local**, e
  preparação para GitHub Pages (`base`, `basename`, fallback, PWA em
  subdiretório, separação local/produção).

Nenhuma informação financeira real foi para o repositório, nenhum segredo
entrou no bundle e nenhuma operação foi executada no ambiente hospedado.

**Ressalvas (detalhadas nos itens 13 e 14):** 15 dos 16 módulos estão
marcados como *em desenvolvimento* (a interface **não simula** o que não
existe); o bundle único tem ~508 kB (sem *code splitting*); e o Docker
Desktop instability obrigou a reiniciar o daemon local várias vezes durante a
execução —Cada queda foi tratada (re-start + repetição), sem mascarar
falhas.

---

## 2. Arquivos modificados

| Arquivo | Alteração |
|---|---|
| `supabase/bootstrap/01-zerar_privilegios_remoto.sql` | F-01: o bootstrap remoto **não concede mais `CREATE` permanente** ao `app_owner` (fica só `usage`). O `CREATE` passa a ser concedido/revogado temporariamente pelas próprias migrations (padrão D5). |
| `supabase/tests/05_drift_grants.test.sql` | F-02/F-06: verificadores **T51–T59** (drift local) + correção do JOIN `pg_attrdef` do T55. |
| `supabase/tests/05_drift_grants_remoto.sql` | F-02/F-06: os mesmos verificadores **T51–T59** no drift remoto (mesma lógica, saída na tabela `drift_remoto_resultado`). |
| `supabase/tests/08_cobertura_funcoes.test.sql` | Caso de cobertura da RPC nova `fn_transicionar_pendencia` (caminho feliz + negação `42501`). |
| `supabase/tests/00_preparacao.test.sql` | Helpers novos: `test_id_pendencia_divergencia`, `test_status_competencia`. |
| `supabase/tests/audita_migrations.py` | Allow-list de escrita em `config_grants_permitidos`: `02700` e `02800`. |
| `supabase/tests/run_tests.ps1` | Runner: inclui a migration `02800` e os testes `16` e `17`. |
| `supabase/bootstrap/00-zerar_privilegios_padrao.sql`, `supabase/bootstrap/reset_local.ps1` | Ajustes de bootstrap local da Fase 1.2 já em curso (mantidos). |
| `docs/DEPLOY_REMOTO.md` | §0.2 (estado real), §4.2 (**12** pendentes), §4.3 (sem *repair* às cegas), §4.4.1 (tabela das pendentes), §4.9 (**novo**: backup e recuperação + limitações). |
| `docs/RELATORIO_FASE1_2_IMPLEMENTACAO.md` | Nota de correção no item 19. |
| `docs/AUDITORIA_POS_IMPLEMENTACAO_FASE1_2.md` | F-02 corrigido (T43b/T44b já existiam) + nota do Gate A. |
| `docs/RELATORIO_GATE_A_BACKUP_RESTAURACAO.md` | Linha do inventário (o histórico **não** está vazio). |
| `docs/QUALIDADE_DADOS.md` | Métrica do histórico de migrations (local × hospedado). |
| `docs/DIARIO_DE_BORDO.md` | Nota de correção no bloco da Etapa 12 + **Etapa 14** (esta fase). |

---

## 3. Arquivos criados

### 3.1 Backend

| Arquivo | Finalidade |
|---|---|
| `supabase/migrations/20261114002700_fase0_estado_competencia.sql` | F-03: máquina de estados da competência, `fn_transicionar_pendencia`, `v_conciliacao_detalhe`. |
| `supabase/migrations/20261114002800_fase0_v_meus_condominios.sql` | `v_meus_condominios`: condomínios do usuário **com nome** (superfície de leitura da interface, com filtro de tenant dentro da view). |
| `supabase/tests/16_estado_competencia.test.sql` | 17 asserções do F-03. |
| `supabase/tests/17_meus_condominios.test.sql` | 8 asserções de isolamento e de privilégio da `v_meus_condominios`. |
| `docs/RELATORIO_FASE1_3_IMPLEMENTACAO.md` | Este relatório. |

### 3.2 Frontend (`front/`, 51 arquivos — `node_modules/` e `dist/` fora do Git)

```
front/
├── package.json, package-lock.json, vite.config.js, eslint.config.js
├── index.html, .env.example, README.md
├── public/            favicon.svg, manifest.webmanifest, logo.png (preexistente)
├── scripts/           verifica-front.mjs   (base/basename/rotas/segredos; roda no prebuild)
├── src/
│   ├── main.jsx, App.jsx
│   ├── components/ui/         Badge, Botao, Campo, Card, CardIndicador, Estados,
│   │                          Icone, Modal, Seletor, Tabela
│   ├── components/layout/     Barra, Layout, MenuLateral, MenuUsuario, SeletorCondominio
│   ├── components/graficos/   GraficoBarra, GraficoLinha (SVG próprio, sem biblioteca)
│   ├── context/               SessaoContexto.jsx
│   ├── features/painel/       Dashboard.jsx
│   ├── hooks/                 usePainel.js
│   ├── lib/                   api, formato, periodos, rotas, supabaseClient,
│   │                          graficoLinha, graficoBarra
│   ├── pages/                 Login, SemVinculo, ModuloEmDesenvolvimento
│   └── styles/                tokens.css, global.css, componentes.css
└── tests/             setup.js, formato.test.js, rotas.test.js, dashboard.test.jsx
```

---

## 4. Migrations novas

| # | Migration | Finalidade | Depende de |
|---|---|---|---|
| 32 | `20261114002700_fase0_estado_competencia.sql` | F-03: máquina de estados da competência; RPC `fn_transicionar_pendencia` (auditor); view `v_conciliacao_detalhe` | `02600` |
| 33 | `20261114002800_fase0_v_meus_condominios.sql` | View `v_meus_condominios` (id + nome dos condomínios do usuário) | `01400` |

**Total de migrations no repositório: 33** (21 já aplicadas no hospedado + 12
pendentes: `02000`–`02650`, `02700`, `02800`).

> A migration `01200` (que hoje concede `CREATE` ao `app_owner`) **não** foi
> alterada — ela já está aplicada no hospedado. A correção do F-01 ocorre pelo
> bootstrap futuro e pelas migrations ainda pendentes.

---

## 5. Correções F-01, F-02, F-03 e F-06

### 5.1 F-01 — `CREATE` de `app_owner`

- **Origem 1 (corrigida):** `supabase/bootstrap/01-zerar_privilegios_remoto.sql`
  passou a conceder apenas `usage on schema public` (o `CREATE` permanente foi
  removido, com a justificativa escrita no próprio arquivo). O bootstrap roda
  **antes** do push: um grant permanente lá voltaria a valer mesmo depois de a
  `02550` revogar.
- **Origem 2 (não alterada):** a migration `01200` já está aplicada no
  hospedado e **não foi tocada**. Quem revoga o `CREATE` é a `02550` (pendente,
  já revoga) e, doravante, o bootstrap futuro.
- **Padrão D5 mantido:** as migrations que fazem `ALTER ... OWNER` concedem
  `CREATE` temporariamente e **revogam na mesma transação**; a falha da
  migration provoca *rollback* da transação inteira.
- **Regressão detectada:** o verificador **T51** (nos dois drifts) reprova
  se `app_owner` voltar a ter `CREATE` no schema `public`.

### 5.2 F-02 — drift local e remoto (T51–T59)

Verificadores implementados **nos dois arquivos** (mesma lógica, autocontida,
sem usuário e sem dado):

| Verificador | O que mede | Classe em caso de diferença |
|---|---|---|
| **T51** | `app_owner` **sem** `CREATE` permanente | CRÍTICA |
| **T52** | as 3 tabelas da Fase 1.2 existem, com `enable`+`force RLS` e o privilégio mínimo do `app_owner` | AUSENTE / PRIVILÉGIO |
| **T53** | as 2 funções novas: owner `app_owner`, `SECURITY DEFINER`, `search_path` fixo, sem `EXECUTE` para `anon`/`PUBLIC` | AUSENTE / CRÍTICA / PRIVILÉGIO |
| **T54** | os 12 *triggers* da trilha técnica, um por tabela de negócio | ADICIONAL / AUSENTE |
| **T55** | `auditoria_log.txid` (coluna + `default txid_current()`) | AUSENTE / PRIVILÉGIO |
| **T56** | `conciliacoes.fonte_extrato_id` / `fonte_balancete_id` + as 2 FKs | AUSENTE |
| **T57** | `duplicatas_par_canonico` | AUSENTE |
| **T58** | `app_owner` lê `config_grants_permitidos` | PRIVILÉGIO |
| **T59** | matriz de `service_role` (F-06) | **INFORMATIVA** (nunca reprova) |

- **Sem duplicação:** `T43b`/`T44b` **não** foram recriados — eles já existem
  nos dois arquivos (a auditoria da Fase 1.2 estava errada nesse ponto, e a
  correção está registrada no próprio documento).
- **Diferença deliberada da plataforma não é defeito:** o default de
  privilégios do schema `storage` e do papel `service_role` é classificado
  como **ESPERADA**, e o T59 é informativo.

### 5.3 F-03 — máquina de estados da competência

Migration `02700`. A máquina de estados (fonte `balancete`):

| Estado | Significado |
|---|---|
| `sem_fonte` | **não há** fonte de balancete para comparar (ausência real de fonte) |
| `importado` | há fonte válida, mas a competência **ainda não está conciliada** (divergência em aberto ou fundo sem fonte) |
| `conciliado` | **todos** os fundos em `conciliado`/`nao_aplicavel`, **nenhuma** pendência de divergência aberta **e** fonte válida |

Requisitos do planejamento e como foram atendidos:

| # | Requisito | Onde |
|---|---|---|
| 1 | Divergência retira a competência de `conciliado` | bloco de estado da `fn_reconciliar_competencia` (rebaixamento para `importado`) — **T3** |
| 2 | Com fonte válida, o estado é `importado` (não conciliado) | idem — **T3** |
| 3 | `sem_fonte` representa ausência de fonte | idem — **T12** |
| 4 | Pendência aberta bloqueia a promoção | condições do bloco de estado — **T2/T3** |
| 5 | A resolução humana permite nova avaliação | `fn_transicionar_pendencia` + reprocessamento — **T10** |
| 6 | Resolver pendência **não** promove | a RPC grava só a pendência; a promoção é reavaliada na conciliação — **T9** |
| 7 | Histórico *append-only* | `conciliacoes_historico` preservado — **T14** |
| 8 | Reprocessamento não duplica pendências | preservado da `02600` — **T5** |
| 9 | Tolerância configurada preservada | `config_conciliacao` intacta |
| 10 | Compensação indevida entre erros individuais impedida | regra de erro compensado preservada |
| 11 | Erro de processamento não gera falso `conciliado` | transacional — **T13** |
| 12 | Todas as operações transacionais | `fn_reconciliar_competencia` é uma transação só |

**RPC `fn_transicionar_pendencia`:** somente o **auditor do condomínio da
própria pendência**; valida identidade (`fn_usuario_atual()`), vínculo
(`fn_e_membro`), estado atual e destino; registra a transição em
`auditoria_log` (entidade `pendencia`, ação `transicionar`); **não promove
competência**; devolve `42501` tanto para pendência inexistente quanto para
pendência de outro condomínio (o chamador não consegue nem saber que ela
existe).

**Views:** a `v_conciliacao` **não** foi alterada — a migration `01800`, já
aplicada no hospedado, a recria com `create or replace`, e uma view não pode
perder colunas. A ampliação foi para uma **view nova**,
`v_conciliacao_detalhe`, com: fontes comparadas (`fonte_extrato_id`,
`fonte_balancete_id`), tolerância aplicada, situação da competência
(`situacao_competencia`) e pendências relacionadas (`pendencias_abertas`).

**Testes (17 asserções, `16_estado_competencia.test.sql`):** competência
conciliada que recebe nova divergência; competência sem fonte; com fonte
válida; pendência aberta; resolução humana; nova avaliação após resolução;
reprocessamento; erro de processamento; usuário sem permissão; auditor de
outro condomínio; tentativa de promover sem condições; histórico
*append-only*; trilha semântica; correlação por `txid`.

### 5.4 F-06 — `service_role`

O `EXECUTE` do `service_role` é **herdado do default de privileges da
plataforma** (`GRANT ALL ON FUNCTIONS TO service_role`), não concedido pela
Fase 1.2. Removê-lo em 2 funções criaria assimetria com as demais sem
fechar nada. Decisão: **manter**, **documentar** e **verificar de forma
informativa** — o **T59** mede e registra o estado sem reprovar.

---

## 6. Testes executados e resultados reais

### 6.1 Backend (`supabase/tests/run_tests.ps1`)

```
OK: instrumentacao (track_functions = all)
OK: 14 teste(s) em 01_leitor_tabela_detalhe.test.sql
OK: 11 teste(s) em 02_granularidade_limiar.test.sql
OK:  7 teste(s) em 03_isolamento_condominios.test.sql
OK: 15 teste(s) em 04_papeis_importador_anexos.test.sql
OK: 55 teste(s) em 06_matriz_views.test.sql
OK: 76 teste(s) em 07_matriz_funcoes.test.sql
OK: 17 teste(s) em 09_cobertura_fase1.test.sql
OK: 15 teste(s) em 10_integridade_tenant.test.sql
OK:  7 teste(s) em 11_janela_public.test.sql
OK: 14 teste(s) em 12_conciliacao_criterios.test.sql
OK: 12 teste(s) em 13_auditoria_hibrida.test.sql
OK:  8 teste(s) em 14_purga_acesso_log.test.sql
OK: 11 teste(s) em 15_privilegios_app_owner.test.sql
OK: 17 teste(s) em 16_estado_competencia.test.sql
OK:  8 teste(s) em 17_meus_condominios.test.sql
OK: 22 verificacao(oes) de drift em 05_drift_grants.test.sql
OK: auditoria estatica das migrations
OK: todos em UTF-8 valido, sem BOM, sem mojibake; .ps1 em ASCII puro.
OK: varredura de encoding
OK: 33 verificacao(oes) no e2e
OK: 14 verificacao(oes) no e2e de storage
OK: 48 verificacao(oes) de cobertura de funcoes
OK: migrations reaplicadas sem mudar o estado (idempotentes)
Total de testes: 408
BUILD OK
```

- **`supabase db reset`:** OK, **33 migrations** aplicadas do zero.
- **Total: 408 verificações — BUILD OK** (era 373 no fim da Fase 1.2;
  **+35**: 17 do F-03, 8 da `v_meus_condominios`, 8 do drift T51–T59,
  +2 de cobertura da RPC nova).
- **Reprovados: 0.**

### 6.2 Frontend (`front/`)

| Verificação | Comando | Resultado |
|---|---|---|
| Build de produção | `npm run build` | **OK** — `dist/` gerado (CSS 14,91 kB; JS 508,22 kB / 147,53 kB gzip) |
| Verificação de ambiente | `npm run check:ambiente` | **OK** — base, basename, rotas, manifesto e ausência de segredos |
| Verificação de segredos | `npm run check:segredos` | **OK** |
| Lint | `npm run lint` | **0 erros**, 1 aviso (`react-refresh` em `SessaoContexto.jsx` — cosmético) |
| Testes unitários | `npm test` (Vitest) | **18/18** (formato, períodos, rotas, estados da interface) |
| Varredura do bundle | `grep` em `dist/` | Nenhum segredo; as ocorrências de `sb_secret_` são **literal do `supabase-js`** (teste de prefixo de chave), não valor |

### 6.3 Funcionamento local (verificado no navegador, contra o Supabase local)

Login com `auditor@condA.test` → painel com **dados reais do banco local**:
saldo do mês R$ 1.030,00, receitas R$ 1.080,00, despesas R$ 50,00, resultado
R$ 1.030,00, 14 lançamentos, evolução mensal, composição de despesas, situação
das conciliações (1 fundo divergente), alertas, 2 pendências em aberto e
cobertura por fonte (`importado` / `sem_fonte`).

Estados exercitados no navegador:

| Estado | Verificação |
|---|---|
| Carregando | “Verificando sua sessão…” / “Carregando o painel…” |
| Com dados | painel do condomínio A (captura desktop 1440×900 e celular 390×844) |
| Sem dados | condomínio B (leitor) → “Sem movimento no período”, badge “sem dados” |
| Sem vínculo | `sempapel@test.test` → tela “Sem vínculo por enquanto” |
| Erro | tela de erro com “Tentar de novo” (disparada por falha de carga) |
| Responsividade | menu lateral fixo no desktop; menu sobreposto com *backdrop* no celular |

**Seis defeitos reais foram encontrados nessa execução e corrigidos** (a
validação não foi decorativa):

1. `usePainelInjetado is not a function` — o painel quebrava na 1ª renderização.
2. `setState` de outro componente durante o render (seleção do condomínio).
3. `fn_resumo` exige `competencia_id` **uuid** (a interface trabalha com
   `AAAA-MM`) → o painel passou a usar `v_resumo_competencia_fundo`.
4. `fn_papeis_do_usuario` devolve `{ papel }` por linha (não texto) → o menu
   mostrava **zero** módulos.
5. Corrida entre sessão e lista: o app mandava o usuário para “sem vínculo”
   antes da lista carregar → guarda por sessão (`listaParaSessao`).
6. “Sair” na tela “sem vínculo” só trocava de rota (não encerrava a sessão);
   além disso, o menu **não abria** no celular e dois ícones tinham `path` SVG
   inválido.

---

## 7. Estado da documentação

| Documento | Situação |
|---|---|
| `docs/DEPLOY_REMOTO.md` | Corrigido (§0.2, §4.2, §4.3, §4.4.1, §4.9). **Contagem de pendentes corrigida de 10 para 12** (as migrations `02700` e `02800` desta fase entram na fila). |
| `docs/RELATORIO_FASE1_2_IMPLEMENTACAO.md` | Nota de correção no item 19 (histórico de migrations). |
| `docs/AUDITORIA_POS_IMPLEMENTACAO_FASE1_2.md` | F-02 corrigido (T43b/T44b já existiam) + nota do Gate A. |
| `docs/RELATORIO_GATE_A_BACKUP_RESTAURACAO.md` | Linha do inventário corrigida. |
| `docs/QUALIDADE_DADOS.md` | Métrica do histórico (local × hospedado). |
| `docs/DIARIO_DE_BORDO.md` | Etapa 12 corrigida (nota) + **Etapa 14** (esta fase). Nenhum registro histórico foi reescrito ou apagado. |
| Planos `PLANO_EXECUTIVO_FASE1_2_V4.md` e `_V4_1.md` (em `C:\Users\andre\.opencode\plan`) | Premissa superada marcada com nota datada, texto original preservado. |

**Limitações do Gate A** (registradas no §4.9 do `DEPLOY_REMOTO.md`): Auth e
usuários, arquivos físicos do Storage, Vault/secrets, chaves de API e
configurações externas ao PostgreSQL **não** são cobertos pelo backup.

---

## 8. Estrutura do frontend

- **Stack:** React 19 + Vite 8 (JavaScript, sem TypeScript), `react-router-dom`
  7, `@supabase/supabase-js` 2. Sem biblioteca de UI e **sem biblioteca de
  gráficos** — os gráficos são SVG próprio (`lib/graficoLinha.js`,
  `lib/graficoBarra.js` + `components/graficos/`).
- **Organização por responsabilidade:** `components/ui` (primitivos sem regra
  de negócio), `components/layout`, `components/graficos`, `features/painel`
  (regra do módulo), `hooks` (um hook por leitura), `lib` (api, formato,
  períodos, rotas, gráficos), `context` (sessão), `pages`, `styles`.
- **Contrato com o backend:** o front **nunca** lê tabela de detalhe — só
  `v_*` agregadas e `fn_*`. As colunas são **explícitas** em todo `select`
  (nunca `select=*`), com `limite`/`offset` e ordenação no servidor.
- **Estados:** carregando, sem dados, erro, sem permissão e com dados, cada um
  com componente próprio (`components/ui/Estados.jsx`).

---

## 9. Identidade visual

Derivada da logo do repositório (`front/public/logo.png`), **não** de um tema
genérico:

| Token | Valor | Uso |
|---|---|---|
| `--azul-marinho` | `#001030` | cabeçalho, títulos, superfícies de marca |
| `--azul-profundo` | `#002460` | séries de gráfico, bordas de indicador |
| `--dourado` | `#F0CC54` | **acento**: item ativo, foco, valor provisório, saída do menu |

O dourado é **acento, nunca cor dominante**: as superfícies são brancas e
neutras (`--cinza-50`…`--cinza-400`). Tipografia Inter (com fallback de
sistema), escala de espacçamento em módulo de 4 px, raio e sombra próprios.

Regras de leitura de dinheiro aplicadas na interface:

- todo valor monetário em `tabular-nums` e alinhado à direita (alinhamento de
  coluna para comparação vertical);
- **valor inexistente é `—`, nunca `R$ 0,00`** (zero parece “não houve gasto”
  e mente);
- célula suprimida pelo limiar do banco mostra “dado suprimido pelo limiar de
  privacidade”;
- dado importado e **ainda não conciliado** aparece como **provisório**
  (borda tracejada dourada + etiqueta “provisorio”).

---

## 10. Telas implementadas

| Tela | Arquivo | Situação |
|---|---|---|
| Entrar | `pages/Login.jsx` | implementada |
| Sem vínculo | `pages/SemVinculo.jsx` | implementada |
| Painel (dashboard) | `features/painel/Dashboard.jsx` | implementada |
| Módulo em desenvolvimento | `pages/ModuloEmDesenvolvimento.jsx` | implementada (15 módulos) |
| Menu da conta | `components/layout/MenuUsuario.jsx` | implementada (modal) |

O painel exibe: condomínio selecionado, saldo do mês, receitas, despesas,
resultado, nº de lançamentos, **evolução mensal** (gráfico de linha),
**composição de despesas** (gráfico de barras), **situação das conciliações**
(tabela por fundo), **alertas** (fundos divergentes), **pendências e cobertura**
(contagem por tipo/gravidade + situação por fonte de importação).

---

## 11. Rotas

Fonte única: `front/src/lib/rotas.js` (16 módulos, 5 grupos).

| Grupo | Módulos (rota) |
|---|---|
| **Visão geral** | Dashboard (`/`), Relatórios (`/relatorios`) |
| **Financeiro** | Lançamentos (`/financeiro/lancamentos`), Receitas (`/financeiro/receitas`), Despesas (`/financeiro/despesas`), Extratos e balancetes (`/financeiro/extratos`) |
| **Controle e auditoria** | Conciliação (`/controle/conciliacao`), Pendências e cobertura (`/controle/pendencias`), Auditoria (`/controle/auditoria`), Importação de documentos (`/controle/importacao`) |
| **Gestão** | Unidades (`/gestao/unidades`), Fundos (`/gestao/fundos`), Fornecedores (`/gestao/fornecedores`), Contratos (`/gestao/contratos`) |
| **Administração** | Configurações (`/administracao/configuracoes`), Convites (`/administracao/convites`) |

Rotas de sistema: `/login` (pública), `/sem-vinculo` (logado, sem papel),
`/` (painel), `*` → tela de módulo em desenvolvimento.

**Apenas 1 módulo está pronto** (o painel). Os outros 15 aparecem com a
marca **“em desenvolvimento”** e **não navegam** — a interface não simula
funcionalidade inexistente. (O módulo “Conciliação” foi reclassificado de
“pronto” para “em desenvolvimento” durante a validação, porque a tela ainda
não existe.)

---

## 12. Build e lint

| Item | Resultado |
|---|---|
| `npm run build` | **OK** — `dist/index.html` 0,73 kB; `assets/index-*.css` 14,91 kB (3,68 kB gzip); `assets/index-*.js` 508,22 kB (147,53 kB gzip) |
| `npm run lint` | **0 erros**, 1 aviso não bloqueante (`react-refresh/only-export-components` em `SessaoContexto.jsx`) |
| `npm test` | **18/18** asserções |
| `npm run check:ambiente` | **OK** |
| `npm run check:segredos` | **OK** |
| `base` do Vite | `/Anperez_condominios/` em produção, `/` em desenvolvimento |
| `basename` do Router | `/Anperez_condominios` em produção, `/` em desenvolvimento |
| Manifesto PWA | `start_url`/`scope` relativos (`./`) — compatível com subdiretório |
| Segredos no bundle | **nenhum** |

**Aviso do build (não bloqueante):** chunk único de 507,78 kB (> 500 kB). O
*code splitting* fica para a entrega seguinte.

---

## 13. Limitações

1. **15 dos 16 módulos são telas de “em desenvolvimento”** — a interface não
   implementa lançamentos, receitas, despesas, conciliação, auditoria,
   importação, unidades, fundos, fornecedores, contratos, configurações nem
   convites. A entrega é a **fundação visual**, não o produto.
2. **O painel usa a granularidade agregada do condomínio.** A
   `fn_resumo` (que respeita a granularidade máxima do papel e o limiar de
   agregação) não é usada pelo painel porque exige `competencia_id` (uuid);
   a interface trabalha com competência `AAAA-MM`. As visões
   `v_resumo_competencia_fundo` e `v_resultado_liquido` já aplicam a regra de
   supressão do limiar, mas **não** a granularidade por papel. Ampliar isso é
   item da próxima etapa.
3. **A tela de conciliação não existe**, embora a RPC de conciliação e a
   `v_conciliacao_detalhe` já estejam prontas no backend.
4. **Bundle único de ~508 kB** (sem *code splitting*).
5. **1 aviso de lint** (cosmético, `react-refresh`).
6. **O gráfico de linha com um único ponto** desenha um segmento vertical e os
   rótulos de mínimo/máximo se sobrepõem (com o fixture local, que tem uma
   única competência). Com 12 competências o caso não ocorre.
7. **Docker Desktop instability:** o daemon caiu várias vezes durante a
   execução (a primeira queda derrubou o `db reset` com
   `error running container: exit 1`). Cada queda foi tratada com re-start do
   serviço e repetição do comando; **nenhuma falha foi mascarada** e o
   resultado final (408 verificações, BUILD OK) é de uma execução completa.

---

## 14. Riscos pendentes

| Risco | Situação | Mitigação |
|---|---|---|
| `db push` com 12 migrations pendentes | **Pendente de autorização** | Gate C: dry-run deve listar exatamente 12; se listar outra contagem, parar |
| T51–T59 rodando **no hospedado** | O drift remoto existe, mas **não foi executado** no ambiente hospedado (proibido nesta fase) | Executar no Gate C, antes de qualquer push |
| Bootstrap remoto corrigido (F-01) | Escrito, **não executado** | Executar no Gate C, antes do push (é ele que remove o `CREATE` permanente) |
| Segredos no GitHub Pages | O bundle foi varrido e está limpo; a `anon key` é pública por natureza | Manter `.env.local` fora do Git (já está no `.gitignore`) e confirmar no pipeline de publicação |
| Dados financeiros reais no repositório | **Nenhum** (a base local tem apenas fixtures de teste; o repositório não tem dado de condomínio) | Regra do `.gitignore` mantida e verificada |
| Ausência de *code splitting* | 507,78 kB em um chunk | Dividir por rota na próxima entrega |
| Interface ainda não trata **403/42501** com finesse | A mensagem é genérica por decisão (não revela se o registro existe) | Refinar por código de erro quando houver tela por papel |

---

## 15. Estado do Git

```
branch: main
HEAD:   ad2881cd0e0af1b157f9d059298cac356301a209
        "diario: registra a publicacao no GitHub (repositorio privado, main sanitizada) (2026-11-13 13:31:14 -0300)"
```

- **Nenhum commit e nenhum push** foram executados nesta fase (autorização
  explícita: proibido).
- **Working tree:** **12 arquivos modificados** + **40 não rastreados**
  (o `front/` inteiro, as 2 migrations e os 2 testes novos, e os documentos
  da Fase 1.1/1.2/Gate A que já estavam pendentes). Nenhum arquivo foi
  excluído.
- `.env.local`, `node_modules/` e `dist/` estão fora do Git (verificado com
  `git check-ignore`).

---

## 16. Próxima etapa recomendada

**Fase 1.3D — integração real**, na ordem:

1. **Gate C (push):** executar o bootstrap remoto corrigido (F-01), o
   `db push --dry-run` (tem de listar **12**) e o drift remoto T51–T59
   **antes** de aplicar qualquer coisa.
2. **Fechar o contrato de granularidade do painel** (item 13.2) e, em seguida,
   implementar a tela de **Conciliação** (a RPC e a `v_conciliacao_detalhe`
   já existem) e a tela de **Pendências e cobertura** com a resolução humana
   pela `fn_transicionar_pendencia` (auditor).
3. **Hospedagem:** preparar o pipeline de publicação no GitHub Pages
   (`.nojekyll`, *fallback* 404 para o `basename`) e confirmar, no artefato
   gerado, que não há segredo nem dado financeiro.

---

## Veredito

# APROVADO COM RESSALVAS

**Aprovado** porque: as correções técnicas estão comprovadas por teste
(408/408, BUILD OK), os testes anteriores continuam passando, a documentação
está coerente, o frontend está navegável localmente com dados reais, a
identidade visual está aplicada, o build funciona e nenhum segredo está
exposto — e **nenhuma alteração remota** foi executada.

**Ressalvas** (não bloqueiam a fase, mas devem ser resolvidas antes da
integração real): 15 dos 16 módulos ainda são telas de “em desenvolvimento”;
o painel não usa a granularidade por papel; a tela de conciliação (com o
backend já pronto) não foi construída; o bundle não foi dividido; e o
Docker Desktop instability exigiu reinícios durante a execução.

**A Fase 1.3D não foi iniciada.**
