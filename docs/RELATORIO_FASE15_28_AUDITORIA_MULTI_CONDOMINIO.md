# Relatorio da FASE 15.28 - Auditoria multi-condominio e preparacao do primeiro administrador

**Data:** 20/11/2026
**Classificacao:** **APROVADO COM RESSALVAS**
**Objetivo:** confirmar, por leitura de codigo/migrations/policies e testes locais nao destrutivos, que a arquitetura esta pronta para criar o primeiro usuario de producao, vincula-lo exclusivamente ao Residencial Quinta da Niagara, isolar dados entre condominios e preservar a possibilidade de um usuario master futuro.

Fase **somente leitura**. Nao houve criacao de usuario, convite, e-mail, SQL remoto, vinculo, alteracao de RLS/permiss/configuracao/codigo, commit, push ou publicacao. Credenciais locais exibidas acidentalmente pelo `supabase status` **nao** foram registradas. O e-mail do proprietario, informado no enunciado, e mascarado neste documento.

---

## 1. Objetivo

Conforme enunciado da FASE 15.28 — auditar a arquitetura real (nao presumir multi-condominio so pela coluna `condominio_id`), revisar RLS e isolamento, simular o cenario do primeiro administrador, preservar a via para usuario master futuro, executar testes locais pertinentes e revisar o bootstrap das FASES 15.26/15.27.

---

## 2. Arquivos examinados

**Codigo frontend:** `front/src/App.jsx`, `front/src/context/SessaoContexto.jsx`, `front/src/components/layout/Layout.jsx`, `front/src/lib/rotas.js`, `front/src/lib/authUrls.js`, `front/src/lib/authLinks.js`, `front/src/lib/authFluxo.js`.

**Migrations:** `20261111000100` (enums), `20261111000200` (condominios/perfis/membros/convites), `20261111000260` (`fn_usuario_atual`), `20261111001200` (papeis, helpers, policies e grants), `20261111001400` (RPCs), `20261114002800` (`v_meus_condominios`).

**Bootstrap/seed/testes:** `supabase/seed.sql`, `supabase/bootstrap_teste.sql`, `supabase/bootstrap/00-zerar_privilegios_padrao.sql`, `supabase/bootstrap/01-zerar_privilegios_remoto.sql`, `supabase/tests/03_isolamento_condominios.test.sql`, `supabase/tests/17_meus_condominios.test.sql`.

**Documentos:** relatorios das fases 15.14C/D, 15.25, 15.26 e 15.27.

---

## 3. Estrutura real de usuarios e vinculos

| Elemento | Evidencia | Comportamento |
|---|---|---|
| `auth.users` | padrao Supabase Auth | identidade; `id` e o `sub` do JWT |
| `public.perfis` | `id uuid primary key references auth.users(id) on delete cascade`, `nome`, `email` unico por `lower(email)` | extensao de apresentacao; **nao** contem condominio nem papel |
| `public.membros` | `condominio_id → condominios`, `perfil_id → perfis`, `papel papel_membro`, `finalidade`, `ativo`, `convidado_em`, `aceitou_em` | tabela de associacao; **uma linha por (condominio, perfil, papel)** |
| `public.papel_membro` | `auditor`, `leitor`, `sindico`, `conselho_fiscal`, `admin_plataforma` | `admin_plataforma` e "futuro", sem policy |
| `public.condominios` | `id`, `nome`, `ativo` | seed usa `11111111-1111-1111-1111-111111111111` (ficticio) |

**Cadeia de identidade:** `JWT sub` → `fn_usuario_atual()` → `perfis.id` → `membros.perfil_id` → `membros.papel` + `membros.condominio_id`.

**Multiplicidade real — comprovada, nao presumida:** a constraint `membros_unico_por_papel unique (condominio_id, perfil_id, papel)` permite explicitamente que o **mesmo perfil** tenha vinculos em condominios diferentes e ate papeis diferentes no mesmo condominio. Nao existe `unique (perfil_id)` — logo, **nao ha restricao que obrigue o usuario a um unico condominio**.

