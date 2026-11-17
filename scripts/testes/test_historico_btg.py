"""Testes da CARGA HISTORICA do BTG (a planilha do app antigo).

A planilha usada nos testes e' SINTETICA (openpyxl, valores ficticios) e
tem a MESMA ESTRUTURA da aba `resumo do saldo`: o rotulo da competencia
(`Saldo referente ao mes MM/AAAA`) seguido do bloco `APLICACAO BTG` com o
saldo anterior (B), o movimento (C e D) e o saldo final (E).
"""

from __future__ import annotations

import csv
from datetime import date
from pathlib import Path

import openpyxl
import pytest

from scripts.importador.historico_btg import (
    carregar_no_banco,
    conferir_composicao,
    fontes_somas_da_planilha,
    gerar_auditoria_csv,
    gerar_seed_csv,
    linha_repetida_btg,
    ler_planilha_historica,
    ler_seed_csv,
    soma_transferencias_da_aba,
    transferencias_de_investimento_do_extrato,
)
from scripts.importador.modelos import OcorrenciaAuditoria, PosicaoBtgHistorica

#: A planilha sintetica: cada linha e' (A, B, C, D, E). O significado de
#: C e D segue as epocas da planilha REAL:
#:   * 04 e 05/2024: o rendimento em C;
#:   * de 06/2024: o rendimento em D e C = movimentacao liquida.
LINHAS_PLANILHA = [
    ("Saldo referente ao mês 04/2024",),
    ("APLICAÇÃO BTG", 90000.00, 674.92, None, 90674.92),
    ("Saldo referente ao mês 05/2024",),
    ("APLICAÇÃO BTG", 90674.92, 743.93, 0, 91418.85),
    ("Saldo referente ao mês 06/2024",),
    ("APLICAÇÃO BTG", 91418.85, 974.28, 827.35, 93220.48),
    # (a) saldo anterior divergente + (b) rendimento vazio, saldo parado
    ("Saldo referente ao mês 07/2024",),
    ("APLICAÇÃO BTG", 93221.00, None, None, 93221.00),
    ("Saldo referente ao mês 08/2024",),
    ("APLICAÇÃO BTG", 93221.00, None, 500.00, 93721.00),
    # (c) rendimento identico ao anterior + (d) equacao nao fecha
    ("Saldo referente ao mês 09/2024",),
    ("APLICAÇÃO BTG", 93721.00, 500.00, 500.00, 94221.00),
    # competencia fora do escopo do seed (a partir de 09/2026: o dado
    # vem do extrato real) — o bloco e' IGNORADO
    ("Saldo referente ao mês 09/2026",),
    ("APLICAÇÃO BTG", 94221.00, None, None, 94221.00),
]

#: A aba de extrato da planilha (a copia da conta corrente de 06/2024),
#: para a conferencia da composicao por fonte.
LINHAS_ABA_EXTRATO = [
    ("Conta Corrente", "CONDOMINIO DE TESTE", None, None, None),
    ("Período", "DE:", "01/06/2024", "ATÉ:", "30/06/2024"),
    ("Conta", "Data", "Histórico", "Débito", "Crédito"),
    ("1001", "05/06/2024", "RC.TAXA.UN.000001 R", 0, 900.00),
    ("1001", "10/06/2024", "TRANSFERÊNCIA PARA CONTA INVESTIMENTO", 974.28, 0),
]


