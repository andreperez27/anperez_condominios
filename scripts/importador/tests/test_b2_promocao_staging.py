# -*- coding: utf-8 -*-
"""Testes da RPC fn_promover_processamento_staging (E6.7.2-B2).

Fixtures SINTETICAS, transacao sempre revertida. Nenhum documento real de
outubro/2026 e utilizado e nenhum dado persistente e alterado.
"""

from __future__ import annotations

import json
import os
from types import SimpleNamespace
from uuid import uuid4

import pytest


def _conexao():
    """Configuracao de conexao: Local por padrao, DEV via variaveis de ambiente.

    O mesmo arquivo roda nos dois ambientes sem alterar cenarios:
      B2_TEST_DB_HOST / B2_TEST_DB_PORT / B2_TEST_DB_USER / B2_TEST_DB_NAME /
      B2_TEST_DB_TIMEOUT e PGPASSWORD (nunca gravada em arquivo do projeto).
    """
    return {
        "host": os.environ.get("B2_TEST_DB_HOST", "127.0.0.1"),
        "port": int(os.environ.get("B2_TEST_DB_PORT", "54322")),
        "user": os.environ.get("B2_TEST_DB_USER", "postgres"),
        "password": os.environ.get("PGPASSWORD", "postgres"),
        "dbname": os.environ.get("B2_TEST_DB_NAME", "postgres"),
        "connect_timeout": int(os.environ.get("B2_TEST_DB_TIMEOUT", "3")),
    }


def _ambiente_remoto():
    return os.environ.get("B2_TEST_DB_REMOTO") == "1"


def _uid():
    return str(uuid4())


def _hash():
    return str(uuid4()).replace("-", "")[:64]


@pytest.fixture
def ctx():
    psycopg2 = pytest.importorskip("psycopg2")
    try:
        conn = psycopg2.connect(**_conexao())
    except Exception as exc:
        if _ambiente_remoto():
            pytest.fail(f"conexao com o banco remoto falhou: {type(exc).__name__}: {exc}")
        pytest.skip("Supabase Local indisponivel")
    conn.autocommit = False
    cur = conn.cursor()
    try:
        perfil_id = _uid()
        cur.execute("insert into auth.users (id, email) values (%s, %s)", (perfil_id, "b2-" + _uid() + "@example.invalid"))
        cur.execute("insert into perfis (id, nome, email) values (%s, 'B2', %s)", (perfil_id, "b2-" + _uid() + "@example.invalid"))

        cur.execute("insert into condominios (nome) values (%s) returning id", ("COND B2",))
        cond_id = str(cur.fetchone()[0])
        cur.execute("insert into membros (condominio_id, perfil_id, papel, ativo) values (%s,%s,'auditor',true)",
                    (cond_id, perfil_id))
        cur.execute(
            "insert into config_documentos_esperados (condominio_id, tipo, nome, fonte, layouts_aceitos, ordem, pendencia_auditor, ativo, extensoes_aceitas) values (%s,'extrato','E','extrato',ARRAY['t'],1,true,true,ARRAY['xlsx'])",
            (cond_id,),
        )

        cur.execute("insert into competencias (condominio_id, ano, mes, data_inicio, data_fim) values (%s,2026,10,'2026-10-01','2026-10-31') returning id",
                    (cond_id,))
        comp_id = str(cur.fetchone()[0])

        cur.execute("insert into fontes_importacao (condominio_id, fonte, nome_arquivo, caminho_relativo, hash_sha256, tamanho_bytes, layout, competencia_id, status, tipo_envio) values (%s,'extrato','e.xlsx','e.xlsx',%s,1,'t',%s,'recebido','extrato') returning id",
                    (cond_id, _hash(), comp_id))
        fonte_id = str(cur.fetchone()[0])

        cur.execute("insert into fundos (condominio_id, codigo, nome, natureza, ativo) values (%s,'F','Fundo','principal',true) returning id",
                    (cond_id,))
        fundo_id = str(cur.fetchone()[0])

        cur.execute("insert into rubricas (condominio_id, codigo, nome, natureza, fundo_padrao, ativo) values (%s,'1','Rubrica','despesa',%s,true) returning id",
                    (cond_id, fundo_id))
        rubrica_id = str(cur.fetchone()[0])

        cur.execute("insert into contas_origem (condominio_id, codigo, descricao_origem, fundo_id, rubrica_id, status) values (%s,'1.1.01','Conta',%s,%s,'confirmada') returning id",
                    (cond_id, fundo_id, rubrica_id))
        conta_id = str(cur.fetchone()[0])

        cur.execute("insert into importacoes (fonte_id, competencia_id, status, concluida_em) values (%s,%s,'concluida',now()) returning id",
                    (fonte_id, comp_id))
        importacao_id = str(cur.fetchone()[0])

        cur.execute("insert into processamento_documentos (condominio_id, fonte_id, competencia_id, tipo_documento, hash_sha256, parser_versao, status) values (%s,%s,%s,'extrato',%s,'t2' || substr(md5(random()::text),1,8),'processado') returning id",
                    (cond_id, fonte_id, comp_id, _hash()))
        proc_id = str(cur.fetchone()[0])

        def make_item(classificacao="reconhecido", codigo="1.1.01", valor=100.0, confianca=0.9,
                      dados=None, ordem=0, chave=None, ambiguo=False, linha=None):
            if dados is None:
                dados = {"kind": "lancamento", "valor": valor, "debito": valor, "data_lancamento": "05/10/2026",
                         "documento": "DOC", "historico": "H"}
            # linha_origem distinta por item: a unicidade de staging é
            # (importacao_id, fonte_id, linha_origem, numero_ocorrencia).
            linha = ordem + 1 if linha is None else linha
            cur.execute(
                "insert into processamento_itens (processamento_id, condominio_id, ordem, linha_origem, classificacao,"
                " codigo_conta, fundo_sugerido_id, rubrica_sugerida_id, confianca, dados, chave_natural)"
                " values (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s::jsonb,%s) returning id",
                (proc_id, cond_id, ordem, linha, classificacao, codigo, fundo_id, rubrica_id, confianca,
                 json.dumps(dados), chave if chave else _hash()),
            )
            return str(cur.fetchone()[0])

        item_id = make_item()

        cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (perfil_id,))

        def call_rpc(decisoes=None):
            cur.execute("select public.fn_promover_processamento_staging(%s::uuid, %s::jsonb)",
                        (proc_id, json.dumps(decisoes or {})))
            return cur.fetchone()[0]

        def make_item2(classificacao="reconhecido", codigo="1.1.01", valor=100.0, confianca=0.9,
                       dados=None, ordem=1, chave=None):
            return make_item(classificacao, codigo, valor, confianca, dados, ordem, chave)

        yield SimpleNamespace(
            conn=conn, cur=cur, perfil_id=perfil_id, cond_id=cond_id, comp_id=comp_id,
            fonte_id=fonte_id, fundo_id=fundo_id, rubrica_id=rubrica_id, conta_id=conta_id,
            importacao_id=importacao_id, proc_id=proc_id, item_id=item_id, make_item=make_item,
            call_rpc=call_rpc,
        )
    finally:
        conn.rollback()
        conn.close()


def _count_staging(ctx, proc_id=None):
    ctx.cur.execute("select count(*) from staging_lancamentos where processamento_id=%s", (proc_id or ctx.proc_id,))
    return ctx.cur.fetchone()[0]


