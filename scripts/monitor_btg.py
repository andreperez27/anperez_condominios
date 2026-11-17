# -*- coding: utf-8 -*-
"""Gera/atualiza Planilhas/monitor_btg_investimentos.xlsx — monitor da conta
"BTG Investimentos" (conta investimento 005345716, CNPJ 34.977.783/0001-80)
a partir dos PDFs "Extrato de Conta Investimento*.pdf".

RE-EXECUTAVEL A CADA MES: basta salvar o PDF do mes novo na raiz do projeto
(or em data/renamed/) e rodar de novo. Os meses ja processados ficam em
output/monitor_btg_dados.json e sao preservados; o PDF novo e incorporado.

CÓPIA NO ANPEREZ CONDOMÍNIOS (16/11/2026): este script veio do app antigo
(`~/Desktop/condominio/app condominial`, que continua sendo SOMENTE LEITURA)
e foi adaptado para as pastas de trabalho deste projeto: os PDFs são lidos
de `dados_origem/` e a planilha e o histórico são gravados em
`dados_trabalho/monitor_btg/` — as DUAS fora do Git (dado do condomínio
nunca é versionado). O histórico que já existia (2026-09 e 2026-10) está em
`dados_origem/monitor_btg/monitor_btg_dados.json`.

O IMPORTADOR do ANPEREZ (`scripts/importador/parsers/extrato_aplicacao.py`)
tem a MESMA capacidade deste script — e a mais: ele le o extrato do BTG
(rotulado ou vetorizado), confere as equações da conta e promove a posição
para o painel.

Uso:
    python scripts/monitor_btg.py                # varre raiz + data/renamed
    python scripts/monitor_btg.py --pdfs a.pdf b.pdf

Abas geradas:
  - Resumo                -> 1 linha por mes: saldos, movimentacoes, IR e rendimento
  - Posicao Fundos        -> posicao por fundo (cotas, cotacao, bruto, IR, liquido)
  - Movimentacao Fundos   -> aplicacoes/resgates com IR e IOF
  - Conta Corrente        -> entradas/saidas da conta investimentos
  - Rentabilidade         -> fundo x benchmark (mes/ano/12 meses)
  - Conciliacao           -> entradas/saidas externas x extrato_consolidado.csv

LIMITACOES CONHECIDAS
---------------------
O PDF de 09/2026 ("SIND_Extrato BTG") veio em layout SEM rotulos de texto
(so numeros). Para esse layout o parser reconstrói as tabelas pela ordem das
colunas (igual ao layout rotulado) e identifica os fundos cruzando o
"saldo liquido inicial" com os PDFs rotulados. Nesse layout:
  - rentabilidade por fundo nao e extraida (sem nome do fundo no PDF);
  - movimentacoes de fundos/conta corrente sao consideradas vazias (no
    09/2026 as paginas de movimentacao estao em branco; o saldo inicial
    28,58 = saldo final confirma). Se um mes futuro vier nesse layout COM
    movimentacao, conferir manualmente.
Conferencia de sanidade: saldo final da conta corrente e do total liquido
do PDF tem de bater com o "saldo anterior" do mes seguinte.
"""
from __future__ import annotations

import argparse
import json
import re
from pathlib import Path

import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
# As pastas de TRABALHO do ANPEREZ Condominios (as duas estao no .gitignore:
# nada do condomininio entra no Git). A pasta de DADOS que ja veio do app
# antigo esta em `dados_origem/monitor_btg/`.
PASTA_MONITOR = ROOT / "dados_trabalho" / "monitor_btg"
ARQUIVO_DADOS = PASTA_MONITOR / "monitor_btg_dados.json"
ARQUIVO_XLSX = PASTA_MONITOR / "monitor_btg_investimentos.xlsx"
CONSOLIDADO = ROOT / "dados_origem" / "extrato_consolidado.csv"

# ---- estilo padrao do projeto (igual scripts/gerar_controle_pintura.py) ----
AZUL = "1F3864"
ZEBRA = "F2F7FC"
VERMELHO = "C00000"
FMT_VALOR = "#,##0.00"

MONEY = re.compile(r"^-?\d{1,3}(?:\.\d{3})*,\d{2,8}$|^-?$")
DATA = re.compile(r"^\d{2}/\d{2}/\d{2}$")
PERIODO = re.compile(r"Per[íi]odo de (\d{2}/\d{2}/\d{2}) a (\d{2}/\d{2}/\d{2})")


