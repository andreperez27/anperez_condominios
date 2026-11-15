"""As validacoes CRUZADAS do balancete.

Nenhum dado chega as tabelas do painel sem passar por aqui. A falha de
qualquer validacao BLOQUEIA a competencia inteira (e o motivo vai para o
staging).

As validacoes (15/11/2026):

  V1  a soma dos saldos finais dos 5 fundos da Lello = a linha 'SALDO
      FINAL' do balancete (a comparacao — a linha NUNCA e' somada aos
      fundos);
  V2  os creditos da Conta Condominio = o total de receitas ordinarias;
  V3  os debitos da Conta Condominio = o total de despesas ordinarias;
  V4  o total de receitas extraordinarias = os creditos dos 4 fundos que nao
      sao a Conta Condominio;
  V5  o total de despesas extraordinarias = os debitos dos 4 fundos que nao
      sao a Conta Condominio;
  V6  a categoria 'CAIXA LOCAL' das despesas ordinarias = os debitos do PDF
      da conta de despesas locais;
  V7  o saldo anterior = o saldo final da competencia anterior (quando ela
      existe no banco).

⚠️ Sobre V4/V5: no documento real, a saida do Fundo de Reserva para a conta
de investimento (a "TRANSFERENCIA PARA CONTA INVESTIMENTO") e' um debito do
fundo — e o balancete a classifica como despesa extraordinaria. A regra
confere com o documento (o debito do fundo e' o debito do fundo), mas a
transferencia NAO e' despesa do condominio: e' mudanca de lugar. Por isso o
painel marca a variacao como provisoria enquanto as movimentacoes entre
contas nao estiverem classificadas (a etapa E).
"""

from __future__ import annotations

from .modelos import DadosBalancete, DadosDespesasLocais, ResultadoValidacao
from .texto import para_casamento

#: O nome (normalizado) da categoria que e' a conta de despesas locais.
CATEGORIA_CAIXA_LOCAL = "CAIXA LOCAL"


def _soma(valores) -> float:
    return round(sum(float(v or 0) for v in valores), 2)


def _por_nome(dados: DadosBalancete) -> dict[str, object]:
    """As linhas do resumo financeiro, indexadas pelo nome normalizado."""
    return {para_casamento(linha.descricao): linha for linha in dados.resumo_financeiro}


def _categoria_caixa_local(dados: DadosBalancete) -> float | None:
    """O valor da categoria 'CAIXA LOCAL' nas despesas ordinarias."""
    for linha in dados.despesas_ordinarias:
        if para_casamento(linha.categoria) == CATEGORIA_CAIXA_LOCAL:
            return abs(linha.valor)
    return None


