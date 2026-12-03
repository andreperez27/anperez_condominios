"""Modelo intermediario em JSON para o importador (ETAPA E5.2A).

Este modulo define a estrutura dos registros extraídos dos documentos
originais, com rastreabilidade completa até o arquivo e a linha de origem.

Nenhuma escrita no Supabase acontece aqui: apenas leitura de documentos e
geracao de estruturas Python prontas para serializacao em JSON.
"""
from __future__ import annotations

import hashlib
from dataclasses import dataclass, field, asdict
from datetime import date
from pathlib import Path
from typing import Any


def calcular_hash_sha256(caminho: Path) -> str:
    """O hash SHA-256 de um arquivo (para rastreabilidade e idempotencia)."""
    h = hashlib.sha256()
    with caminho.open("rb") as arquivo:
        for bloco in iter(lambda: arquivo.read(65536), b""):
            h.update(bloco)
    return h.hexdigest()


@dataclass
class RegistroExtraido:
    """Um lançamento extraído de um documento, com rastreabilidade completa.

    O identificador do Supabase (id) NÃO é preenchido nesta fase: só entra
    quando o registro é aprovado e gravado no banco (etapa posterior).
    """

    competencia: str
    data: date | None
    codigo_conta: str
    descricao_conta: str
    historico: str
    valor: float
    tipo_movimento: str  # 'credito' | 'debito'
    documento: str | None = None
    unidade_numero: str | None = None
    vencimento: date | None = None

    # Reconhecimento
    fundo_id: str | None = None
    fundo_codigo: str | None = None
    rubrica_id: str | None = None
    rubrica_codigo: str | None = None
    status_reconhecimento: str = "DESCONHECIDO"  # CONFIRMADO | PROVAVEL | DESCONHECIDO | AMBIGUO
    confianca: float | None = None  # 0.0 .. 1.0
    alertas: list[str] = field(default_factory=list)

    # Rastreabilidade (obrigatoria)
    arquivo_origem: str = ""  # caminho relativo do arquivo
    nome_arquivo: str = ""
    hash_sha256: str = ""
    pasta_origem: str = ""
    pagina: int | None = None
    linha_origem: int | None = None
    texto_origem: str = ""  # linha bruta, para conferencia sem reabrir o arquivo
    numero_ocorrencia: int = 1

    # Metadados do documento fonte
    tipo_documento: str = ""  # 'extrato' | 'balancete' | 'despesas_locais' | 'planilha_resumo'
    layout: str = ""  # 'extrato_v2' | 'extrato_v3' | 'balancete_v1' | ...
    competencia_detectada: str = ""

    def para_dict(self) -> dict[str, Any]:
        """Converte para dicionario serializavel em JSON."""
        d = asdict(self)
        # datas -> ISO
        for chave in ("data", "vencimento"):
            valor = d.get(chave)
            d[chave] = valor.isoformat() if valor is not None else None
        return d


@dataclass
class ResultadoProcessamento:
    """O resultado do processamento de um documento (ou de uma competencia)."""

    documento: str  # nome do arquivo
    tipo_documento: str
    competencia: str
    layout: str
    registros: list[RegistroExtraido] = field(default_factory=list)
    erros: list[str] = field(default_factory=list)
    alertas_gerais: list[str] = field(default_factory=list)
    total_registros: int = 0
    total_confirmado: int = 0
    total_provavel: int = 0
    total_desconhecido: int = 0
    total_ambiguo: int = 0

    def para_dict(self) -> dict[str, Any]:
        return {
            "documento": self.documento,
            "tipo_documento": self.tipo_documento,
            "competencia": self.competencia,
            "layout": self.layout,
            "registros": [r.para_dict() for r in self.registros],
            "erros": self.erros,
            "alertas_gerais": self.alertas_gerais,
            "total_registros": self.total_registros,
            "total_confirmado": self.total_confirmado,
            "total_provavel": self.total_provavel,
            "total_desconhecido": self.total_desconhecido,
            "total_ambiguo": self.total_ambiguo,
        }


def status_para_confianca(status: str) -> float | None:
    """Mapeia o status de reconhecimento para um nível de confiança."""
    mapa = {
        "CONFIRMADO": 1.0,
        "PROVAVEL": 0.7,
        "AMBIGUO": 0.4,
        "DESCONHECIDO": 0.0,
    }
    return mapa.get(status)


def novo_registro(
    competencia: str,
    arquivo_origem: str,
    nome_arquivo: str,
    hash_sha256: str,
    tipo_documento: str,
    layout: str,
    linha_origem: int | None = None,
    pagina: int | None = None,
    texto_origem: str = "",
    numero_ocorrencia: int = 1,
) -> RegistroExtraido:
    """Cria um registro vazio com a rastreabilidade preenchida."""
    return RegistroExtraido(
        competencia=competencia,
        data=None,
        codigo_conta="",
        descricao_conta="",
        historico="",
        valor=0.0,
        tipo_movimento="credito",
        arquivo_origem=arquivo_origem,
        nome_arquivo=nome_arquivo,
        hash_sha256=hash_sha256,
        pagina=pagina,
        linha_origem=linha_origem,
        texto_origem=texto_origem,
        numero_ocorrencia=numero_ocorrencia,
        tipo_documento=tipo_documento,
        layout=layout,
    )
