# -*- coding: utf-8 -*-
"""Testes da integracao processamento -> staging (E6.6.4.3).

Todos os dados sao SINTETICOS. Nenhum documento real de outubro/2026 e'
usado, nenhum lancamento e' criado e nenhum staging e' aprovado.

Os testes de banco rodam contra o Supabase Local (127.0.0.1:54322) dentro
de uma transacao que e' SEMPRE desfeita no final: nada fica gravado. Se o
banco local nao estiver de pe, esses testes sao pulados.
"""

from __future__ import annotations

from types import SimpleNamespace
from uuid import uuid4

import pytest

from scripts.importador.integracao_staging import (
    MENSAGEM_INFERIDO,
    MOTIVO_COMPETENCIA_AUSENTE,
    MOTIVO_CONTA_DESCONHECIDA,
    MOTIVO_IMPORTACAO_AUSENTE,
    MOTIVO_MOVIMENTO_INDETERMINADO,
    MOTIVO_TIPO_DOCUMENTAL,
    Competencia,
    DocumentoProcessado,
    ErroTenant,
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

CONDOMINIO_SINTETICO = "0e66430a-0000-4000-8000-000000000001"


# ---------------------------------------------------------------------------
# Fixtures sinteticas
# ---------------------------------------------------------------------------


def documento(tipo: str = "extrato", **extra) -> DocumentoProcessado:
    base = dict(
        id=str(uuid4()),
        condominio_id=CONDOMINIO_SINTETICO,
        fonte_id=str(uuid4()),
        competencia_id=str(uuid4()),
        tipo_documento=tipo,
        hash_sha256="a" * 64,
        parser_versao="teste-1",
    )
    base.update(extra)
    return DocumentoProcessado(**base)


def competencia(ano: int = 2026, mes: int = 10) -> Competencia:
    return Competencia(
        id=str(uuid4()), condominio_id=CONDOMINIO_SINTETICO, ano=ano, mes=mes
    )


def item(ordem: int, **extra) -> ItemProcessado:
    base = dict(
        id=str(uuid4()),
        condominio_id=CONDOMINIO_SINTETICO,
        ordem=ordem,
        classificacao="reconhecido",
        dados={
            "data_lancamento": "05/10/2026",
            "historico": "TAXA CONDOMINIAL",
            "documento": "DOC-1",
            "debito": 0,
            "credito": 150.0,
        },
        linha_origem=ordem + 1,
        codigo_conta="1.1.01",
        descricao_origem="Taxa condominial",
        confianca=1.0,
    )
    base.update(extra)
    return ItemProcessado(**base)


# ---------------------------------------------------------------------------
# 1. Rastreabilidade documento -> processamento -> item -> staging
# ---------------------------------------------------------------------------


def test_rastreabilidade_liga_documento_item_e_staging():
    doc = documento()
    itens = [item(0), item(1, classificacao="inferido", codigo_conta=None)]
    plano = planejar(doc, competencia(), str(uuid4()), itens)

    assert len(plano.promoviveis) == 2
    for registro, origem in zip(plano.promoviveis, itens):
        assert registro.processamento_id == doc.id
        assert registro.processamento_item_id == origem.id
        assert registro.classificacao_origem == origem.classificacao
        assert registro.dados_origem["processamento_item_id"] == origem.id
        assert registro.dados_origem["hash_documento"] == doc.hash_sha256


# ---------------------------------------------------------------------------
# 2. Competencia vem da tabela `competencias` (ano/mes), nao do texto
# ---------------------------------------------------------------------------


def test_competencia_vem_da_tabela_competencias():
    doc = documento()
    comp = competencia(ano=2026, mes=10)
    plano = planejar(doc, comp, str(uuid4()), [item(0)])

    registro = plano.promoviveis[0]
    assert (registro.competencia_ano, registro.competencia_mes) == (2026, 10)


def test_competencia_ausente_vira_pendencia():
    doc = documento()
    plano = planejar(doc, None, str(uuid4()), [item(0)])

    assert plano.promoviveis == []
    assert plano.pendencias[0].motivo == MOTIVO_COMPETENCIA_AUSENTE


def test_importacao_usa_competencia_declarada_e_nao_reaproveita_historica():
    banco, tenant = _banco_com_tenant()
    try:
        cursor = banco.cursor()
        # Importacao historica: sem competencia, iniciada "no mesmo mes".
        cursor.execute(
            "insert into public.importacoes (fonte_id, status)"
            " values (%s, 'concluida') returning id",
            (tenant.fonte_id,),
        )
        historica = str(cursor.fetchone()[0])

        importacao_id = resolver_importacao(cursor, tenant.documento, tenant.competencia)
        assert importacao_id != historica

        cursor.execute(
            "select competencia_id::text from public.importacoes where id = %s",
            (importacao_id,),
        )
        assert cursor.fetchone()[0] == tenant.competencia.id

        # A mesma fonte/competencia e' reutilizada (idempotencia).
        assert (
            resolver_importacao(cursor, tenant.documento, tenant.competencia)
            == importacao_id
        )
    finally:
        _encerrar(banco)


def test_importacoes_de_competencias_distintas_nao_sao_confundidas():
    banco, tenant = _banco_com_tenant()
    try:
        cursor = banco.cursor()
        cursor.execute(
            "insert into public.competencias (condominio_id, ano, mes, data_inicio, data_fim)"
            " values (%s, 2026, 11, '2026-11-01', '2026-11-30') returning id",
            (tenant.condominio_id,),
        )
        outra_id = str(cursor.fetchone()[0])
        outra = Competencia(
            id=outra_id,
            condominio_id=tenant.condominio_id,
            ano=2026,
            mes=11,
        )

        primeira = resolver_importacao(cursor, tenant.documento, tenant.competencia)
        segunda = resolver_importacao(cursor, tenant.documento, outra)

        assert primeira != segunda
        cursor.execute(
            "select id::text, competencia_id::text from public.importacoes"
            " where id in (%s, %s) order by id",
            (primeira, segunda),
        )
        encontradas = {linha[1] for linha in cursor.fetchall()}
        assert encontradas == {tenant.competencia.id, outra.id}
    finally:
        _encerrar(banco)


# ---------------------------------------------------------------------------
# 3. Tipo de movimento a partir de debito/credito
# ---------------------------------------------------------------------------


def test_tipo_movimento_vem_do_debito_e_do_credito():
    doc = documento()
    credito = item(0, dados={"data_lancamento": "05/10/2026", "credito": 150.0, "debito": 0})
    debito = item(1, dados={"data_lancamento": "06/10/2026", "credito": 0, "debito": 42.35})

    plano = planejar(doc, competencia(), str(uuid4()), [credito, debito])
    por_item = {r.processamento_item_id: r for r in plano.promoviveis}

    assert por_item[credito.id].tipo_movimento == "credito"
    assert por_item[credito.id].valor == 150.0
    assert por_item[debito.id].tipo_movimento == "debito"
    assert por_item[debito.id].valor == 42.35


# ---------------------------------------------------------------------------
# 4. `dados_origem` preserva o JSONB original da extracao
# ---------------------------------------------------------------------------


def test_dados_origem_preserva_json_original():
    doc = documento()
    dados = {
        "data_lancamento": "05/10/2026",
        "historico": "PIX RECEBIDO",
        "documento": "DOC-9",
        "debito": 0,
        "credito": 1234.56,
        "extra": {"campos": ["a", "b"], "nulo": None},
    }
    origem = item(0, dados=dados)
    plano = planejar(doc, competencia(), str(uuid4()), [origem])

    registro = plano.promoviveis[0]
    assert registro.dados_origem["dados"] == dados
    assert registro.dados_origem["dados"] is not dados  # copia, nao referencia


# ---------------------------------------------------------------------------
# 5. Idempotencia: o mesmo item nao gera dois registros
# ---------------------------------------------------------------------------


def test_idempotencia_nao_duplica_registro():
    banco, tenant = _banco_com_tenant()
    try:
        doc = tenant.documento
        comp = tenant.competencia
        origem = tenant.inserir_item(ordem=0)
        importacao_id = resolver_importacao(banco.cursor(), doc, comp)

        primeiro = gravar_plano(
            banco.cursor(), planejar(doc, comp, importacao_id, [origem])
        )
        segundo = gravar_plano(
            banco.cursor(), planejar(doc, comp, importacao_id, [origem])
        )

        assert primeiro.inseridos == 1
        assert segundo.inseridos == 0
        assert segundo.ignorados == 1
        assert tenant.contar_staging() == 1

        from scripts.importador.integracao_staging import finalizar_importacao

        finalizar_importacao(
            banco.cursor(), importacao_id, linhas_lidas=1, linhas_novas=1
        )
        assert tenant.status_importacao(importacao_id) == "concluida"
    finally:
        _encerrar(banco)


# ---------------------------------------------------------------------------
# 6. Reprocessamento: apagar os itens preserva o staging e refaz o vinculo
# ---------------------------------------------------------------------------


def test_reprocessamento_preserva_staging_e_refaz_vinculo():
    banco, tenant = _banco_com_tenant()
    try:
        doc = tenant.documento
        comp = tenant.competencia
        origem = tenant.inserir_item(ordem=0)
        importacao_id = resolver_importacao(banco.cursor(), doc, comp)
        gravar_plano(banco.cursor(), planejar(doc, comp, importacao_id, [origem]))

        # A Edge Function apaga os itens e insere novos no reprocessamento.
        tenant.apagar_itens()
        assert tenant.contar_staging() == 1
        assert tenant.vinculo_item_do_staging() is None

        novo_item = tenant.inserir_item(ordem=0, id=str(uuid4()))
        resumo = gravar_plano(
            banco.cursor(), planejar(doc, comp, importacao_id, [novo_item])
        )

        assert resumo.religados == 1
        assert tenant.contar_staging() == 1
        assert tenant.vinculo_item_do_staging() == novo_item.id
    finally:
        _encerrar(banco)


# ---------------------------------------------------------------------------
# 7. Concorrencia: o indice unico parcial serializa duas gravacoes
# ---------------------------------------------------------------------------


def test_concorrencia_serializa_pelo_indice_unico():
    import psycopg2

    banco, tenant = _banco_com_tenant()
    concorrente = None
    try:
        doc = tenant.documento
        comp = tenant.competencia
        origem = tenant.inserir_item(ordem=0)
        importacao_id = resolver_importacao(banco.cursor(), doc, comp)
        plano = planejar(doc, comp, importacao_id, [origem])
        registro = plano.promoviveis[0]

        gravar_plano(banco.cursor(), plano)  # transacao ainda aberta

        concorrente = psycopg2.connect(**LOCAL)
        concorrente.autocommit = False
        with concorrente.cursor() as cursor:
            cursor.execute("set local statement_timeout = '400ms'")
            with pytest.raises(psycopg2.errors.QueryCanceled):
                cursor.execute(
                    "insert into public.staging_lancamentos ("
                    " importacao_id, fonte_id, condominio_id, competencia_ano,"
                    " competencia_mes, linha_origem, texto_origem, chave_natural,"
                    " numero_ocorrencia, status, processamento_item_id"
                    ") values (%s, %s, %s, %s, %s, %s, 'x', %s, 1, 'novo', %s)",
                    (
                        registro.importacao_id,
                        registro.fonte_id,
                        registro.condominio_id,
                        registro.competencia_ano,
                        registro.competencia_mes,
                        registro.linha_origem,
                        registro.chave_natural,
                        registro.processamento_item_id,
                    ),
                )
        concorrente.rollback()
        assert tenant.contar_staging() == 1
    finally:
        if concorrente is not None:
            concorrente.close()
        _encerrar(banco)


# ---------------------------------------------------------------------------
# 8. Isolamento: item de outro condominio e' recusado
# ---------------------------------------------------------------------------


def test_isolamento_recusa_item_de_outro_condominio():
    doc = documento()
    intruso = item(0, condominio_id="0e66430a-0000-4000-8000-0000000000ff")

    with pytest.raises(ErroTenant):
        planejar(doc, competencia(), str(uuid4()), [item(1), intruso])


# ---------------------------------------------------------------------------
# 9. Historico: entra na tupla normalizado e e' guardado como escrito
# ---------------------------------------------------------------------------


def test_historico_normalizado_na_tupla_e_preservado_no_registro():
    doc = documento()
    comp = competencia()
    a = item(0, dados={"data_lancamento": "05/10/2026", "credito": 10.0, "historico": "Taxa  Condominial"})
    b = item(1, dados={"data_lancamento": "05/10/2026", "credito": 10.0, "historico": "TAXA CONDOMINIAL"})
    c = item(2, dados={"data_lancamento": "05/10/2026", "credito": 10.0, "historico": "TAXA EXTRA"})

    plano = planejar(doc, comp, str(uuid4()), [a, b, c])
    chaves = {r.processamento_item_id: r.chave_natural for r in plano.promoviveis}

    # Mesmo fato (historico normalizado igual): ocorrencias 1 e 2, chaves distintas.
    assert chaves[a.id] != chaves[b.id]
    # Fato diferente: chave diferente.
    assert chaves[b.id] != chaves[c.id]
    # O texto guardado e' o original, nao o normalizado.
    por_item = {r.processamento_item_id: r for r in plano.promoviveis}
    assert por_item[a.id].historico == "Taxa  Condominial"


# ---------------------------------------------------------------------------
# 10. Separacao documental: balancete, despesas locais e BTG nao viram staging
# ---------------------------------------------------------------------------


@pytest.mark.parametrize(
    "tipo",
    ["balancete", "despesas_locais", "caixa_local", "extrato_aplicacao"],
)
def test_separacao_documental_nao_promove_outras_naturezas(tipo):
    doc = documento(tipo)
    plano = planejar(doc, competencia(), str(uuid4()), [item(0), item(1)])

    assert plano.promoviveis == []
    assert {p.motivo for p in plano.pendencias} == {MOTIVO_TIPO_DOCUMENTAL}


# ---------------------------------------------------------------------------
# 11. Desconhecidos permanecem pendencia
# ---------------------------------------------------------------------------


def test_desconhecido_fica_pendente_sem_promocao():
    doc = documento()
    plano = planejar(
        doc, competencia(), str(uuid4()), [item(0, classificacao="desconhecido")]
    )

    assert plano.promoviveis == []
    assert plano.pendencias[0].motivo == MOTIVO_CONTA_DESCONHECIDA


def test_pdf_sem_movimento_fica_pendente():
    doc = documento()
    pdf = item(0, classificacao="inferido", dados={"texto": "SALDO 1.000,00", "valores": ["1.000,00"]})
    plano = planejar(doc, competencia(), str(uuid4()), [pdf])

    assert plano.promoviveis == []
    assert plano.pendencias[0].motivo == MOTIVO_MOVIMENTO_INDETERMINADO


# ---------------------------------------------------------------------------
# 12. Inferidos sao promovidos com marcacao explicita
# ---------------------------------------------------------------------------


def test_inferido_e_promovido_com_marcacao_explicita():
    doc = documento()
    plano = planejar(
        doc, competencia(), str(uuid4()), [item(0, classificacao="inferido")]
    )

    registro = plano.promoviveis[0]
    assert registro.classificacao_origem == "inferido"
    assert registro.status == "novo"
    assert registro.mensagem == MENSAGEM_INFERIDO
    assert registro.dados_origem["classificacao"] == "inferido"


def test_importacao_ausente_nao_promove():
    doc = documento()
    plano = planejar(doc, competencia(), None, [item(0)])

    assert plano.promoviveis == []
    assert plano.pendencias[0].motivo == MOTIVO_IMPORTACAO_AUSENTE


# ---------------------------------------------------------------------------
# Apoio: banco local sintetico (sempre desfeito)
# ---------------------------------------------------------------------------


def _encerrar(banco) -> None:
    banco.rollback()
    banco.close()


def _banco_com_tenant():
    """Abre o Local e cria um condominio sintetico dentro da transacao."""
    psycopg2 = pytest.importorskip("psycopg2")
    try:
        banco = psycopg2.connect(**LOCAL)
    except Exception:  # pragma: no cover - depende do ambiente
        pytest.skip("Supabase Local indisponivel")
    banco.autocommit = False

    cursor = banco.cursor()
    cursor.execute(
        "insert into public.condominios (nome) values ('CONDOMINIO TESTE E6643') returning id"
    )
    condominio_id = str(cursor.fetchone()[0])
    cursor.execute(
        "insert into public.competencias (condominio_id, ano, mes, data_inicio, data_fim)"
        " values (%s, 2026, 10, '2026-10-01', '2026-10-31') returning id",
        (condominio_id,),
    )
    competencia_id = str(cursor.fetchone()[0])
    cursor.execute(
        "insert into public.fontes_importacao (condominio_id, fonte, nome_arquivo,"
        " caminho_relativo, hash_sha256, tamanho_bytes, layout, competencia_id)"
        " values (%s, 'extrato', 'sintetico.xlsx', 'sintetico.xlsx', %s, 1, 'teste', %s)"
        " returning id",
        (condominio_id, "b" * 64, competencia_id),
    )
    fonte_id = str(cursor.fetchone()[0])
    cursor.execute(
        "insert into public.processamento_documentos (condominio_id, fonte_id,"
        " competencia_id, tipo_documento, hash_sha256, parser_versao)"
        " values (%s, %s, %s, 'extrato', %s, 'teste-1') returning id",
        (condominio_id, fonte_id, competencia_id, "b" * 64),
    )
    processamento_id = str(cursor.fetchone()[0])

    doc = DocumentoProcessado(
        id=processamento_id,
        condominio_id=condominio_id,
        fonte_id=fonte_id,
        competencia_id=competencia_id,
        tipo_documento="extrato",
        hash_sha256="b" * 64,
        parser_versao="teste-1",
    )
    comp = Competencia(
        id=competencia_id, condominio_id=condominio_id, ano=2026, mes=10
    )

    def inserir_item(ordem: int, id: str | None = None) -> ItemProcessado:
        item_id = id or str(uuid4())
        cursor.execute(
            "insert into public.processamento_itens (id, processamento_id,"
            " condominio_id, ordem, linha_origem, classificacao, codigo_conta,"
            " descricao_origem, confianca, chave_natural, dados)"
            " values (%s, %s, %s, %s, %s, 'reconhecido', '1.1.01', 'Taxa', 1, %s, %s)"
            " returning id",
            (
                item_id,
                processamento_id,
                condominio_id,
                ordem,
                ordem + 1,
                f"{processamento_id}:{ordem}",
                '{"data_lancamento": "05/10/2026", "historico": "TAXA CONDOMINIAL",'
                ' "documento": "DOC-1", "debito": 0, "credito": 150.0}',
            ),
        )
        return ItemProcessado(
            id=item_id,
            condominio_id=condominio_id,
            ordem=ordem,
            classificacao="reconhecido",
            dados={
                "data_lancamento": "05/10/2026",
                "historico": "TAXA CONDOMINIAL",
                "documento": "DOC-1",
                "debito": 0,
                "credito": 150.0,
            },
            linha_origem=ordem + 1,
            codigo_conta="1.1.01",
            descricao_origem="Taxa",
            confianca=1.0,
        )

    def contar_staging() -> int:
        cursor.execute(
            "select count(*) from public.staging_lancamentos where condominio_id = %s",
            (condominio_id,),
        )
        return cursor.fetchone()[0]

    def vinculo_item_do_staging():
        cursor.execute(
            "select processamento_item_id from public.staging_lancamentos"
            " where condominio_id = %s",
            (condominio_id,),
        )
        linha = cursor.fetchone()
        return str(linha[0]) if linha and linha[0] else None

    def apagar_itens() -> None:
        cursor.execute(
            "delete from public.processamento_itens where processamento_id = %s",
            (processamento_id,),
        )

    def status_importacao(importacao_id: str) -> str:
        cursor.execute(
            "select status::text from public.importacoes where id = %s",
            (importacao_id,),
        )
        return cursor.fetchone()[0]

    tenant = SimpleNamespace(
        condominio_id=condominio_id,
        fonte_id=fonte_id,
        competencia=comp,
        documento=doc,
        inserir_item=inserir_item,
        contar_staging=contar_staging,
        vinculo_item_do_staging=vinculo_item_do_staging,
        apagar_itens=apagar_itens,
        status_importacao=status_importacao,
    )
    return banco, tenant
