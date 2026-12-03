# -*- coding: utf-8 -*-
"""Testes da estrutura B1 de rastreabilidade documental.

Fixtures SINTETICAS, transacao sempre revertida. Nenhum documento real de
outubro/2026 e utilizado e nenhum dado persistente e alterado.
"""

from __future__ import annotations

from types import SimpleNamespace
from uuid import uuid4

import pytest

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
        perfil_a, perfil_b = str(uuid4()), str(uuid4())
        for perfil, email in ((perfil_a, "b1a@example.invalid"), (perfil_b, "b1b@example.invalid")):
            cur.execute("insert into auth.users (id, email) values (%s, %s)", (perfil, email))
            cur.execute(
                "insert into perfis (id, nome, email) values (%s, 'B1', %s)", (perfil, email)
            )

        ids = {}
        for sigla, perfil in (("A", perfil_a), ("B", perfil_b)):
            cur.execute(
                "insert into condominios (nome) values (%s) returning id",
                (f"COND B1 {sigla}",),
            )
            ids[sigla] = str(cur.fetchone()[0])
            cur.execute(
                "insert into membros (condominio_id, perfil_id, papel, ativo)"
                " values (%s, %s, 'auditor', true)",
                (ids[sigla], perfil),
            )
            cur.execute(
                "insert into config_documentos_esperados (condominio_id, tipo, nome,"
                " fonte, layouts_aceitos, ordem, pendencia_auditor, ativo, extensoes_aceitas)"
                " values (%s,'extrato','E','extrato',ARRAY['t'],1,true,true,ARRAY['xlsx'])",
                (ids[sigla],),
            )
            cur.execute(
                "insert into competencias (condominio_id, ano, mes, data_inicio, data_fim)"
                " values (%s,2026,10,'2026-10-01','2026-10-31') returning id",
                (ids[sigla],),
            )
            ids[f"comp{sigla}"] = str(cur.fetchone()[0])
            cur.execute(
                "insert into fontes_importacao (condominio_id, fonte, nome_arquivo,"
                " caminho_relativo, hash_sha256, tamanho_bytes, layout, competencia_id, status,"
                " tipo_envio) values (%s,'extrato','e.xlsx','e.xlsx',%s,1,'t',%s,'recebido','extrato')"
                " returning id",
                (ids[sigla], str(uuid4()).replace("-", "")[:64], ids[f"comp{sigla}"]),
            )
            ids[f"fonte{sigla}"] = str(cur.fetchone()[0])
            cur.execute(
                "insert into fundos (condominio_id, codigo, nome, natureza, ativo)"
                " values (%s,'F','F','principal',true) returning id",
                (ids[sigla],),
            )
            ids[f"fundo{sigla}"] = str(cur.fetchone()[0])

        cur.execute(
            "insert into documentos (condominio_id, tipo, titulo, competencia_id, fonte_id)"
            " values (%s,'outro','DOC A',%s,%s) returning id",
            (ids["A"], ids["compA"], ids["fonteA"]),
        )
        doc_a = str(cur.fetchone()[0])
        cur.execute(
            "insert into documentos (condominio_id, tipo, titulo, competencia_id, fonte_id)"
            " values (%s,'outro','DOC B',%s,%s) returning id",
            (ids["B"], ids["compB"], ids["fonteB"]),
        )
        doc_b = str(cur.fetchone()[0])
        cur.execute(
            "insert into documentos (condominio_id, tipo, titulo, competencia_id, fonte_id)"
            " values (%s,'outro','DOC A2',%s,%s) returning id",
            (ids["A"], ids["compA"], ids["fonteA"]),
        )
        doc_a2 = str(cur.fetchone()[0])

        cur.execute(
            "insert into processamento_documentos (condominio_id, fonte_id, competencia_id,"
            " tipo_documento, hash_sha256, parser_versao, status)"
            " values (%s,%s,%s,'extrato',%s,'t','processado') returning id",
            (ids["A"], ids["fonteA"], ids["compA"], str(uuid4()).replace("-", "")[:64]),
        )
        proc_a = str(cur.fetchone()[0])
        cur.execute(
            "insert into processamento_documentos (condominio_id, fonte_id, competencia_id,"
            " tipo_documento, hash_sha256, parser_versao, status, documento_id)"
            " values (%s,%s,%s,'extrato',%s,'t','processado',%s) returning id",
            (ids["B"], ids["fonteB"], ids["compB"], str(uuid4()).replace("-", "")[:64], doc_b),
        )
        proc_b = str(cur.fetchone()[0])

        cur.execute(
            "insert into processamento_itens (processamento_id, condominio_id, ordem,"
            " linha_origem, classificacao, codigo_conta, dados)"
            " values (%s,%s,0,1,'reconhecido','1.1.01','{}') returning id",
            (proc_a, ids["A"]),
        )
        item_a = str(cur.fetchone()[0])

        cur.execute(
            "insert into importacoes (fonte_id, competencia_id, status)"
            " values (%s,%s,'em_andamento') returning id",
            (ids["fonteA"], ids["compA"]),
        )
        imp_a = str(cur.fetchone()[0])
        cur.execute(
            "insert into staging_lancamentos (importacao_id, fonte_id, condominio_id,"
            " competencia_ano, competencia_mes, linha_origem, texto_origem, valor, tipo_movimento,"
            " fundo_sugerido_id, chave_natural, numero_ocorrencia, status,"
            " processamento_id, processamento_item_id)"
            " values (%s,%s,%s,2026,10,1,'T',100,'credito',%s,'k-b1',1,'novo',%s,%s)"
            " returning id",
            (imp_a, ids["fonteA"], ids["A"], ids["fundoA"], proc_a, item_a),
        )
        staging_a = str(cur.fetchone()[0])

        cur.execute(
            "insert into importacoes (fonte_id, competencia_id, status)"
            " values (%s,%s,'em_andamento') returning id",
            (ids["fonteB"], ids["compB"]),
        )
        imp_b = str(cur.fetchone()[0])
        cur.execute(
            "insert into staging_lancamentos (importacao_id, fonte_id, condominio_id,"
            " competencia_ano, competencia_mes, linha_origem, texto_origem, valor, tipo_movimento,"
            " fundo_sugerido_id, chave_natural, numero_ocorrencia, status)"
            " values (%s,%s,%s,2026,10,1,'T',100,'credito',%s,'k-b1-b',1,'novo') returning id",
            (imp_b, ids["fonteB"], ids["B"], ids["fundoB"]),
        )
        staging_b = str(cur.fetchone()[0])

        cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (perfil_a,))

        def lancamento(staging_id=None, condominio=None, linha=1):
            cond = condominio or ids["A"]
            cur.execute(
                "insert into lancamentos (condominio_id, competencia_id, fundo_id,"
                " data_lancamento, valor, tipo_movimento, historico, codigo_conta,"
                " descricao_conta, fonte_id, hash_arquivo, arquivo_nome, linha_origem,"
                " chave_natural, numero_ocorrencia, staging_id)"
                " values (%s,%s,%s,'2026-10-05',100,'credito','H','1.1.01','D',%s,'h','e.xlsx',%s,"
                " %s,%s,%s) returning id",
                (cond, ids[f"comp{'A' if cond==ids['A'] else 'B'}"],
                 ids[f"fundo{'A' if cond==ids['A'] else 'B'}"],
                 ids[f"fonte{'A' if cond==ids['A'] else 'B'}"],
                 linha, str(uuid4()).replace("-", "")[:64], linha, staging_id),
            )
            return str(cur.fetchone()[0])

        def resolvido(processamento_id=None):
            cur.execute(
                "select documento_id, ambiguo, criterio from v_processamento_documento_resolvido"
                " where processamento_id=%s",
                (processamento_id or proc_a,),
            )
            return cur.fetchone()

        yield SimpleNamespace(
            conn=conn, cur=cur, ids=ids, doc_a=doc_a, doc_a2=doc_a2, doc_b=doc_b,
            proc_a=proc_a, proc_b=proc_b, item_a=item_a, staging_a=staging_a,
            staging_b=staging_b,
            perfil_a=perfil_a, perfil_b=perfil_b, lancamento=lancamento,
            resolvido=resolvido,
        )
    finally:
        conn.rollback()
        conn.close()


