"""ANPEREZ — importador de documentos (linha de comando).

O importador e' um PACOTE de linha de comando (sem interface grafica):
ele le uma pasta de entrada, identifica cada arquivo pelo CONTEUDO,
organiza os documentos por competencia e registra a recepcao no Postgres
local, respeitando o que ja existe no banco.

As etapas (cada uma e' um comando):

  * ``receber``  — recepcao e organizacao (FATIA D1);
  * ``processar`` — balancete e despesas locais para os dados do painel
    (FATIA D2).

NENHUM documento real entra no repositorio: os arquivos sao lidos de uma
pasta externa (ou de ``dados_origem/``, que o .gitignore bloqueia) e as
amostras usadas nos testes sao SINTETICAS, geradas por script.
"""

__versao__ = "0.1.0"
