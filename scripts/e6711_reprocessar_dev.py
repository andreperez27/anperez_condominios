# -*- coding: utf-8 -*-
"""
E6.7.11 - Reprocessamento controlado da fonte existente no DEV.

Escopo estrito:
- reutiliza condominio/usuario/competencia/fonte ja existentes;
- NAO faz upload, NAO cria fonte, NAO cria usuario/condominio;
- NAO usa forcar=true, NAO promove, NAO aprova, NAO compila, NAO reconcilia;
- valida o novo processamento e encerra com desativacao logica e sessoes revogadas.

Toda SQL passa por `supabase db query --linked` (CLI vinculada ao DEV).
Nenhuma senha de banco e lida, gravada ou impressa.
"""

from __future__ import annotations

import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import time
import uuid
from pathlib import Path
from typing import Any

import requests
import xlrd

DEV_REF = "hjaknwsxarykuvjftbte"
COND_ID = "eca7832a-273a-4139-bfc3-4350da1b5fd5"
COMP_ID = "ef05a95f-2cfc-4dd6-88bd-eed389d1a494"
# O texto da autorização trocou os digitos 'ad2b' por 'adb2'.
# Unico usuario existente e com vinculo de auditor no condominio: ad2b.
USER_ID = "963c986a-cf2f-4a7e-ad2b-a60b8e70ff56"
FONTE_ID = "a55df7b3-51de-4273-818e-f0eae18f72ff"
PROC_ANTIGO = "0d606dfc-99d8-4c1f-8699-d90b889e7f1b"
PARSER_NOVO = "2026-12-02.1-e6710"
PARSER_ANTIGO = "2026-12-01.1-b3"
ANO, MES = 2025, 5
HASH_ESPERADO = "06fe023f32da32b3560fb9a337e25da0880f778803bc47bfb3307c64bc85cb4f"
SUPABASE_URL = (
    os.environ.get("SUPABASE_URL", f"https://{DEV_REF}.supabase.co").rstrip("/")
)

RAIZ = Path(__file__).resolve().parents[1]
ARQUIVO_ENV_DEV = RAIZ / "front" / ".env.devremoto.local"
ARQUIVO_REF_CLI = RAIZ / "supabase" / ".temp" / "project-ref"
CANONICO = RAIZ / "dados_trabalho" / "documentos" / "2025-05" / "extrato_2025-05.xls"
SAIDA = RAIZ / "dados_trabalho" / "e6711"

EM_ANDAMENTO = {"recebido", "aguardando_processamento", "processando"}
STATUS_OK = {"processado", "processado_com_pendencias"}
TOLERANCIA = 0.01

RELATORIO: list[str] = []
EVIDENCIAS: dict[str, Any] = {}
FALHAS: list[str] = []


def log(msg: str) -> None:
    print(msg, flush=True)
    RELATORIO.append(msg)


def falha(msg: str) -> None:
    log(f"FALHA: {msg}")
    FALHAS.append(msg)


def sha256(conteudo: bytes) -> str:
    return hashlib.sha256(conteudo).hexdigest()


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


def hdr(token: str) -> dict:
    return {
        "Authorization": f"Bearer {token}",
        "apikey": ANON_KEY,
        "Content-Type": "application/json",
    }


