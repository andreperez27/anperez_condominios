"""Grava perfil e vinculo do usuario no Supabase Local (E6.5.4).

Uso: python scripts/e654_local_grant.py <uuid>
O ID e gerado pelo Auth Local; nenhuma credencial e recebida como argumento.
"""
import sys
sys.stdout.reconfigure(encoding='utf-8', errors='replace')
import psycopg2

if len(sys.argv) != 2:
    raise SystemExit('Uso: e654_local_grant.py <uuid-do-auth-local>')
uid = sys.argv[1]
EMAIL = 'andre.270378@gmail.com'
COND = '11111111-1111-1111-1111-111111111111'
PAPEL = 'auditor'

conn = psycopg2.connect(host='127.0.0.1', port=54322, user='postgres', password='postgres', dbname='postgres')
conn.autocommit = True
cur = conn.cursor()
cur.execute("""insert into public.perfis (id, nome, email)
               values (%s, 'Andre Perez', %s)
               on conflict (id) do nothing""", (uid, EMAIL))
cur.execute("""insert into public.membros (condominio_id, perfil_id, papel, finalidade, ativo)
               values (%s, %s, %s, 'Acesso de desenvolvimento - mesmo usuario de PROD', true)
               on conflict (condominio_id, perfil_id, papel) do nothing""", (COND, uid, PAPEL))
cur.execute("""select p.id::text, p.email, m.condominio_id::text, m.papel::text, m.ativo
               from public.perfis p join public.membros m on m.perfil_id=p.id
               where p.id=%s and m.condominio_id=%s and m.papel=%s""", (uid, COND, PAPEL))
linha = cur.fetchone()
conn.close()
print('LOCAL_PERFIL_VINCULO', linha)
if not linha:
    raise SystemExit('Falha na verificacao final do Local')
