"""Parser do EXTRATO DA CONTA DE INVESTIMENTO (PDF do BTG Pactual).

A conta do BTG tem DUAS partes que o painel trata como UMA conta:

  * a CONTA CORRENTE remunerada da propria instituicao (e' onde entra e sai
    o dinheiro do condominio);
  * os FUNDOS DE INVESTIMENTO da carteira administrada.

O que e' extraido:

  * o SUMARIO: o saldo LIQUIDO total da conta no inicio e no fim do mes (a
    linha 'Total'), e a divisao entre conta corrente e fundos;
  * a MOVIMENTACAO DA CONTA CORRENTE: o saldo anterior, os creditos, os
    debitos e o saldo final (com os totais 'Total de / Creditos' e
    'Total de / Debitos');
  * a MOVIMENTACAO DOS FUNDOS: as aplicacoes e os resgates INTERNOS (fundo ->
    conta corrente) — dinheiro que mudou de lugar DENTRO da conta;
  * o 'Total em fundos': a variacao nominal (o RENDIMENTO do mes).

A SEPARACAO (a regra que faz a conta fechar):

    aporte     = creditos da conta corrente - resgates internos
    resgate    = debitos da conta corrente - aplicacoes internas
    rendimento = variacao nominal dos fundos
    impostos   = 0 (os valores do documento sao LIQUIDOS)

    saldo_final = saldo_anterior + aporte + rendimento - resgate - impostos

Um PDF SEM camada de texto (os rotulos vem VETORIZADOS) e' RECUSADO com
motivo claro: sem OCR nao da' para ler os valores com seguranca — o certo
e' pedir uma NOVA EMISSAO ao banco (e reenviar o arquivo).
"""

from __future__ import annotations

import re
from datetime import date
from pathlib import Path

from ..modelos import DadosExtratoAplicacao
from ..texto import para_casamento


class ExtratoAplicacaoLegivelError(Exception):
    """O PDF nao tem texto legivel (os rotulos vieram vetorizados)."""


#: Valor em formato brasileiro (1.234,56), com sinal opcional.
RE_VALOR = re.compile(r"-?\d{1,3}(?:\.\d{3})*,\d{2}")

#: Um "campo" de uma linha de totais: um valor OU um tracinho (o "-").
RE_CAMPO = re.compile(r"-?\d{1,3}(?:\.\d{3})*,\d{2}|-")

#: Uma linha de movimentacao: a data (dd/mm/aa ou dd/mm/aaaa) e o resto.
RE_LINHA_MOVIMENTO = re.compile(r"^(\d{2}/\d{2}/\d{2,4})\s+(.*)$")

#: O resgate INTERNO (o fundo virou conta corrente).
RE_RESGATE_INTERNO = re.compile(r"RESGATE.*FUNDO")

#: A aplicacao INTERNA (a conta corrente virou fundo).
RE_APLICACAO_INTERNA = re.compile(r"APLICACAO.*FUNDO")


def valor_br(texto: str) -> float | None:
    """Um valor em formato brasileiro (1.234,56) -> float."""
    if texto is None:
        return None
    limpo = str(texto).strip().replace(".", "").replace(",", ".")
    try:
        return float(limpo)
    except ValueError:
        return None


def valores_br(linha: str) -> list[float]:
    """Os valores de uma linha, na ordem em que aparecem."""
    return [v for v in (valor_br(m) for m in RE_VALOR.findall(linha)) if v is not None]


def campos_br(linha: str) -> list[str]:
    """Os 'campos' de uma linha de totais (valores e tracinhos)."""
    return RE_CAMPO.findall(linha)


def _texto_espacado(texto: str) -> str:
    """O texto normalizado com os QUEBRAS DE LINHA virando espaco."""
    return re.sub(r"\s+", " ", para_casamento(texto))


def linhas_do_pdf(caminho: Path) -> list[str]:
    """As linhas de texto do PDF (pagina a pagina)."""
    import pdfplumber

    linhas: list[str] = []
    with pdfplumber.open(str(caminho)) as pdf:
        for pagina in pdf.pages:
            texto = pagina.extract_text() or ""
            linhas.extend(linha.strip() for linha in texto.split("\n") if linha.strip())
    return linhas


