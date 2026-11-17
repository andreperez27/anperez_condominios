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

from .config import (
    ARQUIVO_AUDITORIA_BTG,
    ARQUIVO_SEED_BTG,
    EXTENSOES_ACEITAS,
    PASTA_DOCUMENTOS,
    PASTA_REGISTROS,
    PASTA_STAGING,
    PLANILHA_HISTORICA_BTG,
)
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


def _padrao_json(o):
    """O padrao para o json.dumps (Decimal do banco -> float, data -> ISO)."""
    from datetime import date
    from decimal import Decimal

    if isinstance(o, Decimal):
        return float(o)
    if isinstance(o, date):
        return o.isoformat()
    raise TypeError(f"tipo nao serializavel: {type(o).__name__}")


def _ocorrencia_para_dict(o) -> dict:
    """A ocorrencia de auditoria serializavel (o JSON do registro)."""
    return {
        "tipo": o.tipo,
        "competencia": o.competencia,
        "valor_encontrado": o.valor_encontrado,
        "valor_esperado": o.valor_esperado,
        "celula_origem": o.celula_origem,
        "mensagem": o.mensagem,
    }


def comando_carga_btg_historico(args) -> int:
    """A carga historica do BTG (a planilha do app antigo) com DRY-RUN."""
    import json

    from .db import ErroConexao, com_conexao
    from .historico_btg import (
        carregar_no_banco,
        conferir_composicao,
        fontes_somas_da_planilha,
        fontes_somas_de_extratos,
        gerar_auditoria_csv,
        gerar_seed_csv,
        ler_planilha_historica,
    )

    caminho_planilha = Path(args.planilha).resolve()
    if not caminho_planilha.is_file():
        LOG.error("a planilha historica nao existe: %s", caminho_planilha)
        return 2

    posicoes, ocorrencias = ler_planilha_historica(args.planilha)

    # --- a conferencia da composicao (as transferencias na conta corrente) ---
    somas = fontes_somas_da_planilha(caminho_planilha)
    if args.extratos:
        somas.update(fontes_somas_de_extratos(args.extratos))
    posicoes, ocorrencias = conferir_composicao(posicoes, somas, ocorrencias)

    # --- os CSVs (o seed completo e a auditoria, FORA do Git) ---
    seed = gerar_seed_csv(posicoes, args.seed)
    auditoria = gerar_auditoria_csv(ocorrencias, args.auditoria)

    relatorio = {
        "planilha": str(caminho_planilha),
        "seed": str(seed),
        "auditoria": str(auditoria),
        "competencias_no_seed": len(posicoes),
        "primeira": posicoes[0].competencia if posicoes else "",
        "ultima": posicoes[-1].competencia if posicoes else "",
        "saldo_final_ultima": posicoes[-1].saldo_final if posicoes else None,
        "ocorrencias": [_ocorrencia_para_dict(o) for o in ocorrencias],
    }

    # --- a carga no banco (dry-run por padrao) ---
    if args.condominio_id:
        try:
            with com_conexao(args.dsn) as conexao:
                carga = carregar_no_banco(
                    conexao,
                    args.condominio_id,
                    posicoes,
                    limite_inicio=args.limite_inicio,
                    limite_fim=args.limite_fim,
                    aplicar=args.aplicar,
                )
                carga = dict(carga)
                carga["ocorrencias"] = [
                    _ocorrencia_para_dict(o) for o in carga["ocorrencias"]
                ]
                relatorio["carga"] = carga
                if args.aplicar and not args.json:
                    # a conferencia final da carga (critério aprovado)
                    cursor = conexao.cursor()
                    cursor.execute(
                        "select count(*) from public.aplicacao_financeira_competencia ac"
                        "  join public.fundos f on f.id = ac.aplicacao_id"
                        " where ac.condominio_id = %s"
                        "   and f.natureza = 'aplicacao_financeira'",
                        (args.condominio_id,),
                    )
                    total = cursor.fetchone()[0]
                    relatorio["competencias_no_banco"] = int(total)
                    esperado = 18
                    if total != esperado:
                        relatorio["conferencia_final"] = (
                            f"CONFERENCIA FALHOU: esperadas {esperado} competencias "
                            f"(16 do seed + os extratos reais de 09 e 10/2026), "
                            f"encontradas {total} — REPORTAR AO AUDITOR"
                        )
                    else:
                        relatorio["conferencia_final"] = (
                            f"conferencia fechou: {total} competencias "
                            "(16 do seed + os extratos reais de 09 e 10/2026)"
                        )
        except ErroConexao as erro:
            relatorio["erro_banco"] = str(erro)
            LOG.error("nao foi possivel conectar: %s", erro)
    else:
        relatorio["carga"] = None

    if args.json:
        print(json.dumps(relatorio, indent=2, ensure_ascii=False, default=_padrao_json))
    else:
        _imprimir_carga(relatorio)

    # o registro da operacao (FORA do Git)
    pasta = Path(args.seed).parent
    pasta.mkdir(parents=True, exist_ok=True)
    (pasta / "carga_btg_historico.json").write_text(
        json.dumps(relatorio, indent=2, ensure_ascii=False, default=_padrao_json),
        encoding="utf-8",
    )
    return 0


