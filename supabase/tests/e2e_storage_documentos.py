"""
Teste de ponta a ponta do bucket `documentos` (ETAPA F2) contra a API
REST/Storage do Supabase local.

Cobre, com HTTP de verdade (token real), a regra decidida:

  * o AUDITOR do condominio grava no PROPRIO condominio            -> 2xx
  * reenvio do MESMO caminho (x-upsert: false)                     -> recusado
    (o objeto NAO e' sobrescrito; o front trata "ja existe" como sucesso)
  * o LEITOR NAO grava                                             -> 400/403
  * o AUDITOR NAO grava em outro condominio                        -> 400/403
  * o LEITOR NAO cria URL assinada                                 -> 400/403
  * o AUDITOR cria URL assinada curta, e ela funciona sem token    -> 200
  * anon NAO baixa                                                 -> 400/403/404
  * UPDATE/DELETE pelo API publico nao existem (sem policy)        -> 400/403/404
  * o bucket e' privado (public = false); nada vaza para anon      -> medido

A `service_role` (quando disponivel) so e' usada para o CLEANUP no fim.
"""
import json
import os
import subprocess
import sys
import urllib.error
import urllib.request

sys.stdout.reconfigure(encoding="utf-8")

API = "http://127.0.0.1:54321"
AUTH = f"{API}/auth/v1"
STORAGE = f"{API}/storage/v1"
BUCKET = "documentos"

COND_A = "11111111-1111-1111-1111-111111111111"
COND_B = "99999999-9999-9999-9999-999999999999"
SENHA = "teste12345"

HASH_TESTE = "a" * 64
CAMINHO = f"{COND_A}/2030-05/balancete/{HASH_TESTE}.pdf"
CAMINHO_ALHEIO = f"{COND_B}/2030-05/balancete/{HASH_TESTE}.pdf"

resultados = []
contador = [0]

CONTEUDO_A = b"%PDF-1.4 fase f2\n"
CONTEUDO_B = b"%PDF-1.4 SUBSTITUIDO\n"


def registrar(ok, nome, detalhe=""):
    contador[0] += 1
    marca = "ok  " if ok else "NOT OK"
    print(f" {marca} {contador[0]:>2}. {nome}")
    if detalhe:
        print(f"          {detalhe}")
    resultados.append((ok, nome, detalhe))


def req(metodo, url, dados=None, token=None, anon_key=None,
        headers_extra=None, binario=False):
    h = {}
    if not binario and dados is not None:
        h["Content-Type"] = "application/json"
    if token:
        h["Authorization"] = f"Bearer {token}"
    if anon_key:
        h["apikey"] = anon_key
    if headers_extra:
        h.update(headers_extra)
    corpo = dados if (dados is not None and binario) else (
        json.dumps(dados).encode("utf-8") if dados is not None else None
    )
    r = urllib.request.Request(url, data=corpo, headers=h, method=metodo)
    try:
        with urllib.request.urlopen(r, timeout=30) as resp:
            return resp.status, resp.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode("utf-8", "replace")
    except Exception as e:  # rede fora do ar conta como falha, nunca como recusa
        return 0, str(e)


def login(email):
    st, corpo = req("POST", f"{AUTH}/token?grant_type=password",
                    {"email": email, "password": SENHA})
    if st != 200:
        raise RuntimeError(f"login falhou para {email}: {st} {corpo[:200]}")
    d = json.loads(corpo)
    return d["access_token"], d["user"]["id"]


def _status_env():
    """Roda `supabase status -o env` no PowerShell (o CLI local e um shim .ps1
    do npm — sem o PowerShell o Python nao o resolve)."""
    for cmd in (["powershell", "-NoProfile", "-Command", "supabase status -o env"],
                ["supabase", "status", "-o", "env"]):
        try:
            out = subprocess.run(cmd, capture_output=True, text=True,
                                 timeout=90)
            texto = (out.stdout or "") + "\n" + (out.stderr or "")
            d = {}
            for linha in texto.splitlines():
                if "=" in linha:
                    k, v = linha.split("=", 1)
                    d[k.strip()] = v.strip().strip('"')
            if d:
                return d
        except Exception:
            continue
    return {}


