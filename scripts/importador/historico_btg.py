"""A CARGA HISTORICA do BTG (a planilha controle do app antigo).

A planilha `Planilha controle do condominio.xlsx` (aba `resumo do saldo`)
tem, por competência, um bloco com rotulo `APLICACAO BTG`: o saldo anterior
(B), o movimento (C e D) e o saldo final (E). O significado de C e D mudou
no tempo:

  * 04/2024 e 05/2024: o RENDIMENTO esta em C (D e' zero);
  * de 06/2024 em diante: o RENDIMENTO esta em D (pode ser negativo) e C e'
    a MOVIMENTACAO LIQUIDA do fundo (positiva e' aporte, negativa e'
    resgate).

A regra do projeto: NAO SE INVENTA COMPOSICAO. Quando C vem preenchido e a
composicao nao esta confirmada por fonte (o extrato da conta corrente da
administradora, nas linhas `TRANSFERENCIA PARA CONTA INVESTIMENTO`), o
valor fica em `movimentacao_liquida` e aportes/resgates ficam NULL, com
aviso na Auditoria. Celulas vazias viram NULL, nunca zero.

Tudo que diverge vai para a Auditoria e AGUARDA DECISAO — nada e'
corrigido sozinho. A coluna G (`TOTAL FUNDO RESERVA`) e' IGNORADA como
fonte (e' inconsistente nos meses recentes).

O destino do dado: o CSV de seed (29 competencias, 04/2024 a 08/2026,
origem `planilha_historica`) e o banco — somente 2025-05 a 2026-08, com
`--aplicar` (o default e' DRY-RUN: relatorio do que seria inserido).
"""

from __future__ import annotations

import csv
import re
from datetime import date
from pathlib import Path

from .modelos import (
    OcorrenciaAuditoria,
    PosicaoBtgHistorica,
    ultimo_dia_do_mes,
)
from .texto import para_casamento

#: O rotulo do bloco (o texto vem normalizado pelo `para_casamento`).
ROTULO_BLOCO = "APLICACAO BTG"

#: O rotulo da competencia (o mes que o bloco pertence).
RE_COMPETENCIA = re.compile(r"Saldo\s+referente\s+ao\s+m[eê]s\s+(\d{2})/(\d{4})", re.IGNORECASE)

#: O intervalo do seed: 29 competencias (04/2024 a 08/2026).
COMPETENCIA_INICIAL = "2024-04"
COMPETENCIA_FINAL = "2026-08"

#: A partir daqui o rendimento esta em D (e C e' a movimentacao liquida).
EPOCA_RENDIMENTO_EM_D = "2024-06"

#: O tipo de historico que confirma a composicao (aporte da conta corrente).
PALAVRA_TRANSFERENCIA = "INVESTIMENT"

#: As colunas do CSV de seed (o formato da aba BTG da planilha consolidada).
COLUNAS_SEED = [
    "competencia",
    "saldo_anterior",
    "aportes",
    "resgates",
    "movimentacao_liquida",
    "rendimento",
    "saldo_final",
    "origem",
    "competencia_origem",
    "data_ultima_atualizacao",
    "linha_origem",
    "celulas_origem",
]

COLUNAS_AUDITORIA = [
    "tipo",
    "competencia",
    "valor_encontrado",
    "valor_esperado",
    "celula_origem",
    "mensagem",
]


class PlanilhaHistoricaNaoLidaError(Exception):
    """A planilha nao tem a aba ou os blocos esperados."""


def _texto(valor) -> str:
    if valor is None:
        return ""
    return str(valor).strip()


def _numero(valor) -> float | None:
    """O numero da celula (None quando vazia — a ausencia NAO e' zero)."""
    if valor is None:
        return None
    if isinstance(valor, (int, float)):
        return round(float(valor), 2)
    texto = _texto(valor).replace(".", "").replace(",", ".")
    if not texto:
        return None
    try:
        return round(float(texto), 2)
    except ValueError:
        return None


def _celula(nome_aba: str, linha: int, colunas: str) -> str:
    """A referencia da celula (ex.: 'resumo do saldo!B495:E495')."""
    if ":" in colunas:
        primeira, segunda = colunas.split(":", 1)
        referencia = f"{primeira}{linha}:{segunda}{linha}"
    else:
        referencia = f"{colunas}{linha}"
    return f"{nome_aba}!{referencia}"


