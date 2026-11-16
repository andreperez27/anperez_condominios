#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Verificacao automatica: a CHAVE DE SERVICO nunca entra no repositorio.

O que ele faz (parte do build — se algo aparecer, o build FALHA):

1.  varre TODOS os arquivos acompanhados pelo Git (``git ls-files``);
2.  procura o VALOR da chave de servico (das variaveis do ambiente) —
    qualquer arquivo rastreado com a chave do ambiente atual reprova;
3.  procura JWTs cujo payload diz ``"role": "service_role"`` (qualquer
    ``eyJ...``.``eyJ...`` com role service_role) — reprova mesmo que seja
    de um outro projeto;
4.  procura variaveis ``VITE_*`` com ``SERVICE``/``SECRET``/``PRIVATE`` —
    tudo que comeca com ``VITE_`` vai para o navegador;
5.  procura ``SUPABASE_SERVICE_ROLE_KEY`` no DIRETORIO ``front/`` — o nome
    da variavel e' do servidor (o importador), nunca do bundle;
6.  procura qualquer JWT no front.

Nenhum valor e impresso (nao vamos vazar a chave para o log do build) —
apenas o CAMINHO do arquivo e a REGRA que falhou.
"""

from __future__ import annotations

import base64
import json
import os
import re
import subprocess
import sys
from pathlib import Path

RE_JWT = re.compile(r"eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}")
RE_VITE_SEGREDO = re.compile(r"VITE_[A-Z0-9_]*(?:SERVICE|SECRET|PRIVATE|ROLE)[A-Z0-9_]*")
RE_SERVICE_KEY_NAME = re.compile(r"SUPABASE_SERVICE_ROLE_KEY")


def raiz_do_repositorio() -> Path:
    return Path(__file__).resolve().parents[1]


def _arquivos_rastreados(raiz: Path) -> list[Path]:
    saida = subprocess.run(
        ["git", "ls-files", "-z"],
        cwd=raiz,
        capture_output=True,
        timeout=120,
        check=True,
    ).stdout
    return [raiz / parte.decode("utf-8", "replace") for parte in saida.split(b"\x00") if parte]


def _eh_texto(arquivo: Path) -> bool:
    try:
        inicio = arquivo.read_bytes()[:4096]
    except OSError:
        return False
    if b"\x00" in inicio:
        return False
    return True


def _decodificar_jwt(token: str) -> dict | None:
    partes = token.split(".")
    if len(partes) != 3:
        return None
    payload = partes[1]
    payload += "=" * (-len(payload) % 4)
    try:
        bruto = base64.urlsafe_b64decode(payload)
        return json.loads(bruto)
    except Exception:
        return None


def main() -> int:
    raiz = raiz_do_repositorio()
    falhas: list[str] = []

    chave_servico = os.environ.get("SUPABASE_SERVICE_ROLE_KEY", "").strip()

    for arquivo in _arquivos_rastreados(raiz):
        relativo = arquivo.relative_to(raiz).as_posix()
        if not arquivo.exists() or not arquivo.is_file():
            continue
        if not _eh_texto(arquivo):
            continue
        try:
            conteudo = arquivo.read_text(encoding="utf-8")
        except (UnicodeDecodeError, OSError):
            continue

        # 2) o VALOR exato da chave de servico do ambiente atual
        if chave_servico and len(chave_servico) >= 20 and chave_servico in conteudo:
            falhas.append(f"{relativo}: a chave de servico do ambiente aparece no repositorio")

        # 3) JWTs cujo payload diz service_role
        for token in RE_JWT.findall(conteudo):
            payload = _decodificar_jwt(token)
            if payload and str(payload.get("role", "")).lower() == "service_role":
                falhas.append(f"{relativo}: JWT de service_role encontrado")

        # 4) variaveis VITE_* com nome de segredo
        for marcador in set(RE_VITE_SEGREDO.findall(conteudo)):
            falhas.append(f"{relativo}: variavel VITE_* proibida ({marcador})")

        # 5) o FRONT nunca fala em service_role (nem como nome de variavel)
        if relativo.startswith("front/"):
            for marcador in set(RE_SERVICE_KEY_NAME.findall(conteudo)):
                falhas.append(
                    f"{relativo}: o front nao pode mencionar service_role ({marcador})"
                    " — a chave e' do servidor (importador), nunca do bundle"
                )
            for marcador in set(RE_JWT.findall(conteudo)):
                falhas.append(f"{relativo}: JWT do front no repositorio")

    if falhas:
        print("FALHOU: a chave de servico nao pode estar no repositorio/front:")
        for falha in falhas:
            print(f"  - {falha}")
        return 1
    print("OK: nenhuma chave de servico no repositorio nem no front")
    return 0


if __name__ == "__main__":
    sys.exit(main())
