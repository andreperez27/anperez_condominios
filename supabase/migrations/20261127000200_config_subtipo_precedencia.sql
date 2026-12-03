-- ============================================================================
-- MIGRATION — MC-03: PRECEDENCIA DETERMINISTICA DE SUBTIPO DOCUMENTAL
-- ============================================================================
-- DECISAO APROVADA:
--   1. configuracao especifica do condominio prevalece;
--   2. configuracao global (condominio_id is null) e o fallback;
--   3. se nenhuma existir ou estiver ativa, o comportamento padrao seguro e
--      recusar o subtipo (documentos.subtipo_documental e opcional).
--
--   A resolucao e feita no banco, em uma unica funcao, usada pela trigger
--   de validacao. Nao depende do frontend e nao cria estrutura redundante.
--
-- ISOLAMENTO:
--   a funcao e SECURITY DEFINER (owner app_owner) porque a tabela de
--   configuracao tem SELECT revogado de authenticated. Antes de resolver,
--   ela exige que o chamador tenha acesso ao condominio, usando a mesma
--   fn_acessa_condominio das policies. Um usuario sem vinculo recebe NULL,
--   nunca a configuracao de outro condominio.
--
-- IDEMPOTENTE: create or replace function + drop/create trigger + grants.
-- ============================================================================

-- app_owner precisa de CREATE para receber a propriedade da funcao.
grant create on schema public to app_owner;

grant execute on function public.fn_acessa_condominio(uuid) to app_owner;
grant execute on function public.fn_usuario_atual() to app_owner;

create or replace function public.fn_resolver_subtipo_documental(
    p_condominio_id uuid,
    p_codigo        text
)
returns setof public.config_subtipo_documental
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $fn$
begin
    -- Acesso ao condominio validado no banco. Sem vinculo, nao ha
    -- resolucao — nem a global e devolvida para um codigo especifico.
    if p_condominio_id is null
       or not public.fn_acessa_condominio(p_condominio_id) then
        return;
    end if;

    -- SETOF e essencial: quando nao ha configuracao, o resultado e um
    -- conjunto VAZIO. Um tipo composto retornado como NULL apareceria como
    -- uma linha com colunas nulas e enganaria a validacao da trigger.
    return query
        select s.*
          from public.config_subtipo_documental s
         where s.codigo = p_codigo
           and s.ativo
           and (s.condominio_id = p_condominio_id or s.condominio_id is null)
         order by (s.condominio_id is not null) desc, s.condominio_id nulls last
         limit 1;
end;
$fn$;

alter function public.fn_resolver_subtipo_documental(uuid, text) owner to app_owner;

revoke create on schema public from app_owner;

comment on function public.fn_resolver_subtipo_documental(uuid, text) is
    'Resolve o subtipo documental com precedencia deterministica: especifico do condominio > global > nenhum. Ignora linhas inativas e exige acesso ao condominio.';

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
          from public.fn_resolver_subtipo_documental(
                   new.condominio_id,
                   new.subtipo_documental
               )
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

revoke all on function public.fn_resolver_subtipo_documental(uuid, text)
    from public, anon, authenticated;
grant execute on function public.fn_resolver_subtipo_documental(uuid, text)
    to authenticated;

revoke all on function public.fn_validar_subtipo_documental()
    from public, anon, authenticated;

-- A tabela de configuracao continua com SELECT revogado de authenticated:
-- a leitura passa pela funcao centralizada, que valida o tenant.
