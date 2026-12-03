# E6.3 — Reconciliação do histórico de migrations e preparação da migração remota

**Data:** 26/11/2026 · **Tipo:** investigação e documentação, somente leitura · **Classificação final:** **APROVADA COM RESSALVAS**.

## 1. Resumo executivo

O estado de referência foi reconfirmado antes do início: branch `main`, HEAD `3e3b5fe`, 57 arquivos de migration locais, 47 versões no histórico local, 48 no remoto, 9 migrations locais pendentes no remoto, 6 versões remotas ausentes do histórico local, 10 arquivos locais sem registro nesse histórico, constraint `serie_historica_bloco` divergente e 5 estruturas locais ausentes no remoto. Nada mudou desde a auditoria anterior.

O remoto não contém dados reais de operação do condomínio: contém cadastro/configuração (1 condomínio, 1 usuário, catálogo e 16 competências de exemplo) e 16 linhas agregadas históricas de aplicação BTG. Não há lançamentos, documentos, fontes, série histórica, caixa local ou pendências. Esses registros são classificados como **bootstrap/configuração/histórico técnico**, não como operação real; devem ser preservados até decisão expressa.

A reconciliação não foi executada: nenhuma migration, `db push`, `migration repair`, escrita em banco, teste, commit, push ou deploy foi realizado.

## 2. Estado atualizado dos ambientes

| Item | Local | Remoto |
|---|---|---|
| Branch / HEAD | `main` / `3e3b5fe3862e26ede01184bf4c83f1a8e54623c2` | — |
| Sincronização Git | `ahead 51, behind 1`; `origin/main` = `94569ae` | — |
| Working tree | 131 entradas; modificados: `docs/diario-de-bordo/2026-11-26.md`, `iniciar-local.bat`; demais não rastreados | — |
| CLI | 2.107.0 | 2.107.0 |
| Projeto | `anperez_condominios` | `aejuoiwxzzsxmhhizwau` (`ACTIVE_HEALTHY`) |
| Postgres | 17 local | 17.11.0.018 |
| Arquivos de migration | 57 | — |
| Histórico de migrations | 47 | 48 |

Nenhum número divergiu do relatório de referência.

## 3. Inventário das migrations

| Conjunto | Quantidade | Versões |
|---|---:|---|
| Arquivos locais | 57 | `20261111000100` … `20261126000200` |
| Histórico local | 47 | — |
| Histórico remoto | 48 | — |
| Arquivos locais pendentes no remoto | 9 | ver §4 |
| Versões remotas ausentes do histórico local | 6 | ver §5 |
| Arquivos locais sem registro no histórico local | 10 | ver §6 |

## 4. Análise das nove migrations pendentes no remoto