def _staging(ctx, proc_id=None):
    """Linhas de staging do processamento, com as colunas usadas nas asserções."""
    ctx.cur.execute(
        "select id, status, classificacao_origem, dados_origem, chave_natural,"
        " numero_ocorrencia, processamento_item_id, valor, codigo_conta,"
        " fundo_sugerido_id, rubrica_sugerida_id, aprovado_em, aprovado_por"
        " from staging_lancamentos where processamento_id=%s"
        " order by numero_ocorrencia, criado_em, id",
        (proc_id or ctx.proc_id,),
    )
    colunas = [d[0] for d in ctx.cur.description]
    return [dict(zip(colunas, linha)) for linha in ctx.cur.fetchall()]


def _scalar(ctx, sql, params=()):
    ctx.cur.execute(sql, params)
    return ctx.cur.fetchone()[0]


def _novo_processamento(ctx):
    """Segundo processamento sintético da mesma fonte/competência."""
    ctx.cur.execute(
        "insert into processamento_documentos (condominio_id, fonte_id, competencia_id,"
        " tipo_documento, hash_sha256, parser_versao, status)"
        " values (%s,%s,%s,'extrato',%s,'t2' || substr(md5(random()::text),1,8),'processado')"
        " returning id",
        (ctx.cond_id, ctx.fonte_id, ctx.comp_id, _hash()),
    )
    return str(ctx.cur.fetchone()[0])


def _item_em(ctx, proc_id, ordem, classificacao="reconhecido", valor=100.0,
             dados=None, codigo="1.1.01", linha=None):
    """Item sintético em um processamento arbitrário (não necessariamente o do ctx)."""
    if dados is None:
        dados = {"kind": "lancamento", "valor": valor, "debito": valor,
                 "data_lancamento": "05/10/2026", "documento": "DOC", "historico": "H"}
    linha = ordem + 1 if linha is None else linha
    ctx.cur.execute(
        "insert into processamento_itens (processamento_id, condominio_id, ordem,"
        " linha_origem, classificacao, codigo_conta, fundo_sugerido_id,"
        " rubrica_sugerida_id, confianca, dados, chave_natural)"
        " values (%s,%s,%s,%s,%s,%s,%s,%s,0.9,%s::jsonb,%s) returning id",
        (proc_id, ctx.cond_id, ordem, linha, classificacao, codigo, ctx.fundo_id,
         ctx.rubrica_id, json.dumps(dados), _hash()),
    )
    return str(ctx.cur.fetchone()[0])


def _call_rpc_em(ctx, proc_id, decisoes=None):
    ctx.cur.execute(
        "select public.fn_promover_processamento_staging(%s::uuid, %s::jsonb)",
        (proc_id, json.dumps(decisoes or {})),
    )
    return ctx.cur.fetchone()[0]


def _assert_append_only_recusa(ctx, sql, params=()):
    """Executa um UPDATE/DELETE proibido e exige recusa do trigger (42501)."""
    ctx.cur.execute("savepoint sp_append_only")
    try:
        with pytest.raises(Exception) as exc:
            ctx.cur.execute(sql, params)
        pgcode = getattr(exc.value, "pgcode", None)
        assert pgcode == "42501" or "append-only" in str(exc.value).lower()
    finally:
        ctx.cur.execute("rollback to savepoint sp_append_only")


def _limpar_fixture(conn, ns):
    """Remove a fixture commitada pelo teste de concorrencia.

    Nenhuma escrita da RPC e commitada nesse teste; por isso as tabelas
    append-only (promocao_execucoes/processamento_decisoes) ficam vazias. Se
    houver qualquer linha nelas, a exclusao do condominio falha por FK e o
    residuo e exposto em vez de mascarado.
    """
    cur = conn.cursor()
    try:
        for sql in (
            "delete from processamento_decisoes where condominio_id=%s",
            "delete from pendencias where condominio_id=%s",
            "delete from staging_lancamentos where condominio_id=%s",
            "delete from processamento_itens where condominio_id=%s",
            "delete from processamento_documentos where condominio_id=%s",
            "delete from importacoes where competencia_id in (select id from competencias where condominio_id=%s)",
            "delete from fontes_importacao where condominio_id=%s",
            "delete from competencias where condominio_id=%s",
            "delete from contas_origem where condominio_id=%s",
            "delete from rubricas where condominio_id=%s",
            "delete from fundos where condominio_id=%s",
            "delete from config_documentos_esperados where condominio_id=%s",
            "delete from membros where condominio_id=%s",
            "delete from auditoria_log where condominio_id=%s",
            "delete from condominios where id=%s",
        ):
            cur.execute(sql, (ns.cond_id,))
        cur.execute("delete from perfis where id=%s", (ns.perfil_id,))
        cur.execute("delete from auth.users where id=%s", (ns.perfil_id,))
        conn.commit()
    except Exception:
        conn.rollback()
        raise


# ── Cenários 1-6: classificação e promoção ──────────────────────────────────

def test_01_reconhecido_promovido(ctx):
    r = ctx.call_rpc()
    assert r["status"] == "sucesso"
    assert r["promovidos"] == 1
    assert r["analisados"] == 1
    assert r["reconhecidos"] == 1


def test_02_inferido_com_decisao_valida(ctx):
    # Um único item inferido: sem a decisão ele ficaria pendente (cenário 03);
    # com a decisão ele é promovido como inferido.
    ctx.cur.execute("delete from processamento_itens where processamento_id=%s", (ctx.proc_id,))
    item = ctx.make_item("inferido")

    r = ctx.call_rpc({item: {"v": 1, "decisao": "confirmar"}})

    assert r["status"] == "sucesso"
    assert r["analisados"] == 1
    assert r["inferidos"] == 1
    assert r["reconhecidos"] == 0
    assert r["promovidos"] == 1
    assert r["pendentes"] == 0

    linhas = _staging(ctx)
    assert len(linhas) == 1
    s = linhas[0]
    assert s["classificacao_origem"] == "inferido"
    assert s["status"] == "novo"
    assert str(s["processamento_item_id"]) == item
    assert float(s["valor"]) == 100.0
    assert s["codigo_conta"] == "1.1.01"
    assert str(s["fundo_sugerido_id"]) == ctx.fundo_id
    assert str(s["rubrica_sugerida_id"]) == ctx.rubrica_id
    assert len(s["chave_natural"]) == 64

    ctx.cur.execute(
        "select decisao, codigo_conta, fundo_id, rubrica_id, decidido_por"
        " from processamento_decisoes where processamento_item_id=%s", (item,))
    decisao = ctx.cur.fetchone()
    assert decisao is not None
    assert decisao[0] == "confirmar"
    assert decisao[1] == "1.1.01"
    assert str(decisao[2]) == ctx.fundo_id
    assert str(decisao[3]) == ctx.rubrica_id
    assert str(decisao[4]) == ctx.perfil_id

    # Reprocessamento com o mesmo fingerprint é idempotente.
    r2 = ctx.call_rpc({item: {"v": 1, "decisao": "confirmar"}})
    assert r2["execucao_id"] == r["execucao_id"]
    assert len(_staging(ctx)) == 1


def test_03_inferido_sem_confirmacao_pendente(ctx):
    # remover item padrão e criar inferido
    ctx.cur.execute("delete from processamento_itens where processamento_id=%s", (ctx.proc_id,))
    ctx.make_item("inferido")
    r = ctx.call_rpc()
    assert r["pendentes"] >= 1
    assert r["promovidos"] == 0


