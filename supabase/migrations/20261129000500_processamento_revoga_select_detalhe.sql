-- ============================================================================
-- MIGRATION - E6.6.4.3: MENOR PRIVILEGIO NO PROCESSAMENTO
-- ============================================================================
-- FINALIDADE:
--   A migration 20261129000100 (E6.6.2) concedeu `select` a `authenticated`
--   em `processamento_documentos` e `processamento_itens`. Sao tabelas de
--   DETALHE: `processamento_itens` guarda a extracao linha a linha, com
--   valores. O front NAO as consulta — ele le apenas a view
--   `v_processamento_documentos` (metadados do documento, sem itens e sem
--   valores).
--
--   Esta migration revoga o `select` das duas tabelas de detalhe e mantem
--   o `select` da view, registrando-o na lista permitida de grants.
--   Resultado: o teste de drift (`05_drift_grants.test.sql`) volta a
--   passar e o leitor deixa de enxergar detalhe de extracao.
--
-- SEGURANCA:
--   Revoke em `authenticated` nas tabelas de detalhe (o revoke triplo de
--   public/anon ja vinha da migration original e e' repetido).
--   `service_role` continua com acesso total (Edge Function).
--   Nenhuma policy de RLS e' alterada. Nenhum dado financeiro e' tocado.
--
-- IDEMPOTENTE: revoke e' idempotente; insert com on conflict do nothing.
-- ============================================================================

revoke all on public.processamento_documentos from public;
revoke all on public.processamento_documentos from anon;
revoke all on public.processamento_documentos from authenticated;

revoke all on public.processamento_itens from public;
revoke all on public.processamento_itens from anon;
revoke all on public.processamento_itens from authenticated;

-- A view agregada continua legivel: so metadados do documento.
revoke all on public.v_processamento_documentos from public;
revoke all on public.v_processamento_documentos from anon;
grant select on public.v_processamento_documentos to authenticated;

insert into public.config_grants_permitidos (
    schema_nome, objeto_nome, papel, privilegios, justificativa
)
values (
    'public', 'v_processamento_documentos', 'authenticated', 'SELECT',
    'Acompanhamento do processamento automatico: metadados do documento '
    '(status, contagens, hash), sem itens e sem valores. A view filtra o '
    'tenant por dentro com fn_acessa_condominio.'
)
on conflict (schema_nome, objeto_nome, papel, privilegios) do nothing;
