# -*- coding: utf-8 -*-
"""PROTOCOLO SOMENTE LEITURA — gera a proposta de mapa de codigos (T5).

Uso:
    python -X utf8 scripts/diagnostico/gerar_mapa_codigos.py

Le:
    dados_trabalho/diagnostico_estrutural.json
    dados_trabalho/referencias_remoto.json
    Downloads/TABELA_CODIGOS_PARA_REVISAO.xlsx (somente leitura)
Escreve (fora do Git, exceto o CSV pedido em docs/):
    dados_trabalho/mapa_codigos_proposto.json
    docs/MAPA_CODIGOS_PROPOSTO_QUINTA_NIAGARA.csv
"""
import os
import re
import csv
import json
import unicodedata
from collections import Counter, defaultdict

import openpyxl
import yaml

RAIZ = r"G:\Anperez_Condominios"
MAPA_ANTIGO = os.path.join(
    os.path.expanduser("~"), "Desktop", "condominio", "app condominial",
    "config", "mapa_contas.yaml")
CODS_MAPA_ANTIGO = set()
if os.path.exists(MAPA_ANTIGO):
    with open(MAPA_ANTIGO, encoding="utf-8", errors="replace", newline="") as f:
        _mapa = yaml.safe_load(f) or {}
    CODS_MAPA_ANTIGO = {str(x["codigo"]) for x in _mapa.get("mapeamento", [])}
DT = os.path.join(RAIZ, "dados_trabalho")
DIAG = json.load(open(os.path.join(DT, "diagnostico_estrutural.json"), encoding="utf-8"))
REF = json.load(open(os.path.join(DT, "referencias_remoto.json"), encoding="utf-8"))
ANEXO = os.path.join(os.path.expanduser("~"), "Downloads", "TABELA_CODIGOS_PARA_REVISAO.xlsx")

CABECALHO = [
    "codigo", "fundo_prefixo", "fundo_sigla", "sufixo", "funcao_sufixo", "direcao",
    "descricao_extrato", "classe_proposta", "natureza_padrao", "regra_de_linha",
    "rubrica_existente_sugerida", "alias_existente", "nome_padronizado_sugerido",
    "confianca_fundo_natureza", "confianca_nome_rubrica", "evidencia", "pendencia",
]


def sem_acento(s):
    s = unicodedata.normalize("NFKD", str(s or ""))
    return "".join(c for c in s if not unicodedata.combining(c))


def norm(s):
    return re.sub(r"\s+", " ", sem_acento(s).upper()).strip()


FUNCOES_SUFIXO = {
    1: "atraso", 2: "cota do mes", 3: "receita avulsa do fundo",
    5: "acordo", 6: "acordo (numeracao propria da CC)", 98: "multa",
    99: "antecipacao", 500: "despesa do fundo", 501: "diversos / destino de reclassificacao",
    998: "multa", 999: "antecipacao",
}
CLASSE_POR_SUFIXO = {
    1: "RECEITA_ATRASO", 2: "RECEITA_BOLETO_UNIDADE",
    5: "RECEITA_ACORDO", 6: "RECEITA_ACORDO", 98: "RECEITA_MULTA",
    99: "RECEITA_ANTECIPACAO", 998: "RECEITA_MULTA", 999: "RECEITA_ANTECIPACAO",
    500: "DESPESA_FUNDO_CORINGA", 501: "DESTINO_RECLASSIFICACAO",
}
ESPECIAIS = {
    "1006": ("RECEITA_ACORDO", "receita", "nao"),
    "1023": ("RECEITA_CORRECAO_MONETARIA", "receita", "nao"),
    "1024": ("RECEITA_OUTRAS", "receita", "nao"),
    "1026": ("RENDIMENTO_APLICACAO", "receita", "nao"),
    "1042": ("ESTORNO", "estorno", "sim"),
    "1050": ("RECEITA_BOLETO_UNIDADE", "receita", "nao"),
    "1723": ("CAIXA_LOCAL", "caixa", "sim"),
    "1820": ("REGULARIZACAO_ENTRE_FUNDOS", "transferencia", "sim"),
    "1821": ("TRANSFERENCIA_COM_APLICACAO", "transferencia", "sim"),
    "10003": ("REGULARIZACAO_ENTRE_FUNDOS", "transferencia", "sim"),
    "2003": ("REGULARIZACAO_ENTRE_FUNDOS", "transferencia", "sim"),
    "3003": ("TRANSFERENCIA_COM_APLICACAO", "mista", "sim"),
    "15" + "003": ("TRANSFERENCIA_COM_APLICACAO", "transferencia", "sim"),
    "3500": ("DESPESA_FUNDO_CORINGA", "mista", "sim"),
    "2501": ("DESTINO_RECLASSIFICACAO", "despesa", "sim"),
    "15501": ("DESTINO_RECLASSIFICACAO", "despesa", "sim"),
}


def classe_padrao(c):
    sufixo = c["sufixo"]
    classe = CLASSE_POR_SUFIXO.get(sufixo)
    if classe is None:
        if c["prefixo"] == "1" and c["direcao"] == "credito":
            classe = "RECEITA_BOLETO_UNIDADE"
        elif c["direcao"] == "debito":
            classe = "DESPESA_RUBRICA_CC" if c["prefixo"] == "1" else "DESPESA_FUNDO_CORINGA"
        else:
            classe = "RECEITA_OUTRAS"
    natureza = ("receita" if classe.startswith("RECEITA") or classe == "RENDIMENTO_APLICACAO"
                else "despesa" if classe.startswith("DESPESA") else classe.lower())
    regra = "sim" if sufixo in (3, 500, 501) else "nao"
    return classe, natureza, regra


