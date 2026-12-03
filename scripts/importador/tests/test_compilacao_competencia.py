# -*- coding: utf-8 -*-
"""Testes da compilacao de competencia (E6.7.1-A).

Dados SINTETICOS em transacao sempre revertida. Nenhum documento real de
outubro/2026 e' usado; nenhuma compilacao real e' executada.
"""

from __future__ import annotations

import hashlib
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
            "insert into auth.users (id, email) values (%s, 'compilador.teste@example.invalid')",
            (perfil,),
        )
        cur.execute(
            "insert into public.perfis (id, nome, email)"
            " values (%s, 'COMPILADOR TESTE', 'compilador.teste@example.invalid')",
            (perfil,),
        )
        cur.execute(
            "insert into public.condominios (nome) values ('COND E671A A') returning id"
        )
        cond_a = str(cur.fetchone()[0])
        cur.execute(
            "insert into public.condominios (nome) values ('COND E671A B') returning id"
        )
        cond_b = str(cur.fetchone()[0])
        for cond in (cond_a, cond_b):
            cur.execute(
                "insert into public.membros (condominio_id, perfil_id, papel, ativo)"
                " values (%s, %s, 'auditor', true)",
                (cond, perfil),
            )

        cur.execute(
            "insert into public.competencias (condominio_id, ano, mes, data_inicio, data_fim)"
            " values (%s, 2026, 10, '2026-10-01', '2026-10-31') returning id",
            (cond_a,),
        )
        comp_id = str(cur.fetchone()[0])
        cur.execute(
            "insert into public.competencias (condominio_id, ano, mes, data_inicio, data_fim)"
            " values (%s, 2026, 10, '2026-10-01', '2026-10-31') returning id",
            (cond_b,),
        )
        comp_b = str(cur.fetchone()[0])

        cur.execute(
            "insert into public.fundos (condominio_id, codigo, nome, natureza, ativo)"
            " values (%s, 'F-CAIXA', 'FUNDO CAIXA', 'principal', true) returning id",
            (cond_a,),
        )
        fundo = str(cur.fetchone()[0])
        cur.execute(
            "insert into public.fundos (condominio_id, codigo, nome, natureza, ativo)"
            " values (%s, 'F-APLIC', 'APLICACAO', 'aplicacao_financeira', true) returning id",
            (cond_a,),
        )
        aplicacao = str(cur.fetchone()[0])
        cur.execute(
            "insert into public.rubricas (condominio_id, codigo, nome, natureza, fundo_padrao, ativo)"
            " values (%s, 'R-TESTE', 'RUBRICA', 'receita', %s, true) returning id",
            (cond_a, fundo),
        )
        rubrica = str(cur.fetchone()[0])
        cur.execute(
            "insert into public.contas_origem (condominio_id, codigo, descricao_origem,"
            " fundo_id, rubrica_id, status, nome_padronizado, tipo_conta, ativo)"
            " values (%s, '1.1.01', 'CONTA', %s, %s, 'confirmada', 'CONTA', 'caixa_local', true)",
            (cond_a, fundo, rubrica),
        )
        cur.execute(
            "insert into public.fontes_importacao (condominio_id, fonte, nome_arquivo,"
            " caminho_relativo, hash_sha256, tamanho_bytes, layout, competencia_id, status)"
            " values (%s, 'extrato', 'extrato.xlsx', 'extrato.xlsx', %s, 1, 'teste', %s, 'recebido')"
            " returning id",
            (cond_a, "a" * 64, comp_id),
        )
        fonte = str(cur.fetchone()[0])
        cur.execute(
            "insert into public.processamento_documentos (condominio_id, fonte_id,"
            " competencia_id, tipo_documento, hash_sha256, parser_versao)"
            " values (%s, %s, %s, 'extrato', %s, 'teste-1') returning id",
            (cond_a, fonte, comp_id, "a" * 64),
        )
        proc = str(cur.fetchone()[0])
        cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (perfil,))

        doc = DocumentoProcessado(
            id=proc, condominio_id=cond_a, fonte_id=fonte, competencia_id=comp_id,
            tipo_documento="extrato", hash_sha256="a" * 64, parser_versao="teste-1",
        )
        comp = Competencia(id=comp_id, condominio_id=cond_a, ano=2026, mes=10)

        def novo_item(ordem, *, classificacao="reconhecido", com_fundo=True):
            item_id = str(uuid4())
            cur.execute(
                "insert into public.processamento_itens (id, processamento_id,"
                " condominio_id, ordem, linha_origem, classificacao, codigo_conta,"
                " descricao_origem, fundo_sugerido_id, rubrica_sugerida_id, confianca, dados)"
                " values (%s, %s, %s, %s, %s, %s, '1.1.01', 'CONTA', %s, %s, 1, %s)",
                (
                    item_id, proc, cond_a, ordem, ordem + 1, classificacao,
                    fundo if com_fundo else None, rubrica if com_fundo else None,
                    Json({
                        "data_lancamento": f"{5 + ordem:02d}/10/2026",
                        "historico": f"ITEM {ordem}",
                        "documento": f"DOC-{ordem}",
                        "debito": 0,
                        "credito": 100.0 + ordem,
                    }),
                ),
            )
            return ItemProcessado(
                id=item_id, condominio_id=cond_a, ordem=ordem,
                classificacao=classificacao,
                dados={
                    "data_lancamento": f"{5 + ordem:02d}/10/2026",
                    "historico": f"ITEM {ordem}",
                    "documento": f"DOC-{ordem}",
                    "debito": 0,
                    "credito": 100.0 + ordem,
                },
                linha_origem=ordem + 1,
                codigo_conta="1.1.01",
                descricao_origem="CONTA",
                fundo_sugerido_id=fundo if com_fundo else None,
                rubrica_sugerida_id=rubrica if com_fundo else None,
                confianca=1.0,
            )

        def aprovar_item(ordem=0, *, classificacao="reconhecido", com_fundo=True,
                         caminho="python", aprovar=True):
            """Gera staging pelo caminho escolhido e aprova via RPC."""
            item = novo_item(ordem, classificacao=classificacao, com_fundo=com_fundo)
            importacao_id = resolver_importacao(cur, doc, comp)
            if caminho == "python":
                plano = planejar(doc, comp, importacao_id, [item])
                assert plano.promoviveis
                gravar_plano(cur, plano)
                cur.execute(
                    "select id::text from public.staging_lancamentos"
                    " where processamento_item_id = %s",
                    (item.id,),
                )
            else:
                chave = hashlib.sha256(f"navegador:{ordem}".encode()).hexdigest()
                cur.execute(
                    "insert into public.staging_lancamentos (importacao_id, fonte_id,"
                    " condominio_id, competencia_ano, competencia_mes, linha_origem,"
                    " texto_origem, data_lancamento, codigo_conta, descricao_conta,"
                    " historico, valor, tipo_movimento,"
                    " fundo_sugerido_id, rubrica_sugerida_id, chave_natural,"
                    " numero_ocorrencia, status)"
                    " values (%s, %s, %s, 2026, 10, %s, 'NAVEGADOR', '2026-10-05',"
                    " '1.1.01', 'CONTA', 'NAVEGADOR', %s, 'credito', %s, %s, %s, 1, 'novo')"
                    " returning id",
                    (importacao_id, fonte, cond_a, ordem + 1, 100.0 + ordem,
                     fundo if com_fundo else None, rubrica if com_fundo else None, chave),
                )
            staging_id = str(cur.fetchone()[0])
            if not aprovar:
                return staging_id
            decisoes = {staging_id: "aprovar"} if classificacao == "inferido" else {}
            cur.execute(
                "select * from public.fn_aprovar_staging(%s::uuid, %s::uuid[], %s::jsonb)",
                (importacao_id, [staging_id], Json(decisoes)),
            )
            return staging_id

        def item_estruturado(tipo, dados, fonte_enum="balancete", ordem=0):
            """Documento processado com dados JSONB estruturados para a compilacao."""
            cur.execute(
                "insert into public.fontes_importacao (condominio_id, fonte, nome_arquivo,"
                " caminho_relativo, hash_sha256, tamanho_bytes, layout, competencia_id, status)"
                " values (%s, %s, 'sintetico', 'sintetico', %s, 1, 'teste', %s, 'recebido')"
                " returning id",
                (cond_a, fonte_enum, str(uuid4()).replace("-", "")[:64], comp_id),
            )
            f_id = str(cur.fetchone()[0])
            cur.execute(
                "insert into public.processamento_documentos (condominio_id, fonte_id,"
                " competencia_id, tipo_documento, hash_sha256, parser_versao, status)"
                " values (%s, %s, %s, %s, %s, 'estruturado-1', 'processado') returning id",
                (cond_a, f_id, comp_id, tipo, str(uuid4()).replace("-", "")[:64]),
            )
            p_id = str(cur.fetchone()[0])
            cur.execute(
                "insert into public.processamento_itens (processamento_id, condominio_id,"
                " ordem, linha_origem, classificacao, dados)"
                " values (%s, %s, %s, %s, 'inferido', %s)",
                (p_id, cond_a, ordem, ordem + 1, Json(dados)),
            )

        def compilar(competencia_id=None):
            cur.execute(
                "select public.fn_compilar_competencia(%s::uuid)",
                (competencia_id or comp_id,),
            )
            return cur.fetchone()[0]

        def status(competencia_id=None):
            cur.execute(
                "select public.fn_status_compilacao(%s::uuid)",
                (competencia_id or comp_id,),
            )
            return cur.fetchone()[0]

        def contar(tabela, where=" true", params=()):
            cur.execute(f"select count(*) from public.{tabela} where {where}", params)
            return cur.fetchone()[0]

        yield SimpleNamespace(
            conn=conn, cur=cur, cond_a=cond_a, cond_b=cond_b, comp_id=comp_id,
            comp_b=comp_b, fundo=fundo, aplicacao=aplicacao, rubrica=rubrica,
            fonte=fonte, doc=doc, comp=comp,
            aprovar_item=aprovar_item, item_estruturado=item_estruturado,
            compilar=compilar, status=status, contar=contar, perfil=perfil,
        )
    finally:
        conn.rollback()
        conn.close()


