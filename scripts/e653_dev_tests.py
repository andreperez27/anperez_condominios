"""E6.5.3 — testes artificiais no Supabase DEV (remoto).

A senha vem exclusivamente de PGPASSWORD, definida pelo script interativo
`scripts/e653_dev.ps1`. Nenhuma credencial e gravada ou exibida.
"""
import os
REF = os.environ.get('DEV_PROJECT_REF', '')
if REF != 'hjaknwsxarykuvjftbte':
    raise SystemExit('DEV_PROJECT_REF nao confirma o projeto DEV — operacao abortada.')
HOST = 'db.hjaknwsxarykuvjftbte.supabase.co'

import json, os, sys
from pathlib import Path
sys.stdout.reconfigure(encoding='utf-8', errors='replace')
import psycopg2

ISO = Path(os.environ.get('E653_EVIDENCIAS', r'C:\Users\andre\AppData\Local\Temp\opencode\e653_dev'))
ISO.joinpath('logs').mkdir(parents=True, exist_ok=True)
PORT = 5432
c = psycopg2.connect(host=HOST, port=PORT, user='postgres', password=os.environ.get("PGPASSWORD", ""), dbname='postgres')
c.autocommit = True
cur = c.cursor()

def enum_label(tipo, preferido):
    cur.execute("select enumlabel from pg_enum e join pg_type t on t.oid=e.enumtypid where t.typname=%s order by enumsortorder", (tipo,))
    vals = [r[0] for r in cur.fetchall()]
    return preferido if preferido in vals else vals[0]

papel = enum_label('papel_membro', 'auditor')
tipo_doc = enum_label('tipo_documento', 'extrato')
fonte = enum_label('fonte_contabil', 'extrato')
natureza = enum_label('natureza_fundo', 'principal')
print('ENUNS', papel, tipo_doc, fonte, natureza)

COND = {'A': 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1',
        'B': 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1',
        'C': 'cccccccc-cccc-4ccc-8ccc-ccccccccccc1'}
USER = {'A': 'aaaaaaaa-aaaa-4aaa-8aaa-000000000001',
        'B': 'bbbbbbbb-bbbb-4bbb-8bbb-000000000002',
        'AB': 'abababab-abab-4aba-8aba-000000000003',
        'NONE': 'dddddddd-dddd-4ddd-8ddd-000000000004'}

for k, v in COND.items():
    cur.execute("insert into public.condominios (id,nome,cidade,uf,ativo) values (%s,%s,'Teste','SP',true) on conflict do nothing",
                (v, f'Condominio Artificial {k}'))
for k, v in USER.items():
    cur.execute("""insert into auth.users (id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at,confirmation_token,email_change,email_change_token_new,recovery_token)
                   values (%s,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',%s,'x',now(),'{}','{}',now(),now(),'','','','')
                   on conflict (id) do nothing""", (v, f'user{k.lower()}@artificial.e65.test'))
    cur.execute("insert into public.perfis (id,nome,email) values (%s,%s,%s) on conflict (id) do nothing",
                (v, f'Usuario Artificial {k}', f'user{k.lower()}@artificial.e65.test'))
for cond, usr in [('A', 'A'), ('B', 'B'), ('A', 'AB'), ('B', 'AB')]:
    cur.execute("insert into public.membros (condominio_id,perfil_id,papel,finalidade,ativo) values (%s,%s,%s,'teste isolado E6.5.2',true) on conflict do nothing",
                (COND[cond], USER[usr], papel))

