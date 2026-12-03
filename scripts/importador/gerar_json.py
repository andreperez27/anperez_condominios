"""Orquestrador de geração de JSON estruturado (ETAPA E5.2A).

Lê os documentos originais de uma competência (somente leitura), interpreta
os layouts, normaliza os registros e gera um JSON intermediário com
rastreabilidade completa até o arquivo e a linha de origem.

Nenhuma escrita no Supabase acontece aqui. O JSON é gravado apenas no
diretório de trabalho (dados_trabalho/, ignorado pelo Git).
"""
from __future__ import annotations

import json
import logging
from datetime import date
from pathlib import Path
from typing import Any

from .config import PASTA_DADOS_TRABALHO, PASTA_DOCUMENTOS
from .estrutura_json import (
    RegistroExtraido,
    ResultadoProcessamento,
    calcular_hash_sha256,
    novo_registro,
    status_para_confianca,
)
from .modelos import DadosBalancete, DadosDespesasLocais, DadosExtrato, LinhaExtrato
from .parsers.balancete import parse_balancete
from .parsers.despesas_locais import parse_despesas_locais
from .parsers.extrato import ExtratoNaoLidoError, parse_extrato
from .reconhecimento import reconhecer_lancamento, Referencias

LOG = logging.getLogger("importador.json")


def _texto_sem_acento(texto: str) -> str:
    import unicodedata

    texto = unicodedata.normalize("NFKD", texto)
    texto = "".join(c for c in texto if not unicodedata.combining(c))
    return texto.upper().strip()


def _numero_ocorrencia_sequencial(
    ocorrencias: dict[str, int], chave: str
) -> int:
    """Devolve o número de ocorrência (1, 2, ...) de uma mesma tupla."""
    ocorrencias[chave] = ocorrencias.get(chave, 0) + 1
    return ocorrencias[chave]


def _tupla_semantica(linha: LinhaExtrato) -> str:
    """A tupla semântica de uma linha do extrato (para detecção de ocorrência)."""
    return "|".join(
        str(getattr(linha, campo, "")) for campo in (
            "competencia", "codigo_conta", "data", "tipo_movimento",
            "valor", "historico",
        )
    )


def extrair_extrato_para_json(
    caminho: Path,
    competencia: str,
    referencias: Referencias,
    ocorrencias: dict[str, int],
) -> ResultadoProcessamento:
    """Extrai um extrato .xls para o modelo JSON com rastreabilidade."""
    nome = caminho.name
    resultado = ResultadoProcessamento(
        documento=nome,
        tipo_documento="extrato",
        competencia=competencia,
        layout="",
    )

    try:
        dados = parse_extrato(caminho)
    except ExtratoNaoLidoError as erro:
        resultado.erros.append(str(erro))
        return resultado

    resultado.layout = dados.layout or ""
    hash_sha256 = calcular_hash_sha256(caminho)
    #: caminho relativo para rastreabilidade (quando possível); se o arquivo
    #: estiver fora da árvore do projeto (outro drive), usa o caminho como está.
    try:
        arquivo_origem = str(caminho.relative_to(PASTA_DOCUMENTOS.parent))
    except ValueError:
        arquivo_origem = str(caminho)

    # Verificação de fechamento do extrato (auto-teste já feito pelo parser)
    if dados.divergencias:
        for d in dados.divergencias:
            resultado.alertas_gerais.append(d)

    for linha in dados.linhas:
        # número de ocorrência para linhas idênticas no mesmo arquivo
        chave = _tupla_semantica(linha)
        numero_ocorrencia = _numero_ocorrencia_sequencial(ocorrencias, chave)

        reconhecimento = reconhecer_lancamento(
            codigo_conta=linha.codigo_conta,
            descricao_conta=linha.descricao_conta,
            historico=linha.historico,
            valor=linha.valor,
            tipo_movimento=linha.tipo_movimento,
            referencias=referencias,
        )

        registro = novo_registro(
            competencia=competencia,
            arquivo_origem=arquivo_origem,
            nome_arquivo=nome,
            hash_sha256=hash_sha256,
            tipo_documento="extrato",
            layout=dados.layout or "",
            linha_origem=linha.linha_origem,
            texto_origem=linha.texto_origem,
            numero_ocorrencia=numero_ocorrencia,
        )
        registro.data = linha.data
        registro.codigo_conta = linha.codigo_conta
        registro.descricao_conta = linha.descricao_conta
        registro.historico = linha.historico
        registro.valor = linha.valor
        registro.tipo_movimento = linha.tipo_movimento
        registro.documento = linha.documento
        registro.unidade_numero = linha.unidade_numero
        registro.vencimento = linha.vencimento

        # aplica o reconhecimento
        registro.fundo_id = reconhecimento["fundo_id"]
        registro.fundo_codigo = reconhecimento["fundo_codigo"]
        registro.rubrica_id = reconhecimento["rubrica_id"]
        registro.rubrica_codigo = reconhecimento["rubrica_codigo"]
        registro.unidade_id = reconhecimento["unidade_id"]
        registro.unidade_numero = reconhecimento["unidade_numero"]
        registro.status_reconhecimento = reconhecimento["status_reconhecimento"]
        registro.confianca = reconhecimento["confianca"]
        registro.alertas = reconhecimento["alertas"]

        resultado.registros.append(registro)

        # contadores de confiança
        status = reconhecimento["status_reconhecimento"]
        if status == "CONFIRMADO":
            resultado.total_confirmado += 1
        elif status == "PROVAVEL":
            resultado.total_provavel += 1
        elif status == "AMBIGUO":
            resultado.total_ambiguo += 1
        else:
            resultado.total_desconhecido += 1

    resultado.total_registros = len(resultado.registros)
    return resultado


