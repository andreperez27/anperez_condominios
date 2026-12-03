# -*- coding: utf-8 -*-
"""Testes de aprovacao/rejeicao de staging (E6.6.4.4).

Dados SINTETICOS, criados dentro de uma transacao que e' SEMPRE desfeita.
Nenhum documento real de outubro, nenhum lancamento financeiro real e
nenhuma aprovacao em ambiente persistente.
"""

from __future__ import annotations

from types import SimpleNamespace
from uuid import uuid4

import pytest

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
    """Tenant sintetico completo, com auditor autenticado por JWT local."""
    psycopg2 = pytest.importorskip("psycopg2")
    try:
        conn = psycopg2.connect(**LOCAL)
    except Exception:  # pragma: no cover
        pytest.skip("Supabase Local indisponivel")
    conn.autocommit = False
    cur = conn.cursor()
    try:
        perfil_id = str(uuid4())
        cur.execute(
            "insert into auth.users (id, email)"
            " values (%s, 'auditor.teste@example.invalid')",
            (perfil_id,),
        )
        cur.execute(
            "insert into public.perfis (id, nome, email) values (%s, 'AUDITOR TESTE', 'auditor.teste@example.invalid')",
            (perfil_id,),
        )
        cur.execute(
            "insert into public.condominios (nome) values ('CONDOMINIO TESTE E6644') returning id"
        )
        condominio_id = str(cur.fetchone()[0])
        cur.execute(
            "insert into public.membros (condominio_id, perfil_id, papel, ativo)"
            " values (%s, %s, 'auditor', true)",
            (condominio_id, perfil_id),
        )
        cur.execute(
            "insert into public.competencias (condominio_id, ano, mes, data_inicio, data_fim)"
            " values (%s, 2026, 10, '2026-10-01', '2026-10-31') returning id",
            (condominio_id,),
        )
        competencia_id = str(cur.fetchone()[0])
        cur.execute(
            "insert into public.fundos (condominio_id, codigo, nome, natureza, ativo)"
            " values (%s, 'F-TESTE', 'FUNDO TESTE', 'principal', true) returning id",
            (condominio_id,),
        )
        fundo_id = str(cur.fetchone()[0])
        cur.execute(
            "insert into public.rubricas (condominio_id, codigo, nome, natureza, fundo_padrao, ativo)"
            " values (%s, 'R-TESTE', 'RUBRICA TESTE', 'receita', %s, true) returning id",
            (condominio_id, fundo_id),
        )
        rubrica_id = str(cur.fetchone()[0])
        cur.execute(
            "insert into public.contas_origem (condominio_id, codigo, descricao_origem, fundo_id, rubrica_id, status, nome_padronizado, tipo_conta, ativo)"
            " values (%s, '1.1.01', 'Conta teste', %s, %s, 'confirmada', 'Conta teste', 'caixa_local', true) returning id",
            (condominio_id, fundo_id, rubrica_id),
        )
        cur.execute(
            "insert into public.fontes_importacao (condominio_id, fonte, nome_arquivo,"
            " caminho_relativo, hash_sha256, tamanho_bytes, layout, competencia_id, status)"
            " values (%s, 'extrato', 'sintetico.xlsx', 'sintetico.xlsx', %s, 1, 'teste', %s, 'recebido')"
            " returning id",
            (condominio_id, "c" * 64, competencia_id),
        )
        fonte_id = str(cur.fetchone()[0])
        cur.execute(
            "insert into public.processamento_documentos (condominio_id, fonte_id,"
            " competencia_id, tipo_documento, hash_sha256, parser_versao)"
            " values (%s, %s, %s, 'extrato', %s, 'teste-1') returning id",
            (condominio_id, fonte_id, competencia_id, "c" * 64),
        )
        processamento_id = str(cur.fetchone()[0])
        cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (perfil_id,))

        doc = DocumentoProcessado(
            id=processamento_id,
            condominio_id=condominio_id,
            fonte_id=fonte_id,
            competencia_id=competencia_id,
            tipo_documento="extrato",
            hash_sha256="c" * 64,
            parser_versao="teste-1",
        )
        comp = Competencia(
            id=competencia_id, condominio_id=condominio_id, ano=2026, mes=10
        )

        def inserir_item(classificacao="reconhecido", fundo=True):
            item_id = str(uuid4())
            cur.execute(
                "insert into public.processamento_itens (id, processamento_id,"
                " condominio_id, ordem, linha_origem, classificacao, codigo_conta,"
                " descricao_origem, fundo_sugerido_id, rubrica_sugerida_id, confianca, dados)"
                " values (%s, %s, %s, 0, 1, %s, '1.1.01', 'Conta teste', %s, %s, 1, %s)"
                " returning id",
                (
                    item_id,
                    processamento_id,
                    condominio_id,
                    classificacao,
                    fundo_id if fundo else None,
                    rubrica_id if fundo else None,
                    '{"data_lancamento": "05/10/2026", "historico": "TESTE",'
                    ' "documento": "DOC-1", "debito": 0, "credito": 150.0}',
                ),
            )
            return ItemProcessado(
                id=item_id,
                condominio_id=condominio_id,
                ordem=0,
                classificacao=classificacao,
                dados={
                    "data_lancamento": "05/10/2026",
                    "historico": "TESTE",
                    "documento": "DOC-1",
                    "debito": 0,
                    "credito": 150.0,
                },
                linha_origem=1,
                codigo_conta="1.1.01",
                descricao_origem="Conta teste",
                fundo_sugerido_id=fundo_id if fundo else None,
                rubrica_sugerida_id=rubrica_id if fundo else None,
                confianca=1.0,
            )

        def preparar(classificacao="reconhecido", fundo=True):
            """Processa -> planeja -> grava staging. Devolve (importacao_id, staging_id)."""
            origem = inserir_item(classificacao, fundo)
            importacao_id = resolver_importacao(cur, doc, comp)
            plano = planejar(doc, comp, importacao_id, [origem])
            resumo = gravar_plano(cur, plano)
            assert resumo.inseridos == 1
            cur.execute(
                "select id::text from public.staging_lancamentos"
                " where processamento_item_id = %s",
                (origem.id,),
            )
            return importacao_id, str(cur.fetchone()[0]), origem.id

        def aprovar(importacao_id, staging_id, decisoes=None):
            import json

            cur.execute(
                "select * from public.fn_aprovar_staging(%s::uuid, %s::uuid[], %s::jsonb)",
                (importacao_id, [staging_id], json.dumps(decisoes or {})),
            )
            return cur.fetchone()

        def status_staging(staging_id):
            cur.execute(
                "select status::text from public.staging_lancamentos where id = %s",
                (staging_id,),
            )
            return cur.fetchone()[0]

        def contar(sql, params=()):
            cur.execute(sql, params)
            return cur.fetchone()[0]

        yield SimpleNamespace(
            conn=conn,
            cur=cur,
            condominio_id=condominio_id,
            fundo_id=fundo_id,
            documento=doc,
            competencia=comp,
            inserir_item=inserir_item,
            preparar=preparar,
            aprovar=aprovar,
            status_staging=status_staging,
            contar=contar,
        )
    finally:
        conn.rollback()
        conn.close()