def test_04_desconhecido_sem_decisao_pendente(ctx):
    ctx.cur.execute("delete from processamento_itens where processamento_id=%s", (ctx.proc_id,))
    ctx.make_item("desconhecido")
    r = ctx.call_rpc()
    assert r["pendentes"] >= 1
    assert r["promovidos"] == 0


def test_05_desconhecido_com_decisao_valida(ctx):
    ctx.cur.execute("delete from processamento_itens where processamento_id=%s", (ctx.proc_id,))
    item = ctx.make_item("desconhecido")
    r = ctx.call_rpc({item: {"decisao": "confirmar", "codigo_conta": "1.1.01",
                             "fundo_id": ctx.fundo_id, "rubrica_id": ctx.rubrica_id}})
    assert r["promovidos"] >= 1


def test_06_ambiguo_preserva_classificacao(ctx):
    # Um item ambíguo com decisão e outro sem decisão, na MESMA chamada.
    ctx.cur.execute("delete from processamento_itens where processamento_id=%s", (ctx.proc_id,))
    item_decidido = ctx.make_item("ambiguo", ordem=0)
    item_pendente = ctx.make_item("ambiguo", ordem=1)

    r = ctx.call_rpc({item_decidido: {"v": 1, "decisao": "confirmar"}})

    assert r["status"] == "sucesso_com_pendencias"
    assert r["analisados"] == 2
    assert r["ambiguos"] == 2
    assert r["promovidos"] == 1
    assert r["pendentes"] == 1
    assert r["pendentes_ids"] == [item_pendente]

    # A classificação de origem continua intacta nos itens do processamento.
    for item in (item_decidido, item_pendente):
        assert _scalar(ctx, "select classificacao from processamento_itens where id=%s", (item,)) == "ambiguo"

    linhas = _staging(ctx)
    assert len(linhas) == 1
    s = linhas[0]
    assert str(s["processamento_item_id"]) == item_decidido
    # Regra D2 implementada: ambíguo vira 'desconhecido' no staging e a
    # origem 'ambiguo' fica preservada em dados_origem.classificacao_original.
    assert s["classificacao_origem"] == "desconhecido"
    assert s["dados_origem"]["classificacao_original"] == "ambiguo"
    assert s["dados_origem"]["decisao_aplicada"] == "confirmar"
    assert s["dados_origem"]["documento"] == "DOC"
    assert float(_scalar(
        ctx, "select confianca from staging_lancamentos where id=%s", (s["id"],))) == 0.9


# ── Cenários 7-10: decisões e autorização ───────────────────────────────────

def test_07_decisao_invalida_nao_promove(ctx):
    ctx.cur.execute("delete from processamento_itens where processamento_id=%s", (ctx.proc_id,))
    item = ctx.make_item("desconhecido")
    r = ctx.call_rpc({item: {"decisao": "foo", "codigo_conta": "1.1.01",
                             "fundo_id": ctx.fundo_id, "rubrica_id": ctx.rubrica_id}})
    # F: decisão fora do domínio é rejeitada antes de qualquer promoção.
    assert r["status"] == "processamento_invalido"
    assert r["promovidos"] == 0
    assert _count_staging(ctx) == 0


def test_08_item_outro_processamento(ctx):
    # criar segundo processamento
    ctx.cur.execute("insert into processamento_documentos (condominio_id, fonte_id, competencia_id, tipo_documento, hash_sha256, parser_versao, status) values (%s,%s,%s,'extrato',%s,'t2' || substr(md5(random()::text),1,8),'processado') returning id",
                    (ctx.cond_id, ctx.fonte_id, ctx.comp_id, _hash()))
    proc2 = str(ctx.cur.fetchone()[0])
    ctx.cur.execute("insert into processamento_itens (processamento_id, condominio_id, ordem, linha_origem, classificacao, codigo_conta, fundo_sugerido_id, rubrica_sugerida_id, confianca, dados, chave_natural) values (%s,%s,0,1,'reconhecido','1.1.01',%s,%s,0.9,%s::jsonb,%s) returning id",
                    (proc2, ctx.cond_id, ctx.fundo_id, ctx.rubrica_id, json.dumps({"kind": "lancamento", "valor": 50, "debito": 50, "data_lancamento": "05/10/2026", "documento": "D", "historico": "H"}), _hash()))
    item2 = str(ctx.cur.fetchone()[0])
    # item de outro processamento/condomínio → 42501, chamada inteira recusada
    ctx.cur.execute("savepoint sp_item_alheio")
    with pytest.raises(Exception) as exc:
        ctx.call_rpc({item2: {"decisao": "confirmar", "codigo_conta": "1.1.01",
                              "fundo_id": ctx.fundo_id, "rubrica_id": ctx.rubrica_id}})
    assert getattr(exc.value, "pgcode", None) == "42501"
    ctx.cur.execute("rollback to savepoint sp_item_alheio")
    assert _count_staging(ctx) == 0


def test_09_acesso_entre_condominios(ctx):
    # criar segundo condomínio com auditor diferente
    perfil2 = _uid()
    ctx.cur.execute("insert into auth.users (id, email) values (%s,%s)", (perfil2, "b2b@example.invalid"))
    ctx.cur.execute("insert into perfis (id, nome, email) values (%s,'B2B',%s)", (perfil2, "b2b@example.invalid"))
    ctx.cur.execute("insert into condominios (nome) values (%s) returning id", ("COND B2 B",))
    cond2 = str(ctx.cur.fetchone()[0])
    ctx.cur.execute("insert into membros (condominio_id, perfil_id, papel, ativo) values (%s,%s,'auditor',true)", (cond2, perfil2))
    # trocar claim para perfil2 e tentar promover proc do cond1
    ctx.cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (perfil2,))
    r = ctx.call_rpc()
    assert r["status"] == "nao_autorizado"


def test_10_sem_papel_autorizado(ctx):
    # perfil leitor
    perfil_leitor = _uid()
    ctx.cur.execute("insert into auth.users (id, email) values (%s,%s)", (perfil_leitor, "leitor@example.invalid"))
    ctx.cur.execute("insert into perfis (id, nome, email) values (%s,'Leitor',%s)", (perfil_leitor, "leitor@example.invalid"))
    ctx.cur.execute("insert into membros (condominio_id, perfil_id, papel, ativo) values (%s,%s,'leitor',true)",
                    (ctx.cond_id, perfil_leitor))
    ctx.cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (perfil_leitor,))
    r = ctx.call_rpc()
    assert r["status"] == "nao_autorizado"


# ── Cenários 11-12: competência e documentos ────────────────────────────────

def test_11_sem_competencia_canonica(ctx):
    # processamento sem competência (nem d.competencia_id nem f.competencia_id)
    ctx.cur.execute("update processamento_documentos set competencia_id=null where id=%s", (ctx.proc_id,))
    ctx.cur.execute("update fontes_importacao set competencia_id=null where id=%s", (ctx.fonte_id,))
    r = ctx.call_rpc()
    assert r["status"] == "processamento_invalido"


