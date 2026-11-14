-- ============================================================================
-- MIGRATION 20261114003000 — FASE 1.4: CATÁLOGO DE GRANULARIDADE
-- ============================================================================
-- FINALIDADE (uma migration, uma finalidade):
--   garantir que a tabela TÉCNICA `granularidade_ordem` (a ordem de
--   granularidade do modelo de visibilidade) exista COM CONTEÚDO em TODO
--   ambiente — inclusive no hospedado.
--
-- O ACHADO (descoberto na execução da Fase 1.4 / F3)
-- -----------------------------------------------------
-- `granularidade_ordem` era criada pela migration `00500`, mas o CONTEÚDO
-- (as 3 granularidades do modelo) só existia no `seed.sql`.
--
-- E o seed NÃO vai para o hospedado (decisão de 12/11/2026, ver
-- `DEPLOY_REMOTO.md` §4.5). O export data-only do Gate A (14/11/2026)
-- comprova: no banco hospedado a tabela `granularidade_ordem` existe, mas
-- está VAZIA.
--
-- Consequência (latente, hoje invisível porque nenhum condomínio real
-- existe no hospedado):
--   • `fn_atualizar_visibilidade` RECUSA qualquer granularidade
--     ('granularidade desconhecida: %') → a política de visibilidade de
--     qualquer condomínio do hospedado seria IMPOSSÍVEL de configurar;
--   • `fn_resumo` e as views com gate de granularidade nunca achariam a
--     política → o painel de qualquer condomínio do hospedado ficaria
--     recusado (42501).
--
-- POR QUE ISTO É DADO DE CONFIGURAÇÃO E NÃO DADO DE NEGÓCIO
-- -------------------------------------------------------
-- A própria lista de grants do projeto classifica `granularidade_ordem`
-- como "tabela tecnica" (a justificativa na lista é literalmente
-- "Ordem de granularidade da politica de visibilidade (tabela tecnica)").
-- Não é dado de condomínio, não é ficção: é o CATÁLOGO do modelo, do mesmo
-- tipo dos enums (que vivem nas migrations).
--
-- A linha de base (a mesma do `seed.sql` e do condomínio A):
--   fundo = 1, rubrica = 2, unidade = 3 (3 = a mais fina)
--
-- Idempotência: `on conflict (granularidade) do nothing` — a migration pode
-- ser reaplicada sem mudar o estado (e o `seed.sql` continua inserindo as
-- mesmas 3 linhas, agora sem efeito).
-- ============================================================================

insert into public.granularidade_ordem (granularidade, rank)
values ('fundo', 1),
       ('rubrica', 2),
       ('unidade', 3)
on conflict (granularidade) do nothing;

comment on table public.granularidade_ordem is
    'Catalogo TECNICO do modelo de visibilidade: a ordem de granularidade (1 = fundo, 3 = unidade). Dado de configuracao do modelo — populado por migration para que TODO ambiente (inclusive o hospedado, que nao recebe o seed) tenha a tabela com conteudo.';
