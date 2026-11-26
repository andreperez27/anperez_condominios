#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""E6.1 — recupera a posicao BTG de 2026-10 no banco LOCAL (somente tabela de apoio).

Nao altera lancamentos, classificacoes, decisoes ou transferencias.
Idempotente: `on conflict do nothing`.
"""
from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

sys.stdout.reconfigure(encoding="utf-8", errors="replace")

import psycopg2

BASE = Path(r"G:\Anperez_Condominios")
COND = "11111111-1111-1111-1111-111111111111"
APL_ID = "21111111-1111-1111-1111-111111111107"
MONITOR = BASE / "dados_trabalho" / "monitor_btg" / "monitor_btg_dados.json"
PDF = Path(r"C:\Users\andre\Desktop\condominio\app condominial\Extrato de Conta Investimento_Extrato BTG - Outubro de 2026.pdf")


def sha(caminho: Path) -> str:
    h = hashlib.sha256()
    with caminho.open("rb") as f:
        for bloco in iter(lambda: f.read(1 << 20), b""):
            h.update(bloco)
    return h.hexdigest()


dados = json.loads(MONITOR.read_text(encoding="utf-8"))["2026-10"]
r = dados["resumo"]
entradas = float(r["entradas_externas"])
saidas = float(r["saidas_externas"])
movimentacao = round(entradas - saidas, 2)  # residuo explicado pelo extrato

conn = psycopg2.connect(host="127.0.0.1", port=54322, user="postgres", password="postgres", dbname="postgres")
conn.autocommit = False
try:
    with conn, conn.cursor() as cur:
        cur.execute("select count(*) from public.lancamentos")
        assert cur.fetchone()[0] == 14, "gate: lancamentos mudaram"

        cur.execute(
            "select id from public.competencias "
            "where condominio_id=%s and ano=2026 and mes=10",
            (COND,),
        )
        competencia_id = str(cur.fetchone()[0])

        cur.execute(
            "insert into public.fontes_importacao ("
            " condominio_id, fonte, nome_arquivo, caminho_relativo, hash_sha256,"
            " tamanho_bytes, layout, competencia_id, status, detectado_em, tipo_envio, versao)"
            " values (%s,'extrato',%s,%s,%s,%s,'extrato_aplicacao_v1',%s,'importado',now(),'extrato_aplicacao',1)"
            " on conflict do nothing returning id",
            (COND, PDF.name, str(PDF), sha(PDF), PDF.stat().st_size, competencia_id),
        )
        linha = cur.fetchone()
        if linha:
            fonte_id = str(linha[0])
        else:
            cur.execute(
                "select id from public.fontes_importacao "
                "where condominio_id=%s and hash_sha256=%s and layout='extrato_aplicacao_v1' limit 1",
                (COND, sha(PDF)),
            )
            fonte_id = str(cur.fetchone()[0])

        cur.execute(
            "insert into public.aplicacao_financeira_competencia ("
            " condominio_id, competencia_id, aplicacao_id, saldo_anterior, aportes,"
            " rendimentos, resgates, movimentacao_liquida, impostos_tarifas,"
            " saldo_final, fonte_id, linha_origem, origem, data_ultima_atualizacao)"
            " values (%s,%s,%s,%s,%s,%s,NULL,%s,0,%s,%s,1,'extrato','2026-10-31')"
            " on conflict (competencia_id, aplicacao_id) do nothing",
            (COND, competencia_id, APL_ID,
             float(r["patrimonio_liquido_inicial"]),
             None,  # aportes: composicao nao discriminada no extrato
             float(r["rendimento_liquido_do_mes"]),
             movimentacao,
             float(r["patrimonio_liquido_total"]), fonte_id),
        )
        print("2026-10 BTG gravado; movimentacao_liquida =", movimentacao)
    conn.commit()
    print("COMMIT OK")
except Exception as exc:
    conn.rollback()
    print("ROLLBACK", type(exc).__name__, str(exc)[:300])
    raise
finally:
    conn.close()
