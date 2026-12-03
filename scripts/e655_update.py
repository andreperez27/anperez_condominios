"""Executa UNICAMENTE o UPDATE autorizado no DEV (E6.5.5).

Nenhuma outra escrita. A senha vem de PGPASSWORD, nunca como argumento.
"""
import os, sys
sys.stdout.reconfigure(encoding='utf-8', errors='replace')
import psycopg2
UUID = '11111111-1111-1111-1111-111111111111'
NOME_ATUAL = 'Condominio Residencial Exemplo'
NOME_NOVO = 'Residencial Quinta da Niágara'
sql = """UPDATE public.condominios
SET nome = %s
WHERE id = %s
  AND nome = %s"""
c = psycopg2.connect(host='db.hjaknwsxarykuvjftbte.supabase.co', port=5432,
                     user='postgres', password=os.environ.get('PGPASSWORD', ''),
                     dbname='postgres', connect_timeout=30)
c.autocommit = True
cur = c.cursor()
cur.execute(sql, (NOME_NOVO, UUID, NOME_ATUAL))
linhas = cur.rowcount
c.close()
print('LINHAS_ATUALIZADAS', linhas)
if linhas != 1:
    raise SystemExit('RESULTADO INESPERADO — interrompendo sem qualquer compensacao')
