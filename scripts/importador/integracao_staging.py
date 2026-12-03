# -*- coding: utf-8 -*-
"""Integracao entre o processamento automatico e o staging (E6.6.4.3).

Este modulo traduz o resultado da extracao automatica
(`processamento_documentos` / `processamento_itens`) em registros de
`staging_lancamentos`, **sem** criar lancamentos, **sem** aprovar staging
e **sem** conciliar.

Duas camadas:

  1. `planejar()` — funcao pura, sem banco. Recebe o documento processado,
     a competencia, o `importacao_id` e os itens extraidos, e devolve um
     `PlanoIntegracao` com o que pode ir para o staging e o que fica como
     pendencia (com o motivo). E' esta camada que os testes exercitam com
     fixtures artificiais.

  2. `gravar_plano()` — persiste o plano com idempotencia real:
     - `UNIQUE (processamento_item_id) WHERE processamento_item_id IS NOT NULL`
       impede que um item de processamento vire dois registros de staging;
     - `UNIQUE (importacao_id, chave_natural)` (ja existente) impede a
       duplicata do mesmo fato contabil na mesma importacao;
     - quando o reprocessamento apaga os itens (e a FK os desliga), o
       vinculo e' refeito pela chave natural em vez de criar outro
       registro.

Regras inviolaveis desta camada:

  * `condominio_id` vem SEMPRE do documento processado, nunca do item, e
    todo item precisa pertencer ao mesmo condominio do documento — caso
    contrario `ErroTenant` e' levantado e nada e' gravado.
  * `desconhecido` nao e' promovido: permanece pendencia de classificacao.
  * `inferido` e' promovido com `classificacao_origem = 'inferido'` e
    mensagem explicita de que depende de validacao humana.
  * Cada tipo documental tem o seu destino. Somente `extrato` (linha de
    conta corrente) gera staging de lancamento nesta etapa. Balancete
    (composicao de saldos), despesas locais (caixa local) e BTG
    (aplicacao) nao sao lancamentos de conta corrente e ficam pendentes,
    o que tambem evita a duplicidade entre eles.
"""

from __future__ import annotations

import copy
import hashlib
import json
import re
import unicodedata
from dataclasses import dataclass, field
from datetime import date, datetime
from typing import Any, Iterable, Sequence

#: O unico tipo documental que gera linha de staging nesta etapa.
TIPO_EXTRATO = "extrato"

#: Tipos documentais conhecidos que NAO geram lancamento de conta corrente.
TIPOS_SEM_LANCAMENTO = frozenset(
    {"balancete", "despesas_locais", "caixa_local", "extrato_aplicacao", "aplicacao_btg"}
)

#: Motivos de pendencia (vocabulario fechado, usado nos relatorios e testes).
MOTIVO_CONTA_DESCONHECIDA = "conta_desconhecida"
MOTIVO_TIPO_DOCUMENTAL = "tipo_documental_sem_lancamento"
MOTIVO_VALOR_AUSENTE = "valor_ausente"
MOTIVO_MOVIMENTO_INDETERMINADO = "tipo_movimento_indeterminado"
MOTIVO_COMPETENCIA_AUSENTE = "competencia_ausente"
MOTIVO_IMPORTACAO_AUSENTE = "importacao_ausente"
MOTIVO_CLASSIFICACAO_INVALIDA = "classificacao_invalida"

#: Classificacoes aceitas vindas de `processamento_itens.classificacao`.
CLASSIFICACOES_VALIDAS = ("reconhecido", "inferido", "desconhecido")

MENSAGEM_INFERIDO = "inferido: requer validacao humana antes da aprovacao"

_RE_ESPACOS = re.compile(r"\s+")


class ErroIntegracao(RuntimeError):
    """Falha de contrato na integracao (nada deve ser gravado)."""


class ErroTenant(ErroIntegracao):
    """Item e documento de condominios diferentes."""


# ---------------------------------------------------------------------------
# Estruturas de entrada
# ---------------------------------------------------------------------------