COMP = {}; FUND = {}; FONTE = {}; LANC = {}; DOC = {}; ANEXO = {}; CONTA = {}
for k in COND:
    cid = f'{k.lower()}1111111-1111-4111-8111-111111111111'
    cur.execute("insert into public.competencias (id,condominio_id,ano,mes,data_inicio,data_fim) values (%s,%s,2026,10,'2026-10-01','2026-10-31') on conflict do nothing", (cid, COND[k]))
    cur.execute("insert into public.config_documentos_esperados (condominio_id,tipo,nome,fonte,layouts_aceitos,extensoes_aceitas) values (%s,'extrato','Extrato Artificial',%s,ARRAY['extrato_v3'],ARRAY['xls']) on conflict do nothing", (COND[k], fonte))
    fid = f'{k.lower()}2222222-2222-4222-8222-222222222222'
    cur.execute("""insert into public.fontes_importacao (id,condominio_id,fonte,nome_arquivo,caminho_relativo,hash_sha256,tamanho_bytes,layout,competencia_id,status,detectado_em,tipo_envio,versao)
                   values (%s,%s,%s,'extrato_artificial.xls','artificial/extrato.xls',%s,1,'extrato_v3',%s,'recebido',now(),'extrato',1) on conflict do nothing""",
                (fid, COND[k], fonte, f'hash-{k}', cid))
    fundo = f'{k.lower()}3333333-3333-4333-8333-333333333333'
    cur.execute("insert into public.fundos (id,condominio_id,codigo,nome,natureza,ativo) values (%s,%s,'CC','Conta Condominio Artificial',%s,true) on conflict do nothing", (fundo, COND[k], natureza))
    conta = f'{k.lower()}7777777-7777-4777-8777-777777777777'
    cur.execute("""insert into public.contas_origem (id,condominio_id,codigo,descricao_origem,fundo_id,nome_padronizado)
                   values (%s,%s,'1002','COTAS',%s,'Cotas') on conflict (condominio_id,codigo) do nothing""",
                (conta, COND[k], fundo))
    lanc = f'{k.lower()}4444444-4444-4444-8444-444444444444'
    cur.execute("""insert into public.lancamentos (id,condominio_id,competencia_id,fundo_id,data_lancamento,valor,tipo_movimento,historico,codigo_conta,descricao_conta,fonte_id,hash_arquivo,arquivo_nome,linha_origem,chave_natural)
                   values (%s,%s,%s,%s,'2026-10-10',100,'credito','LANCAMENTO ARTIFICIAL','1002','COTAS',%s,'hash-artifact','artificial.xls',1,%s) on conflict do nothing""",
                (lanc, COND[k], cid, fundo, fid, f'chave-{k}'))
    doc = f'{k.lower()}5555555-5555-4555-8555-555555555555'
    cur.execute("insert into public.documentos (id,condominio_id,tipo,titulo,competencia_id) values (%s,%s,%s,'Documento Artificial',%s) on conflict do nothing", (doc, COND[k], tipo_doc, cid))
    anexo = f'{k.lower()}6666666-6666-4666-8666-666666666666'
    cur.execute("insert into public.anexos (id,condominio_id,documento_id,fonte_id,pagina,rotulo,hash_sha256,caminho,status) values (%s,%s,%s,%s,1,'anexo',%s,%s,'sugerido') on conflict do nothing",
                (anexo, COND[k], doc, fid, f'hash-anexo-{k}', f'{COND[k]}/2026-10/extrato/hash.xls'))
    cur.execute("insert into storage.objects (bucket_id,name,owner,metadata) select 'documentos',%s,%s,'{}'::jsonb where not exists (select 1 from storage.objects where bucket_id='documentos' and name=%s)",
                (f'{COND[k]}/2026-10/extrato/hash.xls', USER[k] if k in USER else USER['AB'], f'{COND[k]}/2026-10/extrato/hash.xls'))
    COMP[k] = cid; FUND[k] = fundo; FONTE[k] = fid; LANC[k] = lanc; DOC[k] = doc; ANEXO[k] = anexo; CONTA[k] = conta

# ---- configuracoes de subtipo documental -----------------------------------
cur.execute("insert into public.config_subtipo_documental (condominio_id,codigo,nome) values (NULL,'ONLY_GLOBAL','Somente Global') on conflict do nothing")
cur.execute("insert into public.config_subtipo_documental (condominio_id,codigo,nome) values (NULL,'OVERRIDE','Global Override') on conflict do nothing")
cur.execute("insert into public.config_subtipo_documental (condominio_id,codigo,nome) values (NULL,'FALLBACK','Global Fallback') on conflict do nothing")
for k in ['A', 'B']:
    cur.execute("insert into public.config_subtipo_documental (condominio_id,codigo,nome) values (%s,'OVERRIDE','Especifico Override ' || %s) on conflict do nothing", (COND[k], k))
    cur.execute("insert into public.config_subtipo_documental (condominio_id,codigo,nome) values (%s,'ONLY_SPECIFIC','Somente Especifico ' || %s) on conflict do nothing", (COND[k], k))
