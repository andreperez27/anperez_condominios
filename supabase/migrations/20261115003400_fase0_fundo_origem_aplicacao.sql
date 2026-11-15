-- ============================================================================
-- MIGRATION 20261115003400 — ETAPA C: A APLICAÇÃO VINCULADA AO FUNDO DE
--                            ORIGEM
-- ============================================================================
-- FINALIDADE (uma migration, uma finalidade):
--   ligar cada APLICAÇÃO FINANCEIRA ao FUNDO DE ORIGEM do qual ela sai (no
--   caso de hoje, a aplicação do Fundo de Reserva, administrada pelo sindico).
--
-- O FATO DE NEGOCIO
-- ------------------
-- O Fundo de Reserva esta dividido em DUAS contas: a conta do fundo na administradora
-- e uma conta de investimento no BTG, administrada pelo sindico. O BTG NAO
-- aparece no extrato nem no balancete da administradora.
--
-- A consequencia contavel e' que o "Fundo de Reserva" do patrimonio e' a
-- SOMA das duas contas — e que o dinheiro que sai da conta da administradora para o
-- BTG (a "TRANSFERENCIA PARA CONTA INVESTIMENTO") NAO e' despesa: e' a
-- mudanca de lugar do mesmo dinheiro.
--
-- COMO O MODELO JA REPRESENTA A APLICACAO
-- -----------------------------------------
-- A aplicacao JA e' um `fundo` com natureza `aplicacao_financeira` (e nao
-- um fundo de recurso: e' o dinheiro do recurso, guardado em outro lugar).
-- O que FALTAVA era a LIGACAO com o fundo de origem.
--
-- POR QUE UMA COLUNA (e nao uma tabela de aplicacoes)
-- ---------------------------------------------------
-- Uma aplicacao e' uma conta do condominio investida em outro lugar: ela
-- nasce como `fundo` (tem codigo, nome, natureza). Acrescentando a coluna
-- `fundo_origem_id`:
--   • a aplicacao fica LIGADA ao recurso de onde o dinheiro vem; e
--   • OUTRAS aplicacoes no futuro sao outra LINHA em `fundos` com a mesma
--     natureza e o seu `fundo_origem_id` — sem migration nova.
--
-- Idempotencia: `add column if not exists` + `drop constraint if exists` +
-- `add constraint` + `create index if not exists`.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- A LIGACAO
-- ----------------------------------------------------------------------------
alter table public.fundos
    add column if not exists fundo_origem_id uuid null references public.fundos(id);

comment on column public.fundos.fundo_origem_id is
    'Fundo de origem do dinheiro guardado nesta aplicacao (so para natureza ''aplicacao_financeira''). Ex.: a aplicacao do BTG tem o Fundo de Reserva como origem.';

-- So a natureza `aplicacao_financeira` tem fundo de origem, e ninguem e' o
-- proprio fundo de origem.
alter table public.fundos
    drop constraint if exists fundos_fundo_origem_check;

alter table public.fundos
    add constraint fundos_fundo_origem_check check (
        (fundo_origem_id is null or natureza = 'aplicacao_financeira')
        and (fundo_origem_id is null or fundo_origem_id <> id)
    );

create index if not exists ix_fundos_fundo_origem
    on public.fundos (condominio_id, fundo_origem_id)
    where fundo_origem_id is not null;

-- ----------------------------------------------------------------------------
-- O COMENTARIO DA TABELA (o papel da natureza)
-- ----------------------------------------------------------------------------
comment on column public.fundos.natureza is
    'Natureza do fundo: ''principal'' e ''fundo'' sao contas na administradora (entram no saldo total e no balancete); ''aplicacao_financeira'' e'' dinheiro de um recurso guardado FORA da administradora (nao entra no saldo do balancete — ver fundos.fundo_origem_id).';
