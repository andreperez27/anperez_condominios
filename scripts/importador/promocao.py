"""A PROMOCAO: o que passou nas validacoes vai para as tabelas do painel.

Tudo acontece em UMA transacao: ou a competencia inteira e' gravada, ou
nada e' gravado. O que reprova nao chega as tabelas — vai para o staging
(com o motivo).

O que e' gravado:

  * `serie_historica_resumo` — as linhas do RESUMO FINANCEIRO (um por fundo,
    mais a linha 'SALDO FINAL' do balancete, que serve de COMPARACAO);
  * `balancete_composicao` — as categorias da composicao, por secao;
  * `caixa_local_competencia` — o resumo da conta de despesas locais;
  * `status_competencia` — o balancete e as despesas locais como importados;
  * `fontes_importacao.status` — o arquivo como importado.
"""

from __future__ import annotations

from .config import LAYOUT_ARQUIVO, TIPO_EXTRATO_APLICACAO
from .modelos import (
    DadosBalancete,
    DadosDespesasLocais,
    DadosExtratoAplicacao,
    ultimo_dia_do_mes,
)
from .texto import para_casamento

SECAO_RECEITAS = "receitas_ordinarias"
SECAO_DESPESAS = "despesas_ordinarias"
SECAO_RECEITAS_EXTRA = "receitas_extraordinarias"
SECAO_DESPESAS_EXTRA = "despesas_extraordinarias"

#: O nome (normalizado) da aplicacao que recebe a conta do BTG. A conta de
#: investimento e' UMA conta: ela entra inteira nessa aplicacao (a
#: vinculada ao Fundo de Reserva).
NOME_APLICACAO_BTG = "APLICACAO FINANCEIRA"


def fundos_do_condominio(conexao, condominio_id: str) -> list[dict]:
    """Os fundos do condominio (id, codigo, nome, natureza)."""
    with conexao.cursor() as cursor:
        cursor.execute(
            "select id, codigo, nome, natureza from public.fundos "
            " where condominio_id = %s order by codigo",
            (condominio_id,),
        )
        return [
            {"id": str(linha[0]), "codigo": linha[1], "nome": linha[2], "natureza": linha[3]}
            for linha in cursor.fetchall()
        ]


def _indice_por_nome(fundos: list[dict]) -> dict[str, dict]:
    """Os fundos indexados pelo nome normalizado."""
    return {para_casamento(fundo["nome"]): fundo for fundo in fundos}


def _rubricas_por_alias(conexao, condominio_id: str) -> dict[str, str]:
    """O alias do balancete -> o id da rubrica (fonte 'balancete')."""
    with conexao.cursor() as cursor:
        cursor.execute(
            "select a.alias, a.rubrica_id from public.rubrica_aliases a "
            "  join public.rubricas r on r.id = a.rubrica_id "
            " where a.fonte = 'balancete' and r.condominio_id = %s",
            (condominio_id,),
        )
        return {
            para_casamento(linha[0]): str(linha[1])
            for linha in cursor.fetchall()
            if linha[1]
        }


def _fundo_principal(fundos: list[dict]) -> dict | None:
    """O fundo principal (a Conta Condominio): o de natureza 'principal'."""
    for fundo in fundos:
        if fundo["natureza"] == "principal":
            return fundo
    return None


def id_competencia(conexao, condominio_id: str, ano: int, mes: int) -> str:
    """O id da competencia (cria a competencia se ela ainda nao existir)."""
    from datetime import date

    with conexao.cursor() as cursor:
        cursor.execute(
            "select id from public.competencias "
            " where condominio_id = %s and ano = %s and mes = %s",
            (condominio_id, ano, mes),
        )
        linha = cursor.fetchone()
        if linha:
            return str(linha[0])

        from calendar import monthrange

        cursor.execute(
            "insert into public.competencias (condominio_id, ano, mes, data_inicio, data_fim) "
            "values (%s, %s, %s, %s, %s) returning id",
            (condominio_id, ano, mes, date(ano, mes, 1), date(ano, mes, monthrange(ano, mes)[1])),
        )
        return str(cursor.fetchone()[0])


