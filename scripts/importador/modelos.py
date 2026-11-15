"""Os modelos de dados do importador (dataclasses simples).

Nomes em portugues, sem acento, conforme a convencao do projeto.
"""

from __future__ import annotations

import calendar
from dataclasses import dataclass, field
from datetime import date


def ultimo_dia_do_mes(ano: int, mes: int) -> date:
    """O ultimo dia do mes (28/29/30/31)."""
    return date(ano, mes, calendar.monthrange(ano, mes)[1])


@dataclass(frozen=True)
class Periodo:
    """O periodo declarado no documento.

    `inicio` e `fim` sao as datas escritas no proprio documento (nunca
    inferidas do nome do arquivo).
    """

    inicio: date
    fim: date

    @property
    def competencia(self) -> str:
        """A competencia (AAAA-MM) do periodo."""
        return f"{self.fim.year:04d}-{self.fim.month:02d}"

    @property
    def eh_mes_cheio(self) -> bool:
        """O periodo cobre o mes INTEIRO (do dia 1 ao ultimo dia).

        O balancete da administradora escreve o mes fechado; um documento
        com o periodo cortado (ou com datas trocadas) e' recusado.
        """
        if self.inicio.day != 1:
            return False
        if self.inicio.month != self.fim.month or self.inicio.year != self.fim.year:
            return False
        return self.fim == ultimo_dia_do_mes(self.fim.year, self.fim.month)


@dataclass
class DocumentoIdentificado:
    """Um arquivo lido da pasta de entrada, com o que foi deduzido dele."""

    caminho_origem: str
    nome_original: str
    extensao: str
    tipo: str | None = None
    periodo: Periodo | None = None
    hash_sha256: str | None = None
    competencia: str | None = None
    situacao: str = "pendente"
    mensagem: str = ""
    nome_novo: str | None = None
    caminho_destino: str | None = None
    versao: int = 1
    precisa_revisao: bool = False

    @property
    def identificacao_ok(self) -> bool:
        return bool(self.tipo) and bool(self.competencia) and bool(self.hash_sha256)


@dataclass
class LinhaComposta:
    """Uma linha da composicao do balancete (categoria + valor)."""

    categoria: str
    valor: float
    rubrica_codigo: str | None = None
    fundo_codigo: str | None = None


@dataclass
class LinhaResumoFinanceiro:
    """Uma linha do RESUMO FINANCEIRO do balancete (um fundo)."""

    descricao: str
    fundo_codigo: str | None
    saldo_anterior: float
    creditos: float
    debitos: float
    saldo_final: float


@dataclass
class DadosBalancete:
    """O que o parser do balancete extrai do PDF."""

    competencia: str = ""
    periodo: Periodo | None = None
    composicao_arrecadacao: list[LinhaComposta] = field(default_factory=list)
    receitas_ordinarias: list[LinhaComposta] = field(default_factory=list)
    despesas_ordinarias: list[LinhaComposta] = field(default_factory=list)
    receitas_extraordinarias: list[LinhaComposta] = field(default_factory=list)
    despesas_extraordinarias: list[LinhaComposta] = field(default_factory=list)
    resumo_financeiro: list[LinhaResumoFinanceiro] = field(default_factory=list)
    saldo_final_balancete: float | None = None
    saldo_caixa_local: float | None = None
    #: Os totais IMPRESSOS no documento, por secao (para a conferencia).
    totais_impressos: dict[str, float | None] = field(default_factory=dict)


@dataclass
class DadosDespesasLocais:
    """O que o parser do PDF de despesas locais extrai (o resumo da pagina 1)."""

    competencia: str = ""
    periodo: Periodo | None = None
    saldo_anterior: float | None = None
    creditos_remessas: float | None = None
    debitos_despesas: float | None = None
    saldo_final: float | None = None
    #: Os totais IMPRESSOS no documento (quando a linha de totais existe).
    totais_impressos: dict[str, float | None] = field(default_factory=dict)
    #: Os debitos que NAO sao despesa (devolucao do dinheiro ao caixa local).
    debitos_nao_despesas: float = 0.0
    #: Os debitos que SAO despesa (os brutos menos as devolucoes).
    debitos_apenas_despesas: float = 0.0


@dataclass
class ResultadoValidacao:
    """O resultado de uma validacao cruzada."""

    nome: str
    passou: bool
    mensagem: str = ""
    valor_esperado: float | None = None
    valor_encontrado: float | None = None