# ----------------------------------------------------------------------------
# helpers
# ----------------------------------------------------------------------------
def num(token: str) -> float | None:
    """Converte numero no padrao BR ('1.234,56', '-', '4.153,34587708')."""
    token = token.strip()
    if token in {"", "-"}:
        return None
    neg = token.startswith("-")
    token = token.lstrip("-")
    if "," in token:
        inteiro, dec = token.rsplit(",", 1)
        inteiro = inteiro.replace(".", "")
        valor = float(f"{inteiro}.{dec}")
    else:
        valor = float(token)
    return -valor if neg else valor


def tokens_money(linhas: list[str]) -> list[str]:
    return [ln.strip() for ln in linhas if MONEY.match(ln.strip())]


def competencia_de(data_br: str) -> str:
    dia, mes, ano = data_br.split("/")
    return f"20{ano}-{mes}"


def soma_liquida(linhas: list[str]) -> float:
    """Soma os valores de movimentacao (mantendo o sinal)."""
    total = 0.0
    for ln in linhas:
        v = num(ln)
        if v is not None:
            total += v
    return total


# ----------------------------------------------------------------------------
# parser do layout ROTULADO (ex.: Outubro de 2026)
# ----------------------------------------------------------------------------
def parse_rotulado(texto: str) -> dict:
    dados: dict = {"layout": "rotulado"}

    m = PERIODO.search(texto)
    dados["periodo"] = f"{m.group(1)} a {m.group(2)}" if m else ""

    # ---- sumario ----
    pag_sumario = texto.split("Sumário - Distribuição")[1] if "Sumário - Distribuição" in texto else ""
    linhas = [ln.strip() for ln in pag_sumario.splitlines() if ln.strip()]
    sumario: dict[str, list] = {}
    for rotulo in ("Conta Corrente", "Fundos de Investimento", "Total"):
        if rotulo in linhas:
            i = linhas.index(rotulo)
            valores = tokens_money(linhas[i + 1 : i + 5])[:4]
            sumario[rotulo] = [num(v) for v in valores]
    dados["sumario"] = sumario

    # ---- posicao por fundo ----
    pag_pos = texto.split("Posição - Portfólio de fundos")[1] if "Posição - Portfólio de fundos" in texto else ""
    pag_pos = pag_pos.split("Detalhamento")[0]
    posicao = []
    linhas = [ln.strip() for ln in pag_pos.splitlines() if ln.strip()]
    i = 0
    while i < len(linhas):
        m = re.match(r"^(.+?) - Classe CNPJ: ([\d./-]+)$", linhas[i])
        if m:
            # o campo seguinte ao nome e SEMPRE a coluna de data de referencia
            # (data real, ou "-" quando o fundo nao tem posicao no periodo);
            # os 8 campos seguintes sao as colunas numericas
            tem_data = i + 1 < len(linhas) and DATA.match(linhas[i + 1])
            j0 = i + 2
            colunas = linhas[j0 : j0 + 8]
            if len(colunas) == 8 and all(MONEY.match(c) for c in colunas):
                v = [num(c) for c in colunas]
                posicao.append(
                    {
                        "fundo": m.group(1).strip(),
                        "cnpj": m.group(2),
                        "data_referencia": linhas[i + 1] if tem_data else "",
                        # colunas: saldo liq inicial | qtd | cotacao | bruto | IR | IOF | liquido | variacao
                        "saldo_liquido_inicial": v[0],
                        "quantidade_cotas": v[1],
                        "cotacao": v[2],
                        "saldo_bruto": v[3],
                        "provisao_ir": v[4],
                        "provisao_iof": v[5],
                        "saldo_liquido": v[6],
                        "variacao_nominal": v[7],
                    }
                )
        i += 1
    dados["posicao_fundos"] = posicao

    # ---- movimentacao de fundos ----
    movs = []
    partes = texto.split("Fundo de Investimento - Movimentação - ")[1:]
    for parte in partes:
        fundo = parte.splitlines()[0].strip()
        corpo = parte.split("Fundo de Investimento - Rentabilidade")[0]
        linhas = [ln.strip() for ln in corpo.splitlines() if ln.strip()]
        i = 0
        while i < len(linhas):
            if DATA.match(linhas[i]):
                transacao = []
                vals: list[str] = []
                j = i + 1
                while j < len(linhas) and len(vals) < 6:
                    if MONEY.match(linhas[j]):
                        vals.append(linhas[j])
                    elif not DATA.match(linhas[j]):
                        transacao.append(linhas[j])
                    j += 1
                if len(vals) == 6:
                    v = [num(x) for x in vals]
                    movs.append(
                        {
                            "data": linhas[i],
                            "fundo": fundo,
                            "transacao": " ".join(transacao),
                            "quantidade_cotas": v[0],
                            "valor_cota": v[1],
                            "valor_bruto": v[2],
                            "ir": v[3],
                            "iof": v[4],
                            "valor_liquido": v[5],
                        }
                    )
                i = j
            else:
                i += 1
    dados["movimentacao_fundos"] = movs

    # ---- rentabilidade ----
    rent = []
    if "Fundo de Investimento - Rentabilidade" in texto:
        corpo = texto.split("Fundo de Investimento - Rentabilidade")[1]
        corpo = corpo.split("Conta corrente - Posição")[0]
        linhas = [ln.strip() for ln in corpo.splitlines() if ln.strip()]
        i = 0
        while i < len(linhas):
            vals = tokens_money(linhas[i : i + 7])
            # linha do fundo = nome; seguinte = benchmark; depois 6 numeros
            if (
                i + 2 < len(linhas)
                and not MONEY.match(linhas[i])
                and not MONEY.match(linhas[i + 1])
                and len(tokens_money(linhas[i + 2 : i + 8])) == 6
            ):
                v = [num(x) for x in tokens_money(linhas[i + 2 : i + 8])]
                rent.append(
                    {
                        "fundo": linhas[i],
                        "benchmark": linhas[i + 1],
                        "fundo_mes_pct": v[0],
                        "benchmark_mes_pct": v[1],
                        "fundo_ano_pct": v[2],
                        "benchmark_ano_pct": v[3],
                        "fundo_12m_pct": v[4],
                        "benchmark_12m_pct": v[5],
                    }
                )
                i += 8
            else:
                i += 1
    dados["rentabilidade"] = rent

    # ---- conta corrente ----
    cc = []
    if "Conta corrente - Movimentação" in texto:
        corpo = texto.split("Conta corrente - Movimentação")[1].split("Perfil de Risco")[0]
        linhas = [ln.strip() for ln in corpo.splitlines() if ln.strip()]
        i = 0
        while i < len(linhas):
            if DATA.match(linhas[i]):
                desc = []
                vals: list[str] = []
                j = i + 1
                while j < len(linhas) and not DATA.match(linhas[j]) and not linhas[j].startswith("Total de"):
                    if MONEY.match(linhas[j]):
                        vals.append(linhas[j])
                    else:
                        desc.append(linhas[j])
                    j += 1
                descricao = " ".join(desc)
                v = [num(x) for x in vals]
                if descricao.startswith("Saldo Anterior"):
                    cc.append({"data": linhas[i], "descricao": descricao, "movimentacao": None, "saldo": v[0]})
                elif descricao.startswith("Saldo Final"):
                    cc.append({"data": linhas[i], "descricao": descricao, "movimentacao": None, "saldo": v[-1]})
                elif len(v) >= 2:
                    cc.append({"data": linhas[i], "descricao": descricao, "movimentacao": v[0], "saldo": v[1]})
                i = j
            else:
                i += 1
    dados["conta_corrente"] = cc
    return dados


