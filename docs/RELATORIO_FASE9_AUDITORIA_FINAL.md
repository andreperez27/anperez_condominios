# Relatório FASE 9 — Auditoria independente final e novo candidato

**Projeto:** ANPEREZ Condomínios
**Data:** 18/11/2026
**Escopo:** auditoria integral e independente do histórico higienizado, preparação de um
novo candidato de publicação, execução da bateria pgTAP em ambiente local isolado e
emissão deste relatório.
**Status:** **APROVADO COM RESSALVAS** — o candidato está apto a receber autorização de
publicação. Nada foi publicado, enviado ou alterado fora das cópias locais de trabalho.

---

## 1. Resultado em uma linha

| Item | FASE 8 | FASE 9 |
|---|---|---|
| Commits | 47 | **49** |
| HEAD | `f9078e6b3956cbf409f5df02a736172bda878aeb` | **`3f6ac457b42e034c840e0222bce160e18bb447a3`** |
| Árvore do HEAD | `8899c5d1530cef188d062e0d6d6a8acce598cf91` | **`f92b74db8313421e8d6cd96bc215e2f254ae7592`** |
| Arquivos rastreados | 231 | **232** |
| Objetos no histórico | 719 | **775** (49 commits, 296 árvores, 430 blobs) |
| Valores reais em blobs/mensagens | zero | **zero** |
| Identidade do condomínio | zero | **zero** |
| Caminhos locais absolutos | presentes em docs | **mascarados em todo o histórico** |
| Teste pgTAP 24 | nunca executado | **6/6 aprovado** |
| Bateria pgTAP | não executada | **527 verificações, 0 falhas** |

---

## 2. Escopo e limites

### 2.1 O que foi executado

1. Cópia independente nova do candidato da FASE 8 (clone sem *hardlinks*, sem reutilizar
   mirror nem repositório de trabalho).
2. Correção do defeito real do teste `24_consistencia_fundos.test.sql`.
3. Máscara de caminhos locais absolutos em **todo** o histórico (14 documentos).
4. Sanitização e incorporação do relatório da FASE 8 ao candidato.
5. Auditoria integral nova: todos os blobs, mensagens, caminhos, autores, committers,
   metadados, refs, objetos alcançáveis e inalcançáveis.
6. Comparação por posição com o candidato da FASE 8 (conteúdo, parentesco, autores, datas).
7. Testes: Vitest, pytest, build do front, hash do logo e bateria pgTAP completa em
   ambiente local isolado.
8. Diagnóstico do nome do banco em identificadores minúsculos — **sem renomear nada**.

### 2.2 O que não foi feito

- Nenhum `push`, `--force`, `--force-with-lease` ou publicação de Pages.
- Nenhuma alteração em GitHub, Supabase remoto, banco de produção, migrations ou dados.
- Nenhum commit ou alteração no histórico do repositório de trabalho local.
- Nenhum backup excluído.
- Nenhum identificador renomeado (o diagnóstico da seção 9 é apenas diagnóstico).

---

## 3. Candidato

| Item | Valor |
|---|---|
| Diretório local | `%TEMP%\opencode\higienizacao\fase9_publicacao` |
| Branch | `main` (única ref) |
| `remote` configurado | **nenhum** |
| Commits | **49** |
| Arquivos rastreados | **232** |
| Blobs únicos | **430** |
| `git fsck` | sem erro |
| Objetos inalcançáveis | nenhum |
| Reflog | apenas os 2 commits novos desta fase |

**Commits novos (2):**

| SHA | Assunto | Efeito |
|---|---|---|
| `a456b54f30530f3b89ef30f0ab994f6f1d9117da` | teste: corrige a coluna do saldo final no teste 24 | 1 arquivo, 1 linha |
| `3f6ac457b42e034c840e0222bce160e18bb447a3` | docs: inclui o relatorio da fase 8 | 1 arquivo novo |

---

## 4. Método

1. `git clone --no-hardlinks` do candidato da FASE 8 para um diretório novo; `remote`
   removido; branch `main` única.
