# -*- coding: utf-8 -*-
"""Robustez da compilacao e analise progressiva (E6.7.1-B).

Dados SINTETICOS, transacao sempre revertida. Nenhum documento real de
outubro/2026 e' utilizado.
"""

from __future__ import annotations

from types import SimpleNamespace
from uuid import uuid4

import pytest
from psycopg2.extras import Json

from scripts.importador.integracao_staging import (
    Competencia,
    DocumentoProcessado,
    ItemProcessado,
    gravar_plano,
    planejar,
    resolver_importacao,
)

LOCAL = {
    "host": "127.0.0.1",
    "port": 54322,
    "user": "postgres",
    "password": "postgres",
    "dbname": "postgres",
    "connect_timeout": 3,
}


@pytest.fixture
def ctx():
    psycopg2 = pytest.importorskip("psycopg2")
    try:
        conn = psycopg2.connect(**LOCAL)
    except Exception:  # pragma: no cover
        pytest.skip("Supabase Local indisponivel")
    conn.autocommit = False
    cur = conn.cursor()
    try:
        perfil = str(uuid4())
        cur.execute(
            "insert into auth.users (id, email) values (%s, 'robustez@example.invalid')",
            (perfil,),
        )
        cur.execute(
            "insert into public.perfis (id, nome, email)"
            " values (%s, 'ROBUSTEZ', 'robustez@example.invalid')",
            (perfil,),
        )
        ids = {}
        for sigla in ("A", "B"):
            cur.execute(
                "insert into public.condominios (nome) values (%s) returning id",
                (f"COND ROBUSTEZ {sigla}",),
            )
            ids[sigla] = str(cur.fetchone()[0])
            cur.execute(
                "insert into public.membros (condominio_id, perfil_id, papel, ativo)"
                " values (%s, %s, 'auditor', true)",
                (ids[sigla], perfil),
            )
            cur.execute(
                "insert into public.config_documentos_esperados (condominio_id, tipo,"
                " nome, fonte, layouts_aceitos, ordem, pendencia_auditor, ativo,"
                " extensoes_aceitas)"
                " values (%s, 'extrato', 'EXTRATO', 'extrato', ARRAY['teste'], 1,"
                " true, true, ARRAY['xlsx'])",
                (ids[sigla],),
            )
            cur.execute(
                "insert into public.competencias (condominio_id, ano, mes, data_inicio, data_fim)"
                " values (%s, 2026, 10, '2026-10-01', '2026-10-31') returning id",
                (ids[sigla],),
            )
            ids[f"comp{sigla}"] = str(cur.fetchone()[0])

        cond = ids["A"]
        comp_id = ids["compA"]
        cur.execute(
            "insert into public.fundos (condominio_id, codigo, nome, natureza, ativo)"
            " values (%s, 'F-CAIXA', 'CAIXA', 'principal', true) returning id",
            (cond,),
        )
        fundo = str(cur.fetchone()[0])
        cur.execute(
            "insert into public.fundos (condominio_id, codigo, nome, natureza, ativo)"
            " values (%s, 'F-APLIC', 'APLIC', 'aplicacao_financeira', true) returning id",
            (cond,),
        )
        aplicacao = str(cur.fetchone()[0])
        cur.execute(
            "insert into public.rubricas (condominio_id, codigo, nome, natureza, fundo_padrao, ativo)"
            " values (%s, 'R-TESTE', 'RUBRICA', 'receita', %s, true) returning id",
            (cond, fundo),
        )
        rubrica = str(cur.fetchone()[0])
        cur.execute(
            "insert into public.contas_origem (condominio_id, codigo, descricao_origem,"
            " fundo_id, rubrica_id, status, nome_padronizado, tipo_conta, ativo)"
            " values (%s, '1.1.01', 'CONTA', %s, %s, 'confirmada', 'CONTA', 'caixa_local', true)",
            (cond, fundo, rubrica),
        )
        cur.execute(
            "insert into public.fontes_importacao (condominio_id, fonte, nome_arquivo,"
            " caminho_relativo, hash_sha256, tamanho_bytes, layout, competencia_id, status,"
            " tipo_envio)"
            " values (%s, 'extrato', 'extrato.xlsx', 'extrato.xlsx', %s, 1, 'teste', %s,"
            " 'recebido', 'extrato')"
            " returning id",
            (cond, str(uuid4()).replace("-", "")[:64], comp_id),
        )
        fonte = str(cur.fetchone()[0])
        cur.execute(
            "insert into public.processamento_documentos (condominio_id, fonte_id,"
            " competencia_id, tipo_documento, hash_sha256, parser_versao)"
            " values (%s, %s, %s, 'extrato', %s, 'teste') returning id",
            (cond, fonte, comp_id, str(uuid4()).replace("-", "")[:64]),
        )
        proc = str(cur.fetchone()[0])
        cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (perfil,))

        doc = DocumentoProcessado(
            id=proc, condominio_id=cond, fonte_id=fonte, competencia_id=comp_id,
            tipo_documento="extrato", hash_sha256="d" * 64, parser_versao="teste",
        )
        comp = Competencia(id=comp_id, condominio_id=cond, ano=2026, mes=10)

        def novo_item(ordem, classificacao="reconhecido", com_fundo=True):
            iid = str(uuid4())
            cur.execute(
                "insert into public.processamento_itens (id, processamento_id,"
                " condominio_id, ordem, linha_origem, classificacao, codigo_conta,"
                " descricao_origem, fundo_sugerido_id, rubrica_sugerida_id, confianca, dados)"
                " values (%s,%s,%s,%s,%s,%s,'1.1.01','CONTA',%s,%s,1,%s)",
                (
                    iid, proc, cond, ordem, ordem + 1, classificacao,
                    fundo if com_fundo else None, rubrica if com_fundo else None,
                    Json({
                        "data_lancamento": f"{5+ordem:02d}/10/2026",
                        "historico": f"ITEM {ordem}", "documento": f"DOC-{ordem}",
                        "debito": 0, "credito": 100.0 + ordem,
                    }),
                ),
            )
            return ItemProcessado(
                id=iid, condominio_id=cond, ordem=ordem, classificacao=classificacao,
                dados={
                    "data_lancamento": f"{5+ordem:02d}/10/2026",
                    "historico": f"ITEM {ordem}", "documento": f"DOC-{ordem}",
                    "debito": 0, "credito": 100.0 + ordem,
                },
                linha_origem=ordem + 1, codigo_conta="1.1.01", descricao_origem="CONTA",
                fundo_sugerido_id=fundo if com_fundo else None,
                rubrica_sugerida_id=rubrica if com_fundo else None, confianca=1.0,
            )

        def aprovar(ordem=0, classificacao="reconhecido", com_fundo=True):
            item = novo_item(ordem, classificacao, com_fundo)
            imp = resolver_importacao(cur, doc, comp)
            plano = planejar(doc, comp, imp, [item])
            if not plano.promoviveis:
                return None
            gravar_plano(cur, plano)
            cur.execute(
                "select id::text from staging_lancamentos where processamento_item_id=%s",
                (item.id,),
            )
            sid = str(cur.fetchone()[0])
            decisoes = {sid: "aprovar"} if classificacao == "inferido" else {}
            cur.execute(
                "select * from fn_aprovar_staging(%s::uuid,%s::uuid[],%s::jsonb)",
                (imp, [sid], Json(decisoes)),
            )
            return sid

        def item_estruturado(tipo, dados, fonte_enum="balancete"):
            cur.execute(
                "insert into fontes_importacao (condominio_id, fonte, nome_arquivo,"
                " caminho_relativo, hash_sha256, tamanho_bytes, layout, competencia_id, status)"
                " values (%s,%s,'sint','sint',%s,1,'teste',%s,'recebido') returning id",
                (cond, fonte_enum, str(uuid4()).replace("-", "")[:64], comp_id),
            )
            fid = str(cur.fetchone()[0])
            cur.execute(
                "insert into processamento_documentos (condominio_id, fonte_id,"
                " competencia_id, tipo_documento, hash_sha256, parser_versao, status)"
                " values (%s,%s,%s,%s,%s,'estrut','processado') returning id",
                (cond, fid, comp_id, tipo, str(uuid4()).replace("-", "")[:64]),
            )
            pid = str(cur.fetchone()[0])
            cur.execute(
                "insert into processamento_itens (processamento_id, condominio_id,"
                " ordem, linha_origem, classificacao, dados)"
                " values (%s,%s,0,1,'inferido',%s)",
                (pid, cond, Json(dados)),
            )
            return fid

        def compilar(competencia_id=None):
            cur.execute(
                "select fn_compilar_competencia(%s::uuid)", (competencia_id or comp_id,)
            )
            return cur.fetchone()[0]

        def status(competencia_id=None):
            cur.execute(
                "select fn_status_compilacao(%s::uuid)", (competencia_id or comp_id,)
            )
            return cur.fetchone()[0]

        def fingerprint(competencia_id=None):
            cur.execute(
                "select fn_fingerprint_competencia(%s::uuid)", (competencia_id or comp_id,)
            )
            return cur.fetchone()[0]

        def contar(tabela, where="true", params=()):
            cur.execute(f"select count(*) from public.{tabela} where {where}", params)
            return cur.fetchone()[0]

        def executar(sql, params=()):
            cur.execute(sql, params)
            return cur.fetchone()

        yield SimpleNamespace(
            conn=conn, cur=cur, cond=cond, cond_b=ids["B"], comp_id=comp_id,
            comp_b=ids["compB"], fundo=fundo, aplicacao=aplicacao, rubrica=rubrica,
            fonte=fonte, doc=doc, comp=comp, aprovar=aprovar,
            item_estruturado=item_estruturado, compilar=compilar, status=status,
            fingerprint=fingerprint, contar=contar, executar=executar, perfil=perfil,
        )
    finally:
        conn.rollback()
        conn.close()


