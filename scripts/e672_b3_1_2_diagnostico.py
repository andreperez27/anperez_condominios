# -*- coding: utf-8 -*-
"""
E6.7.2-B3.1.2 - Diagnostico SOMENTE LEITURA das tres falhas da B3.1.

Nao concede privileges, nao cria/usuario/dado, nao exclui, nao dispara trigger,
nao acessa PROD. A sessao do Postgres e' aberta em modo READ ONLY.
"""
from __future__ import annotations

import json
import os
from typing import Any

import psycopg2

DEV = dict(host="db.hjaknwsxarykuvjftbte.supabase.co", port=5432, user="postgres",
           dbname="postgres", password=os.environ["PGPASSWORD"], connect_timeout=25)
LOCAL = dict(host="127.0.0.1", port=54322, user="postgres", dbname="postgres",
             password="postgres", connect_timeout=5)
COND = "f6397535-339f-45e2-a1bc-407652f89030"
QUINTA = "11111111-1111-1111-1111-111111111111"
USER1 = "0d33b8a8-7199-4d19-a33d-5559d6c375be"
USER2 = "dd166b48-a522-4c6f-bbd6-cd6500cb9fb1"

TABELAS_REF = ["fundos", "rubricas", "rubrica_aliases", "competencias",
               "contas_origem", "fontes_importacao", "config_documentos_esperados"]
TABELAS_TENANT = ["condominios", "fontes_importacao", "processamento_documentos",
                  "processamento_itens", "pendencias", "processamento_decisoes",
                  "promocao_execucoes", "staging_lancamentos", "importacoes",
                  "compilacao_competencia", "compilacao_execucoes", "auditoria_log",
                  "membros", "competencias", "fundos", "rubricas", "contas_origem",
                  "config_documentos_esperados", "documentos", "lancamentos",
                  "serie_historica_resumo", "balancete_composicao",
                  "caixa_local_competencia", "aplicacao_financeira_competencia"]

OUT: dict[str, Any] = {}
LINHAS: list[str] = []


def log(s: str = "") -> None:
    print(s, flush=True)
    LINHAS.append(str(s))


def conectar(cfg):
    conn = psycopg2.connect(**cfg)
    conn.set_session(readonly=True, autocommit=False)
    return conn


def q(conn, sql: str, params: tuple = ()) -> list:
    cur = conn.cursor()
    cur.execute(sql, params)
    rows = cur.fetchall() if cur.description else []
    cur.close()
    return rows


def privilegios(conn) -> dict:
    roles = ["service_role", "authenticated", "anon", "app_owner", "app_importador"]
    resultados = {}
    for role in roles:
        linhas = []
        for tabela in TABELAS_REF:
            try:
                priv = q(conn,
                    "select "
                    " has_table_privilege(%s,'public.'||%s,'SELECT'),"
                    " has_table_privilege(%s,'public.'||%s,'INSERT'),"
                    " has_table_privilege(%s,'public.'||%s,'UPDATE'),"
                    " has_table_privilege(%s,'public.'||%s,'DELETE')",
                    (role, tabela, role, tabela, role, tabela, role, tabela))[0]
                acl = q(conn, "select relacl::text from pg_class"
                              " where relnamespace='public'::regnamespace and relname=%s", (tabela,))[0][0]
                linhas.append({"tabela": tabela, "select": priv[0], "insert": priv[1],
                               "update": priv[2], "delete": priv[3], "acl": str(acl)})
            except Exception as exc:
                linhas.append({"tabela": tabela, "erro": str(exc)[:120]})
        resultados[role] = linhas
    return resultados


