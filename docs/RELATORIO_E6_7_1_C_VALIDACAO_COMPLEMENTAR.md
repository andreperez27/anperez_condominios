# E6.7.1-C — Validação complementar da robustez da compilação

**Data:** 30/11/2026
**Etapa:** exclusivamente de validação. Nenhuma migration aplicada, nenhuma implementação funcional alterada, nenhuma compilação real executada.
**Classificação final: REPROVADA.**

---

## 1. Escopo executado

- Inspeção de `fn_compilar_competencia`, `fn_status_compilacao`, `compilacao_competencia`, `compilacao_execucoes` e do frontend (`useConciliacao.js`, `Conciliacao.jsx`).
- Testes locais de atomicidade com fixtures artificiais em transação revertida (`scripts/importador/tests/test_atomicidade_compilacao.py`, 7 testes).
- Teste de integração no **DEV** com condomínios/competências sintéticos, executado dentro de um bloco `DO` encerrado por `RAISE EXCEPTION`, portanto **integralmente revertido**.
- Teste temporário de frontend com `chamarRpc` mockado devolvendo `status: 'erro'` (instrumentação temporária removida ao final).
- Consultas de verificação no Local e no DEV.

Não foi iniciada a E6.7.2. PROD não foi acessado.

---

## 2. Atomicidade — evidências

| # | Verificação | Resultado | Evidência |
|---|---|---|---|
| 1 | Execução iniciada registrada corretamente | ✅ | exec row com `fingerprint`, `usuario_id`, `iniciado_em`, `geracao_id` |
| 2 | Falha impede alterações parciais | ❌ | **Delete das linhas antigas acontece antes do bloco `EXCEPTION`**, então não é desfeito |
| 3 | Resultados da geração anterior permanecem íntegros | ❌ | Teste local: `serie_historica_resumo` cai de 1 para 0 após falha; DEV: `serie_antes=1; serie_depois=0` |
| 4 | Não ocorre exclusão prematura | ❌ | mesma evidência acima |
| 5 | Geração com erro não é considerada concluída | ✅ | DEV `T10_concluidas=5; total=6`; a sexta execução está `erro` |
| 6 | Histórico preserva informações da falha | ✅ | `status='erro'`, `erro` não nulo, fingerprint e usuário presentes |
| 7 | Fingerprint e estado coerentes após o erro | ✅ | `compilacao_competencia.fingerprint` e `status_analise` inalterados; `requer_recompilacao = true` |
| 8 | Nova tentativa funciona após a falha | ✅ | Teste local 05 e DEV `T6=compilado` |

### Causa raiz

Em `fn_compilar_competencia`, a sequência é:

```
insert into compilacao_execucoes (... 'em_andamento') -> v_execucao_id;
delete from serie_historica_resumo ...;   -- FORA do bloco protegido
delete from balancete_composicao ...;
delete from caixa_local_competencia ...;
delete from aplicacao_financeira_competencia ...;
begin                                     -- subtransação começa AQUI
   ... inserts ...
   return sucesso;
exception when others then
   update compilacao_execucoes set status='erro', erro=...;
   return status 'erro';
end;
```

Como os quatro `DELETE` estão **antes** do `begin ... exception`, eles pertencem à transação externa e não são desfeitos quando a exceção é capturada. O handler registra o erro corretamente, mas o staging de resultados já foi perdido.

**Recomendação (não implementada nesta etapa):** mover o `begin` para imediatamente após o `insert` da execução, de modo que os `DELETE` e os `INSERT` fiquem dentro da subtransação; ou construir o novo conjunto em tabelas temporárias e trocar somente após validação integral.

### Segundo defeito observado

Toda chamada à RPC cria uma nova execução e geração, mesmo sem alteração nos insumos. O DEV registrou `T2_exec_antes=1; exec_depois=2`. Isso contraria o requisito de não gerar geração desnecessária.

**Recomendação (não implementada):** se `v_fingerprint_ant = v_fingerprint`, retornar o estado atual sem inserir execução, sem trocar geração e sem reescrever as tabelas.

---

## 3. Frontend — inspeção e comprovação

Pontos examinados: `useConciliacao.js` (único chamador de `fn_compilar_competencia`) e `Conciliacao.jsx`.

| Verificação | Resultado |
|---|---|
| `status: 'concluido'` tratado como sucesso somente quando retornado | ⚠️ Parcial — o código não examina `status`, apenas `competencia_id` |
| `status: 'erro'` tratado como falha | ❌ **Não** — o retorno de erro contém `competencia_id`, passa pela validação e é tratado como sucesso |
| Não exibir mensagem de sucesso diante de erro | ❌ Exibe `aviso--ok` com `Compilacao vundefined: ...` |
| Mensagem compreensível ao usuário | ❌ A mensagem de erro retornada (`r.erro`) é descartada |
| Badge indevido de compilação concluída | ✅ Não — `fn_status_compilacao` continua reportando fingerprint antigo e `requer_recompilacao = true`; o badge mostra "alteracoes: recompilar" |
| Nova tentativa disponível | ✅ Sim — `finally` libera `compilando` e o botão permanece |
| Erros de comunicação x erros retornados tratados separadamente | ❌ Erros de comunicação vão para `catch` (falha); erros retornados pela função são tratados como sucesso |

**Prova executada:** teste vitest temporário com `chamarRpc` devolvendo `{status:'erro', competencia_id: <competência>, erro:'falha interna simulada'}` resultou em:

```
AssertionError: expected true to be false
```

