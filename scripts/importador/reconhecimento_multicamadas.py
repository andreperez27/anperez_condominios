# -*- coding: utf-8 -*-
"""Reconhecimento Inteligente Multicamadas (ETAPA E5.2E).

Implementa o fluxo de reconhecimento por evidencias descrito na E5.2E,
REUTILIZANDO os componentes existentes (reconhecimento.py, carregar_referencias.py,
estrutura_json.py). NAO cria arquitetura paralela.

Duas confiancas INDEPENDENTES:
  A. confiabilidade_codigo   -> o codigo original tem mapeamento seguro?
  B. confiabilidade_classificacao -> o conjunto de evidencias sustenta a classificacao?

Estados de resultado (CAMADA 5):
  RECONHECIDO  - evidencia suficiente, consistente e sustentada por regra validada
  INFERIDO     - evidencias sugerem classificacao, sem confirmacao suficiente
  AMBIGUO      - evidencias conflitantes ou mais de uma classificacao plausivel
  DESCONHECIDO - evidencias insuficientes

NENHUM resultado INFERIDO/AMBIGUO/DESCONHECIDO e' promovido a RECONHECIDO
automaticamente. NENHUMA classificacao original e' alterada.

SOMENTE LEITURA: nenhuma conexao com Supabase, nenhuma escrita em banco.
"""
from __future__ import annotations

import re
import unicodedata
from dataclasses import dataclass, field
from typing import Any

from .reconhecimento import (
    Referencias,
    _normalizar,
    _extrair_prefixo_codigo,
)


# =====================================================================
# CONFIANCA DO CODIGO (indicador A)
# =====================================================================

CONFIANCA_CODIGO = {
    "VALIDADO_SEM_CONFLITO": "codigo validado e sem divergencia entre fontes",
    "SUGERIDO": "codigo cadastrado mas status 'sugerida' (nao validado por humano)",
    "PREFIXO": "codigo nao cadastrado; fundo inferido apenas por prefixo",
    "DIVERGENTE": "codigo com divergencia entre fontes de referencia (seed x B.2E)",
    "DESCONHECIDO": "codigo sem mapeamento cadastrado",
}

# Codigos com divergencia documentada entre seed e diagnostico B.2E (ETAPA ZERO E5.2E)
CODIGOS_DIVERGENTES = {"1050", "1051", "1561", "1562", "1564", "1592"}


def avaliar_confiabilidade_codigo(
    codigo: str,
    referencias: Referencias,
) -> dict[str, Any]:
    """Indicador A: o codigo original possui mapeamento seguro?"""
    codigo = (codigo or "").strip()
    conta = referencias.contas_origem.get(codigo)

    if codigo in CODIGOS_DIVERGENTES:
        return {
            "nivel": "DIVERGENTE",
            "descricao": CONFIANCA_CODIGO["DIVERGENTE"],
            "conta_cadastrada": conta is not None,
            "evidencias": ["divergencia seed x B.2E registrada na ETAPA ZERO da E5.2E"],
        }
    if conta is not None:
        if conta.status == "confirmada":
            return {
                "nivel": "VALIDADO_SEM_CONFLITO",
                "descricao": CONFIANCA_CODIGO["VALIDADO_SEM_CONFLITO"],
                "conta_cadastrada": True,
                "evidencias": [f"conta {codigo} cadastrada com status 'confirmada'"],
            }
        return {
            "nivel": "SUGERIDO",
            "descricao": CONFIANCA_CODIGO["SUGERIDO"],
            "conta_cadastrada": True,
            "evidencias": [f"conta {codigo} cadastrada com status 'sugerida'"],
        }
    if _extrair_prefixo_codigo(codigo):
        return {
            "nivel": "PREFIXO",
            "descricao": CONFIANCA_CODIGO["PREFIXO"],
            "conta_cadastrada": False,
            "evidencias": [f"prefixo '{_extrair_prefixo_codigo(codigo)}' disponivel como heuristic"],
        }
    return {
        "nivel": "DESCONHECIDO",
        "descricao": CONFIANCA_CODIGO["DESCONHECIDO"],
        "conta_cadastrada": False,
        "evidencias": ["sem mapeamento e sem prefixo identificavel"],
    }


