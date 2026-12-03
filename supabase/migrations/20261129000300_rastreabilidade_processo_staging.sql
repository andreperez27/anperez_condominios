-- ============================================================================
-- MIGRATION — E6.6.4.2: RASTREABILIDADE PROCESSAMENTO → STAGING
-- ============================================================================
-- FINALIDADE:
--   permitir que itens extraídos pelo Edge Function `processar-documento`
--   (tabelas `processamento_documentos` / `processamento_itens`) sejam
--   vinculados a registros de `staging_lancamentos`, com rastreabilidade
--   integral, isolamento multitenant e proteção contra duplicidades.
--
--   Esta migration é ADITIVA: apenas adiciona colunas, índices, constraints
--   e policies. Não remove, não altera e não popula dados existentes.
--   Não cria lançamentos financeiros. Não chama `fn_aprovar_staging`.
--   Não altera dados históricos.
--
--   Os novos campos são opcionais (nullable), de modo que registros
--   históricos de staging continuam válidos sem preenchimento.
--
-- SEGURANÇA:
--   RLS + FORCE RLS já existem em `staging_lancamentos`; esta migration
--   adiciona policies de leitura/escrita para `authenticated` com filtro
--   de tenant explícito (`fn_acessa_condominio(condominio_id)`).
--   `service_role` já possui grants amplos; não são necessários grants
--   adicionais para o funcionamento da aplicação.
--
-- IDEMPOTENTE: usa blocos DO para adicionar colunas e constraints
-- condicionalmente; `create index if not exists` e `create unique index
-- if not exists` são nativos do PostgreSQL.
-- ============================================================================

-- Colunas de rastreabilidade no staging (adicionadas condicionalmente)
do $$
begin
    if not exists (
        select 1 from information_schema.columns
        where table_schema = 'public'
          and table_name = 'staging_lancamentos'
          and column_name = 'processamento_id'
    ) then
        alter table public.staging_lancamentos
            add column processamento_id uuid;
    end if;
end
$$;

do $$
begin
    if not exists (
        select 1 from information_schema.columns
        where table_schema = 'public'
          and table_name = 'staging_lancamentos'
          and column_name = 'processamento_item_id'
    ) then
        alter table public.staging_lancamentos
            add column processamento_item_id uuid;
    end if;
end
$$;

do $$
begin
    if not exists (
        select 1 from information_schema.columns
        where table_schema = 'public'
          and table_name = 'staging_lancamentos'
          and column_name = 'classificacao_origem'
    ) then
        alter table public.staging_lancamentos
            add column classificacao_origem text;
    end if;
end
$$;

do $$
begin
    if not exists (
        select 1 from information_schema.columns
        where table_schema = 'public'
          and table_name = 'staging_lancamentos'
          and column_name = 'dados_origem'
    ) then
        alter table public.staging_lancamentos
            add column dados_origem jsonb;
    end if;
end
$$;

-- Chaves estrangeiras para rastrear a origem do processamento
do $$
begin
    if not exists (
        select 1 from pg_constraint
        where conname = 'staging_lancamentos_processamento_id_fkey'
          and conrelid = 'public.staging_lancamentos'::regclass
    ) then
        alter table public.staging_lancamentos
            add constraint staging_lancamentos_processamento_id_fkey
            foreign key (processamento_id)
            references public.processamento_documentos(id)
            on delete cascade;
    end if;
end
$$;

do $$
begin
    if not exists (
        select 1 from pg_constraint
        where conname = 'staging_lancamentos_processamento_item_id_fkey'
          and conrelid = 'public.staging_lancamentos'::regclass
    ) then
        alter table public.staging_lancamentos
            add constraint staging_lancamentos_processamento_item_id_fkey
            foreign key (processamento_item_id)
            references public.processamento_itens(id)
            on delete cascade;
    end if;
end
$$;

-- Índices para consultas de rastreabilidade
create index if not exists idx_staging_lancamentos_processamento_id
    on public.staging_lancamentos(processamento_id);

create index if not exists idx_staging_lancamentos_processamento_item_id
    on public.staging_lancamentos(processamento_item_id);

create index if not exists idx_staging_lancamentos_classificacao_origem
    on public.staging_lancamentos(classificacao_origem);

-- Unicidade: um item de processamento só pode estar vinculado a um único
-- registro de staging (protege contra duplicidade no reprocessamento)
create unique index if not exists idx_staging_lancamentos_processamento_item_id_unique
    on public.staging_lancamentos(processamento_item_id)
    where processamento_item_id is not null;

-- Check: classificação de origem deve ser um dos valores válidos
do $$
begin
    if not exists (
        select 1 from pg_constraint
        where conname = 'staging_lancamentos_classificacao_origem_check'
          and conrelid = 'public.staging_lancamentos'::regclass
    ) then
        alter table public.staging_lancamentos
            add constraint staging_lancamentos_classificacao_origem_check
            check (
                classificacao_origem is null
                or classificacao_origem = any (
                    array['reconhecido'::text, 'inferido'::text, 'desconhecido'::text]
                )
            );
    end if;
end
$$;

-- Policies de RLS para staging_lancamentos (não existiam previamente)
do $$
begin
    if not exists (
        select 1 from pg_policy
        where polrelid = 'public.staging_lancamentos'::regclass
          and polname = 'staging_lancamentos_leitura'
    ) then
        create policy staging_lancamentos_leitura
            on public.staging_lancamentos
            for select
            using (public.fn_acessa_condominio(condominio_id));
    end if;
end
$$;

do $$
begin
    if not exists (
        select 1 from pg_policy
        where polrelid = 'public.staging_lancamentos'::regclass
          and polname = 'staging_lancamentos_escrita'
    ) then
        create policy staging_lancamentos_escrita
            on public.staging_lancamentos
            for insert with check (public.fn_acessa_condominio(condominio_id));
    end if;
end
$$;

-- Comentários de documentação
comment on column public.staging_lancamentos.processamento_id is
    'Referência ao processamento_documentos que originou este staging (E6.6.4.2)';

comment on column public.staging_lancamentos.processamento_item_id is
    'Referência ao processamento_itens que originou este staging (E6.6.4.2)';

comment on column public.staging_lancamentos.classificacao_origem is
    'Classificação original do processamento: reconhecido / inferido / desconhecido (E6.6.4.2)';

comment on column public.staging_lancamentos.dados_origem is
    'Cópia dos dados brutos de extração do processamento_item (E6.6.4.2)';