# ----------------------------------------------------------------------------
# parser do layout NUMERICO (ex.: Setembro de 2026 — sem rotulos)
# ----------------------------------------------------------------------------
def parse_numerico(doc) -> dict:
    dados: dict = {"layout": "numerico", "periodo": ""}

    # competencia vem da data de referencia da posicao
    competencia = ""

    # ---- sumario: pagina com >=2 percentuais e >=10 valores ----
    sumario: dict[str, list] = {}
    for page in doc:
        texto = page.get_text()
        linhas = [ln.strip() for ln in texto.splitlines() if ln.strip()]
        pcts = [ln for ln in linhas if re.match(r"^\d+[.,]\d+-$|^\d+[.,]\d+%", ln)]
        money = tokens_money(linhas)
        if len(pcts) >= 2 and len(money) >= 12 and not any(DATA.match(ln) for ln in linhas):
            blocos = [[num(v) for v in money[k : k + 4]] for k in range(0, 12, 4)]
            cc = next((b for b in blocos if b[0] == b[1] == b[2] == b[3]), blocos[1])
            resto = [b for b in blocos if b is not cc]
            total = next((b for b in resto if abs(b[0] - (resto[0][0] + cc[0])) < 0.02), resto[-1])
            fundos = next(b for b in resto if b is not total)
            sumario = {"Conta Corrente": cc, "Fundos de Investimento": fundos, "Total": total}
            break
    dados["sumario"] = sumario

    # ---- posicao: linhas "data + 7 ou 8 valores" ----
    # so na pagina que traz os percentuais de distribuicao da carteira — as
    # linhas de "Detalhamento" (compras originais) tem a mesma estrutura
    # contabil e viriam como falso positivo
    posicao = []
    for page in doc:
        linhas = [ln.strip() for ln in page.get_text().splitlines() if ln.strip()]
        tem_percentual = any(
            re.match(r"^\d+[.,]\d+-$|^\d+[.,]\d+%", ln) for ln in linhas
        )
        if not tem_percentual:
            continue
        i = 0
        while i < len(linhas):
            if DATA.match(linhas[i]):
                # coleta TODOS os valores consecutivos apos a data (a linha de
                # total do quadro vem colada, sem data entre as linhas)
                vals: list[str] = []
                j = i + 1
                while j < len(linhas) and MONEY.match(linhas[j]):
                    vals.append(linhas[j])
                    j += 1
                v = [num(x) for x in vals]
                # a linha de posicao tem 7 (sem IOF) ou 8 (com IOF) valores;
                # valida pela consistencia contabil: bruto - IR (- IOF) = liquido
                capturado = None
                for tamanho in (7, 8):
                    if len(v) >= tamanho:
                        bruto, ir = v[3], v[4] or 0.0
                        iof = v[5] or 0.0 if tamanho == 8 else 0.0
                        liquido = v[6] if tamanho == 8 else v[5]
                        if abs(bruto - ir - iof - liquido) < 0.02:
                            capturado = tamanho
                            break
                if capturado:
                    tem_iof = capturado == 8
                    ref = linhas[i]
                    posicao.append(
                        {
                            "fundo": "",  # resolvido depois pelo cruzamento
                            "cnpj": "",
                            "data_referencia": ref,
                            "saldo_liquido_inicial": v[0],
                            "quantidade_cotas": v[1],
                            "cotacao": v[2],
                            "saldo_bruto": v[3],
                            "provisao_ir": v[4],
                            "provisao_iof": v[5] if tem_iof else None,
                            "saldo_liquido": v[6] if tem_iof else v[5],
                            "variacao_nominal": v[7] if tem_iof else v[6],
                        }
                    )
                    if not competencia:
                        competencia = competencia_de(ref)
                    i = j
                    continue
            i += 1
    dados["posicao_fundos"] = posicao
    dados["competencia"] = competencia
    dados["movimentacao_fundos"] = []
    dados["rentabilidade"] = []
    dados["conta_corrente"] = []

    # saldo final da conta corrente = linha "data + 1 valor" (posicao CC)
    for page in doc:
        linhas = [ln.strip() for ln in page.get_text().splitlines() if ln.strip()]
        i = 0
        while i < len(linhas) - 1:
            if DATA.match(linhas[i]) and len(tokens_money(linhas[i + 1 : i + 2])) == 1:
                v = num(linhas[i + 1])
                if v is not None and v < 1_000_000:
                    cc_val = sumario.get("Conta Corrente", [None] * 4)
                    if cc_val and cc_val[3] is not None and abs(v - cc_val[3]) < 0.02:
                        break
                    if not cc_val or cc_val[3] is None:
                        sumario["Conta Corrente"] = [v, v, v, v]
                        total = sumario.get("Total", [None] * 4)
                        fundos = sumario.get("Fundos de Investimento", [None] * 4)
                        if total and total[3] is not None and fundos and fundos[3] is not None:
                            sumario["Total"] = [
                                (fundos[2] or 0) + v if total[2] is None else total[2],
                                (fundos[3] or 0) + v if total[3] is None else total[3],
                                total[2],
                                total[3],
                            ]
            i += 1
    return dados