| Versão / arquivo | Objetivo e objetos | Dependências | Situação remota | Compatibilidade | Riscos | Recomendação |
|---|---|---|---|---|---|---|
| `20261121140000_contas_mapeadas_modelo.sql` | B.2A: enums `tipo_conta_origem` e `status_identificacao_conta`; normalizador IMMUTABLE; colunas em `contas_origem` (`nome_padronizado`, `instituicao_financeira`, `tipo_conta`, `ativo`, `atualizado_em`, `atualizado_por`); índices; tabela `contas_origem_identificacao` com RLS/force | F0 (`contas_origem`, `perfis`, helpers) | Enums, colunas, tabela e funções **ausentes**; remote tem 19 linhas em `contas_origem` | Compatível: a migration faz backfill de `nome_padronizado = descricao_origem` e usa defaults | Backfill sobre linhas existentes; triggers e grants em `app_owner` | Aplicar em teste primeiro; validar as 19 linhas e os grants |
| `20261121150000_contas_mapeadas_rpcs.sql` | B.2B: RPCs de administração de contas mapeadas/identificações, `fn_exige_admin_mapeamento`, `fn_auditar_mapeamento`, auditoria e grants | Depende de B.2A e de `app_owner` | RPCs ausentes | Sem conflito de assinatura | Grants de `app_owner` e SECURITY DEFINER; drift de grants | Aplicar após B.2A; revisar matriz de funções e drift |
| `20261123000100_documento_lancamento.sql` | P1: tabela N:N `documento_lancamento`, FKs `ON DELETE RESTRICT`, policies, RPCs de vínculo e auditoria | `documentos`, `lancamentos`, `app_owner`, `fn_auditoria_tecnica` | Tabela, policy, RPCs e triggers ausentes | Compatível; remote tem `documentos` e `lancamentos` com as colunas-base | FKs RESTRICT podem bloquear exclusões futuras; remote tem 0 documentos/lançamentos | Aplicar após validar tabelas-base; preservar RESTRICT |
| `20261124000100_p2_5b_subtipo_documental.sql` | P2.5b: `config_subtipo_documental`, coluna `subtipo_documental` em `documentos`, validação e policy | `documentos`, RLS, `app_owner` | Tabela/columns/policy ausentes | Compatível; remote tem `documentos` vazio | Catálogo global vs por condomínio; precisa de seed futuro | Aplicar; não semear sem autorização |
| `20261124000200_p2_5b_enviado_por.sql` | P2.5b: `fontes_importacao.enviado_por` + FK e índice | `fontes_importacao`, `perfis` | Coluna e FK ausentes (confirmado) | Compatível; remote tem `fontes_importacao` vazia | FK para `perfis.id`; remote tem 1 perfil | Aplicar; verificar FK e grants |
| `20261124000300_p2_5b_documento_extracao.sql` | P2.5b: `documento_extracao` append-only, índices, RLS, policy e grants | `anexos`, `documentos`, `app_owner` | Tabela/policy/índices ausentes | Compatível; remote tem `anexos` vazio | Append-only; storage depende de buckets/policies já presentes | Aplicar; validar permissões de leitura |
| `20261124000400_p2_5b_auditoria.sql` | P2.5b: estende `fn_auditoria_tecnica()` com as tabelas novas e liga triggers | Depende de `20261123000100` e `20261124000100/003` | Função remota é a versão anterior | Incompatível até que as migrations anteriores sejam aplicadas | Reescrita de função pode conflitar com triggers existentes | Aplicar **por último** dentro do bloco P1/P2.5b |
| `20261125000100_v_lancamentos_com_documentos.sql` | Etapa B: view por lançamento com situação documental; owner `app_owner`, revoke/grant, entrada em `config_grants_permitidos` | `lancamentos`, `documento_lancamento` | View ausente | Depende de `documento_lancamento` | Se aplicada antes do P1, falha por objeto ausente | Aplicar depois de `20261123000100` |
| `20261126000200_v_lancamentos_classificacao_pendente.sql` | Etapa C: recria a view com `classificacao_pendente` e `conta_mapeada` | `lancamento_rubrica`, `contas_origem` e da view anterior | View ausente | Substitui a definição da migration anterior; ambas são idempotentes | Ordem incorreta pode deixar a view sem as colunas novas | Aplicar imediatamente após `20261125000100`; validar colunas |

**Ordem recomendada:** `21140000 → 21150000 → 23000100 → 24000100 → 24000200 → 24000300 → 24000400 → 25000100 → 26000200`.

## 5. Análise das seis versões remotas ausentes do histórico local