#: As ancoras de um extrato do BTG (o que PROVA que o documento e' ele).
RE_EXTRATO_INVESTIMENTO = re.compile(r"EXTRATO\s+DA\s+CONTA\s+INVESTIMENTO")
RE_SUMARIO = re.compile(r"SUMARIO")
#: O cabecalho do QUADRO do Sumario (o indice tambem traz a palavra
#: 'Sumario', mas sem o quadro).
RE_SUMARIO_QUADRO = re.compile(r"SUMARIO\s*-\s*DISTRIBUICAO")
RE_CONTA_CORRENTE_MOVIMENTACAO = re.compile(r"CONTA\s+CORRENTE\s*-\s*MOVIMENTACAO")
RE_CONTA_CORRENTE_POSICAO = re.compile(r"CONTA\s+CORRENTE\s*-\s*POSICAO")
RE_FUNDOS_MOVIMENTACAO = re.compile(r"FUNDO\s+DE\s+INVESTIMENTO\s*-\s*MOVIMENTACAO")
RE_TOTAL_EM_FUNDOS = re.compile(r"^TOTAL\s+EM\s+FUNDOS\b")

#: Qualquer linha que ABRE (ou fecha) uma secao do documento. E' o que
#: delimita onde cada secao acaba — sem isso, o "Total de" de um fundo
#: entraria na conta do fundo anterior.
RE_CABECALHO_SECAO = re.compile(
    r"^(FUNDO\s+DE\s+INVESTIMENTO|CONTA\s+CORRENTE|DISTRIBUI|SUMARIO|EXTRATO\s+DA)"
)


def _fim_da_secao(linhas: list[str], inicio: int) -> int:
    """O indice da linha que FECHA a secao que comeca em `inicio`."""
    for indice in range(inicio + 1, len(linhas)):
        normalizado = para_casamento(linhas[indice])
        if normalizado.startswith("SAC:"):
            return indice
        if RE_CABECALHO_SECAO.match(normalizado):
            return indice
    return len(linhas)


def _garantir_legivel(linhas: list[str]) -> None:
    """Recusa o PDF que nao tem os rotulos (a camada de texto nao existe)."""
    texto = _texto_espacado("\n".join(linhas))
    if RE_EXTRATO_INVESTIMENTO.search(texto) and (
        RE_SUMARIO.search(texto) or RE_CONTA_CORRENTE_MOVIMENTACAO.search(texto)
    ):
        return

    raise ExtratoAplicacaoLegivelError(
        "o PDF do extrato nao tem a camada de texto dos rotulos (eles vieram "
        "VETORIZADOS, desenhados): o arquivo so pode ser lido pela identidade "
        "contabil do layout numerico — e a leitura so e' aceita se TODAS as "
        "conferencias fecharem. Se o arquivo nao for lido, peça uma NOVA "
        "EMISSAO do extrato ao BTG (PDF com texto selecionavel) e envie o "
        "arquivo de novo."
    )


# ===========================================================================
# O LAYOUT NUMERICO (os numeros sao texto, os rotulos sao desenho)
# ===========================================================================
#
# Quando o BTG emite o extrato com os rotulos vetorizados, sobram os
# NUMEROS como texto. A leitura e' feita pela IDENTIDADE CONTABIL de cada
# bloco — nunca por um rotulo (que nao existe no arquivo):
#
#   * a CONTA CORRENTE e' o bloco cujos 4 valores sao IGUAIS (o saldo dela
#     nao mudou no mes — e' o que prova que nao houve movimento);
#   * o TOTAL e' o bloco cujo bruto inicial = o da conta corrente + o dos
#     fundos;
#   * os FUNDOS sao o bloco que sobra;
#   * a linha "Total em fundos" e' a que fecha bruto - IR (- IOF) = liquido,
#     E o seu bruto/liquido tem de bater com o do Sumario.
#
# Se qualquer uma dessas identities nao fechar, o arquivo e' RECUSADO:
# a leitura numerica nunca e' uma aposta.

#: Uma linha que e' SO numeros (a linha "99,97%" nao e' — o '%' nao casa).
RE_LINHA_DE_NUMEROS = re.compile(r"^-?\d{1,3}(?:\.\d{3})*,\d{2,8}$")

