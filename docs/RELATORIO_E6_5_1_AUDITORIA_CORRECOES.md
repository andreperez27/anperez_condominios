# E6.5.1 — Auditoria e especificação das correções identificadas na E6.4

**Data:** 27/11/2026 · **Tipo:** auditoria, análise e documentação, somente leitura · **Classificação final:** **CONCLUÍDA COM RESSALVAS**.

## 1. Classificação final

**CONCLUÍDA COM RESSALVAS.** As quatro pendências da E6.4 foram investigadas individualmente nos três ambientes (local de trabalho, remoto e E6.4 isolado), com leitura de arquivos, metadados SQL e código. Foram comparadas alternativas técnicas, mapeadas as dependências entre as pendências e organizadas as migrations corretivas propostas. As ressalvas são: origem manual não comprovada de `fn_importar_extrato_web`; ausência do arquivo `20261118120000` que explica a constraint divergente; e duas ressalvas que dependem de decisão de vocabulário/precedência antes de qualquer implementação. **Nenhuma correção foi implementada e nenhum banco foi alterado.**

## 2. Resumo executivo

| Pendência | Descoberta central | Recomendação |
|---|---|---|
| A — permissões 8/9 | `app_owner` existe, tem BYPASSRLS, mas **não** tem `CREATE` no schema `public`; as migrations 8/9 fazem `ALTER VIEW ... OWNER TO app_owner` sem preparar esse privilégio | concessão **temporária** de `CREATE` antes da troca de owner e `REVOKE` imediato, seguindo padrão já usado pela migration `20261121150000` |
| B — precedência de configurações | `config_subtipo_documental` permite linha global (`condominio_id NULL`) e específica; a validação apenas verifica existência com `OR`, sem ordem determinística | função centralizada de resolução no banco, com precedência específica → global → padrão seguro |
| C — constraint `serie_historica_bloco` | local = `aplicacao_financeira`; remoto e E6.4 = `aplicacao_btg`; mudança local veio de procedimento não versionado (`20261118120000` citado no diário, arquivo ausente) | migration corretiva aceitando **ambos** os valores, sem reescrever registros |
| D — `fn_importar_extrato_web` | existe só no local (owner `app_owner`, SECURITY DEFINER, execute para `app_owner`/`service_role`/`authenticated`), chamada pelo front; ausente no remoto e no E6.4; origem documentada como migration `20261121130000` inexistente no repositório | versionar em migration própria, ajustando a regra que rejeita código não mapeado |

## 3. Metodologia e evidências

Foram usadas apenas operações de leitura:

- `psycopg2` com `readonly=True` nos bancos local (`54322`) e E6.4 (`55622`).
- `supabase db query --linked -o json -f <arquivo.sql>` com `SELECT` no remoto `aejuoiwxzzsxmhhizwau`.
- Leitura de `supabase/migrations/*.sql`, `front/src`, `front/tests`, `scripts`, `docs` e dos diários.
- Consultas a `pg_roles`, `pg_namespace`, `pg_class`, `pg_proc`, `pg_constraint`, `pg_policies`, `information_schema`, `supabase_migrations.schema_migrations` e tabelas de domínio (contagens/valores de bloco).
- Evidências intermediárias em `C:\Users\andre\AppData\Local\Temp\opencode\e651_*.json` e `e651_sql/`.

O ambiente E6.4 permaneceu em execução, com containers, volumes, logs e snapshots preservados. Nenhum container foi reiniciado, limpo ou descartado.

## 4. Investigação das permissões (Pendência A)

| Ambiente | `app_owner` | `CREATE` em `public` | Owner de `v_lancamentos_com_documentos` |
|---|---|---|---|
| Local | existe, sem login, BYPASSRLS | **não** | `app_owner` |
| Remoto | existe, sem login, BYPASSRLS | **não** | `app_owner` nas views comuns |
| E6.4 | existe, sem login, BYPASSRLS | **não** | `app_owner` (após recuperação com grant temporário) |

As migrations `20261125000100` e `20261126000200` fazem `create or replace view` e depois `alter view ... owner to app_owner`, sem conceder `CREATE` no schema. A migration `20261121150000` já demonstra o padrão correto no repositório: `grant create on schema public to app_owner;` no início e `revoke create on schema public from app_owner;` ao final. No E6.4, sem esse preparo, a primeira execução da migration 8 falhou com `permission denied for schema public` e só concluiu após `grant` temporário + reaplicação + `revoke`.