| Versão | Arquivo local | Objeto | Histórico local | Objeto local | Objeto remoto | Divergência |
|---|---|---|---|---|---|---|
| `20261115010000` | `...enum_status_recebido_recusado.sql` | valores `recebido`/`recusado` em `status_fonte_arquivo` | ausente | presentes | presentes | nenhuma (enum idêntico) |
| `20261115010100` | `...documentos_bucket.sql` | policies `documentos_leitura`/`documentos_escrita` em `storage.objects` | ausente | presentes | presentes | nenhuma (hash idêntico) |
| `20261115010200` | `...fontes_importacao_envio.sql` | colunas `tipo_envio`, `versao` e FKs em `fontes_importacao` | ausente | presentes | presentes | `enviado_por` é da P2.5b, não desta |
| `20261115010300` | `...rpc_envio_documento.sql` | `fn_listar_tipos_envio`, `fn_consultar_envio_documento`, `fn_registrar_envio_documento` | ausente | presentes, hashes idênticos | presentes, hashes idênticos | nenhuma |
| `20261115010400` | `...view_documentos_competencia.sql` | `v_documentos_competencia` | ausente | presente | presente | nenhuma (definição idêntica) |
| `20261117010000` | `...btg_historico_saldo_repetido.sql` | colunas `movimentacao_liquida`, `origem`, `data_ultima_atualizacao` e `v_saldos_aplicacoes` | ausente | presentes | presentes | nenhuma na view |

**Conclusão:** são migrations aplicadas por procedimento diverso do registro no histórico local (provavelmente execução direta durante a preparação F2/FASE 15). Os arquivos existem e os objetos são compatíveis. **Não criar arquivos substitutos nem registrar artificialmente.** A reconciliação deve ser tratada como decisão documental do usuário.

## 6. Análise dos dez arquivos sem registro no histórico local

| Versão | Aplicada localmente? | Objetos presentes? | Redundante? | Dependência | Situação |
|---|---|---|---|---|---|
| `20261115010000` | sim (objetos), sem registro | sim | não | F0 | divergência de registro apenas |
| `20261115010100` | sim, sem registro | sim | não | F0/storage | divergência de registro apenas |
| `20261115010200` | sim, sem registro | sim | não | F0 | divergência de registro apenas |
| `20261115010300` | sim, sem registro | sim | não | F0 | divergência de registro apenas |
| `20261115010400` | sim, sem registro | sim | não | `v_cobertura_competencias` | divergência de registro apenas |
| `20261117010000` | sim, sem registro | sim | não | `aplicacao_financeira_competencia` | divergência de registro apenas |
| `20261121140000` | sim (B.2A) | sim | não | F0 | pendente no remoto |
| `20261121150000` | sim (B.2B) | sim | não | B.2A | pendente no remoto |
| `20261125000100` | sim | sim | substituída pela seguinte | P1 | pendente no remoto; necessária como etapa intermediária |
| `20261126000200` | sim | sim | não | view anterior | pendente no remoto; definição final da Etapa C |

Nenhum dos dez é redundante no sentido de poder ser simplesmente descartado: os seis primeiros representam Divergência de registro; os quatro últimos são alterações ainda não aplicadas ao remoto.

## 7. Análise das estruturas divergentes

| Estrutura | Finalidade | Dependências | Impacto remoto |
|---|---|---|---|
| Constraint `serie_historica_bloco` | restringe `bloco` da série histórica | `serie_historica_resumo` | Local aceita `aplicacao_financeira`; remoto aceita `aplicacao_btg`. Recriar a constraint sem decidir o vocabulário pode alterar dados ou falhar. Remote tem 0 linhas; local tem 105, todas com `bloco='conta'`. |
| `config_subtipo_documental` | catálogo de subtipos documentais, global ou por condomínio | `documentos`, RLS, `app_owner` | Tabela, policy, trigger e grants ausentes; sem ela, P2.5b não pode ser validado |
| `contas_origem_identificacao` | identificações/apelidos e histórico de decisão de contas | `contas_origem`, `perfis`, B.2A/B.2B | Tabela, índices, RLS, policy e RPCs ausentes |
| `documento_extracao` | histórico append-only de extração/OCR | `anexos`, `documentos`, `app_owner` | Tabela, índices, policy e trigger ausentes; necessária para rastrear OCR |
| `documento_lancamento` | vínculo N:N documento ↔ lançamento com `ON DELETE RESTRICT` | `documentos`, `lancamentos`, `fn_auditoria_tecnica` | Ausente; sem ela não há vínculo documental nem a view por lançamento |
| `v_lancamentos_com_documentos` | leitura por lançamento com situação documental/classificação | `lancamentos`, `documento_lancamento`, `contas_origem` | Ausente; depende de `documento_lancamento`, então deve ser criada depois do P1 |

