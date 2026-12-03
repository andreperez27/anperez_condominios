# RELATÓRIO — E6.1: RECUPERAÇÃO HISTÓRICA COMPLETA DO QUINTA DA NIÁGARA

**Projeto:** ANPEREZ Condomínios  
**Fase:** E6.1 — recuperação agregada no banco LOCAL  
**Data:** 25/11/2026  
**Classificação:** **APROVADA**

> Valores financeiros reais são mascarados (`XX.XXX,XX`) neste documento versionado, conforme `AGENTS.md`. A matriz integral com hashes e comprovantes está em `dados_migracao_niagara/08_relatorios/MATRIZ_COBERTURA_E61.md` (diretório ignorado pelo Git).

---

## 1. Matriz de competências

A matriz final foi construída a partir de:

- `dados_migracao_niagara/00_inventario/manifest.json` (hashes e caminhos de origem);
- `dados_migracao_niagara/05_validacoes/matriz_e61.json` (validação por competência);
- `dados_migracao_niagara/03_json_normalizados/competencias_encontradas.json`;
- consultas somente leitura ao banco local para situação das fontes.

Cada linha registra: competência, presença de extrato/balancete/caixa local/aplicações/outros, hash e integridade, situação da extração, situação da conciliação por fonte, pendências/divergências, elegibilidade e se foi recuperada.

**Resultado:**
- **18 competências elegíveis e validadas:** 2025-05 a 2026-10.
- **12 competências com apenas extrato anterior:** 2023-07 a 2024-06 — sem balancete/caixa local, portanto **não elegíveis** para recuperação agregada sem inferência.
- **Demais meses encontrados em nomes/textos:** 2020-01, 2020-04 a 2020-09, 2023-01/02, 2025-01/02, 2026-11 — classificados como "AGUARDANDO ANÁLISE"; nenhum valor foi inferido.
- `planilha_resumo` permanece `sem_fonte` em todas as competências — ausência documental preservada, como no PDF de referência.

---

## 2. Validação por competência

Para cada mês de 2025-05 a 2026-10 foram executados os parsers reais (`parse_balancete`, `parse_despesas_locais`) e as validações cruzadas V1–V7 do importador:

| Verificação | Resultado |
|---|---|
| Saldo inicial vs competência anterior (V7) | Aprovado quando existed competência anterior carregada |
| Soma dos fundos = `SALDO FINAL` (V1) | ✅ 18/18 |
| Créditos/débitos da Conta Condomínio = receitas/despesas ordinárias (V2/V3) | ✅ 18/18 |
| Receitas/despesas extraordinárias = demais fundos (V4/V5) | ✅ 18/18 |
| `CAIXA LOCAL` = débitos do PDF de despesas locais (V6) | ✅ 18/18 |
| Integridade SHA-256 dos arquivos | ✅ 18/18 |
| Competências reprovadas | **0** |

As competências foram processadas em ordem cronológica para que V7 pudesse usar o saldo final real do mês anterior.

**Divergência preservada:** no histórico de aplicações BTG, `2025-07` declara saldo anterior `XX.XXX,XX` enquanto `2025-06` termina em `XX.XXX,XX` (diferença de `XX,XX`). A equação interna de cada linha foi mantida; **nenhuma correção artificial foi aplicada** e a divergência ficou registrada como pendência.

---

## 3. Recuperação local

Foram gravados **somente** dados agregados e de proveniência. Nenhum lançamento individual foi promovido.

| Objeto | Antes | Depois |
|---|---:|---:|
| `lancamentos` | 14 | **14 (inalterado)** |
| `lancamento_rubrica` | 14 | 14 |
| `documento_lancamento` | 0 | 0 |
| `competencias` (cond. Quinta da Niágara) | 2 | 19 |
| `fontes_importacao` | 5 | 57 |
| `serie_historica_resumo` | 8 | 105 |
| `balancete_composicao` | 31 | 567 |
| `caixa_local_competencia` | 1 | 18 |
| `aplicacao_financeira_competencia` | 1 | 18 |
| `status_competencia` | 3 | 54 |
| `documentos` | 0 | 0 |

Origens:
- balancete e caixa local: `dados_trabalho/documentos/AAAA-MM/`;
- extratos: mesmos arquivos, com hash conferido contra o manifesto da E6.0;
- aplicações: `dados_trabalho/btg_historico/carga_btg_historico.json` (2025-05 a 2026-08), `dados_trabalho/monitor_btg/monitor_btg_dados.json` (2026-09/10) e PDF BTG de setembro lido somente para hash;
- 2026-10 já estava recuperado na etapa anterior e **não foi reprocessado**.

`fn_aprovar_staging` **não foi chamado**. Classificações, decisões pendentes, 3 candidatos a transferência e a associação BENFEITORIAS permanecem intactos.

---

## 4. Dashboard

Com o usuário real `auditor@niagara.perez`, as views passaram a retornar indicadores para as 18 competências:

- `v_saldos_fundos_competencia`: linha `total` para cada mês, com saldo inicial, créditos, débitos e saldo final reconstruídos;
- cards de receitas/despesas e resultado: derivados de `Conta Condomínio` (`saldos`), não de lançamentos sintéticos;
- `v_caixa_local`: 18 linhas, saldo `0,00`;
- `v_saldos_aplicacoes`: posição mensal da Aplicação Financeira; a Aplicação Reserva de Pintura permanece sem extrato, como no PDF;
- `v_balancete_composicao`: 567 linhas, habilitando "Despesas por categoria";
- `v_cobertura_competencias`: extrato, balancete e caixa local `importado`; `planilha_resumo` `sem_fonte`;
- evolução histórica: série mensal de 2025-05 a 2026-10 disponível.

Competências parciais são identificadas pela cobertura `sem_fonte` em `planilha_resumo`; nenhum valor foi preenchido por suposição.

A validação foi feita por consulta às views com a identidade real; não houve sessão de navegador automatizada nesta etapa.

---

## 5. Pendências para publicação remota

1. Aplicar no remoto as 14 migrations ausentes (backup de 17/11 registra 21; local registra 35), incluindo P1 e P2.5b.
2. Publicar primeiro os agregados validados de 2025-05 a 2026-10, com hashes e fontes; **não** publicar os 14 lançamentos sintéticos.
3. Manter 366 INFERIDO, 209 AMBÍGUO, 37 + 11 decisões, 3 pares de transferência e BENFEITORIAS como pendentes.
4. Revisar a divergência de continuidade da aplicação em 2025-07 antes de qualquer conciliação automática.
5. Confirmar RLS, grants, RPCs, views e Storage no remoto por leitura autorizada.
6. Nenhuma classificação deve ser promovida sem decisão humana documentada.

---

## 6. Confirmações

- Nenhuma escrita no Supabase remoto; nenhuma migration remota; nenhum upload remoto.
- Nenhum documento original foi modificado; a origem do aplicativo antigo foi somente lida.
- Nenhum `fn_aprovar_staging`, promoção de lançamento, confirmação de transferência ou decisão humana.
- Nenhum `git add`, commit, push, reset, clean ou deploy.
- `docs/DIARIO_DE_BORDO.md` preservado integralmente.

**PARE — aguardando autorização para publicação remota.**
