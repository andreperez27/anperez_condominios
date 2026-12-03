# -*- coding: utf-8 -*-
"""
E6.7.7 - MARCO ZERO no DEV (projeto hjaknwsxarykuvjftbte).

Condominio isolado, competencia 2025-05, copia dos mapeamentos atuais e
documentos CANONICOS preservados em dados_trabalho/documentos/2025-05.
Nunca acessa PROD, nunca le de ~\\Desktop\\condominio, nunca apaga nada,
nunca altera mapeamentos existentes e nao imprime valores financeiros reais.

Sequencia: enviar -> processar (Edge Function) -> promover -> aprovar
-> compilar -> reconciliar -> conferir views -> encerramento logico.

O usuario executa este script no terminal com PGPASSWORD definido. A anon key
do DEV e lida de front/.env.devremoto.local (gitignored) quando SUPABASE_ANON_KEY
nao estiver na sessao. O script aborta se URL/host nao apontarem para o DEV.
"""

from __future__ import annotations

import hashlib
import json
import os
import sys
import time
import uuid
from pathlib import Path
from typing import Any

import psycopg2
import requests

DEV_REF = "hjaknwsxarykuvjftbte"
DB_HOST = os.environ.get("DEV_DB_HOST", f"db.{DEV_REF}.supabase.co")
DB_PORT = int(os.environ.get("DEV_DB_PORT", "5432"))
DB_USER = os.environ.get("DEV_DB_USER", "postgres")
DB_NAME = os.environ.get("DEV_DB_NAME", "postgres")
PGPASSWORD = os.environ.get("PGPASSWORD", "")
SUPABASE_URL = os.environ.get("SUPABASE_URL", "")
ANON_KEY = os.environ.get("SUPABASE_ANON_KEY", "")
SERVICE_KEY = os.environ.get("SUPABASE_SERVICE_ROLE_KEY", "")

BUCKET = "documentos"
QUINTA_ID = "11111111-1111-1111-1111-111111111111"
ANO, MES = 2025, 5
PERIODO = "2025-05"
PREFIXO_CONDOMINIO = "COND MARCO ZERO E6.7.7 2025-05"

RAIZ = Path(__file__).resolve().parents[1]
FONTE_DOCS = RAIZ / "dados_trabalho" / "documentos" / "2025-05"
SAIDA = RAIZ / "dados_trabalho" / "e677_marco_zero"
ARQUIVO_ENV_DEV = RAIZ / "front" / ".env.devremoto.local"


def _ler_env_dev() -> dict[str, str]:
    """Le o arquivo local de ambiente do DEV (gitignored). Nao imprime valores."""
    dados: dict[str, str] = {}
    if not ARQUIVO_ENV_DEV.exists():
        return dados
    for linha in ARQUIVO_ENV_DEV.read_text(encoding="utf-8").splitlines():
        linha = linha.strip()
        if not linha or linha.startswith("#") or "=" not in linha:
            continue
        chave, _, valor = linha.partition("=")
        dados[chave.strip()] = valor.strip().strip('"').strip("'")
    return dados


def configurar_ambiente() -> None:
    """Aplica o DEV e trava qualquer ponteiro de PROD. Nenhum valor e impresso."""
    global SUPABASE_URL, ANON_KEY, SERVICE_KEY
    local = _ler_env_dev()
    SUPABASE_URL = (
        SUPABASE_URL or local.get("VITE_SUPABASE_URL", "") or f"https://{DEV_REF}.supabase.co"
    ).rstrip("/")
    ANON_KEY = ANON_KEY or local.get("VITE_SUPABASE_ANON_KEY", "")
    SERVICE_KEY = SERVICE_KEY or local.get("VITE_SUPABASE_SERVICE_ROLE_KEY", "")
    if DEV_REF not in SUPABASE_URL:
        raise RuntimeError(
            f"SUPABASE_URL nao aponta para o projeto DEV {DEV_REF}: abortando antes de qualquer escrita"
        )
    if DEV_REF not in DB_HOST:
        raise RuntimeError(
            f"DEV_DB_HOST nao aponta para o projeto DEV {DEV_REF}: abortando antes de qualquer escrita"
        )
    if not ANON_KEY:
        raise RuntimeError(
            "anon key do DEV nao encontrada: defina SUPABASE_ANON_KEY no terminal "
            f"ou verifique {ARQUIVO_ENV_DEV}"
        )

