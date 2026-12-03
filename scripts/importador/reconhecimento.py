"""Motor de reconhecimento de lancamentos (ETAPA E5.2A).

Regras determinísticas para identificar, a partir de um lançamento extraído,
o fundo, a rubrica e a unidade — com nível de confiança explícito.

Nenhuma escrita no Supabase acontece aqui. As referências (contas de origem,
rubricas, aliases, fundos, unidades) são recebidas como parâmetro e podem vir
de uma consulta somente-leitura ao banco ou de um arquivo de referência local.

Estados de reconhecimento:
  * CONFIRMADO  — correspondência sustentada por evidência suficiente
  * PROVAVEL    — consistente, mas ainda não validada (ex.: prefixo do código)
  * DESCONHECIDO — não há evidência suficiente
  * AMBIGUO     — duas ou mais interpretações possíveis
"""
from __future__ import annotations

import re
from dataclasses import dataclass, field
from typing import Any


@dataclass
class ReferenciaContaOrigem:
    """Uma conta de origem cadastrada (código contábil da administradora)."""
    codigo: str
    descricao_origem: str
    fundo_id: str
    fundo_codigo: str
    rubrica_id: str | None
    rubrica_codigo: str | None
    status: str  # 'sugerida' | 'confirmada'


@dataclass
class ReferenciaRubrica:
    """Uma rubrica canônica."""
    id: str
    codigo: str
    nome: str
    natureza: str  # 'receita' | 'despesa' | 'transferencia' | 'patrimonio'
    fundo_padrao_id: str | None


@dataclass
class ReferenciaFundo:
    """Um fundo financeiro."""
    id: str
    codigo: str
    nome: str
    natureza: str
    prefixo_conta: str | None


@dataclass
class ReferenciaAlias:
    """Um alias (ponte entre taxonomias)."""
    fonte: str  # 'extrato' | 'planilha_resumo' | 'balancete' | 'manual'
    alias: str
    contexto: str | None
    rubrica_id: str
    rubrica_codigo: str
    prioridade: int


@dataclass
class ReferenciaUnidade:
    """Uma unidade do condomínio."""
    id: str
    numero: str


@dataclass
class Referencias:
    """Todas as referências disponíveis para o reconhecimento."""
    contas_origem: dict[str, ReferenciaContaOrigem] = field(default_factory=dict)
    #: índice por (alias_normalizado, contexto) -> lista de aliases
    aliases: dict[tuple[str, str | None], list[ReferenciaAlias]] = field(default_factory=dict)
    #: índice por alias_normalizado (sem contexto) -> lista de aliases
    aliases_sem_contexto: dict[str, list[ReferenciaAlias]] = field(default_factory=dict)
    rubricas: dict[str, ReferenciaRubrica] = field(default_factory=dict)
    fundos: dict[str, ReferenciaFundo] = field(default_factory=dict)
    fundos_por_codigo: dict[str, ReferenciaFundo] = field(default_factory=dict)
    fundos_por_prefixo: dict[str, ReferenciaFundo] = field(default_factory=dict)
    unidades: dict[str, ReferenciaUnidade] = field(default_factory=dict)
    unidades_por_numero: dict[str, ReferenciaUnidade] = field(default_factory=dict)


#: Prefixo do código de conta -> código do fundo (heurística de fallback).
#: A ambiguidade 1/10/15/19 é documentada; o prefixo serve só como fallback.
PREFIXO_PARA_FUNDO = {
    "1": "CC",   # Conta Condomínio
    "2": "BENF", # Benfeitorias
    "3": "FR",   # Fundo de Reserva
    "10": "PA",  # Porta Automática
    "15": "PINT",# Manutenção de Pintura
    "19": "SAL", # Salão de Festas
}


def _normalizar(texto: str) -> str:
    """Normaliza para comparação (sem acento, maiúsculo, espaços colapsados)."""
    import unicodedata

    texto = unicodedata.normalize("NFKD", texto)
    texto = "".join(c for c in texto if not unicodedata.combining(c))
    texto = texto.upper()
    texto = re.sub(r"\s+", " ", texto).strip()
    return texto


def _extrair_prefixo_codigo(codigo: str) -> str:
    """Extrai o prefixo numérico do código de conta (antes da primeira não-dígito)."""
    match = re.match(r"^(\d+)", codigo or "")
    return match.group(1) if match else ""


