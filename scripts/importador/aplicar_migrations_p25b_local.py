# -*- coding: utf-8 -*-
"""Aplica as migrations P2.5b no Postgres LOCAL (porta 54322).

SOMENTE AMBIENTE LOCAL. Nao conecta ao Supabase remoto.
Registra cada versao em supabase_migrations.schema_migrations se ainda nao
existir. Pode ser executado varias vezes (idempotencia).
"""
from pathlib import Path
import psycopg2

MIGRACOES = [
    ("20261124000100", "supabase/migrations/20261124000100_p2_5b_subtipo_documental.sql"),
    ("20261124000200", "supabase/migrations/20261124000200_p2_5b_enviado_por.sql"),
    ("20261124000300", "supabase/migrations/20261124000300_p2_5b_documento_extracao.sql"),
    ("20261124000400", "supabase/migrations/20261124000400_p2_5b_auditoria.sql"),
]

conn = psycopg2.connect(
    host="127.0.0.1", port=54322, user="postgres",
    password="postgres", dbname="postgres", connect_timeout=5,
)
conn.autocommit = False

for versao, caminho in MIGRACOES:
    sql = Path(caminho).read_text(encoding="utf-8")
    with conn:
        with conn.cursor() as cur:
            cur.execute(
                "select 1 from supabase_migrations.schema_migrations where version = %s",
                (versao,),
            )
            ja = cur.fetchone() is not None
            cur.execute(sql)
            if not ja:
                cur.execute(
                    "insert into supabase_migrations.schema_migrations (version) values (%s)",
                    (versao,),
                )
            print(f"{versao}: aplicada{' (ja registrada)' if ja else ' e registrada'}")

with conn:
    with conn.cursor() as cur:
        cur.execute("select to_regclass('public.config_subtipo_documental')")
        print("catalogo:", cur.fetchone()[0])
        cur.execute("select to_regclass('public.documento_extracao')")
        print("extracao:", cur.fetchone()[0])
        cur.execute(
            "select count(*) from information_schema.columns "
            "where table_schema='public' and table_name='documentos' "
            "and column_name='subtipo_documental'"
        )
        print("coluna subtipo_documental:", cur.fetchone()[0])
        cur.execute(
            "select count(*) from information_schema.columns "
            "where table_schema='public' and table_name='fontes_importacao' "
            "and column_name='enviado_por'"
        )
        print("coluna enviado_por:", cur.fetchone()[0])

conn.close()
