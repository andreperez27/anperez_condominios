# -*- coding: utf-8 -*-
"""
E6.7.12 - Promocao controlada, aprovacao, compilacao e validacao do Extrato no DEV.

Escopo: somente os 429 itens reconhecidos do processamento autorizado.
Nao reprocessa, nao envia arquivo, nao cria mapeamento, nao toma decisao humana.
Nao promove os 146 desconhecidos. Nao declara o Dashboard completo validado.

SQL por `supabase db query --linked` (CLI vinculada ao DEV). Sem senha de banco.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import uuid
from pathlib import Path
from typing import Any

import requests
import xlrd

DEV_REF = "hjaknwsxarykuvjftbte"
COND_ID = "eca7832a-273a-4139-bfc3-4350da1b5fd5"
COMP_ID = "ef05a95f-2cfc-4dd6-88bd-eed389d1a494"
USER_ID = "963c986a-cf2f-4a7e-ad2b-a60b8e70ff56"
FONTE_ID = "a55df7b3-51de-4273-818e-f0eae18f72ff"
PROC_ID = "60ddf88f-97b1-4a2a-a3e6-ad7eba3a66ec"
PROC_ANTIGO = "0d606dfc-99d8-4c1f-8699-d90b889e7f1b"
ANO, MES = 2025, 5
PARSER = "2026-12-02.1-e6710"
HASH_ESPERADO = "06fe023f32da32b3560fb9a337e25da0880f778803bc47bfb3307c64bc85cb4f"
SUPABASE_URL = (
    os.environ.get("SUPABASE_URL", f"https://{DEV_REF}.supabase.co").rstrip("/")
)

RAIZ = Path(__file__).resolve().parents[1]
ARQUIVO_ENV_DEV = RAIZ / "front" / ".env.devremoto.local"
ARQUIVO_REF_CLI = RAIZ / "supabase" / ".temp" / "project-ref"
CANONICO = RAIZ / "dados_trabalho" / "documentos" / "2025-05" / "extrato_2025-05.xls"
SAIDA = RAIZ / "dados_trabalho" / "e6712"

STATUS_PROMOCAO = {"sucesso", "sucesso_com_pendencias", "sem_itens_promoviveis"}
STATUS_COMPILADO = {"compilado", "compilado_com_pendencias", "concluido"}

RELATORIO: list[str] = []
EVIDENCIAS: dict[str, Any] = {}
FALHAS: list[str] = []


def log(msg: str) -> None:
    print(msg, flush=True)
    RELATORIO.append(msg)


def falha(msg: str) -> None:
    log(f"FALHA: {msg}")
    FALHAS.append(msg)


def ler_anon_key() -> str:
    if os.environ.get("SUPABASE_ANON_KEY"):
        return os.environ["SUPABASE_ANON_KEY"]
    if ARQUIVO_ENV_DEV.exists():
        for linha in ARQUIVO_ENV_DEV.read_text(encoding="utf-8").splitlines():
            if linha.strip().startswith("VITE_SUPABASE_ANON_KEY="):
                return linha.partition("=")[2].strip().strip('"').strip("'")
    raise RuntimeError("anon key do DEV indisponivel")


ANON_KEY = ler_anon_key()
CLI = shutil.which("supabase") or shutil.which("supabase.cmd")
if not CLI:
    raise RuntimeError("CLI do Supabase indisponivel")


def sql(comando: str) -> list[dict[str, Any]]:
    cp = subprocess.run(
        [CLI, "db", "query", "--linked", "-o", "json", comando],
        cwd=str(RAIZ), capture_output=True, text=True, timeout=120,
    )
    if cp.returncode != 0:
        raise RuntimeError(f"SQL remoto falhou: {cp.stderr.strip()[:300]}")
    txt = cp.stdout
    ini, fim = txt.find("{"), txt.rfind("}")
    if ini < 0 or fim <= ini:
        raise RuntimeError(f"SQL remoto sem JSON: {txt[:200]}")
    dados = json.loads(txt[ini:fim + 1])
    if not isinstance(dados.get("rows"), list):
        raise RuntimeError("resposta SQL sem lista de linhas")
    return dados["rows"]


def sql_jwt(comando: str) -> list[dict[str, Any]]:
    return sql(f"set request.jwt.claim.sub = '{USER_ID}'; {comando}".replace("\n", " "))


def hdr(token: str) -> dict:
    return {
        "Authorization": f"Bearer {token}",
        "apikey": ANON_KEY,
        "Content-Type": "application/json",
    }


def rpc(token: str, nome: str, params: dict, timeout: int = 180) -> dict:
    r = requests.post(
        f"{SUPABASE_URL}/rest/v1/rpc/{nome}",
        headers=hdr(token), json=params, timeout=timeout,
    )
    return {"status": r.status_code, "body": r.json() if r.text else None}


def login(email: str, senha: str) -> str:
    r = requests.post(
        f"{SUPABASE_URL}/auth/v1/token?grant_type=password",
        headers={"apikey": ANON_KEY, "Content-Type": "application/json"},
        json={"email": email, "password": senha}, timeout=45,
    )
    if r.status_code != 200:
        raise RuntimeError(f"login falhou: HTTP {r.status_code}")
    token = r.json().get("access_token")
    if not token:
        raise RuntimeError("JWT nao retornado")
    return token


def preflight() -> str:
    ref = ARQUIVO_REF_CLI.read_text(encoding="utf-8").strip()
    if ref != DEV_REF or DEV_REF not in SUPABASE_URL:
        raise RuntimeError(f"destino nao e o DEV {DEV_REF}")
    log(f"[ALVO] CLI vinculada a {ref}")

    cond = sql(f"select id, ativo from public.condominios where id = '{COND_ID}'")
    comp = sql(
        f"select condominio_id, ano, mes, fechada_em from public.competencias where id = '{COMP_ID}'"
    )
    usuario = sql(f"select id, email from auth.users where id = '{USER_ID}'")
    membro = sql(
        f"select papel from public.membros where condominio_id = '{COND_ID}' and perfil_id = '{USER_ID}'"
    )
    if (len(cond) != 1 or len(comp) != 1 or len(usuario) != 1 or len(membro) != 1
            or membro[0]["papel"] != "auditor"
            or str(comp[0]["condominio_id"]) != COND_ID
            or comp[0]["ano"] != ANO or comp[0]["mes"] != MES
            or comp[0]["fechada_em"] is not None):
        raise RuntimeError("condominio/competencia/usuario divergentes")
    log("[ALVO] condominio, competencia 2025-05 e vinculo de auditor conferidos")

    proc = sql(
        "select id, fonte_id, condominio_id, competencia_id, parser_versao, status,"
        " registros_extraidos, registros_reconhecidos, registros_inferidos,"
        " registros_ambiguis, registros_desconhecidos from public.processamento_documentos"
        f" where id = '{PROC_ID}'"
    )
    if len(proc) != 1:
        raise RuntimeError("processamento autorizado nao encontrado")
    p = proc[0]
    if (str(p["fonte_id"]) != FONTE_ID or str(p["condominio_id"]) != COND_ID
            or str(p["competencia_id"]) != COMP_ID or p["parser_versao"] != PARSER):
        raise RuntimeError("processamento fora do tenant/parser autorizados")
    numeros = (
        int(p["registros_extraidos"]), int(p["registros_reconhecidos"]),
        int(p["registros_inferidos"]), int(p["registros_ambiguis"]),
        int(p["registros_desconhecidos"]),
    )
    if numeros != (575, 429, 0, 0, 146):
        raise RuntimeError(f"contagens divergentes: {numeros}")
    log("[PROC] 575 extraidos, 429 reconhecidos, 146 desconhecidos, 0 inferidos/ambiguo")

    classes = {
        r["classificacao"]: int(r["n"])
        for r in sql(
            "select classificacao, count(*) as n from public.processamento_itens"
            f" where processamento_id = '{PROC_ID}' group by classificacao"
        )
    }
    if classes != {"reconhecido": 429, "desconhecido": 146}:
        raise RuntimeError(f"itens divergentes: {classes}")
    log(f"[ITENS] classes conferidas: {classes}")

    for tabela in ("staging_lancamentos", "lancamentos"):
        n = int(sql(f"select count(*) as n from public.{tabela} where condominio_id = '{COND_ID}'")[0]["n"])
        if n != 0:
            raise RuntimeError(f"{tabela} ja contem {n} linhas antes da promocao")
    pend_desconhecidos = int(sql(
        "select count(*) as n from public.pendencias where condominio_id = '" + COND_ID + "'"
        f" and processamento_id = '{PROC_ID}' and descricao like 'O codigo%'"
    )[0]["n"])
    pend_antiga = int(sql(
        f"select count(*) as n from public.pendencias where processamento_id = '{PROC_ANTIGO}'"
        " and staging_referencia like '%:documento:invalido'"
    )[0]["n"])
    if pend_desconhecidos != 32 or pend_antiga != 1:
        raise RuntimeError("pendencias iniciais divergentes")
    log("[PENDENCIAS] 32 codigos desconhecidos e 1 arquivo_ilegivel preservados")
    EVIDENCIAS["estado_inicial"] = {
        "processamento_id": PROC_ID, "parser": PARSER,
        "contagens": {
            "extraidos": 575, "reconhecidos": 429, "desconhecidos": 146,
            "inferidos": 0, "ambiguos": 0,
        },
        "staging": 0, "lancamentos": 0,
        "pendencias_desconhecidos": 32, "pendencia_antiga": 1,
    }
    return str(usuario[0]["email"])


def reativar_e_autenticar(email: str) -> str:
    senha = "E6712" + uuid.uuid4().hex
    sql(f"update public.condominios set ativo = true where id = '{COND_ID}'")
    sql(f"update public.membros set ativo = true where condominio_id = '{COND_ID}' and perfil_id = '{USER_ID}'")
    sql(
        "update auth.users set"
        f" encrypted_password = extensions.crypt('{senha}', extensions.gen_salt('bf')),"
        f" updated_at = now() where id = '{USER_ID}'"
    )
    ativo = sql(f"select ativo from public.condominios where id = '{COND_ID}'")
    membro = sql(
        f"select ativo, papel from public.membros where condominio_id = '{COND_ID}' and perfil_id = '{USER_ID}'"
    )
    ident = sql(f"select count(*) as n from auth.identities where user_id = '{USER_ID}'")
    if (len(ativo) != 1 or ativo[0]["ativo"] is not True or len(membro) != 1
            or membro[0]["ativo"] is not True or int(ident[0]["n"]) != 1):
        raise RuntimeError("reativacao divergente")
    token = login(email, senha)
    acesso = rpc(token, "fn_e_membro", {"p_condominio_id": COND_ID, "p_papel": "auditor"}, 45)
    corpo = acesso["body"]
    ok = corpo is True or (isinstance(corpo, dict) and any(v is True for v in corpo.values()))
    if acesso["status"] != 200 or not ok:
        raise RuntimeError(f"acesso nao confirmado: {acesso}")
    log("[AUTH] isolamento reativado; JWT e papel auditor confirmados")
    return token


def promover(token: str) -> tuple[list[str], str]:
    resp = rpc(token, "fn_promover_processamento_staging", {
        "p_processamento_id": PROC_ID, "p_decisoes": {},
    })
    if resp["status"] not in (200, 201) or not isinstance(resp["body"], dict):
        raise RuntimeError(f"promocao divergente: {resp}")
    b = resp["body"]
    if (b.get("status") not in STATUS_PROMOCAO
            or str(b.get("condominio_id")) != COND_ID
            or str(b.get("competencia_id")) != COMP_ID):
        raise RuntimeError(f"promocao fora do contrato/tenant: {b}")
    promovidos = int(b.get("promovidos") or 0)
    staging_ids = list(b.get("staging_ids") or [])
    if promovidos != 429 or len(staging_ids) != 429 or not b.get("importacao_id"):
        raise RuntimeError(
            f"promocao nao limitada aos 429 reconhecidos: {promovidos}/{len(staging_ids)}"
        )
    classes = {
        r["classificacao_origem"]: int(r["n"])
        for r in sql(
            "select classificacao_origem, count(*) as n from public.staging_lancamentos"
            f" where condominio_id = '{COND_ID}' group by classificacao_origem"
        )
    }
    if classes != {"reconhecido": 429}:
        raise RuntimeError(f"staging com classificacao indevida: {classes}")
    decisoes = int(sql(
        f"select count(*) as n from public.processamento_decisoes where processamento_id = '{PROC_ID}'"
    )[0]["n"])
    if decisoes != 0:
        raise RuntimeError("foram registradas decisoes humanas automaticas")
    log(f"[PROMO] {promovidos} reconhecidos promovidos; pendentes={b.get('pendentes')}; "
        f"decisoes=0")
    EVIDENCIAS["promocao"] = {
        "status": b.get("status"), "promovidos": promovidos,
        "pendentes": b.get("pendentes"), "staging_ids": len(staging_ids),
        "importacao_id": b.get("importacao_id"), "decisoes": 0,
        "classes_no_staging": classes,
    }
    return staging_ids, str(b["importacao_id"])


def aprovar(token: str, staging_ids: list[str], importacao_id: str) -> None:
    resp = rpc(token, "fn_aprovar_staging", {
        "p_importacao_id": importacao_id,
        "p_staging_ids": staging_ids,
        "p_decisoes": {},
    })
    linhas = resp["body"] if isinstance(resp["body"], list) else []
    if resp["status"] != 200 or len(linhas) != 1 or not isinstance(linhas[0], dict):
        raise RuntimeError(f"aprovacao divergente: {resp}")
    r = linhas[0]
    criados = int(r.get("lancamentos_criados") or 0)
    duplicatas = int(r.get("duplicatas_criadas") or 0)
    if criados != 429 or duplicatas != 0:
        raise RuntimeError(f"aprovacao fora do esperado: {r}")
    log(f"[APROV] lancamentos_criados={criados}, duplicatas={duplicatas}, "
        f"atualizados={r.get('lancamentos_atualizados')}, "
        f"pendencias={r.get('pendencias_criadas')}")
    EVIDENCIAS["aprovacao"] = {k: r.get(k) for k in (
        "lancamentos_criados", "lancamentos_atualizados", "duplicatas_criadas",
        "pendencias_criadas", "transferencias_criadas",
    )}

    com_codigo_desconhecido = int(sql(
        "select count(*) as n from public.lancamentos l where l.condominio_id = '" + COND_ID + "'"
        " and not exists (select 1 from public.contas_origem co"
        " where co.condominio_id = l.condominio_id and co.codigo = l.codigo_conta)"
    )[0]["n"])
    if com_codigo_desconhecido != 0:
        raise RuntimeError("lancamento com codigo sem mapeamento foi aprovado")
    aprovados = {
        r["status"]: int(r["n"])
        for r in sql(
            "select status, count(*) as n from public.staging_lancamentos"
            f" where condominio_id = '{COND_ID}' group by status"
        )
    }
    if aprovados != {"aprovado": 429}:
        raise RuntimeError(f"staging apos aprovacao divergente: {aprovados}")
    log("[APROV] 429 staging aprovados; zero lancamentos com codigo desconhecido")
    EVIDENCIAS["staging_apos_aprovacao"] = aprovados


def compilar_e_reconciliar(token: str) -> None:
    comp = rpc(token, "fn_compilar_competencia", {"p_competencia_id": COMP_ID})
    corpo = comp["body"] if isinstance(comp["body"], dict) else {}
    if (comp["status"] not in (200, 201) or corpo.get("status") not in STATUS_COMPILADO):
        raise RuntimeError(f"compilacao divergente: {comp}")
    log(f"[COMPIL] HTTP {comp['status']}, status {corpo.get('status')}")
    EVIDENCIAS["compilacao_status"] = corpo.get("status")

    rec = rpc(token, "fn_reconciliar_competencia", {"p_competencia_id": COMP_ID})
    if rec["status"] != 200 or not isinstance(rec["body"], list):
        raise RuntimeError(f"reconciliacao divergente: {rec}")
    estados: dict[str, int] = {}
    for linha in rec["body"]:
        chave = str(linha.get("status"))
        estados[chave] = estados.get(chave, 0) + 1
    log(f"[RECONC] fundos por status: {estados}")
    EVIDENCIAS["reconciliacao_status"] = estados

    # Conferencia de duplicidade e rastreabilidade staging -> lancamento.
    duplicadas = int(sql(
        "select count(*) as n from (select chave_natural from public.lancamentos"
        f" where condominio_id = '{COND_ID}' group by chave_natural having count(*) > 1) d"
    )[0]["n"])
    rastreadas = int(sql(
        "select count(distinct l.chave_natural) as n from public.lancamentos l"
        " join public.staging_lancamentos s on s.condominio_id = l.condominio_id"
        " and s.chave_natural = l.chave_natural"
        f" where l.condominio_id = '{COND_ID}' and l.competencia_id = '{COMP_ID}'"
    )[0]["n"])
    if duplicadas != 0 or rastreadas != 429:
        raise RuntimeError(f"duplicadas={duplicadas}, rastreadas={rastreadas}")
    log(f"[RASTRO] 429 lancamentos rastreados ao staging; 0 duplicatas")
    EVIDENCIAS["rastreabilidade"] = {"rastreadas": rastreadas, "duplicatas": duplicadas}


def validar_extrato_e_dashboard(token: str) -> None:
    visiveis = int(sql_jwt(
        "select count(*) as n from public.v_lancamentos_com_documentos"
        f" where condominio_id = '{COND_ID}' and competencia_id = '{COMP_ID}'"
    )[0]["n"])
    no_resumo = int(sql_jwt(
        "select coalesce(sum(qtd_lancamentos),0) as n from public.v_resultado_liquido"
        f" where condominio_id = '{COND_ID}' and ano = {ANO} and mes = {MES}"
    )[0]["n"])
    saldos = int(sql_jwt(
        "select count(*) as n from public.v_saldos_fundos_competencia"
        f" where condominio_id = '{COND_ID}' and competencia_id = '{COMP_ID}'"
    )[0]["n"])
    # v_saldos_fundos_competencia so mostra linhas originadas de BALANCETE.
    # Sem o balancete de 2025-05, zero linhas e o estado correto e parcial.
    if visiveis != 429 or no_resumo != 429 or saldos != 0:
        raise RuntimeError(f"views do Extrato divergentes: {visiveis}/{no_resumo}/{saldos}")
    log(f"[EXTRATO] v_lancamentos_com_documentos={visiveis}; "
        f"v_resultado_liquido.qtd_lancamentos={no_resumo}; "
        f"v_saldos_fundos_competencia={saldos} (zero esperado sem balancete)")

    # Original vs view: cinco linhas da copia canonica devem appear na views.
    planilha = xlrd.open_workbook(str(CANONICO)).sheet_by_index(0)

    def data_iso(br: str) -> str:
        dia, mes, ano = br.strip().split("/")
        return f"{ano}-{mes}-{dia}"

    esperados = {
        (
            str(planilha.cell_value(i, 0)).strip(),
            data_iso(str(planilha.cell_value(i, 2))),
            str(planilha.cell_value(i, 3)).strip(),
        )
        for i in range(3, 8)
    }
    linhas = sql_jwt(
        "select codigo_conta, data_lancamento, historico from public.v_lancamentos_com_documentos"
        f" where condominio_id = '{COND_ID}' and competencia_id = '{COMP_ID}'"
    )
    gravados = {
        (str(r["codigo_conta"]), str(r["data_lancamento"]), str(r["historico"]))
        for r in linhas
    }
    if not esperados.issubset(gravados):
        raise RuntimeError("linhas originais nao apareceram na view do Extrato")
    log(f"[EXTRATO] {len(esperados)} linhas originais conferidas na view")

    estados_comp = [
        str(r["status"]) for r in sql_jwt(
            "select status from public.v_cobertura_competencias"
            f" where condominio_id = '{COND_ID}' and competencia_id = '{COMP_ID}'"
        )
    ]
    pendencias = {
        str(r["status"]): int(r["n"]) for r in sql_jwt(
            "select status, count(*) as n from public.v_pendencias"
            f" where condominio_id = '{COND_ID}' and competencia_id = '{COMP_ID}' group by status"
        )
    }
    ind = rpc(token, "fn_indicadores_competencia", {"p_competencia_id": COMP_ID}, 45)
    ibody = ind["body"] if isinstance(ind["body"], dict) else {}
    if ind["status"] != 200:
        raise RuntimeError(f"indicadores divergentes: {ind}")
    log(f"[PENDENCIAS] por status na view: {pendencias}")
    log(f"[DASHBOARD] cobertura={estados_comp}; estado_analitico={ibody.get('estado_analitico')}")
    EVIDENCIAS["extrato"] = {
        "visiveis": visiveis, "no_resumo": no_resumo, "linhas_saldos": saldos,
        "originais_conferidos": len(esperados),
        "status_competencia": estados_comp,
        "estado_analitico": ibody.get("estado_analitico"),
        "pendencias_por_status": pendencias,
    }

    # Dashboard parcial: balancete/caixa/aplicacao ainda nao existem.
    faltantes: dict[str, int] = {}
    for tabela in (
        "balancete_composicao", "caixa_local_competencia",
        "aplicacao_financeira_competencia",
    ):
        existe = sql(
            f"select to_regclass('public.{tabela}') is not null as ok"
        )[0]["ok"]
        if existe:
            n = int(sql(
                "select count(*) as n from public." + tabela
                + " where competencia_id = '" + COMP_ID + "'"
            )[0]["n"])
            faltantes[tabela] = n
    if any(faltantes.values()):
        raise RuntimeError(f"dados complementares inesperados no Dashboard: {faltantes}")
    log(f"[DASHBOARD-PARCIAL] sem balancete/caixa/aplicacao: {faltantes}")
    EVIDENCIAS["dashboard_parcial"] = faltantes


def encerrar() -> None:
    sql(f"update public.membros set ativo = false where condominio_id = '{COND_ID}'")
    sql(f"update public.condominios set ativo = false where id = '{COND_ID}'")
    for tabela in ("auth.refresh_tokens", "auth.sessions"):
        sql(f"delete from {tabela} where user_id = '{USER_ID}'")
    log("[ENCERRAMENTO] condominio/vinculo inativos; sessoes e refresh tokens revogados")


def main() -> int:
    log("=== E6.7.12 - PROMOCAO E VALIDACAO DO EXTRATO DEV ===")
    log("Somente 429 reconhecidos; 146 desconhecidos permanecem pendentes")
    try:
        email = preflight()
        token = reativar_e_autenticar(email)
        staging_ids, importacao_id = promover(token)
        aprovar(token, staging_ids, importacao_id)
        compilar_e_reconciliar(token)
        validar_extrato_e_dashboard(token)
    except Exception as e:
        log(f"ERRO: {type(e).__name__}: {e}")
        falha(str(e))
    finally:
        try:
            encerrar()
        except Exception as e:
            log(f"ERRO no encerramento: {e}")
            falha(f"encerramento: {e}")

    EVIDENCIAS["falhas"] = FALHAS
    SAIDA.mkdir(parents=True, exist_ok=True)
    (SAIDA / "evidencia.json").write_text(
        json.dumps(EVIDENCIAS, ensure_ascii=False, indent=2, default=str), encoding="utf-8",
    )
    (SAIDA / "relatorio.txt").write_text("\n".join(RELATORIO), encoding="utf-8")
    log("\n=== RESUMO ===")
    log(f"falhas: {len(FALHAS)}")
    for item in FALHAS:
        log(f"  - {item}")
    log(f"evidencias: {SAIDA / 'evidencia.json'}")
    return 1 if FALHAS else 0


if __name__ == "__main__":
    sys.exit(main())