## 8. Análise de grants e RLS

- RLS e `FORCE ROW LEVEL SECURITY` estão presentes em todas as tabelas comuns nos dois ambientes; as 4 tabelas locais ausentes também já nascem com RLS/force.
- Policies comuns são idênticas; as 4 policies locais ausentes pertencem às tabelas novas (P1/P2.5b).
- Remote possui grants amplos de `service_role` em tabelas comuns (padrão da plataforma Supabase); o local passou pelo bootstrap que revogou default privileges. **Não remover** esses grants remotos: Studio, Storage, Auth e serviços internos dependem deles.
- As RPCs de envio F2 são idênticas nos dois ambientes e já têm `grant execute` a `authenticated`.
- `config_grants_permitidos`: 29 linhas no local, 28 no remoto (a diferença é a view `v_lancamentos_com_documentos`).
- Risco: testes de drift devem usar escopo de plataforma no remoto; usar escopo estrito local pode gerar falso positivo.

## 9. Classificação dos registros existentes no remoto

| Registro | Contagem remota | Origem documentada | Classificação | Atitude |
|---|---:|---|---|---|
| Condomínio | 1 | Bootstrap/configuração inicial (FASE 15.30/15.33) | cadastro de preparação | Preservar |
| Perfil / membro | 1 / 1 | Bootstrap do primeiro administrador (FASE 15.31) | cadastro de preparação | Preservar |
| Usuário de autenticação | 1 | Bootstrap do primeiro administrador | credencial de acesso | Preservar; nunca expor |
| Competências | 16 | Carregadas como "BANCO EXEMPLO"/configuração (diário E4) | configuração inicial | Preservar ou reconstruir mediante decisão |
| Fundos | 7 | Seed/configuração remota | configuração inicial | Preservar |
| Rubricas/aliases/unidades | 31/55/72 | INSERTs do seed via Management API (FASE 15.33) | catálogo de configuração | Preservar ou reconstruir |
| `config_visibilidade` | 4 | Configuração inicial | configuração | Preservar |
| `aplicacao_financeira_competencia` | 16 | Histórico agregado BTG carregado na preparação (RELATORIO_FASE15_37) | histórico técnico/agregado, **não operação real** | Preservar até decisão |
| Lançamentos/documentos/fontes/série/caixa | 0 | nunca carregados | vazio operacional | Não transferir automaticamente do local |

Conclusão: a premissa do responsável é compatível com a evidência — **não há dados reais de operação no remoto**. Os registros existentes são bootstrap, configuração e histórico agregado de aplicação; não são automaticamente descartáveis.

## 10. Matriz de riscos

| Risco | Impacto | Mitigação |
|---|---|---|
| Divergência de histórico (6 versões) | `db push` pode pular ou reaplicar migrations | Decisão documental antes de qualquer push; sem `migration repair` nesta etapa |
| Constraint `serie_historica_bloco` | falha de aplicação ou mudança de regra | Decidir vocabulário (`aplicacao_btg` vs `aplicacao_financeira`) antes de migrar |
| Ordem das 9 migrations | view dependente de tabela ausente | Seguir ordem do §4; validar em teste |
| Dados remotos existentes | sobrescrita de cadastro/BTG | Backup verificável; `on conflict do nothing`; nunca tratar remoto como vazio |
| Grants `service_role` | quebra de Studio/Storage/Auth | Preservar; usar escopo de plataforma nos testes |
| Dados locais E6/E6.2 | carga automática indesejada | Excluir do plano; decisão humana separada |
| E6.2.3 | regras financeiras implementadas antes da hora | Não implementar nesta etapa nem na migração estrutural |