# ----------------------------------------------------------------------------
# enriquecimento: nomes de fundos, competencias, rendimento, conciliacao
# ----------------------------------------------------------------------------
def resolver_nomes_fundos(meses: dict[str, dict]) -> None:
    """No layout numerico o nome do fundo falta; cruza o saldo liquido com os
    fundos dos PDFs rotulados (o saldo final de um mes e o saldo inicial do
    seguinte, que aparece na coluna 'Saldo Liquido R$ dd/mm/yy')."""
    lookup: dict[float, tuple[str, str]] = {}
    for mes in meses.values():
        if mes["layout"] != "rotulado":
            continue
        for pos in mes["posicao_fundos"]:
            if not pos["fundo"]:
                continue
            par = (pos["fundo"], pos["cnpj"])
            for chave in (pos["saldo_liquido_inicial"], pos["saldo_liquido"]):
                if chave is not None:
                    lookup.setdefault(round(chave, 2), par)
    for mes in meses.values():
        for pos in mes["posicao_fundos"]:
            if not pos["fundo"]:
                candidato = None
                for chave in (pos["saldo_liquido"], pos["saldo_liquido_inicial"]):
                    if chave is not None and round(chave, 2) in lookup:
                        candidato = lookup[round(chave, 2)]
                        break
                fundo, cnpj = candidato or (f"Fundo (saldo liq. {pos['saldo_liquido']})", "")
                pos["fundo"], pos["cnpj"] = fundo, cnpj