@pytest.fixture(scope="module")
def planilha_sintetica(tmp_path_factory) -> Path:
    """A planilha sintetica (aba resumo do saldo + aba de extrato)."""
    caminho = tmp_path_factory.mktemp("planilha") / "Planilha controle do condominio.xlsx"
    livro = openpyxl.Workbook()
    aba = livro.active
    aba.title = "resumo do saldo"
    for linha in LINHAS_PLANILHA:
        aba.append(list(linha))
    aba_extrato = livro.create_sheet("extrato M06-24")
    for linha in LINHAS_ABA_EXTRATO:
        aba_extrato.append(list(linha))
    aba_extrato_sem_linha = livro.create_sheet("extrato M07-24")
    aba_extrato_sem_linha.append(("Período", "DE:", "01/07/2024", "ATÉ:", "31/07/2024"))
    aba_extrato_sem_linha.append(("Conta", "Data", "Histórico", "Débito", "Crédito"))
    aba_extrato_sem_linha.append(("1001", "10/07/2024", "PGTO DE ENERGIA", 100.00, 0))
    livro.save(caminho)
    return caminho


@pytest.fixture(scope="module")
def leitura(planilha_sintetica: Path):
    """A leitura da planilha sintetica (posicoes + ocorrencias)."""
    return ler_planilha_historica(planilha_sintetica)


# ===========================================================================
# A LEITURA: as epocas, os vazios e as competencias fora do escopo
# ===========================================================================
def test_le_as_seis_competencias_do_escopo(leitura):
    posicoes, _ = leitura
    assert [p.competencia for p in posicoes] == [
        "2024-04", "2024-05", "2024-06", "2024-07", "2024-08", "2024-09",
    ]


def test_o_bloco_de_09_2026_fora_do_escopo_e_ignorado(leitura):
    """De 09/2026 em diante o dado vem do extrato real — o bloco nao entra."""
    posicoes, _ = leitura
    assert "2026-09" not in [p.competencia for p in posicoes]


def test_na_epoca_antiga_o_rendimento_esta_em_c(leitura):
    """04 e 05/2024: o rendimento vem da coluna C."""
    posicoes, _ = leitura
    por_competencia = {p.competencia: p for p in posicoes}
    assert por_competencia["2024-04"].rendimento == 674.92
    assert por_competencia["2024-04"].aportes is None
    assert por_competencia["2024-04"].movimentacao_liquida is None
    assert por_competencia["2024-05"].rendimento == 743.93


def test_de_06_2024_o_rendimento_esta_em_d_e_c_e_movimento(leitura):
    posicoes, _ = leitura
    por_competencia = {p.competencia: p for p in posicoes}
    junho = por_competencia["2024-06"]
    assert junho.rendimento == 827.35
    assert junho.movimentacao_liquida == 974.28
    assert junho.aportes is None
    assert junho.resgates is None


def test_celula_vazia_vira_none_nunca_zero(leitura):
    posicoes, _ = leitura
    por_competencia = {p.competencia: p for p in posicoes}
    julho = por_competencia["2024-07"]
    assert julho.movimentacao_liquida is None
    assert julho.rendimento is None
    agosto = por_competencia["2024-08"]
    assert agosto.movimentacao_liquida is None
    assert agosto.rendimento == 500.00


def test_a_data_da_ultima_atualizacao_e_o_ultimo_dia_do_mes(leitura):
    posicoes, _ = leitura
    por_competencia = {p.competencia: p for p in posicoes}
    assert por_competencia["2024-07"].data_ultima_atualizacao == date(2024, 7, 31)
    assert por_competencia["2024-02" if False else "2024-04"].data_ultima_atualizacao == date(2024, 4, 30)


def test_a_origem_e_planilha_historica_e_a_competencia_origem(leitura):
    posicoes, _ = leitura
    por_competencia = {p.competencia: p for p in posicoes}
    junho = por_competencia["2024-06"]
    assert junho.origem == "planilha_historica"
    assert junho.competencia_origem == "2024-06"


def test_as_celulas_de_origem_apontam_a_linha_da_aba(leitura):
    posicoes, _ = leitura
    junho = next(p for p in posicoes if p.competencia == "2024-06")
    assert junho.linha_origem == 6
    assert junho.celulas_origem == "resumo do saldo!B6:E6"