def obter_anon_key():
    k = os.environ.get("SUPABASE_ANON_KEY")
    if k:
        return k, "env"
    d = _status_env()
    if d.get("ANON_KEY"):
        return d["ANON_KEY"], "cli"
    # ultimo recurso (mesma chave anon do ambiente local)
    try:
        with open(os.path.join(os.path.dirname(__file__),
                               "..", "..", "front", ".env.local"),
                  "r", encoding="utf-8", errors="ignore") as f:
            for linha in f:
                if linha.startswith("VITE_SUPABASE_ANON_KEY="):
                    k = linha.split("=", 1)[1].strip()
                    if k:
                        return k, "front/.env.local"
    except OSError:
        pass
    return None, ""


def obter_service_key():
    for nome in ("SUPABASE_SERVICE_ROLE_KEY", "SERVICE_ROLE_KEY"):
        k = os.environ.get(nome)
        if k:
            return k, f"env:{nome}"
    d = _status_env()
    for nome in ("SERVICE_ROLE_KEY", "SUPABASE_SERVICE_ROLE_KEY"):
        if d.get(nome):
            return d[nome], "cli"
    return None, ""


def upload(token, caminho, conteudo=CONTEUDO_A, upsert="false"):
    return req("POST", f"{STORAGE}/object/{BUCKET}/{caminho}", conteudo,
               token=token, binario=True,
               headers_extra={"Content-Type": "application/pdf",
                              "x-upsert": upsert})


def baixar(token, caminho, anon_key=None):
    return req("GET", f"{STORAGE}/object/{BUCKET}/{caminho}",
               token=token, anon_key=anon_key, binario=True)


def baixar_publico(caminho):
    return req("GET", f"{STORAGE}/object/public/{BUCKET}/{caminho}")


def url_assinada(token, caminho, segundos=60):
    return req("POST", f"{STORAGE}/object/sign/{BUCKET}/{caminho}",
               {"expiresIn": segundos}, token=token)


def baixar_assinado(url):
    # A signedURL da storage-api e relativa ao root da API de storage
    # (/storage/v1), nao ao root do servidor.
    return req("GET", f"{STORAGE}{url}")


def substituir(token, caminho, conteudo=CONTEUDO_B):
    return req("PUT", f"{STORAGE}/object/{BUCKET}/{caminho}", conteudo,
               token=token, binario=True,
               headers_extra={"Content-Type": "application/pdf",
                              "x-upsert": "true"})


def apagar_service(caminho, service_key):
    return req("DELETE", f"{STORAGE}/object/{BUCKET}/{caminho}",
               token=service_key, anon_key=service_key)


