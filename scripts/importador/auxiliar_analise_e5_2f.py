# -*- coding: utf-8 -*-
"""Auxiliar SOMENTE LEITURA da E5.2F.

Extrai do pacote derivado da E5.2E os grupos de ambiguidade e os codigos
divergentes, com evidencias, valores e historicos — sem dupla contagem.
"""
from __future__ import annotations

import json
from collections import Counter
from pathlib import Path

from .config import PASTA_DADOS_TRABALHO

PASTA = PASTA_DADOS_TRABALHO / "json" / "2025-05"
PACOTE = PASTA / "pacote_carga" / "pacote_carga_2025-05.json"


def carregar() -> dict:
    return json.loads(PACOTE.read_text(encoding="utf-8"))


def _resumo_item(i: dict) -> dict:
    rm = i["reconhecimento_multicamadas"]
    return {
        "id": i["id_local"],
        "linha": i["linha_origem"],
        "codigo": i["codigo_conta"],
        "descricao": i["descricao_conta"],
        "historico": (i["historico"] or "")[:100],
        "valor": i["valor"],
        "natureza": i["tipo_movimento"],
        "situacao": rm["situacao"],
        "fundo_sugerido": rm["fundo_sugerido"],
        "rubrica_sugerida": rm["rubrica_sugerida"],
        "conflitos": rm["conflitos"],
        "confianca_codigo": rm["confiabilidade_codigo"]["nivel"],
        "confianca_classificacao": rm["confiabilidade_classificacao"]["nivel"],
    }


def analisar() -> dict:
    dados = carregar()
    itens = dados["itens"]
    saida: dict = {"total": len(itens)}

    # 5 codigos divergentes
    divergentes = {"1050", "1561", "1562", "1564", "1592"}
    saida["codigos_divergentes"] = {}
    for cod in sorted(divergentes):
        grupo = [i for i in itens if i["codigo_conta"] == cod]
        if not grupo:
            continue
        saida["codigos_divergentes"][cod] = {
            "quantidade": len(grupo),
            "descricoes": sorted({i["descricao_conta"] for i in grupo}),
            "debitos": round(sum(float(i["valor"]) for i in grupo if i["tipo_movimento"] == "debito"), 2),
            "creditos": round(sum(float(i["valor"]) for i in grupo if i["tipo_movimento"] == "credito"), 2),
            "situacoes": dict(Counter(i["reconhecimento_multicamadas"]["situacao"] for i in grupo)),
            "fundos_sugeridos": dict(Counter(str(i["fundo_sugerido"]) for i in grupo)),
            "exemplos": [_resumo_item(i) for i in grupo[:4]],
        }

    # grupos de ambiguidade por descricao
    for titulo, termos in (
        ("consumo_agua", ["CONSUMO DE AGUA"]),
        ("consumo_gas", ["CONSUMO DE GAS"]),
        ("caixa_local", ["CAIXA LOCAL"]),
    ):
        grupo = [i for i in itens if any(t in (i["descricao_conta"] or "").upper() for t in termos)]
        # separar receitas/despesas sem dupla contagem
        creditos = [i for i in grupo if i["tipo_movimento"] == "credito"]
        debitos = [i for i in grupo if i["tipo_movimento"] == "debito"]
        saida[titulo] = {
            "quantidade": len(grupo),
            "creditos": {"qtd": len(creditos), "total": round(sum(float(i["valor"]) for i in creditos), 2)},
            "debitos": {"qtd": len(debitos), "total": round(sum(float(i["valor"]) for i in debitos), 2)},
            "codigos": dict(Counter(i["codigo_conta"] for i in grupo)),
            "rubricas_sugeridas": dict(Counter(str(i["rubrica_sugerida"]) for i in grupo)),
            "situacoes": dict(Counter(i["reconhecimento_multicamadas"]["situacao"] for i in grupo)),
            "exemplos_credito": [_resumo_item(i) for i in creditos[:3]],
            "exemplos_debito": [_resumo_item(i) for i in debitos[:3]],
        }

    # candidatos a transferencia
    transferencias = [
        ("DEC-TRF-01", "2025-05-15", "1002", "1702", "800.19"),
        ("DEC-TRF-02", "2025-05-13", "1041", "2501", "2915.67"),
        ("DEC-TRF-03", "2025-05-27", "1041", "2501", "2915.67"),
    ]
    saida["transferencias"] = []
    for ident, data, c1, c2, valor in transferencias:
        pernas = [
            i for i in itens
            if i["data"] == data and abs(float(i["valor"]) - float(valor)) < 0.01
            and i["codigo_conta"] in (c1, c2)
        ]
        saida["transferencias"].append({
            "id": ident, "data": data, "valor": valor, "contas": [c1, c2],
            "pernas": [_resumo_item(i) for i in pernas],
        })

    # codigos PROVAVEIS com valores elevados
    saida["valores_elevados"] = {}
    for cod in ("1642", "1643", "1667", "1041", "1702"):
        grupo = [i for i in itens if i["codigo_conta"] == cod]
        if grupo:
            saida["valores_elevados"][cod] = {
                "qtd": len(grupo),
                "total": round(sum(float(i["valor"]) for i in grupo), 2),
                "descricoes": sorted({i["descricao_conta"] for i in grupo}),
                "historicos": sorted({(i["historico"] or "")[:80] for i in grupo})[:5],
            }

    return saida


def main() -> None:
    print(json.dumps(analisar(), indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
