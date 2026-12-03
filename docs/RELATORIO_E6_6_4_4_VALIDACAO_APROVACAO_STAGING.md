# E6.6.4.4 — Validação funcional e preparação da aprovação de staging

**Data:** 29/11/2026
**Etapa:** resolução das pendências estruturais, validação funcional da aprovação humana e preparação para a importação de outubro/2026.
**Classificação: APROVADA COM RESSALVAS.**

---

## 1. Escopo

Executado: análise e correção de código, migrations aditivas, aplicação controlada no DEV e no Local, testes com dados artificiais em transações revertidas e validação funcional do fluxo de staging.

**Não executado:** `supabase db reset`, exclusão/sobrescrita de dados, importação dos documentos reais de outubro, aprovação de staging real, criação de lançamentos reais, atualização de agregados, alterações em PROD, deploy, commit ou push.

Os 778 lançamentos existentes no Local foram preservados. Nenhum documento real de outubro foi lido para fins de importação.

---

## 2. PENDÊNCIA 1 — Divergência estrutural do Local

### 2.1 Diagnóstico conclusivo

O ledger do Local estava em `20261124000500` (56 versões) enquanto o repositório tinha 66 arquivos. As 10 versões ausentes eram:

| Versão | Situação constatada no Local |
|---|---|
| `20261125000100` | **Supersedida**: a view `v_lancamentos_com_documentos` já estava na definição mais nova (com `classificacao_pendente` e `conta_mapeada`), grants, owner e entrada em `config_grants_permitidos` presentes. Reaplicar falharia com `cannot drop columns from view`. |
| `20261126000200` | Efeitos presentes (colunas derivadas da view). |
| `20261126000300` | Efeito presente (`app_owner` sem `CREATE` em `public`). |
| `20261127000100` | **Ausente**: constraint `serie_historica_bloco` aceitava só `conta` e `aplicacao_financeira`. |
| `20261127000200` | **Parcial**: existiam `fn_validar_subtipo_documental` e o trigger, mas faltava `fn_resolver_subtipo_documental`. |
| `20261127000300` | Parcial: `fn_importar_extrato_web` existia em versão antiga. |
| `20261128000100` | **Ausente**: o retorno da função não continha `staging_ids_mapeados`. |
| `20261129000100` / `200` / `300` | Aplicadas manualmente em etapas anteriores; colunas, FKs, índices, policies e grants verificados. |

Dependência crítica identificada: `20261125000100` cria a view e `20261126000200` a substitui. Aplicar a primeira depois da segunda é impossível sem recriar a view — operação destrutiva, portanto **não executada**.

### 2.2 Recuperação incremental (sem reset)

1. Aplicadas individualmente, após verificação de efeito e dependência:
   - `20261127000100` — troca a constraint por uma versão compatível (mais permissiva: inclui `aplicacao_btg`). Nenhum registro reescrito.
   - `20261127000200` — cria/substitui as funções de subtipo e o trigger; concede `CREATE` a `app_owner` apenas dentro da migration e revoga ao final.
   - `20261127000300` — versão versionada de `fn_importar_extrato_web`.
   - `20261128000100` — retorno ampliado com `staging_ids_mapeados`.
2. Os oito restantes tiveram o efeito constatado no banco e foram marcados no ledger com `supabase migration repair --local --status applied`, sem reaplicar DDL.

**Resultado:** Local e DEV com **70/70** migrations registradas; nenhum reset, nenhuma exclusão, 778 lançamentos intactos. Compatibilidade DEV × Local verificada por consulta ao catálogo: constraint de bloco idêntica, `fn_resolver_subtipo_documental` presente em ambos, `fn_importar_extrato_web` na versão `28000100` em ambos, e mesmas colunas/índices/policies em `staging_lancamentos`.

### 2.3 Falhas preexistentes da suíte pgTAP

`supabase test db` continua com o mesmo conjunto de falhas de antes desta etapa — nenhuma nova falha foi introduzida:

- `05_drift_grants` — **passa** (lista permitida = lista real).
- `03_isolamento_condominios` — **passa** (7/7).
- Falhas remanescentes: `01` (1), `02` (5), `04` (3), `06` (22), `07` (14), `10` (2), `12` (5), `16` (6), `19` (3), `26` (3), `30` (1); três arquivos terminam com erro de plano (`00_guarda`, `08`, `21`, `22`).

