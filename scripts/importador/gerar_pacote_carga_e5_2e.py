# -*- coding: utf-8 -*-
"""Geracao do PACOTE DERIVADO DE CARGA (ETAPA E5.2E).

Le os JSON originais da E5.2B (SOMENTE LEITURA), aplica o reconhecimento
multicamadas e grava um NOVO pacote em dados_trabalho/json/2025-05/pacote_carga/
Nao modifica os JSON originais. Nao escreve em banco.
"""
from __future__ import annotations

import json
import logging
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from .carregar_referencias import carregar_referencias
from .config import PASTA_DADOS_TRABALHO
from .estrutura_json import calcular_hash_sha256
from .reconhecimento_multicamadas import reconhecer_multicamadas

LOG = logging.getLogger("pacote_carga")

PASTA_ORIGEM = PASTA_DADOS_TRABALHO / "json" / "2025-05"
PASTA_SAIDA = PASTA_ORIGEM / "pacote_carga"
COMPETENCIA = "2025-05"


def carregar(nome: str) -> dict:
    return json.loads((PASTA_ORIGEM / nome).read_text(encoding="utf-8"))


def _id_estavel(reg: dict) -> str:
    """Identificador LOCAL estavel (nao e' ID do Supabase)."""
    return (
        f"{COMPETENCIA}-L{reg.get('linha_origem')}"
        f"-{reg.get('codigo_conta')}"
        f"-{reg.get('numero_ocorrencia')}"
    )


def _elegivel(item: dict) -> tuple[bool, list[str]]:
    """Politica de elegibilidade explicita para futura carga (nao executa carga)."""
    motivos: list[str] = []
    # integridade dos campos
    for campo in ("data", "codigo_conta", "valor", "tipo_movimento",
                  "arquivo_origem", "hash_sha256", "linha_origem", "texto_origem"):
        if item.get(campo) in (None, ""):
            motivos.append(f"campo obrigatorio ausente: {campo}")
    # competencia
    if item.get("competencia") != COMPETENCIA:
        motivos.append("competencia divergente")
    # rastreabilidade
    if not item.get("hash_sha256") or item.get("linha_origem") is None:
        motivos.append("rastreabilidade incompleta")
    # duplicidade (o comparador da E5.2C nao encontrou duplicados; conferir ocorrencia)
    if item.get("numero_ocorrencia", 1) > 1 and item.get("duplicidade_candidata"):
        motivos.append("duplicidade candidata nao resolvida")
    # situacao de reconhecimento
    if item["reconhecimento_multicamadas"]["situacao"] in ("AMBIGUO", "DESCONHECIDO"):
        motivos.append("situacao de reconhecimento nao segura")
    # necessidade de revisao
    if item["reconhecimento_multicamadas"]["necessita_revisao"]:
        motivos.append("necessita revisao humana")
    # compatibilidade com staging (campos minimos presentes)
    if item.get("valor") is not None and float(item["valor"]) <= 0:
        motivos.append("valor invalido para staging")
    return (len(motivos) == 0, motivos)


