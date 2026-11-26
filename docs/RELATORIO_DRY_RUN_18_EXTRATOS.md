# DRY-RUN — 18 extratos da conta corrente (2025-05 a 2026-10)

**Data:** 26/11/2026 · **Modo:** somente leitura · **Classificação:** APROVADO para análise, sem carga.

Os 18 arquivos `.xls` em `dados_trabalho/documentos/AAAA-MM/extrato_AAAA-MM.xls`
foram lidos pelo parser `scripts/importador/parsers/extrato.py` e confrontados
com os balancetes e com `planilha_resumo.xlsx`. **Nenhum lançamento foi gravado**,
nenhuma classificação foi criada, nenhuma transferência foi confirmada e
nenhuma pendência foi aberta.

## Resultado agregado

- 18/18 arquivos com *layout* `extrato_v3` e auto-teste do próprio RESUMO aprovado.
- 18/18 somas de débito e crédito do corpo batem com o RESUMO do arquivo.
- 18/18 batem com os **totais** do balancete da mesma competência (débitos, créditos, saldo inicial e saldo final).
- 16/18 batem com os **totais** da `planilha_resumo.xlsx`; 2 competências divergem (valores mascarados, ver relatório completo).
- Códigos de conta mapeados e não mapeados foram contados contra `contas_origem` do banco LOCAL. A prevalência de códigos não mapeados é esperada: classificação e mapeamento são camadas de análise, não pré-requisito de leitura.
- Quatro competências têm uma tupla semântica repetida; em todas, os números de ocorrência geram chaves naturais distintas — **zero chaves naturais duplicadas**. A detecção de duplicata compara a tupla, nunca a chave natural.

## Onde está o relatório completo

O relatório com contagens, hashes, códigos não mapeados, somas e comparações
por competência contém dados reais do condomínio e por isso **não é versionado**:

- `dados_migracao_niagara/05_validacoes/dry_run_18_extratos.json`
- `dados_migracao_niagara/08_relatorios/DRY_RUN_18_EXTRATOS.md`

Os dois caminhos estão protegidos pelo `.gitignore` do próprio pacote.

## Próximo passo

A carga dos 18 extratos segue aguardando autorização expressa. Quando autorizada,
deve usar o importador com `dry-run` por competência, registrar códigos não
mapeados como pendência de classificação (sem inventar rubrica) e nunca chamar
`fn_aprovar_staging` sem decisão humana documentada.

**PARE — aguardando autorização para a carga.**
