# -*- coding: utf-8 -*-
"""O comando ``pendentes`` (ETAPA F2).

O que ele faz

1. Lista as fontes com status ``recebido`` (os envios feitos pelo botao
   "Enviar documentos" do app) — e NUNCA outra coisa.
2. Baixa cada objeto do bucket privado ``documentos`` (a chave e' a
   ``SUPABASE_SERVICE_ROLE_KEY``, lida de variavel de ambiente ou do
   ``.env.local`` — NUNCA do front. A chave ignora RLS; todo SELECT e
   UPDATE passa por aqui filtrado por condominio).
3. Confere o conteudo (nunca o nome):
   - hash sha-256 do objeto tem de bater com o registrado no envio;
   - o tipo detectado tem de casar com o tipo do envio;
   - a competencia lida do documento tem de casar com a do envio.
   Divergente (incluindo 404 no bucket) -> ``recusado`` com o motivo; o
   objeto NAO e apagado do bucket (fica para correcao).
4. O extrato da CONTA DE INVESTIMENTO (o BTG) tem leitura propria: o
   documento e' lido, conferido (as equacoes da conta, dentro do
   proprio PDF) e promovido para a aplicacao (a posicao da conta de
   investimento). Um PDF sem texto legivel (os rotulos vetorizados) e'
   RECUSADO com o motivo — o importador nunca computa numero de
   documento que nao leu.
5. Balancete e despesas locais VALIDOS seguem o fluxo existente
   (validar -> promover), com as mesmas regras do ``processar``; se a
   validacao falhar, NADA e escrito no painel (a competencia fica em
   staging, com o motivo, e o arquivo fica no bucket).

O que NUNCA faz:

* nao loga conteudo de arquivo (só nome, tipo e hash);
* nao apaga objetos do bucket;
* nao altera saldo de nada — a promocao e a mesma do fluxo existente,
  com as mesmas travas.
"""

from __future__ import annotations

import json
import logging
import os
import tempfile
import urllib.error
import urllib.request
from pathlib import Path

from .identificacao import detectar_competencia, identificar
from .texto import para_casamento
from .validacoes import reprovou, validar

LOG = logging.getLogger("importador")

VARIAVEL_URL = "SUPABASE_URL"
VARIAVEL_SERVICE_KEY = "SUPABASE_SERVICE_ROLE_KEY"
PADRAO_URL = "http://127.0.0.1:54321"


def carregar_env_local(raiz: Path) -> dict:
    """Le ``.env.local`` na raiz do repositorio, quando existir.

    Formato: ``CHAVE=valor`` (# inicia comentario). NADA deste arquivo entra
    no Git (o ``.gitignore`` bloqueia ``.env.local``); a chave de servico
    NUNCA pode aparecer no front (``VITE_*``) — a verificacao automatica
    ``scripts/verificar_chaves.py`` garante (ela FALHA o build se aparecer).
    """
    env: dict[str, str] = {}
    arquivo = raiz / ".env.local"
    try:
        conteudo = arquivo.read_text(encoding="utf-8")
    except OSError:
        return env
    for linha in conteudo.splitlines():
        linha = linha.strip()
        if not linha or linha.startswith("#"):
            continue
        if "=" not in linha:
            continue
        chave, valor = linha.split("=", 1)
        env[chave.strip()] = valor.strip().strip('"').strip("'")
    return env


def _obter(env_local: dict, nome: str, padrao: str = "") -> str:
    """Variaveis de ambiente ganham do .env.local."""
    valor = os.environ.get(nome, "").strip()
    if valor:
        return valor
    return env_local.get(nome, padrao).strip()


