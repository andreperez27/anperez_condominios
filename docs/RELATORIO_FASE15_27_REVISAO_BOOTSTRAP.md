# Relatorio da FASE 15.27 - Revisao final do bootstrap do primeiro administrador

**Data:** 20/11/2026
**Classificacao:** **APROVADA**
**Objetivo:** validar integralmente o SQL e o procedimento do `RELATORIO_FASE15_26_PREPARACAO_PRIMEIRO_ADMIN.md`, sem executar nada.

Fase **somente de revisao**. Nenhum usuario foi criado, nenhum convite/enviado e-mail, nenhum SQL executado, nenhum dado/RLS/permissao/codigo alterado, nenhum commit/push. Nenhum e-mail pessoal, credencial ou token foi exibido.

---

## 1. SQL completo (NAO EXECUTADO)

Versao revisada do rascunho da FASE 15.26. A unica mudanca material e o `on conflict ... do nothing` em `membros` — para **nao alterar vinculos preexistentes** (o rascunho usava `do update`, que sobrescreveria `finalidade` e `ativo`).

```sql
-- ============================================================================
-- BOOTSTRAP DO PRIMEIRO ADMINISTRADOR — SOMENTE REVISAO (FASE 15.27)
-- NAO EXECUTADO. Substituir <email-controlado> antes de qualquer execucao.
-- Executar no SQL Editor do Supabase como postgres/supabase_admin.
-- ============================================================================

-- Etapa A: perfil de apresentacao (id = auth.users.id)
insert into public.perfis (id, nome, email)
select u.id, 'Administrador', u.email
from auth.users u
where lower(u.email) = lower('<email-controlado>')
on conflict (id) do nothing;

-- Etapa B: vinculo administrativo no condominio
insert into public.membros (
    condominio_id,
    perfil_id,
    papel,
    finalidade,
    ativo,
    aceitou_em
)
select
    '11111111-1111-1111-1111-111111111111',   -- confirmar no Table Editor
    p.id,
    'auditor',
    'Administracao e auditoria da contabilidade do condominio',
    true,
    now()
from public.perfis p
where lower(p.email) = lower('<email-controlado>')
on conflict (condominio_id, perfil_id, papel) do nothing;

-- Etapa C: conferencia (somente leitura)
select
    c.nome        as condominio,
    p.email       as usuario,
    m.papel,
    m.ativo,
    m.finalidade,
    m.aceitou_em
from public.membros m
join public.perfis p     on p.id = m.perfil_id
join public.condominios c on c.id = m.condominio_id
where lower(p.email) = lower('<email-controlado>');
```

---

## 2. Verificacao do SQL, ponto a ponto

| Requisito | Analise | Resultado |
|---|---|---|
| `auth.users.id` ↔ `perfis.id` | `perfis.id uuid primary key references auth.users(id) on delete cascade`; o INSERT usa `u.id` diretamente | **correto** |
| Integridade de `membros.perfil_id` | `perfil_id uuid not null references perfis(id) on delete cascade`; o INSERT busca `p.id` em `perfis` pelo mesmo e-mail | **correto** |
| Condominio | ID `11111111-...` do seed; FK `condominio_id → condominios.id`. **Confirmar no Table Editor** antes de executar | **correto, com verificacao pendente** |
| Enum `membros.papel` | `papel_membro` contem `auditor` — valor valido | **correto** |
| Finalidade | campo `text`, preenchido explicitamente (base da minimizacao LGPD) | **correto** |
| Estado ativo | `ativo = true` e `aceitou_em = now()` | **correto** |
| Duplicatas | `perfis.id` e PK → `on conflict (id) do nothing`; `membros` tem `unique (condominio_id, perfil_id, papel)` → `on conflict (...) do nothing` | **correto** |
| Falha parcial | A e B sao statements separados: se A falhar, B nao encontra perfil e nao insere; se B falhar, o perfil ja existe e pode-se reexecutar somente B. Ambos sao idempotentes | **seguro** |
| Nao alterar preexistentes | `do nothing` em ambos; **nenhum** UPDATE, nenhum DELETE, nenhuma alteracao em `auth.users` | **correto** |

### 2.1 Ponto de atencao identificado — grants de escrita

O grant de `insert, update` em `public.membros` e `public.perfis` para `app_owner` existe apenas no **bootstrap local** (`supabase/bootstrap/00-zerar_privilegios_padrao.sql`, linhas 259-260). O bootstrap remoto (`01-zerar_privilegios_remoto.sql`) **nao replica essas escritas** (documentado no proprio arquivo).

**Impacto:** nenhum sobre este procedimento, porque o SQL sera executado no **SQL Editor como `postgres`**, que tem privilegio total e `BYPASSRLS` — ele grava em `perfis`/`membros` independentemente do grant do `app_owner`. O app, por sua vez, **nao precisa** de INSERT em `membros`: ele apenas le via helpers. Nao foi feita nenhuma alteracao de grants.

### 2.2 Condicao de exito esperada

A query C deve devolver **uma unica linha**, com `papel = auditor`, `ativo = true`, `finalidade` preenchida e o nome do condomínio. Zero linhas = e-mail nao encontrado ou vínculo nao gravado; duas ou mais = duplicata preexistente (interromper).

---

## 3. Revisao das permissoes do papel `auditor`

### 3.1 O que `auditor` permite

