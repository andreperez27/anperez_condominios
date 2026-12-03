"""Validacoes posteriores somente leitura no DEV (E6.5.5)."""
import json, os, sys
sys.stdout.reconfigure(encoding='utf-8', errors='replace')
import psycopg2
UUID = '11111111-1111-1111-1111-111111111111'
EMAIL = 'andre.270378@gmail.com'
c = psycopg2.connect(host='db.hjaknwsxarykuvjftbte.supabase.co', port=5432,
                     user='postgres', password=os.environ.get('PGPASSWORD', ''),
                     dbname='postgres', connect_timeout=30)
c.set_session(readonly=True, autocommit=True)
cur = c.cursor()
def q(sql, p=()):
    cur.execute(sql, p); return [list(r) for r in cur.fetchall()]
d = {}
d['registro'] = q("select id::text, nome, ativo, cidade, uf, atualizado_em::text from public.condominios where id=%s", (UUID,))
d['qtd_uuid'] = q("select count(*) from public.condominios where id=%s", (UUID,))[0][0]
d['vinculo'] = q("""select m.condominio_id::text, m.papel::text, m.ativo, p.email
                    from public.membros m join public.perfis p on p.id=m.perfil_id
                    where lower(p.email)=lower(%s)""", (EMAIL,))
d['condominios'] = q("select id::text, nome, ativo from public.condominios order by nome")
d['v_meus'] = q("select condominio_id::text, nome from public.v_meus_condominios order by nome")
d['policia'] = q("select polname, pg_get_expr(polqual, polrelid) from pg_policy where polrelid='public.condominios'::regclass")
c.close()
print(json.dumps(d, indent=2, ensure_ascii=False))
ids_esperados = {'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc1'}
nomes_abc = {r[0]: r[1] for r in d['condominios'] if r[0] in ids_esperados}
ok = (d['qtd_uuid'] == 1 and d['registro'][0][1] == 'Residencial Quinta da Niágara'
      and d['registro'][0][2] is True and d['vinculo'] == [[UUID, 'auditor', True, EMAIL]]
      and d['v_meus'] == [[UUID, 'Residencial Quinta da Niágara']]
      and nomes_abc == {
          'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1': 'Condominio Artificial A',
          'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1': 'Condominio Artificial B',
          'cccccccc-cccc-4ccc-8ccc-ccccccccccc1': 'Condominio Artificial C'})
print('VALIDACAO_FINAL', 'APROVADA' if ok else 'FALHOU')
if not ok:
    raise SystemExit('Validacao final falhou')
