"""A linha de comando do importador.

    python -m scripts.importador receber --entrada dados_origem \\
        --condominio-id <uuid>

Cada comando devolve um relatorio (texto ou JSON) com o que foi feito e o
que ficou de fora — e o motivo.
"""

from __future__ import annotations

import argparse
import json
import logging
import sys
from pathlib import Path

from .config import EXTENSOES_ACEITAS, PASTA_DOCUMENTOS, PASTA_REGISTROS, PASTA_STAGING
from .processar import comando_processar
from .identificacao import detectar_competencia, identificar
from .modelos import DocumentoIdentificado
from .organizacao import calcular_hash_sha256, organizar
from .registro import registrar_fonte
from .pendentes import comando_pendentes

LOG = logging.getLogger("importador")


def _configurar_log(verbose: bool) -> None:
    logging.basicConfig(
        level=logging.DEBUG if verbose else logging.INFO,
        format="%(levelname)s %(message)s",
        stream=sys.stderr,
    )


def listar_arquivos(pasta_entrada: Path) -> list[Path]:
    """Os arquivos elegiveis da pasta de entrada (ignorando os temporarios)."""
    encontrados: list[Path] = []
    for arquivo in sorted(pasta_entrada.rglob("*")):
        if not arquivo.is_file():
            continue
        if arquivo.name.startswith("~$"):
            continue
        if arquivo.suffix.lower() not in EXTENSOES_ACEITAS:
            continue
        encontrados.append(arquivo)
    return encontrados


def comando_receber(args) -> int:
    """Recepcao: identifica, organiza e registra os documentos recebidos."""
    from .db import ErroConexao, com_conexao

    pasta_entrada = Path(args.entrada).resolve()
    pasta_documentos = Path(args.documentos).resolve()
    if not pasta_entrada.is_dir():
        LOG.error("a pasta de entrada nao existe: %s", pasta_entrada)
        return 2

    arquivos = listar_arquivos(pasta_entrada)
    if not arquivos:
        LOG.warning("nenhum arquivo elegivel em %s", pasta_entrada)

    documentos: list[DocumentoIdentificado] = []
    for arquivo in arquivos:
        documento = DocumentoIdentificado(
            caminho_origem=str(arquivo),
            nome_original=arquivo.name,
            extensao=arquivo.suffix.lower(),
        )

        tipo, justificativa = identificar(arquivo)
        documento.tipo = tipo
        documento.mensagem = "" if tipo else justificativa

        if tipo:
            competencia, mensagem = detectar_competencia(arquivo)
            documento.competencia = competencia
            if not competencia:
                documento.situacao = "erro"
                documento.mensagem = mensagem or "competencia nao detectada"
            elif mensagem:
                # o periodo nao fecha (mes nao cheio, datas trocadas)
                documento.situacao = "erro"
                documento.mensagem = mensagem
            else:
                documento.hash_sha256 = calcular_hash_sha256(arquivo)
                documento.situacao = "identificado"
        else:
            documento.situacao = "erro"

        documentos.append(documento)

    # --- organizacao (move/ignora/versao) ---
    for documento in documentos:
        if documento.situacao != "identificado":
            continue
        organizar(documento, pasta_documentos, mover=not args.sem_mover)
        # A duplicata exata NAO e' movida (o arquivo ja esta no lugar), mas
        # continua sendo REGISTRADA: o banco precisa saber que o documento
        # existe (e' o que a cobertura mostra).
        if documento.situacao == "duplicata":
            documento.situacao = "organizado"

    # --- registro no banco ---
    fonte_id = None
    erro_banco = ""
    if args.condominio_id and not args.sem_registro:
        try:
            with com_conexao(args.dsn) as conexao:
                for documento in documentos:
                    if documento.situacao not in ("organizado",):
                        continue
                    fonte_id = registrar_fonte(conexao, documento, args.condominio_id)
                conexao.commit()
        except ErroConexao as erro:
            erro_banco = str(erro)
            LOG.error("nao foi possivel registrar no banco: %s", erro)
    elif not args.condominio_id:
        erro_banco = "sem --condominio-id: os documentos foram organized, mas nao registrados"

    # --- relatorio ---
    resumo = {
        "pasta_entrada": str(pasta_entrada),
        "pasta_documentos": str(pasta_documentos),
        "erro_banco": erro_banco,
        "documentos": [
            {
                "nome_original": d.nome_original,
                "tipo": d.tipo,
                "competencia": d.competencia,
                "situacao": d.situacao,
                "versao": d.versao,
                "precisa_revisao": d.precisa_revisao,
                "nome_novo": d.nome_novo,
                "hash_sha256": d.hash_sha256,
                "mensagem": d.mensagem,
            }
            for d in documentos
        ],
    }

    if args.json:
        print(json.dumps(resumo, indent=2, ensure_ascii=False))
    else:
        _imprimir_relatorio(resumo)

    # o registro em arquivo (o log da operacao)
    pasta_registros = Path(args.registros) if args.registros else PASTA_REGISTROS
    try:
        pasta_registros.mkdir(parents=True, exist_ok=True)
        destino = pasta_registros / "recebimento.json"
        destino.write_text(
            json.dumps(resumo, indent=2, ensure_ascii=False),
            encoding="utf-8",
        )
    except OSError as erro:
        LOG.warning("nao foi possivel gravar o registro: %s", erro)

    return 0


