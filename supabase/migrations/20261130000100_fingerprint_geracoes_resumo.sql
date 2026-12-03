-- ============================================================================
-- MIGRATION - E6.7.1-B: FINGERPRINT, GERACOES E RESUMO DO EXTRATO
-- ============================================================================
-- FINALIDADE:
--   substituir a invalidação por contagem de aprovacoes por assinatura
--   canonizada de TODOS os insumos da competencia; registrar o historico
--   append-only das execuções; marcar com geracao_id as linhas produzidas
--   pela compilacao para poder remover apenas as obsoletas; persistir o
--   resumo declarado pelo extrato; classificar o impacto das pendencias.
--
-- SEGURANCA:
--   RLS + FORCE RLS nas tabelas novas, revoke triplo, owner app_owner,
--   nenhum grant a anon/authenticated em tabela (leitura via RPC).
--   Historico de execuções protegido por trigger anti-update/delete.
--
-- IDEMPOTENTE: create table if not exists, blocos DO, create or replace,
-- grants/revokes repetiveis.
-- ============================================================================

-- Privilegios minimos de leitura para o owner das funcoes SECURITY DEFINER.
grant select on public.transferencias_internas to app_owner;
grant select on public.lancamento_rubrica to app_owner;
grant select on public.pendencias to app_owner;
grant execute on function extensions.digest(bytea, text) to app_owner;

-- A substituicao de geracao remover somente linhas da propria compilacao.
grant select, insert, update, delete on public.serie_historica_resumo to app_owner;
grant select, insert, update, delete on public.balancete_composicao to app_owner;
grant select, insert, update, delete on public.caixa_local_competencia to app_owner;
grant select, insert, update, delete on public.aplicacao_financeira_competencia to app_owner;

-- ----------------------------------------------------------------------------
-- Resumo DECLARADO pelo extrato (antes descartado apos validacao)
-- ----------------------------------------------------------------------------
create table if not exists public.extrato_resumo_competencia (
    id                        uuid primary key default gen_random_uuid(),
    condominio_id             uuid not null references public.condominios(id),
    competencia_id            uuid not null references public.competencias(id),
    fonte_id                  uuid not null references public.fontes_importacao(id),
    importacao_id             uuid,
    saldo_inicial_declarado   numeric(14,2) not null,
    saldo_final_declarado     numeric(14,2) not null,
    creditos_declarados       numeric(14,2) not null,
    debitos_declarados        numeric(14,2) not null,
    creditos_calculados       numeric(14,2),
    debitos_calculados        numeric(14,2),
    saldo_calculado           numeric(14,2),
    processado_em             timestamptz not null default now(),
    criado_por                uuid,
    constraint extrato_resumo_unica unique (competencia_id, fonte_id)
);

alter table public.extrato_resumo_competencia enable row level security;
alter table public.extrato_resumo_competencia force  row level security;
revoke all on public.extrato_resumo_competencia from public;
revoke all on public.extrato_resumo_competencia from anon;
revoke all on public.extrato_resumo_competencia from authenticated;

comment on table public.extrato_resumo_competencia is
    'Valores DECLARADOS no extrato mensal, preservados-separated dos valores '
    'CALCULADOS a partir dos lancamentos. Nao substituem um ao outro.';

-- ----------------------------------------------------------------------------
-- Impacto das pendencias (precisa existir antes da funcao de assinatura)
-- ----------------------------------------------------------------------------
do $$
begin
    if not exists (
        select 1 from information_schema.columns
         where table_schema='public' and table_name='pendencias'
           and column_name='impacto'
    ) then
        alter table public.pendencias add column impacto text
            check (impacto in ('impede', 'limita'));
    end if;
end
$$;

comment on column public.pendencias.impacto is
    'impede = bloqueia a conclusao do indicador; limita = permite resultado com ressalva.';

