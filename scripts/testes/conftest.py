"""Amostras sinteticas compartilhadas pelos testes (geradas por script)."""

from __future__ import annotations

import pytest

from .gerar_amostras import gerar_todas


@pytest.fixture(scope="session")
def amostras(tmp_path_factory) -> dict[str, object]:
    """As amostras sinteticas (uma pasta por sessao de teste)."""
    pasta = tmp_path_factory.mktemp("amostras")
    return gerar_todas(pasta)
