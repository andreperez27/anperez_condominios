-- ============================================================================
-- MIGRATION 20261115003600 — ETAPA C: COBERTURA DOS DOCUMENTOS POR COMPETÊNCIA
-- ============================================================================
-- FINALIDADE (uma migration, uma finalidade):
--   dar ao painel de "Pendências e cobertura" a LISTA de documentos que cada
--   competência deveria ter, lida do que REALMENTE existe em
--   `fontes_importacao` — sem inventar status.
--
-- O CATÁLOGO (por condomínio)
-- ----------------------------
-- Os tipos de documento esperados são LINHAS DE UM CATÁLOGO
-- (`config_documentos_esperados`), não valores fixos no código: um novo tipo
-- (ou uma nova nuance) é uma linha nova, **sem migration**.
--
-- Cada linha do catálogo diz:
--   • `tipo`             — o identificador do tipo ('extrato', 'balancete',
--                           'despesas_locais', 'extrato_aplicacao');
--   • `nome`             — o rótulo visível;
--   • `fonte`            — a fonte do arquivo em `fontes_importacao`;
--   • `layouts_aceitos`  — os formatos de arquivo aceitos para este tipo (o
--                           extrato tem 3 layouts históricos; o extrato da
--                           aplicação tem o seu);
--   • `pendencia_auditor`— a falta deste documento e' PENDÊNCIA DE AUDITORIA
--                           (o caso do extrato da conta de investimento do
--                           Fundo de Reserva: ele nao aparece no extrato nem
--                           no balancete da administradora, so o sindico tem).
--
-- A VIEW
-- -------
-- A view cruza as competências existentes com o catálogo do condomínio e
-- faz LEFT JOIN com `fontes_importacao`. O documento que **não chegou**
-- aparece como "não recebido" — o status vem do arquivo que existe, nunca
-- de um palpite. Os três estados:
--
--   • `nao_recebido`            — nenhum arquivo para este documento;
--   • `recebido_nao_importado`  — o arquivo chegou, mas ainda nao foi
--                                 importado (detectado);
--   • `recebido`                — o arquivo chegou e foi importado.
--
-- ⚠️ O LEITOR VÊ SÓ O STATUS: a data de recebimento e a origem do arquivo
-- (aba/páginas) ficam restritas ao papel nominal (auditor, síndico e
-- conselho fiscal). O caminho do arquivo nunca e' exposto.
--
-- ACESSO
-- ------
-- • Tabela: RLS ligada e forcada, revoke triplo, SEM grant de leitura para o
--   `authenticated`; `grant select` ao `app_owner` (a view precisa
--   atravessar o RLS da tabela);
-- • View: `security_barrier = true`, filtro de tenant explicito, owner
--   `app_owner`, revoke triplo + grant ao `authenticated` + entrada na
--   lista de grants permitidos.
--
-- Idempotencia: `create table if not exists` + `drop policy if exists` +
-- `create policy` + `create or replace view` + revoke/grant + `on conflict
-- do nothing` na lista de grants.
-- ============================================================================