def _baixar(url_base: str, caminho: str, chave: str, destino: Path) -> tuple[int, str]:
    """Baixa o objeto para ``destino`` e devolve (http_status, mensagem)."""
    request = urllib.request.Request(
        f"{url_base}/storage/v1/object/documentos/{caminho}",
        headers={"Authorization": f"Bearer {chave}", "apikey": chave},
    )
    try:
        with urllib.request.urlopen(request, timeout=120) as resposta:
            destino.write_bytes(resposta.read())
            return resposta.status, ""
    except urllib.error.HTTPError as erro:
        destino.unlink(missing_ok=True)
        return erro.code, f"HTTP {erro.code}"
    except Exception as erro:  # conexao, DNS, timeout...
        destino.unlink(missing_ok=True)
        return 0, str(erro)


def _hash_do_arquivo(caminho: Path) -> str:
    import hashlib

    digest = hashlib.sha256()
    with caminho.open("rb") as arquivo:
        for bloco in iter(lambda: arquivo.read(1024 * 1024), b""):
            digest.update(bloco)
    return digest.hexdigest()


def _listar_recebidos(conexao, condominio_id: str) -> list[dict]:
    with conexao.cursor() as cursor:
        cursor.execute(
            """
            select f.id, f.condominio_id, f.tipo_envio, f.caminho_storage,
                   f.nome_arquivo, f.hash_sha256, f.tamanho_bytes, f.versao,
                   f.layout, f.status,
                   c.id as competencia_id, c.ano, c.mes
              from public.fontes_importacao f
              join public.competencias c on c.id = f.competencia_id
             where f.condominio_id = %s
               and f.status = 'recebido'
             order by c.ano, c.mes, f.detectado_em
            """,
            (condominio_id,),
        )
        colunas = [d[0] for d in cursor.description]
        return [dict(zip(colunas, linha)) for linha in cursor.fetchall()]


def _fonte_por_tipo(conexao, condominio_id: str, competencia_id: str, tipo_envio: str) -> str | None:
    """A fonte ENVIADa mais recente para (competencia, tipo_envio)."""
    with conexao.cursor() as cursor:
        cursor.execute(
            """
            select id from public.fontes_importacao
             where condominio_id  = %s
               and competencia_id = %s
               and tipo_envio     = %s
               and status         <> 'ignorado_duplicata'
             order by (status = 'importado') desc, detectado_em desc
             limit 1
            """,
            (condominio_id, competencia_id, tipo_envio),
        )
        linha = cursor.fetchone()
    return str(linha[0]) if linha else None


def _update_fonte(conexao, fonte_id: str, status: str, mensagem: str | None,
                  layout: str | None = None) -> None:
    with conexao.cursor() as cursor:
        cursor.execute(
            """
            update public.fontes_importacao
               set status = %(status)s,
                   mensagem = %(mensagem)s,
                   layout = coalesce(%(layout)s, layout)
             where id = %(id)s
            """,
            {"status": status, "mensagem": mensagem, "layout": layout, "id": fonte_id},
        )


def _recusar(conexao, fonte_id: str, resultado: dict, mensagem: str) -> None:
    resultado["situacao"] = "recusado"
    resultado["mensagem"] = mensagem
    try:
        _update_fonte(conexao, str(fonte_id), "recusado", mensagem)
        conexao.commit()
    except Exception as erro:
        LOG.error("nao foi possivel registrar a recusa da fonte %s: %s", fonte_id, erro)


def _registrar_mensagem(conexao, fonte_id: str, mensagem: str, layout: str | None = None) -> None:
    """Mantem 'recebido' e grava o motivo/observacao (extrato e aplicacao)."""
    try:
        _update_fonte(conexao, str(fonte_id), "recebido", mensagem, layout=layout)
        conexao.commit()
    except Exception as erro:
        LOG.error("nao foi possivel atualizar a fonte %s: %s", fonte_id, erro)


def _gravar_staging_extrato(competencia: str, mensagem: str) -> None:
    """Grava o que reprovou no staging (com o motivo)."""
    from .config import PASTA_STAGING

    try:
        PASTA_STAGING.mkdir(parents=True, exist_ok=True)
        (PASTA_STAGING / f"{competencia}-extrato_aplicacao.json").write_text(
            json.dumps(
                {
                    "competencia": competencia,
                    "situacao": "reprovada",
                    "origem": "pendentes",
                    "documento": "extrato_aplicacao",
                    "mensagem": mensagem,
                },
                indent=2,
                ensure_ascii=False,
            ),
            encoding="utf-8",
        )
    except OSError as erro:
        LOG.warning("nao foi possivel gravar o staging: %s", erro)