def _imprimir_relatorio(resumo: dict) -> None:
    print(f"Entrada:    {resumo['pasta_entrada']}")
    print(f"Documentos: {resumo['pasta_documentos']}")
    if resumo["erro_banco"]:
        print(f"Atencao:    {resumo['erro_banco']}")
    print("")
    for documento in resumo["documentos"]:
        marca = {
            "organizado": "OK      ",
            "identificado": "PENDENTE",
            "duplicata": "DUPLICAT",
            "erro": "ERRO    ",
        }.get(documento["situacao"], documento["situacao"])
        linha = (
            f"  [{marca}] {documento['nome_original']}"
            f"  ->  {documento['tipo'] or '?'} / {documento['competencia'] or '?'}"
        )
        if documento["nome_novo"]:
            linha += f"  ->  {documento['nome_novo']}"
        if documento["versao"] > 1:
            linha += f"  (versao {documento['versao']})"
        print(linha)
        if documento["mensagem"]:
            print(f"              {documento['mensagem']}")


def construir_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="python -m scripts.importador",
        description="Importador de documentos do condominio (local).",
    )
    parser.add_argument("--verbose", action="store_true", help="log detalhado")
    sub = parser.add_subparsers(dest="comando", required=True)

    receber = sub.add_parser(
        "receber",
        help="identifica, organiza e registra os documentos recebidos",
    )
    receber.add_argument("--entrada", required=True, help="pasta de entrada")
    receber.add_argument(
        "--documentos",
        default=str(PASTA_DOCUMENTOS),
        help="pasta onde os documentos sao organizados (AAAA-MM)",
    )
    receber.add_argument(
        "--condominio-id",
        default="",
        help="id do condominio (para registrar em fontes_importacao)",
    )
    receber.add_argument("--dsn", default="", help="conexao do Postgres (ou $DATABASE_URL)")
    receber.add_argument("--registros", default="", help="pasta do registro da operacao")
    receber.add_argument("--json", action="store_true", help="saida em JSON")
    receber.add_argument(
        "--sem-mover",
        action="store_true",
        help="nao move os arquivos (so identifica)",
    )
    receber.add_argument(
        "--sem-registro",
        action="store_true",
        help="nao grava em fontes_importacao",
    )
    receber.set_defaults(func=comando_receber)

    processar = sub.add_parser(
        "processar",
        help="le os documentos organizados, valida e promove para o painel",
    )
    processar.add_argument(
        "--documentos",
        default=str(PASTA_DOCUMENTOS),
        help="pasta com os documentos organizados (AAAA-MM)",
    )
    processar.add_argument(
        "--condominio-id",
        required=True,
        help="id do condominio",
    )
    processar.add_argument("--dsn", default="", help="conexao do Postgres (ou $DATABASE_URL)")
    processar.add_argument(
        "--ignorar",
        action="append",
        default=[],
        help="competencia a ignorar (ex.: 2026-10) — pode repetir",
    )
    processar.add_argument(
        "--staging",
        default=str(PASTA_STAGING),
        help="pasta onde fica o que reprovou (com o motivo)",
    )
    processar.add_argument("--registros", default="", help="pasta do registro da operacao")
    processar.add_argument("--json", action="store_true", help="saida em JSON")
    processar.set_defaults(func=comando_processar)

    pendentes = sub.add_parser(
        "pendentes",
        help="baixa do bucket os documentos enviados pelo app e processa",
    )
    pendentes.add_argument(
        "--condominio-id",
        required=True,
        help="id do condominio (o importador filtra SEMPRE por ele)",
    )
    pendentes.add_argument("--dsn", default="", help="conexao do Postgres (ou $DATABASE_URL)")
    pendentes.add_argument(
        "--ignorar",
        action="append",
        default=[],
        help="competencia a ignorar (ex.: 2026-10) — pode repetir",
    )
    pendentes.add_argument("--registros", default="", help="pasta do registro da operacao")
    pendentes.set_defaults(func=comando_pendentes)

    return parser


def main(argv: list[str] | None = None) -> int:
    parser = construir_parser()
    args = parser.parse_args(argv)
    _configurar_log(args.verbose)
    return int(args.func(args) or 0)