def diagnostico_acesso() -> None:
    log("=== 1. APLICACOES: PRIVILEGIOS E GRANTS ===")
    for rotulo, cfg in [("DEV", DEV), ("LOCAL", LOCAL)]:
        try:
            conn = conectar(cfg)
        except Exception as exc:
            log(f"[{rotulo}] sem conexao: {str(exc)[:160]}")
            continue
        log(f"\n--- {rotulo} ---")
        log(f"[{rotulo}] sessao: session_user={q(conn, 'select session_user')[0][0]}"
            f" current_user={q(conn, 'select current_user')[0][0]}")
        funcoes = q(conn, (
            "select has_function_privilege('anon',"
            " 'public.fn_importar_extrato_web(uuid,uuid,uuid,text,date,date,jsonb,jsonb)','execute'),"
            " has_function_privilege('authenticated',"
            " 'public.fn_importar_extrato_web(uuid,uuid,uuid,text,date,date,jsonb,jsonb)','execute'),"
            " has_function_privilege('service_role',"
            " 'public.fn_importar_extrato_web(uuid,uuid,uuid,text,date,date,jsonb,jsonb)','execute')"
        ))[0]
        log(f"[{rotulo}] EXEC fn_importar_extrato_web anon/auth/svc={funcoes}")
        roles = q(conn, (
            "select rolname, rolsuper, rolinherit, rolbypassrls, rolcanlogin, rolconnlimit"
            " from pg_roles where rolname in"
            " ('postgres','service_role','authenticated','anon','app_owner','app_importador')"
            " order by rolname"
        ))
        log(f"[{rotulo}] roles ( nome, super, inherit, bypassrls, login, connlimit ):")
        for r in roles:
            log(f"  {r}")
        default_acl = q(conn, "select defaclrole::regrole::text, defaclnamespace::regnamespace::text,"
                              " defaclobjtype, defaclacl::text from pg_default_acl order by 1,2,3")
        log(f"[{rotulo}] default privileges ({len(default_acl)} linhas):")
        for linha in default_acl:
            log(f"  {linha}")
        membros = q(conn, (
            "select m.rolname, r.rolname from pg_auth_members am"
            " join pg_roles r on r.oid=am.roleid join pg_roles m on m.oid=am.member"
            " where r.rolname in ('service_role','authenticated','anon','app_owner')"
            " or m.rolname in ('service_role','authenticated','anon','app_owner')"
            " order by 1,2"
        ))
        log(f"[{rotulo}] memberships (membro, papel): {membros}")
        priv = privilegios(conn)
        OUT.setdefault("privilegios", {})[rotulo] = priv
        for role, linhas in priv.items():
            log(f"[{rotulo}] {role}:")
            for item in linhas:
                log(f"  {item['tabela']}: SELECT={item.get('select')}"
                    f" INSERT={item.get('insert')} UPDATE={item.get('update')}"
                    f" DELETE={item.get('delete')}")
        rls = q(conn, (
            "select relname, relrowsecurity, relforcerowsecurity from pg_class"
            " where relnamespace='public'::regnamespace and relname = any(%s) order by relname"
        ), (TABELAS_REF,))
        log(f"[{rotulo}] RLS/FORCE: {rls}")
        OUT.setdefault("rls", {})[rotulo] = [list(x) for x in rls]
        conn.rollback()
        conn.close()


