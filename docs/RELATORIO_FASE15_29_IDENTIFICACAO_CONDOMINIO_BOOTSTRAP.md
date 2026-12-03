# Relatorio da FASE 15.29 - Identificacao do condominio e validacao final do bootstrap

**Data:** 20/11/2026
**Classificacao:** **APROVADO COM RESSALVAS**
**Objetivo:** identificar a origem dos UUIDs de condominio, separar identificadores de desenvolvimento/teste e producao, revisar o SQL de bootstrap e preparar o procedimento definitivo para o primeiro administrador.

Fase **somente leitura**. Nenhum usuario foi criado, nenhum convite/e-mail enviado, nenhum INSERT/UPDATE/DELETE executado, nenhum SQL remoto rodado, nenhuma tabela/policy/configuracao/codigo/migration alterada, nenhum commit/push/publicacao. O e-mail do proprietario, informado no enunciado, e mascarado neste documento.

---

## 1. Objetivo

Conforme enunciado: localizar o UUID real do Residencial Quinta da Niagara, confirmar a existencia do condominio em producao, revisar o SQL das FASES 15.26/15.27 e entregar o procedimento definitivo — **sem executar nada**.

---

## 2. Arquivos examinados

**Copia sanitizada (linha de trabalho):**
- `supabase/seed.sql` — condominio ficticio do seed.
- `supabase/bootstrap_teste.sql`, `supabase/fixtures/ambiente_teste.sql` — bootstrap e fixtures de teste.
- `supabase/migrations/20261111000200_fase0_condominios_perfis_membros.sql` — estrutura real.
- `docs/RELATORIO_FASE15_26_PREPARACAO_PRIMEIRO_ADMIN.md`, `docs/RELATORIO_FASE15_27_REVISAO_BOOTSTRAP.md`, `docs/RELATORIO_FASE15_28_AUDITORIA_MULTI_CONDOMINIO.md`, `docs/DIARIO_DE_BORDO.md`.

**Repositorio local `G:\Anperez_Condominios` (somente leitura, informacao indispensavel):**
- `docs/AMBIENTE_TESTE_NIAGARA.md`
- `supabase/bootstrap_teste.sql`
- `front/tests/dashboard_etapa_c.test.jsx`
- `docs/MODELO_DADOS.md`
- `docs/DEPLOY_REMOTO.md`, `processar_envios.bat`

---

## 3. UUIDs encontrados

| UUID | Onde aparece | Nome associado |
|---|---|---|
| `11111111-1111-1111-1111-111111111111` | `seed.sql` (copia sanitizada), `bootstrap_teste.sql` (G:), fixtures, testes pgTAP, `DEPLOY_REMOTO.md`, `processar_envios.bat` | seed: "Condominio Residencial Modelo"; bootstrap de teste: **"Residencial Quinta da Niágara"** |
| `99999999-9999-9999-9999-999999999999` | `DEPLOY_REMOTO.md` (scripts de limpeza/fixtures) | condominio B de teste |
| `21111111-1111-1111-1111-1111111111xx` | seed.sql | fundos do condominio de teste |
| `c1` | `front/tests/dashboard_etapa_c.test.jsx` | fixture sintetica de UI com nome "Residencial Quinta da Niágara" |

**Nenhum outro UUID de condominio** foi encontrado em arquivos locais.

---

## 4. Origem de cada UUID

- **`11111111-...`:** gerado **manualmente como identificador fixo do seed** (`insert into public.condominios (id, nome, ...) values ('11111111-...', 'Condominio Residencial Modelo', ...)`). Nao e `gen_random_uuid()` — e um ID deterministico de desenvolvimento. O bootstrap de teste (G:, linhas 104-126) **reaproveita esse mesmo ID e renomeia o condominio** para "Residencial Quinta da Niágara", ajustando cidade/UF para Santo André/SP. O documento `AMBIENTE_TESTE_NIAGARA.md` explica o motivo: reaproveitar o catalogo do seed (31 rubricas, 55 aliases, 19 contas de origem) evita duplicar taxonomia.
- **`99999999-...`:** segundo condominio sintetico usado em scripts de limpeza e testes de isolamento.
- **`c1`:** identificador de fixture de UI, sem relacao com banco.

**Conclusao:** o UUID `11111111-...` e **UUID de desenvolvimento/teste**, com o nome "Quinta da Niágara" aplicado pelo bootstrap local. **Nao e uma evidencia do UUID de producao.**

---

## 5. UUID confirmado do Quinta da Niágara