def test_01_nova_aprovacao(ctx):
    ctx.aprovar(0)
    ctx.compilar()
    fp1 = ctx.fingerprint()
    ctx.aprovar(1)
    assert ctx.fingerprint() != fp1
    assert ctx.status()["requer_recompilacao"] is True


def test_02_rejeicao_apos_aprovacao(ctx):
    ctx.aprovar(0)
    r = ctx.compilar()
    sid = ctx.executar("select id::text from staging_lancamentos limit 1")[0]
    ctx.cur.execute("update staging_lancamentos set status='rejeitado' where id=%s", (sid,))
    assert ctx.status()["requer_recompilacao"] is True
    r2 = ctx.compilar()
    assert r2["lancamentos_compilados"] == 0


def test_03_reclassificacao(ctx):
    ctx.aprovar(0)
    ctx.compilar()
    ctx.cur.execute(
        "update lancamento_rubrica set status='confirmada' where lancamento_id in"
        " (select id from lancamentos where condominio_id=%s)",
        (ctx.cond,),
    )
    assert ctx.status()["requer_recompilacao"] is True


def test_04_mudanca_de_fundo(ctx):
    ctx.aprovar(0)
    ctx.compilar()
    ctx.cur.execute(
        "update lancamentos set fundo_id=%s where condominio_id=%s",
        (ctx.aplicacao, ctx.cond),
    )
    assert ctx.status()["requer_recompilacao"] is True


