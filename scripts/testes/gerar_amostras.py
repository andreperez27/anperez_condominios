"""Gerador das AMOSTRAS SINTETICAS usadas pelos testes.

As amostras tem a MESMA ESTRUTURA dos documentos reais (o balancete com 3
paginas, a conta de despesas locais com a pagina 1 e o extrato com o
cabecalho de conta corrente), mas TODOS os valores, nomes e numeros sao
FICTICIOS. As amostras sao geradas em uma pasta temporaria — nunca entram no
repositorio.

    python -m scripts.testes.gerar_amostras <pasta>
"""

from __future__ import annotations

import pathlib
import sys
from pathlib import Path

#: O nome do condominio nas amostras e' FICTICIO (e NAO pode estar no
#: codigo do importador — aqui ele e' so o rotulo do documento de teste).
NOME_CONDOMINIO_AMOSTRA = "CONDOMINIO DE TESTE"

#: As fontes Type1 do reportlab nao encodeiam acento (o PDF saia com "?").
#: As amostras usam uma TrueType quando ha uma disponivel.
FONTES_TRUE_TYPE = (
    r"C:\Windows\Fonts\arial.ttf",
    r"C:\Windows\Fonts\calibri.ttf",
    r"C:\Windows\Fonts\verdana.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
)

_FONTE_REGISTRADA = None


def registrar_fonte() -> str:
    """Registra a primeira TrueType disponivel (ou usa a padrao)."""
    global _FONTE_REGISTRADA
    if _FONTE_REGISTRADA is not None:
        return _FONTE_REGISTRADA
    from reportlab.pdfbase import pdfmetrics
    from reportlab.pdfbase.ttfonts import TTFont

    for caminho in FONTES_TRUE_TYPE:
        if pathlib.Path(caminho).exists():
            try:
                pdfmetrics.registerFont(TTFont("Amostra", caminho))
                _FONTE_REGISTRADA = "Amostra"
                return _FONTE_REGISTRADA
            except Exception:
                continue
    _FONTE_REGISTRADA = "Courier"
    return _FONTE_REGISTRADA

BALANCETE_FUNDOS = [
    # (descricao, saldo anterior, creditos, debitos, saldo final)
    ("CONTA CONDOMINIO", "45.000,00", "18.500,00", "12.300,00", "51.200,00"),
    ("CONTA BENFEITORIAS", "3.000,00", "1.200,00", "800,00", "3.400,00"),
    ("FUNDO DE RESERVA", "12.000,00", "2.500,00", "1.000,00", "13.500,00"),
    ("MANUTENCAO DE PINTURA", "5.000,00", "0,00", "1.500,00", "3.500,00"),
    ("SALAO DE FESTAS", "2.000,00", "600,00", "200,00", "2.400,00"),
]

BALANCETE_RECEITAS_ORDINARIAS = [
    ("COTAS CONDOMINIAIS", "15.000,00"),
    ("CONSUMO DE AGUA", "1.800,00"),
    ("CONSUMO DE GAS", "700,00"),
    ("TAXA DE ADMINISTRACAO", "1.000,00"),
]

#: No documento real as despesas saem com o sinal NEGATIVO.
BALANCETE_DESPESAS_ORDINARIAS = [
    ("DESPESAS COM PESSOAL", "-6.000,00"),
    ("ENCARGOS SOCIAIS", "-1.800,00"),
    ("CONCESSAO DE SERVICOS", "-2.100,00"),
    ("REGUL. DESPESAS ENTRE CONTAS", "-900,00"),
    ("CAIXA LOCAL", "-1.500,00"),
]

BALANCETE_RECEITAS_EXTRAORDINARIAS = [
    ("COTAS DE BENFEITORIAS", "1.200,00"),
    ("COTAS DO FUNDO DE RESERVA", "2.500,00"),
    ("COTAS DO SALAO DE FESTAS", "600,00"),
]

BALANCETE_DESPESAS_EXTRAORDINARIAS = [
    ("MANUTENCAO DE PINTURA", "-1.500,00"),
    ("MATERIAIS P/CONSERV. E MANUT.", "-800,00"),
    ("RESERVA PARA OBRAS", "-1.000,00"),
    ("SERVICOS DO SALAO DE FESTAS", "-200,00"),
]