# ===========================================================================
# A AUDITORIA: as quatro ocorrencias (a), (b), (c) e (d)
# ===========================================================================
def test_a_saldo_anterior_diverge(leitura):
    _, ocorrencias = leitura
    achado = [o for o in ocorrencias if o.tipo == "saldo_anterior_diverge"]
    assert len(achado) == 1
    assert achado[0].competencia == "2024-07"
    assert achado[0].valor_encontrado == 93221.00
    assert achado[0].valor_esperado == 93220.48


def test_b_rendimento_vazio_saldo_parado(leitura):
    _, ocorrencias = leitura
    achado = [o for o in ocorrencias if o.tipo == "rendimento_vazio_saldo_parado"]
    assert len(achado) == 1
    assert achado[0].competencia == "2024-07"
    assert achado[0].valor_encontrado == 93221.00


def test_c_rendimento_identico_ao_mes_anterior(leitura):
    _, ocorrencias = leitura
    achado = [
        o for o in ocorrencias if o.tipo == "rendimento_idenitico_ao_mes_anterior"
    ]
    assert len(achado) == 1
    assert achado[0].competencia == "2024-09"
    assert achado[0].valor_encontrado == 500.00


def test_d_equacao_nao_fecha(leitura):
    _, ocorrencias = leitura
    achado = [o for o in ocorrencias if o.tipo == "equacao_nao_fecha"]
    assert len(achado) == 1
    assert achado[0].competencia == "2024-09"
    assert achado[0].valor_encontrado == 94221.00
    assert achado[0].valor_esperado == 94721.00


def test_c_sem_fonte_vai_para_movimentacao_liquida_com_aviso(leitura):
    _, ocorrencias = leitura
    aviso = [
        o
        for o in ocorrencias
        if o.tipo == "movimentacao_liquida_sem_composicao" and o.competencia == "2024-06"
    ]
    assert len(aviso) == 1
    assert aviso[0].celula_origem == "resumo do saldo!C6"


# ===========================================================================
# A CONFERENCIA DA COMPOSICAO (a fonte confirma aporte/resgate)
# ===========================================================================
def test_fonte_confirma_o_aporte_e_o_aviso_sai(leitura):
    posicoes, ocorrencias = leitura
    posicoes, ocorrencias = conferir_composicao(
        posicoes, {"2024-06": [974.28]}, ocorrencias
    )
    junho = next(p for p in posicoes if p.competencia == "2024-06")
    assert junho.aportes == 974.28
    assert junho.movimentacao_liquida is None
    assert not [
        o
        for o in ocorrencias
        if o.tipo == "movimentacao_liquida_sem_composicao" and o.competencia == "2024-06"
    ]


def test_fonte_que_nao_bate_fica_com_o_aviso(leitura):
    posicoes, ocorrencias = leitura
    posicoes, ocorrencias = conferir_composicao(
        posicoes, {"2024-09": [100.00]}, ocorrencias
    )
    setembro = next(p for p in posicoes if p.competencia == "2024-09")
    assert setembro.aportes is None
    assert setembro.movimentacao_liquida == 500.00
    achado = [o for o in ocorrencias if o.tipo == "composicao_conferida_nao_bate"]
    assert len(achado) == 1
    assert achado[0].competencia == "2024-09"
    assert achado[0].valor_encontrado == 100.00
    assert achado[0].valor_esperado == 500.00


def test_sem_fonte_a_posicao_nao_muda(leitura):
    posicoes, _ = leitura
    antes = [(p.competencia, p.aportes, p.movimentacao_liquida) for p in posicoes]
    depois, _ = conferir_composicao(posicoes, {})
    assert antes == [(p.competencia, p.aportes, p.movimentacao_liquida) for p in depois]


def test_movimentacao_negativa_nao_e_confirmada_como_resgate(leitura):
    """A fonte da conta corrente so confirma APORTE (a saida tem de ser
    conferida contra o extrato do BTG — isso e' decisao do auditor)."""
    posicao = PosicaoBtgHistorica(
        competencia="2024-06",
        saldo_anterior=91418.85,
        saldo_final=93220.48,
        movimentacao_liquida=-974.28,
    )
    posicoes, _ = conferir_composicao([posicao], {"2024-06": [974.28]})
    assert posicao.aportes is None
    assert posicao.movimentacao_liquida == -974.28