def ler_planilha_historica(
    caminho: str | Path,
    composicoes_confirmadas: dict[str, str] | None = None,
) -> tuple[list[PosicaoBtgHistorica], list[OcorrenciaAuditoria]]:
    """Le os blocos `APLICACAO BTG` da aba `resumo do saldo`.

    Devolve as posicoes de COMPETENCIA_INICIAL a COMPETENCIA_FINAL (29
    competencias) e as ocorrencias da auditoria. As competencias de
    09/2026 em diante NAO sao lidas: o dado delas vem exclusivamente do
    extrato real do BTG.

    `composicoes_confirmadas` mapeia competencia -> 'aporte' | 'resgate'
    (a composicao conferida na fonte pelo auditor).
    """
    try:
        import openpyxl
    except ImportError as erro:  # pragma: no cover - dependencia declarada
        raise PlanilhaHistoricaNaoLidaError(
            "falta o driver das planilhas: pip install -r scripts/requirements.txt"
        ) from erro

    caminho = Path(caminho)
    try:
        livro = openpyxl.load_workbook(caminho, data_only=True, read_only=True)
    except Exception as erro:
        raise PlanilhaHistoricaNaoLidaError(f"nao foi possivel ler a planilha: {erro}") from erro

    if "resumo do saldo" not in livro.sheetnames:
        raise PlanilhaHistoricaNaoLidaError(
            "a planilha nao tem a aba 'resumo do saldo'"
        )
    aba = livro["resumo do saldo"]
    nome_aba = "resumo do saldo"

    # --- varredura: os blocos e as competencias que os precedem ---
    ocorrencias: list[OcorrenciaAuditoria] = []
    cru: list[tuple[str, int, float | None, float | None, float | None, float | None]] = []
    competencia_corrente = ""

    for indice, linha in enumerate(aba.iter_rows(max_col=6, values_only=True), start=1):
        rotulo = _texto(linha[0])
        achado = RE_COMPETENCIA.match(rotulo)
        if achado:
            competencia_corrente = f"{achado.group(2)}-{achado.group(1)}"
            continue
        if para_casamento(rotulo) == ROTULO_BLOCO:
            cru.append(
                (
                    competencia_corrente,
                    indice,
                    _numero(linha[1]),
                    _numero(linha[2]),
                    _numero(linha[3]),
                    _numero(linha[4]),
                )
            )

    if not cru:
        raise PlanilhaHistoricaNaoLidaError(
            f"a aba '{nome_aba}' nao tem nenhum bloco com o rotulo '{ROTULO_BLOCO}'"
        )

    posicoes: list[PosicaoBtgHistorica] = []
    composicoes = composicoes_confirmadas or {}

    for competencia, indice, b, c, d, e in cru:
        if not competencia:
            ocorrencias.append(
                OcorrenciaAuditoria(
                    tipo="bloco_sem_competencia",
                    competencia="?",
                    valor_encontrado=None,
                    valor_esperado=None,
                    celula_origem=_celula(nome_aba, indice, "A:E"),
                    mensagem="o bloco APLICACAO BTG nao tem uma competencia acima dele — o bloco foi ignorado",
                )
            )
            continue
        if competencia < COMPETENCIA_INICIAL or competencia > COMPETENCIA_FINAL:
            # 09/2026 e 10/2026 da planilha: o dado vem do extrato real
            continue
        if any(p.competencia == competencia for p in posicoes):
            ocorrencias.append(
                OcorrenciaAuditoria(
                    tipo="bloco_duplicado",
                    competencia=competencia,
                    valor_encontrado=None,
                    valor_esperado=None,
                    celula_origem=_celula(nome_aba, indice, "A:E"),
                    mensagem="mais de um bloco APLICACAO BTG na mesma competencia — o segundo foi ignorado",
                )
            )
            continue

        posicao = PosicaoBtgHistorica(
            competencia=competencia,
            saldo_anterior=b if b is not None else 0.0,
            saldo_final=e if e is not None else 0.0,
            linha_origem=indice,
            celulas_origem=_celula(nome_aba, indice, "B:E"),
        )
        posicao.competencia_origem = competencia
        posicao.data_ultima_atualizacao = ultimo_dia_do_mes(
            int(competencia[:4]), int(competencia[5:7])
        )

        if competencia < EPOCA_RENDIMENTO_EM_D:
            # 04/2024 e 05/2024: o rendimento esta em C (D e' zero)
            posicao.rendimento = c
            if d not in (None, 0.0):
                ocorrencias.append(
                    OcorrenciaAuditoria(
                        tipo="coluna_d_nao_vazia_na_epoca_antiga",
                        competencia=competencia,
                        valor_encontrado=d,
                        valor_esperado=0.0,
                        celula_origem=_celula(nome_aba, indice, "D"),
                        mensagem="na epoca antiga o rendimento esta em C; a coluna D deveria estar vazia",
                    )
                )
        else:
            posicao.rendimento = d
            if c is not None:
                composicao = composicoes.get(competencia)
                if composicao == "aporte":
                    posicao.aportes = c
                elif composicao == "resgate":
                    posicao.resgates = abs(c)
                else:
                    posicao.movimentacao_liquida = c
                    if c != 0.0:
                        ocorrencias.append(
                            OcorrenciaAuditoria(
                                tipo="movimentacao_liquida_sem_composicao",
                                competencia=competencia,
                                valor_encontrado=c,
                                valor_esperado=None,
                                celula_origem=_celula(nome_aba, indice, "C"),
                                mensagem=(
                                    "a coluna C tem movimento sem a composicao "
                                    "(aporte ou resgate): ficou em movimentacao_liquida "
                                    "e aportes/resgates ficaram NULL"
                                ),
                            )
                        )

        posicoes.append(posicao)

    posicoes.sort(key=lambda p: p.competencia)

    # --- a auditoria: a equacao e a cadeia de saldos ---
    _auditar(posicoes, ocorrencias, nome_aba)
    return posicoes, ocorrencias


