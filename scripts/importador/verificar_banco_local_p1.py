# -*- coding: utf-8 -*-
"""Verifica conectividade com o Postgres local (porta 54322) e extensoes."""
import sys

try:
    import psycopg2
except ImportError:
    print("psycopg2 nao instalado")
    sys.exit(1)

try:
    conn = psycopg2.connect(
        host="127.0.0.1", port=54322, user="postgres",
        password="postgres", dbname="postgres", connect_timeout=5,
    )
except Exception as e:
    print("ERRO de conexao:", type(e).__name__, str(e)[:200])
    sys.exit(1)

with conn:
    with conn.cursor() as cur:
        cur.execute("select version()")
        print("CONECTADO:", cur.fetchone()[0][:70])
        cur.execute("select extname from pg_extension where extname = 'pgtap'")
        print("pgtap:", cur.fetchall())
        cur.execute("select count(*) from pg_tables where schemaname = 'public'")
        print("tabelas public:", cur.fetchone()[0])
        cur.execute("select count(*) from supabase_migrations.schema_migrations")
        print("migrations registradas:", cur.fetchone()[0])
conn.close()