def test_05_mudanca_de_rubrica(ctx):
    ctx.aprovar(0)
    ctx.compilar()
    ctx.cur.execute(
        "insert into rubricas (condominio_id, codigo, nome, natureza, ativo)"
        " values (%s, 'R-OUTRA', 'OUTRA', 'despesa', true) returning id",
        (ctx.cond,),
    )
    nova = str(ctx.cur.fetchone()[0])
    ctx.cur.execute(
        "update lancamento_rubrica set rubrica_id=%s where lancamento_id in"
        " (select id from lancamentos where condominio_id=%s)",
        (nova, ctx.cond),
    )
    assert ctx.status()["requer_recompilacao"] is True


def test_06_alteracao_de_competencia(ctx):
    ctx.aprovar(0)
    ctx.compilar()
    ctx.cur.execute(
        "update staging_lancamentos set competencia_mes=11 where condominio_id=%s",
        (ctx.cond,),
    )
    assert ctx.status()["requer_recompilacao"] is True


def test_07_alteracao_de_dados_de_origem(ctx):
    ctx.aprovar(0)
    ctx.compilar()
    ctx.cur.execute(
        "update staging_lancamentos set dados_origem = dados_origem || %s::jsonb"
        " where condominio_id=%s",
        (Json({"revisado": True}), ctx.cond),
    )
    assert ctx.status()["requer_recompilacao"] is True