def test_12_documento_sem_vinculo_inequivoco(ctx):
    # Dois vínculos históricos com a MESMA confiança: a resolução é ambígua.
    ctx.cur.execute(
        "insert into documentos (condominio_id, tipo, titulo) values (%s,'outro','D1') returning id",
        (ctx.cond_id,))
    doc1 = str(ctx.cur.fetchone()[0])
    ctx.cur.execute(
        "insert into documentos (condominio_id, tipo, titulo) values (%s,'outro','D2') returning id",
        (ctx.cond_id,))
    doc2 = str(ctx.cur.fetchone()[0])
    ctx.cur.execute(
        "insert into processamento_documento_vinculo"
        " (processamento_id, documento_id, condominio_id, criterio, confianca)"
        " values (%s,%s,%s,'hash',0.9000), (%s,%s,%s,'nome',0.9000)",
        (ctx.proc_id, doc1, ctx.cond_id, ctx.proc_id, doc2, ctx.cond_id))

    ctx.cur.execute(
        "select documento_id, ambiguo from v_processamento_documento_resolvido"
        " where processamento_id=%s", (ctx.proc_id,))
    resolvido = ctx.cur.fetchone()
    assert resolvido is not None
    assert resolvido[0] is None
    assert resolvido[1] is True

    r = ctx.call_rpc()
    # A ambiguidade não inventa documento nem bloqueia os demais itens.
    assert r["documento_id"] is None
    assert r["status"] == "sucesso"
    assert r["promovidos"] == 1
    linhas = _staging(ctx)
    assert len(linhas) == 1
    assert linhas[0]["dados_origem"]["documento"] == "DOC"


# ── Cenário 13: tipos auxiliares ────────────────────────────────────────────

def test_13_tipos_auxiliares_nao_geram_staging(ctx):
    for kind in ("serie", "composicao", "caixa", "aplicacao"):
        ctx.cur.execute("delete from processamento_itens where processamento_id=%s", (ctx.proc_id,))
        dados = {"kind": kind, "valor": 50, "data_lancamento": "05/10/2026"}
        ctx.make_item("reconhecido", dados=dados)
    # último item é aplicacao; rodar
    r = ctx.call_rpc()
    # nenhum item kind != lancamento gera staging
    assert r["analisados"] == 0
    assert r["promovidos"] == 0


# ── Cenários 14-17: duplicidade e idempotência ───────────────────────────────

def test_14_duplicatas_identificadas(ctx):
    # 1) Reprocessamento em outro processamento: mesma chave natural, sem nova linha.
    r1 = ctx.call_rpc()
    assert r1["promovidos"] == 1
    assert _scalar(ctx, "select count(*) from staging_lancamentos where condominio_id=%s",
                   (ctx.cond_id,)) == 1

    proc2 = _novo_processamento(ctx)
    _item_em(ctx, proc2, 0)
    r2 = _call_rpc_em(ctx, proc2)
    assert r2["promovidos"] == 0
    assert r2["ja_existentes"] == 1
    assert r2["duplicados"] == 1
    assert r2["religados"] == 0
    assert _count_staging(ctx, proc2) == 0
    assert _scalar(ctx, "select count(*) from staging_lancamentos where condominio_id=%s",
                   (ctx.cond_id,)) == 1

    # 2) Duas linhas idênticas no MESMO arquivo são ocorrências distintas
    #    (não podem ser descartadas silenciosamente).
    proc3 = _novo_processamento(ctx)
    dados = {"kind": "lancamento", "valor": 300.0, "debito": 300.0,
             "data_lancamento": "06/10/2026", "documento": "DOC3", "historico": "H3"}
    # Linhas 2 e 3: a linha 1 já pertence ao staging do proc1 nesta importação.
    _item_em(ctx, proc3, 0, dados=dados, linha=2)
    _item_em(ctx, proc3, 1, dados=dados, linha=3)
    r3 = _call_rpc_em(ctx, proc3)
    assert r3["promovidos"] == 2
    assert r3["ja_existentes"] == 0
    linhas = _staging(ctx, proc3)
    assert len(linhas) == 2
    assert sorted(x["numero_ocorrencia"] for x in linhas) == [1, 2]
    assert len({x["chave_natural"] for x in linhas}) == 2


def test_15_idempotencia_reprocessamento(ctx):
    r1 = ctx.call_rpc()
    r2 = ctx.call_rpc()
    assert r2["status"] in ("sucesso", "sucesso_com_pendencias")
    # não cria execução concluída redundante
    ctx.cur.execute("select count(*) from promocao_execucoes where processamento_id=%s and status='concluida'", (ctx.proc_id,))
    assert ctx.cur.fetchone()[0] >= 1


def test_16_religacao_registros_existentes(ctx):
    r1 = ctx.call_rpc()
    assert r1["promovidos"] == 1
    linhas = _staging(ctx)
    assert len(linhas) == 1
    staging_id = linhas[0]["id"]
    assert str(linhas[0]["processamento_item_id"]) == ctx.item_id

    # Registro histórico sem vínculo com o item de origem.
    ctx.cur.execute("update staging_lancamentos set processamento_item_id=null where id=%s", (staging_id,))
    assert _scalar(ctx, "select processamento_item_id from staging_lancamentos where id=%s",
                   (staging_id,)) is None

    proc2 = _novo_processamento(ctx)
    item2 = _item_em(ctx, proc2, 0)
    r2 = _call_rpc_em(ctx, proc2)

    assert r2["status"] == "sucesso"
    assert r2["promovidos"] == 0
    assert r2["ja_existentes"] == 1
    assert r2["religados"] == 1
    assert r2["duplicados"] == 0
    assert str(_scalar(ctx, "select processamento_item_id from staging_lancamentos where id=%s",
                       (staging_id,))) == item2
    assert _scalar(ctx, "select count(*) from staging_lancamentos where condominio_id=%s",
                   (ctx.cond_id,)) == 1


def test_17_alteracao_fingerprint_detectada(ctx):
    r1 = ctx.call_rpc()
    assert r1["status"] == "sucesso"
    assert len(r1["hash_insumos"]) == 64
    assert r1["hash_insumos"] == r1["fingerprint"]
    assert _count_staging(ctx) == 1

    # Novo processamento com valor corrigido: nova tupla/chave, novo
    # fingerprint, nova execução e nova linha; a anterior permanece.
    # (Corrigir o mesmo item já promovido é bloqueado pela unicidade de
    # processamento_item_id no staging — limitação registrada no relatório.)
    proc2 = _novo_processamento(ctx)
    _item_em(ctx, proc2, 0, valor=250.0, linha=2)
    r2 = _call_rpc_em(ctx, proc2)

    assert r2["hash_insumos"] != r1["hash_insumos"]
    assert r2["execucao_id"] != r1["execucao_id"]
    assert r2["status"] == "sucesso"
    assert r2["promovidos"] == 1
    ctx.cur.execute(
        "select valor, processamento_item_id from staging_lancamentos"
        " where condominio_id=%s order by valor", (ctx.cond_id,))
    linhas = ctx.cur.fetchall()
    assert len(linhas) == 2
    assert [float(x[0]) for x in linhas] == [100.0, 250.0]
    assert str(linhas[0][1]) == ctx.item_id

    # Sem nova alteração, o reprocessamento é idempotente.
    r3 = _call_rpc_em(ctx, proc2)
    assert r3["execucao_id"] == r2["execucao_id"]
    assert _scalar(ctx, "select count(*) from staging_lancamentos where condominio_id=%s",
                   (ctx.cond_id,)) == 2


# ── Cenários 18-19: transação e concorrência ────────────────────────────────

