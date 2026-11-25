-- ============================================================================
-- MIGRATION — E5.13 P2.5b: HISTÓRICO DE EXTRAÇÕES DOCUMENTAIS
-- ============================================================================
-- FINALIDADE (D7/D9 — P2.5a):
--   guardar cada execução de extração/OCR, com texto bruto, metadados
--   extraídos, método, versão, página e resultado. APPEND-ONLY: uma nova
--   execução insere uma linha nova; nunca apaga nem sobrescreve a anterior.
--
-- SEPARAÇÃO:
--   texto_extraido e metadados_extraidos são A (extraído automaticamente).
--   Metadados conferidos por pessoa NÃO moram aqui — ficam em documentos
--   e em auditoria_log, conforme P2.5/P2.5a.
--
-- ISOLAMENTO:
--   FKs COMPOSTAS (documento_id, condominio_id) e (anexo_id, condominio_id)
--   impedem associar extração a documento/página de outro condomínio.
--
-- IDEMPOTENTE: DO $$ para constraints, create table/index/policy if not
--   exists/drop antes de create.
-- ============================================================================

-- Pré-condição para a FK composta com anexos: (id, condominio_id) único.
do $$
begin
    if not exists (
        select 1 from pg_constraint
        where conname = 'anexos_id_condominio_unico'
          and conrelid = 'public.anexos'::regclass
    ) then
        alter table public.anexos
            add constraint anexos_id_condominio_unico unique (id, condominio_id);
    end if;
end;
$$;

-- ----------------------------------------------------------------------------
-- TABELA
-- ----------------------------------------------------------------------------
create table if not exists public.documento_extracao (
    id                  uuid primary key default gen_random_uuid(),
    condominio_id       uuid not null
        references public.condominios(id) on delete restrict,
    documento_id        uuid not null,
    anexo_id            uuid,
    pagina              integer,
    tipo_processamento  text not null
        check (tipo_processamento in ('texto', 'ocr')),
    metodo              text not null
        check (length(btrim(metodo)) > 0),
    versao_extrator     text not null
        check (length(btrim(versao_extrator)) > 0),
    executado_em        timestamptz not null default now(),
    resultado           text not null
        check (resultado in ('SUCESSO', 'FALHA')),
    estado              text not null
        check (estado in ('CONCLUIDA', 'PARCIAL', 'FALHA', 'ILEGIVEL')),
    mensagem_erro       text,
    texto_extraido      text,
    metadados_extraidos jsonb not null default '{}'::jsonb,
    chave_execucao      uuid not null,
    registrado_por      uuid references public.perfis(id) on delete set null,

    constraint documento_extracao_id_condominio_unico
        unique (id, condominio_id),
    constraint documento_extracao_execucao_unico
        unique (condominio_id, chave_execucao),
    constraint documento_extracao_pagina_valida
        check (pagina is null or pagina > 0),
    constraint documento_extracao_resultado_estado check (
        (resultado = 'SUCESSO' and estado in ('CONCLUIDA', 'PARCIAL'))
        or
        (resultado = 'FALHA' and estado in ('FALHA', 'ILEGIVEL')
         and mensagem_erro is not null)
    ),

    -- FKs COMPOSTAS anti-cross-tenant e sem cascata (preservação de evidência).
    constraint documento_extracao_documento_fk
        foreign key (documento_id, condominio_id)
        references public.documentos (id, condominio_id) on delete restrict,
    constraint documento_extracao_anexo_fk
        foreign key (anexo_id, condominio_id)
        references public.anexos (id, condominio_id) on delete restrict
);

comment on table public.documento_extracao is
    'Historico append-only de extracoes/OCR. Nao contem decisao humana; metadados extraidos nao sao confirmados.';

comment on column public.documento_extracao.texto_extraido is
    'Texto bruto extraido (categoria A). Preservado para auditoria e reprocessamento; nao e metadado conferido.';

create index if not exists ix_documento_extracao_documento
    on public.documento_extracao (condominio_id, documento_id, executado_em desc);

create index if not exists ix_documento_extracao_anexo
    on public.documento_extracao (condominio_id, anexo_id)
    where anexo_id is not null;

-- ----------------------------------------------------------------------------
-- ÍNDICE DE IDENTIFICAÇÃO DE PÁGINA EM anexos (D9)
-- ----------------------------------------------------------------------------
-- pagina é NOT NULL desde a Fase 0; não existem anexos históricos sem página.
-- documento_id é anulável: o UNIQUE trata NULLs como distintos, preservando
-- anexos antigos sem documento associado.
create unique index if not exists uq_anexos_pagina_documento
    on public.anexos (condominio_id, fonte_id, documento_id, pagina);

-- ----------------------------------------------------------------------------
-- RLS — ENABLE + FORCE + REVOKE TRIPLO
-- ----------------------------------------------------------------------------
alter table public.documento_extracao enable row level security;
alter table public.documento_extracao force  row level security;

revoke all on table public.documento_extracao from public, anon, authenticated;

drop policy if exists documento_extracao_leitura on public.documento_extracao;
create policy documento_extracao_leitura on public.documento_extracao
    for select to authenticated
    using (
        public.fn_e_membro(condominio_id, 'auditor')
        or public.fn_e_membro(condominio_id, 'sindico')
        or public.fn_e_membro(condominio_id, 'conselho_fiscal')
    );

-- Nenhuma policy de escrita: gravacao futura por RPC SECURITY DEFINER.
-- Sem UPDATE e sem DELETE para app_owner: a tabela e append-only.
grant select, insert on public.documento_extracao to app_owner;
