# -*- coding: utf-8 -*-
"""Execucao da IMPORTACAO PILOTO 2025-05 (ETAPA E5.2B).

SOMENTE LEITURA dos documentos originais. Nenhuma escrita no Supabase.
Gera:
  - JSON separado por tipo de documento
  - Pacote consolidado
  - Relatorio de execucao (evidencias)

Toda escrita acontece em dados_trabalho/ (ignorado pelo Git).
"""
from __future__ import annotations

import hashlib
import json
import logging
import sys
from datetime import date
from pathlib import Path
from typing import Any

from .carregar_referencias import carregar_referencias
from .config import PASTA_DADOS_TRABALHO
from .estrutura_json import (
    RegistroExtraido,
    calcular_hash_sha256,
    novo_registro,
)
from .gerar_json import (
    extrair_balancete_para_json,
    extrair_despesas_locais_para_json,
    extrair_extrato_para_json,
)
from .modelos import LinhaExtrato
from .parsers.balancete import parse_balancete
from .parsers.despesas_locais import parse_despesas_locais
from .parsers.extrato import parse_extrato
from .parsers.planilha_resumo import parse_planilha_resumo
from .reconhecimento import (
    Referencias,
    classificar_ambiguidade_consumo_agua,
    reconhecer_lancamento,
)

LOG = logging.getLogger("piloto")

COMPETENCIA = "2025-05"
BASE_ORIGINAL = Path.home() / "Desktop" / "condominio" / "app condominial" / "data" / "renamed"
PASTA_SAIDA = PASTA_DADOS_TRABALHO / "json" / "2025-05"


def sha256(caminho: Path) -> str:
    return hashlib.sha256(caminho.read_bytes()).hexdigest()


def _doc(caminho: Path) -> dict[str, Any]:
    return {
        "nome": caminho.name,
        "caminho": str(caminho),
        "formato": caminho.suffix.lower(),
        "bytes": caminho.stat().st_size,
        "sha256": sha256(caminho),
    }