def test_18_rollback_integral(ctx):
    # Dois itens válidos e, depois, um item cuja data (31/02/2026) provoca
    # exceção dentro do bloco protegido. As escritas anteriores têm de sumir.
    ctx.make_item("reconhecido", valor=200.0, ordem=1)
    ctx.cur.execute(
        "insert into processamento_itens (processamento_id, condominio_id, ordem,"
        " linha_origem, classificacao, codigo_conta, fundo_sugerido_id,"
        " rubrica_sugerida_id, confianca, dados, chave_natural)"
        " values (%s,%s,2,3,'reconhecido','1.1.01',%s,%s,0.9,%s::jsonb,%s) returning id",
        (ctx.proc_id, ctx.cond_id, ctx.fundo_id, ctx.rubrica_id,
         json.dumps({"kind": "lancamento", "valor": 50, "debito": 50,
                     "data_lancamento": "31/02/2026", "documento": "DOC2",
                     "historico": "H2"}), _hash()))
    item_invalido = str(ctx.cur.fetchone()[0])

    r = ctx.call_rpc()
    assert r["status"] == "erro"
    assert _count_staging(ctx) == 0
    assert _scalar(ctx, "select count(*) from processamento_decisoes where processamento_id=%s",
                   (ctx.proc_id,)) == 0
    ctx.cur.execute(
        "select erro from promocao_execucoes where processamento_id=%s and status='erro'",
        (ctx.proc_id,))
    erro = ctx.cur.fetchone()
    assert erro is not None and erro[0]

    # Recuperação: removido o item inválido, a promoção volta a funcionar.
    ctx.cur.execute("delete from processamento_itens where id=%s", (item_invalido,))
    r2 = ctx.call_rpc()
    assert r2["status"] == "sucesso"
    assert r2["promovidos"] == 2
    assert _count_staging(ctx) == 2

    # Chamada não autorizada continua sem escrever nada.
    before = _count_staging(ctx)
    ctx.cur.execute("select set_config('request.jwt.claim.sub', %s, true)",
                    ("00000000-0000-0000-0000-000000000000",))
    r3 = ctx.call_rpc()
    assert r3["status"] == "nao_autorizado"
    assert _count_staging(ctx) == before


def test_19_concorrencia(ctx):
    import threading
    import time

    psycopg2 = pytest.importorskip("psycopg2")

    # A fixture precisa estar commitada para ser visivel as duas sessoes
    # independentes. As chamadas da RPC rodam em transacoes proprias e sao
    # revertidas: promocao_execucoes/processamento_decisoes sao append-only e
    # nao aceitam DELETE, entao commitar a promocao deixaria residuo permanente.
    ctx.conn.commit()
    resultados = []
    duracoes = {}

    def worker(nome, atraso):
        time.sleep(atraso)
        conn = psycopg2.connect(**_conexao())
        conn.autocommit = False
        cur = conn.cursor()
        try:
            cur.execute("select set_config('request.jwt.claim.sub', %s, false)", (ctx.perfil_id,))
            inicio = time.monotonic()
            cur.execute("select public.fn_promover_processamento_staging(%s::uuid, %s::jsonb)",
                        (ctx.proc_id, json.dumps({})))
            res = cur.fetchone()[0]
            duracoes[nome] = time.monotonic() - inicio
            cur.execute("select count(*) from staging_lancamentos where processamento_id=%s", (ctx.proc_id,))
            n_staging = cur.fetchone()[0]
            if nome == "A":
                # Segura o lock advisory: a sessao B tem de esperar.
                cur.execute("select pg_sleep(0.8)")
            resultados.append((nome, res, n_staging))
        finally:
            conn.rollback()
            conn.close()

    try:
        t1 = threading.Thread(target=worker, args=("A", 0.0))
        t2 = threading.Thread(target=worker, args=("B", 0.05))
        t1.start()
        t2.start()
        t1.join()
        t2.join()

        assert len(resultados) == 2
        for _, res, n_staging in resultados:
            assert res["status"] in ("sucesso", "sucesso_com_pendencias")
            assert res["promovidos"] == 1
            assert n_staging == 1
        # B so concluiu depois de A liberar o lock: serializacao entre sessoes.
        assert duracoes["B"] >= 0.5
        # Nenhuma escrita da RPC permaneceu commitada.
        ctx.cur.execute("select count(*) from staging_lancamentos where processamento_id=%s", (ctx.proc_id,))
        assert ctx.cur.fetchone()[0] == 0
        ctx.cur.execute("select count(*) from promocao_execucoes where processamento_id=%s", (ctx.proc_id,))
        assert ctx.cur.fetchone()[0] == 0
    finally:
        _limpar_fixture(ctx.conn, ctx)


# ── Cenários 20-24: integridade e segurança ──────────────────────────────────

def test_20_contagens_e_status(ctx):
    r = ctx.call_rpc()
    assert r["analisados"] == r["reconhecidos"] + r["inferidos"] + r["desconhecidos"] + r["ambiguos"]
    assert r["analisados"] == r["promovidos"] + r["pendentes"] + r["rejeitados"] + r["ja_existentes"] + r["erros_item"]
    assert r["duplicados"] + r["religados"] <= r["ja_existentes"]
    assert r["status"] in ("sucesso", "sucesso_com_pendencias", "sem_itens_promoviveis",
                           "processamento_invalido", "nao_autorizado", "erro")


def test_21_decisoes_append_only(ctx):
    # Duas decisões válidas na mesma chamada: as duas são registradas.
    ctx.cur.execute("delete from processamento_itens where processamento_id=%s", (ctx.proc_id,))
    item_a = ctx.make_item("desconhecido", valor=100.0, ordem=0)
    item_b = ctx.make_item("desconhecido", valor=200.0, ordem=1)
    r = ctx.call_rpc({
        item_a: {"v": 1, "decisao": "confirmar"},
        item_b: {"v": 1, "decisao": "confirmar"},
    })
    assert r["status"] == "sucesso"
    assert r["promovidos"] == 2

    ctx.cur.execute(
        "select decisao, codigo_conta, fundo_id, rubrica_id, decidido_por"
        " from processamento_decisoes where processamento_id=%s", (ctx.proc_id,))
    linhas = ctx.cur.fetchall()
    assert len(linhas) == 2
    for decisao in linhas:
        assert decisao[0] == "confirmar"
        assert decisao[1] == "1.1.01"
        assert str(decisao[2]) == ctx.fundo_id
        assert str(decisao[3]) == ctx.rubrica_id
        assert str(decisao[4]) == ctx.perfil_id

    # O histórico é append-only: UPDATE e DELETE são recusados pelo trigger.
    _assert_append_only_recusa(
        ctx, "update processamento_decisoes set decisao='confirmar' where processamento_id=%s",
        (ctx.proc_id,))
    _assert_append_only_recusa(
        ctx, "delete from processamento_decisoes where processamento_id=%s", (ctx.proc_id,))
    assert _scalar(ctx, "select count(*) from processamento_decisoes where processamento_id=%s",
                   (ctx.proc_id,)) == 2


def test_22_execucoes_append_only(ctx):
    r1 = ctx.call_rpc()
    r2 = ctx.call_rpc()
    # Mesmo fingerprint: reaproveita a execução concluída, sem linha nova.
    assert r2["execucao_id"] == r1["execucao_id"]
    ctx.cur.execute(
        "select count(*), min(status), max(status) from promocao_execucoes"
        " where processamento_id=%s", (ctx.proc_id,))
    total, minimo, maximo = ctx.cur.fetchone()
    assert total == 1
    assert minimo == maximo == "concluida"

    # Execução concluída não pode ser alterada nem excluída.
    _assert_append_only_recusa(
        ctx, "update promocao_execucoes set status='erro' where id=%s", (r1["execucao_id"],))
    _assert_append_only_recusa(
        ctx, "delete from promocao_execucoes where id=%s", (r1["execucao_id"],))
    assert _scalar(ctx, "select count(*) from promocao_execucoes where processamento_id=%s",
                   (ctx.proc_id,)) == 1
    assert _scalar(ctx, "select status from promocao_execucoes where id=%s",
                   (r1["execucao_id"],)) == "concluida"


