# E6.3.1 — Auditoria semântica das divergências no contexto multitenant

**Data:** 26/11/2026 · **Tipo:** auditoria somente leitura · **Classificação final:** **APROVADA COM RESSALVAS**.

## 1. Resumo executivo

Os números de referência foram reconfirmados antes do uso: 71 tabelas `public` locais × 66 remotas; 879 colunas × 800; 109 funções × 34; 24 views × 23; 20 triggers × 13; 71 policies × 67; 337 grants × 573; extensões 7 × 5. A constraint `serie_historica_bloco` permanece divergente; 9 migrations locais pendentes, 6 versões remotas ausentes do histórico local e 10 arquivos sem registro local.

A arquitetura multitenant está efetivamente implementada: 17 tabelas locais e 13 remotas têm `condominio_id`, todas as views públicas filtram por `fn_acessa_condominio()` ou `fn_condominios_do_usuario()`, as policies de tabelas de negócio usam `fn_acessa_condominio`/`fn_e_membro`, e o Storage usa o primeiro segmento do caminho como condomínio. Não foi encontrado acesso cruzado entre tenants.

A aplicação BTG está ligada ao Residencial Quinta da Niágara nos dois ambientes (todas as linhas de `aplicacao_financeira_competencia` pertencem ao mesmo `condominio_id`). O rótulo `aplicacao_btg` é um legado semântico do primeiro condomínio; `aplicacao_financeira` é a categoria genérica prevista no modelo. A divergência da constraint tem componente de histórico e componente semântica pendente de decisão — **não foi corrigida**.

## 2. Arquitetura multitenant identificada

| Elemento | Mecanismo | Evidência |
|---|---|---|
| Condomínio | `public.condominios.id`; `v_meus_condominios` devolve os condomínios do usuário | `fn_condominios_do_usuario()` lê `membros` filtrado por `auth.uid()` |
| Usuário → condomínio | `public.membros (condominio_id, usuario_id, papel)` | policies `membros_leitura_proprio` e helpers `fn_papeis_do_usuario`, `fn_e_membro` |
| Tabelas de negócio | `condominio_id` NOT NULL em competências, fundos, unidades, rubricas, contas, lançamentos, documentos, fontes, série, aplicações, caixa local etc. | 17 tabelas locais / 13 remotas com a coluna |
| Fundos/aplicações | `fundos.condominio_id` + `natureza`; aplicação é um fundo com `natureza='aplicacao_financeira'` e `fundo_origem_id` | `aplicacao_financeira_competencia` tem `condominio_id` **e** `aplicacao_id → fundos.id` |
| Rubricas/classificação | `rubricas.condominio_id`, `rubrica_aliases`, `contas_origem.condominio_id`, `lancamento_rubrica` por lançamento | catálogo remoto com 31 rubricas/55 aliases e categorias por condomínio |
| Unidades/competências | ambas com `condominio_id`; `competencias` com ano/mês + datas | remote: 1 condomínio, 16 competências, 72 unidades |
| Documentos | `documentos.condominio_id`, `anexos.condominio_id`, `fontes_importacao.condominio_id`, `documento_lancamento.condominio_id` | Storage: chave `{condominio}/{AAAA-MM}/{tipo}/{hash}` |
| Views/funções | filtro explícito de tenant dentro da view/RPC | todas as views públicas locales/remotas contêm `fn_acessa_condominio` ou `fn_condominios_do_usuario` |
| RLS | `enable` + `force` em tabelas de negócio; policies com `fn_e_membro` | remote e local idênticos nas tabelas comuns |
| Configuração compartilhada | linhas com `condominio_id IS NULL` em `config_subtipo_documental`; demais configurações por condomínio | policy `config_subtipo_documental_leitura`: `(condominio_id IS NULL) OR fn_acessa_condominio(condominio_id)` |

