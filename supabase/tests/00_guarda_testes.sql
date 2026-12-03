-- ============================================================================
-- TRAVA DE AMBIENTE - primeira leitura da bateria
-- ============================================================================
-- Aborta ANTES de qualquer alteracao se:
--   (a) o banco nao for o ambiente exclusivo de testes (marcador ausente ou
--       diferente de 'anperez_testes'); ou
--   (b) existir qualquer linha fora dos condominios sinteticos A (1111...) e
--       B (9999...) e dos padroes de fixture.
-- Somente SELECTs. Nenhuma escrita, nenhuma limpeza, nenhum rollback aqui.
-- ============================================================================

select extensions.plan(1);

do $guarda$
declare
    v_marcador text;
    v_reais    bigint;
begin
    -- O marcador so existe no projeto de testes anperez_testes (migration
    -- 20261126000000 daquele projeto). Se faltar, o banco pode ser o de
    -- trabalho: recusa antes de tocar em qualquer coisa.
    if to_regclass('public.test_marcador_ambiente') is null then
        raise exception
            'TRAVA: bateria recusada - marcador de ambiente ausente. Rode somente no projeto anperez_testes, nunca no banco de trabalho.';
    end if;

    select valor into v_marcador
      from public.test_marcador_ambiente
     where nome = 'ambiente';

    if coalesce(v_marcador, '') <> 'anperez_testes' then
        raise exception
            'TRAVA: bateria recusada - marcador de ambiente invalido (%). Rode somente no projeto anperez_testes, nunca no banco de trabalho.',
            coalesce(v_marcador, 'ausente');
    end if;

    select
          (select count(*) from public.condominios
            where id not in ('11111111-1111-1111-1111-111111111111'::uuid, '99999999-9999-9999-9999-999999999999'::uuid,
         'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'::uuid,
         'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'::uuid,
         'cccccccc-cccc-4ccc-8ccc-ccccccccccc1'::uuid))
        + (select count(*) from public.competencias
            where condominio_id not in ('11111111-1111-1111-1111-111111111111'::uuid, '99999999-9999-9999-9999-999999999999'::uuid,
         'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'::uuid,
         'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'::uuid,
         'cccccccc-cccc-4ccc-8ccc-ccccccccccc1'::uuid))
        + (select count(*) from public.lancamentos
            where condominio_id not in ('11111111-1111-1111-1111-111111111111'::uuid, '99999999-9999-9999-9999-999999999999'::uuid,
         'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'::uuid,
         'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'::uuid,
         'cccccccc-cccc-4ccc-8ccc-ccccccccccc1'::uuid))
        + (select count(*) from public.documentos
            where condominio_id not in ('11111111-1111-1111-1111-111111111111'::uuid, '99999999-9999-9999-9999-999999999999'::uuid,
         'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'::uuid,
         'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'::uuid,
         'cccccccc-cccc-4ccc-8ccc-ccccccccccc1'::uuid))
        + (select count(*) from public.fontes_importacao
            where condominio_id not in ('11111111-1111-1111-1111-111111111111'::uuid, '99999999-9999-9999-9999-999999999999'::uuid,
         'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'::uuid,
         'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'::uuid,
         'cccccccc-cccc-4ccc-8ccc-ccccccccccc1'::uuid))
        + (select count(*) from public.serie_historica_resumo
            where condominio_id not in ('11111111-1111-1111-1111-111111111111'::uuid, '99999999-9999-9999-9999-999999999999'::uuid,
         'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'::uuid,
         'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'::uuid,
         'cccccccc-cccc-4ccc-8ccc-ccccccccccc1'::uuid))
        + (select count(*) from public.contas_origem
            where condominio_id not in ('11111111-1111-1111-1111-111111111111'::uuid, '99999999-9999-9999-9999-999999999999'::uuid,
         'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'::uuid,
         'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'::uuid,
         'cccccccc-cccc-4ccc-8ccc-ccccccccccc1'::uuid))
        + (select count(*) from public.unidades
            where condominio_id not in ('11111111-1111-1111-1111-111111111111'::uuid, '99999999-9999-9999-9999-999999999999'::uuid,
         'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'::uuid,
         'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'::uuid,
         'cccccccc-cccc-4ccc-8ccc-ccccccccccc1'::uuid))
        + (select count(*) from public.lancamento_rubrica r
             join public.lancamentos l on l.id = r.lancamento_id
            where l.condominio_id not in ('11111111-1111-1111-1111-111111111111'::uuid, '99999999-9999-9999-9999-999999999999'::uuid,
         'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'::uuid,
         'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'::uuid,
         'cccccccc-cccc-4ccc-8ccc-ccccccccccc1'::uuid))
      into v_reais;

    if v_reais > 0 then
        raise exception
            'TRAVA: bateria recusada - existem % linha(s) fora dos condominios de teste. Nunca rode no banco com dado real.', v_reais;
    end if;
end;
$guarda$;

select extensions.ok(true, 'trava de ambiente aprovada: somente anperez_testes e condominios sinteticos');
