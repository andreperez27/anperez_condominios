# -*- coding: utf-8 -*-
"""
E6.7.7 - RETOMADA do marco zero no DEV (projeto hjaknwsxarykuvjftbte).

Variante isolada de `e677_marco_zero_dev.py`. NAO cria usuario, condominio,
competencia nem mapeamentos: reutiliza exatamente os registros existentes.

Sequencia: validar pre-condicoes -> reativar condominio/membro e senha do MESMO
usuario -> JWT -> enviar os tres canonicos de 2025-05 -> processar -> promover
-> aprovar -> compilar -> reconciliar -> conferir views -> encerramento logico.

Toda SQL e executada por `supabase db query --linked`, com as credenciais da CLI
guardadas no terminal local. Nenhuma senha de banco e lida, impressa ou gravada.
Nenhuma RPC de escrita na estrutura, nenhuma migration e nenhum DELETE em tabela
de negocio. BTG nunca e enviado (nao existe em 2025-05).
"""

from __future__ import annotations

import hashlib
import json
import os
import shutil
import subprocess
import sys
import time
import uuid
from pathlib import Path
from typing import Any

import requests

DEV_REF = "hjaknwsxarykuvjftbte"
SUPABASE_URL = (
    os.environ.get("SUPABASE_URL", f"https://{DEV_REF}.supabase.co").rstrip("/")
)
COND_ID = "eca7832a-273a-4139-bfc3-4350da1b5fd5"
COMP_ID = "ef05a95f-2cfc-4dd6-88bd-eed389d1a494"
USER_ID = "963c986a-cf2f-4a7e-ad2b-a60b8e70ff56"
ANO, MES = 2025, 5
PERIODO = "2025-05"
BUCKET = "documentos"
PREFIXO_CONDOMINIO = "COND MARCO ZERO E6.7.7 2025-05"

RAIZ = Path(__file__).resolve().parents[1]
FONTE_DOCS = RAIZ / "dados_trabalho" / "documentos" / "2025-05"
ARQUIVO_ENV_DEV = RAIZ / "front" / ".env.devremoto.local"
ARQUIVO_REF_CLI = RAIZ / "supabase" / ".temp" / "project-ref"
SAIDA = RAIZ / "dados_trabalho" / "e677_marco_zero"

MAPEAMENTOS_ESPERADOS = {
    "fundos": 7,
    "rubricas": 31,
    "rubrica_aliases": 55,
    "contas_origem": 19,
    "unidades": 72,
    "config_documentos_esperados": 4,
}

# arquivo, bytes, sha256, extensao, mime, tipo do catalogo
CANONICOS = {
    "extrato": (
        "extrato_2025-05.xls", 78848,
        "06fe023f32da32b3560fb9a337e25da0880f778803bc47bfb3307c64bc85cb4f",
        "xls", "application/vnd.ms-excel", "extrato",
    ),
    "balancete": (
        "balancete_2025-05.pdf", 21237,
        "ed4e765918db7ec8c3a838eb1822f5ba1929342df63fd2bb99c98ca6be576479",
        "pdf", "application/pdf", "balancete",
    ),
    "despesas_locais": (
        "despesas_locais_2025-05.pdf", 1563579,
        "29c01dcc8162c09654a906d265bd143eecfd45554c93178cf30be0e5376b6307",
        "pdf", "application/pdf", "despesas_locais",
    ),
}

EM_ANDAMENTO = {"recebido", "aguardando_processamento", "processando"}
STATUS_PROCESSADO = {"processado", "processado_com_pendencias"}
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


def sha256(conteudo: bytes) -> str:
    return hashlib.sha256(conteudo).hexdigest()


def ler_anon_key() -> str:
    if os.environ.get("SUPABASE_ANON_KEY"):
        return os.environ["SUPABASE_ANON_KEY"]
    if ARQUIVO_ENV_DEV.exists():
        for linha in ARQUIVO_ENV_DEV.read_text(encoding="utf-8").splitlines():
            linha = linha.strip()
            if linha.startswith("VITE_SUPABASE_ANON_KEY="):
                return linha.partition("=")[2].strip().strip('"').strip("'")
    raise RuntimeError("anon key do DEV indisponivel")