def test_as_somas_da_aba_da_planilha(planilha_sintetica: Path):
    somas = fontes_somas_da_planilha(planilha_sintetica)
    # a aba M06-24 tem UMA transferencia (974.28); a M07-24 nao tem nenhuma
    assert somas == {"2024-06": [974.28]}


def test_soma_transferencias_da_aba_ignora_outras_linhas(planilha_sintetica: Path):
    livro = openpyxl.load_workbook(planilha_sintetica, data_only=True, read_only=True)
    resultado = soma_transferencias_da_aba(livro["extrato M07-24"])
    assert isinstance(resultado, tuple)
    assert resultado == ("2024-07", None)


def test_extrato_que_nao_existe_devolve_none(tmp_path: Path):
    assert transferencias_de_investimento_do_extrato(tmp_path / "nao_existe.xls") is None


# ===========================================================================
# A REGRA DE SALDO REPETIDO (a partir de 2026-11)
# ===========================================================================
ULTIMA_REAL = PosicaoBtgHistorica(
    competencia="2026-10",
    saldo_anterior=100000.00,
    saldo_final=100584.97,
    aportes=500.00,
    rendimento=84.97,
    origem="extrato",
    data_ultima_atualizacao=date(2026, 10, 31),
)


def test_repetido_copia_o_saldo_e_nao_inventa_movimento():
    linha = linha_repetida_btg(ULTIMA_REAL, "2026-11")
    assert linha.competencia == "2026-11"
    assert linha.saldo_anterior == 100584.97
    assert linha.saldo_final == 100584.97
    assert linha.aportes is None
    assert linha.resgates is None
    assert linha.movimentacao_liquida is None
    assert linha.rendimento is None
    assert linha.origem == "repetido"
    assert linha.competencia_origem == "2026-10"
    assert linha.data_ultima_atualizacao == date(2026, 10, 31)


def test_repetido_aceita_dict_com_data():
    linha = linha_repetida_btg(
        {"competencia": "2026-10", "saldo_final": 100584.97,
         "data_ultima_atualizacao": date(2026, 10, 31)},
        "2026-11",
    )
    assert linha.saldo_final == 100584.97
    assert linha.data_ultima_atualizacao == date(2026, 10, 31)
    assert linha.origem == "repetido"


def test_repetido_aceita_dict_sem_data():
    linha = linha_repetida_btg(
        {"competencia": "2026-10", "saldo_final": 100584.97}, "2026-11"
    )
    assert linha.data_ultima_atualizacao is None
    assert linha.saldo_final == 100584.97


def test_repetido_preserva_a_competencia_origem():
    linha = linha_repetida_btg(ULTIMA_REAL, "2027-01")
    assert linha.competencia_origem == "2026-10"
    assert linha.competencia == "2027-01"


# ===========================================================================
# O CSV DE SEED e a AUDITORIA (FORA do Git, mas testados)
# ===========================================================================
def test_seed_csv_roundtrip(tmp_path: Path):
    destino = gerar_seed_csv([ULTIMA_REAL], tmp_path / "seed.csv")
    posicoes = ler_seed_csv(destino)
    assert len(posicoes) == 1
    p = posicoes[0]
    assert p.competencia == "2026-10"
    assert p.saldo_anterior == 100000.00
    assert p.aportes == 500.00
    assert p.rendimento == 84.97
    assert p.origem == "extrato"
    assert p.data_ultima_atualizacao == date(2026, 10, 31)


