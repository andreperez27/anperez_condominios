# -*- coding: utf-8 -*-
"""O comando `processar`: le os documentos organizados, valida e promove.

Fluxo de uma competencia:

  1. le o balancete (e a conta de despesas locais) — `parsers/`;
  2. roda as validacoes cruzadas — `validacoes.py`;
  3. se TODAS passarem: promove para as tabelas do painel — `promocao.py`;
     se alguma falhar: NAO escreve nada e a competencia fica em STAGING,
     com o motivo.

O que reprova fica no arquivo de staging (JSON), na pasta de trabalho —
fora do repositorio.
"""

from __future__ import annotations

import json
import logging
from pathlib import Path

from .config import PASTA_STAGING
from .modelos import DadosBalancete, DadosDespesasLocais

LOG = logging.getLogger("importador")


def _competencias_disponiveis(pasta_documentos: Path) -> dict[str, dict[str, Path]]:
    """As competencias com documento Balancete (e a pasta de cada competencia)."""
    encontradas: dict[str, dict[str, Path]] = {}
    if not pasta_documentos.exists():
        return encontradas
    for pasta in sorted(pasta_documentos.iterdir()):
        if not pasta.is_dir():
            continue
        balancete = pasta / f"balancete_{pasta.name}.pdf"
        if not balancete.exists():
            continue
        despesas = pasta / f"despesas_locais_{pasta.name}.pdf"
        encontradas[pasta.name] = {
            "balancete": balancete,
            "despesas_locais": despesas if despesas.exists() else None,
        }
    return encontradas


def _fonte_por_layout(conexao, condominio_id: str, competencia_id: str, layout: str):
    """O id da fonte registrada para a competencia (pelo layout)."""
    with conexao.cursor() as cursor:
        cursor.execute(
            "select id from public.fontes_importacao "
            " where condominio_id = %s and competencia_id = %s and layout = %s "
            " order by detectado_em desc limit 1",
            (condominio_id, competencia_id, layout),
        )
        linha = cursor.fetchone()
    return str(linha[0]) if linha else None


def _competencia_id(conexao, condominio_id: str, ano: int, mes: int):
    with conexao.cursor() as cursor:
        cursor.execute(
            "select id from public.competencias where condominio_id = %s and ano = %s and mes = %s",
            (condominio_id, ano, mes),
        )
        linha = cursor.fetchone()
    return str(linha[0]) if linha else None


def comando_processar(args) -> int:
    """Processa os documentos organizados: valida e promove."""
    from .db import ErroConexao, com_conexao
    from .parsers.balancete import parse_balancete
    from .parsers.despesas_locais import parse_despesas_locais
    from .promocao import (
        id_competencia,
        promover,
        saldos_finais_anteriores,
    )
    from .validacoes import reprovou, validar

    pasta_documentos = Path(args.documentos).resolve()
    ignorar = {c.strip() for c in (args.ignorar or []) if c.strip()}

    documentos = _competencias_disponiveis(pasta_documentos)
    if not documentos:
        LOG.warning("nenhum balancete em %s", pasta_documentos)
        return 2

    relatorio: list[dict] = []
    pasta_staging = Path(args.staging) if args.staging else PASTA_STAGING
    pasta_staging.mkdir(parents=True, exist_ok=True)

    for competencia, caminhos in sorted(documentos.items()):
        if competencia in ignorar:
            relatorio.append({
                "competencia": competencia,
                "situacao": "ignorada",
                "mensagem": "ignorada por parametro",
            })
            continue

        ano, mes = (int(parte) for parte in competencia.split("-"))

        balancete: DadosBalancete = parse_balancete(caminhos["balancete"])
        despesas: DadosDespesasLocais | None = None
        if caminhos["despesas_locais"]:
            despesas = parse_despesas_locais(caminhos["despesas_locais"])

        with com_conexao(args.dsn) as conexao:
            from .promocao import fundos_do_condominio

            fundos = fundos_do_condominio(conexao, args.condominio_id)
            principal = next((f for f in fundos if f["natureza"] == "principal"), None)
            if principal is None:
                LOG.error("o condominio nao tem um fundo principal")
                return 2

            from .texto import para_casamento

            nome_principal = para_casamento(principal["nome"])
            anteriores = saldos_finais_anteriores(conexao, args.condominio_id, ano, mes)

            resultados = validar(balancete, despesas, nome_principal, anteriores)
            falhas = reprovou(resultados)

            if falhas:
                # NADA vai para as tabelas do painel: fica em staging
                destino = pasta_staging / f"{competencia}.json"
                destino.write_text(
                    json.dumps(
                        {
                            "competencia": competencia,
                            "situacao": "reprovada",
                            "validacoes": [
                                {
                                    "nome": r.nome,
                                    "passou": r.passou,
                                    "mensagem": r.mensagem,
                                    "esperado": r.valor_esperado,
                                    "encontrado": r.valor_encontrado,
                                }
                                for r in resultados
                            ],
                            "resumo_financeiro": [
                                {
                                    "descricao": l.descricao,
                                    "saldo_anterior": l.saldo_anterior,
                                    "creditos": l.creditos,
                                    "debitos": l.debitos,
                                    "saldo_final": l.saldo_final,
                                }
                                for l in balancete.resumo_financeiro
                            ],
                            "saldo_final_balancete": balancete.saldo_final_balancete,
                        },
                        indent=2,
                        ensure_ascii=False,
                    ),
                    encoding="utf-8",
                )
                relatorio.append({
                    "competencia": competencia,
                    "situacao": "reprovada",
                    "mensagem": "; ".join(r.mensagem for r in falhas),
                    "staging": str(destino),
                })
                LOG.warning("%s REPROVADA: %s", competencia, "; ".join(r.mensagem for r in falhas))
                continue

            # --- a promocao (em uma transacao) ---
            competencia_id = id_competencia(conexao, args.condominio_id, ano, mes)
            fonte_balancete = _fonte_por_layout(conexao, args.condominio_id, competencia_id, "balancete_v1")
            fonte_despesas = _fonte_por_layout(conexao, args.condominio_id, competencia_id, "caixa_local_v1")

            resultado = promover(
                conexao,
                args.condominio_id,
                balancete,
                despesas,
                fonte_balancete,
                fonte_despesas,
            )
            conexao.commit()

        relatorio.append({
            "competencia": competencia,
            "situacao": "promovida",
            "mensagem": "",
            "gravados": resultado["gravados"],
        })
        LOG.info("%s promovida", competencia)

    if args.json:
        print(json.dumps(relatorio, indent=2, ensure_ascii=False))
    else:
        print("Competencia          Situacao    Detalhe")
        for item in relatorio:
            print(
                f"  {item['competencia']:<18} {item['situacao']:<11} {item.get('mensagem', '')}"
            )

    pasta_registros = Path(args.registros) if args.registros else None
    if pasta_registros:
        pasta_registros.mkdir(parents=True, exist_ok=True)
        (pasta_registros / "processamento.json").write_text(
            json.dumps(relatorio, indent=2, ensure_ascii=False), encoding="utf-8"
        )

    return 0