ANON_KEY = ler_anon_key()
CLI_SUPABASE = shutil.which("supabase") or shutil.which("supabase.cmd")
if not CLI_SUPABASE:
    raise RuntimeError("CLI do Supabase indisponivel no terminal local")


def sql(comando: str) -> list[dict[str, Any]]:
    """Executa UMA declaracao SQL no projeto vinculado (DEV) via CLI local."""
    cp = subprocess.run(
        [CLI_SUPABASE, "db", "query", "--linked", "-o", "json", comando],
        cwd=str(RAIZ), capture_output=True, text=True, timeout=120,
    )
    if cp.returncode != 0:
        raise RuntimeError(f"SQL remoto falhou: {cp.stderr.strip()[:300]}")
    txt = cp.stdout
    ini, fim = txt.find("{"), txt.rfind("}")
    if ini < 0 or fim <= ini:
        raise RuntimeError(f"SQL remoto sem JSON: {txt[:200]}")
    data = json.loads(txt[ini:fim + 1])
    if "rows" not in data or not isinstance(data["rows"], list):
        raise RuntimeError("resposta SQL sem lista de linhas")
    return data["rows"]


def sql_jwt(comando: str) -> list[dict[str, Any]]:
    """Le views com o claim do auditor, exigido por fn_usuario_atual()."""
    return sql(f"set request.jwt.claim.sub = '{USER_ID}'; {comando}".replace("\n", " "))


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
        raise RuntimeError("JWT nao retornado no login")
    return token


def upload(token: str, caminho: str, conteudo: bytes, mime: str) -> None:
    r = requests.post(
        f"{SUPABASE_URL}/storage/v1/object/{BUCKET}/{caminho}",
        headers={
            "Authorization": f"Bearer {token}", "apikey": ANON_KEY,
            "Content-Type": mime,
        },
        data=conteudo, timeout=120,
    )
    if r.status_code not in (200, 201):
        raise RuntimeError(f"upload falhou {caminho}: HTTP {r.status_code}")


def chamar_ef(token: str, fonte_id: str) -> dict:
    r = requests.post(
        f"{SUPABASE_URL}/functions/v1/processar-documento",
        headers=hdr(token),
        json={"p_fonte_id": fonte_id, "forcar": False}, timeout=240,
    )
    return {"status": r.status_code, "body": r.json() if r.text else None}


def esperar_processamento(fonte_id: str) -> dict:
    consulta = (
        "select id, status, registros_extraidos, registros_reconhecidos,"
        " registros_inferidos, registros_ambiguis, registros_desconhecidos,"
        " pendencias_criadas from public.v_processamento_documentos"
        f" where fonte_id = '{fonte_id}' order by criado_em desc limit 1"
    )
    rows = sql_jwt(consulta)
    if not rows:
        return {}
    r = rows[0]
    return {
        "id": str(r["id"]), "status": r["status"],
        "extraidos": r["registros_extraidos"],
        "reconhecidos": r["registros_reconhecidos"],
        "inferidos": r["registros_inferidos"],
        "ambiguos": r["registros_ambiguis"],
        "desconhecidos": r["registros_desconhecidos"],
        "pendencias": r["pendencias_criadas"],
    }


