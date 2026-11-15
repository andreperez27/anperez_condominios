"""FATIA D1 — a organizacao dos documentos (nome padronizado, duplicata e
versao 2)."""

from __future__ import annotations

import shutil
from pathlib import Path

from scripts.importador.identificacao import detectar_competencia, identificar
from scripts.importador.modelos import DocumentoIdentificado
from scripts.importador.organizacao import (
    calcular_hash_sha256,
    nome_padronizado,
    organizar,
    procurar_duplicata,
)


def _documento(arquivo: Path) -> DocumentoIdentificado:
    tipo, _ = identificar(arquivo)
    competencia, _ = detectar_competencia(arquivo)
    return DocumentoIdentificado(
        caminho_origem=str(arquivo),
        nome_original=arquivo.name,
        extensao=arquivo.suffix.lower(),
        tipo=tipo,
        competencia=competencia,
        hash_sha256=calcular_hash_sha256(arquivo),
        situacao="identificado",
    )


def test_o_nome_padronizado_tem_tipo_e_competencia():
    assert nome_padronizado("balancete", "2026-10", ".pdf") == "balancete_2026-10.pdf"
    assert nome_padronizado("extrato", "2026-10", ".xls") == "extrato_2026-10.xls"
    assert (
        nome_padronizado("despesas_locais", "2026-10", ".pdf")
        == "despesas_locais_2026-10.pdf"
    )
    assert (
        nome_padronizado("extrato_aplicacao", "2026-10", ".pdf")
        == "extrato_aplicacao_2026-10.pdf"
    )


def test_organiza_na_pasta_da_competencia(tmp_path, amostras):
    origem = tmp_path / "entrada" / "documento_sem_nome_util.pdf"
    origem.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy(amostras["balancete"], origem)

    documento = _documento(origem)
    organizar(documento, tmp_path / "documentos")

    destino = tmp_path / "documentos" / "2026-10" / "balancete_2026-10.pdf"
    assert destino.exists()
    assert documento.situacao == "organizado"
    assert documento.nome_novo == "balancete_2026-10.pdf"
    assert documento.versao == 1
    assert not documento.precisa_revisao


def test_duplicata_exata_e_ignorada(tmp_path, amostras):
    """O mesmo arquivo duas vezes: a segunda vez e' ignorada."""
    entrada = tmp_path / "entrada"
    entrada.mkdir(parents=True, exist_ok=True)
    shutil.copy(amostras["balancete"], entrada / "primeiro.pdf")
    shutil.copy(amostras["balancete"], entrada / "segundo.pdf")

    documentos = []
    for arquivo in sorted(entrada.glob("*.pdf")):
        documento = _documento(arquivo)
        organizar(documento, tmp_path / "documentos")
        documentos.append(documento)

    situations = [d.situacao for d in documentos]
    assert "organizado" in situations
    assert "duplicata" in situations
    # o arquivo duplicado NAO foi movido (continua na entrada)
    duplicado = next(d for d in documentos if d.situacao == "duplicata")
    assert Path(duplicado.caminho_origem).exists()


def test_mesmo_tipo_e_mes_com_conteudo_diferente_vira_versao_2(tmp_path, amostras):
    entrada = tmp_path / "entrada"
    entrada.mkdir(parents=True, exist_ok=True)
    shutil.copy(amostras["balancete"], entrada / "primeiro.pdf")

    primeiro = _documento(entrada / "primeiro.pdf")
    organizar(primeiro, tmp_path / "documentos")

    # um segundo balancete do MESMO mes, com conteudo diferente
    from .gerar_amostras import gerar_balancete

    gerar_balancete(
        entrada / "segundo.pdf",
        competencia="2026-10",
        variacao="BALANCETE REVISADO",
    )

    segundo = _documento(entrada / "segundo.pdf")
    organizar(segundo, tmp_path / "documentos")

    assert segundo.versao == 2
    assert segundo.precisa_revisao
    assert "revis" in segundo.mensagem.lower()
    assert (tmp_path / "documentos" / "2026-10" / "balancete_2026-10.pdf").exists()
    assert (tmp_path / "documentos" / "2026-10" / "balancete_2026-10__v2.pdf").exists()


def test_a_duplicata_e_encontrada_pelo_sha256(tmp_path, amostras):
    pasta = tmp_path / "documentos"
    pasta.mkdir(parents=True, exist_ok=True)
    destino = pasta / "2026-10" / "balancete_2026-10.pdf"
    destino.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy(amostras["balancete"], destino)

    hash_arquivo = calcular_hash_sha256(amostras["balancete"])
    encontrada = procurar_duplicata(pasta, hash_arquivo)
    assert encontrada is not None
    assert encontrada.name == "balancete_2026-10.pdf"


def test_o_hash_e_sha256(tmp_path, amostras):
    import hashlib

    esperado = hashlib.sha256(amostras["balancete"].read_bytes()).hexdigest()
    assert calcular_hash_sha256(amostras["balancete"]) == esperado
