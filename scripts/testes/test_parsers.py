"""FATIA D2 — os parsers (balancete e conta de despesas locais).

As amostras sao SINTETICAS (geradas por script), com a mesma estrutura dos
documentos reais.
"""

from __future__ import annotations

import pytest

from scripts.importador.parsers.balancete import parse_balancete
from scripts.importador.parsers.despesas_locais import parse_despesas_locais
from scripts.importador.parsers.extrato import (
    ExtratoNaoLidoError,
    parse_extrato,
)
from scripts.importador.parsers.extrato_aplicacao import (
    ExtratoAplicacaoLegivelError,
    parse_extrato_aplicacao,
)
from scripts.importador.validacoes import reprovou, validar_extrato_aplicacao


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


# ===========================================================================
# O EXTRATO DA CONTA CORRENTE (a planilha .xls)
# ===========================================================================


def test_o_extrato_acha_a_competencia_e_o_layout(amostras):
    dados = parse_extrato(amostras["extrato"])
    assert dados.layout == "extrato_v3"
    assert dados.competencia == "2026-10"
    assert dados.periodo.inicio.day == 1
    assert dados.periodo.fim.day == 31


def test_o_extrato_le_o_bloco_resumo(amostras):
    """O RESUMO do proprio arquivo (os totais vem em TEXTO BR)."""
    dados = parse_extrato(amostras["extrato"])
    assert dados.saldo_inicial == 1000.00
    assert dados.debito_total == 500.00
    assert dados.credito_total == 3436.82
    assert dados.saldo_final == 3936.82


def test_o_extrato_fecha_contra_o_proprio_resumo(amostras):
    """O AUTO-TESTE: as somas do corpo batem com o RESUMO do arquivo."""
    dados = parse_extrato(amostras["extrato"])
    assert dados.divergencias == []
    assert dados.fecha


def test_o_extrato_extrai_a_unidade_o_documento_e_o_vencimento(amostras):
    dados = parse_extrato(amostras["extrato"])
    primeira = dados.linhas[0]
    assert primeira.codigo_conta == "1002"
    assert primeira.descricao_conta == "COTAS CONDOMINIAIS"
    assert primeira.unidade_numero == "33"
    assert primeira.documento == "53708659"
    assert primeira.tipo_movimento == "credito"
    assert primeira.valor == 840.24
    # o vencimento vem no historico em dd/mm/aa
    em_atraso = [l for l in dados.linhas if l.codigo_conta == "1001"][0]
    assert em_atraso.unidade_numero == "133"
    assert em_atraso.vencimento is not None
    assert em_atraso.vencimento.strftime("%d/%m/%Y") == "10/09/2026"


def test_o_layout_v2_separa_o_codigo_da_descricao(amostras):
    """No v2 a coluna 0 vem 'codigo - DESCRICAO'."""
    dados = parse_extrato(amostras["extrato_v2"])
    assert dados.layout == "extrato_v2"
    assert dados.linhas[0].codigo_conta == "1002"
    assert dados.linhas[0].descricao_conta == "COTAS CONDOMINIAIS"
    assert dados.divergencias == []


def test_uma_planilha_sem_cabecalho_e_recusada(tmp_path):
    """Uma planilha qualquer vira pendencia — nunca e' processada as cegas."""
    import xlwt

    caminho = tmp_path / "qualquer.xls"
    livro = xlwt.Workbook(encoding="utf-8")
    planilha = livro.add_sheet("qualquer")
    planilha.write(0, 0, "isto nao e' um extrato")
    livro.save(str(caminho))

    with pytest.raises(ExtratoNaoLidoError):
        parse_extrato(caminho)


