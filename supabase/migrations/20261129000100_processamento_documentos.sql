-- ============================================================================
-- MIGRATION — E6.6.2: RASTREAMENTO DO PROCESSAMENTO DE DOCUMENTOS
-- ============================================================================
-- FINALIDADE:
--   registrar o processamento automatico de arquivos recebidos pelo app,
--   com idempotencia por fonte + versao do parser + tipo de processamento.
--
--   Esta migration NAO cria lancamentos, NAO compila e NAO reconcilia.
--   Apenas estrutura de observabilidade e resultados de extracao.
--
-- SEGURANCA:
--   RLS + FORCE RLS, revoke triplo, filtro de tenant explicito na view.
--   service_role e o unico papel com escrita (uso restrito a Edge Function).
-- IDEMPOTENTE: create table if not exists / create or replace / drops.
-- ============================================================================

create table if not exists public.processamento_documentos (
    id                      uuid primary key default gen_random_uuid(),
    condominio_id           uuid not null references public.condominios(id),
    fonte_id                uuid not null references public.fontes_importacao(id),
    competencia_id          uuid references public.competencias(id),
    tipo_documento          text not null,
    hash_sha256             text not null,
    parser_versao           text not null,
    tipo_processamento      text not null default 'extracao',
    status                  text not null default 'recebido'
        check (status in (
            'recebido', 'aguardando_processamento', 'processando',
            'processado', 'processado_com_pendencias', 'falha',
            'aguardando_reprocessamento'
        )),
    tentativa               integer not null default 1,
    iniciado_em             timestamptz,
    concluido_em            timestamptz,
    registros_extraidos     integer not null default 0,
    registros_reconhecidos  integer not null default 0,
    registros_inferidos     integer not null default 0,
    registros_ambiguis      integer not null default 0,
    registros_desconhecidos integer not null default 0,
    pendencias_criadas      integer not null default 0,
    erro                    text,
    resultado               jsonb not null default '{}'::jsonb,
    resultado_anterior      jsonb,
    criado_em               timestamptz not null default now(),
    atualizado_em           timestamptz not null default now(),
    unique (fonte_id, parser_versao, tipo_processamento)
);

create table if not exists public.processamento_itens (
    id                  uuid primary key default gen_random_uuid(),
    processamento_id    uuid not null references public.processamento_documentos(id) on delete cascade,
    condominio_id       uuid not null references public.condominios(id),
    ordem               integer not null,
    linha_origem        integer,
    classificacao       text not null
        check (classificacao in ('reconhecido','inferido','ambiguo','desconhecido')),
    codigo_conta        text,
    descricao_origem    text,
    fundo_sugerido_id   uuid,
    rubrica_sugerida_id uuid,
    confianca           numeric(4,3),
    chave_natural       text,
    dados               jsonb not null default '{}'::jsonb,
    criado_em           timestamptz not null default now(),
    unique (processamento_id, ordem, chave_natural)
);

alter table public.processamento_documentos enable row level security;
alter table public.processamento_documentos force row level security;
alter table public.processamento_itens enable row level security;
alter table public.processamento_itens force row level security;

drop policy if exists processamento_documentos_leitura on public.processamento_documentos;
create policy processamento_documentos_leitura on public.processamento_documentos
    for select using (public.fn_acessa_condominio(condominio_id));

drop policy if exists processamento_itens_leitura on public.processamento_itens;
create policy processamento_itens_leitura on public.processamento_itens
    for select using (public.fn_acessa_condominio(condominio_id));

revoke all on public.processamento_documentos from public;
revoke all on public.processamento_documentos from anon;
revoke all on public.processamento_documentos from authenticated;
revoke all on public.processamento_itens from public;
revoke all on public.processamento_itens from anon;
revoke all on public.processamento_itens from authenticated;

grant select on public.processamento_documentos to authenticated;
grant select on public.processamento_itens to authenticated;
grant all on public.processamento_documentos to service_role;
grant all on public.processamento_itens to service_role;

-- View de acompanhamento: sem dados sensiveis, tenant filtrado dentro da view.
create or replace view public.v_processamento_documentos
with (security_barrier = true) as
select p.id,
       p.condominio_id,
       p.fonte_id,
       p.competencia_id,
       p.tipo_documento,
       p.hash_sha256,
       p.parser_versao,
       p.tipo_processamento,
       p.status,
       p.tentativa,
       p.iniciado_em,
       p.concluido_em,
       p.registros_extraidos,
       p.registros_reconhecidos,
       p.registros_inferidos,
       p.registros_ambiguis,
       p.registros_desconhecidos,
       p.pendencias_criadas,
       p.erro,
       p.criado_em,
       p.atualizado_em
  from public.processamento_documentos p
 where public.fn_acessa_condominio(p.condominio_id);

revoke all on public.v_processamento_documentos from public;
revoke all on public.v_processamento_documentos from anon;
revoke all on public.v_processamento_documentos from authenticated;
grant select on public.v_processamento_documentos to authenticated;

comment on table public.processamento_documentos is
    'Rastreamento do processamento automatico de documentos (E6.6.2). Nao e lancamento financeiro.';
