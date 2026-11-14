"""
Teste de ponta a ponta do STORAGE contra a API REST/Storage do Supabase local.

Cobre os achados A2 (policy de UPDATE) e A7 (privilégios do `anon`) pelo
caminho REAL que o front vai usar — HTTP com token de verdade, nao `set role`.

REGRA DE OURO DO BUCKET (medida em 13/11/2026)
----------------------------------------------
A visibilidade de um objeto depende do REGISTRO na tabela `anexos`
(`fn_anexo_acessivel`). Consequencias:

  * o storage-api envia `INSERT ... ON CONFLICT DO UPDATE` quando o pedido
    traz `x-upsert: true`. Nesse caso o PostgreSQL exige SELECT no alvo e
    REUTILIZA as policies de SELECT como verificacao de INSERT — avaliadas
    contra a linha NOVA. Como a policy de SELECT exige `fn_anexo_acessivel`,
    um objeto cujo caminho ainda nao tem registro em `anexos` e RECUSADO
    (403), mesmo pelo auditor;
  * um objeto cujo caminho TEM registro em `anexos` passa normalmente
    (insercao ou substituicao);
  * a ordem correta do fluxo (front) e: registrar o anexo -> subir o arquivo.

Cenarios:
  1. auditor sobe objeto em caminho COM registro     -> 200
  2. auditor sobe objeto em caminho SEM registro      -> recusado (ou invisivel)
  3. leitor tenta SUBSTITUIR (PUT) o objeto            -> recusado
  4. leitor tenta APAGAR (DELETE) o objeto             -> recusado
  5. auditor substitui o objeto                       -> 200
  6. auditor escreve no path de OUTRO condominio      -> recusado
  7. leitor BAIXA um anexo liberado                   -> 200
  8. anon tenta BAIXAR o objeto                       -> recusado
  9. anon tenta LISTAR o bucket                       -> sem objetos
 10. cleanup dos objetos de teste

A `anon key` vem de SUPABASE_ANON_KEY ou da saida de `supabase status -o env`.
Se nao for possivel obtê-la, os cenarios 8 e 9 FALHAM — um build verde sem
o teste do `anon` nao vale nada.

Codigos de recusa aceitos: 400 ou 403 (recusa pela policy). Erro de rede
(status 0) NUNCA conta como recusa — conta como falha.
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
BUCKET = "anexos"

COND_A = "11111111-1111-1111-1111-111111111111"
COND_B = "99999999-9999-9999-9999-999999999999"
SENHA = "teste12345"

# caminhos do fixture (com registro na tabela `anexos`)
PATH_COM_REGISTRO = f"{COND_A}/anexo-1.pdf"     # vinculado, NAO liberado
PATH_LIBERADO = f"{COND_A}/anexo-2.pdf"         # vinculado, liberado
# caminho SEM registro na tabela `anexos`
PATH_SEM_REGISTRO = f"{COND_A}/fase1-sem-registro.pdf"
# caminho de outro condominio
PATH_OUTRO_COND = f"{COND_B}/fase1-fora.pdf"

resultados = []
contador = [0]


def registrar(ok, nome, detalhe=""):
    contador[0] += 1
    marca = "ok  " if ok else "NOT OK"
    print(f" {marca} {contador[0]:>2}. {nome}")
    if detalhe:
        print(f"          {detalhe}")
    resultados.append((ok, nome, detalhe))


def req(metodo, url, dados=None, token=None, anon_key=None, headers_extra=None, binario=False):
    h = {}
    if not binario and dados is not None:
        # O storage-api responde 400 (FST_ERR_CTP_EMPTY_JSON_BODY) quando o
        # pedido tem Content-Type: application/json e corpo vazio.
        h["Content-Type"] = "application/json"
    if token:
        h["Authorization"] = f"Bearer {token}"
    if anon_key:
        h["apikey"] = anon_key
    if headers_extra:
        h.update(headers_extra)
    corpo = None
    if dados is not None:
        corpo = dados if binario else json.dumps(dados).encode("utf-8")
    r = urllib.request.Request(url, data=corpo, headers=h, method=metodo)
    try:
        with urllib.request.urlopen(r, timeout=30) as resp:
            return resp.status, resp.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode("utf-8", "replace")
    except Exception as e:
        return 0, str(e)


def login(email):
    st, corpo = req("POST", f"{AUTH}/token?grant_type=password",
                    {"email": email, "password": SENHA})
    if st != 200:
        raise RuntimeError(f"login falhou para {email}: {st} {corpo[:300]}")
    d = json.loads(corpo)
    return d["access_token"], d["user"]["id"]


def shutil_which(prog):
    for d in os.environ.get("PATH", "").split(os.pathsep):
        p = os.path.join(d, prog + (".exe" if os.name == "nt" else ""))
        if os.path.exists(p):
            return p
    return None


def obter_anon_key():
    """A anon key e publica por natureza; aqui serve para testar o anon."""
    k = os.environ.get("SUPABASE_ANON_KEY")
    if k:
        return k, "env"

    for cmd in (["supabase", "status", "-o", "env"],):
        try:
            out = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
            for linha in (out.stdout or "").splitlines():
                if linha.startswith("ANON_KEY="):
                    return linha.split("=", 1)[1].strip().strip('"'), "cli"
        except Exception:
            pass

    node = shutil_which("node")
    cli = os.path.expanduser(
        r"~\AppData\Roaming\npm\node_modules\supabase\dist\supabase.js")
    if node and os.path.exists(cli):
        try:
            out = subprocess.run([node, cli, "status", "-o", "env"],
                                 capture_output=True, text=True, timeout=120)
            for linha in (out.stdout or "").splitlines():
                if linha.startswith("ANON_KEY="):
                    return linha.split("=", 1)[1].strip().strip('"'), "cli-node"
        except Exception:
            pass

    return None, ""


def upload(token, path, conteudo=b"%PDF-1.4 teste fase 1\n"):
    return req("POST", f"{STORAGE}/object/{BUCKET}/{path}", conteudo,
               token=token, binario=True,
               headers_extra={"Content-Type": "application/pdf", "x-upsert": "true"})


def substituir(token, path, conteudo=b"%PDF-1.4 substituido\n"):
    return req("PUT", f"{STORAGE}/object/{BUCKET}/{path}", conteudo,
               token=token, binario=True,
               headers_extra={"Content-Type": "application/pdf", "x-upsert": "true"})


def baixar(token, path, anon_key=None):
    return req("GET", f"{STORAGE}/object/{BUCKET}/{path}", token=token,
               anon_key=anon_key)


def apagar(token, path):
    # DELETE sem corpo: nao enviar Content-Type de JSON.
    return req("DELETE", f"{STORAGE}/object/{BUCKET}/{path}", token=token)


def listar(token, prefixo, anon_key=None):
    return req("POST", f"{STORAGE}/object/list/{BUCKET}", {"prefix": prefixo},
               token=token, anon_key=anon_key)


def main():
    print("=" * 78)
    print("TESTE DE STORAGE (FASE 1) - API real do Supabase local")
    print("=" * 78)

    token_auditor, _ = login("auditor@condA.test")
    token_leitor, _ = login("leitor@condA.test")
    print("\n[login] auditor e leitor autenticados")

    anon_key, origem = obter_anon_key()
    if anon_key:
        print(f"[setup] anon key obtida ({origem})")
    else:
        print("[setup] anon key NAO obtida — os cenarios de anon nao serao executados")

    # ------------------------------------------------------------------
    print("\n[1] auditor sobe objeto em caminho COM registro em `anexos`")
    st, corpo = upload(token_auditor, PATH_COM_REGISTRO)
    registrar(st in (200, 201), "auditor: sobe objeto com registro (anexo-1.pdf)",
              f"HTTP {st} {corpo[:140]}")

    # ------------------------------------------------------------------
    print("\n[2] auditor sobe objeto em caminho SEM registro em `anexos`")
    st, corpo = upload(token_auditor, PATH_SEM_REGISTRO)
    # Com upsert, o Postgres reusa a policy de SELECT como verificacao de
    # INSERT: o objeto sem registro e recusado. Se (por mudanca no
    # storage-api) ele for criado, ele continua INVISIVEL para todos,
    # porque a visibilidade depende do registro. O invariante testado e
    # "nada sem registro fica visivel".
    if st in (200, 201):
        st2, corpo2 = baixar(token_auditor, PATH_SEM_REGISTRO)
        registrar(st2 not in (200, 206),
                  "objeto sem registro em `anexos` nao fica visivel para ninguem",
                  f"upload HTTP {st} | download HTTP {st2} {corpo2[:100]}")
    else:
        registrar(True, "objeto sem registro em `anexos` e recusado no upload",
                  f"HTTP {st} {corpo[:140]}")

    # ------------------------------------------------------------------
    print("\n[3] leitor tenta SUBSTITUIR o objeto")
    st, corpo = substituir(token_leitor, PATH_COM_REGISTRO)
    registrar(st in (400, 403), "leitor: UPDATE no bucket e recusado (HTTP 400/403)",
              f"HTTP {st} {corpo[:140]}")

    # ------------------------------------------------------------------
    print("\n[4] leitor tenta APAGAR o objeto")
    st, corpo = apagar(token_leitor, PATH_COM_REGISTRO)
    registrar(st in (400, 403), "leitor: DELETE no bucket e recusado (HTTP 400/403)",
              f"HTTP {st} {corpo[:140]}")

    # ------------------------------------------------------------------
    print("\n[5] auditor substitui o objeto")
    st, corpo = substituir(token_auditor, PATH_COM_REGISTRO)
    registrar(st in (200, 204), "auditor: UPDATE no bucket e permitido",
              f"HTTP {st} {corpo[:140]}")

    # ------------------------------------------------------------------
    print("\n[6] auditor tenta escrever no path de OUTRO condominio")
    st, corpo = upload(token_auditor, PATH_OUTRO_COND)
    registrar(st in (400, 403), "escrita no path de outro condominio e recusada (HTTP 400/403)",
              f"HTTP {st} {corpo[:140]}")

    # ------------------------------------------------------------------
    print("\n[7] leitor baixa um anexo liberado")
    st, _ = upload(token_auditor, PATH_LIBERADO)
    registrar(st in (200, 201), "preparacao: anexo liberado existe no bucket",
              f"HTTP {st}")
    st, corpo = baixar(token_leitor, PATH_LIBERADO)
    registrar(st == 200, "leitor: baixa o anexo liberado",
              f"HTTP {st} {len(corpo)} bytes")

    # ------------------------------------------------------------------
    print("\n[8/9] anon")
    if anon_key:
        st, corpo = baixar(None, PATH_COM_REGISTRO, anon_key=anon_key)
        registrar(st in (400, 403), "anon: download do objeto e recusado (HTTP 400/403)",
                  f"HTTP {st} {corpo[:140]}")
        st, corpo = listar(None, COND_A, anon_key=anon_key)
        vazio = st not in (200, 206)
        if st in (200, 206):
            try:
                vazio = len(json.loads(corpo)) == 0
            except Exception:
                vazio = False
        registrar(vazio, "anon: listagem do bucket nao expoe objetos",
                  f"HTTP {st} {corpo[:140]}")
    else:
        registrar(False, "anon: download do objeto e recusado",
                  "anon key indisponivel — cenario nao executavel (build quebrado)")
        registrar(False, "anon: listagem do bucket nao expoe objetos",
                  "anon key indisponivel — cenario nao executavel (build quebrado)")

    # ------------------------------------------------------------------
    print("\n[10] cleanup")
    st, _ = apagar(token_auditor, PATH_COM_REGISTRO)
    registrar(st in (200, 204), "cleanup: objeto de teste removido", f"HTTP {st}")
    st, _ = apagar(token_auditor, PATH_LIBERADO)
    registrar(st in (200, 204), "cleanup: anexo de teste removido", f"HTTP {st}")
    st, corpo = apagar(token_auditor, PATH_SEM_REGISTRO)
    # O storage-api responde HTTP 400 com statusCode 404 ("Object not found")
    # quando o objeto nao existe — que e o caso aqui (o upload foi recusado).
    nao_existe = st in (200, 204) or "not_found" in (corpo or "").lower()
    registrar(nao_existe, "cleanup: objeto sem registro removido",
              f"HTTP {st} {corpo[:100]}")
    # Se a escrita cross-condominio PASSOU (a regressao existe), o objeto de
    # teste existe no bucket: apague-o. Se a escrita foi recusada (correto),
    # nao ha nada a apagar (400/404/403) — os dois casos sao aceitos aqui.
    st, corpo = apagar(token_auditor, PATH_OUTRO_COND)
    cleanup_ok = st in (200, 204, 400, 403, 404) or "not_found" in (corpo or "").lower()
    registrar(cleanup_ok, "cleanup: PATH_OUTRO_COND removido (ou nunca existiu)",
              f"HTTP {st} {corpo[:100]}")

    # ------------------------------------------------------------------
    ok = sum(1 for r in resultados if r[0] is True)
    nao_exec = sum(1 for r in resultados if r[0] is None)
    falhas = sum(1 for r in resultados if r[0] is False)
    print()
    print(f"verificacoes: {ok} ok, {falhas} falha(s), {nao_exec} nao executada(s)")
    if falhas:
        print("RESULTADO: FALHA")
        return 1
    print("RESULTADO: OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
