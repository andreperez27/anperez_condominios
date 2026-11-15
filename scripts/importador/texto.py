"""Normalizacao de texto para o casamento dos padroes.

O PDF traz o texto com acento ("Período", "COMPOSIÇÃO"), mas o que
interessa para reconhecer o documento e' a FORMA dele. Por isso, antes de
casar um padrao, o texto e' normalizado (sem acento, maiusculo).

O texto ORIGINAL e' sempre o que vai para o banco (o nome da categoria e'
como veio no documento).
"""

from __future__ import annotations

import re
import unicodedata

#: As letras acentuadas viram a letra simples (a, e, i, o, u, c, n...).
TABELA_ACENTOS = {
    "á": "a", "à": "a", "ã": "a", "â": "a", "ä": "a",
    "é": "e", "ê": "e", "è": "e", "ë": "e",
    "í": "i", "ì": "i", "î": "i", "ï": "i",
    "ó": "o", "ò": "o", "õ": "o", "ô": "o", "ö": "o",
    "ú": "u", "ù": "u", "û": "u", "ü": "u",
    "ç": "c", "ñ": "n",
}

RE_ESPACOS = re.compile(r"[ \t]+")


def sem_acento(texto: str) -> str:
    """O texto sem acento (para o casamento dos padroes)."""
    if not texto:
        return ""
    normalizado = unicodedata.normalize("NFD", texto)
    sem_marcas = "".join(c for c in normalizado if not unicodedata.combining(c))
    return sem_marcas


def para_casamento(texto: str) -> str:
    """O texto preparado para o casamento: sem acento, maiusculo, espacos
    colados."""
    return RE_ESPACOS.sub(" ", sem_acento(texto or "")).upper()


def limpar_valor(texto: str) -> str:
    """O texto como deve ser gravado (espachos normalizados, sem accents
    quebrados)."""
    return RE_ESPACOS.sub(" ", (texto or "").strip())