def saldos_finais_anteriores(
    conexao, condominio_id: str, ano: int, mes: int
) -> dict[str, float]:
    """Os saldos finais POR FUNDO da competencia anterior (o mes conhecido
    antes desta).

    Devolve um dicionario {nome normalizado do fundo: saldo final}. Vazio
    quando ainda nao ha competencia anterior importada.
    """
    with conexao.cursor() as cursor:
        cursor.execute(
            "select s.rubrica_alias, s.saldo from public.serie_historica_resumo s "
            "  join public.competencias c on c.ano = s.ano and c.mes = s.mes "
            " where s.condominio_id = %s and s.fundo_id is not null "
            "   and (c.ano, c.mes) = ("
            "        select c2.ano, c2.mes from public.competencias c2"
            "         where c2.condominio_id = %s"
            "           and (c2.ano < %s or (c2.ano = %s and c2.mes < %s))"
            "         order by c2.ano desc, c2.mes desc limit 1)",
            (condominio_id, condominio_id, ano, ano, mes),
        )
        linhas = cursor.fetchall()
    if not linhas:
        return {}
    return {
        para_casamento(linha[0]): float(linha[1])
        for linha in linhas
        if linha[1] is not None
    }


def promover(
    conexao,
    condominio_id: str,
    balancete: DadosBalancete,
    despesas_locais: DadosDespesasLocais | None,
    fonte_balancete_id: str | None,
    fonte_despesas_id: str | None,
) -> dict:
    """Grava a competencia nas tabelas do painel (em uma transacao)."""
    ano, mes = (int(parte) for parte in balancete.competencia.split("-"))
    competencia_id = id_competencia(conexao, condominio_id, ano, mes)

    fundos = fundos_do_condominio(conexao, condominio_id)
    indice = _indice_por_nome(fundos)
    principal = _fundo_principal(fundos)
    aliases = _rubricas_por_alias(conexao, condominio_id)

    gravados = {"serie_historica_resumo": 0, "balancete_composicao": 0, "caixa_local_competencia": 0}

    with conexao.cursor() as cursor:
        # --- limpa o que ja houver desta competencia (a promocao e' repetivel) ---
        cursor.execute(
            "delete from public.serie_historica_resumo "
            " where condominio_id = %s and ano = %s and mes = %s",
            (condominio_id, ano, mes),
        )
        cursor.execute(
            "delete from public.balancete_composicao "
            " where condominio_id = %s and ano = %s and mes = %s",
            (condominio_id, ano, mes),
        )

        # --- o RESUMO FINANCEIRO (um por fundo + a linha SALDO FINAL) ---
        for linha in balancete.resumo_financeiro:
            fundo = indice.get(para_casamento(linha.descricao))
            rubrica_id = aliases.get(para_casamento(linha.descricao))
            cursor.execute(
                "insert into public.serie_historica_resumo ("
                " condominio_id, ano, mes, bloco, rubrica_alias, rubrica_id, fundo_id,"
                " saldo_anterior, creditos, debitos, saldo, fonte_id, linha_origem"
                ") values (%s, %s, %s, 'conta', %s, %s, %s, %s, %s, %s, %s, %s, %s)",
                (
                    condominio_id,
                    ano,
                    mes,
                    linha.descricao,
                    rubrica_id,
                    fundo["id"] if fundo else None,
                    round(linha.saldo_anterior, 2),
                    round(linha.creditos, 2),
                    round(linha.debitos, 2),
                    round(linha.saldo_final, 2),
                    fonte_balancete_id,
                    0,
                ),
            )
            gravados["serie_historica_resumo"] += 1

        # --- a linha SALDO FINAL do balancete (o TOTAL: e' comparacao) ---
        if balancete.saldo_final_balancete is not None:
            cursor.execute(
                "insert into public.serie_historica_resumo ("
                " condominio_id, ano, mes, bloco, rubrica_alias, rubrica_id, fundo_id,"
                " saldo_anterior, creditos, debitos, saldo, fonte_id, linha_origem"
                ") values (%s, %s, %s, 'conta', 'SALDO FINAL', NULL, NULL, %s, %s, %s, %s, %s, %s)",
                (
                    condominio_id,
                    ano,
                    mes,
                    round(_soma_fundos(balancete), 2),
                    round(_soma_creditos(balancete), 2),
                    round(_soma_debitos(balancete), 2),
                    round(balancete.saldo_final_balancete, 2),
                    fonte_balancete_id,
                    0,
                ),
            )
            gravados["serie_historica_resumo"] += 1

        # --- a COMPOSICAO (por categoria e secao) ---
        for secao, categorias, natureza in (
            (SECAO_RECEITAS, balancete.receitas_ordinarias, "credito"),
            (SECAO_DESPESAS, balancete.despesas_ordinarias, "debito"),
            (SECAO_RECEITAS_EXTRA, balancete.receitas_extraordinarias, "credito"),
            (SECAO_DESPESAS_EXTRA, balancete.despesas_extraordinarias, "debito"),
        ):
            for linha in categorias:
                rubrica_id = aliases.get(para_casamento(linha.categoria))
                fundo = indice.get(para_casamento(linha.categoria))
                if fundo is None and principal is not None:
                    # as categorias ordinarias sao da conta corrente; as
                    # extraordinarias trazem o nome do proprio fundo
                    fundo = principal if secao in (SECAO_RECEITAS, SECAO_DESPESAS) else None
                cursor.execute(
                    "insert into public.balancete_composicao ("
                    " condominio_id, competencia_id, ano, mes, secao, categoria, rubrica_id,"
                    " natureza, valor, fundo_id, fonte_id, linha_origem"
                    ") values (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)",
                    (
                        condominio_id,
                        competencia_id,
                        ano,
                        mes,
                        secao,
                        linha.categoria,
                        rubrica_id,
                        natureza,
                        round(abs(linha.valor), 2),
                        fundo["id"] if fundo else None,
                        fonte_balancete_id,
                        0,
                    ),
                )
                gravados["balancete_composicao"] += 1

        # --- a CONTA DE DESPESAS LOCAIS ---
        if despesas_locais is not None:
            cursor.execute(
                "insert into public.caixa_local_competencia ("
                " condominio_id, competencia_id, saldo_anterior, creditos_remessas,"
                " debitos_despesas, saldo_final, saldo_balancete, fonte_id, linha_origem"
                ") values (%s, %s, %s, %s, %s, %s, %s, %s, %s)"
                " on conflict (competencia_id) do update set"
                "   saldo_anterior = excluded.saldo_anterior,"
                "   creditos_remessas = excluded.creditos_remessas,"
                "   debitos_despesas = excluded.debitos_despesas,"
                "   saldo_final = excluded.saldo_final,"
                "   saldo_balancete = excluded.saldo_balancete,"
                "   fonte_id = excluded.fonte_id",
                (
                    condominio_id,
                    competencia_id,
                    round(float(despesas_locais.saldo_anterior or 0), 2),
                    round(float(despesas_locais.creditos_remessas or 0), 2),
                    round(float(despesas_locais.debitos_despesas or 0), 2),
                    round(float(despesas_locais.saldo_final or 0), 2),
                    round(float(balancete.saldo_caixa_local), 2)
                    if balancete.saldo_caixa_local is not None
                    else None,
                    fonte_despesas_id,
                    1,
                ),
            )
            gravados["caixa_local_competencia"] += 1

        # --- o status das fontes e das competencias ---
        for fonte_id, fonte in ((fonte_balancete_id, "balancete"), (fonte_despesas_id, "caixa_local")):
            if not fonte_id:
                continue
            cursor.execute(
                "update public.fontes_importacao set status = 'importado' where id = %s",
                (fonte_id,),
            )
            cursor.execute(
                "insert into public.status_competencia (competencia_id, fonte, status) "
                "values (%s, %s, 'importado') "
                "on conflict (competencia_id, fonte) do update set status = 'importado'",
                (competencia_id, fonte),
            )

    return {"competencia_id": competencia_id, "gravados": gravados}