def _auditar(
    posicoes: list[PosicaoBtgHistorica],
    ocorrencias: list[OcorrenciaAuditoria],
    nome_aba: str,
) -> None:
    """As conferencias que NAO corrigem nada: apontam e aguardam decisao."""
    for anterior, atual in zip(posicoes, posicoes[1:]):
        # (d) a equacao: saldo_final = saldo_anterior + movimento + rendimento
        movimento = coalesce_movimento(atual)
        esperado = round(atual.saldo_anterior + (movimento or 0.0) + (atual.rendimento or 0.0), 2)
        if abs(esperado - atual.saldo_final) > 0.02:
            ocorrencias.append(
                OcorrenciaAuditoria(
                    tipo="equacao_nao_fecha",
                    competencia=atual.competencia,
                    valor_encontrado=atual.saldo_final,
                    valor_esperado=esperado,
                    celula_origem=atual.celulas_origem,
                    mensagem=(
                        f"saldo_anterior ({atual.saldo_anterior:.2f}) + movimento "
                        f"({movimento or 0.0:.2f}) + rendimento ({atual.rendimento or 0.0:.2f}) "
                        f"= {esperado:.2f}, mas o saldo final da planilha e' "
                        f"{atual.saldo_final:.2f}"
                    ),
                )
            )
        # (a) o saldo anterior do mes = o saldo final do mes anterior
        if abs(atual.saldo_anterior - anterior.saldo_final) > 0.02:
            ocorrencias.append(
                OcorrenciaAuditoria(
                    tipo="saldo_anterior_diverge",
                    competencia=atual.competencia,
                    valor_encontrado=atual.saldo_anterior,
                    valor_esperado=anterior.saldo_final,
                    celula_origem=f"{anterior.celulas_origem} / {atual.celulas_origem}",
                    mensagem=(
                        f"o saldo anterior de {atual.competencia} "
                        f"({atual.saldo_anterior:.2f}) nao e' o saldo final de "
                        f"{anterior.competencia} ({anterior.saldo_final:.2f})"
                    ),
                )
            )
        # (b) o rendimento vazio e o saldo igual ao mes anterior
        if atual.rendimento is None and abs(atual.saldo_final - atual.saldo_anterior) <= 0.02:
            ocorrencias.append(
                OcorrenciaAuditoria(
                    tipo="rendimento_vazio_saldo_parado",
                    competencia=atual.competencia,
                    valor_encontrado=atual.saldo_final,
                    valor_esperado=None,
                    celula_origem=atual.celulas_origem,
                    mensagem=(
                        "o rendimento veio vazio e o saldo nao mudou no mes "
                        "(saldo final = saldo anterior)"
                    ),
                )
            )
        # (c) o rendimento identico ao mes anterior (provavel erro de copia)
        if (
            atual.rendimento is not None
            and anterior.rendimento is not None
            and abs(atual.rendimento - anterior.rendimento) <= 0.02
        ):
            ocorrencias.append(
                OcorrenciaAuditoria(
                    tipo="rendimento_idenitico_ao_mes_anterior",
                    competencia=atual.competencia,
                    valor_encontrado=atual.rendimento,
                    valor_esperado=None,
                    celula_origem=atual.celulas_origem,
                    mensagem=(
                        f"o rendimento de {atual.competencia} "
                        f"({atual.rendimento:.2f}) e' identico ao de "
                        f"{anterior.competencia} — provavel erro de copia"
                    ),
                )
            )


def coalesce_movimento(posicao: PosicaoBtgHistorica) -> float | None:
    """O movimento do mes na forma em que ele veio (para a conferencia)."""
    if posicao.aportes is not None:
        return posicao.aportes
    if posicao.resgates is not None:
        return -posicao.resgates
    return posicao.movimentacao_liquida


