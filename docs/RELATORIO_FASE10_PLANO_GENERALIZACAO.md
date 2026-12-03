# FASE 10 — Plano de generalização dos identificadores financeiros

**Data:** 18/11/2026
**Natureza:** plano técnico. **Nada foi renomeado, nenhum SQL foi executado, nada foi publicado.**
**Candidato analisado:** `3f6ac457b42e034c840e0222bce160e18bb447a3` (árvore `f92b74db8313421e8d6cd96bc215e2f254ae7592`, 49 commits, sem `remote`)
**Origem:** ressalva 1 da FASE 9 — 109 ocorrências do nome da instituição financeira no HEAD, em 19 arquivos.

**Base:** os números abaixo são do **candidato da FASE 9** (cópia isolada
`higienizacao/fase10_analise`), não do repositório de trabalho. O `G:` segue em `dbb4343`
(45 commits; 31 arquivos e 240 linhas com o token) porque a troca do nome da instituição por
um rótulo neutro só existe no candidato — o `G:` recebeu apenas a máscara de valores da FASE 8.

**Aviso:** este relatório cita o token para descrever o inventário. Ele entra no escopo da
renomeação e não deve ser publicado antes dela.

**Classificação: APROVADO COM RESSALVAS** (ver §11).

---

## 0. Resumo executivo

O token aparece em **109 ocorrências no HEAD**, **76 blobs** e **49 de 49 commits**. Mas a exposição é
quase toda de **nomenclatura**: **nenhum objeto de banco** (tabela, coluna, função, view, política,
constraint, enum) carrega o token. A única coisa no banco é **um valor de `CHECK`** —
`serie_historica_bloco` aceita `'aplicacao_btg'` — e **nenhum código grava esse valor**: hoje o
promotor grava apenas `'conta'`. No banco local há **0 linhas** com `bloco = 'aplicacao_btg'`.

Isso muda a natureza do trabalho: **não é uma migração de dados**, é (a) uma migration de uma linha
de `CHECK`, (b) renomeação de arquivos/símbolos e (c) reescrita do histórico do Git. O item caro e
arriscado é (c).

---

## 1. Inventário

### 1.1 Ocorrências no HEAD (109, em 19 arquivos)

| Ocorrências | Arquivo | Tipo |
|---:|---|---|
| 28 | `docs/DIARIO_DE_BORDO.md` | documentação |
| 22 | `scripts/importador/historico_btg.py` | código |
| 12 | `docs/IMPORTADOR.md` | documentação |
| 11 | `scripts/monitor_btg.py` | código (script avulso) |
| 11 | `scripts/testes/test_historico_btg.py` | teste |
| 5 | `scripts/importador/cli.py` | código |
| 4 | `scripts/testes/test_parsers.py` | teste |
| 3 | `scripts/importador/config.py` | código |
| 2 | `scripts/importador/pendentes.py` | código |
| 2 | `supabase/migrations/20261111001100_fase0_serie_historica.sql` | migration (CHECK) |
| 1 | `docs/IMPORTACAO.md` | documentação |
| 1 | `docs/MODELO_DADOS.md` | documentação |
| 1 | `docs/PLANO_FASE1.md` | documentação |
| 1 | `front/src/lib/painel.js` | front (comentário) |
| 1 | `front/tests/painel.test.js` | front (fixture de teste) |
| 1 | `scripts/importador/modelos.py` | código |
| 1 | `scripts/importador/promocao.py` | código |
| 1 | `supabase/migrations/20261115003300_fase0_composicao_balancete.sql` | migration (comentário) |
| 1 | `supabase/tests/run_tests.ps1` | runner (nome de migration) |

Distribuição: **35 em código**, **16 em testes**, **43 em documentação**, **4 em migrations/runner**,
**11 no script avulso**.

### 1.2 Identificadores distintos (25)