def test_08_exclusao_de_lancamento(ctx):
    ctx.aprovar(0)
    ctx.compilar()
    assert ctx.contar("serie_historica_resumo", "condominio_id=%s", (ctx.cond,)) >= 1
    ctx.cur.execute("delete from lancamentos where condominio_id=%s", (ctx.cond,))
    assert ctx.status()["requer_recompilacao"] is True
    ctx.compilar()
    assert ctx.contar(
        "serie_historica_resumo",
        "condominio_id=%s and geracao_id is not null", (ctx.cond,),
    ) == 0


def test_09_documento_complementar(ctx):
    ctx.aprovar(0)
    ctx.compilar()
    fp = ctx.fingerprint()
    ctx.item_estruturado(
        "balancete",
        {"secao": "receitas_ordinarias", "categoria": "TAXA", "natureza": "credito", "valor": 50.0},
    )
    assert ctx.fingerprint() != fp
    r = ctx.compilar()
    assert r["composicao_linhas"] == 1


def test_10_fingerprint_estavel(ctx):
    ctx.aprovar(0)
    fp1 = ctx.fingerprint()
    fp2 = ctx.fingerprint()
    assert fp1 == fp2 and len(fp1) == 64


def test_11_recompilacao_substitui_obsoletos(ctx):
    ctx.aprovar(0)
    ctx.compilar()
    ctx.cur.execute(
        "delete from processamento_itens where processamento_id=%s", (ctx.doc.id,)
    )
    ctx.cur.execute("delete from lancamentos where condominio_id=%s", (ctx.cond,))
    r = ctx.compilar()
    assert r["serie_linhas"] == 0
    assert ctx.contar("compilacao_execucoes", "competencia_id=%s", (ctx.comp_id,)) == 2


def test_12_preservacao_de_registro_legado(ctx):
    ctx.cur.execute(
        "insert into serie_historica_resumo (condominio_id, ano, mes, bloco,"
        " rubrica_alias, saldo, fonte_id, linha_origem)"
        " values (%s,2026,10,'conta','LEGADO',7,%s,0)",
        (ctx.cond, ctx.fonte),
    )
    ctx.aprovar(0)
    ctx.compilar()
    assert ctx.contar(
        "serie_historica_resumo",
        "condominio_id=%s and rubrica_alias='LEGADO'", (ctx.cond,),
    ) == 1


def test_13_concorrencia_de_compilacoes(ctx):
    import psycopg2

    ctx.aprovar(0)
    # Outra transacao segura a MESMA chave de lock usada pela RPC.
    second = psycopg2.connect(**LOCAL)
    second.autocommit = False
    try:
        with second.cursor() as cur2:
            cur2.execute(
                "select pg_advisory_xact_lock(hashtextextended(%s,0))",
                (f"{ctx.cond}:{ctx.comp_id}",),
            )
        ctx.cur.execute("savepoint sp_concorrencia")
        ctx.cur.execute("set local statement_timeout='400ms'")
        with pytest.raises(psycopg2.errors.QueryCanceled):
            ctx.compilar()
        ctx.cur.execute("rollback to savepoint sp_concorrencia")
        ctx.cur.execute("set local statement_timeout=0")
        second.rollback()
        assert ctx.contar("compilacao_execucoes", "competencia_id=%s", (ctx.comp_id,)) == 0
        r = ctx.compilar()
        assert r["status"] in ("compilado", "compilado_com_pendencias")
    finally:
        second.close()