# ===========================================================================
# A CONFERENCIA DA COMPOSICAO (as transferencias na conta corrente)
# ===========================================================================
def transferencias_de_investimento_do_extrato(arquivo: str | Path) -> float | None:
    """A soma das transferencias para a conta de investimento no extrato.

    None quando o extrato nao pode ser lido ou nao tem a linha (nao e'
    zero).
    """
    from .parsers.extrato import parse_extrato

    try:
        dados = parse_extrato(arquivo)
    except Exception:
        return None
    soma = 0.0
    achou = False
    for linha in dados.linhas:
        if PALAVRA_TRANSFERENCIA in linha.historico.upper():
            achou = True
            if linha.tipo_movimento == "debito":
                soma += linha.valor
            else:
                soma -= linha.valor
    return round(soma, 2) if achou else None


def soma_transferencias_da_aba(aba) -> str | float | None:
    """As transferencias de uma aba `extrato MAA-AA` da planilha.

    A aba e' a copia do extrato da conta corrente daquele mes (o periodo
    vem escrito nela). Devolve a soma das transferencias ou None quando a
    aba nao tem o periodo ou nao tem a linha.
    """
    competencia = ""
    for linha in aba.iter_rows(max_row=3, max_col=5, values_only=True):
        texto = " ".join(_texto(v) for v in linha)
        achado = RE_PERIODO_ABAS.search(texto)
        if achado:
            competencia = f"{achado.group(3)}-{achado.group(2)}"
            break
    if not competencia:
        return None
    soma = 0.0
    achou = False
    for linha in aba.iter_rows(max_col=5, values_only=True):
        historico = _texto(linha[2])
        if PALAVRA_TRANSFERENCIA not in historico.upper():
            continue
        achou = True
        if _numero(linha[3]):
            soma += _numero(linha[3])
        else:
            soma -= _numero(linha[4]) or 0.0
    return (competencia, round(soma, 2) if achou else None)


#: O periodo de uma aba de extrato ('Período DE: 01/07/2025 ATÉ: 31/07/2025').
RE_PERIODO_ABAS = re.compile(
    r"DE:\s*(\d{2})/(\d{2})/(\d{4})\s*AT", re.IGNORECASE
)


def conferir_composicao(
    posicoes: list[PosicaoBtgHistorica],
    somas_por_competencia: dict[str, list[float]],
    ocorrencias: list[OcorrenciaAuditoria] | None = None,
) -> tuple[list[PosicaoBtgHistorica], list[OcorrenciaAuditoria]]:
    """Confirma a composicao do movimento (aporte/resgate) na fonte.

    Para cada posicao com `movimentacao_liquida` POSITIVA, as somas das
    transferencias na fonte da competencia (as abas `extrato M*` da
    planilha e os extratos reais) sao comparadas. Bateu -> aportes
    confirmados (e o aviso de composicao daquela competencia SAI da
    auditoria: a fonte resolveu). Nao bateu (ou sem fonte) -> fica
    `movimentacao_liquida` com o aviso, para o auditor decidir.

    Devolve (posicoes atualizadas, ocorrencias atualizadas).
    """
    ocorrencias = list(ocorrencias or [])
    resolvidas: set[str] = set()
    for posicao in posicoes:
        if posicao.movimentacao_liquida is None or posicao.movimentacao_liquida <= 0:
            continue
        somas = somas_por_competencia.get(posicao.competencia)
        if not somas:
            continue
        total = round(sum(somas), 2)
        if abs(total - posicao.movimentacao_liquida) <= 0.02:
            posicao.aportes = posicao.movimentacao_liquida
            posicao.movimentacao_liquida = None
            resolvidas.add(posicao.competencia)
        else:
            ocorrencias.append(
                OcorrenciaAuditoria(
                    tipo="composicao_conferida_nao_bate",
                    competencia=posicao.competencia,
                    valor_encontrado=total,
                    valor_esperado=posicao.movimentacao_liquida,
                    celula_origem=posicao.celulas_origem,
                    mensagem=(
                        f"as transferencias na fonte somam {total:.2f}, mas a "
                        f"movimentacao liquida da planilha e' "
                        f"{posicao.movimentacao_liquida:.2f} — o valor ficou "
                        "em movimentacao_liquida (sem composicao)"
                    ),
                )
            )
    # as competencias confirmadas na fonte NAO tem mais o aviso de
    # composicao (o aviso so fica para o que continua sem composicao)
    ocorrencias = [
        o
        for o in ocorrencias
        if not (
            o.tipo == "movimentacao_liquida_sem_composicao" and o.competencia in resolvidas
        )
    ]
    return posicoes, ocorrencias