# 1. Compilacao inicial
def test_compilacao_inicial(ctx):
    ctx.aprovar_item(0)
    r = ctx.compilar()
    assert r["status"] == "compilado_com_pendencias" or r["status"] == "compilado"
    assert r["lancamentos_compilados"] == 1
    assert r["serie_linhas"] >= 1
    assert ctx.contar("serie_historica_resumo", "condominio_id = %s", (ctx.cond_a,)) >= 1
    assert ctx.contar(
        "v_resultado_bruto", "condominio_id = %s and ano = 2026 and mes = 10", (ctx.cond_a,)
    ) >= 1


# 2. Recompilacao idempotente
def test_recompilacao_idempotente(ctx):
    ctx.aprovar_item(0)
    ctx.compilar()
    total = ctx.contar("serie_historica_resumo", "condominio_id = %s", (ctx.cond_a,))
    segundo = ctx.compilar()
    assert ctx.contar("serie_historica_resumo", "condominio_id = %s", (ctx.cond_a,)) == total
    assert ctx.contar("compilacao_competencia", "competencia_id = %s", (ctx.comp_id,)) == 1
    # Com fingerprint identico nao ha nova execucao nem nova auditoria (E6.7.1-D).
    assert segundo.get("idempotente") is True
    assert ctx.contar("auditoria_log", "acao = 'compilar'") == 1