def completar_mes(mes: dict) -> dict:
    """Deriva competencia, movimentos externos e rendimento liquido do mes."""
    sumario = mes.get("sumario") or {}
    cc = mes.get("conta_corrente") or []
    movs = mes.get("movimentacao_fundos") or []

    if not mes.get("competencia"):
        datas = [p["data_referencia"] for p in mes["posicao_fundos"] if p["data_referencia"]]
        if datas:
            mes["competencia"] = competencia_de(datas[0])
    competencia = mes.get("competencia", "")

    total = sumario.get("Total", [None] * 4)
    liq_ini = total[1] if total and total[1] is not None else None
    liq_fim = total[3] if total and total[3] is not None else None

    entradas_ext = 0.0
    saidas_ext = 0.0
    resgates_brutos = 0.0
    resgates_liq = 0.0
    aplicacoes = 0.0
    ir_resgates = 0.0
    for m in movs:
        ir_resgates += m["ir"] or 0.0
        if (m["valor_bruto"] or 0) > 0:
            resgates_brutos += m["valor_bruto"]
            resgates_liq += m["valor_liquido"] or 0.0
        else:
            aplicacoes += abs(m["valor_bruto"] or 0.0)
    for linha in cc:
        mov = linha.get("movimentacao")
        if mov is None:
            continue
        desc = (linha["descricao"] or "").upper()
        if "RESGATE" in desc or "APLICAC" in desc:
            continue  # movimento interno (fundos -> conta corrente)
        if mov >= 0:
            entradas_ext += mov
        else:
            saidas_ext += abs(mov)

    rendimento = None
    if liq_ini is not None and liq_fim is not None:
        rendimento = round(liq_fim - liq_ini + saidas_ext - entradas_ext, 2)

    mes["resumo"] = {
        "competencia": competencia,
        "saldo_conta_corrente": (sumario.get("Conta Corrente") or [None] * 4)[3],
        "fundos_saldo_bruto": (sumario.get("Fundos de Investimento") or [None] * 4)[2],
        "fundos_provisao_ir": (sumario.get("Fundos de Investimento") or [None] * 4)[2] is not None
        and round(
            sum((p["provisao_ir"] or 0.0) for p in mes["posicao_fundos"]), 2
        ),
        "fundos_saldo_liquido": (sumario.get("Fundos de Investimento") or [None] * 4)[3],
        "patrimonio_liquido_total": liq_fim,
        "patrimonio_liquido_inicial": liq_ini,
        "aplicacoes_no_mes": round(aplicacoes, 2),
        "resgates_brutos": round(resgates_brutos, 2),
        "resgates_liquidos": round(resgates_liq, 2),
        "ir_sobre_resgates": round(ir_resgates, 2),
        "entradas_externas": round(entradas_ext, 2),
        "saidas_externas": round(saidas_ext, 2),
        "rendimento_liquido_do_mes": rendimento,
    }
    return mes


