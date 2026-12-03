# E6.7.1-B — Implementação da robustez da compilação e análise progressiva

**Data:** 30/11/2026
**Referência obrigatória:** `docs/RELATORIO_E6_7_1_B_DIAGNOSTICO_ROBUSTEZ.md`.
**Classificação: IMPLEMENTAÇÃO CONCLUÍDA COM RESSALVAS — aguardando avaliação.**

---

## 1. Escopo

Implementadas as correções de robustez da compilação: assinatura SHA-256, histórico append-only, gerações, substituição transacional de resultados obsoletos, persistência do resumo declarado do extrato, colunas de ressalva nos indicadores, estados analíticos e pendências com impacto. Aplicações em Local e DEV. **Não** executado: `db reset`, exclusão de dados históricos, importação/processamento/aprovação/compilação/reconciliação de outubro, deploy, commit ou push. PROD não foi acessado.

---

## 2. Migrations criadas e aplicadas

| Migration | Conteúdo |
|---|---|
| `20261130000100_fingerprint_geracoes_resumo.sql` | tabela `extrato_resumo_competencia`; coluna `pendencias.impacto`; `fn_fingerprint_competencia`; `compilacao_execucoes` append-only com trigger; `geracao_id` nas quatro tabelas compiladas; colunas `fingerprint`, `geracao_id`, `status_analise`, `ultima_execucao_id` em `compilacao_competencia`; grants mínimos a `app_owner` |
| `20261130000200_compilacao_robusta.sql` | `fn_compilar_competencia`, `fn_status_compilacao` e `fn_importar_extrato_web` atualizados |
| `20261130000300_views_indicadores.sql` | `v_resultado_liquido` (+`transferencias_identificadas`, +`ressalva`) e `v_saldos_fundos_competencia` (filtro explícito contra `SALDO FINAL`) |

Local e DEV: **74/74** migrations registradas (`máx 20261130000300`).

---

## 3. Fingerprint determinístico

`fn_fingerprint_competencia(p_competencia_id)` devolve SHA-256 hex de um `jsonb_build_object` canonizado, com `jsonb_agg(... order by id)` em cada conjunto, cobrindo:

- competência (ano/mês);
- `lancamentos` (fundo, conta, valor, tipo, status, classificação, chave, grupo de transferência, estorno);
- `lancamento_rubrica` (rubrica, fundo, status, origem, confiança);
- `staging_lancamentos` (status, fundo/rubrica sugeridos, classificação original, chave, valor, tipo, competência e digest de `dados_origem`);
- `transferencias_internas`;
- `pendencias` (inclusive `impacto`);
- `fontes_importacao` (status, tipo_envio, versão);
- `processamento_documentos` (status, tipo, digest de `resultado`);
- `processamento_itens` (classificação, digest de `dados`);
- `extrato_resumo_competencia` (valores declarados).

Não depende de `now()` nem de contagens. Detecta inclusões, alterações e **remoções** porque o conjunto é recalculado integralmente a cada chamada. `aprovacoes_count` permanece apenas como informação auxiliar.

`fn_status_compilacao` compara `fingerprint` armazenado com `fingerprint_atual` e devolve `requer_recompilacao`.

---

## 4. Histórico, gerações e recompilação transacional

- `compilacao_execucoes` é **append-only**: trigger impede `DELETE` e só aceita `UPDATE` de `em_andamento → concluida|erro`, sem alterar id, tenant, competência, versão, geração, fingerprint ou usuário.
- Cada execução registra id, condomínio, competência, versão, `geracao_id`, fingerprint, usuário, data, status, contagens, pendências e erro.
- As quatro tabelas compiladas receberam `geracao_id`; linhas legadas permanecem com `NULL` e **nunca** são removidas.
- `fn_compilar_competencia`:
  1. valida papel auditor e tenant pela competência (`42501` para competência inexistente, sem enumeração);
  2. toma `pg_advisory_xact_lock` por `(condominio_id, competencia_id)` — compilações concorrentes serializam;
  3. calcula fingerprint e versão;
  4. cria a execução e uma nova geração;
  5. **exclui somente** linhas cuja `geracao_id` pertence a execuções `concluida` anteriores da mesma competência/condomínio;
  6. insere/upserta o conjunto atual com a nova geração;
  7. registra contagens, pendências, `status_analise` e conclui a execução — tudo em uma única transação;
  8. em caso de erro, marca a execução como `erro`, devolve `status: 'erro'` e desfaz as alterações da geração incompleta.