def test_aprovacao_valida_cria_lancamento_e_marca_staging(ctx):
    importacao_id, staging_id, _ = ctx.preparar()
    resultado = ctx.aprovar(importacao_id, staging_id)

    assert resultado[0] == 1  # lancamentos_criados
    assert ctx.status_staging(staging_id) == "aprovado"
    assert ctx.contar(
        "select count(*) from public.lancamentos where condominio_id = %s",
        (ctx.condominio_id,),
    ) == 1


def test_aprovacao_sem_fundo_fica_pendente(ctx):
    importacao_id, staging_id, _ = ctx.preparar(fundo=False)
    resultado = ctx.aprovar(importacao_id, staging_id)

    assert resultado[0] == 0
    assert ctx.status_staging(staging_id) == "novo"
    assert ctx.contar(
        "select count(*) from public.pendencias where condominio_id = %s"
        " and titulo = 'Staging sem fundo identificavel'",
        (ctx.condominio_id,),
    ) == 1


def test_inferido_exige_decisao_humana_explicita(ctx):
    importacao_id, staging_id, _ = ctx.preparar(classificacao="inferido")

    sem_decisao = ctx.aprovar(importacao_id, staging_id)
    assert sem_decisao[0] == 0
    assert ctx.status_staging(staging_id) == "novo"

    com_decisao = ctx.aprovar(importacao_id, staging_id, {staging_id: "aprovar"})
    assert com_decisao[0] == 1
    assert ctx.status_staging(staging_id) == "aprovado"