**Alternativas comparadas:**

1. **Concessão temporária e restrita (recomendada):** migration corretiva que concede `CREATE` a `app_owner` apenas durante a troca de owner e revoga na sequência. Vantagens: mínima alteração, padrão já existente, reversível, não amplia privilégio permanente. Risco: se a migration falhar entre `GRANT` e `REVOKE`, o privilégio pode ficar temporariamente ampliado — exige verificação pós-execute.
2. **Remover a troca de owner:** criar a view como `postgres` e manter somente os filtros explícitos dentro da view. Vantagem: evita o `ALTER VIEW OWNER`. Desvantagem: diverge do padrão documentado de owner `app_owner` com BYPASSRLS e pode alterar expectativas de drift/grants.
3. **Conceder `CREATE` permanente a `app_owner`:** **não recomendado** — amplia superfície de privilégio sem necessidade e contraria o princípio de menor privilégio.

**Recomendação:** alternativa 1, com `GRANT`/`REVOKE` na mesma migration e verificação explícita de `has_schema_privilege('app_owner','public','CREATE') = false` ao final.

## 5. Especificação da precedência de configurações (Pendência B)

**Tabelas:** `config_subtipo_documental` (`codigo`, `nome`, `ativo`, `condominio_id` anulável) e `config_documentos_esperados` (`condominio_id NOT NULL`, `UNIQUE (condominio_id, tipo)`). A primeira permite global e específico; a segunda é sempre por condomínio.

**Constraints/índices:** `codigo ~ '^[A-Z][A-Z0-9_]{1,39}$'`, `CHECK (length(btrim(nome)) > 0)`, `UNIQUE (id, condominio_id)`, índices únicos separados para código global e `(condominio_id, codigo)`. Portanto **o mesmo código pode existir simultaneamente** como global e específico — a precedência precisa ser resolvida na leitura.

**Função/vetor atual:** `fn_validar_subtipo_documental()` verifica `s.codigo = new.subtipo_documental AND s.ativo AND (s.condominio_id IS NULL OR s.condominio_id = new.condominio_id)`. Não há `ORDER BY` nem escolha determinística: basta existir qualquer uma das duas.

**Solução proposta (no banco, não no front):**

- Criar função centralizada `fn_resolver_subtipo_documental(p_condominio_id uuid, p_codigo text)` que retorne a linha válida com ordenação explícita: primeiro `condominio_id = p_condominio_id`, depois `condominio_id IS NULL`, limitando a 1 e exigindo `ativo`.
- A validação de `documentos.subtipo_documental` deve usar essa função, não um `EXISTS` com `OR`.
- Opcionalmente criar view `v_config_subtipo_resolvida` para consistir a apresentação.
- Comportamento padrão seguro quando não houver configuração: manter `subtipo_documental` nulo (o tipo principal do documento continua válido), sem inventar configuração.

**Casos de teste obrigatórios:**

| Caso | Resultado esperado |
|---|---|
| Mesmo código global e específico no condomínio A | específica de A prevalece |
| Códigos específicos diferentes em A e B | cada condomínio vê a sua |
| Código apenas global | global é usada |
| Código apenas específico | específica é usada |
| Código inexistente | nenhuma configuração; comportamento padrão seguro |
| Usuário com acesso a vários condomínios | resolução por `p_condominio_id`, sem mistura |
| Usuário sem vínculo | zero linhas/negação |
| Configuração inativa | ignorada |

## 6. Investigação da constraint financeira (Pendência C)

| Ambiente | Definição |
|---|---|
| Local | `CHECK (bloco = ANY ('conta','aplicacao_financeira'))` |
| Remoto | `CHECK (bloco = ANY ('conta','aplicacao_btg'))` |
| E6.4 | `CHECK (bloco = ANY ('conta','aplicacao_btg'))` |

