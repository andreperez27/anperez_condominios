"""Carregador de referencias para o motor de reconhecimento (ETAPA E5.2B).

Le as referencias do seed.sql LOCAL (configuracao sintetica, versionada) em
modo somente leitura. NAO acessa o Supabase.

O seed traz: 7 fundos, 31 rubricas, 55 aliases, 19 contas de origem, 72 unidades.
"""
from __future__ import annotations

import re
from pathlib import Path

from .config import RAIZ_REPOSITORIO
from .reconhecimento import (
    ReferenciaAlias,
    ReferenciaContaOrigem,
    ReferenciaFundo,
    ReferenciaRubrica,
    ReferenciaUnidade,
    Referencias,
)

ARQUIVO_SEED = RAIZ_REPOSITORIO / "supabase" / "seed.sql"


def _cells(linha: str) -> list[str]:
    """Extrai os literais delimitados por aspas de uma linha do VALUES."""
    return re.findall(r"'((?:[^']|'')*)'", linha)


def carregar_referencias(caminho: Path = ARQUIVO_SEED) -> Referencias:
    """Carrega as referencias do seed.sql (somente leitura)."""
    texto = caminho.read_text(encoding="utf-8")
    refs = Referencias()

    # --- fundos: (id, condominio_id, codigo, nome, natureza, prefixo_conta, ...)
    for linha in texto.splitlines():
        s = linha.strip()
        if not s.startswith("('21111111"):
            continue
        c = _cells(s)
        if len(c) < 6:
            continue
        fid, codigo, nome, natureza = c[0], c[2], c[3], c[4]
        # APLICACAO nao tem prefixo: o 6o literal e' o fundo_origem_id (FK).
        # Os demais fundos tem o prefixo na 6a coluna.
        prefixo = c[5] if natureza != "aplicacao_financeira" and len(c) > 5 else None
        fundo = ReferenciaFundo(
            id=fid, codigo=codigo, nome=nome, natureza=natureza,
            prefixo_conta=prefixo if prefixo and re.match(r"^\d+$", prefixo) else None,
        )
        refs.fundos[fid] = fundo
        refs.fundos_por_codigo[codigo] = fundo
        if fundo.prefixo_conta:
            refs.fundos_por_prefixo[fundo.prefixo_conta] = fundo

    # --- rubricas: (id, condominio_id, codigo, nome, natureza, fundo_padrao, ...)
    for linha in texto.splitlines():
        s = linha.strip()
        if not s.startswith("('31111111"):
            continue
        c = _cells(s)
        if len(c) < 5:
            continue
        refs.rubricas[c[0]] = ReferenciaRubrica(
            id=c[0], codigo=c[2], nome=c[3], natureza=c[4],
            fundo_padrao_id=c[5] if len(c) > 5 and c[5] else None,
        )

    # --- aliases: (rubrica_id, fonte, alias, contexto)
    for linha in texto.splitlines():
        s = linha.strip()
        if not (s.startswith("('31111111") and ("'extrato'" in s or "'balancete'" in s or "'planilha_resumo'" in s)):
            continue
        c = _cells(s)
        if len(c) < 3:
            continue
        rubrica_id, fonte, alias = c[0], c[1], c[2]
        contexto = c[3] if len(c) > 3 and c[3] else None
        rubrica = refs.rubricas.get(rubrica_id)
        alias_obj = ReferenciaAlias(
            fonte=fonte, alias=alias, contexto=contexto,
            rubrica_id=rubrica_id,
            rubrica_codigo=rubrica.codigo if rubrica else "",
            prioridade=100,
        )
        # indice por (alias_normalizado, contexto) -> lista
        import unicodedata
        norm = unicodedata.normalize("NFKD", alias)
        norm = "".join(ch for ch in norm if not unicodedata.combining(ch)).upper().strip()
        refs.aliases.setdefault((norm, contexto), []).append(alias_obj)
        refs.aliases_sem_contexto.setdefault(norm, []).append(alias_obj)

    # --- contas de origem: (condominio_id, codigo, descricao_origem, fundo_id, rubrica_id, status, origem)
    for linha in texto.splitlines():
        s = linha.strip()
        if not s.startswith("('11111111"):
            continue
        c = _cells(s)
        if len(c) < 6:
            continue
        codigo, descricao, fundo_id, rubrica_id, status = c[1], c[2], c[3], c[4], c[5]
        # so contas de origem (o status e' 'sugerida'/'confirmada'); as linhas
        # de config_documentos_esperados tem outro formato e nao entram aqui.
        if status not in ("sugerida", "confirmada"):
            continue
        fundo = refs.fundos.get(fundo_id)
        rubrica = refs.rubricas.get(rubrica_id) if rubrica_id else None
        refs.contas_origem[codigo] = ReferenciaContaOrigem(
            codigo=codigo, descricao_origem=descricao,
            fundo_id=fundo_id, fundo_codigo=fundo.codigo if fundo else "",
            rubrica_id=rubrica_id if rubrica_id else None,
            rubrica_codigo=rubrica.codigo if rubrica else None,
            status=status,
        )

    # --- unidades: geradas por generate_series(1,18) x (1,4) no seed
    #     numero = (a*10 + p) -> 11,12,13,14,21,...184
    for andar in range(1, 19):
        for posicao in range(1, 5):
            numero = str(andar * 10 + posicao)
            uid = f"unidade-{numero}"  # identificador LOCAL, nao do Supabase
            refs.unidades[uid] = ReferenciaUnidade(id=uid, numero=numero)
            refs.unidades_por_numero[numero] = refs.unidades[uid]

    return refs
