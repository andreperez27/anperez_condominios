"""Pre-verificacao somente leitura do UUID canonico no DEV (E6.5.5)."""
import json, os, sys
sys.stdout.reconfigure(encoding='utf-8', errors='replace')
import psycopg2
UUID = '11111111-1111-1111-1111-111111111111'
NOME_ATUAL = 'Condominio Residencial Exemplo'
c = psycopg2.connect(host='db.hjaknwsxarykuvjftbte.supabase.co', port=5432,
                     user='postgres', password=os.environ.get('PGPASSWORD', ''),
                     dbname='postgres', connect_timeout=30)
c.set_session(readonly=True, autocommit=True)
cur = c.cursor()
cur.execute("""select id::text, nome, ativo, cidade, uf, atualizado_em::text
               from public.condominios where id=%s""", (UUID,))
linhas = [list(r) for r in cur.fetchall()]
cur.execute("select count(*) from public.condominios where id=%s and nome=%s", (UUID, NOME_ATUAL))
qtd_exata = cur.fetchone()[0]
c.close()
resultado = {'linhas': linhas, 'qtd_uuid': len(linhas), 'qtd_nome_exato': qtd_exata}
print(json.dumps(resultado, ensure_ascii=False))
if len(linhas) != 1 or qtd_exata != 1 or linhas[0][1] != NOME_ATUAL or linhas[0][2] is not True:
    raise SystemExit('DIVERGENCIA NA PRE-VERIFICACAO — execucao abortada')
