#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""E6.1 — DRY-RUN somente leitura dos 18 extratos .xls (2025-05 a 2026-10).

Nao grava nada no banco: le os .xls, os balancetes e a planilha-resumo e
compara: linhas por arquivo, codigos mapeados e nao mapeados, duplicatas por
tupla semantica/chave natural, somas de debito e credito e confronto com
balancete e planilha_resumo.xlsx.

Uso: python scripts/importador/dry_run_18_extratos.py
"""
from __future__ import annotations

import hashlib
import json
import sys
from collections import Counter, defaultdict
from pathlib import Path

sys.stdout.reconfigure(encoding="utf-8", errors="replace")
sys.path.insert(0, r"G:\Anperez_Condominios")

import psycopg2

from scripts.importador.comparar_e61_planilha_resumo import PLANILHA, Planilha
from scripts.importador.gerar_json import _tupla_semantica
from scripts.importador.organizacao import calcular_hash_sha256
from scripts.importador.parsers.balancete import parse_balancete
from scripts.importador.parsers.extrato import parse_extrato
from scripts.importador.texto import para_casamento

BASE = Path(r"G:\Anperez_Condominios")
DOCS = BASE / "dados_trabalho" / "documentos"
PKG = BASE / "dados_migracao_niagara"
COND = "11111111-1111-1111-1111-111111111111"
COMPETENCIAS = [f"{ano}-{mes:02d}" for ano in (2025, 2026) for mes in range(1, 13)
                if (ano == 2025 and mes >= 5) or (ano == 2026 and mes <= 10)]
TOL = 0.01


def perto(a, b) -> bool:
    return a is not None and b is not None and abs(float(a) - float(b)) <= TOL


def chave_natural(tupla: str, numero: int) -> str:
    return hashlib.sha256(f"{tupla}#{numero}".encode("utf-8")).hexdigest()


def planilha_cc(planilha: Planilha, comp: str) -> dict[str, float | None] | None:
    bloco = planilha._blocos.get(comp)
    if not bloco:
        return None
    inicio, fim = bloco
    for linha in range(inicio + 1, fim + 1):
        descricao = planilha.valores.cell(linha, 1).value
        if not isinstance(descricao, str):
            continue
        if "CONTA CONDOMINIO" in para_casamento(descricao):
            return {
                "saldo_anterior": planilha.celula(linha, 2),
                "creditos": planilha.celula(linha, 3),
                "debitos": planilha.celula(linha, 4),
                "saldo_final": planilha.celula(linha, 5),
            }
    return None


conn = psycopg2.connect(host="127.0.0.1", port=54322, user="postgres", password="postgres", dbname="postgres")
conn.set_session(readonly=True, autocommit=True)
cur = conn.cursor()
cur.execute("select codigo from public.contas_origem where condominio_id=%s", (COND,))
codigos_mapeados = {str(r[0]) for r in cur.fetchall()}
conn.close()

planilha = Planilha(PLANILHA)
relatorio = []

for comp in COMPETENCIAS:
    xls = DOCS / comp / f"extrato_{comp}.xls"
    bal_path = DOCS / comp / f"balancete_{comp}.pdf"
    item: dict = {"competencia": comp, "arquivo": str(xls), "erros": []}

    try:
        dados = parse_extrato(xls)
        item["hash_sha256"] = calcular_hash_sha256(xls)
        item["layout"] = dados.layout
        item["linhas"] = len(dados.linhas)
        item["auto_teste_fecha"] = dados.fecha
        if dados.divergencias:
            item["erros"].extend(dados.divergencias)

        # codigos mapeados / nao mapeados (contra contas_origem do banco LOCAL)
        por_codigo: dict[str, int] = defaultdict(int)
        for linha in dados.linhas:
            por_codigo[str(linha.codigo_conta)] += 1
        mapeados = {c: n for c, n in por_codigo.items() if c in codigos_mapeados}
        nao_mapeados = {c: n for c, n in por_codigo.items() if c not in codigos_mapeados}
        item["codigos_mapeados"] = mapeados
        item["codigos_nao_mapeados"] = nao_mapeados
        item["qtd_linhas_mapeadas"] = sum(mapeados.values())
        item["qtd_linhas_nao_mapeadas"] = sum(nao_mapeados.values())

        # duplicatas: a TUPLA identifica o fato; a chave natural distingue ocorrencias
        ocorrencias: Counter[str] = Counter()
        chaves: list[str] = []
        tuplas: list[str] = []
        for linha in dados.linhas:
            tupla = _tupla_semantica(linha)
            tuplas.append(tupla)
            ocorrencias[tupla] += 1
            chaves.append(chave_natural(tupla, ocorrencias[tupla]))
        duplas = {t: n for t, n in ocorrencias.items() if n > 1}
        item["grupos_tupla_repetida"] = len(duplas)
        item["linhas_em_tupla_repetida"] = sum(duplas.values())
        item["chaves_naturais_unicas"] = len(set(chaves))
        item["chaves_naturais_duplicadas"] = len(chaves) - len(set(chaves))

        # somas do corpo x RESUMO do proprio arquivo
        debitos = round(sum(l.valor for l in dados.linhas if l.tipo_movimento == "debito"), 2)
        creditos = round(sum(l.valor for l in dados.linhas if l.tipo_movimento == "credito"), 2)
        item["somas"] = {
            "debitos": debitos, "creditos": creditos,
            "resumo_debitos": dados.debito_total, "resumo_creditos": dados.credito_total,
            "resumo_saldo_inicial": dados.saldo_inicial, "resumo_saldo_final": dados.saldo_final,
            "fecha_debitos": perto(debitos, dados.debito_total),
            "fecha_creditos": perto(creditos, dados.credito_total),
        }

        # balancete: linha da Conta Condominio + totais
        bal = parse_balancete(bal_path)
        conta = next(
            (l for l in bal.resumo_financeiro
             if l.fundo_codigo == "CC" or "CONTA CONDOMINIO" in para_casamento(l.descricao)),
            None,
        )
        if conta is None:
            item["balancete"] = {"erro": "sem linha da Conta Condominio"}
        else:
            total_creditos = round(sum(l.creditos for l in bal.resumo_financeiro), 2)
            total_debitos = round(sum(l.debitos for l in bal.resumo_financeiro), 2)
            total_anterior = round(sum(l.saldo_anterior for l in bal.resumo_financeiro), 2)
            item["balancete"] = {
                "conta_saldo_anterior": conta.saldo_anterior,
                "conta_creditos": conta.creditos,
                "conta_debitos": conta.debitos,
                "conta_saldo_final": conta.saldo_final,
                "total_creditos": total_creditos,
                "total_debitos": total_debitos,
                "total_saldo_anterior": total_anterior,
                "soma_fundos": round(sum(l.saldo_final for l in bal.resumo_financeiro), 2),
                "saldo_final_balancete": bal.saldo_final_balancete,
                "extrato_bate_creditos": perto(creditos, total_creditos),
                "extrato_bate_debitos": perto(debitos, total_debitos),
                "extrato_bate_saldo_inicial": perto(dados.saldo_inicial, total_anterior),
                "extrato_bate_saldo_final": perto(dados.saldo_final, bal.saldo_final_balancete),
            }

        # planilha-resumo: linha CC e totais (soma dos fundos)
        pcc = planilha_cc(planilha, comp)
        ptot = planilha.totais(comp)
        item["planilha_resumo"] = {
            "cc": pcc,
            "totais": ptot,
            "extrato_bate_creditos": bool(ptot and perto(creditos, ptot["creditos"])),
            "extrato_bate_debitos": bool(ptot and perto(debitos, abs(ptot["debitos"]))),
            "extrato_bate_saldo_inicial": bool(ptot and perto(dados.saldo_inicial, ptot["saldo_anterior"])),
            "extrato_bate_saldo_final": bool(ptot and perto(dados.saldo_final, ptot["saldo_final"])),
        }
    except Exception as exc:
        item["erros"].append(f"{type(exc).__name__}: {str(exc)[:300]}")

    relatorio.append(item)

# ---- relatorios (pasta ignorada pelo Git) -----------------------------------
saida_json = PKG / "05_validacoes" / "dry_run_18_extratos.json"
saida_md = PKG / "08_relatorios" / "DRY_RUN_18_EXTRATOS.md"
saida_json.write_text(json.dumps(relatorio, indent=2, ensure_ascii=False, default=str) + "\n", encoding="utf-8")

linhas_md = [
    "# DRY-RUN — 18 extratos .xls (2025-05 a 2026-10)",
    "",
    "Somente leitura. Nenhum lancamento foi gravado, nenhuma classificacao criada,",
    "nenhuma transferencia confirmada. Codigos comparados com `contas_origem` do banco LOCAL.",
    "",
    "| Competencia | Linhas | Mapeadas | Nao mapeadas | Tuplas repetidas | Chaves duplicadas | Debitos | Creditos | Fecha resumo | Extrato x balancete (totais) | Extrato x planilha (totais) |",
    "|---|---:|---:|---:|---:|---:|---:|---:|---|---|---|",
]
for item in relatorio:
    s = item.get("somas", {})
    b = item.get("balancete", {})
    p = item.get("planilha_resumo", {})
    linhas_md.append(
        f"| {item['competencia']} | {item.get('linhas','-')} | {item.get('qtd_linhas_mapeadas','-')} | "
        f"{item.get('qtd_linhas_nao_mapeadas','-')} | {item.get('grupos_tupla_repetida','-')} | "
        f"{item.get('chaves_naturais_duplicadas','-')} | {s.get('debitos','-')} | {s.get('creditos','-')} | "
        f"{'OK' if s.get('fecha_debitos') and s.get('fecha_creditos') else 'DIVERGE'} | "
        f"{'OK' if all(b.get(k) for k in ('extrato_bate_creditos','extrato_bate_debitos','extrato_bate_saldo_inicial','extrato_bate_saldo_final')) else 'DIVERGE'} | "
        f"{'OK' if all(p.get(k) for k in ('extrato_bate_creditos','extrato_bate_debitos','extrato_bate_saldo_inicial','extrato_bate_saldo_final')) else 'DIVERGE'} |"
    )
linhas_md += ["", "## Detalhes por competencia", ""]
for item in relatorio:
    linhas_md.append(f"### {item['competencia']}")
    linhas_md.append(f"- arquivo: `{item['arquivo']}`")
    linhas_md.append(f"- hash: `{item.get('hash_sha256','-')}`; layout: {item.get('layout','-')}")
    linhas_md.append(f"- codigos nao mapeados: {json.dumps(item.get('codigos_nao_mapeados', {}), ensure_ascii=False)}")
    linhas_md.append(f"- erros: {item.get('erros', [])}")
    linhas_md.append("")
saida_md.write_text("\n".join(linhas_md) + "\n", encoding="utf-8")

print("JSON:", saida_json)
print("MD:", saida_md)
for item in relatorio:
    print(
        item["competencia"], "linhas", item.get("linhas"),
        "mapeadas", item.get("qtd_linhas_mapeadas"),
        "nao mapeadas", item.get("qtd_linhas_nao_mapeadas"),
        "tuplas repetidas", item.get("grupos_tupla_repetida"),
        "chaves dup", item.get("chaves_naturais_duplicadas"),
        "debug", item.get("erros"),
    )