@dataclass(frozen=True)
class DocumentoProcessado:
    """Uma linha de `processamento_documentos` relevante para o mapeamento."""

    id: str
    condominio_id: str
    fonte_id: str
    competencia_id: str | None
    tipo_documento: str
    hash_sha256: str
    parser_versao: str = ""


@dataclass(frozen=True)
class Competencia:
    """Uma linha de `competencias` (ano/mes sao o que o staging exige)."""

    id: str
    condominio_id: str
    ano: int
    mes: int


@dataclass(frozen=True)
class ItemProcessado:
    """Uma linha de `processamento_itens`."""

    id: str
    condominio_id: str
    ordem: int
    classificacao: str
    dados: dict[str, Any] = field(default_factory=dict)
    linha_origem: int | None = None
    codigo_conta: str | None = None
    descricao_origem: str | None = None
    fundo_sugerido_id: str | None = None
    rubrica_sugerida_id: str | None = None
    confianca: float | None = None
    chave_natural: str | None = None


# ---------------------------------------------------------------------------
# Estruturas de saida
# ---------------------------------------------------------------------------


@dataclass(frozen=True)
class LancamentoStaging:
    """Um registro pronto para `staging_lancamentos` (nunca um lancamento)."""

    condominio_id: str
    fonte_id: str
    importacao_id: str
    competencia_ano: int
    competencia_mes: int
    linha_origem: int
    texto_origem: str
    data_lancamento: date | None
    codigo_conta: str | None
    descricao_conta: str | None
    historico: str | None
    documento: str | None
    valor: float
    tipo_movimento: str
    fundo_sugerido_id: str | None
    rubrica_sugerida_id: str | None
    confianca: float | None
    chave_natural: str
    numero_ocorrencia: int
    status: str
    mensagem: str | None
    processamento_id: str
    processamento_item_id: str
    classificacao_origem: str
    dados_origem: dict[str, Any]

    def parametros(self) -> tuple[Any, ...]:
        """Os valores na ordem em que `gravar_plano` os envia ao Postgres."""
        return (
            self.importacao_id,
            self.fonte_id,
            self.condominio_id,
            self.competencia_ano,
            self.competencia_mes,
            self.linha_origem,
            self.texto_origem,
            self.data_lancamento,
            self.codigo_conta,
            self.descricao_conta,
            self.historico,
            self.documento,
            self.valor,
            self.tipo_movimento,
            self.fundo_sugerido_id,
            self.rubrica_sugerida_id,
            self.confianca,
            self.chave_natural,
            self.numero_ocorrencia,
            self.status,
            self.mensagem,
            self.processamento_id,
            self.processamento_item_id,
            self.classificacao_origem,
            json.dumps(self.dados_origem, ensure_ascii=False, sort_keys=True, default=str),
        )


@dataclass(frozen=True)
class Pendencia:
    """Item que NAO vai para o staging, com o motivo explicito."""

    item_ordem: int
    item_id: str
    motivo: str
    detalhe: str = ""


@dataclass
class PlanoIntegracao:
    """O resultado do planejamento de um documento."""

    documento: DocumentoProcessado
    promoviveis: list[LancamentoStaging] = field(default_factory=list)
    pendencias: list[Pendencia] = field(default_factory=list)

    @property
    def total_itens(self) -> int:
        return len(self.promoviveis) + len(self.pendencias)

    def resumo(self) -> dict[str, Any]:
        por_motivo: dict[str, int] = {}
        for pendencia in self.pendencias:
            por_motivo[pendencia.motivo] = por_motivo.get(pendencia.motivo, 0) + 1
        return {
            "processamento_id": self.documento.id,
            "tipo_documento": self.documento.tipo_documento,
            "total_itens": self.total_itens,
            "promoviveis": len(self.promoviveis),
            "pendencias": len(self.pendencias),
            "pendencias_por_motivo": por_motivo,
        }


# ---------------------------------------------------------------------------
# Normalizacao e chaves
# ---------------------------------------------------------------------------