#: Uma data no formato do BTG (dd/mm/aa) no INICIO de uma linha.
RE_DATA_BTG = re.compile(r"^(\d{2})/(\d{2})/(\d{2})\b")

#: Uma porcentagem da distribuicao da carteira.
RE_PERCENTUAL = re.compile(r"^\d+[.,]\d+%(-)?$")


def _valores_de_linha_de_numeros(linha: str) -> list[float]:
    """Os valores de uma linha que e' SO numeros (vazio se nao for)."""
    partes = linha.split()
    if not partes:
        return []
    valores: list[float] = []
    for parte in partes:
        if not RE_LINHA_DE_NUMEROS.match(parte):
            return []
        convertido = valor_br(parte)
        if convertido is None:
            return []
        valores.append(convertido)
    return valores


def _paginas_do_pdf(caminho: Path) -> list[list[str]]:
    """As linhas de texto de cada pagina do PDF."""
    import pdfplumber

    paginas: list[list[str]] = []
    with pdfplumber.open(str(caminho)) as pdf:
        for pagina in pdf.pages:
            texto = pagina.extract_text() or ""
            paginas.append([linha.strip() for linha in texto.split("\n") if linha.strip()])
    return paginas


def _blocos_do_sumario(paginas: list[list[str]]) -> tuple[list[float], list[float], list[float]] | None:
    """Os tres blocos do Sumario (conta corrente, fundos e total).

    A pagina do Sumario e' a que tem percentuais, pelo menos 12 numeros e
    NENHUMA data (as paginas de fundo tem datas).
    """
    for pagina in paginas:
        percentuais = [l for l in pagina if RE_PERCENTUAL.match(l)]
        if len(percentuais) < 2:
            continue
        if any(RE_DATA_BTG.match(l) for l in pagina):
            continue
        numeros: list[float] = []
        for linha in pagina:
            numeros.extend(_valores_de_linha_de_numeros(linha))
        if len(numeros) < 12:
            continue
        blocos = [numeros[inicio:inicio + 4] for inicio in range(0, 12, 4)]

        # a conta corrente: o bloco com os 4 valores iguais
        conta_corrente = next(
            (b for b in blocos if b[0] == b[1] == b[2] == b[3]), None
        )
        if conta_corrente is None:
            continue
        resto = [b for b in blocos if b != conta_corrente]
        if len(resto) < 2:
            continue
        # o total: o bloco cujo bruto inicial = o da conta corrente + o do outro
        total = next(
            (
                b
                for b in resto
                if abs(b[0] - (resto[0][0] + conta_corrente[0])) <= 0.02
            ),
            None,
        )
        if total is None:
            continue
        fundos = next(b for b in resto if b != total)
        return conta_corrente, fundos, total
    return None


def _total_em_fundos(
    paginas: list[list[str]], fundos: list[float]
) -> tuple[float, float] | None:
    """A linha "Total em fundos" (o liquido e a variacao nominal).

    A linha e'Achada pela identidade (bruto - IR = liquido) E pelo batimento
    com o Sumario (o bruto e o liquido tem de ser os do Sumario).
    """
    for pagina in paginas:
        for linha in pagina:
            valores = _valores_de_linha_de_numeros(linha)
            if len(valores) != 4:
                continue
            bruto, ir, liquido, variacao = valores
            if abs(bruto - ir - liquido) > 0.02:
                continue
            if abs(bruto - fundos[2]) > 0.02 or abs(liquido - fundos[3]) > 0.02:
                continue
            return round(liquido, 2), round(variacao, 2)
    return None


def _competencia_das_datas(paginas: list[list[str]]) -> tuple[str, date | None]:
    """A competencia pela data mais recente do documento (dd/mm/aa)."""
    datas: list[date] = []
    for pagina in paginas:
        for linha in pagina:
            achado = RE_DATA_BTG.match(linha)
            if achado:
                try:
                    datas.append(
                        date(
                            2000 + int(achado.group(3)),
                            int(achado.group(2)),
                            int(achado.group(1)),
                        )
                    )
                except ValueError:
                    continue
    if not datas:
        return "", None
    ultima = max(datas)
    return f"{ultima.year:04d}-{ultima.month:02d}", ultima


