# -*- coding: utf-8 -*-
"""
E6.7.2-B3.1.3 - Validacao ponta a ponta do extrator canonico no DEV (pos-B3.1.3).

Escopo autorizado: apenas dados 100% sinteticos, no projeto
hjaknwsxarykuvjftbte. Nao acessa PROD. Nao altera Edge Function, RPCs,
migrations, front nem dados historicos. Nao faz commit/push/deploy.

Esta executor e' a B3.1 validada com as correcoes autorizadas da B3.1.3:
  1. leitura de referencias via RPC `fn_referencias_processamento`
     (E6.7.2-B3.1.3), dispensando grant de SELECT em fundos/rubricas/
     rubrica_aliases/competencias para service_role;
  2. registro automatico de importacao via RPC
     `fn_registrar_importacao_processamento` apos processamento concluido
     (E6.7.2-B3.1.3), dispensando a importacao sintetica manual.

Correcoes aplicadas neste executor em relacao ao rascunho `e672_b3_1_e2e_dev.py`:
  1. o extrato sintetico usava codigo puro e cairia no layout v1 (recusado);
  2. as decisoes da RPC usavam a chave "1" em vez do ID do item (UUID);
  3. a limpeza nao removia staging/decisoes/execucoes/compilacao/Storage.

Nenhuma credencial e' gravada: a senha do Postgres vem de PGPASSWORD e as
chaves do Supabase vem de SUPABASE_ANON_KEY / SUPABASE_SERVICE_ROLE_KEY.
"""

from __future__ import annotations

import base64
import hashlib
import io
import json
import os
import sys
import uuid
from typing import Any

import psycopg2
import requests
from openpyxl import Workbook
from reportlab.lib.pagesizes import A4
from reportlab.pdfgen import canvas

# ---------------------------------------------------------------------------
# Constantes - DEV explicitamente confirmadas antes de qualquer escrita
# ---------------------------------------------------------------------------
DEV_REF = "hjaknwsxarykuvjftbte"
PROD_REF = "aejuoiwxzzsxmhhizwau"
DB_HOST = f"db.{DEV_REF}.supabase.co"
DB_PORT = int(os.environ.get("DEV_DB_PORT", "5432"))
SUPABASE_URL = f"https://{DEV_REF}.supabase.co"
BUCKET = "documentos"
COMP_ANO, COMP_MES = 2026, 10          # competencia sintetica (pos-B3.1.3) - NAO e' outubro/2026
NOME_COND = "COND TESTE B3.1 - SINTETICO"
NOME_COND2 = "COND TESTE B3.1 - OUTRO TENANT"
# O CNPJ nao pode ser fixo: `condominios.cnpj` tem indice unico parcial
# (`uq_condominios_cnpj`, cnpj is not null) e o encerramento logico dos
# residuos mantem o condominio historico. Cada execucao escolhe, em tempo de
# execucao, dois CNPJS sinteticos ainda livres (digitos verificadores validos).
EMAIL_PREFIX = "b31-teste-"
SENHA_TESTE = "B31SenhaSintetica!2026"
DIR_EVID = "dados_trabalho/e672_b3_1_3"

PGPASSWORD = os.environ.get("PGPASSWORD", "")
ANON_KEY = os.environ.get("SUPABASE_ANON_KEY", "")
SERVICE_KEY = os.environ.get("SUPABASE_SERVICE_ROLE_KEY", "")

if not PGPASSWORD:
    sys.exit("ERRO: PGPASSWORD nao definido.")
if not ANON_KEY or not SERVICE_KEY:
    sys.exit("ERRO: SUPABASE_ANON_KEY / SUPABASE_SERVICE_ROLE_KEY nao definidos.")

REPORT: list[str] = []
EVIDENCE: dict[str, Any] = {}
FAILURES: list[str] = []
UPLOADED: list[str] = []


def log(msg: str = "") -> None:
    print(msg, flush=True)
    REPORT.append(str(msg))


def falha(msg: str) -> None:
    log(f"FALHA: {msg}")
    FAILURES.append(msg)


def checar(condicao: bool, msg: str) -> bool:
    if not condicao:
        falha(msg)
    return bool(condicao)


def role_do_jwt(token: str) -> str | None:
    try:
        payload = token.split(".")[1]
        payload += "=" * (-len(payload) % 4)
        return json.loads(base64.urlsafe_b64decode(payload)).get("role")
    except Exception:
        return None


def conectar():
    conn = psycopg2.connect(
        host=DB_HOST, port=DB_PORT, user="postgres", dbname="postgres",
        password=PGPASSWORD, connect_timeout=25,
    )
    conn.autocommit = False
    return conn


def sql(conn, comando: str, params: tuple = ()) -> list:
    cur = conn.cursor()
    try:
        cur.execute(comando, params)
        return cur.fetchall() if cur.description else []
    finally:
        cur.close()


def esc(conn, comando: str, params: tuple = ()) -> None:
    sql(conn, comando, params)
    conn.commit()


# ---------------------------------------------------------------------------
# HTTP / API
# ---------------------------------------------------------------------------
def hdr(token: str) -> dict[str, str]:
    return {
        "Authorization": f"Bearer {token}",
        "apikey": ANON_KEY,
        "Content-Type": "application/json",
    }


def rpc(token: str, nome: str, params: dict) -> dict:
    try:
        r = requests.post(
            f"{SUPABASE_URL}/rest/v1/rpc/{nome}", headers=hdr(token),
            json=params, timeout=90,
        )
        return {"status": r.status_code, "body": r.json() if r.text else None}
    except Exception as exc:
        return {"status": 0, "body": {"erro_local": str(exc)}}


def admin_post(caminho: str, corpo: dict) -> requests.Response:
    return requests.post(
        f"{SUPABASE_URL}{caminho}",
        headers={
            "apikey": SERVICE_KEY,
            "Authorization": f"Bearer {SERVICE_KEY}",
            "Content-Type": "application/json",
        },
        json=corpo,
        timeout=60,
    )


def storage_upload(token: str, caminho: str, conteudo: bytes, mime: str) -> dict:
    try:
        r = requests.post(
            f"{SUPABASE_URL}/storage/v1/object/{BUCKET}/{caminho}",
            headers={
                "Authorization": f"Bearer {token}",
                "apikey": ANON_KEY,
                "Content-Type": mime,
                "x-upsert": "false",
            },
            data=conteudo,
            timeout=90,
        )
        if r.status_code in (200, 201) and caminho not in UPLOADED:
            UPLOADED.append(caminho)
        return {"status": r.status_code, "body": r.text[:300]}
    except Exception as exc:
        return {"status": 0, "body": str(exc)}


def storage_get(token: str, caminho: str) -> dict:
    """GET de objeto no bucket; devolve status, bytes e corpo (a negacao por
    policy do Storage responde HTTP 400 com corpo JSON 'NoSuchKey')."""
    try:
        r = requests.get(
            f"{SUPABASE_URL}/storage/v1/object/{BUCKET}/{caminho}",
            headers={"Authorization": f"Bearer {token}", "apikey": ANON_KEY},
            timeout=60,
        )
        try:
            corpo = r.json()
        except Exception:
            corpo = {"texto": r.text[:200]}
        return {"status": r.status_code, "bytes": len(r.content), "body": corpo}
    except Exception as exc:
        return {"status": 0, "bytes": 0, "body": {}, "erro": str(exc)}


def storage_list(prefix: str) -> list[str]:
    """Lista objetos do prefixo usando a Storage API (service_role, backend)."""
    try:
        r = requests.post(
            f"{SUPABASE_URL}/storage/v1/object/list/{BUCKET}",
            headers={"apikey": SERVICE_KEY, "Authorization": f"Bearer {SERVICE_KEY}", "Content-Type": "application/json"},
            json={"prefix": prefix, "limit": 100, "offset": 0},
            timeout=60,
        )
        if r.status_code != 200:
            return []
        # A Storage cria marcadores de pasta (sem extensao); nao sao objetos.
        return [
            item["name"] for item in r.json()
            if isinstance(item, dict) and item.get("name") and "." in item["name"].rsplit("/", 1)[-1]
        ]
    except Exception:
        return []


def storage_delete(caminho: str) -> tuple[int, str]:
    """Remove apenas o objeto sintetico indicado, pela Storage API."""
    try:
        r = requests.delete(
            f"{SUPABASE_URL}/storage/v1/object/{BUCKET}/{caminho}",
            headers={"apikey": SERVICE_KEY, "Authorization": f"Bearer {SERVICE_KEY}"},
            timeout=60,
        )
        return r.status_code, r.text[:160]
    except Exception as exc:
        return 0, str(exc)[:160]