def normalizar_texto(valor: Any) -> str:
    """Texto comparavel: sem acento, maiusculo e com espacos colapsados."""
    if valor is None:
        return ""
    texto = unicodedata.normalize("NFD", str(valor))
    texto = "".join(c for c in texto if unicodedata.category(c) != "Mn")
    texto = texto.upper().strip()
    return _RE_ESPACOS.sub(" ", texto)


def interpretar_data(valor: Any) -> date | None:
    """Le a data como o documento escreve (dd/mm/aaaa ou aaaa-mm-dd)."""
    if valor is None or valor == "":
        return None
    if isinstance(valor, date):
        return valor
    texto = str(valor).strip()
    for formato in ("%d/%m/%Y", "%d-%m-%Y", "%Y-%m-%d", "%d/%m/%y"):
        try:
            return datetime.strptime(texto, formato).date()
        except ValueError:
            continue
    return None


def _numero(valor: Any) -> float | None:
    """Converte valor monetario tolerando texto e virgula decimal."""
    if valor is None or valor == "":
        return None
    if isinstance(valor, (int, float)):
        return float(valor)
    texto = str(valor).strip().replace("R$", "").replace(" ", "")
    if "," in texto and "." in texto:
        texto = texto.replace(".", "").replace(",", ".")
    elif "," in texto:
        texto = texto.replace(",", ".")
    try:
        return float(texto)
    except ValueError:
        return None


def ler_movimento(dados: dict[str, Any]) -> tuple[str, float] | None:
    """Descobre (tipo_movimento, valor) a partir dos dados da extracao.

    Devolve `None` quando a natureza do movimento nao e' determinavel — o
    que e' o caso das linhas de PDF/CSV, em que a extracao nao separa
    debito de credito.
    """
    debito = _numero(dados.get("debito"))
    credito = _numero(dados.get("credito"))
    if debito:
        return ("debito", abs(debito))
    if credito:
        return ("credito", abs(credito))
    tipo = dados.get("tipo_movimento")
    valor = _numero(dados.get("valor"))
    if tipo in ("credito", "debito") and valor:
        return (str(tipo), abs(valor))
    return None


def tupla_semantica(
    competencia_ano: int,
    competencia_mes: int,
    codigo_conta: str | None,
    data_lancamento: date | None,
    documento: str | None,
    tipo_movimento: str,
    valor: float,
    historico: str | None,
) -> str:
    """A tupla que identifica o fato contabil (ver AGENTS.md)."""
    return "|".join(
        [
            f"{competencia_ano:04d}-{competencia_mes:02d}",
            normalizar_texto(codigo_conta),
            data_lancamento.isoformat() if data_lancamento else "",
            normalizar_texto(documento),
            tipo_movimento,
            f"{valor:.2f}",
            normalizar_texto(historico),
        ]
    )


def chave_semantica(tupla: str) -> str:
    """O sha256 da tupla, sem o numero da ocorrencia."""
    return hashlib.sha256(tupla.encode("utf-8")).hexdigest()


def montar_chave_natural(tupla_hash: str, numero_ocorrencia: int) -> str:
    """`chave_natural = sha256(tupla + '#' + numero_ocorrencia)`."""
    return hashlib.sha256(f"{tupla_hash}#{numero_ocorrencia}".encode("utf-8")).hexdigest()


# ---------------------------------------------------------------------------
# Planejamento (puro)
# ---------------------------------------------------------------------------


def motivo_tipo_documental(tipo_documento: str) -> str | None:
    """Motivo para o tipo documental nao gerar staging, ou `None` se gera."""
    tipo = normalizar_texto(tipo_documento).lower()
    if tipo == TIPO_EXTRATO:
        return None
    return MOTIVO_TIPO_DOCUMENTAL


def _texto_origem(item: ItemProcessado, dados: dict[str, Any]) -> str:
    """`texto_origem` e' NOT NULL: sempre ha um texto util para o revisor."""
    for candidato in (
        item.descricao_origem,
        dados.get("historico"),
        dados.get("texto"),
        dados.get("descricao"),
    ):
        texto = (str(candidato).strip() if candidato is not None else "")
        if texto:
            return texto
    return json.dumps(dados, ensure_ascii=False, sort_keys=True)