| Identificador | Ocorrências | Onde |
|---|---:|---|
| `PosicaoBtgHistorica` | 24 | `modelos.py`, `historico_btg.py`, teste |
| `aplicacao_btg` | 12 | CHECK, front, docs |
| `linha_repetida_btg` | 8 | `historico_btg.py`, teste, docs |
| `monitor_btg` | 8 | script, pastas, docs |
| `carga_btg_historico` | 7 | comando, JSON, docs, teste |
| `monitor_btg.py` | 7 | código, docs |
| `btg_historico` | 6 | pastas, migration, docs |
| `monitor_btg_dados.json` | 5 | código, docs |
| `monitor_btg_investimentos.xlsx` | 5 | código, docs |
| `auditoria_btg_historico.csv` | 3 | código, docs |
| `btg` (solto) | 3 | docs |
| `carga_btg_historico.json` | 3 | código, docs |
| `comando_carga_btg_historico` | 2 | `cli.py` |
| `historico_btg.py` | 2 | docs |
| `linha_btg` (savepoint) | 2 | `historico_btg.py` |
| `seed_btg_historico.csv` | 2 | código, docs |
| `test_historico_btg.py` | 2 | docs, teste |
| `.historico_btg` (import) | 1 | `cli.py` |
| `20261117010000_fase0_btg_historico_saldo_repetido` | 1 | `run_tests.ps1` |
| `20261117010000_fase0_btg_historico_saldo_repetido.sql` | 1 | docs |
| `scripts.importador.historico_btg` | 1 | teste |
| `test_as_validacoes_do_extrato_btg_passam` | 1 | `test_parsers.py` |
| `test_o_extrato_btg_acha_a_competencia_pelo_periodo` | 1 | `test_parsers.py` |
| `test_o_extrato_btg_separa_o_que_entra_e_o_que_sai` | 1 | `test_parsers.py` |
| `test_o_extrato_btg_traz_o_sumario` | 1 | `test_parsers.py` |

### 1.3 Caminhos com o token no nome (4)

```
scripts/importador/historico_btg.py
scripts/monitor_btg.py
scripts/testes/test_historico_btg.py
supabase/migrations/20261117010000_fase0_btg_historico_saldo_repetido.sql
```

### 1.4 Histórico do Git

| Métrica | Valor |
|---|---|
| Commits | 49 |
| Commits com o token em algum blob | **49 (100%)** |
| Blobs únicos com o token | **76** |
| Ocorrências nas mensagens de commit | 3 (em 2 commits: `e25cade`, `07173d5`) |
| Objetos com o token no nome | 4 |

### 1.5 Banco de dados

| Verificação | Resultado |
|---|---|
| Tabelas/colunas/funções/views/políticas com o token no nome | **0** |
| Valores de enum com o token | **0** |
| Valores de `CHECK` com o token | **1** — `serie_historica_bloco: bloco in ('conta','aplicacao_btg')` |
| Linhas com `bloco = 'aplicacao_btg'` (banco local) | **0** (103 linhas, todas `'conta'`) |
| Código que grava `bloco = 'aplicacao_btg'` | **nenhum** (o promotor grava só `'conta'`) |

Conclusão do inventário: o token no banco é **legado de desenho**, não dado vivo.

---

## 2. Dependências

### 2.1 Cadeia de código

```
scripts/importador/cli.py
 ├─ importa .historico_btg            (histórico_btg.py, 944 linhas)
 ├─ subcomando "carga_btg_historico"  (comando_carga_btg_historico)
 └─ grava dados_trabalho/btg_historico/carga_btg_historico.json

scripts/importador/historico_btg.py
 ├─ usa modelos.PosicaoBtgHistorica   (modelos.py:245)
 ├─ lê dados de config.py: PASTA_BANCO_EXEMPLO_HISTORICO,
 │   ARQUIVO_SEED_BANCO_EXEMPLO, ARQUIVO_AUDITORIA_BANCO_EXEMPLO
 │   (constantes já neutras; os VALORES apontam para btg_historico/,
 │    seed_btg_historico.csv, auditoria_btg_historico.csv)
 └─ grava aplicacao_financeira_competencia (origem='planilha_historica')

scripts/importador/promocao.py
 └─ aplicacao_btg(conexao, condominio_id)   <- usada por pendentes.py (2x)

scripts/monitor_btg.py (794 linhas, avulso)
 ├─ lê PDFs de dados_origem/ e data/renamed
 └─ grava dados_trabalho/monitor_btg/{monitor_btg_dados.json,monitor_btg_investimentos.xlsx}
    (não toca no banco)
```