Estruturas globais: schema, enums, tipos, helpers de permissão, views derivadas,.catálogo técnico (`granularidade_ordem`) e regras de segurança. Estruturas por condomínio: cadastro, membros, fundos, aplicações, contas, rubricas/aliases, unidades, competências, documentos, lançamentos, configurações personalizadas.

## 3. Classificação das diferenças

| Classe | Diferenças | Evidência |
|---|---|---|
| **A. Intencional por tenant** | Aplicação BTG/APL e suas 16/18 linhas pertencem somente ao condomínio `1111…`; fundo `APL` com `natureza='aplicacao_financeira'` ligado ao Fundo de Reserva; `config_subtipo_documental` com linhas globais (`NULL`) e por condomínio; `config_documentos_esperados` e catálogo com `condominio_id` | contagens agrupadas por `condominio_id`; policy global/tenant; seed local; diário FASE 15.33 |
| **B. Estrutural necessária** | 5 estruturas locais ausentes no remoto; colunas B.2A em `contas_origem`; `fontes_importacao.enviado_por` (P2.5b); tabelas/policies/triggers/funções correspondentes | comparação de colunas (79 só locais) e objetos; remote tem 0 colunas extras |
| **C. Histórico** | 9 migrations pendentes no remoto; 6 versões remotas ausentes do histórico local; 10 arquivos locais sem registro; constraint local alterada sem versionamento | inventário de 57 arquivos × 47/48 versões; diário E4 cita `20261118120000` não versionado |
| **D. Plataforma** | grants amplos de `service_role` no remoto (573 vs 337); extensões `pg_net` e `pgtap` só no local; políticas de Storage idênticas em ambos | `information_schema.role_table_grants`; `pg_extension`; policies `documentos_*` |
| **E. Ainda não esclarecida** | Vocabulário da constraint `serie_historica_bloco`; se `instituicao_financeira` deve ser campo canônico para todas as aplicações; se o bloco histórico deve ser renomeado | definições divergentes; `aplicacao_btg` no código/migração original; `aplicacao_financeira` no enum/modelo |

## 4. Análise específica do BTG

- **Onde está cadastrado:** `aplicacao_financeira_competencia` (linhas por competência) e `fundos` (uma linha com `natureza='aplicacao_financeira'`, código `APL`), ambos com `condominio_id`.
- **Vínculo explícito:** sim — `aplicacao_financeira_competencia.condominio_id` NOT NULL e `aplicacao_id → fundos.id`, cujo fundo também pertence ao condomínio. Há dupla garantia de escopo.
- **Isolamento:** remote tem 16 linhas, todas em `1111…`; local tem 18 linhas, todas em `1111…` (o condomínio fixture `9999…` não possui aplicação). `v_saldos_aplicacoes` filtra por `fn_condominios_do_usuario()`.
- **Classificação `aplicacao_btg`:** é um valor antigo de `serie_historica_resumo.bloco`, não um `condominio_id` nem uma coluna de instituição. Permanece em código, migracao 01100 no remoto e em testes/documentação; local foi trocado por `aplicacao_financeira` sem migration versionada.
- **Outra instituição:** o modelo já permite — `natureza='aplicacao_financeira'` é genérica e `contas_origem.instituicao_financeira` (local, pendente no remoto) existe para guardar a instituição. Não é exigido que todo condomínio tenha BTG.
- **Front:** `usePainel(condominioId, competenciaId)` é chamado por `Dashboard` e `ExtratoTela` com o condomínio selecionado em `SessaoContexto` (ordenado a partir de `v_meus_condominios`); o cartão BTG e o bloco de aplicações aparecem somente no contexto do condomínio ativo.
- **Conclusão:** BTG é uma particularidade do Quinta da Niágara, corretamente isolada por tenant. O rótulo `aplicacao_btg` é um legado de nomenclatura, não uma exigência arquitetural comprovada.

## 5. Análise da constraint divergente

