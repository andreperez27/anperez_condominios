-- ============================================================================
-- MIGRATION — E6.6.2: GRANTS MINIMOS AO BACKEND DE PROCESSAMENTO
-- ============================================================================
-- A Edge Function usa service_role para ler a fonte e gravar o resultado.
-- As migrations historicas revogaram SELECT de service_role em tabelas de
-- detalhe; concedemos aqui somente o necessario ao motor de processamento.
-- Nenhuma policy, RLS, dado financeiro ou grant de anon/authenticated muda.
-- IDEMPOTENTE: grants repetiveis.
-- ============================================================================

grant select on public.fontes_importacao to service_role;
grant select on public.config_documentos_esperados to service_role;
grant select on public.contas_origem to service_role;
grant select, insert on public.pendencias to service_role;
grant select, insert, update, delete on public.processamento_documentos to service_role;
grant select, insert, update, delete on public.processamento_itens to service_role;
grant select on public.v_processamento_documentos to service_role;
