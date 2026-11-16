-- ============================================================================
-- MIGRATION — FASE 0 (ETAPA F2): v_documentos_competencia — O ENVIO PELA WEB
-- ============================================================================
-- A cobertura (o checklist dos documentos por competencia) passa a enxergar
-- o documento ENVIADO pela web:
--   * o arquivo enviado por conta de um TIPO tem tipo_envio setado e layout
--     provisorio ('enviado:<tipo>') — o LATERAL agora casa TAMBEM por
--     `tipo_envio` (sem depender do layout, que so o importador conhece);
--   * o status 'recebido' (arquivo enviado, aguardando o importador) cai no
--     ramo ELSE -> 'recebido_nao_importado' (o front rotula isso como
--     "recebido, aguardando importacao");
--   * o status 'recusado' (o importador leu e recusou o arquivo) ganha ramo
--     PROPRIO -> 'recusado', para a cobertura nao mostrar "recebido,
--     aguardando importacao" de um arquivo que o importador RECUSOU.
--
-- Nada mais muda: o limiar, o security_barrier, o filtro de tenant, a FKs de
-- auditoria — tudo igual ao original. A view continua sem NENHUMA coluna de
-- identificacao alem das que o papel de leitura ja podia ver.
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
        when f.status = 'recusado' then 'recusado'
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
-- importado (o que vale); se nenhum foi importado, o mais recente. O arquivo
-- ENVIADO pela web casa por `tipo_envio` — o layout provisorio dele nao faz
-- parte do catalogo de layouts conhecidos.
left join lateral (
    select f.id, f.status, f.detectado_em, f.aba, f.pagina_inicio, f.pagina_fim
      from public.fontes_importacao f
     where f.condominio_id = c.condominio_id
       and f.competencia_id = c.id
       and (f.layout = any (d.layouts_aceitos) or f.tipo_envio = d.tipo)
       and f.status <> 'ignorado_duplicata'
     order by (f.status = 'importado') desc, f.detectado_em desc
     limit 1
) f on true
where c.condominio_id in (
          select condominio_id from public.fn_condominios_do_usuario());

comment on view public.v_documentos_competencia is
    'Checklist dos documentos por competencia: cruza o catalogo do condominio com os arquivos que existem em fontes_importacao (enviados pela web ou recebidos pelo importador). Documento ausente = ''nao_recebido'' (nunca um status inventado). O leitor ve so o status.';

-- O create-or-replace PRESERVA os grants; estes sao reescritos aqui para a
-- auditoria estatica (revoga tudo de public/anon e re-concede so SELECT ao
-- authenticated — a lista permitida continua a mesma).
revoke all on public.v_documentos_competencia from public, anon, authenticated;
grant select on public.v_documentos_competencia to authenticated;