**Condominio ativo no frontend:** `SessaoContexto` carrega `v_meus_condominios` e escolhe `lista[0].id` como inicial (`setCondominioAtivo(atual => atual ?? lista[0].id)`); `Layout.jsx` renderiza `SeletorCondominio` **somente se `condominios.length > 1`**. Com um unico vinculo, nao ha seletor e o condominio e determinado automaticamente pelo vinculo. Todas as RPCs e views recebem `condominioAtivo` como `p_condominio_id` — o filtro de tenant e aplicado no banco, nao apenas no front.

---

## 4. Auditoria RLS

| Mecanismo | Evidencia | Avaliacao |
|---|---|---|
| `fn_usuario_atual()` | `volatile security definer`, `set search_path = public, extensions, pg_temp`, le `request.jwt.claim.sub` / `request.jwt.claims` | **seguro** — nao depende de `auth.uid()` no search_path |
| `fn_condominios_do_usuario()` | `security definer`, `select condominio_id from membros where perfil_id = fn_usuario_atual() and ativo` | **seguro** — so vinculos ativos |
| `fn_papeis_do_usuario(condominio_id)` | filtra `perfil_id`, `ativo` **e** `condominio_id` | **seguro** — papel e por condominio |
| `fn_e_membro(condominio_id, papel)` | `exists(...)` com os tres filtros | **seguro** — base das policies |
| `v_meus_condominios` | `security_barrier = true`, `where c.ativo and exists(fn_condominios_do_usuario)`; revoke triplo + grant SELECT a `authenticated` | **seguro** — filtro de tenant dentro da view |
| `membros` | `enable` + `force RLS`; policy `membros_leitura_proprio` (`perfil_id = fn_usuario_atual()`); sem policy de INSERT/UPDATE | **seguro** — usuario nao pode criar/alterar vinculos |
| `perfis` | `enable` + `force RLS`; policy `perfis_leitura_proprio` (`id = fn_usuario_atual()`) | **seguro** |
| RPCs | `security definer`, `set search_path = public, auth, extensions, pg_temp`, validam `p_condominio_id` com `fn_e_membro`/`fn_acessa_condominio` e lancam `42501` | **seguro** — `01400`, linhas 65-67, 230-238, 312, 476, 541, 598, 649, 764, 812 |
| Policies de escrita | todas usam `fn_e_membro(condominio_id, 'auditor')` com `using` **e** `with check` | **seguro** — nao ha policy global/permissiva |
| Frontend | nao e fonte de autoridade; filtros de tenant reaplicados no banco | **correto** |

**Conclusao sobre `auditor`:** e o papel administrativo efetivo — escrita em convites, status_competencia, fundos, rubricas, aliases, contas_origem, config_visibilidade, lancamentos, classificacao, transferencias, duplicatas, conciliacoes, documentos, anexos, pendencias, anotacoes, contestacoes e config_retencao; leitura de logs; acesso as RPCs. Nao pode alterar RLS, usuarios, vinculos ou outros condominios. **Suficiente e correto** para a primeira conta. `admin_plataforma` nao deve ser usado.

---

## 5. Auditoria de isolamento

- Views agregadas e RPCs filtram por `condominio_id` **dentro** da view/funcao; `app_owner` tem BYPASSRLS, mas cada funcao aplica filtro manual de tenant.
- O teste pgTAP `03_isolamento_condominios.test.sql` (T24-T30) cobre explicitamente: leitor do A nao ve agregados/detalhe do B; funcoes com condominio alheio lancam `42501`; usuario sem vinculo nao ve nada. **7 testes, 0 falhas** no banco local.
- O teste `17_meus_condominios.test.sql` tambem passou: o auditor do A ve so o A, o leitor do B so o B, usuario sem vinculo nao ve condominio nenhum.
- Nao foi encontrada policy que permita acesso global; a troca de `condominioAtivo` no front nao amplia permissoes — a RPC revalida o vinculo no banco.

---

## 6. Compatibilidade com o primeiro administrador

Cenario simulado (identidade do proprietario, mascarada):