### 2.2 Cadeia de banco

```
serie_historica_resumo.bloco
 └─ CHECK serie_historica_bloco ('conta','aplicacao_btg')
     ├─ lido por v_serie_historica  (expõe bloco)
     ├─ lido por front/src/lib/painel.js::ehLinhaDeFundo
     └─ citado em 20261115003300_fase0_composicao_balancete.sql (comentário)
```

`ehLinhaDeFundo` testa `!l.bloco || l.bloco === 'conta'` — **não depende do valor novo**, só do
comentário e da fixture de teste (`front/tests/painel.test.js:83`).

### 2.3 Cadeia de build e testes

| Consumidor | Dependência do token |
|---|---|
| `supabase/tests/run_tests.ps1:157` | lista o **nome do arquivo** da migration `20261117010000_fase0_btg_historico_saldo_repetido.sql` |
| `scripts/testes/test_historico_btg.py` | importa `scripts.importador.historico_btg`, usa `linha_repetida_btg`, `PosicaoBtgHistorica`; testa o parser com `["carga_btg_historico"]` |
| `scripts/testes/test_parsers.py` | 4 nomes de teste com o token (só nome, sem dependência) |
| `front/tests/painel.test.js` | fixture com `bloco: 'aplicacao_btg'` (não asserta o valor) |

### 2.4 Dependências **fora** do Git

| Item | Risco |
|---|---|
| `dados_trabalho/btg_historico/` (seed e auditoria) | renomear a pasta quebra a carga histórica se não houver fallback |
| `dados_trabalho/monitor_btg/` (JSON e XLSX) | idem para o monitor |
| `dados_origem/monitor_btg/` | pasta de origem do app antigo (somente leitura) |
| Planilha de origem `Planilha controle do condominio.xlsx` | o **rótulo do bloco** é lido do arquivo (`ROTULO_BLOCO = "APLICACAO BANCO EXEMPLO"`); não é identificador de código, mas fica na mesma vizinhança |

---

## 3. Riscos

| # | Risco | Severidade | Mitigação |
|---|---|---|---|
| R1 | Reescrita do histórico quebra todos os SHAs (49 commits, 76 blobs), inclusive os citados em relatórios | **Alta** | bundle + SHA-256 antes; reescrever só na cópia; validar árvore; autorização separada para o `force push` |
| R2 | Caches e forks mantêm os commits antigos acessíveis por SHA | Média | aceitar como limite (já documentado na FASE 9); não há fork conhecido |
| R3 | Renomear as pastas de trabalho (`btg_historico`, `monitor_btg`) quebra a carga local | Média | mover com `Move-Item` e aceitar o caminho antigo como fallback por uma fase |
| R4 | Migration do `CHECK` aplicada antes do código: nada grava o valor, então não quebra; mas um dump antigo restaurado volta a ter `aplicacao_btg` | Baixa | `update` defensivo dentro da própria migration |
| R5 | `run_tests.ps1` lista o nome do arquivo da migration: renomear o arquivo sem atualizar o runner quebra o pgTAP | Baixa | atualizar o runner no mesmo commit |
| R6 | **Confirmado no candidato:** `ROTULO_BLOCO` virou `"APLICACAO BANCO EXEMPLO"`, mas a planilha real (`Planilha controle do condominio.xlsx`, aba `resumo do saldo`) traz o rótulo `APLICAÇÃO BTG` — a carga histórica falharia com “nenhum bloco com o rótulo” | **Alta** | corrigir antes de publicar: voltar ao rótulo da planilha ou aceitar uma lista de rótulos; teste com o rótulo real |
| R7 | Remoto 12 migrations atrás (48 no HEAD, 36 em `origin/main`): a migration nova não pode ir sozinha | Média | entrar depois da `20261117010000`, no lote do deploy pendente |
| R8 | Docs citam o token em contexto histórico; reescrever o diário apaga o registro do "porquê" | Baixa | trocar só os identificadores; manter a prosa |

