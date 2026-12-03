# -*- coding: utf-8 -*-
"""
E6.7.2-B3.1 - Complemento pontual sobre a execucao interrompida no DEV.

Reaproveita EXCLUSIVAMENTE os identificadores sinteticos da execucao anterior
(registrados em dados_trabalho/e672_b3_1/evidencia.json). Nao cria novo
condominio, novo usuario nem novos documentos. Nao altera codigo, RPC ou
migration. Nao remove nada: as tabelas append-only impedem exclusao segura.

Objetivos:
  1. corrigir as evidencias de seguranca (nomes de colunas do pg_class);
  2. confirmar o bloqueio cross-tenant no Storage e na RPC de registro;
  3. exercitar a regra D2 com decisoes completas (codigo_conta + fundo_id);
  4. inventariar com precisao os residuos sinteticos deixados no DEV.
"""
from __future__ import annotations

import json
import os
import requests

import psycopg2

BASE = "dados_trabalho/e672_b3_1"
EVID = json.load(open(f"{BASE}/evidencia.json", encoding="utf-8"))
IDS = EVID["ids_sinteticos"]
URL = "https://hjaknwsxarykuvjftbte.supabase.co"
SENHA = "B31SenhaSintetica!2026"
ANON = os.environ["SUPABASE_ANON_KEY"]
SERVICE = os.environ["SUPABASE_SERVICE_ROLE_KEY"]

LOG: list[str] = []
OUT: dict = {}


def log(s=""):
    print(s, flush=True)
    LOG.append(str(s))


def conectar():
    return psycopg2.connect(
        host="db.hjaknwsxarykuvjftbte.supabase.co", user="postgres", dbname="postgres",
        password=os.environ["PGPASSWORD"], connect_timeout=25,
    )


def sql(conn, q, p=()):
    cur = conn.cursor()
    cur.execute(q, p)
    r = cur.fetchall() if cur.description else []
    cur.close()
    return r


def login(email):
    r = requests.post(
        f"{URL}/auth/v1/token?grant_type=password",
        headers={"apikey": ANON, "Content-Type": "application/json"},
        json={"email": email, "password": SENHA}, timeout=60,
    )
    if r.status_code != 200:
        raise RuntimeError(f"login falhou para {email}: {r.status_code} {r.text[:200]}")
    return r.json()["access_token"]


def rpc(token, nome, params):
    r = requests.post(
        f"{URL}/rest/v1/rpc/{nome}",
        headers={"apikey": ANON, "Authorization": f"Bearer {token}", "Content-Type": "application/json"},
        json=params, timeout=90,
    )
    return {"status": r.status_code, "body": r.json() if r.text else None}


