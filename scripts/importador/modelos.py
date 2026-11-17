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
class LinhaExtrato:
    """Uma linha do extrato da conta corrente (o que está escrito nela).

    O parser NAO decide o que a linha significa: ele extrai o que está
    escrito, com o número da linha, e para. Classificar (a rubrica e o
    fundo) é etapa seguinte.
    """

    linha_origem: int
    texto_origem: str
    codigo_conta: str = ""
    descricao_conta: str = ""
    data: date | None = None
    historico: str = ""
    documento: str | None = None
    unidade_numero: str | None = None
    vencimento: date | None = None
    valor: float = 0.0
    tipo_movimento: str = "credito"


@dataclass
class DadosExtrato:
    """O que o parser do extrato da conta corrente extrai da planilha."""

    layout: str = ""
    competencia: str = ""
    periodo: Periodo | None = None
    linhas: list[LinhaExtrato] = field(default_factory=list)
    #: O bloco RESUMO do proprio extrato (o teste do parser).
    saldo_inicial: float | None = None
    debito_total: float | None = None
    credito_total: float | None = None
    saldo_final: float | None = None
    #: As divergencias do auto-teste (vazio = o arquivo fecha).
    divergencias: list[str] = field(default_factory=list)

    @property
    def fecha(self) -> bool:
        """O arquivo fecha contra o proprio RESUMO?"""
        return not self.divergencias


@dataclass
class DadosExtratoAplicacao:
    """O que o parser do extrato da conta de investimento (BTG) extrai.

    A conta do BTG tem DUAS partes — a conta corrente remunerada e os
    fundos de investimento — e o painel trata as DUAS como UMA conta (a
    aplicacao). O que entra de fora e' APORTE, o que sai para fora e'
    RESGATE, e a variacao nominal dos fundos e' o RENDIMENTO do mes.

    Os valores do documento sao LIQUIDOS (ja sem IR/IOF): por isso
    `impostos_tarifas` e' zero e a equacao da aplicacao fecha exatamente.
    """

    competencia: str = ""
    periodo: Periodo | None = None
    #: O periodo foi escrito no documento? (no layout NUMERICO, os rotulos
    #: sao vetorizados: o periodo nao se le — a competencia vem das DATAS
    #: do proprio arquivo e o periodo fica em ``None``).
    periodo_confirmado: bool = True
    #: A data mais recente encontrada no documento (o layout numerico).
    data_mais_recente: date | None = None

    #: O saldo LIQUIDO total da conta no inicio do mes (a linha 'Total' do
    #: Sumario) e no fim do mes.
    saldo_anterior: float | None = None
    saldo_final: float | None = None

    #: A parte da conta que e' conta corrente remunerada (a soma do Sumario).
    saldo_conta_corrente_anterior: float | None = None
    saldo_conta_corrente_final: float | None = None

    #: A parte da conta que esta em fundos de investimento.
    saldo_fundos_anterior: float | None = None
    saldo_fundos_final: float | None = None

    #: A movimentacao da conta corrente do BTG.
    creditos_conta_corrente: float | None = None
    debitos_conta_corrente: float | None = None
    saldo_movimentacao_anterior: float | None = None
    saldo_movimentacao_final: float | None = None

    #: Dinheiro que mudou de lugar DENTRO da conta: o fundo vira conta
    #: corrente (resgate interno) e a conta corrente vira fundo (aplicacao
    #: interna). NUNCA e' aporte nem resgate da aplicacao.
    resgates_internos: float | None = None
    aplicacoes_internas: float | None = None

    #: A variacao nominal dos fundos (o RENDIMENTO do mes).
    rendimentos: float | None = None
    #: Os impostos/tarifas: os valores do documento sao LIQUIDOS (zero).
    impostos_tarifas: float = 0.0

    #: O que ENTROU de fora (aporte) e o que SAIU para fora (resgate).
    aportes: float | None = None
    resgates: float | None = None

    #: Os totais impressos no documento (para a conferencia).
    totais_impressos: dict[str, float | None] = field(default_factory=dict)


@dataclass
class ResultadoValidacao:
    """O resultado de uma validacao cruzada."""

    nome: str
    passou: bool
    mensagem: str = ""
    valor_esperado: float | None = None
    valor_encontrado: float | None = None


@dataclass
class PosicaoBtgHistorica:
    """Uma posicao do BTG lida da planilha historica (o app antigo).

    A planilha traz o movimento sem a composicao em varios meses: o valor
    fica em `movimentacao_liquida` (aportes/resgates NULL) e a composicao
    confirmada (conferida na fonte) fica em `aportes`/`resgates`. O que
    nao veio escrito fica NULL — nunca zero inventado.
    """

    competencia: str
    saldo_anterior: float
    saldo_final: float
    aportes: float | None = None
    resgates: float | None = None
    movimentacao_liquida: float | None = None
    rendimento: float | None = None
    #: A origem do dado: 'planilha_historica' (a carga) ou a competência
    #: do dado real usado quando a linha e' repetida.
    origem: str = "planilha_historica"
    competencia_origem: str = ""
    data_ultima_atualizacao: date | None = None
    #: A linha da planilha onde o bloco foi lido (a auditoria aponta).
    linha_origem: int = 0
    #: A referencia da celula (ex.: "resumo do saldo!B495:E495").
    celulas_origem: str = ""


@dataclass
class OcorrenciaAuditoria:
    """Uma ocorrencia da auditoria (o que NAO se corrige sozinho).

    Cada ocorrencia aponta competencia, valor encontrado, valor esperado
    e a celula de origem. A decisao e' do auditor.
    """

    tipo: str
    competencia: str
    valor_encontrado: float | None
    valor_esperado: float | None
    celula_origem: str
    mensagem: str = ""
