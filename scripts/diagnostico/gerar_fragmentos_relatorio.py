# -*- coding: utf-8 -*-
"""Gera fragmentos Markdown para o relatorio estrutural (somente leitura).

Uso:
    python -X utf8 scripts/diagnostico/gerar_fragmentos_relatorio.py
Saida: dados_trabalho/fragmentos_relatorio.json
"""
import json
import os

RAIZ = r"G:\Anperez_Condominios"
DT = os.path.join(RAIZ, "dados_trabalho")
D = json.load(open(os.path.join(DT, "diagnostico_estrutural.json"), encoding="utf-8"))
M = json.load(open(os.path.join(DT, "mapa_codigos_proposto.json"), encoding="utf-8"))

# T2 -----------------------------------------------------------------------
cab = ["Mês", "CC bal", "BENF bal", "FR bal", "PA bal", "PINT bal", "SAL bal",
       "CC plan", "FR plan", "SAL plan"]
t2 = ["| " + " | ".join(cab) + " |", "|---" + "|---" * (len(cab) - 1) + "|"]
for x in D["T2"]:
    b, p = x["balancete"], x["planilha_resumo"]
    t2.append("| " + " | ".join([x["mes"], b["CC"], b["BENF"], b["FR"], b.get("PA", "N/A"),
                                 b["PINT"], b["SAL"], p["CC"], p["FR"], p["SAL"]]) + " |")

# T3 -----------------------------------------------------------------------
t3 = ["| Saida | Linhas |", "|---|---:|"]
for k, v in sorted(D["T3"]["contagens"].items(), key=lambda x: -x[1]):
    t3.append("| `%s` | %s |" % (k, v))
t3.append("| **INDETERMINADA** | **%s** |" % D["T3"]["indeterminadas"])

# T4 -----------------------------------------------------------------------
t4 = ["| Tipo | Quantidade |", "|---|---:|",
      "| par confirmado | %s |" % D["H8"]["par_confirmado"],
      "| par provavel | %s |" % D["H8"]["par_provavel"],
      "| grupo n:m global | %s |" % D["H8"]["grupo_nm_dias"],
      "| fluxo com aplicacao (sem par) | %s |" % (
          D["H9"]["saida"]["linhas"] + D["H9"]["entrada"]["linhas"]),
      "| residuo 1041 sem destino | %s |" % D["H8_casos"]["2026-05-15_1041_sem_destino"]["linhas"]]
t4 += ["", "Residuos (codigo, data, texto sanitizado, sem valor):", "",
       "- `1821` / `3500` — 4 linhas, saida para a conta de investimento, sem par no extrato.",
       "- `3003` / codigo `15` + `003` — 2 linhas, entrada da aplicacao, sem par no extrato.",
       "- `1041` — 1 linha em 2026-05-15, texto `REALIZACAO DE ASSEMBLEIA ... NF #`, sem destino encontrado."]

# T5 -----------------------------------------------------------------------
colunas = ["codigo", "fundo_prefixo", "fundo_sigla", "sufixo", "funcao_sufixo",
           "direcao", "descricao_extrato", "classe_proposta", "natureza_padrao",
           "regra_de_linha", "rubrica_existente_sugerida", "alias_existente",
           "nome_padronizado_sugerido", "confianca_fundo_natureza",
           "confianca_nome_rubrica", "evidencia", "pendencia"]
t5 = ["| " + " | ".join(colunas) + " |", "|---" * len(colunas) + "|"]
for x in M["linhas"]:
    t5.append("| " + " | ".join(str(x[c]).replace("|", "/") for c in colunas) + " |")

# H1 -----------------------------------------------------------------------
h1 = ["| Competência | Layout | Crédito | Débito | Saldo | Contínuo | Rodapé |",
      "|---|---|---|---|---|---|---|"]
for x in D["H1"]:
    h1.append("| %s | %s | %s | %s | %s | %s | texto BR |" % (
        x["mes"], x["layout"],
        "OK" if x["credito_bate"] else "DIVERGE",
        "OK" if x["debito_bate"] else "DIVERGE",
        "OK" if x["saldo_bate"] else "DIVERGE",
        "OK" if x["continuo"] else "DIVERGE"))

# H6 modelos ---------------------------------------------------------------
h6 = ["| Modelo normalizado (dígitos -> #) | Códigos |", "|---|---|"]
for x in D["H6"]["top"]:
    h6.append("| `%s` | %s |" % (x["modelo"], ", ".join(x["codigos"])))

# H11 ----------------------------------------------------------------------
h11 = ["| Nota | Linhas da nota | Linhas de ISS | ISS com nota anterior | Dias (mín–máx) |",
       "|---|---:|---:|---:|---|"]
for x in D["H11"]:
    h11.append("| NF %s | %s | %s | %s | %s–%s |" % (
        x["nf"], x["notas"], x["iss"], x["iss_com_nota_anterior"],
        x["dias_min"], x["dias_max"]))

# H12 ----------------------------------------------------------------------
h12 = ["| Data | Linhas de `1723` com o mesmo valor e direção oposta |", "|---|---:|"]
for data, qtd in D["H12"]["datas_pares"].items():
    h12.append("| %s | %s |" % (data, qtd))

saida = {
    "T2": "\n".join(t2), "T3": "\n".join(t3), "T4": "\n".join(t4),
    "T5": "\n".join(t5), "H1": "\n".join(h1), "H6": "\n".join(h6),
    "H11": "\n".join(h11), "H12": "\n".join(h12),
}
with open(os.path.join(DT, "fragmentos_relatorio.json"), "w", encoding="utf-8", newline="") as f:
    json.dump(saida, f, ensure_ascii=False, indent=1)
print("fragmentos gerados")