A criação original está na migration `20261111001100`, com `aplicacao_btg`. O diário registra uma mudança local via `20261118120000_fase0_serie_historica_bloco_aplicacao_financeira.sql`, **arquivo inexistente no repositório**. Registros atuais: local tem 105 linhas, todas `bloco='conta'`; remoto e E6.4 não têm linhas em `serie_historica_resumo`. Ainda assim, a compatibilidade histórica precisa ser preservada para backups e ambientes antigos.

Código: `scripts/importador/promocao.py` e `historico_btg.py` usam a natureza `aplicacao_financeira` para localizar a aplicação; o front expõe `aplicacao_financeira` como rótulo em `ContasMapeadas.jsx`. Não foi encontrada dependência rígida do front no valor `aplicacao_btg` de `serie_historica_resumo.bloco`.

**Proposta:** migration que substitua a constraint por `CHECK (bloco IN ('conta','aplicacao_btg','aplicacao_financeira'))`, sem `UPDATE` em registros. A coexistência dos dois rótulos é explícita: `aplicacao_btg` permanece legado/compatibilidade; `aplicacao_financeira` é a categoria canônica. Relatórios antigos que filtram `aplicacao_btg` continuam válidos.

## 7. Investigação da função `fn_importar_extrato_web` (Pendência D)

| Ambiente | Existência |
|---|---|
| Local de trabalho | sim |
| Remoto | não (`to_regprocedure` = null) |
| E6.4 | não |

Definição local: assinatura `(uuid,uuid,uuid,text,date,date,jsonb,jsonb)`, `RETURNS jsonb`, `SECURITY DEFINER`, `search_path = public, extensions, pg_temp`, owner `app_owner`, `EXECUTE` para `app_owner`, `service_role` e `authenticated`. Hash da definição: `219fc43e475fdff5f6db662069b94e0325647834aae14b88b9369fe0497f5a61`.

Dependências observadas no corpo: `fn_e_membro`, `fn_usuario_atual`, `config_documentos_esperados`, `competencias`, `fontes_importacao`, `contas_origem`, `importacoes`, `staging_lancamentos`, `staging_transacoes`, `pendencias`, `fn_aprovar_staging`, `lancamentos`. O front chama a RPC em `front/src/features/importacao/useImportacaoExtrato.js`; há teste em `front/tests/importacao_extrato.test.jsx`.

Origem: documentação cita migration `20261121130000`, ausente no repositório; `RELATORIO_AUDITORIA_SUPABASE_E4.md` afirma explicitamente que o arquivo não existe e que a função foi aplicada manualmente. Classificação: **necessária e ainda utilizada, mas com origem não comprovada e regra incompatível com a decisão aprovada** — a função rejeita o arquivo inteiro quando há código sem mapeamento em `contas_origem`, enquanto a decisão aprovada exige registrar o lançamento e abrir pendência de classificação.

**Recomendação:** versionar em migration própria, preservando owner/SECURITY DEFINER/search_path/grants, com ajuste para não bloquear arquivo por código não mapeado. Registrar explicitamente a dependência de `fn_aprovar_staging` e a exigência de autorização para sua execução em futuros fluxos.

## 8. Mapa de dependências

| De | Para | Natureza |
|---|---|---|
| Pendência A | views das migrations 8/9 e futuras trocas de owner | `app_owner` precisa de `CREATE` temporário no schema |
| Pendência B | `documentos.subtipo_documental`, reconhecimento documental, `fn_importar_extrato_web` (indireto) | precedência no banco afeta classificação documental |
| Pendência C | `serie_historica_resumo`, importador BTG, relatórios históricos | vocabulário do bloco |
| Pendência D | `config_documentos_esperados`, `contas_origem`, `fn_aprovar_staging`, `lancamentos` | importação pela web depende de catálogo e promoção |
| A → D | view de leitura por lançamento é usada pelo painel/Extrato | owner correto é necessário para `grant select` estável |

**Ordem recomendada de correção:** A (preparo de owner) → C (vocabulário) → B (precedência) → D (versionar RPC). Se as nove migrations forem reaplicadas do zero, a correção A deve ocupar posição imediatamente anterior à migration `20261125000100`, sem alterar a ordem original das nove.

## 9. Matriz de migrations corretivas propostas

