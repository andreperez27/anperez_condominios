"""Parser do EXTRATO DA CONTA CORRENTE (a planilha .xls da administradora).

Tres layouts — a diferenca e' so ONDE fica cada campo:

  * ``extrato_v1`` — 5 colunas, coluna 0 com o codigo PURO (2023-07 a
    2024-06): **fora do escopo**. O detector continua existindo e o
    arquivo vira PENDENCIA — nunca e' processado as cegas (o app antigo o
    lia errado: a data virava historico e o credito virava debito);
  * ``extrato_v2`` — 5 colunas, coluna 0 com "codigo - DESCRICAO";
  * ``extrato_v3`` — 6 colunas: Conta | Descricao Conta | Data | Historico |
    Debito | Credito.

A REGRA DE OURO: o parser NAO decide o que a linha significa. Ele extrai o
que esta escrito, com o numero da linha, e para. Classificar (a rubrica, o
fundo) e' etapa seguinte — o `rubrica_aliases` do banco.

O AUTO-TESTE (obrigatorio, por arquivo): as somas do corpo sao comparadas
com o bloco RESUMO do proprio extrato (saldo inicial, debito total, credito
total, saldo final). Se nao bater (tolerancia de R$ 0,01), o arquivo e'
**BLOQUEADO** — e' o teste que teria pegado o bug do layout v1.
"""

from __future__ import annotations

import re
from datetime import date
from pathlib import Path

from ..modelos import DadosExtrato, LinhaExtrato, Periodo
from ..texto import para_casamento

#: Os layouts conhecidos: onde fica cada campo.
LAYOUTS_EXTRATO = {
    "extrato_v1": {"colunas": 5, "data": 1, "historico": 2, "debito": 3, "credito": 4},
    "extrato_v2": {"colunas": 5, "data": 1, "historico": 2, "debito": 3, "credito": 4},
    "extrato_v3": {"colunas": 6, "data": 2, "historico": 3, "debito": 4, "credito": 5},
}

#: O cabecalho que cada layout deve ter (a deteccao e' pelo CONTEUDO).
#: O texto ja vem normalizado (`para_casamento`): sem acento e MAIUSCULO.
CABECALHO_V3 = ("CONTA", "DESCRICAO CONTA", "DATA", "HISTORICO", "DEBITO", "CREDITO")
CABECALHO_V1_V2 = ("CONTA", "DATA", "HISTORICO", "DEBITO", "CREDITO")

#: "1001 - CONDOMINOS EM ATRASO" (o layout v2 cola o codigo na descricao).
RE_CONTA_COM_DESCRICAO = re.compile(r"^\s*(\d{3,5})\s*-\s*(.+)$")

#: A data no historico: "VC.10/10/26" (o vencimento).
RE_VENCIMENTO = re.compile(r"\bV\.(\d{2}/\d{2}/\d{2,4})\b", re.IGNORECASE)

#: A unidade no historico: "RC.UN.000012" (ou "UNID. 000162", "DECOB 000061").
RE_UNIDADE = re.compile(
    r"\b(?:RC\.UN|UN|UNID\.|ANTECIP\.UN|DECOB)\s*\.?\s*(\d{3,6})\b", re.IGNORECASE
)

#: O documento no historico: "RB.53708659" / "CB.00000015".
RE_DOCUMENTO = re.compile(r"\b(?:RB|CB)\.(\d{5,12})\b", re.IGNORECASE)

#: O rotulo do RESUMO.
RE_RESUMO = re.compile(r"^RESUMO\b", re.IGNORECASE)


class ExtratoNaoLidoError(Exception):
    """A planilha nao e' um extrato conhecido (vira pendencia)."""


def valor_br(texto: str) -> float | None:
    """Um valor em formato brasileiro (1.234,56) -> float."""
    if texto is None:
        return None
    limpo = str(texto).strip().replace(".", "").replace(",", ".")
    try:
        return float(limpo)
    except ValueError:
        return None


def valor_da_celula(celula) -> float:
    """O valor de uma celula: numero (0.0) ou texto em formato BR.

    O corpo do extrato vem NUMERICO (0.0 / 1756.34) e o bloco RESUMO vem
    em TEXTO BR ('195.855,03'). A conversao e' pelo TIPO do valor da
    celula, nunca pela coluna.
    """
    if isinstance(celula, (int, float)):
        return round(float(celula), 2)
    texto = str(celula).strip()
    if not texto:
        return 0.0
    if "," in texto:
        return round(valor_br(texto) or 0.0, 2)
    try:
        return round(float(texto), 2)
    except ValueError:
        return round(valor_br(texto) or 0.0, 2)


def data_br(texto: str) -> date | None:
    """'dd/mm/aaaa' (ou 'dd/mm/aa') -> date."""
    partes = str(texto).strip().split("/")
    if len(partes) != 3:
        return None
    dia, mes, ano = partes
    if len(ano) == 2:
        ano = "20" + ano
    try:
        return date(int(ano), int(mes), int(dia))
    except ValueError:
        return None