def test_aprovacao_e_idempotente(ctx):
    importacao_id, staging_id, _ = ctx.preparar()
    ctx.aprovar(importacao_id, staging_id)
    segunda = ctx.aprovar(importacao_id, staging_id)

    assert segunda[0] == 0
    assert ctx.contar(
        "select count(*) from public.lancamentos where condominio_id = %s",
        (ctx.condominio_id,),
    ) == 1


def test_rejeicao_explicita(ctx):
    importacao_id, staging_id, _ = ctx.preparar()
    ctx.cur.execute(
        "select public.fn_rejeitar_staging(%s::uuid, %s::uuid[], %s::text)",
        (importacao_id, [staging_id], "motivo sintetico"),
    )
    assert ctx.cur.fetchone()[0] == 1
    assert ctx.status_staging(staging_id) == "rejeitado"


def test_rejeicao_recusa_id_de_outra_importacao(ctx):
    importacao_id, staging_id, _ = ctx.preparar()
    outro = str(uuid4())
    with pytest.raises(Exception) as erro:
        ctx.cur.execute(
            "select public.fn_rejeitar_staging(%s::uuid, %s::uuid[], %s::text)",
            (importacao_id, [staging_id, outro], "motivo"),
        )
    assert getattr(erro.value, "pgcode", None) == "42501"


def test_aprovacao_recusa_sem_papel_de_auditor(ctx):
    importacao_id, staging_id, _ = ctx.preparar()
    ctx.cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (str(uuid4()),))

    with pytest.raises(Exception) as erro:
        ctx.aprovar(importacao_id, staging_id)
    assert getattr(erro.value, "pgcode", None) == "42501"


def test_reprocessamento_preserva_staging_aprovado_e_religa(ctx):
    importacao_id, staging_id, item_id = ctx.preparar()
    ctx.aprovar(importacao_id, staging_id)
    assert ctx.status_staging(staging_id) == "aprovado"

    # A Edge Function apaga os itens e os reinsere no reprocessamento.
    ctx.cur.execute(
        "delete from public.processamento_itens where processamento_id = %s",
        (ctx.documento.id,),
    )
    assert ctx.status_staging(staging_id) == "aprovado"
    ctx.cur.execute(
        "select processamento_item_id from public.staging_lancamentos where id = %s",
        (staging_id,),
    )
    assert ctx.cur.fetchone()[0] is None

    novo = ctx.inserir_item()
    plano = planejar(ctx.documento, ctx.competencia, importacao_id, [novo])
    resumo = gravar_plano(ctx.cur, plano)

    assert resumo.religados == 1
    assert ctx.status_staging(staging_id) == "aprovado"
    ctx.cur.execute(
        "select processamento_item_id::text from public.staging_lancamentos where id = %s",
        (staging_id,),
    )
    assert ctx.cur.fetchone()[0] == novo.id
    assert ctx.contar(
        "select count(*) from public.lancamentos where condominio_id = %s",
        (ctx.condominio_id,),
    ) == 1


def test_aprovacao_alimenta_leitura_analitica(ctx):
    importacao_id, staging_id, _ = ctx.preparar()
    ctx.aprovar(importacao_id, staging_id)

    assert ctx.contar(
        "select count(*) from public.v_lancamentos_com_documentos"
        " where condominio_id = %s",
        (ctx.condominio_id,),
    ) >= 1
    assert ctx.contar(
        "select count(*) from public.v_resultado_bruto"
        " where condominio_id = %s",
        (ctx.condominio_id,),
    ) >= 1
    assert ctx.contar(
        "select count(*) from public.v_resultado_liquido"
        " where condominio_id = %s",
        (ctx.condominio_id,),
    ) >= 1
    # Serie historica e saldo por fundo derivam de serie_historica_resumo:
    # so sao alimentados pela compilacao, que NAO roda nesta etapa.
    assert ctx.contar(
        "select count(*) from public.v_serie_historica"
        " where condominio_id = %s",
        (ctx.condominio_id,),
    ) == 0
    assert ctx.contar(
        "select count(*) from public.v_saldos_fundos_competencia"
        " where condominio_id = %s",
        (ctx.condominio_id,),
    ) == 0


