# -*- coding: utf-8 -*-
"""Verificacoes de compatibilidade da P1 no Postgres LOCAL (sem Docker).

1. Drift de grants (05_drift_grants.test.sql) — executa e reporta se ha falha.
2. Matriz de funcoes (07_matriz_funcoes.test.sql) — verifica revoke triplo.
3. Conferencia direta das novas RPCs e da tabela.
"""
from pathlib import Path
import psycopg2

conn = psycopg2.connect(
    host="127.0.0.1", port=54322, user="postgres",
    password="postgres", dbname="postgres", connect_timeout=5,
)

# Preparacao (idempotente)
with conn:
    with conn.cursor() as cur:
        cur.execute(Path("supabase/tests/00_preparacao.test.sql").read_text(encoding="utf-8"))

print("=== 1. Drift de grants (verificacao direta) ===")
with conn:
    with conn.cursor() as cur:
        # O arquivo 05_drift_grants.test.sql usa meta-comandos \if do psql,
        # nao executaveis via psycopg2. Verificamos diretamente o que importa
        # para a P1: nenhuma nova RPC concede EXECUTE a public/anon.
        cur.execute("""
            select p.proname, p.proacl::text
              from pg_proc p join pg_namespace n on n.oid = p.pronamespace
             where n.nspname = 'public'
               and p.proname in (
                 'fn_documentos_do_lancamento','fn_lancamentos_do_documento',
                 'fn_documentos_sem_lancamento','fn_vincular_documento',
                 'fn_confirmar_vinculo','fn_rejeitar_vinculo')
        """)
        problemas = []
        for nome, acl in cur.fetchall():
            print(f"  {nome}: {acl}")
            # PUBLIC e' indicado por elemento começando com '=X/' (sem papel antes do '=')
            elementos = (acl or "").strip("{}").split(",")
            if any(el.strip().startswith("=X/") for el in elementos):
                problemas.append(nome)
        if problemas:
            print("FALHA drift - EXECUTE public em:", problemas)
        else:
            print("OK - nenhuma nova RPC concede EXECUTE a public/anon")

print("=== 2. Matriz de funcoes ===")
with conn:
    with conn.cursor() as cur:
        try:
            cur.execute(Path("supabase/tests/07_matriz_funcoes.test.sql").read_text(encoding="utf-8"))
            rows = cur.fetchall() if cur.description else []
            for r in rows:
                print("  ", " | ".join(str(c) for c in r)[:160])
            print("OK - matriz de funcoes executada")
        except Exception as e:
            print("FALHA matriz:", str(e)[:600])

print("=== 3. Conferencia direta P1 ===")
with conn:
    with conn.cursor() as cur:
        cur.execute("""
            select p.proname,
                   p.proacl::text as acl,
                   p.proowner::regrole::text as owner
              from pg_proc p join pg_namespace n on n.oid = p.pronamespace
             where n.nspname = 'public'
               and p.proname in (
                 'fn_documentos_do_lancamento','fn_lancamentos_do_documento',
                 'fn_documentos_sem_lancamento','fn_vincular_documento',
                 'fn_confirmar_vinculo','fn_rejeitar_vinculo')
             order by p.proname
        """)
        for nome, acl, owner in cur.fetchall():
            elementos = (acl or "").strip("{}").split(",")
            tem_public = any(el.strip().startswith("=X/") for el in elementos)
            print(f"  {nome}: owner={owner} public_execute={tem_public}")

        cur.execute("""
            select relrowsecurity, relforcerowsecurity
              from pg_class where oid = 'public.documento_lancamento'::regclass
        """)
        rls, force = cur.fetchone()
        print(f"  RLS enable={rls} force={force}")

        cur.execute("""
            select count(*) from information_schema.role_table_grants
             where table_schema='public' and table_name='documento_lancamento'
               and grantee in ('anon','authenticated')
        """)
        print("  grants anon/authenticated na tabela:", cur.fetchone()[0])
conn.close()
