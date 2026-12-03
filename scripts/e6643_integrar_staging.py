# -*- coding: utf-8 -*-
"""Integra o processamento automatico ao staging (E6.6.4.3).

    python -m scripts.e6643_integrar_staging --condominio-id <uuid>            # simula
    python -m scripts.e6643_integrar_staging --condominio-id <uuid> --aplicar  # grava

Por padrao NAO escreve nada: monta o plano e mostra o resumo. Com
`--aplicar`, grava os registros de staging (status `novo`) e fecha a
importacao. Nunca cria lancamento, nunca aprova staging e nunca chama
`fn_aprovar_staging`.

A conexao vem de `--dsn` ou de `$DATABASE_URL`. Use a credencial de
servico/importador: a gravacao no staging exige papel com BYPASSRLS.
"""

from __future__ import annotations

import argparse
import json
import sys
from typing import Any

from .importador import db
from .importador.integracao_staging import (
    Competencia,
    DocumentoProcessado,
    ItemProcessado,
    finalizar_importacao,
    gravar_plano,
    planejar,
    resolver_importacao,
    resumir_planos,
)

STATUS_PROCESSADOS = ("processado", "processado_com_pendencias")

_SQL_DOCUMENTOS = """
select id, condominio_id, fonte_id, competencia_id,
       tipo_documento, hash_sha256, parser_versao
  from public.processamento_documentos
 where status = any(%s)
   and (%s::uuid is null or condominio_id = %s::uuid)
   and (%s::uuid is null or id = %s::uuid)
 order by criado_em, id
"""

_SQL_COMPETENCIA = """
select id, condominio_id, ano, mes from public.competencias where id = %s
"""

_SQL_ITENS = """
select id, condominio_id, ordem, classificacao, dados,
       linha_origem, codigo_conta, descricao_origem,
       fundo_sugerido_id, rubrica_sugerida_id, confianca, chave_natural
  from public.processamento_itens
 where processamento_id = %s
 order by ordem, id
"""


def _documentos(cursor, condominio_id: str | None, processamento_id: str | None):
    cursor.execute(
        _SQL_DOCUMENTOS,
        (list(STATUS_PROCESSADOS), condominio_id, condominio_id, processamento_id, processamento_id),
    )
    return cursor.fetchall()


def _competencia(cursor, competencia_id: str | None) -> Competencia | None:
    if not competencia_id:
        return None
    cursor.execute(_SQL_COMPETENCIA, (competencia_id,))
    linha = cursor.fetchone()
    if not linha:
        return None
    return Competencia(id=str(linha[0]), condominio_id=str(linha[1]), ano=linha[2], mes=linha[3])


def _itens(cursor, processamento_id: str) -> list[ItemProcessado]:
    cursor.execute(_SQL_ITENS, (processamento_id,))
    itens = []
    for linha in cursor.fetchall():
        itens.append(
            ItemProcessado(
                id=str(linha[0]),
                condominio_id=str(linha[1]),
                ordem=linha[2],
                classificacao=linha[3],
                dados=linha[4] or {},
                linha_origem=linha[5],
                codigo_conta=linha[6],
                descricao_origem=linha[7],
                fundo_sugerido_id=str(linha[8]) if linha[8] else None,
                rubrica_sugerida_id=str(linha[9]) if linha[9] else None,
                confianca=float(linha[10]) if linha[10] is not None else None,
                chave_natural=linha[11],
            )
        )
    return itens


def _resumo_gravacao(resumo) -> dict[str, Any]:
    return resumo.como_dicionario()


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dsn", default="", help="conexao do Postgres (ou $DATABASE_URL)")
    parser.add_argument("--condominio-id", default=None, help="restringe a um condominio")
    parser.add_argument("--processamento-id", default=None, help="restringe a um documento")
    parser.add_argument(
        "--aplicar",
        action="store_true",
        help="grava o staging (sem esta opcao apenas simula)",
    )
    parser.add_argument(
        "--sem-criar-importacao",
        action="store_true",
        help="nao cria `importacoes`; usa apenas a que ja existir",
    )
    parser.add_argument("--json", action="store_true", help="saida em JSON")
    args = parser.parse_args(argv)

    conexao = db.conectar(args.dsn or None)
    conexao.autocommit = False
    relatorio: dict[str, Any] = {"aplicado": bool(args.aplicar), "documentos": []}
    planos = []

    try:
        with conexao.cursor() as cursor:
            for linha in _documentos(cursor, args.condominio_id, args.processamento_id):
                documento = DocumentoProcessado(
                    id=str(linha[0]),
                    condominio_id=str(linha[1]),
                    fonte_id=str(linha[2]),
                    competencia_id=str(linha[3]) if linha[3] else None,
                    tipo_documento=linha[4],
                    hash_sha256=linha[5],
                    parser_versao=linha[6] or "",
                )
                competencia = _competencia(cursor, documento.competencia_id)
                itens = _itens(cursor, documento.id)

                importacao_id = None
                if competencia is not None:
                    importacao_id = resolver_importacao(
                        cursor,
                        documento,
                        competencia,
                        criar=not args.sem_criar_importacao,
                    )

                plano = planejar(documento, competencia, importacao_id, itens)
                planos.append(plano)

                item: dict[str, Any] = plano.resumo()
                item["importacao_id"] = importacao_id
                if args.aplicar:
                    resumo = gravar_plano(cursor, plano)
                    item["gravacao"] = _resumo_gravacao(resumo)
                    if importacao_id:
                        finalizar_importacao(
                            cursor,
                            importacao_id,
                            linhas_lidas=plano.total_itens,
                            linhas_novas=resumo.inseridos + resumo.religados,
                        )
                relatorio["documentos"].append(item)

        if args.aplicar:
            conexao.commit()
        else:
            conexao.rollback()
    except Exception:
        conexao.rollback()
        raise
    finally:
        conexao.close()

    relatorio["consolidado"] = resumir_planos(planos)

    if args.json:
        print(json.dumps(relatorio, ensure_ascii=False, indent=2, default=str))
    else:
        consolidado = relatorio["consolidado"]
        print(f"documentos: {consolidado['documentos']}")
        print(f"itens: {consolidado['total_itens']}")
        print(f"promoviveis para staging: {consolidado['promoviveis']}")
        print(f"pendencias: {consolidado['pendencias']}")
        for motivo, quantidade in sorted(consolidado["por_motivo"].items()):
            print(f"  - {motivo}: {quantidade}")
        for documento in relatorio["documentos"]:
            print(
                f"[{documento['tipo_documento']}] {documento['processamento_id']}: "
                f"{documento['promoviveis']} promoviveis, "
                f"{documento['pendencias']} pendencias"
            )
        print("NADA FOI GRAVADO (simulacao)." if not args.aplicar else "Staging gravado.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
