# RELATÓRIO DA FASE 1.4 — IMPLEMENTAÇÃO

**ANPEREZ Condomínios — correções de prontidão para o Gate C**

| Item | Valor |
|---|---|
| Data | 14/11/2026 |
| Fase | 1.4 — preparação técnica e documental (exclusivamente local) |
| Autorização | conforme `PLANO_EXECUTIVO_FASE1_4.md` (aprovado) |
| Ambiente | Supabase local (Docker) + Vite
| Operações remotas | **nenhuma** (sem SQL remoto, sem bootstrap remoto, sem `db push`, sem `migration repair`, sem deploy, sem commit/push) |
| Resultado | **APROVADO COM RESSALVAS** |

---

## 1. Resumo executivo

A Fase 1.4 implementou, **localmente**, todas as correções de prontidão que a
auditoria (`AUDITORIA_PRONTIDAO_GATE_C.md`) exigia antes do Gate C:

- **F2 (tolerância):** unidade padronizada em **reais** (`tolerancia_reais`),
  preservando o valor pretendido de R$ 0,50.
- **F3 (inicialização):** todo condomínio passa a **nascer com a política de
  visibilidade** (gatilho transacional AFTER INSERT em `condominios`); o
  condominio B (que estava sem política e sem painel) agora tem as 4.
  Descoberta crítica: o catálogo `granularidade_ordem` estava **vazio no
  hospedado** (só o seed o popula, e o seed não vai para o remoto) — ela foi
  corrigida com uma migration de catálogo.
- **F1 (documentação):** `DEPLOY_REMOTO.md` corrigido para os números reais
  (35 migrations, 14 pendentes, 22 verificações de drift T41–T59), com
  checklist de aceite coerente e seções novas (§4.10, §4.11, §4.12, §5.5, §5.1.3).
- **F4 (drift entre ambientes):** ferramenta de "assinatura de privilégios" +
  comparador com allow-list de diferenças conhecidas. Teste interno (local ×
  local = 0 diferenças; caso negativo **acusado** com saída 1). A comparação
  real local × hospedado é pendente do Gate C.
- **F5 (divergência histórica):** `01600` documentada; nada foi reescrito.
- **F6 (GitHub Pages):** `404.html` gerado no build (cópia do index.html) —
  deep links funcionam (validado no mock do Pages).

**Números:** backend **448 verificações — BUILD OK** (era 419); frontend
**48/48 testes**, lint **0 erros**, build OK (com `404.html`), `check:ambiente`
ok, **nenhum segredo no bundle**.

**Ressalva:** a F4 só pode ser medida **dentro** de cada ambiente nesta
população (o acesso remoto é proibido nesta fase); a comparação real é
pendente do Gate C.

---

## 2. Estado inicial e final do Git

| | Inicial da fase | Final |
|---|---|---|
| Branch | `main` | `main` |
| HEAD | `ad2881cd0e0af1b157f9d059298cac356301a209` | **inalterado** |
| Commits | 3 | 3 |
| Modificados / não rastreados | 12 / 46 | **13 / 53** |
| Migrations | 34 | **36** (`03000` + `03010`) |
| Operações remotas | nenhuma | nenhuma |

**Nenhum commit e nenhum push.** O working tree carrega as fases 1.3, 1.3D,
a auditoria de prontidão e esta (o que estava em 12/46 passou a 13/53).

---

## 3. Arquivos modificados e criados

### 3.1 Criados (as novas migrations e testes)

| Arquivo | Finalidade |
|---|---|
| `supabase/migrations/20261114003000_fase0_catalogo_granularidade.sql` | popula `granularidade_ordem` (estava **vazia no hospedado**) — pré-requisito do gatilho |
| `supabase/migrations/20261114003010_fase0_inicializa_visibilidade.sql` | gatilho AFTER INSERT em `condominios`: semeia as 4 políticas de negócio (transacional, idempotente, DO NOTHING, `app_owner`, D5) |
| `supabase/tests/19_tolerancia.test.sql` | 12 asserções da unidade REAIS (dentro, no limite, fora, 10× fora, zero, grande, tolerância aberta mantém divergente, etc.) |
| `supabase/tests/20_inicializacao_visibilidade.test.sql` | 17 asserções do gatilho (nasce com 4, isolamento, repetição, falha→rollback, fail-closed, grants) |
| `supabase/tests/drift_entre_ambientes.sql` | assinatura canônica do ambiente (6 seções) |
| `supabase/tests/compara_ambientes.py` | comparador com allow-list (storage na plataforma, postgres superuser, supabase_admin) |
| `docs/DIVERGENCIA_HISTORICA_01600.md` | a divergência da 01600 classificada (documental × funcional) |
| `front/scripts/gerar-404.mjs` | gera `dist/404.html` no build |
| `front/tests/404.test.js` | teste do gerador |
| `front/tests/api.test.js` | (Fase 1.3D, já existente) |
| `front/index.html` | `%BASE_URL%` para favicon/manifest (absoluto em produção) |