# =====================================================================
# CAMADAS DE EVIDENCIA
# =====================================================================

@dataclass
class EvidenciaCamada:
    """Evidencia produzida por uma camada de reconhecimento."""
    camada: int
    nome: str
    contribuiu: bool
    fundo_codigo: str | None = None
    rubrica_codigo: str | None = None
    descricao: str = ""
    conflito: bool = False


def camada1_codigo_exato(
    codigo: str, referencias: Referencias
) -> EvidenciaCamada:
    """CAMADA 1 - codigo exato e situacao do mapeamento."""
    conta = referencias.contas_origem.get((codigo or "").strip())
    if conta is None:
        return EvidenciaCamada(
            camada=1, nome="codigo_exato", contribuiu=False,
            descricao=f"codigo '{codigo}' nao cadastrado",
        )
    validado = conta.status == "confirmada"
    return EvidenciaCamada(
        camada=1, nome="codigo_exato", contribuiu=True,
        fundo_codigo=conta.fundo_codigo,
        rubrica_codigo=conta.rubrica_codigo,
        descricao=(
            f"codigo '{codigo}' cadastrado (status {conta.status}) -> "
            f"fundo {conta.fundo_codigo}, rubrica {conta.rubrica_codigo or 'sem rubrica'}"
        ),
        conflito=codigo in CODIGOS_DIVERGENTES,
    )


def camada2_descricao_conta(
    descricao: str, referencias: Referencias
) -> EvidenciaCamada:
    """CAMADA 2 - descricao original da conta e aliases exatos.

    Nao cria equivalencia definitiva por semelhanca textual: apenas alias EXATO.
    """
    norm = _normalizar(descricao)
    if not norm:
        return EvidenciaCamada(camada=2, nome="descricao_conta", contribuiu=False,
                               descricao="sem descricao de conta")
    alias = referencias.aliases.get((norm, None)) or referencias.aliases_sem_contexto.get(norm)
    if alias:
        candidatos = alias if isinstance(alias, list) else [alias]
        if len(candidatos) > 1:
            return EvidenciaCamada(
                camada=2, nome="descricao_conta", contribuiu=True,
                descricao=f"descricao '{descricao}' tem {len(candidatos)} aliases -> ambiguidade",
                conflito=True,
            )
        a = candidatos[0]
        rubrica = referencias.rubricas.get(a.rubrica_id)
        return EvidenciaCamada(
            camada=2, nome="descricao_conta", contribuiu=True,
            rubrica_codigo=a.rubrica_codigo,
            fundo_codigo=referencias.fundos.get(rubrica.fundo_padrao_id).codigo
            if rubrica and rubrica.fundo_padrao_id and rubrica.fundo_padrao_id in referencias.fundos
            else None,
            descricao=f"alias exato '{descricao}' -> rubrica {a.rubrica_codigo}",
        )
    return EvidenciaCamada(
        camada=2, nome="descricao_conta", contribuiu=False,
        descricao=f"descricao '{descricao}' sem alias exato cadastrado",
    )


def camada3_historico(historico: str, referencias: Referencias) -> EvidenciaCamada:
    """CAMADA 3 - historico do lancamento (fornecedor, parcelas, documento, unidade).

    Sugere classificacao por palavra-chave, mas NAO determina fundo contabil sozinho.
    """
    h = (historico or "").upper()
    norm = _normalizar(historico)
    sinais: list[str] = []

    # fornecedores / palavras-chave conhecidas (evidencia de natureza, nao de fundo)
    if "NADO AZUL" in h or "PISCINA" in h:
        sinais.append("fornecedor/termo 'NADO AZUL PISCINAS' sugere despesa de piscina")
    if "PARCELA" in h or re.search(r"\d+/\d+", h):
        sinais.append("parcela identificada no historico")
    if re.search(r"\bDOC:?\s*\d+", h):
        sinais.append("numero de documento presente")
    unidade = re.search(r"\b(?:RC\.UN|UN|UNID\.|ANTECIP\.UN|DECOB)\s*\.?\s*(\d{3,6})\b",
                        historico or "", re.IGNORECASE)
    if unidade:
        sinais.append(f"unidade {unidade.group(1).lstrip('0') or '0'} identificada")
    if "TRANSF" in norm or "ISENCAO" in norm or "ISENÇÃO" in norm:
        sinais.append("historico sugere transferencia/isencao (natureza, nao fundo)")

    return EvidenciaCamada(
        camada=3, nome="historico", contribuiu=bool(sinais),
        descricao="; ".join(sinais) if sinais else "sem sinais reconheciveis no historico",
    )