#: As linhas da conta de despesas locais da amostra. O total dos debitos (R$
#: 1.500,00) e' o mesmo da categoria 'CAIXA LOCAL' do balancete sintetico
#: (a validacao V6 compara os dois).
DESPESAS_LOCAIS_LINHAS = [
    ("12/10/2026", "COMPRA DE MATERIAL DE LIMPEZA", "1.500,00", "0,00"),
    ("20/10/2026", "REMESSA DE NUMERARIO P/ DESPESAS LOCAIS", "0,00", "1.500,00"),
]


def _linha(texto: str, tamanho: int = 9) -> str:
    """Uma linha do PDF (a coluna e' alinhada por pontos, como no original)."""
    return f"{texto:<{tamanho * 4}}"


def gerar_balancete(
    destino: Path,
    competencia: str = "2026-10",
    variacao: str = "",
) -> Path:
    """Um balancete sintetico (3 paginas), no formato do original.

    `variacao` acrescenta uma linha no resumo financeiro: e' o que permite
    gerar um SEGUNDO balancete do mesmo mes com conteudo diferente (o caso
    da 'versao 2' da organizacao).
    """
    from reportlab.lib.pagesizes import A4
    from reportlab.pdfgen import canvas

    ano, mes = competencia.split("-")
    dia_inicio = "01"
    ultimo_dia = "31" if mes in ("01", "03", "05", "07", "08", "10", "12") else "30"
    periodo = f"Período {dia_inicio}/{mes}/{ano} até {ultimo_dia}/{mes}/{ano}"

    destino.parent.mkdir(parents=True, exist_ok=True)
    pdf = canvas.Canvas(str(destino), pagesize=A4)
    largura, altura = A4

    fonte = registrar_fonte()

    def linha(y, texto, tamanho=9):
        pdf.setFont(fonte, tamanho)
        pdf.drawString(40, y, texto)

    # ---------------- pagina 1 ----------------
    y = altura - 60
    linha(y, "Balancete Mensal")
    y -= 16
    linha(y, f"0001 - {NOME_CONDOMINIO_AMOSTRA}")
    y -= 16
    linha(y, periodo)
    y -= 24
    linha(y, "COMPOSIÇÃO DE ARRECADAÇÃO")
    for nome, valor in BALANCETE_RECEITAS_ORDINARIAS[:3]:
        y -= 14
        linha(y, f"{nome:<45}{valor:>15}")
    y -= 14
    linha(y, f"{'TOTAL':<45}{'18.500,00':>15}")
    y -= 24
    linha(y, "RESUMO DE ACORDOS")
    y -= 14
    linha(y, f"{'TOTAL':<45}{'0,00':>15}")
    y -= 24
    linha(y, "COMPOSIÇÃO RECEITAS ORDINÁRIAS")
    for nome, valor in BALANCETE_RECEITAS_ORDINARIAS:
        y -= 14
        linha(y, f"{nome:<45}{valor:>15}")
    y -= 14
    linha(y, f"{'TOTAL':<45}{'18.500,00':>15}")
    y -= 24
    linha(y, "COMPOSIÇÃO DESPESAS ORDINÁRIAS")
    pdf.showPage()

    # ---------------- pagina 2 ----------------
    y = altura - 60
    linha(y, "COMPOSIÇÃO DESPESAS ORDINÁRIAS")
    for nome, valor in BALANCETE_DESPESAS_ORDINARIAS:
        y -= 14
        linha(y, f"{nome:<45}{valor:>15}")
    y -= 14
    linha(y, f"{'TOTAL':<45}{'-12.300,00':>15}")
    y -= 24
    linha(y, "RECEBIMENTO DE CONTAS EXTRAORDINÁRIAS")
    for nome, valor in BALANCETE_RECEITAS_EXTRAORDINARIAS:
        y -= 14
        linha(y, f"{nome:<45}{valor:>15}")
    y -= 14
    linha(y, f"{'TOTAL':<45}{'4.300,00':>15}")
    y -= 24
    linha(y, "DESPESAS DE CONTAS EXTRAORDINÁRIAS")
    for nome, valor in BALANCETE_DESPESAS_EXTRAORDINARIAS:
        y -= 14
        linha(y, f"{nome:<45}{valor:>15}")
    y -= 14
    linha(y, f"{'TOTAL':<45}{'-3.500,00':>15}")
    y -= 24
    linha(y, "RESUMO DE INADIMPLÊNCIA")
    pdf.showPage()

    # ---------------- pagina 3 ----------------
    y = altura - 60
    linha(y, "RESUMO FINANCEIRO")
    y -= 16
    linha(y, f"{'DESCRIÇÃO':<45}{'SALDO ANT.':>14}{'CRÉDITOS':>14}{'DÉBITOS':>14}{'SALDO FINAL':>15}")
    for descricao, anterior, creditos, debitos, saldo in BALANCETE_FUNDOS:
        y -= 14
        linha(y, f"{descricao:<45}{anterior:>14}{creditos:>14}{debitos:>14}{saldo:>15}")
    y -= 16
    linha(y, f"{'SALDO FINAL':<45}{'67.000,00':>14}{'22.800,00':>14}{'15.800,00':>14}{'74.000,00':>15}")
    y -= 24
    linha(y, f"SALDO CAIXA LOCAL EM {ultimo_dia}/{mes}/{ano}")
    y -= 14
    linha(y, f"{'':<45}{'500,00':>14}")
    y -= 24
    linha(y, "SALDO EM CONTAS BANCÁRIAS DO CONDOMÍNIO")
    y -= 14
    linha(y, f"{'BANCO EXEMPLO':<45}{'74.500,00':>14}")
    pdf.showPage()
    pdf.save()
    return destino