# 3. Reprocessamento documental
def test_reprocessamento_nao_duplica_compilacao(ctx):
    ctx.aprovar_item(0)
    ctx.compilar()
    ctx.cur.execute(
        "delete from public.processamento_itens where processamento_id = %s", (ctx.doc.id,)
    )
    ctx.item_estruturado(
        "balancete",
        {"bloco": "conta", "rubrica_alias": "SALDO FINAL", "saldo": 100.0},
    )
    ctx.compilar()
    assert ctx.contar("compilacao_competencia", "competencia_id = %s", (ctx.comp_id,)) == 1
    assert ctx.contar(
        "serie_historica_resumo",
        "rubrica_alias = 'SALDO FINAL' and condominio_id = %s",
        (ctx.cond_a,),
    ) == 1


# 4. Alteracao de decisao humana / novas aprovacoes
def test_novas_aprovacoes_sinalizam_recompilacao(ctx):
    ctx.aprovar_item(0)
    ctx.compilar()
    assert ctx.status()["requer_recompilacao"] is False
    ctx.aprovar_item(1)
    assert ctx.status()["requer_recompilacao"] is True
    r = ctx.compilar()
    assert r["recompilacao_por_novas_aprovacoes"] is True
    assert r["lancamentos_compilados"] == 2
    assert ctx.status()["requer_recompilacao"] is False


# 5. Item sem fundo
def test_item_sem_fundo_fica_pendente_e_fora_da_compilacao(ctx):
    ctx.aprovar_item(0, com_fundo=False, aprovar=False)
    r = ctx.compilar()
    assert r["lancamentos_compilados"] == 0
    motivos = [p["motivo"] for p in r["pendencias"]]
    assert "staging_sem_fundo_nao_compilado" in motivos
    assert ctx.contar("serie_historica_resumo", "condominio_id = %s", (ctx.cond_a,)) == 0


