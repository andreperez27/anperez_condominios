"""Parser da CONTA DE DESPESAS LOCAIS (PDF).

Extrai o RESUMO da pagina 1 (o que interessa para o painel):

  * o saldo anterior;
  * os creditos do mes (as remessas do sindico);
  * os debitos do mes (as despesas ja baixadas com NF);
  * o saldo final ("Saldo da Conta Despesas Locais").

O PDF traz a conta com as datas, o historico e os valores; os valores vem
em formato brasileiro e os DEBITOS sao positivos (saidas). A soma e' feita
a partir das linhas (e conferida com a linha de totais impressa, quando ela
existe).
"""

from __future__ import annotations

import re
from pathlib import Path

from ..modelos import DadosDespesasLocais
from ..texto import para_casamento

RE_LINHA_MOVIMENTO = re.compile(r"^(\d{2}/\d{2}/\d{4})\s+(.*)$")
RE_SALDO_ANTERIOR = re.compile(r"^SALDO\s+ANTERIOR\b", re.IGNORECASE)
RE_SALDO_FINAL = re.compile(r"^SALDO\s+DA\s+CONTA\s+DESPESAS\s+LOCAIS\b", re.IGNORECASE)
RE_TOTAL_SEM_ROTULO = re.compile(r"^\s*([\d.]+,\d{2})\s+([\d.]+,\d{2})\s*$")

#: Movimentos que NAO sao despesa (o dinheiro voltou para o caixa local). O
#: balancete os exclui da categoria 'CAIXA LOCAL'.
RE_NAO_E_DESPESA = re.compile(r"DEVOLU", re.IGNORECASE)

#: Movimentos de ENTRADA no caixa local (a remessa do sindico).
RE_ENTRADA = re.compile(r"REMESSA|REPOSI", re.IGNORECASE)


def _valor(texto: str) -> float | None:
    if texto is None:
        return None
    limpo = str(texto).strip().replace(".", "").replace(",", ".")
    try:
        return float(limpo)
    except ValueError:
        return None


def _numeros(linha: str) -> list[float]:
    """Os numeros de uma linha, em formato brasileiro."""
    achados = re.findall(r"\d{1,3}(?:\.\d{3})*,\d{2}", linha)
    valores = [_valor(a) for a in achados]
    return [v for v in valores if v is not None]


def parse_despesas_locais(caminho: str | Path) -> DadosDespesasLocais:
    """Le a conta de despesas locais e devolve o resumo da pagina 1."""
    caminho = Path(caminho)
    import pdfplumber

    with pdfplumber.open(str(caminho)) as pdf:
        if not pdf.pages:
            return DadosDespesasLocais()
        texto = pdf.pages[0].extract_text() or ""

    dados = DadosDespesasLocais()

    from ..competencia import competencia_de_texto, periodo_de_texto

    dados.competencia = competencia_de_texto(texto) or ""
    dados.periodo = periodo_de_texto(texto)

    soma_debitos = 0.0
    soma_creditos = 0.0
    soma_nao_despesas = 0.0

    for linha in texto.split("\n"):
        linha = linha.strip()
        if not linha:
            continue

        if RE_SALDO_ANTERIOR.match(linha):
            numeros = _numeros(linha)
            if numeros:
                dados.saldo_anterior = numeros[-1]
            continue

        if RE_SALDO_FINAL.match(linha):
            numeros = _numeros(linha)
            if numeros:
                dados.saldo_final = numeros[-1]
            continue

        movimento = RE_LINHA_MOVIMENTO.match(linha)
        if not movimento:
            # a linha de totais do documento ("422,60 422,60"), sem rotulo
            totais = RE_TOTAL_SEM_ROTULO.match(linha)
            if totais:
                dados.totais_impressos = {
                    "debitos": _valor(totais.group(1)),
                    "creditos": _valor(totais.group(2)),
                }
            continue

        numeros = _numeros(movimento.group(2))
        if len(numeros) == 1:
            # um so numero: o historico diz se e' entrada (remessa) ou saida
            if RE_ENTRADA.search(movimento.group(2)):
                debito, credito = 0.0, numeros[0]
            else:
                debito, credito = numeros[0], 0.0
        elif len(numeros) >= 2:
            debito, credito = numeros[-2], numeros[-1]
        else:
            continue
        soma_debitos += debito
        soma_creditos += credito
        if RE_NAO_E_DESPESA.search(movimento.group(2)):
            soma_nao_despesas += debito

    # o BRUTO (o que fecha a conta e vai para a tabela) e o das DESPESAS
    # (sem os movimentos que nao sao despesa).
    dados.debitos_despesas = round(soma_debitos, 2)
    dados.creditos_remessas = round(soma_creditos, 2)
    dados.debitos_nao_despesas = round(soma_nao_despesas, 2)
    dados.debitos_apenas_despesas = round(soma_debitos - soma_nao_despesas, 2)
    return dados
