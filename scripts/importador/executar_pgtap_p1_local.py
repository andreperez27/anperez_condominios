# -*- coding: utf-8 -*-
"""Executa o teste pgTAP da E5.4 P1 no Postgres LOCAL.

Executa 00_preparacao.sql + 27_documento_lancamento.test.sql statement a
statement (psycopg2 nao suporta nextset), coletando os resultados dos selects
de teste (pgTAP is/ok/throws_ok).
"""
from pathlib import Path
import re
import psycopg2


def dividir_statements(sql: str) -> list[str]:
    """Quebra por ';' no nivel superior, respeitando aspas simples e $$."""
    statements = []
    atual = []
    i = 0
    aspas = False
    dollar = False
    while i < len(sql):
        ch = sql[i]
        if dollar:
            atual.append(ch)
            if sql.startswith("$$", i):
                dollar = False
                atual.append("$")
                i += 1
        elif aspas:
            atual.append(ch)
            if ch == "'":
                # aspas escapadas '' dentro de string
                if i + 1 < len(sql) and sql[i + 1] == "'":
                    atual.append("'")
                    i += 1
                else:
                    aspas = False
        else:
            if ch == "'":
                aspas = True
                atual.append(ch)
            elif sql.startswith("$$", i):
                dollar = True
                atual.append("$")
                i += 1
            elif ch == ";":
                s = "".join(atual).strip()
                if s:
                    statements.append(s)
                atual = []
            else:
                atual.append(ch)
        i += 1
    s = "".join(atual).strip()
    if s:
        statements.append(s)
    return statements


conn = psycopg2.connect(
    host="127.0.0.1", port=54322, user="postgres",
    password="postgres", dbname="postgres", connect_timeout=5,
)

prep = Path("supabase/tests/00_preparacao.test.sql").read_text(encoding="utf-8")
teste = Path("supabase/tests/27_documento_lancamento.test.sql").read_text(encoding="utf-8")

# Preparacao
with conn:
    with conn.cursor() as cur:
        print("=== Preparacao (fixtures) ===")
        cur.execute(prep)
        print("OK")

# Teste statement a statement (todos dentro da MESMA transacao, o arquivo tem begin/rollback)
results = []
with conn:
    with conn.cursor() as cur:
        print("=== Teste 27_documento_lancamento ===")
        for stmt in dividir_statements(teste):
            try:
                cur.execute(stmt)
            except Exception as e:
                print("ERRO SQL:", str(e)[:200])
                print("  statement:", stmt[:160])
                raise
            if cur.description is not None:
                results.extend(cur.fetchall())

ok = 0
not_ok = 0
for row in results:
    texto = " | ".join(str(c) for c in row)
    primeiro = str(row[0]) if row else ""
    if re.match(r"^ok(\s|$)", primeiro) or primeiro == "ok":
        ok += 1
        print("ok  -", texto[:170])
    elif re.match(r"^not ok(\s|$)", primeiro) or "not ok" in texto:
        not_ok += 1
        print("NOT OK -", texto[:220])
    else:
        print("     ", texto[:170])

print(f"\nRESULTADO: {ok} ok, {not_ok} not ok, {len(results)} linhas de teste")
conn.close()
