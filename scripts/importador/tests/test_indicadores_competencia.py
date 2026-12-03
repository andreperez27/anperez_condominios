# -*- coding: utf-8 -*-
"""Testes do catalogo e da RPC de indicadores (E6.7.2-A).

Dados SINTETICOS em transacao sempre revertida. Nenhum documento real de
outubro/2026 e utilizado e nenhum indicador e calculado no Python.
"""

from __future__ import annotations

from types import SimpleNamespace
from uuid import uuid4

import pytest
from psycopg2.extras import Json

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
            "insert into auth.users (id, email) values (%s, 'indicadores@example.invalid')",
            (perfil,),
        )
        cur.execute(
            "insert into perfis (id, nome, email) values (%s, 'INDICADORES', 'indicadores@example.invalid')",
            (perfil,),
        )

        ids = {}
        for sigla in ("A", "B"):
            cur.execute(
                "insert into condominios (nome) values (%s) returning id",
                (f"COND INDICADORES {sigla}",),
            )
            ids[sigla] = str(cur.fetchone()[0])
            cur.execute(
                "insert into membros (condominio_id, perfil_id, papel, ativo)"
                " values (%s, %s, 'auditor', true)",
                (ids[sigla], perfil),
            )
            cur.execute(
                "insert into competencias (condominio_id, ano, mes, data_inicio, data_fim)"
                " values (%s, 2026, 10, '2026-10-01', '2026-10-31') returning id",
                (ids[sigla],),
            )
            ids[f"comp{sigla}"] = str(cur.fetchone()[0])
            for tipo in ("extrato", "balancete", "despesas_locais", "extrato_aplicacao"):
                if sigla == "B" and tipo != "extrato":
                    continue
                cur.execute(
                    "insert into config_documentos_esperados (condominio_id, tipo, nome,"
                    " fonte, layouts_aceitos, ordem, pendencia_auditor, ativo, extensoes_aceitas)"
                    " values (%s, %s, %s, 'extrato', ARRAY['t'], 1, true, true, ARRAY['xlsx'])",
                    (ids[sigla], tipo, tipo.upper()),
                )

        cond = ids["A"]
        comp = ids["compA"]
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
            " values (%s, '1.1.01', 'CONTA', %s, %s, 'confirmada', 'CONTA', 'caixa_local', true),"
            "        (%s, '1.1.02', 'CONTA SEM RUBRICA', %s, null, 'confirmada',"
            " 'CONTA', 'caixa_local', true)",
            (cond, fundo, rubrica, cond, fundo),
        )
        cur.execute(
            "insert into fontes_importacao (condominio_id, fonte, nome_arquivo,"
            " caminho_relativo, hash_sha256, tamanho_bytes, layout, competencia_id, status,"
            " tipo_envio) values (%s, 'extrato', 'e.xlsx', 'e.xlsx', %s, 1, 't', %s,"
            " 'importado', 'extrato') returning id",
            (cond, str(uuid4()).replace("-", "")[:64], comp),
        )
        fonte = str(cur.fetchone()[0])
        cur.execute(
            "insert into importacoes (fonte_id, competencia_id, status)"
            " values (%s, %s, 'em_andamento') returning id",
            (fonte, comp),
        )
        imp = str(cur.fetchone()[0])

        def lancamento(valor=100, tipo="credito", classificar=True):
            sid = str(uuid4())
            codigo = "1.1.01" if classificar else "1.1.02"
            cur.execute(
                "insert into staging_lancamentos (id, importacao_id, fonte_id, condominio_id,"
                " competencia_ano, competencia_mes, linha_origem, texto_origem, data_lancamento,"
                " codigo_conta, descricao_conta, historico, valor, tipo_movimento,"
                " fundo_sugerido_id, rubrica_sugerida_id, chave_natural, numero_ocorrencia, status)"
                " values (%s,%s,%s,%s,2026,10,%s,'TESTE','2026-10-05',%s,'CONTA','TESTE',%s,%s,"
                " %s,%s,%s,1,'novo') returning id",
                (sid, imp, fonte, cond, int(sid[:4], 16) % 100 + 1, codigo, valor, tipo,
                 fundo, rubrica if classificar else None, hashlib_md5(sid)),
            )
            cur.execute(
                "select * from fn_aprovar_staging(%s::uuid, %s::uuid[], '{}'::jsonb)",
                (imp, [sid]),
            )
            return sid

        def hashlib_md5(texto):
            import hashlib

            return hashlib.sha256(texto.encode()).hexdigest()

        declarado = {
            "saldo_inicial": 10.0,
            "saldo_final": 110.0,
            "creditos": 100.0,
            "debitos": 0.0,
        }

        def gravar_declarado(**sobrescrever):
            dados = dict(declarado)
            dados.update(sobrescrever)
            if dados["saldo_inicial"] is None or dados["saldo_final"] is None:
                cur.execute(
                    "delete from extrato_resumo_competencia where competencia_id=%s", (comp,)
                )
                return
            cur.execute(
                "insert into extrato_resumo_competencia (condominio_id, competencia_id,"
                " fonte_id, importacao_id, saldo_inicial_declarado, saldo_final_declarado,"
                " creditos_declarados, debitos_declarados, creditos_calculados,"
                " debitos_calculados, saldo_calculado)"
                " values (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)"
                " on conflict (competencia_id, fonte_id) do update set"
                " saldo_inicial_declarado=excluded.saldo_inicial_declarado,"
                " saldo_final_declarado=excluded.saldo_final_declarado",
                (cond, comp, fonte, imp, dados["saldo_inicial"], dados["saldo_final"],
                 dados["creditos"], dados["debitos"], dados["creditos"],
                 dados["debitos"], dados["saldo_inicial"] + dados["creditos"]),
            )

        cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (perfil,))

        def indicadores(competencia_id=None):
            cur.execute(
                "select fn_indicadores_competencia(%s::uuid)", (competencia_id or comp,)
            )
            return cur.fetchone()[0]

        def por_codigo(codigo, competencia_id=None):
            dados = indicadores(competencia_id)
            return next(i for i in dados["indicadores"] if i["codigo"] == codigo)

        def executar(sql, params=()):
            cur.execute(sql, params)
            return cur.fetchone()

        yield SimpleNamespace(
            conn=conn, cur=cur, cond=cond, cond_b=ids["B"], comp=comp,
            comp_b=ids["compB"], fonte=fonte, perfil=perfil,
            lancamento=lancamento, gravar_declarado=gravar_declarado,
            indicadores=indicadores, por_codigo=por_codigo, executar=executar,
            compilar=lambda: (cur.execute("select fn_compilar_competencia(%s::uuid)", (comp,)), cur.fetchone()[0])[1],
        )
    finally:
        conn.rollback()
        conn.close()


