"""Parser do BALANCETE (PDF de 3 paginas da administradora).

O que e' extraido:

  * a composicao de arrecadacao;
  * as receitas ordinarias e as despesas ordinarias (por categoria);
  * os recebimentos e as despesas de contas extraordinarias (por categoria);
  * o RESUMO FINANCEIRO: saldo anterior, creditos, debitos e saldo final de
    cada fundo — e a linha 'SALDO FINAL' do balancete, que e' o TOTAL do
    documento (e NUNCA e' somada junto dos fundos: serve de comparacao);
  * a linha do saldo do caixa local.

O texto e' normalizado (sem acento) para o casamento dos padroes; os valores
sao BR ("1.234,56") e os DEBITOS do documento vem negativos — quem grava no
banco e' que transforma em valor positivo (no banco, valor e' sempre
positivo e o sentido vem do tipo do movimento).
"""

from __future__ import annotations

import re
from pathlib import Path

from ..modelos import DadosBalancete, LinhaComposta, LinhaResumoFinanceiro
from ..texto import para_casamento

#: Valor em formato brasileiro (1.234,56), com sinal opcional.
RE_VALOR = re.compile(r"(-?\d{1,3}(?:\.\d{3})*,\d{2})")

#: As secoes do balancete (casadas sobre o texto normalizado).
SECOES = {
    "arrecadacao": re.compile(r"COMPOSI.+\s+DE\s+ARRECADA"),
    "receitas_ordinarias": re.compile(r"COMPOSI.+\s+RECEITAS\s+ORDIN"),
    "despesas_ordinarias": re.compile(r"COMPOSI.+\s+DESPESAS\s+ORDIN"),
    "acordos": re.compile(r"RESUMO\s+DE\s+ACORDOS"),
    "receitas_extraordinarias": re.compile(r"RECEBIMENTO\s+DE\s+CONTAS\s+EXTRAORDIN"),
    "despesas_extraordinarias": re.compile(r"DESPESAS\s+DE\s+CONTAS\s+EXTRAORDIN"),
    "inadimplencia": re.compile(r"RESUMO\s+DE\s+INADIMPL"),
    "cotas_em_aberto": re.compile(r"RESUMO\s+COTAS\s+EM\s+ABERTO"),
    "resumo_financeiro": re.compile(r"^RESUMO\s+FINANCEIRO$"),
    "saldo_caixa_local": re.compile(r"SALDO\s+CAIXA\s+LOCAL"),
    "saldos_bancarios": re.compile(r"SALDO\s+EM\s+CONTAS\s+BANC"),
}

#: A linha de total do RESUMO FINANCEIRO (o total do documento).
ROTULO_SALDO_FINAL = "SALDO FINAL"


def valor_br(texto: str) -> float | None:
    """Um valor em formato brasileiro (1.234,56) -> float."""
    if texto is None:
        return None
    limpo = str(texto).strip().replace(".", "").replace(",", ".")
    try:
        return float(limpo)
    except ValueError:
        return None


def valores_da_linha(linha: str) -> list[float]:
    """Os valores de uma linha (na ordem em que aparecem)."""
    return [valor_br(m) for m in RE_VALOR.findall(linha)]


def descricao_ate_o_primeiro_valor(linha: str) -> tuple[str, list[float]]:
    """A descricao da linha (ate o primeiro valor) e os valores."""
    valores = valores_da_linha(linha)
    achado = RE_VALOR.search(linha)
    if not achado:
        return linha.strip(), valores
    return linha[: achado.start()].strip(), valores


def _linhas_do_pdf(caminho: Path) -> list[str]:
    """As linhas de texto do PDF (pagina a pagina)."""
    import pdfplumber

    linhas: list[str] = []
    with pdfplumber.open(str(caminho)) as pdf:
        for pagina in pdf.pages:
            texto = pagina.extract_text() or ""
            linhas.extend(linha.strip() for linha in texto.split("\n") if linha.strip())
    return linhas


