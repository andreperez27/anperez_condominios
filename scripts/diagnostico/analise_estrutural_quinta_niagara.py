# -*- coding: utf-8 -*-
"""PROTOCOPO SOMENTE LEITURA — analise estrutural dos codigos do condominio.

Uso:
    python -X utf8 scripts/diagnostico/analise_estrutural_quinta_niagara.py

Entradas (NUNCA abertas para escrita):
    dados_trabalho/documentos/AAAA-MM/extrato_AAAA-MM.xls
    dados_trabalho/documentos/AAAA-MM/balancete_AAAA-MM.pdf
    Desktop/condominio/app condominial/data/renamed/planilha_resumo.xlsx

Saida (fora do Git):
    dados_trabalho/diagnostico_estrutural.json

Regras:
    - nenhum valor monetario e gravado na saida; somente contagens, datas,
      codigos e texto de historico ja sanitizado;
    - nenhum arquivo de entrada e modificado, renomeado ou movido;
    - nenhuma conexao com banco e utilizada neste script.
"""
import os
import re
import json
import unicodedata
from collections import defaultdict, Counter
from datetime import datetime, timedelta

import xlrd
import fitz
import openpyxl

RAIZ = r"G:\Anperez_Condominios"
DOCS = os.path.join(RAIZ, "dados_trabalho", "documentos")
ORIGEM_PLANILHA = os.path.join(
    os.path.expanduser("~"), "Desktop", "condominio", "app condominial",
    "data", "renamed", "planilha_resumo.xlsx",
)
SAIDA = os.path.join(RAIZ, "dados_trabalho", "diagnostico_estrutural.json")
TOL = 0.01

FUNDOS_POR_PREFIXO = {
    "1": "CC", "2": "BENF", "3": "FR", "10": "PA", "15": "PINT", "19": "SAL",
}
MESES = sorted(d for d in os.listdir(DOCS) if re.match(r"^\d{4}-\d{2}$", d))


def sem_acento(s):
    s = unicodedata.normalize("NFKD", str(s or ""))
    return "".join(c for c in s if not unicodedata.combining(c))


def txt(v):
    return str(v if v is not None else "").strip()


def norm(s):
    return re.sub(r"\s+", " ", sem_acento(txt(s)).upper()).strip()


def norm_hist(s):
    """Normaliza historico: sem acento, maiusculas, sem pontuacao, digitos -> #."""
    s = norm(s)
    s = re.sub(r"[.,;:/\\\-()\[\]]+", " ", s)
    s = re.sub(r"\d+", "#", s)
    return re.sub(r"\s+", " ", s).strip()


def valor_celula(v, tipo_celula=None):
    if isinstance(v, (int, float)):
        return round(float(v) + 1e-12, 2)
    s = txt(v)
    if not s:
        return 0.0
    if "," in s:
        try:
            return round(float(s.replace(".", "").replace(",", ".")), 2)
        except ValueError:
            return 0.0
    try:
        return round(float(s), 2)
    except ValueError:
        return 0.0


def data_br(v):
    m = re.search(r"(\d{2})/(\d{2})/(\d{2,4})", txt(v))
    if not m:
        return None
    d, m_es, a = (int(x) for x in m.groups())
    if a < 100:
        a += 2000
    try:
        return datetime(a, m_es, d).date()
    except ValueError:
        return None


