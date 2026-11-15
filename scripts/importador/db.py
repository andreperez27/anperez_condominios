"""Acesso ao Postgres local.

O importador escreve com uma conexao comum (o processo e' local e
confiavel); o `DATABASE_URL` vem do ambiente — nao ha credencial no
codigo.
"""

from __future__ import annotations

import os
from contextlib import contextmanager
from typing import Any, Iterable

from .config import VARIAVEL_DSN


class ErroConexao(RuntimeError):
    """A conexao nao pode ser aberta."""


def dsn_do_ambiente() -> str:
    """A conexao configurada no ambiente."""
    return os.environ.get(VARIAVEL_DSN, "").strip()


def conectar(dsn: str | None = None):
    """Abre a conexao (psycopg2)."""
    dsn = (dsn or dsn_do_ambiente()).strip()
    if not dsn:
        raise ErroConexao(
            f"informe a conexao: variavel de ambiente {VARIAVEL_DSN} ou o parametro --dsn"
        )
    try:
        import psycopg2
    except ImportError as erro:  # pragma: no cover - dependencia declarada
        raise ErroConexao(
            "falta o driver do Postgres: pip install -r scripts/requirements.txt"
        ) from erro
    return psycopg2.connect(dsn)


@contextmanager
def com_conexao(dsn: str | None = None):
    """Gerenciador de contexto: abre, usa e fecha a conexao."""
    conexao = conectar(dsn)
    try:
        yield conexao
    finally:
        conexao.close()


def executar(sql: str, parametros: Iterable[Any] | None = None, dsn: str | None = None):
    """Executa um SQL e devolve as linhas."""
    with com_conexao(dsn) as conexao:
        with conexao.cursor() as cursor:
            cursor.execute(sql, tuple(parametros or ()))
            if cursor.description is None:
                conexao.commit()
                return []
            colunas = [c[0] for c in cursor.description]
            linhas = [dict(zip(colunas, linha)) for linha in cursor.fetchall()]
        conexao.commit()
        return linhas
