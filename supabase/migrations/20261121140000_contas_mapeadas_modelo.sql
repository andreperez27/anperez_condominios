-- ============================================================================
-- MIGRATION — ETAPA B.2A: MODELO SQL DE CONTAS MAPEADAS
-- ============================================================================
-- FINALIDADE (uma migration, uma finalidade):
--   criar a estrutura de dados do catálogo de contas mapeadas por condomínio.
--   Esta migration NAO cria RPCs (B.2B), NAO altera o frontend (B.2C/D) e
--   NAO altera fn_importar_extrato_web (B.2D+).
--
-- OBJETOS CRIADOS/ALTERADOS
--   * enums: tipo_conta_origem, status_identificacao_conta
--   * funcao IMMUTABLE de normalizacao (somente comparacao)
--   * contas_origem: colunas de apresentacao/metadados + trigger de guarda
--   * tabela public.contas_origem_identificacao
--   * RLS FORCE e revoke triplo na tabela nova
--
-- AUDITORIA: a trilha tecnica (fn_auditoria_tecnica) sera estendida e ligada
-- a tabela nova na subetapa B.2B, junto com as RPCs. Nenhuma estrutura
-- redundante de auditoria e criada aqui.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Enums (idempotentes)
-- ----------------------------------------------------------------------------
do $$
begin
    if not exists (select 1 from pg_type where typname = 'tipo_conta_origem') then
        create type public.tipo_conta_origem as enum (
            'conta_corrente',
            'aplicacao_financeira',
            'caixa_local',
            'nao_identificado'
        );
    end if;
end;
$$;

do $$
begin
    if not exists (select 1 from pg_type where typname = 'status_identificacao_conta') then
        create type public.status_identificacao_conta as enum (
            'pendente',
            'ativa',
            'inativa'
        );
    end if;
end;
$$;

comment on type public.tipo_conta_origem is
    'Vocabulario controlado de tipo de conta: conta_corrente (administradora), aplicacao_financeira, caixa_local e nao_identificado (padrao).';
comment on type public.status_identificacao_conta is
    'Estado de uma identificacao de extrato: pendente, ativa ou inativa. Registros nunca sao excluidos por desuso.';

-- ----------------------------------------------------------------------------
-- 2. Normalizacao deterministica (somente para comparacao)
--    unaccent NAO existe no local nem no remoto: translate e IMMUTABLE.
-- ----------------------------------------------------------------------------
create or replace function public.fn_normalizar_identificacao_importacao(p_texto text)
returns text
language sql
immutable
parallel safe
set search_path = public, pg_temp
as $fn$
    select btrim(
        regexp_replace(
            upper(translate(
                coalesce(p_texto, ''),
                'áàãâäéèêëíìîïóòõôöúùûüçÁÀÃÂÄÉÈÊËÍÌÎÏÓÒÕÔÖÚÙÛÜÇ',
                'aaaaaeeeeiiiiooooouuuucAAAAAEEEEIIIIOOOOOUUUUC'
            )),
            '[[:space:]]+',
            ' ',
            'g'
        )
    );
$fn$;

revoke all on function public.fn_normalizar_identificacao_importacao(text)
    from public, anon, authenticated;

comment on function public.fn_normalizar_identificacao_importacao(text) is
    'Normaliza texto para comparacao de identificacoes: sem acento, maiusculo, espacos repetidos colapsados e btrim. Nunca substitui o dado original.';

-- ----------------------------------------------------------------------------
-- 3. Evolucao de contas_origem
-- ----------------------------------------------------------------------------
alter table public.contas_origem
    add column if not exists nome_padronizado text;

-- Backfill: o nome padronizado inicial e' a propria descricao original.
update public.contas_origem
   set nome_padronizado = descricao_origem
 where nome_padronizado is null;

alter table public.contas_origem
    alter column nome_padronizado set not null;

alter table public.contas_origem
    add column if not exists instituicao_financeira text;

alter table public.contas_origem
    add column if not exists tipo_conta public.tipo_conta_origem not null default 'nao_identificado';

alter table public.contas_origem
    add column if not exists ativo boolean not null default true;

alter table public.contas_origem
    add column if not exists atualizado_em timestamptz not null default now();

alter table public.contas_origem
    add column if not exists atualizado_por uuid references public.perfis(id);

create index if not exists ix_contas_origem_ativo
    on public.contas_origem (condominio_id) where ativo;