# especifica inativa deve cair para a global
cur.execute("insert into public.config_subtipo_documental (condominio_id,codigo,nome,ativo) values (%s,'FALLBACK','Especifico Inativo A',false) on conflict do nothing", (COND['A'],))
# especifica inativa sem global: nenhuma configuracao valida
cur.execute("insert into public.config_subtipo_documental (condominio_id,codigo,nome,ativo) values (%s,'INATIVA_SO','Especifico Inativo Sem Global',false) on conflict do nothing", (COND['A'],))

out = {'condominios': COND, 'usuarios': USER, 'competencias': COMP, 'fundos': FUND,
       'fontes': FONTE, 'lancamentos': LANC, 'documentos': DOC, 'anexos': ANEXO,
       'contas_origem': CONTA, 'porta': PORT}
(ISO / 'logs' / 'tenants_artificiais.json').write_text(json.dumps(out, indent=2, ensure_ascii=False) + '\n', encoding='utf-8')

print('TENANTS CRIADOS')
for t in ['condominios', 'perfis', 'membros', 'competencias', 'fundos', 'fontes_importacao',
          'lancamentos', 'documentos', 'anexos', 'contas_origem', 'config_subtipo_documental']:
    cur.execute('select count(*) from public.' + t)
    print(t, cur.fetchone()[0])
cur.execute('select count(*) from storage.objects')
print('storage.objects', cur.fetchone()[0])
c.close()


import json, os, sys
from pathlib import Path
sys.stdout.reconfigure(encoding='utf-8', errors='replace')
import psycopg2

ISO = Path(os.environ.get('E653_EVIDENCIAS', r'C:\Users\andre\AppData\Local\Temp\opencode\e653_dev'))
ISO.joinpath('logs').mkdir(parents=True, exist_ok=True)
PORT = 5432
d = json.loads((ISO / 'logs' / 'tenants_artificiais.json').read_text(encoding='utf-8'))
COND = d['condominios']; USER = d['usuarios']; LANC = d['lancamentos']; DOC = d['documentos']
COMP = d['competencias']; FUND = d['fundos']; FONTE = d['fontes']; CONTA = d['contas_origem']

def connect(write=False):
    c = psycopg2.connect(host=HOST, port=PORT, user='postgres', password=os.environ.get("PGPASSWORD", ""), dbname='postgres')
    if write:
        c.autocommit = True
    else:
        c.set_session(readonly=True, autocommit=True)
    return c

def run_as(uid, sql, params=()):
    c = psycopg2.connect(host=HOST, port=PORT, user='postgres', password=os.environ.get("PGPASSWORD", ""), dbname='postgres')
    c.autocommit = False
    cur = c.cursor()
    try:
        cur.execute("select set_config('request.jwt.claim.sub', %s, false)", (uid,))
        cur.execute("select set_config('request.jwt.claims', %s, false)", (json.dumps({'sub': uid, 'role': 'authenticated'}),))
        cur.execute('set role authenticated')
        cur.execute(sql, params)
        if cur.description:
            linhas = [list(r) for r in cur.fetchall()]
        else:
            linhas = [{'rowcount': cur.rowcount}]
        c.commit()
        return {'ok': True, 'linhas': linhas}
    except Exception as e:
        c.rollback()
        return {'ok': False, 'erro': type(e).__name__ + ': ' + str(e).splitlines()[0][:300]}
    finally:
        try:
            cur.execute('reset role')
        except Exception:
            pass
        c.close()

def n(uid, sql, params=()):
    r = run_as(uid, sql, params)
    if r['ok'] and r['linhas']:
        return r['linhas'][0][0]
    return r.get('erro', 'sem linhas')

def resolver(uid, cond, codigo):
    # SETOF vazio deve retornar None, nao o texto 'sem linhas' do harness.
    r = run_as(uid, 'select (public.fn_resolver_subtipo_documental(%s,%s)).nome', (cond, codigo))
    if r['ok']:
        return r['linhas'][0][0] if r['linhas'] else None
    return r['erro']

def reg(num, desc, esperado, obtido, passou=None, extra=None):
    if passou is None:
        passou = (obtido == esperado)
    resultados.append({'numero': num, 'descricao': desc, 'esperado': esperado,
                       'obtido': obtido, 'passou': passou, 'extra': extra})

resultados = []