# Indices de rubricas e aliases ------------------------------------------------
id_para_codigo = {r["id"]: r["codigo"] for r in REF["rubricas_por_id"]}
rubrica_por_nome = {norm(r["nome"]): r["codigo"] for r in REF["rubricas"]}
alias_por_nome = defaultdict(list)
for a in REF["aliases"]:
    cod = id_para_codigo.get(a["rubrica_id"])
    if cod:
        alias_por_nome[norm(a["alias"])].append(cod)

# Decisoes do anexo (se preenchidas) ------------------------------------------
decisoes = {}
comparacao = {"igual": 0, "diferente": 0, "diferencas": []}
if os.path.exists(ANEXO):
    wb = openpyxl.load_workbook(ANEXO, read_only=True, data_only=True)
    ws = wb["Codigos"]
    linhas = list(ws.iter_rows(values_only=True))
    cab = list(linhas[0])
    i_cod, i_dec, i_obs, i_classe = (
        cab.index("Código"), cab.index("Sua decisão"),
        cab.index("Sua observação"), cab.index("Classe proposta"))
    for linha in linhas[1:]:
        codigo = str(linha[i_cod]).strip()
        if linha[i_dec] not in (None, ""):
            decisoes[codigo] = {"decisao": str(linha[i_dec]),
                                "observacao": str(linha[i_obs] or "")}
        comparacao["_anexo_classe_" + codigo] = str(linha[i_classe] or "")

linhas = []
for c in DIAG["codigos"]:
    codigo = c["codigo"]
    classe, natureza, regra = ESPECIAIS.get(codigo, classe_padrao(c))
    desc = c["descricao"]
    rb = rubrica_por_nome.get(norm(desc), "")
    al = alias_por_nome.get(norm(desc), [])
    if not rb and al:
        rb = al[0]
    if rb:
        conf_rub = "ALTA"
        pend = "nenhuma; rubrica existente vinculada por descricao identica"
    else:
        conf_rub = "BAIXA"
        pend = "nome/rubrica a confirmar; criar rubrica se aprovado"
    if regra == "sim":
        pend = "regra de linha obrigatoria; " + pend
    if codigo in ("1050",):
        pend = "nome real pendente (mapa antigo divergente); " + pend
    if codigo in decisoes:
        pend += "; decisao do usuario: " + decisoes[codigo]["decisao"]
    evid = "extrato_%s.xls L%s; sufixo %s; %s" % (
        c["mes_evidencia"], c["linha_evidencia"], c["sufixo"],
        "mapa_contas.yaml" if codigo in CODS_MAPA_ANTIGO else "regra estrutural")
    linhas.append({
        "codigo": codigo,
        "fundo_prefixo": c["prefixo"],
        "fundo_sigla": c["fundo"],
        "sufixo": str(c["sufixo"]),
        "funcao_sufixo": FUNCOES_SUFIXO.get(c["sufixo"], "catalogo detalhado da CC"),
        "direcao": c["direcao"],
        "descricao_extrato": desc,
        "classe_proposta": classe,
        "natureza_padrao": natureza,
        "regra_de_linha": regra,
        "rubrica_existente_sugerida": rb,
        "alias_existente": "|".join(al),
        "nome_padronizado_sugerido": desc,
        "confianca_fundo_natureza": "ALTA",
        "confianca_nome_rubrica": conf_rub,
        "evidencia": evid,
        "pendencia": pend,
    })

# Comparacao com o anexo (somente classes, nao e autoridade)
for x in linhas:
    ref = comparacao.get("_anexo_classe_" + x["codigo"], "")
    if ref and norm(ref) == norm(x["classe_proposta"]):
        comparacao["igual"] += 1
    elif ref:
        comparacao["diferente"] += 1
        comparacao["diferencas"].append([x["codigo"], ref, x["classe_proposta"]])

remoto = {c["codigo"] for c in REF["contas_origem"]}

def grupo(x):
    if x["codigo"] in remoto:
        return "CONFERIR JA CADASTRADO"
    if x["regra_de_linha"] == "sim":
        return "REGISTRAR COM REGRA DE LINHA"
    if x["confianca_nome_rubrica"] == "BAIXA":
        return "REGISTRAR COM NOME A CONFIRMAR"
    return "REGISTRAR"

for x in linhas:
    x["grupo_t6"] = grupo(x)

with open(os.path.join(DT, "mapa_codigos_proposto.json"), "w", encoding="utf-8", newline="") as f:
    json.dump({"linhas": linhas, "grupos": dict(Counter(x["grupo_t6"] for x in linhas)),
               "decisoes_preenchidas": len(decisoes), "comparacao_anexo": comparacao,
               "classes": dict(Counter(x["classe_proposta"] for x in linhas))},
              f, ensure_ascii=False, indent=1)

csv_path = os.path.join(RAIZ, "docs", "MAPA_CODIGOS_PROPOSTO_QUINTA_NIAGARA.csv")
with open(csv_path, "w", encoding="utf-8", newline="") as f:
    w = csv.DictWriter(f, fieldnames=CABECALHO, delimiter=";", lineterminator="\n")
    w.writeheader()
    for x in linhas:
        w.writerow({k: x[k] for k in CABECALHO})

print("linhas", len(linhas))
print("grupos", dict(Counter(x["grupo_t6"] for x in linhas)))
print("classes", dict(Counter(x["classe_proposta"] for x in linhas)))
print("rubrica vinculada", sum(1 for x in linhas if x["rubrica_existente_sugerida"]))
print("decisoes preenchidas", len(decisoes))
print("comparacao anexo", comparacao["igual"], comparacao["diferente"])