def _texto(celula) -> str:
    """A celula como texto (sem os espacos das pontas)."""
    if celula is None:
        return ""
    return str(celula).strip()


def _detectar_layout(cabecalho: list[str], total_colunas: int) -> str | None:
    """O layout, pelo cabecalho e pelo numero de colunas."""
    rotulos = [para_casamento(celula).strip() for celula in cabecalho]
    if len(rotulos) >= 6 and rotulos[:6] == list(CABECALHO_V3):
        return "extrato_v3"
    if len(rotulos) >= 5 and rotulos[:5] == list(CABECALHO_V1_V2):
        # o v2 tem "codigo - DESCRICAO" na coluna 0 (o v1, o codigo puro)
        return "extrato_v2"
    if total_colunas == 5 and len(rotulos) >= 5 and rotulos[0] == "CONTA":
        return "extrato_v1"
    return None


def _periodo_da_planilha(linhas: list[list[str]]) -> Periodo | None:
    """O periodo do cabecalho ('Periodo | DE: dd/mm/aaaa | ATE: dd/mm/aaaa')."""
    for linha in linhas[:6]:
        if "PERIODO" not in para_casamento(" ".join(_texto(c) for c in linha)):
            continue
        datas = [data_br(_texto(celula)) for celula in linha]
        datas = [d for d in datas if d is not None]
        if len(datas) >= 2:
            return Periodo(inicio=datas[0], fim=datas[-1])
    return None


def _resumo(linhas: list[list[str]], indice: int) -> dict[str, float | None]:
    """O bloco RESUMO (as 4 linhas de total, em texto BR)."""
    resultado: dict[str, float | None] = {
        "saldo_inicial": None,
        "debito_total": None,
        "credito_total": None,
        "saldo_final": None,
    }
    for linha in linhas[indice + 1:indice + 6]:
        rotulo = para_casamento(_texto(linha[0]) if linha else "")
        valor = None
        for celula in reversed(linha):
            candidato = valor_da_celula(celula)
            if candidato:
                valor = candidato
                break
        if rotulo.startswith("SALDO INICIAL"):
            resultado["saldo_inicial"] = valor
        elif rotulo.startswith("DEBITO TOTAL"):
            resultado["debito_total"] = valor
        elif rotulo.startswith("CREDITO TOTAL"):
            resultado["credito_total"] = valor
        elif rotulo.startswith("SALDO FINAL"):
            resultado["saldo_final"] = valor
    return resultado


def _normalizar_historico(historico: str) -> dict[str, object]:
    """A unidade, o documento e o vencimento (a janela dos anos e' explicita)."""
    vencimento = None
    achado = RE_VENCIMENTO.search(historico)
    if achado:
        vencimento = data_br(achado.group(1))

    unidade = None
    achado = RE_UNIDADE.search(historico)
    if achado:
        numero = achado.group(1).lstrip("0")
        unidade = numero or "0"

    documento = None
    achado = RE_DOCUMENTO.search(historico)
    if achado:
        documento = achado.group(1)

    return {
        "unidade_numero": unidade,
        "documento": documento,
        "vencimento": vencimento,
    }