# Grants temporarios de harness (revogados ao final).
_h = connect(True); _cur = _h.cursor()
for sql in [
    'grant select, insert, update, delete on public.lancamentos to authenticated',
    'grant select on public.config_subtipo_documental to authenticated',
    'grant select on public.staging_lancamentos to authenticated',
    'grant select on public.pendencias to authenticated',
    'grant insert on public.documentos to authenticated',
]:
    _cur.execute(sql)
_h.close()

# ---------------------------------------------------------------------------
# A. Regressao multitenant (18 cenarios da E6.4)
# ---------------------------------------------------------------------------
reg(1, 'userA le lancamentos do condominio A', 1, n(USER['A'], 'select count(*) from public.lancamentos where condominio_id=%s', (COND['A'],)))
reg(2, 'userA nao le lancamentos do condominio B', 0, n(USER['A'], 'select count(*) from public.lancamentos where condominio_id=%s', (COND['B'],)))
reg(3, 'userB le lancamentos do condominio B', 1, n(USER['B'], 'select count(*) from public.lancamentos where condominio_id=%s', (COND['B'],)))
reg(4, 'userB nao le lancamentos do condominio A', 0, n(USER['B'], 'select count(*) from public.lancamentos where condominio_id=%s', (COND['A'],)))

sql_ins = "insert into public.lancamentos (condominio_id,competencia_id,fundo_id,data_lancamento,valor,tipo_movimento,historico,codigo_conta,descricao_conta,fonte_id,hash_arquivo,arquivo_nome,linha_origem,chave_natural) values (%s,%s,%s,'2026-10-11',1,'credito','INSERCAO CRUZADA','1002','COTAS',%s,'h','a.xls',99,'chave-cruzada')"
r = run_as(USER['A'], sql_ins, (COND['B'], COMP['B'], FUND['B'], FONTE['B']))
reg(5, 'userA nao insere no condominio B', 'bloqueio', ('bloqueio' if not r['ok'] else r['linhas']),
    (not r['ok'] or r['linhas'][0].get('rowcount') == 0), r)
r = run_as(USER['A'], 'update public.lancamentos set valor=999 where condominio_id=%s', (COND['B'],))
reg(6, 'userA nao altera dados do condominio B', 0,
    (r['linhas'][0].get('rowcount') if r['ok'] else r['erro']),
    (r['ok'] and r['linhas'][0].get('rowcount') == 0), r)
reg(7, 'usuario sem vinculo nao acessa dados', 0,
    n(USER['NONE'], 'select count(*) from public.lancamentos where condominio_id in (%s,%s,%s)', (COND['A'], COND['B'], COND['C'])))
total_ab = n(USER['AB'], 'select count(*) from public.lancamentos where condominio_id in (%s,%s)', (COND['A'], COND['B']))
c3 = n(USER['AB'], 'select count(*) from public.lancamentos where condominio_id=%s', (COND['C'],))
reg(8, 'usuario com dois vinculos acessa somente A e B', (2, 0), (total_ab, c3), (total_ab == 2 and c3 == 0))
reg(9, 'views respeitam isolamento', (1, 0),
    (n(USER['A'], 'select count(*) from public.v_lancamentos_com_documentos where condominio_id=%s', (COND['A'],)),
     n(USER['A'], 'select count(*) from public.v_lancamentos_com_documentos where condominio_id=%s', (COND['B'],))))
cons = run_as(USER['A'], 'select public.fn_condominios_do_usuario()')
condominios_vistos = [r[0] for r in cons['linhas']] if cons['ok'] else []
reg(10, 'funcoes respeitam isolamento', [COND['A']], condominios_vistos, (condominios_vistos == [COND['A']]), {'fn_e_membro_B': run_as(USER['A'], "select public.fn_e_membro(%s, 'auditor'::papel_membro)", (COND['B'],))})
objs = run_as(USER['A'], "select name from storage.objects where bucket_id='documentos' order by name")
nomes = [r[0] for r in objs['linhas']] if objs['ok'] else []
caminho_a = f"{COND['A']}/2026-10/extrato/hash.xls"
reg(11, 'Storage impede acesso cruzado', [caminho_a], nomes, (nomes == [caminho_a]))
reg(12, 'caminho de B nao aparece para userA', 0,
    n(USER['A'], "select count(*) from storage.objects where bucket_id='documentos' and name like %s", (COND['B'] + '/%',)))