def extrair_balancete_para_json(
    caminho: Path,
    competencia: str,
    referencias: Referencias,
) -> ResultadoProcessamento:
    """Extrai um balancete PDF para o modelo JSON com rastreabilidade."""
    nome = caminho.name
    resultado = ResultadoProcessamento(
        documento=nome,
        tipo_documento="balancete",
        competencia=competencia,
        layout="balancete_v1",
    )

    try:
        dados = parse_balancete(caminho)
    except Exception as erro:  # pragma: no cover - defensivo
        resultado.erros.append(f"não foi possível ler o balancete: {erro}")
        return resultado

    hash_sha256 = calcular_hash_sha256(caminho)
    arquivo_origem = str(caminho)

    # Saldo final do balancete (linha de comparação)
    if dados.saldo_final_balancete is not None:
        resultado.alertas_gerais.append(
            f"SALDO FINAL do balancete: {dados.saldo_final_balancete:.2f}"
        )

    # Resumo financeiro por fundo
    for indice, linha in enumerate(dados.resumo_financeiro, start=1):
        reconhecimento = reconhecer_lancamento(
            codigo_conta="",
            descricao_conta=linha.descricao,
            historico=linha.descricao,
            valor=linha.saldo_final,
            tipo_movimento="credito",
            referencias=referencias,
        )

        registro = novo_registro(
            competencia=competencia,
            arquivo_origem=arquivo_origem,
            nome_arquivo=nome,
            hash_sha256=hash_sha256,
            tipo_documento="balancete",
            layout="balancete_v1",
            pagina=2,  # RESUMO FINANCEIRO fica na página 2
            linha_origem=indice,
            texto_origem=linha.descricao,
            numero_ocorrencia=1,
        )
        registro.data = None
        registro.codigo_conta = ""
        registro.descricao_conta = linha.descricao
        registro.historico = linha.descricao
        registro.valor = linha.saldo_final
        registro.tipo_movimento = "credito"
        registro.fundo_id = reconhecimento["fundo_id"]
        registro.fundo_codigo = reconhecimento["fundo_codigo"]
        registro.rubrica_id = reconhecimento["rubrica_id"]
        registro.rubrica_codigo = reconhecimento["rubrica_codigo"]
        registro.status_reconhecimento = reconhecimento["status_reconhecimento"]
        registro.confianca = reconhecimento["confianca"]
        registro.alertas = reconhecimento["alertas"]

        resultado.registros.append(registro)

        status = reconhecimento["status_reconhecimento"]
        if status == "CONFIRMADO":
            resultado.total_confirmado += 1
        elif status == "PROVAVEL":
            resultado.total_provavel += 1
        elif status == "AMBIGUO":
            resultado.total_ambiguo += 1
        else:
            resultado.total_desconhecido += 1

    resultado.total_registros = len(resultado.registros)
    return resultado


