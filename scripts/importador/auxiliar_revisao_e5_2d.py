# -*- coding: utf-8 -*-
"""Auxiliar SOMENTE LEITURA para a E5.2D: extrai os 33 codigos PROVAVEL
com todas as evidencias disponiveis do pacote 2025-05."""
from __future__ import annotations

import json
from collections import defaultdict
from pathlib import Path

from .config import PASTA_DADOS_TRABALHO

PASTA = PASTA_DADOS_TRABALHO / "json" / "2025-05"


def carregar(nome: str) -> dict:
    return json.loads((PASTA / nome).read_text(encoding="utf-8"))


def main() -> None:
    audit = carregar("auditoria_e5_2c.json")
    extrato = carregar("extrato.json")
    registros = extrato["registros"]

    provaveis = [r for r in registros if r.get("status_reconhecimento") == "PROVAVEL"]

    # agrupar por codigo
    por_codigo: dict[str, list[dict]] = defaultdict(list)
    for r in provaveis:
        por_codigo[r.get("codigo_conta", "")].append(r)

    # situação no seed (via carregar_referencias)
    from .carregar_referencias import carregar_referencias
    refs = carregar_referencias()

    print("TOTAL codigos PROVAVEL:", len(por_codigo))
    print("TOTAL registros PROVAVEL:", len(provaveis))
    print()

    for cod in sorted(por_codigo):
        grupo = por_codigo[cod]
        descricoes = sorted({r.get("descricao_conta", "") for r in grupo})
        fundos = sorted({r.get("fundo_codigo") or "(sem fundo)" for r in grupo})
        rubricas = sorted({r.get("rubrica_codigo") or "(sem rubrica)" for r in grupo})
        valores = [float(r.get("valor") or 0) for r in grupo]
        tipos = {}
        for r in grupo:
            t = r.get("tipo_movimento")
            tipos[t] = tipos.get(t, 0) + 1
        regras = set()
        for r in grupo:
            for a in r.get("alertas") or []:
                if "sugerida" in a:
                    regras.add("codigo_exato_sugerida")
                elif "prefixo" in a.lower() or "heur" in a.lower():
                    regras.add("prefixo_heuristica")
                elif "alias" in a.lower():
                    regras.add("alias")
        conta = refs.contas_origem.get(cod)
        print(f"CODIGO {cod}:")
        print(f"  descricoes: {descricoes}")
        print(f"  fundos: {fundos} | rubricas: {rubricas}")
        print(f"  ocorrencias: {len(grupo)} | tipos: {tipos}")
        print(f"  valor total: {round(sum(valores), 2)} | min: {min(valores)} | max: {max(valores)}")
        print(f"  regras: {sorted(regras)}")
        print(f"  seed: status={conta.status if conta else 'NAO CADASTRADO'} | "
              f"desc={conta.descricao_origem if conta else '-'} | "
              f"rubrica={conta.rubrica_codigo if conta else '-'}")
        print(f"  confianca: {grupo[0].get('confianca')}")
        print()


if __name__ == "__main__":
    main()
