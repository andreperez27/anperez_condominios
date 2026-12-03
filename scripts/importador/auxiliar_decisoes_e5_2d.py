# -*- coding: utf-8 -*-
"""Auxiliar SOMENTE LEITURA da E5.2D: gera a proposta de estrutura de registro
de decisoes humanas (modelo, sem preencher responsavel/data inventados).

Nao modifica os JSON do piloto. Nao escreve em banco.
"""
from __future__ import annotations

import json
from pathlib import Path

from .config import PASTA_DADOS_TRABALHO

PASTA = PASTA_DADOS_TRABALHO / "json" / "2025-05"
NAO_INFORMADO = "NAO INFORMADO"
AGUARDANDO = "AGUARDANDO DECISAO"


def nova_decisao(
    identificador: str,
    tipo: str,
    relacionado: str,
    situacao_original: str,
    recomendacao_opencode: str,
    evidencia: str,
    impacto_regras: str,
) -> dict:
    """Cria um registro de decisao com os campos humanos pendentes."""
    return {
        "id": identificador,
        "competencia": "2025-05",
        "tipo": tipo,
        "relacionado": relacionado,
        "situacao_original": situacao_original,
        "decisao_humana": AGUARDANDO,
        "recomendacao_opencode_nao_aprovada": recomendacao_opencode,
        "justificativa_humana": NAO_INFORMADO,
        "evidencia_utilizada": evidencia,
        "responsavel": NAO_INFORMADO,
        "data_decisao": NAO_INFORMADO,
        "grau_certeza": NAO_INFORMADO,
        "revisavel": True,
        "impacto_regras_futuras": impacto_regras,
        "nota": (
            "Este registro e' uma PROPOSTA do OpenCode. A recomendacao NAO e' "
            "uma decisao humana aprovada. Os campos humanos ficam pendentes."
        ),
    }