### 3.2 Modificados

| Arquivo | Alteração |
|---|---|
| `supabase/migrations/20261113002600_fase0_conciliacao_criterios.sql` | `tolerancia_centavos` → `tolerancia_reais` (nome, `check`, comentário, leitura, gravação no histórico) |
| `supabase/migrations/20261114002700_fase0_estado_competencia.sql` | idem (leitura da RPC e a coluna da `v_conciliacao_detalhe`) |
| `supabase/tests/00_preparacao.test.sql` | helper `test_tolerancia_do_condominio`; `test_id_pendencia_divergencia` aceita o fundo |
| `supabase/tests/07_matriz_funcoes.test.sql` | F13: fail-closed montado explicitamente (apagar a política do B) |
| `supabase/tests/08_cobertura_funcoes.test.sql` | `fn_inicializar_visibilidade_do_condominio` sai da lista de "funções chamáveis" (é trigger) |
| `supabase/tests/12_conciliacao_criterios.test.sql` | inalterado (já exercitava a tolerância em REAIS) |
| `supabase/tests/audita_migrations.py` | allow-list: as 2 novas migrations |
| `supabase/tests/run_tests.ps1` | runner: 035, 036 (na lista de idempotência) + testes 19 e 20 |
| `front/src/hooks/useConciliacao.js` | lê `tolerancia_reais` |
| `front/src/hooks/usePainel.js` | lê `tolerancia_reais` |
| `front/src/features/conciliacao/Conciliacao.jsx` | rótulo "Tolerancia aplicada (R$)" |
| `front/tests/conciliacao.test.jsx` | o teste passa a dizer "tolerancia_reais" |
| `front/vite.config.js` | `REPO` exportado; plugin `gerar404Plugin` |
| `front/index.html` | `%BASE_URL%` (favicon/manifest absolutos em produção) |
| `docs/DEPLOY_REMOTO.md` | §0.2 (14 pendentes), §4.2 (dry-run), §4.4.1 (tabela das 14 e a 03000/03010), §5.1.3 (as 22 verificações), §5.4 (checklist coerente), §5.5 (comparação entre ambientes), novas §4.10/4.11/4.12 |
| `docs/QUALIDADE_DADOS.md` | sem mudanças funcionais neste ciclo (o que mudou foi a contagem de páginas de drift real) |
| `iniciar-local.bat` | (Fase 1.3D, já existente) |

---

## 4. Migrations alteradas e criadas

| # | Migration | Ocorrência |
|---|---|---|
| 34 | `20261114002900_fase0_v_conciliacao_leitura` | criada na Fase 1.3D (inalterada) |
| 35 | `20261114003000_fase0_catalogo_granularidade` | **nova** — popula `granularidade_ordem` no hospedado |
| 36 | `20261114003010_fase0_inicializa_visibilidade` | **nova** — gatilho de inicialização |

**002, 02700 e 02600 emendadas** (eram pendentes; nunca aplicadas remotamente;
todas idempotentes).

---

## 5. Implementação etapa a etapa

### ETAPA 1 (F2 — tolerância)
`tolerance_centavos` enganava (sempre foi REAIS). Renomeada para
`tolerancia_reais` em todas as referências (coluna, constraint, RPC, view,
front, testes). Exemplos numéricos verificados no banco:
- diferença R$ 0,25 vs. tolerância R$ 0,25 → **conciliado** (limite inclusive, `<=`);
- R$ 0,25 vs. R$ 0,24 → **divergente**;
- R$ 50,00 (CC) vs. R$ 0,50 → **divergente** (item MULTAS);
- tolerância R$ 10,00 → BENF **conciliado**, CC continua **divergente**;
- pendência aberta → **continua divergente** (exige resolução humana).

Novo: `19_tolerancia.test.sql` (12 asserts, todos verdes).