def reconhecer_lancamento(
    codigo_conta: str,
    descricao_conta: str,
    historico: str,
    valor: float,
    tipo_movimento: str,
    referencias: Referencias,
) -> dict[str, Any]:
    """Reconhece fundo, rubrica e unidade de um lançamento.

    Devolve um dicionário com:
      - fundo_id, fundo_codigo
      - rubrica_id, rubrica_codigo
      - unidade_id, unidade_numero
      - status_reconhecimento (CONFIRMADO | PROVAVEL | DESCONHECIDO | AMBIGUO)
      - confianca (0.0 .. 1.0)
      - alertas (list[str])
    """
    alertas: list[str] = []
    codigo = (codigo_conta or "").strip()
    descricao = (descricao_conta or "").strip()
    historico_norm = _normalizar(historico)
    descricao_norm = _normalizar(descricao)

    # =======================================================================
    # 1. Código exato cadastrado em contas_origem (evidência mais forte)
    # =======================================================================
    conta = referencias.contas_origem.get(codigo)
    if conta is not None:
        if conta.status == "confirmada":
            status = "CONFIRMADO"
            confianca = 1.0
        else:
            status = "PROVAVEL"
            confianca = 0.8
            alertas.append(f"conta '{codigo}' com status sugerida (não confirmada por humano)")

        fundo = referencias.fundos.get(conta.fundo_id)
        rubrica = referencias.rubricas.get(conta.rubrica_id) if conta.rubrica_id else None

        unidade_id = None
        unidade_numero = None
        achado_unidade = re.search(
            r"\b(?:RC\.UN|UN|UNID\.|ANTECIP\.UN|DECOB)\s*\.?\s*(\d{3,6})\b",
            historico,
            re.IGNORECASE,
        )
        if achado_unidade:
            numero = achado_unidade.group(1).lstrip("0") or "0"
            unidade = referencias.unidades_por_numero.get(numero)
            if unidade:
                unidade_id = unidade.id
                unidade_numero = unidade.numero
            else:
                alertas.append(f"unidade {numero} detectada no histórico mas não cadastrada")

        return {
            "fundo_id": conta.fundo_id,
            "fundo_codigo": conta.fundo_codigo,
            "rubrica_id": conta.rubrica_id,
            "rubrica_codigo": conta.rubrica_codigo,
            "unidade_id": unidade_id,
            "unidade_numero": unidade_numero,
            "status_reconhecimento": status,
            "confianca": confianca,
            "alertas": alertas,
        }

    # =======================================================================
    # 2. Alias exato da descrição (fonte 'extrato')
    # =======================================================================
    chave_alias = (descricao_norm, None)
    aliases_candidatos = referencias.aliases.get(chave_alias, [])
    if not aliases_candidatos:
        # tentar sem contexto
        aliases_candidatos = referencias.aliases_sem_contexto.get(descricao_norm, [])

    if aliases_candidatos:
        # Se há mais de um alias com o mesmo nome mas contextos diferentes -> AMBÍGUO
        contexto_do_historico = _extrair_contexto_historico(historico_norm)
        aliases_com_contexto = [
            a for a in aliases_candidatos
            if a.contexto is None or a.contexto == contexto_do_historico
        ]
        # Inicializar sempre: no ramo AMBIGUO nao ha um alias unico escolhido.
        alias = aliases_com_contexto[0] if aliases_com_contexto else aliases_candidatos[0]
        fundo = None
        rubrica_id = None
        rubrica_codigo = None
        if len(aliases_com_contexto) > 1:
            status = "AMBIGUO"
            confianca = 0.4
            alertas.append(
                f"descrição '{descricao}' tem múltiplos aliases com contextos diferentes"
            )
            # Na ambiguidade, nao escolher rubrica/fundo: manter nao resolvido.
        else:
            alias = aliases_com_contexto[0]
            status = "CONFIRMADO"
            confianca = 0.95
            rubrica = referencias.rubricas.get(alias.rubrica_id)
            rubrica_id = alias.rubrica_id
            rubrica_codigo = alias.rubrica_codigo
            if rubrica and rubrica.fundo_padrao_id:
                fundo = referencias.fundos.get(rubrica.fundo_padrao_id)
            elif conta is not None:
                fundo = referencias.fundos.get(conta.fundo_id)

        return {
            "fundo_id": fundo.id if fundo else None,
            "fundo_codigo": fundo.codigo if fundo else None,
            "rubrica_id": rubrica_id,
            "rubrica_codigo": rubrica_codigo,
            "unidade_id": None,
            "unidade_numero": None,
            "status_reconhecimento": status,
            "confianca": confianca,
            "alertas": alertas,
        }

    # =======================================================================
    # 3. Prefixo do código -> fundo (heurística de fallback)
    # =======================================================================
    prefixo = _extrair_prefixo_codigo(codigo)
    fundo_por_prefixo = None
    if prefixo:
        # tentar prefixo exato primeiro
        if prefixo in referencias.fundos_por_prefixo:
            fundo_por_prefixo = referencias.fundos_por_prefixo[prefixo]
        else:
            # tentar prefixos mais curtos (1, 10, 15, 19 começam com '1')
            for tamanho in range(len(prefixo) - 1, 0, -1):
                cand = prefixo[:tamanho]
                if cand in referencias.fundos_por_prefixo:
                    fundo_por_prefixo = referencias.fundos_por_prefixo[cand]
                    alertas.append(
                        f"prefixo '{prefixo}' não mapeado direto; usado '{cand}' como fallback"
                    )
                    break

    if fundo_por_prefixo:
        status = "PROVAVEL"
        confianca = 0.6
        alertas.append(
            f"fundo '{fundo_por_prefixo.codigo}' inferido pelo prefixo '{prefixo}' do código "
            f"(heurística — não é correspondência exata da conta)"
        )
        return {
            "fundo_id": fundo_por_prefixo.id,
            "fundo_codigo": fundo_por_prefixo.codigo,
            "rubrica_id": None,
            "rubrica_codigo": None,
            "unidade_id": None,
            "unidade_numero": None,
            "status_reconhecimento": status,
            "confianca": confianca,
            "alertas": alertas,
        }

    # =======================================================================
    # 4. Não reconhecido
    # =======================================================================
    alertas.append(
        f"código '{codigo}' / descrição '{descricao}' não reconhecidos em nenhuma referência"
    )
    return {
        "fundo_id": None,
        "fundo_codigo": None,
        "rubrica_id": None,
        "rubrica_codigo": None,
        "unidade_id": None,
        "unidade_numero": None,
        "status_reconhecimento": "DESCONHECIDO",
        "confianca": 0.0,
        "alertas": alertas,
    }


