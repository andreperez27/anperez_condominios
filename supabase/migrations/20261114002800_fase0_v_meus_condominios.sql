-- ============================================================================
-- MIGRATION 20261114002800 — FASE 1.3: VISAO DOS CONDOMINIOS DO USUARIO
-- ============================================================================
-- FINALIDADE (uma migration, uma finalidade):
--   dar ao frontend uma superficie de leitura COM o NOME do condominio do
--   usuario logado, sem abrir a tabela `condominios` ao papel `authenticated`.
--
-- POR QUE UMA VIEW NOVA (e nao uma alteracao)
-- --------------------------------------------
-- `fn_condominios_do_usuario()` devolve apenas o `uuid` do condominio — a
-- interface precisa do NOME (o seletor do cabecalho mostra o condominio
-- ativo). A tabela `condominios` tem policy de leitura
-- (`condominios_leitura`), mas o grant de SELECT ao papel `authenticated`
-- NAO esta na lista permitida (`config_grants_permitidos`): abrir a tabela
-- Ampliaria a superficie de dados sem necessidade.
--
-- A view nova:
--   • e filtrada por TENANT dentro dela (`security_barrier = true`);
--   • expoe SO o condominio do proprio usuario (`fn_condominios_do_usuario`);
--   • nao expoe coluna de identificacao de morador (nem cnpj/endereco);
--   • tem revoke explicito de public/anon/authenticated e grant de SELECT
--     ao `authenticated` (a garantia real e o revoke explicito).
--
-- Idempotencia: `create or replace view` + revoke/grant + `on conflict do
-- nothing` na lista de grants.
-- ============================================================================

create or replace view public.v_meus_condominios
with (security_barrier = true) as
select
    c.id       as condominio_id,
    c.nome     as nome,
    c.cidade   as cidade,
    c.uf       as uf
from public.condominios c
where c.ativo
  and exists (
        select 1
          from public.fn_condominios_do_usuario() m
         where m.condominio_id = c.id
      );

revoke all on public.v_meus_condominios from public, anon, authenticated;

grant select on public.v_meus_condominios to authenticated;

-- A lista permitida (fonte unica do drift T42) acompanha o grant novo.
insert into public.config_grants_permitidos (
    schema_nome, objeto_nome, papel, privilegios, justificativa
)
values ('public', 'v_meus_condominios', 'authenticated', 'SELECT',
        'Condominios do usuario logado (id e nome) para o seletor da interface.')
on conflict (schema_nome, objeto_nome, papel, privilegios) do nothing;
