"""Amostras sinteticas compartilhadas pelos testes (geradas por script)."""

from __future__ import annotations

from pathlib import Path

import pytest

from .gerar_amostras import gerar_extrato_aplicacao_ilegivel, gerar_todas


@pytest.fixture(scope="session")
def amostras(tmp_path_factory) -> dict[str, object]:
    """As amostras sinteticas (uma pasta por sessao de teste)."""
    pasta = tmp_path_factory.mktemp("amostras")
    return gerar_todas(pasta)


@pytest.fixture(scope="session")
def extrato_ilegivel(tmp_path_factory) -> Path:
    """Um PDF de extrato SEM os rotulos (a emissao vetorizada do BTG)."""
    pasta = tmp_path_factory.mktemp("ilegivel")
    return gerar_extrato_aplicacao_ilegivel(pasta / "extrato_aplicacao_vetorizado.pdf")
