-- ============================================================================
-- MIGRATION - E6.7.2-B1: ESTRUTURA E RASTREABILIDADE DOCUMENTAL
-- ============================================================================
-- FINALIDADE:
--   implementar a estrutura de banco da B1 da especificacao consolidada
--   (docs/ESPECIFICACAO_TECNICA_E6_7_2_B1_3_PROMOCAO_STAGING.md):
--     - documento_id em processamento_documentos (nullable, sem backfill)
--     - processamento_documento_vinculo (append-only, historico ambiguo)
--     - v_processamento_documento_resolvido (resolucao deterministica)
--     - lancamentos.staging_id (nullable, FK composta, historico preservado)
--     - processamento_decisoes (append-only, decisoes humanas versionadas)
--     - promocao_execucoes (append-only, historico de execucoes da RPC futura)
--
--   NAO implementa nesta migration:
--     - fn_promover_processamento_staging (B2)
--     - extrator canonico / Edge Function (B3)
--     - interface (B4)
--     - evidencia_indicador_competencia: a B1.3 a listou entre as estruturas
--       propostas, mas o bloco B1 do plano de implementacao nao a inclui e
--       a secao 16 a deixou como decisao pendente. Registrada como ambiguidade;
--       nao improvisada nesta migration.
--
-- DIAGNOSTICO PREVIO (medido em Local e DEV):
--   Local: 0 documentos, 0 processamentos; DEV: 4 documentos, TODOS sem
--   fonte_id, e 0 vinculos por fonte. Nao havia ambiguidade historica a
--   resolver e nenhum backfill foi inferido.
--
-- SEGURANCA:
--   RLS + FORCE RLS nas tabelas novas, revoke triplo, owner app_owner,
--   FKs compostas por condominio, triggers append-only efetivos.
--   Nenhuma policy existente foi alterada; nenhum grant ampliado a
--   anon/authenticated.
--
-- IDEMPOTENTE: create table if not exists, blocos DO, create index if not
-- exists, create or replace view, grants/revokes repetiveis.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Unicidades compostas que sustentam as FKs tenant-aware
-- (seguras: id ja e' chave primaria em todas)
-- ----------------------------------------------------------------------------
create unique index if not exists idx_processamento_documentos_id_condominio
    on public.processamento_documentos (id, condominio_id);
create unique index if not exists idx_processamento_itens_id_condominio
    on public.processamento_itens (id, condominio_id);
create unique index if not exists idx_staging_lancamentos_id_condominio
    on public.staging_lancamentos (id, condominio_id);

-- ----------------------------------------------------------------------------
-- Vínculo direto documento <-> processamento (sem backfill)
-- ----------------------------------------------------------------------------
do $$
begin
    if not exists (
        select 1 from information_schema.columns
         where table_schema='public' and table_name='processamento_documentos'
           and column_name='documento_id'
    ) then
        alter table public.processamento_documentos
            add column documento_id uuid;
    end if;
end
$$;

do $$
begin
    if not exists (
        select 1 from pg_constraint
         where conname='processamento_documentos_documento_id_fkey'
           and conrelid='public.processamento_documentos'::regclass
    ) then
        alter table public.processamento_documentos
            add constraint processamento_documentos_documento_id_fkey
            foreign key (documento_id) references public.documentos(id);
    end if;
    if not exists (
        select 1 from pg_constraint
         where conname='processamento_documentos_doc_condominio_fkey'
           and conrelid='public.processamento_documentos'::regclass
    ) then
        alter table public.processamento_documentos
            add constraint processamento_documentos_doc_condominio_fkey
            foreign key (documento_id, condominio_id)
            references public.documentos(id, condominio_id);
    end if;
end
$$;

create unique index if not exists idx_processamento_doc_documento_parser
    on public.processamento_documentos (documento_id, parser_versao, tipo_processamento)
    where documento_id is not null;

comment on column public.processamento_documentos.documento_id is
    'Documento original de forma inequivoca. Nulo em registros historicos '
    'cujo vinculo so pode ser resolvido por processamento_documento_vinculo.';

-- ----------------------------------------------------------------------------
-- Compatibilidade histórica: associação append-only
-- ----------------------------------------------------------------------------
create table if not exists public.processamento_documento_vinculo (
    id               uuid primary key default gen_random_uuid(),
    processamento_id uuid not null,
    documento_id     uuid not null,
    condominio_id    uuid not null references public.condominios(id),
    criterio         text not null,
    confianca        numeric(5,4) not null default 1.0000
                         check (confianca >= 0 and confianca <= 1),
    criado_em        timestamptz not null default now(),
    constraint processamento_documento_vinculo_unico
        unique (processamento_id, documento_id, criterio)
);

do $$
begin
    if not exists (
        select 1 from pg_constraint
         where conname='processamento_documento_vinculo_proc_condominio_fkey'
           and conrelid='public.processamento_documento_vinculo'::regclass
    ) then
        alter table public.processamento_documento_vinculo
            add constraint processamento_documento_vinculo_proc_condominio_fkey
            foreign key (processamento_id, condominio_id)
            references public.processamento_documentos(id, condominio_id);
    end if;
    if not exists (
        select 1 from pg_constraint
         where conname='processamento_documento_vinculo_doc_condominio_fkey'
           and conrelid='public.processamento_documento_vinculo'::regclass
    ) then
        alter table public.processamento_documento_vinculo
            add constraint processamento_documento_vinculo_doc_condominio_fkey
            foreign key (documento_id, condominio_id)
            references public.documentos(id, condominio_id);
    end if;
end
$$;

create index if not exists idx_proc_doc_vinculo_processamento
    on public.processamento_documento_vinculo (processamento_id, condominio_id);
create index if not exists idx_proc_doc_vinculo_documento
    on public.processamento_documento_vinculo (documento_id, condominio_id);

alter table public.processamento_documento_vinculo enable row level security;
alter table public.processamento_documento_vinculo force  row level security;
revoke all on public.processamento_documento_vinculo from public;
revoke all on public.processamento_documento_vinculo from anon;
revoke all on public.processamento_documento_vinculo from authenticated;

-- ----------------------------------------------------------------------------
-- Rastreabilidade staging -> lançamento
-- ----------------------------------------------------------------------------
do $$
begin
    if not exists (
        select 1 from information_schema.columns
         where table_schema='public' and table_name='lancamentos'
           and column_name='staging_id'
    ) then
        alter table public.lancamentos add column staging_id uuid;
    end if;
end
$$;

do $$
begin
    if not exists (
        select 1 from pg_constraint
         where conname='lancamentos_staging_condominio_fkey'
           and conrelid='public.lancamentos'::regclass
    ) then
        alter table public.lancamentos
            add constraint lancamentos_staging_condominio_fkey
            foreign key (staging_id, condominio_id)
            references public.staging_lancamentos(id, condominio_id)
            on delete restrict;
    end if;
end
$$;

create unique index if not exists idx_lancamentos_staging_unico
    on public.lancamentos (staging_id) where staging_id is not null;

comment on column public.lancamentos.staging_id is
    'Staging que originou o lançamento. Nulo em lançamentos históricos; '
    'nunca preenchido por semelhança de valor, descrição ou posição.';

-- ----------------------------------------------------------------------------
-- Decisões humanas (append-only)
-- ----------------------------------------------------------------------------
create table if not exists public.processamento_decisoes (
    id                  uuid primary key default gen_random_uuid(),
    processamento_id    uuid not null
                            references public.processamento_documentos(id) on delete cascade,
    processamento_item_id uuid not null
                            references public.processamento_itens(id) on delete cascade,
    condominio_id       uuid not null references public.condominios(id),
    versao_contrato     integer not null default 1,
    decisao             text not null
                            check (decisao in ('confirmar','selecionar','manter_pendente',
                                               'rejeitar','esclarecer')),
    codigo_conta        text,
    rubrica_id          uuid references public.rubricas(id),
    fundo_id            uuid references public.fundos(id),
    justificativa       text,
    decidido_por        uuid not null default public.fn_usuario_atual()
                            references public.perfis(id),
    decidido_em         timestamptz not null default now(),
    decisao_anterior_id uuid references public.processamento_decisoes(id)
                            on delete restrict,
    criado_em           timestamptz not null default now()
);

do $$
begin
    if not exists (
        select 1 from pg_constraint
         where conname='processamento_decisoes_item_condominio_fkey'
           and conrelid='public.processamento_decisoes'::regclass
    ) then
        alter table public.processamento_decisoes
            add constraint processamento_decisoes_item_condominio_fkey
            foreign key (processamento_item_id, condominio_id)
            references public.processamento_itens(id, condominio_id);
    end if;
end
$$;

create index if not exists idx_processamento_decisoes_item
    on public.processamento_decisoes (processamento_item_id, decidido_em desc);
create index if not exists idx_processamento_decisoes_condominio
    on public.processamento_decisoes (condominio_id, processamento_id);

alter table public.processamento_decisoes enable row level security;
alter table public.processamento_decisoes force  row level security;
revoke all on public.processamento_decisoes from public;
revoke all on public.processamento_decisoes from anon;
revoke all on public.processamento_decisoes from authenticated;

-- ----------------------------------------------------------------------------
-- Execuções de promoção (append-only, com transição controlada de status)
-- ----------------------------------------------------------------------------
create table if not exists public.promocao_execucoes (
    id              uuid primary key default gen_random_uuid(),
    condominio_id   uuid not null references public.condominios(id),
    processamento_id uuid not null,
    fingerprint     text not null,
    status          text not null default 'em_andamento'
                        check (status in ('em_andamento','concluida','erro')),
    contagens       jsonb not null default '{}'::jsonb,
    avisos          jsonb not null default '[]'::jsonb,
    erros           jsonb not null default '[]'::jsonb,
    erro            text,
    usuario_id      uuid,
    iniciado_em     timestamptz not null default now(),
    concluido_em    timestamptz,
    criado_em       timestamptz not null default now()
);

do $$
begin
    if not exists (
        select 1 from pg_constraint
         where conname='promocao_execucoes_proc_condominio_fkey'
           and conrelid='public.promocao_execucoes'::regclass
    ) then
        alter table public.promocao_execucoes
            add constraint promocao_execucoes_proc_condominio_fkey
            foreign key (processamento_id, condominio_id)
            references public.processamento_documentos(id, condominio_id);
    end if;
end
$$;

create index if not exists idx_promocao_execucoes_processamento
    on public.promocao_execucoes (condominio_id, processamento_id, iniciado_em desc);

alter table public.promocao_execucoes enable row level security;
alter table public.promocao_execucoes force  row level security;
revoke all on public.promocao_execucoes from public;
revoke all on public.promocao_execucoes from anon;
revoke all on public.promocao_execucoes from authenticated;

-- ----------------------------------------------------------------------------
-- Proteção append-only efetiva
-- ----------------------------------------------------------------------------
create or replace function public.fn_proteger_append_only()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
begin
    raise exception 'tabela append-only: alteração ou exclusão não permitida'
        using errcode = '42501';
end;
$fn$;

drop trigger if exists trg_vinculo_append_only on public.processamento_documento_vinculo;
create trigger trg_vinculo_append_only
    before update or delete on public.processamento_documento_vinculo
    for each row execute function public.fn_proteger_append_only();

drop trigger if exists trg_decisoes_append_only on public.processamento_decisoes;
create trigger trg_decisoes_append_only
    before update or delete on public.processamento_decisoes
    for each row execute function public.fn_proteger_append_only();

create or replace function public.fn_proteger_promocao_execucoes()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
begin
    if old.status <> 'em_andamento'
       or new.status not in ('concluida', 'erro')
       or new.id is distinct from old.id
       or new.condominio_id is distinct from old.condominio_id
       or new.processamento_id is distinct from old.processamento_id
       or new.fingerprint is distinct from old.fingerprint then
        raise exception 'histórico de promoção é append-only'
            using errcode = '42501';
    end if;
    return new;
end;
$fn$;

drop trigger if exists trg_promocao_execucoes_append_only on public.promocao_execucoes;
create trigger trg_promocao_execucoes_append_only
    before update or delete on public.promocao_execucoes
    for each row execute function public.fn_proteger_promocao_execucoes();

-- ----------------------------------------------------------------------------
-- Resolução determinística documento <-> processamento
-- ----------------------------------------------------------------------------
create or replace view public.v_processamento_documento_resolvido
with (security_barrier = true) as
select
    p.id as processamento_id,
    p.condominio_id,
    p.fonte_id,
    p.competencia_id,
    p.documento_id as documento_direto_id,
    case
        when p.documento_id is not null then p.documento_id
        when v.n_empate > 1 then null
        else v.documento_id
    end as documento_id,
    case when p.documento_id is not null then 'direto' else v.criterio end as criterio,
    v.confianca,
    (p.documento_id is null and v.n_empate > 1) as ambiguo
from public.processamento_documentos p
left join lateral (
    select
        (array_agg(x.documento_id order by x.confianca desc, x.criado_em, x.id))[1] as documento_id,
        (array_agg(x.criterio order by x.confianca desc, x.criado_em, x.id))[1] as criterio,
        max(x.confianca) as confianca,
        count(*) filter (
            where x.confianca = (
                select max(y.confianca) from public.processamento_documento_vinculo y
                 where y.processamento_id = p.id
            )
        ) as n_empate
      from public.processamento_documento_vinculo x
     where x.processamento_id = p.id
) v on true
where public.fn_acessa_condominio(p.condominio_id);

grant create on schema public to app_owner;
alter view public.v_processamento_documento_resolvido owner to app_owner;
revoke create on schema public from app_owner;
revoke all on public.v_processamento_documento_resolvido from public;
revoke all on public.v_processamento_documento_resolvido from anon;
revoke all on public.v_processamento_documento_resolvido from authenticated;
grant select on public.v_processamento_documento_resolvido to authenticated;

comment on view public.v_processamento_documento_resolvido is
    'Prefere documento_id direto; na ausência, resolve vínculo histórico '
    'por maior confiança e ordem determinística. Empate marca ambiguo=true.';

-- ----------------------------------------------------------------------------
-- Propriedade das funções e privilégios mínimos
-- ----------------------------------------------------------------------------
grant create on schema public to app_owner;
alter function public.fn_proteger_append_only() owner to app_owner;
alter function public.fn_proteger_promocao_execucoes() owner to app_owner;
alter table public.processamento_documento_vinculo owner to app_owner;
alter table public.processamento_decisoes owner to app_owner;
alter table public.promocao_execucoes owner to app_owner;
revoke create on schema public from app_owner;

revoke all on function public.fn_proteger_append_only() from public;
revoke all on function public.fn_proteger_append_only() from anon;
revoke all on function public.fn_proteger_append_only() from authenticated;
revoke all on function public.fn_proteger_promocao_execucoes() from public;
revoke all on function public.fn_proteger_promocao_execucoes() from anon;
revoke all on function public.fn_proteger_promocao_execucoes() from authenticated;