def main():
    print("=" * 78)
    print("TESTE DE STORAGE (ETAPA F2) - bucket documentos, API real")
    print("=" * 78)

    token_auditor, _ = login("auditor@condA.test")
    token_leitor, _ = login("leitor@condA.test")
    print("\n[login] auditor e leitor autenticados")

    anon_key, origem = obter_anon_key()
    if anon_key:
        print(f"[setup] anon key obtida ({origem})")
    else:
        print("[setup] anon key NAO obtida - cenarios de anon falham")

    service_key, origem_service = obter_service_key()
    if service_key:
        print(f"[setup] service_role obtida ({origem_service}) - pre-limpeza e cleanup")
        st, _ = apagar_service(CAMINHO, service_key)
        print(f"[setup] pre-limpeza do objeto de teste (HTTP {st})"
              )

    # ------------------------------------------------------------------
    print("\n[1] auditor envia objeto pelo caminho {cond}/{AAAA-MM}/{tipo}/{sha256}.{ext}")
    st, corpo = upload(token_auditor, CAMINHO)
    registrar(st in (200, 201),
              "auditor: upload no proprio condominio",
              f"HTTP {st} {corpo[:140]}")

    # ------------------------------------------------------------------
    print("\n[2] reenvio do MESMO caminho (x-upsert: false) - NAO pode sobrescrever")
    st, corpo = upload(token_auditor, CAMINHO, CONTEUDO_B, upsert="false")
    # a recusa pode vir como 400/403/409; o INVARIANTE e o conteudo intacto
    if st in (400, 403, 409):
        st2, corpo2 = baixar(token_auditor, CAMINHO)
        intacto = st2 == 200 and "fase f2" in corpo2
        registrar(intacto, "reenvio recusado e o objeto original continua intacto",
                  f"HTTP upload {st} | download {st2}")
    else:
        registrar(False, "reenvio do mesmo caminho recusado",
                  f"HTTP {st} (era 400/403/409 esperado) {corpo[:140]}")

    # ------------------------------------------------------------------
    print("\n[3] leitor tenta gravar no bucket")
    st, corpo = upload(token_leitor, f"{COND_A}/2030-05/balancete/{'b' * 64}.pdf")
    registrar(st in (400, 403),
              "leitor: INSERT recusado (HTTP 400/403)",
              f"HTTP {st} {corpo[:140]}")

    # ------------------------------------------------------------------
    print("\n[4] auditor tenta gravar em OUTRO condominio (caminho alheio)")
    st, corpo = upload(token_auditor, CAMINHO_ALHEIO)
    registrar(st in (400, 403),
              "auditor: escrita no caminho alheio recusada (HTTP 400/403)",
              f"HTTP {st} {corpo[:140]}")

    # ------------------------------------------------------------------
    print("\n[5] leitor tenta criar URL assinada")
    st, corpo = url_assinada(token_leitor, CAMINHO, 60)
    registrar(st in (400, 403, 404),
              "leitor: URL assinada recusada (403/404)",
              f"HTTP {st} {corpo[:140]}")

    # ------------------------------------------------------------------
    print("\n[6] auditor cria URL assinada curta e ela funciona sem token")
    st, corpo = url_assinada(token_auditor, CAMINHO, 60)
    if st == 200:
        try:
            dados = json.loads(corpo)
            url = dados.get("signedURL") or dados.get("signedUrl")
        except Exception:
            url = None
        if url:
            st2, corpo2 = baixar_assinado(url)
            registrar(st2 == 200 and ("fase f2" in corpo2),
                      "URL assinada curta: download devolve o conteudo",
                      f"HTTP {st2} {len(corpo2)} bytes")
        else:
            registrar(False, "URL assinada do auditor",
                      f"resposta sem signedURL: {corpo[:140]}")
    else:
        registrar(False, "URL assinada do auditor",
                  f"HTTP {st} {corpo[:140]}")

    # ------------------------------------------------------------------
    print("\n[7] anon tenta baixar o objeto")
    st, corpo = baixar_publico(CAMINHO)
    registrar(st in (400, 401, 403, 404),
              "anon: download e recusado (o bucket e privado)",
              f"HTTP {st} {corpo[:140]}")

    # ------------------------------------------------------------------
    print("\n[8] UPDATE pela API publica nao existe (sem policy de update)")
    st, corpo = substituir(token_auditor, CAMINHO)
    registrar(st in (400, 403, 404, 405),
              "auditor: substituicao de objeto e recusada (HTTP 4xx)",
              f"HTTP {st} {corpo[:140]}")

    # ------------------------------------------------------------------
    print("\n[9] DELETE pela API publica nao existe (sem policy de delete)")
    st, corpo = req("DELETE", f"{STORAGE}/object/{BUCKET}/{CAMINHO}",
                    token=token_auditor)
    registrar(st in (400, 403, 404, 405),
              "auditor: remocao de objeto e recusada (HTTP 4xx)",
              f"HTTP {st} {corpo[:140]}")

    # ------------------------------------------------------------------
    print("\n[10] anon com token de outro usuario NAO ve lista de inclui/bucket")
    if anon_key:
        st, corpo = req("POST", f"{STORAGE}/object/list/{BUCKET}",
                        {"prefix": COND_A}, anon_key=anon_key)
        vazio = st not in (200,)
        if st == 200:
            try:
                vazio = len(json.loads(corpo)) == 0
            except Exception:
                vazio = False
        registrar(vazio, "anon: listagem nao expoe objetos",
                  f"HTTP {st} {corpo[:140]}")
    else:
        registrar(False, "anon: listagem nao expoe objetos",
                  "anon key indisponivel - cenario nao executavel")

    # ------------------------------------------------------------------
    print("\n[11] cleanup (service_role, quando disponivel)")
    if service_key:
        st, _ = apagar_service(CAMINHO, service_key)
        registrar(st in (200, 204), "cleanup: objeto de teste removido",
                  f"HTTP {st}")
        st, _ = apagar_service(CAMINHO_ALHEIO, service_key)
        registrar(st in (200, 204, 400, 404),
                  "cleanup: alheio removido (ou nunca existiu)",
                  f"HTTP {st}")
    else:
        registrar(True, "cleanup: service_role indisponivel (objetos de teste permanecem no bucket local)",
                  "")

    # ------------------------------------------------------------------
    ok = sum(1 for r in resultados if r[0] is True)
    falhas = sum(1 for r in resultados if r[0] is False)
    print()
    print(f"verificacoes: {ok} ok, {falhas} falha(s)")
    if falhas:
        print("RESULTADO: FALHA")
        return 1
    print("RESULTADO: OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