def test_catalogo_tem_metadados_separados(ctx):
    dados = ctx.indicadores()
    assert len(dados["indicadores"]) == 15
    i = dados["indicadores"][0]
    assert {"natureza", "estado_analitico", "valor", "fonte_documental", "limitacao"} <= set(i)
    assert i["natureza"] in ("declarada", "calculada", "verificada")
    assert i["estado_analitico"] in ("calculado", "complementado", "conciliado",
                                     "pendente_documentacao", "divergencia_esclarecer")


def test_extrato_com_saldo_inicial_e_final(ctx):
    ctx.lancamento()
    ctx.gravar_declarado()
    assert ctx.por_codigo("saldo_inicial")["valor"] == 10.0
    assert ctx.por_codigo("saldo_final")["valor"] == 110.0
    assert ctx.por_codigo("saldo_inicial")["natureza"] == "declarada"


def test_extrato_sem_saldo_inicial(ctx):
    ctx.lancamento()
    ctx.gravar_declarado(saldo_inicial=None)
    i = ctx.por_codigo("saldo_inicial")
    assert i["valor"] is None
    assert i["disponivel"] is False


def test_extrato_sem_saldo_final(ctx):
    ctx.lancamento()
    ctx.gravar_declarado(saldo_final=None)
    i = ctx.por_codigo("saldo_final")
    assert i["valor"] is None
    assert i["disponivel"] is False