def _imprimir_carga(r: dict) -> None:
    modo = (r.get("carga") or {}).get("modo", "sem banco")
    print(f"Planilha:   {r['planilha']}")
    print(f"Seed:       {r['seed']}  ({r['competencias_no_seed']} competencias: "
          f"{r['primeira']} a {r['ultima']})")
    print(f"Auditoria:  {r['auditoria']}  ({len(r['ocorrencias'])} ocorrencias)")
    print(f"Modo:       {modo}")
    carga = r.get("carga")
    if carga:
        print(f"Limite:     {carga['limite_inicio']} a {carga['limite_fim']}")
        print(f"Insercoes:  {len(carga['insercoes'])} | Atualizacoes: "
              f"{len(carga['atualizacoes'])} | Competencias novas: "
              f"{len(carga['competencias_criadas'])}")
        if carga.get("modo") != "aplicar":
            print("")
            print("  DRY-RUN: nada foi gravado. Use --aplicar para gravar.")
    recusas = (carga or {}).get("linhas_que_o_banco_recusa") or []
    if recusas:
        print("")
        print("Linhas que o BANCO RECUSA (a equacao nao fecha; nao sao gravadas):")
        for recusa in recusas:
            print(
                f"  {recusa['competencia']}: saldo da planilha "
                f"{recusa['saldo_encontrado']:.2f}, esperado "
                f"{recusa['saldo_esperado']:.2f}"
            )
    if r.get("competencias_no_banco") is not None:
        print(f"Competencias no banco (BTG): {r['competencias_no_banco']}")
        if r.get("conferencia_final"):
            print(f"Conferencia: {r['conferencia_final']}")
    if r["ocorrencias"]:
        print("")
        print("Ocorrencias da auditoria (NAO corrigidas):")
        for o in r["ocorrencias"]:
            print(f"  [{o['tipo']}] {o['competencia']} | {o['celula_origem']}")
            print(f"      {o['mensagem']}")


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

    carga = sub.add_parser(
        "carga_btg_historico",
        help="carga historica do BTG (a planilha do app antigo) com dry-run",
    )
    carga.add_argument(
        "--planilha",
        default=str(PLANILHA_HISTORICA_BTG),
        help="a planilha controle do app antigo (SOMENTE LEITURA)",
    )
    carga.add_argument(
        "--extratos",
        default="",
        help="pasta dos extratos reais organizados (AAAA-MM), para conferir a composicao",
    )
    carga.add_argument("--seed", default=str(ARQUIVO_SEED_BTG), help="o CSV de seed de saida")
    carga.add_argument(
        "--auditoria", default=str(ARQUIVO_AUDITORIA_BTG), help="o CSV da auditoria de saida"
    )
    carga.add_argument(
        "--condominio-id", default="", help="id do condominio (sem ele, so gera os CSVs)"
    )
    carga.add_argument("--dsn", default="", help="conexao do Postgres (ou $DATABASE_URL)")
    carga.add_argument(
        "--limite-inicio",
        default="2025-05",
        help="a primeira competencia que entra no banco (a decisao da Fase 0)",
    )
    carga.add_argument(
        "--limite-fim",
        default="2026-08",
        help="a ultima competencia do historico (de 09/2026 em diante, o dado vem do extrato)",
    )
    carga.add_argument(
        "--aplicar",
        action="store_true",
        help="grava no banco (o DEFAULT e' DRY-RUN: nada e' gravado)",
    )
    carga.add_argument("--json", action="store_true", help="saida em JSON")
    carga.set_defaults(func=comando_carga_btg_historico)

    return parser


def main(argv: list[str] | None = None) -> int:
    parser = construir_parser()
    args = parser.parse_args(argv)
    _configurar_log(args.verbose)
    return int(args.func(args) or 0)
