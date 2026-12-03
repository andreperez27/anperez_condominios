# -*- coding: utf-8 -*-
"""PROTOCOLO SOMENTE LEITURA — coleta referencias do Supabase remoto.

Uso:
    python -X utf8 scripts/diagnostico/coletar_referencias_remoto.py

Executa apenas SELECT via `supabase db query --linked`. Nenhuma migration,
RPC de escrita ou DML e executada. Saida (fora do Git):
    dados_trabalho/referencias_remoto.json
"""
import json
import os
import subprocess

RAIZ = r"G:\Anperez_Condominios"
SAIDA = os.path.join(RAIZ, "dados_trabalho", "referencias_remoto.json")

CONSULTAS = {
    "rubricas": "select id, codigo, nome, natureza::text as natureza from public.rubricas order by codigo",
    "rubricas_por_id": "select id, codigo from public.rubricas order by codigo",
    "aliases": "select rubrica_id, alias, contexto, prioridade from public.rubrica_aliases order by alias",
    "fundos": "select codigo, nome, natureza::text as natureza, prefixo_conta from public.fundos order by codigo",
    "contas_origem": "select codigo, descricao_origem, status::text as status from public.contas_origem order by codigo",
}


def executar(sql):
    cli = os.path.join(os.environ.get("APPDATA", ""), "npm", "supabase.cmd")
    p = subprocess.run([cli, "db", "query", "--linked", "-o", "json", sql],
                       cwd=RAIZ, capture_output=True, text=True, encoding="utf-8", timeout=120)
    texto = p.stdout or ""
    i, j = texto.find("{"), texto.rfind("}")
    if i < 0 or j < 0:
        raise RuntimeError(texto[:400] + " / " + (p.stderr or "")[:400])
    return json.loads(texto[i:j + 1]).get("rows", [])


def main():
    dados = {chave: executar(sql) for chave, sql in CONSULTAS.items()}
    with open(SAIDA, "w", encoding="utf-8", newline="") as f:
        json.dump(dados, f, ensure_ascii=False, indent=1)
    for chave, linhas in dados.items():
        print(chave, len(linhas))


if __name__ == "__main__":
    main()
