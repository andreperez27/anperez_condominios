-- ============================================================================
-- MIGRATION — METADADOS DE APROVACAO EXPLICITA DA IMPORTACAO
-- ============================================================================
-- FINALIDADE:
--   ampliar o retorno de fn_importar_extrato_web com os ids de staging que
--   ja possuem fundo mapeado e os ids que ficaram pendentes de classificacao.
--   O frontend usa `staging_ids_mapeados` para aprovar somente o que pode ser
--   efetivado, deixando as linhas pendentes para apos o mapeamento.
--
--   Nenhuma regra de autorizacao e alterada: a funcao continua SECURITY
--   DEFINER, com owner app_owner, search_path fixo e papel auditor validado
--   no banco. A aprovacao continua em fn_aprovar_staging, operacao separada.
--
-- COMPATIBILIDADE:
--   as chaves antigas do retorno permanecem. A assinatura e a mesma.
-- IDEMPOTENTE: create or replace function + grants repetiveis.
-- ============================================================================

grant usage on schema extensions to app_owner;

-- DML minima para o owner da funcao (SECURITY DEFINER).
grant select, insert, update on public.staging_lancamentos to app_owner;
grant select, insert, update on public.staging_transacoes  to app_owner;
grant select, insert, update on public.pendencias          to app_owner;
grant select, insert, update on public.importacoes         to app_owner;
grant select, update          on public.fontes_importacao  to app_owner;
grant select                  on public.competencias        to app_owner;
grant select                  on public.config_documentos_esperados to app_owner;
grant select                  on public.contas_origem      to app_owner;
grant execute on function public.fn_usuario_atual()        to app_owner;
grant execute on function public.fn_e_membro(uuid, public.papel_membro) to app_owner;