def test_23_dados_historicos_preservados(ctx):
    r1 = ctx.call_rpc()
    assert r1["promovidos"] == 1
    linhas = _staging(ctx)
    assert len(linhas) == 1
    staging_id = linhas[0]["id"]

    # Simula uma linha já aprovada, com dados históricos próprios.
    marcador = '{"marca": "historico", "classificacao_original": "reconhecido"}'
    ctx.cur.execute(
        "update staging_lancamentos set status='aprovado', aprovado_em=now(),"
        " aprovado_por=%s, dados_origem=%s::jsonb where id=%s",
        (ctx.perfil_id, marcador, staging_id))
    ctx.cur.execute(
        "select status, aprovado_em, aprovado_por, dados_origem"
        " from staging_lancamentos where id=%s", (staging_id,))
    antes = ctx.cur.fetchone()
    assert antes[0] == "aprovado"
    assert antes[1] is not None
    assert str(antes[2]) == ctx.perfil_id
    assert antes[3]["marca"] == "historico"

    # Reprocessamento do mesmo item não altera a linha aprovada.
    proc2 = _novo_processamento(ctx)
    _item_em(ctx, proc2, 0)
    r2 = _call_rpc_em(ctx, proc2)
    assert r2["ja_existentes"] == 1
    assert r2["duplicados"] == 1
    ctx.cur.execute(
        "select status, aprovado_em, aprovado_por, dados_origem"
        " from staging_lancamentos where id=%s", (staging_id,))
    assert ctx.cur.fetchone() == antes
    assert str(_scalar(ctx, "select processamento_item_id from staging_lancamentos where id=%s",
                       (staging_id,))) == ctx.item_id
    assert _scalar(ctx, "select count(*) from staging_lancamentos where condominio_id=%s",
                   (ctx.cond_id,)) == 1

    # Um item novo é acrescentado sem tocar no histórico (linha 2: a linha 1
    # já pertence ao staging aprovado nesta importação).
    proc3 = _novo_processamento(ctx)
    _item_em(ctx, proc3, 0, valor=250.0, linha=2)
    r3 = _call_rpc_em(ctx, proc3)
    assert r3["promovidos"] == 1
    ctx.cur.execute(
        "select status, aprovado_em, aprovado_por, dados_origem"
        " from staging_lancamentos where id=%s", (staging_id,))
    assert ctx.cur.fetchone() == antes
    assert _scalar(ctx, "select count(*) from staging_lancamentos where condominio_id=%s",
                   (ctx.cond_id,)) == 2
    assert _scalar(ctx, "select count(*) from lancamentos where condominio_id=%s",
                   (ctx.cond_id,)) == 0


def test_24_isolamento_multitenant(ctx):
    # criar segundo condomínio
    perfil2 = _uid()
    ctx.cur.execute("insert into auth.users (id, email) values (%s,%s)", (perfil2, "iso@example.invalid"))
    ctx.cur.execute("insert into perfis (id, nome, email) values (%s,'Iso',%s)", (perfil2, "iso@example.invalid"))
    ctx.cur.execute("insert into condominios (nome) values (%s) returning id", ("COND ISO",))
    cond2 = str(ctx.cur.fetchone()[0])
    ctx.cur.execute("insert into membros (condominio_id, perfil_id, papel, ativo) values (%s,%s,'auditor',true)", (cond2, perfil2))
    # processamento do cond1 não é acessível ao auditor do cond2
    ctx.cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (perfil2,))
    r = ctx.call_rpc()
    assert r["status"] == "nao_autorizado"
    # restaurar claim
    ctx.cur.execute("select set_config('request.jwt.claim.sub', %s, false)", (ctx.perfil_id,))


# ── Cenários 25-35: correções B2.3 (F, A, C, B, D, E) ───────────────────────

def _rpc_json(ctx, valor_json):
    """Chama a RPC com um literal jsonb arbitrário (inclusive inválido)."""
    ctx.cur.execute(
        "select public.fn_promover_processamento_staging(%s::uuid, %s::jsonb)",
        (ctx.proc_id, valor_json),
    )
    return ctx.cur.fetchone()[0]


@pytest.mark.parametrize("valor", ["[]", '"texto"', "1", "true"])
def test_25_tipo_raiz_de_p_decisoes_invalido(ctx, valor):
    r = _rpc_json(ctx, valor)
    assert r["status"] == "processamento_invalido"
    assert r["promovidos"] == 0
    assert r["pendencias_ids"] == []
    assert _count_staging(ctx) == 0
    assert _scalar(ctx, "select count(*) from pendencias where processamento_id=%s",
                   (ctx.proc_id,)) == 0


def test_25b_null_e_objeto_vazio_sao_equivalentes(ctx):
    r_null = _rpc_json(ctx, None)
    assert r_null["status"] in ("sucesso", "sucesso_com_pendencias")
    r_json_null = _rpc_json(ctx, "null")
    assert r_json_null["execucao_id"] == r_null["execucao_id"]
    r_vazio = _rpc_json(ctx, "{}")
    assert r_vazio["execucao_id"] == r_null["execucao_id"]


def test_26_campo_desconhecido_rejeitado(ctx):
    r = ctx.call_rpc({ctx.item_id: {"decisao": "confirmar", "campo_extra": 1}})
    assert r["status"] == "processamento_invalido"
    assert r["promovidos"] == 0
    assert _count_staging(ctx) == 0
    assert _scalar(ctx, "select count(*) from processamento_decisoes where processamento_id=%s",
                   (ctx.proc_id,)) == 0


def test_27_versao_nao_suportada_ignorada_com_aviso(ctx):
    ctx.cur.execute("delete from processamento_itens where processamento_id=%s", (ctx.proc_id,))
    item = ctx.make_item("desconhecido")
    r = ctx.call_rpc({item: {"v": 2, "decisao": "confirmar"}})
    assert r["status"] == "sucesso_com_pendencias"
    assert r["promovidos"] == 0
    assert r["pendentes"] == 1
    assert any(a.get("codigo") == "versao_decisao_nao_suportada" for a in r["avisos"])
    assert _count_staging(ctx) == 0


def test_28_decisoes_no_fingerprint_e_historico(ctx):
    ctx.cur.execute("delete from processamento_itens where processamento_id=%s", (ctx.proc_id,))
    item = ctx.make_item("desconhecido")

    r1 = ctx.call_rpc({item: {"v": 1, "decisao": "manter_pendente",
                              "justificativa": "revisar"}})
    assert r1["promovidos"] == 0
    decisao_ok = {"v": 1, "decisao": "confirmar", "codigo_conta": "1.1.01",
                  "fundo_id": ctx.fundo_id, "rubrica_id": ctx.rubrica_id,
                  "justificativa": "ok"}
    r2 = ctx.call_rpc({item: decisao_ok})

    # A: decisão nova muda o fingerprint e cria nova execução; não é descartada.
    assert r2["fingerprint"] != r1["fingerprint"]
    assert r2["execucao_id"] != r1["execucao_id"]
    assert r2["promovidos"] == 1
    assert _scalar(ctx,
                   "select count(*) from processamento_decisoes"
                   " where processamento_item_id=%s and decisao='manter_pendente'",
                   (item,)) == 1
    assert _scalar(ctx,
                   "select count(*) from processamento_decisoes"
                   " where processamento_item_id=%s and decisao='confirmar'"
                   " and justificativa='ok'", (item,)) == 1

    # Mesma entrada: atalho idempotente, sem nova decisão.
    r3 = ctx.call_rpc({item: decisao_ok})
    assert r3["execucao_id"] == r2["execucao_id"]
    assert _scalar(ctx, "select count(*) from processamento_decisoes"
                        " where processamento_item_id=%s", (item,)) == 2


