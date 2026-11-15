-- ============================================================================
-- BOOTSTRAP DE TESTE — AMBIENTE LOCAL
-- Condomínio: "Residencial Quinta da Niágara" (Santo André/SP)
-- ============================================================================
-- ⚠️ ISTO NÃO É UMA MIGRATION.
--   • fica em `supabase/` (fora de `supabase/migrations/`) e NUNCA é aplicado
--     pelo `supabase db push` — é um passo manual do ambiente LOCAL;
--   • roda como o papel `postgres` (o dono do banco local);
--   • é IDEMPOTENTE: pode ser reaplicado quantas vezes for preciso.
--
-- O QUE ELE FAZ
-- -------------
--   1. nomeia o condomínio do seed como o condomínio de teste
--      ("Residencial Quinta da Niágara") e ajusta cidade/UF;
--   2. garante os 5 FUNDOS de negócio ativos, com rótulo acentuado;
--      a rubrica CAIXA_LOCAL (conta 1723) NÃO ganha fundo próprio;
--   3. garante as 72 UNIDADES (só os números de `config/unidades.yaml`);
--   4. garante a POLÍTICA DE VISIBILIDADE dos 4 papéis de negócio;
--   5. VINCULA OS DOIS USUÁRIOS de teste em `membros` (por e-mail).
--
-- POR QUE O CONDOMÍNIO DO SEED É REAPROVEITADO
-- ---------------------------------------------
-- O seed já traz o condomínio de configuração com o CATÁLOGO COMPLETO
-- (31 rubricas, 55 aliases, 19 contas de origem, 72 unidades e a política
-- de visibilidade). Criar um condomínio novo, vazio, deixaria o ambiente de
-- teste sem taxonomia — e o catálogo NÃO pode ser duplicado facilmente
-- (o índice único de `rubrica_aliases` é por rubrica, e a ponte entre as
-- três taxonomias é o que a conciliação usa).
-- Portanto o bootstrap TRANSFORMA o condomínio do seed no condomínio de
-- teste: é o mesmo id, com o nome, a cidade e os rótulos certos.
--
-- PARÂMETROS (obrigatórios — entram por `-v`, NUNCA ficam no arquivo)
-- ------------------------------------------------------------------
--   -v email_usuario_1=...   e-mail do usuário 1
--   -v papel_usuario_1=...   papel do usuário 1 no condomínio
--   -v email_usuario_2=...   e-mail do usuário 2
--   -v papel_usuario_2=...   papel do usuário 2 no condomínio
--
-- Os dois usuários de AUTH são criados no Studio local
-- (Authentication > Users). Este script só os VINCULA pelo e-mail.
--
-- USO
-- ---
--   docker cp supabase\bootstrap_teste.sql <container>:/tmp/bootstrap_teste.sql
--   docker exec <container> psql -U postgres -d postgres -v ON_ERROR_STOP=1 \
--       -v email_usuario_1=... -v papel_usuario_1=auditor \
--       -v email_usuario_2=... -v papel_usuario_2=leitor \
--       -f /tmp/bootstrap_teste.sql
--
-- ou, pelo atalho do repositório:
--   pwsh -File supabase\bootstrap\rodar_bootstrap_teste.ps1 `
--       -EmailUsuario1 ... -PapelUsuario1 auditor `
--       -EmailUsuario2 ... -PapelUsuario2 leitor
-- ============================================================================

\set ON_ERROR_STOP on

-- ---------------------------------------------------------------------------
-- 0. PARÂMETROS — todos obrigatórios
-- ---------------------------------------------------------------------------
\if :{?email_usuario_1}
\else
\echo 'ERRO: falta -v email_usuario_1=<e-mail do usuário 1>'
\quit
\endif
\if :{?papel_usuario_1}
\else
\echo 'ERRO: falta -v papel_usuario_1=<papel do usuário 1>'
\quit
\endif
\if :{?email_usuario_2}
\else
\echo 'ERRO: falta -v email_usuario_2=<e-mail do usuário 2>'
\quit
\endif
\if :{?papel_usuario_2}
\else
\echo 'ERRO: falta -v papel_usuario_2=<papel do usuário 2>'
\quit
\endif

-- Os parâmetros vão para GUCs de SESSÃO: o psql NÃO substitui variáveis
-- dentro de blocos dollar-quoted (`$$ ... $$`), então é assim que o SQL
-- consegue usá-los sem interpolar direto no arquivo.
--
-- A saída destes comandos é suprimida (`\o /dev/null`) para que a
-- conferência final seja o que aparece no console. Os `NOTICE` continuam
-- visíveis (eles vão para o stderr).
\o /dev/null
select set_config('anperez.email_usuario_1', :'email_usuario_1', false);
select set_config('anperez.papel_usuario_1', :'papel_usuario_1', false);
select set_config('anperez.email_usuario_2', :'email_usuario_2', false);
select set_config('anperez.papel_usuario_2', :'papel_usuario_2', false);
-- (a saida dos blocos DO abaixo tambem fica suprimida; o `\o` volta no fim)