def test_01_integridade_vinculos_por_condominio(ctx):
    ctx.cur.execute(
        "insert into processamento_documento_vinculo (processamento_id, documento_id,"
        " condominio_id, criterio) values (%s,%s,%s,'teste')",
        (ctx.proc_a, ctx.doc_a, ctx.ids["A"]),
    )
    with pytest.raises(Exception) as erro:
        ctx.cur.execute(
            "insert into processamento_documento_vinculo (processamento_id, documento_id,"
            " condominio_id, criterio) values (%s,%s,%s,'errado')",
            (ctx.proc_a, ctx.doc_b, ctx.ids["A"]),
        )
    assert getattr(erro.value, "pgcode", None) == "23503"


def test_02_rejeicao_vinculo_entre_condominios(ctx):
    with pytest.raises(Exception) as erro:
        ctx.cur.execute(
            "insert into processamento_documento_vinculo (processamento_id, documento_id,"
            " condominio_id, criterio) values (%s,%s,%s,'cruzado')",
            (ctx.proc_a, ctx.doc_b, ctx.ids["B"]),
        )
    assert getattr(erro.value, "pgcode", None) == "23503"


def test_03_historico_sem_documento_id(ctx):
    ctx.cur.execute(
        "insert into processamento_documento_vinculo (processamento_id, documento_id,"
        " condominio_id, criterio, confianca) values (%s,%s,%s,'historico',0.9)",
        (ctx.proc_a, ctx.doc_a, ctx.ids["A"]),
    )
    documento_id, ambiguo, criterio = ctx.resolvido()
    assert documento_id == ctx.doc_a
    assert ambiguo is False
    assert criterio == "historico"