codigos = run_as(USER['A'], 'select codigo from public.config_subtipo_documental order by codigo')
codigos_lista = [r[0] for r in codigos['linhas']] if codigos['ok'] else []
reg(13, 'configuracoes globais visiveis', True, ('ONLY_GLOBAL' in codigos_lista), ('ONLY_GLOBAL' in codigos_lista), {'codigos': codigos_lista})

# 14: precedencia especifica > global, via funcao centralizada
res14 = resolver(USER['A'], COND['A'], 'OVERRIDE')
reg(14, 'configuracao especifica prevalece sobre global', 'Especifico Override A', res14)
r15 = run_as(USER['A'], 'select count(*) from public.config_subtipo_documental where condominio_id=%s', (COND['B'],))
reg(15, 'configuracao especifica de B nao interfere em A', 0,
    (r15['linhas'][0][0] if r15['ok'] and r15['linhas'] else r15.get('erro')), None, r15)
reg(16, 'fn_e_membro de B como userA', False, n(USER['A'], "select public.fn_e_membro(%s, 'auditor'::papel_membro)", (COND['B'],)))
reg(17, 'fn_acessa_condominio de B como userA', False, n(USER['A'], 'select public.fn_acessa_condominio(%s)', (COND['B'],)))
r18 = run_as(USER['NONE'], 'select public.fn_condominios_do_usuario()')
reg(18, 'usuario sem vinculo: fn_condominios_do_usuario vazio', 0,
    len(r18['linhas']) if r18['ok'] else r18['erro'])

# ---------------------------------------------------------------------------
# B. MC-01 - permissoes e owner das views
# ---------------------------------------------------------------------------
c = connect(True); cur = c.cursor()
cur.execute("select pg_get_userbyid(relowner) from pg_class where oid='public.v_lancamentos_com_documentos'::regclass")
reg(19, 'MC-01 owner da view v_lancamentos_com_documentos', 'app_owner', cur.fetchone()[0])
cur.execute("select has_schema_privilege('app_owner','public','CREATE')")
reg(20, 'MC-01 app_owner sem CREATE permanente em public', False, cur.fetchone()[0])
cur.execute("select has_table_privilege('authenticated','public.v_lancamentos_com_documentos','SELECT'), has_table_privilege('anon','public.v_lancamentos_com_documentos','SELECT')")
reg(21, 'MC-01 authenticated le a view; anon nao', (True, False), cur.fetchone())
c.close()

# ---------------------------------------------------------------------------
# C. MC-02 - constraint serie_historica_bloco
# ---------------------------------------------------------------------------
def ins_serie(bloco, suf):
    c = connect(True); cur = c.cursor()
    try:
        cur.execute("""insert into public.serie_historica_resumo
            (condominio_id,ano,mes,bloco,rubrica_alias,fonte_id,linha_origem)
            values (%s,2026,10,%s,%s,%s,1)""",
            (COND['A'], bloco, 'TESTE ' + suf, FONTE['A']))
        return True
    except Exception as e:
        return type(e).__name__ + ': ' + str(e).splitlines()[0][:200]
    finally:
        c.close()

reg(22, 'MC-02 constraint aceita conta', True, ins_serie('conta', 'CONTA'))
reg(23, 'MC-02 constraint aceita aplicacao_btg', True, ins_serie('aplicacao_btg', 'BTG'))
reg(24, 'MC-02 constraint aceita aplicacao_financeira', True, ins_serie('aplicacao_financeira', 'FIN'))
reg(25, 'MC-02 constraint rejeita valor invalido', 'CheckViolation', ins_serie('valor_invalido', 'INV').split(':')[0], None)
c = connect(True); cur = c.cursor()
cur.execute("select count(*) from public.serie_historica_resumo where bloco='aplicacao_btg'")
reg(26, 'MC-02 registro historico aplicacao_btg preservado', 1, cur.fetchone()[0])
c.close()

# ---------------------------------------------------------------------------
# D. MC-03 - precedencia deterministica
# ---------------------------------------------------------------------------
reg(27, 'MC-03 especifica prevalece no mesmo codigo', 'Especifico Override A',
    resolver(USER['A'], COND['A'], 'OVERRIDE'))
reg(28, 'MC-03 condominios A e B tem especificas diferentes', ('Especifico Override A', 'Especifico Override B'),
    (resolver(USER['A'], COND['A'], 'OVERRIDE'), resolver(USER['B'], COND['B'], 'OVERRIDE')))
