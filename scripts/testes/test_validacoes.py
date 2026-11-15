"""FATIA D2 — as validacoes cruzadas.

Dois cenarios: um que FECHA (tudo passa) e um que NAO FECHA (o reprovado
e' identificado com o motivo).
"""

from __future__ import annotations

import copy

from scripts.importador.parsers.balancete import parse_balancete
from scripts.importador.parsers.despesas_locais import parse_despesas_locais
from scripts.importador.texto import para_casamento
from scripts.importador.validacoes import reprovou, validar

NOME_CONTA_CONDOMINIO = "CONTA CONDOMINIO"


def _cenario(amostras):
    balancete = parse_balancete(amostras["balancete"])
    despesas = parse_despesas_locais(amostras["despesas_locais"])
    return balancete, despesas


def test_o_cenario_que_fecha_passa_em_todas_as_validacoes(amostras):
    balancete, despesas = _cenario(amostras)
    resultados = validar(balancete, despesas, NOME_CONTA_CONDOMINIO, None)
    falhas = reprovou(resultados)
    assert not falhas, [r.mensagem for r in falhas]
    assert len(resultados) >= 6


def test_a_soma_dos_fundos_e_conferida_com_o_saldo_final(amostras):
    balancete, despesas = _cenario(amostras)
    resultados = {r.nome: r for r in validar(balancete, despesas, NOME_CONTA_CONDOMINIO, None)}
    v1 = resultados["V1 soma dos fundos = SALDO FINAL"]
    assert v1.passou
    assert v1.valor_encontrado == 74000.00


def test_os_creditos_da_conta_condominio_sao_as_receitas_ordinarias(amostras):
    balancete, despesas = _cenario(amostras)
    resultados = {r.nome: r for r in validar(balancete, despesas, NOME_CONTA_CONDOMINIO, None)}
    assert resultados["V2 creditos da Conta Condominio = receitas ordinarias"].passou
    assert resultados["V3 debitos da Conta Condominio = despesas ordinarias"].passou
    assert resultados["V4 receitas extraordinarias = creditos dos demais fundos"].passou
    assert resultados["V5 despesas extraordinarias = debitos dos demais fundos"].passou
    assert resultados["V6 CAIXA LOCAL = debitos das despesas locais"].passou


def test_um_fundo_fora_do_lugar_reprova(amostras):
    """Se um fundo nao fecha, a competencia e' reprovada COM o motivo."""
    balancete, despesas = _cenario(amostras)
    adulterado = copy.deepcopy(balancete)
    adulterado.resumo_financeiro[0].creditos += 100.00

    resultados = validar(adulterado, despesas, NOME_CONTA_CONDOMINIO, None)
    falhas = reprovou(resultados)
    assert falhas
    assert any("V2" in r.nome for r in falhas)
    assert any("creditos da Conta Condominio" in r.mensagem for r in falhas)


def test_a_linha_saldo_final_fora_do_lugar_reprova(amostras):
    balancete, despesas = _cenario(amostras)
    adulterado = copy.deepcopy(balancete)
    adulterado.saldo_final_balancete = 999999.00

    falhas = reprovou(validar(adulterado, despesas, NOME_CONTA_CONDOMINIO, None))
    assert any(r.nome.startswith("V1") for r in falhas)
    assert any("SALDO FINAL" in r.mensagem for r in falhas)


def test_o_caixa_local_divergente_reprova(amostras):
    balancete, despesas = _cenario(amostras)
    adulterado = copy.deepcopy(despesas)
    adulterado.debitos_despesas = 999.00
    adulterado.debitos_apenas_despesas = 999.00

    falhas = reprovou(validar(balancete, adulterado, NOME_CONTA_CONDOMINIO, None))
    assert any(r.nome.startswith("V6") for r in falhas)
    assert any("CAIXA LOCAL" in r.mensagem for r in falhas)


def test_o_saldo_anterior_diverge_da_competencia_anterior_reprova(amostras):
    balancete, despesas = _cenario(amostras)
    anteriores = {
        para_casamento(linha.descricao): linha.saldo_final
        for linha in balancete.resumo_financeiro
    }
    anteriores[NOME_CONTA_CONDOMINIO] = 1.00  # um valor que nao bate

    falhas = reprovou(validar(balancete, despesas, NOME_CONTA_CONDOMINIO, anteriores))
    assert any(r.nome.startswith("V7") for r in falhas)


def test_o_saldo_anterior_que_bate_nao_reprova(amostras):
    balancete, despesas = _cenario(amostras)
    anteriores = {
        para_casamento(linha.descricao): linha.saldo_anterior
        for linha in balancete.resumo_financeiro
    }
    falhas = reprovou(validar(balancete, despesas, NOME_CONTA_CONDOMINIO, anteriores))
    assert not falhas, [r.mensagem for r in falhas]


def test_sem_a_conta_de_despesas_locais_a_competencia_e_reprovada(amostras):
    balancete, _ = _cenario(amostras)
    falhas = reprovou(validar(balancete, None, NOME_CONTA_CONDOMINIO, None))
    assert any(r.nome.startswith("V6") for r in falhas)