def gerar_despesas_locais(destino: Path, competencia: str = "2026-10") -> Path:
    """Uma conta de despesas locais sintetica (a pagina 1, como no original)."""
    from reportlab.lib.pagesizes import A4
    from reportlab.pdfgen import canvas

    ano, mes = competencia.split("-")
    periodo = f"Período de: 01/{mes}/{ano} até 31/{mes}/{ano}"

    destino.parent.mkdir(parents=True, exist_ok=True)
    pdf = canvas.Canvas(str(destino), pagesize=A4)
    largura, altura = A4

    fonte = registrar_fonte()

    def linha(y, texto, tamanho=9):
        pdf.setFont(fonte, tamanho)
        pdf.drawString(40, y, texto)

    y = altura - 60
    linha(y, "Conta Despesas Locais")
    y -= 16
    linha(y, periodo)
    y -= 24
    linha(y, f"{'Data':<12}{'Histórico':<42}{'Débito':>14}{'Crédito':>14}")
    y -= 16
    linha(y, f"{'Saldo Anterior':<54}{'0,00':>14}")
    for data, historico, debito, credito in DESPESAS_LOCAIS_LINHAS:
        y -= 14
        linha(y, f"{data:<12}{historico:<42}{debito:>14}{credito:>14}")
    y -= 16
    linha(y, f"{'Saldo da Conta Despesas Locais':<54}{'0,00':>14}")
    pdf.showPage()
    pdf.save()
    return destino


def gerar_extrato(destino: Path, competencia: str = "2026-10") -> Path:
    """Um extrato sintetico (.xls), no cabecalho do original.

    O formato e' o do arquivo REAL de out/2026: a aba 'contaCorrente', o
    cabecalho 'Conta | Descricao Conta | Data | Historico | Debito | Credito'
    (layout ``extrato_v3``) e o bloco RESUMO no fim (com os totais em
    TEXTO BR — e' assim que o arquivo real vem).
    """
    import xlwt

    ano, mes = competencia.split("-")
    ultimo_dia = "31" if mes in ("01", "03", "05", "07", "08", "10", "12") else "30"
    destino.parent.mkdir(parents=True, exist_ok=True)
    livro = xlwt.Workbook(encoding="utf-8")
    planilha = livro.add_sheet("contaCorrente")

    planilha.write(0, 0, "Conta Corrente")
    planilha.write(0, 1, NOME_CONDOMINIO_AMOSTRA)
    planilha.write(1, 0, "Período")
    planilha.write(1, 1, "DE:")
    planilha.write(1, 2, f"01/{mes}/{ano}")
    planilha.write(1, 3, "ATÉ:")
    planilha.write(1, 4, f"{ultimo_dia}/{mes}/{ano}")
    planilha.write(2, 0, "Conta")
    planilha.write(2, 1, "Descrição Conta")
    planilha.write(2, 2, "Data")
    planilha.write(2, 3, "Histórico")
    planilha.write(2, 4, "Débito")
    planilha.write(2, 5, "Crédito")

    # as linhas do corpo (os valores sao NUMERICOS, como no arquivo real)
    movimentos = [
        ("1002", "COTAS CONDOMINIAIS", f"01/{mes}/{ano}", "RC.UN.000033 RB.53708659 VC.10/10/26", 0.0, 840.24),
        ("1002", "COTAS CONDOMINIAIS", f"02/{mes}/{ano}", "RC.UN.000121 RB.53708693 VC.10/10/26", 0.0, 840.24),
        ("1001", "CONDOMINOS EM ATRASO", f"02/{mes}/{ano}", "RC.ATR.UN.000133 RC.53306754 V.10/09/26", 0.0, 1756.34),
        ("1723", "CAIXA LOCAL", f"10/{mes}/{ano}", "REMESSA DE NUMERARIO P/ DESPESAS LOCAIS", 500.00, 0.0),
    ]
    for indice, (conta, descricao, data, historico, debito, credito) in enumerate(movimentos, start=3):
        planilha.write(indice, 0, conta)
        planilha.write(indice, 1, descricao)
        planilha.write(indice, 2, data)
        planilha.write(indice, 3, historico)
        planilha.write(indice, 4, debito)
        planilha.write(indice, 5, credito)

    # o bloco RESUMO (os totais em TEXTO BR, como no arquivo real)
    total_creditos = 840.24 + 840.24 + 1756.34
    total_debitos = 500.00
    saldo_inicial = 1000.00
    linha = 3 + len(movimentos) + 1
    planilha.write(linha, 0, f"RESUMO - {NOME_CONDOMINIO_AMOSTRA}")
    for offset, (rotulo, valor) in enumerate(
        (
            ("SALDO INICIAL", f"{saldo_inicial:,.2f}".replace(",", "X").replace(".", ",").replace("X", ".")),
            ("DÉBITO TOTAL", f"{total_debitos:,.2f}".replace(",", "X").replace(".", ",").replace("X", ".")),
            ("CRÉDITO TOTAL", f"{total_creditos:,.2f}".replace(",", "X").replace(".", ",").replace("X", ".")),
            ("SALDO FINAL", f"{saldo_inicial + total_creditos - total_debitos:,.2f}".replace(",", "X").replace(".", ",").replace("X", ".")),
        ),
        start=1,
    ):
        planilha.write(linha + offset, 0, rotulo)
        planilha.write(linha + offset, 5, valor)

    livro.save(str(destino))
    return destino


