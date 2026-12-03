-- ============================================================================
-- MIGRATION - E6.6.4.4: COMPETENCIA CANONICA DAS IMPORTACOES
-- ============================================================================
-- FINALIDADE:
--   `importacoes` nao guardava competencia: o backend inferia o mes da
--   competencia a partir de `iniciada_em`. Isso e' uma suposicao, nao um
--   fato — uma importacao iniciada no mes 10 pode processar a competencia 09.
--
--   A fonte canonica e' `processamento_documentos.competencia_id`, que vem
--   de `fontes_importacao.competencia_id` (identificacao documental). Esta
--   migration adiciona `importacoes.competencia_id` para que a ligacao seja
--   explicita, rastreavel e verificavel por FK.
--
-- HISTORICO:
--   NENHUMA importacao existente e' alterada. A coluna e' nullable e nao ha
--   backfill. Importacoes antigas (competencia_id nulo) NAO sao reaproveitadas
--   pelo resolvedor: compete somente o registro que declara a competencia.
--
-- SEGURANCA:
--   Nenhuma policy, grant ou dado financeiro e' alterado. A tabela ja tem
--   RLS + FORCE RLS; a coluna herda o privilegio da tabela.
--
-- IDEMPOTENTE: bloco DO com information_schema + create index if not exists.
-- ============================================================================

do $$
begin
    if not exists (
        select 1 from information_schema.columns
        where table_schema = 'public'
          and table_name = 'importacoes'
          and column_name = 'competencia_id'
    ) then
        alter table public.importacoes
            add column competencia_id uuid references public.competencias(id);
    end if;
end
$$;

create index if not exists idx_importacoes_fonte_competencia
    on public.importacoes (fonte_id, competencia_id);

comment on column public.importacoes.competencia_id is
    'Competencia financeira processada nesta importacao. Fonte canonica: '
    'processamento_documentos.competencia_id / fontes_importacao.competencia_id. '
    'Nulo em importacoes historicas (nao alteradas).';