2. Correção do teste 24, confirmada contra a definição real da view no banco isolado.
3. `git filter-repo --replace-text` com 8 regras de máscara de caminho local, aplicado a
   **todos** os commits, seguido de `reflog expire --expire=now --all` e
   `gc --prune=now`; `.git/filter-repo` removido.
4. Sanitização do relatório da FASE 8 (SHAs do candidato → marcadores; hash do logo
   mantido por ser artefato público) e commit novo.
5. Auditoria por script sobre `rev-list --objects --all` (todos os objetos, não só o HEAD),
   com três conjuntos de valores: 320 regras da FASE 5, 120 valores monetários do mapa e
   111 valores mascarados manualmente na sanitização do histórico original, mais os 6
   valores bloqueantes da FASE 7.
6. Prova reversa: aplicar o mapa inverso das máscaras a cada blob alterado e comparar com
   o candidato da FASE 8, commit por commit.
7. Bateria pgTAP em contêiner PostgreSQL isolado, no fluxo oficial do *runner* do projeto.

---

## 5. Mudanças aplicadas

### 5.1 Defeito real no teste 24

O teste `C5` lia a coluna `saldo` de `public.v_saldos_fundos_competencia`, mas a view expõe
`saldo_final`. A consulta abortava com `ERROR: column "saldo" does not exist` antes de
qualquer asserção — o teste **nunca havia passado de C4**. Correção de uma única linha:

```sql
- (select saldo      from public.v_saldos_fundos_competencia ...
+ (select saldo_final from public.v_saldos_fundos_competencia ...
```

Resultado após a correção (fixture sintética):

```
ok 1 - C1 cada competencia: soma dos creditos dos fundos = creditos do SALDO FINAL
ok 2 - C2 cada competencia: soma dos debitos dos fundos = debitos do SALDO FINAL
ok 3 - C3 (2024-03) creditos do SALDO FINAL = 23650,00 (era 22560,00 — corrigido)
ok 4 - C4 (2024-03) debitos do SALDO FINAL = 21350,00 (era 20260,00 — corrigido)
ok 5 - C5 (2024-03) saldo final do SALDO FINAL permanece 81500,00
ok 6 - C6 a fixture fecha em todas as linhas do resumo (anterior + creditos - debitos = saldo)
```

Os valores 23.650,00 / 21.350,00 / 81.500,00 são a **fixture sintética** aprovada na
FASE 6, não valores do condomínio. A ausência de qualquer valor real no teste foi
reconferida.

Conteúdo executado = conteúdo do candidato (diferença apenas de fim de linha CRLF/LF;
SHA-256 normalizado do arquivo: `d7239776fdb7db5f0bf70b353a09d350914f9e1c8226df929b8e6d7a2c20fe4a`).

### 5.2 Máscara de caminhos locais absolutos

A FASE 8 havia zerado identidade e valores, mas os documentos ainda citavam caminhos
absolutos da máquina de desenvolvimento. Eles não revelam dado do condomínio, mas
revelam a estrutura local e o nome do projeto em disco. Foram mascarados em todo o
histórico:

| Categoria do original | Máscara | Ocorrências |
|---|---|---|
| raiz do repositório de trabalho | `<raiz do repositorio>` | 513 |
| pasta de backup do gate A | `<pasta de backup local>` | 220 |
| pasta local dos documentos reais | `<caminho local dos documentos>` | 35 |
| pasta de origem dos dados | `<pasta de origem dos dados>` | 32 |
| pasta de planos do agente | `<pasta de planos local>` | 19 |
| pasta de backups do agente | `<pasta de backups local>` | 15 |
| pasta de referência (projeto anterior) | `<pasta de referencia>` | 4 |
| raiz do perfil do usuário (residual) | `<usuario local>` | 3 |
| **Total** | | **841** |

Arquivos afetados: 14 (`AGENTS.md` e 13 em `docs/`). Nenhum arquivo de código, schema,
teste ou configuração foi tocado.

