-- ============================================================================
-- MIGRATION — E5.13 P2.5b: CATÁLOGO DE SUBTIPOS DOCUMENTAIS
-- ============================================================================
-- FINALIDADE (D6 — P2.5a):
--   separar o tipo documental principal (enum public.tipo_documento) de um
--   subtipo extensível, cadastrado por LINHA — sem migration para cada valor
--   novo, sem enum novo e sem classificação financeira.
--
-- ISOLAMENTO:
--   linha com condominio_id NULL = catálogo global; linha com condominio_id
--   preenchido = personalização daquele condomínio. Códigos são únicos por
--   escopo (índices parciais) e a leitura é restrita por RLS.
--
-- COMPATIBILIDADE:
--   documentos.subtipo_documental é NULO e não tem DEFAULT: documentos
--   antigos e ainda não conferidos permanecem válidos.
--
-- IDEMPOTENTE: create table if not exists, add column if not exists,
--   create or replace function, drop/create policy e trigger.
-- ============================================================================

create table if not exists public.config_subtipo_documental (
    id               uuid primary key default gen_random_uuid(),
    condominio_id    uuid references public.condominios(id) on delete cascade,
    codigo           text not null
        check (codigo ~ '^[A-Z][A-Z0-9_]{1,39}$'),
    nome             text not null
        check (length(btrim(nome)) > 0),
    descricao        text,
    tipo_principal   public.tipo_documento,
    ativo            boolean not null default true,
    criado_em        timestamptz not null default now(),
    constraint config_subtipo_documental_id_condominio_unico
        unique (id, condominio_id)
);

comment on table public.config_subtipo_documental is
    'Catálogo extensível de subtipos documentais. Nao e classificacao financeira: nao contem fundo, rubrica nem codigo contabil.';

comment on column public.config_subtipo_documental.condominio_id is
    'NULL = catalogo global; preenchido = personalizacao do condominio.';

-- Código global e código por condomínio não podem colidir dentro do escopo.
create unique index if not exists uq_subtipo_global_codigo
    on public.config_subtipo_documental (codigo)
    where condominio_id is null;

create unique index if not exists uq_subtipo_condominio_codigo
    on public.config_subtipo_documental (condominio_id, codigo)
    where condominio_id is not null;

-- ----------------------------------------------------------------------------
-- REFERÊNCIA EM documentos (opcional — compatível com registros históricos)
-- ----------------------------------------------------------------------------
alter table public.documentos
    add column if not exists subtipo_documental text;

comment on column public.documentos.subtipo_documental is
    'Codigo do subtipo catalogado. Opcional, nao confirmado por padrao e nunca substitui tipo_documento.';

-- ----------------------------------------------------------------------------
-- GUARDA DE INTEGRIDADE (substitui FK simples: o catalogo tem linhas globais
-- e por condominio; uma FK simples aceitaria codigo de outro condominio).
-- ----------------------------------------------------------------------------
create or replace function public.fn_validar_subtipo_documental()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $fn$
begin
    if new.subtipo_documental is null then
        return new;
    end if;

    if not exists (
        select 1
        from public.config_subtipo_documental s
        where s.codigo = new.subtipo_documental
          and s.ativo
          and (s.condominio_id is null or s.condominio_id = new.condominio_id)
    ) then
        raise exception 'subtipo documental invalido neste condominio'
            using errcode = '23503';
    end if;

    return new;
end;
$fn$;

drop trigger if exists trg_validar_subtipo_documental on public.documentos;
create trigger trg_validar_subtipo_documental
    before insert or update of subtipo_documental, condominio_id
    on public.documentos
    for each row execute function public.fn_validar_subtipo_documental();

-- ----------------------------------------------------------------------------
-- RLS — ENABLE + FORCE + REVOKE TRIPLO
-- ----------------------------------------------------------------------------
alter table public.config_subtipo_documental enable row level security;
alter table public.config_subtipo_documental force  row level security;

revoke all on table public.config_subtipo_documental from public, anon, authenticated;
revoke all on function public.fn_validar_subtipo_documental() from public, anon, authenticated;

drop policy if exists config_subtipo_documental_leitura
    on public.config_subtipo_documental;
create policy config_subtipo_documental_leitura
    on public.config_subtipo_documental
    for select to authenticated
    using (
        condominio_id is null
        or public.fn_acessa_condominio(condominio_id)
    );

-- Nenhuma policy de escrita: o catalogo e configuracao, nao dado de negocio.
grant select, insert, update on public.config_subtipo_documental to app_owner;