def test_14_saldo_declarado_persistido(ctx):
    linhas = Json([{
        "linha_origem": 1, "valor": 100.0, "codigo_conta": "1.1.01",
        "descricao_conta": "CONTA", "historico": "TESTE",
        "data_lancamento": "2026-10-05", "tipo_movimento": "credito",
    }])
    resumo = Json({
        "saldo_inicial": 10.0, "credito_total": 100.0,
        "debito_total": 0.0, "saldo_final": 110.0,
    })
    ctx.cur.execute(
        "select fn_importar_extrato_web(%s::uuid,%s::uuid,%s::uuid,'teste',"
        "'2026-10-01'::date,'2026-10-31'::date,%s::jsonb,%s::jsonb)",
        (ctx.cond, ctx.fonte, ctx.comp_id, resumo, linhas),
    )
    r = ctx.executar(
        "select saldo_inicial_declarado, saldo_final_declarado, creditos_calculados"
        " from extrato_resumo_competencia where competencia_id=%s",
        (ctx.comp_id,),
    )
    assert r == (10.0, 110.0, 100.0)


def test_15_resultado_liquido_com_ressalva(ctx):
    ctx.aprovar(0)
    ctx.compilar()
    r = ctx.executar(
        "select transferencias_identificadas, ressalva from v_resultado_liquido"
        " where condominio_id=%s and ano=2026 and mes=10",
        (ctx.cond,),
    )
    assert r[0] is False
    assert "ressalva" in (r[1] or "") or "revisao" in (r[1] or "")


def test_16_saldos_por_fundo_sem_dupla_contagem(ctx):
    ctx.item_estruturado(
        "balancete",
        {"bloco": "conta", "rubrica_alias": "TAXA", "fundo_id": ctx.fundo,
         "saldo_anterior": 10.0, "creditos": 100.0, "debitos": 0.0, "saldo": 110.0},
    )
    ctx.item_estruturado(
        "balancete",
        {"bloco": "conta", "rubrica_alias": "SALDO FINAL",
         "saldo_anterior": 10.0, "creditos": 100.0, "debitos": 0.0, "saldo": 110.0},
    )
    ctx.compilar()
    total = ctx.executar(
        "select sum(saldo_final) from v_saldos_fundos_competencia"
        " where condominio_id=%s and escopo='fundo'", (ctx.cond,),
    )[0]
    total_geral = ctx.executar(
        "select saldo_final from v_saldos_fundos_competencia"
        " where condominio_id=%s and escopo='total'", (ctx.cond,),
    )[0]
    assert total == total_geral == 110.0


def test_17_analise_somente_com_extrato(ctx):
    ctx.aprovar(0)
    ctx.compilar()
    s = ctx.status()
    assert s["estado_analitico"] == "calculado"
    assert s["fonte_principal"] == "extrato"
    assert s["resumo_declarado"] == {}
    assert any("complementares" in x for x in s["limitacoes"])
    assert ctx.contar("v_caixa_local", "condominio_id=%s", (ctx.cond,)) == 0


def test_18_isolamento_entre_condominios(ctx):
    ctx.aprovar(0)
    ctx.compilar()
    assert ctx.contar("compilacao_execucoes", "condominio_id=%s", (ctx.cond_b,)) == 0
    assert ctx.contar("serie_historica_resumo", "condominio_id=%s", (ctx.cond_b,)) == 0


def test_19_compatibilidade_local_dev(ctx):
    """Estrutura basica e' verificada no Local; DEV e' conferido a parte."""
    assert ctx.contar("compilacao_execucoes", "id is not null") >= 0
    for tabela in (
        "serie_historica_resumo", "balancete_composicao",
        "caixa_local_competencia", "aplicacao_financeira_competencia",
    ):
        assert ctx.executar(
            "select count(*) from information_schema.columns where"
            " table_schema='public' and table_name=%s and column_name='geracao_id'",
            (tabela,),
        )[0] == 1