## 11. Plano de migração por fases

| Fase | Pré-requisitos | Operações previstas | Dependências | Riscos | Critérios de aceite | Recuperação |
|---|---|---|---|---|---|---|
| 1. Preparação e backup | autorização; acesso remoto somente leitura confirmado | backup schema+dados local e remoto com hashes | nenhuma | backup incompleto | hashes e contagens registrados | restauração do backup |
| 2. Reconciliação do histórico | decisão sobre as 6 versões | documento de equivalência; nenhum `migration repair` nesta etapa | fase 1 | push pular versões | plano de reconciliação aprovado | voltar ao documento anterior |
| 3. Estruturas ausentes | decisão sobre ordem | aplicar 9 migrations em **banco de testes** | fase 2 | dependências quebradas | tabelas/views/funções criadas em teste | descartar banco de testes |
| 4. Constraint divergente | decisão de vocabulário | ajuste controlado em teste | fase 3 | perda de dados | constraint aceita e dados de teste válidos | rollback em teste |
| 5. Aplicação controlada | aprovação expressa | `db push` no remoto em janela, sem dados E6 | fases 3–4 | conflito com remoto | migrations registradas sem erro | restore do backup remoto |
| 6. Validação estrutural | fase 5 | comparar tabelas/colunas/views/funções/triggers | fase 5 | objeto faltante | zero diferenças não autorizadas | correção via nova migration aprovada |
| 7. Validação RLS/permissões | fase 5 | drift com escopo plataforma; policies e grants | fase 5 | remover grant de plataforma | RLS/force e grants preserved | reapply grants do platform |
| 8. Auditoria final | fases 5–7 | contagens, hashes, diário, relatório final | todas | divergência não detectada | relatório aprovado | restore + novo ciclo |

Operações estruturais são separadas de qualquer carga de dados: **não incluir** os 778 lançamentos, os agregados E6.1, a reclassificação de caixa local nem as regras da E6.2.3.

## 12. Critérios de aceite

- Histórico local e remoto reconciliados por documento aprovado.
- Constraint `serie_historica_bloco` com vocabulário decidido.
- 9 migrations aplicadas em teste e depois no remoto, nessa ordem.
- Estruturas locais ausentes criadas no remoto com RLS/force, policies e grants equivalentes.
- Grants de `service_role` da plataforma preservados.
- Contagens de cadastro/catálogo remoto inalteradas.
- Zero lançamentos, documentos ou agregados locais transferidos sem autorização.
- Relatório final com hashes, contagens e diário atualizado.

## 13. Pendências que dependem de decisão humana

1. Como registrar as 6 versões já aplicadas, mas ausentes do histórico local.
2. Qual vocabulário adotar na constraint `serie_historica_bloco`.
3. Autorização para aplicar as 9 migrations no remoto.
4. Autorização para executar o plano em teste antes do remoto.
5. Preservação vs reconstrução do cadastro/catálogo remoto.
6. Transferência futura (ou não) de dados locais E6/E6.2.
7. Implementação das regras financeiras da E6.2.3.

## 14. Classificação final

**APROVADA COM RESSALVAS.** A investigação e a documentação foram concluídas; o estado foi reconfirmado; as nove migrations pendentes, as seis versões divergentes, os dez arquivos sem registro local, as estruturas divergentes, grants/RLS e a natureza dos registros remotos foram analisados. As ressalvas são a reconciliação de histórico, a constraint divergente e a necessidade de decisão humana antes de qualquer migração. **Nenhum banco foi alterado, nenhuma migration foi aplicada e não houve commit, push ou deploy.**

**PARE — aguardando avaliação e autorização expressa para a próxima etapa.**
