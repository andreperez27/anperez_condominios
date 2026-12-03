# -*- coding: utf-8 -*-
"""
E6.7.12 - Validacao final somente leitura (com reativacao temporaria).

Nao promove, nao aprova, nao compila, nao reconcilia e nao reprocessa.
Reexecuta apenas a conferencia das views do Extrato/Dashboard apos a
correcao da asserção de v_saldos_fundos_competencia na etapa anterior.
"""

from __future__ import annotations

import importlib.util
import json
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[1]
MODULO = RAIZ / "scripts" / "e6712_promover_validar_dev.py"
SAIDA = RAIZ / "dados_trabalho" / "e6712"

espec = importlib.util.spec_from_file_location("e6712", MODULO)
e = importlib.util.module_from_spec(espec)
espec.loader.exec_module(e)


def main() -> int:
    e.log("=== E6.7.12 - VALIDACAO FINAL DO EXTRATO (somente leitura) ===")
    try:
        if e.ARQUIVO_REF_CLI.read_text(encoding="utf-8").strip() != e.DEV_REF:
            raise RuntimeError("CLI nao vinculada ao DEV")
        email = e.sql(f"select email from auth.users where id = '{e.USER_ID}'")[0]["email"]
        lanc = int(e.sql(
            f"select count(*) as n from public.lancamentos where condominio_id='{e.COND_ID}'"
        )[0]["n"])
        aprovados = int(e.sql(
            f"select count(*) as n from public.staging_lancamentos where condominio_id='{e.COND_ID}'"
            " and status='aprovado'"
        )[0]["n"])
        pend = int(e.sql(
            f"select count(*) as n from public.pendencias where condominio_id='{e.COND_ID}'"
            f" and processamento_id='{e.PROC_ID}' and descricao like 'O codigo%'"
        )[0]["n"])
        antiga = int(e.sql(
            f"select count(*) as n from public.pendencias where processamento_id='{e.PROC_ANTIGO}'"
            " and staging_referencia like '%:documento:invalido'"
        )[0]["n"])
        compilado = int(e.sql(
            f"select count(*) as n from public.compilacao_competencia where competencia_id='{e.COMP_ID}'"
        )[0]["n"])
        if (lanc, aprovados, pend, antiga, compilado) != (429, 429, 32, 1, 1):
            raise RuntimeError(
                f"estado pos-etapa divergente: {lanc}/{aprovados}/{pend}/{antiga}/{compilado}"
            )
        e.log(f"[ESTADO] lancamentos={lanc}, aprovados={aprovados}, "
              f"desconhecidos_pendentes={pend}, pendencia_antiga={antiga}, compilacao={compilado}")

        e.EVIDENCIAS["estado_pos_etapa"] = {
            "lancamentos": lanc, "staging_aprovados": aprovados,
            "pendencias_desconhecidos": pend, "pendencia_antiga": antiga,
            "compilacoes": compilado,
        }

        token = e.reativar_e_autenticar(email)
        e.validar_extrato_e_dashboard(token)

        # Coerencia dos totais: reconhecidos + desconhecidos = RESUMO;
        # reconhecidos = lancamentos = serie historica compilada.
        def soma(sql: str) -> float:
            return float(e.sql(sql)[0]["n"] or 0)

        base = (
            f"from public.processamento_itens where processamento_id='{e.PROC_ID}'"
        )
        rec_cred = soma(f"select coalesce(sum((dados->>'credito')::numeric),0) as n {base} and classificacao='reconhecido'")
        rec_deb = soma(f"select coalesce(sum((dados->>'debito')::numeric),0) as n {base} and classificacao='reconhecido'")
        desc_cred = soma(f"select coalesce(sum((dados->>'credito')::numeric),0) as n {base} and classificacao='desconhecido'")
        desc_deb = soma(f"select coalesce(sum((dados->>'debito')::numeric),0) as n {base} and classificacao='desconhecido'")
        resumo = e.sql(
            f"select resultado->'declarado' as d from public.processamento_documentos where id='{e.PROC_ID}'"
        )[0]["d"]
        total_cred = float(resumo["credito_total"])
        total_deb = float(resumo["debito_total"])
        lanc_cred = soma(
            f"select coalesce(sum(valor) filter (where tipo_movimento='credito'),0) as n from public.lancamentos where competencia_id='{e.COMP_ID}'"
        )
        lanc_deb = soma(
            f"select coalesce(sum(valor) filter (where tipo_movimento='debito'),0) as n from public.lancamentos where competencia_id='{e.COMP_ID}'"
        )
        serie_cred = soma(
            "select coalesce(sum(creditos),0) as n from public.serie_historica_resumo"
            f" where condominio_id='{e.COND_ID}' and ano={e.ANO} and mes={e.MES}"
        )
        serie_deb = soma(
            "select coalesce(sum(debitos),0) as n from public.serie_historica_resumo"
            f" where condominio_id='{e.COND_ID}' and ano={e.ANO} and mes={e.MES}"
        )
        tolerancia = 0.01
        verificado = {
            "resumo_creditos": abs((rec_cred + desc_cred) - total_cred) <= tolerancia,
            "resumo_debitos": abs((rec_deb + desc_deb) - total_deb) <= tolerancia,
            "lancamentos_igual_reconhecidos": (
                abs(lanc_cred - rec_cred) <= tolerancia
                and abs(lanc_deb - rec_deb) <= tolerancia
            ),
            "serie_igual_lancamentos": (
                abs(serie_cred - lanc_cred) <= tolerancia
                and abs(serie_deb - lanc_deb) <= tolerancia
            ),
        }
        if not all(verificado.values()):
            raise RuntimeError(f"coerencia de totais falhou: {verificado}")
        e.log(f"[TOTAIS] coerencia verificada: {verificado}")
        e.EVIDENCIAS["coerencia_totais"] = verificado
    except Exception as exc:
        e.log(f"ERRO: {type(exc).__name__}: {exc}")
        e.falha(str(exc))
    finally:
        try:
            e.encerrar()
        except Exception as exc:
            e.log(f"ERRO no encerramento: {exc}")
            e.falha(f"encerramento: {exc}")

    e.EVIDENCIAS["falhas"] = e.FALHAS
    SAIDA.mkdir(parents=True, exist_ok=True)
    (SAIDA / "evidencia_validacao.json").write_text(
        json.dumps(e.EVIDENCIAS, ensure_ascii=False, indent=2, default=str), encoding="utf-8",
    )
    (SAIDA / "relatorio_validacao.txt").write_text("\n".join(e.RELATORIO), encoding="utf-8")
    e.log(f"falhas: {len(e.FALHAS)}")
    return 1 if e.FALHAS else 0


if __name__ == "__main__":
    raise SystemExit(main())