**Prova reversa:** aplicando o mapa inverso a cada blob alterado de cada um dos 47 commits
preservados, **0 divergências** em relação ao candidato da FASE 8. Ou seja, a única
diferença de conteúdo é a substituição das strings acima — nada mais mudou.

### 5.3 Relatório da FASE 8 incorporado

`docs/RELATORIO_FASE8_HIGIENIZACAO_MENSAGENS.md` (198 linhas) entrou no candidato após
sanitização:

- SHAs do candidato substituídos por `<sha-fase8>` / `<tree-fase8>`;
- caminhos locais já estavam como `<caminho local>`;
- hash do logo mantido (artefato público, inalterado);
- valores citados: apenas a fixture sintética;
- identidade: zero;
- nota de proveniência no topo do arquivo.

---

## 6. Auditoria integral do histórico

Base: **775 objetos** (49 commits, 296 árvores, 430 blobs), todos os commits, não só o HEAD.

### 6.1 Valores monetários

| Conjunto | Blobs | Mensagens |
|---|---|---|
| 320 regras da FASE 5 | 0 casamentos | 0 casamentos |
| 120 valores do mapa (fronteira de dígito) | 3 valores, 1 arquivo | 0 |
| 111 valores mascarados manualmente | 0 | 0 |
| 6 valores bloqueantes da FASE 7 | 0 | 0 |

As 3 coincidências são `1.200,00`, `5.000,00` e `8.500,00` em
`scripts/testes/gerar_amostras.py`, o **gerador** de massa sintética — valores sintéticos
por construção, já aceitos nas FASES 6 e 8. Nenhum documento, fixture, migration, código
de produção ou mensagem contém valor real.

### 6.2 Identidade e identificadores

| Padrão | Ocorrências |
|---|---|
| Nome real do condomínio e variantes | **0** |
| Pseudônimo antigo | **0** |
| CNPJ real | **0** |
| Cidade real | **0** |
| Refs de unidade/documento reais | **0** |
| E-mail pessoal (`gmail`, `hotmail`, `outlook`, ...) | **0** |
| Caminho local absoluto do desenvolvedor | **0** |
| Token JWT | **0** |
| Nome do banco em maiúsculas (`<banco>`) | **0** |
| Nome do banco em minúsculas em identificadores | ver seção 9 |

### 6.3 Caminhos

Nenhum caminho de arquivo ou diretório do histórico contém nome real, CNPJ, pseudônimo
antigo ou referência de unidade. Permanecem apenas os 4 caminhos com o token do banco
(seção 9).

### 6.4 Mensagens

49 mensagens auditadas: zero valores, zero SHAs antigos, zero caminhos locais, zero
identidade, zero `sha256` de documento.

### 6.5 Autores e committers

| Nome | E-mail | Ocorrências |
|---|---|---|
| `Andre Perez` | `andre@anperez.local` | 4 |
| `André Perez` | `andre@anperez.local` | 45 |

As duas variantes são **preexistentes** no histórico original e foram preservadas
deliberadamente (a reescrita não altera autoria). O e-mail é técnico, definido para o
projeto; não é e-mail pessoal de terceiro.

### 6.6 Refs, integridade e metadados

| Verificação | Resultado |
|---|---|
| Refs | somente `refs/heads/main` |
| `remote` | nenhum |
| `git fsck` | sem erro |
| Objetos inalcançáveis | nenhum |
| `.git/filter-repo` | removido |
| Loose objects | 4 (os objetos dos 2 commits novos) |
| Pacotes | 1, 771 objetos |
| Garbage | 0 |

### 6.7 Credenciais e arquivos bloqueados

| Verificação | Resultado |
|---|---|
| `.env`, `.env.local`, chave `service_role`, senha de role | ausentes |
| `.env.example` | presente, apenas variáveis vazias de exemplo |
| `*.xls`, `*.xlsx`, `*.pdf`, `*.csv` rastreados | **0** |
| Chaves privadas (`*.pem`, `*.key`, `*.p12`) | **0** |

---

