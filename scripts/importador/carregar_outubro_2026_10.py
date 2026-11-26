#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Carga isolada de 2026-10 — lancamentos do extrato da administradora.

Nao chama fn_aprovar_staging nem fn_importar_extrato_web. Insere diretamente
em `lancamentos`, em transacao unica, com:
  - gate: zero lancamentos antes da carga;
  - chave_natural = sha256(tupla_semantica + '#' + numero_ocorrencia);
  - codigo mapeado -> fundo/rubrica de contas_origem;
  - codigo NAO mapeado -> fundo principal, sem lancamento_rubrica e com
    status_classificacao='sugerida' (indicador neutro de pendencia na tela);
  - rollback se as somas divergirem do RESUMO do arquivo ou do balancete.

Nao cria pendencias em tabela: pendencia de classificacao e' derivada da
ausencia de classificacao, sem decisao humana antecipada.
"""
from __future__ import annotations

import hashlib
import sys
from collections import Counter
from pathlib import Path

sys.stdout.reconfigure(encoding="utf-8", errors="replace")
sys.path.insert(0, r"G:\Anperez_Condominios")

import psycopg2

from scripts.importador.gerar_json import _tupla_semantica
from scripts.importador.parsers.extrato import parse_extrato

BASE = Path(r"G:\Anperez_Condominios")
COND = "11111111-1111-1111-1111-111111111111"
COMP_ID = "16d81b16-2b1c-40a3-b987-eff0c85db33d"
FONTE_ID = "4cd698a8-fc29-4bf5-a8f1-eef3327f9d9a"
XLS = BASE / "dados_trabalho" / "documentos" / "2026-10" / "extrato_2026-10.xls"
TOL = 0.01

TABELAS_FIXAS = {
    "documento_lancamento": 0,
    "lancamento_rubrica": 0,
    "conciliacoes": 0,
    "contestacoes": 0,
    "competencias": 19,
    "fontes_importacao": 58,
    "serie_historica_resumo": 105,
    "balancete_composicao": 567,
    "caixa_local_competencia": 18,
    "aplicacao_financeira_competencia": 18,
    "status_competencia": 54,
    "contas_origem": 133,
    "pendencias": 2,
}

dados = parse_extrato(XLS)
assert not dados.divergencias, dados.divergencias
hash_arquivo = hashlib.sha256(XLS.read_bytes()).hexdigest()

conn = psycopg2.connect(host="127.0.0.1", port=54322, user="postgres", password="postgres", dbname="postgres")
conn.autocommit = False
cur = conn.cursor()

try:
    cur.execute("select count(*) from public.lancamentos")
    assert cur.fetchone()[0] == 0, "gate: existem lancamentos antes da carga"
    for tabela, esperado in TABELAS_FIXAS.items():
        cur.execute("select count(*) from public." + tabela)
        atual = cur.fetchone()[0]
        assert atual == esperado, (tabela, atual, esperado)

    cur.execute("select id from public.fundos where condominio_id=%s and natureza='principal' limit 1", (COND,))
    fundo_principal = str(cur.fetchone()[0])
    cur.execute(
        "select codigo, fundo_id, rubrica_id from public.contas_origem where condominio_id=%s",
        (COND,),
    )
    mapa = {str(r[0]): (str(r[1]), str(r[2]) if r[2] else None) for r in cur.fetchall()}

    ocorrencias: Counter[str] = Counter()
    gravados = 0
    nao_mapeados: Counter[str] = Counter()
    for linha in dados.linhas:
        codigo = str(linha.codigo_conta)
        fundo_id, rubrica_id = mapa.get(codigo, (fundo_principal, None))
        if codigo not in mapa:
            nao_mapeados[codigo] += 1
        tupla = _tupla_semantica(linha)
        ocorrencias[tupla] += 1
        numero = ocorrencias[tupla]
        chave = hashlib.sha256(f"{tupla}#{numero}".encode("utf-8")).hexdigest()
        cur.execute(
            "insert into public.lancamentos ("
            " condominio_id, competencia_id, fundo_id, data_lancamento, data_vencimento,"
            " valor, tipo_movimento, historico, documento, codigo_conta, descricao_conta,"
            " fonte_id, hash_arquivo, arquivo_nome, linha_origem, chave_natural,"
            " numero_ocorrencia, status_classificacao, origem_classificacao)"
            " values (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,'sugerida','importacao')",
            (COND, COMP_ID, fundo_id, linha.data, linha.vencimento,
             round(float(linha.valor), 2), linha.tipo_movimento, linha.historico,
             linha.documento, codigo, linha.descricao_conta, FONTE_ID, hash_arquivo,
             XLS.name, linha.linha_origem, chave, numero),
        )
        gravados += 1

    # validacao: resumo do arquivo e balancete da competencia
    cur.execute("select count(*) from public.lancamentos")
    assert cur.fetchone()[0] == gravados
    cur.execute(
        "select coalesce(sum(valor) filter (where tipo_movimento='credito'),0), "
        "       coalesce(sum(valor) filter (where tipo_movimento='debito'),0) "
        "from public.lancamentos where condominio_id=%s and competencia_id=%s and status='ativo'",
        (COND, COMP_ID),
    )
    creditos, debitos = (float(v) for v in cur.fetchone())
    assert abs(creditos - float(dados.credito_total)) <= TOL, (creditos, dados.credito_total)
    assert abs(debitos - float(dados.debito_total)) <= TOL, (debitos, dados.debito_total)
    cur.execute(
        "select sum(coalesce(creditos,0)), sum(coalesce(debitos,0)) "
        "from public.serie_historica_resumo "
        "where condominio_id=%s and ano=2026 and mes=10 and bloco='conta' and fundo_id is not null "
        "and fonte_id in (select id from public.fontes_importacao where fonte='balancete')",
        (COND,),
    )
    bc, bd = (float(v) for v in cur.fetchone())
    assert abs(creditos - bc) <= TOL and abs(debitos - bd) <= TOL, (creditos, bc, debitos, bd)
    for tabela, esperado in TABELAS_FIXAS.items():
        cur.execute("select count(*) from public." + tabela)
        assert cur.fetchone()[0] == esperado, tabela

    conn.commit()
    print("COMMIT OK — lancamentos gravados:", gravados)
    print("creditos", round(creditos, 2), "debitos", round(debitos, 2))
    print("codigos nao mapeados (qtd por codigo):", dict(sorted(nao_mapeados.items())))
except Exception as exc:
    conn.rollback()
    print("ROLLBACK", type(exc).__name__, str(exc)[:400])
    raise
finally:
    conn.close()
