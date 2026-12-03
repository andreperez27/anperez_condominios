"""Pre-check somente leitura do usuario a ser criado no Local (E6.5.4)."""
import sys
sys.stdout.reconfigure(encoding='utf-8', errors='replace')
import psycopg2
EMAIL = 'andre.270378@gmail.com'
c = psycopg2.connect(host='127.0.0.1', port=54322, user='postgres', password='postgres', dbname='postgres', connect_timeout=15)
c.set_session(readonly=True, autocommit=True)
cur = c.cursor()
def n(sql):
    cur.execute(sql); return cur.fetchone()[0]
a = n("select count(*) from auth.users where lower(email)=lower('" + EMAIL + "')")
p = n("select count(*) from public.perfis where lower(email)=lower('" + EMAIL + "')")
v = n("select count(*) from public.membros m join public.perfis p on p.id=m.perfil_id where lower(p.email)=lower('" + EMAIL + "')")
c.close()
print('AUTH', a, 'PERFIL', p, 'VINCULO', v)
if a or p or v:
    raise SystemExit('Conflito: usuario/perfil/vinculo ja existe no Local')