-- ============================================================================
-- TABELA — O CATÁLOGO
-- ============================================================================
create table if not exists public.config_documentos_esperados (
    id                uuid primary key default gen_random_uuid(),
    condominio_id     uuid not null references public.condominios(id) on delete cascade,
    -- O identificador do tipo (extenso, livre: um tipo novo e' uma linha nova).
    tipo              text not null,
    -- O rotulo visivel.
    nome              text not null,
    -- A fonte do arquivo em `fontes_importacao`.
    fonte             public.fonte_contabil not null,
    -- Os formatos (layouts) de arquivo aceitos para este tipo.
    layouts_aceitos   text[] not null,
    -- A ordem de apresentacao no checklist.
    ordem             smallint not null default 100,
    -- A falta deste documento e' pendencia de auditoria.
    pendencia_auditor boolean not null default false,
    ativo             boolean not null default true,
    criado_em         timestamptz not null default now(),

    constraint config_documentos_esperados_unica unique (condominio_id, tipo)
);

comment on table public.config_documentos_esperados is
    'Catalogo dos documentos que cada condominio espera por competencia. E'' CONFIGURACAO (linhas), nao codigo: um tipo novo nao exige migration.';

comment on column public.config_documentos_esperados.layouts_aceitos is
    'Formatos de arquivo aceitos para este tipo (o campo `layout` de fontes_importacao). O extrato tem 3 layouts historiques; o extrato da aplicacao tem o seu.';

comment on column public.config_documentos_esperados.pendencia_auditor is
    'true quando a falta deste documento e'' PENDENCIA DE AUDITORIA (o extrato da conta de investimento, por exemplo: nao aparece no extrato nem no balancete da administradora).';

-- ============================================================================
-- RLS
-- ============================================================================
alter table public.config_documentos_esperados enable row level security;
alter table public.config_documentos_esperados force  row level security;

-- ============================================================================
-- POLICIES
-- ============================================================================
drop policy if exists config_documentos_esperados_leitura
    on public.config_documentos_esperados;
create policy config_documentos_esperados_leitura
    on public.config_documentos_esperados
    for select
    to authenticated
    using (public.fn_acessa_condominio(condominio_id));

drop policy if exists config_documentos_esperados_escrita
    on public.config_documentos_esperados;
create policy config_documentos_esperados_escrita
    on public.config_documentos_esperados
    for all
    to authenticated
    using (public.fn_e_membro(condominio_id, 'auditor'))
    with check (public.fn_e_membro(condominio_id, 'auditor'));

-- ============================================================================
-- GRANTS — revoke triplo
-- ============================================================================
revoke all on public.config_documentos_esperados from public, anon, authenticated;

-- A VIEW que expoe o catalogo e' do `app_owner` (BYPASSRLS): ele precisa do
-- privilegio de leitura na tabela (mesmo padrao de `serie_historica_resumo`).
grant select on public.config_documentos_esperados to app_owner;

-- ============================================================================
-- v_documentos_competencia — o checklist mensal
-- ============================================================================
create or replace view public.v_documentos_competencia
with (security_barrier = true) as
select
    c.condominio_id,
    c.id                                       as competencia_id,
    c.ano,
    c.mes,
    c.data_inicio,
    c.data_fim,
    d.tipo                                     as tipo_documento,
    d.nome                                     as documento_nome,
    d.ordem,
    d.pendencia_auditor,
    -- O STATUS vem do arquivo que existe (ou da ausencia dele).
    case
        when f.id is null then 'nao_recebido'
        when f.status = 'importado' then 'recebido'
        else 'recebido_nao_importado'
    end                                       as status,
    -- Daqui para baixo: SO O PAPEL NOMINAL (o leitor ve so o status).
    case
        when public.fn_e_membro(c.condominio_id, 'auditor')
          or public.fn_e_membro(c.condominio_id, 'sindico')
          or public.fn_e_membro(c.condominio_id, 'conselho_fiscal')
        then f.detectado_em
    end                                       as data_recebimento,
    case
        when public.fn_e_membro(c.condominio_id, 'auditor')
          or public.fn_e_membro(c.condominio_id, 'sindico')
          or public.fn_e_membro(c.condominio_id, 'conselho_fiscal')
        then coalesce(
                 f.aba,
                 case when f.pagina_inicio is not null
                      then 'paginas ' || f.pagina_inicio
                           || case when f.pagina_fim is not null
                                     and f.pagina_fim <> f.pagina_inicio
                                   then '-' || f.pagina_fim end
                 end)
    end                                       as origem_arquivo
from public.competencias c
join public.config_documentos_esperados d
  on d.condominio_id = c.condominio_id
 and d.ativo
-- O LEFT JOIN LATERAL escolhe UM arquivo por (competencia, documento): o
-- importado (o que vale); se nenhum foi importado, o mais recente. Sem
-- isso, um reenvio do mesmo documento duplicaria a linha do checklist.
left join lateral (
    select f.id, f.status, f.detectado_em, f.aba, f.pagina_inicio, f.pagina_fim
      from public.fontes_importacao f
     where f.condominio_id = c.condominio_id
       and f.competencia_id = c.id
       and f.fonte = d.fonte
       and f.layout = any (d.layouts_aceitos)
       and f.status <> 'ignorado_duplicata'
     order by (f.status = 'importado') desc, f.detectado_em desc
     limit 1
) f on true
where c.condominio_id in (
          select condominio_id from public.fn_condominios_do_usuario());

comment on view public.v_documentos_competencia is
    'Checklist dos documentos por competencia: cruza o catalogo do condominio com os arquivos que existem em fontes_importacao. Documento ausente = ''nao_recebido'' (nunca um status inventado). O leitor ve so o status.';

grant create on schema public to app_owner;

alter view public.v_documentos_competencia owner to app_owner;

revoke create on schema public from app_owner;

revoke all on public.v_documentos_competencia from public, anon, authenticated;

grant select on public.v_documentos_competencia to authenticated;

insert into public.config_grants_permitidos (
    schema_nome, objeto_nome, papel, privilegios, justificativa
)
values ('public', 'v_documentos_competencia', 'authenticated', 'SELECT',
        'Checklist dos documentos por competencia (o que existe em fontes_importacao), para o painel de pendencias e cobertura.')
on conflict (schema_nome, objeto_nome, papel, privilegios) do nothing;