def gerar_pacote() -> dict[str, Any]:
    PASTA_SAIDA.mkdir(parents=True, exist_ok=True)
    original = carregar("extrato.json")
    registros_originais = original["registros"]

    referencias = carregar_referencias()

    # hashes dos originais para conferencia
    hashes_entrada = {
        nome: calcular_hash_sha256(PASTA_ORIGEM / nome)
        for nome in ("extrato.json", "balancete.json", "caixa_local.json",
                     "planilha_resumo.json", "consolidado.json")
    }

    itens: list[dict[str, Any]] = []
    contadores: dict[str, int] = {
        "RECONHECIDO": 0, "INFERIDO": 0, "AMBIGUO": 0, "DESCONHECIDO": 0
    }
    valores_por_situacao: dict[str, float] = {k: 0.0 for k in contadores}

    for reg in registros_originais:
        reconhecimento = reconhecer_multicamadas(
            codigo=reg.get("codigo_conta", ""),
            descricao=reg.get("descricao_conta", ""),
            historico=reg.get("historico", ""),
            valor=float(reg.get("valor") or 0),
            tipo_movimento=reg.get("tipo_movimento", ""),
            referencias=referencias,
        )
        situacao = reconhecimento.situacao
        contadores[situacao] += 1
        valores_por_situacao[situacao] += float(reg.get("valor") or 0)

        # pendencia de decisao humana: verificar se o codigo esta na proposta E5.2D
        codigo = reg.get("codigo_conta", "")
        pendente_decisao = f"DEC-COD-{codigo}"

        item = {
            "id_local": _id_estavel(reg),
            "competencia": reg.get("competencia"),
            # dados originais preservados integralmente
            "data": reg.get("data"),
            "codigo_conta": reg.get("codigo_conta"),
            "descricao_conta": reg.get("descricao_conta"),
            "historico": reg.get("historico"),
            "valor": reg.get("valor"),
            "tipo_movimento": reg.get("tipo_movimento"),
            "numero_ocorrencia": reg.get("numero_ocorrencia", 1),
            "documento": reg.get("documento"),
            "unidade_numero": reg.get("unidade_numero"),
            "vencimento": reg.get("vencimento"),
            # rastreabilidade
            "arquivo_origem": reg.get("arquivo_origem"),
            "nome_arquivo": reg.get("nome_arquivo"),
            "hash_sha256": reg.get("hash_sha256"),  # campo original preservado
            "hash_origem": reg.get("hash_sha256"),  # alias explicito para rastreabilidade
            "linha_origem": reg.get("linha_origem"),
            "pagina": reg.get("pagina"),
            "texto_origem": reg.get("texto_origem"),
            # classificacao original (preservada, NAO alterada)
            "classificacao_original": {
                "fundo_id": reg.get("fundo_id"),
                "fundo_codigo": reg.get("fundo_codigo"),
                "rubrica_id": reg.get("rubrica_id"),
                "rubrica_codigo": reg.get("rubrica_codigo"),
                "status_reconhecimento": reg.get("status_reconhecimento"),
                "confianca": reg.get("confianca"),
                "alertas": reg.get("alertas", []),
            },
            # reconhecimento multicamadas (NOVO, separado)
            "reconhecimento_multicamadas": reconhecimento.para_dict(),
            "fundo_sugerido": reconhecimento.fundo_sugerido,
            "rubrica_sugerida": reconhecimento.rubrica_sugerida,
            "evidencias_utilizadas": [e.nome for e in reconhecimento.evidencias if e.contribuiu],
            "regras_aplicadas": [
                f"camada{e.camada}:{e.nome}" for e in reconhecimento.evidencias if e.contribuiu
            ],
            "conflitos": reconhecimento.conflitos,
            "necessita_revisao": reconhecimento.necessita_revisao,
            "pendente_decisao_humana": pendente_decisao,
        }
        elegivel, motivos = _elegivel(item)
        item["elegivel_carga_futura"] = elegivel
        item["motivos_nao_elegivel"] = motivos
        itens.append(item)

    elegiveis = [i for i in itens if i["elegivel_carga_futura"]]
    nao_elegiveis = [i for i in itens if not i["elegivel_carga_futura"]]

    pacote = {
        "competencia": COMPETENCIA,
        "gerado_em": datetime.now(timezone.utc).isoformat(),
        "finalidade": "Pacote derivado de carga — NENHUM dado enviado ao banco nesta fase",
        "total_lancamentos": len(itens),
        "hashes_entrada": hashes_entrada,
        "contadores_situacao": contadores,
        "valores_por_situacao": {k: round(v, 2) for k, v in valores_por_situacao.items()},
        "total_elegivel": len(elegiveis),
        "total_nao_elegivel": len(nao_elegiveis),
        "itens": itens,
        "nota": (
            "Cada situacao e' mutuamente exclusiva (nao ha dupla contagem). "
            "Um lancamento com mais de uma pendencia e' contado uma unica vez na sua "
            "situacao principal; as pendencias adicionais ficam em 'conflitos' e "
            "'motivos_nao_elegivel'."
        ),
    }

    caminho = PASTA_SAIDA / f"pacote_carga_{COMPETENCIA}.json"
    caminho.write_text(json.dumps(pacote, indent=2, ensure_ascii=False), encoding="utf-8")
    LOG.info("Pacote gravado: %s", caminho)

    # resumo de elegibilidade (arquivo separado)
    resumo = {
        "competencia": COMPETENCIA,
        "total_lancamentos": len(itens),
        "situacoes": contadores,
        "elegiveis": len(elegiveis),
        "nao_elegiveis": len(nao_elegiveis),
        "motivos_nao_elegibilidade": _contar_motivos(nao_elegiveis),
        "politica_elegibilidade": [
            "campos obrigatorios presentes", "competencia correta",
            "rastreabilidade completa", "sem duplicidade candidata",
            "situacao de reconhecimento segura", "sem necessidade de revisao",
            "valor valido para staging",
        ],
    }
    (PASTA_SAIDA / f"resumo_elegibilidade_{COMPETENCIA}.json").write_text(
        json.dumps(resumo, indent=2, ensure_ascii=False), encoding="utf-8"
    )
    return pacote


def _contar_motivos(itens: list[dict]) -> dict[str, int]:
    from collections import Counter
    c: Counter = Counter()
    for i in itens:
        for m in i.get("motivos_nao_elegivel", []):
            c[m] += 1
    return dict(c)


def main() -> int:
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    pacote = gerar_pacote()
    print(json.dumps({
        "total": pacote["total_lancamentos"],
        "contadores": pacote["contadores_situacao"],
        "elegiveis": pacote["total_elegivel"],
        "nao_elegiveis": pacote["total_nao_elegivel"],
    }, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