def conciliar_com_consolidado(mes: dict) -> list[dict]:
    """Cruza entradas/saidas externas da conta BTG com o extrato consolidado."""
    linhas: list[dict] = []
    consolidado: pd.DataFrame | None = None
    if CONSOLIDADO.exists():
        try:
            consolidado = pd.read_csv(CONSOLIDADO, encoding="utf-8-sig")
        except Exception:
            consolidado = None

    competencia = mes.get("competencia", "")
    resumo = mes["resumo"]
    movimentos = [("entrada", resumo["entradas_externas"]), ("saida", resumo["saidas_externas"])]
    for tipo, valor in movimentos:
        if not valor:
            continue
        historico, status = "", "sem lançamento correspondente no consolidado"
        if consolidado is not None and competencia:
            alvo = consolidado[consolidado["competencia"] == competencia].copy()
            if not alvo.empty and "valor" in alvo.columns:
                dif = (alvo["valor"].astype(float) - valor).abs()
                melhor = dif.idxmin()
                if dif.loc[melhor] < 0.01:
                    historico = str(alvo.loc[melhor, "historico"])
                    status = "conciliado"
        linhas.append(
            {
                "competencia": competencia,
                "tipo": tipo,
                "valor": valor,
                "status": status,
                "lancamento_consolidado": historico,
            }
        )
    return linhas


# ----------------------------------------------------------------------------
# leitura dos PDFs
# ----------------------------------------------------------------------------
def parse_pdf(caminho: Path) -> dict:
    import fitz

    doc = fitz.open(caminho)
    texto = "\n".join(page.get_text() for page in doc)
    if "Posição - Portfólio de fundos" in texto:
        dados = parse_rotulado(texto)
    else:
        dados = parse_numerico(doc)
    doc.close()
    return dados


def coletar_pdfs(pdfs: list[Path]) -> list[Path]:
    if pdfs:
        return pdfs
    encontrados = sorted(ROOT.glob("Extrato de Conta Investimento*.pdf"))
    # no ANPEREZ, os PDFs do BTG ficam em `dados_origem/` (pasta ignorada
    # pelo Git) — a pasta antiga do app continua sendo SOMENTE LEITURA.
    pasta_origem = ROOT / "dados_origem"
    if pasta_origem.exists():
        encontrados += sorted(pasta_origem.rglob("Extrato de Conta Investimento*.pdf"))
    return encontrados