def fontes_somas_da_planilha(
    caminho: str | Path,
) -> dict[str, list[float]]:
    """As somas de transferencias das abas `extrato M*` da planilha."""
    import openpyxl

    try:
        livro = openpyxl.load_workbook(caminho, data_only=True, read_only=True)
    except Exception:
        return {}
    somas: dict[str, list[float]] = {}
    for nome in livro.sheetnames:
        if not nome.lower().startswith("extrato"):
            continue
        resultado = soma_transferencias_da_aba(livro[nome])
        if isinstance(resultado, tuple):
            competencia, soma = resultado
            if soma is not None:
                somas.setdefault(competencia, []).append(soma)
    return somas


def fontes_somas_de_extratos(pasta: str | Path) -> dict[str, list[float]]:
    """As somas de transferencias nos extratos reais (pasta AAAA-MM)."""
    somas: dict[str, list[float]] = {}
    pasta = Path(pasta)
    if not pasta.is_dir():
        return somas
    for pasta_mes in sorted(p for p in pasta.iterdir() if p.is_dir()):
        for arquivo in pasta_mes.glob("extrato_*.xls*"):
            soma = transferencias_de_investimento_do_extrato(arquivo)
            if soma is not None:
                somas.setdefault(pasta_mes.name, []).append(soma)
    return somas


# ===========================================================================
# A REGRA DE SALDO REPETIDO (a partir de 2026-11)
# ===========================================================================
def linha_repetida_btg(
    ultima_posicao: PosicaoBtgHistorica | dict,
    competencia_alvo: str,
) -> PosicaoBtgHistorica:
    """A linha que o consolidador gera quando o mes NAO tem extrato do BTG.

    Regra (competencias >= 2026-11):

      * saldo_final = o saldo final da ultima competencia com dado real;
      * aportes, resgates, movimentacao_liquida e rendimento = NULL
        (nunca zero inventado);
      * origem = 'repetido' (a view do banco IGNORA essas linhas: a
        repeticao e' computada por ela, nunca contada como dado real);
      * competencia_origem = a competencia do dado real usado;
      * data_ultima_atualizacao = a data final do dado real (o fim do
        periodo do extrato, ou o ultimo dia da competencia no historico).

    O saldo anterior da linha repetida e' o MESMO saldo final (a linha
    nao declara movimento nenhum). Linhas com origem 'repetido' nunca
    contam como dado real em conferencias.
    """
    if isinstance(ultima_posicao, dict):
        saldo_final = ultima_posicao["saldo_final"]
        ultima = PosicaoBtgHistorica(
            competencia=ultima_posicao["competencia"],
            saldo_anterior=ultima_posicao.get("saldo_anterior", saldo_final),
            saldo_final=saldo_final,
            data_ultima_atualizacao=ultima_posicao.get("data_ultima_atualizacao"),
            origem=ultima_posicao.get("origem", "planilha_historica"),
        )
    else:
        ultima = ultima_posicao

    return PosicaoBtgHistorica(
        competencia=competencia_alvo,
        saldo_anterior=ultima.saldo_final,
        saldo_final=ultima.saldo_final,
        aportes=None,
        resgates=None,
        movimentacao_liquida=None,
        rendimento=None,
        origem="repetido",
        competencia_origem=ultima.competencia,
        data_ultima_atualizacao=ultima.data_ultima_atualizacao,
    )


# ===========================================================================
# O CSV DE SEED e a AUDITORIA
# ===========================================================================
def gerar_seed_csv(posicoes: list[PosicaoBtgHistorica], destino: str | Path) -> Path:
    """O CSV de seed (as 29 competencias, origem planilha_historica)."""
    destino = Path(destino)
    destino.parent.mkdir(parents=True, exist_ok=True)
    with destino.open("w", newline="", encoding="utf-8") as arquivo:
        escritor = csv.DictWriter(arquivo, fieldnames=COLUNAS_SEED)
        escritor.writeheader()
        for p in posicoes:
            escritor.writerow(
                {
                    "competencia": p.competencia,
                    "saldo_anterior": f"{p.saldo_anterior:.2f}",
                    "aportes": "" if p.aportes is None else f"{p.aportes:.2f}",
                    "resgates": "" if p.resgates is None else f"{p.resgates:.2f}",
                    "movimentacao_liquida": (
                        "" if p.movimentacao_liquida is None else f"{p.movimentacao_liquida:.2f}"
                    ),
                    "rendimento": "" if p.rendimento is None else f"{p.rendimento:.2f}",
                    "saldo_final": f"{p.saldo_final:.2f}",
                    "origem": p.origem,
                    "competencia_origem": p.competencia_origem,
                    "data_ultima_atualizacao": (
                        p.data_ultima_atualizacao.strftime("%Y-%m-%d")
                        if p.data_ultima_atualizacao
                        else ""
                    ),
                    "linha_origem": p.linha_origem,
                    "celulas_origem": p.celulas_origem,
                }
            )
    return destino


