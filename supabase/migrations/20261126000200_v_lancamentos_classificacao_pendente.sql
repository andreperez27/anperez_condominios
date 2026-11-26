-- ============================================================================
-- ETAPA C — colunas derivadas na leitura por lancamento
-- ============================================================================
-- Acrescenta ao final da view duas colunas derivadas, SEM criar estado e SEM
-- alterar valor, classificacao ou conciliacao:
--   * classificacao_pendente: nao existe linha em lancamento_rubrica;
--   * conta_mapeada: o codigo existe em contas_origem do mesmo condominio.
-- A tela pode entao mostrar os dois indicadores separadamente, sem depender
-- de classificacao para listar ou somar o lancamento.
-- Idempotente: create or replace view.
-- ============================================================================

create or replace view public.v_lancamentos_com_documentos
with (security_barrier = true) as
select
    l.condominio_id,
    l.id                       as lancamento_id,
    l.competencia_id,
    l.fundo_id,
    l.data_lancamento,
    l.codigo_conta,
    l.descricao_conta,
    l.historico,
    l.valor,
    l.tipo_movimento,
    l.status                   as status_lancamento,
    (
        select count(*)::int
          from public.documento_lancamento v
         where v.lancamento_id = l.id
           and v.condominio_id = l.condominio_id
           and v.status = 'CONFIRMADO'
    )                          as qtd_documentos_confirmados,
    (
        select count(*)::int
          from public.documento_lancamento v
         where v.lancamento_id = l.id
           and v.condominio_id = l.condominio_id
           and v.status = 'SUGERIDO'
    )                          as qtd_documentos_sugeridos,
    case
        when exists (
            select 1 from public.documento_lancamento v
             where v.lancamento_id = l.id
               and v.condominio_id = l.condominio_id
               and v.status = 'CONFIRMADO'
        ) then 'CONFIRMADO'
        when exists (
            select 1 from public.documento_lancamento v
             where v.lancamento_id = l.id
               and v.condominio_id = l.condominio_id
               and v.status = 'SUGERIDO'
        ) then 'SUGERIDO'
        else 'SEM_DOCUMENTO'
    end                        as situacao_documento,
    not exists (
        select 1 from public.lancamento_rubrica lr
         where lr.lancamento_id = l.id
    )                          as classificacao_pendente,
    exists (
        select 1 from public.contas_origem co
         where co.condominio_id = l.condominio_id
           and co.codigo = l.codigo_conta
    )                          as conta_mapeada
from public.lancamentos l
where public.fn_acessa_condominio(l.condominio_id)
  and (
        public.fn_e_membro(l.condominio_id, 'auditor')
        or public.fn_e_membro(l.condominio_id, 'sindico')
        or public.fn_e_membro(l.condominio_id, 'conselho_fiscal')
      );

comment on view public.v_lancamentos_com_documentos is
    'Leitura por lancamento da situacao documental e de classificacao/mapeamento. Derivada, nao altera valor, classificacao nem conciliacao. Leitor recebe zero linhas.';

alter view public.v_lancamentos_com_documentos owner to app_owner;

revoke all on public.v_lancamentos_com_documentos from public, anon, authenticated;
grant select on public.v_lancamentos_com_documentos to authenticated;