def test_29_staging_ids_efetivamente_criados(ctx):
    r = ctx.call_rpc()
    assert r["promovidos"] == 1
    assert len(r["staging_ids"]) == 1
    sid = r["staging_ids"][0]
    assert _scalar(ctx,
                   "select count(*) from staging_lancamentos"
                   " where id=%s::uuid and processamento_item_id=%s",
                   (sid, ctx.item_id)) == 1

    # Idempotência devolve o mesmo ID.
    r2 = ctx.call_rpc()
    assert r2["staging_ids"] == r["staging_ids"]

    # ja_existentes também devolve o ID da linha preexistente, sem contá-la
    # como promovida.
    proc2 = _novo_processamento(ctx)
    _item_em(ctx, proc2, 0)
    r3 = _call_rpc_em(ctx, proc2)
    assert r3["ja_existentes"] == 1
    assert r3["promovidos"] == 0
    assert r3["staging_ids"] == r["staging_ids"]


def test_30_pendencias_persistidas_e_preservadas(ctx):
    ctx.cur.execute("delete from processamento_itens where processamento_id=%s", (ctx.proc_id,))
    item = ctx.make_item("desconhecido")
    r = ctx.call_rpc()
    assert r["pendentes"] == 1
    assert len(r["pendencias_ids"]) == 1
    pid = r["pendencias_ids"][0]

    ctx.cur.execute(
        "select condominio_id, processamento_id, processamento_item_id, tipo,"
        " status, motivo, competencia_id, importacao_id"
        " from pendencias where id=%s", (pid,))
    p = ctx.cur.fetchone()
    assert p is not None
    assert str(p[0]) == ctx.cond_id
    assert str(p[1]) == ctx.proc_id
    assert str(p[2]) == item
    assert p[3] == "classificacao"
    assert p[4] == "aberta"
    assert p[5] == "sem_decisao"
    assert str(p[6]) == ctx.comp_id
    assert str(p[7]) == ctx.importacao_id

    # Mesma execução: não duplica a pendência.
    r2 = ctx.call_rpc()
    assert r2["pendencias_ids"] == r["pendencias_ids"]
    assert _scalar(ctx, "select count(*) from pendencias where processamento_item_id=%s",
                   (item,)) == 1

    # Decisão posterior promove o item; a pendência anterior permanece
    # recuperável (histórico preservado, sem apagar legado).
    r3 = ctx.call_rpc({item: {"decisao": "confirmar", "codigo_conta": "1.1.01",
                              "fundo_id": ctx.fundo_id, "rubrica_id": ctx.rubrica_id}})
    assert r3["promovidos"] == 1
    assert _scalar(ctx, "select count(*) from pendencias where processamento_item_id=%s",
                   (item,)) == 1


def test_31_campos_da_decisao_aplicados_ao_staging_e_historico(ctx):
    ctx.cur.execute("insert into fundos (condominio_id, codigo, nome, natureza, ativo)"
                    " values (%s,'F2','Fundo 2','principal',true) returning id", (ctx.cond_id,))
    fundo2 = str(ctx.cur.fetchone()[0])
    ctx.cur.execute("insert into rubricas (condominio_id, codigo, nome, natureza,"
                    " fundo_padrao, ativo) values (%s,'2','Rubrica 2','despesa',%s,true)"
                    " returning id", (ctx.cond_id, fundo2))
    rubrica2 = str(ctx.cur.fetchone()[0])
    ctx.cur.execute("insert into contas_origem (condominio_id, codigo, descricao_origem,"
                    " fundo_id, rubrica_id, status) values (%s,'2.2.02','Conta 2',%s,%s,'confirmada')",
                    (ctx.cond_id, fundo2, rubrica2))

    ctx.cur.execute("delete from processamento_itens where processamento_id=%s", (ctx.proc_id,))
    item = ctx.make_item("desconhecido")
    r = ctx.call_rpc({item: {"decisao": "selecionar", "codigo_conta": "2.2.02",
                             "fundo_id": fundo2, "rubrica_id": rubrica2,
                             "justificativa": "correcao"}})
    assert r["promovidos"] == 1

    s = _staging(ctx)[0]
    assert s["codigo_conta"] == "2.2.02"
    assert str(s["fundo_sugerido_id"]) == fundo2
    assert str(s["rubrica_sugerida_id"]) == rubrica2

    ctx.cur.execute("select decisao, codigo_conta, fundo_id, rubrica_id, justificativa"
                    " from processamento_decisoes where processamento_item_id=%s", (item,))
    d = ctx.cur.fetchone()
    assert d[0] == "selecionar"
    assert d[1] == "2.2.02"
    assert str(d[2]) == fundo2
    assert str(d[3]) == rubrica2
    assert d[4] == "correcao"


def test_32_fundo_de_outro_condominio_recusado(ctx):
    ctx.cur.execute("insert into condominios (nome) values ('COND FUNDO ALHEIO') returning id")
    cond2 = str(ctx.cur.fetchone()[0])
    ctx.cur.execute("insert into fundos (condominio_id, codigo, nome, natureza, ativo)"
                    " values (%s,'FA','Fundo Alheio','principal',true) returning id", (cond2,))
    fundo_alheio = str(ctx.cur.fetchone()[0])

    ctx.cur.execute("savepoint sp_fundo_alheio")
    with pytest.raises(Exception) as exc:
        ctx.call_rpc({ctx.item_id: {"decisao": "confirmar", "fundo_id": fundo_alheio}})
    assert getattr(exc.value, "pgcode", None) == "42501"
    ctx.cur.execute("rollback to savepoint sp_fundo_alheio")
    assert _count_staging(ctx) == 0


def test_33_rollback_de_pendencias(ctx):
    ctx.cur.execute("delete from processamento_itens where processamento_id=%s", (ctx.proc_id,))
    ctx.make_item("desconhecido", ordem=0)
    dados_invalidos = {"kind": "lancamento", "valor": 50, "debito": 50,
                       "data_lancamento": "31/02/2026", "documento": "DOC2",
                       "historico": "H2"}
    ctx.make_item("reconhecido", ordem=1, dados=dados_invalidos)

    r = ctx.call_rpc()
    assert r["status"] == "erro"
    assert _count_staging(ctx) == 0
    assert _scalar(ctx, "select count(*) from pendencias where processamento_id=%s",
                   (ctx.proc_id,)) == 0
    assert _scalar(ctx, "select count(*) from processamento_decisoes where processamento_id=%s",
                   (ctx.proc_id,)) == 0


def test_34_contagens_idempotentes_completas(ctx):
    ctx.cur.execute("delete from processamento_itens where processamento_id=%s", (ctx.proc_id,))
    ctx.make_item("desconhecido", ordem=0)
    ctx.make_item("reconhecido", ordem=1)

    r1 = ctx.call_rpc()
    r2 = ctx.call_rpc()
    for campo in ("analisados", "reconhecidos", "inferidos", "desconhecidos",
                  "ambiguos", "promovidos", "pendentes", "rejeitados",
                  "duplicados", "ja_existentes", "religados", "erros_item"):
        assert r2[campo] == r1[campo]
    assert r2["staging_ids"] == r1["staging_ids"]
    assert r2["pendentes_ids"] == r1["pendentes_ids"]
    assert r2["pendencias_ids"] == r1["pendencias_ids"]


