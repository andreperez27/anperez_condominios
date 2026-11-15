"""Organizacao dos documentos recebidos.

Os arquivos sao guardados em ``<pasta>/AAAA-MM/`` com o nome padronizado
(``extrato_AAAA-MM.xls``, ``balancete_AAAA-MM.pdf``,
``despesas_locais_AAAA-MM.pdf``, ``extrato_aplicacao_AAAA-MM.pdf``).

  * duplicata EXATA (mesmo SHA-256) e' ignorada — nem move, nem registra;
  * mesmo tipo e mesmo mes com conteudo DIFERENTE entra como **versao 2**
    (sufixo ``__v2``), sinalizado para revisao. Nada e' sobrescrito.
"""

from __future__ import annotations

import hashlib
import re
import shutil
from pathlib import Path

from .config import PREFIXO_ARQUIVO
from .modelos import DocumentoIdentificado

RE_VERSAO = re.compile(r"^(?P<base>.+?)__v(?P<versao>\d+)$")


def calcular_hash_sha256(caminho: Path) -> str:
    """O SHA-256 do arquivo (bytes integros)."""
    digest = hashlib.sha256()
    with Path(caminho).open("rb") as arquivo:
        for bloco in iter(lambda: arquivo.read(1024 * 1024), b""):
            digest.update(bloco)
    return digest.hexdigest()


def hash_registrado(caminho: Path) -> str | None:
    """O SHA-256 gravado no proprio arquivo (quando ele tem um)."""
    try:
        import xlrd
    except ImportError:  # pragma: no cover
        return None
    try:
        livro = xlrd.open_workbook(str(caminho))
        return str(livro.properties if hasattr(livro, "properties") else "") or None
    except Exception:
        return None


def nome_padronizado(tipo: str, competencia: str, extensao: str) -> str:
    """O nome padronizado do documento."""
    prefixo = PREFIXO_ARQUIVO.get(tipo, "documento")
    return f"{prefixo}_{competencia}{extensao.lower()}"


def _proxima_versao(pasta: Path, base_sem_extensao: str, extensao: str) -> tuple[Path, int]:
    """O proximo nome livre (versao 2, 3, ...) na PASTA, sem sobrescrever nada."""
    versao = 2
    while True:
        candidato = pasta / f"{base_sem_extensao}__v{versao}{extensao}"
        if not candidato.exists():
            return candidato, versao
        versao += 1


def procurar_duplicata(pasta_documentos: Path, hash_sha256: str) -> Path | None:
    """O arquivo ja guardado com o MESMO hash (em qualquer mes)."""
    if not pasta_documentos.exists():
        return None
    for arquivo in pasta_documentos.rglob("*"):
        if not arquivo.is_file():
            continue
        try:
            if calcular_hash_sha256(arquivo) == hash_sha256:
                return arquivo
        except OSError:
            continue
    return None


def organizar(
    documento: DocumentoIdentificado,
    pasta_documentos: Path,
    mover: bool = True,
) -> DocumentoIdentificado:
    """Move o documento para a pasta da competencia, com o nome padronizado.

    Devolve o documento atualizado (situacao, nome novo, versao, aviso de
    revisao). Nada e' sobrescrito.
    """
    pasta_documentos = Path(pasta_documentos)
    origem = Path(documento.caminho_origem)
    extensao = origem.suffix.lower()

    if not documento.identificacao_ok or not documento.competencia or not documento.tipo:
        documento.situacao = "erro"
        documento.mensagem = documento.mensagem or "documento sem identificacao completa"
        return documento

    destino_dir = pasta_documentos / documento.competencia
    destino_dir.mkdir(parents=True, exist_ok=True)

    nome_base = nome_padronizado(documento.tipo, documento.competencia, extensao)
    destino = destino_dir / nome_base

    if destino.exists():
        if calcular_hash_sha256(destino) == documento.hash_sha256:
            documento.situacao = "duplicata"
            documento.nome_novo = destino.name
            documento.caminho_destino = str(destino)
            documento.mensagem = f"duplicata exata de {destino.name} (mesmo SHA-256)"
            return documento
        base_sem_extensao = Path(nome_base).stem
        destino, versao = _proxima_versao(destino_dir, base_sem_extensao, extensao)
        documento.versao = versao
        documento.precisa_revisao = True
        documento.mensagem = (
            f"versao {versao} do mesmo tipo e competencia — sinalizado para revisao"
        )

    if mover:
        shutil.move(str(origem), str(destino))

    documento.nome_novo = destino.name
    documento.caminho_destino = str(destino)
    if documento.situacao != "duplicata":
        documento.situacao = "organizado"
    return documento