**Nao disponivel.** Nao existe, nos arquivos versionados, nenhum UUID que possa ser atribuido com seguranca ao condominio de producao. O unico UUID associado ao nome e o de teste, documentado como tal.

**Nao foi inventado, presumido nem reutilizado o ID do seed como se fosse de producao.**

---

## 6. Diferenciacao entre UUID local e remoto

| Ambiente | UUID | Confirmacao |
|---|---|---|
| Desenvolvimento (Docker/Supabase local) | `11111111-1111-1111-1111-111111111111` | documentado em seed/bootstrap/testes |
| Testes pgTAP | `11111111-...` e `99999999-...` | suites `00_preparacao`, `03_isolamento`, etc. |
| UI (fixture) | `c1` | teste de dashboard |
| **Producao (Supabase hospedado)** | **desconhecido** | **deve ser lido no Table Editor** |

### 6.1 Tentativa de consulta remota

A CLI `supabase` esta autenticada e o projeto `aejuoiwxzzsxmhhizwau` aparece como `linked=true` (`supabase projects list`). Porem, **nao ha credencial de leitura de banco remoto disponivel** nesta sessao: a CLI nao expoe uma acao de consulta de tabelas, a senha do Postgres remoto nao foi fornecida, e a credencial `gho_...` do GitHub nao e valida para a API do Supabase. A tabela `condominios`, alem disso, tem RLS FORCE e `revoke` de `anon`/`authenticated` — uma consulta anonima nao retornaria os dados.

**Nao foi tentado contorno algum.** Nao foi solicitado token ou senha ao usuario. A confirmacao deve ser feita **manualmente no Supabase Table Editor**, abrindo a tabela `condominios` e lendo apenas `id` e `nome` da linha "Residencial Quinta da Niágara".

---

## 7. SQL revisado (NAO EXECUTADO)

Para eliminar a dependencia de um UUID numerico, a versao definitiva resolve o condominio pelo **nome exato**. E a mesma abordagem proposta na FASE 15.28, com a ressalva de que o nome deve ser conferido no Table Editor.

```sql
-- Substituir <email-controlado> pelo e-mail definido para o primeiro admin.
-- NAO EXECUTADO nesta fase.

insert into public.perfis (id, nome, email)
select u.id, 'Administrador', u.email
from auth.users u
where lower(u.email) = lower('<email-controlado>')
on conflict (id) do nothing;

insert into public.membros (
    condominio_id, perfil_id, papel, finalidade, ativo, aceitou_em
)
select c.id, p.id, 'auditor',
       'Administracao e auditoria da contabilidade do condominio',
       true, now()
from public.perfis p
cross join public.condominios c
where lower(p.email) = lower('<email-controlado>')
  and lower(c.nome) = lower('Residencial Quinta da Niágara')
  and c.ativo
on conflict (condominio_id, perfil_id, papel) do nothing;

-- Conferencia (somente leitura)
select c.id as condominio_id, c.nome as condominio, p.email,
       m.papel, m.ativo, m.finalidade
from public.membros m
join public.perfis p      on p.id = m.perfil_id
join public.condominios c on c.id = m.condominio_id
where lower(p.email) = lower('<email-controlado>');
```

**Validacao do SQL:** `perfis.id = auth.users.id`; `membros.perfil_id → perfis`; `papel='auditor'` valido no enum; `ativo=true`; `aceitou_em=now()`; finalidade preenchida; `on conflict ... do nothing` evita duplicatas e nao altera vinculos preexistentes; integridade referencial via FK; reexecucao segura; compativel com RLS (executado como `postgres`/SQL Editor). **Campo que depende de confirmacao manual:** o `where lower(c.nome) = ...` — se o nome exato divergir, a query nao insere (fail-safe).

Se a conferencia devolver **0 linhas**, parar. Se devolver **mais de uma**, parar — duplicata ou nome ambiguo.

---

## 8. Pendencias

| ID | Pendencia | Severidade |
|---|---|---|
| E-01 | UUID real do condominio de producao nao confirmado | **ALTO** |
| E-02 | Nome exato "Residencial Quinta da Niágara" deve ser conferido no Table Editor (acento e artigo) | **ALTO** |
| E-03 | Confirmar que existe exatamente uma linha ativa em `condominios` com esse nome | **MEDIO** |
| E-04 | Criar o usuario no Auth e confirmar `email_confirmed_at` (etapa futura) | **MEDIO** |
| E-05 | Referencia antiga em `MODELO_DADOS.md` diz "Quinta **de** Niágara" (divergencia documental) | **BAIXO** |

