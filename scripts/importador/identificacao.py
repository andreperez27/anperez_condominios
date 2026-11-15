"""Identificacao do TIPO do arquivo pelo CONTEUDO (nunca pelo nome).

O que cada tipo e' reconhecido por:

  * ``extrato``           — planilha (.xls/.xlsx) com o cabecalho de conta
    corrente ("Conta" | "Data" | "Historico" | "Debito" | "Credito");
  * ``balancete``         — PDF com o titulo "Balancete Mensal";
  * ``despesas_locais``   — PDF com o titulo "Conta Despesas Locais";
  * ``extrato_aplicacao`` — PDF de extrato da conta de investimento
    ("Extrato" + "Aplicacao"/"Investimento").

Nao ha NENHUM nome de condominio no codigo: o tipo vem do formato do
documento, nao do nome do arquivo nem do nome do condominio.
"""

from __future__ import annotations

import re
from pathlib import Path

from .competencia import competencia_de_linhas_excel, periodo_de_linhas_excel
from .texto import para_casamento
from .config import (
    TIPO_BALANCETE,
    TIPO_DESPESAS_LOCAIS,
    TIPO_EXTRATO,
    TIPO_EXTRATO_APLICACAO,
)

#: Os padroes sao casados sobre o texto NORMALIZADO (sem acento).
RE_TITULO_BALANCETE = re.compile(r"BALANCETE\s+MENSAL")
RE_TITULO_DESPESAS = re.compile(r"CONTA\s+DESPESAS\s+LOCAIS")
RE_EXTRATO_APLICACAO = re.compile(
    r"EXTRATO[^\n]{0,80}?(?:APLICACAO|INVESTIMENTO|CONTA\s+DE\s+INVESTIMENTO)",
)
RE_EXTRATO_APLICACAO_2 = re.compile(
    r"(?:APLICACAO|INVESTIMENTO)[^\n]{0,80}?EXTRATO",
)

#: Cabecalho do extrato (as colunas, em qualquer ordem).
COLUNAS_EXTRATO = ("conta", "data", "hist", "debito", "credito")


def texto_do_pdf(caminho: Path, paginas: int = 2) -> str:
    """O texto das primeiras paginas do PDF (vazio se nao der para ler)."""
    try:
        import pdfplumber
    except ImportError:  # pragma: no cover - pdfplumber e' dependencia
        return ""
    try:
        with pdfplumber.open(caminho) as pdf:
            return "\n".join(
                (pdf.pages[i].extract_text() or "")
                for i in range(min(paginas, len(pdf.pages)))
            )
    except Exception:
        return ""


def celulas_da_planilha(caminho: Path, linhas: int = 12) -> list[list[str]]:
    """As primeiras linhas da planilha (como texto)."""
    try:
        import xlrd
    except ImportError:  # pragma: no cover - xlrd e' dependencia
        return []
    try:
        livro = xlrd.open_workbook(str(caminho))
        planilha = livro.sheet_by_index(0)
        return [
            [str(planilha.cell_value(linha, coluna)).strip() for coluna in range(planilha.ncols)]
            for linha in range(min(linhas, planilha.nrows))
        ]
    except Exception:
        return []


def _parece_extrato(celulas: list[list[str]]) -> bool:
    """A planilha tem o cabecalho de conta corrente?"""
    from .texto import para_casamento

    for linha in celulas[:6]:
        normalizado = para_casamento(" ".join(linha)).lower()
        if "conta corrente" in normalizado:
            return True
        if "periodo" in normalizado and "historico" in normalizado:
            return True
        colunas = [c.lower().split()[0] if c else "" for c in linha if c]
        if all(any(c.startswith(p[:4]) for c in colunas) for p in COLUNAS_EXTRATO if p != "hist"):
            return True
    return False


def identificar(caminho: Path) -> tuple[str | None, str]:
    """O tipo do arquivo e uma breve justificativa.

    Devolve ``(tipo, mensagem)``; ``(None, ...)`` quando o arquivo nao e'
    reconhecido.
    """
    caminho = Path(caminho)
    extensao = caminho.suffix.lower()

    if extensao == ".pdf":
        texto = texto_do_pdf(caminho)
        if not texto.strip():
            return None, "nao foi possivel ler o texto do PDF"
        texto_casamento = para_casamento(texto)
        if RE_TITULO_BALANCETE.search(texto_casamento):
            return TIPO_BALANCETE, "titulo 'Balancete Mensal' no PDF"
        if RE_TITULO_DESPESAS.search(texto_casamento):
            return TIPO_DESPESAS_LOCAIS, "titulo 'Conta Despesas Locais' no PDF"
        if (
            RE_EXTRATO_APLICACAO.search(texto_casamento)
            or RE_EXTRATO_APLICACAO_2.search(texto_casamento)
        ):
            return TIPO_EXTRATO_APLICACAO, "PDF de extrato da conta de investimento"
        return None, "PDF sem nenhum cabecalho reconhecido"

    if extensao in (".xls", ".xlsx"):
        celulas = celulas_da_planilha(caminho)
        if not celulas:
            return None, "nao foi possivel ler a planilha"
        if _parece_extrato(celulas):
            return TIPO_EXTRATO, "cabecalho de conta corrente na planilha"
        return None, "planilha sem o cabecalho de conta corrente"

    return None, f"extensao nao suportada: {extensao or '(sem extensao)'}"


def detectar_competencia(caminho: Path) -> tuple[str | None, str]:
    """A competencia do arquivo, lida do CONTEUDO.

    Devolve ``(competencia, mensagem)``; a competencia e' ``None`` quando
    nao da para ler.
    """
    caminho = Path(caminho)
    extensao = caminho.suffix.lower()

    if extensao == ".pdf":
        texto = texto_do_pdf(caminho)
        if not texto.strip():
            return None, "nao foi possivel ler o texto do PDF"
        from .competencia import (
            competencia_de_texto,
            periodo_de_texto,
            validar_mes_cheio,
        )

        competencia = competencia_de_texto(texto)
        if not competencia:
            return None, "o PDF nao informa um periodo legivel"
        periodo = periodo_de_texto(texto)
        ok, motivo = validar_mes_cheio(periodo)
        if not ok:
            return competencia, f"periodo recusado: {motivo}"
        return competencia, ""

    if extensao in (".xls", ".xlsx"):
        celulas = celulas_da_planilha(caminho, linhas=12)
        if not celulas:
            return None, "nao foi possivel ler a planilha"
        from .competencia import validar_mes_cheio

        competencia = competencia_de_linhas_excel(celulas)
        if not competencia:
            return None, "a planilha nao informa uma competencia legivel"
        periodo, _ = periodo_de_linhas_excel(celulas)
        ok, motivo = validar_mes_cheio(periodo)
        if periodo is not None and not ok:
            return competencia, f"periodo recusado: {motivo}"
        return competencia, ""

    return None, f"extensao nao suportada: {extensao or '(sem extensao)'}"
