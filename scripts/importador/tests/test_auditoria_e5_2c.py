"""Testes da E5.2C: auditoria do pacote 2025-05 (somente leitura)."""
from __future__ import annotations

import json
from pathlib import Path

import pytest

from scripts.importador.config import PASTA_DADOS_TRABALHO

PASTA = PASTA_DADOS_TRABALHO / "json" / "2025-05"


@pytest.fixture(scope="module")
def auditoria() -> dict:
    caminho = PASTA / "auditoria_e5_2c.json"
    if not caminho.exists():
        pytest.skip("auditoria nao executada neste ambiente")
    return json.loads(caminho.read_text(encoding="utf-8"))


def test_575_lancamentos_integros(auditoria):
    l = auditoria["lancamentos"]
    assert l["total"] == 575
    assert l["registros_incompletos"] == 0
    assert l["valores_invalidos"] == 0
    assert l["datas_fora_da_competencia"] == 0
    assert l["identificadores_supabase_presentes"] == 0
    assert l["soma_debitos"] == 97651.34
    assert l["soma_creditos"] == 101952.9


def test_510_provaveis_justificaveis(auditoria):
    p = auditoria["provaveis"]
    assert p["total"] == 510
    assert set(p["por_regra"].keys()) <= {
        "codigo_exato_status_sugerida", "prefixo_heuristica", "alias", "outra"
    }
    # nenhum caso "poderia confirmar" (todos os codigos tem status sugerida ou nao cadastrado)
    assert len(p["casos_que_poderiam_ser_confirmado"]) == 0


def test_11_registros_adicionais_identificados(auditoria):
    c = auditoria["consolidado"]
    assert c["total_declarado"] == 586
    assert c["registros_adicionais"] == 11
    assert c["origem_dos_adicionais"] == {
        "extrato": 575, "balancete": 4, "caixa_local": 1, "planilha_resumo": 6
    }
    # consolidado_duplica_extrato=False significa que o pacote NAO duplica o extrato
    assert c["consolidado_duplica_extrato"] is False


def test_duplicidades_sem_exclusao(auditoria):
    d = auditoria["duplicidades_transferencias"]
    assert d["comparador_de_tuplas_implementado"] is True
    assert d["registros_excluidos"] == 0


def test_transferencias_candidatos_fortes(auditoria):
    d = auditoria["duplicidades_transferencias"]
    assert d["transferencias_candidatos_analisados"] == 3
    for t in d["transferencias"]:
        assert len(t["historicos_exatos_em_ambas_as_pernas"]) >= 1
        assert "CANDIDATO FORTE" in t["situacao"]


def test_benfeitorias_nao_associada_definitivamente(auditoria):
    b = auditoria["benfeitorias"]
    assert b["nome_balancete"] == "CONTA BENFEITORIAS"
    assert b["nome_planilha_resumo"] == "BENFEITORIAS"
    assert b["diferenca_creditos"] == 0.0
    assert b["associacao_definitiva_criada"] is False


def test_conciliacao_e_integridade(auditoria):
    c = auditoria["conciliacao"]
    assert c["todas_ok"] is True
    assert c["divergencias_por_fundo"] == []
    i = auditoria["integridade"]
    assert i["originaes_intactos"] is True
    assert i["consistencia_individuo_consolidado"] is True
    assert i["registros_artificiais"] == 0
