"""Deteccao da competencia pelo PERIODO escrito no documento.

Regras (do dominio):
  • a competencia vem do periodo escrito no proprio documento — nunca do
    nome do arquivo;
  • o balancete da administradora escreve "Periodo 01/10/2026 ate
    31/10/2026" (SEM o "de:"), e a conta de despesas locais escreve
    "Periodo de: 01/10/2026 ate 31/10/2026". As duas formas sao aceitas;
  • so vale um MES CHEIO (do dia 1 ao ultimo dia do mes). Um periodo
    cortado, ou com as datas trocadas, e' recusado com o motivo.
"""

from __future__ import annotations

import re
from datetime import date, datetime

from .modelos import Periodo, ultimo_dia_do_mes
from .texto import para_casamento

#: "COMPETENCIA: 10/2026" (o extrato traz esse rotulo). O texto e'
#: normalizado antes do casamento (sem acento).
RE_COMPETENCIA = re.compile(r"COMPETENCIA\s*:?\s*(\d{2})/(\d{4})")

#: "Periodo [de:] DD/MM/AAAA ate DD/MM/AAAA" (com ou sem o "de:").
#: O BTG escreve "Periodo de 01/10/26 a 31/10/26": o ano com DOIS digitos
#: e o "a" no lugar do "ate" — as duas formas sao aceitas.
RE_PERIODO = re.compile(
    r"PERIODO\s*(?:DE\s*:?\s*)?(\d{2}/\d{2}/\d{2,4})\s*(?:ATE|A)\s*(\d{2}/\d{2}/\d{2,4})",
)

#: Qualquer data em dd/mm/aaaa (usada no extrato, que traz o periodo em
#: colunas soltas).
RE_DATA = re.compile(r"(\d{2})/(\d{2})/(\d{4})")


def _para_data(dia: str, mes: str, ano: str) -> date | None:
    """Uma data de dd/mm/aaaa (ou dd/mm/aa — o ano vira 20xx)."""
    if len(ano) == 2:
        ano = "20" + ano
    try:
        return date(int(ano), int(mes), int(dia))
    except ValueError:
        return None


def periodo_de_texto(texto: str) -> Periodo | None:
    """O periodo declarado no texto (a primeira occurring).

    Aceita "Periodo de: ..." e "Periodo ..." (o balancete nao escreve o
    "de:"). A busca e' feita no TEXTO INTEIRO: o extrator de PDF pode
    quebrar a linha do periodo em duas.
    """
    achado = RE_PERIODO.search(para_casamento(texto))
    if not achado:
        return None
    dia_i, mes_i, ano_i = achado.group(1).split("/")
    dia_f, mes_f, ano_f = achado.group(2).split("/")
    inicio = _para_data(dia_i, mes_i, ano_i)
    fim = _para_data(dia_f, mes_f, ano_f)
    if inicio is None or fim is None:
        return None
    return Periodo(inicio=inicio, fim=fim)


def competencia_de_texto(texto: str) -> str | None:
    """A competencia (AAAA-MM) escrita no texto.

    Primeiro o rotulo "COMPETENCIA: MM/AAAA"; depois o periodo.
    """
    achado = RE_COMPETENCIA.search(para_casamento(texto))
    if achado:
        return f"{achado.group(2)}-{achado.group(1)}"

    periodo = periodo_de_texto(texto)
    if periodo:
        return periodo.competencia
    return None


def periodo_de_linhas_excel(linhas: list[list[str]]) -> tuple[Periodo | None, str | None]:
    """O periodo (ou a competencia) de uma planilha do extrato.

    O extrato traz o periodo em colunas soltas no cabecalho. A busca e' por
    qualquer linha com DUAS datas (a primeira e a ultima) ou pelo rotulo
    "COMPETENCIA: MM/AAAA".
    """
    competencia = None
    for linha in linhas:
        for celula in linha:
            achado = RE_COMPETENCIA.search(para_casamento(str(celula)))
            if achado:
                competencia = f"{achado.group(2)}-{achado.group(1)}"
                break
        if competencia:
            break

    datas: list[date] = []
    for linha in linhas:
        texto = " ".join(str(c) for c in linha)
        if "PER" not in texto.upper():
            continue
        achados = RE_DATA.findall(texto)
        if len(achados) >= 2:
            inicio = _para_data(*achados[0])
            fim = _para_data(*achados[-1])
            if inicio and fim:
                return Periodo(inicio=inicio, fim=fim), competencia
        if len(achados) == 1:
            fim = _para_data(*achados[0])
            if fim:
                return None, competencia

    return None, competencia


def competencia_de_linhas_excel(linhas: list[list[str]]) -> str | None:
    """A competencia de uma planilha do extrato."""
    periodo, competencia = periodo_de_linhas_excel(linhas)
    if competencia:
        return competencia
    if periodo:
        return periodo.competencia
    return None


def validar_mes_cheio(periodo: Periodo | None) -> tuple[bool, str]:
    """O periodo cobre um mes cheio? (com o motivo quando nao cobre)."""
    if periodo is None:
        return False, "o documento nao informa um periodo legivel"
    if periodo.inicio > periodo.fim:
        return False, (
            f"o periodo esta invertido ({periodo.inicio.strftime('%d/%m/%Y')} ate "
            f"{periodo.fim.strftime('%d/%m/%Y')})"
        )
    if not periodo.eh_mes_cheio:
        return False, (
            f"o periodo nao cobre um mes cheio "
            f"({periodo.inicio.strftime('%d/%m/%Y')} ate {periodo.fim.strftime('%d/%m/%Y')})"
        )
    return True, ""


def competencia_de_data(datas: list[date]) -> str | None:
    """A competencia a partir de uma lista de datas (a ultima define o mes)."""
    if not datas:
        return None
    ultima = max(datas)
    return f"{ultima.year:04d}-{ultima.month:02d}"


def competencia_hoje() -> str:
    """A competencia do mes corrente (AAAA-MM)."""
    hoje = datetime.now()
    return f"{hoje.year:04d}-{hoje.month:02d}"