def ler_extrato(mes):
    caminho = os.path.join(DOCS, mes, "extrato_%s.xls" % mes)
    book = xlrd.open_workbook(caminho, formatting_info=False)
    nome = "contaCorrente" if "contaCorrente" in book.sheet_names() else book.sheet_names()[0]
    sh = book.sheet_by_name(nome)
    linhas = [[c.value for c in sh.row(i)] for i in range(sh.nrows)]
    tipos = [[c.ctype for c in sh.row(i)] for i in range(sh.nrows)]

    layout = None
    idx_cab = -1
    for i, row in enumerate(linhas[:8]):
        rot = [norm(x) for x in row[:6]]
        if rot[:6] == ["CONTA", "DESCRICAO CONTA", "DATA", "HISTORICO", "DEBITO", "CREDITO"]:
            layout, idx_cab = "extrato_v3", i
            break
        if rot[:5] == ["CONTA", "DATA", "HISTORICO", "DEBITO", "CREDITO"]:
            layout, idx_cab = "extrato_v2", i
            break
    if layout is None:
        raise ValueError("layout desconhecido em " + mes)

    idx_resumo = -1
    for i in range(idx_cab + 1, len(linhas)):
        if norm(linhas[i][0] if linhas[i] else "").startswith("RESUMO"):
            idx_resumo = i
            break
    if idx_resumo < 0:
        raise ValueError("sem RESUMO em " + mes)

    periodo = []
    for row in linhas[:6]:
        for v in row:
            d = data_br(v)
            if d and d not in periodo:
                periodo.append(d)
    periodo = sorted(periodo)

    registros = []
    for i in range(idx_cab + 1, idx_resumo):
        row = linhas[i] + [None] * 8
        if layout == "extrato_v3":
            codigo, descricao = txt(row[0]), txt(row[1])
            data, hist, deb, cre = data_br(row[2]), txt(row[3]), row[4], row[5]
            id_deb, id_cre = 4, 5
        else:
            bruto = txt(row[0])
            m = re.match(r"^\s*(\d{3,5})\s*-\s*(.+)$", bruto)
            codigo = m.group(1) if m else bruto
            descricao = m.group(2).strip() if m else ""
            data, hist, deb, cre = data_br(row[1]), txt(row[2]), row[3], row[4]
            id_deb, id_cre = 3, 4
        if not re.fullmatch(r"\d{3,5}", codigo):
            continue
        vd, vc = valor_celula(deb), valor_celula(cre)
        if not data and not vd and not vc:
            continue
        rb = re.search(r"\b(?:RB|CB)\.?\s*(\d{5,12})\b", hist, re.I)
        un = re.search(r"\b(?:RC\.UN|UN|UNID\.|ANTECIP\.UN|DECOB)\s*\.?\s*(\d{3,6})\b", hist, re.I)
        ven = re.search(r"\bV(?:C)?\.(\d{2}/\d{2}/\d{2,4})\b", hist, re.I)
        registros.append({
            "mes": mes, "linha": i + 1, "codigo": codigo, "descricao": descricao,
            "data": data.isoformat() if data else "", "historico": hist,
            "h_norm": norm_hist(hist), "valor": round(abs(vd or vc), 2),
            "direcao": "credito" if vc > 0 else "debito",
            "documento": rb.group(1) if rb else "",
            "unidade": un.group(1).lstrip("0") if un else "",
            "vencimento": data_br(ven.group(1)).isoformat() if ven and data_br(ven.group(1)) else "",
        })

    resumo = {"saldo_inicial": None, "debito_total": None, "credito_total": None, "saldo_final": None}
    tipos_rodape = {}
    rotulos = {
        "SALDO INICIAL": "saldo_inicial", "DEBITO TOTAL": "debito_total",
        "CREDITO TOTAL": "credito_total", "SALDO FINAL": "saldo_final",
    }
    for i in range(idx_resumo + 1, min(idx_resumo + 6, len(linhas))):
        row = linhas[i]
        rotulo = norm(row[0] if row else "")
        chave = next((v for k, v in rotulos.items() if rotulo.startswith(k)), None)
        if not chave:
            continue
        inds = [j for j in range(1, len(row)) if valor_celula(row[j]) != 0]
        if not inds:
            continue
        j = inds[-1]
        resumo[chave] = valor_celula(row[j])
        tipos_rodape[chave] = "texto" if tipos[i][j] == xlrd.XL_CELL_TEXT else "numerico"
    return {
        "mes": mes, "layout": layout, "periodo": [d.isoformat() for d in periodo],
        "linhas": registros, "resumo": resumo, "tipos_rodape": tipos_rodape,
    }


def prefixo_de(codigo):
    """Prefixo mais longo (10, 15 e 19 nao podem cair em 1)."""
    return next((p for p in sorted(FUNDOS_POR_PREFIXO, key=len, reverse=True)
                 if codigo.startswith(p)), "?")