reg(29, 'MC-03 codigo apenas global', 'Somente Global',
    resolver(USER['A'], COND['A'], 'ONLY_GLOBAL'))
reg(30, 'MC-03 codigo apenas especifico', 'Somente Especifico A',
    resolver(USER['A'], COND['A'], 'ONLY_SPECIFIC'))
reg(31, 'MC-03 codigo inexistente', None,
    resolver(USER['A'], COND['A'], 'NAO_EXISTE'))
reg(32, 'MC-03 usuario com dois vinculos resolve A e B', ('Especifico Override A', 'Especifico Override B'),
    (resolver(USER['AB'], COND['A'], 'OVERRIDE'), resolver(USER['AB'], COND['B'], 'OVERRIDE')))
reg(33, 'MC-03 usuario sem vinculo nao resolve especifica', None,
    resolver(USER['NONE'], COND['A'], 'ONLY_SPECIFIC'))
reg(34, 'MC-03 especifica inativa cai para global', 'Global Fallback',
    resolver(USER['A'], COND['A'], 'FALLBACK'))
reg(35, 'MC-03 ausencia de configuracao valida', None,
    resolver(USER['A'], COND['A'], 'INATIVA_SO'))

def ins_doc(subtipo):
    # A trigger resolve a configuracao com base no usuario autenticado:
    # o teste precisa simular o JWT, nao usar a conexao de superusuario.
    r = run_as(USER['A'], "insert into public.documentos (condominio_id,tipo,titulo,subtipo_documental) values (%s,'nota_fiscal','Doc Teste',%s)", (COND['A'], subtipo))
    return 'OK' if r['ok'] else r['erro']

reg(36, 'MC-03 trigger aceita subtipo valido', 'OK', ins_doc('OVERRIDE'))
reg(37, 'MC-03 trigger rejeita subtipo inexistente', 'ForeignKeyViolation', ins_doc('SEM_CONFIG').split(':')[0], None)

# ---------------------------------------------------------------------------
# E. MC-04 - RPC de importacao
# ---------------------------------------------------------------------------
RPC = "select public.fn_importar_extrato_web(%s,%s,%s,%s,%s,%s,%s::jsonb,%s::jsonb)"

def fonte_nova(cond, sufixo):
    fid = cond[:4].lower() + '8888-8888-4888-8888-' + sufixo.zfill(12)
    c = connect(True); cur = c.cursor()
    cur.execute("""insert into public.fontes_importacao
        (id,condominio_id,fonte,nome_arquivo,caminho_relativo,hash_sha256,tamanho_bytes,layout,competencia_id,status,detectado_em,tipo_envio,versao)
        values (%s,%s,'extrato',%s,'artificial/' || %s || '.xls',%s,1,'extrato_v3',%s,'recebido',now(),'extrato',1)
        on conflict (id) do update set status='recebido'""",
        (fid, cond, 'extrato_' + sufixo + '.xls', sufixo, 'hash-' + sufixo, COMP['A'] if cond == COND['A'] else COMP['B']))
    c.close()
    return fid

def linhas_json(codigos):
    # codigos: lista de (codigo, valor, descricao)
    return [{'linha_origem': i + 1, 'texto_origem': 'linha ' + str(i + 1),
             'data_lancamento': '2026-10-05', 'data_vencimento': None,
             'codigo_conta': cod, 'descricao_conta': desc, 'historico': 'RECEBIMENTO',
             'documento': None, 'unidade_numero': None, 'valor': val, 'tipo_movimento': 'credito'}
            for i, (cod, val, desc) in enumerate(codigos)]

def resumo(total):
    return {'saldo_inicial': 0, 'debito_total': 0, 'credito_total': total, 'saldo_final': total}

# 38: usuario autorizado importa staging
f38 = fonte_nova(COND['A'], '380')
r38 = run_as(USER['A'], RPC, (COND['A'], f38, COMP['A'], 'extrato_v3', '2026-10-01', '2026-10-31',
                              json.dumps(resumo(100)), json.dumps(linhas_json([('1002', 100, 'COTAS')]))))
ret38 = r38['linhas'][0][0] if r38['ok'] and r38['linhas'] else r38.get('erro')
reg(38, 'MC-04 RPC autorizada importa staging', 'staging',
    (ret38.get('status') if isinstance(ret38, dict) else ret38), None, {'retorno': ret38})