def validar_pre_condicoes() -> str:
    """Nada e escrito nesta etapa. Retorna o email do usuario existente."""
    ref = ARQUIVO_REF_CLI.read_text(encoding="utf-8").strip()
    if ref != DEV_REF:
        raise RuntimeError(f"CLI vinculada a {ref}, nao ao DEV {DEV_REF}")
    if DEV_REF not in SUPABASE_URL:
        raise RuntimeError("SUPABASE_URL nao aponta para o DEV")

    rows = sql(f"select id, nome, ativo from public.condominios where id = '{COND_ID}'")
    if len(rows) != 1 or not str(rows[0]["nome"]).startswith(PREFIXO_CONDOMINIO):
        raise RuntimeError("condominio isolado ausente ou inesperado")
    log(f"[ALVO] condominio {COND_ID}; ativo antes da retomada={rows[0]['ativo']}")

    rows = sql(
        f"select id, condominio_id, ano, mes, fechada_em from public.competencias"
        f" where id = '{COMP_ID}'"
    )
    if len(rows) != 1:
        raise RuntimeError("competencia isolada ausente")
    comp = rows[0]
    if (str(comp["condominio_id"]) != COND_ID or comp["ano"] != ANO
            or comp["mes"] != MES or comp["fechada_em"] is not None):
        raise RuntimeError("competencia nao corresponde a 2025-05 ou a outro tenant")
    log("[ALVO] competencia 2025-05 confirmada no condominio isolado")

    rows = sql(f"select id, email from auth.users where id = '{USER_ID}'")
    if len(rows) != 1 or not str(rows[0]["email"]).endswith("@condA.test"):
        raise RuntimeError("usuario auditor ausente ou inesperado")
    email = str(rows[0]["email"])

    rows = sql(
        f"select perfil_id, papel, ativo from public.membros"
        f" where condominio_id = '{COND_ID}' and perfil_id = '{USER_ID}'"
    )
    if len(rows) != 1 or rows[0]["papel"] != "auditor":
        raise RuntimeError("vinculo de auditor ausente ou com papel divergente")
    log("[ALVO] vinculo de auditor confirmado; identidade nao sera recriada")

    consultas = {
        "fundos": f"select count(*) as n from public.fundos where condominio_id = '{COND_ID}'",
        "rubricas": f"select count(*) as n from public.rubricas where condominio_id = '{COND_ID}'",
        "rubrica_aliases": (
            "select count(*) as n from public.rubrica_aliases a"
            " join public.rubricas r on r.id = a.rubrica_id"
            f" where r.condominio_id = '{COND_ID}'"
        ),
        "contas_origem": (
            f"select count(*) as n from public.contas_origem where condominio_id = '{COND_ID}'"
        ),
        "unidades": f"select count(*) as n from public.unidades where condominio_id = '{COND_ID}'",
        "config_documentos_esperados": (
            "select count(*) as n from public.config_documentos_esperados"
            f" where condominio_id = '{COND_ID}'"
        ),
    }
    contagens = {chave: int(sql(query)[0]["n"]) for chave, query in consultas.items()}
    if contagens != MAPEAMENTOS_ESPERADOS:
        raise RuntimeError(f"mapeamentos divergentes: {contagens}")
    log("[MAPEAMENTOS] seis conjuntos validados: " +
        ", ".join(f"{k}={v}" for k, v in contagens.items()))
    EVIDENCIAS["mapeamentos_validados"] = contagens

    for nome, (arquivo, tamanho, esperado, _ext, _mime, _tipo) in CANONICOS.items():
        caminho = FONTE_DOCS / arquivo
        if not caminho.exists():
            raise RuntimeError(f"copia canonica ausente: {arquivo}")
        conteudo = caminho.read_bytes()
        h = sha256(conteudo)
        if len(conteudo) != tamanho or h != esperado:
            raise RuntimeError(f"hash/tamanho divergente da copia canonica: {arquivo}")
        log(f"[FIXTURE] {nome}: {arquivo} ({len(conteudo)} bytes, sha256 {h[:12]}...)")

    EVIDENCIAS["alvos"] = {
        "condominio_id": COND_ID, "competencia_id": COMP_ID, "usuario_id": USER_ID,
    }
    return email


def reativar_e_autenticar(email: str) -> str:
    """Unica escrita de preparacao: reativa o existente e troca a senha dele."""
    senha = "MzE677" + uuid.uuid4().hex  # somente em memoria, nunca impressa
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

    ativo = sql(f"select ativo from public.condominios where id = '{COND_ID}'")
    membro = sql(
        f"select ativo, papel from public.membros"
        f" where condominio_id = '{COND_ID}' and perfil_id = '{USER_ID}'"
    )
    ident = sql(f"select count(*) as n from auth.identities where user_id = '{USER_ID}'")
    if (len(ativo) != 1 or ativo[0]["ativo"] is not True
            or len(membro) != 1 or membro[0]["ativo"] is not True
            or membro[0]["papel"] != "auditor"
            or int(ident[0]["n"]) != 1):
        raise RuntimeError("reativacao ou identidade divergente")
    log("[AUTH] condominio e vinculo reativados; identidade preservada (1)")

    token = login(email, senha)
    log("[AUTH] novo JWT obtido para o mesmo usuario")

    acesso = rpc(token, "fn_e_membro", {
        "p_condominio_id": COND_ID, "p_papel": "auditor",
    })
    corpo = acesso["body"]
    ok = corpo is True or (
        isinstance(corpo, dict) and any(valor is True for valor in corpo.values())
    )
    if acesso["status"] != 200 or not ok:
        raise RuntimeError(f"acesso ao condominio nao confirmado: {acesso}")
    log("[AUTH] papel auditor confirmado no condominio isolado via RPC")
    return token