| Area | Operacoes | Evidencia (migration `01200`) |
|---|---|---|
| Convites | SELECT, INSERT/UPDATE/DELETE | `convites_leitura`, `convites_escrita` |
| Configuracao contabil | escrita em `fundos`, `rubricas`, `rubrica_aliases`, `contas_origem`, `config_visibilidade`, `config_retencao_acesso`, `status_competencia` | policies `*_escrita` |
| Lancamentos | leitura (com `sindico`/`conselho_fiscal`) e escrita exclusiva | `lancamentos_leitura`, `lancamentos_escrita` |
| Classificacao | escrita em `lancamento_rubrica` | `lancamento_rubrica_escrita` |
| Transferencias/duplicatas | leitura e escrita | policies correspondentes |
| Conciliacao | leitura (qualquer membro) e escrita exclusiva | `conciliacoes_*` |
| Documentos/anexos/pendencias | leitura e escrita | policies correspondentes |
| Contestacoes | leitura, UPDATE (responder); INSERT tambem e permitido | `contestacoes_*` |
| Logs | leitura de `auditoria_log`, `acesso_log`, `config_retencao_acesso` | policies de log |
| RPCs privilegiadas | chamadas que exigem `fn_e_membro(cond, 'auditor')` | migration `01400`, linhas 237, 312, 476, 541, 598, 649, 764, 812 |

### 3.2 O que `auditor` NAO permite

- Nao le tabelas de detalhe diretamente sem grant — o acesso e mediado por views/RPCs; `authenticated` nao tem GRANT sobre as tabelas de negocio.
- Nao altera RLS, policies, grants, roles ou estrutura.
- Nao cria/edita usuarios em `auth.users` — isso e feito no Studio/Admin API.
- Nao insere nem altera `membros` (nao ha policy de INSERT/UPDATE) — nao pode escalar privilegios nem convidar outros administradores via banco.
- Nao acessa outros condominios: toda policy e funcao filtra por `condominio_id` da linha.
- Nao usa `admin_plataforma`: esse valor do enum nao participa de nenhuma policy.

### 3.3 Conclusao sobre o nivel administrativo

**`auditor` e, na pratica, o nivel administrativo da aplicacao.** E o unico papel com escrita ampla, acesso a logs e as RPCs de configuracao. `sindico` e `conselho_fiscal` tem leitura ampla e escrita pontual (contestacoes/anotacoes); `leitor` ve apenas agregados. Portanto, atribuir `auditor` a primeira conta atende ao requisito de "acesso administrativo legitimo, sem desabilitar RLS ou criar excecoes inseguras".

---

## 4. Sequencia operacional com pontos de interrupcao

| # | Acao | Verificacao | Se falhar |
|---|---|---|---|
| 1 | Criar/convidar usuario no Studio (Authentication → Users), com e-mail controlado | Usuario aparece na lista | Parar; conferir SMTP/template do convite. Nao reenviar em loop |
| 2 | Confirmar identidade criada | `email_confirmed_at` preenchido na linha do usuario | Se vazio, confirmar no Studio antes de seguir |
| 3 | Obter o UUID e confirmar o condominio | Copiar o `id` do usuario; conferir `condominios` no Table Editor | Se o condominio nao existir, parar — nao inventar ID |
| 4 | Executar o SQL A e B no SQL Editor | `EXIT`/mensagem de sucesso; nenhum erro de FK/enum | Reexecutar somente o statement que falhou (idempotentes). Se erro de FK, conferir IDs |
| 5 | Conferir com a query C | exatamente 1 linha, `auditor`, `ativo`, finalidade | 0 linhas = e-mail divergente; 2+ = duplicata — parar |
| 6 | Primeiro login no app | `/login` com a conta; sem mensagem de erro generica | Conferir `email_confirmed_at` e senha localmente; nao compartilhar |
| 7 | Confirmar acesso ao condominio | painel carrega com o nome do condominio; modulos disponiveis | `/sem-vinculo` = vínculo nao gravado; voltar ao passo 4 |

**Recuperacao:** os statements A e B sao `on conflict do nothing` — reexecuta-los e seguro e nao duplica nem sobrescreve. A exclusao do vinculo (reversao) deve seguir: `delete from public.membros where ...` → `delete from public.perfis where ...` →, apenas como ultimo recurso, remover o usuario em `auth.users` (cuidado: FK `on delete cascade` remove perfil e membro automaticamente).

---

## 5. Riscos

| ID | Risco | Mitigacao |
|---|---|---|
| R-01 | ID do condominio divergente no remoto | confirmar no Table Editor antes do passo 4 |
| R-02 | `email_confirmed_at` vazio | verificar no passo 2; confirmacao obrigatoria esta ativa |
| R-03 | Convidado nao recebe o e-mail | verificar SMTP; nao reenviar em loop |
| R-04 | Falha parcial A/B | ambos idempotentes; reexecutar somente o que falhou |
| R-05 | Vinculo preexistente sobrescrito | versao revisada usa `do nothing` — nao altera nada |
| R-06 | Uso indevido de `admin_plataforma` | nao usar; `auditor` e o papel administrativo real |

---

## 6. Parecer final

**APROVADA.**

O SQL foi revisado contra a estrutura real das migrations: correspondencia `auth.users.id` ↔ `perfis.id`, integridade de `membros.perfil_id`, enum `auditor` valido, finalidade e estado ativo preenchidos, protecao contra duplicatas e nenhuma alteracao de vinculos preexistentes (o `do update` do rascunho foi substituido por `do nothing`). O ponto de atencao sobre grants de escrita foi avaliado: o SQL roda como `postgres`, entao nao ha impacto.

A revisao de permissoes confirmou que `auditor` e o nivel administrativo efetivo da aplicacao, com escrita ampla e acesso a RPCs, sem poder alterar usuarios, RLS ou escalar entre condominios. A sequencia operacional e os pontos de recuperacao estao definidos.

**Nada foi executado. Aguardo autorizacao expressa antes de qualquer operacao remota.**