-- ---------------------------------------------------------------------------
-- 1. CONDOMÍNIO
-- ---------------------------------------------------------------------------
-- O `cnpj` é zerado de propósito: o CNPJ real do condomínio não entra no
-- ambiente de teste nem no Git (o repositório é público). O endereço é o
-- do seed (fictício).
do $bloco$
declare
    v_cond uuid := '11111111-1111-1111-1111-111111111111';
begin
    insert into public.condominios (id, nome, cnpj, endereco, cidade, uf, ativo)
    values (
        v_cond,
        'Residencial Quinta da Niágara',
        null,
        'Rua de Teste, 123',
        'Santo André',
        'SP',
        true
    )
    on conflict (id) do nothing;

    update public.condominios
       set nome          = 'Residencial Quinta da Niágara',
           cnpj          = null,
           endereco      = 'Rua de Teste, 123',
           cidade        = 'Santo André',
           uf            = 'SP',
           ativo         = true,
           atualizado_em = now()
     where id = v_cond;

    -- O gatilho `trg_inicializa_visibilidade` (migration 03010) semeia a
    -- política do condomínio no INSERT. Se o condomínio já existia (caso do
    -- seed), a política pode faltar — o bloco 4 garante.
end
$bloco$;

-- ---------------------------------------------------------------------------
-- 2. FUNDOS
-- ---------------------------------------------------------------------------
-- Os 5 fundos de negócio do condomínio (o código é a chave; o id é o do
-- seed, para que as rubricas continuem apontando para o mesmo fundo).
--
-- A rubrica CAIXA_LOCAL (conta contábil 1723) NÃO tem fundo próprio: o caixa
-- local é o RASTREIO do adiantamento do síndico, não uma conta — o dinheiro
-- dele está na CONTA CONDOMÍNIO. Por isso não existe (e não pode existir) um
-- fundo "CAIXA LOCAL": o bloco de conferência abaixo falha se um existir.
do $bloco$
declare
    v_cond uuid := '11111111-1111-1111-1111-111111111111';