def enviar_e_processar(token: str) -> None:
    documentos: dict[str, Any] = {}
    for nome, (arquivo, tamanho, esperado, ext, mime, tipo) in CANONICOS.items():
        conteudo = (FONTE_DOCS / arquivo).read_bytes()
        h = sha256(conteudo)
        if len(conteudo) != tamanho or h != esperado:
            raise RuntimeError(f"hash divergente logo antes do upload: {arquivo}")

        cons = rpc(token, "fn_consultar_envio_documento", {
            "p_condominio_id": COND_ID, "p_tipo": tipo, "p_hash_sha256": h,
            "p_competencia_ano": ANO, "p_competencia_mes": MES,
        })
        # Correcao aplicada ao original: o contrato devolve jsonb, nao string.
        if (
            cons["status"] != 200
            or not isinstance(cons["body"], dict)
            or cons["body"].get("status") != "nao_enviado"
        ):
            raise RuntimeError(f"consulta de envio inesperada: {cons}")
        log(f"[PRE-ENVIO] {nome}: nao_enviado; sem duplicidade")

        objeto = f"{COND_ID}/{PERIODO}/{tipo}/{h}.{ext}"
        upload(token, objeto, conteudo, mime)
        log(f"[STORAGE] upload ok: {tipo} no condominio isolado")

        reg = rpc(token, "fn_registrar_envio_documento", {
            "p_condominio_id": COND_ID, "p_tipo": tipo,
            "p_nome_original": arquivo, "p_hash_sha256": h,
            "p_tamanho_bytes": len(conteudo), "p_caminho": objeto,
            "p_competencia_ano": ANO, "p_competencia_mes": MES,
        })
        if (reg["status"] not in (200, 201) or not isinstance(reg["body"], dict)
                or reg["body"].get("status") != "registrado"):
            raise RuntimeError(f"registro de envio divergente: {reg}")
        fonte = str(reg["body"].get("id") or "")
        if not fonte or str(reg["body"].get("competencia_id")) != COMP_ID:
            raise RuntimeError(f"fonte registrada fora do tenant/competencia: {reg}")
        log(f"[FONTE] {nome}: registrada; competencia conferida")

        ef = chamar_ef(token, fonte)
        log(f"[EF] {nome}: HTTP {ef['status']}")
        if ef["status"] not in (200, 201):
            raise RuntimeError(f"Edge Function retornou {ef['status']}: {str(ef['body'])[:200]}")

        proc = esperar_processamento(fonte)
        inicio = time.time()
        while proc.get("status") in EM_ANDAMENTO and time.time() - inicio < 240:
            time.sleep(3)
            proc = esperar_processamento(fonte)
        if not proc:
            raise RuntimeError(f"processamento nao encontrado: {nome}")
        log(f"[PROC] {nome}: status {proc['status']}; "
            f"extraidos {proc['extraidos']}, reconhecidos {proc['reconhecidos']}, "
            f"inferidos {proc['inferidos']}, ambiguos {proc['ambiguos']}, "
            f"desconhecidos {proc['desconhecidos']}, pendencias {proc['pendencias']}")
        if proc["status"] not in STATUS_PROCESSADO:
            raise RuntimeError(f"processamento de {nome} terminou em {proc['status']}")

        imp = rpc(token, "fn_registrar_importacao_processamento", {
            "p_processamento_id": proc["id"],
        })
        ibody = imp["body"] if isinstance(imp["body"], dict) else {}
        if (imp["status"] not in (200, 201) or ibody.get("status") != "ok"
                or str(ibody.get("condominio_id")) != COND_ID
                or str(ibody.get("competencia_id")) != COMP_ID
                or not ibody.get("importacao_id")):
            raise RuntimeError(f"registro de importacao divergente: {imp}")
        log(f"[IMPORT] {nome}: importacao registrada no tenant correto")

        promo = rpc(token, "fn_promover_processamento_staging", {
            "p_processamento_id": proc["id"], "p_decisoes": {},
        })
        pbody = promo["body"] if isinstance(promo["body"], dict) else {}
        if (promo["status"] not in (200, 201)
                or pbody.get("status") not in STATUS_PROMOCAO
                or str(pbody.get("condominio_id")) != COND_ID
                or str(pbody.get("competencia_id")) != COMP_ID):
            raise RuntimeError(f"promocao divergente: {promo}")
        log(f"[PROMO] {nome}: status {pbody.get('status')}, "
            f"promovidos {pbody.get('promovidos')}, pendentes {pbody.get('pendentes')}, "
            f"inferidos {pbody.get('inferidos')}, ambiguos {pbody.get('ambiguos')}")

        staging_ids = pbody.get("staging_ids") or []
        aprovacao = None
        if staging_ids:
            aprovacao = rpc(token, "fn_aprovar_staging", {
                "p_importacao_id": pbody["importacao_id"],
                "p_staging_ids": staging_ids,
                "p_decisoes": {},
            })
            linhas = aprovacao["body"] if isinstance(aprovacao["body"], list) else []
            if aprovacao["status"] != 200 or len(linhas) != 1 or not isinstance(linhas[0], dict):
                raise RuntimeError(f"aprovacao divergente: {aprovacao}")
            log(f"[APROV] {nome}: HTTP 200, lancamentos_criados "
                f"{linhas[0].get('lancamentos_criados')}, atualizados "
                f"{linhas[0].get('lancamentos_atualizados')}")

        documentos[nome] = {
            "fonte_id": fonte,
            "processamento": proc,
            "importacao_status": ibody.get("status"),
            "promocao_status": pbody.get("status"),
            "promovidos": pbody.get("promovidos"),
            "pendentes": pbody.get("pendentes"),
            "inferidos": pbody.get("inferidos"),
            "ambiguos": pbody.get("ambiguos"),
            "staging_ids": len(staging_ids),
            "aprovacao_http": aprovacao["status"] if aprovacao else None,
        }

    EVIDENCIAS["documentos"] = documentos
    log(f"[RESUMO] documentos enviados e processados: {len(documentos)}")