---

## 4. Nomenclatura proposta

Critério: usar o vocabulário **já existente** no domínio (`aplicacao_financeira`, `historico`,
`monitor`), sem nome de instituição e sem nome de condomínio. Nada de abreviação nova.

| Atual | Proposto |
|---|---|
| valor do `CHECK`: `'aplicacao_btg'` | `'aplicacao_financeira'` |
| `historico_btg.py` | `historico_aplicacao.py` |
| `PosicaoBtgHistorica` | `PosicaoHistoricaAplicacao` |
| `linha_repetida_btg()` | `linha_repetida_aplicacao()` |
| savepoint `linha_btg` | savepoint `linha_aplicacao` |
| `carga_btg_historico` (subcomando) | `carga_historico_aplicacao` |
| `comando_carga_btg_historico()` | `comando_carga_historico_aplicacao()` |
| `carga_btg_historico.json` | `carga_historico_aplicacao.json` |
| pasta `dados_trabalho/btg_historico/` | `dados_trabalho/historico_aplicacao/` |
| `seed_btg_historico.csv` | `seed_historico_aplicacao.csv` |
| `auditoria_btg_historico.csv` | `auditoria_historico_aplicacao.csv` |
| `monitor_btg.py` | `monitor_aplicacao.py` |
| pasta `dados_trabalho/monitor_btg/` | `dados_trabalho/monitor_aplicacao/` |
| `monitor_btg_dados.json` | `monitor_aplicacao_dados.json` |
| `monitor_btg_investimentos.xlsx` | `monitor_aplicacao_investimentos.xlsx` |
| `test_historico_btg.py` | `test_historico_aplicacao.py` |
| `test_o_extrato_btg_*` (3) e `test_as_validacoes_do_extrato_btg_passam` | `test_o_extrato_da_aplicacao_*`, `test_as_validacoes_do_extrato_da_aplicacao_passam` |
| migration `20261117010000_fase0_btg_historico_saldo_repetido.sql` | `20261117010000_fase0_historico_aplicacao_saldo_repetido.sql` |

**Por que `aplicacao_financeira` e não `aplicacao`:** já é o vocabulário do banco
(`aplicacao_financeira_competencia`, `natureza_fundo = 'aplicacao_financeira'`). `aplicacao` sozinho
seria mais curto, mas cria ambiguidade com "aplicação" no sentido de aporte.

**O que NÃO muda:** a coluna `bloco` (o nome já é neutro) e o **rótulo lido da planilha**. Aqui há um
defeito a corrigir: o candidato da FASE 9 trocou `ROTULO_BLOCO` para `"APLICACAO BANCO EXEMPLO"`, mas o
arquivo real traz `APLICAÇÃO BTG` (conferido no `sharedStrings` do xlsx de origem). O rótulo é **dado**,
não identificador: ou volta ao valor da planilha, ou o parser passa a aceitar uma lista de rótulos
(`APLICACAO BTG`, `APLICACAO FINANCEIRA`, …). Sem isso, `carga_btg_historico` não acha o bloco no arquivo
real.

---

## 5. Migration proposta (não executada)

Uma migration, uma finalidade, idempotente:

```sql
-- 20261118XXXXXX_fase0_serie_historica_bloco_generico.sql
-- Generaliza o valor do bloco da serie historica (o nome da instituicao
-- financeira sai do vocabulario do banco). Nao cria tabela/funcao/view:
-- nao ha grant a revisar. Idempotente: pode ser reaplicada.

alter table public.serie_historica_resumo
    drop constraint if exists serie_historica_bloco;

-- defensivo: 0 linhas no banco local; no remoto traduz o que existir
update public.serie_historica_resumo
   set bloco = 'aplicacao_financeira'
 where bloco = 'aplicacao_btg';

alter table public.serie_historica_resumo
    add constraint serie_historica_bloco
    check (bloco in ('conta', 'aplicacao_financeira'));
```

Notas de segurança:

- a migration roda em **uma transação** (o Supabase aplica assim): não existe janela com o `CHECK`
  removido;