Causa: base local com dados acumulados (as contagens esperadas pela fixture não batem com os 778 lançamentos) e diferenças de estado que só uma reconstrução limpa eliminaria. Como `db reset` não está autorizado, o diagnóstico fica registrado e a validação funcional foi feita com testes próprios em transação revertida.

---

## 3. PENDÊNCIA 2 — Competência financeira

### 3.1 Fontes avaliadas

| Fonte | Confiabilidade |
|---|---|
| `importacoes.iniciada_em` | **Baixa** — data de execução, não competência contábil. |
| `fontes_importacao.competencia_id` | Alta — vem da identificação documental. |
| `processamento_documentos.competencia_id` | Alta — espelha a fonte no processamento. |
| `staging_lancamentos.competencia_ano/mes` | Derivada, não é origem. |

A RPC `fn_aprovar_staging` já usa `fontes_importacao.competencia_id` como competência do lançamento, o que confirma a fonte canônica.

### 3.2 Solução canônica adotada

Migration `20261129000600_importacoes_competencia.sql`:

- adiciona `importacoes.competencia_id` (FK para `competencias`, nullable);
- adiciona `idx_importacoes_fonte_competencia (fonte_id, competencia_id)`;
- **sem backfill**: importações históricas não foram alteradas e têm a coluna nula.

Backend (`scripts/importador/integracao_staging.py`): `resolver_importacao()` agora busca/cria a importação por `(fonte_id, competencia_id)`. Importações com `competencia_id` nulo **não** são reaproveitadas — isso evita trocar a competência financeira por coincidência de mês. `p_periodo_inicio/fim` e `iniciada_em` deixam de ser usados como origem da competência.

Testes: a criação registra o `competencia_id` correto; uma importação histórica com coluna nula é ignorada; duas competências distintas geram importações distintas.

---

## 4. PENDÊNCIA 3 — Identificação de fundos

### 4.1 Estrutura verificada

| Relacionamento | Local | DEV |
|---|---|---|
| Fundos cadastrados | 8 | 10 |
| Fundos sem condomínio | 0 | 0 |
| Fundos inativos | 0 | 0 |
| Rubricas | 31 | 31 |
| Rubricas sem `fundo_padrao` | 0 | 0 |
| `contas_origem` | 133 | 22 |
| `contas_origem` sem rubrica | 114 | 3 |

Caminho do fundo: `contas_origem.fundo_id` (NOT NULL) para o reconhecimento, `rubricas.fundo_padrao` como padrão da rubrica, e `staging_lancamentos.fundo_sugerido_id` como sugestão carregada para a aprovação. `lancamentos.fundo_id` é NOT NULL e não há lançamento com fundo nulo em nenhum ambiente.

### 4.2 Problema encontrado e correção

`fn_aprovar_staging` copiava `s.fundo_sugerido_id` direto para `lancamentos.fundo_id` sem filtrar nulos. Um único item sem fundo identificável estourava o `NOT NULL` e **abortava o lote inteiro** — justamente o caso dos itens inferidos e dos códigos não mapeados.

Correção na migration `20261129000700_aprovacao_staging_segura.sql`:

- itens com `fundo_sugerido_id is null` ficam de fora do insert de lançamentos, **não são aprovados** e recebem pendência `Staging sem fundo identificavel`;
- nenhum fundo é atribuído automaticamente — a sugestão continua vinda apenas do mapeamento cadastrado;
- itens sem rubrica continuam gerando pendência de classificação, sem bloquear os demais.

Testes confirmam: com fundo nulo, zero lançamentos criados, staging permanece `novo` e a pendência é gravada.

---

## 5. PENDÊNCIA 4 — Aprovação humana

### 5.1 Auditoria de `fn_aprovar_staging`