def compilar_e_conferir(token: str) -> None:
    comp = rpc(token, "fn_compilar_competencia", {"p_competencia_id": COMP_ID})
    cbody = comp["body"] if isinstance(comp["body"], dict) else {}
    if (comp["status"] not in (200, 201)
            or cbody.get("status") not in STATUS_COMPILADO):
        raise RuntimeError(f"compilacao divergente: {comp}")
    log(f"[COMPIL] HTTP {comp['status']}, status {cbody.get('status')}")
    EVIDENCIAS["compilacao_status"] = cbody.get("status")

    rec = rpc(token, "fn_reconciliar_competencia", {"p_competencia_id": COMP_ID})
    if rec["status"] != 200 or not isinstance(rec["body"], list):
        raise RuntimeError(f"reconciliacao divergente: {rec}")
    estados: dict[str, int] = {}
    for linha in rec["body"]:
        chave = str(linha.get("status"))
        estados[chave] = estados.get(chave, 0) + 1
    log(f"[RECONC] HTTP 200, fundos por status: {estados}")
    EVIDENCIAS["reconciliacao_status"] = estados

    qtd_lanc = int(sql_jwt(
        "select count(*) as n from public.v_lancamentos_com_documentos"
        f" where condominio_id = '{COND_ID}' and competencia_id = '{COMP_ID}'"
    )[0]["n"])
    qtd_resumo = int(sql_jwt(
        "select coalesce(sum(qtd_lancamentos), 0) as n from public.v_resultado_liquido"
        f" where condominio_id = '{COND_ID}' and ano = {ANO} and mes = {MES}"
    )[0]["n"])
    qtd_saldos = int(sql_jwt(
        "select count(*) as n from public.v_saldos_fundos_competencia"
        f" where condominio_id = '{COND_ID}' and competencia_id = '{COMP_ID}'"
    )[0]["n"])
    estados_comp = sql_jwt(
        "select status from public.v_cobertura_competencias"
        f" where condominio_id = '{COND_ID}' and competencia_id = '{COMP_ID}'"
    )
    pend_resumo = sql_jwt(
        "select status, count(*) as n from public.v_pendencias"
        f" where condominio_id = '{COND_ID}' and competencia_id = '{COMP_ID}'"
        " group by status"
    )
    ind = rpc(token, "fn_indicadores_competencia", {"p_competencia_id": COMP_ID})
    ibody = ind["body"] if isinstance(ind["body"], dict) else {}
    if ind["status"] != 200 or not isinstance(ind["body"], dict):
        raise RuntimeError(f"indicadores divergentes: {ind}")
    log(f"[EXTRATO] v_lancamentos_com_documentos={qtd_lanc}; "
        f"v_resultado_liquido.qtd_lancamentos={qtd_resumo}; "
        f"v_saldos_fundos_competencia={qtd_saldos}")
    log(f"[DASHBOARD] status competencia={[r['status'] for r in estados_comp]}; "
        f"estado_analitico={ibody.get('estado_analitico')}; "
        f"pendencias={[(r['status'], r['n']) for r in pend_resumo]}")
    EVIDENCIAS["verificacao"] = {
        "lancamentos_visiveis": qtd_lanc,
        "lancamentos_no_resumo": qtd_resumo,
        "linhas_saldos": qtd_saldos,
        "status_competencia": [r["status"] for r in estados_comp],
        "estado_analitico": ibody.get("estado_analitico"),
        "pendencias_por_status": [(r["status"], int(r["n"])) for r in pend_resumo],
    }
    if qtd_lanc == 0:
        raise RuntimeError("nenhum lancamento apareceu na view do Extrato")


