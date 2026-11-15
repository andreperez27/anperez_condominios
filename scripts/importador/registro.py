"""Registro da recepcao em ``fontes_importacao``.

O registro e' o que faz a COBERTURA (a view `v_documentos_competencia`)
refletir a realidade: o arquivo chegou (status ``detectado`` — recebido,
ainda nao importado) e o balancete mostra "recebido, ainda nao importado".

O `fontes_importacao.fonte` e' o enum do banco; o tipo fino do documento
(por exemplo "extrato da conta de investimento") fica no `layout`, que e'
justamente para isso.
"""

from __future__ import annotations

from datetime import date

from .config import (
    LAYOUT_ARQUIVO,
    STATUS_RECEBIDO,
    TIPO_EXTRATO,
    TIPO_EXTRATO_APLICACAO,
)
from .modelos import DocumentoIdentificado

#: O tipo do documento e' gravado no enum `fonte_contabil`.
FONTE_ENUM = {
    TIPO_EXTRATO: "extrato",
    TIPO_EXTRATO_APLICACAO: "extrato",
    "balancete": "balancete",
    "despesas_locais": "caixa_local",
}


def id_competencia(conexao, condominio_id: str, ano: int, mes: int) -> str:
    """O id da competencia (cria a competencia se ela ainda nao existir).

    A competencia e' o mes de REFERENCIA do documento; as datas do periodo
    viram o inicio e o fim.
    """
    with conexao.cursor() as cursor:
        cursor.execute(
            "select id from public.competencias "
            " where condominio_id = %s and ano = %s and mes = %s",
            (condominio_id, ano, mes),
        )
        linha = cursor.fetchone()
        if linha:
            return str(linha[0])

        ultimo_dia = date(ano, mes, 1)
        from calendar import monthrange

        ultimo_dia = date(ano, mes, monthrange(ano, mes)[1])
        cursor.execute(
            "insert into public.competencias (condominio_id, ano, mes, data_inicio, data_fim) "
            "values (%s, %s, %s, %s, %s) returning id",
            (condominio_id, ano, mes, date(ano, mes, 1), ultimo_dia),
        )
        return str(cursor.fetchone()[0])


def registrar_fonte(
    conexao,
    documento: DocumentoIdentificado,
    condominio_id: str,
) -> str | None:
    """Registra o documento recebido em `fontes_importacao`.

    Devolve o id da fonte registrada (ou ``None`` se o documento nao tem
    identificacao completa).
    """
    if not documento.identificacao_ok:
        return None

    from pathlib import Path

    ano, mes = (int(parte) for parte in documento.competencia.split("-"))
    competencia_id = id_competencia(conexao, condominio_id, ano, mes)

    fonte = FONTE_ENUM.get(documento.tipo, "extrato")
    layout = LAYOUT_ARQUIVO.get(documento.tipo, "documento_v1")

    caminho = Path(documento.caminho_destino or documento.caminho_origem)
    try:
        tamanho = caminho.stat().st_size
    except OSError:
        tamanho = 0

    # O `caminho_relativo` e' SEMPRE relativo a pasta de trabalho: o
    # caminho absoluto nao entra no banco (o banco pode mudar de maquina).
    caminho_relativo = documento.nome_novo or caminho.name

    with conexao.cursor() as cursor:
        cursor.execute(
            """
            insert into public.fontes_importacao (
                condominio_id, fonte, nome_arquivo, caminho_relativo, hash_sha256,
                tamanho_bytes, layout, competencia_id, status, mensagem
            )
            values (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
            on conflict (condominio_id, hash_sha256, layout) do update
               set nome_arquivo    = excluded.nome_arquivo,
                   caminho_relativo = excluded.caminho_relativo,
                   competencia_id   = excluded.competencia_id,
                   status           = excluded.status,
                   mensagem         = excluded.mensagem
            returning id
            """,
            (
                condominio_id,
                fonte,
                documento.nome_original,
                caminho_relativo,
                documento.hash_sha256,
                tamanho,
                layout,
                competencia_id,
                STATUS_RECEBIDO,
                documento.mensagem or None,
            ),
        )
        return str(cursor.fetchone()[0])
