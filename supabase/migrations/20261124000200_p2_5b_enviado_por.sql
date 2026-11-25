-- ============================================================================
-- MIGRATION — E5.13 P2.5b: AUTORIA DO ENVIO
-- ============================================================================
-- FINALIDADE (D4/D5 — P2.5a):
--   registrar quem enviou o arquivo SEM aceitar identificador do frontend.
--
-- DECISÃO TÉCNICA:
--   a coluna tem DEFAULT public.fn_usuario_atual(): o Postgres resolve o
--   autor a partir do JWT da sessão. A RPC de envio não expõe parâmetro de
--   autoria e o papel authenticated não tem INSERT direto na tabela — logo
--   não há caminho de spoofing pela aplicação.
--
-- COMPATIBILIDADE:
--   coluna NUDA para linhas históricas (autoria desconhecida); nenhum
--   backfill, nenhuma policy e nenhuma RPC alterada.
--
-- IDEMPOTENTE: add column if not exists + alter column set default.
-- ============================================================================

alter table public.fontes_importacao
    add column if not exists enviado_por uuid
        references public.perfis(id) on delete set null;

alter table public.fontes_importacao
    alter column enviado_por set default public.fn_usuario_atual();

comment on column public.fontes_importacao.enviado_por is
    'Autor do envio, resolvido pelo banco via fn_usuario_atual(). NULL em registros historicos sem autoria conhecida. Nunca recebido do frontend.';

create index if not exists ix_fontes_enviado_por
    on public.fontes_importacao (enviado_por)
    where enviado_por is not null;

-- Nenhuma alteração de GRANT/RLS: a tabela já é protegida pelas migrations
-- anteriores e continua sem INSERT direto para authenticated.
