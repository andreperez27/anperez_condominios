"""Testes da E5.2A: motor de reconhecimento com niveis de confiança (somente leitura).

Cobre:
  - codigo exato cadastrado (CONFIRMADO / PROVAVEL)
  - alias exato (CONFIRMADO)
  - prefixo do codigo -> fundo (PROVAVEL, heurística)
  - codigo desconhecido (DESCONHECIDO, nao bloqueia)
  - ambiguidade CONSUMO DE AGUA (AMBIGUO, teste obrigatório)
  - nao converte PROVAVEL/DESCONHECIDO/AMBIGUO em CONFIRMADO automaticamente
"""
from __future__ import annotations

import pytest

from scripts.importador.reconhecimento import (
    ReferenciaAlias,
    ReferenciaContaOrigem,
    ReferenciaFundo,
    ReferenciaRubrica,
    Referencias,
    reconhecer_lancamento,
    classificar_ambiguidade_consumo_agua,
)


def _referencias_basicas() -> Referencias:
    """Referências mínimas para teste (dados fictícios, sem dados reais do condomínio)."""
    refs = Referencias()
    # fundos
    refs.fundos["f-cc"] = ReferenciaFundo(
        id="f-cc", codigo="CC", nome="Conta Condomínio", natureza="principal", prefixo_conta="1"
    )
    refs.fundos["f-benf"] = ReferenciaFundo(
        id="f-benf", codigo="BENF", nome="Conta Benfeitorias", natureza="fundo", prefixo_conta="2"
    )
    refs.fundos_por_codigo["CC"] = refs.fundos["f-cc"]
    refs.fundos_por_codigo["BENF"] = refs.fundos["f-benf"]
    refs.fundos_por_prefixo["1"] = refs.fundos["f-cc"]
    refs.fundos_por_prefixo["2"] = refs.fundos["f-benf"]
    # rubrica
    refs.rubricas["r-cota"] = ReferenciaRubrica(
        id="r-cota", codigo="COTA_CONDOMINIAL", nome="Cotas condominais",
        natureza="receita", fundo_padrao_id="f-cc",
    )
    # conta de origem cadastrada (confirmada)
    refs.contas_origem["1002"] = ReferenciaContaOrigem(
        codigo="1002", descricao_origem="COTAS CONDOMINIAIS",
        fundo_id="f-cc", fundo_codigo="CC",
        rubrica_id="r-cota", rubrica_codigo="COTA_CONDOMINIAL",
        status="confirmada",
    )
    # conta de origem sugerida (não confirmada)
    refs.contas_origem["1001"] = ReferenciaContaOrigem(
        codigo="1001", descricao_origem="CONDOMINOS EM ATRASO",
        fundo_id="f-cc", fundo_codigo="CC",
        rubrica_id=None, rubrica_codigo=None,
        status="sugerida",
    )
    # alias exato (armazenado como lista, como o dicionário espera)
    refs.aliases[("COTAS CONDOMINIAIS", None)] = [
        ReferenciaAlias(
            fonte="extrato", alias="COTAS CONDOMINIAIS", contexto=None,
            rubrica_id="r-cota", rubrica_codigo="COTA_CONDOMINIAL", prioridade=1,
        )
    ]
    return refs


def test_codigo_exato_confirmado_gera_confirmado():
    """Código exato cadastrado (confirmado) -> CONFIRMADO."""
    refs = _referencias_basicas()
    r = reconhecer_lancamento(
        codigo_conta="1002", descricao_conta="COTAS CONDOMINIAIS",
        historico="RB.47895370 VC.15/05/25", valor=799.63, tipo_movimento="credito",
        referencias=refs,
    )
    assert r["status_reconhecimento"] == "CONFIRMADO"
    assert r["confianca"] == 1.0
    assert r["fundo_codigo"] == "CC"
    assert r["rubrica_codigo"] == "COTA_CONDOMINIAL"


def test_codigo_exato_sugerido_gera_provavel():
    """Código exato cadastrado mas status 'sugerida' -> PROVAVEL (não CONFIRMADO)."""
    refs = _referencias_basicas()
    r = reconhecer_lancamento(
        codigo_conta="1001", descricao_conta="CONDOMINOS EM ATRASO",
        historico="RC.UN.000133", valor=1427.87, tipo_movimento="credito",
        referencias=refs,
    )
    assert r["status_reconhecimento"] == "PROVAVEL"
    assert r["confianca"] == 0.8
    assert any("sugerida" in a for a in r["alertas"])