def parse_extrato(caminho: str | Path) -> DadosExtrato:
    """Le o extrato da conta corrente e devolve as linhas (e o RESUMO).

    Levanta `ExtratoNaoLidoError` quando a planilha nao tem um cabecalho
    conhecido (layout desconhecido -> pendencia, nunca processamento as
    cegas).
    """
    caminho = Path(caminho)
    try:
        import xlrd
    except ImportError:  # pragma: no cover - xlrd e' dependencia
        raise ExtratoNaoLidoError("a leitura de planilhas (.xls) nao esta disponivel")

    try:
        livro = xlrd.open_workbook(str(caminho))
    except Exception as erro:
        raise ExtratoNaoLidoError(f"nao foi possivel ler a planilha: {erro}")

    planilha = livro.sheet_by_index(0)
    # as celulas BRUTAS (o corpo e' numerico e o RESUMO e' texto: a
    # conversao e' pelo tipo do valor, nunca pela coluna)
    linhas = [
        [planilha.cell_value(linha, coluna) for coluna in range(planilha.ncols)]
        for linha in range(planilha.nrows)
    ]

    # --- o cabecalho (a linha 3 do arquivo: a 1a de dados) ---
    indice_cabecalho = None
    for indice, linha in enumerate(linhas[:8]):
        rotulos = [para_casamento(_texto(celula)).strip() for celula in linha]
        if rotulos[:3] == ["CONTA", "DESCRICAO CONTA", "DATA"] or (
            len(rotulos) >= 3 and rotulos[0] == "CONTA" and rotulos[1] == "DATA"
        ):
            indice_cabecalho = indice
            break
    if indice_cabecalho is None:
        raise ExtratoNaoLidoError(
            "a planilha nao tem o cabecalho de extrato (Conta | Data | Historico | "
            "Debito | Credito)"
        )

    layout = _detectar_layout(
        [_texto(celula) for celula in linhas[indice_cabecalho]], planilha.ncols
    )
    if layout is None:
        raise ExtratoNaoLidoError(
            "layout de extrato desconhecido (o cabecalho nao bate com nenhum dos "
            "layouts conhecidos) — o arquivo vira pendencia"
        )
    if layout == "extrato_v1":
        raise ExtratoNaoLidoError(
            "layout extrato_v1 (5 colunas com o codigo puro) esta fora do escopo: "
            "o app antigo o lia errado. O arquivo vira pendencia — nao e' "
            "processado as cegas."
        )

    mapa = LAYOUTS_EXTRATO[layout]
    dados = DadosExtrato(layout=layout)

    # --- o periodo (o cabecalho) ---
    periodo = _periodo_da_planilha(linhas)
    if periodo is not None:
        dados.periodo = periodo
        dados.competencia = periodo.competencia

    # --- o RESUMO (o fim do arquivo) ---
    indice_resumo = None
    for indice, linha in enumerate(linhas):
        if linha and RE_RESUMO.match(_texto(linha[0])):
            indice_resumo = indice
            break
    if indice_resumo is None:
        raise ExtratoNaoLidoError("a planilha nao tem o bloco RESUMO (o auto-teste do arquivo)")
    resumo = _resumo(linhas, indice_resumo)
    dados.saldo_inicial = resumo["saldo_inicial"]
    dados.debito_total = resumo["debito_total"]
    dados.credito_total = resumo["credito_total"]
    dados.saldo_final = resumo["saldo_final"]

    # --- as linhas do corpo ---
    for indice in range(indice_cabecalho + 1, indice_resumo):
        linha = linhas[indice]
        if not any(_texto(celula) for celula in linha):
            continue

        codigo = _texto(linha[0]) if linha else ""
        descricao = _texto(linha[1]) if len(linha) > 1 else ""
        if layout == "extrato_v2":
            achado = RE_CONTA_COM_DESCRICAO.match(codigo)
            if achado:
                codigo, descricao = achado.group(1), achado.group(2).strip()

        data = data_br(_texto(linha[mapa["data"]]))
        debito = valor_da_celula(linha[mapa["debito"]]) if len(linha) > mapa["debito"] else 0.0
        credito = valor_da_celula(linha[mapa["credito"]]) if len(linha) > mapa["credito"] else 0.0
        if data is None and not debito and not credito:
            continue

        historico = (
            _texto(linha[mapa["historico"]]) if len(linha) > mapa["historico"] else ""
        )
        normalizado = _normalizar_historico(historico)

        if debito and not credito:
            tipo, valor = "debito", abs(debito)
        else:
            tipo, valor = "credito", abs(credito)

        dados.linhas.append(
            LinhaExtrato(
                linha_origem=indice + 1,
                texto_origem=" | ".join(_texto(celula) for celula in linha),
                codigo_conta=codigo,
                descricao_conta=descricao,
                data=data,
                historico=historico,
                documento=normalizado["documento"],
                unidade_numero=normalizado["unidade_numero"],
                vencimento=normalizado["vencimento"],
                valor=valor,
                tipo_movimento=tipo,
            )
        )

    # --- o AUTO-TESTE (o corpo contra o RESUMO do proprio arquivo) ---
    soma_creditos = round(sum(l.valor for l in dados.linhas if l.tipo_movimento == "credito"), 2)
    soma_debitos = round(sum(l.valor for l in dados.linhas if l.tipo_movimento == "debito"), 2)

    if dados.credito_total is not None and abs(soma_creditos - dados.credito_total) > 0.01:
        dados.divergencias.append(
            f"a soma dos creditos do corpo ({soma_creditos:.2f}) nao bate com o "
            f"'CREDITO TOTAL' do RESUMO ({dados.credito_total:.2f})"
        )
    if dados.debito_total is not None and abs(soma_debitos - dados.debito_total) > 0.01:
        dados.divergencias.append(
            f"a soma dos debitos do corpo ({soma_debitos:.2f}) nao bate com o "
            f"'DEBITO TOTAL' do RESUMO ({dados.debito_total:.2f})"
        )
    if (
        dados.saldo_inicial is not None
        and dados.saldo_final is not None
        and abs(dados.saldo_inicial + soma_creditos - soma_debitos - dados.saldo_final) > 0.01
    ):
        dados.divergencias.append(
            f"o saldo inicial ({dados.saldo_inicial:.2f}) + creditos ({soma_creditos:.2f}) "
            f"- debitos ({soma_debitos:.2f}) = "
            f"{dados.saldo_inicial + soma_creditos - soma_debitos:.2f} nao bate com o "
            f"'SALDO FINAL' do RESUMO ({dados.saldo_final:.2f})"
        )

    return dados
