# RELATÓRIO — RECUPERAÇÃO SELETIVA DO DASHBOARD (LOCAL)

**Projeto:** ANPEREZ Condomínios  
**Fase:** recuperação autorizada do Dashboard — outubro/2026  
**Data:** 24/11/2026  
**Classificação:** **APROVADA** — dados agregados recuperados no ambiente local, sem tocar em lançamentos, classificações, decisões ou banco remoto.

> Valores reais são mascarados neste arquivo versionado (`XX.XXX,XX`), conforme `AGENTS.md`. As origens locais são `dados_trabalho\documentos\2026-10\`, `dados_trabalho\monitor_btg\monitor_btg_dados.json` e a origem somente leitura do aplicativo antigo.

---

## 1. Backups encontrados e possibilidade de recuperação

| Backup | Conteúdo | Uso |
|---|---|---|
| `dados_trabalho/backup_remoto_17_11/01_public_schema.sql` | Schema público | Referência de estrutura |
| `02_public_data.sql` | **Sem linhas** em `competencias`, `fontes_importacao`, `lancamentos`, `serie_historica_resumo`, `status_competencia` | **Não serve** para recuperar dados |
| `03_storage_schema.sql`, `04_storage_data.sql` | Storage | Não relate aos indicadores |
| `05/07_migrations_history*.sql` | 21 versões (até `20261112001900`) | Base para o diagnóstico de prontidão remota |

Não existe backup local anterior a 24/11/2026 21:22:10 UTC com os dados do Dashboard. Portanto, a recuperação foi feita a partir dos **documentos originais validados**, sem restaurar o banco inteiro.

---

## 2. Dados recuperados e origens

| Objeto | Origem | Hash SHA-256 (registrado no banco) |
|---|---|---|
| `fontes_importacao` — balancete | `dados_trabalho/documentos/2026-10/balancete_2026-10.pdf` | `2583f6b7…c7285e4eaf` |
| `fontes_importacao` — caixa local | `dados_trabalho/documentos/2026-10/despesas_locais_2026-10.pdf` | `82474dcd…65353b6` |
| `fontes_importacao` — extrato de aplicação | origem somente leitura (`Extrato de Conta Investimento_Extrato BTG - Outubro de 2026.pdf`) | `0be4ed43…10d726ca3b0` |
| `serie_historica_resumo` | Parser `scripts/importador/parsers/balancete.py` via `promocao.promover()` | 6 linhas (4 fundos + `SALDO FINAL`) |
| `balancete_composicao` | Mesmo parser | 31 linhas (4 seções) |
| `caixa_local_competencia` | Parser `despesas_locais.py` | 1 linha |
| `status_competencia` | `promover()` | balancete e caixa local `importado` |
| `aplicacao_financeira_competencia` | `dados_trabalho/monitor_btg/monitor_btg_dados.json` → `2026-10.resumo` | 1 linha (APL / BTG) |

Validações cruzadas executadas **antes** da escrita: V1 a V6 aprovaram. V7 (saldo anterior versus competência anterior) foi ignorada porque não existe competência 2026-09 — nenhum valor foi inferido.

Decisão técnica registrada: em `aplicacao_financeira_competencia`, `impostos_tarifas = 0` porque o `resgates = XX.XXX,XX` já é o valor líquido da conta corrente; o IR sobre resgates do extrato BTG está embutido nessa composição e não foi descontado uma segunda vez (o CHECK `aplicacao_financeira_equacao` exige exatamente essa não duplicação).

---

## 3. Contagens antes/depois

| Objeto | Antes | Depois |
|---|---:|---:|
| `lancamentos` | 14 | **14 (inalterado)** |
| `lancamento_rubrica` | 14 | 14 |
| `staging_lancamentos` | 0 | 0 |
| `serie_historica_resumo` (2026-10) | 0 | **6** |
| `balancete_composicao` (2026-10) | 0 | **31** |
| `caixa_local_competencia` (2026-10) | 0 | **1** |
| `aplicacao_financeira_competencia` (bf34…) | 0 | **1** |
| `fontes_importacao` | 2 | **5** |
| `status_competencia` | 1 | **3** |
| `documentos` / `documento_lancamento` | 0 | 0 |
| `fn_aprovar_staging` | 0 chamadas | **0 chamadas** |

Transação única com `commit` após verificação; a primeira tentativa (com IR duplicado) foi revertida por `ROLLBACK` antes de qualquer persistência.

---

## 4. Resultado visual funcional

Com o usuário real `auditor@niagara.perez`:

- `v_meus_condominios` → apenas **Residencial Quinta da Niágara** (`11111111-…`).
- `v_saldos_fundos_competencia` → 5 fundos + linha `total`; saldo final da administradora = **XX.XXX,XX**; fundos CC/BENF/FR/PINT/SAL conferem com o PDF de 16/11.
- `v_saldos_aplicacoes` → Aplicação Financeira (BTG) com saldo atual **XX.XXX,XX**, saldo anterior **XX.XXX,XX**, aportes **XX.XXX,XX**, rendimentos **XX.XXX,XX**, resgates **XX.XXX,XX** — mesmos valores do PDF; "Aplicação Reserva de Pintura" permanece sem extrato, como no PDF.
- `v_caixa_local` → créditos/débitos **XX.XXX,XX**, saldo **0,00**, a comprovar **0,00**.
- `v_balancete_composicao` → 11 receitas ordinárias, 10 despesas ordinárias, 6 receitas extraordinárias, 4 despesas extraordinárias — habilita o gráfico de categorias.
- `v_cobertura_competencias` → extrato, balancete e caixa local `importado`; `planilha_resumo` `sem_fonte` — idêntico ao PDF.

**Interpretação:** "sem saldo carregado" e "sem movimento no período" foram eliminados. O badge "sem conciliação" não foi usado para esconder dados: as conciliações e pendências ainda são **fixtures**, portanto esses dois painéis não reproduzem fielmente o PDF e foram listados como pendência. Não foi feita confirmação visual em navegador nesta etapa; a validação é por consulta às views com a identidade real.

Testes de regressão local após a carga: `13_auditoria_hibrida.test.sql` 12/12, `28_ingestao_metadados.test.sql` 43/43, `05_drift_grants.test.sql` todas as verificações OK.

---

## 5. Pendências para outubro/2026

1. `planilha_resumo` continua `sem_fonte` — como no PDF; não preencher.
2. `conciliacoes` e `pendencias` ainda contêm fixtures sintéticas; os números reais de 7 pendências e da divergência do PDF não foram restaurados.
3. `v_resultado_liquido` ainda lê os 14 lançamentos sintéticos; os indicadores do PDF vêm de `v_saldos_fundos_competencia`, já recuperados.
4. 3 candidatos a transferência, associação BENFEITORIAS e as 37 + 11 decisões permanecem pendentes — nenhuma promoção.
5. Classificações analíticas dos 575 lançamentos do piloto seguem fora do banco.

---

## 6. Diagnóstico de prontidão do Supabase remoto

| Item | Situação |
|---|---|
| Migrations | Backup de 17/11 registra 21 versões (até `20261112001900`); local registra 35. Faltam no remoto, no mínimo, `20261113002000` a `20261124000400` (14 migrations), incluindo P1 e P2.5b.
| Tabelas novas | `documento_lancamento`, `config_subtipo_documental`, `documento_extracao` e colunas `enviado_por`/`subtipo_documental` ausentes no backup remoto |
| RLS / grants | Padrão local: ENABLE+FORCE, revoke triplo, FKs compostas, 16 triggers de auditoria — deve ser conferido no remoto após publicação das migrations |
| RPCs/views | P1 (6 RPCs) e views de conciliação/saldos posteriores a 17/11 ausentes no backup; `fn_resumo`, `fn_auditoria_tecnica` e demais precisam ser revalidadas |
| Storage | Buckets `documentos`/`anexos` e policies por prefixo já existiam em 17/11; nenhuma alteração local de Storage nesta etapa |
| Importador | Compatível com o schema local; `promocao.py` grava só tabelas de apoio e não chama `fn_aprovar_staging` |
| Dados | Remoto não foi consultado por escrita nem por leitura nesta etapa; o diagnóstico usa apenas o backup local de 17/11 |

**Não foi executada nenhuma escrita, migration, upload ou publicação remota.**

---

## 7. Plano de publicação por competência (proposto, não executado)

1. **Pré-publicação:** aplicar no remoto as 14 migrations ausentes, em ordem, com reaplicação idempotente e bateria pgTAP completa.
2. **2026-10:** publicar somente as tabelas de apoio (série histórica, composição, caixa local, aplicações, fontes e status), com os hashes acima; **não** publicar os 14 lançamentos sintéticos; não aprovar staging.
3. **2025-05:** revalidar hashes 4/4 e 6/6; carregar apenas agregados conciliados; manter 366 INFERIDO e 209 AMBÍGUO como pendentes.
4. **2025-06 a 2026-09:** repetir validação V1–V7 por competência usando os PDFs/XLS da origem; publicar somente após equações fecharem.
5. **2023-07 a 2024-06:** extratos antigos disponíveis; classificar como histórico parcial, sem inferir balancete.
6. **Critérios de aceite por competência:** soma dos fundos = saldo final, caixa local fecha, 0 duplicatas, hashes idênticos, 0 promoções, 0 decisões confirmadas automaticamente.

---

## 8. Confirmações

- Nenhum Supabase remoto foi acessado para escrita; nenhuma credencial remota foi usada.
- Nenhuma migration foi criada ou aplicada nesta etapa.
- Nenhum documento original foi alterado; a origem `C:\Users\andre\Desktop\condominio` foi somente lida.
- Nenhum lançamento, classificação, decisão humana, transferência ou associação BENFEITORIAS foi alterado.
- Nenhum `git add`, commit, push, reset, clean ou deploy.
- `docs/DIARIO_DE_BORDO.md` preservado.

**PARE — aguardando autorização para publicação remota.**