def gerar_extrato_v2(destino: Path, competencia: str = "2026-10") -> Path:
    """Um extrato sintetico no layout v2 (5 colunas, "codigo - DESCRICAO")."""
    import xlwt

    ano, mes = competencia.split("-")
    destino.parent.mkdir(parents=True, exist_ok=True)
    livro = xlwt.Workbook(encoding="utf-8")
    planilha = livro.add_sheet("contaCorrente")

    planilha.write(0, 0, "Conta Corrente")
    planilha.write(0, 1, NOME_CONDOMINIO_AMOSTRA)
    planilha.write(1, 0, "Período")
    planilha.write(1, 1, "DE:")
    planilha.write(1, 2, f"01/{mes}/{ano}")
    planilha.write(1, 3, "ATÉ:")
    planilha.write(1, 4, f"31/{mes}/{ano}")
    planilha.write(2, 0, "Conta")
    planilha.write(2, 1, "Data")
    planilha.write(2, 2, "Histórico")
    planilha.write(2, 3, "Débito")
    planilha.write(2, 4, "Crédito")

    movimentos = [
        ("1002 - COTAS CONDOMINIAIS", f"01/{mes}/{ano}", "RC.UN.000033 RB.53708659 VC.10/10/26", 0.0, 840.24),
        ("1723 - CAIXA LOCAL", f"10/{mes}/{ano}", "REMESSA DE NUMERARIO P/ DESPESAS LOCAIS", 500.00, 0.0),
    ]
    for indice, (conta, data, historico, debito, credito) in enumerate(movimentos, start=3):
        planilha.write(indice, 0, conta)
        planilha.write(indice, 1, data)
        planilha.write(indice, 2, historico)
        planilha.write(indice, 3, debito)
        planilha.write(indice, 4, credito)

    linha = 3 + len(movimentos) + 1
    planilha.write(linha, 0, f"RESUMO - {NOME_CONDOMINIO_AMOSTRA}")
    for offset, (rotulo, valor) in enumerate(
        (
            ("SALDO INICIAL", "1.000,00"),
            ("DÉBITO TOTAL", "500,00"),
            ("CRÉDITO TOTAL", "840,24"),
            ("SALDO FINAL", "1.340,24"),
        ),
        start=1,
    ):
        planilha.write(linha + offset, 0, rotulo)
        planilha.write(linha + offset, 4, valor)

    livro.save(str(destino))
    return destino