def gerar_auditoria_csv(
    ocorrencias: list[OcorrenciaAuditoria], destino: str | Path
) -> Path:
    """O CSV da auditoria (as ocorrencias que aguardam decisao)."""
    destino = Path(destino)
    destino.parent.mkdir(parents=True, exist_ok=True)
    with destino.open("w", newline="", encoding="utf-8") as arquivo:
        escritor = csv.DictWriter(arquivo, fieldnames=COLUNAS_AUDITORIA)
        escritor.writeheader()
        for o in ocorrencias:
            escritor.writerow(
                {
                    "tipo": o.tipo,
                    "competencia": o.competencia,
                    "valor_encontrado": (
                        "" if o.valor_encontrado is None else f"{o.valor_encontrado:.2f}"
                    ),
                    "valor_esperado": (
                        "" if o.valor_esperado is None else f"{o.valor_esperado:.2f}"
                    ),
                    "celula_origem": o.celula_origem,
                    "mensagem": o.mensagem,
                }
            )
    return destino


def ler_seed_csv(caminho: str | Path) -> list[PosicaoBtgHistorica]:
    """As posicoes gravadas no CSV de seed (a entrada da carga no banco)."""
    caminho = Path(caminho)
    posicoes: list[PosicaoBtgHistorica] = []
    with caminho.open(encoding="utf-8") as arquivo:
        for linha in csv.DictReader(arquivo):
            posicoes.append(
                PosicaoBtgHistorica(
                    competencia=linha["competencia"],
                    saldo_anterior=float(linha["saldo_anterior"] or 0),
                    saldo_final=float(linha["saldo_final"] or 0),
                    aportes=float(linha["aportes"]) if linha["aportes"] else None,
                    resgates=float(linha["resgates"]) if linha["resgates"] else None,
                    movimentacao_liquida=(
                        float(linha["movimentacao_liquida"])
                        if linha["movimentacao_liquida"]
                        else None
                    ),
                    rendimento=float(linha["rendimento"]) if linha["rendimento"] else None,
                    origem=linha["origem"],
                    competencia_origem=linha["competencia_origem"],
                    data_ultima_atualizacao=(
                        date.fromisoformat(linha["data_ultima_atualizacao"])
                        if linha["data_ultima_atualizacao"]
                        else None
                    ),
                    linha_origem=int(linha["linha_origem"] or 0),
                    celulas_origem=linha["celulas_origem"],
                )
            )
    return posicoes


# ===========================================================================
# A CARGA NO BANCO (dry-run por padrao; --aplicar grava)
# ===========================================================================
def _valores_da_linha(p: PosicaoBtgHistorica) -> dict:
    """Os valores da posicao para o upsert (None onde nao veio dado)."""
    return {
        "saldo_anterior": round(p.saldo_anterior, 2),
        "aportes": None if p.aportes is None else round(p.aportes, 2),
        "resgates": None if p.resgates is None else round(p.resgates, 2),
        "movimentacao_liquida": (
            None if p.movimentacao_liquida is None else round(p.movimentacao_liquida, 2)
        ),
        "rendimentos": None if p.rendimento is None else round(p.rendimento, 2),
        "impostos_tarifas": 0.0,
        "saldo_final": round(p.saldo_final, 2),
        "origem": p.origem,
        "data_ultima_atualizacao": p.data_ultima_atualizacao,
    }


def _equacao_fecha(p: PosicaoBtgHistorica) -> tuple[bool, float | None]:
    """O espelho do CHECK `aplicacao_financeira_equacao` do banco.

    Devolve (fecha, saldo_esperado) — o mesmo calculo das tres formas, para
    que a carga ADVERTA a linha que o banco vai recusar (e nao grave nada
    dela): a divergencia vai para a Auditoria, nada e' corrigido sozinho.
    """
    valores = _valores_da_linha(p)
    anterior = valores["saldo_anterior"]
    aportes = valores["aportes"]
    resgates = valores["resgates"]
    movimento = valores["movimentacao_liquida"]
    rendimento = valores["rendimentos"] or 0.0
    impostos = valores["impostos_tarifas"] or 0.0
    saldo = valores["saldo_final"]
    if aportes is not None or resgates is not None:
        esperado = round(anterior + (aportes or 0.0) + rendimento - (resgates or 0.0) - impostos, 2)
    elif movimento is not None:
        esperado = round(anterior + movimento + rendimento - impostos, 2)
    else:
        esperado = round(anterior + rendimento - impostos, 2)
    return abs(esperado - saldo) <= 0.02, esperado


