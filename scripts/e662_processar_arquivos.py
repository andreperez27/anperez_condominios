"""Invoca o motor de processamento nos quatro documentos já registrados no DEV.

Uso interno de integração (E6.6.2). Credencial lida da CLI em memória, nunca
gravada nem exibida. Project Ref conferido antes de cada chamada.
"""
import json, subprocess, sys
from urllib.request import Request, urlopen
from urllib.error import HTTPError
sys.stdout.reconfigure(encoding='utf-8', errors='replace')

REF = 'hjaknwsxarykuvjftbte'
FONTES = [
    ('extrato', '2022dc95-f814-498c-802a-e4854182c725'),
    ('balancete', '0084b1a4-dba5-4552-b87c-bdd3729ae371'),
    ('despesas_locais', '453e7998-053e-4e34-b5d0-65073235f61e'),
    ('extrato_aplicacao', 'cb1978b8-fc65-499e-bf3f-02b797e1a69c'),
]
RAIZ = r'G:\Anperez_Condominios'


def confirmar_ref():
    p = subprocess.run(['supabase', 'projects', 'list', '-o', 'json'],
                       capture_output=True, text=True, encoding='utf-8',
                       errors='replace', shell=True, cwd=RAIZ)
    dados = json.loads(p.stdout)
    lista = dados if isinstance(dados, list) else dados.get('projects', [])
    if not any(x.get('ref') == REF for x in lista):
        raise SystemExit('PROJECT REF NAO CONFIRMADO — abortado')
    print('PROJECT REF CONFIRMADO:', REF)


def chave_servico():
    p = subprocess.run(['supabase', 'projects', 'api-keys', '--project-ref', REF, '-o', 'json'],
                       capture_output=True, text=True, encoding='utf-8',
                       errors='replace', shell=True, cwd=RAIZ)
    dados = json.loads(p.stdout)
    lista = dados if isinstance(dados, list) else dados.get('keys', [])
    return next((x['api_key'] for x in lista
                 if x.get('name') == 'service_role' and x.get('api_key')), None)


confirmar_ref()
chave = chave_servico()
if not chave:
    raise SystemExit('service_role DEV indisponivel — abortado')

url = f'https://{REF}.supabase.co/functions/v1/processar-documento'
for tipo, fonte_id in FONTES:
    confirmar_ref()
    corpo = json.dumps({'p_fonte_id': fonte_id, 'forcar': '--forcar' in sys.argv}).encode()
    req = Request(url, data=corpo, method='POST', headers={
        'Authorization': 'Bearer ' + chave,
        'apikey': chave,
        'Content-Type': 'application/json',
    })
    try:
        with urlopen(req, timeout=180) as r:
            print(tipo, r.status, r.read().decode('utf-8', errors='replace')[:1200])
    except HTTPError as e:
        print(tipo, 'HTTP', e.code, e.read().decode('utf-8', errors='replace')[:600])
    except Exception as e:
        print(tipo, 'ERRO', type(e).__name__, str(e)[:200])

# Idempotência: segunda chamada no primeiro documento.
confirmar_ref()
corpo = json.dumps({'p_fonte_id': FONTES[0][1]}).encode()
req = Request(url, data=corpo, method='POST', headers={
    'Authorization': 'Bearer ' + chave, 'apikey': chave, 'Content-Type': 'application/json'})
try:
    with urlopen(req, timeout=180) as r:
        print('IDEMPOTENCIA', r.status, r.read().decode('utf-8', errors='replace')[:600])
except HTTPError as e:
    print('IDEMPOTENCIA HTTP', e.code, e.read().decode('utf-8', errors='replace')[:400])