def _parse_layout_numerico(caminho: Path) -> DadosExtratoAplicacao:
    """Le o extrato SEM ROTULOS — pela identidade contabil de cada bloco."""
    paginas = _paginas_do_pdf(caminho)

    blocos = _blocos_do_sumario(paginas)
    if blocos is None:
        raise ExtratoAplicacaoLegivelError(
            "o PDF nao tem os numeros do Sumario em forma legivel (a leitura "
            "numerica exige os tres blocos de quatro valores): peca uma NOVA "
            "EMISSAO do extrato ao BTG (PDF com texto selecionavel) e envie o "
            "arquivo de novo."
        )
    conta_corrente, fundos, total = blocos

    totais_fundos = _total_em_fundos(paginas, fundos)
    if totais_fundos is None:
        raise ExtratoAplicacaoLegivelError(
            "o PDF nao tem a linha 'Total em fundos' legivel (a leitura numerica "
            "exige a linha que fecha bruto - IR = liquido): peca uma NOVA EMISSAO "
            "do extrato ao BTG (PDF com texto selecionavel) e envie o arquivo de novo."
        )
    _, variacao = totais_fundos

    saldo_anterior = round(total[1], 2)
    saldo_final = round(total[3], 2)

    # --- a conta corrente NAO se moveu (e' o que prova que nao houve
    #     entrada nem saida externa no mes) ---
    conta_corrente_anterior = round(total[1] - fundos[1], 2)
    conta_corrente_final = round(total[3] - fundos[3], 2)
    if abs(conta_corrente_anterior - conta_corrente_final) > 0.02:
        raise ExtratoAplicacaoLegivelError(
            "a leitura numerica nao fecha: a conta corrente mudou no mes "
            f"({conta_corrente_anterior:.2f} -> {conta_corrente_final:.2f}) e as "
            "movimentacoes dela nao podem ser lidas neste layout — peça uma "
            "nova emissao do extrato ao BTG"
        )

    # --- a variacao dos fundos tem de ser a variacao do patrimonio ---
    if abs((saldo_final - saldo_anterior) - variacao) > 0.02:
        raise ExtratoAplicacaoLegivelError(
            "a leitura numerica nao fecha: a variacao dos fundos "
            f"({variacao:.2f}) nao bate com a variacao do patrimonio "
            f"({saldo_final - saldo_anterior:.2f}) — peça uma nova emissao do "
            "extrato ao BTG"
        )

    dados = DadosExtratoAplicacao()
    competencia, data_mais_recente = _competencia_das_datas(paginas)
    dados.competencia = competencia
    dados.periodo = None
    dados.periodo_confirmado = False
    dados.data_mais_recente = data_mais_recente
    dados.saldo_anterior = saldo_anterior
    dados.saldo_final = saldo_final
    dados.saldo_conta_corrente_anterior = conta_corrente_anterior
    dados.saldo_conta_corrente_final = conta_corrente_final
    dados.saldo_fundos_anterior = round(fundos[1], 2)
    dados.saldo_fundos_final = round(fundos[3], 2)
    dados.creditos_conta_corrente = 0.0
    dados.debitos_conta_corrente = 0.0
    dados.saldo_movimentacao_anterior = conta_corrente_anterior
    dados.saldo_movimentacao_final = conta_corrente_final
    dados.resgates_internos = 0.0
    dados.aplicacoes_internas = 0.0
    dados.rendimentos = variacao
    dados.impostos_tarifas = 0.0
    dados.aportes = 0.0
    dados.resgates = 0.0
    dados.totais_impressos = {
        "sumario_total_anterior": saldo_anterior,
        "sumario_total_atual": saldo_final,
        "sumario_conta_corrente_anterior": conta_corrente_anterior,
        "sumario_conta_corrente_atual": conta_corrente_final,
        "sumario_fundos_anterior": round(fundos[1], 2),
        "sumario_fundos_atual": round(fundos[3], 2),
        "conta_corrente_posicao": conta_corrente_final,
        "total_em_fundos_bruto": round(fundos[2], 2),
        "total_em_fundos_liquido": round(fundos[3], 2),
        "variacao_nominal": variacao,
        "resgates_internos": 0.0,
        "aplicacoes_internas": 0.0,
        "resgates_internos_fundos": 0.0,
        "aplicacoes_internas_fundos": 0.0,
        "layout": "numerico",
    }
    return dados


