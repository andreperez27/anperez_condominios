"""Auditoria SOMENTE LEITURA do Supabase DEV (E6.5.3).

A senha nunca e argumento: vem de PGPASSWORD, exportada pelo script
interativo `scripts/e653_dev.ps1` e limpa ao final. Nenhum dado e escrito
no banco; o unico arquivo gerado e o JSON de evidencias (sem segredos).
"""
import hashlib, json, os, sys
from pathlib import Path

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
import psycopg2

REF_ESPERADO = 'hjaknwsxarykuvjftbte'
HOST = f'db.{REF_ESPERADO}.supabase.co'
SAIDA = Path(os.environ.get('E653_EVIDENCIAS', r'C:\Users\andre\AppData\Local\Temp\opencode\e653_dev'))
SAIDA.mkdir(parents=True, exist_ok=True)

if not os.environ.get('PGPASSWORD'):
    raise SystemExit('PGPASSWORD nao definido — execute pelo script interativo.')

conn = psycopg2.connect(host=HOST, port=5432, user='postgres', dbname='postgres', connect_timeout=30)
conn.set_session(readonly=True, autocommit=True)
cur = conn.cursor()


def escalar(sql):
    cur.execute(sql)
    return cur.fetchone()[0]


def linhas(sql, params=()):
    cur.execute(sql, params)
    return [list(r) for r in cur.fetchall()]


d = {}
d['project_ref'] = REF_ESPERADO
d['host'] = HOST
d['versao'] = escalar('select version()')
cur.execute("select current_database(), current_user, inet_server_addr()::text")
d['conexao'] = list(cur.fetchone())

d['contagens'] = {
    'schemas': escalar("select count(*) from information_schema.schemata"),
    'tabelas_public': escalar("select count(*) from information_schema.tables where table_schema='public'"),
    'colunas_public': escalar("select count(*) from information_schema.columns where table_schema='public'"),
    'views_public': escalar("select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='v'"),
    'funcoes_public': escalar("select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public'"),
    'triggers_public': escalar("select count(*) from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and not t.tgisinternal"),
    'policies_public': escalar("select count(*) from pg_policy p join pg_class c on c.oid=p.polrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname='public'"),
    'constraints_public': escalar("select count(*) from pg_constraint k join pg_namespace n on n.oid=k.connamespace where n.nspname='public'"),
    'indices_public': escalar("select count(*) from pg_index i join pg_class c on c.oid=i.indexrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname='public'"),
    'tabelas_rls_forcadas': escalar("select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and c.relforcerowsecurity"),
    'tabelas_rls_ativas': escalar("select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and c.relrowsecurity"),
    'extensoes': escalar('select count(*) from pg_extension'),
}

d['historico_migrations'] = linhas('select version from supabase_migrations.schema_migrations order by version') if escalar("select to_regclass('supabase_migrations.schema_migrations') is not null") else []
d['tabelas'] = linhas("select table_name from information_schema.tables where table_schema='public' order by 1")
d['views'] = linhas("select c.relname from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='v' order by 1")
d['funcoes_seguranca'] = linhas("select p.proname, pg_get_userbyid(p.proowner), p.prosecdef, p.proconfig::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.prosecdef order by 1")
d['buckets'] = linhas('select id, name, public from storage.buckets order by name') if escalar("select to_regclass('storage.buckets') is not null") else []
d['storage_objetos'] = escalar('select count(*) from storage.objects') if escalar("select to_regclass('storage.objects') is not null") else 0
d['usuarios_auth'] = escalar('select count(*) from auth.users') if escalar("select to_regclass('auth.users') is not null") else 0
d['papeis'] = linhas("select rolname from pg_roles where rolname in ('anon','authenticated','service_role','app_owner','supabase_auth_admin','supabase_storage_admin') order by 1")
d['grants_publico'] = linhas("select table_name, privilege_type from information_schema.role_table_grants where grantee='anon' and table_schema='public' order by 1,2")

# E6.5.4 — conferencia especifica do usuario a ser criado (somente leitura).
EMAIL = 'andre.270378@gmail.com'
COND = '11111111-1111-1111-1111-111111111111'
d['e654_email_auth'] = linhas("select id::text, email, (email_confirmed_at is not null) from auth.users where lower(email)=lower(%s)", (EMAIL,))
d['e654_email_perfil'] = linhas("select id::text, nome, email from public.perfis where lower(email)=lower(%s)", (EMAIL,))
d['e654_vinculos_email'] = linhas("""select m.condominio_id::text, c.nome, m.papel::text, m.ativo
    from public.membros m join public.perfis p on p.id=m.perfil_id
    join public.condominios c on c.id=m.condominio_id
    where lower(p.email)=lower(%s)""", (EMAIL,))
d['e654_condominio'] = linhas("select id::text, nome, ativo from public.condominios where id=%s", (COND,))
d['e654_constraints_perfis'] = linhas("select conname, pg_get_constraintdef(oid) from pg_constraint where conrelid='public.perfis'::regclass order by 1")
d['e654_constraints_membros'] = linhas("select conname, pg_get_constraintdef(oid) from pg_constraint where conrelid='public.membros'::regclass order by 1")
d['e654_papel_enum'] = linhas("select enumlabel from pg_enum e join pg_type t on t.oid=e.enumtypid where t.typname='papel_membro' order by enumsortorder")
d['e654_rls'] = linhas("""select c.relname, c.relrowsecurity, c.relforcerowsecurity from pg_class c
    join pg_namespace n on n.oid=c.relnamespace where n.nspname='public'
    and c.relname in ('perfis','membros','condominios','config_visibilidade') order by 1""")
d['e654_policiais'] = linhas("""select c.relname, pol.polname from pg_policy pol join pg_class c on c.oid=pol.polrelid
    where c.relname in ('perfis','membros','condominios','config_visibilidade') order by 1,2""")
d['e654_visibilidade_auditor'] = linhas("""select condominio_id::text, papel::text, granularidade_max, limiar_minimo_unidades
    from public.config_visibilidade where condominio_id=%s and papel='auditor'""", (COND,))
d['e654_v_meus'] = linhas("select pg_get_viewdef('public.v_meus_condominios'::regclass, true)")

repo = Path(r'G:\Anperez_Condominios\supabase\migrations')
arquivos = sorted(repo.glob('*.sql'))
d['migrations_arquivos'] = len(arquivos)
d['migrations_sha256'] = {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in arquivos}
d['pendentes'] = [p.name for p in arquivos if p.name.split('_')[0] not in {r[0] for r in d['historico_migrations']}]

conn.close()
conteudo = json.dumps(d, indent=2, ensure_ascii=False)
(SAIDA / 'auditoria_dev.json').write_text(conteudo + '\n', encoding='utf-8')
print('AUDITORIA DEV CONCLUIDA')
print('project_ref:', d['project_ref'])
print('versoes no historico:', len(d['historico_migrations']))
print('arquivos de migration:', d['migrations_arquivos'])
print('pendentes:', len(d['pendentes']))
print('tabelas/views/funcoes:', d['contagens']['tabelas_public'], d['contagens']['views_public'], d['contagens']['funcoes_public'])
print('E654 email auth:', d['e654_email_auth'])
print('E654 email perfil:', d['e654_email_perfil'])
print('E654 vinculos:', d['e654_vinculos_email'])
print('E654 condominio:', d['e654_condominio'])
print('E654 visibilidade auditor:', d['e654_visibilidade_auditor'])
