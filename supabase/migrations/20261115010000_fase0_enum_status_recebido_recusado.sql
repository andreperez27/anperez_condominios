-- ============================================================================
-- MIGRATION — FASE 0 (ETAPA F2): ENUM status_fonte_arquivo — DOIS VALORES NOVOS
-- ============================================================================
-- ENVIADA EM MIGRATION PROPRIA (decisao do usuario, ajuste 1 da F2): o
-- Postgres nao deixa USAR um valor de enum recem-adicionado na mesma
-- transacao em que ele foi criado. Por isso esta migration SO adiciona os
-- valores — ela nao usa nem menciona os valores. Quem os usa vem DEPOIS:
--   * a RPC de registro grava status = 'recebido' (migration 0103);
--   * o importador marca recusas como status = 'recusado' (fora do banco);
--   * a view de cobertura mapeia os dois (migration 0104).
--
-- O que cada valor significa:
--   recebido : o arquivo chegou pelo ENVIADOR WEB (botao "Enviar documentos")
--              e esta aguardando o importador ler o CONTEUDO. NUNCA significa
--              "lido" nem "importado".
--   recusado : o importador leu o conteudo e o arquivo NAO servia (tipo
--              errado, periodo/competencia divergente, objeto ausente no
--              bucket ou hash divergente); o arquivo continua no bucket com
--              o motivo em `mensagem`, aguardando reenvio.
-- ============================================================================

alter type public.status_fonte_arquivo add value if not exists 'recebido';
alter type public.status_fonte_arquivo add value if not exists 'recusado';