def camada4_contexto(
    tipo_movimento: str, valor: float, fundo_codigo: str | None,
    codigo: str, referencias: Referencias,
) -> EvidenciaCamada:
    """CAMADA 4 - contexto financeiro (direcao, valor, fundo, regra de prefixo corrigida).

    A regra de prefixo corrigida distingue numero de digitos:
      1xxx (4 digitos) -> CC ; 10xxx (5 digitos) -> PA ; 15xxx -> PINT ; 19xxx -> SAL
    """
    sinais: list[str] = []
    fundo_prefixo = None
    prefixo = _extrair_prefixo_codigo(codigo)
    if prefixo:
        if len(prefixo) == 4 and prefixo.startswith("1"):
            fundo_prefixo = "CC"
            sinais.append(f"prefixo '{prefixo}' (4 digitos) -> CC (regra corrigida)")
        elif len(prefixo) >= 5 and prefixo.startswith("15"):
            fundo_prefixo = "PINT"
            sinais.append(f"prefixo '{prefixo}' (5 digitos) -> PINT")
        elif len(prefixo) >= 5 and prefixo.startswith("19"):
            fundo_prefixo = "SAL"
        elif len(prefixo) >= 5 and prefixo.startswith("10"):
            fundo_prefixo = "PA"
        elif prefixo.startswith("2"):
            fundo_prefixo = "BENF"
        elif prefixo.startswith("3"):
            fundo_prefixo = "FR"

    sinais.append(f"direcao financeira: {tipo_movimento}")
    if valor is not None:
        sinais.append(f"valor {valor:.2f}")

    conflito = bool(
        fundo_codigo and fundo_prefixo and fundo_codigo != fundo_prefixo
    )
    if conflito:
        sinais.append(
            f"CONFLITO: codigo sugere {fundo_codigo}, prefixo corrigido sugere {fundo_prefixo}"
        )

    return EvidenciaCamada(
        camada=4, nome="contexto", contribuiu=bool(prefixo),
        fundo_codigo=fundo_prefixo,
        descricao="; ".join(sinais),
        conflito=conflito,
    )


# =====================================================================
# RESULTADO (CAMADA 5)
# =====================================================================

@dataclass
class ResultadoMulticamadas:
    """Resultado do reconhecimento multicamadas para um lancamento."""
    situacao: str  # RECONHECIDO | INFERIDO | AMBIGUO | DESCONHECIDO
    confiabilidade_codigo: dict[str, Any]
    confiabilidade_classificacao: dict[str, Any]
    fundo_sugerido: str | None
    rubrica_sugerida: str | None
    evidencias: list[EvidenciaCamada] = field(default_factory=list)
    conflitos: list[str] = field(default_factory=list)
    necessita_revisao: bool = False
    explicacao: str = ""

    def para_dict(self) -> dict[str, Any]:
        return {
            "situacao": self.situacao,
            "confiabilidade_codigo": self.confiabilidade_codigo,
            "confiabilidade_classificacao": self.confiabilidade_classificacao,
            "fundo_sugerido": self.fundo_sugerido,
            "rubrica_sugerida": self.rubrica_sugerida,
            "evidencias": [
                {
                    "camada": e.camada, "nome": e.nome, "contribuiu": e.contribuiu,
                    "fundo_codigo": e.fundo_codigo, "rubrica_codigo": e.rubrica_codigo,
                    "descricao": e.descricao, "conflito": e.conflito,
                }
                for e in self.evidencias
            ],
            "conflitos": self.conflitos,
            "necessita_revisao": self.necessita_revisao,
            "explicacao": self.explicacao,
        }