---

## 9. Riscos

| Severidade | Risco | Mitigacao |
|---|---|---|
| **CRITICO** | nenhum identificado | — |
| **ALTO** | Usar o UUID do seed em producao (vinculo no condominio errado) | SQL resolve pelo nome; confirmar no Table Editor; nunca usar `11111111-...` em producao |
| **ALTO** | Nome divergente (acento/artigo) impede o INSERT | conferir o nome exato; a query falha segura (0 linhas) |
| **MEDIO** | Multiplos condominios com nome similar | contar linhas antes; se >1, parar e escolher pelo ID lido manualmente |
| **BAIXO** | Divergencia documental antiga (`MODELO_DADOS.md`) | nao usar esse documento como fonte do nome |

---

## 10. Procedimento definitivo preparado (NAO EXECUTADO)

### A. Criacao do usuario
1. No Supabase Studio: **Authentication → Users**, criar/convidar a conta com o e-mail definido (informado no enunciado, mascarado neste relatorio).
2. Confirmar que `email_confirmed_at` esta preenchido.
3. Copiar o **UUID** do usuario em `auth.users`.

### B. Identificacao do condominio
4. No **Table Editor → `condominios`**, localizar a linha com nome **Residencial Quinta da Niágara**.
5. Anotar o `id` real e conferir o nome exato (inclusive acento). **Nao usar o UUID do seed.**

### C. Criacao do vinculo
6. Executar o SQL da secao 7 no SQL Editor, substituindo o e-mail.
7. O SQL insere `perfis` e cria **um unico** vinculo com `papel='auditor'`, `ativo=true`, `finalidade` preenchida.

### D. Validacao
8. Rodar a query de conferencia: exatamente **uma linha**, com o `condominio_id` real.
9. Fazer login no app publicado; o painel deve carregar sem `/sem-vinculo`.
10. Confirmar que nao existem vinculos adicionais para o mesmo perfil.

**Reversao (se necessario):** remover a linha de `membros` → `perfis` →, como ultimo recurso, o usuario em `auth.users` (cascade).

---

## 11. Evidencias da auditoria

- `grep` por "Quinta da Niágara" em `%TEMP%\opencode\higienizacao\fase13_1_sanitizacao`: somente documentos das fases 15.28/15.29 — **nenhum UUID de producao**.
- `grep` em `G:\Anperez_Condominios`: `AMBIENTE_TESTE_NIAGARA.md` linha 83 e `bootstrap_teste.sql` linhas 104-126 confirmam que o nome e aplicado ao ID do seed no ambiente local.
- `docs/MODELO_DADOS.md` linha 97 usa grafia antiga ("Quinta **de** Niágara") — divergencia documental, nao fonte de verdade.
- `supabase projects list`: projeto `aejuoiwxzzsxmhhizwau`, `linked=true`, sem credencial de consulta de tabelas remota disponivel.

---

## 12. Conclusao

**APROVADO COM RESSALVAS.**

A investigacao separou corretamente os identificadores: o UUID `11111111-...` e **de desenvolvimento/teste** (bootstrap local renomeia o condominio do seed para "Quinta da Niágara"), e **nao existe UUID de producao nos arquivos locais**. O SQL foi revisado e nao depende mais de numero algum — resolve o condominio pelo nome exato e falha com seguranca se nao encontrar exatamente a linha esperada.

A ressalva e obrigatoria: antes de qualquer execucao, o administrador deve abrir o Table Editor e confirmar o **nome exato** e o **ID real** do Residencial Quinta da Niágara. Nao foram feitas consultas remotas de dados, nem solicitacao de credenciais, nem qualquer alteracao.

**A criacao do usuario e a execucao do bootstrap sao etapas separadas, mediante autorizacao explicita.**

---

## Entrega final

- **UUID real do condominio:** nao confirmado — nenhum UUID de producao existe nos arquivos locais; o `11111111-...` e de teste.
- **Fonte da identificacao local:** `docs/AMBIENTE_TESTE_NIAGARA.md` e `supabase/bootstrap_teste.sql` (G:).
- **SQL pronto?** sim, na forma que resolve pelo nome; depende da confirmacao manual do nome/ID no Table Editor.
- **Pendencias:** E-01 a E-05 (acima).
- **Arquivos criados:** este relatorio e a entrada no diario.
- **Diario atualizado:** sim.
- **Alteracao remota executada:** **nenhuma**.