`ultimaOperacao.ok` foi `true`. O arquivo temporário foi removido após a execução.

**Recomendação (não implementada):** no início do tratamento do retorno, verificar `if (r?.status === 'erro')` → `setUltimaOperacao({tipo:'compilacao', ok:false, mensagem: r.erro || 'A compilacao falhou.'})` e retornar sem chamar `carregar()` como sucesso; manter o fluxo de `catch` para falhas de comunicação; acrescentar teste permanente ao suíte.

---

## 4. Testes no DEV (dados artificiais, transação revertida)

Bloco `DO` único com condomínios A/B, competências 2026-10 e 2026-11, perfil auditor sintético, extrato aprovado via `fn_aprovar_staging`, encerrado com `RAISE EXCEPTION` — rollback integral.

| # | Cenário | Resultado observado |
|---|---|---|
| 1 | Primeira compilação sintética | `T1=compilado;geracao=<uuid>` ✅ |
| 2 | Segunda chamada sem alterar insumos | `exec_antes=1; exec_depois=2` ❌ geração desnecessária |
| 3 | Alteração de insumo relevante | `T3=compilado; recomp=true` ✅ |
| 4 | Recompilação substitui só a geração anterior | Parcial — substitui, mas também apaga antes de validar (vide item 5) |
| 5 | Falha simulada durante recompilação | `T5_status=erro; serie_antes=1; serie_depois=0` ❌ perda dos resultados anteriores |
| 6 | Nova tentativa após falha | `T6=compilado` ✅ |
| 7 | Registro legado preservado | `T7_legado=1` ✅ |
| 8 | Isolamento entre condomínios | `T8_exec_b=0` ✅ |
| 9 | Isolamento entre competências | `T9_exec_comp2=0` ✅ |
| 10 | Integridade do histórico | `T10_concluidas=5; total=6` ✅ (erro não contabilizado como concluída) |

Após a execução: `cond_dev=0`, `exec_dev=0`, `staging_dev=5` (histórico inalterado). Nenhuma fixture persistiu.

---

## 5. Comparação Local × DEV

Os mesmos dois defeitos reproduciblem em ambos:

| Defeito | Local | DEV |
|---|---|---|
| Delete anterior à subtransação | teste 02: série 1 → 0 | `serie_antes=1; serie_depois=0` |
| Nova geração sem mudança de insumo | teste 07: execuções 1 → 2 | `exec_antes=1; exec_depois=2` |

Estrutura idêntica (74/74 migrations, funções, tabelas, RLS, trigger), portanto a divergência não é de ambiente — é de comportamento da implementação.

---

## 6. Suítes executadas

- Backend: `python -m pytest scripts/importador/tests -q` → **115 aprovados, 2 reprovados**. As duas falhas são intencionais e documentam os defeitos acima (`test_02_falha_preserva_resultados_da_geracao_anterior`, `test_07_chamada_sem_alteracao_nao_gera_nova_geracao`).
- Frontend: teste temporário de erro → **1 reprovado** (prova do falso sucesso); suíte regular não foi alterada e permanece com 29 arquivos / 362 testes.
- DEV: 10 cenários executados em transação revertida, com 2 falhas de comportamento.

---

## 7. Ausência de resíduos

| Ambiente | Condomínios sintéticos | Execuções | Staging | Lançamentos |
|---|---|---|---|---|
| Local | 0 | 0 | 0 | 778 (histórico) |
| DEV | 0 | 0 | 5 (histórico) | 4 (histórico) |

Nenhuma migration aplicada; nenhum dado persistente alterado; PROD intocado; outubro/2026 não processado, importado, aprovado, compilado ou reconciliado; nenhum segredo exposto; nenhum commit, push, merge ou deploy.

---

## 8. Pendência funcional conhecida (fora do escopo)

O Dashboard ainda não apresenta, por indicador, a natureza da informação (declarada, calculada, verificada) nem o estado analítico (calculado, complementado, conciliado, pendente de documentação, divergência a esclarecer). Implementação futura deverá manter os dois conjuntos separados e nunca exibir dado declarado como conciliado/verificado. **Não implementado nesta etapa.**

---

## 9. Ressalvas e limitações

- O teste de frontend com retorno de erro foi temporário e removido; a suíte regular permanece verde, portanto o déficit não é detectado automaticamente hoje.
- O teste no DEV dependeu de um bloco `DO` com rollback forçado por exceção; não houve credencial de escrita interativa para rodar o pytest diretamente contra o DEV.
- Os testes de falha simulam erro por cast inválido em `processamento_itens.dados.fundo_id`; outras falhas internas podem ter comportamento diferente, mas a causa raiz (delete fora da subtransação) é estrutural.
- Nenhuma correção funcional foi aplicada — apenas testes e instrumentação temporária, conforme autorizado.

---

## 10. Classificação final

**REPROVADA.**

Critério: "falha que permita resultados parciais, falsa indicação de sucesso ou comprometimento do isolamento". Ambas ocorreram:

1. **Resultados parciais:** a recompilação com falha remove os resultados da geração anterior sem restaurá-los.
2. **Falsa indicação de sucesso:** o frontend trata `status: 'erro'` como sucesso.

Não há comprometimento do isolamento entre condomínios/competências, e o histórico de execuções preserva corretamente a falha — mas isso não altera a classificação.

**Não foi iniciada a E6.7.2. PARE E AGUARDE NOVA AUTORIZAÇÃO DO USUÁRIO.**