- `drop constraint if exists` + `add constraint` são idempotentes; o `update` não encontra nada na
  segunda execução;
- **rollback** documentado: `drop constraint` + `update ... set bloco='aplicacao_btg' where
  bloco='aplicacao_financeira'` + `add constraint` com a lista antiga;
- **nenhum grant** precisa mudar (não há objeto novo);
- o valor novo precisa entrar no mesmo lote do deploy pendente (R7), nunca sozinho.

**Não é necessária** estratégia expand/contract (aceitar os dois valores por um tempo): o código não
grava o valor e o front não o compara. Uma migration basta.

---

## 6. Compatibilidade

| Cenário | Funciona? | Por quê |
|---|---|---|
| Banco novo (`aplicacao_financeira`) + código antigo | **Sim** | o código grava só `'conta'` e o front testa `=== 'conta'` |
| Banco antigo (`aplicacao_btg`) + código novo | **Sim** | o código novo também não grava esse valor |
| Migration + pgTAP | **Sim**, se o runner for atualizado | o runner lista o nome do arquivo da migration que será renomeado |
| Migration + carga histórica | **Sim** | a carga grava em `aplicacao_financeira_competencia`, não em `bloco` |
| Dump antigo restaurado | **Sim**, após a migration | o `update` defensivo traduz o valor legado |
| Front (build) | **Sim** | só comentário e fixture mudam |
| Remoto defasado | **Não sozinho** | depende do lote da `03500`/`17010000` já pendente |

Conclusão: a ordem segura é **migration → código → histórico**.

---

## 7. Reescrita do histórico

**Escopo:** 49 commits (todos), 76 blobs, 4 caminhos, 3 ocorrências em mensagens.

**Ferramenta:** `git filter-repo` (não `filter-branch`), sobre a **cópia de análise**
(`fase10_analise`), nunca sobre o repositório de trabalho.

**Receita prevista:**

1. `git bundle create` + SHA-256 do candidato (padrão da FASE 9);
2. `--path-rename` para os 4 caminhos;
3. `--replace-text` para os identificadores (mapa do §4), aplicado a blobs **e** mensagens;
4. validar: mesma contagem de commits, árvore final idêntica exceto pelo token, `git grep -i` vazio
   em todos os commits (`git rev-list --all` + `cat-file`);
5. só então pedir autorização para o `force push --force-with-lease`.

**Limites conhecidos:** SHAs antigos citados em relatórios ficam inválidos (atualizar os docs no
mesmo trabalho); caches/forks externos podem manter os objetos antigos; o `origin` já foi removido da
cópia, então a reescrita é offline.

**Alternativa aceitável:** generalizar só o HEAD (código, docs, migration) e **não** reescrever o
passado. A decisão da FASE 9 de não publicar enquanto o token existir, porém, torna a reescrita
necessária **antes** da publicação.

---

## 8. Testes

### 8.1 O que roda hoje (linha de base da FASE 9)

| Suíte | Resultado |
|---|---|
| pytest | 91 passed, 1 skipped |
| vitest | 132 passed (12 arquivos) |
| vite build | OK |
| pgTAP (container isolado) | 527 verificações, 0 falha |

### 8.2 O que precisa mudar

- `scripts/testes/test_historico_btg.py` → renomear arquivo, import, símbolos e o argumento
  `["carga_btg_historico"]`;
- `scripts/testes/test_parsers.py` → 4 nomes de teste;
- `front/tests/painel.test.js` → fixture `bloco: 'aplicacao_financeira'`;
- `supabase/tests/run_tests.ps1` → nome do arquivo da migration na lista;
- `docs/IMPORTADOR.md`, `docs/IMPORTACAO.md`, `docs/MODELO_DADOS.md`, `docs/PLANO_FASE1.md` e
  `docs/DIARIO_DE_BORDO.md` → identificadores.

### 8.3 O que criar

1. **pgTAP:** `serie_historica_bloco` recusa `'aplicacao_btg'` e aceita `'aplicacao_financeira'`
   (teste de contrato do vocabulário);