def test_04_resolucao_deterministica(ctx):
    ctx.cur.execute(
        "insert into processamento_documento_vinculo (processamento_id, documento_id,"
        " condominio_id, criterio, confianca) values"
        " (%s,%s,%s,'baixa',0.4),(%s,%s,%s,'alta',0.9)",
        (ctx.proc_a, ctx.doc_a2, ctx.ids["A"], ctx.proc_a, ctx.doc_a, ctx.ids["A"]),
    )
    documento_id, ambiguo, criterio = ctx.resolvido()
    assert documento_id == ctx.doc_a
    assert criterio == "alta"
    assert ambiguo is False


def test_05_empate_nao_escolhe_documento(ctx):
    ctx.cur.execute(
        "insert into processamento_documento_vinculo (processamento_id, documento_id,"
        " condominio_id, criterio, confianca) values"
        " (%s,%s,%s,'x',0.9),(%s,%s,%s,'y',0.9)",
        (ctx.proc_a, ctx.doc_a, ctx.ids["A"], ctx.proc_a, ctx.doc_a2, ctx.ids["A"]),
    )
    documento_id, ambiguo, _ = ctx.resolvido()
    assert documento_id is None
    assert ambiguo is True


def test_06_preservacao_lancamentos_sem_staging(ctx):
    ctx.cur.execute("select count(*) from lancamentos where condominio_id=%s", (ctx.ids["A"],))
    total = ctx.cur.fetchone()[0]
    ctx.lancamento()
    ctx.cur.execute("select count(*) from lancamentos where condominio_id=%s and staging_id is null", (ctx.ids["A"],))
    assert ctx.cur.fetchone()[0] == total + 1


