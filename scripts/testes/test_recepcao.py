"""FATIA D1 — a recepcao de ponta a ponta (pasta de entrada -> documentos
organizados -> registro em `fontes_importacao`).

O teste que toca o banco so roda quando ha uma conexao local configurada
(`DATABASE_URL`); sem ela, ele e' pulado (o resto da bateria continua).
"""

from __future__ import annotations

import os
import shutil

import pytest

from scripts.importador.cli import main
from scripts.importador.config import VARIAVEL_DSN
from scripts.importador.db import conectar

CONEXAO_DISPONIVEL = bool(os.environ.get(VARIAVEL_DSN, "").strip())


def _preparar_entrada(tmp_path, amostras) -> "object":
    entrada = tmp_path / "entrada"
    entrada.mkdir(parents=True, exist_ok=True)
    shutil.copy(amostras["balancete"], entrada / "documento_sem_nome.pdf")
    shutil.copy(amostras["despesas_locais"], entrada / "outro_sem_nome.pdf")
    shutil.copy(amostras["extrato"], entrada / "terceiro_sem_nome.xls")
    shutil.copy(amostras["extrato_aplicacao"], entrada / "quarto_sem_nome.pdf")
    return entrada


def test_a_recepcao_organiza_e_relata(tmp_path, amostras, capsys):
    entrada = _preparar_entrada(tmp_path, amostras)
    documentos = tmp_path / "documentos"

    codigo = main(
        [
            "receber",
            "--entrada",
            str(entrada),
            "--documentos",
            str(documentos),
            "--sem-registro",
            "--json",
        ]
    )
    assert codigo == 0

    saida = capsys.readouterr().out
    assert '"situacao": "organizado"' in saida
    assert '"competencia": "2026-10"' in saida

    # os quatro documentos foram para a pasta da competencia, com o nome padronizado
    esperados = {
        "balancete_2026-10.pdf",
        "despesas_locais_2026-10.pdf",
        "extrato_2026-10.xls",
        "extrato_aplicacao_2026-10.pdf",
    }
    assert {p.name for p in (documentos / "2026-10").iterdir()} == esperados


def test_a_recepcao_marca_o_que_nao_da_para_identificar(tmp_path, amostras, capsys):
    entrada = tmp_path / "entrada"
    entrada.mkdir(parents=True, exist_ok=True)
    arquivo = entrada / "papel.pdf"
    arquivo.write_bytes(b"%PDF-1.4\n% um pdf que nao e' documento nenhum\n")

    codigo = main(
        [
            "receber",
            "--entrada",
            str(entrada),
            "--documentos",
            str(tmp_path / "documentos"),
            "--sem-registro",
            "--json",
        ]
    )
    assert codigo == 0
    saida = capsys.readouterr().out
    assert '"situacao": "erro"' in saida
    assert not (tmp_path / "documentos" / "2026-10").exists()


@pytest.mark.skipif(
    not CONEXAO_DISPONIVEL,
    reason=f"sem {VARIAVEL_DSN}: o teste de registro precisa do Postgres local",
)
def test_a_recepcao_registra_em_fontes_importacao(tmp_path, amostras, capsys):
    from scripts.importador.registro import registrar_fonte

    entrada = _preparar_entrada(tmp_path, amostras)
    documentos = tmp_path / "documentos"

    # um condominio de teste (nao mexe no de demonstracao)
    conexao = conectar()
    with conexao.cursor() as cursor:
        cursor.execute(
            "insert into public.condominios (nome, cidade, uf) "
            "values ('CONDOMINIO DO TESTE DO IMPORTADOR', 'Teste', 'SP') returning id"
        )
        condominio_id = str(cursor.fetchone()[0])
    conexao.commit()

    try:
        codigo = main(
            [
                "receber",
                "--entrada",
                str(entrada),
                "--documentos",
                str(documentos),
                "--condominio-id",
                condominio_id,
                "--json",
            ]
        )
        assert codigo == 0

        with conexao.cursor() as cursor:
            cursor.execute(
                "select fonte, layout, status, competencia_id, nome_arquivo, hash_sha256 "
                "  from public.fontes_importacao where condominio_id = %s order by layout",
                (condominio_id,),
            )
            linhas = cursor.fetchall()
        conexao.commit()

        assert len(linhas) == 4
        # o balancete foi registrado com o layout proprio e o status "recebido"
        # (no enum: 'detectado' — o arquivo chegou, ainda nao foi importado)
        por_layout = {linha[1]: linha for linha in linhas}
        assert por_layout["balancete_v1"][2] == "detectado"
        assert por_layout["caixa_local_v1"][2] == "detectado"
        assert por_layout["extrato_aplicacao_v1"][2] == "detectado"
        # o nome original foi guardado
        assert "documento_sem_nome.pdf" in {linha[4] for linha in linhas}
        # o hash e' o SHA-256 (64 caracteres hexadecimais)
        for linha in linhas:
            assert len(linha[5]) == 64
    finally:
        with conexao.cursor() as cursor:
            cursor.execute("delete from public.condominios where id = %s", (condominio_id,))
        conexao.commit()
        conexao.close()
