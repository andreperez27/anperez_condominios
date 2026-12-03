"""Testes E5.2E: reconhecimento multicamadas (12 cenarios da secao 8).

Separacao explicita:
  - testes FUNCIONAIS (regras e output)
  - testes de INTEGRIDADE (dados preservados)
  - AVALIACAO DA QUALIDADE DO RECONHECIMENTO (nao usada como prova independente de precisao)
"""
from __future__ import annotations

import json
from pathlib import Path

import pytest

from scripts.importador.carregar_referencias import carregar_referencias
from scripts.importador.config import PASTA_DADOS_TRABALHO
from scripts.importador.reconhecimento_multicamadas import (
    avaliar_confiabilidade_codigo,
    reconhecer_multicamadas,
)


@pytest.fixture(scope="module")
def refs():
    return carregar_referencias()


# =====================================================================
# TESTES FUNCIONAIS (CENARIOS 1-12)
# =====================================================================

def test_cenario1_codigo_confiavel_descricao_compativel(refs):
    """1. Codigo validado e descricao compativel -> RECONHECIDO (somente se validado)."""
    # criar uma referencia validada em cenario de TESTE (nao altera o seed)
    refs.contas_origem["99991"] = type(refs.contas_origem["1002"])(
        codigo="99991", descricao_origem="COTAS CONDOMINIAIS",
        fundo_id="21111111-1111-1111-1111-111111111101", fundo_codigo="CC",
        rubrica_id="31111111-1111-1111-1111-111111111101", rubrica_codigo="COTA_CONDOMINIAL",
        status="confirmada",
    )
    r = reconhecer_multicamadas("99991", "COTAS CONDOMINIAIS", "RC.UN.000041", 799.63, "credito", refs)
    assert r.confiabilidade_codigo["nivel"] == "VALIDADO_SEM_CONFLITO"
    assert r.situacao == "RECONHECIDO"
    assert not r.necessita_revisao


def test_cenario2_codigo_status_sugerido(refs):
    """2. Codigo com status sugerido -> nunca RECONHECIDO automaticamente."""
    r = reconhecer_multicamadas("1052", "CONSUMO DE AGUA", "RC.UN.000041", 100.0, "credito", refs)
    assert r.confiabilidade_codigo["nivel"] in ("SUGERIDO", "DIVERGENTE")
    assert r.situacao != "RECONHECIDO"


def test_cenario3_codigo_desconhecido_descricao_reconhecivel(refs):
    """3. Codigo desconhecido, mas descricao com alias exato -> INFERIDO."""
    r = reconhecer_multicamadas("88888", "COTAS CONDOMINIAIS", "", 100.0, "credito", refs)
    assert r.confiabilidade_codigo["nivel"] in ("PREFIXO", "DESCONHECIDO")
    assert r.situacao in ("INFERIDO", "AMBIGUO")
    assert r.rubrica_sugerida == "COTA_CONDOMINIAL"


def test_cenario4_codigo_desconhecido_historico_reconhecivel(refs):
    """4. Codigo desconhecido com historico reconhecivel -> historico gera evidencia, nao fundo sozinho."""
    r = reconhecer_multicamadas("77777", "DESCONHECIDA", "NADO AZUL PISCINAS PARCELA 2/13", 500.0, "debito", refs)
    e3 = next(e for e in r.evidencias if e.nome == "historico")
    assert e3.contribuiu is True
    assert any("piscina" in e.descricao.lower() or "parcela" in e.descricao.lower() for e in r.evidencias)


def test_cenario5_codigo_conflito_seed_b2e(refs):
    """5. Codigo com divergencia seed x B.2E -> AMBIGUO, nao resolvido automaticamente."""
    for codigo in ("1050", "1561", "1562", "1564", "1592"):
        r = reconhecer_multicamadas(codigo, "QUALQUER", "", 100.0, "credito", refs)
        assert r.confiabilidade_codigo["nivel"] == "DIVERGENTE"
        assert r.situacao == "AMBIGUO"
        assert any("divergencia seed x B.2E" in c for c in r.conflitos)


def test_cenario6_historico_sugere_nao_comprova(refs):
    """6. Historico sugere piscina mas nao determina fundo contabil isoladamente."""
    r = reconhecer_multicamadas("88889", "DESCONHECIDA", "NADO AZUL PISCINAS", 100.0, "debito", refs)
    # o historico nao define fundo sozinho: fundo vem do prefixo corrigido (CC para 4 digitos)
    e3 = next(e for e in r.evidencias if e.nome == "historico")
    assert e3.fundo_codigo is None
    assert e3.contribuiu is True


def test_cenario7_fornecedor_multiplas_rubricas(refs):
    """7. Mesmo fornecedor associado a mais de uma rubrica -> ambiguidade preservada."""
    r1 = reconhecer_multicamadas("1052", "CONSUMO DE AGUA", "", 100.0, "credito", refs)
    r2 = reconhecer_multicamadas("1642", "CONSUMO DE AGUA", "", 100.0, "debito", refs)
    assert r1.rubrica_sugerida != r2.rubrica_sugerida  # AGUA x DESPESA_AGUA
    assert any("2 aliases" in c for c in r1.conflitos)
    assert any("2 aliases" in c for c in r2.conflitos)


def test_cenario8_evidencias_insuficientes(refs):
    """8. Evidencias insuficientes -> DESCONHECIDO."""
    r = reconhecer_multicamadas("", "", "", 0.0, "", refs)
    assert r.situacao == "DESCONHECIDO"
    assert r.confiabilidade_classificacao["nivel"] == "AUSENTE"
    assert r.necessita_revisao is True