def _fim_do_sumario(linhas: list[str], inicio: int) -> int:
    """O fim do QUADRO do Sumario (a proxima secao do documento)."""
    for indice in range(inicio + 1, len(linhas)):
        normalizado = para_casamento(linhas[indice])
        if normalizado.startswith("SAC:"):
            return indice
        if normalizado.startswith(
            ("EXTRATO DA", "DISTRIBUI", "FUNDO DE INVESTIMENTO", "PERFIL", "DISCLAIMER")
        ):
            return indice
    return len(linhas)


def _rotulo_da_linha(linha: str) -> str:
    """O texto da linha ANTES do primeiro valor (o rotulo)."""
    achado = RE_VALOR.search(linha)
    if not achado:
        return para_casamento(linha).strip()
    return para_casamento(linha[: achado.start()]).strip()


def _ler_sumario(linhas: list[str]) -> dict[str, float | None]:
    """O Sumario: os saldos liquidos (anterior e atual) por parte da conta."""
    resultado: dict[str, float | None] = {
        "conta_corrente_anterior": None,
        "conta_corrente_atual": None,
        "fundos_anterior": None,
        "fundos_atual": None,
        "total_anterior": None,
        "total_atual": None,
        "bruto_total_anterior": None,
        "bruto_total_atual": None,
    }

    inicio = None
    for indice, linha in enumerate(linhas):
        if RE_SUMARIO_QUADRO.search(para_casamento(linha)):
            inicio = indice
            break
    if inicio is None:
        return resultado

    fim = _fim_do_sumario(linhas, inicio)
    for linha in linhas[inicio + 1:fim]:
        valores = valores_br(linha)
        if len(valores) < 4:
            continue
        rotulo = _rotulo_da_linha(linha)
        if rotulo == "CONTA CORRENTE":
            resultado["conta_corrente_anterior"] = valores[1]
            resultado["conta_corrente_atual"] = valores[3]
        elif rotulo == "FUNDOS DE INVESTIMENTO":
            resultado["fundos_anterior"] = valores[1]
            resultado["fundos_atual"] = valores[3]
        elif rotulo == "TOTAL":
            resultado["bruto_total_anterior"] = valores[0]
            resultado["total_anterior"] = valores[1]
            resultado["bruto_total_atual"] = valores[2]
            resultado["total_atual"] = valores[3]
    return resultado


def _indice_da_secao(linhas: list[str], padrao: re.Pattern) -> int | None:
    """A primeira linha que abre a secao (o cabecalho)."""
    for indice, linha in enumerate(linhas):
        if padrao.search(para_casamento(linha)):
            return indice
    return None


def _ler_totais(
    linhas: list[str], inicio: int, fim: int, rotulos: tuple[str, ...]
) -> dict[str, float]:
    """Os blocos 'Total de <valor> <rotulo>' de uma secao.

    O BTG escreve o total em DUAS linhas: "Total de" e, abaixo, o valor; o
    rotulo (Creditos/Debitos/Aplicacoes/Resgates) vem DEPOIS do valor.
    """
    totais: dict[str, float] = {}
    indice = inicio
    while indice < fim:
        normalizado = para_casamento(linhas[indice])
        if normalizado == "TOTAL DE":
            valores: list[float] = []
            proximo = indice + 1
            while proximo < fim:
                rotulo = para_casamento(linhas[proximo])
                if rotulo in rotulos:
                    break
                valores.extend(valores_br(linhas[proximo]))
                proximo += 1
            if proximo < fim and valores:
                rotulo = para_casamento(linhas[proximo])
                if rotulo in rotulos:
                    # o SINAL e' do documento: os debitos da conta corrente
                    # vem negativos (e' a conta que fecha com eles).
                    totais[rotulo] = round(totais.get(rotulo, 0.0) + valores[-1], 2)
                    indice = proximo + 1
                    continue
        indice += 1
    return totais


