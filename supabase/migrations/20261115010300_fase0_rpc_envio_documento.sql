-- ============================================================================
-- MIGRATION — FASE 0 (ETAPA F2): RPCs DO ENVIO PELO APP
-- ============================================================================
-- O envio pelo app grava o documento como FONTE de uma importacao futura.
-- Nada e lido nem alterado aqui: so a localizacao do arquivo no bucket e os
-- METADADOS do envio (nome original, hash, tamanho, competencia, tipo, caminho).
--
-- TRES FUNCOES (todas SECURITY DEFINER, donas = app_owner, search_path fixo):
--   fn_listar_tipos_envio(p_condominio_id)
--       O catalogo de tipos que o PAINEL de envio mostra (o front nunca le a
--       tabela `config_documentos_esperados`): tipo, rotulo, extensoes,
--       ordem. So quem ve: o AUDITOR do condominio (o envio e' dele).
--   fn_consultar_envio_documento(p_condominio_id, p_tipo, p_hash_sha256,
--                                p_competencia_ano, p_competencia_mes)
--       BEFORE upload: o arquivo ja foi enviado? (dedup por condomínio+hash,
--       independente de layout); ja' existe outro arquivo neste campo e
--       competencia? (o front responde "sera a versao N+1" e pede
--       confirmacao ao usuario). SO LEITURA — nunca escreve.
--   fn_registrar_envio_documento(...)
--       DEPOIS do upload: confere tudo de novo (o front nao e' autoridade) e
--       grava a fonte com status 'recebido'. Dedup atomico: se o mesmo
--       condomínio+hash ja' existe, devolve 'duplicata' com a data do
--       primeiro envio (NAO insere a segunda — ajuste 3 do usuario).
--
-- TRAVAS (todas antes de qualquer escrita):
--   * o papel e' o do AUDITOR do proprio condominio (fn_e_membro avaliada
--     contra o condomínio do ARGUMENTO, que por sua vez so pode ser o de
--     quem chama — a funcao nunca alcanca condomínio alheio);
--   * a competencia e' localizada (ou criada) no proprio condominio;
--   * o tipo tem que existir e estar ativo no catalogo DO CONDOMINIO
--     (tipo_envio e' FK) — nunca texto livre;
--   * o hash tem que ser 64 hex minusculos;
--   * o tamanho entre 1 byte e 20 MB;
--   * o nome original sem controle/barras, ate 255 caracteres;
--   * o caminho EXATO no formato
--       {condominio}/{AAAA-MM}/{tipo}/{sha256}.{extensao}
--     com a extensao aceita para o tipo no catalogo (nunca confiada do front);
--   * nenhum registro contem CONTEUDO de arquivo: nunca.
-- ============================================================================

-- O dono principal das funcoes.
grant create on schema public to app_owner;

-- ----------------------------------------------------------------------------
-- fn_listar_tipos_envio — o catalogo que o painel de envio mostra
-- ----------------------------------------------------------------------------
create or replace function public.fn_listar_tipos_envio(p_condominio_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $fn$
begin
    if not public.fn_e_membro(p_condominio_id, 'auditor') then
        raise exception 'sem permissao: apenas o auditor envia documentos'
            using errcode = '42501';
    end if;

    return coalesce((
        select jsonb_agg(jsonb_build_object(
                   'tipo',             d.tipo,
                   'nome',             d.nome,
                   'extensoes',        d.extensoes_aceitas,
                   'ordem',            d.ordem,
                   'pendencia_auditor', d.pendencia_auditor
               ) order by d.ordem)
        from public.config_documentos_esperados d
        where d.condominio_id = p_condominio_id
          and d.ativo), '[]'::jsonb);
end
$fn$;

-- ----------------------------------------------------------------------------
-- fn_consultar_envio_documento — ANTES do upload (so leitura)
-- ----------------------------------------------------------------------------
create or replace function public.fn_consultar_envio_documento(
    p_condominio_id    uuid,
    p_tipo             text,
    p_hash_sha256      text,
    p_competencia_ano  integer,
    p_competencia_mes  integer
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $fn$
declare
    v_comp  uuid;
    v_tipo  public.config_documentos_esperados%rowtype;
    v_ext   text;
    v_count integer;
    v_prev  record;
begin
    -- papel antes de qualquer coisa
    if not public.fn_e_membro(p_condominio_id, 'auditor') then
        raise exception 'sem permissao: apenas o auditor envia documentos'
            using errcode = '42501';
    end if;

    -- parametros
    if p_hash_sha256 !~ '^[0-9a-f]{64}$' then
        raise exception 'o hash sha-256 e invalido' using errcode = '22023';
    end if;
    if p_competencia_ano is null or p_competencia_mes is null
       or p_competencia_ano < 2000 or p_competencia_mes < 1 or p_competencia_mes > 12 then
        raise exception 'competencia invalida' using errcode = '22023';
    end if;

    select * into v_tipo
      from public.config_documentos_esperados d
     where d.condominio_id = p_condominio_id
       and d.tipo          = p_tipo
       and d.ativo;
    if not found then
        raise exception 'tipo desconhecido no catalogo do condominio' using errcode = '22023';
    end if;

    -- A competencia PODE NAO EXISTIR ainda: o painel de envio deixa o
    -- usuario escolher qualquer mes, e a competencia so' nasce com o envio
    -- (ou com os documentos). Sem ela, nao ha o que consultar.
    select c.id into v_comp
      from public.competencias c
     where c.condominio_id = p_condominio_id
       and c.ano = p_competencia_ano
       and c.mes = p_competencia_mes;

    -- 1) duplicata EXATA (o mesmo arquivo, enviado por qualquer fluxo)
    select f.id, f.detectado_em, f.tipo_envio, f.competencia_id, f.versao, f.status
      into v_prev
      from public.fontes_importacao f
     where f.condominio_id = p_condominio_id
       and f.hash_sha256   = p_hash_sha256
     order by f.detectado_em asc
     limit 1;
    if found then
        return jsonb_build_object(
            'status',          'duplicata',
            'enviado_em',      v_prev.detectado_em,
            'tipo_envio',      v_prev.tipo_envio,
            'competencia_id',  v_prev.competencia_id,
            'versao',          v_prev.versao,
            'situacao',        v_prev.status);
    end if;

    -- 2) ja existe OUTRO arquivo neste campo e competencia? -> sera versao N+1
    if v_comp is null then
        return jsonb_build_object('status', 'nao_enviado');
    end if;
    select count(*) into v_count
      from public.fontes_importacao f
     where f.condominio_id  = p_condominio_id
       and f.competencia_id = v_comp
       and f.tipo_envio     = p_tipo
       and f.status         <> 'ignorado_duplicata';
    if v_count = 0 then
        return jsonb_build_object('status', 'nao_enviado');
    end if;
    return jsonb_build_object(
        'status',        'versao_n',
        'versoes',       v_count,
        'proxima_versao', v_count + 1);
end
$fn$;

-- ----------------------------------------------------------------------------
-- fn_registrar_envio_documento — DEPOIS do upload (confere tudo de novo)
-- ----------------------------------------------------------------------------
create or replace function public.fn_registrar_envio_documento(
    p_condominio_id    uuid,
    p_tipo             text,
    p_nome_original    text,
    p_hash_sha256      text,
    p_tamanho_bytes    bigint,
    p_caminho          text,
    p_competencia_ano  integer,
    p_competencia_mes  integer
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $fn$
declare
    v_cond   uuid := p_condominio_id;
    v_comp   uuid;
    v_tipo   public.config_documentos_esperados%rowtype;
    v_ext    text;
    v_caminho_esperado text;
    v_prox   integer;
    v_id     uuid;
    v_prev   record;
begin
    -- papel antes de qualquer coisa
    if not public.fn_e_membro(v_cond, 'auditor') then
        raise exception 'sem permissao: apenas o auditor envia documentos'
            using errcode = '42501';
    end if;

    -- parametros basicos
    if p_hash_sha256 !~ '^[0-9a-f]{64}$' then
        raise exception 'o hash sha-256 e invalido' using errcode = '22023';
    end if;
    if p_tamanho_bytes is null or p_tamanho_bytes <= 0 or p_tamanho_bytes > 20971520 then
        raise exception 'o arquivo excede o limite de 20 MB (ou esta vazio)'
            using errcode = '22023';
    end if;
    if p_nome_original is null or char_length(p_nome_original) > 255
       or p_nome_original ~ '[\\/]' or p_nome_original ~ '[[:cntrl:]]' then
        raise exception 'o nome do arquivo e invalido' using errcode = '22023';
    end if;
    if p_competencia_ano is null or p_competencia_mes is null
       or p_competencia_ano < 2000 or p_competencia_mes < 1 or p_competencia_mes > 12 then
        raise exception 'competencia invalida' using errcode = '22023';
    end if;

    -- tipo no catalogo (e as extensoes dele)
    select * into v_tipo
      from public.config_documentos_esperados d
     where d.condominio_id = v_cond
       and d.tipo          = p_tipo
       and d.ativo;
    if not found then
        raise exception 'tipo desconhecido no catalogo do condominio' using errcode = '22023';
    end if;

    -- a extensao declarada tem de ser uma das do tipo
    v_ext := lower(split_part(p_nome_original, '.', -1));
    if v_ext = '' or not (v_ext = any (v_tipo.extensoes_aceitas)) then
        raise exception 'a extensao .% nao e aceita para este documento', v_ext
            using errcode = '22023';
    end if;

    -- o caminho TEM que ser o deterministico: {condominio}/{AAAA-MM}/{tipo}/{sha256}.{ext}
    v_caminho_esperado := v_cond::text || '/'
        || p_competencia_ano::text || '-' || lpad(p_competencia_mes::text, 2, '0') || '/'
        || p_tipo || '/' || p_hash_sha256 || '.' || v_ext;
    if p_caminho is distinct from v_caminho_esperado then
        raise exception 'o caminho nao corresponde ao documento' using errcode = '22023';
    end if;

    -- a competencia (cria se nao existir — "qualquer mes" e um mes valido)
    select c.id into v_comp
      from public.competencias c
     where c.condominio_id = v_cond
       and c.ano = p_competencia_ano
       and c.mes = p_competencia_mes;
    if v_comp is null then
        insert into public.competencias (
            condominio_id, ano, mes, data_inicio, data_fim
        ) values (
            v_cond, p_competencia_ano, p_competencia_mes,
            make_date(p_competencia_ano, p_competencia_mes, 1),
            (date_trunc('month', make_date(p_competencia_ano, p_competencia_mes, 1))
             + interval '1 month - 1 day')::date
        )
        returning id into v_comp;
    end if;

    -- dedup atomico por (condominio, hash) — ANTES da versao
    if exists (
        select 1 from public.fontes_importacao f
         where f.condominio_id = v_cond
           and f.hash_sha256   = p_hash_sha256) then
        select f.id, f.detectado_em, f.status, f.versao
          into v_prev
          from public.fontes_importacao f
         where f.condominio_id = v_cond
           and f.hash_sha256   = p_hash_sha256
         order by f.detectado_em asc
         limit 1;
        -- RETENTO: o arquivo foi RECUSADO pelo importador (ex.: objeto
        -- ausente ou corrompido). O usuario reenviou o arquivo correto; ele
        -- volta para a fila (status recebido, sem nova versao — o ARQUIVO e
        -- o MESMO).
        if v_prev.status = 'recusado' then
            update public.fontes_importacao
               set status     = 'recebido',
                   mensagem   = null,
                   detectado_em = now(),
                   caminho_storage = p_caminho,
                   caminho_relativo = p_caminho,
                   tipo_envio = p_tipo
             where id = v_prev.id;
            return jsonb_build_object(
                'status',   'registrado',
                'id',       v_prev.id,
                'versao',   v_prev.versao,
                'competencia_id', v_comp,
                'enviado_em', now(),
                'reprocessado', true);
        end if;
        return jsonb_build_object(
            'status',     'duplicata',
            'enviado_em', v_prev.detectado_em,
            'situacao',   v_prev.status);
    end if;

    -- a versao e' a contagem dos envios deste campo/competencia + 1
    select coalesce(max(f.versao), 0) + 1 into v_prox
      from public.fontes_importacao f
     where f.condominio_id  = v_cond
       and f.competencia_id = v_comp
       and f.tipo_envio     = p_tipo;

    begin
        insert into public.fontes_importacao (
            condominio_id, fonte, nome_arquivo, caminho_relativo, hash_sha256,
            tamanho_bytes, layout, competencia_id, status, mensagem,
            tipo_envio, caminho_storage, versao
        ) values (
            v_cond, v_tipo.fonte, p_nome_original, p_caminho, p_hash_sha256,
            p_tamanho_bytes, 'enviado:' || p_tipo, v_comp, 'recebido', null,
            p_tipo, p_caminho, v_prox
        )
        returning id into v_id;
    exception when unique_violation then
        -- corrida entre duas abas/maquinas: o registro ja existe — o upload
        -- foi idempotente (mesmo caminho); responde duplicata.
        select f.detectado_em into v_prev
          from public.fontes_importacao f
         where f.condominio_id = v_cond
           and f.hash_sha256   = p_hash_sha256
         order by f.detectado_em asc
         limit 1;
        return jsonb_build_object(
            'status',     'duplicata',
            'enviado_em', v_prev.detectado_em,
            'situacao',   'recebido');
    end;

    return jsonb_build_object(
        'status',   'registrado',
        'id',       v_id,
        'versao',   v_prox,
        'competencia_id', v_comp,
        'enviado_em', now());
end
$fn$;

-- FIM DAS FUNCOES (o revoke de CREATE fica depois dos OWNER TO, como em todas
-- as migrations deste projeto: o GRANT temporario e o que habilita a troca de
-- dono para app_owner).

-- ----------------------------------------------------------------------------
-- REVOKE triplo e GRANT (padrao do projeto) + assinatura de dono
-- ----------------------------------------------------------------------------
alter function public.fn_listar_tipos_envio(uuid) owner to app_owner;
alter function public.fn_consultar_envio_documento(uuid, text, text, integer, integer) owner to app_owner;
alter function public.fn_registrar_envio_documento(uuid, text, text, text, bigint, text, integer, integer) owner to app_owner;
revoke create on schema public from app_owner;

revoke all on function public.fn_listar_tipos_envio(uuid) from public, anon, authenticated;
revoke all on function public.fn_consultar_envio_documento(uuid, text, text, integer, integer) from public, anon, authenticated;
revoke all on function public.fn_registrar_envio_documento(uuid, text, text, text, bigint, text, integer, integer) from public, anon, authenticated;

grant execute on function public.fn_listar_tipos_envio(uuid) to authenticated;
grant execute on function public.fn_consultar_envio_documento(uuid, text, text, integer, integer) to authenticated;
grant execute on function public.fn_registrar_envio_documento(uuid, text, text, text, bigint, text, integer, integer) to authenticated;

-- ----------------------------------------------------------------------------
-- Lista permitida de grants (o drift roda com esta lista)
-- ----------------------------------------------------------------------------
-- NADA de entradas de FUNCOES aqui: a lista so' rastreia RELACOES (tables/
-- views/sequences), o que o drift compara via pg_class. As funcoes deste
-- modulo sao protegidas pelo REVOKE triplo + T44/T45 (o anon NUNCA executa)
-- + 07_matriz_funcoes + 08_cobertura_funcoes. Nenhuma funcao entrou nesta
-- tabela em nenhuma migration ate hoje — que continua sendo o contrato.
-- ----------------------------------------------------------------------------

-- ----------------------------------------------------------------------------
-- Comentarios (a funcao nao carrega conteudo de arquivo — nunca)
-- ----------------------------------------------------------------------------
comment on function public.fn_listar_tipos_envio(uuid) is
    'Catalogo de tipos de documento que o painel de envio mostra (so o auditor). Metadados de CONFIGURACAO: tipo, rotulo, extensoes, ordem e pendencia_auditor.';
comment on function public.fn_consultar_envio_documento(uuid, text, text, integer, integer) is
    'Antes do upload: responde se o arquivo ja foi enviado (duplicata por condominio+hash) e se ha outro arquivo no campo/competencia (proxima versao). So leitura.';
comment on function public.fn_registrar_envio_documento(uuid, text, text, text, bigint, text, integer, integer) is
    'Depois do upload: valida tudo e grava a fonte com status "recebido". Nunca le CONTEUDO de arquivo; nunca altera saldos.';