def _estado_do_banco(conexao, condominio_id: str) -> dict[str, dict]:
    """As posicoes de BTG que ja estao no banco (por competencia)."""
    with conexao.cursor() as cursor:
        cursor.execute(
            "select c.ano, c.mes, ac.saldo_anterior, ac.aportes, ac.rendimentos,"
            "       ac.resgates, ac.movimentacao_liquida, ac.saldo_final, ac.origem"
            "  from public.aplicacao_financeira_competencia ac"
            "  join public.competencias c on c.id = ac.competencia_id"
            "  join public.fundos f on f.id = ac.aplicacao_id"
            " where ac.condominio_id = %s and f.natureza = 'aplicacao_financeira'",
            (condominio_id,),
        )
        return {
            f"{linha[0]:04d}-{linha[1]:02d}": {
                "saldo_anterior": linha[2],
                "aportes": linha[3],
                "rendimentos": linha[4],
                "resgates": linha[5],
                "movimentacao_liquida": linha[6],
                "saldo_final": linha[7],
                "origem": linha[8],
            }
            for linha in cursor.fetchall()
        }


def _id_da_aplicacao(conexao, condominio_id: str) -> str:
    """A aplicacao que recebe a conta do BTG (o APL vinculado ao Fundo)."""
    from .texto import para_casamento

    with conexao.cursor() as cursor:
        cursor.execute(
            "select id, nome from public.fundos"
            " where condominio_id = %s and natureza = 'aplicacao_financeira' and ativo"
            " order by codigo",
            (condominio_id,),
        )
        linhas = cursor.fetchall()
    if not linhas:
        raise RuntimeError("o condominio nao tem nenhuma aplicacao financeira cadastrada")
    if len(linhas) > 1:
        # a conta do BTG inteira vai para UMA aplicacao (a primeira por codigo)
        pass
    return str(linhas[0][0])