def _dados_origem(
    documento: DocumentoProcessado, item: ItemProcessado
) -> dict[str, Any]:
    """Preserva a extracao original e a rastreabilidade do vinculo."""
    return {
        "processamento_id": documento.id,
        "processamento_item_id": item.id,
        "tipo_documento": documento.tipo_documento,
        "hash_documento": documento.hash_sha256,
        "parser_versao": documento.parser_versao,
        "classificacao": item.classificacao,
        "chave_natural_item": item.chave_natural,
        "ordem_item": item.ordem,
        "dados": copy.deepcopy(item.dados),
    }


def planejar(
    documento: DocumentoProcessado,
    competencia: Competencia | None,
    importacao_id: str | None,
    itens: Sequence[ItemProcessado],
) -> PlanoIntegracao:
    """Decide, item a item, o que vai para o staging e o que fica pendente.

    Nao toca no banco. Levanta `ErroTenant` se algum item for de outro
    condominio (nesse caso, nada deve ser gravado).
    """
    for item in itens:
        if item.condominio_id != documento.condominio_id:
            raise ErroTenant(
                f"item {item.id} do condominio {item.condominio_id} nao pertence "
                f"ao documento {documento.id} do condominio {documento.condominio_id}"
            )
    if competencia is not None and competencia.condominio_id != documento.condominio_id:
        raise ErroTenant(
            f"competencia {competencia.id} do condominio {competencia.condominio_id} "
            f"nao pertence ao documento {documento.id} do condominio {documento.condominio_id}"
        )

    plano = PlanoIntegracao(documento=documento)

    motivo_bloqueio: str | None = None
    detalhe_bloqueio = ""
    if motivo_tipo_documental(documento.tipo_documento):
        motivo_bloqueio = MOTIVO_TIPO_DOCUMENTAL
        detalhe_bloqueio = documento.tipo_documento
    elif competencia is None:
        motivo_bloqueio = MOTIVO_COMPETENCIA_AUSENTE
        detalhe_bloqueio = f"competencia_id={documento.competencia_id}"
    elif not importacao_id:
        motivo_bloqueio = MOTIVO_IMPORTACAO_AUSENTE
        detalhe_bloqueio = f"fonte_id={documento.fonte_id}"

    if motivo_bloqueio:
        plano.pendencias = [
            Pendencia(
                item_ordem=item.ordem,
                item_id=item.id,
                motivo=motivo_bloqueio,
                detalhe=detalhe_bloqueio,
            )
            for item in itens
        ]
        return plano

    assert competencia is not None and importacao_id is not None
    ocorrencias: dict[str, int] = {}

    for item in sorted(itens, key=lambda i: (i.ordem, i.id)):
        if item.classificacao not in CLASSIFICACOES_VALIDAS:
            plano.pendencias.append(
                Pendencia(
                    item_ordem=item.ordem,
                    item_id=item.id,
                    motivo=MOTIVO_CLASSIFICACAO_INVALIDA,
                    detalhe=str(item.classificacao),
                )
            )
            continue

        if item.classificacao == "desconhecido":
            plano.pendencias.append(
                Pendencia(
                    item_ordem=item.ordem,
                    item_id=item.id,
                    motivo=MOTIVO_CONTA_DESCONHECIDA,
                    detalhe=str(item.codigo_conta or ""),
                )
            )
            continue

        dados = item.dados or {}
        movimento = ler_movimento(dados)
        if movimento is None:
            plano.pendencias.append(
                Pendencia(
                    item_ordem=item.ordem,
                    item_id=item.id,
                    motivo=MOTIVO_MOVIMENTO_INDETERMINADO,
                )
            )
            continue

        tipo_movimento, valor = movimento
        if not valor:
            plano.pendencias.append(
                Pendencia(
                    item_ordem=item.ordem,
                    item_id=item.id,
                    motivo=MOTIVO_VALOR_AUSENTE,
                )
            )
            continue

        data_lancamento = interpretar_data(dados.get("data_lancamento"))
        historico = dados.get("historico")
        documento_item = dados.get("documento")

        tupla = tupla_semantica(
            competencia.ano,
            competencia.mes,
            item.codigo_conta,
            data_lancamento,
            documento_item,
            tipo_movimento,
            valor,
            historico,
        )
        hash_tupla = chave_semantica(tupla)
        ocorrencia = ocorrencias.get(hash_tupla, 0) + 1
        ocorrencias[hash_tupla] = ocorrencia

        plano.promoviveis.append(
            LancamentoStaging(
                condominio_id=documento.condominio_id,
                fonte_id=documento.fonte_id,
                importacao_id=importacao_id,
                competencia_ano=competencia.ano,
                competencia_mes=competencia.mes,
                linha_origem=item.linha_origem or item.ordem,
                texto_origem=_texto_origem(item, dados),
                data_lancamento=data_lancamento,
                codigo_conta=item.codigo_conta,
                descricao_conta=item.descricao_origem,
                historico=(str(historico) if historico else None),
                documento=(str(documento_item) if documento_item else None),
                valor=valor,
                tipo_movimento=tipo_movimento,
                fundo_sugerido_id=item.fundo_sugerido_id,
                rubrica_sugerida_id=item.rubrica_sugerida_id,
                confianca=item.confianca,
                chave_natural=montar_chave_natural(hash_tupla, ocorrencia),
                numero_ocorrencia=ocorrencia,
                status="novo",
                mensagem=(
                    MENSAGEM_INFERIDO if item.classificacao == "inferido" else None
                ),
                processamento_id=documento.id,
                processamento_item_id=item.id,
                classificacao_origem=item.classificacao,
                dados_origem=_dados_origem(documento, item),
            )
        )

    return plano