def test_seed_csv_grava_vazio_para_none(tmp_path: Path):
    posicao = PosicaoBtgHistorica(
        competencia="2024-07",
        saldo_anterior=93221.00,
        saldo_final=93221.00,
    )
    destino = gerar_seed_csv([posicao], tmp_path / "seed.csv")
    with destino.open(encoding="utf-8") as arquivo:
        linhas = list(csv.DictReader(arquivo))
    assert len(linhas) == 1
    assert linhas[0]["aportes"] == ""
    assert linhas[0]["movimentacao_liquida"] == ""
    assert linhas[0]["rendimento"] == ""
    lidos = ler_seed_csv(destino)
    assert lidos[0].aportes is None
    assert lidos[0].rendimento is None


def test_auditoria_csv_tem_as_colunas_do_relatorio(tmp_path: Path):
    destino = gerar_auditoria_csv(
        [
            OcorrenciaAuditoria(
                tipo="equacao_nao_fecha",
                competencia="2024-09",
                valor_encontrado=94221.00,
                valor_esperado=94721.00,
                celula_origem="resumo do saldo!B13:E13",
                mensagem="teste",
            )
        ],
        tmp_path / "auditoria.csv",
    )
    with destino.open(encoding="utf-8") as arquivo:
        leitor = csv.DictReader(arquivo)
        assert leitor.fieldnames == [
            "tipo", "competencia", "valor_encontrado", "valor_esperado",
            "celula_origem", "mensagem",
        ]
        linhas = list(leitor)
    assert linhas[0]["competencia"] == "2024-09"
    assert linhas[0]["valor_esperado"] == "94721.00"


# ===========================================================================
# A CARGA NO BANCO: dry-run por padrao (com conexao falsa)
# ===========================================================================
APLICACAO_ID = "00000000-0000-0000-0000-000000000001"
COMPETENCIA_ID = "00000000-0000-0000-0000-000000000002"


class _CursorFalso:
    """O cursor da conexao falsa (grava o SQL e responde por tipo)."""

    def __init__(self, conexao):
        self._conexao = conexao

    def __enter__(self):
        return self

    def __exit__(self, *args):
        return False

    def execute(self, sql, params=None):
        sql_l = " ".join(sql.split()).lower()
        self._conexao.executadas.append((sql_l, params))
        self._resultado = None
        if sql_l.startswith("select id, nome from public.fundos"):
            self._resultado = [(APLICACAO_ID, "APL")]
        elif sql_l.startswith("select id from public.competencias"):
            ano, mes = params[1], params[2]
            competencia = f"{ano:04d}-{mes:02d}"
            if competencia in self._conexao.competencias_existentes:
                self._resultado = (COMPETENCIA_ID,)
        elif sql_l.startswith("insert into public.competencias"):
            self._resultado = (COMPETENCIA_ID,)
        elif sql_l.startswith("select ac.saldo_anterior"):
            self._resultado = self._conexao.conferencia
        else:  # o estado (as posicoes que ja estao no banco)
            self._resultado = self._conexao.linhas_estado

    def fetchone(self):
        return self._resultado

    def fetchall(self):
        return list(self._resultado or [])


class ConexaoFalsa:
    """Uma conexao que NAO toca banco nenhum (os testes de carga)."""

    def __init__(self, competencias_existentes=(), linhas_estado=(), conferencia=None):
        self.competencias_existentes = set(competencias_existentes)
        self.linhas_estado = list(linhas_estado)
        self.conferencia = conferencia
        self.executadas = []
        self.commits = 0

    def cursor(self):
        return _CursorFalso(self)

    def savepoint(self, nome):
        """O savepoint falso (nada a desfazer — nao toca banco)."""
        import contextlib

        return contextlib.nullcontext()

    def commit(self):
        self.commits += 1


def _posicoes_para_carga():
    posicoes, _ = _leitura_do_modulo()
    return posicoes


