-- ============================================================================
-- MIGRATION 20261114003010 — FASE 1.4: INICIALIZAÇÃO DA POLÍTICA DE
--                           VISIBILIDADE NA CRIAÇÃO DO CONDOMÍNIO
-- ============================================================================
-- FINALIDADE (uma migration, uma finalidade):
--   garantir que TODO condomínio nasça com a sua política de visibilidade
--   (a tabela `config_visibilidade`), sem depender de passo manual.
--
-- O ACHADO (D-01 da auditoria de prontidão do Gate C)
-- -----------------------------------------------------
-- `fn_resumo` (e as views com gate de granularidade) leem a politica de
-- `config_visibilidade`. Se o condomínio não tiver linha para o papel do
-- usuário, a função RECUSA (42501 — 'sem politica de visibilidade no
-- condominio') e as views devolvem ZERO linhas.
--
-- Isso é FAIL-CLOSED (nunca abre acesso) — e é a garantia de segurança que
-- queremos. Mas o efeito de produto é que um condomínio recém-criado fica
-- SEM PAINEL até alguém configurar a política na mão (4 chamadas: uma por
-- papel). No fixture local o Condominio B está exatamente assim: 2 membros,
-- 0 linhas de política, painel recusado.
--
-- POR QUE UM GATILHO (e não uma RPC de criação)
-- ----------------------------------------------
-- 1. HOJE SÓ O `postgres` INSERE EM `condominios` (verificado: `authenticated`
--    e `app_owner` não têm INSERT; a tabela só tem a policy de leitura).
--    O gatilho cobre QUALQUER caminho de criação — o script de início, uma
--    futura RPC de administração, uma importação — sem depender de disciplina
--    humana.
-- 2. NÃO AMPLIA PRIVILÉGIO: a função do gatilho é `SECURITY DEFINER` com
--    owner `app_owner` e `EXECUTE` liberado só ao `postgres`. Nenhum papel
--    ganha acesso novo.
-- 3. É TRANSACIONAL E FAIL-CLOSED: se a semeadura falhar, o `INSERT` do
--    condomínio é revertido junto (mesma transação) — nunca existe
--    condomínio sem política.
-- 4. NÃO DUPLICA e NÃO SOBRESCREVE: `on conflict ... do nothing`; o
--    gatilho só age em `INSERT` (um `UPDATE` de nome não toca a política) e a
--    alteração continua sendo de `fn_atualizar_visibilidade` (auditor).
--    `atualizado_por` fica NULL: a semeadura não é feita por um usuário
--    (a coluna referencia `perfis(id)`).
-- 5. ISOLAMENTO: a função recebe `new.id` do próprio `INSERT` — não há
--    caminho para um usuário inicializar a política de OUTRO condomínio.
--
-- A LINHA DE BASE (medida no condomínio A, que é a referência)
-- ------------------------------------------------------------
--   papel            granularidade_max  limiar  bloqueia_unidade
--   auditor          unidade             0       false
--   leitor           fundo               5       true
--   sindico          unidade             1       false
--   conselho_fiscal  unidade             1       false
--
--   * `admin_plataforma` NÃO é semeado: é um papel de PLATAFORMA (não
--     pertence a um condomínio) — o condomínio A também não tem linha dele.
--
-- PRÉ-REQUISITO: o catálogo `granularidade_ordem` precisa estar populado
-- (migration `03000`, que roda ANTES desta). Sem ele, a FK
-- `config_visibilidade_granularidade_max_fkey` reprovaria o INSERT do
-- condomínio — e, no hospedado, o catálogo só existia no seed (que não é
-- aplicado lá).
--
-- Idempotência: `create or replace function`, `drop trigger if exists` +
-- `create trigger`, `on conflict do nothing` — a migration pode ser
-- reaplicada sem mudar o estado.
-- ============================================================================

-- ============================================================================
-- A FUNÇÃO DO GATILHO
-- ============================================================================
create or replace function public.fn_inicializar_visibilidade_do_condominio()
returns trigger
language plpgsql
volatile
security definer
set search_path = public, auth, extensions, pg_temp
as $fn$
begin
    -- As 4 politicas de NEGÓCIO, com a mesma linha de base do condomínio A.
    -- `admin_plataforma` fica de fora (é um papel de plataforma).
    insert into public.config_visibilidade (
        condominio_id,
        papel,
        granularidade_max,
        limiar_minimo_unidades,
        bloqueia_unidade,
        atualizado_por
    )
    select new.id,
           p.papel,
           p.granularidade_max,
           p.limiar_minimo_unidades,
           p.bloqueia_unidade,
           null::uuid
      from (
          values ('auditor'::public.papel_membro, 'unidade'::text, 0::integer, false),
                 ('leitor'::public.papel_membro, 'fundo'::text, 5::integer, true),
                 ('sindico'::public.papel_membro, 'unidade'::text, 1::integer, false),
                 ('conselho_fiscal'::public.papel_membro, 'unidade'::text, 1::integer, false)
      ) as p(papel, granularidade_max, limiar_minimo_unidades, bloqueia_unidade)
    on conflict (condominio_id, papel) do nothing;

    return new;
end;
$fn$;

comment on function public.fn_inicializar_visibilidade_do_condominio() is
    'Semeia a politica de visibilidade (4 papeis de negocio) do condominio recem-criado. Chamada pelo trigger trg_inicializa_visibilidade. Nao duplica e nao sobrescreve configuracao existente (DO NOTHING).';

-- A função tem de rodar como um papel BYPASSRLS (app_owner), ou o INSERT
-- falharia com violação de RLS em toda escrita de negócio.
--
-- D5 + N9: o `CREATE` no schema é concedido e REVOGADO na MESMA transação
-- (a concessão permanente fica no bootstrap, e o bootstrap remoto já não
-- concede `create` — ver F-01).
grant create on schema public to app_owner;

alter function public.fn_inicializar_visibilidade_do_condominio() owner to app_owner;

revoke create on schema public from app_owner;

-- NENHUM papel de aplicacao executa essa funcao: ela e' do gatilho.
revoke all on function public.fn_inicializar_visibilidade_do_condominio() from public, anon, authenticated;

grant execute on function public.fn_inicializar_visibilidade_do_condominio() to postgres;

-- ============================================================================
-- O GATILHO
-- ============================================================================
drop trigger if exists trg_inicializa_visibilidade on public.condominios;

create trigger trg_inicializa_visibilidade
    after insert on public.condominios
    for each row
    execute function public.fn_inicializar_visibilidade_do_condominio();

comment on trigger trg_inicializa_visibilidade on public.condominios is
    'Fase 1.4 (D-01): todo condominio nasce com a politica de visibilidade. Falha aqui = falha do INSERT do condominio (mesma transacao).';
