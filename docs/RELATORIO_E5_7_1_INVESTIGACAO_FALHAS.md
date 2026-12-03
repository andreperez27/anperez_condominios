# RELATÓRIO — E5.7.1: INVESTIGAÇÃO DAS 42 FALHAS DA SUÍTE APÓS P2.1

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.7.1 — Investigação (NÃO houve correção de código)  
**Data:** 23/11/2026  
**Classificação final:** APROVADA — 7 falhas reais pré-existentes diagnosticadas; 35 induzidas pela configuração de execução da P2.1.

---

## 1. Arquivos consultados

- `docs/RELATORIO_E5_7_P2_1_IMPLEMENTACAO_TS.md` (relatório da P2.1)
- `dados_trabalho/vitest_suite_completa_p21.txt` (log UTF-16 da suíte com 42 falhas)
- `dados_trabalho/saida_testes.txt` (log de 22/11 — **anterior à P2.1**, baseline)
- `dados_trabalho/e571_dashboard_isolado.txt`, `e571_suite_padrao.txt`, `e571_build.txt`
- `front/vite.config.js` (configuração Vitest: `environment: 'jsdom'`, `globals: true`, `setupFiles`, `include`)
- `front/tests/setup.js`, `front/package.json`
- `tests/dashboard_etapa_c.test.jsx`, `src/features/painel/Dashboard.jsx` (causa das 7 falhas reais)
- Todos os `tests/*.test.js` e `*.test.jsx` (verificação de imports dos módulos novos)

---

## 2. Auditoria inicial

| Item | Valor |
|------|-------|
| Branch | `main` |
| HEAD | `dbb4343` (inalterado) |
| Entradas Git | 158 |
| Ferramentas | Vitest 3.2.7, jsdom, tinypool, `@testing-library/react` 16.1 |
| Processos do usuário | Vite dev (16:40) e Supabase local (18:33) — **preservados** |
| Imports dos módulos novos | **Nenhum** teste existente importa `reconhecimento/` (busca em todos os `.test.js/.test.jsx` sem resultados) |

---

## 3. Evidência comparativa (baseline)

| Execução | Arquivos | Testes | Falhas | Aprovados | Duração |
|----------|----------|--------|--------|-----------|---------|
| 22/11 — antes da P2.1 | 22 | 240 | **7** | 233 | 16,62s |
| P2.1 — `--pool=forks --singleFork --testTimeout=30000` | — | 135 | **42** | 93 | 492s |
| E5.7.1 — configuração padrão | 23 | 254 | **7** | 247 | 15,97s |

**Conclusão:** o delta 240 → 254 é exatamente +14 (o arquivo novo de normalização), e 233 → 247 é +14 aprovados. O baseline de 7 falhas é idêntico antes e depois da P2.1. As 35 falhas extras no log da P2.1 são artefatos da configuração de execução adotada naquela fase.

---

## 4. Relação individual das 42 falhas

### 4.1 Sete falhas REAIS — pré-existentes (`dashboard_etapa_c.test.jsx`)

| # | Teste (título no log) | Erro | Classificação |
|---|-----------------------|------|---------------|
| 1 | `dashboard — o card Conta Investimento BTG` (com extrato do mês) | `Unable to find: Conta Investimento BTG` | Teste desatualizado |
| 2 | idem (card do caixa local / sem extrato) | `Unable to find: Conta Investimento BTG` | Teste desatualizado |
| 3 | idem (`/Saldo de set/2026, último...`) | `Unable to find: /Saldo de set\/2026/` | Teste desatualizado |
| 4 | idem (`/Saldo de 30/09/2026...`) | `Unable to find: /Saldo de 30\/09\/2026/` | Teste desatualizado |
| 5 | idem (movimento sem composição) | `Unable to find: Conta Investimento BTG` | Teste desatualizado |
| 6 | `dashboard — competência SEM balancete` (posição do mês) | `Unable to find: Conta Investimento BTG` | Teste desatualizado |
| 7 | idem (competência incompleta não cai em "sem movimento") | `Unable to find: Conta Investimento BTG` | Teste desatualizado |

**Causa raiz:** o teste espera o texto `Conta Investimento BTG`, que existe **apenas no próprio teste**. A fixture define `aplicacao_nome: 'Aplicação Financeira'` e o componente `Dashboard.jsx` foi evoluído (comentários internos citam `Conta Investimento BANCO EXEMPLO` e a lógica agora seleciona `aplicacaoDoCartao` a partir de `aplicacoesDoMes`). Expectativa de UI defasada em relação ao componente — **problema real de código, porém anterior à P2.1**.

### 4.2 Trinta e cinco falhas INDUZIDAS pela configuração `--singleFork`

