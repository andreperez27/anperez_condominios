"""FATIA D2 — os parsers (balancete e conta de despesas locais).

As amostras sao SINTETICAS (geradas por script), com a mesma estrutura dos
documentos reais.
"""

from __future__ import annotations

import pytest

from scripts.importador.parsers.balancete import parse_balancete
from scripts.importador.parsers.despesas_locais import parse_despesas_locais


def test_o_balancete_acha_a_competencia_pelo_periodo(amostras):
    dados = parse_balancete(amostras["balancete"])
    assert dados.competencia == "2026-10"
    assert dados.periodo.inicio.day == 1
    assert dados.periodo.fim.day == 31


def test_o_balancete_traz_o_resumo_financeiro_por_fundo(amostras):
    dados = parse_balancete(amostras["balancete"])
    descricoes = [linha.descricao for linha in dados.resumo_financeiro]
    assert descricoes == [
        "CONTA CONDOMINIO",
        "CONTA BENFEITORIAS",
        "FUNDO DE RESERVA",
        "MANUTENCAO DE PINTURA",
        "SALAO DE FESTAS",
    ]
    conta = dados.resumo_financeiro[0]
    assert conta.saldo_anterior == 45000.00
    assert conta.creditos == 18500.00
    assert conta.debitos == 12300.00  # o documento traz negativo; aqui e' positivo
    assert conta.saldo_final == 51200.00


def test_a_linha_saldo_final_fica_separada_dos_fundos(amostras):
    """O 'SALDO FINAL' e' o TOTAL do balancete — nunca uma linha de fundo."""
    dados = parse_balancete(amostras["balancete"])
    assert dados.saldo_final_balancete == 74000.00
    assert all(
        linha.descricao != "SALDO FINAL" for linha in dados.resumo_financeiro
    )


def test_a_soma_dos_fundos_bate_com_o_saldo_final(amostras):
    dados = parse_balancete(amostras["balancete"])
    soma = round(sum(linha.saldo_final for linha in dados.resumo_financeiro), 2)
    assert soma == dados.saldo_final_balancete


def test_o_balancete_traz_a_composicao_por_secao(amostras):
    dados = parse_balancete(amostras["balancete"])
    assert len(dados.receitas_ordinarias) == 4
    assert len(dados.despesas_ordinarias) == 5
    assert len(dados.receitas_extraordinarias) == 3
    assert len(dados.despesas_extraordinarias) == 4
    # o total impresso no documento
    assert dados.totais_impressos["receitas_ordinarias"] == 18500.00
    assert dados.totais_impressos["despesas_ordinarias"] == -12300.00


def test_o_balancete_traz_a_categoria_caixa_local(amostras):
    dados = parse_balancete(amostras["balancete"])
    caixa = [l for l in dados.despesas_ordinarias if l.categoria == "CAIXA LOCAL"]
    assert len(caixa) == 1
    assert abs(caixa[0].valor) == 1500.00


def test_o_balancete_traz_o_saldo_do_caixa_local(amostras):
    dados = parse_balancete(amostras["balancete"])
    assert dados.saldo_caixa_local == 500.00


def test_a_conta_de_despesas_locais_traz_o_resumo(amostras):
    dados = parse_despesas_locais(amostras["despesas_locais"])
    assert dados.competencia == "2026-10"
    assert dados.saldo_anterior == 0.00
    assert dados.debitos_despesas == 1500.00
    assert dados.creditos_remessas == 1500.00
    assert dados.saldo_final == 0.00


def test_a_conta_de_despesas_locais_fecha(amostras):
    """saldo anterior + creditos - debitos = saldo final."""
    dados = parse_despesas_locais(amostras["despesas_locais"])
    fechamento = (
        (dados.saldo_anterior or 0)
        + (dados.creditos_remessas or 0)
        - (dados.debitos_despesas or 0)
    )
    assert round(fechamento, 2) == round(dados.saldo_final or 0, 2)


def test_a_devolucao_e_separada_das_despesas(tmp_path):
    """Uma devolucao nao e' despesa: o balancete tambem a exclui."""
    from scripts.testes.gerar_amostras import gerar_despesas_locais

    caminho = gerar_despesas_locais(
        tmp_path / "despesas_locais_2026-10.pdf",
        competencia="2026-10",
    )
    dados = parse_despesas_locais(caminho)
    assert dados.debitos_despesas == 1500.00
    assert dados.debitos_nao_despesas == 0.0
    assert dados.debitos_apenas_despesas == 1500.00