create index if not exists ix_contas_origem_nome
    on public.contas_origem (condominio_id, lower(nome_padronizado));

comment on column public.contas_origem.nome_padronizado is
    'Nome escolhido pelo condominio para apresentacao/relatorios. Nao substitui descricao_origem.';

-- 3.1 Fallback de nome padronizado para INSERT direto (as RPCs farao o mesmo).
create or replace function public.fn_preencher_nome_padronizado_conta_origem()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $fn$
begin
    if coalesce(new.nome_padronizado, '') = '' then
        new.nome_padronizado := new.descricao_origem;
    end if;
    return new;
end;
$fn$;

drop trigger if exists trg_preencher_nome_padronizado on public.contas_origem;
create trigger trg_preencher_nome_padronizado
    before insert on public.contas_origem
    for each row execute function public.fn_preencher_nome_padronizado_conta_origem();

revoke all on function public.fn_preencher_nome_padronizado_conta_origem()
    from public, anon, authenticated;

-- 3.2 Trigger de guarda: codigo e descricao originais sao imutaveis.
create or replace function public.fn_proteger_original_conta_origem()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $fn$
begin
    if tg_op = 'UPDATE'
       and (new.codigo is distinct from old.codigo
            or new.descricao_origem is distinct from old.descricao_origem) then
        raise exception 'código e descrição originais não podem ser alterados'
            using errcode = '22023';
    end if;
    return new;
end;
$fn$;

drop trigger if exists trg_proteger_original_conta_origem on public.contas_origem;
create trigger trg_proteger_original_conta_origem
    before update on public.contas_origem
    for each row execute function public.fn_proteger_original_conta_origem();

revoke all on function public.fn_proteger_original_conta_origem()
    from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 4. Tabela de identificacoes / apelidos
-- ----------------------------------------------------------------------------
create table if not exists public.contas_origem_identificacao (
    id                       uuid primary key default gen_random_uuid(),
    condominio_id            uuid not null references public.condominios(id) on delete cascade,
    conta_origem_id          uuid references public.contas_origem(id) on delete set null,
    identificacao_original   text not null,
    codigo_original          text not null,
    descricao_original       text not null,
    apelido                  text,
    chave_identificacao      text generated always as (
                                 public.fn_normalizar_identificacao_importacao(identificacao_original)
                             ) stored,
    status                   public.status_identificacao_conta not null default 'pendente',
    conta_sugerida_id        uuid references public.contas_origem(id),
    confianca                numeric(4,3),
    quantidade_ocorrencias   integer not null default 0,
    ultima_competencia       text,
    criado_em                timestamptz not null default now(),
    criado_por               uuid references public.perfis(id),
    atualizado_em            timestamptz not null default now(),
    atualizado_por           uuid references public.perfis(id),
    desativado_em            timestamptz,
    desativado_por           uuid references public.perfis(id),
    constraint uq_identificacao_chave
        unique (condominio_id, chave_identificacao),
    constraint ck_identificacao_ativa
        check (status <> 'ativa' or conta_origem_id is not null),
    constraint ck_identificacao_pendente
        check (status <> 'pendente' or conta_origem_id is null)
);

comment on table public.contas_origem_identificacao is
    'Identificacoes originais e apelidos reconhecidos por condominio. Registros desativados sao preservados para historico; uma chave nao pode pertencer a duas contas ativas.';

create index if not exists ix_identificacao_conta
    on public.contas_origem_identificacao (condominio_id, conta_origem_id)
    where status = 'ativa';
create index if not exists ix_identificacao_pendente
    on public.contas_origem_identificacao (condominio_id, status)
    where status = 'pendente';
create index if not exists ix_identificacao_apelido
    on public.contas_origem_identificacao (condominio_id, lower(coalesce(apelido, '')))
    where status = 'ativa';

-- ----------------------------------------------------------------------------
-- 5. RLS / grants minimos da tabela nova
-- ----------------------------------------------------------------------------
alter table public.contas_origem_identificacao enable row level security;
alter table public.contas_origem_identificacao force  row level security;

revoke all on table public.contas_origem_identificacao
    from public, anon, authenticated;

drop policy if exists contas_origem_identificacao_leitura
    on public.contas_origem_identificacao;
create policy contas_origem_identificacao_leitura
    on public.contas_origem_identificacao
    for select to authenticated
    using (public.fn_acessa_condominio(condominio_id));

-- Nenhuma policy de escrita direta: gravacao somente por RPCs SECURITY DEFINER (B.2B).
