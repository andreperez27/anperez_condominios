-- ============================================================================
-- MIGRATION — ETAPA B: LEITURA POR LANCAMENTO COM DOCUMENTOS
-- ============================================================================
-- FINALIDADE:
--   expor, POR LANCAMENTO, a situacao dos documentos vinculados, sem alterar
--   valor, classificacao ou conciliacao. A fonte do vinculo e
--   `documento_lancamento` (status SUGERIDO/CONFIRMADO/REJEITADO); a fonte do
--   lancamento e `public.lancamentos`. Nenhum estado e duplicado: esta view
--   e derivada, nao e dona de estado algum.
--
-- SEGURANCA:
--   • security_barrier = true;
--   • filtro de TENANT e de PAPEL DENTRO da view (o owner app_owner tem
--     BYPASSRLS, logo o RLS das tabelas base NAO protege esta leitura);
--   • leitor recebe ZERO linhas — nem contagem, nem indicador;
--   • REVOKE triplo de public/anon/authenticated e GRANT de SELECT somente a
--     authenticated;
--   • owner app_owner, registrada em config_grants_permitidos (drift T42).
--
-- IDEMPOTENTE: create or replace view, alter/revoke/grant repetiveis e
--   insert ... on conflict do nothing.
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
    end                        as situacao_documento
from public.lancamentos l
-- O owner da view (app_owner) tem BYPASSRLS: filtro explicito de tenant e
-- papel, identico ao das RPCs de vinculo. Leitor = zero linhas.
where public.fn_acessa_condominio(l.condominio_id)
  and (
        public.fn_e_membro(l.condominio_id, 'auditor')
        or public.fn_e_membro(l.condominio_id, 'sindico')
        or public.fn_e_membro(l.condominio_id, 'conselho_fiscal')
      );

comment on view public.v_lancamentos_com_documentos is
    'Leitura por lancamento da situacao documental (SUGERIDO/CONFIRMADO/SEM_DOCUMENTO). Derivada de documento_lancamento; nao altera valor, classificacao nem conciliacao. Leitor recebe zero linhas.';

alter view public.v_lancamentos_com_documentos owner to app_owner;

revoke all on public.v_lancamentos_com_documentos from public, anon, authenticated;
grant select on public.v_lancamentos_com_documentos to authenticated;

insert into public.config_grants_permitidos (
    schema_nome, objeto_nome, papel, privilegios, justificativa
)
values (
    'public', 'v_lancamentos_com_documentos', 'authenticated', 'SELECT',
    'Leitura por lancamento da situacao dos documentos vinculados (Etapa B); o filtro de tenant e papel esta dentro da view.'
)
on conflict (schema_nome, objeto_nome, papel, privilegios) do nothing;

-- Fim da migration Etapa B.