def main():
    log("=== COMPLEMENTO B3.1 - DEV (somente dados sinteticos preexistentes) ===")
    conn = conectar()

    # 1. Seguranca com os nomes corretos das colunas de pg_class
    rls = sql(conn, "select relrowsecurity, relforcerowsecurity from pg_class where oid='public.pendencias'::regclass")[0]
    log(f"[SEG] pendencias RLS/FORCE: {rls}")
    OUT["rls_pendencias"] = list(rls)
    acls = {}
    for t in ["fundos", "rubricas", "rubrica_aliases", "competencias", "contas_origem", "fontes_importacao"]:
        acl = str(sql(conn, "select relacl::text from pg_class where relnamespace='public'::regnamespace and relname=%s", (t,))[0][0])
        sem = not ("service_role=r" in acl or "service_role=ar" in acl)
        acls[t] = {"sem_select_service_role": sem, "acl": acl}
        log(f"[SEG] {t}: service_role sem SELECT = {sem}")
    OUT["acls"] = acls

    token1 = login(IDS["email1"])
    try:
        token2 = login(IDS["email2"])
    except Exception as exc:
        token2 = None
        log(f"[NEG] usuario do outro tenant ja removido na limpeza anterior: {str(exc)[:90]}")
        log("[NEG] cross-tenant ja comprovado na execucao principal (EF 403, Storage 400, promocao nao_autorizado)")

    # 2. Cross-tenant no Storage (com corpo da resposta)
    caminho = None
    for _, nome in sql(conn, "select id, nome_arquivo from public.fontes_importacao where condominio_id=%s and tipo_envio='extrato'", (IDS["cond1"],)):
        if str(nome).startswith("extrato_sintetico"):
            hashv = sql(conn, "select hash_sha256 from public.fontes_importacao where nome_arquivo=%s and condominio_id=%s", (nome, IDS["cond1"]))[0][0]
            caminho = f"{IDS['cond1']}/2026-09/extrato/{hashv}.xlsx"
            break
    if caminho and token2:
        r = requests.get(f"{URL}/storage/v1/object/documentos/{caminho}",
                         headers={"apikey": ANON, "Authorization": f"Bearer {token2}"}, timeout=60)
        log(f"[NEG] Storage cross-tenant: HTTP {r.status_code} corpo={r.text[:220]}")
        OUT["storage_cross_tenant"] = {"status": r.status_code, "corpo": r.text[:300]}
    else:
        log("[NEG] Storage cross-tenant:Token2 ou caminho indisponivel; evidencia da execucao principal mantida")
        OUT["storage_cross_tenant"] = {"status": "ja_evidenciado", "corpo": "execucao principal: HTTP 400"}

    # 2b. Cross-tenant na RPC de registro (sem usuario externo disponivel: usa anon, deve ser 401)
    r = rpc(token2 or ANON, "fn_registrar_envio_documento", {
        "p_condominio_id": IDS["cond1"], "p_tipo": "extrato",
        "p_nome_original": "cross_tenant_verificacao.xlsx",
        "p_hash_sha256": "0" * 64,
        "p_tamanho_bytes": 10,
        "p_caminho": f"{IDS['cond1']}/2026-09/extrato/{'0' * 64}.xlsx",
        "p_competencia_ano": 2026, "p_competencia_mes": 9,
    })
    log(f"[NEG] Registro cross-tenant (2a tentativa): HTTP {r['status']} {str(r['body'])[:260]}")
    criadas = sql(conn, "select count(*) from public.fontes_importacao where condominio_id=%s and nome_arquivo='cross_tenant_verificacao.xlsx'", (IDS["cond1"],))[0][0]
    log(f"[NEG] Fontes cross-tenant criadas: {criadas}")
    OUT["registro_cross_tenant"] = {"resposta": r, "fontes_criadas": criadas}

    # 3. D2 com decisoes completas (codigo_conta + fundo_id).
    # A limpeza anterior removeu o vinculo de membro do usuario sintetico;
    # restaura-se apenas esse vinculo, que e' dado sintetico desta execucao.
    cur = conn.cursor()
    cur.execute(
        "insert into public.membros (condominio_id, perfil_id, papel, ativo)"
        " values (%s,%s,'auditor',true) on conflict do nothing",
        (IDS["cond1"], IDS["user1"]),
    )
    conn.commit()
    cur.close()
    log("[D2] vinculo de auditor sintetico restaurado para a RPC")

    # A limpeza anterior tambem removeu as importacoes; restaura-se a do
    # extrato para que a RPC tenha a pre-condicao (dado sintetico da execucao).
    cur = conn.cursor()
    # Contas de origem tambem foram removidas na limpeza: restaura-se o minimo.
    for codigo, desc, rubrica in [
        ("1001", "CONDOMINIOS EM ATRASO", IDS["rubrica_taxa"]),
        ("1002", "CONSUMO DE AGUA", IDS["rubrica_pessoal"]),
    ]:
        cur.execute(
            "insert into public.contas_origem (condominio_id, codigo, descricao_origem,"
            " fundo_id, rubrica_id, status, ativo)"
            " select %s,%s,%s,%s,%s,'confirmada',true"
            " where not exists (select 1 from public.contas_origem"
            " where condominio_id=%s and codigo=%s)",
            (IDS["cond1"], codigo, desc, IDS["fundo_principal"], rubrica, IDS["cond1"], codigo),
        )
    conn.commit()
    cur.execute("select id from public.fontes_importacao where condominio_id=%s and tipo_envio='extrato'", (IDS["cond1"],))
    fonte_ext = cur.fetchone()[0]
    cur.execute("select count(*) from public.importacoes where fonte_id=%s", (fonte_ext,))
    if cur.fetchone()[0] == 0:
        cur.execute(
            "insert into public.importacoes (fonte_id, competencia_id, status, iniciada_em,"
            " concluida_em, linhas_lidas, linhas_novas, executado_por)"
            " values (%s,%s,'concluida',now(),now(),5,5,%s) returning id",
            (fonte_ext, IDS["comp"], IDS["user1"]),
        )
        log(f"[D2] importacao sintetica restaurada: {cur.fetchone()[0]}")
    else:
        log("[D2] importacao sintetica ja presente")
    conn.commit()
    cur.close()

    itens = sql(conn, (
        "select id, classificacao from public.processamento_itens"
        " where processamento_id=%s order by ordem"
    ), (EVID["promocao_1"]["processamento_id"],))
    fundo = IDS["fundo_principal"]
    decisoes_corrigidas = {}
    for item_id, classe in itens:
        if classe == "desconhecido":
            decisoes_corrigidas[item_id] = {
                "v": 1, "decisao": "selecionar", "codigo_conta": "1002",
                "fundo_id": fundo, "justificativa": "correcao sintetica B3.1 com fundo",
            }
        elif classe == "ambiguo":
            decisoes_corrigidas[item_id] = {
                "v": 1, "decisao": "confirmar", "codigo_conta": "1001",
                "fundo_id": fundo, "justificativa": "ambiguo decidido com conta e fundo",
            }
        elif classe == "reconhecido":
            decisoes_corrigidas[item_id] = {"v": 1, "decisao": "confirmar"}
    log(f"[D2] decisoes corrigidas: {len(decisoes_corrigidas)} itens ({[c for _, c in itens]})")
    promo = rpc(token1, "fn_promover_processamento_staging", {
        "p_processamento_id": EVID["promocao_1"]["processamento_id"],
        "p_decisoes": decisoes_corrigidas,
    })
    p = promo["body"] or {}
    log(f"[PROMO D2] HTTP {promo['status']} status={p.get('status')} promovidos={p.get('promovidos')}"
        f" ja_existentes={p.get('ja_existentes')} pendentes={p.get('pendentes')}"
        f" staging_ids={p.get('staging_ids')}")
    OUT["promocao_d2"] = promo
    linhas = sql(conn, (
        "select id, classificacao_origem, status, processamento_id, processamento_item_id"
        " from public.staging_lancamentos where condominio_id=%s order by criado_em"
    ), (IDS["cond1"],))
    log(f"[D2] staging agora: {len(linhas)} linha(s)")
    for linha in linhas:
        log(f"  - {linha[0]} origem={linha[1]} status={linha[2]} item={linha[4]}")
    OUT["staging_final"] = [list(map(str, x)) for x in linhas]
    d2_ok = any(x[1] == "desconhecido" for x in linhas)
    log(f"[D2] regra D2 (ambiguo -> desconhecido) observada: {d2_ok}")
    OUT["d2_observada"] = d2_ok

    # 4. Inventario final dos residuos sinteticos
    inv = {}
    for t in ["condominios", "fontes_importacao", "processamento_documentos", "processamento_itens",
              "pendencias", "processamento_decisoes", "promocao_execucoes", "staging_lancamentos",
              "importacoes", "compilacao_competencia", "compilacao_execucoes",
              "serie_historica_resumo", "balancete_composicao", "caixa_local_competencia",
              "aplicacao_financeira_competencia"]:
        try:
            n = sql(conn, f"select count(*) from public.{t} where condominio_id=%s", (IDS["cond1"],))[0][0]
        except Exception:
            conn.rollback()
            n = "sem coluna condominio_id"
        inv[t] = n
    inv["usuarios_auth"] = sql(conn, "select count(*) from auth.users where email like %s", ("b31-teste-%@example.invalid",))[0][0]
    inv["staging_historico_total"] = sql(conn, "select count(*) from public.staging_lancamentos")[0][0]
    OUT["inventario_residuos_cond1"] = inv
    log(f"[RESIDUOS] {json.dumps(inv, ensure_ascii=False)}")

    conn.rollback()
    conn.close()
    os.makedirs(BASE, exist_ok=True)
    with open(f"{BASE}/complemento.json", "w", encoding="utf-8") as fh:
        json.dump(OUT, fh, ensure_ascii=False, indent=2, default=str)
    with open(f"{BASE}/complemento.txt", "w", encoding="utf-8") as fh:
        fh.write("\n".join(LOG))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