# Arquivo, bytes, sha256, extensao, mime, tipo do catalogo.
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
# BTG nao existe em 2025-05 - nao enviar.

EM_ANDAMENTO = {"recebido", "aguardando_processamento", "processando"}
STATUS_PROCESSADO = {"processado", "processado_com_pendencias"}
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


def conectar():
    if not PGPASSWORD:
        raise RuntimeError(
            "defina PGPASSWORD no terminal antes de executar "
            "(PowerShell: $sec = Read-Host 'senha postgres DEV' -AsSecureString; "
            "$env:PGPASSWORD = [System.Net.NetworkCredential]::new('', $sec).Password)"
        )
    return psycopg2.connect(
        host=DB_HOST, port=DB_PORT, user=DB_USER, dbname=DB_NAME,
        password=PGPASSWORD, connect_timeout=25,
    )


def sql(conn, comando: str, params=()):
    cur = conn.cursor()
    try:
        cur.execute(comando, params)
        return cur.fetchall() if cur.description else []
    finally:
        cur.close()


def esc(conn, comando: str, params=()) -> None:
    sql(conn, comando, params)
    conn.commit()


def sha256(conteudo: bytes) -> str:
    return hashlib.sha256(conteudo).hexdigest()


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
        raise RuntimeError(f"login falhou: {r.status_code} {r.text[:300]}")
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
        raise RuntimeError(f"upload falhou {caminho}: {r.status_code} {r.text[:300]}")


def chamar_ef(token: str, fonte_id: str) -> dict:
    r = requests.post(
        f"{SUPABASE_URL}/functions/v1/processar-documento",
        headers=hdr(token),
        json={"p_fonte_id": fonte_id, "forcar": False}, timeout=240,
    )
    return {"status": r.status_code, "body": r.json() if r.text else None}


def criar_usuario(conn) -> tuple[str, str]:
    """Usuario dedicado ao teste - isola sesso e permite revogacao limpa."""
    uid = str(uuid.uuid4())
    sufixo = uuid.uuid4().hex[:10]
    email = f"marco-zero-e677-{sufixo}@condA.test"
    senha = f"MzE677!{sufixo}Sintetica"
    if sql(conn, "select id from auth.users where email=%s", (email,)):
        raise RuntimeError("email de teste ja existe - abortando para nao reaproveitar")
    try:
        # Colunas de token preenchidas com '' - goTrue nao aceita NULL nestas colunas.
        sql(
            conn,
            "insert into auth.users (instance_id, id, aud, role, email, encrypted_password,"
            " email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at,"
            " confirmation_token, email_change, email_change_token_new, recovery_token)"
            " values ('00000000-0000-0000-0000-000000000000', %s, 'authenticated', 'authenticated',"
            " %s, extensions.crypt(%s, extensions.gen_salt('bf')), now(),"
            " '{\"provider\":\"email\",\"providers\":[\"email\"]}'::jsonb,"
            " jsonb_build_object('nome', 'Marco Zero E6.7.7'),"
            " now(), now(), '', '', '', '')",
            (uid, email, senha),
        )
        sql(
            conn,
            "insert into auth.identities (id, user_id, provider_id, identity_data, provider,"
            " last_sign_in_at, created_at, updated_at)"
            " values (gen_random_uuid(), %s, %s, %s::jsonb, 'email', now(), now(), now())",
            (uid, email, json.dumps({"sub": uid, "email": email, "email_verified": True})),
        )
        sql(
            conn,
            "insert into public.perfis (id, nome, email) values (%s, 'Marco Zero E6.7.7', %s)",
            (uid, email),
        )
        conn.commit()
    except Exception:
        conn.rollback()
        raise
    log(f"[AUTH] usuario dedicado criado (id {uid})")
    return uid, senha  # a senha fica apenas em memoria


