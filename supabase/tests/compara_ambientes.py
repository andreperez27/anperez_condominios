#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Fase 1.4 / F4 — comparador de assinaturas de privilégios entre DOIS
ambientes (local x hospedado).

O drift existente (`05_drift_grants.test.sql`) é autocontido: ele compara a
LISTA PERMITIDA com as ACLs REAIS **dentro** de cada ambiente. Cada ambiente
é, portanto, internamente consistente — e a divergência ENTRE eles (o
`granularidade_ordem`, que o hospedado tem e o local não tem) NÃO é vista.

Este comparador recebe as DUAS assinaturas (geradas por
`drift_entre_ambientes.sql`) e acusa a diferença.

USO
----
    python supabase/tests/compara_ambientes.py <assinatura-a.txt> <assinatura-b.txt>

    -- gera as assinaturas
    psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -X -A -t \
         -v ON_ERROR_STOP=1 -f supabase/tests/drift_entre_ambientes.sql > a.txt
    psql "$DATABASE_URL" -X -A -t -v ON_ERROR_STOP=1 \
         -f supabase/tests/drift_entre_ambientes.sql > b.txt

    python supabase/tests/compara_ambientes.py a.txt b.txt

SAÍDA: 0 = nenhuma diferença inesperada; 1 = há diferença (impressão do
detalhe). As diferenças **conhecidas e justificadas** (a allow-list abaixo)
são relatadas como `CONHECIDA` e NÃO reprovam — mas são sempre listadas.

⚠️ A allow-list NÃO é uma simulação do hospedado: cada item registra uma
diferença **documentada** (Gate A / DEPLOY_REMOTO) e é verificável pelo
histórico do backup. O que NÃO existe ainda é a execução real da comparação
local x hospedado — ela é um passo do Gate C (o acesso remoto é proibido
nesta fase).
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

# ---------------------------------------------------------------------------
# ALLOW-LIST — diferenças CONHECIDAS entre o ambiente local e o hospedado.
#
# Cada item: (chave, motivo, origem da evidencia)
#   chave  = regex casada contra a LINHA da assinatura ("P|public|..." etc.)
# ---------------------------------------------------------------------------
DIFERENCAS_CONHECIDAS: list[tuple[str, str, str]] = [
    (
        r"^P\|storage\|",
        "O schema `storage` e da PLATAFORMA: o owner e `supabase_storage_admin` e o "
        "ACL das tabelas do bucket e concedido pela migration da plataforma "
        "(`0046-buckets-objects-grants.sql`). No LOCAL o bootstrap roda como "
        "`supabase_admin` e REVOGA a escrita do `anon`; no HOSPEDADO o `postgres` "
        "NAO tem autoridade para revogar (o owner e da plataforma), o ACL de "
        "escrita do `anon` permanece (privilegio residual aceito).",
        "DEPLOY_REMOTO.md §5.1 (escopo do storage); RELATORIO_GATE_A (export de 14/11/2026)",
    ),
    (
        r"^D\|supabase_admin\|",
        "O papel `supabase_admin` so existe no ambiente LOCAL (e' o superuser do "
        "stack local). O hospedado tem `postgres` como dono dos nossos objetos.",
        "DEPLOY_REMOTO.md §0.1 e §3.1 (postgres hospedado nao e superuser)",
    ),
    (
        r"^R\|postgres\|true\|",
        "No LOCAL o `postgres` e SUPERUSER; no HOSPEDADO ele nao e (mas tem "
        "BYPASSRLS, confirmado em 12/11/2026).",
        "DEPLOY_REMOTO.md §0.1",
    ),
    (
        r"^R\|supabase_admin\|",
        "Papel `supabase_admin` so existe no LOCAL.",
        "DEPLOY_REMOTO.md §3.1",
    ),
]

SECOES = {
    "P": "PRIVILEGIOS EFETIVOS",
    "D": "DEFAULT PRIVILEGES",
    "G": "LISTA PERMITIDA",
    "F": "FUNCOES PRIVILEGIADAS",
    "R": "PAPELIS",
    "L": "RLS E POLICIES",
}


def ler(linha: str) -> tuple[str, str]:
    """Divide uma linha da assinatura em (chave, valor)."""
    if "|" not in linha:
        return "", linha
    tipo, resto = linha.split("|", 1)
    return tipo, resto


def carregar(caminho: str) -> dict[str, set[str]]:
    """Carrega a assinatura: chave -> conjunto de valores."""
    saida: dict[str, set[str]] = {}
    with Path(caminho).open(encoding="utf-8", errors="replace") as fh:
        for bruta in fh:
            linha = bruta.strip()
            if not linha or linha.startswith("#"):
                continue
            tipo, resto = ler(linha)
            if tipo not in SECOES:
                continue
            saida.setdefault(tipo, set()).add(resto)
    return saida


def conhecidos() -> list[tuple[str, str, str]]:
    return DIFERENCAS_CONHECIDAS


def classificar(linha: str) -> tuple[bool, str, str]:
    """Diz se a linha casa com alguma diferença conhecida."""
    for padrao, motivo, origem in conhecidos():
        if re.search(padrao, linha):
            return True, motivo, origem
    return False, "", ""


def main(argv: list[str]) -> int:
    if len(argv) != 3:
        print(__doc__)
        return 2

    a_path, b_path = argv[1], argv[2]
    a = carregar(a_path)
    b = carregar(b_path)

    print("== COMPARACAO DE ASSINATURAS DE PRIVILEGIOS ==")
    print(f"   A: {a_path}")
    print(f"   B: {b_path}")

    inesperadas: list[tuple[str, str, str]] = []
    conhecidas: list[tuple[str, str, str]] = []

    for tipo, titulo in SECOES.items():
        sa = a.get(tipo, set())
        sb = b.get(tipo, set())
        so_a = sorted(sa - sb)
        so_b = sorted(sb - sa)
        if not so_a and not sb - sa:
            print(f"   [ok] {titulo}: identico ({len(sa)} entradas)")
            continue
        print(f"   [--] {titulo}: {len(so_a)} so em A, {len(so_b)} so em B")
        for lado, itens in (("A", so_a), ("B", so_b)):
            for item in itens:
                linha = f"{tipo}|{item}"
                ok, motivo, origem = classificar(linha)
                if ok:
                    conhecidas.append((lado, linha, motivo))
                    print(f"        CONHECIDA ({lado}) {linha}")
                else:
                    inesperadas.append((lado, linha, ""))
                    print(f"        INESPERADA ({lado}) {linha}")

    print()
    print(f"   diferencas conhecidas : {len(conhecidas)}")
    print(f"   diferencas inesperadas: {len(inesperadas)}")

    if conhecidas:
        print()
        print("   Justificativas das diferencas conhecidas:")
        vistas: set[str] = set()
        for _lado, linha, motivo in conhecidas:
            chave = re.sub(r"\|.*", "", linha)
            if chave in vistas:
                continue
            vistas.add(chave)
            _ok, _m, origem = classificar(linha)
            print(f"     - {linha}")
            print(f"       motivo: {motivo}")
            print(f"       evidencia: {origem}")

    if inesperadas:
        print()
        print("   RESULTADO: DIVERGENCIA INESPERADA — os ambientes NAO sao equivalentes.")
        for lado, linha, _ in inesperadas:
            print(f"     {lado}: {linha}")
        return 1

    print()
    print("   RESULTADO: os ambientes sao equivalentes, exceto pelas diferencas")
    print("   conhecidas e justificadas acima.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
