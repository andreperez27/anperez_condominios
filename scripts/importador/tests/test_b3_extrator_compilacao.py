# -*- coding: utf-8 -*-
"""Testes de compatibilidade do extrator canonico B3 com a compilacao.

Fixtures SINTETICAS, transacao sempre revertida. Nenhum documento real de
outubro/2026 e nenhum valor do condominio sao utilizados.

O objetivo e' provar que os itens produzidos pelo extrator (dados.kind
`serie`, `composicao`, `caixa`, `aplicacao`) sao consumidos por
`public.fn_compilar_competencia(uuid)` sem dupla contagem e sem criar
lancamentos/staging.
"""

from __future__ import annotations

import json
import os
from types import SimpleNamespace
from uuid import uuid4

import pytest


def _conexao():
    return {
        "host": os.environ.get(
            "B3_TEST_DB_HOST", os.environ.get("B2_TEST_DB_HOST", "127.0.0.1")
        ),
        "port": int(
            os.environ.get("B3_TEST_DB_PORT", os.environ.get("B2_TEST_DB_PORT", "54322"))
        ),
        "user": os.environ.get(
            "B3_TEST_DB_USER", os.environ.get("B2_TEST_DB_USER", "postgres")
        ),
        "password": os.environ.get("PGPASSWORD", "postgres"),
        "dbname": os.environ.get(
            "B3_TEST_DB_NAME", os.environ.get("B2_TEST_DB_NAME", "postgres")
        ),
        "connect_timeout": int(
            os.environ.get("B3_TEST_DB_TIMEOUT", os.environ.get("B2_TEST_DB_TIMEOUT", "3"))
        ),
    }


def _ambiente_remoto():
    return os.environ.get("B3_TEST_DB_REMOTO") == "1" or os.environ.get(
        "B2_TEST_DB_REMOTO"
    ) == "1"


def _uid():
    return str(uuid4())


def _hash():
    return str(uuid4()).replace("-", "")[:64]