def gerar_extrato_aplicacao(destino: Path, competencia: str = "2026-10") -> Path:
    """Um extrato da conta de investimento SINTETICO, no formato do BTG.

    A estrutura e' a do documento real (Sumario, Movimentacao dos fundos,
    Movimentacao da conta corrente com os totais). Os valores sao FICTICIOS
    e fecham as MESMAS equacoes do extrato de verdade:

      * a conta corrente: saldo anterior + creditos - debitos = saldo final
        (1.000 + 7.000 - 3.000 = 5.000);
      * o Sumario: conta corrente + fundos = total
        (1.000 + 9.000 = 10.000 e 5.000 + 7.100 = 12.100);
      * a aplicacao: saldo_anterior + aportes + rendimentos - resgates =
        saldo_final (10.000 + 5.000 + 100 - 3.000 = 12.100).
    """
    from reportlab.lib.pagesizes import A4
    from reportlab.pdfgen import canvas

    ano, mes = competencia.split("-")
    ultimo_dia = "31" if mes in ("01", "03", "05", "07", "08", "10", "12") else "30"
    periodo = f"Período de 01/{mes}/{ano[-2:]} a {ultimo_dia}/{mes}/{ano[-2:]}"
    data_final = f"{ultimo_dia}/{mes}/{ano[-2:]}"

    destino.parent.mkdir(parents=True, exist_ok=True)
    pdf = canvas.Canvas(str(destino), pagesize=A4)
    largura, altura = A4

    fonte = registrar_fonte()

    def linha(y, texto, tamanho=9):
        pdf.setFont(fonte, tamanho)
        pdf.drawString(40, y, texto)

    def cabecalho(y):
        linha(y, "Extrato da Conta Investimento")
        y -= 16
        linha(y, periodo)
        return y

    # ---------------- pagina 1: a capa ----------------
    y = altura - 60
    linha(y, "Extrato da Conta Investimento")
    y -= 16
    linha(y, "Informações detalhadas sobre investimentos")
    y -= 16
    linha(y, NOME_CONDOMINIO_AMOSTRA)
    y -= 16
    linha(y, "Conta investimento 000000001")
    y -= 16
    linha(y, periodo)
    y -= 16
    linha(y, "Emitido em 04/11/26 10:00")
    pdf.showPage()

    # ---------------- pagina 2: o Sumario ----------------
    y = cabecalho(altura - 60)
    y -= 16
    linha(y, "Distribuição da Carteira")
    y -= 14
    linha(y, "CONTA CORRENTE 41,67%")
    y -= 14
    linha(y, "FUNDOS DE INVESTIMENTO 58,33%")
    y -= 20
    linha(y, f"Sumário - Distribuição em {data_final}")
    y -= 14
    linha(
        y,
        "Mercados Saldo Bruto R$ 30/09/26 Saldo Líquido R$ 30/09/26 "
        "Saldo Bruto R$ 31/10/26 Saldo Líquido R$ 31/10/26",
    )
    y -= 14
    linha(y, f"{'Conta Corrente':<25}{'1.000,00':>15}{'1.000,00':>15}{'5.000,00':>15}{'5.000,00':>15}")
    y -= 14
    linha(y, f"{'Fundos de Investimento':<25}{'9.000,00':>15}{'9.000,00':>15}{'7.100,00':>15}{'7.100,00':>15}")
    y -= 14
    linha(y, f"{'Total':<25}{'10.000,00':>15}{'10.000,00':>15}{'12.100,00':>15}{'12.100,00':>15}")
    pdf.showPage()

    # ---------------- pagina 3: os fundos ----------------
    y = cabecalho(altura - 60)
    y -= 16
    linha(y, "Distribuição - Fundos de Investimento")
    y -= 14
    linha(y, "FUNDO DE EXEMPLO FIRF CRPR 100.00%")
    y -= 20
    linha(y, "Fundo de Investimento - Posição - Portfólio de fundos")
    y -= 14
    linha(
        y,
        "Data Referência Saldo Líquido R$ Quantidade de Cotas Cotação Atual R$ "
        "Saldo Bruto R$ Provisão de IR R$ Provisão de IOF R$ Saldo Líquido R$ "
        "Variação Nominal R$",
    )
    y -= 14
    linha(y, f"{data_final} 7.100,00 100,00000000 71,00000000 7.100,00 0,00 - 7.100,00 100,00")
    y -= 14
    linha(y, "Total em fundos 7.100,00 0,00 - 7.100,00 100,00")
    y -= 20
    linha(y, "Fundo de Investimento - Movimentação - Fundo de Exemplo FIRF CrPr")
    y -= 14
    linha(
        y,
        "Data Transação Quantidade de Cotas Valor da Cota R$ Valor Bruto R$ "
        "IR R$ IOF R$ Valor Líquido R$",
    )
    y -= 14
    linha(y, f"02/10/26 RESGATE TOTAL 2.000,00000000 1,00000000 2.000,00 0,00 - 2.000,00")
    y -= 14
    linha(y, "Total de")
    y -= 14
    linha(y, "- - - - -")
    y -= 14
    linha(y, "Aplicações")
    y -= 14
    linha(y, "Total de")
    y -= 14
    linha(y, "2.000,00000000 2.000,00 0,00 - 2.000,00")
    y -= 14
    linha(y, "Resgates")
    pdf.showPage()

    # ---------------- pagina 4: a conta corrente ----------------
    y = cabecalho(altura - 60)
    y -= 16
    linha(y, "Conta corrente - Posição")
    y -= 14
    linha(y, "Data Valor financeiro R$")
    y -= 14
    linha(y, f"{data_final} 5.000,00")
    y -= 20
    linha(y, "Conta corrente - Movimentação")
    y -= 14
    linha(y, "Data Descrição Movimentação R$ Saldo conta investimentos R$")
    y -= 14
    linha(y, f"01/{mes}/{ano[-2:]} Saldo Anterior 1.000,00")
    y -= 14
    linha(y, "03/10/26 000000001 - RESGATE DE COTAS NO FUNDO FUNDO DE EXEMPLO PCO 2.000,00 3.000,00")
    y -= 14
    linha(y, f"05/{mes}/{ano[-2:]} DEPOSITO EM C/C VIA RESERVA - CONDOMINIO DE TESTE 5.000,00 8.000,00")
    y -= 14
    linha(y, f"10/{mes}/{ano[-2:]} DEBITO EM C/C VIA CIP - CONDOMINIO DE TESTE -3.000,00 5.000,00")
    y -= 14
    linha(y, f"{data_final} Saldo Final + Rendimento Provisionado de Saldo Remunerado - 5.000,00")
    y -= 14
    linha(y, "Total de")
    y -= 14
    linha(y, "7.000,00")
    y -= 14
    linha(y, "Créditos")
    y -= 14
    linha(y, "Total de")
    y -= 14
    linha(y, "-3.000,00")
    y -= 14
    linha(y, "Débitos")
    pdf.showPage()
    pdf.save()
    return destino