def construir_proposta() -> dict:
    """Constroi a proposta de registros para os 33 codigos, 3 transferencias e BENFEITORIAS."""
    registros = []

    # 33 codigos PROVAVEL (recomendacoes geradas, nao aprovadas)
    codigos = [
        ("1001", "CONDOMINOS EM ATRASO", "codigo_exato_sugerida", "CC", "ATRASO_COTA"),
        ("1002", "COTAS CONDOMINIAIS", "codigo_exato_sugerida", "CC", "COTA_CONDOMINIAL"),
        ("1010", "CONSUMO DE GAS", "codigo_exato_sugerida", "CC", "GAS"),
        ("1023", "CORRECAO MONETARIA", "codigo_exato_sugerida", "CC", "CORRECAO_MONETARIA"),
        ("1026", "REND.APLIC.FINANC", "codigo_exato_sugerida", "CC", "RENDIMENTO_APLICACAO"),
        ("1041", "TRANSF. REGUL. ENTRE CONTAS", "codigo_exato_sugerida", "CC", "TRANSFERENCIA_CONTAS"),
        ("1050", "MANUTENCOES DIVERSAS", "prefixo_heuristica", "PA", None),
        ("1052", "CONSUMO DE AGUA", "codigo_exato_sugerida", "CC", "AGUA"),
        ("1098", "MULTAS", "codigo_exato_sugerida", "CC", "MULTAS"),
        ("1102", "TAXA DE ADMINISTRACAO", "codigo_exato_sugerida", "CC", "TAXA_ADMINISTRACAO"),
        ("1561", "CONSERVACAO DE PISCINA", "codigo_exato_sugerida", "CC", "CONSERVACAO_PISCINA"),
        ("1562", "CONSERV. E PRODUTOS P/JARDIM", "prefixo_heuristica", "PINT", None),
        ("1564", "CONSERVACAO DE BOMBAS", "prefixo_heuristica", "PINT", None),
        ("1592", "MANUT. EQ. GINASTICA", "prefixo_heuristica", "PINT", None),
        ("1641", "CONSUMO DE LUZ", "codigo_exato_sugerida", "CC", "ENERGIA_AREA_COMUM"),
        ("1642", "CONSUMO DE AGUA", "codigo_exato_sugerida", "CC", "DESPESA_AGUA"),
        ("1643", "CONSUMO DE GAS", "codigo_exato_sugerida", "CC", "DESPESA_GAS"),
        ("1644", "TELEFONE", "prefixo_heuristica", "CC", None),
        ("1649", "COMPRA DE AGUA", "prefixo_heuristica", "CC", None),
        ("1662", "CUSTAS/HONORARIOS ADVOCATICIOS", "prefixo_heuristica", "CC", None),
        ("1667", "DESPESA C/PESSOAL-TERCEIRIZADO", "codigo_exato_sugerida", "CC", "DESPESA_PESSOAL"),
        ("1681", "HONORARIOS POR ADMINISTRACAO", "prefixo_heuristica", "CC", None),
        ("1693", "SERV. ORGANIZACAO DOCUMENTOS", "prefixo_heuristica", "CC", None),
        ("1702", "ISENCAO DO SINDICO", "prefixo_heuristica", "CC", None),
        ("1714", "CORREIO", "prefixo_heuristica", "CC", None),
        ("1723", "CAIXA LOCAL", "codigo_exato_sugerida", "CC", "CAIXA_LOCAL"),
        ("1747", "CONTRATO - LEITURA DE CONSUMOS", "prefixo_heuristica", "CC", None),
        ("1770", "CONSERV. EQUIP.SEGURANCA", "prefixo_heuristica", "CC", None),
        ("1818", "GESTAO ESOCIAL MENSAL", "prefixo_heuristica", "CC", None),
        ("19002", "COTAS DO MES SALAO DE FESTAS", "codigo_exato_sugerida", "SAL", "SALAO_FESTAS"),
        ("2002", "COTAS DO MES BENFEITORIAS", "codigo_exato_sugerida", "BENF", "BENFEITORIAS"),
        ("3002", "COTAS DO MES FUNDO DE RESERVA", "codigo_exato_sugerida", "FR", "FUNDO_RESERVA"),
        ("3500", "FUNDO DE RESERVA DESPESAS", "prefixo_heuristica", "FR", None),
    ]
    for cod, desc, regra, fundo, rubrica in codigos:
        cadastrado = regra == "codigo_exato_sugerida"
        evidencia = (
            f"Codigo {cod} cadastrado no seed com status 'sugerida'; descricao '{desc}'; "
            f"fundo {fundo}; rubrica {rubrica or 'nao cadastrada'}."
            if cadastrado else
            f"Codigo {cod} NAO cadastrado no seed; descricao '{desc}' no extrato; "
            f"fundo {fundo} inferido por prefixo (heuristica, pode estar incorreto)."
        )
        recomendacao = (
            f"Manter PROVAVEL ate confirmacao humana da rubrica {rubrica or 'a definir'}."
            if cadastrado else
            f"Manter PROVAVEL e revisar fundo (heuristica de prefixo); "
            f"evidencia documental adicional necessaria."
        )
        if cod in ("1050", "1562", "1564", "1592"):
            recomendacao += (
                " ATENCAO: codigo de 4 digitos da familia 1xxx/15xx; o seed trata 1561 como CC, "
                "mas o diagnostico B.2E e a heuristica apontam PA/PINT. Divergencia a resolver."
            )
        registros.append(nova_decisao(
            identificador=f"DEC-COD-{cod}",
            tipo="classificacao_codigo",
            relacionado=cod,
            situacao_original=f"PROVAVEL ({regra}), confianca {0.8 if cadastrado else 0.6}",
            recomendacao_opencode=recomendacao,
            evidencia=evidencia,
            impacto_regras=(
                "Se confirmado: regra de codigo exato podera gerar CONFIRMADO "
                "para este codigo; correcao alimenta regra de alias."
            ),
        ))

    # 3 transferencias
    transferencias = [
        ("DEC-TRF-01", "2025-05-15", "800.19", "1002 / 1702", "VALOR REF.ISENCAO UNID. 000162 - 05/2025"),
        ("DEC-TRF-02", "2025-05-13", "2915.67", "1041 / 2501", "Fornecedor: NADO AZUL PISCINAS - Parcela 2/13"),
        ("DEC-TRF-03", "2025-05-27", "2915.67", "1041 / 2501", "Doc: 1415 - NADO AZUL PISCINAS - Parcela 1/13"),
    ]
    for ident, data, valor, contas, historico in transferencias:
        registros.append(nova_decisao(
            identificador=ident,
            tipo="transferencia_ou_reclassificacao",
            relacionado=f"{data} / R$ {valor} / contas {contas}",
            situacao_original="CANDIDATO FORTE (historico identico nas duas pernas), nao confirmado",
            recomendacao_opencode=(
                "Manter como CANDIDATO e submeter a confirmacao documental da natureza "
                "(transferencia entre fundos, reclassificacao ou isencao). "
                "Nao marcar como transferencia confirmada."
            ),
            evidencia=(
                f"Mesma data {data}, mesmo valor {valor}, historico identico '{historico}' "
                "nas pernas de credito e debito. Sem documento comprobatorio da natureza."
            ),
            impacto_regras=(
                "Se confirmado como reclassificacao: regra de par por historico+valor+data "
                "pode sugerir par; se confirmado como transferencia: alimenta transferencias_internas."
            ),
        ))

    # BENFEITORIAS
    registros.append(nova_decisao(
        identificador="DEC-FUNDO-BENF",
        tipo="associacao_fundo",
        relacionado="CONTA BENFEITORIAS / BENFEITORIAS / contas 1041 e 2501",
        situacao_original="HIPOTESE DOCUMENTAL (nao associado definitivamente)",
        recomendacao_opencode=(
            "Manter como hipotese. Coincidencia de creditos (3.437,58) e debitos (5.831,34) "
            "e' forte, mas nao ha documento que comprove explicitamente a equivalencia "
            "das denominacoes. Exige confirmacao com base no contrato/regulamento do condominio."
        ),
        evidencia=(
            "Balancete 'CONTA BENFEITORIAS' creditos 3.437,58; planilha-resumo 'BENFEITORIAS' "
            "creditos 3.437,58; extrato prefixo 2 creditos 3.437,58 e debitos 5.831,34; "
            "pares 1041<->2501 de 2.915,67 (duas vezes)."
        ),
        impacto_regras=(
            "Se confirmado: alias de fundo 'CONTA BENFEITORIAS' -> BENF e regra de "
            "reclassificacao 1041<->2501 podem ser adicionadas (com aprovacao)."
        ),
    ))

    return {
        "competencia": "2025-05",
        "finalidade": "Proposta de registro de decisoes humanas — NENHUMA decisao aprovada nesta fase",
        "total_registros": len(registros),
        "registros": registros,
        "nota_geral": (
            "Campos 'decisao_humana', 'responsavel', 'data_decisao' e 'grau_certeza' "
            "permanecem AGUARDANDO DECISAO / NAO INFORMADO. Recomendacoes do OpenCode "
            "nao sao decisoes humanas aprovadas."
        ),
    }


def main() -> None:
    proposta = construir_proposta()
    # gravar em arquivo NOVO (nao modifica os JSON originais do piloto)
    destino = PASTA / "proposta_decisoes_e5_2d.json"
    destino.write_text(
        json.dumps(proposta, indent=2, ensure_ascii=False), encoding="utf-8"
    )
    print(f"Proposta gravada: {destino}")
    print(f"Registros: {proposta['total_registros']}")


if __name__ == "__main__":
    main()