def _linha_de_dados(linha: str) -> tuple[str, float] | None:
    """Uma linha de dados da composicao (categoria + valor)."""
    descricao, valores = descricao_ate_o_primeiro_valor(linha)
    if not descricao or not valores:
        return None
    normalizado = para_casamento(descricao)
    if any(marca in normalizado for marca in ("COMPOSI", "RESUMO", "DESCRI")):
        return None
    if normalizado.startswith("TOTAL"):
        return ("TOTAL", valores[-1])
    return (descricao, valores[-1])


def parse_balancete(caminho: str | Path) -> DadosBalancete:
    """Le o balancete e devolve os dados extraidos."""
    caminho = Path(caminho)
    linhas = _linhas_do_pdf(caminho)

    dados = DadosBalancete()

    # --- a competencia vem do PERIODO escrito no documento ---
    from ..competencia import competencia_de_texto, periodo_de_texto

    texto = "\n".join(linhas)
    dados.competencia = competencia_de_texto(texto) or ""
    dados.periodo = periodo_de_texto(texto)

    # --- a composicao (as 4 secoes com categorias) e o resumo financeiro ---
    secao_atual: str | None = None
    coletando_resumo = False
    secoes_com_total: dict[str, float] = {}

    for linha in linhas:
        normalizado = para_casamento(linha)

        if "PAG." in normalizado:
            continue
        if "BALANCETE MENSAL" in normalizado:
            continue

        # o cabecalho do RESUMO FINANCEIRO (DESCRICAO | SALDO ANT. | ...)
        if re.search(r"DESCRI.+\s+SALDO\s+ANT", normalizado):
            coletando_resumo = True
            continue

        secao_detectada = None
        for nome, padrao in SECOES.items():
            if padrao.search(normalizado):
                secao_detectada = nome
                break

        if secao_detectada:
            secao_atual = secao_detectada
            coletando_resumo = False
            if secao_detectada != "saldo_caixa_local":
                continue

        if secao_atual in (
            "arrecadacao",
            "receitas_ordinarias",
            "despesas_ordinarias",
            "receitas_extraordinarias",
            "despesas_extraordinarias",
        ):
            dados_linha = _linha_de_dados(linha)
            if not dados_linha:
                continue
            categoria, valor = dados_linha
            if categoria == "TOTAL":
                secoes_com_total[secao_atual] = valor
                continue
            getattr(dados, f"{_atributo_de(secao_atual)}").append(
                LinhaComposta(categoria=categoria, valor=valor)
            )
            continue

        if secao_atual == "resumo_financeiro" and coletando_resumo:
            valores = valores_da_linha(linha)
            if len(valores) < 4:
                continue
            descricao, _ = descricao_ate_o_primeiro_valor(linha)
            if not descricao:
                continue
            if para_casamento(descricao) == ROTULO_SALDO_FINAL:
                dados.saldo_final_balancete = valores[3]
                continue
            dados.resumo_financeiro.append(
                LinhaResumoFinanceiro(
                    descricao=descricao,
                    fundo_codigo=None,
                    saldo_anterior=valores[0],
                    creditos=valores[1],
                    debitos=abs(valores[2]),
                    saldo_final=valores[3],
                )
            )
            continue

        if secao_atual == "saldo_caixa_local":
            valores = valores_da_linha(linha)
            if valores:
                dados.saldo_caixa_local = valores[-1]
                continue

    # os totais impressos no documento (para a conferencia)
    dados.totais_impressos = {
        "arrecadacao": secoes_com_total.get("arrecadacao"),
        "receitas_ordinarias": secoes_com_total.get("receitas_ordinarias"),
        "despesas_ordinarias": secoes_com_total.get("despesas_ordinarias"),
        "receitas_extraordinarias": secoes_com_total.get("receitas_extraordinarias"),
        "despesas_extraordinarias": secoes_com_total.get("despesas_extraordinarias"),
    }
    return dados


def _atributo_de(secao: str) -> str:
    """O atributo de `DadosBalancete` onde as categorias da secao vao."""
    return {
        "arrecadacao": "composicao_arrecadacao",
        "receitas_ordinarias": "receitas_ordinarias",
        "despesas_ordinarias": "despesas_ordinarias",
        "receitas_extraordinarias": "receitas_extraordinarias",
        "despesas_extraordinarias": "despesas_extraordinarias",
    }[secao]