def _ler_extrato_aplicacao(
    dsn: str,
    condominio_id: str,
    fonte: dict,
    destino: Path,
    competencia: str,
) -> tuple[str, str]:
    """Le o extrato da conta de investimento (o BTG) e promove a aplicacao.

    Devolve ``(situacao, mensagem)``. As situacoes:
      * ``promovido``  — o documento confere e a posicao foi gravada;
      * ``reprovado``  — o documento leu, mas os numeros nao fecham (o
        arquivo fica na fila, com o motivo, e o motivo vai para o staging);
      * ``recusado``   — o documento NAO pode ser lido (PDF sem texto
        legivel, competencia diferente, ou o condominio sem a aplicacao).
    """
    from .competencia import ultimo_dia_do_mes, validar_mes_cheio
    from .parsers.extrato_aplicacao import (
        ExtratoAplicacaoLegivelError,
        parse_extrato_aplicacao,
    )
    from .promocao import (
        aplicacao_btg,
        promover_extrato_aplicacao,
        saldo_anterior_da_aplicacao,
    )
    from .validacoes import reprovou, validar_extrato_aplicacao

    try:
        dados = parse_extrato_aplicacao(destino)
    except ExtratoAplicacaoLegivelError as erro:
        return "recusado", str(erro)
    except Exception as erro:  # arquivo quebrado, pdf que nao abre...
        return "recusado", f"nao foi possivel ler o extrato da conta de investimento: {erro}"

    if not dados.competencia:
        return "recusado", "o extrato da conta de investimento nao informa um periodo legivel"
    if dados.competencia != competencia:
        return "recusado", (
            f"o periodo interno do documento ({dados.competencia}) "
            f"nao corresponde a competencia escolhida ({competencia})"
        )
    ok, motivo = validar_mes_cheio(dados.periodo)
    if not ok and dados.periodo is not None:
        return "recusado", f"periodo recusado: {motivo}"
    if dados.periodo is None:
        # O LAYOUT NUMERICO (os rotulos vetorizados): o periodo nao esta
        # escrito no documento — a competencia vem das DATAS do proprio
        # arquivo. A conferencia que sobra e' a data: ela nao pode ser
        # posterior ao fim da competencia escolhida.
        if not dados.competencia:
            return "recusado", (
                "o extrato da conta de investimento nao tem data legivel — "
                "peca uma nova emissao do extrato ao BTG"
            )
        if dados.data_mais_recente is not None:
            ano, mes = (int(parte) for parte in competencia.split("-"))
            fim = ultimo_dia_do_mes(ano, mes)
            if dados.data_mais_recente > fim:
                return "recusado", (
                    f"a data mais recente do documento "
                    f"({dados.data_mais_recente.strftime('%d/%m/%Y')}) e' posterior ao "
                    f"fim da competencia ({fim.strftime('%d/%m/%Y')})"
                )

    # --- as validacoes cruzadas DENTRO do documento ---
    falhas = reprovou(validar_extrato_aplicacao(dados))
    if falhas:
        return "reprovado", "; ".join(r.mensagem for r in falhas)

    from .db import com_conexao

    with com_conexao(dsn) as conexao:
        aplicacao = aplicacao_btg(conexao, condominio_id)
        if aplicacao is None:
            return "recusado", (
                "o condominio nao tem a aplicacao 'Aplicação Financeira' (a conta "
                "de investimento do BTG) — cadastre-a antes de promover o extrato"
            )

        ano, mes = (int(parte) for parte in competencia.split("-"))
        anterior = saldo_anterior_da_aplicacao(conexao, condominio_id, ano, mes)
        if anterior is not None and abs(anterior - float(dados.saldo_anterior or 0)) > 0.01:
            return "reprovado", (
                f"o saldo anterior do documento ({float(dados.saldo_anterior or 0):.2f}) "
                f"nao bate com o saldo final da ultima posicao importada ({anterior:.2f})"
            )

        promover_extrato_aplicacao(
            conexao, condominio_id, dados, aplicacao, str(fonte["id"])
        )
        conexao.commit()

    return "promovido", "validado e promovido"