# ---------------------------------------------------------------------------
# Persistencia
# ---------------------------------------------------------------------------

_SQL_INSERIR = """
insert into public.staging_lancamentos (
    importacao_id, fonte_id, condominio_id,
    competencia_ano, competencia_mes,
    linha_origem, texto_origem, data_lancamento,
    codigo_conta, descricao_conta, historico, documento,
    valor, tipo_movimento, fundo_sugerido_id, rubrica_sugerida_id,
    confianca, chave_natural, numero_ocorrencia, status, mensagem,
    processamento_id, processamento_item_id, classificacao_origem, dados_origem
) values (
    %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s,
    %s::public.tipo_movimento, %s, %s, %s, %s, %s, %s::public.status_staging, %s,
    %s, %s, %s, %s::jsonb
)
on conflict (processamento_item_id) where processamento_item_id is not null
do nothing
returning id
"""

_SQL_RELIGAR = """
update public.staging_lancamentos
   set processamento_item_id = %s,
       processamento_id = %s
 where importacao_id = %s
   and chave_natural = %s
   and processamento_item_id is null
returning id
"""

_SQL_PROCURAR_POR_ITEM = """
select id from public.staging_lancamentos where processamento_item_id = %s
"""

_SQL_RESOLVER_IMPORTACAO = """
select id
  from public.importacoes
 where fonte_id = %s
   and competencia_id = %s
   and status in ('em_andamento', 'concluida')
 order by iniciada_em desc
 limit 1
"""

_SQL_CRIAR_IMPORTACAO = """
insert into public.importacoes (fonte_id, competencia_id, status)
values (%s, %s, 'em_andamento')
returning id
"""


@dataclass
class ResumoGravacao:
    """O que aconteceu de fato na gravacao."""

    inseridos: int = 0
    religados: int = 0
    ignorados: int = 0
    pendencias: int = 0
    conflitos: int = 0

    def como_dicionario(self) -> dict[str, int]:
        return {
            "inseridos": self.inseridos,
            "religados": self.religados,
            "ignorados": self.ignorados,
            "pendencias": self.pendencias,
            "conflitos": self.conflitos,
        }