def diagnostico_importacoes() -> None:
    log("\n=== 2. IMPORTACOES: DEPENDENCIA E CRIADORES ===")
    conn = conectar(DEV)
    colunas = q(conn, (
        "select column_name, data_type, is_nullable, column_default"
        " from information_schema.columns"
        " where table_schema='public' and table_name='importacoes' order by ordinal_position"
    ))
    log("[DEV] colunas de importacoes:")
    for c in colunas:
        log(f"  {c}")
    fks = q(conn, (
        "select conname, pg_get_constraintdef(oid) from pg_constraint"
        " where conrelid='public.importacoes'::regclass and contype='f'"
    ))
    log(f"[DEV] FKs: {fks}")
    unicas = q(conn, (
        "select conname, pg_get_constraintdef(oid) from pg_constraint"
        " where conrelid='public.importacoes'::regclass and contype in ('u','p')"
    ))
    log(f"[DEV] UNIQUE/PK: {unicas}")
    indices = q(conn, "select indexname, indexdef from pg_indexes"
                      " where schemaname='public' and tablename='importacoes'")
    log(f"[DEV] indices: {indices}")
    triggers = q(conn, "select tgname, pg_get_triggerdef(oid) from pg_trigger"
                       " where tgrelid='public.importacoes'::regclass and not tgisinternal")
    log(f"[DEV] triggers: {triggers}")
    criadores = q(conn, (
        "select proname, pg_get_function_identity_arguments(oid) from pg_proc"
        " where prosrc ilike '%%insert into public.importacoes%%' order by proname"
    ))
    log(f"[DEV] funcoes que insert em importacoes: {criadores}")
    status = q(conn, "select status, count(*) from public.importacoes group by 1 order by 1")
    log(f"[DEV] distribuicao por status: {status}")
    duplicatas = q(conn, (
        "select fonte_id, competencia_id, count(*) from public.importacoes"
        " group by 1,2 having count(*)>1 order by 3 desc limit 20"
    ))
    log(f"[DEV] duplicatas (fonte_id, competencia_id): {duplicatas}")
    nulos = q(conn, "select count(*) from public.importacoes where competencia_id is null")[0][0]
    total = q(conn, "select count(*) from public.importacoes")[0][0]
    log(f"[DEV] importacoes: total={total}, competencia_id nulo={nulos}")
    OUT["importacoes"] = {
        "colunas": [list(x) for x in colunas],
        "fks": [list(x) for x in fks],
        "unicas": [list(x) for x in unicas],
        "indices": [list(x) for x in indices],
        "triggers": [list(x) for x in triggers],
        "criadores": [list(x) for x in criadores],
        "status": [list(x) for x in status],
        "duplicatas": [list(x) for x in duplicatas],
        "total": total, "competencia_nula": nulos,
    }
    conn.rollback()
    conn.close()