def gerar_extrato_aplicacao_ilegivel(destino: Path) -> Path:
    """Um PDF de extrato SEM os rotulos (como a emissao vetorizada do BTG).

    So' os numeros saem (o texto do PDF vem desenhado, nao escrito): e' o
    caso que o importador tem de recusar, com o motivo, em vez de chutar
    os valores.
    """
    from reportlab.lib.pagesizes import A4
    from reportlab.pdfgen import canvas

    destino.parent.mkdir(parents=True, exist_ok=True)
    pdf = canvas.Canvas(str(destino), pagesize=A4)
    largura, altura = A4
    fonte = registrar_fonte()

    def linha(y, texto, tamanho=9):
        pdf.setFont(fonte, tamanho)
        pdf.drawString(40, y, texto)

    y = altura - 60
    linha(y, "99,97%")
    y -= 20
    linha(y, "99.511,09 98.507,25 100.593,49 99.400,23")
    y -= 20
    linha(y, "28,58 28,58 28,58 28,58")
    y -= 20
    linha(y, "99.539,67 98.535,83 100.622,07 99.428,81")
    pdf.showPage()
    pdf.save()
    return destino


def gerar_todas(pasta: Path) -> dict[str, Path]:
    """Gera todas as amostras e devolve o mapa tipo -> arquivo."""
    pasta = Path(pasta)
    pasta.mkdir(parents=True, exist_ok=True)
    return {
        "balancete": gerar_balancete(pasta / "balancete_2026-10.pdf"),
        "despesas_locais": gerar_despesas_locais(pasta / "despesas_locais_2026-10.pdf"),
        "extrato": gerar_extrato(pasta / "extrato_2026-10.xls"),
        "extrato_v2": gerar_extrato_v2(pasta / "extrato_v2_2026-10.xls"),
        "extrato_aplicacao": gerar_extrato_aplicacao(pasta / "extrato_aplicacao_2026-10.pdf"),
    }


if __name__ == "__main__":
    destino = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("dados_trabalho/amostras")
    for tipo, caminho in gerar_todas(destino).items():
        print(f"{tipo}: {caminho}")