## 7. Integridade e rastreabilidade

### 7.1 Comparação por posição (FASE 8 → FASE 9)

| Verificação | Resultado |
|---|---|
| Commits preservados por posição | **47/47** |
| Divergências de parentesco | **0** |
| Divergências de autor/data de autoria | **0** |
| Divergências de committer/data de commit | **0** |
| Ordem cronológica | não decrescente |
| Commits com arquivos diferentes | 47 (todos por máscara de caminho) |
| Arquivos diferentes fora dos 14 documentos | **0** |
| Commit novo de teste | 1 arquivo, 1 linha |
| Commit novo de docs | 1 arquivo |

### 7.2 Árvore do HEAD

| Item | Valor |
|---|---|
| Arquivos | 232 (231 + relatório da FASE 8) |
| Blobs alterados em relação à FASE 8, no HEAD | 6 documentos com caminho mascarado + 1 teste corrigido + 1 documento novo |
| Arquivos removidos | 0 |

### 7.3 Logo

| Item | Valor |
|---|---|
| Blob | `9de579e52aa13b7e0eb25d62e8f5d2c646b2a7a6` |
| SHA-256 do conteúdo | `a50894a8bba9f2d5391ff6139c922fc1d8efc620a5872b3c1e5e5c8fab9b8a81` |
| Tamanho | 1.678.452 bytes |
| Idêntico ao arquivo de `G:` | **sim** |
| Idêntico à FASE 8 | **sim** |

### 7.4 Mapeamento de commits

O mapa FASE 8 → FASE 9 (47 posições + 2 commits novos, com SHAs e assuntos) foi extraído
para arquivo **local**, fora do repositório, e não é publicado.

---

## 8. Testes executados

| Verificação | Resultado |
|---|---|
| Vitest (`npm test`) | **120 testes passando**; 1 suíte falhando (`tests/404.test.js`) |
| pytest (`pytest scripts`) | **91 passando, 1 ignorado** |
| Build (`npm run build`) | **OK** — 108 módulos, `dist/404.html` (1.199 bytes) |
| Verificação do front (`check:ambiente`) | **OK** (base, rotas, ausência de segredos) |
| pgTAP | **527 verificações, 0 falhas** |
| Hash do logo | inalterado |
| `git fsck` | sem erro |

### 8.1 Vitest

```
Test Files  1 failed | 11 passed (12)
     Tests  120 passed (120)
```

A única falha é **preexistente** e não é regressão: `tests/404.test.js` falha ao importar
`scripts/gerar-404.mjs` (`SyntaxError: Invalid or unexpected token`). Os dois arquivos têm
blobs idênticos aos do repositório de trabalho e aos da FASE 8.

### 8.2 pytest

```
91 passed, 1 skipped in 16.05s
```

Mesmo resultado da FASE 8. O ignorado é o teste que depende de ambiente externo.

### 8.3 Build

```
node scripts/verifica-front.mjs
   OK: base, basename, rotas e ausencia de segredos conferidos.
✓ 108 modules transformed.
404: dist/404.html gerado (1199 bytes, copia do index.html)
✓ built in 1.05s
```

### 8.4 pgTAP — ambiente isolado

**Ambiente:**

| Item | Valor |
|---|---|
| Contêiner | `fase9_db` |
| Imagem | `public.ecr.aws/supabase/postgres:17.11.0.018` |
| PostgreSQL | **17.11** (x86_64, gcc 15.2.0) |
| pgTAP | **1.3.3**, schema `extensions` |
| Porta | 55436 (mapeada; uso exclusivamente local) |
| Banco | `postgres` do contêiner isolado — **não** é o banco local de dados reais, nem produção |
| Migrations aplicadas | 48, em ordem |
| Objetos resultantes | 43 tabelas, 84 funções, 23 views em `public` |
| `track_functions` | `all` |
| Dados | `seed.sql` + fixtures de teste |
| Fluxo | o mesmo do runner do projeto: arquivo → `test_limpar_dados()` → fixtures → arquivo |

