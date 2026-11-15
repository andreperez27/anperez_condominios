"""FATIA D1 — a identificacao do TIPO pelo conteudo e a competencia pelo periodo."""

from __future__ import annotations

from datetime import date

from scripts.importador.competencia import (
    competencia_de_texto,
    periodo_de_texto,
    validar_mes_cheio,
)
from scripts.importador.identificacao import detectar_competencia, identificar


def test_identifica_o_balancete_pelo_titulo(amostras):
    tipo, _ = identificar(amostras["balancete"])
    assert tipo == "balancete"


def test_identifica_a_conta_de_despesas_locais_pelo_titulo(amostras):
    tipo, _ = identificar(amostras["despesas_locais"])
    assert tipo == "despesas_locais"


def test_identifica_o_extrato_pelo_cabecalho_de_conta_corrente(amostras):
    tipo, _ = identificar(amostras["extrato"])
    assert tipo == "extrato"


def test_identifica_o_extrato_da_aplicacao(amostras):
    tipo, _ = identificar(amostras["extrato_aplicacao"])
    assert tipo == "extrato_aplicacao"


def test_arquivo_desconhecido_nao_e_aceito(tmp_path):
    arquivo = tmp_path / "nota.txt"
    arquivo.write_text("nada a ver aqui", encoding="utf-8")
    tipo, mensagem = identificar(arquivo)
    assert tipo is None
    assert mensagem


def test_o_balancete_nao_tem_o_de_apos_periodo(amostras):
    """O balancete escreve 'Periodo 01/10/2026 ate 31/10/2026' (SEM o 'de:')."""
    import pdfplumber

    with pdfplumber.open(amostras["balancete"]) as pdf:
        texto = pdf.pages[0].extract_text() or ""
    assert "Período de:" not in texto
    assert "Período 01/10/2026" in texto

    periodo = periodo_de_texto(texto)
    assert periodo is not None
    assert periodo.inicio == date(2026, 10, 1)
    assert periodo.fim == date(2026, 10, 31)
    assert periodo.competencia == "2026-10"


def test_a_conta_de_despesas_locais_tem_o_de_apos_periodo(amostras):
    import pdfplumber

    with pdfplumber.open(amostras["despesas_locais"]) as pdf:
        texto = pdf.pages[0].extract_text() or ""
    assert "Período de:" in texto
    periodo = periodo_de_texto(texto)
    assert periodo is not None
    assert periodo.competencia == "2026-10"


def test_a_competencia_vem_do_conteudo_e_nao_do_nome(tmp_path, amostras):
    """O mesmo documento com outro nome continua a mesma competencia."""
    import shutil

    copia = tmp_path / "nome_que_nao_diz_nada.pdf"
    shutil.copy(amostras["balancete"], copia)
    competencia, mensagem = detectar_competencia(copia)
    assert competencia == "2026-10"
    assert not mensagem


def test_periodo_cortado_e_recusado_com_o_motivo():
    periodo = periodo_de_texto("Período 15/10/2026 até 31/10/2026")
    assert periodo is not None
    ok, motivo = validar_mes_cheio(periodo)
    assert not ok
    assert "mes cheio" in motivo


def test_datas_invertidas_sao_recusadas_com_o_motivo():
    periodo = periodo_de_texto("Período 31/10/2026 até 01/10/2026")
    ok, motivo = validar_mes_cheio(periodo)
    assert not ok
    assert "invertido" in motivo


def test_mes_cheio_e_aceito():
    ok, motivo = validar_mes_cheio(periodo_de_texto("Período 01/02/2026 até 28/02/2026"))
    assert ok, motivo


def test_competencia_pelo_rotulo_do_extrato():
    assert competencia_de_texto("COMPETÊNCIA: 10/2026") == "2026-10"