def test_o_extrato_divergente_do_resumo_e_apontado(tmp_path):
    """Se o corpo nao fecha com o RESUMO, a divergencia e' apontada."""
    import xlwt

    caminho = tmp_path / "divergente.xls"
    livro = xlwt.Workbook(encoding="utf-8")
    planilha = livro.add_sheet("contaCorrente")
    planilha.write(0, 0, "Conta Corrente")
    planilha.write(1, 0, "Período")
    planilha.write(1, 2, "01/10/2026")
    planilha.write(1, 4, "31/10/2026")
    for coluna, titulo in enumerate(
        ("Conta", "Descrição Conta", "Data", "Histórico", "Débito", "Crédito")
    ):
        planilha.write(2, coluna, titulo)
    planilha.write(3, 0, "1002")
    planilha.write(3, 1, "COTAS CONDOMINIAIS")
    planilha.write(3, 2, "01/10/2026")
    planilha.write(3, 3, "RC.UN.000033 RB.53708659 VC.10/10/26")
    planilha.write(3, 4, 0.0)
    planilha.write(3, 5, 100.00)
    planilha.write(5, 0, "RESUMO - CONDOMINIO DE TESTE")
    planilha.write(6, 0, "SALDO INICIAL")
    planilha.write(6, 5, "1.000,00")
    planilha.write(7, 0, "DÉBITO TOTAL")
    planilha.write(7, 5, "0,00")
    planilha.write(8, 0, "CRÉDITO TOTAL")
    planilha.write(8, 5, "900,00")  # <- o corpo diz 100,00
    planilha.write(9, 0, "SALDO FINAL")
    planilha.write(9, 5, "1.000,00")
    livro.save(str(caminho))

    dados = parse_extrato(caminho)
    assert not dados.fecha
    assert any("CREDITO TOTAL" in d for d in dados.divergencias)


# ===========================================================================
# O EXTRATO DA CONTA DE INVESTIMENTO (o BTG)
# ===========================================================================


def test_o_extrato_btg_acha_a_competencia_pelo_periodo(amostras):
    """O BTG escreve 'Periodo de 01/10/26 a 31/10/26' (ano de 2 digitos)."""
    dados = parse_extrato_aplicacao(amostras["extrato_aplicacao"])
    assert dados.competencia == "2026-10"
    assert dados.periodo.inicio.day == 1
    assert dados.periodo.fim.day == 31


def test_o_extrato_btg_traz_o_sumario(amostras):
    dados = parse_extrato_aplicacao(amostras["extrato_aplicacao"])
    assert dados.saldo_anterior == 10000.00
    assert dados.saldo_final == 12100.00
    assert dados.saldo_conta_corrente_anterior == 1000.00
    assert dados.saldo_conta_corrente_final == 5000.00
    assert dados.saldo_fundos_anterior == 9000.00
    assert dados.saldo_fundos_final == 7100.00


def test_o_extrato_btg_separa_o_que_entra_e_o_que_sai(amostras):
    """O resgate INTERNO (fundo -> conta corrente) nao e' aporte."""
    dados = parse_extrato_aplicacao(amostras["extrato_aplicacao"])
    assert dados.creditos_conta_corrente == 7000.00
    assert dados.debitos_conta_corrente == -3000.00
    assert dados.resgates_internos == 2000.00
    assert dados.aplicacoes_internas == 0.0
    assert dados.rendimentos == 100.00
    # 7.000 de creditos - 2.000 de resgate interno = 5.000 de aporte
    assert dados.aportes == 5000.00
    assert dados.resgates == 3000.00


def test_a_equacao_da_aplicacao_fecha(amostras):
    """saldo_anterior + aportes + rendimentos - resgates - impostos = saldo_final."""
    dados = parse_extrato_aplicacao(amostras["extrato_aplicacao"])
    equacao = (
        (dados.saldo_anterior or 0)
        + (dados.aportes or 0)
        + (dados.rendimentos or 0)
        - (dados.resgates or 0)
        - (dados.impostos_tarifas or 0)
    )
    assert round(equacao, 2) == round(dados.saldo_final or 0, 2)


def test_as_validacoes_do_extrato_btg_passam(amostras):
    """Nenhuma das validacoes cruzadas do documento pode reprovar."""
    dados = parse_extrato_aplicacao(amostras["extrato_aplicacao"])
    resultados = validar_extrato_aplicacao(dados)
    assert reprovou(resultados) == []


def test_um_pdf_sem_texto_legivel_e_recusado(extrato_ilegivel):
    """O PDF vetorizado (so numeros) e' RECUSADO — nunca se chuta valor."""
    with pytest.raises(ExtratoAplicacaoLegivelError) as erro:
        parse_extrato_aplicacao(extrato_ilegivel)
    assert "nova emissao" in str(erro.value).lower()


def test_o_pendentes_recusa_o_pdf_ilegivel(extrato_ilegivel):
    """No comando `pendentes`, o PDF ilegivel vira 'recusado' com o motivo."""
    from scripts.importador.pendentes import _ler_extrato_aplicacao

    situacao, mensagem = _ler_extrato_aplicacao(
        "postgresql://inexistente",  # o banco nem e' tocado: a recusa vem antes
        "11111111-1111-1111-1111-111111111111",
        {"id": "fonte-1"},
        extrato_ilegivel,
        "2026-10",
    )
    assert situacao == "recusado"
    assert "nova emissao" in mensagem.lower()