# ----------------------------------------------------------------------------
# planilha
# ----------------------------------------------------------------------------
def gravar_xlsx(meses: dict[str, dict], conciliacoes: list[dict]) -> None:
    import openpyxl
    from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
    from openpyxl.utils import get_column_letter

    AZUL_FILL = PatternFill("solid", fgColor=AZUL)
    HEADER_FONT = Font(name="Calibri", bold=True, color="FFFFFF", size=10)
    VERMELHO_FONT = Font(name="Calibri", color=VERMELHO, size=10)
    BORDA = Border(*[Side(style="thin", color="BDBDBD")] * 4)
    ZEBRA_FILL = PatternFill("solid", fgColor=ZEBRA)

    wb = openpyxl.Workbook()
    wb.remove(wb.active)

    def nova_aba(nome: str, colunas: list[str], larguras: list[float], formato_cols: set[int]):
        ws = wb.create_sheet(nome)
        for c, titulo in enumerate(colunas, 1):
            cel = ws.cell(row=1, column=c, value=titulo)
            cel.fill, cel.font, cel.border = AZUL_FILL, HEADER_FONT, BORDA
            cel.alignment = Alignment(horizontal="center", vertical="center", wrap_text=True)
        for c, larg in enumerate(larguras, 1):
            ws.column_dimensions[get_column_letter(c)].width = larg
        ws.freeze_panes = "A2"
        ws._formato_cols = formato_cols
        ws._colunas = len(colunas)
        return ws

    def preencher(ws, registros: list[dict]):
        negativos = []
        for r, reg in enumerate(registros, 2):
            for c, chave in enumerate(reg.keys(), 1):
                valor = reg[chave]
                cel = ws.cell(row=r, column=c, value=valor)
                cel.border = BORDA
                if r % 2 == 0:
                    cel.fill = ZEBRA_FILL
                if c in ws._formato_cols and isinstance(valor, (int, float)):
                    cel.number_format = FMT_VALOR
                if isinstance(valor, (int, float)) and valor < 0:
                    negativos.append(cel)
        for cel in negativos:
            cel.font = VERMELHO_FONT

    # ---- Resumo ----
    ordem = [
        "competencia", "saldo_conta_corrente", "fundos_saldo_bruto", "fundos_provisao_ir",
        "fundos_saldo_liquido", "patrimonio_liquido_total", "patrimonio_liquido_inicial",
        "aplicacoes_no_mes", "resgates_brutos", "resgates_liquidos", "ir_sobre_resgates",
        "entradas_externas", "saidas_externas", "rendimento_liquido_do_mes",
    ]
    rotulos = {
        "competencia": "Competência", "saldo_conta_corrente": "Saldo conta corrente (R$)",
        "fundos_saldo_bruto": "Fundos — saldo bruto (R$)", "fundos_provisao_ir": "Fundos — provisão IR (R$)",
        "fundos_saldo_liquido": "Fundos — saldo líquido (R$)", "patrimonio_liquido_total": "Patrimônio líquido total (R$)",
        "patrimonio_liquido_inicial": "Patrimônio líquido inicial do mês (R$)",
        "aplicacoes_no_mes": "Aplicações no mês (R$)", "resgates_brutos": "Resgates brutos (R$)",
        "resgates_liquidos": "Resgates líquidos (R$)", "ir_sobre_resgates": "IR sobre resgates (R$)",
        "entradas_externas": "Entradas externas (R$)", "saidas_externas": "Saídas externas (R$)",
        "rendimento_liquido_do_mes": "Rendimento líquido do mês (R$)",
    }
    registros = [
        {rotulos[k]: m["resumo"][k] for k in ordem}
        for _, m in sorted(meses.items())
    ]
    ws = nova_aba("Resumo", list(rotulos.values()), [12] + [16] * 13, set(range(2, 15)))
    preencher(ws, registros)

    # ---- Posicao Fundos ----
    reg_pos = []
    for _, m in sorted(meses.items()):
        for p in m["posicao_fundos"]:
            reg_pos.append(
                {
                    "Competência": m["competencia"],
                    "Fundo": p["fundo"],
                    "CNPJ": p["cnpj"],
                    "Data referência": p["data_referencia"],
                    "Quantidade de cotas": p["quantidade_cotas"],
                    "Cotação (R$)": p["cotacao"],
                    "Saldo bruto (R$)": p["saldo_bruto"],
                    "Provisão IR (R$)": p["provisao_ir"],
                    "Saldo líquido (R$)": p["saldo_liquido"],
                    "Variação nominal no mês (R$)": p["variacao_nominal"],
                }
            )
    ws = nova_aba("Posição Fundos", list(reg_pos[0].keys()) if reg_pos else ["-"],
                  [12, 38, 18, 14, 18, 12, 14, 14, 14, 20], {5, 6, 7, 8, 9, 10})
    preencher(ws, reg_pos)

    # ---- Movimentacao Fundos ----
    reg_mov = []
    for _, m in sorted(meses.items()):
        for mv in m["movimentacao_fundos"]:
            reg_mov.append(
                {
                    "Competência": m["competencia"],
                    "Data": mv["data"],
                    "Fundo": mv["fundo"],
                    "Transação": mv["transacao"],
                    "Quantidade de cotas": mv["quantidade_cotas"],
                    "Valor da cota (R$)": mv["valor_cota"],
                    "Valor bruto (R$)": mv["valor_bruto"],
                    "IR (R$)": mv["ir"],
                    "IOF (R$)": mv["iof"],
                    "Valor líquido (R$)": mv["valor_liquido"],
                }
            )
    ws = nova_aba("Movimentação Fundos", list(reg_mov[0].keys()) if reg_mov else ["-"],
                  [12, 11, 38, 34, 18, 14, 14, 10, 10, 14], {5, 6, 7, 8, 9, 10})
    preencher(ws, reg_mov)

    # ---- Conta Corrente ----
    reg_cc = []
    for _, m in sorted(meses.items()):
        for linha in m["conta_corrente"]:
            reg_cc.append(
                {
                    "Competência": m["competencia"],
                    "Data": linha["data"],
                    "Descrição": linha["descricao"],
                    "Movimentação (R$)": linha["movimentacao"],
                    "Saldo (R$)": linha["saldo"],
                }
            )
    ws = nova_aba("Conta Corrente", list(reg_cc[0].keys()) if reg_cc else ["-"],
                  [12, 11, 58, 16, 14], {4, 5})
    preencher(ws, reg_cc)

    # ---- Rentabilidade ----
    reg_rent = []
    for _, m in sorted(meses.items()):
        for r in m["rentabilidade"]:
            reg_rent.append(
                {
                    "Competência": m["competencia"],
                    "Fundo": r["fundo"],
                    "Benchmark": r["benchmark"],
                    "Fundo mês %": r["fundo_mes_pct"],
                    "Benchmark mês %": r["benchmark_mes_pct"],
                    "Fundo ano %": r["fundo_ano_pct"],
                    "Benchmark ano %": r["benchmark_ano_pct"],
                    "Fundo 12 meses %": r["fundo_12m_pct"],
                    "Benchmark 12 meses %": r["benchmark_12m_pct"],
                }
            )
    ws = nova_aba("Rentabilidade", list(reg_rent[0].keys()) if reg_rent else ["-"],
                  [12, 34, 12, 12, 14, 12, 14, 14, 16], set())
    preencher(ws, reg_rent)

    # ---- Conciliacao ----
    reg_conc = [
        {
            "Competência": c["competencia"],
            "Tipo": c["tipo"],
            "Valor (R$)": c["valor"],
            "Status": c["status"],
            "Lançamento no consolidado": c["lancamento_consolidado"],
        }
        for c in conciliacoes
    ]
    ws = nova_aba("Conciliação", list(reg_conc[0].keys()) if reg_conc else ["-"],
                  [12, 10, 14, 44, 60], {3})
    preencher(ws, reg_conc)

    wb.save(ARQUIVO_XLSX)


