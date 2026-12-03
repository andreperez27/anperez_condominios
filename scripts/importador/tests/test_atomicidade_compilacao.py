# -*- coding: utf-8 -*-
"""Validacao de atomicidade da compilacao E6.7.1-C.

Fixtures sinteticas em transacao sempre revertida. Nenhuma competencia real
e' compilada e nenhum dado persistente e' alterado.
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
            "insert into auth.users (id, email) values (%s, 'atomicidade@example.invalid')",
            (perfil,),
        )
        cur.execute(
            "insert into perfis (id, nome, email) values (%s, 'ATOMICIDADE', 'atomicidade@example.invalid')",
            (perfil,),
        )
        cur.execute(
            "insert into condominios (nome) values ('COND ATOMICIDADE') returning id"
        )
        cond = str(cur.fetchone()[0])
        cur.execute(
            "insert into membros (condominio_id, perfil_id, papel, ativo)"
            " values (%s, %s, 'auditor', true)",
            (cond, perfil),
        )
        cur.execute(
            "insert into competencias (condominio_id, ano, mes, data_inicio, data_fim)"
            " values (%s, 2026, 10, '2026-10-01', '2026-10-31') returning id",
            (cond,),
        )
        comp_id = str(cur.fetchone()[0])
        cur.execute(
            "insert into config_documentos_esperados (condominio_id, tipo, nome, fonte,"
            " layouts_aceitos, ordem, pendencia_auditor, ativo, extensoes_aceitas)"
            " values (%s, 'extrato', 'EXTRATO', 'extrato', ARRAY['teste'], 1, true, true,"
            " ARRAY['xlsx'])",
            (cond,),
        )
        cur.execute(
            "insert into fundos (condominio_id, codigo, nome, natureza, ativo)"
            " values (%s, 'F', 'FUNDO', 'principal', true) returning id",
            (cond,),
        )
        fundo = str(cur.fetchone()[0])
        cur.execute(
            "insert into rubricas (condominio_id, codigo, nome, natureza, fundo_padrao, ativo)"
            " values (%s, 'R', 'RUBRICA', 'receita', %s, true) returning id",
            (cond, fundo),
        )
        rubrica = str(cur.fetchone()[0])
        cur.execute(
            "insert into contas_origem (condominio_id, codigo, descricao_origem, fundo_id,"
            " rubrica_id, status, nome_padronizado, tipo_conta, ativo)"
            " values (%s, '1.1.01', 'CONTA', %s, %s, 'confirmada', 'CONTA', 'caixa_local', true)",
            (cond, fundo, rubrica),
        )
        cur.execute(
            "insert into fontes_importacao (condominio_id, fonte, nome_arquivo,"
            " caminho_relativo, hash_sha256, tamanho_bytes, layout, competencia_id, status,"
            " tipo_envio) values (%s, 'extrato', 'e.xlsx', 'e.xlsx', %s, 1, 'teste', %s,"
            " 'recebido', 'extrato') returning id",
            (cond, str(uuid4()).replace("-", "")[:64], comp_id),
        )
        fonte = str(cur.fetchone()[0])
        cur.execute(
            "insert into processamento_documentos (condominio_id, fonte_id, competencia_id,"
            " tipo_documento, hash_sha256, parser_versao) values (%s,%s,%s,'extrato',%s,'t')"
            " returning id",
            (cond, fonte, comp_id, str(uuid4()).replace("-", "")[:64]),
        )
        proc = str(cur.fetchone()[0])
        cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (perfil,))

        doc = DocumentoProcessado(
            id=proc, condominio_id=cond, fonte_id=fonte, competencia_id=comp_id,
            tipo_documento="extrato", hash_sha256="e" * 64, parser_versao="t",
        )
        comp = Competencia(id=comp_id, condominio_id=cond, ano=2026, mes=10)

        iid = str(uuid4())
        cur.execute(
            "insert into processamento_itens (id, processamento_id, condominio_id, ordem,"
            " linha_origem, classificacao, codigo_conta, descricao_origem, fundo_sugerido_id,"
            " rubrica_sugerida_id, confianca, dados) values (%s,%s,%s,0,1,'reconhecido',"
            "'1.1.01','CONTA',%s,%s,1,%s)",
            (iid, proc, cond, fundo, rubrica, Json({
                "data_lancamento": "05/10/2026", "historico": "TESTE",
                "documento": "DOC", "debito": 0, "credito": 100.0,
            })),
        )
        item = ItemProcessado(
            id=iid, condominio_id=cond, ordem=0, classificacao="reconhecido",
            dados={"data_lancamento": "05/10/2026", "historico": "TESTE",
                   "documento": "DOC", "debito": 0, "credito": 100.0},
            linha_origem=1, codigo_conta="1.1.01", descricao_origem="CONTA",
            fundo_sugerido_id=fundo, rubrica_sugerida_id=rubrica, confianca=1.0,
        )
        imp = resolver_importacao(cur, doc, comp)
        plano = planejar(doc, comp, imp, [item])
        gravar_plano(cur, plano)
        cur.execute(
            "select id::text from staging_lancamentos where processamento_item_id=%s", (iid,)
        )
        staging_id = str(cur.fetchone()[0])
        cur.execute(
            "select * from fn_aprovar_staging(%s::uuid, %s::uuid[], '{}'::jsonb)",
            (imp, [staging_id]),
        )

        def compilar():
            cur.execute("select fn_compilar_competencia(%s::uuid)", (comp_id,))
            return cur.fetchone()[0]

        def status():
            cur.execute("select fn_status_compilacao(%s::uuid)", (comp_id,))
            return cur.fetchone()[0]

        def executar(sql, params=()):
            cur.execute(sql, params)
            return cur.fetchone()

        def contar(tabela, where="true", params=()):
            cur.execute(f"select count(*) from public.{tabela} where {where}", params)
            return cur.fetchone()[0]

        def item_invalido():
            """Item estruturado com fundo_id invalido: quebra um cast no compilador."""
            cur.execute(
                "insert into fontes_importacao (condominio_id, fonte, nome_arquivo,"
                " caminho_relativo, hash_sha256, tamanho_bytes, layout, competencia_id, status)"
                " values (%s, 'balancete', 'b.pdf', 'b.pdf', %s, 1, 'teste', %s, 'recebido')"
                " returning id",
                (cond, str(uuid4()).replace("-", "")[:64], comp_id),
            )
            fid = str(cur.fetchone()[0])
            cur.execute(
                "insert into processamento_documentos (condominio_id, fonte_id,"
                " competencia_id, tipo_documento, hash_sha256, parser_versao, status)"
                " values (%s,%s,%s,'balancete',%s,'e','processado') returning id",
                (cond, fid, comp_id, str(uuid4()).replace("-", "")[:64]),
            )
            pid = str(cur.fetchone()[0])
            cur.execute(
                "insert into processamento_itens (processamento_id, condominio_id, ordem,"
                " linha_origem, classificacao, dados) values (%s,%s,0,1,'inferido',%s)"
                " returning id",
                (pid, cond, Json({
                    "bloco": "conta", "rubrica_alias": "QUEBRADA",
                    "fundo_id": "NAO-EH-UUID", "saldo": 1.0,
                })),
            )
            return str(cur.fetchone()[0])

        yield SimpleNamespace(
            conn=conn, cur=cur, cond=cond, comp_id=comp_id, fundo=fundo,
            fonte=fonte, compilar=compilar, status=status,
            executar=executar, contar=contar, item_invalido=item_invalido,
            perfil=perfil,
        )
    finally:
        conn.rollback()
        conn.close()


def test_01_primeira_compilacao_registra_execucao_e_geracao(ctx):
    r = ctx.compilar()
    assert r["status"] in ("compilado", "compilado_com_pendencias")
    assert r["geracao_id"] and r["execucao_id"]
    assert ctx.contar(
        "compilacao_execucoes",
        "competencia_id=%s and status='concluida'", (ctx.comp_id,),
    ) == 1


def test_02_falha_preserva_resultados_da_geracao_anterior(ctx):
    primeiro = ctx.compilar()
    antes = ctx.contar(
        "serie_historica_resumo", "condominio_id=%s and geracao_id is not null", (ctx.cond,)
    )
    ctx.item_invalido()
    falha = ctx.compilar()

    assert falha["status"] == "erro"
    assert "erro" in falha
    assert ctx.contar(
        "serie_historica_resumo", "condominio_id=%s and geracao_id is not null", (ctx.cond,)
    ) == antes
    ctx.cur.execute(
        "select geracao_id::text from serie_historica_resumo"
        " where condominio_id=%s and geracao_id is not null limit 1", (ctx.cond,)
    )
    assert ctx.cur.fetchone()[0] == primeiro["geracao_id"]


def test_03_falha_registra_execucao_com_erro_e_nao_conclui(ctx):
    ctx.compilar()
    ctx.item_invalido()
    r = ctx.compilar()
    assert r["status"] == "erro"
    linha = ctx.executar(
        "select status, erro, fingerprint, usuario_id from compilacao_execucoes"
        " where id=%s::uuid", (r["execucao_id"],),
    )
    assert linha[0] == "erro"
    assert linha[1] and len(linha[1]) > 0
    assert linha[2] and linha[3]
    assert ctx.contar(
        "compilacao_execucoes",
        "competencia_id=%s and status='concluida'", (ctx.comp_id,),
    ) == 1


def test_04_fingerprint_e_estado_coherentes_apos_falha(ctx):
    ctx.compilar()
    antes = ctx.executar(
        "select fingerprint, status_analise from compilacao_competencia"
        " where competencia_id=%s", (ctx.comp_id,),
    )
    ctx.item_invalido()
    falha = ctx.compilar()
    assert falha["status"] == "erro"
    depois = ctx.executar(
        "select fingerprint, status_analise from compilacao_competencia"
        " where competencia_id=%s", (ctx.comp_id,),
    )
    assert antes == depois
    assert ctx.status()["requer_recompilacao"] is True


def test_05_nova_tentativa_apos_falha(ctx):
    ctx.compilar()
    item_id = ctx.item_invalido()
    assert ctx.compilar()["status"] == "erro"
    ctx.cur.execute("delete from processamento_itens where id=%s", (item_id,))
    tentativa = ctx.compilar()
    assert tentativa["status"] in ("compilado", "compilado_com_pendencias")
    assert ctx.contar(
        "compilacao_execucoes",
        "competencia_id=%s and status='concluida'", (ctx.comp_id,),
    ) == 2


def test_06_historico_append_only_e_sem_duplicacao(ctx):
    ctx.compilar()
    ctx.item_invalido()
    ctx.compilar()
    total = ctx.contar("compilacao_execucoes", "competencia_id=%s", (ctx.comp_id,))
    assert total == 2
    with pytest.raises(Exception):
        ctx.cur.execute(
            "delete from compilacao_execucoes where competencia_id=%s", (ctx.comp_id,)
        )
    ctx.conn.rollback()


def test_07_chamada_sem_alteracao_nao_gera_nova_geracao(ctx):
    """REPROVADO na implementacao atual: toda chamada cria nova execucao."""
    ctx.compilar()
    antes = ctx.contar("compilacao_execucoes", "competencia_id=%s", (ctx.comp_id,))
    ctx.compilar()
    assert ctx.contar("compilacao_execucoes", "competencia_id=%s", (ctx.comp_id,)) == antes