create or replace function public.fn_importar_extrato_web(
    p_condominio_id   uuid,
    p_fonte_id        uuid,
    p_competencia_id  uuid,
    p_layout          text,
    p_periodo_inicio  date,
    p_periodo_fim     date,
    p_resumo          jsonb,
    p_linhas          jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions, pg_temp
as $fn$
declare
    v_tolerancia       constant numeric(6,2) := 0.01;
    v_fonte            public.fontes_importacao%rowtype;
    v_ano              smallint;
    v_mes              smallint;
    v_layouts          text[];
    v_saldo_inicial    numeric(14,2);
    v_debito_total     numeric(14,2);
    v_credito_total    numeric(14,2);
    v_saldo_final      numeric(14,2);
    v_soma_creditos    numeric(14,2);
    v_soma_debitos     numeric(14,2);
    v_codigos_array    text[];
    v_importacao_id    uuid;
    v_ids              uuid[];
    v_ids_mapeados     uuid[];
    v_ids_pendentes    uuid[];
    v_staging          int;
    v_linhas           int;
    v_internas         int;
    v_pend_1723        int;
    v_pend_mapeamento  int;
    v_pendencias_total int;
begin
    perform set_config('app.rpc_nome', 'fn_importar_extrato_web', true);

    -- 1) Papel PRIMEIRO: antes de existir fonte, competencia ou arquivo.
    --    O condominio_id vem do frontend, mas e validado contra o papel do
    --    usuario autenticado e contra a fonte/competencia abaixo.
    if not public.fn_e_membro(p_condominio_id, 'auditor') then
        raise exception 'somente o auditor pode importar o extrato'
            using errcode = '42501';
    end if;

    -- 2) Fonte do proprio condominio, travada contra concorrencia.
    select f.* into v_fonte
      from public.fontes_importacao f
     where f.id = p_fonte_id
       and f.condominio_id = p_condominio_id
       for update of f;
    if not found then
        raise exception 'fonte de importacao nao encontrada neste condominio'
            using errcode = '22023';
    end if;
    if v_fonte.status <> 'recebido' then
        raise exception 'a fonte de importacao nao esta aguardando importacao'
            using errcode = '22023';
    end if;
    if v_fonte.tipo_envio is distinct from 'extrato' then
        raise exception 'a fonte informada nao e um extrato'
            using errcode = '22023';
    end if;

    -- 3) Competencia do proprio condominio.
    select c.ano, c.mes into v_ano, v_mes
      from public.competencias c
     where c.id = p_competencia_id
       and c.condominio_id = p_condominio_id;
    if not found then
        raise exception 'competencia nao encontrada neste condominio'
            using errcode = '22023';
    end if;

    -- 4) Periodo do arquivo dentro do mes da competencia.
    if p_periodo_inicio is null or p_periodo_fim is null
       or p_periodo_inicio > p_periodo_fim
       or date_trunc('month', p_periodo_inicio) <> make_date(v_ano::int, v_mes::int, 1)
       or date_trunc('month', p_periodo_fim) <> make_date(v_ano::int, v_mes::int, 1) then
        raise exception 'o periodo do arquivo esta fora da competencia informada'
            using errcode = '22023';
    end if;

    -- 5) Layout conhecido e dentro do escopo desta fatia.
    if p_layout is null or p_layout in ('extrato_v1', 'extrato_xlsx_v1') then
        raise exception 'layout de extrato fora do escopo desta etapa'
            using errcode = '22023';
    end if;
    select d.layouts_aceitos into v_layouts
      from public.config_documentos_esperados d
     where d.condominio_id = p_condominio_id
       and d.tipo = 'extrato'
       and d.ativo;
    if v_layouts is null or not (p_layout = any(v_layouts)) then
        raise exception 'layout de extrato desconhecido'
            using errcode = '22023';
    end if;

    -- 6) RESUMO completo e numerico (sem texto cru do Postgres na mensagem).
    if p_resumo is null
       or jsonb_typeof(p_resumo -> 'saldo_inicial') is distinct from 'number'
       or jsonb_typeof(p_resumo -> 'debito_total') is distinct from 'number'
       or jsonb_typeof(p_resumo -> 'credito_total') is distinct from 'number'
       or jsonb_typeof(p_resumo -> 'saldo_final') is distinct from 'number' then
        raise exception 'o resumo do extrato esta incompleto'
            using errcode = '22023';
    end if;
    v_saldo_inicial := (p_resumo ->> 'saldo_inicial')::numeric(14,2);
    v_debito_total  := (p_resumo ->> 'debito_total')::numeric(14,2);
    v_credito_total := (p_resumo ->> 'credito_total')::numeric(14,2);
    v_saldo_final   := (p_resumo ->> 'saldo_final')::numeric(14,2);

    -- 7) Linhas: presenca e integridade dos campos obrigatorios.
    --    Toda comparacao e a prova de NULL (is distinct from / coalesce) e
    --    nenhum cast e avaliado antes de conferir o tipo JSON.
    if p_linhas is null or jsonb_typeof(p_linhas) is distinct from 'array'
       or jsonb_array_length(p_linhas) = 0 then
        raise exception 'nenhuma linha de lancamento foi recebida'
            using errcode = '22023';
    end if;
    v_linhas := jsonb_array_length(p_linhas);
    if exists (
        select 1
          from jsonb_array_elements(p_linhas) x(valor)
         where jsonb_typeof(valor -> 'linha_origem') is distinct from 'number'
            or jsonb_typeof(valor -> 'valor') is distinct from 'number'
            or coalesce(
                   case when jsonb_typeof(valor -> 'valor') = 'number'
                        then (valor ->> 'valor')::numeric end,
                   -1) < 0
            or coalesce(valor ->> 'codigo_conta', '') = ''
            or coalesce(valor ->> 'descricao_conta', '') = ''
            or coalesce(valor ->> 'historico', '') = ''
            or coalesce(valor ->> 'data_lancamento', '') = ''
            or pg_input_is_valid(valor ->> 'data_lancamento', 'date') is distinct from true
            or (coalesce(valor ->> 'data_vencimento', '') <> ''
                and pg_input_is_valid(valor ->> 'data_vencimento', 'date') is distinct from true)
            or (valor ->> 'tipo_movimento') is distinct from 'credito'
               and (valor ->> 'tipo_movimento') is distinct from 'debito'
    ) then
        raise exception 'ha linha de lancamento incompleta ou invalida no arquivo'
            using errcode = '22023';
    end if;

    -- 8) Codigos sem mapeamento NAO rejeitam o arquivo. Eles sao listados
    --    para o retorno e geram pendencia de classificacao depois da
    --    gravacao do staging. A mensagem nao expoe valores nem historicos.
    select coalesce(array_agg(distinct l.codigo order by l.codigo), '{}'::text[])
      into v_codigos_array
      from (
          select x.valor ->> 'codigo_conta' as codigo
            from jsonb_array_elements(p_linhas) x(valor)
      ) l
     where not exists (
               select 1
                 from public.contas_origem co
                where co.condominio_id = p_condominio_id
                  and co.codigo = l.codigo
           );

    -- 9) VALIDACAO CRUZADA com o RESUMO — recalculada no banco.
    select
        coalesce(sum((x.valor ->> 'valor')::numeric)
                 filter (where x.valor ->> 'tipo_movimento' = 'credito'), 0),
        coalesce(sum((x.valor ->> 'valor')::numeric)
                 filter (where x.valor ->> 'tipo_movimento' = 'debito'), 0)
      into v_soma_creditos, v_soma_debitos
      from jsonb_array_elements(p_linhas) x(valor);

    if abs(v_soma_creditos - v_credito_total) > v_tolerancia then
        raise exception
            'a soma dos creditos das linhas (%) nao confere com CREDITO TOTAL do resumo (%)',
            v_soma_creditos, v_credito_total
            using errcode = '22023';
    end if;
    if abs(v_soma_debitos - v_debito_total) > v_tolerancia then
        raise exception
            'a soma dos debitos das linhas (%) nao confere com DEBITO TOTAL do resumo (%)',
            v_soma_debitos, v_debito_total
            using errcode = '22023';
    end if;
    if abs(v_saldo_inicial + v_soma_creditos - v_soma_debitos - v_saldo_final) > v_tolerancia then
        raise exception
            'saldo inicial + creditos - debitos (%) nao confere com SALDO FINAL do resumo (%)',
            v_saldo_inicial + v_soma_creditos - v_soma_debitos, v_saldo_final
            using errcode = '22023';
    end if;

    -- 10) Execucao da importacao (somente staging).
    insert into public.importacoes (fonte_id, status, linhas_lidas, executado_por)
    values (p_fonte_id, 'em_andamento', v_linhas, public.fn_usuario_atual())
    returning id into v_importacao_id;

    with linhas as (
        select
            (x.valor ->> 'linha_origem')::int                       as linha_origem,
            coalesce(x.valor ->> 'texto_origem', '')                as texto_origem,
            (x.valor ->> 'data_lancamento')::date                   as data_lancamento,
            nullif(x.valor ->> 'data_vencimento', '')::date         as data_vencimento,
            x.valor ->> 'codigo_conta'                              as codigo_conta,
            x.valor ->> 'descricao_conta'                           as descricao_conta,
            x.valor ->> 'historico'                                 as historico,
            nullif(x.valor ->> 'documento', '')                     as documento,
            nullif(x.valor ->> 'unidade_numero', '')                as unidade_numero,
            (x.valor ->> 'valor')::numeric(14,2)                    as valor,
            x.valor ->> 'tipo_movimento'                            as tipo_movimento
          from jsonb_array_elements(p_linhas) x(valor)
    ), normalizadas as (
        -- Normalizacao SOMENTE para a tupla: o texto gravado continua original.
        select l.*,
               regexp_replace(btrim(coalesce(l.historico, '')), '[[:space:]]+', ' ', 'g')
                   as historico_tupla,
               btrim(coalesce(l.documento, '')) as documento_tupla
          from linhas l
    ), com_tupla as (
        select n.*,
               encode(extensions.digest(
                   v_ano::text || '-' || lpad(v_mes::text, 2, '0') || '|'
                   || coalesce(n.data_lancamento::text, '') || '|'
                   || coalesce(n.codigo_conta, '') || '|'
                   || coalesce(n.valor::text, '') || '|'
                   || coalesce(n.tipo_movimento, '') || '|'
                   || coalesce(n.documento_tupla, '') || '|'
                   || coalesce(n.historico_tupla, ''),
                   'sha256'), 'hex') as tupla
          from normalizadas n
    ), numeradas as (
        select c.*,
               row_number() over (partition by c.tupla order by c.linha_origem)
                   as numero_ocorrencia
          from com_tupla c
    ), ins as (
        insert into public.staging_lancamentos (
            importacao_id, fonte_id, condominio_id, competencia_ano, competencia_mes,
            linha_origem, texto_origem, data_lancamento, data_vencimento,
            codigo_conta, descricao_conta, historico, documento, valor,
            tipo_movimento, unidade_numero, fundo_sugerido_id, rubrica_sugerida_id,
            chave_natural, numero_ocorrencia, status
        )
        select
            v_importacao_id, p_fonte_id, p_condominio_id, v_ano, v_mes,
            n.linha_origem, n.texto_origem, n.data_lancamento, n.data_vencimento,
            n.codigo_conta, n.descricao_conta, n.historico, n.documento, n.valor,
            n.tipo_movimento::public.tipo_movimento, n.unidade_numero,
            co.fundo_id, co.rubrica_id,
            encode(extensions.digest(
                n.tupla || '#' || n.numero_ocorrencia, 'sha256'), 'hex'),
            n.numero_ocorrencia, 'novo'::public.status_staging
          from numeradas n
          -- LEFT JOIN: codigo desconhecido entra com fundo/rubrica nulos e
          -- NAO interrompe a importacao.
          left join public.contas_origem co
            on co.condominio_id = p_condominio_id
           and co.codigo = n.codigo_conta
        on conflict (importacao_id, chave_natural) do update
            set status = 'novo'::public.status_staging,
                mensagem = null,
                valor = excluded.valor,
                linha_origem = excluded.linha_origem
        returning id
    )
    select coalesce(array_agg(id), '{}'::uuid[]) into v_ids from ins;

    v_staging := coalesce(array_length(v_ids, 1), 0);

    -- Metadados para a aprovacao explicita: somente linhas com fundo mapeado
    -- podem ser efetivadas enquanto a classificacao da pendencia nao ocorre.
    select coalesce(array_agg(id order by linha_origem), '{}'::uuid[])
      into v_ids_mapeados
      from public.staging_lancamentos
     where importacao_id = v_importacao_id
       and fundo_sugerido_id is not null;
    select coalesce(array_agg(id order by linha_origem), '{}'::uuid[])
      into v_ids_pendentes
      from public.staging_lancamentos
     where importacao_id = v_importacao_id
       and fundo_sugerido_id is null;

    -- 11) Linhas internas: SEMPRE sugestao, nunca confirmada, e continuam
    --     somando nos creditos/debitos (nada e subtraido). Conta 1723 nunca
    --     entra; contas 1820/1821 entram mesmo sem palavra-chave.
    insert into public.staging_transacoes (
        importacao_id, fonte_id, condominio_id, competencia_ano, competencia_mes,
        grupo_ref_sugerido, fundo_origem_id, valor, linha_origem_origem,
        regra, confianca, status
    )
    select
        v_importacao_id, p_fonte_id, p_condominio_id, v_ano, v_mes,
        'sugerido:' || s.chave_natural, s.fundo_sugerido_id, s.valor,
        s.linha_origem, 'palavra_chave_historico', 0.500, 'sugerida'::public.status_transferencia
      from public.staging_lancamentos s
     where s.importacao_id = v_importacao_id
       and coalesce(s.codigo_conta, '') <> '1723'
       and (
            coalesce(s.codigo_conta, '') in ('1820', '1821')
         or strpos(upper(coalesce(s.historico, '')), 'TRANSFERENCIA') > 0
         or strpos(upper(coalesce(s.historico, '')), 'TRANSF.') > 0
         or strpos(upper(coalesce(s.historico, '')), 'APLICACAO') > 0
         or strpos(upper(coalesce(s.historico, '')), 'REMESSA DE NUMERARIO') > 0
       );
    get diagnostics v_internas = row_count;

    -- 12) Pendencia para codigo de conta sem mapeamento. A chave de negocio
    --     e (condominio, competencia, tipo, chave_natural da linha), gravada
    --     em staging_referencia — reimportar com outro hash nao duplica a
    --     pendencia. Nenhum valor e exposto na descricao.
    insert into public.pendencias (
        condominio_id, tipo, origem, gravidade, titulo, descricao,
        fonte_id, competencia_id, fundo_id, importacao_id, staging_referencia, status
    )
    select
        p_condominio_id, 'classificacao'::public.tipo_pendencia,
        'importacao'::public.origem_pendencia, 'media'::public.gravidade_pendencia,
        'Conta sem mapeamento',
        'O codigo ' || s.codigo_conta
            || ' nao esta em contas_origem. Cadastre o mapeamento e reaproveite a linha.',
        p_fonte_id, p_competencia_id, s.fundo_sugerido_id, v_importacao_id,
        s.chave_natural, 'aberta'::public.status_pendencia
      from public.staging_lancamentos s
     where s.importacao_id = v_importacao_id
       and s.fundo_sugerido_id is null
       and not exists (
             select 1
               from public.pendencias pe
              where pe.condominio_id = p_condominio_id
                and pe.competencia_id = p_competencia_id
                and pe.tipo = 'classificacao'::public.tipo_pendencia
                and pe.staging_referencia = s.chave_natural
           );
    get diagnostics v_pend_mapeamento = row_count;

    -- 13) Conta 1723: pendencia de descricao (comportamento mantido).
    insert into public.pendencias (
        condominio_id, tipo, origem, gravidade, titulo, descricao,
        fonte_id, competencia_id, fundo_id, importacao_id, staging_referencia, status
    )
    select
        p_condominio_id, 'conferencia_importacao'::public.tipo_pendencia,
        'importacao'::public.origem_pendencia, 'media'::public.gravidade_pendencia,
        'Descricao pendente',
        'O extrato mostra apenas ''caixa local''. O detalhe depende do PDF de despesas locais, que ainda nao foi importado.',
        p_fonte_id, p_competencia_id, s.fundo_sugerido_id, v_importacao_id,
        s.chave_natural, 'aberta'::public.status_pendencia
      from public.staging_lancamentos s
     where s.importacao_id = v_importacao_id
       and s.codigo_conta = '1723'
       and not exists (
             select 1
               from public.pendencias pe
              where pe.condominio_id = p_condominio_id
                and pe.competencia_id = p_competencia_id
                and pe.tipo = 'conferencia_importacao'::public.tipo_pendencia
                and pe.staging_referencia = s.chave_natural
           );
    get diagnostics v_pend_1723 = row_count;

    v_pendencias_total := coalesce(v_pend_mapeamento, 0) + coalesce(v_pend_1723, 0);

    -- 14) Fechamento da fonte e da execucao. A APROVACAO NAO E FEITA AQUI:
    --     fn_aprovar_staging continua sendo operacao separada, com
    --     autorizacao propria e conferencia de ids.
    update public.fontes_importacao
       set status = 'importado', layout = p_layout, mensagem = null
     where id = p_fonte_id;
    update public.importacoes
       set status = 'concluida', concluida_em = now(),
           linhas_lidas = v_linhas,
           linhas_novas = v_staging,
           linhas_atualizadas = 0,
           linhas_rejeitadas = 0,
           erro = null
     where id = v_importacao_id;

    return jsonb_build_object(
        'status', 'staging',
        'importacao_id', v_importacao_id,
        'linhas_lidas', v_linhas,
        'staging_gravadas', v_staging,
        'lancamentos_criados', 0,
        'lancamentos_atualizados', 0,
        'duplicatas_criadas', 0,
        'pendencias_criadas', v_pendencias_total,
        'pendencias_mapeamento', coalesce(v_pend_mapeamento, 0),
        'pendencias_descricao_1723', coalesce(v_pend_1723, 0),
        'internas_sugeridas', coalesce(v_internas, 0),
        'codigos_nao_mapeados', to_jsonb(v_codigos_array),
        'staging_ids', to_jsonb(v_ids),
        'staging_ids_mapeados', to_jsonb(v_ids_mapeados),
        'staging_ids_pendentes', to_jsonb(v_ids_pendentes)
    );
end;
$fn$;

alter function public.fn_importar_extrato_web(
    uuid, uuid, uuid, text, date, date, jsonb, jsonb
) owner to app_owner;

revoke create on schema public from app_owner;

revoke all on function public.fn_importar_extrato_web(
    uuid, uuid, uuid, text, date, date, jsonb, jsonb
) from public, anon, authenticated;
grant execute on function public.fn_importar_extrato_web(
    uuid, uuid, uuid, text, date, date, jsonb, jsonb
) to authenticated;
grant execute on function public.fn_importar_extrato_web(
    uuid, uuid, uuid, text, date, date, jsonb, jsonb
) to service_role;

comment on function public.fn_importar_extrato_web(
    uuid, uuid, uuid, text, date, date, jsonb, jsonb
) is
    'Importa extrato para staging, sem aprovar lancamentos. Codigos sem mapeamento sao preservados e geram pendencia de classificacao. SECURITY DEFINER com papel auditor validado no banco.';