def classificar_linha(r):
    """T3: regra de linha pelo historico normalizado. Nunca usa valor."""
    h = r["h_norm"]
    if "TRANSFERENCIA PARA CONTA INVESTIMENTO" in h:
        return "FLUXO_APLICACAO_SAIDA"
    if "TRANSFERENCIA DA CONTA APLICACAO" in h or ("TRANSFERENCIA" in h and "ENTRE CONTAS" not in h and "TRANSF REG" not in h):
        return "FLUXO_APLICACAO_ENTRADA"
    if "REPOSICAO DE CAIXA LOCAL" in h or "REMESSA DE NUMERARIO" in h:
        return "CAIXA_LOCAL"
    if ("ESTORNO" in h or "DEVOLUCAO DO CAIXA" in h or "DESCONTO REEMBOLSO" in h
            or "DESC REEMB" in h):
        return "ESTORNO"
    if h.startswith("ISS NF "):
        return "ISS_RETIDO"
    if "RC ATR UN" in h or h.startswith("RC ATR"):
        return "RECEITA_ATRASO"
    if "RC MLT UN" in h or h.startswith("RC MLT") or "MUL DECOB" in h:
        return "RECEITA_MULTA"
    if "COR MON DECOB" in h or "CORRECAO MONETARIA" in h:
        return "CORRECAO_MONETARIA"
    if "RC DECOB" in h or "ACORDO" in h or ("PARCELAS" in h and r["direcao"] == "credito"):
        return "RECEITA_ACORDO"
    if "ANTEC UN" in h:
        return "RECEITA_ANTECIPACAO"
    if "RENDIMENTOS" in h or "REND APLIC" in h:
        return "RENDIMENTO"
    if h.startswith("VALOR REF ISENCAO UNID") or "RC PRO UN" in h:
        return "RECEITA_BOLETO"
    if h.startswith("CUSTAS "):
        return "RECEITA_ACORDO"
    if "RC UN" in h and "RB" in h:
        return "RECEITA_BOLETO"
    if h.startswith("RC UN"):
        return "RECEITA_BOLETO"
    if "TRANSF REG" in h or "REG SALDO ENTRE CONTAS" in h:
        return "REGULARIZACAO"
    if ("NF" in h or "NUM DOC" in h or "FORNEC" in h or " FORN " in " " + h + " "
            or h.startswith("FAT ")
            or len(h.split()) <= 5 and r["direcao"] == "debito"):
        return "DESPESA_FORNECEDOR"
    return "INDETERMINADA"