def resolver_importacao(
    cursor,
    documento: DocumentoProcessado,
    competencia: Competencia,
    *,
    criar: bool = True,
) -> str | None:
    """Acha (ou cria) a `importacoes` da fonte NA competencia declarada.

    Regra canonica (E6.6.4.4): a competencia vem de
    `processamento_documentos.competencia_id` (que espelha
    `fontes_importacao.competencia_id`), nunca do mes de `iniciada_em`.
    Importacoes historicas com `competencia_id` nulo NAO sao reaproveitadas,
    para nao trocar a competencia financeira.
    """
    cursor.execute(
        _SQL_RESOLVER_IMPORTACAO,
        (documento.fonte_id, competencia.id),
    )
    linha = cursor.fetchone()
    if linha:
        return str(linha[0])
    if not criar:
        return None
    cursor.execute(_SQL_CRIAR_IMPORTACAO, (documento.fonte_id, competencia.id))
    return str(cursor.fetchone()[0])


def gravar_plano(cursor, plano: PlanoIntegracao) -> ResumoGravacao:
    """Grava os promoviveis do plano, de forma idempotente.

    Nao abre transacao: quem chama decide o commit. Espera um cursor de uma
    conexao comum (service_role / importador), nunca de `authenticated`.
    """
    resumo = ResumoGravacao(pendencias=len(plano.pendencias))

    for registro in plano.promoviveis:
        cursor.execute(_SQL_PROCURAR_POR_ITEM, (registro.processamento_item_id,))
        if cursor.fetchone():
            resumo.ignorados += 1
            continue

        cursor.execute("savepoint sp_integrar_staging")
        try:
            cursor.execute(_SQL_INSERIR, registro.parametros())
            if cursor.fetchone():
                resumo.inseridos += 1
            else:
                resumo.ignorados += 1
            cursor.execute("release savepoint sp_integrar_staging")
        except Exception as erro:  # noqa: BLE001 - repassado se nao for 23505
            if getattr(erro, "pgcode", None) != "23505":
                raise
            cursor.execute("rollback to savepoint sp_integrar_staging")
            cursor.execute(
                _SQL_RELIGAR,
                (
                    registro.processamento_item_id,
                    registro.processamento_id,
                    registro.importacao_id,
                    registro.chave_natural,
                ),
            )
            if cursor.fetchone():
                resumo.religados += 1
            else:
                resumo.conflitos += 1
            cursor.execute("release savepoint sp_integrar_staging")

    return resumo


def finalizar_importacao(
    cursor, importacao_id: str, *, linhas_lidas: int, linhas_novas: int
) -> None:
    """Fecha a importacao com os contadores do que foi lido e gravado."""
    cursor.execute(
        """
        update public.importacoes
           set status = 'concluida',
               concluida_em = now(),
               linhas_lidas = %s,
               linhas_novas = %s
         where id = %s
        """,
        (linhas_lidas, linhas_novas, importacao_id),
    )


def resumir_planos(planos: Iterable[PlanoIntegracao]) -> dict[str, Any]:
    """Resumo consolidado de varios documentos (usado no relatorio do CLI)."""
    total = {
        "documentos": 0,
        "total_itens": 0,
        "promoviveis": 0,
        "pendencias": 0,
        "por_motivo": {},
        "por_tipo_documento": {},
    }
    for plano in planos:
        resumo = plano.resumo()
        total["documentos"] += 1
        total["total_itens"] += resumo["total_itens"]
        total["promoviveis"] += resumo["promoviveis"]
        total["pendencias"] += resumo["pendencias"]
        tipo = resumo["tipo_documento"]
        total["por_tipo_documento"][tipo] = total["por_tipo_documento"].get(tipo, 0) + 1
        for motivo, quantidade in resumo["pendencias_por_motivo"].items():
            total["por_motivo"][motivo] = total["por_motivo"].get(motivo, 0) + quantidade
    return total