def extrair_despesas_locais_para_json(
    caminho: Path,
    competencia: str,
    referencias: Referencias,
) -> ResultadoProcessamento:
    """Extrai o caixa local PDF para o modelo JSON com rastreabilidade."""
    nome = caminho.name
    resultado = ResultadoProcessamento(
        documento=nome,
        tipo_documento="despesas_locais",
        competencia=competencia,
        layout="caixa_local_v1",
    )

    try:
        dados = parse_despesas_locais(caminho)
    except Exception as erro:  # pragma: no cover - defensivo
        resultado.erros.append(f"não foi possível ler o caixa local: {erro}")
        return resultado

    hash_sha256 = calcular_hash_sha256(caminho)
    arquivo_origem = str(caminho)

    # Registro resumo do caixa local
    registro = novo_registro(
        competencia=competencia,
        arquivo_origem=arquivo_origem,
        nome_arquivo=nome,
        hash_sha256=hash_sha256,
        tipo_documento="despesas_locais",
        layout="caixa_local_v1",
        pagina=1,
        linha_origem=1,
        texto_origem="Resumo da conta de despesas locais",
        numero_ocorrencia=1,
    )
    registro.data = None
    registro.codigo_conta = ""
    registro.descricao_conta = "CAIXA LOCAL"
    registro.historico = "Saldo anterior, créditos (remessas), débitos (despesas) e saldo final"
    registro.valor = float(dados.saldo_final or 0)
    registro.tipo_movimento = "credito" if (dados.saldo_final or 0) >= 0 else "debito"
    registro.status_reconhecimento = "CONFIRMADO"
    registro.confianca = 1.0
    registro.alertas = [
        f"saldo_anterior={dados.saldo_anterior}",
        f"creditos_remessas={dados.creditos_remessas}",
        f"debitos_despesas={dados.debitos_despesas}",
        f"saldo_final={dados.saldo_final}",
    ]

    resultado.registros.append(registro)
    resultado.total_confirmado += 1
    resultado.total_registros = 1
    return resultado


def processar_competencia(
    competencia: str,
    pasta_documentos: Path = PASTA_DOCUMENTOS,
    referencias: Referencias | None = None,
    pasta_saida: Path | None = None,
) -> dict[str, Any]:
    """Processa todos os documentos de uma competência e gera JSON.

    Devolve o dicionário serializável com todos os resultados.
    """
    if referencias is None:
        referencias = Referencias()

    if pasta_saida is None:
        pasta_saida = PASTA_DADOS_TRABALHO / "json" / competencia
    pasta_saida.mkdir(parents=True, exist_ok=True)

    ocorrencias: dict[str, int] = {}
    relatorio: dict[str, Any] = {
        "competencia": competencia,
        "documentos": [],
        "total_registros": 0,
        "total_confirmado": 0,
        "total_provavel": 0,
        "total_desconhecido": 0,
        "total_ambiguo": 0,
        "erros": [],
        "alertas_gerais": [],
    }

    # --- extrato ---
    caminho_extrato = pasta_documentos / f"extrato_condominio_{competencia}.xls"
    if caminho_extrato.exists():
        resultado = extrair_extrato_para_json(
            caminho_extrato, competencia, referencias, ocorrencias
        )
        relatorio["documentos"].append(resultado.para_dict())
        _acumular(relatorio, resultado)
    else:
        relatorio["alertas_gerais"].append(
            f"extrato não encontrado: {caminho_extrato.name}"
        )

    # --- balancete ---
    caminho_balancete = pasta_documentos / f"balancete_{competencia}.pdf"
    if caminho_balancete.exists():
        resultado = extrair_balancete_para_json(
            caminho_balancete, competencia, referencias
        )
        relatorio["documentos"].append(resultado.para_dict())
        _acumular(relatorio, resultado)
    else:
        relatorio["alertas_gerais"].append(
            f"balancete não encontrado: {caminho_balancete.name}"
        )

    # --- despesas locais (caixa local) ---
    caminho_despesas = pasta_documentos / f"despesas_locais_{competencia}.pdf"
    if caminho_despesas.exists():
        resultado = extrair_despesas_locais_para_json(
            caminho_despesas, competencia, referencias
        )
        relatorio["documentos"].append(resultado.para_dict())
        _acumular(relatorio, resultado)
    else:
        relatorio["alertas_gerais"].append(
            f"despesas locais não encontradas: {caminho_despesas.name}"
        )

    # --- grava o JSON (diretório de trabalho, ignorado pelo Git) ---
    caminho_json = pasta_saida / f"{competencia}.json"
    caminho_json.write_text(
        json.dumps(relatorio, indent=2, ensure_ascii=False),
        encoding="utf-8",
    )
    LOG.info("JSON gravado em %s (%d registros)", caminho_json, relatorio["total_registros"])

    return relatorio


def _acumular(relatorio: dict[str, Any], resultado: ResultadoProcessamento) -> None:
    relatorio["total_registros"] += resultado.total_registros
    relatorio["total_confirmado"] += resultado.total_confirmado
    relatorio["total_provavel"] += resultado.total_provavel
    relatorio["total_desconhecido"] += resultado.total_desconhecido
    relatorio["total_ambiguo"] += resultado.total_ambiguo
    relatorio["erros"].extend(resultado.erros)
    relatorio["alertas_gerais"].extend(resultado.alertas_gerais)


def main(competencia: str) -> int:
    """Ponto de entrada para linha de comando."""
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    relatorio = processar_competencia(competencia)
    print(json.dumps(relatorio, indent=2, ensure_ascii=False))
    return 0 if not relatorio["erros"] else 1


if __name__ == "__main__":
    import sys

    competencia = sys.argv[1] if len(sys.argv) > 1 else "2025-05"
    raise SystemExit(main(competencia))