def test_extrato_com_creditos_e_debitos(ctx):
    ctx.lancamento(100, "credito")
    ctx.lancamento(30, "debito")
    assert ctx.por_codigo("receitas")["valor"] >= 100
    assert ctx.por_codigo("despesas")["valor"] >= 30
    assert ctx.por_codigo("movimentacao_liquida")["valor"] >= 70


def test_itens_sem_classificacao(ctx):
    ctx.lancamento(classificar=False)
    i = ctx.por_codigo("itens_sem_classificacao")
    assert i["valor"] >= 1, ctx.executar(
        "select count(*) from lancamentos where condominio_id=%s", (ctx.cond,)
    )
    assert i["detalhes"]["valor_total"] > 0


def test_sem_balancete(ctx):
    ctx.lancamento()
    i = ctx.por_codigo("saldos_por_fundo")
    assert i["disponivel"] is False
    assert i["valor"] is None
    assert i["estado_analitico"] == "pendente_documentacao"


def test_sem_caixa_local(ctx):
    ctx.lancamento()
    i = ctx.por_codigo("caixa_local")
    assert i["disponivel"] is False
    assert "complementar" in (i["limitacao"] or "")


def test_condominio_sem_aplicacoes_btg_opcional(ctx):
    ctx.lancamento()
    i = ctx.por_codigo("aplicacoes_financeiras")
    assert i["disponivel"] is False
    assert "Instituicao" in (i["limitacao"] or "")
    assert ctx.indicadores(ctx.comp_b)["estado_analitico"] == "pendente_documentacao"


def test_calculado_mas_nao_conciliado(ctx):
    ctx.lancamento()
    ctx.compilar()
    dados = ctx.indicadores()
    assert dados["estado_analitico"] != "conciliado"
    assert ctx.por_codigo("receitas")["natureza"] == "calculada"


def test_declarado_mas_nao_verificado(ctx):
    ctx.lancamento()
    ctx.gravar_declarado()
    ctx.compilar()
    i = ctx.por_codigo("saldo_inicial")
    assert i["natureza"] == "declarada"
    assert i["natureza"] != "verificada"


def test_pendencia_que_limita(ctx):
    ctx.lancamento()
    ctx.cur.execute(
        "insert into pendencias (condominio_id, tipo, origem, gravidade, titulo,"
        " descricao, status, competencia_id, impacto)"
        " values (%s,'classificacao','importacao','media','Pendencia limite',"
        " 'Falta rubrica','aberta',%s,'limita')",
        (ctx.cond, ctx.comp),
    )
    pendencias = ctx.por_codigo("receitas")["pendencias"]
    assert any(p["impacto"] == "limita" for p in pendencias)


def test_pendencia_que_impede(ctx):
    ctx.lancamento()
    ctx.cur.execute(
        "insert into pendencias (condominio_id, tipo, origem, gravidade, titulo,"
        " descricao, status, competencia_id, impacto)"
        " values (%s,'documento_faltante','importacao','alta','Pendencia bloqueio',"
        " 'Falta documento','aberta',%s,'impede')",
        (ctx.cond, ctx.comp),
    )
    pendencias = ctx.por_codigo("itens_sem_classificacao")["pendencias"]
    assert any(p["impacto"] == "impede" for p in pendencias)


def test_evolucao_sem_interpolacao(ctx):
    ctx.lancamento()
    serie = ctx.por_codigo("evolucao_mensal")["serie"]
    assert all(p["ano"] == 2026 and p["mes"] == 10 for p in serie)


def test_isolamento_entre_condominios(ctx):
    ctx.lancamento()
    ctx.gravar_declarado()
    dados_b = ctx.indicadores(ctx.comp_b)
    assert dados_b["condominio_id"] == ctx.cond_b
    assert dados_b["indicadores"][0]["valor"] is None
    ctx.cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (str(uuid4()),))
    with pytest.raises(Exception) as erro:
        ctx.indicadores()
    assert getattr(erro.value, "pgcode", None) == "42501"


def test_valores_ausentes_nao_viram_zero(ctx):
    ctx.lancamento()
    ctx.gravar_declarado(saldo_inicial=None)
    i = ctx.por_codigo("saldo_inicial")
    assert i["valor"] is None
    assert i["valor"] != 0