| Aspecto | Antes | Depois / constatação |
|---|---|---|
| Permissão | `fn_e_membro(v_cond, 'auditor')` | Mantido; `v_cond` vem da fonte da importação, não do cliente |
| Condomínio | da fonte | Mantido, nunca da coluna do staging |
| Competência | `fontes_importacao.competencia_id` | Mantido — fonte canônica |
| Fundo | sem filtro, estourava NOT NULL | Filtrado; sem fundo fica pendente |
| Rubrica | via `contas_origem.rubrica_id` | Mantido; sem rubrica gera pendência |
| Tipo de movimento | obrigatório no insert | Mantido; ausente não aprova |
| Classificação original | não verificada | `inferido` exige decisão explícita |
| Classificação inferida | podia ser aprovada junto | Exige `p_decisoes[id] = 'aprovar'` (ou `{'decisao':'aprovar'}`) |
| Duplicidade | `on conflict (condominio_id, chave_natural)` + candidatas por tupla | Mantido |
| Auditoria | `auditoria_log` + trilha técnica | Mantido; rejeição também audita |
| Rejeição | **não existia** | Nova RPC `fn_rejeitar_staging` |
| Automatismo | nenhum gatilho automático | Nenhum; a RPC é sempre uma ação explícita de auditor |

Também foi corrigido o fato de o `update` para `aprovado` marcar registros que não tinham virado lançamento: ele agora usa a **mesma** elegibilidade do insert.

`p_decisoes`, antes parâmetro morto, passou a ter função. O front já envia `p_decisoes: {}` e apenas `staging_ids_mapeados`; como itens inferidos e sem fundo não entram nessa lista, não há regressão no fluxo atual.

### 5.2 Nova RPC de rejeição

`fn_rejeitar_staging(p_importacao_id uuid, p_staging_ids uuid[], p_motivo text)`:

- `SECURITY DEFINER`, owner `app_owner`, `search_path = public, pg_temp`;
- papel `auditor` no condomínio da fonte;
- todos os ids precisam pertencer à importação (senão `42501`);
- só altera registros `novo`/`duplicado_candidato` para `rejeitado`, guardando o motivo em `mensagem`;
- grava `auditoria_log`;
- revoke triplo + grant somente a `authenticated`.

---

## 6. PENDÊNCIA 5 — Reprocessamento preservando aprovação

Cenário testado com dados sintéticos, em transação revertida:

1. documento processado → item gerado;
2. item promovido ao staging via `gravar_plano()`;
3. staging aprovado via `fn_aprovar_staging` (1 lançamento criado);
4. itens apagados (o que a Edge Function faz no reprocessamento) — a FK em `on delete set null` manteve o staging e o vínculo ficou nulo;
5. novo item inserido com a mesma tupla semântica e `gravar_plano()` executado de novo;
6. verificado: `religados = 1`, **nenhum** registro novo de staging, status continua `aprovado`, contagem de lançamentos continua em 1.

---

## 7. Separação documental (inalterada)

| Documento | Tratamento |
|---|---|
| Extrato XLS | Prepara movimentações bancárias; é o único tipo que gera staging nesta etapa |
| Balancete PDF | Composição contábil e conferência — pendente por natureza documental |
| Despesas locais PDF | Controle do caixa local — pendente |
| BTG PDF | Aplicações financeiras — pendente |

Nenhum documento auxiliar é convertido em lançamento duplicado.

---

## 8. Testes executados

| Suíte | Resultado |
|---|---|
| `pytest scripts/importador/tests -q` | **77 aprovados**, 0 reprovados (68 da etapa anterior + 9 novos de aprovação/rejeição) |
| Testes de processamento/staging e idempotência | aprovados |
| Testes de concorrência (índice único parcial, `statement_timeout`) | aprovados |
| Testes de reprocessamento com staging aprovado | aprovados |
| Testes de aprovação/rejeição/decisão/fundo/competência | aprovados |
| Testes de isolamento multitenant | aprovados (inclusive recusa de papel e ids alheios) |
| Compatibilidade Local × DEV | 70/70 migrations; objetos e grants conferidos |
| `supabase test db` | **FAIL** — apenas falhas pré-existentes (seção 2.3); drift de grants e isolamento passam |

Todos os testes de banco usam fixtures artificiais (`CONDOMINIO TESTE ...`), criam `auth.users`/`perfis`/`membros` sintéticos, configuram JWT local e **desfazem a transação no final**. Verificado após a execução: zero condomínios sintéticos residuais, zero staging novo, 778 lançamentos inalterados.

---

## 9. Dashboard e Extratos

Validação feita **em ambiente de teste revertido**, após uma aprovação sintética válida:

| Estrutura | Comportamento observado |
|---|---|
| Extrato Analítico (`lancamentos` + `v_lancamentos_com_documentos`) | Alimentado ✓ |
| `v_resultado_bruto` / `v_resultado_liquido` (receitas e despesas) | Alimentados ✓ (derivam de `lancamentos`) |
| Série histórica (`v_serie_historica`) | **Não alimentada** — deriva de `serie_historica_resumo`, que só é preenchido pela compilação |
| Saldo por fundo (`v_saldos_fundos_competencia`) | **Não alimentado** — mesma dependência da compilação |
| Aplicações financeiras (`v_saldos_aplicacoes`) | **Não alimentado** — depende de compilação/posição |

Conclusão: a aprovação isolada já sustenta Extrato Analítico e resultado operacional bruto/líquido. Série histórica, saldos e aplicações exigem a etapa de compilação, que **não foi executada** nesta etapa.

---

## 10. Situação final dos ambientes

| Ambiente | Migrations | Staging | Lançamentos | Observação |
|---|---|---|---|---|
| DEV | 70/70 | 5 (histórico) | inalterado | Sem staging de outubro, sem aprovação |
| Local | 70/70 | 0 | 778 (histórico preservado) | Sem resíduo sintético |
| PROD | — | — | — | Intocado |

Git: HEAD `3e3b5fe`, nenhum commit, push, merge, rebase ou deploy.

---

## 11. Correções e migrations desta etapa

| Arquivo | Finalidade |
|---|---|
| `20261129000600_importacoes_competencia.sql` | competência canônica em `importacoes`, sem backfill |
| `20261129000700_aprovacao_staging_segura.sql` | fundo obrigatório, decisão explícita para inferidos, aprovação coerente e RPC de rejeição |
| `scripts/importador/integracao_staging.py` | resolvedor de importação por `competencia_id` |
| `scripts/importador/tests/test_aprovacao_staging.py` | 9 testes de aprovação/rejeição/reprocessamento em transação revertida |

Além disso, quatro migrations antigas foram aplicadas no Local (`27000100`, `27000200`, `27000300`, `28000100`) e oito tiveram o ledger reparado, sem reset.

---

## 12. Condições necessárias para importar outubro

1. Autorização específica para importar os documentos reais e gravar staging.
2. Executar a integração com o mapeamento atual (`extrato` → staging; demais tipos pendentes).
3. Revisar e mapear os códigos não reconhecidos do extrato em `contas_origem` (fundo + rubrica).
4. Aprovar explicitamente apenas os ids elegíveis, informando `p_decisoes` para itens inferidos.
5. Autorização específica para aprovar staging e criar lançamentos.
6. Executar a compilação da competência para alimentar série histórica, saldos e aplicações.
7. Revalidar a suíte pgTAP em base limpa (`supabase db reset`) — depende de autorização separada.

---

## 13. Critérios de conclusão

| Critério | Status |
|---|---|
| Divergência do Local resolvida sem reset | ✅ diagnóstico conclusivo + recuperação incremental; 70/70 |
| Competência com regra confiável | ✅ `importacoes.competencia_id`, sem uso de `iniciada_em` |
| Exigências de fundo documentadas e testadas | ✅ |
| Aprovação humana validada | ✅ papel, tenant, competência, fundo, rubrica, tipo, classificação, duplicidade e auditoria |
| Reprocessamento preserva staging aprovado | ✅ teste sintético em transação revertida |
| Compatibilidade DEV × Local demonstrada | ✅ |
| Nenhum documento real de outubro importado | ✅ |
| Nenhum lançamento financeiro real criado | ✅ |
| PROD intocado | ✅ |
| Sem commit/push/deploy | ✅ |

---

## 14. Classificação final

**APROVADA COM RESSALVAS.**

O sistema está tecnicamente preparado para a importação de outubro, sem tê-la executado. As ressalvas são: (1) a suíte pgTAP local ainda apresenta falhas pré-existentes por estado acumulado e não foi revalidada em base limpa; (2) série histórica, saldos e aplicações dependem da compilação; (3) a importação, a aprovação e a atualização financeira exigem autorizações específicas posteriores.

**PARE — aguardando autorização para a importação real de outubro.**