**Resultado por arquivo (451 asserções TAP):**

| Arquivo | ok | not ok |
|---|---|---|
| `01_leitor_tabela_detalhe` | 14 | 0 |
| `02_granularidade_limiar` | 11 | 0 |
| `03_isolamento_condominios` | 7 | 0 |
| `04_papeis_importador_anexos` | 15 | 0 |
| `06_matriz_views` | 55 | 0 |
| `07_matriz_funcoes` | 76 | 0 |
| `09_cobertura_fase1` | 17 | 0 |
| `10_integridade_tenant` | 15 | 0 |
| `11_janela_public` | 7 | 0 |
| `12_conciliacao_criterios` | 14 | 0 |
| `13_auditoria_hibrida` | 12 | 0 |
| `14_purga_acesso_log` | 8 | 0 |
| `15_privilegios_app_owner` | 11 | 0 |
| `16_estado_competencia` | 17 | 0 |
| `17_meus_condominios` | 8 | 0 |
| `18_conciliacao_leitura` | 11 | 0 |
| `19_tolerancia` | 12 | 0 |
| `20_inicializacao_visibilidade` | 17 | 0 |
| `21_saldos_caixa_local` | 45 | 0 |
| `22_aplicacoes_cobertura` | 48 | 0 |
| `23_envio_documentos` | 25 | 0 |
| `24_consistencia_fundos` | 6 | 0 |
| **Total** | **451** | **0** |

(`00_preparacao` é preparação de personas, sem asserções; `05` e `08` usam `NOTICE`/`raise`
e são contados separadamente abaixo.)

**`05_drift_grants`: 22 verificações, 0 falhas** — lista de grants de `authenticated`
igual à lista permitida (sem drift), `anon` sem privilégio em `public` e em
`storage.objects`/`storage.buckets`, nenhuma policy de storage exposta, `app_owner` sem
`CREATE` permanente, 12 triggers de trilha técnica, constraint canônica de duplicatas.

**`08_cobertura_funcoes`: 54 verificações, 0 falhas** — todas as 26 funções de produção com
caso de cobertura, caminho feliz e negação para cada uma, execução registrada em
`pg_stat_user_functions`, resíduos removidos.

**Total: 451 + 22 + 54 = 527 verificações, 0 falhas, 0 erros de execução** em 25 arquivos
(23 de asserção TAP + 2 de verificação por `NOTICE`).

**Limitações declaradas deste ambiente:**

1. Não foi usado `supabase test db`. O comando oficial sobe a stack completa e **zera o
   banco local**, que contém dados reais do condomínio. A bateria foi executada em
   contêiner descartável com os mesmos privilégios, migrations, seed e fluxo de fixtures.
2. Os schemas `auth` e `storage` foram restaurados a partir de **dump apenas de DDL** do
   ambiente local, com as 6 políticas de projeto removidas (elas são recriadas pelas
   migrations). Por isso `auth`/`storage` podem diferir do ambiente de plataforma em
   detalhes de ACL.
3. `postgres` foi promovido a superusuário **apenas dentro do contêiner isolado**, porque o
   restore não preserva o dono dos schemas de sistema. Isso não altera o resultado lógico
   dos testes, mas afasta o ambiente do `supabase test db` real.
4. `track_functions` foi ligado explicitamente (o runner do projeto também o liga); sem
   isso o teste 08 falha por ausência de registro, não por defeito de código.
5. Grants de `USAGE` em `auth`/`storage` precisaram ser concedidos para reproduzir o
   ambiente real (o restore usou `--no-privileges`).

Nenhuma dessas adaptações toca o banco local real, o Supabase remoto ou produção: o
contêiner é descartável e o volume é próprio (`supabase_db_fase9_pgtap`).

---

## 9. Diagnóstico: o nome do banco em identificadores minúsculos

**Pergunta:** o nome real do banco de origem aparece no repositório em identificadores
minúsculos (`<banco>`)? O que isso revela, o que depende dele e é possível renomear?