| Arquivo | Qtd. | Erros | Classificação |
|---------|------|-------|---------------|
| `auth_login.test.jsx` | 4 | 1 timeout + 3 `Found multiple: button "Esqueci minha senha"` | Vazamento de DOM / sobrecarga |
| `auth_redefinir.test.jsx` | 5 | 1 timeout + 4 `Found multiple: alert/button "Salvar senha"` | Vazamento de DOM / sobrecarga |
| `conciliacao.test.jsx` | 2 | 1 `AssertionError: <button> to be null` + 1 `Found multiple: /Nenhuma pendencia visivel/` | Vazamento de DOM |
| `contas_mapeadas.test.jsx` | 6 | `Found multiple: tab /Identificações/, "Nova conta", alert, "Caixa Local"` (×2) | Vazamento de DOM |
| `envio_documentos.test.jsx` | 9 | `Found multiple: "Balancete mensal"` (×9) | Vazamento de DOM |
| `importacao_extrato.test.jsx` | 9 | `Found multiple: /Caixa Local/, "Confirmar importação" (×4), "Arquivo de extrato" (×4)` | Vazamento de DOM |

**Total induzido:** 32 `Found multiple elements` + 2 timeouts + 1 AssertionError = **35**.

**Causa:** `--pool=forks --poolOptions.forks.singleFork=true` executou todos os arquivos em um único processo, compartilhando o `document` do jsdom entre suítes; o cleanup do Testing Library não acompanhou a sobrecarga, deixando elementos de testes anteriores no DOM. Com a configuração padrão (pool isolado por arquivo): **0** `Found multiple`, **0** timeouts, execução em 16s.

---

## 5. Evidências de reprodução

| Teste / comando | Resultado |
|-----------------|-----------|
| `npx vitest run tests/auth_login.test.jsx` (isolado, padrão) | ✅ 5/5 — EXIT 0 (199s, ambiente lento) |
| `npx vitest run tests/dashboard_etapa_c.test.jsx` (isolado, padrão) | ❌ 7 falhas / 25 passados — reproduz as 7 reais |
| `npx vitest run --reporter=dot` (suíte, padrão) | ❌ 7 falhas / 247 passados (23 arquivos, 16s) |
| `npx vitest run --pool=forks --singleFork ...` (P2.1) | ❌ 42 falhas / 93 passados (492s) |
| `npm run check:tipos` | ✅ OK |
| `npm run build` | ✅ EXIT 0 — `built in 959ms`, `404.html` gerado |

---

## 6. Correções

**Nenhuma correção de código foi aplicada.** A investigação foi exclusivamente diagnóstica.

| Item | Correção recomendada | Status |
|------|----------------------|--------|
| 35 falhas induzidas | Usar a configuração padrão do Vitest (sem `--singleFork`). Já validado: 7 falhas, 16s. Nenhuma alteração de arquivo necessária. | Aplicada na verificação |
| 7 falhas reais | Atualizar a expectativa de `dashboard_etapa_c.test.jsx` para o nome real da aplicação exibida pelo componente. **Alteração relevante em teste** — exige definição do comportamento esperado pelo domínio. | **Aguardando autorização** |

**Por que não corrigi as 7 agora:** trocar a expectativa do teste poderia enfraquecer a validação se feito sem confirmar qual nome a aplicação deve exibir (o componente cita `BANCO EXEMPLO`, a fixture `Aplicação Financeira`). Requer decisão de produto/domínio, não apenas ajuste mecânico.

---

## 7. Resultados finais

| Verificação | Resultado |
|-------------|-----------|
| Suíte completa (config padrão) | 247 aprovados / 7 falhas (254 testes, 23 arquivos, 16s) |
| Typecheck | ✅ OK (tsc 5.9.3) |
| Build | ✅ OK (EXIT 0) |
| Comparação com situação inicial | Baseline de 22/11: 233/240, 7 falhas → agora 247/254, 7 falhas (delta +14 devido ao arquivo novo, todos aprovados) |

---

## 8. Contagem Git

| Momento | Entradas |
|---------|----------|
| Inicial (E5.7.1) | 158 |
| Final (E5.7.1) | 160 |

Novas entradas: `docs/diario-de-bordo/` (diretório) e `docs/RELATORIO_E5_7_1_INVESTIGACAO_FALHAS.md`. Nenhum `git add`, commit, push, reset ou clean executado.

---

## 9. Confirmação de preservação

- ✅ `docs/DIARIO_DE_BORDO.md` preservado integralmente (não apagado, não reescrito).
- ✅ Nenhuma migration, SQL, Supabase, dado financeiro, classificação ou decisão humana alterada.
- ✅ Processos do usuário (Vite e Supabase local) preservados — nenhum encerramento indiscriminado.
- ✅ Nenhum deploy, P2.2 não iniciada.

**PARE AO FINAL. Aguardando avaliação antes de qualquer avanço para P2.2.**
