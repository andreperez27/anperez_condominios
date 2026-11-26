#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""E6.1 — compara agregados do banco LOCAL com a planilha-resumo (somente leitura).

A planilha tem formulas sem valor em cache nas competências 2025-05 em diante.
Este script avalia apenas os padroes de formula presentes na planilha
(`=CELULA`, `=(Bx+Cx)-Dx` e `=SUM(A:B)`), sem gravar nada e sem inventar valor.

Uso: python scripts/importador/comparar_e61_planilha_resumo.py
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

sys.stdout.reconfigure(encoding="utf-8", errors="replace")

import openpyxl
import psycopg2

BASE = Path(r"G:\Anperez_Condominios")
PLANILHA = BASE / "dados_migracao_niagara" / "01_originais_relevantes" / "app condominial" / "data" / "renamed" / "planilha_resumo.xlsx"
COND = "11111111-1111-1111-1111-111111111111"
COMPETENCIAS = [f"{ano}-{mes:02d}" for ano in (2025, 2026) for mes in range(1, 13)
                if (ano == 2025 and mes >= 5) or (ano == 2026 and mes <= 10)]

RE_BLOCO = re.compile(r"saldo\s+referente\s+ao\s+m[eê]s\s+(\d{2})/(\d{4})", re.I)
RE_CELULA = re.compile(r"^=\$?([A-Z]+)\$?(\d+)$")
RE_SOMA = re.compile(r"^=SUM\(\$?([A-Z]+)\$?(\d+):\$?([A-Z]+)\$?(\d+)\)$", re.I)
RE_CONTA = re.compile(r"^=\(([A-Z]+\d+)\+([A-Z]+\d+)\)-([A-Z]+\d+)$", re.I)


def indice_coluna(letras: str) -> int:
    n = 0
    for letra in letras:
        n = n * 26 + (ord(letra.upper()) - 64)
    return n


class Planilha:
    def __init__(self, caminho: Path):
        self.valores = openpyxl.load_workbook(caminho, read_only=False, data_only=True)["resumo do saldo"]
        self.formulas = openpyxl.load_workbook(caminho, read_only=False, data_only=False)["resumo do saldo"]
        self._cache: dict[tuple[int, int], float | None] = {}
        self._pilha: set[tuple[int, int]] = set()
        self._blocos = self._localizar_blocos()

    def celula(self, linha: int, coluna: int) -> float | None:
        chave = (linha, coluna)
        if chave in self._cache:
            return self._cache[chave]
        if chave in self._pilha:
            return None
        self._pilha.add(chave)
        try:
            bruto = self.valores.cell(linha, coluna).value
            if isinstance(bruto, (int, float)):
                resultado = round(float(bruto), 2)
            else:
                resultado = self._formula(linha, coluna)
        finally:
            self._pilha.discard(chave)
        self._cache[chave] = resultado
        return resultado

    def _formula(self, linha: int, coluna: int) -> float | None:
        bruto = self.formulas.cell(linha, coluna).value
        if not isinstance(bruto, str) or not bruto.startswith("="):
            return None
        texto = bruto.strip().replace(" ", "")
        m = RE_CELULA.match(texto)
        if m:
            return self.celula(int(m.group(2)), indice_coluna(m.group(1)))
        m = RE_CONTA.match(texto)
        if m:
            def ref(r: str) -> float:
                return self.celula(int(re.search(r"\d+", r).group()), indice_coluna(re.match(r"[A-Z]+", r).group())) or 0
            return round(ref(m.group(1)) + ref(m.group(2)) - ref(m.group(3)), 2)
        m = RE_SOMA.match(texto)
        if m:
            c1, l1, c2, l2 = indice_coluna(m.group(1)), int(m.group(2)), indice_coluna(m.group(3)), int(m.group(4))
            if l1 != l2 or c1 > c2:
                return None
            return round(sum(self.celula(l1, c) or 0 for c in range(c1, c2 + 1)), 2)
        return None

    def _localizar_blocos(self) -> dict[str, tuple[int, int]]:
        achados = {}
        inicio = None
        atual = None
        for linha in range(1, self.valores.max_row + 1):
            texto = self.valores.cell(linha, 1).value
            if isinstance(texto, str):
                m = RE_BLOCO.search(texto)
                if m:
                    if atual:
                        achados[atual] = (inicio, linha - 1)
                    atual = f"{m.group(2)}-{m.group(1)}"
                    inicio = linha
        if atual:
            achados[atual] = (inicio, self.valores.max_row)
        return achados

    def totais(self, competencia: str) -> dict[str, float | None] | None:
        bloco = self._blocos.get(competencia)
        if not bloco:
            return None
        inicio, fim = bloco
        fundos = []
        for linha in range(inicio + 1, fim + 1):
            descricao = self.valores.cell(linha, 1).value
            if not isinstance(descricao, str):
                continue
            if "SALDO FINAL" in descricao.upper() or "APLICA" in descricao.upper():
                continue
            valores = [self.celula(linha, c) for c in (2, 3, 4, 5)]
            if any(v is not None for v in valores):
                fundos.append(valores)
            if "SALDO FINAL" in descricao.upper():
                break
        if not fundos:
            return None
        return {
            "chave": "chave",
            "saldo_anterior": round(sum(f[0] or 0 for f in fundos), 2),
            "creditos": round(sum(f[1] or 0 for f in fundos), 2),
            "debitos": round(sum(f[2] or 0 for f in fundos), 2),
            "saldo_final": round(sum(f[3] or 0 for f in fundos), 2),
        }


