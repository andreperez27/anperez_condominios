-- ============================================================================
-- MIGRATION - E6.7.2-B2.3: VINCULO DE PENDENCIAS AO PROCESSAMENTO
-- ============================================================================
-- FINALIDADE:
--   Permitir que a RPC fn_promover_processamento_staging persista as
--   pendencias geradas na promocao, com vinculo explicito ao processamento e
--   ao item que as originou. Hoje public.pendencias so guarda uma referencia
--   textual (staging_referencia), insuficiente para recuperar a fila de
--   auditoria por processamento e para deduplicar reexecucoes.
--
-- ESCOPO:
--   - Tres colunas aditivas e anulaveis: processamento_id,
--     processamento_item_id e motivo.
--   - FKs compostas tenant-aware (condominio_id sempre na chave).
--   - Indices para a consulta da fila e para a deduplicacao.
--   - Nenhum backfill, nenhuma inferencia, nenhuma remocao de legado.
--
-- DELETE:
--   - processamento_id em ON DELETE CASCADE: apagar o processamento e uma
--     purga explicita da extracao, como ja ocorre com o staging derivado.
--   - processamento_item_id em ON DELETE SET NULL (somente a coluna do item):
--     o reprocessamento apaga e recria itens; a pendencia historica precisa
--     sobreviver e apenas perde o vinculo direto.
--
-- SEGURANCA:
--   Nenhuma policy, RLS, grant ou dado e alterado. As colunas nascem sem
--   grant novo; o acesso continua pelas policies existentes e pela RPC
--   SECURITY DEFINER com filtro de tenant explicito.
--
-- IDEMPOTENTE: blocos DO com checagem de catalogo, create index if not
-- exists, drop/add de constraint condicionado.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Colunas aditivas
-- ----------------------------------------------------------------------------
do $$
begin
    if not exists (
        select 1 from information_schema.columns
         where table_schema = 'public' and table_name = 'pendencias'
           and column_name = 'processamento_id'
    ) then
        alter table public.pendencias add column processamento_id uuid;
    end if;

    if not exists (
        select 1 from information_schema.columns
         where table_schema = 'public' and table_name = 'pendencias'
           and column_name = 'processamento_item_id'
    ) then
        alter table public.pendencias add column processamento_item_id uuid;
    end if;

    if not exists (
        select 1 from information_schema.columns
         where table_schema = 'public' and table_name = 'pendencias'
           and column_name = 'motivo'
    ) then
        alter table public.pendencias add column motivo text;
    end if;
end
$$;

-- ----------------------------------------------------------------------------
-- 2. FKs compostas tenant-aware
-- ----------------------------------------------------------------------------
do $$
begin
    if not exists (
        select 1 from pg_constraint
         where conname = 'pendencias_processamento_condominio_fkey'
           and conrelid = 'public.pendencias'::regclass
    ) then
        alter table public.pendencias
            add constraint pendencias_processamento_condominio_fkey
            foreign key (processamento_id, condominio_id)
            references public.processamento_documentos(id, condominio_id)
            on delete cascade;
    end if;

    if not exists (
        select 1 from pg_constraint
         where conname = 'pendencias_item_condominio_fkey'
           and conrelid = 'public.pendencias'::regclass
    ) then
        alter table public.pendencias
            add constraint pendencias_item_condominio_fkey
            foreign key (processamento_item_id, condominio_id)
            references public.processamento_itens(id, condominio_id)
            on delete set null (processamento_item_id);
    end if;
end
$$;

-- ----------------------------------------------------------------------------
-- 3. Indices
-- ----------------------------------------------------------------------------
create index if not exists ix_pendencias_processamento
    on public.pendencias (processamento_id)
    where processamento_id is not null;

create index if not exists ix_pendencias_processamento_item
    on public.pendencias (processamento_item_id)
    where processamento_item_id is not null;

-- Deduplicacao da pendencia aberta por item. A RPC protege a corrida com
-- pg_advisory_xact_lock por processamento; o indice e' defesa adicional.
drop index if exists public.ix_pendencias_item_tipo_aberta;
create index if not exists ix_pendencias_item_aberta
    on public.pendencias (processamento_item_id)
    where processamento_item_id is not null
      and status in ('aberta', 'em_analise');

comment on column public.pendencias.processamento_id is
    'Processamento documental que originou a pendencia na promocao. Nulo nas '
    'pendencias manuais e nas anteriores a B2.3.';
comment on column public.pendencias.processamento_item_id is
    'Item do processamento que originou a pendencia. Em ON DELETE SET NULL '
    'para sobreviver ao reprocessamento que apaga e recria itens.';
comment on column public.pendencias.motivo is
    'Motivo tecnico curto da pendencia (ex.: sem_fundo, dados_insuficientes, '
    'decisao_manter_pendente). Usado na deduplicacao da RPC.';