def comando_pendentes(args) -> int:
    from .db import ErroConexao, com_conexao
    from .config import PASTA_REGISTROS, PASTA_STAGING, VARIAVEL_DSN

    if not args.condominio_id:
        LOG.error("--condominio-id e obrigatorio (o importador filtra SEMPRE pelo condominio)")
        return 2

    raiz = Path(__file__).resolve().parents[2]
    env_local = carregar_env_local(raiz)
    url = _obter(env_local, VARIAVEL_URL) or PADRAO_URL
    chave = _obter(env_local, VARIAVEL_SERVICE_KEY)
    if not chave:
        LOG.error(
            "SUPABASE_SERVICE_ROLE_KEY nao encontrada (nem no ambiente, nem no .env.local). "
            "Ela NUNCA vai para o front nem para o Git: fica no .env.local (ignorado). "
            "Adicione ao .env.local: SUPABASE_SERVICE_ROLE_KEY=..."
        )
        return 2
    # a conexao do Postgres tambem pode ficar no .env.local (ignorado pelo
    # Git) — o --dsn explícito ganha de tudo
    dsn = args.dsn or _obter(env_local, VARIAVEL_DSN)

    ignorar = {c.strip() for c in (args.ignorar or []) if c.strip()}

    try:
        with com_conexao(dsn) as conexao:
            fontes = _listar_recebidos(conexao, args.condominio_id)
    except ErroConexao as erro:
        LOG.error("nao foi possivel listar os documentos recebidos: %s", erro)
        return 2

    if not fontes:
        print("Nenhum documento com status 'recebido' neste condominio.")
        return 0

    print(f"Documentos recebidos para processar: {len(fontes)}")
    relatorio: list[dict] = []
    # competencia -> {'balancete': Path, 'despesas_locais': Path}
    validos: dict[str, dict[str, Path]] = {}
    competencia_id_por_periodo: dict[str, str] = {}

    with tempfile.TemporaryDirectory(prefix="pendentes_") as pasta_temp:
        pasta_temp = Path(pasta_temp)

        for fonte in fontes:
            nome = fonte["nome_arquivo"]
            tipo = fonte["tipo_envio"] or ""
            caminho = fonte["caminho_storage"] or ""
            competencia = f"{fonte['ano']:04d}-{fonte['mes']:02d}"
            resultado = {
                "nome_arquivo": nome,
                "tipo_envio": tipo or None,
                "competencia": competencia,
                "versao": fonte["versao"],
                "situacao": None,
                "mensagem": None,
            }
            relatorio.append(resultado)

            if competencia in ignorar:
                resultado["situacao"] = "ignorado"
                resultado["mensagem"] = "competencia ignorada por parametro"
                continue
            if not caminho:
                with com_conexao(dsn) as conexao:
                    _recusar(conexao, fonte["id"], resultado,
                             "o registro nao tem caminho no bucket")
                continue

            destino = pasta_temp / f"fonte_{fonte['id']}{Path(nome).suffix.lower()}"
            status_download, mensagem_download = _baixar(url, caminho, chave, destino)
            if not 200 <= status_download < 300:
                with com_conexao(dsn) as conexao:
                    _recusar(
                        conexao, fonte["id"], resultado,
                        "objeto nao encontrado no bucket (404) — reenvie o arquivo"
                        if status_download == 404
                        else f"nao foi possivel baixar do bucket ({mensagem_download})",
                    )
                continue

            # hash sha-256: o arquivo tem que ser EXATAMENTE o enviado
            if _hash_do_arquivo(destino) != fonte["hash_sha256"]:
                with com_conexao(dsn) as conexao:
                    _recusar(
                        conexao, fonte["id"], resultado,
                        "hash sha-256 divergente — o objeto do bucket nao corresponde ao enviado",
                    )
                continue

            # o EXTRATO DA CONTA DE INVESTIMENTO (o BTG): a leitura e' propria
            # (o PDF nao passa pelo detector generico) — e o documento pode ser
            # RECUSADO por nao ter texto legivel (rotulos vetorizados).
            if tipo == "extrato_aplicacao":
                situacao, mensagem = _ler_extrato_aplicacao(
                    dsn, args.condominio_id, fonte, destino, competencia
                )
                resultado["situacao"] = situacao
                resultado["mensagem"] = mensagem
                if situacao == "recusado":
                    with com_conexao(dsn) as conexao:
                        _recusar(conexao, fonte["id"], resultado, mensagem)
                elif situacao == "reprovado":
                    _gravar_staging_extrato(competencia, mensagem)
                    with com_conexao(dsn) as conexao:
                        _registrar_mensagem(
                            conexao, fonte["id"],
                            f"reprovado na validacao: {mensagem}",
                        )
                continue

            # o CONTEUDO diz o que o arquivo e
            tipo_detectado, justificativa = identificar(destino)
            if tipo_detectado != tipo:
                esperado = {
                    "extrato": "um extrato da conta corrente (.xls/.xlsx)",
                    "balancete": "um balancete mensal (PDF)",
                    "despesas_locais": "a conta de despesas locais (PDF)",
                }.get(tipo, f"um arquivo do tipo '{tipo}'")
                with com_conexao(dsn) as conexao:
                    _recusar(
                        conexao, fonte["id"], resultado,
                        f"o arquivo do campo '{tipo}' nao e {esperado} "
                        f"(detector: {justificativa or tipo_detectado or 'desconhecido'})",
                    )
                continue

            competencia_detectada, mensagem_periodo = detectar_competencia(destino)
            if competencia_detectada is None:
                with com_conexao(dsn) as conexao:
                    _recusar(
                        conexao, fonte["id"], resultado,
                        mensagem_periodo or "nao foi possivel ler a competencia do documento",
                    )
                continue
            if competencia_detectada != competencia:
                with com_conexao(dsn) as conexao:
                    _recusar(
                        conexao, fonte["id"], resultado,
                        f"o periodo interno do documento ({competencia_detectada}) "
                        f"nao corresponde a competencia escolhida ({competencia})",
                    )
                continue

            # extrato: o conteudo confere, mas NAO vira importado (ETAPA E)
            if tipo == "extrato":
                resultado["situacao"] = "pendente_leitura"
                resultado["mensagem"] = (
                    "conteudo conferido; leitura do extrato ainda nao implementada (ETAPA E)"
                )
                with com_conexao(dsn) as conexao:
                    _registrar_mensagem(
                        conexao, fonte["id"],
                        "conteudo conferido; leitura do extrato ainda nao implementada (ETAPA E)",
                        layout="extrato_v1",
                    )
                continue

            # balancete / despesas_locais: validos para a promocao
            validos.setdefault(competencia, {})[tipo] = destino
            competencia_id_por_periodo[competencia] = str(fonte["competencia_id"])
            resultado["situacao"] = "baixado"
            resultado["mensagem"] = "conteudo conferido"

        # ------------------------------------------------------------------
        # a promocao (por competencia que tem balancete VALIDO)
        # ------------------------------------------------------------------
        for competencia, tipos in sorted(validos.items()):
            caminhos = tipos.get("balancete")
            if not caminhos:
                continue
            ano, mes = (int(parte) for parte in competencia.split("-"))
            try:
                with com_conexao(dsn) as conexao:
                    from .parsers.balancete import parse_balancete
                    from .parsers.despesas_locais import parse_despesas_locais
                    from .promocao import (
                        fundos_do_condominio,
                        promover,
                        saldos_finais_anteriores,
                    )

                    balancete = parse_balancete(caminhos)
                    despesas_path = tipos.get("despesas_locais")
                    despesas = parse_despesas_locais(despesas_path) if despesas_path else None

                    fundos = fundos_do_condominio(conexao, args.condominio_id)
                    principal = next((f for f in fundos if f["natureza"] == "principal"), None)
                    if principal is None:
                        LOG.error("o condominio nao tem um fundo principal")
                        continue

                    nome_principal = para_casamento(principal["nome"])
                    anteriores = saldos_finais_anteriores(conexao, args.condominio_id, ano, mes)
                    resultados_validacao = validar(balancete, despesas, nome_principal, anteriores)
                    falhas = reprovou(resultados_validacao)

                    if falhas:
                        # NADA vai para o painel: fica em staging, com o motivo
                        destino_staging = PASTA_STAGING / f"{competencia}.json"
                        try:
                            PASTA_STAGING.mkdir(parents=True, exist_ok=True)
                            destino_staging.write_text(
                                json.dumps(
                                    {
                                        "competencia": competencia,
                                        "situacao": "reprovada",
                                        "origem": "pendentes",
                                        "validacoes": [
                                            {
                                                "nome": r.nome,
                                                "passou": r.passou,
                                                "mensagem": r.mensagem,
                                                "esperado": r.valor_esperado,
                                                "encontrado": r.valor_encontrado,
                                            }
                                            for r in resultados_validacao
                                        ],
                                    },
                                    indent=2,
                                    ensure_ascii=False,
                                ),
                                encoding="utf-8",
                            )
                        except OSError as erro:
                            LOG.warning("nao foi possivel gravar o staging: %s", erro)
                        for item in relatorio:
                            if (item["competencia"] == competencia
                                    and item["tipo_envio"] in ("balancete", "despesas_locais")
                                    and item["situacao"] == "baixado"):
                                item["situacao"] = "reprovado"
                                item["mensagem"] = "; ".join(r.mensagem for r in falhas)
                        continue

                    competencia_id = competencia_id_por_periodo[competencia]
                    fonte_balancete_id = _fonte_por_tipo(
                        conexao, args.condominio_id, competencia_id, "balancete")
                    fonte_despesas_id = _fonte_por_tipo(
                        conexao, args.condominio_id, competencia_id, "despesas_locais")
                    promover(
                        conexao,
                        args.condominio_id,
                        balancete,
                        despesas,
                        fonte_balancete_id,
                        fonte_despesas_id,
                    )
                    conexao.commit()
                    for item in relatorio:
                        if (item["competencia"] == competencia
                                and item["tipo_envio"] in ("balancete", "despesas_locais")
                                and item["situacao"] == "baixado"):
                            item["situacao"] = "promovido"
                            item["mensagem"] = "validado e promovido"
            except Exception as erro:
                LOG.exception("falha ao promover %s: %s", competencia, erro)
                for item in relatorio:
                    if item["competencia"] == competencia and item["situacao"] == "baixado":
                        item["situacao"] = "erro"
                        item["mensagem"] = f"falha no processamento: {erro}"

    for item in relatorio:
        print(f"  [{item['situacao']:<16}] {item['nome_arquivo']}"
              f"  ({item['tipo_envio']}, {item['competencia']})")
        if item["mensagem"]:
            print(f"                     -> {item['mensagem']}")

    pasta_registros = Path(args.registros) if args.registros else PASTA_REGISTROS
    try:
        pasta_registros.mkdir(parents=True, exist_ok=True)
        (pasta_registros / "pendentes.json").write_text(
            json.dumps(relatorio, indent=2, ensure_ascii=False),
            encoding="utf-8",
        )
    except OSError as erro:
        LOG.warning("nao foi possivel gravar o registro: %s", erro)

    return 0
