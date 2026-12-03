# -*- coding: utf-8 -*-
"""Aplica a migration E5.4 P1 no Postgres LOCAL (porta 54322).

SOMENTE AMBIENTE LOCAL. Nao conecta ao Supabase remoto.
Registra a versao em supabase_migrations.schema_migrations se ainda nao existir.
"""
from pathlib import Path
import psycopg2

MIGRATION = Path("supabase/migrations/20261123000100_documento_lancamento.sql")
VERSAO = "20261123000100"

conn = psycopg2.connect(
    host="127.0.0.1", port=54322, user="postgres",
    password="postgres", dbname="postgres", connect_timeout=5,
)
conn.autocommit = False
sql = MIGRATION.read_text(encoding="utf-8")

with conn:
    with conn.cursor() as cur:
        cur.execute("select 1 from supabase_migrations.schema_migrations where version = %s", (VERSAO,))
        ja_aplicada = cur.fetchone() is not None
        print("Migration ja registrada?", ja_aplicada)
        cur.execute(sql)
        print("SQL executado OK")
        if not ja_aplicada:
            cur.execute(
                "insert into supabase_migrations.schema_migrations (version) values (%s)",
                (VERSAO,),
            )
            print("Versao registrada:", VERSAO)
        # conferencias
        cur.execute("select to_regclass('public.documento_lancamento')")
        print("tabela:", cur.fetchone()[0])
        cur.execute("select count(*) from pg_constraint where conname = 'documento_lancamento_documento_fk'")
        print("FK composta documento:", cur.fetchone()[0])
        cur.execute("select count(*) from pg_constraint where conname = 'documento_lancamento_lancamento_fk'")
        print("FK composta lancamento:", cur.fetchone()[0])
conn.close()