2. **pytest:** a carga histórica continua funcionando com o comando renomeado (o teste atual cobre o
   parser; falta cobrir o nome do subcomando);
3. **drift:** confirmar que a lista de grants não muda (a migration não cria objeto);
4. **idempotência:** reaplicar a migration duas vezes e comparar o snapshot do schema (o runner já
   faz isso);
5. **rótulo de origem (R6):** teste que lê uma amostra com o rótulo **real** (`APLICAÇÃO BTG`) — hoje o
   candidato só testa o rótulo sanitizado, e por isso o defeito não aparece na suíte.

Critério de aceite: `git grep -i <token>` = **0** no working tree, nas mensagens e em todos os blobs
do histórico; suítes verdes; build ok.

---

## 9. Complexidade

| Etapa | Esforço | Risco | Observação |
|---|---|---|---|
| Migration + teste pgTAP | Baixa (1–2 h) | Baixo | 1 constraint, 0 linhas |
| Renomear código (4 arquivos + 25 símbolos) | Média (3–4 h) | Baixo | `git mv` + imports |
| Renomear pastas fora do Git | Baixa (30 min) | Médio | fallback do caminho antigo |
| Docs (43 ocorrências) | Média (2 h) | Baixo | não reescrever a prosa histórica |
| Bateria completa | Média (2 h) | Baixo | pytest + vitest + pgTAP |
| Reescrita do histórico | **Alta (4–6 h + validação)** | **Alto** | 49 commits, 76 blobs, force push |

Total: **~1 dia de trabalho**, com o risco concentrado na reescrita (R1/R2).

---

## 10. Etapas futuras (proposta de sequência)

| Fase | Entrega | Critério de aceite |
|---|---|---|
| 11 | Backup: bundle + SHA-256 do candidato | bundle restaurado em diretório temporário, 49 commits |
| 12 | Migration do `CHECK` + teste pgTAP; aplicar no local | pgTAP verde; 0 linhas `aplicacao_btg` |
| 13 | Renomear arquivos/símbolos + docs; ajustar runner | `git grep -i` = 0 no working tree; pytest/vitest/build ok |
| 14 | Mover pastas de trabalho com fallback | carga histórica roda no caminho novo; dado local preservado |
| 15 | Reescrita do histórico na cópia + validação | mesma árvore (exceto token); grep vazio em 49 commits |
| 16 | Autorização + `force push --force-with-lease` | remoto com os SHAs novos; clone novo sem token |
| 17 | Publicação (Pages) e verificação final | site no ar; auditoria de 775 objetos sem token |

Cada fase para e aguarda autorização explícita. Nenhuma delas está autorizada por este relatório.

---

## 11. Classificação e ressalvas

**APROVADO COM RESSALVAS.**

O plano é tecnicamente seguro: não há objeto de banco a renomear, o único valor de `CHECK` não é
gravado por nenhum código e a migration é de uma linha. As ressalvas são:

1. **Reescrita histórica é destrutiva** (49/49 commits, 76 blobs) e exige autorização **separada**,
   com bundle e validação antes do `force push` (R1/R2).
2. **O remoto está 12 migrations atrás** (48 no HEAD contra 36 em `origin/main`, que para em
   `94569ae` de 14/11): a migration nova entra no lote pendente, não sozinha (R7).
3. **Renomear as pastas de trabalho** (`btg_historico`, `monitor_btg`) toca dado fora do Git; exige
   fallback para não perder o histórico local (R3).
4. **Bloqueio funcional no candidato (R6):** `ROTULO_BLOCO` foi trocado por `"APLICACAO BANCO EXEMPLO"`,
   mas o arquivo real traz `APLICAÇÃO BTG`; com o candidato a carga histórica não encontra o bloco. É dado
   de origem, não identificador — corrigir antes de publicar.
5. Renomear o **arquivo** da migration `20261117010000` não altera o banco (a identidade é o
   timestamp), mas quebra o runner se ele não for atualizado no mesmo commit (R5).

**O que este relatório não faz:** não renomeia, não cria migration, não executa SQL, não reescreve
histórico, não publica. Aguarda autorização para a FASE 11.