| ID | Finalidade | Objetos | Dependências | Ordem | Multitenant | Impacto dados | Recuperação | Testes | Risco | Aceite |
|---|---|---|---|---:|---|---|---|---|---|---|
| MC-01 | preparar `CREATE` temporário para troca de owner | schema `public`, views das migrations 8/9 | nenhuma; antes de `25000100` em rebuild | 1 | neutro | nenhum | `revoke` explícito; verificar `has_schema_privilege=false` | reaplicar 8/9 sem erro de owner | médio | view com owner `app_owner` e sem `CREATE` residual |
| MC-02 | aceitar `aplicacao_financeira` e `aplicacao_btg` | constraint `serie_historica_bloco` | nenhuma | 2 | neutro | **sem UPDATE**; dados legados preservados | recriar constraint anterior | inserir ambos os valores, validar antigos | baixo | constraint aceita os três valores |
| MC-03 | resolução determinística de subtipo | `fn_resolver_subtipo_documental`, trigger de `documentos`, view opcional | `config_subtipo_documental` | 3 | `condominio_id` explícito | sem reescrita; apenas resolução | revert function/trigger | 8 casos da §5 | médio | específico prevalece; global por fallback |
| MC-04 | versionar `fn_importar_extrato_web` com regra de não bloqueio | função, grants, auditoria | B.2A/B.2B, catálogo, `fn_aprovar_staging` | 4 | valida papel por condomínio | nenhuma carga automática | `drop function` se aprovado | assinatura, grants, código não mapeado gera pendência | alto | função idêntica em estrutura, sem rejeição de código não mapeado |

## 10. Sequência recomendada de implementação

1. Aprovar as decisões de vocabulário e precedência.
2. Criar as quatro migrations em arquivos novos, sem editar as originais.
3. Aplicar em ambiente isolado, com backup e verificação de idempotência.
4. Rodar testes estruturais e multitenant atualizados (incluindo os 8 casos de configuração).
5. Comparar local/isolado/remoto e registrar drift.
6. Somente com autorização expressa, preparar aplicação remota migration por migration.

## 11. Testes necessários

- Owner de `v_lancamentos_com_documentos` = `app_owner`; `app_owner` sem `CREATE` residual; views legíveis por `authenticated` e invisíveis a `anon`.
- Constraint `serie_historica_bloco` aceita `conta`, `aplicacao_btg` e `aplicacao_financeira`; registros antigos intactos.
- Precedência de configuração: 8 casos da §5, com dois condomínios artificiais.
- `fn_importar_extrato_web`: assinatura/owner/security path/grants; linha com código não mapeado gravada e pendência aberta; sem chamada a `fn_aprovar_staging` em testes de leitura.
- Reexecução do cenário 14 da E6.4 no ambiente isolado, com resultado aprovado.

## 12. Riscos e limitações

- Origem manual de `fn_importar_extrato_web` não comprovada por arquivo versionado.
- Arquivo `20261118120000` citado no diário, mas ausente — não foi possível comparar conteúdo.
- A correção A, se interrompida entre `GRANT` e `REVOKE`, pode deixar privilégio temporário; exige verificação final.
- A correção D depende de `fn_aprovar_staging`, que permanece sensível a autorização.
- Nenhuma evidência foi obtida por escrita; eventuais diferenças de dados não foram comparadas em conteúdo.

## 13. Decisões ainda necessárias

1. Aprovar a precedência específica → global → padrão seguro como regra versionada.
2. Confirmar coexistência explícita de `aplicacao_btg` e `aplicacao_financeira` na constraint.
3. Decidir se `fn_importar_extrato_web` entra no conjunto versionado com ajuste de não bloqueio.
4. Autorizar criação das quatro migrations corretivas e validação em ambiente isolado.
5. Autorizar, em etapa separada, qualquer aplicação remota.

## 14. Declaração de escrita

**Nenhuma escrita foi realizada.** Não houve GRANT/REVOKE, DDL, DML, migration, `db push`, `db reset`, `migration repair`, criação/descarte de ambiente, reinício de container, teste com escrita, alteração de `.env`/credenciais, commit, push, merge, rebase ou deploy. O ambiente E6.4 foi preservado integralmente; os bancos local e remoto permaneceram intactos.

**PARE — aguardando avaliação e autorização expressa para implementar as correções.**
