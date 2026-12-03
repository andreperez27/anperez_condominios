"""Aplica o seed SINTETICO (somente configuracao) no Supabase DEV.

Nao contem dado real do condominio. A senha vem de PGPASSWORD, sem
persistencia. Operacao idempotente: o seed usa `on conflict do nothing`.
"""
import os, sys
from pathlib import Path

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
if os.environ.get('DEV_PROJECT_REF') != 'hjaknwsxarykuvjftbte':
    raise SystemExit('DEV_PROJECT_REF nao confirma o projeto DEV — operacao abortada.')
if not os.environ.get('PGPASSWORD'):
    raise SystemExit('PGPASSWORD nao definido — execute pelo script interativo.')

import psycopg2
seed = Path(r'G:\Anperez_Condominios\supabase\seed.sql').read_text(encoding='utf-8')
conn = psycopg2.connect(
    host='db.hjaknwsxarykuvjftbte.supabase.co', port=5432,
    user='postgres', password=os.environ['PGPASSWORD'], dbname='postgres', connect_timeout=30)
conn.autocommit = True
cur = conn.cursor()

# Marcador exigido pela trava da bateria pgTAP. Tabela de teste, com RLS,
# FORCE RLS e revoke triplo — nenhum papel de aplicacao recebe acesso.
cur.execute("""
    create table if not exists public.test_marcador_ambiente (
        nome text primary key,
        valor text not null
    );
    alter table public.test_marcador_ambiente enable row level security;
    alter table public.test_marcador_ambiente force row level security;
    revoke all on public.test_marcador_ambiente from public;
    revoke all on public.test_marcador_ambiente from anon;
    revoke all on public.test_marcador_ambiente from authenticated;
    insert into public.test_marcador_ambiente (nome, valor)
    values ('ambiente', 'anperez_testes')
    on conflict (nome) do nothing;
""")
cur.execute(seed)
conn.close()
print('SEED SINTETICO APLICADO NO DEV')