| Item | Esperado | Compatibilidade |
|---|---|---|
| Perfil | uma linha em `perfis` com `id = auth.users.id` | **sim** |
| Vinculo | uma linha em `membros` com `papel='auditor'`, `ativo=true`, `finalidade` preenchida | **sim** |
| Condominio | Residencial Quinta da Niagara (ID a confirmar no Table Editor) | **sim, com ressalva** |
| Exclusividade | nenhum outro vinculo para o mesmo perfil | **sim** — o bootstrap so insere um |
| Painel | apos login, `v_meus_condominios` devolve o condominio; sem `/sem-vinculo` | **sim** |
| Isolamento | o vinculo e unico; nao ha acesso a outros condominios | **sim** |

**Ressalva principal:** o SQL das FASES 15.26/15.27 usa o ID do condominio do seed (`11111111-...`). Para o Residencial Quinta da Niagara, o ID **deve ser obtido no Table Editor** e substituido. Usar o ID do seed criaria o vinculo no condominio errado (ou falharia por FK).

---

## 7. Avaliacao do bootstrap

O procedimento das FASES 15.26/15.27 **continua valido** quanto a estrutura: convite/Add user → `email_confirmed_at` → INSERT em `perfis` → INSERT em `membros` com `auditor` → conferencia → primeiro login. O SQL revisado usa `on conflict ... do nothing`, e e idempotente e nao destrutivo.

**Unico ajuste necessario:** trocar o ID fixo do condominio por uma resolucao segura pelo nome, por exemplo:

```sql
insert into public.membros (condominio_id, perfil_id, papel, finalidade, ativo, aceitou_em)
select c.id, p.id, 'auditor',
       'Administracao e auditoria da contabilidade do condominio', true, now()
from public.perfis p
cross join public.condominios c
where lower(p.email) = lower('<email-controlado>')
  and lower(c.nome) = lower('Residencial Quinta da Niagara')
  and c.ativo
on conflict (condominio_id, perfil_id, papel) do nothing;
```

Se a busca devolver 0 linhas, **nao inserir** — parar e conferir o nome exato no Table Editor. Este SQL e uma proposta de revisao; **nao foi executado**.

---

## 8. Compatibilidade futura com usuario master

A arquitetura **ja suporta** a maior parte do usuario master sem migration:

| Requisito futuro | Suporte atual |
|---|---|
| Uma identidade de autenticacao | sim — `auth.users` unico |
| Multiplos vinculos em `membros` | sim — UNIQUE e por `(condominio, perfil, papel)` |
| Um vinculo por condominio | sim — constraint garante no maximo um por papel/condominio |
| Papeis diferentes por condominio | sim — `papel` faz parte da chave |
| Selecao de condominio | sim — `Layout.jsx` ja exibe `SeletorCondominio` quando `condominios.length > 1` |
| Isolamento apos selecao | sim — RPCs recebem `p_condominio_id` e revalidam no banco |
| Acesso sem misturar dados | sim — todas as views/RPCs filtram por tenant |
| Revogar acesso a um condominio sem excluir a conta | sim — basta `update membros set ativo=false` para aquele vinculo |

**Limitacoes estruturais para o futuro:** (1) nao existe papel `admin_plataforma` efetivo nas policies — um master com acesso a todos os condominios exigira novo desenho de policy/helper; (2) `SessaoContexto` nao persiste a selecao entre sessoes — a escolha volta para `lista[0].id` apos recarregar; (3) nao ha tela administrativa para gerenciar vinculos (o INSERT em `membros` e privilegiado). Nenhuma dessas limitacoes bloqueia o primeiro administrador e **nenhuma foi implementada nesta fase**.

---

## 9. Testes executados e resultados