**Nada foi renomeado.** O diagnóstico abaixo é a base para uma decisão.

### 9.1 Onde aparece

| Categoria | Quantidade | Detalhe |
|---|---|---|
| Ocorrências no conteúdo do HEAD | 109 | 19 arquivos |
| Caminhos de arquivo no HEAD | 4 | `scripts/importador/historico_<banco>.py`, `scripts/monitor_<banco>.py`, `scripts/testes/test_historico_<banco>.py`, `supabase/migrations/20261117010000_fase0_<banco>_historico_saldo_repetido.sql` |
| Arquivos tocados em algum commit | 19 | 556 pares commit/arquivo ao longo dos 49 commits |
| Ocorrências em blobs únicos de todo o histórico (palavra isolada) | 54 | distribuídas em código, docs, testes e migrations |
| Objetos do banco com o token no nome | **0** | checadas colunas, tabelas, views, funções, policies, índices, constraints e tipos |

Distribuição no HEAD por pasta: `scripts/` 60, `docs/` 43, `supabase/` 4, `front/` 2.

> **Nota sobre este relatorio:** o token do banco foi substituido por `<banco>` nas formas
> citadas, para nao introduzir nos documentos versionados um identificador que o proprio
> diagnostico recomenda remover. As contagens e os nomes de arquivo com o token exato
> estao na evidencia local, fora do repositorio.

### 9.2 Formas encontradas

`posicao<banco>historica` (24), `aplicacao_<banco>` (12), `linha_repetida_<banco>` (8), `monitor_<banco>` (8),
`carga_<banco>_historico` (7), `monitor_<banco>.py` (7), `<banco>_historico` (6),
`monitor_<banco>_investimentos.xlsx` (5), `monitor_<banco>_dados.json` (5),
`auditoria_<banco>_historico.csv` (3), `carga_<banco>_historico.json` (3), `historico_<banco>.py` (2),
`seed_<banco>_historico.csv` (2), `test_historico_<banco>.py` (2), e variantes pontuais.

### 9.3 Dependências reais

| Dependência | Onde | Efeito de renomear |
|---|---|---|
| `serie_historica_bloco` (CHECK) aceita o valor `'aplicacao_<banco>'` | migration `20261111001100_fase0_serie_historica.sql` | exige **nova migration** para trocar o valor e migrar linhas existentes |
| Nome do arquivo da migration `..._fase0_<banco>_historico_saldo_repetido.sql` | histórico + `supabase/tests/run_tests.ps1` | renomear muda blobs do histórico e o script de testes |
| Módulo `scripts.importador.historico_<banco>` | importador, CLI, testes, docs | renomear arquivo, imports, testes e comandos documentados |
| `scripts/monitor_<banco>.py` | operação, docs | renomear arquivo e comandos |
| `posicao<banco>historica`, `linha_repetida_<banco>`, `carga_<banco>_historico` | código, fixtures, testes | renomear identificadores internos e fixtures |
| Nomes de arquivos de entrada (`monitor_<banco>_investimentos.xlsx`, `monitor_<banco>_dados.json`, `seed_<banco>_historico.csv`) | docs, fixtures, `.gitignore` | exige alinhamento com os arquivos reais de origem |
| `front/tests/painel.test.js` e `front/src/lib/painel.js` | comentário e fixture com `bloco: 'aplicacao_<banco>'` | acompanha o valor do CHECK |

### 9.4 Risco

- **Não é identidade do condomínio.** O token não contém nome, CNPJ, endereço nem unidade.
- **Revela a instituição financeira** que custodia a aplicação do condomínio. Combinado com
  o nome do projeto e com a existência de uma conta de investimento, permite inferir onde
  os recursos estão aplicados — informação financeira sensível, ainda que indireta.
- **Não é valor, saldo nem ocorrência.** Nenhum dado contábil é exposto.
- Já estava presente no histórico original e foi mantido conscientemente na FASE 5
  (decisão registrada).

### 9.5 Viabilidade de renomear

Tecnicamente viável, mas **não é uma máscara de texto**: exige