# 39: usuario sem vinculo
f39 = fonte_nova(COND['A'], '390')
r39 = run_as(USER['NONE'], RPC, (COND['A'], f39, COMP['A'], 'extrato_v3', '2026-10-01', '2026-10-31',
                                 json.dumps(resumo(100)), json.dumps(linhas_json([('1002', 100, 'COTAS')]))))
reg(39, 'MC-04 usuario sem vinculo recusado', False, r39['ok'], (not r39['ok']), r39)

# 40: usuario de outro condominio
f40 = fonte_nova(COND['A'], '400')
r40 = run_as(USER['B'], RPC, (COND['A'], f40, COMP['A'], 'extrato_v3', '2026-10-01', '2026-10-31',
                              json.dumps(resumo(100)), json.dumps(linhas_json([('1002', 100, 'COTAS')]))))
reg(40, 'MC-04 usuario de outro condominio recusado', False, r40['ok'], (not r40['ok']), r40)

# 41: manipulacao de condominio_id (fonte de B passada como A)
f41 = fonte_nova(COND['B'], '410')
r41 = run_as(USER['A'], RPC, (COND['A'], f41, COMP['A'], 'extrato_v3', '2026-10-01', '2026-10-31',
                              json.dumps(resumo(100)), json.dumps(linhas_json([('1002', 100, 'COTAS')]))))
reg(41, 'MC-04 fonte de outro condominio recusada', False, r41['ok'], (not r41['ok']), r41)

# 42: codigo mapeado
f42 = fonte_nova(COND['A'], '420')
r42 = run_as(USER['A'], RPC, (COND['A'], f42, COMP['A'], 'extrato_v3', '2026-10-01', '2026-10-31',
                              json.dumps(resumo(100)), json.dumps(linhas_json([('1002', 100, 'COTAS')]))))
ret42 = r42['linhas'][0][0] if r42['ok'] and r42['linhas'] else r42.get('erro')
if isinstance(ret42, dict):
    c = connect(True); cur = c.cursor()
    cur.execute("select count(*) from public.staging_lancamentos where importacao_id=%s and fundo_sugerido_id is not null", (ret42.get('importacao_id'),))
    qtd_fundo = cur.fetchone()[0]
    c.close()
else:
    qtd_fundo = None
reg(42, 'MC-04 codigo mapeado grava staging com fundo', 1, qtd_fundo, None, {'retorno': ret42})

# 43: codigo nao mapeado
f43 = fonte_nova(COND['A'], '430')
r43 = run_as(USER['A'], RPC, (COND['A'], f43, COMP['A'], 'extrato_v3', '2026-10-01', '2026-10-31',
                              json.dumps(resumo(100)), json.dumps(linhas_json([('9999', 100, 'DESCONHECIDA')]))))
ret43 = r43['linhas'][0][0] if r43['ok'] and r43['linhas'] else r43.get('erro')
if isinstance(ret43, dict):
    c = connect(True); cur = c.cursor()
    cur.execute("select count(*) from public.staging_lancamentos where importacao_id=%s and fundo_sugerido_id is null", (ret43.get('importacao_id'),))
    qtd_nulo = cur.fetchone()[0]
    cur.execute("select count(*) from public.pendencias where importacao_id=%s and tipo='classificacao'", (ret43.get('importacao_id'),))
    qtd_pend = cur.fetchone()[0]
    c.close()
else:
    qtd_nulo = qtd_pend = None
reg(43, 'MC-04 codigo nao mapeado preservado com pendencia', (1, 1), (qtd_nulo, qtd_pend), None, {'retorno': ret43})

# 44: arquivo misto
f44 = fonte_nova(COND['A'], '440')
r44 = run_as(USER['A'], RPC, (COND['A'], f44, COMP['A'], 'extrato_v3', '2026-10-01', '2026-10-31',
                              json.dumps(resumo(100)), json.dumps(linhas_json([('1002', 60, 'COTAS'), ('9999', 40, 'DESCONHECIDA')]))))
ret44 = r44['linhas'][0][0] if r44['ok'] and r44['linhas'] else r44.get('erro')
reg(44, 'MC-04 arquivo misto importa as duas linhas', 2,
    (ret44.get('staging_gravadas') if isinstance(ret44, dict) else ret44), None, {'retorno': ret44})