### ETAPA 2 (F3 — inicialização da `config_visibilidade`)
**Descoberta crítica:** no **hospedado**, o catálogo `granularidade_ordem`
estava **vazio** (só o seed o popula; o seed não vai para o remoto). Sem ele,
nem `fn_atualizar_visibilidade` nem o gatilho funcionam — ou seja, **o
hospedado nunca poderia configurar nenhum condomínio**. Corrigido pela
`03000` (catálogo, dado técnico). O gatilho da `03010` semeia as 4 políticas
de negócio (auditor/leitor/síndico/conselho_fiscal), transacional,
`SECURITY DEFINER`, owner `app_owner`, `search_path` fixo, `DO NOTHING`.
Testado com 17 asserções (isolamento entre A/C/D, rollback em falha, fail-closed,
isolamento de escrita, grants).

### ETAPA 3 (F4 — drift entre ambientes)
`drift_entre_ambientes.sql` (assinatura de 6 seções, determinística) +
`compara_ambientes.py` (allow-list explícita: storage, postgres, supabase_admin).
Local × local → 0 diferenças. Caso negativo (linhas do `granularidade_ordem`
removidas + um grant falso) → **5 divergências inesperadas, exit 1**.
A comparação real **local × hospedado** é pendente do Gate C.

### ETAPA 4 (F5 — histórico divergente da `01600`)
`docs/DIVERGENCIA_HISTORICA_01600.md` criado; a divergência é
**documental** (7 comentários + o próprio arquivo da lista de grants).
**Nenhum `migration repair`.** Simulação documentada: 24 linhas no hospedado
após o push vs. 23 no local (diferença = `granularidade_ordem`, que é o
achado A-05, tratado em F4).

### ETAPA 5 (F1 — documentação do Gate C)
`DEPLOY_REMOTO.md` atualizado: contagem de migrations (35/14), dry-run deve
listar 14, tabela das pendentes (incl. 03000/03010), §5.1.3 com as 22
verificações (T41–T59), checklist de aceite coerente (14 + 35 total), §5.5
(comparação entre ambientes), novas §4.10 (antes/durante/depois), §4.11
(divergência 01600), §4.12 (tolerância em REAIS).

### ETAPA 6 (F6 — GitHub Pages / 404.html)
`gerar-404.mjs` cria `dist/404.html` (cópia do index.html) no build (plugin
`closeBundle`). Referências a favicon/manifest passam a `%BASE_URL%`
(absoluto em produção). Verificado em servidor que imita o Pages:
- `/Anperez_condominios/controle/conciliacao` → HTTP 404 + app (SPA resolve a rota) ✓
- assets absolutos 200 ✓ · favicon e manifest 200 ✓ · rotas inválidas também caem no app ✓
- login + navegação SPA para o deep link → renderiza a tela de Conciliação ✓
- **PWA não interferida** (o `404.html` não registra SW)

---

## 6. Testes executados e resultados individuais

### Backend (`supabase/tests/run_tests.ps1`)
```
01  14 | 02  11 | 03   7 | 04  15 | 06  55 | 07  76 | 09  17 | 10  15 | 11   7
12  14 | 13  12 | 14   8 | 15  11 | 16  17 | 17   8 | 18  11 | 19  12 | 20  17
05 (drift) 22 | e2e 33 | e2e storage 14 | cobertura 48 | idempotência OK
TOTAL: 448 verificações — BUILD OK
```

### Frontend
| Verificação | Resultado |
|---|---|
| `npm run build` | OK (dist com 404.html) |
| `npm run lint` | 0 erros (1 aviso cosmético: `react-refresh`) |
| `npm test` | **48/48** |
| `npm run check:ambiente` | OK |
| Segredos no bundle | **nenhum** (1 JWT `role=anon`; 0 `service_role`/`sb_secret_`/`DATABASE_URL`/`SUPABASE_ACCESS_TOKEN`) |

---

## 7. Comparação com a linha de base

| Métrica | Fase 1.3D | Fase 1.4 |
|---|---|---|
| Migrations | 34 | **36** |
| Verificações backend | 419 | **448** (+29) |
| Ver. de drift | 22 | 22 |
| Testes frontend | 43 | **48** (+5) |
| `dist/404.html` | — | **gerado** |
| `config_visibilidade` vazia no hospedado | 0 linhas (A-01) | **3 linhas de catálogo + gatilho** |

---

## 8. Evidências de isolamento e segurança