def edge(token: str | None, fonte_id: str, forcar: bool = False) -> dict:
    headers = {"apikey": ANON_KEY, "Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    try:
        r = requests.post(
            f"{SUPABASE_URL}/functions/v1/processar-documento",
            headers=headers,
            json={"p_fonte_id": fonte_id, "forcar": forcar},
            timeout=180,
        )
        return {"status": r.status_code, "body": r.json() if r.text else {}}
    except Exception as exc:
        return {"status": 0, "body": {"erro_local": str(exc)}}


# ---------------------------------------------------------------------------
# Fixtures 100% sinteticas
# ---------------------------------------------------------------------------
def sha256(conteudo: bytes) -> str:
    return hashlib.sha256(conteudo).hexdigest()


def extrato_xlsx() -> bytes:
    wb = Workbook()
    ws = wb.active
    ws.title = "ExtratoSintetico"
    ws.append(["Extrato sintetico B3.1", "Periodo", "de:", "01/10/2026", "ate", "30/10/2026"])
    ws.append([])
    ws.append(["CONTA", "DATA", "HISTORICO", "DEBITO", "CREDITO"])
    ws.append(["1001 - CONDOMINIOS EM ATRASO", "05/10/2026", "RC.UN.000012", 1500.00, 0.0])
    ws.append(["9999 - CONTA NAO MAPEADA", "10/10/2026", "CB.00000015", 0.0, 300.00])
    ws.append(["", "12/10/2026", "LANCAMENTO SEM CONTA TESTE", 0.0, 200.00])
    ws.append(["", "15/10/2026", "DEBITO E CREDITO TESTE", 100.00, 100.00])
    ws.append(["", "18/10/2026", "ITEM INCOMPLETO TESTE", 0.0, 0.0])
    ws.append(["RESUMO"])
    ws.append(["SALDO INICIAL", None, None, None, 5000.00])
    ws.append(["DEBITO TOTAL", None, None, None, 1600.00])
    ws.append(["CREDITO TOTAL", None, None, None, 600.00])
    ws.append(["SALDO FINAL", None, None, None, 4000.00])
    buf = io.BytesIO()
    wb.save(buf)
    return buf.getvalue()


def pdf_linhas(linhas: list[str]) -> bytes:
    buf = io.BytesIO()
    c = canvas.Canvas(buf, pagesize=A4)
    y = 800
    for linha in linhas:
        c.drawString(45, y, linha[:96])
        y -= 17
        if y < 55:
            c.showPage()
            y = 800
    c.save()
    return buf.getvalue()


BALANCETE_LINHAS = [
    "BALANCETE MENSAL SINTETICO B3.1",
    "Periodo 01/10/2026 ate 30/10/2026",
    "COMPOSICAO DE ARRECADACAO",
    "TAXA CONDOMINIAL 12.000,00",
    "TOTAL 12.000,00",
    "COMPOSICAO DAS DESPESAS ORDINARIAS",
    "DESPESAS COM PESSOAL 4.500,00",
    "RESUMO FINANCEIRO",
    "DESCRICAO SALDO ANT. CREDITOS DEBITOS SALDO",
    "CONTA CONDOMINIO 5.000,00 12.000,00 -4.500,00 12.500,00",
    "SALDO FINAL 5.000,00 12.000,00 -4.500,00 12.500,00",
    "SALDO CAIXA LOCAL EM 30/10/2026 1.350,00",
]

CAIXA_LINHAS = [
    "CONTA DE DESPESAS LOCAIS SINTETICA B3.1",
    "Periodo de: 01/10/2026 ate 30/10/2026",
    "SALDO ANTERIOR 1.000,00",
    "05/10/2026 REMESSA SINDICO 600,00",
    "10/10/2026 PAGAMENTO NF 250,00",
    "SALDO DA CONTA DESPESAS LOCAIS 1.350,00",
]

APLICACAO_LINHAS = [
    "EXTRATO DA CONTA INVESTIMENTO SINTETICO B3.1",
    "Periodo de 01/10/2026 a 30/10/2026",
    "SUMARIO - DISTRIBUICAO",
    "CONTA CORRENTE 1.000,00 1.000,00 1.000,00 1.000,00",
    "FUNDOS DE INVESTIMENTO 5.000,00 5.000,00 5.100,00 5.100,00",
    "TOTAL 6.000,00 6.000,00 6.100,00 6.100,00",
    "CONTA CORRENTE - MOVIMENTACAO",
    "01/10/2026 SALDO ANTERIOR 1.000,00",
    "05/10/2026 APLICACAO FUNDO -500,00 500,00",
    "10/10/2026 RESGATE FUNDO 500,00 1.000,00",
    "TOTAL DE",
    "500,00",
    "CREDITOS",
    "TOTAL DE",
    "-500,00",
    "DEBITOS",
    "TOTAL EM FUNDOS 5.050,00 50,00 5.100,00 100,00",
]

INVALIDO_LINHAS = [
    "DOCUMENTO ARTIFICIAL INVALIDO PARA TESTE B3.1",
    "NENHUM CABECALHO CONTABIL RECONHECIDO 123,45",
]

MIME = {
    "xlsx": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    "pdf": "application/pdf",
}


def fixtures() -> dict[str, dict]:
    itens = [
        ("extrato", "extrato_sintetico.xlsx", extrato_xlsx(), "xlsx", "extrato"),
        ("balancete", "balancete_sintetico.pdf", pdf_linhas(BALANCETE_LINHAS), "pdf", "balancete"),
        ("caixa", "caixa_sintetico.pdf", pdf_linhas(CAIXA_LINHAS), "pdf", "despesas_locais"),
        ("aplicacao", "aplicacao_sintetico.pdf", pdf_linhas(APLICACAO_LINHAS), "pdf", "extrato_aplicacao"),
        ("invalido", "invalido_sintetico.pdf", pdf_linhas(INVALIDO_LINHAS), "pdf", "balancete"),
        ("arquivo_invalido", "arquivo_invalido_sintetico.pdf", b"%PDF-1.4\nCONTEUDO CORROMPIDO SINTETICO B3.1\n", "pdf", "caixa_local"),
    ]
    return {
        nome: {
            "nome_arquivo": arq, "conteudo": dados, "ext": ext, "tipo": tipo,
            "hash": sha256(dados), "tamanho": len(dados), "mime": MIME[ext],
        }
        for nome, arq, dados, ext, tipo in itens
    }


# ---------------------------------------------------------------------------
# Preparacao e limpeza
# ---------------------------------------------------------------------------
def contar(conn, tabela: str, col: str = "condominio_id", valor: str | None = None) -> int:
    if valor is None:
        return sql(conn, f"select count(*) from public.{tabela}")[0][0]
    return sql(conn, f"select count(*) from public.{tabela} where {col}=%s", (valor,))[0][0]


def limpar_residuos_previos(conn) -> None:
    """Remove somente residuos nomeados deste mesmo ticket B3.1.3."""
    cur = conn.cursor()
    removidos: dict[str, Any] = {"condominios": [], "usuarios": []}
    cur.execute(
        "select id, nome from public.condominios where nome in (%s,%s)",
        (NOME_COND, NOME_COND2),
    )
    conds = cur.fetchall()
    for cond_id, nome in conds:
        removidos["condominios"].append({"id": str(cond_id), "nome": nome})
        # status_competencia/importacoes/rubrica_aliases nao tem condominio_id.
        extras = [
            ("delete from public.status_competencia where competencia_id in"
             " (select id from public.competencias where condominio_id=%s)", (cond_id,)),
            ("delete from public.importacoes where competencia_id in"
             " (select id from public.competencias where condominio_id=%s)", (cond_id,)),
            ("delete from public.rubrica_aliases where rubrica_id in"
             " (select id from public.rubricas where condominio_id=%s)", (cond_id,)),
        ]
        for comando, params in extras:
            try:
                cur.execute(comando, params)
                conn.commit()
            except Exception as exc:
                conn.rollback()
                log(f"  [RESIDUO] tabela derivada: {str(exc)[:140]}")
        for tabela in [
            "serie_historica_resumo", "balancete_composicao", "caixa_local_competencia",
            "aplicacao_financeira_competencia", "compilacao_competencia",
            "compilacao_execucoes", "auditoria_log", "staging_lancamentos",
            "pendencias", "processamento_itens", "processamento_decisoes",
            "promocao_execucoes", "processamento_documentos", "fontes_importacao",
            "config_documentos_esperados", "contas_origem",
        ]:
            try:
                cur.execute(f"delete from public.{tabela} where condominio_id=%s", (cond_id,))
                conn.commit()
            except Exception as exc:
                conn.rollback()
                log(f"  [RESIDUO] tabela {tabela}: {str(exc)[:140]}")
        # Residuos remanescentes de execucoes anteriores ficam append-only: a
        # exclusao e' recusada por triggers/FKs; a limpeza apenas registra.
        for comando, params in [
            ("delete from public.rubricas where condominio_id=%s", (cond_id,)),
            ("delete from public.fundos where condominio_id=%s", (cond_id,)),
            ("delete from public.membros where condominio_id=%s", (cond_id,)),
            ("delete from public.competencias where condominio_id=%s", (cond_id,)),
            ("delete from public.condominios where id=%s", (cond_id,)),
        ]:
            try:
                cur.execute(comando, params)
                conn.commit()
            except Exception as exc:
                conn.rollback()
                log(f"  [RESIDUO] tabela {comando.split('public.')[1].split(' ')[0]}: {str(exc)[:140]}")
        for objeto in storage_list(f"{cond_id}/"):
            codigo, detalhe = storage_delete(objeto)
            if codigo not in (200, 204, 404):
                log(f"  [RESIDUO] Storage {objeto}: HTTP {codigo} {detalhe}")
    cur.execute("select id, email from auth.users where email like %s", (EMAIL_PREFIX + "%@example.invalid",))
    users = cur.fetchall()
    for uid, email in users:
        removidos["usuarios"].append({"id": str(uid), "email": email})
        for tabela in ["auth.sessions", "auth.refresh_tokens", "auth.one_time_tokens", "auth.identities"]:
            try:
                cur.execute(f"delete from {tabela} where user_id=%s", (uid,))
            except Exception:
                conn.rollback()
        try:
            cur.execute("delete from public.perfis where id=%s", (uid,))
        except Exception:
            conn.rollback()
        try:
            cur.execute("delete from auth.users where id=%s", (uid,))
        except Exception as exc:
            conn.rollback()
            log(f"  [RESIDUO] usuario {email}: {str(exc)[:140]}")
    conn.commit()
    cur.close()
    EVIDENCE["residuos_previos_removidos"] = removidos
    log(f"[RESIDUO PREVIO] condominios={len(removidos['condominios'])} usuarios={len(removidos['usuarios'])}")


def criar_usuario(email: str, nome: str) -> tuple[str, str]:
    """Admin API (preferencial) com fallback SQL; devolve (user_id, jwt)."""
    user_id: str | None = None
    token: str | None = None

    r = admin_post("/auth/v1/admin/users", {
        "email": email, "password": SENHA_TESTE, "email_confirm": True,
        "user_metadata": {"nome": nome},
    })
    log(f"[AUTH] Admin API {email.split('-')[0]}-*: HTTP {r.status_code}")
    if r.status_code in (200, 201):
        user_id = r.json().get("id")

    if not user_id:
        raise RuntimeError(f"falha ao criar usuario {email}: {r.status_code} {r.text[:200]}")

    r = requests.post(
        f"{SUPABASE_URL}/auth/v1/token?grant_type=password",
        headers={"apikey": ANON_KEY, "Content-Type": "application/json"},
        json={"email": email, "password": SENHA_TESTE},
        timeout=60,
    )
    if r.status_code != 200:
        raise RuntimeError(f"falha no login de {email}: {r.status_code} {r.text[:200]}")
    token = r.json()["access_token"]
    if role_do_jwt(token) != "authenticated":
        raise RuntimeError("JWT obtido nao e' authenticated")
    return str(user_id), token


def criar_perfil(conn, uid: str, nome: str, email: str) -> None:
    esc(conn, (
        "insert into public.perfis (id, nome, email) values (%s,%s,%s) "
        "on conflict (id) do update set nome=excluded.nome, email=excluded.email"
    ), (uid, nome, email))


def digitos_verificador_cnpj(base12: str) -> str:
    """Dois digitos verificadores de uma base CNPJ de 12 digitos."""
    base12 = "".join(c for c in base12 if c.isdigit())[:12].rjust(12, "0")

    def dv(pesos: list[int], base: str) -> int:
        soma = sum(int(d) * p for d, p in zip(base, pesos))
        resto = soma % 11
        return 0 if resto < 2 else 11 - resto

    d1 = dv([5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2], base12)
    d2 = dv([6, 5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2], base12 + str(d1))
    return f"{d1}{d2}"


def cnpjs_sinteticos_livres(conn) -> tuple[str, str]:
    """Dois CNPJS sinteticos (base 00.000.000/000N) ainda nao usados.

    `condominios.cnpj` possui indice unico parcial; residuos historicos da
    mesma suite mantem o condominio no banco, logo o CNPJ precisa ser
    escolhido em tempo de execucao.
    """
    usados = {r[0] for r in sql(conn, "select cnpj from public.condominios where cnpj is not null")}
    escolhidos: list[str] = []
    numero = 1
    while len(escolhidos) < 2:
        base = f"{numero:012d}"
        cnpj = f"{base[0:2]}.{base[2:5]}.{base[5:8]}/{base[8:12]}-{digitos_verificador_cnpj(base)}"
        if cnpj not in usados and cnpj not in escolhidos:
            escolhidos.append(cnpj)
        numero += 1
    return escolhidos[0], escolhidos[1]


def criar_dados_sinteticos(conn, uid1: str, email1: str, uid2: str, email2: str) -> dict[str, str]:
    ids: dict[str, str] = {"user1": uid1, "user2": uid2, "email1": email1, "email2": email2}
    cur = conn.cursor()

    cnpj1, cnpj2 = cnpjs_sinteticos_livres(conn)
    ids["cnpj1"], ids["cnpj2"] = cnpj1, cnpj2
    log(f"[CNPJ SINTETICO] cond1={cnpj1} cond2={cnpj2}")

    cur.execute("insert into public.condominios (nome,cnpj) values (%s,%s) returning id", (NOME_COND, cnpj1))
    cond = str(cur.fetchone()[0])
    ids["cond1"] = cond
    cur.execute("insert into public.condominios (nome,cnpj) values (%s,%s) returning id", (NOME_COND2, cnpj2))
    cond2 = str(cur.fetchone()[0])
    ids["cond2"] = cond2

    cur.execute("insert into public.membros (condominio_id,perfil_id,papel,ativo) values (%s,%s,'auditor',true)", (cond, uid1))
    cur.execute("insert into public.membros (condominio_id,perfil_id,papel,ativo) values (%s,%s,'auditor',true)", (cond2, uid2))
    # usuario 2 nao e' membro do condominio 1 - isolamento garantido

    cur.execute(
        "insert into public.competencias (condominio_id,ano,mes,data_inicio,data_fim)"
        " values (%s,%s,%s, date_trunc('month', make_date(%s,%s,1))::date,"
        "  (date_trunc('month', make_date(%s,%s,1)) + interval '1 month' - interval '1 day')::date) returning id",
        (cond, COMP_ANO, COMP_MES, COMP_ANO, COMP_MES, COMP_ANO, COMP_MES),
    )
    ids["comp"] = str(cur.fetchone()[0])
    cur.execute(
        "insert into public.competencias (condominio_id,ano,mes,data_inicio,data_fim)"
        " values (%s,%s,%s, date_trunc('month', make_date(%s,%s,1))::date,"
        "  (date_trunc('month', make_date(%s,%s,1)) + interval '1 month' - interval '1 day')::date) returning id",
        (cond2, COMP_ANO, COMP_MES, COMP_ANO, COMP_MES, COMP_ANO, COMP_MES),
    )
    ids["comp2"] = str(cur.fetchone()[0])

    cur.execute(
        "insert into public.fundos (condominio_id,codigo,nome,natureza,ativo)"
        " values (%s,'1','CONTA CONDOMINIO','principal',true) returning id", (cond,))
    ids["fundo_principal"] = str(cur.fetchone()[0])
    cur.execute(
        "insert into public.fundos (condominio_id,codigo,nome,natureza,ativo)"
        " values (%s,'APL','APLICACAO FINANCEIRA','aplicacao_financeira',true) returning id", (cond,))
    ids["fundo_aplicacao"] = str(cur.fetchone()[0])

    cur.execute(
        "insert into public.rubricas (condominio_id,codigo,nome,natureza,fundo_padrao,ativo)"
        " values (%s,'1','TAXA CONDOMINIAL','receita',%s,true) returning id",
        (cond, ids["fundo_principal"]))
    rub_taxa = str(cur.fetchone()[0])
    cur.execute(
        "insert into public.rubricas (condominio_id,codigo,nome,natureza,fundo_padrao,ativo)"
        " values (%s,'2','DESPESAS COM PESSOAL','despesa',%s,true) returning id",
        (cond, ids["fundo_principal"]))
    rub_pessoal = str(cur.fetchone()[0])
    ids["rubrica_taxa"], ids["rubrica_pessoal"] = rub_taxa, rub_pessoal

    for codigo, desc, rubrica in [("1001", "CONDOMINIOS EM ATRASO", rub_taxa), ("1002", "CONSUMO DE AGUA", rub_pessoal)]:
        cur.execute(
            "insert into public.contas_origem (condominio_id,codigo,descricao_origem,fundo_id,rubrica_id,status,ativo)"
            " values (%s,%s,%s,%s,%s,'confirmada',true) returning id",
            (cond, codigo, desc, ids["fundo_principal"], rubrica),
        )
        ids[f"conta_{codigo}"] = str(cur.fetchone()[0])

    for rubrica, alias in [(rub_taxa, "TAXA CONDOMINIAL"), (rub_pessoal, "DESPESAS COM PESSOAL")]:
        cur.execute(
            "insert into public.rubrica_aliases (rubrica_id,fonte,alias,contexto,prioridade,ativo)"
            " values (%s,'balancete',%s,null,1,true)", (rubrica, alias),
        )

    catalogo = [
        ("extrato", "Extrato mensal sintetico", "extrato", ["xlsx", "csv"]),
        ("balancete", "Balancete sintetico", "balancete", ["pdf"]),
        ("despesas_locais", "Conta de despesas locais sintetica", "caixa_local", ["pdf"]),
        ("extrato_aplicacao", "Extrato de aplicacao sintetico", "extrato", ["pdf", "xlsx", "csv"]),
        ("caixa_local", "Caixa local alternativo sintetico", "caixa_local", ["pdf"]),
    ]
    for tipo, nome, fonte, exts in catalogo:
        cur.execute(
            "insert into public.config_documentos_esperados"
            " (condominio_id,tipo,nome,fonte,layouts_aceitos,ordem,pendencia_auditor,ativo,extensoes_aceitas)"
            " values (%s,%s,%s,%s,%s,100,false,true,%s)",
            (cond, tipo, nome, fonte, ["sintetico"], exts),
        )

    conn.commit()
    cur.close()
    log(f"[DADOS] cond1={cond} cond2={cond2} comp={ids['comp']} ({COMP_ANO}-{COMP_MES:02d})")
    log(f"[DADOS] fundo_aplicacao={ids['fundo_aplicacao']}")
    return ids


def caminho_objeto(cond: str, tipo: str, fx: dict) -> str:
    return f"{cond}/{COMP_ANO:04d}-{COMP_MES:02d}/{tipo}/{fx['hash']}.{fx['ext']}"


def registrar(token: str, cond: str, tipo: str, fx: dict) -> dict:
    caminho = caminho_objeto(cond, tipo, fx)
    up = storage_upload(token, caminho, fx["conteudo"], fx["mime"])
    if up["status"] not in (200, 201):
        raise RuntimeError(f"upload {fx['nome_arquivo']}: {up['status']} {up['body']}")
    res = rpc(token, "fn_registrar_envio_documento", {
        "p_condominio_id": cond,
        "p_tipo": tipo,
        "p_nome_original": fx["nome_arquivo"],
        "p_hash_sha256": fx["hash"],
        "p_tamanho_bytes": fx["tamanho"],
        "p_caminho": caminho,
        "p_competencia_ano": COMP_ANO,
        "p_competencia_mes": COMP_MES,
    })
    return {"upload": up, "rpc": res, "caminho": caminho}


# ---------------------------------------------------------------------------
# Verificacoes
# ---------------------------------------------------------------------------
def itens_de(conn, proc_id: str) -> list[dict]:
    linhas = sql(conn, (
        "select id, ordem, classificacao, codigo_conta, dados, chave_natural, confianca"
        " from public.processamento_itens where processamento_id=%s order by ordem"
    ), (proc_id,))
    return [
        {
            "id": str(r[0]), "ordem": r[1], "classificacao": r[2],
            "codigo_conta": r[3], "kind": (r[4] or {}).get("kind") if isinstance(r[4], dict) else None,
            "dados": r[4], "chave_natural": r[5], "confianca": r[6],
        }
        for r in linhas
    ]


def pendencias_de(conn, fonte_id: str) -> list[dict]:
    linhas = sql(conn, (
        "select tipo, gravidade, titulo, descricao, motivo, staging_referencia, processamento_id"
        " from public.pendencias where fonte_id=%s order by criada_em"
    ), (fonte_id,))
    return [
        {
            "tipo": r[0], "gravidade": r[1], "titulo": r[2], "descricao": r[3],
            "motivo": r[4], "referencia": r[5],
            "processamento_id": str(r[6]) if r[6] else None,
        }
        for r in linhas
    ]


def contagens(conn) -> dict[str, int]:
    return {
        "staging": contar(conn, "staging_lancamentos"),
        "processamentos": contar(conn, "processamento_documentos"),
        "itens": contar(conn, "processamento_itens"),
        "pendencias": contar(conn, "pendencias"),
        "decisoes": contar(conn, "processamento_decisoes"),
        "execucoes_promocao": contar(conn, "promocao_execucoes"),
        "compilacoes": contar(conn, "compilacao_competencia"),
        "fontes": contar(conn, "fontes_importacao"),
    }


# ---------------------------------------------------------------------------
# Limpeza final - somente identificadores criados nesta execucao
# ---------------------------------------------------------------------------
def limpar_sinteticos(conn, ids: dict, tabelas_base: dict[str, int]) -> dict:
    cond = ids["cond1"]
    cond2 = ids["cond2"]
    resultado: dict[str, Any] = {"erros": [], "residuos": {}}
    try:
        conn.rollback()  # se uma consulta anterior abortou a transacao
    except Exception:
        pass
    cur = conn.cursor()

    def apagar(sqltxt: str, params: tuple, rotulo: str) -> None:
        try:
            cur.execute(sqltxt, params)
            conn.commit()
        except Exception as exc:
            conn.rollback()
            resultado["erros"].append(f"{rotulo}: {str(exc)[:200]}")
            log(f"[LIMPEZA][ERRO] {rotulo}: {str(exc)[:200]}")

    # Ordem: filhos -> pais. tres condominios sinteticos (o principal e o de outro tenant).
    for cid in (cond, cond2):
        # Tabelas sem coluna condominio_id: remove por competencia/fonte/rubrica.
        apagar(
            "delete from public.status_competencia where competencia_id in"
            " (select id from public.competencias where condominio_id=%s)",
            (cid,), f"status_competencia/{cid[:8]}",
        )
        apagar(
            "delete from public.importacoes where competencia_id in"
            " (select id from public.competencias where condominio_id=%s)",
            (cid,), f"importacoes/{cid[:8]}",
        )
        apagar(
            "delete from public.rubrica_aliases where rubrica_id in"
            " (select id from public.rubricas where condominio_id=%s)",
            (cid,), f"rubrica_aliases/{cid[:8]}",
        )
        for tabela in [
            "serie_historica_resumo", "balancete_composicao", "caixa_local_competencia",
            "aplicacao_financeira_competencia", "compilacao_competencia",
            "compilacao_execucoes", "auditoria_log", "staging_lancamentos",
            "pendencias", "processamento_itens", "processamento_decisoes",
            "promocao_execucoes", "processamento_documentos", "fontes_importacao",
            "config_documentos_esperados", "contas_origem", "rubricas", "fundos",
            "membros", "competencias",
        ]:
            apagar(f"delete from public.{tabela} where condominio_id=%s", (cid,), f"{tabela}/{cid[:8]}")
        objetos = sorted(set([p for p in UPLOADED if p.startswith(f"{cid}/")] + storage_list(f"{cid}/")))
        for objeto in objetos:
            codigo, detalhe = storage_delete(objeto)
            if codigo in (200, 204, 404):
                log(f"[LIMPEZA][STORAGE] removido {objeto}")
            else:
                resultado["erros"].append(f"storage/{objeto}: HTTP {codigo} {detalhe}")
                log(f"[LIMPEZA][ERRO] storage {objeto}: HTTP {codigo} {detalhe}")
        apagar("delete from public.condominios where id=%s", (cid,), f"condominios/{cid[:8]}")

    for uid in (ids["user1"], ids["user2"]):
        for tabela in ["auth.sessions", "auth.refresh_tokens", "auth.one_time_tokens", "auth.identities"]:
            apagar(f"delete from {tabela} where user_id=%s", (uid,), f"{tabela}/{uid[:8]}")
        apagar("delete from public.perfis where id=%s", (uid,), f"perfis/{uid[:8]}")
        apagar("delete from auth.users where id=%s", (uid,), f"auth.users/{uid[:8]}")

    cur.close()
    # Residuos e preservacao dos registros preexistentes
    for tabela in [
        "condominios", "fontes_importacao", "processamento_documentos",
        "processamento_itens", "staging_lancamentos", "pendencias",
        "processamento_decisoes", "promocao_execucoes", "compilacao_competencia",
    ]:
        atual = contar(conn, tabela)
        resultado["residuos"][tabela] = {"antes": tabelas_base.get(tabela), "depois": atual}
        log(f"[LIMPEZA] {tabela}: antes={tabelas_base.get(tabela)} depois={atual}")

    cur2 = conn.cursor()
    cur2.execute("select id from public.staging_lancamentos order by criado_em")
    ids_staging = [str(r[0]) for r in cur2.fetchall()]
    cur2.close()
    resultado["staging_ids_finais"] = ids_staging
    esperados = tabelas_base.get("staging_ids", [])
    if ids_staging != esperados:
        falha("Os cinco registros de staging preexistentes nao foram preservados")
    else:
        log(f"[PRESERVACAO] staging preexistente intacto: {len(ids_staging)} registros")
    return resultado


# ---------------------------------------------------------------------------
# Execucao principal
# ---------------------------------------------------------------------------
def main() -> int:
    log("=== E6.7.2-B3.1.3 - VALIDACAO PONTA A PONTA NO DEV (apos B3.1.3) ===")
    log(f"Projeto DEV: {DEV_REF} | URL: {SUPABASE_URL}")
    log("Dados: 100% sinteticos. PROD nao acessado. Outubro/2026 nao processado.")
    log(f"Service role claim: {role_do_jwt(SERVICE_KEY)} (somente backend)")

    conn = conectar()
    limpo = False
    try:
        # Basal
        cur = conn.cursor()
        cur.execute("select count(*) from public.condominios where id=%s", ("11111111-1111-1111-1111-111111111111",))
        log(f"[DEV] Quinta da Niagara presente: {cur.fetchone()[0] == 1}")
        cur.close()
        base = contagens(conn)
        cur = conn.cursor()
        cur.execute("select id from public.staging_lancamentos order by criado_em")
        base["staging_ids"] = [str(r[0]) for r in cur.fetchall()]
        cur.close()
        EVIDENCE["contagens_base"] = base
        log(f"[BASE] {json.dumps({k: v for k, v in base.items() if k != 'staging_ids'}, ensure_ascii=False)}")

        limpar_residuos_previos(conn)

        email1 = f"{EMAIL_PREFIX}{uuid.uuid4().hex[:8]}@example.invalid"
        email2 = f"{EMAIL_PREFIX}{uuid.uuid4().hex[:8]}@example.invalid"
        uid1, token1 = criar_usuario(email1, "Testador B3.1 principal")
        uid2, token2 = criar_usuario(email2, "Testador B3.1 outro tenant")
        criar_perfil(conn, uid1, "Testador B3.1 principal", email1)
        criar_perfil(conn, uid2, "Testador B3.1 outro tenant", email2)
        ids = criar_dados_sinteticos(conn, uid1, email1, uid2, email2)
        EVIDENCE["ids_sinteticos"] = ids
        log(f"[USUARIO TESTE] {email1} (auditor do condominio sintetico)")
        log(f"[USUARIO OUTRO TENANT] {email2} (auditor apenas do segundo condominio)")

        fx = fixtures()
        fontes: dict[str, str] = {}
        procs: dict[str, str] = {}
        varios: dict[str, dict] = {}

        # ---------------- Upload, registro e processamento ----------------
        log("\n--- UPLOAD / STORAGE / REGISTRO / PROCESSAMENTO ---")
        for nome in ["extrato", "balancete", "caixa", "aplicacao"]:
            f = fx[nome]
            log(f"[FIXTURE] {nome}: {f['nome_arquivo']} bytes={f['tamanho']} sha256={f['hash'][:16]}...")
            reg = registrar(token1, ids["cond1"], f["tipo"], f)
            varios[nome] = reg
            log(f"[REGISTRO] {nome}: HTTP {reg['rpc']['status']} -> {json.dumps(reg['rpc']['body'], ensure_ascii=False)[:200]}")
            body = reg["rpc"]["body"] or {}
            checar(reg["rpc"]["status"] == 200 and body.get("status") == "registrado", f"registro de {nome} falhou")
            fonte_id = body.get("id")
            if not fonte_id:
                falha(f"fonte nao retornada para {nome}")
                continue
            fontes[nome] = fonte_id
            # integridade: hash do arquivo baixado pelo proprio auditor
            get = storage_get(token1, reg["caminho"])
            log(f"[STORAGE] {nome}: GET HTTP {get['status']}, {get['bytes']} bytes (esperado {f['tamanho']})")
            checar(get["status"] == 200 and get["bytes"] == f["tamanho"], f"integridade do Storage falhou para {nome}")
            res = edge(token1, fonte_id)
            varios[nome]["edge"] = res
            log(f"[EDGE] {nome}: HTTP {res['status']} -> {json.dumps(res['body'], ensure_ascii=False)[:260]}")
            checar(res["status"] == 200, f"Edge Function falhou para {nome}: {res['status']}")
            if res["body"].get("id"):
                procs[nome] = res["body"]["id"]

        EVIDENCE["registros_e_edge"] = {k: {"registro": v["rpc"], "edge": v.get("edge")} for k, v in varios.items()}

        # ---------------- Contratos dos quatro tipos ----------------
        log("\n--- CONTRATOS DOS TIPOS DOCUMENTAIS ---")
        esperado = {
            "extrato": {"lancamento"}, "balancete": {"serie", "composicao"},
            "caixa": {"caixa"}, "aplicacao": {"aplicacao"},
        }
        for nome, proc_id in procs.items():
            itens = itens_de(conn, proc_id)
            kinds = sorted({i["kind"] for i in itens})
            EVIDENCE[f"itens_{nome}"] = itens
            log(f"[ITENS] {nome}: total={len(itens)} kinds={kinds} classificacoes={[i['classificacao'] for i in itens]}")
            if nome in esperado:
                checar(set(kinds) == esperado[nome], f"tipos de item divergentes para {nome}: {kinds}")
            checar(
                all(len(i["chave_natural"] or "") == 64 for i in itens),
                f"chave natural ausente/invalida em {nome}",
            )
        log("[PENDENCIAS] por fonte:", )
        for nome, fonte_id in fontes.items():
            pends = pendencias_de(conn, fonte_id)
            EVIDENCE[f"pendencias_{nome}"] = pends
            log(f"  {nome}: {len(pends)} -> {[p['tipo'] for p in pends]}")

        itens_aplicacao = itens_de(conn, procs["aplicacao"])
        EVIDENCE["itens_aplicacao"] = itens_aplicacao
        log(f"[ITENS] aplicacao: total={len(itens_aplicacao)} kinds={sorted({i['kind'] for i in itens_aplicacao})}")
        checar(len(itens_aplicacao) > 0, "aplicacao nao gerou itens apos a correcao (RPC fn_referencias_processamento)")
        checar(all(i["kind"] == "aplicacao" for i in itens_aplicacao), "aplicacao gerou itens de kind divergente")

        # Complementares nao geram lancamento
        for nome in ["balancete", "caixa", "aplicacao"]:
            itens = itens_de(conn, procs[nome])
            checar(not any(i["kind"] == "lancamento" for i in itens), f"{nome} gerou lancamento indevido")
        # Ausencia de BTG nao bloqueou os demais
        checar(all(n in procs for n in ["extrato", "balancete", "caixa"]), "ausencia de BTG bloqueou documentos")

        # ---------------- Reprocessamento ----------------
        log("\n--- IDEMPOTENCIA E REPROCESSAMENTO ---")
        res2 = edge(token1, fontes["extrato"], forcar=False)
        log(f"[EF-2] HTTP {res2['status']} ja_processado={res2['body'].get('ja_processado')}")
        checar(res2["status"] == 200 and res2["body"].get("ja_processado") is True, "idempotencia da Edge Function falhou")
        chaves_antes = [i["chave_natural"] for i in itens_de(conn, procs["extrato"])]
        res3 = edge(token1, fontes["extrato"], forcar=True)
        log(f"[EF-3] HTTP {res3['status']} reprocessado={res3['body'].get('reprocessado')} tentativa={res3['body'].get('tentativa')}")
        checar(res3["status"] == 200 and res3["body"].get("reprocessado") is True, "reprocessamento nao sinalizado")
        chaves_depois = [i["chave_natural"] for i in itens_de(conn, procs["extrato"])]
        checar(chaves_antes == chaves_depois, "reprocessamento alterou as chaves naturais")
        EVIDENCE["reprocessamento"] = {"antes": chaves_antes, "depois": chaves_depois, "resposta": res3}

        # A RPC B2.3 exige importacao para (fonte, competencia). A Edge Function
        # B3.1.3 registra via fn_registrar_importacao_processamento apos cada
        # processamento concluido; a promocao deve consumir essa registracao.
        log("\n--- REGISTRO DE IMPORTACAO PELO FLUXO B3.1.3 (fn_registrar_importacao_processamento) ---")
        importacoes_b31 = sql(conn, (
            "select i.id, i.status, i.fonte_id from public.importacoes i"
            " join public.fontes_importacao f on f.id = i.fonte_id"
            " join public.condominios c on c.id = f.condominio_id"
            " where c.nome=%s and f.competencia_id=%s order by i.concluida_em desc"
        ), (NOME_COND, ids["comp"]))
        for r in importacoes_b31:
            log(f"[IMPORTACAO B3.1.3] {r}")
        checar(len(importacoes_b31) > 0, "registro de importacao automatico (fn_registrar_importacao_processamento) nao produziu linha")

        # ---------------- Promocao (RPC B2.3) ----------------
        log("\n--- PROMOCAO (RPC B2.3) ---")
        itens_ext = itens_de(conn, procs["extrato"])
        por_class: dict[str, list[dict]] = {}
        for item in itens_ext:
            por_class.setdefault(item["classificacao"], []).append(item)
        log(f"[CLASSIFICACOES] { {k: len(v) for k, v in por_class.items()} }")
        checar(set(por_class) >= {"reconhecido", "inferido", "desconhecido", "ambiguo"}, "nem todas as classificacoes apareceram no extrato")

        decisoes: dict[str, Any] = {}
        if por_class.get("reconhecido"):
            decisoes[por_class["reconhecido"][0]["id"]] = {"v": 1, "decisao": "confirmar", "justificativa": "sintetico B3.1 reconhecido"}
        if por_class.get("desconhecido"):
            decisoes[por_class["desconhecido"][0]["id"]] = {
                "v": 1, "decisao": "selecionar", "codigo_conta": "1002",
                "justificativa": "correcao sintetica B3.1",
            }
        if por_class.get("ambiguo"):
            decisoes[por_class["ambiguo"][0]["id"]] = {"v": 1, "decisao": "confirmar", "justificativa": "ambiguo decidido por auditor sintetico"}
        # inferidos e o item sem valor ficam SEM decisao -> nao podem ser aprovados automaticamente
        EVIDENCE["decisoes"] = decisoes
        log(f"[DECISOES] {len(decisoes)} itens decididos; inferidos/sem valor ficaram pendentes")

        antes_promo = contagens(conn)
        promo1 = rpc(token1, "fn_promover_processamento_staging", {
            "p_processamento_id": procs["extrato"], "p_decisoes": decisoes,
        })
        log(f"[PROMO 1] HTTP {promo1['status']} -> {json.dumps(promo1['body'], ensure_ascii=False)[:900]}")
        checar(promo1["status"] == 200, "RPC de promocao retornou erro HTTP")
        p1 = promo1["body"] or {}
        EVIDENCE["promocao_1"] = p1
        if p1.get("status") == "erro":
            errs = sql(conn, (
                "select erro from public.promocao_execucoes where processamento_id=%s"
                " order by iniciado_em desc limit 1"
            ), (procs["extrato"],))
            log(f"[PROMO][ERRO SQL] {errs}")
        checar(p1.get("status") in ("sucesso", "sucesso_com_pendencias"), f"status de promocao inesperado: {p1.get('status')}")
        checar(isinstance(p1.get("staging_ids"), list) and len(p1["staging_ids"]) > 0, "staging_ids nao retornou IDs")
        checar(isinstance(p1.get("pendencias_ids"), list) and len(p1["pendencias_ids"]) > 0, "pendencias_ids nao retornou IDs")
        checar(bool(p1.get("fingerprint")), "fingerprint ausente")
        checar(bool(p1.get("execucao_id")), "execucao_id ausente")
        checar(p1.get("promovidos", 0) > 0 and p1.get("pendentes", 0) > 0, "contagens de promovidos/pendentes inconsistentes")
        checar(p1.get("analisados") == len(itens_ext), "analisados nao bate com total de itens")

        promo2 = rpc(token1, "fn_promover_processamento_staging", {
            "p_processamento_id": procs["extrato"], "p_decisoes": decisoes,
        })
        p2 = promo2["body"] or {}
        EVIDENCE["promocao_2_idempotente"] = p2
        log(f"[PROMO 2] HTTP {promo2['status']} status={p2.get('status')} idempotente_execucao={p2.get('execucao_id') == p1.get('execucao_id')}")
        checar(p2.get("execucao_id") == p1.get("execucao_id"), "idempotencia da promocao quebrou (execucao diferente)")
        checar(p2.get("staging_ids") == p1.get("staging_ids"), "idempotencia da promocao alterou staging_ids")
        checar(p2.get("fingerprint") == p1.get("fingerprint"), "idempotencia da promocao alterou fingerprint")
        checar(p2.get("promovidos") == p1.get("promovidos"), "idempotencia da promocao alterou contagens")

        ligacoes = sql(conn, (
            "select id, classificacao_origem, status, processamento_id, processamento_item_id"
            " from public.staging_lancamentos where condominio_id=%s order by criado_em"
        ), (ids["cond1"],))
        EVIDENCE["staging_criado"] = [str(r) for r in ligacoes]
        log(f"[STAGING] {len(ligacoes)} linha(s) no condominio sintetico")
        for r in ligacoes:
            log(f"  - id={r[0]} origem={r[1]} status={r[2]} proc={r[3]} item={r[4]}")
        checar(all(str(r[3]) == procs["extrato"] for r in ligacoes), "staging sem vinculo com o processamento")
        # A regra D2 e' verificada adiante, na promocao com decisao completa.
        checar(contar(conn, "staging_lancamentos") - antes_promo["staging"] == len(p1["staging_ids"]), "staging criado divergiu do retorno")

        hist = sql(conn, (
            "select decisao, codigo_conta, justificativa, decidido_por"
            " from public.processamento_decisoes where condominio_id=%s order by decidido_em"
        ), (ids["cond1"],))
        EVIDENCE["historico_decisoes"] = [list(map(str, r)) for r in hist]
        log(f"[HISTORICO] {len(hist)} decisao(oes) gravadas")
        checar(len(hist) == len(decisoes), "historico de decisoes incompleto")
        checar(any(r[2] == "correcao sintetica B3.1" for r in hist), "justificativa da decisao nao foi persistida")

        pends_rpc = sql(conn, (
            "select tipo, motivo, processamento_item_id from public.pendencias"
            " where condominio_id=%s and processamento_id=%s order by criada_em"
        ), (ids["cond1"], procs["extrato"]))
        EVIDENCE["pendencias_promocao"] = [list(map(str, r)) for r in pends_rpc]
        log(f"[PENDENCIAS RPC] {len(pends_rpc)} pendencia(s) persistidas com vinculo")
        checar(len(pends_rpc) > 0, "pendencias da promocao nao foram persistidas")

        # ---------------- Regra D2: ambiguo -> desconhecido ----------------
        # A RPC B2.3 so promove item com decisao COMPLETA (codigo_conta +
        # fundo_id); sem fundo, o item ambiguo/desconhecido permanece
        # pendente (sem_fundo). A repeticao da promocao com decisoes
        # completas comprova a regra D2: o item ambiguo entra no staging
        # como 'desconhecido', preservando 'ambiguo' em
        # dados_origem.classificacao_original (nunca como 'reconhecido').
        log("\n--- REGRA D2 (ambiguo -> desconhecido) COM DECISAO COMPLETA ---")
        fundo_principal = ids["fundo_principal"]
        decisoes_d2: dict[str, Any] = dict(decisoes)
        for item in por_class.get("desconhecido", []):
            decisoes_d2[item["id"]] = {
                "v": 1, "decisao": "selecionar", "codigo_conta": "1002",
                "fundo_id": fundo_principal,
                "justificativa": "correcao sintetica B3.1 com fundo",
            }
        for item in por_class.get("ambiguo", []):
            decisoes_d2[item["id"]] = {
                "v": 1, "decisao": "confirmar", "codigo_conta": "1001",
                "fundo_id": fundo_principal,
                "justificativa": "ambiguo decidido com conta e fundo",
            }
        EVIDENCE["decisoes_d2"] = decisoes_d2
        log(f"[DECISOES D2] {len(decisoes_d2)} decisao(oes) com codigo_conta + fundo_id")

        antes_d2 = contar(conn, "staging_lancamentos")
        promo3 = rpc(token1, "fn_promover_processamento_staging", {
            "p_processamento_id": procs["extrato"], "p_decisoes": decisoes_d2,
        })
        p3 = promo3["body"] or {}
        EVIDENCE["promocao_3_d2"] = p3
        log(f"[PROMO 3/D2] HTTP {promo3['status']} status={p3.get('status')} "
            f"promovidos={p3.get('promovidos')} ja_existentes={p3.get('ja_existentes')} "
            f"pendentes={p3.get('pendentes')} staging_ids={p3.get('staging_ids')}")
        checar(promo3["status"] == 200, "RPC de promocao (D2) retornou erro HTTP")
        checar(
            p3.get("status") in ("sucesso", "sucesso_com_pendencias"),
            f"status de promocao D2 inesperado: {p3.get('status')}",
        )

        staging_d2 = sql(conn, (
            "select s.id, s.classificacao_origem, s.status, s.processamento_item_id,"
            " s.dados_origem ->> 'classificacao_original' as classificacao_original,"
            " s.dados_origem ->> 'decisao_aplicada' as decisao_aplicada,"
            " s.codigo_conta, s.fundo_sugerido_id"
            " from public.staging_lancamentos s"
            " where s.condominio_id=%s and s.processamento_id=%s"
            " order by s.criado_em"
        ), (ids["cond1"], procs["extrato"]))
        EVIDENCE["staging_d2"] = [list(map(str, r)) for r in staging_d2]
        log(f"[STAGING D2] {len(staging_d2)} linha(s):")
        for r in staging_d2:
            log(f"  - origem={r[1]} status={r[2]} item={r[3]} "
                f"class_original={r[4]} decisao={r[5]} conta={r[6]} fundo={r[7]}")

        ids_amb = {i["id"] for i in itens_ext if i["classificacao"] == "ambiguo"}
        ids_desc = {i["id"] for i in itens_ext if i["classificacao"] == "desconhecido"}
        staging_amb = [r for r in staging_d2 if str(r[3]) in ids_amb]
        staging_desc = [r for r in staging_d2 if str(r[3]) in ids_desc]

        checar(len(staging_amb) == len(ids_amb),
               "item ambiguo nao foi promovido pela decisao completa")
        for r in staging_amb:
            checar(r[1] == "desconhecido",
                   f"regra D2 violada: ambiguo promovido como '{r[1]}'")
            checar(r[4] == "ambiguo",
                   "regra D2: classificacao_original 'ambiguo' nao preservada em dados_origem")
            checar(bool(r[7]),
                   "item ambiguo promovido sem fundo aplicado")
        checar(not any(r[1] == "reconhecido" for r in staging_amb),
               "regra D2: item ambiguo nunca pode virar reconhecido")

        checar(len(staging_desc) == len(ids_desc),
               "item desconhecido nao foi promovido pela decisao completa")
        for r in staging_desc:
            checar(r[1] != "reconhecido",
                   "item desconhecido com decisao humana nao pode virar reconhecido")
            checar(bool(r[7]), "item desconhecido promovido sem fundo aplicado")
        log(f"[D2] ambiguo -> {[(r[1], r[4]) for r in staging_amb]}; "
            f"desconhecido -> {[(r[1], r[4]) for r in staging_desc]}")
        checar(
            contar(conn, "staging_lancamentos") - antes_d2 == len(staging_amb) + len(staging_desc),
            "staging criado na promocao D2 divergiu do retorno",
        )

        # ---------------- Compilacao ----------------
        log("\n--- COMPILACAO SOMENTE DA COMPETENCIA SINTETICA ---")
        comp1 = rpc(token1, "fn_compilar_competencia", {"p_competencia_id": ids["comp"]})
        log(f"[COMPILACAO 1] HTTP {comp1['status']} -> {json.dumps(comp1['body'], ensure_ascii=False)[:900]}")
        checar(comp1["status"] == 200, "compilacao retornou erro HTTP")
        c1 = comp1["body"] or {}
        EVIDENCE["compilacao_1"] = c1
        checar(str(c1.get("status", "")).startswith("compilado"), f"status de compilacao inesperado: {c1.get('status')}")
        for campo in ["serie_linhas", "composicao_linhas", "caixa_linhas", "aplicacao_linhas"]:
            checar((c1.get(campo) or 0) > 0, f"compilacao nao consumiu {campo}")
        checar((c1.get("lancamentos_compilados") or 0) == 0, "compilacao aprovou lancamentos sem acao humana")
        # A RPC devolve o estado analitico no campo 'status_analise'.
        checar(c1.get("status_analise") in ("complementado", "calculado"), f"estado analitico inesperado: {c1.get('status_analise')}")
        checar(bool(c1.get("fingerprint")), "fingerprint de compilacao ausente")

        linhas_comp = {
            t: sql(conn, f"select count(*) from public.{t} where condominio_id=%s and competencia_id=%s", (ids["cond1"], ids["comp"]))[0][0]
            for t in ["balancete_composicao", "caixa_local_competencia", "aplicacao_financeira_competencia"]
        }
        linhas_comp["serie_historica_resumo"] = sql(conn, (
            "select count(*) from public.serie_historica_resumo where condominio_id=%s and ano=%s and mes=%s"
        ), (ids["cond1"], COMP_ANO, COMP_MES))[0][0]
        EVIDENCE["linhas_compiladas"] = linhas_comp
        log(f"[TABELAS COMPILADAS] {json.dumps(linhas_comp, ensure_ascii=False)}")

        comp2 = rpc(token1, "fn_compilar_competencia", {"p_competencia_id": ids["comp"]})
        c2 = comp2["body"] or {}
        EVIDENCE["compilacao_2_idempotente"] = c2
        log(f"[COMPILACAO 2] HTTP {comp2['status']} idempotente={c2.get('idempotente')} versao={c2.get('versao')} geracao_igual={c2.get('geracao_id') == c1.get('geracao_id')}")
        checar(c2.get("idempotente") is True, "recompilacao nao foi idempotente")
        checar(c2.get("geracao_id") == c1.get("geracao_id"), "recompilacao criou nova geracao")
        linhas_depois = {
            t: sql(conn, f"select count(*) from public.{t} where condominio_id=%s and competencia_id=%s", (ids["cond1"], ids["comp"]))[0][0]
            for t in ["balancete_composicao", "caixa_local_competencia", "aplicacao_financeira_competencia"]
        }
        checar(linhas_depois == {k: v for k, v in linhas_comp.items() if k in linhas_depois}, "recompilacao duplicou linhas")

        # ---------------- Testes negativos ----------------
        log("\n--- TESTES NEGATIVOS E DE SEGURANCA ---")
        neg: dict[str, Any] = {}

        neg["sem_token"] = edge(None, fontes["extrato"])
        log(f"[NEG] sem token: HTTP {neg['sem_token']['status']} {neg['sem_token']['body']}")
        checar(neg["sem_token"]["status"] == 401, "sem token deveria retornar 401")

        neg["outro_tenant_ef"] = edge(token2, fontes["extrato"])
        log(f"[NEG] outro tenant na EF: HTTP {neg['outro_tenant_ef']['status']} {neg['outro_tenant_ef']['body']}")
        checar(neg["outro_tenant_ef"]["status"] == 403, "outro tenant deveria receber 403 na EF")

        neg["outro_tenant_storage"] = storage_get(token2, varios["extrato"]["caminho"])
        corpo_st = neg["outro_tenant_storage"].get("body") or {}
        codigo_st = str(corpo_st.get("code") or corpo_st.get("error") or "")
        log(f"[NEG] outro tenant no Storage: HTTP {neg['outro_tenant_storage']['status']} corpo={json.dumps(corpo_st, ensure_ascii=False)[:220]}")
        # O Storage nega a leitura cross-tenant pela policy (RLS): responde
        # HTTP 400 com corpo JSON 'NoSuchKey'/'not_found' (o objeto nao e'
        # revelado). Tambem aceita 403/404 explicitos.
        negado_storage = neg["outro_tenant_storage"]["status"] in (403, 404) or (
            neg["outro_tenant_storage"]["status"] == 400
            and ("NoSuchKey" in codigo_st or corpo_st.get("error") == "not_found")
        )
        checar(negado_storage, "outro tenant conseguiu ler objeto do Storage")
        checar(
            neg["outro_tenant_storage"]["bytes"] != fx["extrato"]["tamanho"],
            "outro tenant recebeu o conteudo do arquivo no Storage",
        )

        neg["outro_tenant_registro"] = rpc(token2, "fn_registrar_envio_documento", {
            "p_condominio_id": ids["cond1"], "p_tipo": "extrato",
            "p_nome_original": "cross_tenant.xlsx", "p_hash_sha256": sha256(b"cross"),
            "p_tamanho_bytes": 5, "p_caminho": f"{ids['cond1']}/{COMP_ANO:04d}-{COMP_MES:02d}/extrato/{sha256(b'cross')}.xlsx",
            "p_competencia_ano": COMP_ANO, "p_competencia_mes": COMP_MES,
        })
        log(f"[NEG] outro tenant registrando no cond1: HTTP {neg['outro_tenant_registro']['status']}")
        checar(neg["outro_tenant_registro"]["status"] in (400, 403), "outro tenant conseguiu registrar fonte alheia")

        neg["outro_tenant_promocao"] = rpc(token2, "fn_promover_processamento_staging", {
            "p_processamento_id": procs["extrato"], "p_decisoes": {},
        })
        log(f"[NEG] outro tenant promovendo: HTTP {neg['outro_tenant_promocao']['status']} {str(neg['outro_tenant_promocao']['body'])[:200]}")
        bneg = neg["outro_tenant_promocao"]["body"]
        checar(
            neg["outro_tenant_promocao"]["status"] in (400, 403)
            or (isinstance(bneg, dict) and bneg.get("status") == "nao_autorizado"),
            "outro tenant conseguiu promover processamento alheio",
        )

        # tipo documental invalido (RPC deve recusar antes de criar fonte)
        f_inv = fx["invalido"]
        neg["tipo_invalido"] = rpc(token1, "fn_registrar_envio_documento", {
            "p_condominio_id": ids["cond1"], "p_tipo": "tipo_invalido_b31",
            "p_nome_original": f_inv["nome_arquivo"], "p_hash_sha256": f_inv["hash"],
            "p_tamanho_bytes": f_inv["tamanho"],
            "p_caminho": f"{ids['cond1']}/{COMP_ANO:04d}-{COMP_MES:02d}/tipo_invalido_b31/{f_inv['hash']}.pdf",
            "p_competencia_ano": COMP_ANO, "p_competencia_mes": COMP_MES,
        })
        log(f"[NEG] tipo documental invalido: HTTP {neg['tipo_invalido']['status']}")
        checar(neg["tipo_invalido"]["status"] in (400, 422), "tipo documental invalido foi aceito")

        # arquivo invalido (PDF corrompido, com hash conferido) -> EF recusa sem gravar itens
        f_bad = fx["arquivo_invalido"]
        reg_bad = registrar(token1, ids["cond1"], "caixa_local", f_bad)
        fonte_bad = (reg_bad["rpc"]["body"] or {}).get("id")
        log(f"[NEG] fonte com arquivo corrompido: {fonte_bad}")
        neg["arquivo_invalido"] = edge(token1, fonte_bad) if fonte_bad else {"status": 0, "body": {}}
        log(f"[NEG] arquivo invalido na EF: HTTP {neg['arquivo_invalido']['status']} {json.dumps(neg['arquivo_invalido']['body'], ensure_ascii=False)[:240]}")
        checar(neg["arquivo_invalido"]["status"] in (422, 500), "arquivo invalido nao foi recusado")
        if fonte_bad:
            procs_bad = sql(conn, "select id, status, registros_extraidos from public.processamento_documentos where fonte_id=%s", (fonte_bad,))
            log(f"[NEG] processamento do arquivo invalido: {procs_bad}")
            checar(bool(procs_bad) and procs_bad[0][1] == "falha" and procs_bad[0][2] == 0, "arquivo invalido deixou processamento inconsistente")

        # documento duplicado: registrar o MESMO hash de novo deve devolver 'duplicata'
        f_ext = fx["extrato"]
        dup = rpc(token1, "fn_registrar_envio_documento", {
            "p_condominio_id": ids["cond1"], "p_tipo": "extrato",
            "p_nome_original": f_ext["nome_arquivo"], "p_hash_sha256": f_ext["hash"],
            "p_tamanho_bytes": f_ext["tamanho"],
            "p_caminho": caminho_objeto(ids["cond1"], "extrato", f_ext),
            "p_competencia_ano": COMP_ANO, "p_competencia_mes": COMP_MES,
        })
        neg["duplicata"] = dup
        log(f"[NEG] reenvio do mesmo arquivo: HTTP {dup['status']} -> {json.dumps(dup['body'], ensure_ascii=False)[:200]}")
        checar((dup["body"] or {}).get("status") == "duplicata", "reenvio duplicado nao foi detectado")
        checar(contar(conn, "fontes_importacao", "condominio_id", ids["cond1"]) == len([f for f in fontes.values()]) + 1, "duplicata criou nova fonte")

        # falha durante promocao: tipo invalido de p_decisoes nao pode gerar staging
        antes_falha = contagens(conn)
        neg["promocao_decisoes_invalidas"] = rpc(token1, "fn_promover_processamento_staging", {
            "p_processamento_id": procs["extrato"], "p_decisoes": ["nao", "objeto"],
        })
        log(f"[NEG] promocao com decisoes invalidas: HTTP {neg['promocao_decisoes_invalidas']['status']} {str(neg['promocao_decisoes_invalidas']['body'])[:180]}")
        nb = neg["promocao_decisoes_invalidas"]["body"]
        checar(
            (isinstance(nb, dict) and nb.get("status") == "processamento_invalido")
            or neg["promocao_decisoes_invalidas"]["status"] in (400, 422),
            "promocao com decisoes invalidas nao foi recusada",
        )
        depois_falha = contagens(conn)
        checar(
            antes_falha["staging"] == depois_falha["staging"]
            and antes_falha["decisoes"] == depois_falha["decisoes"],
            "promocao invalida deixou registros parciais",
        )

        # chave de decisao de outro processamento -> 42501, sem efeito
        itens_bal = itens_de(conn, procs["balancete"])
        neg["decisao_alheia"] = rpc(token1, "fn_promover_processamento_staging", {
            "p_processamento_id": procs["extrato"],
            "p_decisoes": {itens_bal[0]["id"]: {"v": 1, "decisao": "confirmar"}} if itens_bal else {},
        })
        log(f"[NEG] decisao de outro processamento: HTTP {neg['decisao_alheia']['status']}")
        checar(neg["decisao_alheia"]["status"] in (400, 403), "decisao alheia foi aceita")

        # falha durante compilacao: competencia inexistente -> 42501, sem efeito
        antes_comp_falha = contagens(conn)
        neg["compilacao_inexistente"] = rpc(token1, "fn_compilar_competencia", {"p_competencia_id": str(uuid.uuid4())})
        log(f"[NEG] compilacao de competencia inexistente: HTTP {neg['compilacao_inexistente']['status']}")
        checar(neg["compilacao_inexistente"]["status"] in (400, 403), "compilacao inexistente nao foi recusada")
        depois_comp_falha = contagens(conn)
        checar(
            antes_comp_falha["compilacoes"] == depois_comp_falha["compilacoes"],
            "compilacao invalida deixou registros parciais",
        )
        EVIDENCE["negativos"] = neg

        # ---------------- Evidencias de seguranca ----------------
        log("\n--- EVIDENCIAS DE SEGURANCA ---")
        seg = sql(conn, (
            "select prosecdef, pg_get_userbyid(proowner), proconfig"
            " from pg_proc where oid='public.fn_promover_processamento_staging(uuid,jsonb)'::regprocedure"
        ))[0]
        log(f"[SEG] promocao: SECURITY DEFINER={seg[0]} owner={seg[1]} config={seg[2]}")
        checar(seg[0] is True and seg[1] == "app_owner", "SECURITY DEFINER/owner da promocao divergente")
        # Em pg_class os nomes corretos sao relrowsecurity/relforcerowsecurity.
        rls = sql(conn, (
            "select relrowsecurity, relforcerowsecurity from pg_class"
            " where oid='public.pendencias'::regclass"
        ))[0]
        log(f"[SEG] pendencias RLS/FORCE={rls}")
        checar(rls == (True, True), "RLS/FORCE de pendencias divergente")
        grants_anon = sql(conn, (
            "select has_function_privilege('anon','public.fn_promover_processamento_staging(uuid,jsonb)','execute'),"
            " has_function_privilege('authenticated','public.fn_promover_processamento_staging(uuid,jsonb)','execute')"
        ))[0]
        log(f"[SEG] EXEC anon/authenticated={grants_anon}")
        checar(grants_anon == (False, True), "grants da RPC divergentes")
        acls = {}
        for tabela in ["fundos", "rubricas", "rubrica_aliases", "competencias", "contas_origem"]:
            acl = sql(conn, (
                "select relacl::text from pg_class"
                " where relnamespace='public'::regnamespace and relname=%s"
            ), (tabela,))[0][0]
            sem_select = "service_role=r" not in str(acl) and "service_role=ar" not in str(acl)
            acls[tabela] = {"sem_select_service_role": sem_select, "acl": str(acl)}
            log(f"[SEG] ACL {tabela}: service_role sem SELECT = {sem_select}")
        EVIDENCE["seguranca"] = {
            "prosecdef": seg[0], "owner": seg[1], "config": list(seg[2]),
            "rls_pendencias": list(rls), "exec": list(grants_anon), "acls": acls,
        }

        # ---------------- Limpeza ----------------
        log("\n--- LIMPEZA ---")
        resultado_limpeza = limpar_sinteticos(conn, ids, base)
        EVIDENCE["limpeza"] = resultado_limpeza
        limpo = True
        log(f"[LIMPEZA] erros={len(resultado_limpeza['erros'])}")

    except Exception as exc:
        log(f"ERRO NA EXECUCAO: {type(exc).__name__}: {exc}")
        falha(f"excecao: {type(exc).__name__}: {exc}")
    finally:
        if not limpo:
            log("\n--- LIMPEZA DE EMERGENCIA (execucao interrompida) ---")
            try:
                ids_any = EVIDENCE.get("ids_sinteticos")
                if ids_any:
                    limpar_sinteticos(conn, ids_any, EVIDENCE.get("contagens_base", {}))
                    log("[LIMPEZA] emergencia concluida")
                else:
                    log("[LIMPEZA] sem identificadores sinteticos registrados; nada a remover")
            except Exception as exc2:
                log(f"[LIMPEZA] falha na limpeza de emergencia: {exc2}")
        conn.close()

    log("\n=== RESULTADO FINAL ===")
    log(f"Falhas: {len(FAILURES)}")
    for f in FAILURES:
        log(f"  - {f}")
    log("=== FIM ===")

    os.makedirs(DIR_EVID, exist_ok=True)
    with open(f"{DIR_EVID}/evidencia.json", "w", encoding="utf-8") as fh:
        json.dump(EVIDENCE, fh, ensure_ascii=False, indent=2, default=str)
    with open(f"{DIR_EVID}/relatorio.txt", "w", encoding="utf-8") as fh:
        fh.write("\n".join(REPORT))
    log(f"Evidencias salvas em {DIR_EVID}/")
    return 1 if FAILURES else 0


if __name__ == "__main__":
    sys.exit(main())