def _extrair_contexto_historico(historico_norm: str) -> str | None:
    """Extrai o contexto do histórico para desambiguar aliases (ex.: 'receita:1052')."""
    # contexto vem como 'receita:1052' ou 'despesa:1642' no historico normalizado
    match = re.search(r"(receita|despesa):(\d+)", historico_norm)
    if match:
        return f"{match.group(1)}:{match.group(2)}"
    # se tem 'CONSUMO DE AGUA' no histórico, tentar inferir pelo valor/tipo
    if "CONSUMO DE AGUA" in historico_norm:
        return None  # ambíguo sem contexto extra
    return None


def classificar_ambiguidade_consumo_agua(
    codigo_conta: str,
    tipo_movimento: str,
    referencias: Referencias,
) -> dict[str, Any]:
    """Teste obrigatório de ambiguidade: CONSUMO DE ÁGUA pode ser receita (1052)
    ou despesa (1642) dependendo do contexto.

    Não resolve automaticamente: marca como AMBIGUO quando há dúvida real.
    """
    codigo = (codigo_conta or "").strip()
    descricao_norm = _normalizar("CONSUMO DE AGUA")

    # Se o código é 1052 (receita) ou 1642 (despesa), é confirmado pelo código
    conta = referencias.contas_origem.get(codigo)
    if conta is not None:
        if conta.rubrica_id:
            rubrica = referencias.rubricas.get(conta.rubrica_id)
            if rubrica:
                return {
                    "status_reconhecimento": "CONFIRMADO",
                    "confianca": 1.0,
                    "rubrica_id": rubrica.id,
                    "rubrica_codigo": rubrica.codigo,
                    "fundo_id": conta.fundo_id,
                    "fundo_codigo": conta.fundo_codigo,
                    "alertas": [],
                }

    # Código não cadastrado mas descrição é CONSUMO DE AGUA -> AMBÍGUO
    if descricao_norm == _normalizar("CONSUMO DE AGUA"):
        return {
            "status_reconhecimento": "AMBIGUO",
            "confianca": 0.4,
            "rubrica_id": None,
            "rubrica_codigo": None,
            "fundo_id": None,
            "fundo_codigo": None,
            "alertas": [
                "CONSUMO DE AGUA é ambíguo: receita (código 1052) ou despesa (código 1642); "
                "necessário contexto do histórico ou confirmação humana"
            ],
        }

    return {
        "status_reconhecimento": "DESCONHECIDO",
        "confianca": 0.0,
        "rubrica_id": None,
        "rubrica_codigo": None,
        "fundo_id": None,
        "fundo_codigo": None,
        "alertas": ["código não cadastrado e descrição não é CONSUMO DE AGUA"],
    }


def agrupar_por_codigo(
    registros: list[dict[str, Any]],
) -> dict[str, list[dict[str, Any]]]:
    """Agrupa registros por código de conta (para detecção de padrões recorrentes)."""
    grupos: dict[str, list[dict[str, Any]]] = {}
    for registro in registros:
        codigo = registro.get("codigo_conta", "")
        grupos.setdefault(codigo, []).append(registro)
    return grupos