def _ler_conta_corrente(linhas: list[str]) -> dict[str, object]:
    """A movimentacao da conta corrente do BTG."""
    resultado: dict[str, object] = {
        "saldo_anterior": None,
        "saldo_final": None,
        "creditos": None,
        "debitos": None,
        "resgates_internos": 0.0,
        "aplicacoes_internas": 0.0,
        "posicao_final": None,
    }

    inicio = _indice_da_secao(linhas, RE_CONTA_CORRENTE_MOVIMENTACAO)
    if inicio is None:
        return resultado
    fim = _fim_da_secao(linhas, inicio)

    resgates_internos = 0.0
    aplicacoes_internas = 0.0

    for linha in linhas[inicio + 1:fim]:
        normalizado = para_casamento(linha)
        if normalizado.startswith("SAC:"):
            break
        if RE_FUNDOS_MOVIMENTACAO.search(normalizado):
            break
        if RE_CONTA_CORRENTE_POSICAO.search(normalizado):
            break

        movimento = RE_LINHA_MOVIMENTO.match(linha)
        if not movimento:
            continue
        descricao, numeros = movimento.group(2), valores_br(movimento.group(2))
        if not numeros:
            continue
        rotulo = para_casamento(descricao)
        if "SALDO ANTERIOR" in rotulo:
            resultado["saldo_anterior"] = numeros[-1]
            continue
        if "SALDO FINAL" in rotulo:
            resultado["saldo_final"] = numeros[-1]
            continue
        if len(numeros) < 2:
            continue
        # a ultima coluna e' o saldo; a penultima e' a movimentacao
        movimentacao = numeros[-2]
        if RE_RESGATE_INTERNO.search(rotulo):
            resgates_internos += abs(movimentacao)
        elif RE_APLICACAO_INTERNA.search(rotulo):
            aplicacoes_internas += abs(movimentacao)

    totais = _ler_totais(linhas, inicio, fim, ("CREDITOS", "DEBITOS"))
    resultado["creditos"] = totais.get("CREDITOS")
    resultado["debitos"] = totais.get("DEBITOS")
    resultado["resgates_internos"] = round(resgates_internos, 2)
    resultado["aplicacoes_internas"] = round(aplicacoes_internas, 2)

    # a POSICAO da conta corrente (a ultima linha da secao 'Posicao')
    posicao = _indice_da_secao(linhas, RE_CONTA_CORRENTE_POSICAO)
    if posicao is not None:
        fim_posicao = _fim_da_secao(linhas, posicao)
        for linha in linhas[posicao + 1:fim_posicao]:
            movimento = RE_LINHA_MOVIMENTO.match(linha)
            if movimento:
                numeros = valores_br(movimento.group(2))
                if numeros:
                    resultado["posicao_final"] = numeros[-1]
                    break
    return resultado


def _ler_fundos(linhas: list[str]) -> dict[str, float]:
    """As aplicacoes e os resgates INTERNOS (a soma de todos os fundos)."""
    aplicacoes = 0.0
    resgates = 0.0

    indice = 0
    while indice < len(linhas):
        if not RE_FUNDOS_MOVIMENTACAO.search(para_casamento(linhas[indice])):
            indice += 1
            continue
        fim = _fim_da_secao(linhas, indice)
        totais = _ler_totais(linhas, indice, fim, ("APLICACOES", "RESGATES"))
        aplicacoes += abs(totais.get("APLICACOES", 0.0))
        resgates += abs(totais.get("RESGATES", 0.0))
        indice = fim

    return {
        "aplicacoes_internas": round(aplicacoes, 2),
        "resgates_internos": round(resgates, 2),
    }


def _ler_total_em_fundos(linhas: list[str]) -> dict[str, float | None]:
    """A linha 'Total em fundos' (o total da carteira de fundos)."""
    resultado: dict[str, float | None] = {
        "saldo_bruto": None,
        "saldo_liquido": None,
        "variacao_nominal": None,
    }
    for linha in linhas:
        if not RE_TOTAL_EM_FUNDOS.match(para_casamento(linha)):
            continue
        # o resto da linha (depois do rotulo) e' que tem os campos
        resto = re.split(r"Total\s+em\s+fundos", linha, flags=re.IGNORECASE)[-1]
        campos = campos_br(resto)
        if len(campos) < 3:
            continue
        resultado["saldo_bruto"] = valor_br(campos[0])
        resultado["saldo_liquido"] = valor_br(campos[-2])
        resultado["variacao_nominal"] = valor_br(campos[-1])
        break
    return resultado


