"""Parser da PLANILHA-RESUMO (XLSX, aba 'resumo do saldo').

A planilha tem 78 blocos mensais (05/2020 a 10/2026). Cada bloco comeca com
"Saldo referente ao mes MM/AAAA" e traz uma linha por fundo com:
Descricao | Saldo Anterior | Creditos | Debitos | Saldo.

Alguns blocos usam FORMULAS do Excel (ex.: "=E488") em vez de valores. Quando
isso acontece, o valor nao pode ser lido como numero e o bloco e' marcado como
limitacao — nunca inventado.

Nenhuma escrita em banco. Somente leitura do XLSX.
"""
from __future__ import annotations

import re
from dataclasses import dataclass, field
from pathlib import Path

#: Um bloco comeca com "Saldo referente ao mes MM/AAAA" (aceita acento).
RE_BLOCO = re.compile(r"saldo\s+referente\s+ao\s+m[eê]s\s+(\d{2})/(\d{4})", re.IGNORECASE)
RE_VALOR_BR = re.compile(r"-?\d{1,3}(?:\.\d{3})*,\d{2}")
RE_FORMULA = re.compile(r"^=")


@dataclass
class LinhaResumoBloco:
    """Uma linha de fundo dentro de um bloco mensal."""
    descricao: str
    saldo_anterior: float | None
    creditos: float | None
    debitos: float | None
    saldo: float | None
    linha_origem: int
    texto_origem: str
    tem_formula: bool = False


@dataclass
class BlocoResumo:
    """Um bloco mensal da planilha-resumo."""
    competencia: str
    linha_inicio: int
    linhas: list[LinhaResumoBloco] = field(default_factory=list)
    tem_formula: bool = False


def _valor(texto) -> float | None:
    """Converte um valor da celula para float (BR ou numerico)."""
    if texto is None:
        return None
    if isinstance(texto, (int, float)):
        return round(float(texto), 2)
    s = str(texto).strip()
    if not s:
        return None
    if RE_FORMULA.match(s):
        return None  # formula: nao e' valor lido
    if "," in s:
        achado = RE_VALOR_BR.search(s)
        if achado:
            return round(float(achado.group(0).replace(".", "").replace(",", ".")), 2)
        return None
    try:
        return round(float(s), 2)
    except ValueError:
        return None


def _texto(celula) -> str:
    return "" if celula is None else str(celula).strip()


def parse_planilha_resumo(caminho: str | Path, competencia_alvo: str | None = None) -> list[BlocoResumo]:
    """Le a planilha-resumo e devolve os blocos mensais.

    Se `competencia_alvo` for informado (ex.: '2025-05'), devolve apenas
    aquele bloco. Nao presume que todos os blocos tenham a mesma estrutura:
    cada linha e' lida e validada individualmente.
    """
    import openpyxl

    caminho = Path(caminho)
    wb = openpyxl.load_workbook(caminho, read_only=True, data_only=False)
    if "resumo do saldo" not in wb.sheetnames:
        return []
    ws = wb["resumo do saldo"]

    blocos: list[BlocoResumo] = []
    bloco_atual: BlocoResumo | None = None

    for numero_linha, linha in enumerate(
        ws.iter_rows(min_row=1, max_row=ws.max_row, values_only=True), start=1
    ):
        primeiro = _texto(linha[0]) if linha else ""
        achado = RE_BLOCO.search(primeiro)
        if achado:
            mes, ano = achado.group(1), achado.group(2)
            competencia = f"{ano}-{mes}"
            if bloco_atual is not None:
                blocos.append(bloco_atual)
            bloco_atual = BlocoResumo(competencia=competencia, linha_inicio=numero_linha)
            continue

        if bloco_atual is None:
            continue
        if not primeiro:
            continue

        # cabecalho da coluna (DESCRICAO | SALDO ANT. | CREDITOS | ...): pular
        # tambem o subcabecalho da aplicacao (DESCRICAO | SALDO ANT. | Aporte | Juros)
        normalizado = primeiro.upper()
        if (
            normalizado in ("HISTORICO", "DESCRICAO", "DESCRIÇÃO", "SALDO ANT.")
            or ("SALDO" in normalizado and "CRED" in normalizado)
            or ("SALDO" in normalizado and "APORTE" in normalizado)
        ):
            continue

        # linha de fundo: descricao + 4 valores (B, C, D, E)
        celulas = list(linha[:5])
        valores = [_valor(c) for c in celulas[1:5]]
        tem_formula = any(
            isinstance(c, str) and RE_FORMULA.match(c.strip()) for c in celulas[1:5]
        )
        if tem_formula:
            bloco_atual.tem_formula = True
        bloco_atual.linhas.append(
            LinhaResumoBloco(
                descricao=primeiro,
                saldo_anterior=valores[0],
                creditos=valores[1],
                debitos=valores[2],
                saldo=valores[3],
                linha_origem=numero_linha,
                texto_origem=" | ".join(_texto(c) for c in celulas),
                tem_formula=tem_formula,
            )
        )

    if bloco_atual is not None:
        blocos.append(bloco_atual)

    if competencia_alvo:
        blocos = [b for b in blocos if b.competencia == competencia_alvo]
    return blocos