-- ----------------------------------------------------------------------------
-- Assinatura canonizada dos insumos da competencia
-- ----------------------------------------------------------------------------
create or replace function public.fn_fingerprint_competencia(
    p_competencia_id uuid
)
returns text
language sql
stable
security definer
set search_path = public, extensions, pg_temp
as $fn$
    with c as (
        select condominio_id, ano, mes
          from public.competencias
         where id = p_competencia_id
    )
    select encode(
               extensions.digest(
                   convert_to(
                       jsonb_build_object(
                           'competencia',
                               jsonb_build_object('ano', c.ano, 'mes', c.mes),

                           'lancamentos',
                               coalesce((
                                   select jsonb_agg(jsonb_build_object(
                                              'id', l.id,
                                              'fundo_id', l.fundo_id,
                                              'codigo_conta', l.codigo_conta,
                                              'valor', l.valor,
                                              'tipo_movimento', l.tipo_movimento,
                                              'status', l.status,
                                              'status_classificacao', l.status_classificacao,
                                              'origem_classificacao', l.origem_classificacao,
                                              'chave_natural', l.chave_natural,
                                              'grupo_transferencia_id', l.grupo_transferencia_id,
                                              'estornado_por', l.estornado_por_lancamento_id
                                          ) order by l.id)
                                     from public.lancamentos l
                                    where l.condominio_id = c.condominio_id
                                      and l.competencia_id = p_competencia_id
                               ), '[]'::jsonb),

                           'classificacoes',
                               coalesce((
                                   select jsonb_agg(jsonb_build_object(
                                              'lancamento_id', lr.lancamento_id,
                                              'rubrica_id', lr.rubrica_id,
                                              'fundo_id', lr.fundo_id,
                                              'status', lr.status,
                                              'origem', lr.origem,
                                              'confianca', lr.confianca
                                          ) order by lr.lancamento_id)
                                     from public.lancamento_rubrica lr
                                     join public.lancamentos l on l.id = lr.lancamento_id
                                    where l.condominio_id = c.condominio_id
                                      and l.competencia_id = p_competencia_id
                               ), '[]'::jsonb),

                           'staging',
                               coalesce((
                                   select jsonb_agg(jsonb_build_object(
                                              'id', s.id,
                                              'status', s.status,
                                              'fundo_sugerido_id', s.fundo_sugerido_id,
                                              'rubrica_sugerida_id', s.rubrica_sugerida_id,
                                              'classificacao_origem', s.classificacao_origem,
                                              'chave_natural', s.chave_natural,
                                              'valor', s.valor,
                                              'tipo_movimento', s.tipo_movimento,
                                              'competencia_ano', s.competencia_ano,
                                              'competencia_mes', s.competencia_mes,
                                              'dados_origem_hash',
                                                  encode(extensions.digest(
                                                      convert_to(
                                                          coalesce(s.dados_origem, '{}'::jsonb)::text,
                                                          'UTF8'), 'sha256'), 'hex')
                                          ) order by s.id)
                                     from public.staging_lancamentos s
                                     join public.fontes_importacao f on f.id = s.fonte_id
                                    where f.condominio_id = c.condominio_id
                                      and f.competencia_id = p_competencia_id
                               ), '[]'::jsonb),

                           'transferencias',
                               coalesce((
                                   select jsonb_agg(jsonb_build_object(
                                              'id', t.id,
                                              'status', t.status,
                                              'valor', t.valor,
                                              'fundo_origem_id', t.fundo_origem_id,
                                              'fundo_destino_id', t.fundo_destino_id
                                          ) order by t.id)
                                     from public.transferencias_internas t
                                    where t.condominio_id = c.condominio_id
                                      and t.competencia_id = p_competencia_id
                               ), '[]'::jsonb),

                           'pendencias',
                               coalesce((
                                   select jsonb_agg(jsonb_build_object(
                                              'id', p.id,
                                              'tipo', p.tipo,
                                              'status', p.status,
                                              'impacto', p.impacto
                                          ) order by p.id)
                                     from public.pendencias p
                                    where p.condominio_id = c.condominio_id
                                      and p.competencia_id = p_competencia_id
                               ), '[]'::jsonb),

                           'fontes',
                               coalesce((
                                   select jsonb_agg(jsonb_build_object(
                                              'id', f.id,
                                              'status', f.status,
                                              'tipo_envio', f.tipo_envio,
                                              'versao', f.versao
                                          ) order by f.id)
                                     from public.fontes_importacao f
                                    where f.condominio_id = c.condominio_id
                                      and f.competencia_id = p_competencia_id
                               ), '[]'::jsonb),

                           'processamento_documentos',
                               coalesce((
                                   select jsonb_agg(jsonb_build_object(
                                              'id', d.id,
                                              'status', d.status,
                                              'tipo_documento', d.tipo_documento,
                                              'resultado_hash',
                                                  encode(extensions.digest(
                                                      convert_to(d.resultado::text, 'UTF8'),
                                                      'sha256'), 'hex')
                                          ) order by d.id)
                                     from public.processamento_documentos d
                                    where d.condominio_id = c.condominio_id
                                      and d.competencia_id = p_competencia_id
                               ), '[]'::jsonb),

                           'processamento_itens',
                               coalesce((
                                   select jsonb_agg(jsonb_build_object(
                                              'id', it.id,
                                              'classificacao', it.classificacao,
                                              'dados_hash',
                                                  encode(extensions.digest(
                                                      convert_to(it.dados::text, 'UTF8'),
                                                      'sha256'), 'hex')
                                          ) order by it.id)
                                     from public.processamento_itens it
                                     join public.processamento_documentos d
                                       on d.id = it.processamento_id
                                    where d.condominio_id = c.condominio_id
                                      and d.competencia_id = p_competencia_id
                               ), '[]'::jsonb),

                           'resumo_extrato',
                               coalesce((
                                   select jsonb_agg(jsonb_build_object(
                                              'id', r.id,
                                              'fonte_id', r.fonte_id,
                                              'saldo_inicial', r.saldo_inicial_declarado,
                                              'saldo_final', r.saldo_final_declarado,
                                              'creditos', r.creditos_declarados,
                                              'debitos', r.debitos_declarados
                                          ) order by r.id)
                                     from public.extrato_resumo_competencia r
                                    where r.condominio_id = c.condominio_id
                                      and r.competencia_id = p_competencia_id
                               ), '[]'::jsonb)
                       )::text,
                       'UTF8'
                   ),
                   'sha256'
               ),
               'hex'
           )
      from c
