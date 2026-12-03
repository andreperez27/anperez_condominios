# E6.7.1-D — Correção da atomicidade, tratamento de erros e idempotência

**Data:** 30/11/2026
**Referência:** `docs/RELATORIO_E6_7_1_C_VALIDACAO_COMPLEMENTAR.md`.
**Classificação final: APROVADA.**

---

## 1. Diagnóstico dos três defeitos

| # | Defeito comprovado na E6.7.1-C | Evidência anterior |
|---|---|---|
| 1 | Os quatro `DELETE` das gerações anteriores ficavam **fora** do bloco `BEGIN ... EXCEPTION`, então falha interna apagava resultados válidos | Local: série 1 → 0; DEV: `serie_antes=1; serie_depois=0` |
| 2 | `useConciliacao.compilar()` validava só `competencia_id`, presente também no retorno de erro → falso sucesso | Teste temporário: `ultimaOperacao.ok === true` com `status:'erro'` |
| 3 | Toda chamada criava execução/geração mesmo com fingerprint idêntico | DEV: `exec_antes=1; exec_depois=2` |

---

## 2. Arquivos e migrations alterados

| Arquivo | Alteração |
|---|---|
| `supabase/migrations/20261130000400_compilacao_atomicidade_idempotencia.sql` | **nova**, substitui `fn_compilar_competencia` com as três correções |
| `front/src/hooks/useConciliacao.js` | trata `status:'erro'`, erros de comunicação e respostas inválidas separadamente |
| `front/tests/compilacao_tratamento.test.jsx` | **novo**, 6 testes permanentes de regressão |
| `scripts/importador/tests/test_atomicidade_compilacao.py` | 7 testes de atomicidade, agora aprovados |
| `scripts/importador/tests/test_compilacao_competencia.py` | expectativa de recompilação ajustada para idempotência (com `assert idempotente is True`) |

Migration aplicada no Local e no DEV. Ledger: **75/75** (`máx 20261130000400`) em ambos.

---

## 3. Correção 1 — Atomicidade

A execução é registrada **antes** do bloco protegido; todos os `DELETE`, `INSERT`, atualizações de `compilacao_competencia`, `status_competencia` e o fechamento da execução ficam **dentro** de `begin ... exception when others then ... end;`.

Em caso de falha:
- a subtransação desfaz deletes e inserts — a geração anterior permanece integral;
- o handler atualiza a execução já existente para `status='erro'`, grava `erro` e `concluido_em`;
- a função devolve `status:'erro'` em vez de lançar exceção ao cliente.

Nenhuma permissão nova foi concedida. A função continua `SECURITY DEFINER`, owner `app_owner`, `search_path = public, extensions, pg_temp` (confirmado em Local e DEV).

### Evidências antes e depois da falha

| Ambiente | Antes (E6.7.1-C) | Depois (E6.7.1-D) |
|---|---|---|
| Local — série após falha | 1 → 0 | **1 → 1** (teste `test_02_falha_preserva_resultados_da_geracao_anterior`) |
| DEV — série após falha | `serie_antes=1; serie_depois=0` | **`serie_antes=1; serie_depois=1`** |
| Execução com erro registrada | sim | sim, com `erro`, fingerprint e usuário |
| Geração com erro concluída | não | não (`T10_concluidas=3; total=4`) |
| Nova tentativa | funcionava | funciona (`T6=compilado`) |

Os testes comparam **conteúdo e quantidade** dos resultados antes e depois da falha, não apenas o retorno da RPC.

---

## 4. Correção 2 — Tratamento de erro no frontend

`useConciliacao.compilar()` agora:

1. verifica se o retorno existe e é objeto;
2. se `r.status === 'erro'` → `ok:false`, mensagem simples ("A compilação não pôde ser concluída; a geração anterior foi preservada") e `detalhe = r.erro`;
3. aceita apenas `compilado`, `compilado_com_pendencias` ou `concluido` como sucesso, exigindo ainda `competencia_id` correspondente;
4. resposta inválida → `ok:false`, sem `carregar()` como sucesso;
5. exceção de comunicação → `ok:false` com detalhe separado;
6. nunca define `ultimaOperacao.ok = true` em cenário de falha; o badge permanece baseado em `fn_status_compilacao`, que não marca conclusão indevida.

**Testes permanentes** (`front/tests/compilacao_tratamento.test.jsx`, 6 casos): erro funcional, sucesso `compilado`, exceção de comunicação, estrutura inválida, preservação da mensagem retornada e loop garantindo nenhum falso sucesso. Todos aprovados.

---

## 5. Correção 3 — Idempotência por fingerprint

Após adquirir o `pg_advisory_xact_lock` e calcular o fingerprint, a função verifica:

- fingerprint da última compilação igual ao atual;
- última compilação concluída;
- **nenhuma** execução com erro posterior à última conclusão (comparação por `versao`).