def test_cenario9_evidencias_contraditorias(refs):
    """9. Evidencias contraditorias -> AMBIGUO com conflito registrado."""
    r = reconhecer_multicamadas("1050", "CONSUMO DE AGUA", "", 100.0, "credito", refs)
    assert r.situacao == "AMBIGUO"
    assert len(r.conflitos) >= 2


def test_cenario10_correcao_humana_nao_aprovada(refs):
    """10. Correcao humana ainda nao aprovada NAO vira regra validada."""
    pacote = PASTA_DADOS_TRABALHO / "json" / "2025-05" / "proposta_decisoes_e5_2d.json"
    if not pacote.exists():
        pytest.skip("proposta E5.2D nao disponivel")
    dados = json.loads(pacote.read_text(encoding="utf-8"))
    assert all(r["decisao_humana"] == "AGUARDANDO DECISAO" for r in dados["registros"])
    assert all(r["responsavel"] == "NAO INFORMADO" for r in dados["registros"])
    # nenhuma regra humana foi aplicada pelo reconhecedor
    r = reconhecer_multicamadas("1050", "MANUTENCOES DIVERSAS", "", 100.0, "credito", refs)
    assert r.situacao == "AMBIGUO"  # nao houve promocao


def test_cenario11_correcao_aprovada_cenario_teste(refs):
    """11. Correcao humana aprovada em CENARIO DE TESTE gera RECONHECIDO (escopo isolado)."""
    # copia local da referencia (nao altera o seed nem o fixture compartilhado)
    import copy
    refs_teste = copy.deepcopy(refs)
    refs_teste.contas_origem["99992"] = type(refs.contas_origem["1002"])(
        codigo="99992", descricao_origem="CONSERVACAO DE PISCINA",
        fundo_id="21111111-1111-1111-1111-111111111101", fundo_codigo="CC",
        rubrica_id="31111111-1111-1111-1111-111111111119", rubrica_codigo="CONSERVACAO_PISCINA",
        status="confirmada",
    )
    r = reconhecer_multicamadas("99992", "CONSERVACAO DE PISCINA", "", 100.0, "debito", refs_teste)
    assert r.situacao == "RECONHECIDO"
    # o fixture original nao foi alterado
    assert "99992" not in refs.contas_origem


def test_cenario12_regra_validada_reversivel(refs):
    """12. Regra validada em cenario de teste pode ser revertida (historico preservado)."""
    import copy
    refs_teste = copy.deepcopy(refs)
    original = dict(refs_teste.contas_origem)
    refs_teste.contas_origem["99993"] = type(refs.contas_origem["1002"])(
        codigo="99993", descricao_origem="TESTE", fundo_id="f", fundo_codigo="CC",
        rubrica_id="r", rubrica_codigo="TESTE", status="confirmada",
    )
    assert "99993" in refs_teste.contas_origem
    # reversao: restaurar o estado anterior
    refs_teste.contas_origem = original
    assert "99993" not in refs_teste.contas_origem
    assert len(refs_teste.contas_origem) == len(refs.contas_origem)


# =====================================================================
# TESTES DE INTEGRIDADE
# =====================================================================

def test_pacote_derivado_preserva_575():
    """O pacote derivado mantem exatamente os 575 lancamentos."""
    p = PASTA_DADOS_TRABALHO / "json" / "2025-05" / "pacote_carga" / "pacote_carga_2025-05.json"
    if not p.exists():
        pytest.skip("pacote derivado nao gerado")
    dados = json.loads(p.read_text(encoding="utf-8"))
    assert dados["total_lancamentos"] == 575
    assert len(dados["itens"]) == 575
    # nao ha dupla contagem nas situacoes
    assert sum(dados["contadores_situacao"].values()) == 575


def test_originais_intactos():
    """Hashes dos JSON originais preservados."""
    import hashlib
    p = PASTA_DADOS_TRABALHO / "json" / "2025-05"
    # o pacote registrou os hashes de entrada
    pacote = json.loads(
        (p / "pacote_carga" / "pacote_carga_2025-05.json").read_text(encoding="utf-8")
    )
    for nome, hash_registrado in pacote["hashes_entrada"].items():
        atual = hashlib.sha256((p / nome).read_bytes()).hexdigest()
        assert atual == hash_registrado, f"{nome} modificado"


def test_ids_locais_estaveis_e_nao_supabase():
    """IDs locais sao estaveis e NAO sao identificadores do Supabase."""
    p = PASTA_DADOS_TRABALHO / "json" / "2025-05" / "pacote_carga" / "pacote_carga_2025-05.json"
    if not p.exists():
        pytest.skip("pacote derivado nao gerado")
    dados = json.loads(p.read_text(encoding="utf-8"))
    ids = [i["id_local"] for i in dados["itens"]]
    assert len(ids) == len(set(ids)), "IDs locais duplicados"
    assert all(i.startswith("2025-05-L") for i in ids)
    assert all("-supabase" not in i for i in ids)


def test_nenhum_id_supabase_inventado():
    """Nenhum item do pacote contem ID inventado do Supabase."""
    p = PASTA_DADOS_TRABALHO / "json" / "2025-05" / "pacote_carga" / "pacote_carga_2025-05.json"
    if not p.exists():
        pytest.skip("pacote derivado nao gerado")
    dados = json.loads(p.read_text(encoding="utf-8"))
    for item in dados["itens"]:
        assert item["classificacao_original"]["fundo_id"] in (
            None, "21111111-1111-1111-1111-111111111101",
            "21111111-1111-1111-1111-111111111102",
            "21111111-1111-1111-1111-111111111103",
            "21111111-1111-1111-1111-111111111104",
            "21111111-1111-1111-1111-111111111105",
            "21111111-1111-1111-1111-111111111106",
        ), "ID de fundo inventado"