def encerrar() -> None:
    """Desativacao logica e revogacao de sessoes. Nenhum DELETE em negocio."""
    sql(f"update public.membros set ativo = false where condominio_id = '{COND_ID}'")
    sql(f"update public.condominios set ativo = false where id = '{COND_ID}'")
    for tabela in ("auth.refresh_tokens", "auth.sessions"):
        sql(f"delete from {tabela} where user_id = '{USER_ID}'")
    log("[ENCERRAMENTO] condominio/vinculo inativos; sessoes e refresh tokens revogados; "
        "documentos, fontes, mapeamentos e processamentos preservados")


def main() -> int:
    log("=== E6.7.7 - RETOMADA MARCO ZERO DEV 2025-05 ISOLADO ===")
    log(f"Projeto: {DEV_REF} | condominio {COND_ID} | competencia {COMP_ID}")
    log("Sem PROD. Sem novo usuario/condominio. Sem migration. Sem dado real nos logs.")

    try:
        email = validar_pre_condicoes()
        token = reativar_e_autenticar(email)
        enviar_e_processar(token)
        compilar_e_conferir(token)
    except Exception as e:
        log(f"ERRO: {type(e).__name__}: {e}")
        falha(str(e))
    finally:
        try:
            encerrar()
        except Exception as e:
            log(f"ERRO no encerramento logico: {e}")
            falha(f"encerramento logico: {e}")

    EVIDENCIAS["falhas"] = FALHAS
    SAIDA.mkdir(parents=True, exist_ok=True)
    (SAIDA / "evidencia_retomada.json").write_text(
        json.dumps(EVIDENCIAS, ensure_ascii=False, indent=2, default=str), encoding="utf-8",
    )
    (SAIDA / "relatorio_retomada.txt").write_text("\n".join(RELATORIO), encoding="utf-8")

    log("\n=== RESUMO ===")
    log(f"falhas: {len(FALHAS)}")
    for item in FALHAS:
        log(f"  - {item}")
    log(f"evidencias: {SAIDA / 'evidencia_retomada.json'}")
    return 1 if FALHAS else 0


if __name__ == "__main__":
    sys.exit(main())