def _leitura_do_modulo():
    """Releitura da planilha sintetica (isolada dos outros testes)."""
    pasta = Path(__file__).parent / "__carga_tmp__"
    pasta.mkdir(exist_ok=True)
    caminho = pasta / "planilha_carga.xlsx"
    if not caminho.is_file():
        livro = openpyxl.Workbook()
        aba = livro.active
        aba.title = "resumo do saldo"
        for linha in LINHAS_PLANILHA:
            aba.append(list(linha))
        aba.append(("Saldo referente ao mês 08/2026",))
        aba.append(("APLICAÇÃO BTG", 97538.56, None, 997.27, 98535.83))
        aba.append(("Saldo referente ao mês 09/2026",))
        aba.append(("APLICAÇÃO BTG", 98535.83, None, None, 98535.83))
        livro.save(caminho)
    return ler_planilha_historica(caminho)


def test_dry_run_nao_grava_nada_e_nao_commita():
    posicoes, _ = _leitura_do_modulo()
    conexao = ConexaoFalsa()
    relatorio = carregar_no_banco(
        conexao,
        "11111111-1111-1111-1111-111111111111",
        posicoes,
        limite_inicio="2024-04",
        limite_fim="2026-08",
        aplicar=False,
    )
    assert relatorio["modo"] == "dry_run"
    assert relatorio["competencias_no_seed"] == 7
    assert relatorio["competencias_fora_do_limite"] == 0
    assert len(relatorio["insercoes"]) == 7
    assert relatorio["competencias_criadas"] == [
        "2024-04", "2024-05", "2024-06", "2024-07", "2024-08", "2024-09", "2026-08",
    ]
    # nada de upsert na aplicacao e nada de commit
    assert not [
        sql
        for sql, _ in conexao.executadas
        if sql.startswith("insert into public.aplicacao_financeira_competencia")
    ]
    assert conexao.commits == 0


def test_dry_run_ve_o_que_ja_esta_no_banco_como_atualizacao():
    posicoes, _ = _leitura_do_modulo()
    conexao = ConexaoFalsa(linhas_estado=[(2024, 4, 90000.00, None, 674.92, None, None, 90674.92, "planilha_historica")])
    relatorio = carregar_no_banco(
        conexao,
        "11111111-1111-1111-1111-111111111111",
        posicoes,
        limite_inicio="2024-04",
        limite_fim="2026-08",
        aplicar=False,
    )
    assert len(relatorio["atualizacoes"]) == 1
    assert relatorio["atualizacoes"][0]["competencia"] == "2024-04"
    assert relatorio["atualizacoes"][0]["antes"]["saldo_final"] == 90674.92
    assert len(relatorio["insercoes"]) == 6


def test_aplicar_grava_o_upsert_com_as_colunas_novas_e_commita():
    posicoes, _ = _leitura_do_modulo()
    conexao = ConexaoFalsa()
    carregar_no_banco(
        conexao,
        "11111111-1111-1111-1111-111111111111",
        posicoes,
        limite_inicio="2024-04",
        limite_fim="2026-08",
        aplicar=True,
    )
    inserts = [
        (sql, params)
        for sql, params in conexao.executadas
        if sql.startswith("insert into public.aplicacao_financeira_competencia")
    ]
    # 7 competencias no limite, menos a de 2024-09 (recusada: a equacao
    # nao fecha — vai para a Auditoria)
    assert len(inserts) == 6
    for sql, _ in inserts:
        assert "on conflict (competencia_id, aplicacao_id)" in sql
        assert "origem = excluded.origem" in sql
        assert "data_ultima_atualizacao = excluded.data_ultima_atualizacao" in sql
        assert "movimentacao_liquida = excluded.movimentacao_liquida" in sql
    # a origem do historico (o decimo parametro) e' planilha_historica
    primeiros_params = [params for _, params in inserts]
    assert all(params[9] == "planilha_historica" for params in primeiros_params)
    assert conexao.commits == 1