| Item | Local | Remoto |
|---|---|---|
| Definição | `CHECK (bloco IN ('conta','aplicacao_financeira'))` | `CHECK (bloco IN ('conta','aplicacao_btg'))` |
| Migration versionada de origem | `20261111001100` cria `('conta','aplicacao_btg')` | mesma migration, histórico remoto a inclui |
| Mudança local | diário E4 registra `20261118120000` "traduz `aplicacao_btg` → `aplicacao_financeira`", mas o arquivo **não existe** no repositório | não aplicada |
| Dados atuais | 105 linhas, todas `bloco='conta'` | 0 linhas |
| Uso em código | `scripts/importador` e `painel.js` usam `aplicacao_financeira`/`aplicacao_btg` conforme contexto | idem |

Respostas:
1. `aplicacao_financeira` **é categoria genérica**: enum `natureza_fundo`, `tipo_conta_origem` e seed do fundo APL confirmam.
2. `aplicacao_btg` **representa a particularidade do primeiro condomínio** no vocabulário histórico de `bloco`, mas a linha é escopada por `condominio_id`; não é uma identidade de tenant.
3. O modelo já aponta para **classificação genérica + instituição separada** (`natureza='aplicacao_financeira'` + `instituicao_financeira`), mas isso ainda é evidência parcial porque a coluna é local/pendente no remoto.
4. **Há risco** de outro condomínio ser forçado a usar um rótulo do primeiro condomínio se a constraint remota permanecer como `aplicacao_btg`. Não propor alteração definitiva sem decisão.

## 6. Análise das cinco estruturas ausentes

| Estrutura | Escopo | `condominio_id` | RLS/policy | Dependências | Impacto no remoto |
|---|---|---|---|---|---|
| `config_subtipo_documental` | global + por condomínio | nullable (`YES`) | policy `(condominio_id IS NULL) OR fn_acessa_condominio(condominio_id)` | `documentos`, `app_owner` | Sem ela, P2.5b não pode classificar subtipos; linhas globais são compartilhadas por desenho |
| `contas_origem_identificacao` | por condomínio | NOT NULL | `fn_acessa_condominio(condominio_id)` | `contas_origem`, B.2A/B.2B | Sem ela, apelidos/identificações não têm rastro |
| `documento_extracao` | por condomínio | NOT NULL | leitura restrita a auditor/sindico/conselho | `anexos`, `documentos`, `app_owner` | Sem ela, OCR/extração não é auditável |
| `documento_lancamento` | por condomínio | NOT NULL | leitura restrita por papel; FKs `ON DELETE RESTRICT` | `documentos`, `lancamentos`, `fn_auditoria_tecnica` | Sem ela, não há vínculo documental nem a view por lançamento |
| `v_lancamentos_com_documentos` | por condomínio | filtro embutido | `fn_acessa_condominio` + `fn_e_membro` | tabela acima | Deve ser criada por último; não duplica estado |

Nenhuma delas introduz risco de isolamento: todas têm `condominio_id` direto ou filtro de tenant; a única exceção intencional é a linha global de `config_subtipo_documental`, explicitamente liberada na policy.

## 7. Análise de RLS e isolamento

- Todas as views `public` nos dois ambientes filtram por tenant (`fn_acessa_condominio` ou `fn_condominios_do_usuario`); nenhuma view "sem tenant" foi encontrada.
- Policies de tabelas de negócio usam `fn_acessa_condominio(condominio_id)` para leitura ampla e `fn_e_membro(..., 'auditor')` (ou sindico/conselho) para escrita/leitura detalhada.
- `membros_leitura_proprio` e `perfis_leitura_proprio` existem nos dois ambientes e são auto-leitura via `auth.uid()` — não expõem outros tenants.
- Storage: `documentos_leitura` e `documentos_escrita` usam `(storage.foldername(name))[1] IN (SELECT condominio_id FROM fn_condominios_do_usuario())` e exigem papel; definições idênticas nos dois ambientes.
- Remote tem apenas 1 condomínio e 1 membro; local tem 2 condomínios (o segundo é fixture de teste), sem dados financeiros no segundo.
- **Não foi encontrado acesso cruzado entre tenants.** Um teste formal de isolamento com dados artificiais deve ser especificado para o banco de testes em etapa futura; nenhum teste foi executado aqui.

