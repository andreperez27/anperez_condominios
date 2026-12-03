# -*- coding: utf-8 -*-
"""
E6.7.2-B3.1 - Validacao ponta a ponta do extrator canonico no DEV.
Usa APENAS dados sinteticos, isolados do Quinta da Niagara e de outubro/2026.
Nao acessa PROD. Nao altera Edge Function, RPCs nem migrations.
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

DEV_DB_HOST = os.environ.get("DEV_DB_HOST", "db.hjaknwsxarykuvjftbte.supabase.co")
DEV_DB_PORT = int(os.environ.get("DEV_DB_PORT", "5432"))
DEV_DB_USER = os.environ.get("DEV_DB_USER", "postgres")
DEV_DB_PASSWORD = os.environ.get("PGPASSWORD", "")
DEV_DB_NAME = os.environ.get("DEV_DB_NAME", "postgres")

SUPABASE_URL = os.environ.get("SUPABASE_URL", "https://hjaknwsxarykuvjftbte.supabase.co")
SUPABASE_ANON_KEY = os.environ.get("SUPABASE_ANON_KEY", "")
SUPABASE_SERVICE_ROLE_KEY = os.environ.get("SUPABASE_SERVICE_ROLE_KEY", "")

BUCKET = "documentos"

if not DEV_DB_PASSWORD:
    print("ERRO: defina PGPASSWORD antes de executar este script.")
    sys.exit(1)
if not SUPABASE_ANON_KEY:
    print("ERRO: defina SUPABASE_ANON_KEY antes de executar este script.")
    sys.exit(1)

REPORT: list[str] = []
EVIDENCE: dict[str, Any] = {}
FAILURES: list[str] = []


def log(msg: str) -> None:
    print(msg, flush=True)
    REPORT.append(msg)


def falha(msg: str) -> None:
    log(f"FALHA: {msg}")
    FAILURES.append(msg)


def conectar_banco():
    conn = psycopg2.connect(
        host=DEV_DB_HOST, port=DEV_DB_PORT, user=DEV_DB_USER,
        password=DEV_DB_PASSWORD, dbname=DEV_DB_NAME, connect_timeout=20,
    )
    conn.autocommit = False
    return conn


def hash_sha256(conteudo: bytes) -> str:
    return hashlib.sha256(conteudo).hexdigest()


def jwt_role(token: str) -> str | None:
    """Le o claim 'role' de um JWT sem validar assinatura (diagnostico)."""
    try:
        payload = token.split(".")[1]
        payload += "=" * (-len(payload) % 4)
        return json.loads(base64.urlsafe_b64decode(payload)).get("role")
    except Exception:
        return None


def limpar_residuos_anteriores(conn):
    cur = conn.cursor()
    cur.execute("select id from public.condominios where nome='COND TESTE B3.1 - SINTETICO'")
    cond_ids = [str(r[0]) for r in cur.fetchall()]
    for cond_id in cond_ids:
        cur.execute("delete from public.pendencias where condominio_id=%s", (cond_id,))
        cur.execute("delete from public.processamento_itens where condominio_id=%s", (cond_id,))
        cur.execute("delete from public.processamento_documentos where condominio_id=%s", (cond_id,))
        cur.execute("delete from public.fontes_importacao where condominio_id=%s", (cond_id,))
        cur.execute("delete from public.config_documentos_esperados where condominio_id=%s", (cond_id,))
        cur.execute("delete from public.contas_origem where condominio_id=%s", (cond_id,))
        cur.execute("delete from public.rubrica_aliases where rubrica_id in (select id from public.rubricas where condominio_id=%s)", (cond_id,))
        cur.execute("delete from public.rubricas where condominio_id=%s", (cond_id,))
        cur.execute("delete from public.fundos where condominio_id=%s", (cond_id,))
        cur.execute("delete from public.membros where condominio_id=%s", (cond_id,))
        cur.execute("delete from public.competencias where condominio_id=%s", (cond_id,))
        cur.execute("delete from public.condominios where id=%s", (cond_id,))
    # Remove usuarios de teste anteriores (mais agressivo)
    cur.execute("select id from auth.users where email like 'b31-teste%%@example.invalid'")
    user_ids = [str(r[0]) for r in cur.fetchall()]
    for uid in user_ids:
        cur.execute("delete from public.perfis where id=%s", (uid,))
        cur.execute("delete from auth.identities where user_id=%s", (uid,))
        cur.execute("delete from auth.users where id=%s", (uid,))
    conn.commit()
    cur.close()
    if cond_ids or user_ids:
        log(f"[LIMPEZA PREVIA] Removidos {len(cond_ids)} condominios e {len(user_ids)} usuarios residuais")


def criar_dados_sinteticos(conn, perfil_id: str, email: str) -> dict[str, str]:
    ids: dict[str, str] = {}
    cur = conn.cursor()
    ids["perfil_id"] = perfil_id
    ids["email"] = email

    cur.execute(
        "insert into condominios (nome, cnpj) values (%s, %s) returning id",
        ("COND TESTE B3.1 - SINTETICO", "00.000.000/0001-91"),
    )
    cond_id = str(cur.fetchone()[0])
    ids["condominio_id"] = cond_id

    cur.execute(
        "insert into membros (condominio_id, perfil_id, papel, ativo)"
        " values (%s, %s, 'auditor', true)",
        (cond_id, perfil_id),
    )

    cur.execute(
        "insert into competencias (condominio_id, ano, mes, data_inicio, data_fim)"
        " values (%s, 2026, 9, '2026-09-01', '2026-09-30') returning id",
        (cond_id,),
    )
    comp_id = str(cur.fetchone()[0])
    ids["competencia_id"] = comp_id

    cur.execute(
        "insert into fundos (condominio_id, codigo, nome, natureza, ativo)"
        " values (%s, '1', 'CONTA CONDOMINIO', 'principal', true) returning id",
        (cond_id,),
    )
    fundo_principal = str(cur.fetchone()[0])
    ids["fundo_principal"] = fundo_principal

    cur.execute(
        "insert into fundos (condominio_id, codigo, nome, natureza, ativo)"
        " values (%s, 'APL', 'APLICACAO FINANCEIRA', 'aplicacao_financeira', true)"
        " returning id",
        (cond_id,),
    )
    fundo_aplicacao = str(cur.fetchone()[0])
    ids["fundo_aplicacao"] = fundo_aplicacao

    cur.execute(
        "insert into rubricas (condominio_id, codigo, nome, natureza, fundo_padrao,"
        " ativo) values (%s, '1', 'TAXA CONDOMINIAL', 'receita', %s, true)"
        " returning id",
        (cond_id, fundo_principal),
    )
    rubrica_taxa = str(cur.fetchone()[0])
    ids["rubrica_taxa"] = rubrica_taxa

    cur.execute(
        "insert into rubricas (condominio_id, codigo, nome, natureza, fundo_padrao,"
        " ativo) values (%s, '2', 'DESPESAS COM PESSOAL', 'despesa', %s, true)"
        " returning id",
        (cond_id, fundo_principal),
    )
    rubrica_pessoal = str(cur.fetchone()[0])
    ids["rubrica_pessoal"] = rubrica_pessoal

    cur.execute(
        "insert into contas_origem (condominio_id, codigo, descricao_origem,"
        " fundo_id, rubrica_id, status, ativo)"
        " values (%s, '1001', 'CONDOMINIOS EM ATRASO', %s, %s, 'confirmada', true)"
        " returning id",
        (cond_id, fundo_principal, rubrica_taxa),
    )
    ids["conta_1001"] = str(cur.fetchone()[0])

    cur.execute(
        "insert into contas_origem (condominio_id, codigo, descricao_origem,"
        " fundo_id, rubrica_id, status, ativo)"
        " values (%s, '1002', 'CONSUMO DE AGUA', %s, %s, 'confirmada', true)"
        " returning id",
        (cond_id, fundo_principal, rubrica_pessoal),
    )
    ids["conta_1002"] = str(cur.fetchone()[0])

    for rubrica_id, alias in [(rubrica_taxa, "TAXA CONDOMINIAL"), (rubrica_pessoal, "DESPESAS COM PESSOAL")]:
        cur.execute(
            "insert into rubrica_aliases (rubrica_id, fonte, alias, contexto,"
            " prioridade, ativo) values (%s, 'balancete', %s, null, 1, true)",
            (rubrica_id, alias),
        )

    catalogo = [
        ("extrato", "Extrato mensal sintetico", "extrato", ["xlsx", "csv"]),
        ("balancete", "Balancete sintetico", "balancete", ["pdf"]),
        ("despesas_locais", "Conta de despesas locais sintetica", "caixa_local", ["pdf"]),
        ("extrato_aplicacao", "Extrato de aplicacao sintetico", "extrato", ["pdf", "xlsx", "csv"]),
    ]
    for tipo, nome, fonte, extensoes in catalogo:
        cur.execute(
            "insert into config_documentos_esperados"
            " (condominio_id, tipo, nome, fonte, layouts_aceitos, ordem, pendencia_auditor,"
            " ativo, extensoes_aceitas)"
            " values (%s, %s, %s, %s, %s, 100, false, true, %s)",
            (cond_id, tipo, nome, fonte, ["sintetico"], extensoes),
        )

    conn.commit()
    cur.close()
    log(f"[DADOS] Condominio sintetico: {cond_id}")
    log(f"[DADOS] Competencia: {comp_id} (2026-09, sintetica)")
    log(f"[DADOS] Fundo aplicacao: {fundo_aplicacao}")
    return ids


def criar_usuario_auth(conn) -> tuple[str, str, str]:
    """Cria usuario sintetico e retorna (user_id, email, jwt). Tenta Admin API, signup e SQL."""
    senha = "B31SenhaSintetica!2026"
    email = f"b31-teste-{uuid.uuid4().hex[:8]}@example.invalid"

    def tentar_login():
        return requests.post(
            f"{SUPABASE_URL}/auth/v1/token?grant_type=password",
            headers={"apikey": SUPABASE_ANON_KEY, "Content-Type": "application/json"},
            json={"email": email, "password": senha},
            timeout=30,
        )

    user_id = None
    token = None

    # 0. Diagnostico da service_role key
    if SUPABASE_SERVICE_ROLE_KEY:
        log(f"[AUTH] service_role role claim: {jwt_role(SUPABASE_SERVICE_ROLE_KEY)}")

    # 1. Admin API
    if SUPABASE_SERVICE_ROLE_KEY and jwt_role(SUPABASE_SERVICE_ROLE_KEY) == "service_role":
        log("[AUTH] Tentando Admin API...")
        r = requests.post(
            f"{SUPABASE_URL}/auth/v1/admin/users",
            headers={"apikey": SUPABASE_SERVICE_ROLE_KEY, "Authorization": f"Bearer {SUPABASE_SERVICE_ROLE_KEY}", "Content-Type": "application/json"},
            json={"email": email, "password": senha, "email_confirm": True},
            timeout=30,
        )
        log(f"[AUTH] Admin API status={r.status_code}: {r.text[:300]}")
        if r.status_code in (200, 201):
            data = r.json()
            user_id = data.get("id")
            if user_id:
                log(f"[AUTH] Usuario criado via Admin API: {user_id}")

    # 2. Signup publico
    if not user_id:
        log("[AUTH] Tentando signup publico...")
        r = requests.post(
            f"{SUPABASE_URL}/auth/v1/signup",
            headers={"apikey": SUPABASE_ANON_KEY, "Content-Type": "application/json"},
            json={"email": email, "password": senha},
            timeout=30,
        )
        log(f"[AUTH] signup status={r.status_code}: {r.text[:300]}")
        if r.status_code in (200, 201):
            data = r.json()
            user_id = (data.get("user") or {}).get("id") or data.get("id")
            if data.get("access_token"):
                token = data["access_token"]
                log("[AUTH] Signup retornou sessao, JWT obtido")
                # cria perfil/membro depois via conn; mas precisamos user_id
            if user_id:
                # confirma email via SQL
                cur = conn.cursor()
                cur.execute("update auth.users set email_confirmed_at = coalesce(email_confirmed_at, now()) where email=%s", (email,))
                conn.commit()
                cur.close()

    # 3. Fallback SQL (padrao dos testes pgTAP)
    if not user_id:
        log("[AUTH] Fallback: criando usuario via SQL (padrao test_criar_usuario)...")
        cur = conn.cursor()
        cur.execute("create extension if not exists pgcrypto")
        conn.commit()
        cur.execute("select id from auth.users where email=%s", (email,))
        row = cur.fetchone()
        if row:
            user_id = str(row[0])
        else:
            user_id = str(uuid.uuid4())
            cur.execute(
                "insert into auth.users (instance_id, id, aud, role, email, encrypted_password,"
                " email_confirmed_at, raw_app_meta_data, raw_user_meta_data,"
                " created_at, updated_at, confirmation_token, email_change,"
                " email_change_token_new, recovery_token)"
                " values ('00000000-0000-0000-0000-000000000000', %s, 'authenticated', 'authenticated',"
                " %s, extensions.crypt(%s, extensions.gen_salt('bf')), now(),"
                " '{\"provider\":\"email\",\"providers\":[\"email\"]}'::jsonb,"
                " jsonb_build_object('nome', 'Testador B3.1'),"
                " now(), now(), '', '', '', '')",
                (user_id, email, senha),
            )
            cur.execute(
                "insert into auth.identities (id, user_id, provider_id, identity_data, provider,"
                " last_sign_in_at, created_at, updated_at)"
                " values (gen_random_uuid(), %s, %s, %s::jsonb, 'email', now(), now(), now())",
                (user_id, email, json.dumps({"sub": user_id, "email": email, "email_verified": True})),
            )
        # garante perfil
        cur.execute(
            "insert into public.perfis (id, nome, email) values (%s, 'Testador B3.1', %s)"
            " on conflict (id) do update set nome=excluded.nome, email=excluded.email",
            (user_id, email),
        )
        conn.commit()
        cur.close()
        log(f"[AUTH] Usuario criado via SQL: {user_id}")

    # 4. Login (se token nao obtido ainda)
    if not token:
        r = tentar_login()
        log(f"[AUTH] login status={r.status_code}: {r.text[:200]}")
        if r.status_code != 200:
            raise RuntimeError(f"Falha ao fazer login apos criacao: {r.status_code} {r.text[:500]}")
        data = r.json()
        token = data.get("access_token")
        if not token:
            raise RuntimeError(f"JWT nao retornado: {data}")

    # garante perfil (caso Admin API/signup nao tenha criado)
    cur = conn.cursor()
    cur.execute(
        "insert into public.perfis (id, nome, email) values (%s, 'Testador B3.1', %s)"
        " on conflict (id) do update set nome=excluded.nome, email=excluded.email",
        (user_id, email),
    )
    conn.commit()
    cur.close()

    log(f"[AUTH] Usuario autenticado e JWT obtido: {user_id}")
    return user_id, email, token


def gerar_extrato_xlsx() -> bytes:
    wb = Workbook()
    ws = wb.active
    ws.title = "Extrato"
    ws.append(["Periodo", "de:", "01/09/2026", "ate", "30/09/2026"])
    ws.append([])
    ws.append(["CONTA", "DATA", "HISTORICO", "DEBITO", "CREDITO"])
    ws.append(["1001", "05/09/2026", "RC.UN.000012", 1500.00, 0.0])
    ws.append(["1002", "10/09/2026", "CB.00000015", 0.0, 300.00])
    ws.append(["RESUMO"])
    ws.append(["SALDO INICIAL", None, None, None, 5000.00])
    ws.append(["DEBITO TOTAL", None, None, None, 1500.00])
    ws.append(["CREDITO TOTAL", None, None, None, 300.00])
    ws.append(["SALDO FINAL", None, None, None, 3800.00])
    buf = io.BytesIO()
    wb.save(buf)
    return buf.getvalue()


def gerar_pdf_texto(linhas: list[str]) -> bytes:
    buf = io.BytesIO()
    c = canvas.Canvas(buf, pagesize=A4)
    y = 800
    for linha in linhas:
        c.drawString(50, y, linha)
        y -= 18
        if y < 50:
            c.showPage()
            y = 800
    c.save()
    return buf.getvalue()


def gerar_balancete_pdf() -> bytes:
    linhas = [
        "BALANCETE MENSAL",
        "Periodo 01/09/2026 ate 30/09/2026",
        "COMPOSICAO DE ARRECADACAO",
        "TAXA CONDOMINIAL 12.000,00",
        "TOTAL 12.000,00",
        "COMPOSICAO DAS DESPESAS ORDINARIAS",
        "DESPESAS COM PESSOAL 4.500,00",
        "RESUMO FINANCEIRO",
        "DESCRICAO SALDO ANT. CREDITOS DEBITOS SALDO",
        "CONTA CONDOMINIO 5.000,00 12.000,00 -4.500,00 12.500,00",
        "SALDO FINAL 5.000,00 12.000,00 -4.500,00 12.500,00",
        "SALDO CAIXA LOCAL EM 30/09/2026 800,00",
    ]
    return gerar_pdf_texto(linhas)


def gerar_caixa_pdf() -> bytes:
    linhas = [
        "Periodo de: 01/09/2026 ate 30/09/2026",
        "SALDO ANTERIOR 1.000,00",
        "05/09/2026 REMESSA SINDICO 600,00",
        "10/09/2026 PAGAMENTO NF 250,00",
        "SALDO DA CONTA DESPESAS LOCAIS 1.350,00",
    ]
    return gerar_pdf_texto(linhas)


def gerar_aplicacao_pdf() -> bytes:
    linhas = [
        "EXTRATO DA CONTA INVESTIMENTO",
        "Periodo de 01/09/2026 a 30/09/2026",
        "SUMARIO - DISTRIBUICAO",
        "CONTA CORRENTE 1.000,00 1.000,00 1.000,00 1.000,00",
        "FUNDOS DE INVESTIMENTO 5.000,00 5.000,00 5.100,00 5.100,00",
        "TOTAL 6.000,00 6.000,00 6.100,00 6.100,00",
        "CONTA CORRENTE - MOVIMENTACAO",
        "01/09/2026 SALDO ANTERIOR 1.000,00",
        "05/09/2026 APLICACAO FUNDO -500,00 500,00",
        "10/09/2026 RESGATE FUNDO 500,00 1.000,00",
        "TOTAL DE",
        "500,00",
        "CREDITOS",
        "TOTAL DE",
        "-500,00",
        "DEBITOS",
        "TOTAL EM FUNDOS 5.050,00 50,00 5.100,00 100,00",
    ]
    return gerar_pdf_texto(linhas)


def gerar_fixtures() -> dict:
    return {
        "extrato": ("extrato_sintetico.xlsx", gerar_extrato_xlsx(), "xlsx", "extrato"),
        "balancete": ("balancete_sintetico.pdf", gerar_balancete_pdf(), "pdf", "balancete"),
        "caixa": ("caixa_sintetico.pdf", gerar_caixa_pdf(), "pdf", "despesas_locais"),
        "aplicacao": ("aplicacao_sintetico.pdf", gerar_aplicacao_pdf(), "pdf", "extrato_aplicacao"),
    }


def criar_fonte(conn, cond_id, comp_id, tipo_envio, nome_arquivo, hash_sha256) -> str:
    cur = conn.cursor()
    cur.execute(
        "insert into fontes_importacao"
        " (condominio_id, fonte, nome_arquivo, caminho_relativo, hash_sha256,"
        " tamanho_bytes, layout, competencia_id, status, tipo_envio)"
        " values (%s, %s, %s, %s, %s, %s, 'sintetico', %s, 'recebido', %s)"
        " returning id",
        (cond_id, tipo_envio, nome_arquivo, nome_arquivo, hash_sha256, len(hash_sha256), comp_id, tipo_envio),
    )
    fonte_id = str(cur.fetchone()[0])
    conn.commit()
    cur.close()
    return fonte_id


MIME_POR_EXT = {
    "pdf": "application/pdf",
    "xlsx": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    "xls": "application/vnd.ms-excel",
    "csv": "text/csv",
}


def upload_storage(bucket, caminho, conteudo, token, content_type) -> None:
    r = requests.post(
        f"{SUPABASE_URL}/storage/v1/object/{bucket}/{caminho}",
        headers={
            "Authorization": f"Bearer {token}",
            "apikey": SUPABASE_ANON_KEY,
            "Content-Type": content_type,
        },
        data=conteudo,
        timeout=60,
    )
    if r.status_code not in (200, 201):
        raise RuntimeError(f"Falha upload Storage {caminho}: {r.status_code} {r.text[:300]}")


def chamar_edge_function(token, fonte_id, forcar=False) -> dict:
    r = requests.post(
        f"{SUPABASE_URL}/functions/v1/processar-documento",
        headers={
            "Authorization": f"Bearer {token}",
            "apikey": SUPABASE_ANON_KEY,
            "Content-Type": "application/json",
        },
        json={"p_fonte_id": fonte_id, "forcar": forcar},
        timeout=120,
    )
    return {"status": r.status_code, "body": r.json() if r.text else {}}


def rpc_promover(token, processamento_id, decisoes) -> dict:
    r = requests.post(
        f"{SUPABASE_URL}/rest/v1/rpc/fn_promover_processamento_staging",
        headers={
            "Authorization": f"Bearer {token}",
            "apikey": SUPABASE_ANON_KEY,
            "Content-Type": "application/json",
            "Prefer": "return=representation",
        },
        json={"p_processamento_id": processamento_id, "p_decisoes": decisoes},
        timeout=60,
    )
    return {"status": r.status_code, "body": r.json() if r.text else {}}


def rpc_compilar(token, competencia_id) -> dict:
    r = requests.post(
        f"{SUPABASE_URL}/rest/v1/rpc/fn_compilar_competencia",
        headers={
            "Authorization": f"Bearer {token}",
            "apikey": SUPABASE_ANON_KEY,
            "Content-Type": "application/json",
            "Prefer": "return=representation",
        },
        json={"p_competencia_id": competencia_id},
        timeout=60,
    )
    return {"status": r.status_code, "body": r.json() if r.text else {}}


def consultar_itens(conn, processamento_id) -> list:
    cur = conn.cursor()
    cur.execute(
        "select ordem, classificacao, codigo_conta, descricao_origem, dados, chave_natural"
        " from public.processamento_itens where processamento_id=%s order by ordem",
        (processamento_id,),
    )
    rows = cur.fetchall()
    cur.close()
    return rows


def consultar_pendencias(conn, fonte_id) -> list:
    cur = conn.cursor()
    cur.execute(
        "select codigo, tipo, gravidade, titulo, descricao, staging_referencia"
        " from public.pendencias where fonte_id=%s order by criada_em",
        (fonte_id,),
    )
    rows = cur.fetchall()
    cur.close()
    return rows


def limpar_dados_sinteticos(conn, ids) -> None:
    cur = conn.cursor()
    cond_id = ids["condominio_id"]
    perfil_id = ids["perfil_id"]

    cur.execute("delete from public.pendencias where condominio_id=%s", (cond_id,))
    cur.execute("delete from public.processamento_itens where condominio_id=%s", (cond_id,))
    cur.execute("delete from public.processamento_documentos where condominio_id=%s", (cond_id,))
    cur.execute("delete from public.fontes_importacao where condominio_id=%s", (cond_id,))
    cur.execute("delete from public.config_documentos_esperados where condominio_id=%s", (cond_id,))
    cur.execute("delete from public.contas_origem where condominio_id=%s", (cond_id,))
    cur.execute("delete from public.rubrica_aliases where rubrica_id in (select id from public.rubricas where condominio_id=%s)", (cond_id,))
    cur.execute("delete from public.rubricas where condominio_id=%s", (cond_id,))
    cur.execute("delete from public.fundos where condominio_id=%s", (cond_id,))
    cur.execute("delete from public.membros where condominio_id=%s", (cond_id,))
    cur.execute("delete from public.competencias where condominio_id=%s", (cond_id,))
    cur.execute("delete from public.perfis where id=%s", (perfil_id,))
    cur.execute("delete from auth.identities where user_id=%s", (perfil_id,))
    cur.execute("delete from auth.users where id=%s", (perfil_id,))
    cur.execute("delete from public.condominios where id=%s", (cond_id,))

    conn.commit()
    cur.close()
    log(f"[LIMPEZA] Dados sinteticos removidos do condominio {cond_id}")


def main() -> int:
    log("=== E6.7.2-B3.1 - Validacao ponta a ponta no DEV ===")
    log(f"Projeto: hjaknwsxarykuvjftbte")
    log(f"Banco: {DEV_DB_HOST}:{DEV_DB_PORT}")
    log("Dados: 100% sinteticos. Sem PROD, sem outubro/2026, sem dados reais.")

    conn = conectar_banco()
    try:
        limpar_residuos_anteriores(conn)
        user_id, email, token = criar_usuario_auth(conn)
        EVIDENCE["jwt_obtido"] = True
        ids = criar_dados_sinteticos(conn, user_id, email)
        EVIDENCE["ids_sinteticos"] = ids

        fixtures = gerar_fixtures()
        fontes: dict[str, str] = {}
        processamentos: dict[str, str] = {}
        resultados_ef: dict[str, dict] = {}

        for nome, (nome_arquivo, conteudo, ext, tipo_envio) in fixtures.items():
            h = hash_sha256(conteudo)
            log(f"[FIXTURE] {nome}: {nome_arquivo} ({len(conteudo)} bytes, sha256={h[:12]}...)")

            caminho = f"sintetico/{ids['condominio_id']}/{nome_arquivo}"
            upload_storage(BUCKET, caminho, conteudo, token)
            log(f"[STORAGE] Upload ok: {caminho}")

            fonte_id = criar_fonte(
                conn, ids["condominio_id"], ids["competencia_id"],
                tipo_envio, nome_arquivo, h,
            )
            fontes[nome] = fonte_id
            log(f"[FONTE] {nome}: {fonte_id}")

            res = chamar_edge_function(token, fonte_id)
            resultados_ef[nome] = res
            log(f"[EDGE] {nome}: HTTP {res['status']} -> {json.dumps(res['body'], ensure_ascii=False)[:300]}")

            body = res["body"]
            proc_id = body.get("id")
            if proc_id:
                processamentos[nome] = proc_id
                log(f"[PROCESSAMENTO] {nome}: id={proc_id} status={body.get('status')}")

        conn.commit()

        # ---- Verificacoes de contrato ----
        log("\n--- VERIFICACOES DE CONTRATO ---")
        for nome, proc_id in processamentos.items():
            rows = consultar_itens(conn, proc_id)
            kinds = [(r[4] or {}).get("kind") if isinstance(r[4], dict) else None for r in rows]
            log(f"[ITENS] {nome}: {len(rows)} itens, kinds={kinds}")
            EVIDENCE[f"itens_{nome}"] = [{"ordem": r[0], "classificacao": r[1], "kind": (r[4] or {}).get("kind") if isinstance(r[4], dict) else None, "chave_natural": r[5]} for r in rows]

        extrato_kinds = [(r[4] or {}).get("kind") for r in consultar_itens(conn, processamentos["extrato"])]
        if not all(k == "lancamento" for k in extrato_kinds):
            falha("Extrato deve conter apenas kind='lancamento'")

        bal_kinds = [(r[4] or {}).get("kind") for r in consultar_itens(conn, processamentos["balancete"])]
        if "serie" not in bal_kinds or "composicao" not in bal_kinds:
            falha("Balancete deve conter serie e composicao")

        cx_kinds = [(r[4] or {}).get("kind") for r in consultar_itens(conn, processamentos["caixa"])]
        if not all(k == "caixa" for k in cx_kinds):
            falha("Caixa deve conter apenas kind='caixa'")

        ap_kinds = [(r[4] or {}).get("kind") for r in consultar_itens(conn, processamentos["aplicacao"])]
        if not all(k == "aplicacao" for k in ap_kinds):
            falha("Aplicacao deve conter apenas kind='aplicacao'")

        for nome, fonte_id in fontes.items():
            pends = consultar_pendencias(conn, fonte_id)
            log(f"[PENDENCIAS] {nome}: {len(pends)} pendencias")
            for p in pends:
                log(f"  - {p[0]} ({p[2]}): {p[3]}")

        # ---- Promocao ----
        log("\n--- PROMOCAO (RPC B2.3) ---")
        proc_extrato = processamentos["extrato"]
        decisoes = {"1": {"v": 1, "decisao": "confirmar", "justificativa": "teste sintetico B3.1"}}
        res_promo = rpc_promover(token, proc_extrato, decisoes)
        log(f"[PROMO] HTTP {res_promo['status']} -> {json.dumps(res_promo['body'], ensure_ascii=False)[:500]}")
        EVIDENCE["promocao"] = res_promo

        # ---- Compilacao ----
        log("\n--- COMPILACAO (fn_compilar_competencia) ---")
        res_comp = rpc_compilar(token, ids["competencia_id"])
        log(f"[COMP] HTTP {res_comp['status']} -> {json.dumps(res_comp['body'], ensure_ascii=False)[:500]}")
        EVIDENCE["compilacao"] = res_comp

        # ---- Testes negativos ----
        log("\n--- TESTES NEGATIVOS ---")
        r_sem = requests.post(
            f"{SUPABASE_URL}/functions/v1/processar-documento",
            headers={"apikey": SUPABASE_ANON_KEY, "Content-Type": "application/json"},
            json={"p_fonte_id": fontes["extrato"]},
            timeout=60,
        )
        log(f"[NEG] Sem token: HTTP {r_sem.status_code}")
        if r_sem.status_code != 401:
            falha("Sem token deveria retornar 401")

        r_inex = chamar_edge_function(token, str(uuid.uuid4()))
        log(f"[NEG] Fonte inexistente: HTTP {r_inex['status']}")
        if r_inex["status"] != 404:
            falha("Fonte inexistente deveria retornar 404")

        # ---- Reprocessamento ----
        log("\n--- REPROCESSAMENTO ---")
        res_re = chamar_edge_function(token, fontes["extrato"], forcar=True)
        log(f"[REPROC] HTTP {res_re['status']} -> reprocessado={res_re['body'].get('reprocessado')}")
        if not res_re["body"].get("reprocessado"):
            falha("Reprocessamento deveria indicar reprocessado=true")

        # ---- Limpeza ----
        log("\n--- LIMPEZA ---")
        limpar_dados_sinteticos(conn, ids)

    except Exception as e:
        log(f"ERRO NA EXECUCAO: {type(e).__name__}: {e}")
        falha(str(e))
        return 1
    finally:
        conn.close()

    log("\n=== RELATORIO FINAL ===")
    log(f"Total de falhas: {len(FAILURES)}")
    for f in FAILURES:
        log(f"  - {f}")
    log("=== FIM ===")

    os.makedirs("dados_trabalho/e672_b3_1", exist_ok=True)
    with open("dados_trabalho/e672_b3_1/evidencia.json", "w", encoding="utf-8") as f:
        json.dump(EVIDENCE, f, ensure_ascii=False, indent=2, default=str)
    with open("dados_trabalho/e672_b3_1/relatorio.txt", "w", encoding="utf-8") as f:
        f.write("\n".join(REPORT))

    log("Relatorio salvo em dados_trabalho/e672_b3_1/")
    return 1 if FAILURES else 0


if __name__ == "__main__":
    sys.exit(main())