def test_aplicar_confere_a_continuidade_com_o_extrato_real():
    posicoes, _ = _leitura_do_modulo()
    # o saldo anterior do extrato real de 09/2026 BATE com o seed de 08/2026
    conexao = ConexaoFalsa(conferencia=(98535.83,))
    relatorio = carregar_no_banco(
        conexao,
        "11111111-1111-1111-1111-111111111111",
        posicoes,
        limite_inicio="2024-04",
        limite_fim="2026-08",
        aplicar=True,
    )
    assert relatorio["ocorrencias"] == []

    # agora DIVERGE (98.000,00): vai para o relatorio, SEM corrigir
    conexao = ConexaoFalsa(conferencia=(98000.00,))
    relatorio = carregar_no_banco(
        conexao,
        "11111111-1111-1111-1111-111111111111",
        posicoes,
        limite_inicio="2024-04",
        limite_fim="2026-08",
        aplicar=True,
    )
    assert len(relatorio["ocorrencias"]) == 1
    o = relatorio["ocorrencias"][0]
    assert o.tipo == "continuidade_extrato_real"
    assert o.competencia == "2026-09"
    assert o.valor_encontrado == 98000.00
    assert o.valor_esperado == 98535.83


def test_aplicar_confere_a_continuidade_sem_extrato_real_nao_reclama():
    """Sem extrato real de 09/2026 no banco, nao ha o que conferir."""
    posicoes, _ = _leitura_do_modulo()
    conexao = ConexaoFalsa(conferencia=None)
    relatorio = carregar_no_banco(
        conexao,
        "11111111-1111-1111-1111-111111111111",
        posicoes,
        limite_inicio="2024-04",
        limite_fim="2026-08",
        aplicar=True,
    )
    assert relatorio["ocorrencias"] == []


def test_a_linha_que_nao_fecha_e_recusada_nao_gravada_e_reportada():
    """A equacao que nao fecha (2024-09: esperado 94.721, planilha 94.221)
    e' recusada — no dry-run ela ADVERTIDA e no aplicar ela NAO e' gravada."""
    posicoes, _ = _leitura_do_modulo()

    conexao = ConexaoFalsa()
    relatorio = carregar_no_banco(
        conexao,
        "11111111-1111-1111-1111-111111111111",
        posicoes,
        limite_inicio="2024-04",
        limite_fim="2026-08",
        aplicar=False,
    )
    assert relatorio["linhas_que_o_banco_recusa"] == [
        {
            "competencia": "2024-09",
            "saldo_encontrado": 94221.00,
            "saldo_esperado": 94721.00,
            "mensagem": relatorio["linhas_que_o_banco_recusa"][0]["mensagem"],
        }
    ]

    # no aplicar, a linha recusada NAO vira upsert (mas o resto e' gravado)
    conexao = ConexaoFalsa()
    relatorio = carregar_no_banco(
        conexao,
        "11111111-1111-1111-1111-111111111111",
        posicoes,
        limite_inicio="2024-04",
        limite_fim="2026-08",
        aplicar=True,
    )
    upserts = [
        params
        for sql, params in conexao.executadas
        if sql.startswith("insert into public.aplicacao_financeira_competencia")
    ]
    assert len(upserts) == 6  # 7 competencias, menos a recusada
    # a recusa acontece ANTES do banco (a pre-verificacao espelha o CHECK):
    # nenhuma ocorrencia de banco, a linha esta no relatorio de recusas
    assert relatorio["ocorrencias"] == []
    assert conexao.commits == 1


# ===========================================================================
# O CLI: o comando e o dry-run como padrao
# ===========================================================================
def test_o_comando_tem_o_dry_run_como_padrao():
    from scripts.importador.cli import construir_parser

    parser = construir_parser()
    args = parser.parse_args(["carga_btg_historico"])
    assert args.aplicar is False
    assert args.limite_inicio == "2025-05"
    assert args.limite_fim == "2026-08"
    assert args.planilha
    assert args.seed
    assert args.auditoria
    assert args.condominio_id == ""