def _soma_fundos(balancete: DadosBalancete) -> float:
    return round(sum(l.saldo_final for l in balancete.resumo_financeiro), 2)


def _soma_creditos(balancete: DadosBalancete) -> float:
    return round(sum(l.creditos for l in balancete.resumo_financeiro), 2)


def _soma_debitos(balancete: DadosBalancete) -> float:
    return round(sum(l.debitos for l in balancete.resumo_financeiro), 2)


# ===========================================================================
# A CONTA DE INVESTIMENTO (o extrato do BTG)
# ===========================================================================


def aplicacao_btg(conexao, condominio_id: str) -> dict | None:
    """A aplicacao que recebe a conta de investimento do BTG.

    A conta do BTG e' UMA conta (conta corrente + fundos): ela entra
    inteira na aplicacao "Aplicacao Financeira" — a vinculada ao Fundo de
    Reserva. Se o condominio nao tem essa aplicacao, devolve ``None`` (o
    documento NAO e' promovido: nao se inventa onde o dinheiro esta).
    """
    with conexao.cursor() as cursor:
        cursor.execute(
            "select id, codigo, nome from public.fundos "
            " where condominio_id = %s and natureza = 'aplicacao_financeira' and ativo "
            " order by codigo",
            (condominio_id,),
        )
        linhas = cursor.fetchall()

    for linha in linhas:
        if para_casamento(linha[2]) == NOME_APLICACAO_BTG:
            return {"id": str(linha[0]), "codigo": linha[1], "nome": linha[2]}
    for linha in linhas:
        if para_casamento(linha[1]) == "APL":
            return {"id": str(linha[0]), "codigo": linha[1], "nome": linha[2]}
    return None