def validar(
    balancete: DadosBalancete,
    despesas_locais: DadosDespesasLocais | None,
    fundo_principal: str,
    saldos_anteriores: dict[str, float] | None = None,
) -> list[ResultadoValidacao]:
    """Roda as validacoes cruzadas de uma competencia.

    `fundo_principal` e' o nome normalizado do fundo principal (a Conta
    Condominio). `saldos_anteriores` e' o saldo final POR FUNDO da
    competencia anterior (vazio quando ela ainda nao foi importada).
    """
    resultados: list[ResultadoValidacao] = []
    fundos = _por_nome(balancete)

    def adicionar(nome: str, passou: bool, mensagem: str, esperado=None, encontrado=None):
        resultados.append(
            ResultadoValidacao(
                nome=nome,
                passou=passou,
                mensagem=mensagem,
                valor_esperado=esperado,
                valor_encontrado=encontrado,
            )
        )

    # --- V1: a soma dos fundos = o SALDO FINAL do balancete ---
    soma_fundos = _soma(linha.saldo_final for linha in balancete.resumo_financeiro)
    saldo_final = balancete.saldo_final_balancete
    passou = saldo_final is not None and abs(soma_fundos - saldo_final) <= 0.01
    adicionar(
        "V1 soma dos fundos = SALDO FINAL",
        passou,
        "" if passou else (
            f"a soma dos saldos finais dos fundos ({soma_fundos:.2f}) nao bate com a "
            f"linha SALDO FINAL do balancete ({saldo_final})"
        ),
        esperado=saldo_final,
        encontrado=soma_fundos,
    )

    # --- V2/V3: a Conta Condominio = as receitas/despesas ordinarias ---
    conta = fundos.get(fundo_principal)
    total_receitas = _soma(linha.valor for linha in balancete.receitas_ordinarias)
    total_despesas = _soma(abs(linha.valor) for linha in balancete.despesas_ordinarias)

    if conta is None:
        adicionar("V2 creditos da Conta Condominio = receitas ordinarias", False,
                  f"o balancete nao tem a linha do fundo '{fundo_principal}'")
        adicionar("V3 debitos da Conta Condominio = despesas ordinarias", False,
                  f"o balancete nao tem a linha do fundo '{fundo_principal}'")
    else:
        passou = abs(conta.creditos - total_receitas) <= 0.01
        adicionar(
            "V2 creditos da Conta Condominio = receitas ordinarias",
            passou,
            "" if passou else (
                f"os creditos da Conta Condominio ({conta.creditos:.2f}) nao batem com o "
                f"total de receitas ordinarias ({total_receitas:.2f})"
            ),
            esperado=total_receitas,
            encontrado=conta.creditos,
        )
        passou = abs(conta.debitos - total_despesas) <= 0.01
        adicionar(
            "V3 debitos da Conta Condominio = despesas ordinarias",
            passou,
            "" if passou else (
                f"os debitos da Conta Condominio ({conta.debitos:.2f}) nao batem com o "
                f"total de despesas ordinarias ({total_despesas:.2f})"
            ),
            esperado=total_despesas,
            encontrado=conta.debitos,
        )

    # --- V4/V5: os 4 fundos que nao sao a Conta Condominio ---
    outros = [l for l in balancete.resumo_financeiro
              if para_casamento(l.descricao) != fundo_principal]
    creditos_outros = _soma(l.creditos for l in outros)
    debitos_outros = _soma(l.debitos for l in outros)

    total_receitas_extra = _soma(linha.valor for linha in balancete.receitas_extraordinarias)
    passou = abs(creditos_outros - total_receitas_extra) <= 0.01
    adicionar(
        "V4 receitas extraordinarias = creditos dos demais fundos",
        passou,
        "" if passou else (
            f"as receitas extraordinarias ({total_receitas_extra:.2f}) nao batem com os "
            f"creditos dos demais fundos ({creditos_outros:.2f})"
        ),
        esperado=creditos_outros,
        encontrado=total_receitas_extra,
    )

    total_despesas_extra = _soma(abs(linha.valor) for linha in balancete.despesas_extraordinarias)
    passou = abs(debitos_outros - total_despesas_extra) <= 0.01
    adicionar(
        "V5 despesas extraordinarias = debitos dos demais fundos",
        passou,
        "" if passou else (
            f"as despesas extraordinarias ({total_despesas_extra:.2f}) nao batem com os "
            f"debitos dos demais fundos ({debitos_outros:.2f})"
        ),
        esperado=debitos_outros,
        encontrado=total_despesas_extra,
    )

    # --- V6: a categoria CAIXA LOCAL = os debitos do PDF de despesas locais ---
    if despesas_locais is None:
        adicionar("V6 CAIXA LOCAL = debitos das despesas locais", False,
                  "nao ha o PDF da conta de despesas locais da competencia")
    else:
        categoria = _categoria_caixa_local(balancete)
        if categoria is None:
            adicionar("V6 CAIXA LOCAL = debitos das despesas locais", False,
                      "o balancete nao tem a categoria 'CAIXA LOCAL'")
        else:
            # os debitos que SAO despesa (sem as devolucoes — o balancete
            # tambem as exclui da categoria 'CAIXA LOCAL').
            esperado = round(
                float(
                    despesas_locais.debitos_apenas_despesas
                    if despesas_locais.debitos_apenas_despesas
                    else (despesas_locais.debitos_despesas or 0)
                ),
                2,
            )
            passou = abs(categoria - esperado) <= 0.01
            adicionar(
                "V6 CAIXA LOCAL = debitos das despesas locais",
                passou,
                "" if passou else (
                    f"a categoria CAIXA LOCAL do balancete ({categoria:.2f}) nao bate com os "
                    f"debitos do PDF de despesas locais ({esperado:.2f})"
                ),
                esperado=esperado,
                encontrado=categoria,
            )

    # --- V7: o saldo anterior de CADA FUNDO = o saldo final do mesmo fundo
    #         na competencia anterior ---
    if saldos_anteriores:
        divergentes = []
        for linha in balancete.resumo_financeiro:
            nome = para_casamento(linha.descricao)
            if nome not in saldos_anteriores:
                continue
            esperado = round(saldos_anteriores[nome], 2)
            if abs(round(linha.saldo_anterior, 2) - esperado) > 0.01:
                divergentes.append(
                    f"{linha.descricao}: {linha.saldo_anterior:.2f} (esperado {esperado:.2f})"
                )
        adicionar(
            "V7 saldo anterior = saldo final da competencia anterior",
            not divergentes,
            "" if not divergentes else (
                "o saldo anterior nao bate com o saldo final da competencia anterior ("
                + "; ".join(divergentes)
                + ")"
            ),
        )

    return resultados


def reprovou(resultados: list[ResultadoValidacao]) -> list[ResultadoValidacao]:
    """As validacoes que FALHARAM."""
    return [r for r in resultados if not r.passou]