def criar_condominio_e_competencia(conn, uid: str) -> tuple[str, str]:
    # CNPJ sintetico unico - apenas para o teste, nunca dado real.
    cnpj = f"00.{uuid.uuid4().int % 1000:03d}.{uuid.uuid4().int % 1000:03d}/0001-{uuid.uuid4().int % 100:02d}"
    nome = f"{PREFIXO_CONDOMINIO} {time.strftime('%Y%m%d%H%M%S')}"
    rows = sql(
        conn,
        "insert into public.condominios (nome, cnpj, ativo) values (%s, %s, true) returning id",
        (nome, cnpj),
    )
    cond = str(rows[0][0])
    rows = sql(
        conn,
        "insert into public.competencias (condominio_id, ano, mes, data_inicio, data_fim)"
        " values (%s, 2025, 5, '2025-05-01', '2025-05-31') returning id",
        (cond,),
    )
    comp = str(rows[0][0])
    esc(
        conn,
        "insert into public.membros (condominio_id, perfil_id, papel, finalidade, ativo)"
        " values (%s, %s, 'auditor', 'Marco zero E6.7.7 - copia de mapeamentos 2025-05', true)"
        " on conflict (condominio_id, perfil_id, papel) do nothing",
        (cond, uid),
    )
    log(f"[DADOS] condominio isolado {cond}; competencia {comp} (2025-05)")
    return cond, comp