# ----------------------------------------------------------------------------
# main
# ----------------------------------------------------------------------------
def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--pdfs", nargs="*", type=Path, help="PDFs específicos a processar")
    args = parser.parse_args()

    caminhos = coletar_pdfs(args.pdfs or [])
    if not caminhos and not ARQUIVO_DADOS.exists():
        print("Nenhum PDF 'Extrato de Conta Investimento*.pdf' encontrado e nenhum historico anterior.")
        return 1

    # meses ja processados em execucoes anteriores
    if ARQUIVO_DADOS.exists():
        meses: dict[str, dict] = json.loads(ARQUIVO_DADOS.read_text(encoding="utf-8"))
    else:
        meses = {}

    # layout rotulado sobrescreve numerico na mesma competencia
    novos: dict[str, dict] = {}
    for caminho in caminhos:
        print(f"lendo: {caminho.name}")
        dados = parse_pdf(caminho)
        if not dados.get("competencia"):
            datas = [p["data_referencia"] for p in dados["posicao_fundos"] if p["data_referencia"]]
            dados["competencia"] = competencia_de(datas[0]) if datas else ""
        if not dados["competencia"]:
            print(f"  AVISO: competência não identificada — PDF ignorado")
            continue
        novos[dados["competencia"]] = {"arquivo": caminho.name, **dados}

    for competencia, dados in sorted(novos.items(), key=lambda kv: kv[1]["layout"] == "rotulado"):
        meses[competencia] = dados

    resolver_nomes_fundos(meses)
    for mes in meses.values():
        completar_mes(mes)

    conciliacoes: list[dict] = []
    for competencia in sorted(meses):
        conciliacoes.extend(conciliar_com_consolidado(meses[competencia]))

    ARQUIVO_DADOS.parent.mkdir(exist_ok=True)
    ARQUIVO_DADOS.write_text(json.dumps(meses, ensure_ascii=False, indent=1), encoding="utf-8")
    gravar_xlsx(meses, conciliacoes)

    # ---- validacao no console ----
    print()
    print(f"meses no monitor: {', '.join(sorted(meses))}")
    for competencia in sorted(meses):
        r = meses[competencia]["resumo"]
        print(
            f"  {competencia}: patrimônio líq. R$ {r['patrimonio_liquido_total']:,.2f}"
            f" | conta corrente R$ {r['saldo_conta_corrente']:,.2f}"
            f" | rendimento do mês R$ {r['rendimento_liquido_do_mes']:,.2f}"
            f" | IR resgates R$ {r['ir_sobre_resgates']:,.2f}"
        )
    print()
    for c in conciliacoes:
        print(f"  conciliação {c['competencia']}: {c['tipo']} R$ {c['valor']:,.2f} -> {c['status']}")
        if c["lancamento_consolidado"]:
            print(f"    consolidado: {c['lancamento_consolidado']}")
    print()
    print(f"gravado: {ARQUIVO_XLSX}")
    print(f"gravado: {ARQUIVO_DADOS}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