$fn$;

-- ----------------------------------------------------------------------------
-- Historico append-only das execuções
-- ----------------------------------------------------------------------------
create table if not exists public.compilacao_execucoes (
    id              uuid primary key default gen_random_uuid(),
    condominio_id   uuid not null references public.condominios(id),
    competencia_id  uuid not null references public.competencias(id),
    versao          integer not null,
    geracao_id      uuid not null,
    fingerprint     text not null,
    status          text not null default 'em_andamento'
                        check (status in ('em_andamento', 'concluida', 'erro')),
    usuario_id      uuid,
    iniciado_em     timestamptz not null default now(),
    concluido_em    timestamptz,
    contagens       jsonb not null default '{}'::jsonb,
    pendencias      jsonb not null default '[]'::jsonb,
    erro            text,
    criado_em       timestamptz not null default now()
);

create index if not exists idx_compilacao_execucoes_competencia
    on public.compilacao_execucoes (condominio_id, competencia_id, versao desc);
create index if not exists idx_compilacao_execucoes_geracao
    on public.compilacao_execucoes (geracao_id);

alter table public.compilacao_execucoes enable row level security;
alter table public.compilacao_execucoes force  row level security;
revoke all on public.compilacao_execucoes from public;
revoke all on public.compilacao_execucoes from anon;
revoke all on public.compilacao_execucoes from authenticated;

create or replace function public.fn_proteger_compilacao_execucoes()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
begin
    -- DELETE e' sempre proibido. UPDATE so e' permitido para fechar a
    -- propria execucao (em_andamento -> concluida/erro), sem alterar as
    -- colunas de identificacao, fingerprint ou geracao.
    if tg_op = 'DELETE' then
        raise exception 'historico de compilacao e append-only'
            using errcode = '42501';
    end if;
    if old.status <> 'em_andamento'
       or new.status not in ('concluida', 'erro')
       or new.id is distinct from old.id
       or new.condominio_id is distinct from old.condominio_id
       or new.competencia_id is distinct from old.competencia_id
       or new.versao is distinct from old.versao
       or new.geracao_id is distinct from old.geracao_id
       or new.fingerprint is distinct from old.fingerprint
       or new.usuario_id is distinct from old.usuario_id then
        raise exception 'historico de compilacao e append-only'
            using errcode = '42501';
    end if;
    return new;