def main():
    meses_dados = [ler_extrato(m) for m in MESES]
    todas = [r for m in meses_dados for r in m["linhas"]]
    resultado = {"referencia": {"meses": len(MESES), "linhas": len(todas),
                                "codigos": len(set(r["codigo"] for r in todas))}}

    # H1 -------------------------------------------------------------------
    h1 = []
    for i, m in enumerate(meses_dados):
        cre = round(sum(r["valor"] for r in m["linhas"] if r["direcao"] == "credito"), 2)
        deb = round(sum(r["valor"] for r in m["linhas"] if r["direcao"] == "debito"), 2)
        r_ = m["resumo"]
        h1.append({
            "mes": m["mes"], "layout": m["layout"],
            "credito_bate": abs(cre - (r_["credito_total"] or 0)) <= TOL,
            "debito_bate": abs(deb - (r_["debito_total"] or 0)) <= TOL,
            "saldo_bate": abs((r_["saldo_inicial"] or 0) + cre - deb - (r_["saldo_final"] or 0)) <= TOL,
            "rodape_texto": m["tipos_rodape"],
            "continuo": (i == 0 or abs((meses_dados[i - 1]["resumo"]["saldo_final"] or 0)
                                       - (r_["saldo_inicial"] or 0)) <= TOL),
        })
    resultado["H1"] = h1

    # H2/H3/H4 -------------------------------------------------------------
    por_codigo = defaultdict(list)
    for r in todas:
        por_codigo[r["codigo"]].append(r)
    codigos = []
    for cod, linhas in sorted(por_codigo.items()):
        prefixo = next((p for p in sorted(FUNDOS_POR_PREFIXO, key=len, reverse=True)
                        if cod.startswith(p)), "?")
        dirs = set(r["direcao"] for r in linhas)
        codigos.append({
            "codigo": cod, "prefixo": prefixo, "fundo": FUNDOS_POR_PREFIXO.get(prefixo, "?"),
            "sufixo": int(cod) % 1000, "descricao": Counter(r["descricao"] for r in linhas).most_common(1)[0][0],
            "ocorrencias": len(linhas), "meses": len(set(r["mes"] for r in linhas)),
            "linha_evidencia": linhas[0]["linha"], "mes_evidencia": linhas[0]["mes"],
            "primeiro": min(r["mes"] for r in linhas), "ultimo": max(r["mes"] for r in linhas),
            "direcoes": sorted(dirs),
            "direcao": "credito" if dirs == {"credito"} else ("debito" if dirs == {"debito"} else "misto"),
            "unidades": len(set(r["unidade"] for r in linhas if r["unidade"])),
        })
    resultado["codigos"] = codigos
    resultado["H4"] = {
        "credito": sum(1 for c in codigos if c["direcao"] == "credito"),
        "debito": sum(1 for c in codigos if c["direcao"] == "debito"),
        "misto": sum(1 for c in codigos if c["direcao"] == "misto"),
    }
    resultado["H2"] = {
        "prefixos": dict(FUNDOS_POR_PREFIXO),
        "nomes_em_003_500": [
            c["codigo"] + ": " + c["descricao"] for c in codigos
            if c["sufixo"] in (3, 500)
        ],
        "fundos_sem_nome_explicito": ["CC"],
    }
    nomes_sufixo = defaultdict(set)
    for c in codigos:
        nomes_sufixo[c["sufixo"]].add(c["descricao"])
    resultado["H3"] = {
        "por_sufixo": {str(k): sorted(v) for k, v in sorted(nomes_sufixo.items())},
        "cc_numeracao_propria": [c["codigo"] for c in codigos
                                 if c["prefixo"] == "1" and c["sufixo"] in (6, 98, 99)],
    }

    # H5 -------------------------------------------------------------------
    boletos = defaultdict(list)
    for r in todas:
        if r["h_norm"].startswith("RC UN") and r["documento"]:
            boletos[r["documento"]].append(r)
    distrib = Counter(len(v) for v in boletos.values())
    base = ["1002", "1010", "1050", "1052", "1102", "2002", "3002", "15002", "19002"]
    presenca = {c: sum(1 for v in boletos.values() if any(r["codigo"] == c for r in v))
                for c in base}
    val_1050 = len(set(r["valor"] for v in boletos.values() for r in v if r["codigo"] == "1050"))
    val_1002 = len(set(r["valor"] for v in boletos.values() for r in v if r["codigo"] == "1002"))
    resultado["H5"] = {
        "boletos_distintos": len(boletos),
        "distribuicao_linhas_por_boleto": dict(sorted(distrib.items())),
        "presenca_codigos_base": presenca,
        "valor_distinto_1050": val_1050, "valor_distinto_1002": val_1002,
        "15002_primeiro": min((r["mes"] for r in todas if r["codigo"] == "15002"), default=""),
        "19002_unidades": len(set(r["unidade"] for r in todas if r["codigo"] == "19002")),
    }

    # H6 -------------------------------------------------------------------
    creditos = [r for r in todas if r["direcao"] == "credito"]
    modelos = defaultdict(set)
    for r in creditos:
        modelos[r["h_norm"]].add(r["codigo"])
    resultado["H6"] = {
        "creditos": len(creditos), "modelos": len(modelos),
        "top": [{"modelo": k[:90], "codigos": sorted(v)} for k, v in
                sorted(modelos.items(), key=lambda x: -len(x[1]))[:30]],
    }

    # H7 -------------------------------------------------------------------
    def assinatura(cod):
        return set((r["data"], r["valor"], r["h_norm"], r["unidade"])
                   for r in todas if r["codigo"] == cod)
    def assinatura_sem_valor(cod):
        return set((r["data"], r["h_norm"], r["unidade"])
                   for r in todas if r["codigo"] == cod)

    base1001 = assinatura("1001")
    base1001_sv = assinatura_sem_valor("1001")
    sv2998 = assinatura_sem_valor("2998")
    sv3998 = assinatura_sem_valor("3998")
    resultado["H7_2998_3998"] = {
        "intersecao": len(sv2998 & sv3998), "so_2998": len(sv2998 - sv3998),
        "so_3998": len(sv3998 - sv2998),
    }
    resultado["H7"] = {
        cod: {"linhas": len(por_codigo[cod]),
              "unidades": len(set(r["unidade"] for r in por_codigo[cod] if r["unidade"])),
              "igual_a_1001": assinatura(cod) == base1001,
              "igual_sem_valor": assinatura_sem_valor(cod) == base1001_sv,
              "so_neste_codigo": len(assinatura(cod) - base1001),
              "so_em_1001": len(base1001 - assinatura(cod))}
        for cod in ["1001", "2001", "3001", "2998", "3998"]
    }

    # T3 -------------------------------------------------------------------
    regras = Counter(classificar_linha(r) for r in todas)
    indet = [r for r in todas if classificar_linha(r) == "INDETERMINADA"]
    resultado["T3"] = {
        "contagens": dict(sorted(regras.items())),
        "indeterminadas": len(indet),
        "indeterminadas_por_codigo": dict(Counter(r["codigo"] for r in indet)),
        "exemplos_indeterminadas": [
            {"codigo": r["codigo"], "mes": r["mes"], "texto": r["h_norm"][:100]}
            for r in indet[:40]
        ],
    }

    # H8 -------------------------------------------------------------------
    por_valor = defaultdict(list)
    for r in todas:
        por_valor[r["valor"]].append(r)

    def pode_par(a, b):
        if a["codigo"] == b["codigo"] or a["direcao"] == b["direcao"]:
            return False
        if FUNDOS_POR_PREFIXO.get(prefixo_de(a["codigo"])) == FUNDOS_POR_PREFIXO.get(prefixo_de(b["codigo"])):
            return False
        return True

    confirmados, provaveis = [], []
    vistos = set()
    for valor_, linhas in por_valor.items():
        for i, a in enumerate(linhas):
            for b in linhas[i + 1:]:
                if not pode_par(a, b):
                    continue
                da = datetime.fromisoformat(a["data"]) if a["data"] else None
                db = datetime.fromisoformat(b["data"]) if b["data"] else None
                if not da or not db:
                    continue
                chave = tuple(sorted([id(a), id(b)]))
                if a["h_norm"] == b["h_norm"] and da == db:
                    if chave not in vistos:
                        confirmados.append({"codes": [a["codigo"], b["codigo"]],
                                            "data": a["data"], "h": a["h_norm"][:90]})
                        vistos.add(chave)
                elif abs((da - db).days) <= 35:
                    ta = set(re.findall(r"#+", a["h_norm"]))
                    tokens_a = set(re.findall(r"[A-Z]{4,}", a["h_norm"]))
                    tokens_b = set(re.findall(r"[A-Z]{4,}", b["h_norm"]))
                    if tokens_a & tokens_b or a["documento"] == b["documento"]:
                        if chave not in vistos:
                            provaveis.append({"codes": [a["codigo"], b["codigo"]],
                                              "data": a["data"], "data2": b["data"]})
                            vistos.add(chave)
    grupo_nm = 0
    for mes in meses_dados:
        por_dia = defaultdict(list)
        for r in mes["linhas"]:
            por_dia[r["data"]].append(r)
        for dia, linhas in por_dia.items():
            cre = round(sum(r["valor"] for r in linhas if r["direcao"] == "credito"), 2)
            deb = round(sum(r["valor"] for r in linhas if r["direcao"] == "debito"), 2)
            if cre > 0 and abs(cre - deb) <= TOL:
                grupo_nm += 1
    def soma_dia(dia, codigos, direcao):
        return round(sum(r["valor"] for r in todas if r["data"] == dia
                         and r["codigo"] in codigos and r["direcao"] == direcao), 2)

    casos = {
        "2026-05-25_1041_3003_vs_15501":
            {"creditos": ("1041", "3003"), "debitos": ("15501",)},
        "2026-05-05_3003_vs_15501":
            {"creditos": ("3003",), "debitos": ("15501",)},
    }
    casos_out = {}
    for nome, pernas in casos.items():
        dia = nome[:10]
        c = soma_dia(dia, pernas["creditos"], "credito")
        d_ = soma_dia(dia, pernas["debitos"], "debito")
        casos_out[nome] = {"fecha": c > 0 and abs(c - d_) <= TOL,
                           "linhas_credito": sum(1 for r in todas if r["data"] == dia
                                                 and r["codigo"] in pernas["creditos"]
                                                 and r["direcao"] == "credito"),
                           "linhas_debito": sum(1 for r in todas if r["data"] == dia
                                                and r["codigo"] in pernas["debitos"]
                                                and r["direcao"] == "debito")}
    residuo_1041 = [r for r in todas if r["codigo"] == "1041" and r["data"] == "2026-05-15"]
    casos_out["2026-05-15_1041_sem_destino"] = {
        "linhas": len(residuo_1041),
        "destinos_na_mesma_data": sum(1 for r in todas if r["data"] == "2026-05-15"
                                      and r["codigo"] in ("15501", "2501", "1820")),
        "textos": sorted(set(r["h_norm"][:70] for r in residuo_1041)),
    }
    resultado["H8_casos"] = casos_out

    resultado["H8"] = {
        "par_confirmado": len(confirmados), "par_provavel": len(provaveis),
        "grupo_nm_dias": grupo_nm,
        "exemplos_confirmados": confirmados[:25],
        "pares_1041_2501": [p for p in confirmados if set(p["codes"]) == {"1041", "2501"}][:12],
        "pares_1820_2003": [p for p in confirmados if set(p["codes"]) == {"1820", "2003"}][:12],
        "pares_3003_15501": [p for p in provaveis if set(p["codes"]) == {"3003", "15501"}][:12],
        "pares_10003_1820": [p for p in confirmados if set(p["codes"]) == {"10003", "1820"}][:12],
    }

    # H9 -------------------------------------------------------------------
    fluxos = defaultdict(list)
    for r in todas:
        h = r["h_norm"]
        if "TRANSFERENCIA PARA CONTA INVESTIMENTO" in h:
            fluxos["saida"].append(r)
        elif ("TRANSFERENCIA DA CONTA APLICACAO" in h
              or ("TRANSFERENCIA" in h and "ENTRE CONTAS" not in h
                  and "TRANSF REG" not in h and "CONTA INVESTIMENTO" not in h)):
            fluxos["entrada"].append(r)
    resultado["H9"] = {
        k: {"linhas": len(v), "codigos": sorted(set(r["codigo"] for r in v)),
            "datas": sorted(set(r["data"] for r in v))}
        for k, v in fluxos.items()
    }

    # H10 ------------------------------------------------------------------
    coringa = {}
    for cod in ["10003", "2003", "3003", "15" + "003", "10500", "2500", "3500", "15500", "19500", "2501", "15501"]:
        linhas = por_codigo.get(cod, [])
        coringa[cod] = {
            "linhas": len(linhas),
            "regras": dict(Counter(classificar_linha(r) for r in linhas)),
            "com_nf": sum(1 for r in linhas if " NF " in " " + r["h_norm"] + " "),
        }
    resultado["H10"] = coringa

    # H11 ------------------------------------------------------------------
    nfs = ["109", "118", "148", "163", "32"]
    iss = []
    for nf in nfs:
        padrao = re.compile(r"\bNF\s*\.?\s*0*" + nf + r"\b", re.I)
        notas = [r for r in todas if "PINTURA" in r["historico"].upper()
                 and not r["h_norm"].startswith("ISS NF")
                 and padrao.search(r["historico"].upper())]
        impostos = [r for r in todas if r["h_norm"].startswith("ISS NF")
                    and padrao.search(r["historico"].upper())]
        if notas and impostos:
            deltas = []
            for b in impostos:
                if not b["data"]:
                    continue
                db = datetime.fromisoformat(b["data"])
                candidatas = [datetime.fromisoformat(a["data"]) for a in notas
                              if a["data"] and datetime.fromisoformat(a["data"]) <= db]
                if candidatas:
                    deltas.append((db - max(candidatas)).days)
            iss.append({"nf": nf, "notas": len(notas), "iss": len(impostos),
                        "iss_com_nota_anterior": len(deltas),
                        "dias_min": min(deltas) if deltas else None,
                        "dias_max": max(deltas) if deltas else None})
    resultado["H11"] = iss

    # H12 ------------------------------------------------------------------
    est = [r for r in todas if r["codigo"] == "1042"]
    if est:
        e = est[0]
        pares = [r for r in todas if r["codigo"] == "1723" and r["valor"] == e["valor"]
                 and r["direcao"] != e["direcao"]]
        por_data = Counter(r["data"] for r in pares)
        resultado["H12"] = {"data_estorno": e["data"], "pares_1723": len(pares),
                            "pares_mesma_data": por_data.get(e["data"], 0),
                            "datas_pares": dict(sorted(por_data.items()))}
    else:
        resultado["H12"] = {"data_estorno": "", "pares_1723": 0, "datas_pares": []}

    # T2 -------------------------------------------------------------------
    # Soma por prefixo: so as linhas de cota do mes (sufixo 002), que sao as
    # contrapartidas diretas dos totais de arrecadacao do balancete.
    codigo_cota = {"CC": "1002", "BENF": "2002", "FR": "3002",
                   "PINT": "15002", "SAL": "19002"}
    etiqueta_bal = {
        "CC": "COTAS CONDOMINIAIS", "BENF": "CONTA BENFEITORIAS",
        "FR": "FUNDO DE RESERVA", "PINT": "MANUTENCAO DE PINTURA",
        "SAL": "SALAO DE FESTAS",
    }
    etiqueta_plan = {
        "CC": "CONTA CONDOMINIO", "FR": "FUNDO DE RESERVA",
        "SAL": "SALAO DE FESTAS",
    }

    soma_cota = defaultdict(float)
    soma_prefixo = defaultdict(float)
    for r in todas:
        if r["direcao"] != "credito":
            continue
        if r["codigo"] in codigo_cota.values():
            soma_cota[(r["mes"], r["codigo"])] += r["valor"]
        soma_prefixo[(r["mes"], prefixo_de(r["codigo"]))] += r["valor"]

    planilha_valores = {}
    planilha_meta = {"disponivel": os.path.exists(ORIGEM_PLANILHA), "meses": 0,
                     "primeiro": "", "ultimo": "", "fundos": []}
    if planilha_meta["disponivel"]:
        wb = openpyxl.load_workbook(ORIGEM_PLANILHA, read_only=True, data_only=True)
        sh = wb["resumo do saldo"] if "resumo do saldo" in wb.sheetnames else wb[wb.sheetnames[0]]
        mes_atual = None
        encontrados = set()
        for row in sh.iter_rows(values_only=True):
            rotulo = norm(row[0] if row else "")
            m = re.search(r"MES\s+(\d{2})/(\d{4})", rotulo)
            if m:
                mes_atual = "%s-%s" % (m.group(2), m.group(1))
                planilha_meta["meses"] += 1
                if not planilha_meta["primeiro"]:
                    planilha_meta["primeiro"] = mes_atual
                planilha_meta["ultimo"] = mes_atual
            if mes_atual and rotulo in set(etiqueta_plan.values()):
                if len(row) > 2 and row[2] is not None:
                    planilha_valores[(mes_atual, rotulo)] = valor_celula(row[2])
                    encontrados.add(rotulo)
        planilha_meta["fundos"] = sorted(encontrados)

    t2 = []
    for mes in MESES:
        pdf = os.path.join(DOCS, mes, "balancete_%s.pdf" % mes)
        texto = ""
        if os.path.exists(pdf):
            doc = fitz.open(pdf)
            texto = "\n".join(p.get_text() for p in doc)
        linhas_txt = [norm(x) for x in texto.splitlines()]
        idx = next((i for i, x in enumerate(linhas_txt)
                    if x == "COMPOSICAO DE ARRECADACAO"), None)
        bal = {}
        if idx is not None:
            bloco = linhas_txt[idx + 1: idx + 45]
            for k in range(len(bloco) - 1):
                if bloco[k] in etiqueta_bal.values() and re.fullmatch(r"[\d.,-]+", bloco[k + 1]):
                    bal[bloco[k]] = valor_celula(bloco[k + 1])
        por_fundo_bal, por_fundo_plan, por_fundo_plan_total = {}, {}, {}
        for sigla, cod in codigo_cota.items():
            esperado = round(soma_cota.get((mes, cod), 0), 2)
            rotulo_bal = etiqueta_bal.get(sigla)
            if rotulo_bal in bal:
                por_fundo_bal[sigla] = "OK" if abs(bal[rotulo_bal] - esperado) <= TOL else "DIVERGE"
            else:
                por_fundo_bal[sigla] = "N/A"
            rotulo_plan = etiqueta_plan.get(sigla)
            if rotulo_plan and (mes, rotulo_plan) in planilha_valores:
                pv = planilha_valores[(mes, rotulo_plan)]
                por_fundo_plan[sigla] = "OK" if abs(pv - esperado) <= TOL else "DIVERGE"
                prefixo = {"CC": "1", "FR": "3", "SAL": "19"}[sigla]
                por_fundo_plan_total[sigla] = (
                    "OK" if abs(pv - round(soma_prefixo.get((mes, prefixo), 0), 2)) <= TOL
                    else "DIVERGE")
            else:
                por_fundo_plan[sigla] = "N/A"
                por_fundo_plan_total[sigla] = "N/A"
        t2.append({"mes": mes, "balancete": por_fundo_bal,
                   "planilha_resumo": por_fundo_plan,
                   "planilha_vs_total_prefixo": por_fundo_plan_total})
    resultado["T2"] = t2
    resultado["T2_planilha_meta"] = planilha_meta

    with open(SAIDA, "w", encoding="utf-8", newline="") as f:
        json.dump(resultado, f, ensure_ascii=False, indent=1)

    print("linhas", len(todas), "codigos", len(codigos))
    print("H1 layouts", dict(Counter(h["layout"] for h in h1)),
          "falhas", sum(1 for h in h1 if not (h["credito_bate"] and h["debito_bate"] and h["saldo_bate"])))
    print("H4", resultado["H4"])
    print("H5", resultado["H5"])
    print("H6 modelos", resultado["H6"]["modelos"], "creditos", resultado["H6"]["creditos"])
    print("H7", resultado["H7"])
    print("T3", resultado["T3"]["contagens"], "indet", resultado["T3"]["indeterminadas"])
    print("H8", {k: resultado["H8"][k] for k in ("par_confirmado", "par_provavel", "grupo_nm_dias")})
    print("H9", resultado["H9"])
    print("H11", resultado["H11"])
    print("H12", resultado["H12"])
    print("T2 planilha", resultado["T2_planilha_meta"])
    print("T2 balancete OK/DIVERGE/N/A", dict(Counter(
        v for x in t2 for v in x["balancete"].values())))
    print("T2 planilha OK/DIVERGE/N/A", dict(Counter(
        v for x in t2 for v in x["planilha_resumo"].values())))
    print("T2 planilha vs total prefixo", dict(Counter(
        v for x in t2 for v in x["planilha_vs_total_prefixo"].values())))
    print("H8 casos", resultado["H8_casos"])
    print("H7 sem valor", {k: v["igual_sem_valor"] for k, v in resultado["H7"].items()})


if __name__ == "__main__":
    main()
