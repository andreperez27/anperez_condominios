-- ============================================================================
-- MIGRATION — MC-02: COMPATIBILIDADE DO BLOCO DA SERIE HISTORICA
-- ============================================================================
-- FINALIDADE:
--   permitir, de forma explicita e versionada, os tres valores de bloco:
--     'conta'                — bloco contabil;
--     'aplicacao_financeira' — categoria generica canonica;
--     'aplicacao_btg'        — legado historico, preservado para leitura.
--
--   Nenhum registro e reescrito. A compatibilidade historica e explicita:
--   relatorios e importacoes antigas que filtram 'aplicacao_btg' continuam
--   funcionando, e o importador novo pode gravar 'aplicacao_financeira'.
--
-- CONTEXTO:
--   A constraint original (20261111001100) aceitava 'conta' e
--   'aplicacao_btg'. O banco de trabalho foi alterado manualmente para
--   'aplicacao_financeira' por um arquivo nao versionado (20261118120000).
--   Esta migration NAO recria aquele arquivo: ela substitui a constraint
--   por uma versao compativel com os dois vocabularios.
--
-- IDEMPOTENTE: drop constraint if exists + add constraint.
-- ============================================================================

alter table public.serie_historica_resumo
    drop constraint if exists serie_historica_bloco;

alter table public.serie_historica_resumo
    add constraint serie_historica_bloco
    check (bloco in ('conta', 'aplicacao_btg', 'aplicacao_financeira'));

comment on column public.serie_historica_resumo.bloco is
    'Bloco da serie historica: conta | aplicacao_financeira (canonico) | aplicacao_btg (legado historico). Nenhum valor e traduzido automaticamente.';