---

## 5. Resumo declarado do extrato

`fn_importar_extrato_web`, que antes apenas validava `p_resumo`, agora persiste em `extrato_resumo_competencia`: saldo inicial, saldo final, créditos e débitos **declarados**, mais créditos/débitos e saldo **calculados** a partir das linhas, com fonte, competência, importação, data e usuário. Declarado e calculado ficam em colunas distintas — um não substitui o outro.

Isso permite exibir saldo inicial/final mesmo quando somente o extrato foi enviado. O caminho Python (`e6643_integrar_staging.py`) não fornece `p_resumo`; nesse caso a tabela permanece sem linha e a limitação é sinalizada por `fn_status_compilacao`.

---

## 6. Indicadores corrigidos

- **`v_resultado_liquido`**: novas colunas `transferencias_identificadas` e `ressalva`. Sem transferências cadastradas, o resultado operacional continua disponível, mas acompanhado de aviso de que está sujeito a revisão. `usePainel.js` e `ExtratoTela.jsx` exibem a ressalva.
- **`v_saldos_fundos_competencia`**: o ramo `TOTAL` já exigia `fundo_id IS NOT NULL` (o que excluía a linha `SALDO FINAL`); acrescentado filtro explícito `rubrica_alias <> 'SALDO FINAL'` nos dois ramos. Teste confirma `TOTAL == soma dos fundos`.

---

## 7. Estados analíticos e natureza da informação

Dois conjuntos distintos, nunca confundidos:

| Natureza da informação | Onde aparece |
|---|---|
| Declarada | `extrato_resumo_competencia`, com `origem = 'declarado_no_extrato'` |
| Calculada | `fn_resumo`, `v_resultado_*`, `v_lancamentos_com_documentos`, tabelas compiladas |
| Verificada | Somente após reconciliação (`status_competencia` conciliado/fechado) |

| Estado do indicador | Critério |
|---|---|
| `pendente_documentacao` | sem compilação |
| `calculado` | extrato aprovado e compilado |
| `complementado` | pelo menos uma fonte complementar compilada |
| `divergencia` | reconciliação apontou divergência |
| `conciliado` | competência conciliada/fechada |

O estado vem de `compilacao_competencia.status_analise` e é exposto por `fn_status_compilacao` com fonte principal, documentos complementares, data de atualização e limitações. A interface mostra o estado no badge da tela de conciliação.

---

## 8. Pendências com impacto

`pendencias.impacto` (`impede` | `limita`) diferencia "bloqueia a conclusão" de "permite resultado com ressalva". `fn_status_compilacao` devolve contagens por impacto e uma lista de limitações em linguagem neutra, por exemplo:

- "sem balancete, caixa local ou aplicações: indicadores complementares aguardando";
- "transferências internas ainda não identificadas; resultado operacional sujeito a revisao";
- "saldo inicial/final não declarado no extrato".

Nenhuma mensagem atribui erro à administradora ou ao síndico; divergência é tratada como estado a esclarecer, não como acusação.

---

## 9. Análise com extrato isolado

Com apenas o extrato aprovado e compilado, o sistema disponibiliza: créditos, débitos, movimentação líquida, evolução de lançamentos, itens sem classificação, pendências documentais (`v_documentos_competencia`) e saldos declarados quando presentes. Com ressalvas: despesas por classificação/confiança e resultado líquido. Aguardando documentos: saldos por fundo, composição, caixa local, aplicações e conciliação. Nenhum dado ausente é preenchido como fato.

---

## 10. Testes

### 10.1 Backend

```
python -m pytest scripts/importador/tests -q
110 passed
```

Os 19 cenários exigidos passaram: nova aprovação, rejeição pós-aprovação, reclassificação, mudança de fundo, mudança de rubrica, alteração de competência, alteração de dados de origem, exclusão de lançamento, documento complementar, fingerprint estável, substituição de obsoletos, preservação de legado, concorrência, saldo declarado, resultado líquido com ressalva, saldos sem dupla contagem, análise só com extrato, isolamento entre condomínios e equivalência estrutural.