begin
    insert into public.fundos (
        id, condominio_id, codigo, nome, natureza, prefixo_conta, ativo
    )
    values
        ('21111111-1111-1111-1111-111111111101', v_cond, 'CC',   'Conta Condomínio',      'principal',          '1',  true),
        ('21111111-1111-1111-1111-111111111102', v_cond, 'BENF', 'Conta Benfeitorias',    'fundo',              '2',  true),
        ('21111111-1111-1111-1111-111111111103', v_cond, 'FR',   'Fundo de Reserva',      'fundo',              '3',  true),
        ('21111111-1111-1111-1111-111111111104', v_cond, 'PINT', 'Manutenção de Pintura', 'fundo',              '15', true),
        ('21111111-1111-1111-1111-111111111105', v_cond, 'SAL',  'Salão de Festas',       'fundo',              '19', true)
    on conflict do nothing;

    -- Rótulo e estado dos 5 fundos de negócio.
    update public.fundos set nome = 'Conta Condomínio',      ativo = true where condominio_id = v_cond and codigo = 'CC';
    update public.fundos set nome = 'Conta Benfeitorias',    ativo = true where condominio_id = v_cond and codigo = 'BENF';
    update public.fundos set nome = 'Fundo de Reserva',      ativo = true where condominio_id = v_cond and codigo = 'FR';
    update public.fundos set nome = 'Manutenção de Pintura', ativo = true where condominio_id = v_cond and codigo = 'PINT';
    update public.fundos set nome = 'Salão de Festas',       ativo = true where condominio_id = v_cond and codigo = 'SAL';

    -- O PORTA AUTOMÁTICA fica ATIVO (o painel precisa bater com o SALDO FINAL
    -- em todos os meses: onde o documento traz a linha da PA, ela entra no
    -- total quando tiver valor). O card dela segue a regra de exibição:
    -- só aparece se tiver saldo anterior, credito, debito ou saldo final
    -- diferentes de zero.
    update public.fundos
       set ativo = true
     where condominio_id = v_cond
       and codigo = 'PA';

    -- A APLICAÇÃO FINANCEIRA (o dinheiro do Fundo de Reserva guardado FORA da
    -- administradora, na conta de investimento administrada pelo síndico) volta a ser
    -- ATIVA e fica LIGADA ao seu fundo de origem (o Fundo de Reserva).
    --
    -- Ela NÃO entra no saldo do balancete: a soma dos fundos da administradora
    -- (incluindo a Porta Automática) continua igual à linha 'SALDO FINAL'. No
    -- painel, ela aparece SEPARADA
    -- ("Aplicações") e o "Fundo de Reserva total" é a conta da administradora + ela.
    update public.fundos f
       set nome             = 'Aplicação Financeira',
           ativo            = true,
           fundo_origem_id  = (
                   select id from public.fundos
                    where condominio_id = v_cond and codigo = 'FR')
     where f.condominio_id = v_cond
       and f.codigo = 'APL';

    -- A RUBRICA DE RENDIMENTO DA APLICAÇÃO volta para o fundo da aplicação
    -- (é o rendimento DO INVESTIMENTO, não da conta corrente): o rendimento
    -- fica dentro da aplicação, e a aplicação é a conta do recurso.
    update public.rubricas r
       set fundo_padrao = (
               select id from public.fundos
                where condominio_id = v_cond and codigo = 'APL')
     where r.condominio_id = v_cond
       and r.codigo = 'RENDIMENTO_APLICACAO';

    -- REGRA DE NEGÓCIO (verificada, não apenas documentada): a rubrica
    -- CAIXA_LOCAL / conta 1723 não pode ter fundo próprio.
    if exists (
        select 1
          from public.fundos
         where condominio_id = v_cond
           and (upper(codigo) like '%CAIXA%' or upper(nome) like '%CAIXA LOCAL%')
    ) then
        raise exception
            'a rubrica CAIXA_LOCAL (conta 1723) não pode ter fundo próprio: o caixa local é o rastreio do adiantamento do síndico, não uma conta';
    end if;

    -- E nenhuma rubrica pode ficar apontando para um fundo inativo.
    if exists (
        select 1
          from public.rubricas r
          join public.fundos f on f.id = r.fundo_padrao
         where r.condominio_id = v_cond
           and f.ativo = false
    ) then
        raise exception
            'existe rubrica apontando para fundo inativo: a classificação por fundo ficaria inconsistente';
    end if;
end
$bloco$;

-- ---------------------------------------------------------------------------
-- 3. UNIDADES — 72, só os números da lista oficial
-- ---------------------------------------------------------------------------
-- Números de `config/unidades.yaml` (18 andares x 4). Sem nome de morador:
-- a coluna `descricao` fica VAZIA de propósito (a chave de privacidade é o
-- par unidade + situação financeira).
do $bloco$
declare
    v_cond uuid := '11111111-1111-1111-1111-111111111111';
    v_qtd  integer;
begin
    insert into public.unidades (condominio_id, numero, andar, posicao, descricao, ativa)
    select v_cond,
           n::text,
           (n / 10)::smallint,
           (n % 10)::smallint,
           null,
           true
      from (values (11), (12), (13), (14),
                   (21), (22), (23), (24),
                   (31), (32), (33), (34),
                   (41), (42), (43), (44),
                   (51), (52), (53), (54),
                   (61), (62), (63), (64),
                   (71), (72), (73), (74),
                   (81), (82), (83), (84),
                   (91), (92), (93), (94),
                   (101), (102), (103), (104),
                   (111), (112), (113), (114),
                   (121), (122), (123), (124),
                   (131), (132), (133), (134),
                   (141), (142), (143), (144),
                   (151), (152), (153), (154),
                   (161), (162), (163), (164),
                   (171), (172), (173), (174),
                   (181), (182), (183), (184)
           ) as u(n)
    on conflict do nothing;

    -- Nenhuma descrição (nenhum nome) no ambiente de teste.
    update public.unidades
       set descricao = null
     where condominio_id = v_cond
       and descricao is not null;

    select count(*)
      into v_qtd
      from public.unidades
     where condominio_id = v_cond
       and ativa;

    if v_qtd <> 72 then
        raise exception 'esperava 72 unidades ativas, encontrei %', v_qtd;
    end if;
end
$bloco$;

-- ---------------------------------------------------------------------------
-- 4. POLÍTICA DE VISIBILIDADE (os 4 papéis de negócio)
-- ---------------------------------------------------------------------------
-- Mesma linha de base do gatilho da migration 03010: o leitor fica na
-- granularidade 'fundo' com limiar 5; auditor, síndico e conselho_fiscal veem
-- por 'unidade'. Sem essa linha, o painel RECUSA o acesso (fail-closed).
do $bloco$
declare
    v_cond uuid := '11111111-1111-1111-1111-111111111111';