def rpc(token: str, nome: str, params: dict) -> dict:
    r = requests.post(
        f"{SUPABASE_URL}/rest/v1/rpc/{nome}",
        headers=hdr(token), json=params, timeout=120,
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


def chamar_ef(token: str) -> dict:
    # forcar=false: nunca sobrescrever o processamento anterior.
    r = requests.post(
        f"{SUPABASE_URL}/functions/v1/processar-documento",
        headers=hdr(token),
        json={"p_fonte_id": FONTE_ID, "forcar": False}, timeout=300,
    )
    return {"status": r.status_code, "body": r.json() if r.text else None}


def carregar_resultado(valor: Any) -> dict:
    if isinstance(valor, dict):
        return valor
    if isinstance(valor, str):
        try:
            carregado = json.loads(valor)
            return carregado if isinstance(carregado, dict) else {}
        except json.JSONDecodeError:
            return {}
    return {}


def preflight() -> tuple[str, list[dict[str, Any]]]:
    ref = ARQUIVO_REF_CLI.read_text(encoding="utf-8").strip()
    if ref != DEV_REF or DEV_REF not in SUPABASE_URL:
        raise RuntimeError(f"destino nao e o DEV {DEV_REF}: abortando")
    log(f"[ALVO] CLI vinculada a {ref}; URL do DEV confirmada")

    if not CANONICO.exists():
        raise RuntimeError("copia canonica ausente")
    conteudo = CANONICO.read_bytes()
    if sha256(conteudo) != HASH_ESPERADO:
        raise RuntimeError("hash da copia canonica divergente")

    cond = sql(f"select id, ativo, nome from public.condominios where id = '{COND_ID}'")
    comp = sql(
        f"select id, condominio_id, ano, mes, fechada_em from public.competencias"
        f" where id = '{COMP_ID}'"
    )
    usuario = sql(f"select id, email from auth.users where id = '{USER_ID}'")
    membro = sql(
        f"select papel, ativo from public.membros"
        f" where condominio_id = '{COND_ID}' and perfil_id = '{USER_ID}'"
    )
    fonte = sql(
        f"select id, condominio_id, competencia_id, status, hash_sha256,"
        f" caminho_relativo, tipo_envio from public.fontes_importacao where id = '{FONTE_ID}'"
    )
    if (len(cond) != 1 or len(comp) != 1 or len(usuario) != 1 or len(membro) != 1
            or len(fonte) != 1):
        raise RuntimeError("um dos alvos existentes nao foi encontrado")
    if (str(comp[0]["condominio_id"]) != COND_ID or comp[0]["ano"] != ANO
            or comp[0]["mes"] != MES or comp[0]["fechada_em"] is not None):
        raise RuntimeError("competencia nao e 2025-05 do condominio isolado")
    if membro[0]["papel"] != "auditor":
        raise RuntimeError("vinculo nao e de auditor")
    f = fonte[0]
    if (str(f["condominio_id"]) != COND_ID or str(f["competencia_id"]) != COMP_ID
            or f["hash_sha256"] != HASH_ESPERADO or f["tipo_envio"] != "extrato"):
        raise RuntimeError("fonte divergente do alvo autorizado")
    log(f"[ALVO] condominio/competencia/usuario/fonte conferidos; hash {HASH_ESPERADO[:12]}...")

    objetos = sql(
        "select name from storage.objects where bucket_id = 'documentos'"
        f" and name = '{f['caminho_relativo']}'"
    )
    if len(objetos) != 1:
        raise RuntimeError("objeto Storage da fonte nao encontrado")
    log("[STORAGE] objeto existente confirmado; nenhum upload sera feito")

    anterior = sql(
        f"select id, parser_versao, status, tentativa from public.processamento_documentos"
        f" where id = '{PROC_ANTIGO}'"
    )
    novo = sql(
        f"select count(*) as n from public.processamento_documentos"
        f" where fonte_id = '{FONTE_ID}' and parser_versao = '{PARSER_NOVO}'"
    )
    if (len(anterior) != 1 or anterior[0]["parser_versao"] != PARSER_ANTIGO
            or anterior[0]["status"] != "falha" or novo[0]["n"] != 0):
        raise RuntimeError("historico anterior divergente ou parser novo ja processou a fonte")
    pendencia_antiga = sql(
        "select id, status, staging_referencia from public.pendencias"
        f" where processamento_id = '{PROC_ANTIGO}'"
        " and staging_referencia like '%:documento:invalido'"
    )
    if len(pendencia_antiga) != 1:
        raise RuntimeError("pendencia arquivo_ilegivel anterior nao encontrada")
    log(f"[HISTORICO] processamento {PROC_ANTIGO} ({PARSER_ANTIGO}, falha) preservado")

    amostra = xlrd.open_workbook(str(CANONICO)).sheet_by_index(0)
    linhas = []
    for i in range(3, 8):
        linhas.append({
            "linha_origem": i + 1,
            "codigo_conta": str(amostra.cell_value(i, 0)).strip(),
            "descricao_origem": str(amostra.cell_value(i, 1)).strip(),
            "historico": str(amostra.cell_value(i, 3)).strip(),
        })
    return str(usuario[0]["email"]), linhas


def reativar_e_autenticar(email: str) -> str:
    senha = "E6711" + uuid.uuid4().hex  # somente em memoria, nunca impressa
    sql(f"update public.condominios set ativo = true where id = '{COND_ID}'")
    sql(
        f"update public.membros set ativo = true"
        f" where condominio_id = '{COND_ID}' and perfil_id = '{USER_ID}'"
    )
    sql(
        "update auth.users set"
        f" encrypted_password = extensions.crypt('{senha}', extensions.gen_salt('bf')),"
        f" updated_at = now() where id = '{USER_ID}'"
    )
    cond = sql(f"select ativo from public.condominios where id = '{COND_ID}'")
    membro = sql(
        f"select ativo, papel from public.membros"
        f" where condominio_id = '{COND_ID}' and perfil_id = '{USER_ID}'"
    )
    ident = sql(f"select count(*) as n from auth.identities where user_id = '{USER_ID}'")
    if (len(cond) != 1 or cond[0]["ativo"] is not True or len(membro) != 1
            or membro[0]["ativo"] is not True or membro[0]["papel"] != "auditor"
            or int(ident[0]["n"]) != 1):
        raise RuntimeError("reativacao divergente ou identidade alterada")
    log("[AUTH] condominio e vinculo reativados; identidade unica preservada")
    token = login(email, senha)
    acesso = rpc(token, "fn_e_membro", {
        "p_condominio_id": COND_ID, "p_papel": "auditor",
    })
    corpo = acesso["body"]
    ok = corpo is True or (
        isinstance(corpo, dict) and any(v is True for v in corpo.values())
    )
    if acesso["status"] != 200 or not ok:
        raise RuntimeError(f"acesso de auditor nao confirmado: {acesso}")
    log("[AUTH] JWT obtido e papel auditor confirmado no condominio isolado")
    return token


def ler_processamento(processamento_id: str) -> dict:
    rows = sql(
        "select id, parser_versao, status, tentativa, registros_extraidos,"
        " registros_reconhecidos, registros_inferidos, registros_ambiguis,"
        " registros_desconhecidos, pendencias_criadas, erro, resultado"
        f" from public.processamento_documentos where id = '{processamento_id}'"
    )
    return rows[0] if rows else {}


def aguardar(processamento_id: str) -> dict:
    proc = ler_processamento(processamento_id)
    inicio = time.time()
    while proc.get("status") in EM_ANDAMENTO and time.time() - inicio < 180:
        time.sleep(3)
        proc = ler_processamento(processamento_id)
    return proc


def reprocessar(token: str) -> str:
    resposta = chamar_ef(token)
    log(f"[EF] HTTP {resposta['status']}")
    if resposta["status"] not in (200, 201) or not isinstance(resposta["body"], dict):
        raise RuntimeError(f"resposta inesperada da Edge Function: {resposta}")
    corpo = resposta["body"]
    if corpo.get("status") not in STATUS_OK:
        raise RuntimeError(f"Edge Function retornou status divergente: {corpo}")
    log(f"[EF] status {corpo.get('status')}; reprocessado={corpo.get('reprocessado')}")

    rows = sql(
        f"select id, parser_versao, status, tentativa from public.processamento_documentos"
        f" where fonte_id = '{FONTE_ID}' and parser_versao = '{PARSER_NOVO}'"
        f" order by criado_em desc limit 1"
    )
    if len(rows) != 1:
        raise RuntimeError("processamento com o novo parser nao encontrado")
    novo_id = str(rows[0]["id"])
    if novo_id == PROC_ANTIGO:
        raise RuntimeError("o processamento anterior foi sobrescrito")
    if rows[0]["parser_versao"] != PARSER_NOVO:
        raise RuntimeError("versao do parser divergente")
    log(f"[PROC] novo processamento {novo_id}; parser {PARSER_NOVO}; "
        f"status {rows[0]['status']}; tentativa {rows[0]['tentativa']}")
    EVIDENCIAS["novo_processamento_id"] = novo_id
    return novo_id


def validar(novo_id: str, amostra: list[dict[str, Any]]) -> None:
    proc = aguardar(novo_id)
    if not proc or proc.get("status") not in STATUS_OK:
        raise RuntimeError(f"processamento nao concluiu corretamente: {proc}")
    contagens = {
        "extraidos": int(proc["registros_extraidos"]),
        "reconhecidos": int(proc["registros_reconhecidos"]),
        "inferidos": int(proc["registros_inferidos"]),
        "ambiguos": int(proc["registros_ambiguis"]),
        "desconhecidos": int(proc["registros_desconhecidos"]),
        "pendencias": int(proc["pendencias_criadas"]),
    }
    log("[CONTAGEM] " + ", ".join(f"{k}={v}" for k, v in contagens.items()))
    EVIDENCIAS["contagens"] = contagens

    if abs(contagens["extraidos"] - 575) > 5:
        raise RuntimeError("quantidade de extraidos fora da projecao")
    if contagens["reconhecidos"] == 0 or contagens["desconhecidos"] == 0:
        raise RuntimeError("classificacao nao distinguiu reconhecidos e desconhecidos")
    if contagens["inferidos"] != 0 or contagens["ambiguos"] != 0:
        raise RuntimeError("houve inferencia ou ambiguidade nao prevista")

    por_classe = sql(
        "select classificacao, count(*) as n from public.processamento_itens"
        f" where processamento_id = '{novo_id}' group by classificacao order by classificacao"
    )
    classes = {r["classificacao"]: int(r["n"]) for r in por_classe}
    log(f"[ITENS] por classificacao: {classes}")
    EVIDENCIAS["itens_por_classificacao"] = classes

    linhas = [int(x["linha_origem"]) for x in amostra]
    consulta = ",".join(str(n) for n in linhas)
    gravados = sql(
        "select linha_origem, codigo_conta, descricao_origem,"
        " dados->>'historico' as historico from public.processamento_itens"
        f" where processamento_id = '{novo_id}' and linha_origem in ({consulta})"
        " order by linha_origem"
    )
    if len(gravados) != len(amostra):
        raise RuntimeError("amostra de rastreabilidade incompleta")
    for esperado, gravado in zip(amostra, gravados):
        if (gravado["codigo_conta"] != esperado["codigo_conta"]
                or gravado["descricao_origem"] != esperado["descricao_origem"]
                or gravado["historico"] != esperado["historico"]):
            raise RuntimeError(f"original alterado na linha {esperado['linha_origem']}")
    log(f"[ORIGINAIS] {len(amostra)} linhas conferidas: codigo/descricao/historico intactos")

    decisoes = sql(
        f"select count(*) as n from public.processamento_decisoes"
        f" where processamento_id = '{novo_id}'"
    )
    if int(decisoes[0]["n"]) != 0:
        raise RuntimeError("decisoes humanas automaticas encontradas")
    log("[DECISOR] zero decisoes registradas")

    resultado = carregar_resultado(proc.get("resultado"))
    declarado = resultado.get("declarado") or {}

    def numero(chave: str) -> float:
        return float(declarado.get(chave) or 0)

    fecha_deb = abs(numero("debitos_corpo") - numero("debito_total")) <= TOLERANCIA
    fecha_cred = abs(numero("creditos_corpo") - numero("credito_total")) <= TOLERANCIA
    fecha_saldo = abs(
        numero("saldo_inicial") + numero("creditos_corpo")
        - numero("debitos_corpo") - numero("saldo_final")
    ) <= TOLERANCIA
    codigos_pendentes = {
        str(p.get("codigo")) for p in (resultado.get("pendencias") or [])
    }
    if not (fecha_deb and fecha_cred and fecha_saldo):
        raise RuntimeError("autoteste do RESUMO nao fechou")
    if "divergencia_resumo_extrato" in codigos_pendentes:
        raise RuntimeError("divergencia de RESUMO encontrada no resultado")
    log("[RESUMO] debitos, creditos e saldo final conferem; sem divergencia")
    EVIDENCIAS["resumo_valido"] = {
        "debitos": fecha_deb, "creditos": fecha_cred, "saldo": fecha_saldo,
    }

    novas = sql(
        "select tipo, titulo, count(*) as n from public.pendencias"
        f" where condominio_id = '{COND_ID}' and processamento_id = '{novo_id}'"
        " group by tipo, titulo order by tipo"
    )
    codigo_sem_mapeamento = sql(
        "select count(*) as n from public.pendencias"
        f" where condominio_id = '{COND_ID}' and processamento_id = '{novo_id}'"
        " and descricao like 'O codigo%'"
    )
    log(f"[PENDENCIAS] novas por tipo: "
        f"{[(r['tipo'], int(r['n'])) for r in novas]}; "
        f"codigo_sem_mapeamento={codigo_sem_mapeamento[0]['n']}")
    EVIDENCIAS["pendencias_novas"] = {
        "por_tipo": [{"tipo": r["tipo"], "titulo": r["titulo"], "n": int(r["n"])} for r in novas],
        "codigo_sem_mapeamento": int(codigo_sem_mapeamento[0]["n"]),
    }

    anterior = sql(
        f"select id, status, tentativa, parser_versao from public.processamento_documentos"
        f" where id = '{PROC_ANTIGO}'"
    )
    antiga = sql(
        "select id, status, staging_referencia from public.pendencias"
        f" where processamento_id = '{PROC_ANTIGO}'"
        " and staging_referencia like '%:documento:invalido'"
    )
    if (len(anterior) != 1 or anterior[0]["status"] != "falha"
            or anterior[0]["tentativa"] != 1
            or anterior[0]["parser_versao"] != PARSER_ANTIGO
            or len(antiga) != 1 or antiga[0]["status"] != "aberta"):
        raise RuntimeError("processamento ou pendencia anterior nao preservados")
    log("[HISTORICO] processamento anterior e pendencia arquivo_ilegivel intactos")

    staging = sql(
        f"select count(*) as n from public.staging_lancamentos where condominio_id = '{COND_ID}'"
    )
    lancamentos = sql(
        f"select count(*) as n from public.lancamentos where condominio_id = '{COND_ID}'"
    )
    fontes = sql(
        f"select count(*) as n from public.fontes_importacao where condominio_id = '{COND_ID}'"
    )
    if int(staging[0]["n"]) != 0 or int(lancamentos[0]["n"]) != 0 or int(fontes[0]["n"]) != 1:
        raise RuntimeError("houve promocao/aprovacao ou nova fonte (fora de escopo)")
    log("[PONTO DE PARADA] staging=0, lancamentos=0, fontes=1 — nada promovido nem aprovado")
    EVIDENCIAS["ponto_de_parada"] = {
        "staging": int(staging[0]["n"]),
        "lancamentos": int(lancamentos[0]["n"]),
        "fontes": int(fontes[0]["n"]),
    }


def encerrar() -> None:
    sql(f"update public.membros set ativo = false where condominio_id = '{COND_ID}'")
    sql(f"update public.condominios set ativo = false where id = '{COND_ID}'")
    for tabela in ("auth.refresh_tokens", "auth.sessions"):
        sql(f"delete from {tabela} where user_id = '{USER_ID}'")
    log("[ENCERRAMENTO] condominio/vinculo inativos; sessoes e refresh tokens revogados")


def main() -> int:
    log("=== E6.7.11 - REPROCESSAMENTO DEV FONTE EXISTENTE ===")
    log(f"Projeto {DEV_REF} | parser {PARSER_NOVO} | sem upload e sem promocao")
    try:
        email, amostra = preflight()
        token = reativar_e_autenticar(email)
        novo_id = reprocessar(token)
        validar(novo_id, amostra)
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