Todos com fixtures artificiais e transação revertida. Concorrência foi provada por lock advisory com `statement_timeout` e savepoint. Após a execução: zero condomínios sintéticos, zero execuções residuais, nenhum staging ou lançamento novo em nenhum ambiente.

### 10.2 Frontend

```
npm test -- --run
29 arquivos, 362 testes aprovados
```

### 10.3 DEV

Verificação somente leitura: 74/74 migrations, mesmas colunas/índices/RLS/trigger/funções/views do Local, nenhum grant indevido a `anon`/`authenticated` nas tabelas novas, `fn_fingerprint_competencia` retornando 64 caracteres, `fn_status_compilacao` recusando competência inexistente com `42501`. **Nenhuma compilação, aprovação ou importação foi executada no DEV.**

---

## 11. Ambientes e segurança

| Item | Local | DEV |
|---|---|---|
| Migrations | 74 / `20261130000300` | 74 / `20261130000300` |
| Colunas `geracao_id` | 4/4 | 4/4 |
| Tabelas novas com RLS + FORCE | 2/2 | 2/2 |
| Trigger append-only | presente | presente |
| Funções SECURITY DEFINER / owner `app_owner` | 3/3 | 3/3 |
| Grants indevidos nas tabelas novas | 0 | 0 |
| Lançamentos (históricos) | 778 | 4 |
| Staging | 0 | 5 (histórico) |
| Execuções de compilação | 0 | 0 |

PROD intocado. Docker Desktop foi iniciado para trazer o Supabase Local de volta (sem reset); nenhum volume ou dado foi recriado.

---

## 12. Proteção de outubro/2026

Nenhum documento real de outubro foi processado, importado, aprovado, rejeitado, compilado ou reconciliado. Nenhum staging ou lançamento real de outubro foi criado. O teste do usuário na interface permanece intacto.

---

## 13. Ressalvas

1. A suíte sintética completa rodou no **Local**; no DEV a validação foi estrutural e de segurança por consultas somente leitura (não há DSN de escrita disponível sem credencial interativa, e nenhuma compilação real foi autorizada).
2. `fn_importar_extrato_web` persiste o resumo no caminho do navegador; o caminho Python não informa resumo, então saldos declarados não existem nesse caso — a limitação é reportada.
3. `fn_compilar_competencia` não lança exceção em caso de erro interno: devolve `status: 'erro'` e registra a execução como `erro`. Chamadas que esperam exceção precisam inspecionar o retorno.
4. A tela de Extratos exibe a ressalva de transferências; a tela de Dashboard continua mostrando os números calculados, sem estado analítico próprio por indicador — o estado consolidado está na tela de Conciliação.
5. Front alterado no working tree; nenhum deploy foi feito.
6. Git: HEAD `3e3b5fe`; sem commit, push, merge ou deploy.

---

## 14. Critérios de aceite

| Critério | Status |
|---|---|
| Fingerprint confiável e determinístico | ✅ |
| Detecção das alterações relevantes (19 cenários) | ✅ |
| Histórico append-only e gerações identificáveis | ✅ |
| Recompilação transacional e segura (lock advisory) | ✅ |
| Resultados obsoletos removidos sem apagar legado | ✅ |
| Resumo do extrato persistido | ✅ |
| Views financeiras corrigidas | ✅ |
| Estados analíticos e natureza da informação | ✅ |
| Pendências com impacto | ✅ |
| Análise inicial com extrato isolado | ✅ |
| Testes aprovados (110 + 362) | ✅ |
| Local e DEV estruturalmente equivalentes | ✅ |
| PROD e outubro/2026 preservados | ✅ |

---

## 15. Encerramento

**IMPLEMENTAÇÃO CONCLUÍDA COM RESSALVAS.** A compilação agora detecta qualquer alteração relevante por assinatura, substitui resultados obsoletos de forma transacional e preserva histórico e linhas legadas; o extrato isolado já sustenta a primeira análise financeira, com origem, ressalvas e pendências explícitas.

**Não foi iniciada a E6.7.2. Encerrar e aguardar avaliação e autorização do usuário.**