def parse_extrato_aplicacao(caminho: str | Path) -> DadosExtratoAplicacao:
    """Le o extrato da conta de investimento e devolve os dados extraidos.

    Dois layouts:
      * o ROTULADO (os rotulos como texto) — a leitura completa (sumario,
        conta corrente e fundos);
      * o NUMERICO (os rotulos vetorizados) — a leitura pela identidade
        contabil (so o que a identidade prova).

    Levanta `ExtratoAplicacaoLegivelError` quando o arquivo nao permite
    nenhuma das duas leituras com seguranca: nesse caso NAO se inventa
    numero nenhum.
    """
    caminho = Path(caminho)
    linhas = linhas_do_pdf(caminho)

    try:
        _garantir_legivel(linhas)
    except ExtratoAplicacaoLegivelError:
        # o layout ROTULADO nao existe: tenta o NUMERICO (pela identidade
        # contabil). Se ele nao fechar, o arquivo e' recusado.
        return _parse_layout_numerico(caminho)

    dados = DadosExtratoAplicacao()

    from ..competencia import competencia_de_texto, periodo_de_texto

    texto = "\n".join(linhas)
    dados.competencia = competencia_de_texto(texto) or ""
    dados.periodo = periodo_de_texto(texto)

    # --- o SUMARIO (a foto da conta no inicio e no fim do mes) ---
    sumario = _ler_sumario(linhas)
    dados.saldo_anterior = sumario["total_anterior"]
    dados.saldo_final = sumario["total_atual"]
    dados.saldo_conta_corrente_anterior = sumario["conta_corrente_anterior"]
    dados.saldo_conta_corrente_final = sumario["conta_corrente_atual"]
    dados.saldo_fundos_anterior = sumario["fundos_anterior"]
    dados.saldo_fundos_final = sumario["fundos_atual"]

    # --- a CONTA CORRENTE ---
    conta = _ler_conta_corrente(linhas)
    dados.creditos_conta_corrente = conta["creditos"]
    dados.debitos_conta_corrente = conta["debitos"]
    dados.saldo_movimentacao_anterior = conta["saldo_anterior"]
    dados.saldo_movimentacao_final = conta["saldo_final"]

    # --- os FUNDOS (as movimentacoes internas) ---
    fundos = _ler_fundos(linhas)
    dados.resgates_internos = round(float(conta["resgates_internos"] or 0.0), 2)
    dados.aplicacoes_internas = round(float(conta["aplicacoes_internas"] or 0.0), 2)

    # --- o RENDIMENTO (a variacao nominal dos fundos) ---
    total_fundos = _ler_total_em_fundos(linhas)
    dados.rendimentos = total_fundos["variacao_nominal"]
    dados.impostos_tarifas = 0.0

    # --- a SEPARACAO (o que entra e o que sai de fora da conta) ---
    creditos = float(dados.creditos_conta_corrente or 0.0)
    debitos = abs(float(dados.debitos_conta_corrente or 0.0))
    dados.aportes = round(creditos - float(dados.resgates_internos or 0.0), 2)
    dados.resgates = round(debitos - float(dados.aplicacoes_internas or 0.0), 2)

    dados.totais_impressos = {
        "sumario_total_anterior": sumario["total_anterior"],
        "sumario_total_atual": sumario["total_atual"],
        "sumario_conta_corrente_anterior": sumario["conta_corrente_anterior"],
        "sumario_conta_corrente_atual": sumario["conta_corrente_atual"],
        "sumario_fundos_anterior": sumario["fundos_anterior"],
        "sumario_fundos_atual": sumario["fundos_atual"],
        "conta_corrente_posicao": conta["posicao_final"],
        "total_em_fundos_bruto": total_fundos["saldo_bruto"],
        "total_em_fundos_liquido": total_fundos["saldo_liquido"],
        "variacao_nominal": total_fundos["variacao_nominal"],
        "resgates_internos": dados.resgates_internos,
        "aplicacoes_internas": dados.aplicacoes_internas,
        # a MESMA coisa vista pelo lado dos fundos (a conferencia V4/V5)
        "resgates_internos_fundos": fundos["resgates_internos"],
        "aplicacoes_internas_fundos": fundos["aplicacoes_internas"],
    }
    return dados
