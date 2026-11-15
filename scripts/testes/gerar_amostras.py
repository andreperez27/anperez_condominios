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
    """Um extrato sintetico (.xls), no cabecalho do original."""
    import xlwt

    ano, mes = competencia.split("-")
    destino.parent.mkdir(parents=True, exist_ok=True)
    livro = xlwt.Workbook(encoding="utf-8")
    planilha = livro.add_sheet("contaCorrente")

    planilha.write(0, 0, "Conta Corrente")
    planilha.write(0, 1, NOME_CONDOMINIO_AMOSTRA)
    planilha.write(1, 0, "Período")
    planilha.write(1, 1, f"01/{mes}/{ano}")
    planilha.write(1, 2, f"31/{mes}/{ano}")
    planilha.write(3, 0, "Conta")
    planilha.write(3, 1, "Data")
    planilha.write(3, 2, "Histórico")
    planilha.write(3, 3, "Débito")
    planilha.write(3, 4, "Crédito")
    planilha.write(4, 0, "1001")
    planilha.write(4, 1, f"05/{mes}/{ano}")
    planilha.write(4, 2, "COTAS CONDOMINIAIS")
    planilha.write(4, 4, "150,00")
    livro.save(str(destino))
    return destino


def gerar_extrato_aplicacao(destino: Path, competencia: str = "2026-10") -> Path:
    """Um extrato da conta de investimento (sintetico)."""
    from reportlab.lib.pagesizes import A4
    from reportlab.pdfgen import canvas

    ano, mes = competencia.split("-")
    destino.parent.mkdir(parents=True, exist_ok=True)
    pdf = canvas.Canvas(str(destino), pagesize=A4)
    largura, altura = A4

    fonte = registrar_fonte()

    def linha(y, texto, tamanho=9):
        pdf.setFont(fonte, tamanho)
        pdf.drawString(40, y, texto)

    y = altura - 60
    linha(y, "Extrato Conta de Aplicação")
    y -= 16
    linha(y, f"Período 01/{mes}/{ano} até 31/{mes}/{ano}")
    y -= 24
    linha(y, "SALDO ANTERIOR")
    linha(y, "205,00")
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
        "extrato_aplicacao": gerar_extrato_aplicacao(pasta / "extrato_aplicacao_2026-10.pdf"),
    }


if __name__ == "__main__":
    destino = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("dados_trabalho/amostras")
    for tipo, caminho in gerar_todas(destino).items():
        print(f"{tipo}: {caminho}")