def carregar_no_banco(
    conexao,
    condominio_id: str,
    posicoes: list[PosicaoBtgHistorica],
    limite_inicio: str = "2025-05",
    limite_fim: str = "2026-08",
    aplicar: bool = False,
) -> dict:
    """A carga do seed no banco: DRY-RUN por padrao.

    Sem `aplicar`, devolve o relatorio do que seria inserido/atualizado
    (nada e' gravado). Com `aplicar`, grava (upsert por
    competencia/aplicacao, criando as competencias que faltam) numa unica
    transacao e confere a CONTINUIDADE com o extrato real (o saldo
    anterior de 09/2026 tem de ser o saldo final de 08/2026 do seed: se
    divergir, vai para o relatorio SEM corrigir).
    """
    from .promocao import id_competencia

    selecionadas = [p for p in posicoes if limite_inicio <= p.competencia <= limite_fim]
    estado = _estado_do_banco(conexao, condominio_id)
    aplicacao_id = _id_da_aplicacao(conexao, condominio_id)

    insercoes: list[dict] = []
    atualizacoes: list[dict] = []
    competencias_criadas: list[str] = []

    with conexao.cursor() as cursor:
        for p in selecionadas:
            ano, mes = int(p.competencia[:4]), int(p.competencia[5:7])
            cursor.execute(
                "select id from public.competencias"
                " where condominio_id = %s and ano = %s and mes = %s",
                (condominio_id, ano, mes),
            )
            existe = cursor.fetchone() is not None
            if not existe:
                competencias_criadas.append(p.competencia)

            valores = _valores_da_linha(p)
            anterior = estado.get(p.competencia)
            destino = atualizacoes if anterior else insercoes
            destino.append(
                {
                    "competencia": p.competencia,
                    "saldo_anterior": valores["saldo_anterior"],
                    "aportes": valores["aportes"],
                    "resgates": valores["resgates"],
                    "movimentacao_liquida": valores["movimentacao_liquida"],
                    "rendimentos": valores["rendimentos"],
                    "saldo_final": valores["saldo_final"],
                    "origem": valores["origem"],
                    "linha_origem": p.linha_origem,
                    "antes": anterior,
                }
            )

    linhas_recusadas: list[dict] = []
    for p in selecionadas:
        fecha, esperado = _equacao_fecha(p)
        if fecha:
            continue
        linhas_recusadas.append(
            {
                "competencia": p.competencia,
                "saldo_encontrado": round(p.saldo_final, 2),
                "saldo_esperado": esperado,
                "mensagem": (
                    "a equacao da aplicacao NAO fecha: o banco vai RECUSAR "
                    "esta linha (o CHECK `aplicacao_financeira_equacao`); "
                    "ela NAO e' gravada — vai para a Auditoria, nada e' "
                    "corrigido sozinho"
                ),
            }
        )

    relatorio = {
        "modo": "aplicar" if aplicar else "dry_run",
        "limite_inicio": limite_inicio,
        "limite_fim": limite_fim,
        "competencias_no_seed": len(selecionadas),
        "competencias_fora_do_limite": len(posicoes) - len(selecionadas),
        "insercoes": insercoes,
        "atualizacoes": atualizacoes,
        "competencias_criadas": competencias_criadas,
        "linhas_que_o_banco_recusa": linhas_recusadas,
        "ocorrencias": [],
    }

    if not aplicar:
        return relatorio

    recusadas: set[str] = {r["competencia"] for r in linhas_recusadas}
    aplicacao_id_final = aplicacao_id
    for p in selecionadas:
        if p.competencia in recusadas:
            # a linha que nao fecha a equacao vai para a Auditoria (e para
            # o relatorio): o banco a recusaria — nada e' corrigido sozinho
            continue
        ano, mes = int(p.competencia[:4]), int(p.competencia[5:7])
        competencia_id = id_competencia(conexao, condominio_id, ano, mes)
        valores = _valores_da_linha(p)
        with conexao.cursor() as cursor:
            # o savepoint (SQL puro — o psycopg2 nao expõe o metodo) isola a
            # linha: se o banco recusar (o CHECK e' a ultima palavra), o que
            # ja foi gravado fica e a linha recusada vai para o relatorio
            cursor.execute("savepoint linha_btg")
            try:
                cursor.execute(
                        "insert into public.aplicacao_financeira_competencia ("
                        " condominio_id, competencia_id, aplicacao_id, saldo_anterior,"
                        " aportes, rendimentos, resgates, impostos_tarifas,"
                        " movimentacao_liquida, origem, data_ultima_atualizacao, saldo_final,"
                        " fonte_id, linha_origem"
                        ") values (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, null, %s)"
                        " on conflict (competencia_id, aplicacao_id) do update set"
                        "   saldo_anterior = excluded.saldo_anterior,"
                        "   aportes = excluded.aportes,"
                        "   rendimentos = excluded.rendimentos,"
                        "   resgates = excluded.resgates,"
                        "   impostos_tarifas = excluded.impostos_tarifas,"
                        "   movimentacao_liquida = excluded.movimentacao_liquida,"
                        "   origem = excluded.origem,"
                        "   data_ultima_atualizacao = excluded.data_ultima_atualizacao,"
                        "   saldo_final = excluded.saldo_final",
                        (
                            condominio_id,
                            competencia_id,
                            aplicacao_id_final,
                            valores["saldo_anterior"],
                            valores["aportes"],
                            valores["rendimentos"],
                            valores["resgates"],
                            valores["impostos_tarifas"],
                            valores["movimentacao_liquida"],
                            valores["origem"],
                            valores["data_ultima_atualizacao"],
                            valores["saldo_final"],
                            p.linha_origem,
                        ),
                    )
            except Exception as erro:  # noqa: BLE001 — o erro e' registrado
                # desfai SO a linha (o savepoint): o resto da carga segue
                cursor.execute("rollback to savepoint linha_btg")
                recusadas.add(p.competencia)
                relatorio["ocorrencias"].append(
                    OcorrenciaAuditoria(
                        tipo="linha_recusada_pelo_banco",
                        competencia=p.competencia,
                        valor_encontrado=valores["saldo_final"],
                        valor_esperado=None,
                        celula_origem=p.celulas_origem,
                        mensagem=(
                            f"o banco recusou a linha ({erro}) — NAO e' gravada; "
                            "vai para a Auditoria, nada e' corrigido sozinho"
                        ),
                    )
                )

    # --- a conferencia de continuidade (08/2026 do seed -> 09/2026 real) ---
    ano, mes = 2026, 9
    with conexao.cursor() as cursor:
        cursor.execute(
            "select ac.saldo_anterior from public.aplicacao_financeira_competencia ac"
            "  join public.competencias c on c.id = ac.competencia_id"
            "  join public.fundos f on f.id = ac.aplicacao_id"
            " where ac.condominio_id = %s and f.natureza = 'aplicacao_financeira'"
            "   and c.ano = %s and c.mes = %s and ac.origem = 'extrato'",
            (condominio_id, ano, mes),
        )
        linha = cursor.fetchone()
    if linha and linha[0] is not None:
        do_seed = next((p for p in selecionadas if p.competencia == "2026-08"), None)
        if do_seed and abs(float(linha[0]) - do_seed.saldo_final) > 0.02:
            relatorio["ocorrencias"].append(
                OcorrenciaAuditoria(
                    tipo="continuidade_extrato_real",
                    competencia="2026-09",
                    valor_encontrado=float(linha[0]),
                    valor_esperado=do_seed.saldo_final,
                    celula_origem=do_seed.celulas_origem,
                    mensagem=(
                        f"o saldo anterior do extrato real de 09/2026 "
                        f"({float(linha[0]):.2f}) nao e' o saldo final de 08/2026 "
                        f"do seed ({do_seed.saldo_final:.2f}) — nao corrigido"
                    ),
                )
            )

    conexao.commit()
    return relatorio