# 6. Item inferido
def test_inferido_compilado_como_sugerido(ctx):
    ctx.aprovar_item(0, classificacao="inferido")
    r = ctx.compilar()
    assert "classificacao_inferida_compilada_como_sugerida" in [
        p["motivo"] for p in r["pendencias"]
    ]
    assert ctx.contar(
        "lancamento_rubrica lr join public.lancamentos l on l.id = lr.lancamento_id",
        "l.condominio_id = %s and lr.status = 'sugerida'",
        (ctx.cond_a,),
    ) >= 1


# 7. Item pendente
def test_item_pendente_e_excluido(ctx):
    ctx.aprovar_item(0)
    ctx.aprovar_item(1, aprovar=False)
    r = ctx.compilar()
    assert r["lancamentos_compilados"] == 1
    assert "staging_pendente_excluido" in [p["motivo"] for p in r["pendencias"]]


# 8. Item rejeitado
def test_item_rejeitado_e_excluido(ctx):
    ctx.aprovar_item(0)
    staging = ctx.aprovar_item(1, aprovar=False)
    ctx.cur.execute(
        "update public.staging_lancamentos set status = 'rejeitado' where id = %s", (staging,)
    )
    r = ctx.compilar()
    assert r["lancamentos_compilados"] == 1
    assert "staging_rejeitado_excluido" in [p["motivo"] for p in r["pendencias"]]


# 9. Isolamento entre condominios
def test_isolamento_entre_condominios(ctx):
    ctx.aprovar_item(0)
    ctx.compilar()
    assert ctx.contar("serie_historica_resumo", "condominio_id = %s", (ctx.cond_b,)) == 0
    assert ctx.contar("compilacao_competencia", "condominio_id = %s", (ctx.cond_b,)) == 0


# 10. Usuario sem autorizacao
def test_sem_papel_de_auditor(ctx):
    ctx.aprovar_item(0)
    ctx.cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (str(uuid4()),))
    with pytest.raises(Exception) as erro:
        ctx.compilar()
    assert getattr(erro.value, "pgcode", None) == "42501"


# 11. Competencia inexistente
def test_competencia_inexistente(ctx):
    with pytest.raises(Exception) as erro:
        ctx.compilar(str(uuid4()))
    assert getattr(erro.value, "pgcode", None) == "42501"


# 12. Dois caminhos de staging
def test_dois_caminhos_de_staging_sem_duplicidade(ctx):
    ctx.aprovar_item(0, caminho="python")
    ctx.aprovar_item(1, caminho="navegador")
    r = ctx.compilar()
    assert r["lancamentos_compilados"] == 2
    assert ctx.contar("lancamentos", "condominio_id = %s", (ctx.cond_a,)) == 2
    ctx.compilar()
    assert ctx.contar("lancamentos", "condominio_id = %s", (ctx.cond_a,)) == 2


# 13. Compilacao seguida de reconciliacao
def test_compilacao_seguida_de_reconciliacao(ctx):
    ctx.aprovar_item(0)
    ctx.compilar()
    ctx.cur.execute(
        "select * from public.fn_reconciliar_competencia(%s::uuid)", (ctx.comp_id,)
    )
    assert ctx.contar("conciliacoes", "condominio_id = %s", (ctx.cond_a,)) >= 1


# Complementar: estruturas compostas
def test_estruturas_compostas_sao_alimentadas(ctx):
    ctx.item_estruturado(
        "balancete",
        {"secao": "receitas_ordinarias", "categoria": "TAXA", "natureza": "credito", "valor": 100.0},
    )
    ctx.item_estruturado(
        "despesas_locais",
        {
            "saldo_anterior": 10.0,
            "creditos_remessas": 20.0,
            "debitos_despesas": 5.0,
            "saldo_final": 25.0,
            "saldo_balancete": 25.0,
        },
        fonte_enum="caixa_local",
    )
    ctx.item_estruturado(
        "extrato_aplicacao",
        {
            "aplicacao_id": ctx.aplicacao,
            "saldo_anterior": 50.0,
            "aportes": 10.0,
            "rendimentos": 2.0,
            "resgates": 0.0,
            "impostos_tarifas": 0.0,
            "saldo_final": 62.0,
            "origem": "extrato",
        },
        fonte_enum="extrato",
    )
    r = ctx.compilar()
    assert r["composicao_linhas"] == 1
    assert r["caixa_linhas"] == 1
    assert r["aplicacao_linhas"] == 1
    assert ctx.contar(
        "v_caixa_local", "condominio_id = %s and ano = 2026 and mes = 10", (ctx.cond_a,)
    ) >= 1
