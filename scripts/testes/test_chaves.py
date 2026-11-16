"""Testes do verificador de chaves de servico (ETAPA F2)."""

from __future__ import annotations

import subprocess
import sys


def test_o_verificador_passa_no_repo(tmp_path=None):
    """Nenhuma chave de servico no repositorio nem no front."""
    codigo = subprocess.run(
        [sys.executable, "scripts/verificar_chaves.py"],
        capture_output=True,
        text=True,
        timeout=300,
    ).returncode
    assert codigo == 0