def test_nao_converte_provavel_em_confirmado():
    """O motor nunca converte PROVAVEL em CONFIRMADO automaticamente."""
    refs = _referencias_basicas()
    r = reconhecer_lancamento(
        codigo_conta="1001", descricao_conta="CONDOMINOS EM ATRASO",
        historico="RC.UN.000133", valor=1427.87, tipo_movimento="credito",
        referencias=refs,
    )
    assert r["status_reconhecimento"] != "CONFIRMADO"
    assert r["status_reconhecimento"] == "PROVAVEL"


def test_codigo_desconhecido_nao_bloqueia():
    """Código desconhecido -> DESCONHECIDO, mas o lançamento continua processado."""
    refs = _referencias_basicas()
    r = reconhecer_lancamento(
        codigo_conta="99999", descricao_conta="DESCONHECIDA",
        historico="alguma coisa", valor=100.0, tipo_movimento="debito",
        referencias=refs,
    )
    assert r["status_reconhecimento"] == "DESCONHECIDO"
    assert r["confianca"] == 0.0
    assert r["fundo_id"] is None
    assert r["rubrica_id"] is None
    # não há erro que impeça o processamento: o registro existe com alerta


def test_prefixo_codigo_gera_provavel():
    """Prefixo do código -> fundo como heurística (PROVAVEL)."""
    refs = _referencias_basicas()
    # código 2002 (prefixo 2 -> BENF) não cadastrado em contas_origem
    r = reconhecer_lancamento(
        codigo_conta="2002", descricao_conta="COTAS BENFEITORIAS",
        historico="alguma coisa", valor=500.0, tipo_movimento="credito",
        referencias=refs,
    )
    assert r["status_reconhecimento"] == "PROVAVEL"
    assert r["fundo_codigo"] == "BENF"  # inferido pelo prefixo '2'
    assert any("heurística" in a for a in r["alertas"])


def test_ambiguidade_consumo_agua_nao_resolvida_automaticamente():
    """CONSUMO DE ÁGUA sem código cadastrado -> AMBIGUO (teste obrigatório)."""
    refs = _referencias_basicas()
    r = classificar_ambiguidade_consumo_agua(
        codigo_conta="", tipo_movimento="credito", referencias=refs,
    )
    assert r["status_reconhecimento"] == "AMBIGUO"
    assert r["confianca"] == 0.4
    assert any("ambíguo" in a.lower() or "ambiguo" in a.lower() for a in r["alertas"])


def test_ambiguidade_consumo_agua_codigo_cadastrado_gera_confirmado():
    """CONSUMO DE ÁGUA com código cadastrado (1052 receita) -> CONFIRMADO."""
    refs = _referencias_basicas()
    # cadastrar conta 1052 como receita de agua
    refs.contas_origem["1052"] = ReferenciaContaOrigem(
        codigo="1052", descricao_origem="CONSUMO DE AGUA",
        fundo_id="f-cc", fundo_codigo="CC",
        rubrica_id="r-cota", rubrica_codigo="COTA_CONDOMINIAL",
        status="confirmada",
    )
    r = classificar_ambiguidade_consumo_agua(
        codigo_conta="1052", tipo_movimento="credito", referencias=refs,
    )
    assert r["status_reconhecimento"] == "CONFIRMADO"
    assert r["confianca"] == 1.0


def test_alias_exato_gera_confirmado():
    """Alias exato da descrição -> CONFIRMADO."""
    refs = _referencias_basicas()
    r = reconhecer_lancamento(
        codigo_conta="", descricao_conta="COTAS CONDOMINIAIS",
        historico="", valor=799.63, tipo_movimento="credito",
        referencias=refs,
    )
    assert r["status_reconhecimento"] == "CONFIRMADO"
    assert r["rubrica_codigo"] == "COTA_CONDOMINIAL"


def test_registro_com_status_desconhecido_continua_valido():
    """Um registro DESCONHECIDO continua tendo todos os campos preenchidos (não bloqueia)."""
    refs = _referencias_basicas()
    r = reconhecer_lancamento(
        codigo_conta="99999", descricao_conta="X",
        historico="y", valor=1.0, tipo_movimento="debito",
        referencias=refs,
    )
    assert r["status_reconhecimento"] == "DESCONHECIDO"
    assert isinstance(r["alertas"], list)
    assert len(r["alertas"]) >= 1
