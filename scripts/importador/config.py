"""Configuracao e constantes do importador.

Nada aqui depende do condominio: o identificador do condominio e' sempre
passado pelo comando (nao ha nome de condominio fixo no codigo).
"""

from __future__ import annotations

import os
from pathlib import Path

#: Raiz do repositorio (a pasta que contem `supabase/`, `front/` e `scripts/`).
RAIZ_REPOSITORIO = Path(__file__).resolve().parents[2]

#: Pastas de trabalho (ambos estao no .gitignore).
PASTA_DADOS_ORIGEM = RAIZ_REPOSITORIO / "dados_origem"
PASTA_DADOS_TRABALHO = RAIZ_REPOSITORIO / "dados_trabalho"
PASTA_DOCUMENTOS = PASTA_DADOS_TRABALHO / "documentos"
PASTA_STAGING = PASTA_DADOS_TRABALHO / "staging"
PASTA_REGISTROS = PASTA_DADOS_TRABALHO / "registros"

#: A carga historica do BTG (o seed e a auditoria ficam FORA do Git: e'
#: dado do condominio). A planilha de origem e' a do app antigo, que
#: continua sendo SOMENTE LEITURA (nunca escrever nela).
PASTA_BTG_HISTORICO = PASTA_DADOS_TRABALHO / "btg_historico"
ARQUIVO_SEED_BTG = PASTA_BTG_HISTORICO / "seed_btg_historico.csv"
ARQUIVO_AUDITORIA_BTG = PASTA_BTG_HISTORICO / "auditoria_btg_historico.csv"
PLANILHA_HISTORICA_BTG = (
    Path.home() / "Desktop" / "condominio" / "Planilha controle do condominio.xlsx"
)

#: Variavel de ambiente com a conexao do Postgres local.
VARIAVEL_DSN = "DATABASE_URL"

#: Os tipos de documento reconhecidos. O valor e' o `fonte` do enum
#: `fonte_contabil` do banco (o balancete e o extrato da aplicacao usam o
#: mesmo `fonte`, distinguidos pelo `layout`).
TIPO_EXTRATO = "extrato"
TIPO_BALANCETE = "balancete"
TIPO_DESPESAS_LOCAIS = "despesas_locais"
TIPO_EXTRATO_APLICACAO = "extrato_aplicacao"

TIPOS_RECONHECIDOS = (
    TIPO_EXTRATO,
    TIPO_BALANCETE,
    TIPO_DESPESAS_LOCAIS,
    TIPO_EXTRATO_APLICACAO,
)

#: Prefixo do nome padronizado de cada tipo.
PREFIXO_ARQUIVO = {
    TIPO_EXTRATO: "extrato",
    TIPO_BALANCETE: "balancete",
    TIPO_DESPESAS_LOCAIS: "despesas_locais",
    TIPO_EXTRATO_APLICACAO: "extrato_aplicacao",
}

#: Layout registrado em `fontes_importacao.layout` para cada tipo.
LAYOUT_ARQUIVO = {
    TIPO_EXTRATO: "extrato_v1",
    TIPO_BALANCETE: "balancete_v1",
    TIPO_DESPESAS_LOCAIS: "caixa_local_v1",
    TIPO_EXTRATO_APLICACAO: "extrato_aplicacao_v1",
}

#: Extensoes aceitas na leitura (o tipo e' decidido pelo CONTEUDO).
EXTENSOES_ACEITAS = (".xls", ".xlsx", ".pdf")

#: Status usado em `fontes_importacao.status` quando o arquivo chega e ainda
#: nao foi importado. (O enum do banco tem 'detectado' — o arquivo foi
#: RECEBIDO, mas ainda nao importado; e' o que a view de cobertura mostra
#: como "recebido, ainda nao importado".)
STATUS_RECEBIDO = "detectado"
STATUS_IMPORTADO = "importado"
STATUS_IGNORADO_DUPLICATA = "ignorado_duplicata"
STATUS_ERRO = "erro"


def dsn_padrao() -> str:
    """A conexao do Postgres local (vem do ambiente).

    Nao ha credencial no codigo: o padrao e' apenas o host/porta/usuario do
    Supabase LOCAL, e a senha vem de `DATABASE_URL` (ou do prompt).
    """
    return os.environ.get(VARIAVEL_DSN, "").strip()