def saldo_anterior_da_aplicacao(
    conexao, condominio_id: str, ano: int, mes: int
) -> float | None:
    """O saldo final da ULTIMA posicao anterior desta aplicacao.

    Serve para conferir o saldo anterior do documento com o que o banco
    ja sabe (a conta do BTG e' a mesma de um mes para o outro).
    """
    with conexao.cursor() as cursor:
        cursor.execute(
            "select ac.saldo_final from public.aplicacao_financeira_competencia ac "
            "  join public.competencias c on c.id = ac.competencia_id "
            " where ac.condominio_id = %s "
            "   and (c.ano, c.mes) < (%s, %s) "
            " order by c.ano desc, c.mes desc limit 1",
            (condominio_id, ano, mes),
        )
        linha = cursor.fetchone()
    if not linha or linha[0] is None:
        return None
    return float(linha[0])


def promover_extrato_aplicacao(
    conexao,
    condominio_id: str,
    dados: DadosExtratoAplicacao,
    aplicacao: dict,
    fonte_id: str | None,
) -> dict:
    """Grava a posicao da conta de investimento na tabela das aplicacoes.

    UMA linha por (competencia, aplicacao) — a conta do BTG inteira. A
    equacao da aplicacao e' garantida pelo proprio banco (a constraint
    `aplicacao_financeira_equacao`).

    O `status_competencia` NAO e' tocado: a fonte 'extrato' (no enum do
    banco) pertence ao extrato da CONTA CORRENTE — marcar o extrato do
    BTG como importado ali seria dizer que o documento da conta corrente
    foi lido.
    """
    ano, mes = (int(parte) for parte in dados.competencia.split("-"))
    competencia_id = id_competencia(conexao, condominio_id, ano, mes)

    # a data do dado que gerou a posicao: o fim do periodo escrito no
    # extrato; sem periodo confirmado (o layout numerico), a data mais
    # recente do documento; sem ela, o ultimo dia do mes.
    data_dado = (
        dados.periodo.fim
        if dados.periodo is not None
        else (dados.data_mais_recente or ultimo_dia_do_mes(ano, mes))
    )

    with conexao.cursor() as cursor:
        cursor.execute(
            "insert into public.aplicacao_financeira_competencia ("
            " condominio_id, competencia_id, aplicacao_id, saldo_anterior, aportes,"
            " rendimentos, resgates, impostos_tarifas, movimentacao_liquida,"
            " origem, data_ultima_atualizacao, saldo_final, fonte_id, linha_origem"
            ") values (%s, %s, %s, %s, %s, %s, %s, %s, null, 'extrato', %s, %s, %s, 0)"
            " on conflict (competencia_id, aplicacao_id) do update set"
            "   saldo_anterior = excluded.saldo_anterior,"
            "   aportes = excluded.aportes,"
            "   rendimentos = excluded.rendimentos,"
            "   resgates = excluded.resgates,"
            "   impostos_tarifas = excluded.impostos_tarifas,"
            "   movimentacao_liquida = excluded.movimentacao_liquida,"
            "   origem = excluded.origem,"
            "   data_ultima_atualizacao = excluded.data_ultima_atualizacao,"
            "   saldo_final = excluded.saldo_final,"
            "   fonte_id = excluded.fonte_id",
            (
                condominio_id,
                competencia_id,
                aplicacao["id"],
                round(float(dados.saldo_anterior or 0), 2),
                round(float(dados.aportes or 0), 2),
                round(float(dados.rendimentos or 0), 2),
                round(float(dados.resgates or 0), 2),
                round(float(dados.impostos_tarifas or 0), 2),
                data_dado,
                round(float(dados.saldo_final or 0), 2),
                fonte_id,
            ),
        )
        if fonte_id:
            cursor.execute(
                "update public.fontes_importacao "
                "   set status = 'importado', layout = %s, mensagem = null "
                " where id = %s",
                (LAYOUT_ARQUIVO[TIPO_EXTRATO_APLICACAO], fonte_id),
            )

    return {
        "competencia_id": competencia_id,
        "aplicacao_id": aplicacao["id"],
        "saldo_final": round(float(dados.saldo_final or 0), 2),
    }