begin
    insert into public.config_visibilidade (
        condominio_id, papel, granularidade_max, limiar_minimo_unidades, bloqueia_unidade
    )
    select v_cond, p.papel, p.granularidade_max, p.limiar_minimo_unidades, p.bloqueia_unidade
      from (values ('auditor'::public.papel_membro, 'unidade'::text, 0::integer, false),
                   ('leitor'::public.papel_membro, 'fundo'::text, 5::integer, true),
                   ('sindico'::public.papel_membro, 'unidade'::text, 1::integer, false),
                   ('conselho_fiscal'::public.papel_membro, 'unidade'::text, 1::integer, false)
           ) as p(papel, granularidade_max, limiar_minimo_unidades, bloqueia_unidade)
    on conflict (condominio_id, papel) do nothing;
end
$bloco$;

-- ---------------------------------------------------------------------------
-- 4b. CATÁLOGO DE DOCUMENTOS ESPERADOS (por condomínio)
-- ---------------------------------------------------------------------------
-- São LINHAS de um catálogo (configuração), não valores fixos no código: um
-- tipo novo é uma linha nova, sem migration. O checklist de "Pendências e
-- cobertura" cruza este catálogo com os arquivos que existem em
-- `fontes_importacao` — o que não chegou aparece como "não recebido".
--
--   • `extrato_aplicacao` é o extrato da conta de investimento do Fundo de
--     Reserva (administrada pelo síndico): não aparece no extrato nem no
--     balancete da administradora, então a falta dele é PENDÊNCIA DE AUDITORIA.
insert into public.config_documentos_esperados (
    condominio_id, tipo, nome, fonte, layouts_aceitos, ordem, pendencia_auditor
)
values
    ('11111111-1111-1111-1111-111111111111', 'extrato',           'Extrato da conta corrente',        'extrato',    array['extrato_v1','extrato_v2','extrato_v3','extrato_xlsx_v1'], 10, false),
    ('11111111-1111-1111-1111-111111111111', 'balancete',         'Balancete mensal',                  'balancete',  array['balancete_v1'],                                   20, false),
    ('11111111-1111-1111-1111-111111111111', 'despesas_locais',   'Conta de despesas locais',          'caixa_local',array['caixa_local_v1'],                                 30, false),
    ('11111111-1111-1111-1111-111111111111', 'extrato_aplicacao', 'Extrato da conta de investimento',  'extrato',    array['extrato_aplicacao_v1'],                             40, true)
on conflict (condominio_id, tipo) do update
    set nome             = excluded.nome,
        fonte            = excluded.fonte,
        layouts_aceitos   = excluded.layouts_aceitos,
        ordem             = excluded.ordem,
        pendencia_auditor = excluded.pendencia_auditor,
        ativo             = true;

-- ---------------------------------------------------------------------------
-- 5. USUÁRIOS DE TESTE — vínculo por e-mail
-- ---------------------------------------------------------------------------
-- Os usuários de AUTH são criados no Studio local. Aqui o script:
--   • acha o usuário em `auth.users` pelo e-mail;
--   • garante o `perfis` (dados de apresentação);
--   • cria/renova o vínculo em `membros`, com a FINALIDADE preenchida
--     (base da minimização LGPD: para que o acesso existe).
--
-- Se o usuário ainda não existir no Studio, o script AVISA (notice) e segue:
-- basta criar o usuário e rodar o bootstrap de novo.
do $bloco$
declare
    v_cond       uuid := '11111111-1111-1111-1111-111111111111';
    v_email1     text := current_setting('anperez.email_usuario_1');
    v_email2     text := current_setting('anperez.email_usuario_2');
    v_papel1     public.papel_membro := current_setting('anperez.papel_usuario_1')::public.papel_membro;
    v_papel2     public.papel_membro := current_setting('anperez.papel_usuario_2')::public.papel_membro;
    v_uid        uuid;
    v_email_real text;
    v_perfil     uuid;