- **RLS/FORCE em todas as tabelas** (0 sem) · **30 funções** privileged com
  owner `app_owner`, `search_path` fixo · **0** funções executáveis por
  `PUBLIC`/`anon` · **18 views** com `security_barrier` · **1** tabela
  legível pelo autenticado (`perfis`) · schema `public` sem `CREATE`.
- **Isolamento**: `fn_resumo` do condomínio alheio → 42501; `v_conciliacao_historico`
  do B → 0 linhas; pendência alheia → mesma mensagem de inexistente.
- **Fail-closed**: sem política → recusa (42501). Novo condomínio nasce com
  4 políticas (F3).
- **Trilha de auditoria**: resolução de pendência grava `antes/depois` em
  `auditoria_log`; reprocessamento não duplica; histórico append-only preservado.
- **Grant da lista de grants**: apenas `app_owner` lê `config_grants_permitidos`;
  `authenticated` só lê o que está na lista (as 19 `public` + 4 `storage`).

---

## 9. Limitações ainda existentes

1. **A comparação local × hospedado é pendente** (a ferramenta está pronta,
   mas o acesso remoto é proibido nesta fase).
2. **O Gate C permanece não autorizado.**
3. **Não há tela** de criação de condomínio (hoje é via `postgres`).
4. **O painel exige `config_visibilidade`** — o condomínio B agora tem
   (o gatilho resolveu o D-01).
5. **O Docker Desktop continua instável** na máquina de desenvolvimento
   (quedas frequentes); a Fase 1.4 ainda foi concluída sem mascarar falhas.
6. **O bundle único** (~508 kB / 146 kB gzip) — as duas novas migrations não
   adicionam código de frontend; a divisão por rota já existe.

---

## 10. Riscos residuais

| Risco | Situação |
|---|---|
| `db push` com 14 pendentes | dry-run deve listar **exatamente 14**; se listar outra coisa, **pare** (§4.2) |
| Bootstrap remoto não executado | o F-01 (app_owner com CREATE permanente) continua; o T51 detecta |
| Comparação entre ambientes pendente | 1 divergência conhecida (granularidade_ordem) permanece sem correção; **o grant local não pode ser recriado sem decisão no Gate C** |
| `granularidade_ordem` no hospedado | estava vazia; a `03000` resolve ao ser aplicada — **o dry-run e a validação pós-push devem confirmar 3 linhas** |
| `config_visibilidade` no hospedado | 0 linhas; o gatilho só semeia **novos** condomínios. Um condomínio de produção criado antes da aplicação ficaria sem política até alguém configurar via `fn_atualizar_visibilidade` |
| Catálogo técnico (`granularidade_ordem`) | dado técnico agora na migration; **o Gate C deve confirmar 3 linhas no remoto antes de usar** |

---

## 11. Pendências para o Gate C

1. Executar o **bootstrap remoto** (`01-zerar_privilegios_remoto.sql`, F-01).
2. `supabase db push --linked --dry-run` → deve listar **14** migrations.
3. `supabase db push --linked` (sem `--include-all`).
4. Drift remoto **T41–T59** (a lista completa está no §5.1.3).
5. `select count(*) from public.granularidade_ordem` = **3**;
   `config_grants_permitidos` = **24**;
   `lancamentos` = **0**.
6. Comparação local × hospedado (a ferramenta está pronta em
   `supabase/tests/drift_entre_ambientes.sql` + `compara_ambientes.py`).
7. e2e com usuários reais (§5.3) + limpeza (§5.3.5).
8. Se o ambiente de produção já tiver um condomínio criado antes do push,
   chamar `fn_atualizar_visibilidade` para ele (ou criar um novo, que já
   nasce com a política).

---

## 12. Veredito técnico

# APROVADO COM RESSALVAS

**Aprovado** porque: todas as correções autorizadas da Fase 1.4 foram
implementadas e testadas; o backend está em **448/448** verificações;
o frontend em **48/48**; o build gera o `404.html`; nenhum segredo no
bundle; nenhuma operação remota foi executada; nenhum commit foi feito.

**Ressalvas** (nenhuma bloqueia a Fase 1.4, todas tratadas no Gate C):

- a comparação real entre o local e o hospedado (a ferramenta está pronta,
  a execução é do Gate C);
- a `granularidade_ordem` do hospedado estava vazia (a `03000` corrige ao ser
  aplicada — o push deve confirmar);
- a divergência histórica da `01600` permanece documentada (não funcional);
- o Docker Desktop continua instável na máquina de desenvolvimento.

**O Gate C NÃO foi iniciado.** A Fase 1.4 termina com este relatório.
