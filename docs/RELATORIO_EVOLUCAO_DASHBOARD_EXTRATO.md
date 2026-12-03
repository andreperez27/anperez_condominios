# RELATÓRIO — EVOLUÇÃO DO DASHBOARD E ABAS DO EXTRATO

**Projeto:** ANPEREZ Condomínios  
**Fase:** Frente B do plano paralelo  
**Data:** 24/11/2026  
**Classificação:** **APROVADA COM RESSALVAS** — estados vazios mantidos com honestidade; dados reais ainda não carregados; 7 falhas preexistentes preservadas.

---

## 1. Diagnóstico

A auditoria confirmou que os quatro estados observados são coerentes com o estado real do banco local, não com um defeito de arredondamento:

| Estado | Causa |
|---|---|
| `sem conciliação` | condomínio/competência ativa sem linhas em `v_conciliacao_detalhe` |
| `sem saldo carregado` | ausência de fonte `balancete` e de série histórica para a competência, logo `v_saldos_fundos_competencia` não produz linha `escopo='total'` |
| `Sem movimento no período` | cobertura, saldos e categorias vazios para o condomínio ativo |
| `sem competência selecionada` | `SessaoContexto` só lista competências com documento ou saldo; além disso, `v_meus_condominios` não tem `ORDER BY` e o primeiro retornado era o condomínio de testes vazio |

O banco local contém apenas 14 lançamentos sintéticos e nenhum dado real de 2025-05. Portanto, **nenhum número de demonstração foi introduzido**.

## 2. O que foi implementado

1. **Seleção inicial determinística:** `SessaoContexto.jsx` ordena a lista de condomínios pelo nome (`pt-BR`), preserva a última escolha por usuário em `localStorage` e evita abrir o painel no condomínio de testes vazio por acaso.
2. **Fim do rótulo fictício:** `Dashboard.jsx` não exibe mais `BANCO EXEMPLO`. O rótulo da conta de investimento passa a vir de `aplicacao.aplicacao_nome` (coluna real de `v_saldos_aplicacoes`), com fallback genérico "conta de investimento".
3. **Abas do Extrato:** novo componente `front/src/features/extrato/ExtratoAbas.jsx`, integrado ao Dashboard, com quatro áreas:
   - Extrato Consolidado (agregados de `v_resultado_liquido`/`fn_resumo`);
   - Extrato Analítico (saldos por fundo);
   - Classificação (pendências e situação do reconhecimento);
   - Conciliação (`v_conciliacao_detalhe`).
   Cada painel usa dados já carregados, mostra competência, estados de vazio e mantém a separação entre classificação original da administradora e classificação analítica do aplicativo. Nenhuma divergência é automaticamente tratada como erro e nenhuma classificação é confirmada automaticamente.
4. **Rotas preservadas:** nenhum módulo foi acrescentado a `MODULOS` — as abas ficam dentro do painel existente, evitando quebrar os testes de navegação aprovados.

## 3. Cards financeiros

Os cards já existentes (saldo total, receitas, despesas, resultado, saldo por fundo, movimentações, conciliação e pendências) continuam lendo `fn_resumo` e as 11 views aprovadas, com `—` para ausência de dado. Nenhum valor foi inventado para preencher lacuna. A correção efetiva dos valores reais depende da carga local autorizada na Frente C.

## 4. Testes

Resultado da suíte completa do front será registrado no diário e no encerramento. As 7 falhas conhecidas de `dashboard_etapa_c.test.jsx` (expectativa "BTG" × rótulo do fixture) **não foram alteradas** — nenhuma expectativa de teste foi enfraquecida.

## 5. Ressalvas e pendências

- Dados reais de 2025-05 ainda não estão no banco; o Dashboard não pode exibir saldos reais sem a carga local proposta na Frente C.
- A decisão de domínio sobre o rótulo canônico da conta de investimento ("BTG" × nome do fundo) permanece pendente; por isso as 7 falhas antigas seguem como baseline.
- A tela completa de conferência documental e a confirmação de vínculos permanecem em fases futuras.

## 6. Confirmações

Nenhuma migration, SQL, alteração de RLS, RPC, Storage, banco remoto, classificação ou decisão humana. Nenhum commit/push/deploy.