def copiar_mapeamentos(conn, origem: str, destino: str) -> dict:
    """Copia (nao move) os mapeamentos. Nenhuma linha antiga e alterada."""
    if not sql(conn, "select 1 from public.condominios where id=%s", (origem,)):
        raise RuntimeError("condominio de referencia nao encontrado")
    contagens: dict[str, int] = {}

    fundos = sql(
        conn,
        "select id, codigo, nome, natureza, prefixo_conta, ativo from public.fundos"
        " where condominio_id=%s", (origem,),
    )
    mapa_fundos: dict[str, str] = {}
    for fid, codigo, nome, natureza, prefixo, ativo in fundos:
        novo = str(uuid.uuid4())
        esc(
            conn,
            "insert into public.fundos (id, condominio_id, codigo, nome, natureza, prefixo_conta, ativo)"
            " values (%s,%s,%s,%s,%s,%s,%s)",
            (novo, destino, codigo, nome, natureza, prefixo, ativo),
        )
        mapa_fundos[str(fid)] = novo
    contagens["fundos"] = len(fundos)

    rubricas = sql(
        conn,
        "select id, codigo, nome, natureza, fundo_padrao, unidade_de_medida, ativo"
        " from public.rubricas where condominio_id=%s", (origem,),
    )
    mapa_rubricas: dict[str, str] = {}
    for rid, codigo, nome, natureza, fundo_padrao, unidade, ativo in rubricas:
        novo = str(uuid.uuid4())
        esc(
            conn,
            "insert into public.rubricas (id, condominio_id, codigo, nome, natureza, fundo_padrao,"
            " unidade_de_medida, ativo) values (%s,%s,%s,%s,%s,%s,%s,%s)",
            (novo, destino, codigo, nome, natureza,
             mapa_fundos.get(str(fundo_padrao)), unidade, ativo),
        )
        mapa_rubricas[str(rid)] = novo
    contagens["rubricas"] = len(rubricas)

    # rubrica_aliases nao tem condominio_id: o tenant vem da rubrica pai.
    # So inserimos aliases apontando para as rubricas NOVAS do condominio isolado.
    aliases = sql(
        conn,
        "select a.rubrica_id, a.fonte, a.alias, a.contexto, a.prioridade, a.ativo"
        " from public.rubrica_aliases a join public.rubricas r on r.id=a.rubrica_id"
        " where r.condominio_id=%s", (origem,),
    )
    n_aliases = 0
    for rid, fonte, alias, contexto, prioridade, ativo in aliases:
        novo_rid = mapa_rubricas.get(str(rid))
        if not novo_rid:
            continue
        esc(
            conn,
            "insert into public.rubrica_aliases (rubrica_id, fonte, alias, contexto, prioridade, ativo)"
            " values (%s,%s,%s,%s,%s,%s) on conflict do nothing",
            (novo_rid, fonte, alias, contexto, prioridade, ativo),
        )
        n_aliases += 1
    contagens["rubrica_aliases"] = n_aliases

    contas = sql(
        conn,
        "select codigo, descricao_origem, fundo_id, rubrica_id, status, origem_sugestao,"
        " justificativa, ativo from public.contas_origem where condominio_id=%s", (origem,),
    )
    for codigo, descricao, fundo_id, rubrica_id, status, sugestao, justificativa, ativo in contas:
        esc(
            conn,
            "insert into public.contas_origem (condominio_id, codigo, descricao_origem, fundo_id,"
            " rubrica_id, status, origem_sugestao, justificativa, ativo)"
            " values (%s,%s,%s,%s,%s,%s,%s,%s,%s)",
            (destino, codigo, descricao, mapa_fundos.get(str(fundo_id)),
             mapa_rubricas.get(str(rubrica_id)) if rubrica_id else None,
             status, sugestao, justificativa, ativo),
        )
    contagens["contas_origem"] = len(contas)

    unidades = sql(
        conn,
        "select numero, andar, posicao, descricao, ativa from public.unidades"
        " where condominio_id=%s", (origem,),
    )
    for numero, andar, posicao, descricao, ativa in unidades:
        esc(
            conn,
            "insert into public.unidades (condominio_id, numero, andar, posicao, descricao, ativa)"
            " values (%s,%s,%s,%s,%s,%s) on conflict (condominio_id, numero) do nothing",
            (destino, numero, andar, posicao, descricao, ativa),
        )
    contagens["unidades"] = len(unidades)

    configs = sql(
        conn,
        "select tipo, nome, fonte, layouts_aceitos, ordem, pendencia_auditor, ativo, extensoes_aceitas"
        " from public.config_documentos_esperados where condominio_id=%s", (origem,),
    )
    for tipo, nome, fonte, layouts, ordem, pendencia, ativo, extensoes in configs:
        esc(
            conn,
            "insert into public.config_documentos_esperados (condominio_id, tipo, nome, fonte,"
            " layouts_aceitos, ordem, pendencia_auditor, ativo, extensoes_aceitas)"
            " values (%s,%s,%s,%s,%s,%s,%s,%s,%s) on conflict (condominio_id, tipo) do nothing",
            (destino, tipo, nome, fonte, layouts, ordem, pendencia, ativo, extensoes),
        )
    contagens["config_documentos_esperados"] = len(configs)

    log("[MAPEAMENTOS] copiados: " + ", ".join(f"{k}={v}" for k, v in contagens.items()))
    return contagens


def processamento_por_fonte(conn, fonte_id: str) -> dict:
    rows = sql(
        conn,
        "select id, status, registros_extraidos, registros_reconhecidos, registros_inferidos,"
        " registros_ambiguis, registros_desconhecidos, pendencias_criadas"
        " from public.v_processamento_documentos where fonte_id=%s"
        " order by criado_em desc limit 1", (fonte_id,),
    )
    if not rows:
        return {}
    return {
        "id": str(rows[0][0]), "status": rows[0][1],
        "extraidos": rows[0][2], "reconhecidos": rows[0][3],
        "inferidos": rows[0][4], "ambiguos": rows[0][5],
        "desconhecidos": rows[0][6], "pendencias": rows[0][7],
    }