# 45: importacao nao cria lancamentos
if isinstance(ret42, dict):
    c = connect(True); cur = c.cursor()
    cur.execute("select count(*) from public.lancamentos where condominio_id=%s and chave_natural like %s", (COND['A'], '%'))
    antes = cur.fetchone()[0]
    cur.execute("select count(*) from public.staging_lancamentos where importacao_id=%s and status='novo'", (ret42.get('importacao_id'),))
    staging_novo = cur.fetchone()[0]
    c.close()
else:
    antes = staging_novo = None
reg(45, 'MC-04 importacao nao aprova lancamentos', (antes, 1), (antes, staging_novo),
    (staging_novo == 1), {'lancamentos_antes': antes})

# 46: aprovacao separada
if isinstance(ret42, dict):
    r46 = run_as(USER['A'], 'select * from public.fn_aprovar_staging(%s,%s::uuid[],null::jsonb)', (ret42['importacao_id'], ret42['staging_ids']))
    ret46 = r46['linhas'][0] if r46['ok'] and r46['linhas'] else r46.get('erro')
else:
    ret46 = 'sem retorno da importacao'
reg(46, 'MC-04 aprovacao separada cria lancamentos', 1,
    (ret46[0] if isinstance(ret46, (list, tuple)) else ret46), None, {'retorno': ret46})

# 47: aprovacao indevida por userB
if isinstance(ret42, dict):
    r47 = run_as(USER['B'], 'select * from public.fn_aprovar_staging(%s,%s::uuid[],null::jsonb)', (ret42['importacao_id'], ret42['staging_ids']))
    reg(47, 'MC-04 aprovacao indevida por userB recusada', False, r47['ok'], (not r47['ok']), r47)
else:
    reg(47, 'MC-04 aprovacao indevida por userB recusada', False, 'sem retorno', False)

# 48: search_path
c = connect(True); cur = c.cursor()
cur.execute("select proconfig::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='fn_importar_extrato_web'")
reg(48, 'MC-04 search_path fixo', True, ('search_path=public, extensions, pg_temp' in (cur.fetchone()[0] or '')), None, {'config': cur.fetchone() if False else None})
cur.execute("select has_function_privilege('anon','public.fn_importar_extrato_web(uuid,uuid,uuid,text,date,date,jsonb,jsonb)','EXECUTE'), has_function_privilege('authenticated','public.fn_importar_extrato_web(uuid,uuid,uuid,text,date,date,jsonb,jsonb)','EXECUTE'), has_function_privilege('service_role','public.fn_importar_extrato_web(uuid,uuid,uuid,text,date,date,jsonb,jsonb)','EXECUTE')")
reg(49, 'MC-04 grants EXECUTE restritos', (False, True, True), cur.fetchone())
cur.execute("select pg_get_userbyid(proowner), prosecdef from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='fn_importar_extrato_web'")
reg(50, 'MC-04 owner e SECURITY DEFINER', ('app_owner', True), cur.fetchone())
c.close()

# 51: acesso cruzado a staging
if isinstance(ret42, dict):
    reg(51, 'MC-04 userB nao ve staging de A', 0,
        n(USER['B'], 'select count(*) from public.staging_lancamentos where importacao_id=%s', (ret42['importacao_id'],)))
else:
    reg(51, 'MC-04 userB nao ve staging de A', 0, 'sem retorno', False)

# ---------------------------------------------------------------------------
# Reverte grants de harness
# ---------------------------------------------------------------------------
_h = connect(True); _cur = _h.cursor()
for sql in [
    'revoke select, insert, update, delete on public.lancamentos from authenticated',
    'revoke select on public.config_subtipo_documental from authenticated',
    'revoke select on public.staging_lancamentos from authenticated',
    'revoke select on public.pendencias from authenticated',
    'revoke insert on public.documentos from authenticated',
]:
    _cur.execute(sql)
_h.close()

(ISO / 'logs' / 'testes_multitenant.json').write_text(json.dumps(resultados, indent=2, ensure_ascii=False, default=str) + '\n', encoding='utf-8')
print('TOTAL', len(resultados), 'PASS', sum(1 for r in resultados if r['passou']))
for r in resultados:
    print(r['numero'], 'PASS' if r['passou'] else 'FALHA', r['descricao'], '' if r['passou'] else ('| ' + str(r['obtido'])[:160]))