Se todas as condições valem, retorna o estado atual (`idempotente: true`, versão, geração, execução, estado analítico e pendências anteriores) **sem** inserir execução, criar geração ou reescrever tabelas.

Isso preserva: concorrência serializada, histórico append-only (inclusive falhas), detecção de inclusões/alterações/remoções e a possibilidade de nova tentativa após erro.

### Evidências

| Ambiente | Antes | Depois |
|---|---|---|
| DEV — segunda chamada sem alteração | `exec_antes=1; exec_depois=2` | **`exec_antes=1; exec_depois=1`** |
| Local — teste de idempotência | esperava 2 auditorias | **1 auditoria**, `idempotente: true` |
| Inclusão/alteração/remoção de insumo | detectadas | continuam detectadas (`recomp=true`) |
| Concorrência | serializada | continua serializada (teste com `statement_timeout`) |

---

## 6. Testes executados

### Backend — Local

```
python -m pytest scripts/importador/tests -q
117 passed
```

Inclui os 7 testes de atomicidade, 19 de robustez, 14 de compilação, 9 de aprovação/rejeição e os testes de integração anteriores. Nenhum teste foi removido ou enfraquecido: a única expectativa ajustada foi a de auditoria duplicada, trocada por `assert segundo.get('idempotente') is True` e `auditoria_log == 1`.

### Frontend

```
npm test -- --run
30 arquivos, 368 testes aprovados
```

### DEV

Bloco `DO` sintético com rollback forçado por `RAISE EXCEPTION`:

```
T1=compilado
T2_exec_antes=1; exec_depois=1
T3=compilado; recomp=true
T5_status=erro; serie_antes=1; serie_depois=1
T6=compilado
T7_legado=1
T8_exec_b=0; T9_exec_comp2=0
T10_concluidas=3; total=4
```

Dez cenários: 10/10 conforme o esperado após a correção. Nenhuma compilação real foi executada no DEV.

---

## 7. Verificações de segurança

| Item | Local | DEV |
|---|---|---|
| Migrations | 75 / `20261130000400` | 75 / `20261130000400` |
| `fn_compilar_competencia` | `app_owner`, `SECURITY DEFINER`, `search_path=public, extensions, pg_temp` | idem |
| RLS + FORCE RLS das tabelas envolvidas | preservado | preservado |
| Histórico append-only | preservado | preservado |
| Legado `geracao_id IS NULL` | preservado (`T7_legado=1`) | preservado |
| Isolamento condomínio/competência | testado | `T8`/`T9` = 0 |
| Grants | nenhum novo | nenhum novo |

---

## 8. Ausência de resíduos

| Ambiente | Condomínios sintéticos | Execuções | Staging | Lançamentos |
|---|---|---|---|---|
| Local | 0 | 0 | 0 | 778 (histórico) |
| DEV | 0 | 0 | 5 (histórico) | 4 (histórico) |

---

## 9. PROD e outubro/2026

PROD não foi acessado. Nenhum documento real de outubro foi processado, nenhum staging/lançamento real criado, nenhuma aprovação/rejeição real, nenhuma compilação ou reconciliação real. Nenhum `db reset`, nenhuma alteração de dado histórico.

---

## 10. Estado do Git

HEAD `3e3b5fe`; **nenhum** commit, push, merge ou deploy. Migration e testes permanecem no working tree.

---

## 11. Ressalvas e limitações

1. No DEV, os testes rodaram em bloco `DO` com rollback forçado; não houve credencial interativa para executar o pytest diretamente contra o DEV, e nenhuma compilação real foi autorizada.
2. `fn_compilar_competencia` continua devolvendo `status:'erro'` em vez de lançar exceção — comportamento agora corretamente tratado pelo frontend e coberto por teste permanente.
3. O Dashboard ainda não exibe natureza da informação e estado analítico **por indicador** — pendência funcional conhecida, fora do escopo desta etapa.
4. A correção de idempotência considera "última compilação concluída"; execuções com erro posteriores forçam nova tentativa, preservando o histórico de falhas.

---

## 12. Classificação final

**APROVADA.**

- Atomicidade comprovada com comparação de dados antes/depois da falha. ✅
- Resultados anteriores preservados integralmente. ✅
- Histórico de erro preservado e não contabilizado como concluído. ✅
- Frontend sem falso sucesso, com testes permanentes. ✅
- Idempotência comprovada sem sacrificar detecção de mudanças nem histórico de falhas. ✅
- Testes permanentes aprovados: 117 backend + 368 frontend. ✅
- Local e DEV validados, estrutura idêntica (75/75). ✅
- Nenhuma regressão crítica. ✅

**Não foi iniciada a E6.7.2. PARE — aguardando nova autorização do usuário.**
