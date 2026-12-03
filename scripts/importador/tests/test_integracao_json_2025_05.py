"""Teste de integração E5.2A: leitura do documento real de 2025-05 (somente leitura).

Verifica que o extrato real é lido, o JSON é gerado com rastreabilidade e
os documentos originais não são modificados.
"""
from __future__ import annotations

from pathlib import Path

import pytest

from scripts.importador.gerar_json import processar_competencia
from scripts.importador.reconhecimento import Referencias

PASTA_ORIGINAL = Path.home() / "Desktop" / "condominio" / "app condominial" / "data" / "renamed"


@pytest.mark.skipif(
    not (PASTA_ORIGINAL / "extrato_condominio_2025-05.xls").exists(),
    reason="documento real não disponível neste ambiente",
)
def test_extrato_2025_05_gera_json_com_rastreabilidade(tmp_path):
    """O extrato real de 2025-05 deve gerar JSON com rastreabilidade completa."""
    referencias = Referencias()
    relatorio = processar_competencia(
        competencia="2025-05",
        pasta_documentos=PASTA_ORIGINAL,
        referencias=referencias,
        pasta_saida=tmp_path,
    )

    # não deve ter erros de leitura
    assert relatorio["erros"] == [], relatorio["erros"]
    # deve ter pelo menos o extrato
    documentos = [d for d in relatorio["documentos"] if d["tipo_documento"] == "extrato"]
    assert len(documentos) == 1
    extrato = documentos[0]
    assert extrato["layout"] in ("extrato_v2", "extrato_v3")
    assert extrato["total_registros"] > 0

    # rastreabilidade: cada registro deve ter hash, arquivo, linha, texto
    for reg in extrato["registros"]:
        assert reg["hash_sha256"], "hash SHA-256 obrigatório"
        assert reg["arquivo_origem"], "arquivo de origem obrigatório"
        assert reg["nome_arquivo"], "nome do arquivo obrigatório"
        assert reg["linha_origem"] is not None, "linha de origem obrigatória"
        assert reg["texto_origem"], "texto original obrigatório"
        assert reg["numero_ocorrencia"] >= 1
        assert reg["competencia"] == "2025-05"
        # status de reconhecimento válido
        assert reg["status_reconhecimento"] in (
            "CONFIRMADO", "PROVAVEL", "DESCONHECIDO", "AMBIGUO"
        )

    # o JSON deve ter sido gravado
    caminho_json = tmp_path / "2025-05.json"
    assert caminho_json.exists()


@pytest.mark.skipif(
    not (PASTA_ORIGINAL / "extrato_condominio_2025-05.xls").exists(),
    reason="documento real não disponível neste ambiente",
)
def test_documentos_originais_nao_sao_modificados(tmp_path):
    """A leitura não deve modificar os documentos originais (hashes estáveis)."""
    import hashlib

    arquivos = [
        "extrato_condominio_2025-05.xls",
        "balancete_2025-05.pdf",
        "despesas_locais_2025-05.pdf",
        "planilha_resumo.xlsx",
    ]
    hashes_antes = {}
    for nome in arquivos:
        caminho = PASTA_ORIGINAL / nome
        if caminho.exists():
            hashes_antes[nome] = hashlib.sha256(caminho.read_bytes()).hexdigest()

    # executa o processamento (somente leitura)
    referencias = Referencias()
    processar_competencia(
        competencia="2025-05",
        pasta_documentos=PASTA_ORIGINAL,
        referencias=referencias,
        pasta_saida=tmp_path,
    )

    # verifica que os hashes não mudaram
    for nome, hash_antes in hashes_antes.items():
        caminho = PASTA_ORIGINAL / nome
        hash_depois = hashlib.sha256(caminho.read_bytes()).hexdigest()
        assert hash_antes == hash_depois, f"{nome} foi modificado!"


@pytest.mark.skipif(
    not (PASTA_ORIGINAL / "extrato_condominio_2025-05.xls").exists(),
    reason="documento real não disponível neste ambiente",
)
def test_idempotencia_da_geracao(tmp_path):
    """Gerar o JSON duas vezes deve produzir o mesmo resultado (idempotência)."""
    referencias = Referencias()
    r1 = processar_competencia(
        competencia="2025-05", pasta_documentos=PASTA_ORIGINAL,
        referencias=referencias, pasta_saida=tmp_path / "a",
    )
    r2 = processar_competencia(
        competencia="2025-05", pasta_documentos=PASTA_ORIGINAL,
        referencias=referencias, pasta_saida=tmp_path / "b",
    )
    assert r1["total_registros"] == r2["total_registros"]
    assert r1["total_confirmado"] == r2["total_confirmado"]
    assert r1["total_desconhecido"] == r2["total_desconhecido"]
