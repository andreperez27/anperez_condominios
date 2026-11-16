"""Testes das partes PURAS do comando `pendentes` (ETAPA F2).

O fluxo completo (download, banco, promocao) e' validado no e2e do app e na
bateria do banco; aqui ficam as funcoes puras/helpers que nao dependem de
"servico no ar".
"""

from __future__ import annotations

from pathlib import Path

from scripts.importador.pendentes import carregar_env_local, _hash_do_arquivo


def test_carregar_env_local_parsea_chave_valor(tmp_path: Path):
    arquivo = tmp_path / ".env.local"
    arquivo.write_text(
        "# comentario\n"
        "\n"
        "SUPABASE_SERVICE_ROLE_KEY=eyJhbGciOi.segredo\n"
        'SUPABASE_URL="http://127.0.0.1:54321"\n'
        "OUTRA_CHAVE='com aspas simples'\n"
        "linha sem igual\n",
        encoding="utf-8",
    )
    env = carregar_env_local(tmp_path)
    assert env["SUPABASE_SERVICE_ROLE_KEY"] == "eyJhbGciOi.segredo"
    assert env["SUPABASE_URL"] == "http://127.0.0.1:54321"
    assert env["OUTRA_CHAVE"] == "com aspas simples"
    assert "linha sem igual" not in env


def test_carregar_env_local_sem_arquivo(tmp_path: Path):
    assert carregar_env_local(tmp_path) == {}


def test_hash_do_arquivo_e_sha256_hex(tmp_path: Path):
    arquivo = tmp_path / "x.bin"
    conteudo = b"%PDF-1.4 coracao da condominios\n"
    arquivo.write_bytes(conteudo)
    digest = _hash_do_arquivo(arquivo)
    assert len(digest) == 64
    assert digest == "0" * 0 + digest  # sanity
    import hashlib

    assert digest == hashlib.sha256(conteudo).hexdigest()
