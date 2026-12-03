-- ============================================================================
-- MIGRATION - E6.6.4.3: REPROCESSAMENTO NAO DESTROI STAGING
-- ============================================================================
-- FINALIDADE:
--   A Edge Function `processar-documento`, ao reprocessar um documento,
--   apaga os itens do processamento e insere os novos. Com a FK
--   `staging_lancamentos.processamento_item_id` em ON DELETE CASCADE, um
--   simples reprocessamento apagaria em silencio o staging ja derivado
--   daquela extracao - inclusive registros aprovados.
--
--   Esta migration troca a FK do item para ON DELETE SET NULL:
--     - reprocessar preserva o staging;
--     - o vinculo e' refeito pelo backend de integracao, que e' idempotente
--       por (importacao_id, chave_natural) e por processamento_item_id;
--     - a rastreabilidade historica continua em `dados_origem` (jsonb).
--
--   A FK de `processamento_id` permanece ON DELETE CASCADE: apagar o
--   documento de processamento e' uma purga explicita da extracao, e o
--   staging derivado dela vai junto.
--
-- SEGURANCA:
--   Nenhuma policy, RLS, grant ou dado financeiro e' alterado.
--   Nenhuma coluna nova. Nenhum lancamento criado.
--
-- IDEMPOTENTE: drop constraint if exists + add constraint.
-- ============================================================================

alter table public.staging_lancamentos
    drop constraint if exists staging_lancamentos_processamento_item_id_fkey;

alter table public.staging_lancamentos
    add constraint staging_lancamentos_processamento_item_id_fkey
    foreign key (processamento_item_id)
    references public.processamento_itens(id)
    on delete set null;