1. uma migration nova para o valor do CHECK (e conversão das linhas existentes);
2. renomear 4 caminhos e ajustar imports/testes/comandos;
3. renomear identificadores internos e fixtures;
4. reescrever os blobs históricos desses arquivos;
5. atualizar a documentação e o `.gitignore`;
6. reexecutar a bateria pgTAP e a suíte Python.

É uma mudança de schema + código + testes, incompatível com o escopo desta fase (nenhuma
migration foi autorizada) e com risco de regressão. **Recomendação:** decidir
explicitamente entre (a) publicar com a ressalva registrada, ou (b) autorizar uma fase
própria de renomeação, com migration e bateria completa.

---

## 10. Backups e preservação

| Item | Valor |
|---|---|
| Backup do histórico original | `%USERPROFILE%\.opencode\backups\anperez_condominios-B2-20261117-165839\repo_bundle.bundle` |
| SHA-256 do bundle | `768A64D1854904D93EA1DE2F25F982FAF0AA0E2DF0ACD28C845E3DB64E985423` |
| `git bundle verify` | íntegro ("complete history") |
| Candidato da FASE 7 | `c4f7f356fa7734da5bc7b039843e4f8a2ba4e0aa` — intacto |
| Candidato da FASE 8 | `f9078e6b3956cbf409f5df02a736172bda878aeb` — intacto |
| Candidato da FASE 9 | `3f6ac457b42e034c840e0222bce160e18bb447a3` — novo |

Nenhum backup foi movido ou apagado. O repositório de trabalho `G:` permanece em
`dbb4343`, sem commit novo.

---

## 11. Ressalvas

1. **Nome do banco em identificadores** (seção 9) — herdado, não é identidade do
   condomínio, mas revela a instituição financeira. Decisão pendente do usuário.
2. **Bateria pgTAP em ambiente adaptado** — executada em contêiner isolado, não via
   `supabase test db`, porque o comando oficial zera o banco local com dados reais.
   Resultado lógico completo, ambiente declaradamente diferente (seção 8.4).
3. **`tests/404.test.js`** continua falhando por erro de parsing preexistente;
   blobs idênticos ao original, sem regressão.
4. **Valores sintéticos do gerador** coincidem com entradas do mapa; são sintéticos por
   construção.
5. **Diário do candidato** termina na Etapa 3 do plano de higienização (FASE 5). O diário
   local de `G:` está mais atualizado que o do candidato; a divergência é anterior a esta
   fase e não foi alterada.
6. **Autoria** mantém as duas variantes do nome (`Andre`/`André`) e o e-mail técnico
   `andre@anperez.local`, ambos preexistentes.
7. **Commits antigos publicados**: quando a publicação ocorrer, os 5 commits já públicos
   continuarão acessíveis por SHA em caches, forks e zips do GitHub por tempo
   indeterminado. O force push não os apaga imediatamente.

---

## 12. Conclusão

**Classificação: APROVADO COM RESSALVAS.**

- O candidato da FASE 9 está tecnicamente pronto: 49 commits, árvore íntegra, parentesco e
  autoria preservados, zero valor real, zero identidade, zero caminho local, zero
  credencial.
- O defeito real do teste 24 foi encontrado e corrigido; a bateria completa passa com
  **527 verificações e nenhuma falha** em ambiente local isolado.
- Front, Python e build passam; a única falha de teste é preexistente e documentada.
- As ressalvas são herdadas (nome do banco), de ambiente (pgTAP adaptado) ou preexistentes
  (teste 404). Nenhuma foi introduzida nesta fase.
- A publicação continua **não autorizada**: depende de decisão explícita do usuário,
  inclusive sobre a ressalva do item 11.1.

---

## 13. Próximo passo

Aguardar a avaliação deste relatório. Se aprovado, a publicação exigirá
`--force-with-lease` sobre a `main` pública (5 commits, sem proteção, sem tags), após
backup e reconferência dos SHAs. Nenhuma ação será executada sem autorização explícita.
