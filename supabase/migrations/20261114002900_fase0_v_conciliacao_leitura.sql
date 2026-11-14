-- ============================================================================
-- MIGRATION 20261114002900 — FASE 1.3D: SUPERFICIES DE LEITURA DA
--                         CONCILIACAO (HISTORICO E PENDENCIAS)
-- ============================================================================
-- FINALIDADE (uma migration, uma finalidade):
--   dar ao modulo de Conciliacao do frontend DUAS superficies de leitura que
--   hoje nao existem: o historico das execucoes e o detalhe das pendencias.
--
-- POR QUE UMA MIGRATION (e nao um GRANT nas tabelas)
-- ----------------------------------------------
-- A arquitetura do projeto e' "o front nunca le tabela de detalhe": so
-- `v_*` agregadas e `fn_*`. As tabelas `conciliacoes_historico` e
-- `pendencias` NAO tem `GRANT SELECT` para `authenticated` (e nao devem
-- ter: a segunda tem colunas de identificacao — `unidade_id`,
-- `lancamento_id`, `documento_id`).
--
-- Sem uma superficie de leitura:
--   • o historico de conciliacao nao pode ser consultado (D3 do diagnostico);
--   • a pendencia nao pode ser TRANSICIONADA (a RPC
--     `fn_transicionar_pendencia` exige o `id`, e `v_pendencias_resumo` so
--     devolve contagem) (D4).
--
-- As duas views abaixo espelham o que ja existe:
--   • filtro de TENANT dentro da view (o RLS do dono nao se aplica);
--   • `security_barrier = true`;
--   • `observacao`/`titulo` (texto livre) apenas para o papel NOMINAL
--     (auditor / sindico / conselho_fiscal), como em `v_conciliacao`;
--   • `v_pendencias` respeita a mesma policy da tabela `pendencias`: o
--     LEITOR nao ve pendencia nenhuma.
--
-- Idempotencia: `create or replace view` + revoke/grant + `on conflict do
-- nothing` na lista de grants.
-- ============================================================================

-- ============================================================================
-- v_conciliacao_historico — uma linha por fundo e por execucao
-- ============================================================================
-- O historico e APPEND-ONLY (migration 02600): cada execucao da conciliacao
-- acrescenta linhas. Esta view NAO altera nada — ela expoe.
--
-- `responsavel` (o usuario que executou) e `observacao` (texto livre) ficam
-- restritos ao papel nominal, pelo mesmo motivo da `v_conciliacao`.
-- ============================================================================
create or replace view public.v_conciliacao_historico
with (security_barrier = true) as
select
    h.condominio_id,
    c.ano,
    c.mes,
    h.competencia_id,
    h.fundo_id,
    f.nome                                        as fundo_nome,
    h.status,
    h.fonte_extrato_id,
    h.fonte_balancete_id,
    h.saldo_inicial_extrato,
    h.creditos_extrato,
    h.debitos_extrato,
    h.saldo_final_extrato,
    h.saldo_inicial_balancete,
    h.creditos_balancete,
    h.debitos_balancete,
    h.saldo_final_balancete,
    h.diferenca_creditos,
    h.diferenca_debitos,
    h.diferenca_saldo_final,
    h.tolerancia,
    case when public.fn_e_membro(h.condominio_id, 'auditor')
          or public.fn_e_membro(h.condominio_id, 'sindico')
          or public.fn_e_membro(h.condominio_id, 'conselho_fiscal')
         then h.observacao
    end                                           as observacao,
    case when public.fn_e_membro(h.condominio_id, 'auditor')
          or public.fn_e_membro(h.condominio_id, 'sindico')
          or public.fn_e_membro(h.condominio_id, 'conselho_fiscal')
         then h.responsavel
    end                                           as responsavel,
    h.criado_em,
    h.txid
from public.conciliacoes_historico h
join public.competencias c on c.id = h.competencia_id
join public.fundos f       on f.id = h.fundo_id
where h.condominio_id in (select condominio_id from public.fn_condominios_do_usuario());

revoke all on public.v_conciliacao_historico from public, anon, authenticated;

grant select on public.v_conciliacao_historico to authenticated;

-- ============================================================================
-- v_pendencias — o detalhe necessario para TRANSICIONAR uma pendencia
-- ============================================================================
-- Colunas EXPOSTAS (deliberadamente nao expostas):
--   `unidade_id`, `lancamento_id`, `documento_id`, `duplicata_id`,
--   `importacao_id`, `staging_referencia` — sao identificacao de pessoa/
--   documento e NAO entram na view (a regra das views agregadas).
-- Colunas expostas: `id` (necessario para a RPC de transicao), `tipo`,
-- `origem`, `gravidade`, `status`, `titulo`, `resolucao`, a competencia e o
-- fundo, e as datas.
--
-- O LEITOR nao ve nada: a view repete a policy da tabela `pendencias`
-- (leitura por auditor / sindico / conselho_fiscal).
-- ============================================================================
create or replace view public.v_pendencias
with (security_barrier = true) as
select
    p.condominio_id,
    p.id,
    p.tipo,
    p.origem,
    p.gravidade,
    p.status,
    p.titulo,
    p.resolucao,
    p.competencia_id,
    p.fundo_id,
    p.criada_em,
    p.resolvida_em
from public.pendencias p
where p.condominio_id in (select condominio_id from public.fn_condominios_do_usuario())
  and (public.fn_e_membro(p.condominio_id, 'auditor')
    or public.fn_e_membro(p.condominio_id, 'sindico')
    or public.fn_e_membro(p.condominio_id, 'conselho_fiscal'));

revoke all on public.v_pendencias from public, anon, authenticated;

grant select on public.v_pendencias to authenticated;

-- A lista permitida (fonte unica do drift T42) acompanha os grants novos.
insert into public.config_grants_permitidos (
    schema_nome, objeto_nome, papel, privilegios, justificativa
)
values ('public', 'v_conciliacao_historico', 'authenticated', 'SELECT',
        'Historico de conciliacao por fundo e execucao (append-only), com a tolerancia aplicada e a correlacao por txid.')
on conflict (schema_nome, objeto_nome, papel, privilegios) do nothing;

insert into public.config_grants_permitidos (
    schema_nome, objeto_nome, papel, privilegios, justificativa
)
values ('public', 'v_pendencias', 'authenticated', 'SELECT',
        'Detalhe das pendencias do condominio (sem colunas de identificacao), para a transicao de auditor.')
on conflict (schema_nome, objeto_nome, papel, privilegios) do nothing;