def reconhecer_multicamadas(
    codigo: str,
    descricao: str,
    historico: str,
    valor: float,
    tipo_movimento: str,
    referencias: Referencias,
) -> ResultadoMulticamadas:
    """Executa as 5 camadas e produz o resultado com duas confiancas separadas."""
    conf_codigo = avaliar_confiabilidade_codigo(codigo, referencias)

    e1 = camada1_codigo_exato(codigo, referencias)
    e2 = camada2_descricao_conta(descricao, referencias)
    e3 = camada3_historico(historico, referencias)
    e4 = camada4_contexto(tipo_movimento, valor, e1.fundo_codigo, codigo, referencias)
    evidencias = [e1, e2, e3, e4]

    conflitos = [e.descricao for e in evidencias if e.conflito]
    if conf_codigo["nivel"] == "DIVERGENTE":
        conflitos.append("divergencia seed x B.2E no codigo")

    # fundo/rubrica sugeridos: prioridade codigo validado > alias > prefixo corrigido
    fundo = e1.fundo_codigo or e2.fundo_codigo or e4.fundo_codigo
    rubrica = e1.rubrica_codigo or e2.rubrica_codigo

    # confiabilidade da classificacao (independente da confiabilidade do codigo)
    fontes = [e.nome for e in evidencias if e.contribuiu]
    if conflitos:
        conf_class_nivel = "CONFLITANTE"
        conf_class_desc = "evidencias conflitantes: " + " | ".join(conflitos)
    elif len(fontes) >= 2 and (e1.contribuiu or e2.contribuiu):
        conf_class_nivel = "FUNDAMENTADA"
        conf_class_desc = f"evidencias convergentes de {len(fontes)} camadas: {', '.join(fontes)}"
    elif fontes:
        conf_class_nivel = "PARCIAL"
        conf_class_desc = f"evidencia parcial de {len(fontes)} camada(s): {', '.join(fontes)}"
    else:
        conf_class_nivel = "AUSENTE"
        conf_class_desc = "nenhuma evidencia de classificacao disponivel"

    # situacao final (CAMADA 5) - NUNCA promove automaticamente para RECONHECIDO
    if conflitos:
        situacao = "AMBIGUO"
    elif conf_codigo["nivel"] == "VALIDADO_SEM_CONFLITO" and conf_class_nivel == "FUNDAMENTADA":
        situacao = "RECONHECIDO"
    elif e2.contribuiu and e2.rubrica_codigo and not e1.contribuiu:
        situacao = "INFERIDO"
    elif fundo or rubrica:
        situacao = "INFERIDO"
    else:
        situacao = "DESCONHECIDO"

    necessita_revisao = situacao in ("INFERIDO", "AMBIGUO", "DESCONHECIDO")

    # explicacao auditavel
    partes = [
        f"codigo: {conf_codigo['nivel']} ({conf_codigo['descricao']})",
        f"classificacao: {conf_class_nivel} ({conf_class_desc})",
        f"resultado: {situacao}",
    ]
    if fundo:
        partes.append(f"fundo sugerido: {fundo}")
    if rubrica:
        partes.append(f"rubrica sugerida: {rubrica}")

    return ResultadoMulticamadas(
        situacao=situacao,
        confiabilidade_codigo=conf_codigo,
        confiabilidade_classificacao={
            "nivel": conf_class_nivel,
            "descricao": conf_class_desc,
            "camadas_contribuidas": fontes,
        },
        fundo_sugerido=fundo,
        rubrica_sugerida=rubrica,
        evidencias=evidencias,
        conflitos=conflitos,
        necessita_revisao=necessita_revisao,
        explicacao=" | ".join(partes),
    )