@pytest.fixture
def ctx():
    psycopg2 = pytest.importorskip("psycopg2")
    try:
        conn = psycopg2.connect(**_conexao())
    except Exception as exc:  # pragma: no cover - depende do ambiente
        if _ambiente_remoto():
            pytest.fail(f"conexao com o banco remoto falhou: {type(exc).__name__}: {exc}")
        pytest.skip("Supabase Local indisponivel")
    conn.autocommit = False
    cur = conn.cursor()

    try:
        perfil_id = _uid()
        email = "b3-" + _uid() + "@example.invalid"
        cur.execute("insert into auth.users (id, email) values (%s, %s)", (perfil_id, email))
        cur.execute("insert into perfis (id, nome, email) values (%s, 'B3', %s)", (perfil_id, email))

        cur.execute("insert into condominios (nome) values ('COND B3') returning id")
        cond_id = str(cur.fetchone()[0])
        cur.execute(
            "insert into membros (condominio_id, perfil_id, papel, ativo) values (%s,%s,'auditor',true)",
            (cond_id, perfil_id),
        )

        cur.execute(
            "insert into competencias (condominio_id, ano, mes, data_inicio, data_fim)"
            " values (%s,2026,10,'2026-10-01','2026-10-31') returning id",
            (cond_id,),
        )
        comp_id = str(cur.fetchone()[0])

        # Catalogo de documentos esperados (tipo_envio e' FK).
        catalogo = {
            "extrato": ("Extrato mensal", "extrato"),
            "balancete": ("Balancete mensal", "balancete"),
            "despesas_locais": ("Conta de despesas locais", "caixa_local"),
            "extrato_aplicacao": ("Extrato da aplicacao", "extrato"),
        }
        for tipo, (rotulo, fonte_enum) in catalogo.items():
            cur.execute(
                "insert into config_documentos_esperados (condominio_id, tipo, nome,"
                " fonte, layouts_aceitos, ordem, ativo)"
                " values (%s,%s,%s,%s,%s,100,true)",
                (cond_id, tipo, rotulo, fonte_enum, ["sintetico"]),
            )

        def fonte(tipo: str) -> str:
            fonte_enum = catalogo[tipo][1]
            cur.execute(
                "insert into fontes_importacao (condominio_id, fonte, nome_arquivo,"
                " caminho_relativo, hash_sha256, tamanho_bytes, layout, competencia_id,"
                " status, tipo_envio) values (%s,%s,%s,%s,%s,1,'sintetico',%s,'detectado',%s)"
                " returning id",
                (
                    cond_id,
                    fonte_enum,
                    f"{tipo}.sintetico",
                    f"{tipo}.sintetico",
                    _hash(),
                    comp_id,
                    tipo,
                ),
            )
            return str(cur.fetchone()[0])

        fonte_extrato = fonte("extrato")
        fonte_balancete = fonte("balancete")
        fonte_caixa = fonte("despesas_locais")
        fonte_aplicacao = fonte("extrato_aplicacao")

        cur.execute(
            "insert into fundos (condominio_id, codigo, nome, natureza, ativo)"
            " values (%s,'1','CONTA CONDOMINIO','principal',true) returning id",
            (cond_id,),
        )
        fundo_id = str(cur.fetchone()[0])
        cur.execute(
            "insert into fundos (condominio_id, codigo, nome, natureza, ativo)"
            " values (%s,'APL','APLICACAO FINANCEIRA','aplicacao_financeira',true) returning id",
            (cond_id,),
        )
        aplicacao_id = str(cur.fetchone()[0])

        cur.execute(
            "insert into rubricas (condominio_id, codigo, nome, natureza, fundo_padrao, ativo)"
            " values (%s,'1','DESPESAS COM PESSOAL','despesa',%s,true) returning id",
            (cond_id, fundo_id),
        )
        rubrica_id = str(cur.fetchone()[0])

        cur.execute(
            "insert into contas_origem (condominio_id, codigo, descricao_origem, fundo_id, rubrica_id, status, ativo)"
            " values (%s,'1001','CONDOMINIOS',%s,%s,'confirmada',true) returning id",
            (cond_id, fundo_id, rubrica_id),
        )

        def processamento(fonte_id: str, tipo: str) -> str:
            cur.execute(
                "insert into processamento_documentos (condominio_id, fonte_id,"
                " competencia_id, tipo_documento, hash_sha256, parser_versao, status,"
                " resultado) values (%s,%s,%s,%s,%s,%s,'processado','{}'::jsonb) returning id",
                (cond_id, fonte_id, comp_id, tipo, _hash(), "b3-" + _uid()[:8]),
            )
            return str(cur.fetchone()[0])

        proc_balancete = processamento(fonte_balancete, "balancete")
        proc_caixa = processamento(fonte_caixa, "despesas_locais")
        proc_aplicacao = processamento(fonte_aplicacao, "extrato_aplicacao")
        proc_extrato = processamento(fonte_extrato, "extrato")

        def item(proc_id: str, ordem: int, dados: dict, classificacao: str = "reconhecido"):
            cur.execute(
                "insert into processamento_itens (processamento_id, condominio_id, ordem,"
                " linha_origem, classificacao, codigo_conta, fundo_sugerido_id,"
                " rubrica_sugerida_id, confianca, dados, chave_natural)"
                " values (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s::jsonb,%s)",
                (
                    proc_id,
                    cond_id,
                    ordem,
                    ordem + 1,
                    classificacao,
                    dados.get("codigo_conta"),
                    dados.get("fundo_id"),
                    dados.get("rubrica_id"),
                    0.95,
                    json.dumps(dados),
                    _hash(),
                ),
            )

        # Itens exatamente no contrato emitido pelo extrator canonico.
        item(
            proc_balancete,
            0,
            {
                "kind": "serie",
                "bloco": "conta",
                "rubrica_alias": "CONTA CONDOMINIO",
                "rubrica_id": rubrica_id,
                "fundo_id": fundo_id,
                "saldo_anterior": 1000.00,
                "creditos": 10000.00,
                "debitos": 4000.00,
                "saldo": 7000.00,
            },
        )
        item(
            proc_balancete,
            1,
            {
                "kind": "composicao",
                "secao": "despesas_ordinarias",
                "categoria": "DESPESAS COM PESSOAL",
                "natureza": "debito",
                "valor": 4000.00,
                "rubrica_id": rubrica_id,
                "fundo_id": fundo_id,
            },
        )
        item(
            proc_caixa,
            0,
            {
                "kind": "caixa",
                "saldo_anterior": 1000.00,
                "creditos_remessas": 500.00,
                "debitos_despesas": 200.00,
                "saldo_final": 1300.00,
                "saldo_balancete": 500.00,
            },
        )
        item(
            proc_aplicacao,
            0,
            {
                "kind": "aplicacao",
                "aplicacao_id": aplicacao_id,
                "saldo_anterior": 6000.00,
                "aportes": 0.00,
                "rendimentos": 100.00,
                "resgates": 0.00,
                "impostos_tarifas": 0.00,
                "saldo_final": 6100.00,
                "origem": "extrato",
            },
        )

        cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (perfil_id,))

        def compilar():
            cur.execute(
                "select public.fn_compilar_competencia(%s::uuid)", (comp_id,)
            )
            return cur.fetchone()[0]

        def contar(tabela: str) -> int:
            cur.execute(f"select count(*) from public.{tabela} where competencia_id=%s", (comp_id,))
            return int(cur.fetchone()[0])

        yield SimpleNamespace(
            conn=conn,
            cur=cur,
            cond_id=cond_id,
            comp_id=comp_id,
            fundo_id=fundo_id,
            aplicacao_id=aplicacao_id,
            rubrica_id=rubrica_id,
            compilar=compilar,
            contar=contar,
        )
    finally:
        conn.rollback()
        conn.close()


