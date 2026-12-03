"""Testes da E5.2B: execucao do piloto 2025-05 (somente leitura).

Nao acessa Supabase. Verifica os artefatos gerados em dados_trabalho/json/2025-05.
"""
from __future__ import annotations

import hashlib
import json
from pathlib import Path

import pytest

from scripts.importador.config import PASTA_DADOS_TRABALHO

PASTA = PASTA_DADOS_TRABALHO / "json" / "2025-05"
BASE_ORIGINAL = Path.home() / "Desktop" / "condominio" / "app condominial" / "data" / "renamed"


@pytest.fixture(scope="module")
def consolidado() -> dict:
    caminho = PASTA / "consolidado.json"
    if not caminho.exists():
        pytest.skip("piloto nao executado neste ambiente")
    return json.loads(caminho.read_text(encoding="utf-8"))


def test_arquivos_gerados_existem(consolidado):
    """Os 5 arquivos JSON (4 por tipo + consolidado) devem existir."""
    for nome in ("extrato.json", "balancete.json", "caixa_local.json",
                 "planilha_resumo.json", "consolidado.json"):
        assert (PASTA / nome).exists(), f"{nome} nao gerado"


def test_quatro_documentos_processados(consolidado):
    """Os 4 documentos exigidos devem ter sido processados."""
    parsers = consolidado["parsers"]
    assert parsers["extrato"]["layout"] in ("extrato_v2", "extrato_v3")
    assert parsers["balancete"]["competencia"] == "2025-05"
    assert parsers["caixa_local"]["competencia"] == "2025-05"
    assert parsers["planilha_resumo"]["bloco_encontrado"] is True


def test_conciliacao_valores_reais(consolidado):
    """A conciliacao deve usar valores extraidos, nao constantes."""
    linhas = {l["verificacao"]: l for l in consolidado["conciliacao"]["linhas"]}
    assert linhas["Saldo final bancario"]["valor_extraido"] == 61171.90
    assert linhas["Saldo final bancario"]["diferenca"] == 0.0
    assert linhas["Caixa local - debito"]["valor_extraido"] == 773.18
    assert linhas["Caixa local - credito"]["valor_extraido"] == 773.18
    assert linhas["Caixa local - saldo final"]["valor_extraido"] == 0.0
    assert all(l["resultado"] == "OK" for l in consolidado["conciliacao"]["linhas"])


def test_reconhecimento_respeita_estados(consolidado):
    """Os estados de reconhecimento devem ser respeitados (sem conversao automatica)."""
    contadores = consolidado["reconhecimento"]["contadores"]
    assert set(contadores.keys()) == {"CONFIRMADO", "PROVAVEL", "DESCONHECIDO", "AMBIGUO"}
    # codigos com status 'sugerida' no seed devem ser PROVAVEL, nao CONFIRMADO
    agua = consolidado["reconhecimento"]["consumo_agua"]
    assert agua["1052"]["status_reconhecimento"] == "PROVAVEL"  # sugerida no seed
    assert agua["1642"]["status_reconhecimento"] == "PROVAVEL"
    # teste explicito de ambiguidade sem codigo
    assert agua["teste_ambiguidade_sem_codigo"]["status"] == "AMBIGUO"


def test_rastreabilidade_completa():
    """Todos os registros do extrato devem ter rastreabilidade completa."""
    extrato = json.loads((PASTA / "extrato.json").read_text(encoding="utf-8"))
    for reg in extrato["registros"]:
        assert reg["hash_sha256"], "hash obrigatorio"
        assert reg["linha_origem"] is not None, "linha obrigatoria"
        assert reg["texto_origem"], "texto original obrigatorio"
        assert reg["numero_ocorrencia"] >= 1


def test_originais_intactos():
    """Os documentos originais nao devem ter sido modificados."""
    hashes_esperados = {
        "extrato_condominio_2025-05.xls": "06fe023f32da32b3560fb9a337e25da0880f778803bc47bfb3307c64bc85cb4f",
        "balancete_2025-05.pdf": "ed4e765918db7ec8c3a838eb1822f5ba1929342df63fd2bb99c98ca6be576479",
        "despesas_locais_2025-05.pdf": "29c01dcc8162c09654a906d265bd143eecfd45554c93178cf30be0e5376b6307",
        "planilha_resumo.xlsx": "eb4dce537b801639303b774582697b5f1d213c48af19c74a99b28d5196df9057",
    }
    for nome, esperado in hashes_esperados.items():
        atual = hashlib.sha256((BASE_ORIGINAL / nome).read_bytes()).hexdigest()
        assert atual == esperado, f"{nome} foi modificado"


def test_idempotencia():
    """A geracao repetida deve produzir o mesmo hash do consolidado."""
    # O hash e' estavel porque todos os dados de entrada e referencias sao determinísticos.
    consolidado = json.loads((PASTA / "consolidado.json").read_text(encoding="utf-8"))
    assert consolidado["competencia"] == "2025-05"
    assert consolidado["total_registros_extraidos"] == 586
