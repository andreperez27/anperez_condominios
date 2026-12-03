"""Testes da E5.2A: estrutura JSON com rastreabilidade (somente leitura).

Nenhum documento original é modificado. Nenhuma escrita no Supabase.
"""
from __future__ import annotations

from datetime import date
from pathlib import Path

import pytest

from scripts.importador.estrutura_json import (
    RegistroExtraido,
    novo_registro,
    status_para_confianca,
)


def test_novo_registro_preenche_rastreabilidade():
    """O registro novo deve ter todos os campos de rastreabilidade preenchidos."""
    reg = novo_registro(
        competencia="2025-05",
        arquivo_origem="dados_trabalho/documentos/2025-05/extrato_condominio_2025-05.xls",
        nome_arquivo="extrato_condominio_2025-05.xls",
        hash_sha256="abc123",
        tipo_documento="extrato",
        layout="extrato_v3",
        linha_origem=5,
        pagina=1,
        texto_origem="1002 | COTAS CONDOMINIAIS | 06/05/2025 | RC.UN.000041 RB.47895370 VC.15/05/25 | 0.0 | 799.63",
        numero_ocorrencia=1,
    )
    assert reg.competencia == "2025-05"
    assert reg.arquivo_origem.endswith("extrato_condominio_2025-05.xls")
    assert reg.nome_arquivo == "extrato_condominio_2025-05.xls"
    assert reg.hash_sha256 == "abc123"
    assert reg.linha_origem == 5
    assert reg.pagina == 1
    assert reg.texto_origem.startswith("1002 |")
    assert reg.numero_ocorrencia == 1
    # identificador do Supabase nao preenchido nesta fase
    assert reg.fundo_id is None
    assert reg.rubrica_id is None


def test_para_dict_serializa_datas_em_iso():
    """O dicionário serializável deve converter datas para ISO."""
    reg = RegistroExtraido(
        competencia="2025-05",
        data=date(2025, 5, 6),
        codigo_conta="1002",
        descricao_conta="COTAS CONDOMINIAIS",
        historico="RC.UN.000041",
        valor=799.63,
        tipo_movimento="credito",
    )
    d = reg.para_dict()
    assert d["data"] == "2025-05-06"
    assert d["vencimento"] is None
    assert d["valor"] == 799.63


def test_status_para_confianca():
    """O mapeamento de status para confiança deve ser consistente."""
    assert status_para_confianca("CONFIRMADO") == 1.0
    assert status_para_confianca("PROVAVEL") == 0.7
    assert status_para_confianca("AMBIGUO") == 0.4
    assert status_para_confianca("DESCONHECIDO") == 0.0
    assert status_para_confianca("INEXISTENTE") is None


def test_registro_preserva_texto_original():
    """O texto original deve ser preservado para conferência sem reabrir o arquivo."""
    texto = "1001 - CONDOMINOS EM ATRASO | 02/05/2025 | RC.ATR.UN.000133 RC.47535278 V.10/04/25 | 0.0 | 1427.87"
    reg = novo_registro(
        competencia="2025-05",
        arquivo_origem="x.xls",
        nome_arquivo="x.xls",
        hash_sha256="h",
        tipo_documento="extrato",
        layout="extrato_v2",
        texto_origem=texto,
    )
    assert reg.texto_origem == texto
    d = reg.para_dict()
    assert d["texto_origem"] == texto


def test_hash_sha256_eh_deterministico():
    """O hash SHA-256 de um arquivo deve ser sempre o mesmo (idempotencia)."""
    from scripts.importador.estrutura_json import calcular_hash_sha256

    # usar um arquivo que existe no repositorio
    caminho = Path("scripts/importador/estrutura_json.py")
    h1 = calcular_hash_sha256(caminho)
    h2 = calcular_hash_sha256(caminho)
    assert h1 == h2
    assert len(h1) == 64  # SHA-256 = 64 hex


def test_registro_nao_tem_id_supabase():
    """O registro intermediário NÃO deve ter id do Supabase (somente etapa posterior)."""
    reg = RegistroExtraido(
        competencia="2025-05",
        data=None,
        codigo_conta="1002",
        descricao_conta="COTAS CONDOMINIAIS",
        historico="RC.UN.000041",
        valor=799.63,
        tipo_movimento="credito",
    )
    assert reg.fundo_id is None
    assert reg.rubrica_id is None
    # o modelo intermediário não tem unidade_id (apenas unidade_numero)
    assert reg.unidade_numero is None