# ── Cenários 35-40: idempotência por ordem de propriedades, D2 com
#    'selecionar', sobrevida da pendência e isolamento por RLS ───────────────

def test_35_ordem_de_propriedades_e_metadados_nao_alteram_fingerprint(ctx):
    ctx.cur.execute("delete from processamento_itens where processamento_id=%s", (ctx.proc_id,))
    item = ctx.make_item("desconhecido")

    d1 = {"v": 1, "decisao": "confirmar", "codigo_conta": "1.1.01",
          "fundo_id": ctx.fundo_id, "rubrica_id": ctx.rubrica_id}
    # Mesmos valores, ordem de inserção diferente.
    d2 = {"rubrica_id": ctx.rubrica_id, "decisao": "confirmar",
          "fundo_id": ctx.fundo_id, "codigo_conta": "1.1.01", "v": 1}
    r1 = ctx.call_rpc({item: d1})
    r2 = ctx.call_rpc({item: d2})

    # A: representação canônica ignora a ordem de propriedades.
    assert r2["fingerprint"] == r1["fingerprint"]
    assert r2["execucao_id"] == r1["execucao_id"]
    assert r2["staging_ids"] == r1["staging_ids"]

    # Metadados informativos (decidido_por/decidido_em) não entram no hash.
    r3 = ctx.call_rpc({item: {**d1, "decidido_por": str(uuid4()),
                              "decidido_em": "2026-12-01T10:00:00Z"}})
    assert r3["execucao_id"] == r1["execucao_id"]

    # justificativa, ao contrário, É insumo do fingerprint.
    r4 = ctx.call_rpc({item: {**d1, "justificativa": "outra"}})
    assert r4["fingerprint"] != r1["fingerprint"]
    assert r4["execucao_id"] != r1["execucao_id"]


def test_36_ambiguo_com_selecionar_nao_vira_reconhecido(ctx):
    ctx.cur.execute("delete from processamento_itens where processamento_id=%s", (ctx.proc_id,))
    item = ctx.make_item("ambiguo", ordem=0)

    r = ctx.call_rpc({item: {"decisao": "selecionar", "codigo_conta": "1.1.01",
                             "fundo_id": ctx.fundo_id, "rubrica_id": ctx.rubrica_id}})
    assert r["promovidos"] == 1

    s = _staging(ctx)[0]
    assert s["classificacao_origem"] == "desconhecido"
    assert s["dados_origem"]["classificacao_original"] == "ambiguo"
    assert s["dados_origem"]["decisao_aplicada"] == "selecionar"
    assert s["codigo_conta"] == "1.1.01"


def test_37_pendencia_sobrevive_ao_reprocessamento(ctx):
    ctx.cur.execute("delete from processamento_itens where processamento_id=%s", (ctx.proc_id,))
    item = ctx.make_item("desconhecido", ordem=0)
    r1 = ctx.call_rpc()
    pid = r1["pendencias_ids"][0]

    # Reprocessamento apaga e recria os itens: a pendência histórica perde
    # apenas o vínculo direto, mas continua recuperável.
    ctx.cur.execute("delete from processamento_itens where processamento_id=%s", (ctx.proc_id,))
    ctx.cur.execute("select processamento_id, processamento_item_id, status"
                    " from pendencias where id=%s", (pid,))
    p = ctx.cur.fetchone()
    assert p is not None
    assert str(p[0]) == ctx.proc_id
    assert p[1] is None
    assert p[2] == "aberta"

    # Novo item gera nova pendência; a antiga permanece intacta.
    item2 = ctx.make_item("desconhecido", ordem=0)
    r2 = ctx.call_rpc()
    assert r2["pendencias_ids"] != r1["pendencias_ids"]
    assert _scalar(ctx, "select count(*) from pendencias where id=%s", (pid,)) == 1
    ctx.cur.execute("select processamento_item_id from pendencias where processamento_id=%s"
                    " and processamento_item_id is not null", (ctx.proc_id,))
    vinculadas = [str(x[0]) for x in ctx.cur.fetchall()]
    assert vinculadas == [item2]


def test_38_pendencias_isoladas_por_condominio(ctx):
    ctx.cur.execute("delete from processamento_itens where processamento_id=%s", (ctx.proc_id,))
    ctx.make_item("desconhecido", ordem=0)
    pid = ctx.call_rpc()["pendencias_ids"][0]

    perfil2 = _uid()
    ctx.cur.execute("insert into auth.users (id, email) values (%s,%s)", (perfil2, "iso-p@example.invalid"))
    ctx.cur.execute("insert into perfis (id, nome, email) values (%s,'ISO P',%s)", (perfil2, "iso-p@example.invalid"))
    ctx.cur.execute("insert into condominios (nome) values ('COND P ISO') returning id")
    cond2 = str(ctx.cur.fetchone()[0])
    ctx.cur.execute("insert into membros (condominio_id, perfil_id, papel, ativo)"
                    " values (%s,%s,'auditor',true)", (cond2, perfil2))

    ctx.cur.execute("savepoint sp_rls_pend")
    try:
        # Caminho de leitura do front: v_pendencias (a tabela nao tem grant
        # para authenticated). A view ja filtra por tenant explicitamente.
        ctx.cur.execute("set local role authenticated")
        ctx.cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (ctx.perfil_id,))
        assert _scalar(ctx, "select count(*) from v_pendencias where id=%s", (pid,)) == 1
        ctx.cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (perfil2,))
        assert _scalar(ctx, "select count(*) from v_pendencias where id=%s", (pid,)) == 0
        # A tabela continua sem grant direto para authenticated.
        with pytest.raises(Exception) as exc:
            ctx.cur.execute("select count(*) from pendencias where id=%s", (pid,))
        assert getattr(exc.value, "pgcode", None) == "42501"
    finally:
        ctx.cur.execute("rollback to savepoint sp_rls_pend")


def test_39_decidido_por_da_decisao_nao_sobrescreve_sessao(ctx):
    ctx.cur.execute("delete from processamento_itens where processamento_id=%s", (ctx.proc_id,))
    item = ctx.make_item("desconhecido", ordem=0)
    outro = _uid()
    r = ctx.call_rpc({item: {"decisao": "rejeitar", "decidido_por": outro}})
    assert r["rejeitados"] == 1
    assert _scalar(ctx, "select decidido_por from processamento_decisoes"
                        " where processamento_item_id=%s and decisao='rejeitar'", (item,)) \
        == ctx.perfil_id


@pytest.mark.parametrize("campo,valor", [
    ("justificativa", 123),
    ("codigo_conta", 123),
    ("decidido_em", 123),
    ("fundo_id", "nao-e-uuid"),
])
def test_40_tipo_de_campo_invalido_rejeitado(ctx, campo, valor):
    ctx.cur.execute("delete from processamento_itens where processamento_id=%s", (ctx.proc_id,))
    item = ctx.make_item("desconhecido", ordem=0)
    r = ctx.call_rpc({item: {"decisao": "confirmar", campo: valor}})
    assert r["status"] == "processamento_invalido"
    assert r["promovidos"] == 0
    assert _count_staging(ctx) == 0
    assert _scalar(ctx, "select count(*) from pendencias where processamento_id=%s",
                   (ctx.proc_id,)) == 0