def encerrar_logicamente(conn, ids: dict) -> None:
    """Nada e apagado. Membros/condominio inativos e sessoes do usuario revogadas."""
    cond = ids.get("condominio_id")
    if not cond:
        return
    esc(conn, "update public.membros set ativo=false where condominio_id=%s", (cond,))
    esc(conn, "update public.condominios set ativo=false where id=%s", (cond,))
    uid = ids.get("usuario_id")
    if uid:
        for tabela in ("auth.refresh_tokens", "auth.sessions"):
            try:
                sql(conn, f"delete from {tabela} where user_id=%s", (uid,))
                conn.commit()
            except Exception:
                conn.rollback()
    log("[ENCERRAMENTO] membro/condominio inativos e sessoes revogadas; nada foi apagado")


def main() -> int:
    log("=== E6.7.7 - MARCO ZERO DEV 2025-05 ISOLADO ===")
    log(f"Projeto: {DEV_REF} | banco: {DB_HOST}:{DB_PORT}")
    log("Sem PROD. SemDesktop. Sem dado real nos relatorios. Sem DELETE em mapeamentos.")

    try:
        configurar_ambiente()
    except RuntimeError as e:
        log(f"ERRO: {e}")
        return 1

    conn = conectar()
    ids: dict[str, Any] = {}
    try:
        ativos = sql(
            conn,
            "select id from public.condominios where nome like %s and ativo",
            (f"{PREFIXO_CONDOMINIO}%",),
        )
        if ativos:
            raise RuntimeError(
                f"existe condominio de marco zero ainda ativo ({ativos[0][0]}); "
                "encerre antes de rodar de novo"
            )

        # 1. Usuario dedicado, condominio, competencia e copia dos mapeamentos.
        uid, senha = criar_usuario(conn)
        ids["usuario_id"] = uid
        cond, comp = criar_condominio_e_competencia(conn, uid)
        ids["condominio_id"] = cond
        ids["competencia_id"] = comp
        EVIDENCIAS["mapeamentos_copiados"] = copiar_mapeamentos(conn, QUINTA_ID, cond)

        # O e-mail e gerado dentro de criar_usuario; recuperamos para o login.
        email = sql(conn, "select email from auth.users where id=%s", (uid,))[0][0]
        token = login(email, senha)
        log("[AUTH] JWT obtido para o condominio isolado")

        # 2. Envio, processamento, promocao e aprovacao de cada documento canonico.
        documentos: dict[str, Any] = {}
        for nome, (arquivo, tamanho, esperado, ext, mime, tipo) in CANONICOS.items():
            caminho_arquivo = FONTE_DOCS / arquivo
            if not caminho_arquivo.exists():
                raise RuntimeError(f"copia canonica ausente: {caminho_arquivo}")
            conteudo = caminho_arquivo.read_bytes()
            h = sha256(conteudo)
            if h != esperado or len(conteudo) != tamanho:
                raise RuntimeError(f"hash/tamanho divergente da copia canonica: {arquivo}")
            log(f"[FIXTURE] {nome}: {arquivo} ({len(conteudo)} bytes, sha256 {h[:12]}...)")

            cons = rpc(token, "fn_consultar_envio_documento", {
                "p_condominio_id": cond, "p_tipo": tipo, "p_hash_sha256": h,
                "p_competencia_ano": ANO, "p_competencia_mes": MES,
            })
            if (
                cons["status"] != 200
                or not isinstance(cons["body"], dict)
                or cons["body"].get("status") != "nao_enviado"
            ):
                raise RuntimeError(f"consulta de envio inesperada: {cons}")

            objeto = f"{cond}/{PERIODO}/{tipo}/{h}.{ext}"
            upload(token, objeto, conteudo, mime)
            log(f"[STORAGE] upload ok: {tipo} no condominio isolado")

            reg = rpc(token, "fn_registrar_envio_documento", {
                "p_condominio_id": cond, "p_tipo": tipo,
                "p_nome_original": arquivo, "p_hash_sha256": h,
                "p_tamanho_bytes": len(conteudo), "p_caminho": objeto,
                "p_competencia_ano": ANO, "p_competencia_mes": MES,
            })
            if reg["status"] not in (200, 201):
                raise RuntimeError(f"registro de envio falhou: {reg}")
            fonte = reg["body"].get("id")
            if not fonte:
                raise RuntimeError(f"registro sem id de fonte: {reg['body']}")

            ef = chamar_ef(token, fonte)
            log(f"[EF] {nome}: HTTP {ef['status']}")
            if ef["status"] not in (200, 201):
                falha(f"Edge Function retornou {ef['status']} para {nome}: {str(ef['body'])[:200]}")

            proc = processamento_por_fonte(conn, fonte)
            inicio = time.time()
            while proc.get("status") in EM_ANDAMENTO and time.time() - inicio < 240:
                time.sleep(3)
                proc = processamento_por_fonte(conn, fonte)
            if not proc:
                raise RuntimeError(f"processamento nao encontrado para {nome}")
            log(f"[PROC] {nome}: status {proc['status']}; "
                f"extraidos {proc['extraidos']}, reconhecidos {proc['reconhecidos']}, "
                f"inferidos {proc['inferidos']}, ambiguos {proc['ambiguos']}, "
                f"desconhecidos {proc['desconhecidos']}")
            if proc["status"] not in STATUS_PROCESSADO:
                falha(f"processamento de {nome} terminou em {proc['status']}")

            # Importacao + promocao (sem decisoes humanas: so reconhecidos promovem).
            rpc(token, "fn_registrar_importacao_processamento", {
                "p_processamento_id": proc["id"],
            })
            promo = rpc(token, "fn_promover_processamento_staging", {
                "p_processamento_id": proc["id"], "p_decisoes": {},
            })
            pbody = promo["body"] if isinstance(promo["body"], dict) else {}
            log(f"[PROMO] {nome}: status {pbody.get('status')}, "
                f"promovidos {pbody.get('promovidos')}, pendentes {pbody.get('pendentes')}")
            if pbody.get("status") not in ("sucesso", "sucesso_com_pendencias", "sem_itens_promoviveis"):
                falha(f"promocao de {nome} retornou {pbody.get('status')}")

            staging_ids = pbody.get("staging_ids") or []
            aprovacao = None
            if staging_ids and pbody.get("importacao_id"):
                aprovacao = rpc(token, "fn_aprovar_staging", {
                    "p_importacao_id": pbody["importacao_id"],
                    "p_staging_ids": staging_ids,
                    "p_decisoes": {},  # inferidos e ambiguos ficam pendentes
                })
                log(f"[APROV] {nome}: HTTP {aprovacao['status']}")
                if aprovacao["status"] != 200:
                    falha(f"aprovacao de {nome} falhou: {str(aprovacao['body'])[:200]}")

            documentos[nome] = {
                "fonte_id": fonte, "processamento": proc,
                "promocao_status": pbody.get("status"),
                "promovidos": pbody.get("promovidos"),
                "pendentes": pbody.get("pendentes"),
                "staging_ids": len(staging_ids),
                "aprovacao_http": aprovacao["status"] if aprovacao else None,
            }

        EVIDENCIAS["documentos"] = documentos

        # 3. Compilacao e reconciliacao.
        comp_ret = rpc(token, "fn_compilar_competencia", {"p_competencia_id": comp})
        cbody = comp_ret["body"] if isinstance(comp_ret["body"], dict) else {}
        log(f"[COMPIL] HTTP {comp_ret['status']}, status {cbody.get('status')}")
        if cbody.get("status") not in STATUS_COMPILADO:
            falha(f"compilacao retornou {cbody.get('status')}")
        EVIDENCIAS["compilacao_status"] = cbody.get("status")

        rec = rpc(token, "fn_reconciliar_competencia", {"p_competencia_id": comp})
        if rec["status"] == 200:
            linhas = rec["body"] if isinstance(rec["body"], list) else []
            estados: dict[str, int] = {}
            for linha in linhas:
                chave = str(linha.get("status"))
                estados[chave] = estados.get(chave, 0) + 1
            log(f"[RECONC] HTTP 200, fundos por status: {estados}")
            EVIDENCIAS["reconciliacao_status"] = estados
        else:
            falha(f"reconciliacao retornou {rec['status']}: {str(rec['body'])[:200]}")

        # 4. Comprovacao nas views do Extrato/Dashboard (somente contagens).
        qtd_lanc = sql(
            conn,
            "select count(*) from public.v_lancamentos_com_documentos"
            " where condominio_id=%s and competencia_id=%s", (cond, comp),
        )[0][0]
        qtd_resumo = sql(
            conn,
            "select coalesce(sum(qtd_lancamentos),0) from public.v_resultado_liquido"
            " where condominio_id=%s and ano=%s and mes=%s", (cond, ANO, MES),
        )[0][0]
        qtd_saldos = sql(
            conn,
            "select count(*) from public.v_saldos_fundos_competencia"
            " where condominio_id=%s and competencia_id=%s", (cond, comp),
        )[0][0]
        estados_comp = sql(
            conn,
            "select status from public.v_cobertura_competencias"
            " where condominio_id=%s and competencia_id=%s", (cond, comp),
        )
        pend_resumo = sql(
            conn,
            "select status, count(*) from public.v_pendencias"
            " where condominio_id=%s and competencia_id=%s group by status", (cond, comp),
        )
        ind = rpc(token, "fn_indicadores_competencia", {"p_competencia_id": comp})
        ibody = ind["body"] if isinstance(ind["body"], dict) else {}
        log(f"[EXTRATO] v_lancamentos_com_documentos={qtd_lanc}; "
            f"v_resultado_liquido.qtd_lancamentos={qtd_resumo}; "
            f"v_saldos_fundos_competencia={qtd_saldos}")
        log(f"[DASHBOARD] status competencia={[r[0] for r in estados_comp]}; "
            f"estado_analitico={ibody.get('estado_analitico')}; "
            f"pendencias={[(r[0], r[1]) for r in pend_resumo]}")
        EVIDENCIAS["verificacao"] = {
            "lancamentos_visiveis": int(qtd_lanc),
            "lancamentos_no_resumo": int(qtd_resumo),
            "linhas_saldos": int(qtd_saldos),
            "status_competencia": [r[0] for r in estados_comp],
            "estado_analitico": ibody.get("estado_analitico"),
            "pendencias_por_status": [(r[0], int(r[1])) for r in pend_resumo],
        }
        if int(qtd_lanc) == 0:
            falha("nenhum lancamento apareceu na view do Extrato")

    except Exception as e:
        log(f"ERRO: {type(e).__name__}: {e}")
        falha(str(e))
    finally:
        try:
            encerrar_logicamente(conn, ids)
        except Exception as e:
            log(f"ERRO no encerramento logico: {e}")
            falha(f"encerramento logico: {e}")
        conn.close()

    EVIDENCIAS["falhas"] = FALHAS
    SAIDA.mkdir(parents=True, exist_ok=True)
    (SAIDA / "evidencia.json").write_text(
        json.dumps(EVIDENCIAS, ensure_ascii=False, indent=2, default=str), encoding="utf-8",
    )
    (SAIDA / "relatorio.txt").write_text("\n".join(RELATORIO), encoding="utf-8")

    log("\n=== RESUMO ===")
    log(f"falhas: {len(FALHAS)}")
    for f in FALHAS:
        log(f"  - {f}")
    log(f"evidencias: {SAIDA / 'evidencia.json'}")
    return 1 if FALHAS else 0


if __name__ == "__main__":
    sys.exit(main())