| Teste | Resultado |
|---|---|
| `npm test` (front) | **20 arquivos, 202 testes aprovados**, 0 falhas |
| `npx vitest run tests/sessao_condominio.test.jsx` (parte da suite) | aprovado |
| `npm run build` | **OK** — `404.html` gerado |
| `npm run check:ambiente` / `check:segredos` | **OK** |
| pgTAP `03_isolamento_condominios.test.sql` | **7 testes, 0 falhas** |
| pgTAP `17_meus_condominios.test.sql` | **ok** |
| `supabase test db` (bateria completa local) | **FAIL no ambiente local**: varias suites de matriz/cobertura falharam (ex.: `07_matriz_funcoes` 37/76, `01_leitor_tabela_detalhe` 5/14) por fixtures ausentes em `/tmp/fixtures/ambiente_teste.sql` e estado local divergente. **Nao sao regressoes desta fase** — os testes de isolamento e membros passaram. |

Nenhum teste foi corrigido e nenhuma dependencia foi alterada.

---

## 10. Problemas identificados

| ID | Problema | Severidade |
|---|---|---|
| P-01 | SQL do bootstrap usa ID do condominio do seed; precisa do ID real do Quinta da Niagara | **ALTO** |
| P-02 | Bateria pgTAP local incompleta (fixtures/estado divergentes) — nao comprova 100% da bateria, mas isolamento passou | **MEDIO** |
| P-03 | `admin_plataforma` sem policies — usuario master exigira novo desenho | **BAIXO** (futuro) |
| P-04 | Selecao de condominio nao persistida entre sessoes | **BAIXO** (futuro) |
| P-05 | Conta de producao com e-mail pessoal (decisao informada) | **BAIXO** |

---

## 11. Riscos classificados

| Severidade | Risco | Mitigacao |
|---|---|---|
| **CRITICO** | nenhum identificado | — |
| **ALTO** | Vinculo criado no condominio errado se o ID do seed nao for substituido (P-01) | obter ID/nome exato no Table Editor; usar a query de resolucao por nome; conferir a query C antes de seguir |
| **MEDIO** | Falsa sensacao de seguranca com a bateria pgTAP local falha (P-02) | considerar como evidencia apenas os testes de isolamento/membros que passaram; corrigir ambiente local em fase propria |
| **BAIXO** | Limitacoes para usuario master (P-03/P-04) e e-mail pessoal (P-05) | registrar para fase futura; sem impacto no primeiro administrador |

---

## 12. Conclusao final

**APROVADO COM RESSALVAS.**

A arquitetura e **realmente multi-condominio**, comprovada pela constraint `membros_unico_por_papel`, pelas policies por `condominio_id`, pelas RPCs com validacao de tenant e por testes de isolamento que passaram. O vinculo e exclusivo por `(condominio, perfil, papel)`, o condominio ativo e escolhido automaticamente quando ha um unico vinculo, e o papel `auditor` e suficiente e correto para o primeiro administrador. A via para usuario master futuro esta preservada sem alteracoes estruturais.

O bootstrap das FASES 15.26/15.27 continua valido, **com um ajuste obrigatorio**: resolver o condominio Residencial Quinta da Niagara pelo ID/nome reais antes de executar o INSERT em `membros`. A ressalva restante e o estado da bateria pgTAP local, que nao esta completa.

**Nada foi executado. Aguardo autorizacao explicita antes de qualquer operacao de implantacao.**

---

## Resumo objetivo

- **Status da fase:** concluida; somente leitura.
- **Resultado da auditoria:** arquitetura multi-condominio comprovada; RLS e isolamento corretos; `auditor` e o administrador efetivo.
- **Pronto para o primeiro usuario?** sim, apos resolver o ID do condominio.
- **Bootstrap pronto?** sim, com o ajuste do ID do condominio documentado acima.
- **Problemas:** 1 ALTO (ID do condominio), 1 MEDIO (pgTAP local), 3 BAIXOS (futuro/e-mail).
- **Arquivos criados:** este relatorio e a entrada no diario.
- **Testes executados:** 202 front + pgTAP de isolamento (7/7) e `v_meus_condominios` (ok); bateria local completa com falhas ambientais preexistentes.
- **Proxima fase recomendada:** obter o ID exato do Residencial Quinta da Niagara no Table Editor e atualizar o SQL do bootstrap, ainda com autorizacao expressa antes de qualquer execucao remota.