def main() -> int:
    planilha = Planilha(PLANILHA)
    conn = psycopg2.connect(host="127.0.0.1", port=54322, user="postgres", password="postgres", dbname="postgres")
    conn.set_session(readonly=True, autocommit=True)
    cur = conn.cursor()

    print("COMPETENCIA | PLANILHA (ant/cred/deb/saldo) | BANCO (ant/cred/deb/saldo) | SITUACAO")
    divergencias = 0
    for comp in COMPETENCIAS:
        p = planilha.totais(comp)
        # Leitura direta da tabela de apoio: a view aplica filtro de tenant
        # por usuario, e a conexao de comparacao e' a de postgres (sem claims).
        cur.execute(
            "select sum(coalesce(saldo_anterior,0)), sum(coalesce(creditos,0)), "
            "       sum(coalesce(debitos,0)), sum(coalesce(saldo,0)) "
            "from public.serie_historica_resumo "
            "where condominio_id=%s and ano=%s and mes=%s "
            "and bloco='conta' and fundo_id is not null "
            "and fonte_id in (select id from public.fontes_importacao "
            "                 where condominio_id=%s and fonte='balancete' and status<>'erro')",
            (COND, int(comp[:4]), int(comp[5:]), COND),
        )
        linha = cur.fetchone()
        if p is None or linha is None:
            print(comp, "SEM DADOS", "planilha=" + str(p), "banco=" + str(linha))
            divergencias += 1
            continue
        # A planilha registra debitos com sinal negativo em parte dos blocos;
        # o banco guarda o valor absoluto (o sinal esta em tipo_movimento).
        b = [round(abs(float(v)), 2) if i == 2 else round(float(v), 2)
             for i, v in enumerate(linha)]
        pv = [p["saldo_anterior"], p["creditos"], abs(p["debitos"]), p["saldo_final"]]
        ok = all(abs(x - y) <= 0.01 for x, y in zip(pv, b))
        if not ok:
            divergencias += 1
        print(f"{comp} | {pv} | {b} | {'OK' if ok else 'DIVERGE'}")
    conn.close()
    print("DIVERGENCIAS:", divergencias)
    return divergencias


if __name__ == "__main__":
    raise SystemExit(main())