def test_07_integridade_staging_lancamento(ctx):
    ctx.lancamento(ctx.staging_a)
    with pytest.raises(Exception) as erro:
        ctx.lancamento(ctx.staging_b, ctx.ids["A"], linha=2)
    assert getattr(erro.value, "pgcode", None) == "23503", str(erro.value)


def test_08_append_only_decisoes(ctx):
    ctx.cur.execute(
        "insert into processamento_decisoes (processamento_id, processamento_item_id,"
        " condominio_id, decisao) values (%s,%s,%s,'confirmar') returning id",
        (ctx.proc_a, ctx.item_a, ctx.ids["A"]),
    )
    decisao_id = str(ctx.cur.fetchone()[0])
    ctx.cur.execute("savepoint sp_decisoes")
    with pytest.raises(Exception) as erro:
        ctx.cur.execute("update processamento_decisoes set decisao='rejeitar' where id=%s", (decisao_id,))
    assert getattr(erro.value, "pgcode", None) == "42501"
    ctx.cur.execute("rollback to savepoint sp_decisoes")
    with pytest.raises(Exception):
        ctx.cur.execute("delete from processamento_decisoes where id=%s", (decisao_id,))
    ctx.cur.execute("rollback to savepoint sp_decisoes")


def test_09_append_only_vinculo(ctx):
    ctx.cur.execute(
        "insert into processamento_documento_vinculo (processamento_id, documento_id,"
        " condominio_id, criterio) values (%s,%s,%s,'t') returning id",
        (ctx.proc_a, ctx.doc_a, ctx.ids["A"]),
    )
    vid = str(ctx.cur.fetchone()[0])
    with pytest.raises(Exception) as erro:
        ctx.cur.execute("update processamento_documento_vinculo set criterio='x' where id=%s", (vid,))
    assert getattr(erro.value, "pgcode", None) == "42501"


def test_10_append_only_promocao_execucoes(ctx):
    ctx.cur.execute(
        "insert into promocao_execucoes (condominio_id, processamento_id, fingerprint, status)"
        " values (%s,%s,'fp','em_andamento') returning id",
        (ctx.ids["A"], ctx.proc_a),
    )
    eid = str(ctx.cur.fetchone()[0])
    ctx.cur.execute(
        "update promocao_execucoes set status='concluida' where id=%s", (eid,)
    )
    with pytest.raises(Exception) as erro:
        ctx.cur.execute("update promocao_execucoes set status='erro' where id=%s", (eid,))
    assert getattr(erro.value, "pgcode", None) == "42501"


def test_11_isolamento_multitenant(ctx):
    ctx.cur.execute(
        "insert into processamento_documento_vinculo (processamento_id, documento_id,"
        " condominio_id, criterio) values (%s,%s,%s,'a')",
        (ctx.proc_a, ctx.doc_a, ctx.ids["A"]),
    )
    ctx.cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (ctx.perfil_b,))
    ctx.cur.execute("select count(*) from v_processamento_documento_resolvido")
    assert ctx.cur.fetchone()[0] == 1  # apenas o processamento B
    ctx.cur.execute("select processamento_id from v_processamento_documento_resolvido")
    assert str(ctx.cur.fetchone()[0]) == ctx.proc_b


def test_12_estrutura_consistente(ctx):
    ctx.cur.execute(
        "select count(*) from information_schema.columns where table_schema='public'"
        " and ((table_name='processamento_documentos' and column_name='documento_id')"
        " or (table_name='lancamentos' and column_name='staging_id'))"
    )
    assert ctx.cur.fetchone()[0] == 2
    ctx.cur.execute(
        "select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace"
        " where n.nspname='public' and c.relname in ('processamento_documento_vinculo',"
        " 'processamento_decisoes','promocao_execucoes')"
    )
    assert ctx.cur.fetchone()[0] == 3