def test_compila_itens_canonicos_sem_dupla_contagem(ctx):
    r = ctx.compilar()
    assert r["status"] in ("compilado", "compilado_com_pendencias"), r
    assert r["serie_linhas"] == 1, r
    assert r["composicao_linhas"] == 1, r
    assert r["caixa_linhas"] == 1, r
    assert r["aplicacao_linhas"] == 1, r
    assert r.get("idempotente") is not True

    ctx.cur.execute(
        "select rubrica_alias, saldo_anterior, creditos, debitos, saldo"
        " from public.serie_historica_resumo where condominio_id=%s"
        "   and ano=2026 and mes=10 and bloco='conta'",
        (ctx.cond_id,),
    )
    linhas = ctx.cur.fetchall()
    assert len(linhas) == 1
    assert linhas[0][0] == "CONTA CONDOMINIO"
    assert float(linhas[0][1]) == 1000.00
    assert float(linhas[0][2]) == 10000.00
    assert float(linhas[0][3]) == 4000.00
    assert float(linhas[0][4]) == 7000.00

    ctx.cur.execute(
        "select secao, categoria, natureza, valor from public.balancete_composicao"
        " where competencia_id=%s",
        (ctx.comp_id,),
    )
    comp = ctx.cur.fetchall()
    assert len(comp) == 1
    assert comp[0][0] == "despesas_ordinarias"
    assert comp[0][1] == "DESPESAS COM PESSOAL"
    assert comp[0][2] == "debito"
    assert float(comp[0][3]) == 4000.00

    ctx.cur.execute(
        "select saldo_anterior, creditos_remessas, debitos_despesas, saldo_final, saldo_balancete"
        " from public.caixa_local_competencia where competencia_id=%s",
        (ctx.comp_id,),
    )
    caixa = ctx.cur.fetchone()
    assert caixa is not None
    assert [float(v) for v in caixa] == [1000.00, 500.00, 200.00, 1300.00, 500.00]

    ctx.cur.execute(
        "select aplicacao_id, saldo_anterior, aportes, rendimentos, resgates,"
        " impostos_tarifas, saldo_final, origem from public.aplicacao_financeira_competencia"
        " where competencia_id=%s",
        (ctx.comp_id,),
    )
    aplic = ctx.cur.fetchone()
    assert aplic is not None
    assert str(aplic[0]) == ctx.aplicacao_id
    assert [float(v) for v in aplic[1:7]] == [6000.00, 0.00, 100.00, 0.00, 0.00, 6100.00]
    assert aplic[7] == "extrato"

    # A compilacao apenas LE os itens: nao cria lancamentos nem staging.
    ctx.cur.execute("select count(*) from public.lancamentos where condominio_id=%s", (ctx.cond_id,))
    assert int(ctx.cur.fetchone()[0]) == 0
    ctx.cur.execute("select count(*) from public.staging_lancamentos where condominio_id=%s", (ctx.cond_id,))
    assert int(ctx.cur.fetchone()[0]) == 0

    ctx.cur.execute(
        "select status_analise, serie_linhas, composicao_linhas, caixa_linhas, aplicacao_linhas"
        " from public.compilacao_competencia where competencia_id=%s",
        (ctx.comp_id,),
    )
    registro = ctx.cur.fetchone()
    assert registro is not None
    assert registro[0] == "complementado"
    assert tuple(int(v) for v in registro[1:]) == (1, 1, 1, 1)


def test_recompilacao_e_idempotente_e_nao_duplica(ctx):
    primeiro = ctx.compilar()
    assert primeiro["status"] in ("compilado", "compilado_com_pendencias")
    segundo = ctx.compilar()
    assert segundo["status"] in ("compilado", "compilado_com_pendencias")
    assert segundo.get("idempotente") is True, segundo

    assert ctx.contar("balancete_composicao") == 1
    assert ctx.contar("caixa_local_competencia") == 1
    assert ctx.contar("aplicacao_financeira_competencia") == 1
    ctx.cur.execute(
        "select count(*) from public.serie_historica_resumo"
        " where condominio_id=%s and ano=2026 and mes=10 and bloco='conta'",
        (ctx.cond_id,),
    )
    assert int(ctx.cur.fetchone()[0]) == 1