## 8. Diferenças globais × específicas por condomínio

| Escopo | Elementos |
|---|---|
| Globais/estruturais | enums, tipos, helpers de permissão, views derivadas, RLS, policies de Storage, catálogo técnico, migrations pendentes |
| Específicos do Quinta da Niágara | condomínio `1111…`, 1 usuário/membro, fundos, 16/18 competências, categoria de aplicação APL/BTG e suas linhas, instituição BTG, configurações de documento esperadas e rubricas carregadas para esse condomínio |
| Compartilhados por decisão | linhas de `config_subtipo_documental` com `condominio_id IS NULL` |

## 9. Riscos identificados

1. Rótulo `aplicacao_btg` pode vincular semanticamente todos os condomínios ao primeiro condomínio se a constraint remota for mantida sem decisão.
2. A mudança local para `aplicacao_financeira` não tem migration versionada — risco de reaplicação remota revertê-la.
3. Estruturas B.2A/B.2B/P1/P2.5b ausentes no remoto deixam o catálogo de contas e o vínculo documental sem suporte.
4. `instituicao_financeira` existe só no local; remoto não consegue distinguir instituições de aplicações futuras com o mesmo `natureza`.
5. Grants de `service_role` no remoto são da plataforma; removê-los quebraria Studio/Storage/Auth.
6. Dados locais E6/E6.2 não devem ser transferidos por padrão.

## 10. Recomendações arquiteturais

1. Tratar `aplicacao_financeira` como categoria canônica e `aplicacao_btg` como legado de rótulo, com decisão formal antes de alterar a constraint.
2. Manter `condominio_id` em todas as tabelas de aplicação e exigir `aplicacao_id → fundos` do mesmo condomínio.
3. Se outros condomínios usarem outras instituições, usar `instituicao_financeira`/apelido por condomínio, sem criar enum por banco.
4. Aplicar no remoto as estruturas B.2A/B.2B/P1/P2.5b apenas após validação em teste e decisão de histórico.
5. Preservar linhas globais de `config_subtipo_documental` e grants de plataforma.
6. Especificar teste de isolamento multitenant em ambiente de testes, com dois condomínios artificiais, antes de qualquer carga remota.

## 11. Impacto no futuro plano de migração

- A reconciliação de histórico (E6.3) continua pré-requisito; a decisão sobre a constraint entra como item bloqueante antes da fase 4 do plano.
- A ordem das 9 migrations permanece: `21140000 → 21150000 → 23000100 → 24000100 → 24000200 → 24000300 → 24000400 → 25000100 → 26000200`.
- A classificação semântica não autoriza ajustar `aplicacao_btg` automaticamente.
- Nenhuma carga de 778 lançamentos, agregados E6.1 ou regras E6.2.3 é incluída.

## 12. Decisões que dependem do responsável

1. Adotar `aplicacao_financeira` como valor canônico da constraint ou preservar `aplicacao_btg` no remoto.
2. Como registrar as 6 versões divergentes no histórico sem `migration repair`.
3. Autorizar criação das 5 estruturas e das colunas B.2A/P2.5b no remoto.
4. Decidir se `instituicao_financeira` será campo canônico para todas as aplicações.
5. Autorizar teste de isolamento com dados artificiais no banco de testes.

## 13. Classificação final

**APROVADA COM RESSALVAS.** A arquitetura multitenant foi confirmada, o BTG está isolado por condomínio, as views/policies/Storage respeitam o escopo e as divergências foram classificadas. As ressalvas são a semanticamente divergente constraint e a dependência de decisões humanas. **Nenhum banco foi alterado; nenhuma migration, escrita, teste, commit, push ou deploy foi executado.**

**PARE — aguardando avaliação e autorização expressa.**