def executar() -> dict[str, Any]:
    PASTA_SAIDA.mkdir(parents=True, exist_ok=True)
    documentos = {
        "extrato": BASE_ORIGINAL / "extrato_condominio_2025-05.xls",
        "balancete": BASE_ORIGINAL / "balancete_2025-05.pdf",
        "caixa_local": BASE_ORIGINAL / "despesas_locais_2025-05.pdf",
        "planilha_resumo": BASE_ORIGINAL / "planilha_resumo.xlsx",
    }

    relatorio: dict[str, Any] = {
        "competencia": COMPETENCIA,
        "documentos_entrada": [_doc(p) for p in documentos.values()],
        "parsers": {},
        "reconhecimento": {},
        "duplicidades": {},
        "conciliacao": {},
        "limitações": [],
        "arquivos_gerados": [],
    }

    referencias = carregar_referencias()
    ocorrencias: dict[str, int] = {}

    # =====================================================================
    # 1. EXTRATO (com métricas detalhadas de linhas ignoradas)
    # =====================================================================
    extrato = parse_extrato(documentos["extrato"])
    cabecalhos_ignorados = 0
    totais_ignorados = 0
    linhas_nao_interpretadas: list[str] = []
    linhas_dados = 0
    for idx, linha in enumerate(extrato.linhas):
        linhas_dados += 1
    # O parser ja separou cabecalho e RESUMO; contar pelo arquivo bruto
    import xlrd
    livro = xlrd.open_workbook(str(documentos["extrato"]))
    planilha = livro.sheet_by_index(0)
    for r in range(planilha.nrows):
        valores = [planilha.cell_value(r, c) for c in range(planilha.ncols)]
        texto = " ".join(str(v) for v in valores if v not in (None, ""))
        if not texto.strip():
            continue
        # normalizar sem acento para casar 'DÉBITO'/'CRÉDITO'
        import unicodedata
        norm = unicodedata.normalize("NFKD", texto.upper())
        norm = "".join(ch for ch in norm if not unicodedata.combining(ch))
        if "PERIODO" in norm or ("DEBITO" in norm and "CREDITO" in norm):
            cabecalhos_ignorados += 1
        if "SALDO INICIAL" in norm or "DEBITO TOTAL" in norm or "CREDITO TOTAL" in norm or "SALDO FINAL" in norm:
            totais_ignorados += 1

    soma_creditos = round(sum(l.valor for l in extrato.linhas if l.tipo_movimento == "credito"), 2)
    soma_debitos = round(sum(l.valor for l in extrato.linhas if l.tipo_movimento == "debito"), 2)

    relatorio["parsers"]["extrato"] = {
        "layout": extrato.layout,
        "competencia": extrato.competencia,
        "linhas_no_arquivo": planilha.nrows,
        "linhas_de_dados": linhas_dados,
        "lancamentos_extraidos": len(extrato.linhas),
        "cabecalhos_ignorados": cabecalhos_ignorados,
        "totais_e_saldos_ignorados": totais_ignorados,
        "linhas_nao_interpretadas": linhas_nao_interpretadas,
        "debitos_totais": soma_debitos,
        "creditos_totais": soma_creditos,
        "saldo_inicial": extrato.saldo_inicial,
        "saldo_final": extrato.saldo_final,
        "fecha_contra_resumo": extrato.fecha,
        "divergencias": extrato.divergencias,
    }

    # JSON separado do extrato (via gerar_json, com reconhecimento)
    resultado_extrato = extrair_extrato_para_json(
        documentos["extrato"], COMPETENCIA, referencias, ocorrencias
    )
    (PASTA_SAIDA / "extrato.json").write_text(
        json.dumps(resultado_extrato.para_dict(), indent=2, ensure_ascii=False),
        encoding="utf-8",
    )
    relatorio["arquivos_gerados"].append(str(PASTA_SAIDA / "extrato.json"))

    # =====================================================================
    # 2. BALANCETE
    # =====================================================================
    balancete = parse_balancete(documentos["balancete"])
    relatorio["parsers"]["balancete"] = {
        "competencia": balancete.competencia,
        "fundos_identificados": [l.descricao for l in balancete.resumo_financeiro],
        "saldo_final_balancete": balancete.saldo_final_balancete,
        "saldo_caixa_local": balancete.saldo_caixa_local,
        "resumo_financeiro": [
            {
                "fundo": l.descricao,
                "saldo_anterior": l.saldo_anterior,
                "creditos": l.creditos,
                "debitos": l.debitos,
                "saldo_final": l.saldo_final,
            }
            for l in balancete.resumo_financeiro
        ],
        "totais_impressos": balancete.totais_impressos,
    }
    resultado_balancete = extrair_balancete_para_json(
        documentos["balancete"], COMPETENCIA, referencias
    )
    (PASTA_SAIDA / "balancete.json").write_text(
        json.dumps(resultado_balancete.para_dict(), indent=2, ensure_ascii=False),
        encoding="utf-8",
    )
    relatorio["arquivos_gerados"].append(str(PASTA_SAIDA / "balancete.json"))

    # =====================================================================
    # 3. CAIXA LOCAL
    # =====================================================================
    despesas = parse_despesas_locais(documentos["caixa_local"])
    equacao_ok = (
        despesas.saldo_anterior is not None
        and despesas.creditos_remessas is not None
        and despesas.debitos_despesas is not None
        and despesas.saldo_final is not None
        and abs(
            (despesas.saldo_anterior + despesas.creditos_remessas - despesas.debitos_despesas)
            - despesas.saldo_final
        ) <= 0.01
    )
    relatorio["parsers"]["caixa_local"] = {
        "competencia": despesas.competencia,
        "saldo_anterior": despesas.saldo_anterior,
        "debitos_despesas": despesas.debitos_despesas,
        "creditos_remessas": despesas.creditos_remessas,
        "saldo_final": despesas.saldo_final,
        "equacao_fecha": equacao_ok,
        "totais_impressos": despesas.totais_impressos,
    }
    resultado_caixa = extrair_despesas_locais_para_json(
        documentos["caixa_local"], COMPETENCIA, referencias
    )
    (PASTA_SAIDA / "caixa_local.json").write_text(
        json.dumps(resultado_caixa.para_dict(), indent=2, ensure_ascii=False),
        encoding="utf-8",
    )
    relatorio["arquivos_gerados"].append(str(PASTA_SAIDA / "caixa_local.json"))

    # =====================================================================
    # 4. PLANILHA-RESUMO (bloco 05/2025)
    # =====================================================================
    blocos = parse_planilha_resumo(documentos["planilha_resumo"], COMPETENCIA)
    bloco = blocos[0] if blocos else None
    relatorio["parsers"]["planilha_resumo"] = {
        "bloco_encontrado": bloco is not None,
        "competencia": bloco.competencia if bloco else None,
        "linha_inicio": bloco.linha_inicio if bloco else None,
        "fundos": [
            {
                "descricao": l.descricao,
                "saldo_anterior": l.saldo_anterior,
                "creditos": l.creditos,
                "debitos": l.debitos,
                "saldo": l.saldo,
                "tem_formula": l.tem_formula,
                "linha_origem": l.linha_origem,
            }
            for l in bloco.linhas
        ] if bloco else [],
    }
    if bloco and bloco.tem_formula:
        relatorio["limitações"].append(
            "A planilha-resumo usa FORMULAS sem cache para saldo anterior e saldo final "
            "no bloco 05/2025: esses valores nao podem ser lidos como numero. "
            "Creditos e debitos (valores literais) foram extraidos. Nenhum valor foi inventado."
        )
    if bloco:
        # JSON separado da planilha-resumo
        regs_resumo = []
        for l in bloco.linhas:
            reg = novo_registro(
                competencia=COMPETENCIA,
                arquivo_origem=str(documentos["planilha_resumo"]),
                nome_arquivo=documentos["planilha_resumo"].name,
                hash_sha256=sha256(documentos["planilha_resumo"]),
                tipo_documento="planilha_resumo",
                layout="planilha_resumo_v1",
                linha_origem=l.linha_origem,
                texto_origem=l.texto_origem,
            )
            reg.descricao_conta = l.descricao
            reg.historico = l.descricao
            reg.valor = float(l.saldo or 0)
            reg.tipo_movimento = "credito"
            reg.status_reconhecimento = "DESCONHECIDO" if l.tem_formula else "CONFIRMADO"
            reg.confianca = 0.0 if l.tem_formula else 1.0
            reg.alertas = (
                ["valor de saldo e' formula sem cache (nao lido como numero)"] if l.tem_formula else []
            )
            regs_resumo.append(reg)
        dados_resumo = {
            "competencia": COMPETENCIA,
            "documento": documentos["planilha_resumo"].name,
            "bloco": bloco.competencia,
            "registros": [r.para_dict() for r in regs_resumo],
            "total_registros": len(regs_resumo),
        }
        (PASTA_SAIDA / "planilha_resumo.json").write_text(
            json.dumps(dados_resumo, indent=2, ensure_ascii=False), encoding="utf-8"
        )
        relatorio["arquivos_gerados"].append(str(PASTA_SAIDA / "planilha_resumo.json"))

    # =====================================================================
    # 5. RECONHECIMENTO (separado por estado)
    # =====================================================================
    grupos: dict[str, int] = {s: 0 for s in ("CONFIRMADO", "PROVAVEL", "DESCONHECIDO", "AMBIGUO")}
    for reg in resultado_extrato.registros:
        grupos[reg.status_reconhecimento] = grupos.get(reg.status_reconhecimento, 0) + 1
    codigos_reconhecidos = [r.codigo_conta for r in resultado_extrato.registros if r.status_reconhecimento == "CONFIRMADO"]
    codigos_provaveis = [r.codigo_conta for r in resultado_extrato.registros if r.status_reconhecimento == "PROVAVEL"]
    codigos_desconhecidos = sorted(
        {r.codigo_conta for r in resultado_extrato.registros if r.status_reconhecimento == "DESCONHECIDO"}
    )
    relatorio["reconhecimento"] = {
        "contadores": grupos,
        "codigos_confirmados_exemplos": sorted(set(codigos_reconhecidos))[:10],
        "codigos_provaveis_total": len(set(codigos_provaveis)),
        "codigos_desconhecidos_total": len(codigos_desconhecidos),
        "codigos_desconhecidos_exemplos": codigos_desconhecidos[:20],
        "referencias_carregadas": {
            "fundos": len(referencias.fundos),
            "rubricas": len(referencias.rubricas),
            "aliases": len(referencias.aliases),
            "contas_origem": len(referencias.contas_origem),
            "unidades": len(referencias.unidades),
        },
    }

    # CONSUMO DE AGUA: código 1052 (receita) e 1642 (despesa)
    agua = {}
    for cod in ("1052", "1642"):
        conta = referencias.contas_origem.get(cod)
        regs_cod = [r for r in resultado_extrato.registros if r.codigo_conta == cod]
        agua[cod] = {
            "descricao_seed": conta.descricao_origem if conta else None,
            "rubrica_seed": conta.rubrica_codigo if conta else None,
            "status_seed": conta.status if conta else None,
            "ocorrencias_no_extrato": len(regs_cod),
            "status_reconhecimento": regs_cod[0].status_reconhecimento if regs_cod else None,
        }
    # teste explicito de ambiguidade da E5.2A: sem codigo -> AMBIGUO; com codigo -> CONFIRMADO
    ambiguidade_sem_codigo = classificar_ambiguidade_consumo_agua(
        codigo_conta="", tipo_movimento="credito", referencias=referencias
    )
    agua["teste_ambiguidade_sem_codigo"] = {
        "status": ambiguidade_sem_codigo["status_reconhecimento"],
        "confianca": ambiguidade_sem_codigo["confianca"],
        "alertas": ambiguidade_sem_codigo["alertas"],
    }
    relatorio["reconhecimento"]["consumo_agua"] = agua

    # transferencias: possiveis pares (valor igual na mesma competencia, sensitive a direcao)
    possiveis_transferencias = _detectar_possiveis_transferencias(resultado_extrato.registros)
    relatorio["transferencias"] = {
        "comparador_de_pares_implementado": False,
        "limitacao": (
            "A deteccao de pares de transferencia (com contrapartida) nao foi implementada "
            "na E5.2A. Foram identificadas apenas candidaturas por igualdade de valor e "
            "data. Nenhuma transferencia foi marcada como confirmada automaticamente."
        ),
        "candidatos_por_valor_data": len(possiveis_transferencias),
        "exemplos": possiveis_transferencias[:10],
    }

    # =====================================================================
    # 6. DUPLICIDADES (limitacao documentada, sem exclusao)
    # =====================================================================
    pares = _detectar_ocorrencias_repetidas(resultado_extrato.registros)
    relatorio["duplicidades"] = {
        "comparador_de_tuplas_implementado": False,
        "limitacao": (
            "O comparador de tuplas (deteccao de duplicidade real vs ocorrencia legitima) "
            "nao foi implementado na E5.2A. Foram identificadas apenas ocorrencias "
            "sequentialmente repetidas da mesma tupla. Nenhum registro foi excluido."
        ),
        "ocorrencias_repetidas_encontradas": len(pares),
        "exemplos": pares[:10],
        "registros_preservados": len(resultado_extrato.registros),
        "registros_excluidos": 0,
    }

    # =====================================================================
    # 7. CONCILIACAO (valores extraidos, NAO constantes)
    # =====================================================================
    # referencias independentes da E5.1 (usadas SOMENTE na coluna de comparacao)
    ref_saldo_final = 61171.90
    ref_caixa_debito = 773.18
    ref_caixa_credito = 773.18
    ref_caixa_saldo = 0.00

    # valores extraidos
    ext_saldo_final = extrato.saldo_final
    cxa_debito = despesas.debitos_despesas
    cxa_credito = despesas.creditos_remessas
    cxa_saldo = despesas.saldo_final

    def linha(nome, extraido, referencia):
        if extraido is None:
            return {"verificacao": nome, "valor_extraido": None, "valor_referencia": referencia,
                    "diferenca": None, "resultado": "NAO EXTRAIVEL"}
        diff = round(float(extraido) - referencia, 2)
        return {"verificacao": nome, "valor_extraido": round(float(extraido), 2),
                "valor_referencia": referencia, "diferenca": diff,
                "resultado": "OK" if abs(diff) <= 0.01 else "DIVERGENTE"}

    relatorio["conciliacao"] = {
        "linhas": [
            linha("Saldo final bancario", ext_saldo_final, ref_saldo_final),
            linha("Caixa local - debito", cxa_debito, ref_caixa_debito),
            linha("Caixa local - credito", cxa_credito, ref_caixa_credito),
            linha("Caixa local - saldo final", cxa_saldo, ref_caixa_saldo),
        ],
        "saldo_final_balancete": balancete.saldo_final_balancete,
        "fecha_extrato_contra_resumo": extrato.fecha,
        "equacao_caixa_fecha": equacao_ok,
        "nota": (
            "Valores de referencia usados apenas na comparacao. "
            "Nenhum valor foi gravado, corrigido ou preenchido pelo codigo a partir deles."
        ),
    }

    # comparacao por fundo: extrato (prefixo) x balancete (resumo) x planilha-resumo
    por_fundo = []
    for l in balancete.resumo_financeiro:
        nome_norm = l.descricao.strip().upper()
        # creditos da planilha-resumo pelo nome
        cred_resumo = None
        if bloco:
            for lr in bloco.linhas:
                if lr.descricao.strip().upper() == nome_norm:
                    cred_resumo = lr.creditos
                    break
        por_fundo.append({
            "fundo": l.descricao,
            "creditos_balancete": l.creditos,
            "creditos_resumo": cred_resumo,
            "diferenca": round(l.creditos - cred_resumo, 2) if cred_resumo is not None else None,
        })
    relatorio["conciliacao"]["por_fundo"] = por_fundo

    # =====================================================================
    # 8. PACOTE CONSOLIDADO
    # =====================================================================
    consolidado = {
        "competencia": COMPETENCIA,
        "documentos_entrada": relatorio["documentos_entrada"],
        "parsers": relatorio["parsers"],
        "reconhecimento": relatorio["reconhecimento"],
        "duplicidades": relatorio["duplicidades"],
        "conciliacao": relatorio["conciliacao"],
        "limitações": relatorio["limitações"],
        "total_registros_extraidos": (
            len(resultado_extrato.registros)
            + len(resultado_balancete.registros)
            + len(resultado_caixa.registros)
            + len(regs_resumo if bloco else [])
        ),
        "arquivos_gerados": relatorio["arquivos_gerados"],
        "nota": "Pacote consolidado. Nenhum dado foi gravado em banco.",
    }
    caminho_consolidado = PASTA_SAIDA / "consolidado.json"
    caminho_consolidado.write_text(
        json.dumps(consolidado, indent=2, ensure_ascii=False), encoding="utf-8"
    )
    relatorio["arquivos_gerados"].append(str(caminho_consolidado))

    # relatorio de execucao (o proprio dicionario, sem os registros completos)
    (PASTA_SAIDA / "relatorio_execucao.json").write_text(
        json.dumps(relatorio, indent=2, ensure_ascii=False), encoding="utf-8"
    )

    return relatorio