def diagnostico_residuos() -> None:
    log("\n=== 3. RESIDUOS SINTETICOS ===")
    conn = conectar(DEV)
    log("[DEV] contagem por tabela no condominio sintetico:")
    contagens = {}
    for tabela in TABELAS_TENANT:
        try:
            n = q(conn, f"select count(*) from public.{tabela} where condominio_id=%s", (COND,))[0][0]
        except Exception:
            conn.rollback()
            n = "sem coluna condominio_id"
        contagens[tabela] = n
        log(f"  {tabela}: {n}")
    OUT["residuos_contagens"] = contagens

    # Vinculos com o Quinta da Niagara
    log("\n[DEV] vinculos diretos com o Quinta da Niagara:")
    vinculos = {}
    for tabela in TABELAS_TENANT:
        try:
            n = q(conn, f"select count(*) from public.{tabela} where condominio_id=%s", (QUINTA,))[0][0]
        except Exception:
            conn.rollback()
            n = "sem coluna"
        vinculos[tabela] = n
    log(f"  contagens Quinta: {vinculos}")
    # Apenas linhas do condominio sintetico que apontem para objetos do Quinta.
    cruzadas = {}
    checagens = [
        ("fontes_importacao", f"condominio_id='{COND}' and id in (select id from public.fontes_importacao where condominio_id=%s)", None),
        ("processamento_documentos", "fonte_id in (select id from public.fontes_importacao where condominio_id=%s)", "condominio_id"),
        ("staging_lancamentos", "fonte_id in (select id from public.fontes_importacao where condominio_id=%s)", "condominio_id"),
        ("pendencias", "fonte_id in (select id from public.fontes_importacao where condominio_id=%s)", "condominio_id"),
        ("importacoes", "fonte_id in (select id from public.fontes_importacao where condominio_id=%s)", None),
        ("processamento_decisoes", "processamento_id in (select id from public.processamento_documentos where condominio_id=%s)", "condominio_id"),
        ("competencias", "id in (select id from public.competencias where condominio_id=%s)", "condominio_id"),
    ]
    for tabela, condicao, col_cond in checagens:
        try:
            sqltxt = f"select count(*) from public.{tabela} where {condicao}"
            params = (QUINTA,)
            if col_cond:
                sqltxt += f" and {col_cond}=%s"
                params = (QUINTA, COND)
            n = q(conn, sqltxt, params)[0][0]
        except Exception as exc:
            conn.rollback()
            n = f"erro: {str(exc)[:80]}"
        cruzadas[tabela] = n
    log(f"  linhas sinteticas que apontam para objetos do Quinta: {cruzadas}")
    OUT["residuos_quinta"] = {"contagens": vinculos, "cruzadas": cruzadas}

    # Usuarios e acesso
    usuarios = q(conn, (
        "select id, email, email_confirmed_at is not null, created_at::text"
        " from auth.users where email like %s order by email"
    ), ("b31-teste-%@example.invalid",))
    log(f"[DEV] usuarios de teste: {[list(x) for x in usuarios]}")
    perfis = q(conn, "select id, nome, email from public.perfis where id = any(%s::uuid[])", ([USER1, USER2],))
    log(f"[DEV] perfis: {[list(x) for x in perfis]}")
    membros = q(conn, "select condominio_id, perfil_id, papel, ativo from public.membros"
                      " where perfil_id = any(%s::uuid[]) or condominio_id=%s::uuid", ([USER1, USER2], COND))
    log(f"[DEV] membros: {[list(x) for x in membros]}")
    ident = q(conn, "select user_id, provider from auth.identities where user_id = any(%s::uuid[])", ([USER1, USER2],))
    log(f"[DEV] identities: {[list(x) for x in ident]}")
    sessoes = q(conn, "select count(*) from auth.sessions where user_id = any(%s::uuid[])", ([USER1, USER2],))[0][0]
    log(f"[DEV] sessions: {sessoes}")
    OUT["residuos_usuarios"] = {
        "usuarios": [list(x) for x in usuarios], "perfis": [list(x) for x in perfis],
        "membros": [list(x) for x in membros], "identities": [list(x) for x in ident],
        "sessions": sessoes,
    }

    # Storage
    objetos = q(conn, "select bucket_id, name from storage.objects where name like %s order by name", (f"{COND}/%",))
    log(f"[DEV] objetos no Storage com prefixo sintetico: {[list(x) for x in objetos]}")
    OUT["residuos_storage"] = [list(x) for x in objetos]

    # Triggers que impedem a exclusao
    trig = q(conn, (
        "select c.relname, t.tgname, pg_get_triggerdef(t.oid) from pg_trigger t"
        " join pg_class c on c.oid=t.tgrelid"
        " where not t.tgisinternal and c.relnamespace='public'::regnamespace"
        " and c.relname = any(%s) order by c.relname, t.tgname"
    ), (["processamento_itens", "processamento_documentos", "processamento_decisoes",
         "promocao_execucoes", "compilacao_execucoes", "fontes_importacao",
         "rubricas", "fundos", "perfis", "membros", "condominios"],))
    log("[DEV] triggers relevantes:")
    for linha in trig:
        log(f"  {linha}")
    OUT["triggers"] = [list(x) for x in trig]

    # FKs que bloqueiam a remocao em cascata
    fks = q(conn, (
        "select conrelid::regclass::text, conname, pg_get_constraintdef(oid)"
        " from pg_constraint where contype='f' and confrelid = any(%s::regclass[])"
        " order by 1,2"
    ), (["public.perfis", "public.condominios", "public.fontes_importacao",
         "public.rubricas", "public.fundos", "public.processamento_itens"],))
    log("[DEV] FKs que referenciam tabelas do residuo:")
    for linha in fks:
        log(f"  {linha}")
    OUT["fks_bloqueio"] = [list(x) for x in fks]
    conn.rollback()
    conn.close()


def main() -> int:
    log("E6.7.2-B3.1.2 - DIAGNOSTICO SOMENTE LEITURA (DEV + LOCAL)")
    log("Sem concessao de privilegio, sem escrita, sem exclussao, sem PROD.")
    diagnostico_acesso()
    diagnostico_importacoes()
    diagnostico_residuos()
    os.makedirs("dados_trabalho/e672_b3_1_2", exist_ok=True)
    with open("dados_trabalho/e672_b3_1_2/diagnostico.json", "w", encoding="utf-8") as fh:
        json.dump(OUT, fh, ensure_ascii=False, indent=2, default=str)
    with open("dados_trabalho/e672_b3_1_2/diagnostico.txt", "w", encoding="utf-8") as fh:
        fh.write("\n".join(LINHAS))
    log("\nEvidencias salvas em dados_trabalho/e672_b3_1_2/")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