end;
$fn$;

drop trigger if exists trg_compilacao_execucoes_append_only
    on public.compilacao_execucoes;
create trigger trg_compilacao_execucoes_append_only
    before update or delete on public.compilacao_execucoes
    for each row execute function public.fn_proteger_compilacao_execucoes();

-- ----------------------------------------------------------------------------
-- Colunas de geracao nas tabelas compiladas (legadas permanecem com NULL)
-- ----------------------------------------------------------------------------
do $$
declare
    t text;
begin
    foreach t in array array[
        'serie_historica_resumo', 'balancete_composicao',
        'caixa_local_competencia', 'aplicacao_financeira_competencia'
    ] loop
        if not exists (
            select 1 from information_schema.columns
             where table_schema = 'public' and table_name = t
               and column_name = 'geracao_id'
        ) then
            execute format(
                'alter table public.%I add column geracao_id uuid', t
            );
        end if;
    end loop;
end
$$;

create index if not exists idx_serie_historica_geracao
    on public.serie_historica_resumo (condominio_id, ano, mes, geracao_id);
create index if not exists idx_balancete_composicao_geracao
    on public.balancete_composicao (condominio_id, competencia_id, geracao_id);
create index if not exists idx_caixa_local_geracao
    on public.caixa_local_competencia (condominio_id, competencia_id, geracao_id);
create index if not exists idx_aplicacao_competencia_geracao
    on public.aplicacao_financeira_competencia (condominio_id, competencia_id, geracao_id);

-- ----------------------------------------------------------------------------
-- Estado atual da compilacao: fingerprint, geracao e estado analitico
-- ----------------------------------------------------------------------------
do $$
begin
    if not exists (
        select 1 from information_schema.columns
         where table_schema='public' and table_name='compilacao_competencia'
           and column_name='fingerprint'
    ) then
        alter table public.compilacao_competencia add column fingerprint text;
    end if;
    if not exists (
        select 1 from information_schema.columns
         where table_schema='public' and table_name='compilacao_competencia'
           and column_name='geracao_id'
    ) then
        alter table public.compilacao_competencia add column geracao_id uuid;
    end if;
    if not exists (
        select 1 from information_schema.columns
         where table_schema='public' and table_name='compilacao_competencia'
           and column_name='status_analise'
    ) then
        alter table public.compilacao_competencia add column status_analise text
            default 'calculado'
            check (status_analise in ('calculado','complementado','conciliado',
                                      'pendente_documentacao','divergencia'));
    end if;
    if not exists (
        select 1 from information_schema.columns
         where table_schema='public' and table_name='compilacao_competencia'
           and column_name='ultima_execucao_id'
    ) then
        alter table public.compilacao_competencia add column ultima_execucao_id uuid;
    end if;
end
$$;

-- ----------------------------------------------------------------------------
-- Propriedade e permissoes
-- ----------------------------------------------------------------------------
grant create on schema public to app_owner;
alter function public.fn_fingerprint_competencia(uuid) owner to app_owner;
alter function public.fn_proteger_compilacao_execucoes() owner to app_owner;
alter table public.compilacao_execucoes owner to app_owner;
alter table public.extrato_resumo_competencia owner to app_owner;
revoke create on schema public from app_owner;

revoke all on function public.fn_fingerprint_competencia(uuid) from public;
revoke all on function public.fn_fingerprint_competencia(uuid) from anon;
revoke all on function public.fn_fingerprint_competencia(uuid) from authenticated;
revoke all on function public.fn_proteger_compilacao_execucoes() from public;
revoke all on function public.fn_proteger_compilacao_execucoes() from anon;
revoke all on function public.fn_proteger_compilacao_execucoes() from authenticated;
