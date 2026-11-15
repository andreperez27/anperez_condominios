-- ============================================================================
-- MIGRATION 20261115003200 — ETAPA B: CAIXA LOCAL POR COMPETENCIA
-- ============================================================================
-- FINALIDADE (uma migration, uma finalidade):
--   registrar o controle do CAIXA LOCAL (o PDF "Conta Despesas Locais") por
--   competencia e expor o "A COMPROVAR" e a idade do adiantamento em aberto.
--
-- O QUE O CAIXA LOCAL E' (e o que NAO e')
-- -------------------------------------------
-- O caixa local NAO e' uma conta e NAO e' um fundo: e' o RASTREIO do
-- adiantamento e do reembolso do sindico. O dinheiro do caixa local esta na
-- CONTA CONDOMINIO (rubrica CAIXA_LOCAL, conta contabil 1723), e por isso:
--   • o caixa local NAO entra no saldo total dos fundos;
--   • as despesas locais sao PARTE das despesas do mes (conta 1723) e nunca
--     sao somadas por cima;
--   • a "remessa de reposicao" que aparece no extrato e' a contrapartida do
--     adiantamento — NAO e' despesa extra.
--
-- A TABELA ESPELHA O PDF (dado de ORIGEM, nao calculado)
-- ------------------------------------------------------
-- A coluna `saldo_final` e' o SALDO QUE VEM DO PDF, nao um calculo: e' o dado
-- de origem, e o CHECK abaixo garante que ele fecha com as outras tres
-- colunas do PDF (saldo anterior + creditos - debitos = saldo). Assim, um
-- erro de leitura do PDF ou de digitacao nao entra silenciosamente.
--
-- CONVENCAO DE SINAL (documentada, e NAO assumida pelo codigo)
-- ----------------------------------------------------------
-- A convencao adotada aqui e' a do PDF "Conta Despesas Locais":
--
--     saldo_final = saldo_anterior + creditos_remessas - debitos_despesas
--
--   • `creditos_remessas` (BRUTO): as entradas do mes — as remessas que o
--     sindico devolve/repoe no caixa local. Valor bruto, nunca liquido: a
--     devolucao do dinheiro ao condominio aparece como debito da conta
--     corrente no extrato, e nao como despesa.
--   • `debitos_despesas`: as despesas do mes JA BAIXADAS com NF (saidas do
--     caixa local).
--   • `saldo_anterior`: o saldo que veio do mes anterior (o que ficou em
--     aberto, aguardando NF).
--
-- O sinal do saldo NAO e' assumido: um saldo NEGATIVO (o caixa local em
-- defice) e' aceito pela tabela. A leitura de "quanto falta comprovar" usa
-- a convencao documentada ACIMA (saldo positivo = dinheiro em maos do
-- sindico, aguardando NF), mas essa leitura so pode ser CONFIRMADA com um
-- mes real que tenha adiantamento — por isso existe um teste MARCADO
-- (pendente) na bateria (teste 21): `T-PENDENTE-01`. Ele nao falha: ele
-- fica registrado como pendente ate o primeiro mes real com adiantamento.
--
-- A IDADE DO ADIANTAMENTO (campo DERIVADO, nunca digitado)
-- -------------------------------------------------------
-- `data_adiantamento_aberto_mais_antigo` e' um campo de RESUMO, DERIVADO
-- pelo futuro importador: a data da remessa datada mais antiga que ainda
-- nao foi coberta por despesas, em ordem cronologica. NINGUEM digita esse
-- valor a mao — enquanto o importador nao existir, ele fica NULL e a idade
-- simply nao e' mostrada. (A tabela de adiantamentos, uma linha por
-- reposicao, fica para quando o importador existir.)
--
-- ACESSO
-- ------
-- • Tabela: RLS ligada e forcada, revoke triplo, sem grant de leitura para
--   `authenticated` (o caminho de leitura do app e' a VIEW);
-- • View: `security_barrier = true`, filtro de tenant explicito, owner
--   `app_owner`, revoke triplo + grant ao `authenticated` + entrada na
--   lista de grants permitidos;
-- • O LEITOR pode ler a view: e' agregado por competencia, sem coluna de
--   unidade e sem celula pequena.
--
-- Idempotencia: `create table if not exists` + `drop policy if exists` +
-- `create policy` + `create or replace view` + revoke/grant + `on conflict
-- do nothing` na lista de grants.
-- ============================================================================

-- ============================================================================
-- TABELA
-- ============================================================================
create table if not exists public.caixa_local_competencia (
    id              uuid primary key default gen_random_uuid(),
    condominio_id   uuid not null references public.condominios(id) on delete cascade,
    competencia_id  uuid not null references public.competencias(id) on delete cascade,

    -- ===== ESPELHO DO PDF "Conta Despesas Locais" (dado de ORIGEM) =====
    saldo_anterior      numeric(14,2) not null check (saldo_anterior >= 0),
    creditos_remessas   numeric(14,2) not null check (creditos_remessas >= 0),
    debitos_despesas    numeric(14,2) not null check (debitos_despesas >= 0),
    -- O SALDO DO PDF (nao e' calculado: o CHECK abaixo e' que garante que ele
    -- fecha com as tres colunas acima).
    saldo_final         numeric(14,2) not null,

    -- A linha "SALDO CAIXA LOCAL EM DD/MM/YYYY" do BALANCETE (outra fonte,
    -- usada na conferencia). NULL enquanto o balancete nao foi importado.
    saldo_balancete     numeric(14,2),

    -- DERIVADO pelo importador (remessa datada mais antiga nao coberta por
    -- despesas). NUNCA digitado a mao.
    data_adiantamento_aberto_mais_antigo date,

    -- RASTREABILIDADE DA FONTE (o PDF de despesas locais)
    fonte_id        uuid null references public.fontes_importacao(id),
    linha_origem    int null,

    criado_em        timestamptz not null default now(),

    constraint caixa_local_competencia_unica unique (competencia_id),

    -- O PDF tem de fechar: saldo anterior + creditos - debitos = saldo.
    constraint caixa_local_equacao check (
        saldo_final = saldo_anterior + creditos_remessas - debitos_despesas
    )
);

comment on table public.caixa_local_competencia is
    'Conta Despesas Locais por competencia (espelho do PDF). O caixa local NAO e'' uma conta: nao entra no saldo total dos fundos. saldo_final e'' o saldo do PDF (dado de origem) e o CHECK garante o fechamento com saldo anterior + creditos - debitos.';

comment on column public.caixa_local_competencia.creditos_remessas is
    'Creditos do mes no caixa local (remessas do sindico). Valor BRUTO: a devolucao do dinheiro ao condominio aparece no extrato como debito da conta corrente e NAO e'' despesa.';

comment on column public.caixa_local_competencia.debitos_despesas is
    'Debitos do mes no caixa local: as despesas JA BAIXADAS com NF. Fazem parte das despesas do mes (conta 1723) e nunca sao somadas por cima.';

comment on column public.caixa_local_competencia.saldo_balancete is
    'Saldo do caixa local conforme a linha "SALDO CAIXA LOCAL EM DD/MM/YYYY" do balancete (fonte para conferencia).';

comment on column public.caixa_local_competencia.data_adiantamento_aberto_mais_antigo is
    'DERIVADO pelo importador: data da remessa datada mais antiga ainda nao coberta por despesas (ordem cronologica). NUNCA digitado a mao; NULL enquanto o importador nao existir.';

-- ============================================================================
-- RLS
-- ============================================================================
alter table public.caixa_local_competencia enable row level security;
alter table public.caixa_local_competencia force  row level security;

-- ============================================================================
-- POLICIES
-- ============================================================================
-- Leitura: quem tem vinculo com o condominio da propria linha.
drop policy if exists caixa_local_competencia_leitura on public.caixa_local_competencia;
create policy caixa_local_competencia_leitura
    on public.caixa_local_competencia
    for select
    to authenticated
    using (public.fn_acessa_condominio(condominio_id));

-- Escrita: o auditor (o importador escreve como papel proprio).
drop policy if exists caixa_local_competencia_escrita on public.caixa_local_competencia;
create policy caixa_local_competencia_escrita
    on public.caixa_local_competencia
    for all
    to authenticated
    using (public.fn_e_membro(condominio_id, 'auditor'))
    with check (public.fn_e_membro(condominio_id, 'auditor'));

-- ============================================================================
-- GRANTS — revoke triplo
-- ============================================================================
revoke all on public.caixa_local_competencia from public, anon, authenticated;

-- A VIEW que expoe esta tabela e' do `app_owner` (BYPASSRLS) e o acesso
-- dela NAO passa pelo RLS da tabela: o `app_owner` precisa do privilegio
-- de leitura (mesmo padrao de `serie_historica_resumo`).
grant select on public.caixa_local_competencia to app_owner;

-- (as tabelas novas usam `gen_random_uuid()`: nao ha sequencia nova
--  para revogar — e a revogacao de sequencias e' do bootstrap.)

-- ============================================================================
-- v_caixa_local — o que o painel mostra
-- ============================================================================
-- Uma linha por competencia, com:
--   • os numeros do PDF (saldo anterior, creditos, debitos, saldo);
--   • o saldo do balancete (conferencia);
--   • "a comprovar" (quanto esta em aberto esperando NF);
--   • a idade do adiantamento em aberto mais antigo.
create or replace view public.v_caixa_local
with (security_barrier = true) as
select
    cc.condominio_id,
    c.ano,
    c.mes,
    cc.competencia_id,
    cc.saldo_anterior,
    cc.creditos_remessas,
    cc.debitos_despesas,
    cc.saldo_final,
    cc.saldo_balancete,
    -- CONVENCAO DOCUMENTADA (ver o cabecalho da migration): saldo POSITIVO
    -- = dinheiro do condominio em maos do sindico, aguardando NF. Saldo zero
    -- = nada em aberto ("tudo comprovado").
    greatest(cc.saldo_final, 0)                      as a_comprovar,
    cc.data_adiantamento_aberto_mais_antigo,
    case
        when greatest(cc.saldo_final, 0) > 0
             and cc.data_adiantamento_aberto_mais_antigo is not null
        then (c.data_fim - cc.data_adiantamento_aberto_mais_antigo)
    end                                               as idade_adiantamento_dias,
    case
        when greatest(cc.saldo_final, 0) > 0
             and cc.data_adiantamento_aberto_mais_antigo is not null
        then (extract(year    from age(c.data_fim, cc.data_adiantamento_aberto_mais_antigo))::int * 12
              + extract(month   from age(c.data_fim, cc.data_adiantamento_aberto_mais_antigo))::int)
    end                                               as idade_adiantamento_meses
from public.caixa_local_competencia cc
join public.competencias c on c.id = cc.competencia_id
where cc.condominio_id in (select condominio_id from public.fn_condominios_do_usuario());

comment on view public.v_caixa_local is
    'Conta Despesas Locais por competencia: numeros do PDF, saldo do balancete, "a comprovar" (convencao: saldo positivo = em aberto esperando NF) e a idade do adiantamento em aberto mais antigo (campo derivado pelo importador).';

grant create on schema public to app_owner;

alter view public.v_caixa_local owner to app_owner;

revoke create on schema public from app_owner;

revoke all on public.v_caixa_local from public, anon, authenticated;

grant select on public.v_caixa_local to authenticated;

-- A lista permitida (fonte unica do drift T42) acompanha o grant novo.
insert into public.config_grants_permitidos (
    schema_nome, objeto_nome, papel, privilegios, justificativa
)
values ('public', 'v_caixa_local', 'authenticated', 'SELECT',
        'Caixa local por competencia: a comprovar e idade do adiantamento em aberto.')
on conflict (schema_nome, objeto_nome, papel, privilegios) do nothing;