begin
    -- Sanidade dos parâmetros.
    if btrim(coalesce(v_email1, '')) = '' or btrim(coalesce(v_email2, '')) = '' then
        raise exception 'os e-mails dos usuários não podem ser vazios';
    end if;
    if lower(v_email1) = lower(v_email2) then
        raise exception 'os dois usuários de teste devem ser diferentes';
    end if;
    if v_papel1 = 'admin_plataforma' or v_papel2 = 'admin_plataforma' then
        raise exception 'admin_plataforma é um papel de PLATAFORMA (não de condomínio)';
    end if;

    ------------------------------------------------------------------
    -- USUÁRIO 1
    ------------------------------------------------------------------
    select u.id, u.email
      into v_uid, v_email_real
      from auth.users u
     where lower(u.email) = lower(v_email1);

    if v_uid is null then
        raise notice 'AVISO: usuário % ainda não existe em auth.users (crie no Studio e rode o bootstrap de novo)', v_email1;
    else
        insert into public.perfis (id, nome, email)
        values (v_uid, 'Usuário de teste 1 (' || v_papel1::text || ')', v_email_real)
        on conflict do nothing;

        select id into v_perfil from public.perfis where id = v_uid;

        insert into public.membros (
            condominio_id, perfil_id, papel, finalidade, ativo, aceitou_em
        )
        values (
            v_cond,
            v_perfil,
            v_papel1,
            'Auditoria da contabilidade e prestação de contas do condomínio',
            true,
            now()
        )
        on conflict (condominio_id, perfil_id, papel) do update
            set ativo      = true,
                finalidade = excluded.finalidade,
                aceitou_em  = coalesce(public.membros.aceitou_em, excluded.aceitou_em);
    end if;

    ------------------------------------------------------------------
    -- USUÁRIO 2
    ------------------------------------------------------------------
    v_uid := null;

    select u.id, u.email
      into v_uid, v_email_real
      from auth.users u
     where lower(u.email) = lower(v_email2);

    if v_uid is null then
        raise notice 'AVISO: usuário % ainda não existe em auth.users (crie no Studio e rode o bootstrap de novo)', v_email2;
    else
        insert into public.perfis (id, nome, email)
        values (v_uid, 'Usuário de teste 2 (' || v_papel2::text || ')', v_email_real)
        on conflict do nothing;

        select id into v_perfil from public.perfis where id = v_uid;

        insert into public.membros (
            condominio_id, perfil_id, papel, finalidade, ativo, aceitou_em
        )
        values (
            v_cond,
            v_perfil,
            v_papel2,
            'Consulta dos dados financeiros do condomínio (papel ' || v_papel2::text || ')',
            true,
            now()
        )
        on conflict (condominio_id, perfil_id, papel) do update
            set ativo      = true,
                finalidade = excluded.finalidade,
                aceitou_em  = coalesce(public.membros.aceitou_em, excluded.aceitou_em);
    end if;
end
$bloco$;

-- ---------------------------------------------------------------------------
-- 6. CONFERÊNCIA FINAL
-- ---------------------------------------------------------------------------
\o
\echo ''
\echo '=== bootstrap de teste: conferência ==='

-- Diagnóstico: o catálogo (rubricas/contas de origem) vem do seed. Se ele
-- estiver vazio, o seed não foi aplicado e o ambiente fica sem taxonomia
-- (o painel volta vazio, sem erro).
do $bloco$
declare
    v_rubricas integer;
    v_contas   integer;
begin
    select count(*) into v_rubricas from public.rubricas
     where condominio_id = '11111111-1111-1111-1111-111111111111';
    select count(*) into v_contas from public.contas_origem
     where condominio_id = '11111111-1111-1111-1111-111111111111';

    if v_rubricas = 0 or v_contas = 0 then
        raise notice
            'AVISO: catalogo vazio (rubricas: %, contas de origem: %) — rode `supabase db reset` para aplicar o seed antes do bootstrap',
            v_rubricas, v_contas;
    end if;
end
$bloco$;

select c.nome       as condominio,
       c.cidade     as cidade,
       c.uf         as uf,
       (select count(*)::int from public.unidades u
         where u.condominio_id = c.id and u.ativa) as unidades,
       (select count(*)::int from public.fundos f
         where f.condominio_id = c.id and f.ativo)  as fundos_ativos,
       (select count(*)::int from public.membros m
         where m.condominio_id = c.id and m.ativo)  as membros,
       (select count(*)::int from public.config_visibilidade cv
         where cv.condominio_id = c.id)              as politicas
  from public.condominios c
 where c.id = '11111111-1111-1111-1111-111111111111';

select f.codigo,
       f.nome,
       f.natureza,
       f.ativo
  from public.fundos f
 where f.condominio_id = '11111111-1111-1111-1111-111111111111'
 order by f.ativo desc, f.codigo;

select u.email, m.papel, m.finalidade
  from public.membros m
  join public.perfis p on p.id = m.perfil_id
  join auth.users u     on u.id = p.id
 where m.condominio_id = '11111111-1111-1111-1111-111111111111'
 order by m.papel;

\echo ''
\echo 'Bootstrap concluído. Entre no app com cada usuário e confira o que o papel permite.'
-- ============================================================================
-- FIM DO BOOTSTRAP DE TESTE
-- ============================================================================