def _detectar_possiveis_transferencias(registros: list[RegistroExtraido]) -> list[dict[str, Any]]:
    """Candidatos a par de transferencia: mesmo valor, direcoes opostas, mesma data."""
    por_chave: dict[tuple, list[RegistroExtraido]] = {}
    for r in registros:
        chave = (r.data, r.valor)
        por_chave.setdefault(chave, []).append(r)
    candidatos = []
    for (data, valor), grupo in por_chave.items():
        creditos = [r for r in grupo if r.tipo_movimento == "credito"]
        debitos = [r for r in grupo if r.tipo_movimento == "debito"]
        if creditos and debitos:
            candidatos.append({
                "data": str(data),
                "valor": valor,
                "creditos": len(creditos),
                "debitos": len(debitos),
                "codigos": sorted({r.codigo_conta for r in grupo}),
            })
    return candidatos


def _detectar_ocorrencias_repetidas(registros: list[RegistroExtraido]) -> list[dict[str, Any]]:
    """Ocorrencias sequenciais repetidas da mesma tupla (sem excluir nada)."""
    vistos: dict[str, list[int]] = {}
    for r in registros:
        chave = f"{r.data}|{r.codigo_conta}|{r.valor}|{r.tipo_movimento}|{r.historico}"
        vistos.setdefault(chave, []).append(r.numero_ocorrencia)
    return [
        {"chave": chave[:80], "ocorrencias": nums}
        for chave, nums in vistos.items()
        if len(nums) > 1
    ][:50]


def main() -> int:
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    relatorio = executar()
    print(json.dumps(relatorio, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
