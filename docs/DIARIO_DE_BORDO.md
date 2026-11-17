# Diário de bordo — ANPEREZ CONDOMÍNIOS

Registro cronológico das decisões, descobertas e perguntas em aberto do projeto.
Cada entrada registra: o que foi feito, o que foi decidido e o que ficou pendente.

**Nota de sigilo (desde 17/11/2026):** este arquivo é publicado no GitHub Pages.
Valores reais do condomínio NÃO são citados aqui — aparecem mascarados
(`XX.XXX,XX`) ou como referência a `dados_trabalho\` (fora do Git). O fixture
sintético (1.030,00 / 1.080,00 / 2.803,00) pode aparecer com o valor real.

---

## 2026-11-11 — Etapa 0: reconhecimento e investigação (Fase 0 + parte contábil)

### O que foi feito

**Leitura integral da pasta antiga** `~\Desktop\condominio`, em modo somente leitura. Nada foi alterado, movido ou apagado lá dentro — nenhuma escrita, nenhuma renomeação, nenhum arquivo deletado. A verificação de integridade (hashes MD5 comparados entre as pastas duplicadas) também foi apenas de leitura.

Inventário completo: 586 arquivos, ~189 MB, incluindo o repositório Git do app anterior e caches `__pycache__`.

**Arquivos abertos e analisados** (amostragem estruturada, não leitura de tudo byte a byte):
- Os 18 extratos `.xls` de `data\renamed\` — os 3 layouts diferentes identificados, cabeçalho, bloco RESUMO, contagem de linhas
- Os 12 extratos `.xls` de `Extratos_gestao_01\` (2023-07 a 2024-06)
- `extrato_2025-01.xlsx`
- As 4 versões distintas da planilha-resumo (`planilha-resumo.xlsx` na raiz, `data\renamed\planilha_resumo.xlsx`, `data\raw\...`, `planilha-resumo-antiga.xlsx` na raiz) — 78 blocos mensais
- 3 balancetes em PDF (2025-01, 2025-07, 2026-04) e `extrato_conta_2026-04.pdf` e `caixa_local.pdf`
- `config\mapa_contas.yaml`, `config\unidades.yaml`, `config\faturas_concessionaria.csv`
- Todo o código de `src\` (parsers, services, exporters) e os 3 arquivos de teste
- Os 38 CSVs de `output\` e `data\`
- As 15 planilhas de apoio de `Planilhas\` (estrutura de abas e cabeçalhos)
- `README.md`, `AGENTS.md`, `.gitignore`, `requirements.txt`, histórico Git do app anterior

**Verificações por reexecução** (não só leitura de arquivo): rodei o parser de extrato real sobre 4 arquivos (2023-07, 2025-01, 2025-07, 2026-10) e os parsers de PDF sobre 3 documentos para confirmar o comportamento real. Também reprocessei extratos e balancetes para reconciliar os totais.

**Documentos produzidos:**
- `docs/INVENTARIO_DADOS.md` — inventário completo com período, formato e tamanho de cada item, e a estrutura detalhada de cada planilha/PDF
- `docs/QUALIDADE_DADOS.md` — relatório de inconsistências (apenas relato, sem correção)

### Descobertas que mudam o desenho do projeto

1. **Os totais do extrato e do balancete batem exatamente** nas 18 competências comparáveis (R$ 0,00 de diferença em créditos e débitos). O relatório antigo marcava 14 meses como `DIVERGENTE` porque comparava a linha `CONTA CONDOMINIO` do balancete contra o total de todos os créditos do extrato, sem eliminar as transferências entre os próprios fundos do condomínio. **A divergência é artefato de cálculo, não erro da administradora.** Isso muda a prioridade: o problema central não é "conferir se os números batem", e sim "classificar corretamente e eliminar dupla contagem de transferências internas".

2. **O parser atual lê errado os extratos de 2023-07 a 2024-06** (12 arquivos, ~7.000 lançamentos): data vira histórico, crédito vira débito, unidade não é extraída. Confirmei executando o parser. Esses dados nunca entraram no consolidado (que começa em 2025-05), o que escondia o problema.

3. **Existem 3 layouts diferentes de extrato bancário** no mesmo conjunto de arquivos, e um 4º arquivo em `.xlsx` que o pipeline não lê (`extrato_2025-01.xlsx`, janeiro/2025). Um importador novo precisa ser guiado por layout detectado, não por tentativa-e-erro.

4. **Rastreabilidade se perde na consolidação**: `lancamentos_normalizados.csv` guarda `arquivo_origem` + `linha_origem`; `extrato_consolidado.csv` guarda só o nome do arquivo. Auditoria exige a linha de origem.

5. **O mesmo código de conta aparece com nomes diferentes** (MULTAS em 5 códigos, CONDOMINOS EM ATRASO em 5 fundos, CONSUMO DE AGUA como receita e como despesa) e **as três fontes têm taxonomias diferentes** (extrato: 94 códigos; planilha-resumo: 8 rubricas; balancete: rótulos próprios). Daí a necessidade de uma tabela de rubricas com aliases por fonte.

6. **O prefixo do código de conta já identifica o fundo** (1xxxx = CONTA CONDOMÍNIO, 2xxxx = BENFEITORIAS, 3xxxx = FUNDO DE RESERVA, 15xxx = PINTURA, 19xxx = SALÃO). Modelar isso como atributo do lançamento resolve boa parte do problema da dupla contagem.

7. **Não há banco de dados** em lugar nenhum da pasta antiga. Todo o "esquema" está em dataclasses Python + um YAML de rubricas.

8. **Não há nomes de moradores em nenhum arquivo contábil** — as unidades são identificadas só por número (11 a 184). O dado sensível é a associação unidade ↔ situação financeira (inadimplência, consumo, valor pago). Isso é o que a LGPD protege aqui.

9. **Um PDF está criptografado** (`documento_criptografado.pdf`, AES) e um arquivo do `log_renomeacao.csv` tem 43 linhas todas com status `IGNORADO` (o dedup por MD5 está barrando arquivos re-exportados).

### Decisões do usuário (11/11/2026) — primeira rodada

| # | Pergunta | Decisão |
|---|---|---|
| D7 | Escopo temporal da importação (Q1) | **Só 2025-05 em diante** — 18 competências, 11.439 lançamentos. A lacuna de 2024-07 a 2025-04 fica registrada como pendência para uma fase futura; o leitor do layout de 5 colunas sem "Descrição Conta" não será reescrito agora |
| D8 | Transferências entre fundos (Q2) | **Campo "fundo" no lançamento + marcação "interno"**. O consolidado soma por fundo e nunca duplica. É o que explica as diferenças que o app antigo reportava como divergência |
| D9 | Unidade no modelo (Q3) | **Entidade `unidades`**, com chave (condomínio, número, andar, posição, ativa), referenciada pelo lançamento |
| D10 | Visão do leitor / LGPD | **Somente agregados por condomínio e por fundo para o leitor** nesta primeira versão. O RLS deve ser escrito de forma que **liberar o nominal por unidade no futuro seja só uma mudança de política, sem alteração de schema**. O auditor (o próprio usuário) continua vendo tudo |

---

## 2026-11-11 — Etapa 1: itens 3 a 6 (modelo, segurança, importação, repositório)

### O que foi feito

Continued **em modo de planejamento**. Nenhum repositório, projeto Supabase, migration, script ou código de aplicação foi criado. A pasta antiga continua intocada. Os quatro documentos foram escritos a partir do que a Etapa 0 apurou, sem nenhuma nova leitura de dados.

**Documentos produzidos:**
- `docs/MODELO_DADOS.md` — 22 seções: esquema completo com campos, chaves, enums, índices, views, funções e o mapeamento da base antiga para o modelo novo
- `docs/SEGURANCA_RLS.md` — papéis, matriz de privilégios, as duas variantes de RLS para comparação, checklist de função privilegiada, tratamento LGPD e dos anexos
- `docs/IMPORTACAO.md` — o fluxo de 7 etapas, os parsers por layout, a verificação de fechamento, a RPC atômica de aprovação e o inventário do que exige tratamento manual
- `docs/ESTRUTURA_REPO.md` — árvore de pastas completa, `.gitignore`, convenção de migrations, ordem de criação em 13 passos
- `docs/DIARIO_DE_BORDO.md` — esta entrada

### Decisões do usuário (11/11/2026) — segunda rodada

| # | Assunto | Decisão |
|---|---|---|
| D11 | Competências sem balancete ou sem caixa local | Modelar como **"sem fonte"**, uma lacuna sinalizada que aparece como **pendência no painel** — nunca como mês vazio. Cada competência tem **status por fonte**: `sem_fonte` → `importado` → `conciliado` → `fechado` |
| D12 | `documento_criptografado.pdf` (criptografado) | **Fica fora por enquanto.** Registrar como **pendência de obter uma cópia sem senha** |
| D13 | Validações manuais e despesas "a esclarecer" | **Não são detalhe de dados.** Modelar uma **tabela de pendências/achados** com origem, lançamento ligado, status e anotação — porque é o núcleo da auditoria |
| D14 | Fundo | **Entidade própria**, com o prefixo do código de conta — não texto solto no lançamento |
| D15 | Transferências internas | Continuam **visíveis**: as duas pontas ligadas por identificador de grupo, lista própria (`transferencias_internas`), e a marcação "interno" **passa pela conferência antes de valer**. Regra de ouro: **classificação errada não pode esconder dinheiro real do consolidado** |
| D16 | Rubricas | **Aliases por fonte** (extrato / planilha-resumo / balancete). Classificação de cada lançamento com estado **`sugerida` ou `confirmada`** |
| D17 | Duplicatas | **Não descartar automaticamente.** Dois pagamentos iguais no mesmo dia podem ser legítimos → sinalizar como **candidatas** e deixar para o usuário decidir |
| D18 | Rastreabilidade | Todo lançamento guarda **arquivo de origem, hash, aba ou página e linha** — sem exceção |
| D19 | Importador | **Guiado por detecção de layout** (3 layouts de extrato, balancete PDF, caixa local PDF com comprovantes escaneados como anexos), com **área de conferência antes de gravar**. **Idempotente** |
| D20 | Conciliação | Extrato × balancete calculada **por fundo e por competência**, corrigindo a lógica que gerou os falsos "divergente" |
| D21 | Planilha-resumo (2020–2026, 78 meses) | **Avaliar importar como série histórica agregada em tabela separada**, sem lançamentos — para termos tendência de longo prazo mesmo com o extrato só a partir de 2025-05 |

### Decisões de modelagem que eu tomei (para revisar)

| # | Decisão | Alternativa descartada |
|---|---|---|
| D22 | `v_resultado_bruto` (soma tudo) é o **padrão**; `v_resultado_liquido` (desconta transferências **confirmadas**) é a derivada | Consolidado único já l?quido — com ele, erro de classificação esconderia dinheiro |
| D23 | `chave_natural` inclui **documento + tipo + valor**, não só data+valor | Chave por data+valor fundiria dois pagamentos legítimos iguais |
| D24 | Classificação por lançamento (`lancamento_rubrica`), não só por código de conta | O caso Fornecedor Exemplo mostra a mesma conta (1647) com naturezas diferentes |
| D25 | Série da planilha-resumo em **tabela própria** (`serie_historica_resumo`), sem virar lançamento | Lançamento sintético por mês — não há documento nem linha por trás |
| D26 | `unidade.numero` como **texto** (o extrato usa `UN.000033`, a planilha `000013`) | Integer — perderia o zero à esquerda original |
| D27 | Importador com role próprio (`app_importador`), **sem `SELECT` em `lancamentos`** | Usar `service_role_key` — daria poder de escrita em produção ao script |
| D28 | Garantia de "leitor só vê agregado" vem da **revogação de privilégio**, não do RLS | Só policy de RLS — o RLS filtra linha, não calcula agregado; e o privilégio padrão do Supabase deixaria o vazamento virar metadado |

### Correções de 11/11/2026 (antes da aprovação final)

Você pediu 10 correções nos documentos de modelo e segurança. Todas foram aplicadas; `SEGURANCA_RLS.md` foi reescrito por inteiro e `MODELO_DADOS.md` teve as seções afetadas reescritas.

| # | Pedido | Como foi resolvido |
|---|---|---|
| C1 | Como cada usuário Supabase assume o papel de aplicação | **Fluxo padrão**: o login emite JWT com `role: authenticated`; o papel de negócio vem de `membros`, consultado em tempo de consulta por helpers `SECURITY DEFINER`. **Descoberta crucial**: no fluxo padrão **não existe `GRANT` separado para o leitor** — leitor e auditor são o mesmo role. Por isso a garantê foi reestruturada: `authenticated` **não tem `GRANT` de tabela alguma** em detalhe, e a diferença7ão leitor × auditor acontece **dentro** das views e funções. Matriz completa de REVOKE/GRANT em SEGURANCA_RLS §3.2 |
| C2 | Papel sempre avaliado por condomínio | `fn_papeis_do_usuario(p_condominio_id uuid)` substitui a versão global; `fn_e_membro(p_condominio_id, p_papel)` é o atalho booleano usado nas policies. Todas as policies, funções e views foram reescritas para testar o papel contra o **condomínio da própria linha**. Um síndico com papéis em dois condomínios tem visibilidade independente em cada um |
| C3 | FORÇE ROW LEVEL SECURITY × `app_owner` | **Resolvido explicitamente**: `app_owner` recebe `BYPASSRLS` (explícito, não herdado do default), as tabelas usam `FORCE ROW LEVEL SECURITY`, e o **filtro de tenant é manual e obrigatório** em cada função e view de `app_owner`. Documentado por que as outras três alternativas não funcionam — em especial que FORCE sem BYPASSRLS faria a view agregada herdar o filtro e o leitor veria zero agregados. Alternativa mais defensiva (tabela de resumo materializada) registrada como plano B |
| C4 | `fn_resumo` reescrito | Reescrito em plpgsql válido, com granularidade vinda de `config_visibilidade` (por condomínio e papel) e **sem checagem fixa de papel no código**. Honra o parâmetro `p_granularidade`, valida contra `granularidade_ordem` (fundo &lt; rubrica &lt; unidade), e aplica o **limiar mínimo de agregação** (padrão 5, configurável por condomínio e papel) **somente** a agregações apoiadas em dado ligado a unidade. Linhas suprimidas voltam com `suprimido = true` e valores `NULL` (não R$ 0,00, que pareceria "não houve gasto") |
| C5 | Número da ocorrência na `chave_natural` | `chave_natural = sha256(tupla_semantica + '#' + numero_ocorrencia)`, com o número da ocorrência calculado **durante o parse**, varrendo o arquivo em ordem. Agora as duas linhas idênticas do arquivo (unidade 42 em 2025-09) têm chaves **diferentes** e as duas entram — e são marcadas como candidatas. A idempotência na reimportação permanece, porque a occurrence é determinística. Critério de duplicata renomeado para `mesma_tupla_no_arquivo` |
| C6 | Fonte única de verdade do estado da transferência | Removidas as colunas `eh_transferencia_interna` e `status_transferencia` do `lancamentos`. O estado vive **só** em `transferencias_internas.status`. O enum perdeu o valor `nao_aplicavel` (lançamento sem transferência simplesmente não tem `grupo_transferencia_id`). Toda consulta usa a mesma expressão |
| C7 | Anexos bloqueados por padrão, liberação por anexo | `anexos.liberado_para_leitor` + `liberado_em` + `liberado_por`. A policy de storage agora consulta `fn_anexo_acessivel(name)`, que dá acesso pleno a auditor/síndico/conselho e ao leitor **somente** o anexo individualmente liberado. `fn_liberar_anexo_para_leitor` é a única via de mudança, e a liberação é auditada |
| C8 | Síndico comenta e contesta; `acesso_log` de todas as escritas e leituras do leitor | Nova entidade `contestacoes` (com `status` `aberta`/`em_analise`/`acolhida`/`rejeitada`), `fn_contestar_lancamento` e `fn_responder_contestacao`. O síndico **não** classifica — `fn_classificar_lancamento` é exclusiva do auditor. `acesso_log` gravado por **trigger genérico em toda escrita** e pela própria `fn_resumo` em toda leitura agregada. **Limite honesto registrado**: não existe trigger de `SELECT` no Postgres, então a leitura *nominal do auditor* depende de `pgaudit` — pendência em aberto |
| C9 | Bateria de testes de segurança | **40 cenários (T01–T40)** em SEGURANCA_RLS §11, com 5 personas (`leitor_cond_a`, `auditor_cond_a`, `leitor_cond_b`, `sindico_cond_a`, `app_importador`). Cobrem: `SELECT` direto em tabela de detalhe, `count(*)`, `INSERT`/`UPDATE` direto, chamada de função sem permissão, granularidade não permitida, leitura de agregados de outro condomínio, `v_lancamentos` com papel insuficiente, importador tentando escrever em `lancamentos`, storage com anexo não liberado e liberado, bruto vs líquido, e o limiar de agregação. Regra do CI: falha de qualquer cenário quebra o build |
| C10 | Revisão de redação e coluna duplicada | Corrigidos: coluna `creditos` duplicada no SQL da §1.3, `tomo_movimento` (digitado errado) no `fn_resumo`, `Privilégioio`, `a juicy`, `have`, `decisively`, `2transferências`, `doano`, `deundy`, `mais_objects`, `the aggregated`, `recebenaturezas` e a palavra truncada na §8.3. Verificação automática de caracteres estranhos em todos os `.md` |

**Também ajustados:** `IMPORTACAO.md` (etapa 3 e 4 do fluxo, seção 5.3 reescrita com a tabela de ocorrência, idempotência) e `ESTRUTURA_REPO.md` (migrations 10, 12 e 14 atualizadas; §5.4 com a bateria de 40 cenários).

### Novas decisões de modelagem (para revisar)

| # | Decisão | Alternativa descartada |
|---|---|---|
| D29 | `authenticated` **não tem `GRANT`** em nenhuma tabela de detalhe; toda leitura passa por view ou função | Manter `GRANT SELECT` e deixar o RLS filtrar (o leitor veria zero linhas, mas manteria o privilégio e a proteção passaria a depender de cada policy estar correta) |
| D30 | `app_owner` com `BYPASSRLS` **explícito** + `FORCE RLS` nas tabelas + filtro de tenant manual | Depender do default "owner ignora RLS" (frágil: um `ALTER TABLE ... OWNER TO postgres` muda o comportamento) |
| D31 | A liberação do nominal continua sendo **um UPDATE** em `config_visibilidade`, agora por condomínio e papel | Fixar o papel no código da função (exigiria alterar código para cada condomínio) |
| D32 | Limiar mínimo de agregado??o como **coluna de `config_visibilidade`**, suprimindo valores e sinalizando com `suprimido` | Não aplicar limiar (risco de célula pequena) ou suprimir a linha inteira (o front não saberia que houve dado) |
| D33 | `contestacoes` como entidade própria, e não como anotação dentro da pendência | Anexar a contestação à pendência (o síndico contesta um **lançamento**, não uma pendência; e a resposta do auditor precisa de estado próprio) |
| D34 | Número da ocorrência entra na `chave_natural` e **não** num campo separado | Campo `numero_ocorrencia` sem entrar na chave — aí o `unique` continuaria descartando a 2â linha idêntica em sil?ncio |

### Recomendações que precisam da sua escolha

1. **RLS — escolha entre as duas variantes** (SEGURANCA_RLS §4 e §5):
   - **🅰 Variante A (recomendada):** função agregadora `SECURITY DEFINER` que verifica o papel **no condomínio pedido** e a granularidade **na configuração**. Liberar o nominal no futuro = **UPDATE de 1 linha** em `config_visibilidade`.
   - **🅱 Variante B:** views agregadas com `security_barrier` + `GRANT` por view. Liberar o nominal = criar 1 view e dar `GRANT`.
   - Minha proposta final: **A como espinha dorsal + as views simples do B para os relatórios fixos**.
2. **Caminho do Anperez Money** — para casar nomes de roles, helpers, formato das policies e convenção de RPC com o que você já usa. Não fui procurar sozinho.
3. **Limiar mínimo de agregação**: o padrão 5 está bom, ou prefere 3 ou 10?
4. **`acesso_log`**: retenção de 1 ano, 5 anos, ou o prazo do condomínio?
5. **`pgaudit`** está disponível no seu plano do Supabase? Sem ele, a leitura nominal do auditor não fica no `acesso_log` (as escritas e as leituras do leitor ficam).
6. **Anexos em lote**: liberação por anexo (proposta) ou por competência?
7. **Síndico**: pode comentar/contestar (implementado). Pode **anexar** documento ao contest? (não implementado).

### Estado atual

### Estado atual

- Etapas 0 e 1 concluídas, com revisão pré-aprovação: **6 documentos de projeto** em `docs\`.
- **Nada foi criado** em `G:\Anperez_Condominios` além da pasta `docs\` — sem repositório, sem Supabase, sem migrations, sem código.
- Aguardando aprovação final para começar a criação (sequência de 13 passos em `ESTRUTURA_REPO.md` §8).

---

## 2026-11-12 — Etapa 2: Build dos passos 1 a 3 (repositório, ambiente, migrations)

### O que foi feito

**Passo 1 — Repositório.**
- `git init` em `G:\Anperez_Condominios`, branch `main`.
- `.gitignore` com **negativa global de formato de dado** (`*.xls`, `*.xlsx`, `*.pdf`, `*.csv`) + exceção explícita para `docs/`, `supabase/migrations/`, `supabase/tests/` e `supabase/seed.sql`; chaves (`.env*`, `*.pem`, `*service_role*`); `dados_origem/` e `dados_trabalho/`; caches de Python e Node.
- `README.md` e `AGENTS.md` com as convenções do projeto e as armadilhas do Supabase descobertas na implementação.
- `front/public/logo.png` movido da raiz para a estrutura do front.

**Passo 2 — Ambiente Supabase local.**
- Docker Desktop + Supabase CLI 2.107.0, PostgreSQL 17.6, container `supabase_db_anperez_condominios`.
- `supabase/config.toml` com `project_id = "anperez_condominios"` (identificador **local**; o projeto remoto é `aejuoiwxzzsxmhhizwau`).
- `supabase/bootstrap/00-zerar_privilegios_padrao.sql` — roda como `supabase_admin` porque é o único papel que pode zerar os *default privileges* do schema `auth` e do `supabase_admin`.
- `supabase/bootstrap/reset_local.ps1` — orquestra: espera o banco → zera privilégios → instala `pgtap`/`pgcrypto` → carrega o seed.
- `supabase/seed.sql` — **só configuração fictícia**: 1 condomínio, 7 fundos, 31 rubricas, 55 aliases, 19 contas de origem, 72 unidades, 4 políticas de visibilidade, retenção de 12 meses. **Zero dado real.**

**Passo 3 — Migrations base com papéis e RLS.**
- **16 migrations**, aplicadas do zero com `supabase db reset` sem erro.
- 35 tabelas, 14 views agregadas, 38 funções, 53 policies de RLS, 26 enums, 2 roles de aplicação.
- Bateria de segurança com **53 testes (T01–T46)**, todos verdes.

### O teste pedido no passo 1: BYPASSRLS funciona

> "Teste logo no passo 1 se o Supabase permite criar o role `app_owner` com BYPASSRLS."

**Resposta: SIM.** Verificado em 11/11/2026 no ambiente local:

```sql
create role app_owner nologin bypassrls;
-- CREATE ROLE
select rolname, rolbypassrls, rolcanlogin from pg_roles where rolname = 'app_owner';
--  app_owner | t | f
```

O plano B (usar o `postgres` como dono) **não foi necessário**. O `app_owner` foi criado na migration `00200` e é o owner de todas as funções e views privilegiadas.

⚠️ **A consequência dessa escolha é central:** com `BYPASSRLS`, o `app_owner` **ignora** as policies. O filtro de tenant dentro de cada função e view **não é redundante** — é a única proteção. Por isso `fn_papeis_do_usuario(p_condominio_id)`, `fn_e_membro(p_condominio_id, p_papel)` e `fn_condominios_do_usuario()` existem e são usados em todas as policies e funções.

### Os dois ajustes pedidos antes de gerar as migrations

**Ajuste 1 — revogação de privilégios para objetos futuros.** ✅ Implementado, com uma descoberta: os *default privileges* que importam são os do `supabase_admin` (o `postgres` não é superuser no Supabase local, e `postgres` não pode alterar os dele — `permission denied to change default privileges`). A revogação ficou no **bootstrap**, executado como `supabase_admin`, cobrindo tabelas, funções e sequências.

**Ajuste 2 — teste de drift de grants.** ✅ Implementado em `supabase/tests/05_drift_grants.test.sql` (T41–T46): lista os grants reais de `authenticated` e `anon` e compara com a **lista permitida**; falha o build se houver diferença. Também verifica que `anon` não tem nenhum privilégio, que nenhuma função `SECURITY DEFINER` é executável por `anon`, e que nenhum *default privilege* concede acesso.

### Decisões do usuário aplicadas

| # | Decisão | Como ficou |
|---|---|---|
| D35 | RLS: combinação **A + B** | Função agregadora `fn_resumo` (granularidade pela configuração) **+** views agregadas para os relatórios fixos. O leitor não tem `SELECT` em tabela de detalhe alguma |
| D36 | Limiar padrão **5**, configurável | `config_visibilidade.limiar_minimo_unidades`, por condomínio e por papel. Auditor = 0 (não precisa de proteção de célula); leitor = 5 |
| D37 | `acesso_log` com **retenção configurável, começando em 12 meses** | `config_retencao_acesso.meses_retencao` + `fn_purgar_acesso_log` |
| D38 | Anexos liberados **um a um** | `anexos.liberado_para_leitor` + `fn_liberar_anexo_para_leitor` (só auditor) + `fn_anexo_acessivel` (consultada pela policy de storage) |
| D39 | **Sem anexo em contestação** por enquanto | `contestacoes` aponta para lançamento/pendência/documento, sem anexo |
| D40 | O Anperez Condomínios tem **projeto Supabase próprio** (`aejuoiwxzzsxmhhizwau`) | O Anperez Money (`hcajvnvivngggikmxlbx`) **não foi tocado**: nenhuma migration, nenhuma tabela, nenhuma credencial copiada. Só a leitura de migrations, helpers e convenção de RPC, em modo leitura |

### Descobertas técnicas (o que a implementação ensinou)

Estas não estavam no desenho e estão documentadas em `SEGURANCA_RLS.md` §16:

1. **O `search_path` da sessão no Supabase local é `"$user", public, extensions` — sem `auth`.** Um `auth.uid()` usado dentro de um `INSERT` pode ser resolvido no contexto do statement, e a coluna vira NULL (`null value in column "usuario_id"`). Solução: helper `public.fn_usuario_atual()` lendo o claim do JWT direto do GUC.
2. **O helper precisa ser `VOLATILE`, não `STABLE`** — função `STABLE` é avaliada pelo planner no início da query, e o claim trocado no meio do teste invalida o snapshot.
3. **`FORCE ROW LEVEL SECURITY` subjects o `postgres` às policies** (ele tem `BYPASSRLS`, mas FORCE o subjeita). Por isso os helpers de teste têm owner = `app_owner`.
4. **A revogação de funções (`fn_revogar_funcoes_publicas`) tira os grants dos helpers** — eles precisam ser re-concedidos depois de cada revogação. O sintoma é `permission denied for function ...` **dentro** da função.
5. **O pgTAP usa `$$` como delimitador de string**, que colide com o `$$` do SQL interno. Os testes usam a tag `$fn$...$fn$` e qualificam as funções com `extensions.`.
6. **`set_config(..., true)` (local) não sobrevive à troca de role** — o helper de teste usa escopo de sessão.
7. **8 RPCs faziam `INSERT` em `auditoria_log` sem a coluna `usuario_id`** (NOT NULL) — erro só em runtime. Corrigido, e agora há verificação.

### Resultado da bateria de segurança

```
=== 01_leitor_tabela_detalhe.test.sql ===     OK: 14 teste(s)
=== 02_granularidade_limiar.test.sql ===      OK: 11 teste(s)
=== 03_isolamento_condominios.test.sql ===    OK:  7 teste(s)
=== 04_papeis_importador_anexos.test.sql ===  OK: 15 teste(s)
=== 05_drift_grants.test.sql ===              OK:  6 teste(s)
========================================
Total de testes: 53
BUILD OK
```

Cenários cobertos: SELECT direto em tabela de detalhe (leitor, importador), contagem, INSERT/UPDATE direto, chamada de função privilegiada sem papel, granularidade não permitida, granularidade inexistente, limiar suprimindo e não suprimindo, log de leitura, isolamento entre condomínios, usuário sem vínculo, papel do síndico (lê/contesta/não classifica), contestação cross-tenant, importador sem acesso a produção, anexo bloqueado/liberado, bruto × líquido, lista de grants, privilégio padrão.

### Estado atual

- **Passos 1, 2 e 3 concluídos e reproduzíveis.** O ciclo `db reset` → `bootstrap` → `run_tests` roda do zero com 53/53 verdes.
- **Nada foi aplicado no projeto Supabase remoto** (`aejuoiwxzzsxmhhizwau`). O `supabase link` exige `SUPABASE_ACCESS_TOKEN` ou a senha do banco remoto — **não foi executado**.  
  **[Correcao de 14/11/2026]** O schema da Fase 0 **foi** aplicado no ambiente
  hospedado em **12/11/2026 as 22:17**, **fora do Supabase CLI** (aplicacao
  manual); o historico `supabase_migrations.schema_migrations` **contem 21 versoes**
  (20261111000100 a 20261112001900) [correcao de 14/11/2026, Gate A]; e
  **nenhuma** aplicacao via `supabase db push` ocorreu ate 13/11/2026. A frase
  acima descreve o estado **na epoca da etapa** e fica registrada como esta.
  Detalhe: `docs/RELATORIO_FASE1_2_IMPLEMENTACAO.md` (item 19).
- **O Anperez Money não foi tocado.** Nenhuma migration, tabela, credencial ou lógica de negócio foi copiada de lá. Só migrations, helpers e convenção de RPC foram lidos.
- **Nenhum dado do condomínio foi lido ou gravado.** O seed é 100% fictício; o importador (Fase 1) ainda não existe.

### Pendências para a Fase 1

1. `supabase link --project-ref aejuoiwxzzsxmhhizwau` e `db push` das 16 migrations (precisa de `SUPABASE_ACCESS_TOKEN` ou senha do banco remoto).
2. Criar `scripts/importacao/` (parsers por layout, normalização, gravação do staging).
3. Criar `front/src/` (dashboard agregado, conferência de importação, pendências).
4. Decidir o `SUPABASE_ACCESS_TOKEN` do ambiente remoto — e onde ele fica.
5. `pgaudit`: está disponível no plano? Sem ele, a leitura nominal do auditor não entra no `acesso_log`.

---

## 2026-11-12 — Etapa 3: prontidão do push, teste e2e real, roteiro remoto e plano da Fase 1

### O que foi feito

**1. Varredura de dado sensível (relatada, nada apagado).**

Varri `docs\` e todos os arquivos versionados atrás de dado real, cruzando com a pasta antiga (somente leitura).

| Categoria | Resultado |
|---|---|
| **Nome real de fornecedor/pessoa** | ✅ **nenhum** nos arquivos do projeto |
| **Número real de nota fiscal** | ⚠️ **3 números** citados nos docs: `NF-209`, `NF-218`, `NF-230` (em `IMPORTACAO.md`, `MODELO_DADOS.md`, `QUALIDADE_DADOS.md`) |
| **Valor monetário real** | ⚠️ **40 valores** reais citados nos docs (de 2.814 distintos no extrato consolidado antigo). Ex.: R$ XX.XXX,XX, R$ XX.XXX,XX, R$ X.XXX,XX, R$ X.XXX,XX, R$ XXX,XX, R$ XXX,XX |
| **Nome de arquivo de dado** | ⚠️ **115** nomes de arquivo da pasta antiga citados (extratos, balancetes, planilhas, NFs, atas) |
| **CPF/CNPJ de pessoa** | ✅ **nenhum** |
| **Binário** | 1: `front/public/logo.png` (logo do projeto, 1,6 MB, é marca — não dado) |

⚠️ **A avaliação (para sua decisão):** os 40 valores e os 3 números de NF **não identificam morador** — são valores de despesa do condomínio (obra de pintura, piscina, caixa local) e já estão descritos de forma agregada nos documentos de projeto. **Mas** são dado real do condomínio, e o repositório vai para o GitHub. Como o repositório é **privado** e o `.gitignore` bloqueia os arquivos, isso é aceitável — **desde que o repositório não vire público**. Deixei isso explícito no roteiro de implantação.

**2. Comandos de push preparados (NÃO executados).**

```bash
git remote add origin https://github.com/andreperez27/Anperez_condominios.git
git ls-files | grep -Ei '\.(xls|xlsx|xlsm|csv|pdf|db|sqlite|pem|key)$' && echo "PARE" || echo "OK"
git push -u origin main
```

⚠️ **Antes do push, confirme que o repositório está PRIVADO.** O `.gitignore` impede que um arquivo *novo* de dado entre, mas não remove o que já foi commitado — e o histórico guarda todas as versões.

**3. `fn_usuario_atual()` × formato real do PostgREST.**

Confirmei no banco: o `auth.uid()` oficial do Supabase lê **dois** GUCs, nesta ordem:
1. `request.jwt.claim.sub` (GUC dedicado)
2. `request.jwt.claims` (GUC com o **JSON inteiro** do JWT)

O helper `fn_usuario_atual()` **replica exatamente** essa lógica (mesma ordem, mesmo `coalesce`, mesmo `nullif`). **Confirmado em funcionamento real** pelo e2e: o `usuario_id` gravado no `auditoria_log` via REST é **exatamente** o `sub` do JWT do auditor que fez a chamada.

Reforçei o helper com o `nullif` explícito no primeiro GUC (igual ao `auth.uid()` oficial) e documentei a comparação lado a lado.

**4. Teste de ponta a ponta com token real — `supabase/tests/e2e_rest.py`.**

**33/33 verificações verdes.** O teste **não** usa `set local role` nem GUCs simulados: faz **login de verdade** pela API de autenticação (GoTrue), pega o JWT e chama as funções e views pelo **endpoint REST**, como o front faria.

Cenários cobertos:

| # | Cenário | Resultado |
|---|---|---|
| 1–3 | Login por senha de 3 usuários (leitor A, auditor A, leitor B) | ✅ JWT traz `sub` = id do usuário |
| 4 | Leitor → `SELECT` em `lancamentos` | ✅ **HTTP 403** |
| 5 | Leitor → `SELECT` em `unidades` | ✅ HTTP 403 |
| 6 | Leitor → `SELECT` em `acesso_log` | ✅ HTTP 403 |
| 7–9 | Leitor → lê `v_resumo_competencia_fundo`, `v_cobertura_competencias`, `v_resultado_bruto` | ✅ HTTP 200, **sem coluna de unidade** |
| 10 | Leitor → `fn_resumo` com `'fundo'` | ✅ HTTP 200 |
| 11 | Leitor → `fn_resumo` com `'unidade'` | ✅ **HTTP 403** — "granularidade unidade nao permitida (permitida ate fundo)" |
| 12 | Leitor do A → `fn_resumo` do condomínio B | ✅ **HTTP 403** |
| 13 | Leitor → `fn_lancamentos` | ✅ HTTP 403 |
| 14 | Leitor → `fn_aprovar_staging` | ✅ HTTP 403 |
| 15–17 | Auditor → `fn_lancamentos`, detalhe com `unidade_id`, `fn_resumo` com `'unidade'` | ✅ HTTP 200 |
| 18–20 | Leitor do B → não vê o condomínio A (view, função, contestar) | ✅ **HTTP 403** / vazio |
| 21–23 | `anon` → tabela, view, função | ✅ **HTTP 401** |
| 24 | Auditor → `fn_atualizar_visibilidade` grava `usuario_id` correto | ✅ via `fn_auditoria_log` |
| 25–27 | Leitor → log de auditoria e log de acesso | ✅ HTTP 403 |

O e2e foi **integrado ao runner** (`run_tests.ps1`), então `supabase db reset` → bootstrap → runner agora dá **86 testes** (53 pgTAP + 33 e2e).

**5. DOIS BUGS REAIS DE SEGURANÇA encontrados e corrigidos.**

O e2e expôs o que a bateria pgTAP não pegava: **9 RPCs validavam a EXISTÊNCIA do registro ANTES de validar o PAPEL do chamador.**

```
antes:  leitor → fn_aprovar_staging(uuid_aleatorio)
        → "importacao inexistente" (P0002)
depois: leitor → fn_aprovar_staging(uuid_aleatorio)
        → "somente auditor pode aprovar importacao" (42501) → HTTP 403
```

**Por que isso é uma falha de segurança:** o tipo de erro **revela se o registro existe** — permite enumerar importações, lançamentos, duplicatas, transferências, contestações e anexos por id, mesmo sem permissão. E como o PostgREST traduz `42501 → HTTP 403` mas `P0002 → HTTP 500`, o também era observável na resposta.

Corrigido em **9 RPCs** (`fn_aprovar_staging`, `fn_classificar_lancamento`, `fn_decidir_duplicata`, `fn_confirmar_transferencia`, `fn_reconciliar_competencia`, `fn_contestar_lancamento`, `fn_responder_contestacao`, `fn_liberar_anexo_para_leitor` e `fn_atualizar_visibilidade`): agora o papel é avaliado **antes** da existência, e a inexistência devolve **o mesmo erro** de falta de permissão.

**6. Leitura de log por função, não por SELECT direto.**

O e2e mostrou que o `auditoria_log` era inacessível a **todos** por SELECT direto — inclusive o auditor, o que contradizia a matriz de privilégios do `MODELO_DADOS.md`. Adicionei `fn_auditoria_log` e `fn_acesso_log`:privileged, filtrando por papel. O leitor continua recebendo **403** (não lista vazia), e o auditor lê o log pela função.

**7. `docs\DEPLOY_REMOTO.md`** — roteiro de implantação remota, com:
- as **5 diferenças** entre local e hospedado (D1–D5);
- o **teste do passo 1**: se o `postgres` hospedado pode criar role com `BYPASSRLS` (com o **plano B** detalhado: `postgres` como dono, com os 3 pontos de edição e a tabela de impacto);
- o **bootstrap remoto** (o que o `postgres` PODE fazer — e o que ele **não** pode: zerar os default privileges do `supabase_admin`, conceder no schema `auth`);
- `db push` com **dry-run** (`supabase db diff --linked`), a ordem de aplicação e a tabela de dependências;
- validação pós-push: **teste de drift de grants** (T41–T46) e **e2e com usuários reais**;
- o que configurar no painel: cadastro público **desativado**, schemas expostos (`public` apenas — **não** `auth`), região, pooler, storage, e o que **não** configurar (analytics/Sentry com dado em trânsito);
- checklist de aceite e a lista do que **não** fazer.

**8. `docs\PLANO_FASE1.md`** — plano (sem código) da Fase 1:
- ordem de construção em **11 etapas**, do esqueleto à série histórica;
- fixtures **sintéticas** para os 8 layouts (geradas por script — **nenhum arquivo real no repositório**);
- a regra de ouro: **dado real só no Supabase local**, com o passo decisivo de `db reset` + reimportação como teste de determinismo;
- a tela mínima de conferência;
- a primeira conciliação por fundo, com o critério de aceite (diferença R$ 0,00 por fundo, e as pendências restantes sendo todas de rubrica);
- riscos e sequências de entrega em 7 sprints.

### Decisões do usuário registradas

| # | Decisão |
|---|---|
| D41 | Repositório remoto: https://github.com/andreperez27/Anperez_condominios.git |
| D42 | Projeto Supabase remoto: `aejuoiwxzzsxmhhizwau` |
| D43 | O usuário executa `supabase login`, `link` e `db push` no próprio terminal — **nenhum token ou senha deve ser pedido ou usado por mim** |
| D44 | Logo em `front/public/logo.png` está correto |
| D45 | `pgaudit` será verificado no painel |

### Estado atual

- **86 testes verdes** (53 pgTAP + 33 e2e com token real).
- **Dois bugs de segurança corrigidos** (ordem papel/existência em 9 RPCs; leitura de log por função).
- **2 documentos novos**: `DEPLOY_REMOTO.md` e `PLANO_FASE1.md`.
- **Nada foi aplicado no remoto.** O `supabase link` **não** foi executado (não tenho token, e você vai executá-lo).  
  **[Correcao de 14/11/2026]** O schema da Fase 0 **foi** aplicado no ambiente
  hospedado em **12/11/2026 as 22:17**, **fora do Supabase CLI** (aplicacao
  manual); o historico `supabase_migrations.schema_migrations` **contem 21 versoes**
  (20261111000100 a 20261112001900) [correcao de 14/11/2026, Gate A]; e
  **nenhuma** aplicacao via `supabase db push` ocorreu ate 13/11/2026. A frase
  acima descreve o estado **na epoca da etapa** e fica registrada como esta.
  Detalhe: `docs/RELATORIO_FASE1_2_IMPLEMENTACAO.md` (item 19).
- **Nenhum dado real** foi lido, copiado ou gravado. A pasta antiga segue com 586 arquivos e 0 modificados.
- **O Anperez Money segue intocado** (0 arquivos modificados).

### Pendências

1. **A varredura encontrou dado real nos docs** (40 valores, 3 números de NF, 115 nomes de arquivo). Confirme que o repositório remoto é **privado** — ou me diga se prefere que eu sanitize os docs antes do push.
2. **Rodar o teste do §3.1 do roteiro** (o `postgres` hospedado cria role com `BYPASSRLS`?) e me passar a saída. Se falhar, ativo o plano B.
3. **Rodar o bootstrap remoto** (§3.2) e me passar a saída — especialmente o passo 3 (conceder no schema `auth`), que é esperado que **falhe**.
4. **`pgaudit`** — me avise quando verificar no painel.

---

## 2026-11-12 — Etapa 4: correções no roteiro de implantação e endurecimento da bateria

### Contexto

O usuário leu o `DEPLOY_REMOTO.md` e o `PLANO_FASE1.md` e aprovou o plano da Fase 1
(primeira competência 2026-10, CLI antes de tela, copiar 1 extrato + 1 balancete,
uma competência só, aprovação só do usuário). Pediu 7 correções objetivas no roteiro
e nos scripts, e mandou **parar para revisão** depois de rodar a bateria local.

### O que foi feito

**1. Teste de drift de grants (T41–T46) reescrito como autocontido.**

O arquivo `supabase/tests/05_drift_grants.test.sql` foi reescrito do zero:

- **Não depende mais de `00_preparacao.test.sql`** — não cria usuário, não cria
  condomínio, não insere/altera/apaga nada. É só `SELECT`.
- **Não depende de pgtap** — usa SQL puro com `RAISE EXCEPTION`, para poder rodar
  no remoto com o mesmo arquivo.
- **Lê a lista permitida do próprio banco**, na tabela nova
  `public.config_grants_permitidos` (migration `20261111001600`), em vez de tê-la
  hardcoded no arquivo de teste.
- Roda **no local e no remoto sem adaptação**.

O runner (`supabase/tests/run_tests.ps1`) foi ajustado: os `.test.sql` com pgtap
continuam numa bateria, e o teste de drift passou a ser uma bateria separada de
verificações autocontidas (contadas por `NOTICE: OK`).

**2. Nova migration `20261111001600_fase0_lista_grants_permitidos.sql`.**

Cria `public.config_grants_permitidos` (tabela de **configuração**, não de dado de
condomínio) com a lista do que `anon` e `authenticated` **podem** ter: `SELECT` em
2 tabelas de configuração (`granularidade_ordem`, `perfis`) + a própria
`config_grants_permitidos`, e em 14 views agregadas. `anon` não tem **nada**.

Isso inverte a dependência: antes a lista vivia no seed de teste; agora vive numa
migration versionada, é auditável por SQL, e o teste de drift lê dela.

A tabela tem RLS ligado e forçado, `revoke` triplo (`public`, `anon`,
`authenticated`) e `grant select` apenas para `authenticated`.

**3. §5.1 do roteiro corrigido** — não manda mais rodar `00_preparacao.test.sql`
no remoto (ele criaria usuários com a senha fixa `teste12345` em produção). O
bloco agora mostra só o `05_drift_grants.test.sql`, com o pooler em modo sessão.

**4. §3.1 do roteiro corrigido** — acrescentada a verificação do `rolbypassrls` do
role `postgres` **hospedado**, antes de qualquer decisão de plano, com a leitura
do resultado em tabela (`t` → plano A; `f` → plano B). O **plano B ficou
condicional**: ele só vale se o `postgres` hospedado tiver `rolbypassrls = true`.
Se não tiver, o `postgres` não pode ser o dono de objetos privilegiados (com
`FORCE ROW LEVEL SECURITY` o owner se sujeita às próprias policies, e as funções
`SECURITY DEFINER` passariam a depender delas — exatamente o que o modelo evita).
 nesse caso, as saídas são B1 (pedir ao Supabase), B2 (`supabase_admin` como owner)
ou B3 (recuar as funções privilegiadas). A frase "superuser-ish" foi removida.

**5. Criação do `app_owner` idempotente** (migration `20261111000200`).

O roteiro pede que o role seja criado **antes** do `db push` (para testar se o
ambiente permite `BYPASSRLS`). A migration agora:

- se o role não existe → `create role app_owner nologin bypassrls`;
- se existe **sem** `bypassrls` → `alter role app_owner bypassrls`, e, se o
  ambiente não permitir, levanta exceção com a mensagem apontando o **plano B**
  (com o caminho do §3.1 do roteiro);
- se existe **com** `bypassrls` → não faz nada.

Ou seja: reaplicar a migration nunca falha por causa do role, e o atributo
`BYPASSRLS` fica **garantido** (sem ele, as funções privilegiadas dependeriam das
policies — o que o modelo evita).

**6. Bootstrap remoto (`01-zerar_privilegios_remoto.sql`)** — o
`alter default privileges` do `postgres` passou a ser **sem** `in schema public`
(a forma sem cláusula de schema vale para todos os schemas — é o default do role;
com a cláusula, valeria só para `public` e um objeto criado em outro schema
herdaria o acesso). Acrescentada a **conferência em `pg_default_acl`**, que mostra
o estado depois dos revokes e marca com ⚠️ qualquer ACL que ainda conceda
`anon=`/`authenticated=`.

**7. §4.2 e §4.3 do roteiro corrigidos.**

- O **dry-run nativo existe**: confirmado em `supabase db push --help` (CLI
  2.107.0) → `--dry-run    Print the migrations that would be applied, but don't
  actually apply them.` O roteiro agora manda usar `supabase db push --linked
  --dry-run` (a afirmação anterior de que o CLI 2.x não tem dry-run estava errada).
- **`--include-all` retirado da primeira aplicação**: ele reaplica migrations já
  registradas no histórico remoto e mascararia a ordem real de aplicação. A
  §4.3 duplicada foi removida.
- `supabase db diff --linked` ficou como comparação extra (opcional).

**8. §5.3 do roteiro reescrita** — três acréscimos:

- **Pooler em modo SESSÃO (porta 5432)**, com a justificativa: no modo transação
  (6543) cada comando do `psql` roda em transação distinta, o `set_config` de
  sessão (o claim do JWT) pode ir para uma conexão e o comando seguinte para
  outra, e DDL/`DROP` são recusados.
- **Senhas fortes e exclusivas por usuário** no remoto (a `teste12345` do
  ambiente local não pode ir para produção), com a instrução de criar os
  usuários no painel com "Auto Confirm User" ligado.
- **Limpeza obrigatória ao final**: SQL para remover membros, unidades, condomínios
  e políticas de visibilidade de teste; apagar os 3 usuários no painel; e a
  conferência final (`auth.users` de teste = 0, condomínios de teste = 0,
  `public.lancamentos` = 0 — nenhum lançamento real deve ter subido).

**9. Comandos adaptados para PowerShell** — o roteiro inteiro foi convertido: os
`cd /c/Anperez_Condominios` viraram `Set-Location G:\Anperez_Condominios`, os
blocos ```bash viraram ```powershell, `export DATABASE_URL` virou
`$env:DATABASE_URL`, os `psql "$DATABASE_URL"` viraram `psql $env:DATABASE_URL`,
os `grep -Ei` viraram `Select-String -Pattern`, e os `&& echo` viraram
`if/else` com `Write-Host`. Não sobrou nenhum bloco bash nem nenhum `grep` no
documento.

### Retomada (12/11/2026) — revisão das 7 correções

O pedido das 7 correções foi reenviado. Na auditoria, **duas alterações do §3.1
tinham se perdido** (o script que as aplicava abortou antes de gravar o arquivo):

- o §3.1 ficou **sem a verificação do `rolbypassrls` do `postgres` hospedado**;
- o §3.1 ficou **sem a marcação de que o plano B só vale com `BYPASSRLS`**;
- o §5.1 ficou sem a lista explícita do que o teste de drift **não** faz.

Corrigido e **verificado por um verificador automatizado** (37 checagens sobre o
documento e os scripts, depois refinado para 45 com distinção entre *menção em
prosa* e *comando que executa*):

| Item | Verificação |
|---|---|
| 1 | O drift não depende de pgtap, não cria usuário, não cria dado (só `SELECT`), não invoca `00_preparacao`, e lê a lista do próprio banco. O §5.1 tem **um único** comando `psql` — o do drift — e manda **não** rodar `00_preparacao` |
| 2 | O §3.1 checa `rolbypassrls` do `postgres`, tem a tabela de leitura do resultado (`t`→A, `f`→B), marca o plano B como **CONDICIONAL** e traz as saídas B1/B2/B3. A frase "superuser-ish" não existe mais no documento |
| 3 | A migration `00200` cria o `app_owner` só se não existir, garante `bypassrls` e, se o ambiente negar, aponta o plano B |
| 4 | Os dois bootstraps revogam nas **duas formas** (global e `in schema public`) e têm a conferência em `pg_default_acl` |
| 5 | O §4.2 usa o `--dry-run` nativo; o §4.3 aplica `supabase db push --linked` **sem** `--include-all`; nenhum comando do documento usa a flag |
| 6 | O §5.3 tem pooler em modo sessão (5432) com a justificativa do 6543, senhas fortes, limpeza obrigatória (SQL + painel + conferência) |
| 7 | Caminho `G:\Anperez_Condominios`, `Set-Location`, zero bloco `bash`, zero `grep -Ei`, zero `export DATABASE_URL` |

### Decisões técnicas

| # | Decisão |
|---|---|
| D46 | A lista de grants permitidos passa a ser **dado versionado** (migration), não seed de teste. Motivo: só assim o teste de drift roda no remoto sem depender de nada |
| D47 | O teste de drift é **SQL puro com `RAISE EXCEPTION`**, sem pgtap. Motivo: pgtap não está instalado no projeto hospedado, e o teste precisa ser executável lá |
| D48 | O `alter default privileges` do bootstrap é feito **sem** `in schema public`, por valer para todos os schemas |
| D49 | O `app_owner` criado manualmente antes do `db push` é corrigido pela migration (ganho de `bypassrls`), não apenas tolerado |
| D50 | Dry-run nativo do CLI (`--dry-run`) passa a ser o mecanismo oficial de conferência antes do `db push`; `--include-all` fica proibido na primeira aplicação |
| D51 | Toda função criada pelo projeto (inclusive os helpers de teste) precisa do **revoke triplo** (`public`, `anon`, `authenticated`). Função que herda o `EXECUTE` do `PUBLIC` é alcançável pelo `anon` |
| D52 | O teste de drift é uma **bateria autocontida à parte**, fora do pgTAP: assim ele roda no remoto sem instalar extensão nem criar usuário |
| D53 | Os default privileges são revogados nas **duas formas** (global e `in schema public`), porque o Postgres aplica as duas entradas a um objeto novo |
| D54 | O T46 confere apenas o escopo do projeto (`public` + entrada global). Schemas do Supabase (`supabase_functions`) ficam fora: revogá-los quebraria as Edge Functions |

### Achados do novo teste de drift (e correções)

O teste de drift, ao ser reescrito como autocontido, **pagou o custo**:

1. **`config_grants_permitidos` acusada como "SOBRA o privilégio"** — a própria
   tabela da lista ainda não estava na lista. Corrigido: ela é configuração
   legítima e entrou na lista permitida.
2. **Default privileges do `supabase_admin`** — acusados pelo T46 (concedem
   `anon`/`authenticated` em tabelas, funções e sequências). É exatamente o
   que o bootstrap resolve; o teste passa depois dele.
3. **Falha real de privilégio nos helpers de teste** — `test_cond_a()` e
   `test_cond_b()` (criados por `00_preparacao.test.sql`) tinham o `EXECUTE`
   herdado do `PUBLIC`, ou seja, o `anon` (não logado) podia chamá-los e
   descobrir o id do condomínio de teste. Corrigido com o **revoke triplo**
   (`public`, `anon`) e `grant execute ... to app_owner` (o `app_owner` é o dono
   das funções `SECURITY DEFINER` de teste, que chamam esses helpers).
4. **Contagem errada no runner** — o PowerShell embrulha a saída de stderr do
   `psql` em `ErrorRecord`, e a formatação padrão injeta a palavra "ERROR"
   mesmo quando o teste passou. O runner agora converte com `.ToString()` e
   conta `^NOTICE: OK` / `^ERROR`.
5. **Default privileges: são DUAS entradas, não uma** — o Postgres guarda os
   default privileges em uma entrada **global** (sem cláusula de schema) e
   outra **por schema** (`in schema public`), e as duas são aplicadas a um
   objeto novo. Revogar só a global **não** limpa a entrada por schema.
   Por isso os dois bootstraps (local e remoto) agora revogam **nas duas
   formas**. O T46 passou a conferir as duas (namespace `public` **ou** a
   entrada global), com o scope explícito: schemas do próprio Supabase
   (ex.: `supabase_functions`) ficam de fora, porque revogar os default
   privileges deles quebraria as Edge Functions.

### Estado atual

- **87 testes verdes**, **BUILD OK**:
  - 47 pgTAP (`00_preparacao` + 4 baterias),
  - 7 verificações autocontidas de drift de grants,
  - 33 e2e (API REST com token real).
- **17 migrations** (era 16).
- **7 correções de segurança** cobertas por verificação: lista real × lista
  permitida, T41 (nenhuma tabela de detalhe com privilégio), T43 (`anon` sem
  privilégio nenhum no `public`), T44 (`anon` não executa função pública),
  T45 (`anon` não executa `SECURITY DEFINER` pública), T46 (nenhum default
  privilege concede acesso a `anon`/`authenticated`).
- O teste de drift agora **acumula todas as falhas** numa única exceção (em vez
  de parar na primeira), então uma execução contra o remoto mostra a lista
  completa do que está errado.
- **Teste negativo do drift (feito de propósito, e revertido):**
  - `grant select on public.lancamentos to authenticated` → o teste acusou
    `[T41] lancamentos / authenticated / SELECT`;
  - `create table public.teste_deriva` + `grant select to authenticated` → o
    teste acusou `[LISTA PERMITIDA x LISTA REAL] teste_deriva / authenticated
    / SELECT (SOBRA o privilegio)`.
  Ou seja: o teste **não** é vacuoso — detecta o drift nos dois sentidos.
- **Nada foi aplicado no remoto.** O `supabase link` continua não executado; o
  roteiro continua sendo executado por você, no seu terminal.  
  **[Correcao de 14/11/2026]** O schema da Fase 0 **foi** aplicado no ambiente
  hospedado em **12/11/2026 as 22:17**, **fora do Supabase CLI** (aplicacao
  manual); o historico `supabase_migrations.schema_migrations` **contem 21 versoes**
  (20261111000100 a 20261112001900) [correcao de 14/11/2026, Gate A]; e
  **nenhuma** aplicacao via `supabase db push` ocorreu ate 13/11/2026. A frase
  acima descreve o estado **na epoca da etapa** e fica registrada como esta.
  Detalhe: `docs/RELATORIO_FASE1_2_IMPLEMENTACAO.md` (item 19).

### Pendências

1. **Varredura de dado real nos docs (prioridade):** a varredura encontrou **40
   valores reais**, **3 números de NF** (109, 118, 130) e **115 nomes de arquivo
   reais** citados nos documentos. Nada disso foi para o remoto, e o
   `.gitignore` bloqueia `*.xls`, `*.xlsx`, `*.pdf`, `*.csv` — mas **os docs são
   a exceção explícita**. Antes do `git push`, confirme se o repositório remoto é
   **privado** ou me mande sanitizar os docs.
2. **Saída do §3.1 no projeto hospedado:** o `select rolname, rolsuper,
   rolbypassrls, rolcanlogin from pg_roles where rolname in (...)`. Preciso
   dela para confirmar o plano A (ou ativar o B).
3. **Saída do bootstrap remoto (§3.2):** em especial o **passo 3**, que é
   esperado que **falhe** (conceder no schema `auth`).
4. **`pgaudit`** — me avise quando verificar no painel.
---
## 2026-11-12 - Etapa 5: ajustes do teste remoto (plano A, T46 com escopo, REVOKE explicito, auditor estatico)

**Gatilho:** o usuario rodou a verificacao do §3.1 no projeto hospedado
(`aejuoiwxzzsxmhhizwau`) e pediu 4 ajustes. Resultado do teste remoto:

- `postgres` hospedado: `rolbypassrls = true`, `rolsuper = false`;
- `app_owner` criado com sucesso no remoto (nologin, bypassrls, sem super)
  => **plano A CONFIRMADO; plano B NAO e necessario**;
- `pg_default_acl` remoto: **nenhum default global** (todos por schema).
  Defaults que concedem acesso a `anon`/`authenticated`: `postgres` em
  `public` (tabelas/funcoes/sequences) e `supabase_admin` em `public`,
  `graphql`, `graphql_public`. Defaults de `storage`, `graphql`,
  `graphql_public` sao internos da plataforma — nao alterar.

**Decisoes:**

| #  | Decisao |
|---|---|
| D55 | Os defaults do `supabase_admin` sao **risco residual aceito**: ele nao cria nenhum dos nossos objetos (migrations rodam como `postgres`) e o T42 continua conferindo os GRANTS REAIS. Ajusta-los exigiria o Dashboard |
| D56 | Toda migration que cria objeto passa a ter **REVOKE explicito na propria migration** ("defesa em profundidade"): o objeto nasce fechado, sem depender de varredura dinamica posterior |
| D57 | A regra do D56 e imposta por **auditor estatico** (`supabase/tests/audita_migrations.py`), que falha o build: varre as migrations e exige revoke de `anon`+`authenticated` (e `public` nas funcoes) na mesma migration que cria o objeto |
| D58 | O T46 tem **escopo parametrizado** (`estrito` = local: postgres + supabase_admin + app_owner; `postgres` = remoto: so postgres + app_owner), passado por variavel psql `-v escopo_t46` |
| D59 | Defaults dos schemas internos da plataforma (`storage`, `graphql`, `graphql_public`, `supabase_functions`) **nao sao alterados** em nenhum ambiente |
| D60 | Desativar o `pg_graphql` no painel virou **passo opcional** do roteiro (§7.7): o app nao usa GraphQL |

**Ajustes feitos:**

1. **Migration 01400 (RPCs):** 16 revokes explicitos inseridos (assinaturas
   qualificadas `public.`), logo apos a varredura dinamica, com comentario
   explicando a defesa em profundidade.
2. **Migration 00260:** `fn_usuario_atual` ganhou `authenticated` no revoke
   (antes so `public, anon` — o auditor acusou).
3. **Migration 01000:** `fn_purgar_acesso_log` (SECURITY DEFINER que APAGA
   log!) e `fn_log_escrita` ganharam revoke+grant explicitos na secao GRANTS.
   **Janela real de exposicao fechada:** ate entao o fechamento da
   `fn_purgar_acesso_log` so acontecia na migration 01200, posterior.
4. **Auditor estatico criado:** `supabase/tests/audita_migrations.py` —
   18 migrations, 77 objetos verificados, PASSANDO. Tambem proibe GRANT a
   `anon` em qualquer migration.
5. **T46 com escopo:** `05_drift_grants.test.sql` — cabecalho documentando o
   por que (o `postgres` hospedado nao pode alterar default privileges de
   outro papel), bloco psql `\if :{?escopo_t46}` +
   `set_config('app.t46_escopo',...)`, filtro
   `pg_get_userbyid(d.defaclrole) = any(v_papeis)`.
6. **Bootstrap remoto (01-zerar_privilegios_remoto.sql):** conferencia do §6
   reescrita com as 3 categorias — limpo / risco residual aceito /
   schema interno da plataforma. Comentario do §1 alinhado. Sintaxe
   validada localmente em transacao com rollback.
7. **DEPLOY_REMOTO.md:** §0.1 com o resultado da verificacao remota (plano A
   confirmado), D1 marcado como resolvido, §3.1 marcado como executado (plano
   B arquivado como registro), §3.2 alinhado, §5.1 com o comando
   `-v escopo_t46=postgres` e a tabela do escopo, §7.7 novo (pg_graphql
   opcional).
8. **Runner:** `run_tests.ps1` agora roda a auditoria estatica antes do e2e
   (conta como 1 verificacao).

**Enigma do `%s` no RAISE NOTICE (resolvido):** o T46 imprimia
`escopo estritos` (um `s` a mais). NAO e artefato do PowerShell: no
`RAISE` do PL/pgSQL o placeholder e o `%` **sozinho**; `%s` imprime o valor
seguido do `s` literal. Ja o `format()` usa `%s` mesmo. Corrigido o
`raise notice` do T46 para `(escopo %)`. Prova: `raise notice 'W %', v`
imprime certo; `raise notice 'X %s', v` imprime valor + `s`.

**Estado atual:**

- **88 testes verdes, BUILD OK** (47 pgTAP + 7 drift + 1 auditoria estatica
  + 33 e2e);
- 18 migrations, EOL conferido (repo CRLF; LF solto e CR orfao da insercao
  no 01400 corrigidos);
- Nada aplicado no remoto alem do `app_owner` (feito manualmente, coberto
  pela migration idempotente 00200).  
  **[Correcao de 14/11/2026]** O schema da Fase 0 **foi** aplicado no ambiente
  hospedado em **12/11/2026 as 22:17**, **fora do Supabase CLI** (aplicacao
  manual); o historico `supabase_migrations.schema_migrations` **contem 21 versoes**
  (20261111000100 a 20261112001900) [correcao de 14/11/2026, Gate A]; e
  **nenhuma** aplicacao via `supabase db push` ocorreu ate 13/11/2026. A frase
  acima descreve o estado **na epoca da etapa** e fica registrada como esta.
  Detalhe: `docs/RELATORIO_FASE1_2_IMPLEMENTACAO.md` (item 19).

**Pendencias:**

1. **REVISAO DO ROTEIRO PELO USUARIO antes de qualquer execucao no remoto**
   (db push, bootstrap remoto, seed).
2. Varredura de dado real nos docs (valores R$, NFs 109/118/130, nomes de
   arquivo) — confirmar repositorio privado ou sanitizar.
3. `pgaudit` — verificar no painel.
4. Sincronizar a copia do roteiro em `~\.opencode\plan\`.
---
## 2026-11-12 - Etapa 6: recuperaçao de encoding, limpeza do e2e testada, roteiro a 18 migrations

**Gatilho:** o usuario leu o DEPLOY_REMOTO.md e encontrou dupla codificaçao
UTF-8 (padrao: a-til+cedilha, e-agudo+euro, etc.). Pediu 4 correçoes antes de executar qualquer coisa
no remoto.

### 1. Como o arquivo foi corrompido (CAUSA EXATA)

No fim da Etapa 5, a reordenaçao do §7.7 foi feita com PowerShell:

```powershell
$t = Get-Content "docs\DEPLOY_REMOTO.md" -Raw        # <-- AQUI
Set-Content "docs\DEPLOY_REMOTO.md" -Value $t2 -NoNewline -Encoding UTF8
```

- O arquivo era UTF-8 **sem BOM**. O `Get-Content -Raw` do **Windows
  PowerShell 5.1, sem `-Encoding`, le arquivos sem BOM como ANSI (cp1252)**.
  O texto entrou na memoria JA corrompido (cada byte UTF-8 virou um char
  cp1252).
- O `Set-Content -Encoding UTF8` gravou de volta o mojibake — e ainda
  adicionou BOM.
- Resultado: dupla codificaçao UTF-8 -> cp1252 -> UTF-8.

**REGRA (para valer daqui em diante):**

> Escrever arquivos SEMPRE em UTF-8 sem BOM. No Windows PowerShell 5.1,
> NUNCA usar `Get-Content`/`Set-Content` para ler/regravar arquivo de texto
> sem BOM: o `Get-Content` sem `-Encoding` le como cp1252 e corrompe. Para
> editar arquivo existente: ou o agente usa as ferramentas de arquivo (que
> preservam UTF-8), ou Python `open(..., 'rb'/'wb')` com decodificaçao
> UTF-8 explicita. Se for inevitavel usar PowerShell, usar
> `-Encoding UTF8` no Set-Content **e** `Get-Content -Encoding UTF8` (ou
> `-Raw -Encoding utf8`) — e conferir com varredura depois.

Como a recuperaçao foi feita: cada char do arquivo corrompido nasceu de UM
byte cp1252; mapeando char -> byte cp1252 (controles C1 0x80-0x9F por
identidade, como o .NET faz) e decodificando o resultado como UTF-8, o
texto original voltou integralmente (nenhum char perdido). Conferido por
assoinatura de bytes (0 mojibake) e por marcadores das ediçoes da Etapa 5.

**Lição sobre detecção:** o detector de round-trip
(`s.encode('cp1252').decode('utf-8')`) FALHA quando o texto corrompido
contem controles C1 (o encode cp1252 estoura antes de fechar o round-trip).
O detector confiavel é a **varredura de assinaturas de bytes** (ex.:
`C3 83 C2 A7` = "a-til+cedilha"). As duas tecnicas ficam documentadas em
`supabase/tools/varre_encoding.py` (a rodar com Python puro, sem deps).

### 2. Varredura de encoding em TODO o repositorio

- **42 arquivos de texto** (.md, .sql, .py, .ps1, .json) varridos: só o
  `docs/DEPLOY_REMOTO.md` estava corrompido (77 "a-til+cedilha", 169 "a-til+a-til", 78 "a-til+e-agudo",
  26 "a-til+i-agudo", 44 "a-til+o-agudo", 9 "a-til+u-agudo"...) — **e a copia sincronizada em
  `~\.opencode\plan\DEPLOY_REMOTO.md`**. Ambos recuperados.
- Os outros 41 estao em UTF-8 sem BOM, sem mojibake. Nada corrompido
  no Git ainda (`07c861c` levou o arquivo corrompido, mas a recuperaçao
  vem antes do proximo commit).
- **seed.sql: 100% ASCII** (convençao do projeto: nomes de dados sem
  acento — "Condominio Residencial Exemplo" etc.). **Migrations: acentos
  so em COMENTARIOS** (cabecalhos "MIGRATION 002 — FASE 0: CONDOMINIOS"),
  nunca em identificadores, labels de enum ou dado. **Banco local
  conferido: 100% ASCII** em fundos, rubricas, aliases, contas, enums e
  unidades. Nao existe nome com acento que possa ir corrompido ao banco.
- **.ps1 com acento e sem BOM**: o PS 5.1 tambem le script sem BOM como
  ANSI (comentarios/strings viram mojibake na execuçao). Como a regra é
  UTF-8 sem BOM, `reset_local.ps1` e `run_tests.ps1` foram
  **transliterados para ASCII puro** (so comentarios e mensagens).

### 3. Limpeza do §5.3.5 testada no local (2 bugs reais encontrados)

Rodou-se e2e 33/33 e a limpeza do roteiro, como escrita. Resultado:

1. **Bug 1:** `delete from unidades` violou `lancamentos.unidade_id` (NO
   ACTION) — o e2e cria 14 lançamentos apontando para unidades.
2. **Bug 2:** apagar o condominio direto tambem viola
   `lancamento_rubrica.fundo_id -> fundos` e
   `fontes_importacao.competencia_id -> competencias` (NO ACTION): o
   CASCADE apaga os pais em ordem indefinida, com os filhos ainda vivos.

**Correção (nova ordem FK-segura, testada):** membros -> negocio de folha
para raiz (anexos, conciliaçao, classificaçao, transferencias, duplicatas,
documentos, contestaçoes, pendencias, lançamentos, grupos, staging,
importaçoes/fontes, status/competencias, série, contas, aliases, rubricas,
fundos, unidades, config) -> **logs** (`auditoria_log` e `acesso_log`, por
condominio E por usuario de teste) -> convites -> condominios por ultimo.
Depois: apagar os 3 usuarios no painel (`perfis -> auth.users` é CASCADE e
nada mais referencia os perfis).

**Conferencia final no local (TUDO 0):** usuarios de teste em auth.users,
perfis, membros, condominios de teste, unidades, config_visibilidade,
lancamentos, anexos, **auditoria_log (0)** e **acesso_log (0)** — sem
rastro, sem FK quebrada. O §5.3.5 do roteiro foi reescrito com a ordem
correta, o aviso de ordem, e a conferencia final inclui os dois logs.
§5.4 ganhou o item "limpeza com rastro zero, inclusive logs".

### 4. Roteiro e checklist a 18 migrations; §7.1 ajustado

- §0, §4.4 (tabela ganhou a linha 18 `01600_lista_grants_permitidos`) e
  §5.4 atualizados para **18 migrations**.
- §7.1: "Password strength" (minimo 12 caracteres) marcado como **controle
  principal**; "Leaked password protection" marcado como **"se disponivel
  no plano"** (proteçao complementar).

**Estado atual:** **89 testes verdes, BUILD OK** (47 pgTAP + 7 drift +
1 auditoria estatica de migrations + 1 varredura de encoding + 33 e2e) —
a varredura de encoding entrou no runner (`run_tests.ps1`), com o
varredor versionado em `supabase/tools/varre_encoding.py`. Roteiro
recuperado e sincronizado com a copia em `~\.opencode\plan\`.

**Pendencias:** (mantidas da Etapa 5) revisao do roteiro antes de executar
no remoto; varredura de dado real nos docs; pgaudit no painel.
---
## 2026-11-12 - Etapa 7: matriz view x papel e funcao x papel (LOCAL), 2 RPCs que nunca funcionaram + 3 mitigacoes; limiar/granularidade nas views; bateria a 220

**Gatilho:** o db push no remoto foi aplicado (18 migrations, conferido pelo
usuario). Antes de usar o remoto, montaram-se as matrizes view x papel e
funcao x papel no LOCAL com dados ficticios completos, automatiza-las na
bateria, avaliar o revoke do SELECT de config_grants_permitidos, documentar —
e parar para revisao. Nada foi aplicado no remoto.  
  **[Correcao de 14/11/2026]** O schema da Fase 0 **foi** aplicado no ambiente
  hospedado em **12/11/2026 as 22:17**, **fora do Supabase CLI** (aplicacao
  manual); o historico `supabase_migrations.schema_migrations` **contem 21 versoes**
  (20261111000100 a 20261112001900) [correcao de 14/11/2026, Gate A]; e
  **nenhuma** aplicacao via `supabase db push` ocorreu ate 13/11/2026. A frase
  acima descreve o estado **na epoca da etapa** e fica registrada como esta.
  Detalhe: `docs/RELATORIO_FASE1_2_IMPLEMENTACAO.md` (item 19).

### 1. Fixture da matriz (00_preparacao)

Nova funcao `test_criar_fixture_matriz()` (chamavel pelo runner apos as
fixtures lancamentos/cond_b): persona conselho_fiscal (conselho@condA.test),
2 pendencias (uma ligada a unidade 11), 2 conciliacoes (CC divergente com
observacao; BENF conciliada), 2 contestacoes (sindico e auditor), 2 linhas
de serie historica, status_competencia com observacao. Idempotente.

### 2. Matriz view x papel (14 views, 6 personas) — resultado medido

Linhas devolvidas (dados ficticios do fixture):

| View | leitor | auditor | sindico | conselho | leitor B | sem vinculo |
|---|---|---|---|---|---|---|
| v_resumo_competencia_fundo | 2 | 2 | 2 | 2 | 0 | 0 |
| v_resumo_competencia_rubrica | 0 (gate) | 3 | 3 | 3 | 0 | 0 |
| v_resultado_bruto | 1 | 1 | 1 | 1 | 0 | 0 |
| v_resultado_liquido | 1 | 1 | 1 | 1 | 0 | 0 |
| v_resultado_liquido_por_fundo | 1 | 1 | 1 | 1 | 0 | 0 |
| v_cobertura_competencias | 4 (obs. NULL) | 4 | 4 | 4 | 4 (obs. NULL) | 0 |
| v_conciliacao | 2 (obs. NULL) | 2 | 2 | 2 | 0 | 0 |
| v_pendencias_resumo | 2 | 2 | 2 | 2 | 0 | 0 |
| v_serie_historica | 0 (gate) | 2 | 2 | 2 | 0 | 0 |
| v_importacao_resumo | 1 | 1 | 1 | 1 | 1 | 0 |
| v_transferencias_internas | 0 | 1 | 0 | 1 | 0 | 0 |
| v_duplicatas_candidatas | 0 | 1 | 0 | 0 | 0 | 0 |
| v_lancamentos_com_duplicata | 0 | 14 | 0 | 0 | 0 | 0 |
| v_contestacoes | 0 | 2 | 2 | 2 | 0 | 0 |

Observacoes finais:
- o leitor NAO recebe linha de detalhe nem coluna de unidade; as 4 views de
  detalhe devolvem 0 linhas para ele;
- o observacao (texto livre do auditor) chegava ao leitor em v_conciliacao
  e v_cobertura_competencias ("unidade 11 nao enviou extrato") — vazamento
  corrigido (so papel nominal ve);
- o limiar era IGNORADO nas views (a celula Multas, 2 unidades, R$ 30,00,
  chegava ao leitor mesmo com limiar 5) — corrigido;
- v_resumo_competencia_rubrica e v_serie_historica expostas ao leitor mesmo
  com granularidade_max = 'fundo' — corrigido (gate de granularidade).

### 3. Matriz funcao x papel (21 funcoes executaveis por authenticated) — achados

Dois RPCs estavam quebradas para QUALQUER chamador (o caminho feliz nunca
executou em ambiente nenhum) e uma escrita nao tinha permissao:

1. **fn_aprovar_staging** — literais de enum sem cast em INSERT ... SELECT
   ("criterio is of type criterio_duplicata but expression is of type
   text"): a importacao NUNCA funcionou. VALUES coerciona literal; SELECT
   nao. Corrigido com casts explicitos.
2. **fn_reconciliar_competencia** — "on conflict (competencia_id, fundo_id)"
   ambiguo vs RETURNS TABLE; e coalesce(diferenca_creditos, 0) no UPDATE
   comparava a VARIAVEL de retorno (NULL) em vez da coluna. Corrigido com
   "on conflict on constraint conciliacoes_unica" e qualificadores c.
3. **fn_registrar_pendencia** — SEM nenhuma validacao de papel: qualquer
   autenticado gravava pendencia em QUALQUER condominio (escrita
   cross-tenant). Agora exige auditor no condominio pedido.
4. **fn_responder_contestacao** — typo "entidad" no INSERT em auditoria_log:
   42703 para qualquer chamador. Corrigido.
5. **fn_gerar_url_anexo** — (a) id inexistente devolvia P0002, enumerando
   existencia de anexo; agora 42501 uniforme. (b) chamava
   storage.create_signed_url(), funcao que NAO EXISTE no schema storage
   (URLs assinadas sao da Storage API, fora do Postgres). Reescrita como
   porteiro: valida a permissao, registra o acesso e devolve o CAMINHO; a
   URL assinada sera criada no front pelo supabase-js (a policy de
   storage.objects ja autoriza). Contrato muda (returns text = caminho) —
   aceito porque nao ha front ainda; revisar no desenvolvimento.
6. Todas reforcadas com papel ANTES da existencia: papel insuficiente recebe
   SEMPRE 42501, inclusive com ids falsos (regra de uniformidade, sem vazar
   existencia de registro).

### 4. Correcoes em migrations novas (nenhuma migration antiga editada)

- 20261112001700_fase0_rpc_permissao.sql: itens 1-5 acima.
- 20261112001800_fase0_views_limiar.sql: gate de granularidade
  (rubrica/serie), limiar lido de config_visibilidade nas colunas de
  dinheiro (0 < unidades < limiar -> NULL + suprimido=true), observacao so
  para papel nominal. Create or replace preserva as colunas e adiciona
  qtd_unidades/suprimido nas views de dinheiro; "create or replace" das
  views, com REVOKE/GRANT reemitidos.
- 20261112001900_fase0_revoga_grants_permitidos.sql: authenticated sem
  NENHUM privilegio na config_grants_permitidos (a 016 ganhou a remocao da
  linha e do grant para builds do zero). O drift continua lendo como
  postgres; a policy foi apagada.
- 01600 editada para build limpo (remove linha + policy + grant).

### 5. Automatizacao — bateria a 220

- 06_matriz_views.test.sql (55 verificacoes): as 14 views x 6 personas,
  com o limiar testado (auditor limiar 5 temporario -> celula Multas
  suprimida; restaurado limiar 0), observacao mascarada para o leitor,
  cross-tenant B, sem vinculo, e colunas de v_pendencias_resumo.
- 07_matriz_funcoes.test.sql (76 verificacoes): as 21 funcoes x 6 personas,
  incluindo erro uniforme para papel insuficiente com id falso, e os
  caminhos felizes (fn_aprovar_staging, fn_reconciliar_competencia,
  fn_gerar_url_anexo, fn_responder_contestacao passam apos as correcoes).
- 00_preparacao.test.sql: test_criar_fixture_matriz() (grants refeitos para
  pendencias/conciliacoes/contestacoes/status_competencia/serie) e runner
  atualizado.
- Resultado: 220 verdes, BUILD OK (55+76 pgTAP + drift 7 + auditoria de
  migrations + encoding + 33 e2e).

### 6. Teste remoto colatil — 05_drift_grants_remoto.sql

Versao T41-T46 com ESCOPO FIXO no T46 (postgres + app_owner), SEM variaveis
do psql, somente leitura (uma tabela TEMPORARIA de sessao), resultado em
tabela ok/falha por teste + tabela de resumo. Testavel localmente (rodou 6/6
ok). Documentado no DEPLOY_REMOTO.md §5.1.1 (SQL Editor) — §5.1.2 mantem o
psql como alternativa.

### 7. Seed FORA do remoto (decisao do usuario, 12/11/2026)

- §4.5 reescrito: o seed NUNCA sobe; o condominio real + membros entram por
  um script de inicio separado, quando o importador estiver validado no
  local.
- §5.2/§5.3 adiados (sem dados no remoto); §1.2 e §8 (fluxo rapido)
  atualizados; checklist §5.4 sem a linha de seed e com "21 migrations".
- Tabela §4.4: migrations 19, 20, 21 adicionadas (21 no total).

### 8. Documentacao

- SEGURANCA_RLS.md: nova secao §3.5 (matrizes medidas, correcoes,
  limitacoes e esclarecimentos); §3.2 com a linha de rubrica atualizada.
- DIARIO_DE_BORDO.md: esta entrada.

### 9. Em aberto (decisao do usuario; NAO alterado sem revisar)

- Sindico x v_transferencias_internas: view restringe a auditor+conselho;
  o §3.4 diz "R (proprio)" — decidir a superficie desejada.
- Conselho x duplicatas: o §3.4 aponta "fn_duplicatas", que nao existe;
  a view e auditor-only. Decidir.
- Contestacoes visiveis a auditor+sindico+conselho (todos os papeis
  nominais) — comportamento atual, registrado.
- fn_gerar_url_anexo mudou o contrato (devolve caminho): revisar no
  desenvolvimento do front (createSignedUrl + policy de storage).
- Varredura de dado real nos docs (42 valores R$, 3 NFs, 160 nomes) —
  ainda pendente de decisao.

### Estado atual

220 verdes, BUILD OK. Remoto: nada aplicado nesta etapa. As 3 novas
migrations (01700, 01800, 01900) ficam locais ate a revisao do usuario —
a opcao de aplicar depois e o push do usuario, pelo runbook do §4.  
  **[Correcao de 14/11/2026]** O schema da Fase 0 **foi** aplicado no ambiente
  hospedado em **12/11/2026 as 22:17**, **fora do Supabase CLI** (aplicacao
  manual); o historico `supabase_migrations.schema_migrations` **contem 21 versoes**
  (20261111000100 a 20261112001900) [correcao de 14/11/2026, Gate A]; e
  **nenhuma** aplicacao via `supabase db push` ocorreu ate 13/11/2026. A frase
  acima descreve o estado **na epoca da etapa** e fica registrada como esta.
  Detalhe: `docs/RELATORIO_FASE1_2_IMPLEMENTACAO.md` (item 19).
---
## 2026-11-13 - Etapa 8: decisoes dos 4 pontos em aberto + protecao ESTRUTURAL contra funcao quebrada; auditoria das migrations 01700/01800/01900; bateria a 267

**Gatilho:** o usuario decidiu os 4 pontos em aberto da Etapa 7 e pediu duas
coisas novas: (5) uma protecao estrutural para que funcao com caminho feliz
quebrado nao passe mais na bateria; (6) revisao com auditor estatico das 3
migrations novas, com prova de idempotencia. Nada foi aplicado no remoto.  
  **[Correcao de 14/11/2026]** O schema da Fase 0 **foi** aplicado no ambiente
  hospedado em **12/11/2026 as 22:17**, **fora do Supabase CLI** (aplicacao
  manual); o historico `supabase_migrations.schema_migrations` **contem 21 versoes**
  (20261111000100 a 20261112001900) [correcao de 14/11/2026, Gate A]; e
  **nenhuma** aplicacao via `supabase db push` ocorreu ate 13/11/2026. A frase
  acima descreve o estado **na epoca da etapa** e fica registrada como esta.
  Detalhe: `docs/RELATORIO_FASE1_2_IMPLEMENTACAO.md` (item 19).

### 1. As 4 decisoes, aplicadas no documento

1. **Sindico continua sem ver v_transferencias_internas.** O §3.4 do
   SEGURANCA_RLS.md foi corrigido para refletir o codigo (a view e restrita
   a auditor + conselho fiscal) e a linha marca "reavaliar quando o papel
   sindico for ativado".
2. **Conselho continua sem ver duplicatas.** A referencia a "fn_duplicatas"
   (funcao que nunca existiu) saiu do documento; a superficie real (view,
   auditor-only) esta escrita, marcada "a liberar quando o papel for
   ativado".
3. **Contestacoes visiveis a todos os papeis nominais: aceito** como
   comportamento intencional — nota na tabela do §3.4.
4. **fn_gerar_url_anexo: novo contrato aceito** (porteiro: valida o papel,
   registra o acesso, devolve o caminho; a URL assinada nasce na Storage
   API). A limitacao ficou documentada como **E10** (etapa de anexos): o
   acesso do leitor a anexo so entra no acesso_log se passar pela funcao; a
   Storage API pode ser chamada direto e nesse caminho o acesso nao e
   registrado. A policy de storage.objects continua autorizando — o que
   falta e a trilha de auditoria (decisao na etapa de anexos).

### 2. Item 5 — protecao estrutural (08_cobertura_funcoes.test.sql)

O caso que motivou: fn_aprovar_staging e fn_reconciliar_competencia estavam
quebradas desde a criacao e a bateria passava — nenhum teste exercitava o
CAMINHO FELIZ delas.

Regras novas (arquivo 08, roda depois da bateria, como postgres):
1. TODA funcao de producao do schema public precisa de um caso: caminho
   feliz + negacao. Funcao nova sem caso => BUILD QUEBRADO. A lista de
   exclusao e explicita (test_*, fn_log_escrita, fn_purgar_acesso_log e os
   fn_revogar_* — que sao de migration).
2. O caminho feliz precisa EXECUTAR: prova dupla (resultado da chamada +
   pg_stat_user_functions).
3. A negacao precisa devolver o mesmo erro de permissao (42501) ou, nas
   funcoes de leitura sem permissao negativa, o resultado vazio/false.

Instrumentacao: o runner liga `track_functions = 'all'` (ALTER SYSTEM, no
superuser local supabase_admin — o postgres local NAO e superuser) antes da
bateria, zera os contadores, e desliga no fim.

Limitacoes do pgstat (medidas e documentadas no proprio arquivo): chamada
que termina em ERRO nao entra em pg_stat_user_functions; transacao que
ABORTA descarta as stats pendentes. Por isso a prova de "sucesso" vem das
stats e a de "negacao" vem do SQLSTATE capturado — e por isso os blocos do
arquivo sao separados (o que prova a execucao COMMITTA antes do bloco que
pode levantar a excecao final).

Validacao negativa da propria protecao (local, 13/11/2026):
- quebrar fn_usuario_atual => o build acusa o caminho feliz E a propagacao;
- criar funcao nova sem caso => o build acusa "funcao sem caso de cobertura";
- restaurar => build verde.

### 3. Item 6 — auditoria das migrations 01700/01800/01900

- Auditor estatico (audita_migrations.py): 21 migrations, 90 objetos com
  REVOKE explicito de anon/authenticated (e de public, nas funcoes) — OK.
- Idempotencia: as 3 migrations foram reaplicadas e o snapshot textual do
  schema public (definicoes + grants, 92 linhas) ficou IDENTICO (hash
  igual, zero diferencas). A verificacao virou automatica no runner
  (secao "idempotencia"): reaplica e compara — build quebrado se mudar.
- Grants conferidos no banco: as 5 funcoes da 01700 e as 8 views da 01800
  tem REVOKE de public/anon/authenticated e GRANT apenas para authenticated;
  anon nao tem NADA; PUBLIC nao tem nada; a 01900 nao concede nada.

### 4. Achado colateral: o runner corrompia acentos dos arquivos

A verificacao de idempotencia falhou na primeira tentativa porque o
PowerShell 5.1 escreve texto no pipe na codificacao do console (ANSI) e o
Get-Content sem -Encoding le como ANSI: todo acento dos arquivos SQL
virava "?" no banco. Nao quebrava logica (eram comentarios), mas quebrava a
comparacao de definicoes. Corrigido: os arquivos agora vao ao banco por
`docker cp` + `psql -f` (bytes integros); o pipe ficou so para SQL inline
ASCII. Os regexes do runner tambem foram ajustados para o prefixo
"psql:<arquivo>:<linha>:" que o psql emite com -f.

### 5. Estado

- Bateria: **267 verdes, BUILD OK** (55+76 pgTAP das matrizes + 47 pgTAP
  antigos + 7 drift + 1 auditoria de migrations + 1 varredura de encoding +
  33 e2e + 45 cobertura de funcoes + 1 idempotencia + 1 instrumentacao).
- Documentacao: SEGURANCA_RLS.md §3.4 (decisoes), §3.5.4/§3.5.5 (decisoes
  + E10), §11.5 (cobertura estrutural), §11.6 (idempotencia) e checklist
  §12 (gate de granularidade/limiar nas views, observacao so para papel
  nominal, caso de cobertura obrigatorio).
- Remoto: nada aplicado. As 3 migrations da Etapa 7 continuam locais ate a
  revisao do usuario.  
  **[Correcao de 14/11/2026]** O schema da Fase 0 **foi** aplicado no ambiente
  hospedado em **12/11/2026 as 22:17**, **fora do Supabase CLI** (aplicacao
  manual); o historico `supabase_migrations.schema_migrations` **contem 21 versoes**
  (20261111000100 a 20261112001900) [correcao de 14/11/2026, Gate A]; e
  **nenhuma** aplicacao via `supabase db push` ocorreu ate 13/11/2026. A frase
  acima descreve o estado **na epoca da etapa** e fica registrada como esta.
  Detalhe: `docs/RELATORIO_FASE1_2_IMPLEMENTACAO.md` (item 19).

### 6. Pendencias

- **E10 (etapa de anexos)**: fechar a trilha de auditoria do acesso do
  leitor a anexos (hoje so passa pela fn_gerar_url_anexo; chamada direta da
  Storage API nao e registrada).
- Reavaliar sindico x transferencias e conselho x duplicatas quando esses
  papeis forem ativados.
- Varredura de dado real nos docs (42 valores R$, 3 NFs, 160 nomes de
  arquivo) — ainda pendente de decisao.
- Revisao do usuario antes de qualquer coisa no remoto.
---
## 2026-11-13 - Etapa 9: sanitizacao do repositorio (valores, NFs, nomes de arquivo, razoes sociais) e reescrita do historico

**Gatilho:** antes de qualquer push ao GitHub, o usuario pediu a sanitizacao
definitiva do repositorio e do historico. Nada foi enviado a servico externo;
nada foi empurrado; nenhum remote foi configurado.

### 1. Backup do historico (PRIMEIRO, antes de tocar em qualquer arquivo)

```
~\.opencode\backups\anperez_condominios-HISTORICO-ORIGINAL-20261113-131552.bundle
```

- Fora do repositorio e fora de qualquer pasta sincronizada com nuvem
  (o OneDrive do perfil fica em ~\OneDrive; o bundle NAO esta
  la de proposito — ele contem o dado real).
- `git bundle create ... --all` + `git bundle verify`: "The bundle records a
  complete history" (2 refs: main e HEAD; 1,72 MB).
- Junto dele ficaram as ferramentas da sanitizacao (ver §6).

### 2. Metodo: minerar antes de trocar

Nao troquei nada "no olho". O caminho foi:

1. **Mineria**: extrai do repo todo numero monetario (BR e plano), numero de
   NF, nome de arquivo e razao social; classifica como real/ficticio pela
   frequencia (valor que aparece tambem em migrations/tests/seed e do
   fixture sintetico; valor que so aparece nos docs veio do dado real).
   Resultado: 220 candidatos a valor real, 213 nomes de arquivo distintos,
   20 entidades (condominio, fornecedores, banco, concessionarias).
2. **Mapa** de equivalencias ficticias coerentes (197 chaves).
3. **Aplicacao** em todo arquivo de texto do repo (docs, seed, migrations,
   testes, ferramentas) e nas copias sincronizadas em `plan\`.
4. **Verificador** independente (patterns do dado real) rodado em 3 camadas.

### 3. O que foi substituido (476 ocorrencias em 13 arquivos)

⚠️ **Este registro NAO reproduz os valores reais** — citar o valor original
aqui o colocaria de volta no repositorio. A lista completa dos padroes
substituidos esta na ferramenta, **fora do repo**, em
`~\.opencode\backups\sanitiza.py`.

| Categoria | Virou |
|---|---|
| Valor monetario real (caso de nota fiscal, parcela de piscina, reposicao de caixa, correcao monetaria, soma das transferencias) | valor plausivel do mesmo porte, sem relacao com o original |
| Valor dos blocos de exemplo (planilha-resumo, extrato) | valores redondos com a **mesma aritmetica** do bloco original |
| Numero de nota fiscal (3 no total, mais as que apareciam em lista) | `NF-2xx` / `Doc-2xx` (distincao entre elas preservada: a logica do doc depende de "mesma NF em duas contas") |
| Nome de arquivo com o nome do condominio (`..._condominio_...`) | `extrato_AAAA-MM.xls` |
| Nome de arquivo com fornecedor ou concessionaria | `concessionaria_energia_AAAA-MM.pdf`, `fornecedor_*.xlsx` |
| Nome de arquivo de planilha-resumo e de balancete | `planilha-resumo.xlsx`, `balancete_AAAA-MM.pdf` |
| Razao social do condominio | `CONDOMINIO EXEMPLO` |
| Razao social de fornecedor / concessionaria / banco | `FORNECEDOR EXEMPLO`, `CONCESSIONARIA ENERGIA/GAS/AGUA`, `BANCO EXEMPLO` |
| Referencia de documento no historico do extrato | `RC.ATR.UN.0000xx` + `RC.000000xx` |
| Unidade citada como exemplo (fora da faixa do fixture) | `unidade 42`, `unidade 17` |

**A aritmetica dos exemplos foi preservada de proposito** (o doc ainda fecha):
- planilha-resumo: saldo anterior + creditos - debitos = saldo, nas cinco linhas
  do bloco (todas batem ao centavo);
- extrato: saldo inicial - debito total + credito total = saldo final;
- tabela de divergencias: a composicao por fundo soma exatamente a diferenca
  declarada, nas quatro linhas da tabela.

**Ficaram de fora (e por que):** os valores do fixture sintetico (1.000,00,
30,00, 50,00, 1.030,00 e companhia — precisam bater com os testes); as
tolerancias do sistema (0,00 / 0,01 / 0,50); numeracao de secao, versao de
Python, contagem de linhas e tamanho de arquivo (metadado estrutural, sem
identificador); os codigos de conta do plano (rubricas e fundos sao as
mesmas do seed ficticio); o nome do app antigo (software, nao dado).

### 4. Bug encontrado no caminho (e corrigido)

A primeira aplicacao reescreveu **todos** os arquivos de CRLF para LF
(`read_text` traduz CRLF->LF na leitura) — o diff passou a mostrar 5.783
linhas alteradas em vez de 240. Corrigido lendo com `newline=""` e
reescrevendo igual; o diff ficou minimo e as quebras de linha foram
preservadas. Vale a regra: **qualquer edicao em lote de arquivo versionado
precisa preservar a fin de linha** (o repo e CRLF).

### 5. Reescrita do historico (item 3 do pedido)

Sem remote, o historico foi reescrito a partir do estado sanitizado, com um
**commit raiz** e arvore atual:

```powershell
git checkout --orphan sanitizado
git add -A
git commit -m "ANPEREZ CONDOMINIOS - Fase 0 (historico reiniciado com estado sanitizado) ..."
git branch -D main
git branch -m sanitizado main
git reflog expire --expire=now --all
git gc --prune=now --aggressive
```

Resultado: `git log --oneline` mostra **1 commit** (7252e22) e o banco de
objetos tem **64 objetos = 64 alcancaveis** (nenhum objeto orfao do
historico antigo sobreviveu).

### 6. Prova: varredura em 3 camadas (tudo zero)

1. **Arvore de trabalho**: 0 ocorrencias (o verificador achava 503 no
   arquivo original — o detector funciona).
2. **Patch de todo o historico** (`git log --all -p`): 0 ocorrencias.
3. **Todos os blobs do banco do git** (64 objetos, 54 blobs): 0 ocorrencias.
   - Exclusao: o blob binario do `logo.png` — sequencias de letras num PNG
     aparecem por acaso nos bytes, e nao sao dado.

**As ferramentas nao foram versionadas de proposito**: o verificador
contem a LISTA dos valores reais — versiona-la seria colocar o dado real
de volta no repo. Ficaram em
`~\.opencode\backups\` (varre_dado_real.py, sanitiza.py,
mina_valores.py), junto do bundle.

### 7. Bateria

**267 verdes, BUILD OK** com o repositorio sanitizado (o seed e as
migrations mudaram: o alias da aplicacao financeira no seed passou a
`APLICACAO BANCO EXEMPLO`, e os comentarios das migrations com o valor real
foram ajustados) — com
`supabase db reset` + bootstrap + `run_tests.ps1` do zero.

### 8. Estado e comandos prontos (NAO executados)

- Repositorio: 1 commit raiz, arvore sanitizada, **sem remote** (nao ha
  `git remote -v`), nada empurrado.
- O bundle com o historico original contem dado real: ele NAO deve ir para
  nuvem nem para o GitHub.

Proximos passos (para quando o usuario autorizar):

```powershell
# 1. conferir que nao ha remote e que o estado esta limpo
git remote -v
git status --short
git log --oneline

# 2. (opcional, recomendado) conferir de novo antes de publicar
python ~\.opencode\backups\varre_dado_real.py G:\Anperez_Condominios

# 3. configurar o remote PRIVADO e publicar
git remote add origin https://github.com/andreperez27/Anperez_condominios.git
git ls-files | Select-String -Pattern '\.(xls|xlsx|xlsm|csv|pdf|db|sqlite)$'
git push -u origin main

# 4. conferir no GitHub que o repositorio esta PRIVATE antes do push
#    (Settings > General > Danger Zone > "Change repository visibility")
```

### 8.1 PUBLICACAO (13/11/2026, depois da sanitizacao)

O usuario confirmou que o repositório está **PRIVADO** e passou a URL; a
publicação foi feita com o conteudo sanitizado:

```powershell
git remote add origin https://github.com/andreperez27/Anperez_condominios.git
git ls-remote origin          # autenticou; repositorio remoto estava VAZIO
git push -u origin main       # * [new branch] main -> main
```

Resultado no remoto: `refs/heads/main` = `bbac3c7` (2 commits: a raiz
sanitizada e o diario), **54 arquivos**, **nenhum arquivo de dado**, e o
**bundle nao publicado**.

Prova de que o que foi publicado esta limpo: a arvore foi extraida do
proprio `origin/main` (`git archive`) e varrida — **0 ocorrencias** de
valor, NF, nome de arquivo, razao social ou referencia de documento reals
(o patch do historico publicado tambem: 0).

O bundle com o historico ORIGINAL **nao foi para o GitHub** — ele contem o
dado real e continua em `~\.opencode\backups\`, esperando uma
copia em disco externo.

### 9. Pendencias

- O bundle com o historico original precisa de uma copia em disco externo
  (ele contem dado real; nao deve ficar so nesta maquina).
- Varredura de dado real nos docs: **concluida** nesta etapa (os 42
  valores, 3 NFs e os nomes de arquivo foram trocados por equivalentes
  ficticios coerentes).
- As 3 migrations da Etapa 7 (01700, 01800, 01900) continuam locais,
  aguardando revisao para irem ao remoto.
- E10 (trilha de auditoria do acesso a anexos) e as decisoes de papel do
  §3.5.4 seguem em aberto.
---

## 2026-11-13 - Etapa 10: FASE 1 do Plano de Correcoes Pos-Auditoria V2.2 (A1, A5, A2, A7) + bootstrap; bateria a 294

O usuario autorizou explicitamente a **Fase 1** do Plano V2.2
(`~\.opencode\plan\PLANO_CORRECOES_POS_AUDITORIA_V2_2.md`):
A1 (RLS de `pendencias`), A5 (agregacoes que devolviam NULL), A2 (policy de
UPDATE dos anexos), A7 (privilegios de `anon` no Storage) e o bootstrap
correspondente. **Nada** de A3, A4, A6, B1, D5, D7 ou front-end.

Relatorio completo (12 itens, com todas as evidencias):
`docs/RELATORIO_FASE1_POS_AUDITORIA.md`.

### 1. Estado inicial e protecao do ambiente

- HEAD `ad2881c` (`ad2881cd0e0af1b157f9d059298cac356301a209`), `git status` limpo.
- 21 migrations existentes; as 4 novas usam o prefixo novo `2026111300` (sem colisao).
- Banco local `supabase_db_anperez_condominios` up (healthy). **Nenhuma** migration foi
  aplicada no remoto; **nenhum** commit, push ou deploy foi feito.

### 2. As 4 migrations da Fase 1

- `20261113002000_fase0_rls_pendencias.sql` (A1): em `20261111001000`, o comando
  `alter table public.pendencias enable row level security;` ficou colado ao comentario
  e virou texto — o RLS nunca foi ativado e as 2 policies ficaram **inertes**. A
  migration ativa o RLS (o FORCE ja estava). Nao ha GRANT em `pendencias`, entao o
  comportamento observavel nao muda hoje: o que muda e que a policy **passa a valer**.
- `20261113002100_fase0_agregados_coalesce.sql` (A5): as 5 views financeiras somavam
  `sum(l.valor) filter (...)` sem `coalesce`; filtro que nao casa nenhuma linha devolve
  NULL, e `credito - NULL = NULL`. As definicoes foram **geradas programaticamente** a
  partir da 01800 (so o `coalesce` muda; a lista de colunas e identica, exigencia do
  `create or replace view`), com `revoke`/`grant` explicitos das 5 views.
- `20261113002200_fase0_storage_policy_update.sql` (A2): `UPDATE` no bucket passa a
  exigir papel de auditor (espelhando `INSERT` e `DELETE`), com `WITH CHECK` explicito.
  **Reclassificacao de ALTO para MEDIO**: sem `WITH CHECK`, o proprio `USING` vira
  `WITH CHECK` implicito no Postgres — o cruzamento entre condominios ja era
  impossivel; o defeito real era integridade de evidencia e incoerencia de regras.
- `20261113002300_fase0_storage_privilegios_anon.sql` (A7): mede o ACL, tenta revogar,
  **verifica o catalogo depois** e registra o resultado real — `NOTICE` se saiu,
  `WARNING` com o ACL remanescente se NAO saiu. Nunca simula sucesso.

### 3. Decisoes tecnicas que mudaram o plano

- **A7: a origem do privilegio do `anon` e um GRANT EXPLICITO do template do Storage**
  (grantor = `supabase_storage_admin`), e nao um default privilege. O `postgres` nao
  tem CREATE no schema `storage` e nao e o owner → **nao pode revogar**. Quem pode, no
  local, e o `supabase_admin` (superuser) — por isso a revogacao esta no **bootstrap**.
- **A7: a protecao efetiva e o RLS**, nao o privilegio de tabela: as 4 policies do
  bucket sao `to authenticated` e nao ha policy nenhuma para `anon`/`public` no schema
  `storage` → o `anon` nao le nem escreve nada no bucket, mesmo com o privilegio.
  Distincao registrada: **privilegio residual** (pode sobrar) x **exposicao efetiva**
  (zero, medida).
- **B11 e falso positivo**: `membros_leitura_proprio` ja e `(perfil_id =
  fn_usuario_atual())` → o menor privilegio ja era aplicado. Virou teste de regressao.
- **A4**: `v_resultado_liquido` consolidada esta correta (o giro se cancela); a errada e
  `v_resultado_liquido_por_fundo` (elimina uma ponta, nao o par) → Fase 2.

### 4. Bootstrap

- `00-zerar_privilegios_padrao.sql`: nova secao `storage` — revoga
  `insert/update/delete` do `anon` em `storage.objects` e `storage.buckets`, revoga os
  default privileges de `anon` para `supabase_storage_admin` e `supabase_admin` (os
  papeis que realmente criam objeto no schema) e **verifica o catalogo** depois.
- `01-zerar_privilegios_remoto.sql`: a mesma tentacao no hospedado, com `WARNING`
  explicito sobre a limitacao de propriedade do `postgres` e a consulta das policies
  expostas.
- `reset_local.ps1`: passou a enviar os SQL por `docker cp` + `psql -f` (o pipe do
  PS 5.1 escrevia o texto na codificacao do console e todo acento chegava corrompido).
- **Comprovado**: depois de `supabase stop`/`start`, a plataforma reaplica o GRANT do
  `anon` e o bootstrap refaz a revogacao (o bootstrap e idempotente e precisa rodar
  depois que o ambiente esta de pe).

### 5. Achado NOVO (nao estava no plano): o UPSERT do storage-api exige registro previo

Medido e explicado (fonte: `src/backend/rewrite/rowsecurity.c` do Postgres 17):

- `INSERT ... ON CONFLICT DO UPDATE` exige `SELECT` no alvo e o Postgres **reutiliza as
  policies de SELECT como verificacao de INSERT**, avaliadas contra a **linha nova**;
- a policy de leitura do bucket exige `fn_anexo_acessivel(name)`, que so e verdadeiro
  quando o caminho **ja tem registro** na tabela `anexos`;
- logo: subir um objeto **novo** pelo storage-api (que envia `x-upsert: true`) e
  **recusado (403) mesmo pelo auditor**; objeto com registro passa normalmente.

Consequencia pratica (restricao de uso, nao falha de seguranca — o objeto sem registro
fica invisivel para todos de qualquer jeito): o fluxo do front tem de ser
**registrar o anexo -> subir o arquivo**. O e2e de storage cobre os dois casos.

### 6. Como a visibilidade do storage funciona (medido)

Um objeto so e visivel se tiver **registro** em `anexos`. Sem registro, o `UPDATE` do
leitor afeta **0 linhas, sem erro** — o que muda a forma de testar a policy A2: o
teste mede **linhas afetadas** (funcoes `pg_temp`) em vez de esperar excecao.

### 7. Testes

- `supabase/tests/09_cobertura_fase1.test.sql` (novo, pgTAP, 14 asserts):
  T-RLS-TODAS, T-MEMBROS-1/2/3, T-SEM-DEB, T-SEM-CRE, T-SOMA-FUNDOS, T-SOMA-ZERO,
  T-BRUTO-LIQ, T-ANX-LEI, T-ANX-DEL, T-ANX-AUD, T-ANX-XC, T-ANON-POL.
- `supabase/tests/e2e_storage_fase1.py` (novo, API HTTP real, 13 verificacoes):
  upload com e sem registro, PUT/DELETE do leitor, substituicao do auditor, escrita em
  outro condominio, download do anexo liberado, `anon` (download e listagem) e cleanup.
- Bateria completa: **294 verificacoes, BUILD OK** (baseline 267 → +27).

Correcoes de build feitas no caminho (todas dentro do escopo): `run_tests.ps1`
normalizado para ASCII puro (o PS 5.1 le `.ps1` sem BOM como ANSI); lista de
idempotencia completada com as 7 migrations em ordem cronologica (a 01800 recria as
views **sem** o `coalesce` e a 02100 recria **com** — sem a 02100 na lista, a
reaplicacao tirava o `coalesce` e a verificacao acusava "reaplicacao mudou o estado");
`revoke`/`grant` explicitos acrescentados na 02100 (exigencia do auditor estatico).

### 8. Resultado em numeros (A5)

```text
      fundo       | sem_coalesce | com_coalesce | creditos
------------------+--------------+--------------+----------
 BENFEITORIAS     |              |            0 |    50.00   <- antes: NULL
 CONTA CONDOMINIO |        50.00 |        50.00 |  1030.00
```

Soma dos saldos por fundo = **1030** = consolidado **1030** (antes: 980 contra 1030 —
uma divergencia silenciosa de R$ 50, sem erro em lugar nenhum).

### 9. Estado do Git (fim da etapa)

HEAD `ad2881c` **inalterado**; working tree com 4 arquivos modificados e 7 novos
(4 migrations, 2 testes, este relatorio). **Sem commit, push ou deploy.** O diario e
o relatorio nao contem dado do condominio (varredura de encoding: 0 problemas).

### 10. Pendencias

- Aguardando **avaliacao do usuario** do relatorio da Fase 1 antes de qualquer Fase 2.
- As 3 migrations da Etapa 7 (01700, 01800, 01900) e as 4 da Fase 1 continuam
  **locais**, aguardando revisao para irem ao remoto.
- `anon` mantem `SELECT` em `storage.objects` (concessao da plataforma, mantida de
  proposito — revogar quebraria o mecanismo de bucket publico); sem policy para
  `anon`, a exposicao efetiva e zero.
- E10 (trilha de auditoria do acesso a anexos) e as decisoes de papel do 3.5.4 seguem
  em aberto.
---

## 2026-11-13 - Etapa 11: FASE 1.1 - complemento de seguranca e cobertura do Storage (M-1, M-2, B-2, B-3, B-4); bateria a 302

O usuario autorizou a **Fase 1.1** do plano
(`~\.opencode\plan\PLANO_FASE1_1_POS_AUDITORIA.md`), que
implementa os achados da auditoria complementar: M-1 (`storage.buckets` fora da
revogacao), M-2 (sem teste de ACL do `anon`), B-2 (verificacao incompleta na
`02300`), B-3 (default privilege latente do `postgres`) e B-4 (variavel morta).
**B-1, M-3 e P-1 foram adiados** com os criterios registrados no plano.

Relatorio completo: `docs/RELATORIO_FASE1_1_POS_AUDITORIA.md`.

### 1. Decisoes implementadas

| Decisao | O que foi feito |
|---|---|
| D-1 | migration complementar `20261113002400`; a `02300` **nao** foi reescrita (so a remocao de `v_mudou`, B-4) |
| D-2 | novo escopo `escopo_storage` (`estrito` no local, `plataforma` no remoto): T47/T48 estritos no local e informativos no remoto; T49, T50 e a medicao do acesso efetivo **estritos nos dois** |
| D-3 | T42 ampliado ao schema `storage`, com `DISTINCT` na agregacao (sem ele, `storage.objects`/`authenticated` agregaria `DELETE,DELETE,INSERT,...` - duas entradas de ACL - e acusaria drift inexistente) |
| D-4 | revogacao do default privilege do **proprio** `postgres` no schema `storage` (aplicavel no local e no hospedado, reversivel de forma identica) |
| D-6 | `fn_anexo_acessivel` **nao** foi alterada |

### 2. Migration 02400 (`fase0_storage_privilegios_anon_buckets.sql`)

Tres blocos, uma finalidade: (1) revogacao do `anon` **por privilegio e por
tabela** em `storage.objects` **e** `storage.buckets`, com 4 estados
(`REVOGADO`, `JA_NAO_EXISTIA`, `AINDA_PRESENTE`, `NAO_APLICAVEL`) e o ACL
antes/depois na evidencia; (2) revogacao do default privilege do `postgres` no
schema `storage`, com verificacao do `current_user` e do estado anterior e
posterior; (3) carga das 4 entradas do schema `storage` na lista de grants
permitidos (`config_grants_permitidos`, que ja era multi-schema desde a
migration 01600).

Nenhuma mensagem declara remocao sem comprovacao: o `NOTICE` de sucesso so
aparece quando o privilegio foi medido como ausente depois da operacao.

### 3. Bootstrap

- **local** (`00-zerar_privilegios_padrao.sql`): revoga o default do proprio
  `postgres` no schema `storage` e **amplia a verificacao** para 2 tabelas x 3
  privilegios + default privilege + policies (antes: 1 tabela, 1 privilegio).
- **remoto** (`01-zerar_privilegios_remoto.sql`): **paridade** - passa a tentar
  tambem `storage.buckets` (com o mesmo `WARNING` honesto quando o papel nao
  tem autoridade) e inclui a revogacao do default do `postgres` (que **e**
  aplicavel no hospedado, porque um papel sempre altera os proprios defaults).

### 4. Testes

- `05_drift_grants.test.sql` (local): T47, T48, T49, T50 + a medicao do
  **acesso efetivo** (a sessao troca o papel para `anon` e conta as linhas:
  zero). O escopo storage e passado por variavel de psql (`escopo_storage`).
- `05_drift_grants_remoto.sql`: o mesmo escopo, com T47/T48 **informativos** e
  T49/T50 estritos; o resumo passa a 11 verificacoes.
- `09_cobertura_fase1.test.sql`: +3 asserts (T-ANON-OBJ, T-ANON-BCK,
  T-DEFAULT-ANON) - `plan(17)`.
- `run_tests.ps1`: a `02400` entrou na lista de idempotencia e o snapshot
  ganhou um ramo para o schema `storage` - com as **policies** e os flags de
  RLS, e **nao** com o `relacl` cru (a plataforma reescreve os ACLs do storage
  a cada boot; compara-los geraria falso positivo de idempotencia).

### 5. Resultado

Bateria completa do zero (`db reset` com 26 migrations + bootstrap): **302
verificacoes, BUILD OK**. Baseline da Fase 1: 294 → **+8** (3 no `09` + 5 no
drift). **Nenhum teste removido, mascarado ou flexibilizado.**

Correcao durante a execucao: o primeiro uso do snapshot de idempotencia
falhou com `operator is not unique: "char" || unknown` (o `pg_policy.polcmd` e
do tipo `"char"` e exige cast explicito). Corrigido para `p.polcmd::text`; a
bateria passou na sequencia seguinte.

### 6. Evidencias (estado final do ambiente local)

- `anon` sem INSERT/UPDATE/DELETE em `storage.objects` **e** em
  `storage.buckets` (mantem SELECT, por decisao consciente: revogar o SELECT
  quebraria o bucket publico da plataforma; sem policy, o RLS nega tudo).
- `authenticated` e `service_role` **preservados** nas duas tabelas.
- 0 policies de storage para `anon`/`public`; o `anon` nao le **nenhuma** linha
  de `storage.objects` (exposicao efetiva = 0, medida).
- default privilege `postgres|storage|tabelas` **sem `anon=`** (antes:
  `anon=arwdDxtm`).
- lista permitida com as 4 entradas de `schema_nome='storage'`.

### 7. Limitacoes registradas

- `storage.buckets_analytics`: a plataforma concede `ALL` a `anon` (migration
  da plataforma `0038`); a tabela **nao tem policy** (RLS nega) e o ACL nao e
  reversivel pelo `postgres` (owner = `supabase_storage_admin`). Fora do
  escopo aprovado.
- O default privilege do `postgres` no schema `storage` continua concedendo
  acesso ao `anon` para **funcoes** e **sequencias** (o escopo aprovado cobre
  tabelas). Inerte: o `postgres` nao tem CREATE no schema `storage`.
- **Nao se deve afirmar que o remoto esta protegido por uma migration ainda nao
  aplicada**: no hospedado a revogacao da escrita do `anon` nao e aplicavel
  pelo `postgres`; a protecao efetiva la e o RLS.

### 8. Estado

HEAD `ad2881c` **inalterado**; 7 arquivos modificados e 9 nao rastreados (4
migrations da Fase 1 + a `02400` + 2 testes da Fase 1 + 2 relatorios). **Sem
commit, push ou deploy**; nenhuma migration aplicada no remoto; `.env` e
credenciais intactas.  
  **[Correcao de 14/11/2026]** O schema da Fase 0 **foi** aplicado no ambiente
  hospedado em **12/11/2026 as 22:17**, **fora do Supabase CLI** (aplicacao
  manual); o historico `supabase_migrations.schema_migrations` **contem 21 versoes**
  (20261111000100 a 20261112001900) [correcao de 14/11/2026, Gate A]; e
  **nenhuma** aplicacao via `supabase db push` ocorreu ate 13/11/2026. A frase
  acima descreve o estado **na epoca da etapa** e fica registrada como esta.
  Detalhe: `docs/RELATORIO_FASE1_2_IMPLEMENTACAO.md` (item 19).

### 9. Pendencias

- Revisar as **26** migrations antes de qualquer `db push` (nenhuma foi
  aplicada fora do ambiente local).
- Rodar o bootstrap remoto **depois** do `db push` e entao o drift remoto
  (esperado: 11 verificacoes, 0 falhas, 2 informativas).
- **D-5** (arquivar a auditoria complementar em `docs/`) continua **nao
  autorizado** - pendente de decisao.
- Proxima fase candidata: **modulo de anexos** (M-3 + P-1 + B-1) - e o
  bloqueador real do front-end: hoje nao ha caminho de API para registrar o
  anexo, e o upload em modo `upsert` exige registro previo.

---

## Etapa 12 — Fase 1.2 (saneamento pre-DB-Push): implementacao local

**Data:** 14/11/2026 · **Escopo desta etapa:** implementacao local, testes
locais e documentacao. **Nenhuma operacao no ambiente hospedado.**

### 1. O que foi feito

Cinco migrations novas (`02450`, `02500`, `02550`, `02600`, `02650`), dois
bootstraps atualizados, seis baterias de teste novas (71 asserções), o drift
corrigido (T49, T50, T43b, T44b), o runner com exit code dos e2e, a auditoria
estatica ampliada (`PUBLIC` proibido; allow-list da lista de grants) e a
documentacao (este relatorio + este diario).

- Integridade de tenant nas RPCs: `fn_aprovar_staging` passou a operar
  **apenas** sobre os `p_staging_ids` aprovados, com o tenant da **fonte**;
  ids alheios recusam a chamada inteira; `fn_registrar_pendencia`,
  `fn_classificar_lancamento` e `fn_decidir_duplicata` validam cada
  referencia contra o condominio.
- Duplicatas: comparacao pela **tupla** (nunca pela chave) e par **canonico**
  (`CHECK duplicatas_par_canonico`).
- Conciliacao: 4 estados reais (`sem_fonte`, `nao_aplicavel`, `divergente`,
  `conciliado`), tolerancia **por condominio** (`config_conciliacao`),
  historico **append-only** (`conciliacoes_historico`, com `txid`) e regra
  contra erro compensado (diferenca por item).
- Auditoria hibrida: camada 1 por **trigger** nas 12 tabelas de negocio, com
  **lista positiva** de campos (sem `valor`, `historico`, `documento`); camada
  2 (log semantico) com `txid`; correlacao por transacao. **Nao** e protecao
  contra administrador privilegiado — e integridade de aplicacao e
  auditabilidade.
- Privilegios: `app_owner` **sem** `CREATE` permanente (D5), `granularidade_ordem`
  sem grant inoperante (D4), `app_importador` **sem** nenhum privilegio de
  tabela (D8), 9 funcoes com owner `app_owner` (N9), purga do log de acesso
  com condominio obrigatorio e retencao individual (I).

### 2. Achado tecnico que corrige a premissa do plano (D6)

O `ALTER DEFAULT PRIVILEGES ... REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC`
**nao** remove o `EXECUTE` de `PUBLIC`: o default ACL e **mesclado** com o
default embutido do Postgres (que, para funcoes, e `owner + PUBLIC`), e um
item ausente significa "sem mudanca", nao "revogado". Medido no banco local:
a funcao nova nasce com `proacl = {=X/postgres, postgres=X/postgres, ...}`
e o `anon` a executa.

**Consequencia:** a janela e fechada pelo **revoke explicito por funcao**
(convencao do projeto, ja exigida pelo auditor estatico) e pela transacao
unica de cada migration no CLI — nao pelo default. O `T-WINDOW-1` foi
reescrito para medir a garantia que existe (0 funcoes de producao
executaveis por `PUBLIC`; 0 sem ACL explicita). Registrado em
`docs/RELATORIO_FASE1_2_IMPLEMENTACAO.md` (item 14).

### 3. Decisoes desta etapa

- **Cinco migrations, nao tres**: o `AGENTS.md` exige "uma migration, uma
  finalidade" e o escopo autorizado inclui conciliacao e auditoria hibrida;
  coube-las em `02500`/`02550` violaria a convencao. Ordem: 02450 -> 02500 ->
  02550 -> 02600 -> 02650.
- **Tolerancia de conciliacao por condominio** (default R$ 0,50), com
  fallback — decisao D3 do V3.
- **A lista de grants nao recebe linhas de `app_owner`**: ela documenta o que
  `anon`/`authenticated` podem ter (fonte do drift T42); os privilegios do
  `app_owner` diferem entre LOCAL e HOSPEDADO por decisao (D7) e compara-los
  tornaria o drift inconferivel.
- **`app_importador` ficou sem privilegio de tabela** (D8): os grants que ele
  tinha eram ineficais (FORCE RLS, sem policy) — prometiam acesso e nao
  entregavam nada.
- **Assimetria do `app_owner` documentada** nos dois bootstraps: os grants de
  escrita em 8 tabelas existem no local por causa dos helpers de teste; o
  hospedado nao os recebe; o minimo futuro sera concedido na mesma migration
  da RPC que exigir.

### 4. Resultado

- `supabase db reset`: **31 migrations** aplicadas do zero, sem erro;
  bootstrap local sem erro.
- Bateria completa: **373 verificacoes, BUILD OK** (os 302 checks anteriores
  preservados + 71 novos).
- Drift local: 14 verificacoes, 0 falhas (T49 corrigido, T50 com objeto de
  teste, T43b/T44b novos).
- Auditoria estatica e varredura de encoding: verdes.
- Idempotencia: 13 migrations reaplicadas sem alterar o estado.
- HEAD inalterado (`ad2881c`); 10 modificados, 21 nao rastreados; **sem
  commit, push ou deploy**.

### 5. Estado do ambiente hospedado (verificado em 13/11/2026 por leitura de
catalogo, sem escrita)

1. **Aplicacao manual do schema:** as 21 migrations da Fase 0 (`00100`–`01900`)
   foram aplicadas ao banco hospedado **fora do Supabase CLI**, em 12/11/2026
   as 22:17 (bucket `anexos` criado as 22:17:03; 16 linhas da lista de grants
   as 22:17:04).
2. **Ausencia de historico no CLI:** `supabase_migrations.schema_migrations`
   existe e esta **vazia**.
3. **Ausencia de `db push`:** nenhuma aplicacao via `supabase db push` ate
   13/11/2026.
4. **Migrations da Fase 1 ainda nao aplicadas:** `02000`, `02100`, `02200`,
   `02300`, `02400` e as da Fase 1.2 **nao** estao no remoto — assinaturas:
   `pendencias` sem `enable row level security`, as 5 views financeiras sem
   `coalesce` e a policy `anexos_atualizacao` sem exigir `auditor`.

   **[Correcao de 14/11/2026 - Gate A] SUPERADO:** os itens 1, 2 e 3 acima estao
   ERRADOS. A exportacao **data-only** do historico comprova **21 versoes**
   registradas (`20261111000100`...`20261112001900`), com as *statements* completas:
   o schema foi aplicado **via `supabase db push`** (corroborado pela Etapa 7
   deste diario: "o db push no remoto foi aplicado (18 migrations, conferido pelo
   usuario)"; 18 + `01700`/`01800`/`01900` = 21). **Consequencias:** o
   **`migration repair` das 21 versoes e DISPENSAVEL** e o proximo
   `db push --dry-run` deve listar **10** pendentes (nao 8). O item 4 continua
   VALIDO (as migrations da Fase 1 e 1.2 nao estao no remoto). Evidencia:
   `docs/RELATORIO_GATE_A_BACKUP_RESTAURACAO.md`; estado atual:
   `docs/DEPLOY_REMOTO.md` §0.2.
5. **Fase 1.2 tambem nao aplicada remotamente** (esta etapa e local).

As 9 entradas historicas deste diario que afirmavam "nada foi aplicado no
remoto" receberam **nota de correcao** (14/11/2026) — o texto original (que
descreve o estado na epoca) foi preservado, sem alterar fatos nem datas.

### 6. Pendencias

- **Proximas etapas, com autorizacao propria:** backup do remoto + ensaio de
  restauracao; bootstrap remoto; conferencia do estado remoto;
  `migration repair` das 21 versoes; `db push --dry-run`; `db push`.
- **Nao implementados nesta etapa** (fora da enumeracao 4.1–4.5 da
  autorizacao): script de inicio do condominio
  (`02_iniciar_condominio.sql`), FK composta cross-condominio e RPC de
  transicao de pendencias (D10).
- **D5** (arquivar as auditorias complementares em `docs/`) continua **nao
  autorizado**.
- Risco residual registrado: um fundo com pendencia de divergencia **aberta**
  nao volta a `conciliado` (promocao exige resolucao humana — RPC de P1/D10).

---

## Etapa 13 — Gate A: backup do ambiente hospedado e ensaio de restauracao

**Data/hora:** 14/11/2026, 14:17:44 -> 14:32 (-03:00) · **Fase 1.2**
**Escopo desta etapa:** backup verificavel do Supabase hospedado + ensaio de
restauracao em ambiente descartavel. **Nenhuma escrita no ambiente hospedado.**

### 1. Objetivo

Proteger o estado atual do ANPEREZ Condominios antes de qualquer alteracao no
ambiente hospedado: exportar estrutura e dados, provar por checksum que os
artefatos estao integros e **comprovar** que sao restauraveis em um banco
descartavel, isolado.

### 2. Artefatos gerados

Pasta (fora do repositorio — o `.gitignore` nao bloqueia `*.sql` de forma geral e
um dump do banco hospedado nao pode entrar no historico Git):

`G:\Anperez_Backups\gate_a_20261114_141744\`

| Arquivo | Bytes | SHA-256 |
|---|---|---|
| `01_public_schema.sql` | 182.707 | `A78C987E356A02B2997A00AA53D61332B1F218F48BC43E24FE319A9656B395CA` |
| `02_public_data.sql` | 7.243 | `E228E10E9194E10CD4751A318AF9CF141D3136BBEDB5BF048AE520A7639BB2AD` |
| `03_storage_schema.sql` | 118.422 | `60C70185E77D6800A48E8EBEDB72FEFE0562D9AEF526BA533C7F882761BE5DFD` |
| `04_storage_data.sql` | 2.218 | `AA5FF870EC9E3FB57490D6B3FE7F2E764D173E9BA37DF5CD95D8682EDB0CF525` |
| `05_migrations_history.sql` | 887 | `18B99FBBB3EC9FBB964BB255A56171329ACD99B6977ECE2ADDD89FDF5AA5105B` |
| `06_roles.sql` | 591 | `C79A577A2ABE071A3FB4ED4FCD3AE65F44A17A72B7660B4355F443C81A528AA4` |
| `07_migrations_history_data.sql` | 266.001 | `EBF0F8DAA423749B9447909199A71CB640A8028260701CEB5596C379E3B2FE7C` |
| `08_migrations_history_data_releitura.sql` | 266.001 | `56193B4A88691FBF3D92F34F614482CB0BA41BDB9BC01AF31075590FCB1D10AF` |
| `MANIFESTO_SHA256.csv` | 754 | — |

Total: **845.098 B** (8 artefatos + manifesto). Checksums conferidos **duas vezes**
(na geracao e apos o ensaio): **8/8 conferem, 0 divergencias**; nenhum arquivo vazio
ou truncado. `07` e `08` diferem apenas pelo token aleatorio `\restrict` do
`pg_dump` — normalizados, sao identicos.

### 3. Resultado do backup

Projeto: `aejuoiwxzzsxmhhizwau` (`anperez_condominios`), PostgreSQL hospedado
**17.11.0.018**, Supabase CLI **2.107.0**. Todos os 8 `supabase db dump --linked`
com **codigo de saida 0**.

O dump confirma o estado remoto ja registrado: **36 tabelas, 14 views, 27 funcoes,
26 enums, 53 policies, 35 `enable` + 36 `force` RLS, 45 indices, 171 constraints**;
bucket `anexos` criado em **12/11/2026 22:17:03** (25.624.800 B, privado); **16
linhas** em `config_grants_permitidos` e **zero** dado de negocio.

**CORRECAO DE PREMISSA (descoberta do Gate A):** o historico remoto
`supabase_migrations.schema_migrations` **NAO esta vazio** — contem **21 versoes**
(`20261111000100`…`20261112001900`) com as statements completas. A premissa
"historico vazio / aplicacao fora do CLI" (V4 D-10, V4.1 §5.1, relatorio da Fase 1.2
item 19, auditoria pos-implementacao e Etapa 12) vinha de um dump **estrutural**
(sem `--data-only`), que nao traz dados. **Consequencia:** o **Gate B
(`migration repair` das 21 versoes) e desnecessario** — elas ja estao registradas — e o
`db push --dry-run` deve listar **10** pendentes (`02000`…`02400`, `02450`, `02500`,
`02550`, `02600`, `02650`), nao 8. A correcao textual dos documentos que carregam a
premissa superada fica para a proxima etapa autorizada.

### 4. Resultado da restauracao (ensaio)

Ambiente: container descartavel `anperez_restore_gatea_20261114_142041`, imagem
`public.ecr.aws/supabase/postgres:17.11.0.018` (**mesma versao do hospedado**),
rede `none`, volume proprio, sem porta exposta — **nem o projeto remoto nem o banco
local do projeto foram usados como destino**.

- `psql -v ON_ERROR_STOP=1 --single-transaction` na estrutura: **exit 0, 0 erros**
- `psql -v ON_ERROR_STOP=1 --single-transaction` nos dados: **exit 0, 0 erros**
- Historico de migrations restaurado (`05` + `07`): **exit 0**, **21/21 versoes**
  identicas a origem;
- Re-dump da base restaurada comparado com o dump de origem:
  - objetos **36/14/27/26/53/45/171** — todos identicos, mesmos nomes;
  - RLS **35/35** e **36/36**; owners **36/27/14**; `GRANT` **171**; `REVOKE` **27**;
    `ALTER DEFAULT PRIVILEGES` **6**;
  - **SHA-256 dos corpos das funcoes identico** (`6a040034...2d821`);
  - **SHA-256 das definicoes das views identico** (`a2d6f520...303f25`);
  - dados: **16 linhas**, **ids identicos** e **tuplas (objeto, papel, privilegios)
    identicas**; integridade referencial sem violacoes;
  - lista de grants x ACL real (T42): **0 divergencias**.

**Dois pre-requisitos discovered no ensaio** (documentados no relatorio): a base de
destino precisa ter owner com `CREATE` (no hospedado a base e do `postgres`) e o
`app_owner` precisa de `CREATE` no schema `public` — e e exatamente o que o
bootstrap remoto concede (achado F-01 da auditoria). A FK `perfis.id -> auth.users.id`
exige um stub do schema `auth`, porque **Auth nao e exportavel**.

### 5. Limitacoes

- **Nao e backup completo da plataforma**: Auth (usuarios), arquivos fisicos do
  Storage, Vault/secrets, chaves de API e configuracoes do projeto **nao** estao
  cobertos — exigem PITR/backup nativo da Supabase e reemissao de chaves.
- O schema `storage` foi exportado como **referencia** (owner da plataforma), nao
  restauravel isoladamente.
- O `pg_dump` nao e atomico: a restauracao usa `--single-transaction` para evitar
  estado parcial.
- O `docs/DEPLOY_REMOTO.md` **nao documenta** este procedimento (lacuna a corrigir
  antes da fase de implantacao).

### 6. Estado do repositorio

HEAD `ad2881cd0e0af1b157f9d059298cac356301a209` (inalterado), branch `main`,
**10 modificados** e **23 nao rastreados** (o +1 e o relatorio deste Gate A),
**31 migrations**. Nenhum arquivo descartado, sobrescrito ou reorganizado; nenhum
commit, push ou deploy.

### 7. Confirmacoes

**Nenhuma escrita no Supabase hospedado.** Nenhum `supabase db push`, nenhum
`supabase migration repair`, nenhuma migration remota, nenhum bootstrap remoto,
nenhuma alteracao de usuario/papel/configuracao remota, nenhum commit ou push.
O unico ambiente alterado foi o **descartavel** (container e volume proprios),
criado e destruido sob demanda, e o unico banco do projeto tocado foi o **local**,
em leitura.

Relatorio completo: `docs/RELATORIO_GATE_A_BACKUP_RESTAURACAO.md`.

---

## Etapa 14 — Fase 1.3: saneamento tecnico + fundacao do frontend (14/11/2026)

### 1. Escopo

Tres frentes, na ordem do plano aprovado (`PLANO_EXECUTIVO_FASE1_3.md`):

- **1.3B** — correcoes documentais das premissas superadas pelo Gate A;
- **1.3A** — saneamento tecnico do backend (F-01, F-02, F-03, F-06);
- **1.3C** — fundacao visual do frontend (React + Vite, preparado para
  GitHub Pages, **sem deploy**).

### 2. 1.3B — documentacao

As premissas superadas foram corrigidas **sem apagar o registro original**:
cada documento afetado recebeu uma nota datada com *o que era conhecido na
epoca*, *a descoberta posterior*, *a evidencia* e *a situacao atual*.

- `docs/DEPLOY_REMOTO.md`: nova §0.2 (estado real do hospedado), §4.2
  (dry-run), §4.3 (sem `migration repair` as cegas), §4.4.1 (tabela das
  migrations pendentes) e **nova §4.9 (backup e recuperacao + limitacoes da
  plataforma)**;
- `docs/RELATORIO_FASE1_2_IMPLEMENTACAO.md` (nota no item 19),
  `docs/AUDITORIA_POS_IMPLEMENTACAO_FASE1_2.md` (F-02 corrigido — T43b/T44b
  **ja existiam** — e nota do Gate A),
  `docs/RELATORIO_GATE_A_BACKUP_RESTAURACAO.md` (linha do inventario) e
  `docs/QUALIDADE_DADOS.md` (metrica local x hospedado);
- os planos `PLANO_EXECUTIVO_FASE1_2_V4.md` e `_V4_1.md` (em
  `~\.opencode\plan`) receberam a marcacao da premissa
  superada, com o texto original preservado.

**Consequencia operacional:** com as migrations `02700` e `02800` desta fase,
o proximo `db push --dry-run` deve listar **12** pendentes (e nao 10). O
`DEPLOY_REMOTO.md` foi atualizado para isso.

### 3. 1.3A — backend

**F-01** — o bootstrap remoto (`supabase/bootstrap/01-zerar_privilegios_remoto.sql`)
passou a conceder **apenas `usage`** no schema `public` ao `app_owner`: o
`CREATE` permanente saiu. Quem concede e revoga o `CREATE` sao as migrations que
fazem `ALTER ... OWNER` (padrao D5), dentro da mesma transacao. A migration
`01200` (ja aplicada no hospedado) **nao foi alterada**.

**F-02 / F-06** — os verificadores **T51–T59** foram implementados **nos dois
drifts** (local e remoto), com as classes CRITICA / AUSENTE / ADICIONAL /
PRIVILEGIO / ESPERADA. `T43b`/`T44b` **nao** foram duplicados (ja existiam —
a auditoria da Fase 1.2 errou nesse ponto, e a correcao esta registrada). O
`service_role` (F-06) foi **mantido** (privilegio herdado do default da
plataforma) e verificado de forma **informativa** pelo T59.

**F-03** — migration `20261114002700_fase0_estado_competencia.sql`:

- maquina de estados da competencia na fonte `balancete`
  (`sem_fonte` / `importado` / `conciliado`) — uma divergencia **rebaixa** a
  competencia de `conciliado`;
- RPC `fn_transicionar_pendencia` (somente auditor do condominio da propria
  pendencia, com trilha em `auditoria_log`, **sem** promover competencia);
- view **nova** `v_conciliacao_detalhe` (fontes comparadas, tolerancia
  aplicada, situacao da competencia, pendencias relacionadas). A
  `v_conciliacao` **nao** foi alterada: a `01800`, ja aplicada, a recria com
  `create or replace` e uma view nao pode perder colunas.

**Migration de apoio a interface** — `20261114002800_fase0_v_meus_condominios.sql`:
a view `v_meus_condominios` (id + nome dos condominios do usuario, com filtro
de tenant dentro da view). Sem ela o seletor de condominio do frontend so
teria o *uuid* — a tabela `condominios` nao e legivel pelo papel
`authenticated`.

**Testes novos:** `16_estado_competencia.test.sql` (17 asercoes) e
`17_meus_condominios.test.sql` (8 asercoes). A `08_cobertura_funcoes.test.sql`
recebeu o caso da RPC nova (caminho feliz + negacao `42501`).

### 4. 1.3C — frontend

App estatico em `front/` (React 19 + Vite 8, JavaScript, sem TypeScript):
identidade ANPEREZ derivada da logo (azul-marinho `#001030`, azul profundo
`#002460`, dourado `#F0CC54` como **acento**), navegacao em **5 grupos** com
**16 modulos** (15 marcados como *em desenvolvimento* — a interface **nao**
simula o que nao existe), painel inicial com indicadores, evolucao mensal,
composicao de despesas, conciliacoes, alertas e pendencias/cobertura, e os
estados de carregando, sem dados, erro, sem vinculo e com dados.

Graficos em **SVG proprio** (sem biblioteca de grifo); `base` e `basename`
preparados para publicacao em subdiretorio (`/Anperez_condominios`),
manifesto PWA com caminhos relativos, separacao local/producao e um script
`front/scripts/verifica-front.mjs` que roda **no prebuild** conferindo
base/basename/rotas/segredos.

**Seis defeitos reais** foram encontrados na verificacao local (rodando o app
contra o Supabase local) e corrigidos: hook nao injetado no painel;
`setState` de outro componente durante o render; `fn_resumo` exige
`competencia_id` *uuid* (a interface trabalha com `AAAA-MM`);
`fn_papeis_do_usuario` devolve `{ papel }` (o menu mostrava zero modulos);
corrida entre sessao e lista (a interface mandava o usuario para "sem vinculo"
antes da lista carregar); "Sair" na tela "sem vinculo" nao encerrava a sessao,
o menu nao abria no celular e dois icones tinham *path* SVG invalido.

### 5. Resultados reais

**Backend:** `supabase db reset` OK com **33 migrations**;
`run_tests.ps1` => **Total de testes: 408 / BUILD OK** (era 373 no fim da
Fase 1.2: +17 do F-03, +8 da `v_meus_condominios`, +8 do drift T51–T59, +2 de
cobertura). **Nenhum teste reprovado.**

**Frontend:** `npm run build` OK; `npm run lint` com **0 erros** (1 aviso
cosmetico de `react-refresh`); `npm test` **18/18**; `npm run check:ambiente` e
`npm run check:segredos` OK; **nenhum segredo no bundle**.

**Funcionamento local:** login real contra o Supabase local, painel do
condominio A com os valores do banco (saldo R$ 1.030,00 / receitas R$ 1.080,00
/ despesas R$ 50,00 / 14 lancamentos), estado "sem dados" no condominio B,
estado "sem vinculo" e layout verificado em 1440x900 (desktop, menu lateral) e
390x844 (celular, menu sobreposto).

**Incidente:** o Docker Desktop caiu varias vezes durante a execucao (a
primeira queda derrubou o `db reset` com `error running container: exit 1`).
Cada queda foi tratada com re-start do servico e repeticao do comando; nenhuma
falha foi mascarada e o resultado final e de uma execucao completa.

### 6. Estado do repositorio

HEAD `ad2881cd0e0af1b157f9d059298cac356301a209` (inalterado), branch `main`,
**12 modificados** e **40 nao rastreados**, **33 migrations**. Nenhum arquivo
descartado, nenhum commit, nenhum push, nenhum deploy.

### 7. Confirmacoes

**Nenhuma escrita no Supabase hospedado.** Nenhum `db push`, nenhum
`migration repair`, nenhum bootstrap remoto, nenhuma alteracao remota de
usuario/papel/configuracao, nenhum commit ou push, nenhum deploy no GitHub
Pages. O unico ambiente alterado foi o **local** (Supabase em Docker) e a
**arvore de trabalho** do repositorio.

Relatorio completo: `docs/RELATORIO_FASE1_3_IMPLEMENTACAO.md`
(classificacao: **APROVADO COM RESSALVAS**). A **Fase 1.3D nao foi iniciada**.

---

## Etapa 15 — Fase 1.3D: integracao do painel e modulo de Conciliacao (14/11/2026)

### 1. Escopo

Primeira integracao funcional: o painel passou a ler **dados reais** do
Supabase local respeitando o papel do usuario, e o **modulo de Conciliacao**
(primeiro modulo operacional) foi implementado de ponta a ponta.

**Ordem executada:** Etapa A (diagnostico) -> Etapa B (seletor) -> Etapa C
(painel real) -> Etapa D (modulo de conciliacao) -> Etapa E (testes de
isolamento) -> Etapa F (experiencia/responsividade) -> Etapa G (qualidade).

### 2. Etapa A — diagnostico (antes de qualquer alteracao)

O diagnostico esta em `docs/DIAGNOSTICO_FASE1_3D.md`. Nada foi codificado
antes dele.

O que foi medido no banco local (assinatura, retorno, `GRANT` efetivo,
policy e retorno funcional com o JWT de cada persona): as 8 superficies
necessarias, a origem correta do `uuid` da competencia
(`v_cobertura_competencias.competencia_id`) e **12 incompatibilidades**
(D1–D12).

Três delas eram bloqueantes:

- **D3** — `conciliacoes_historico` **sem `GRANT`**: o historico nao podia ser
  consultado;
- **D4** — `pendencias` **sem `GRANT`** e a view de resumo **sem `id`**: a
  pendencia nao podia ser TRANSICIONADA (a RPC exige o id);
- **D2** — o painel usava `v_resumo_competencia_fundo`, que aplica o limiar
  mas **nao** a granularidade por papel (o leitor veria mais do que o backend
  permite).

### 3. Decisoes

- **Nenhuma reimplementacao de regra de negocio no front**: status,
  tolerancia, divergencia, promocao e permissao sao do backend.
- **Nenhum `GRANT` em tabela de detalhe**: as duas superficies que faltavam
  viraram **views** com filtro de tenant (padrao do projeto).
- **A `02700` foi emendada** (D5: owner `app_owner` da RPC nova) — ela NAO foi
  aplicada remotamente, e emendar evita uma migration nova.
- **O painel passaria a usar `fn_resumo`** (granularidade e limiar do papel).
- **Transferencias internas em indicador separado** — nunca somadas a
  receitas/despesas.
- **Sucesso so depois da releitura**: a RPC de conciliacao devolve o estado
  por fundo (comparado com o que estava na tela); a de pendencia devolve
  `void` e e conferida pela releitura.

### 4. Backend

- **Migration nova**: `20261114002900_fase0_v_conciliacao_leitura.sql` —
  `v_conciliacao_historico` (append-only, com `txid`, tolerancia e
  responsavel) e `v_pendencias` (detalhe com `id`, **sem** as colunas de
  identificacao; o leitor nao ve nada, espelhando a policy da tabela).
- **Emenda**: `20261114002700` — `fn_transicionar_pendencia` passa a ter owner
  `app_owner` (padrao D5: `grant create` -> `alter owner` -> `revoke create`
  na mesma transacao).
- **Teste novo**: `18_conciliacao_leitura.test.sql` — 11 asercoes
  (visibilidade, `txid`, papel do leitor, `observacao`/`responsavel` ocultos,
  **isolamento A x B**, ausencia de coluna de identificacao, `anon` sem
  acesso).
- **Helper novo**: `test_contar_pendencias` (a tabela `pendencias` nao tem
  `GRANT` para `authenticated`).

### 5. Frontend

- Painel reescrito (`usePainel` + `Dashboard`): saldo acumulado, receitas,
  despesas, resultado do mes, lancamentos, transferencias internas (indicador
  proprio), evolucao mensal, composicao de despesas, situacao das conciliacoes,
  alertas, pendencias e cobertura.
- **Modulo de Conciliacao** (`features/conciliacao/` + `hooks/useConciliacao.js`):
  fontes da competencia, resumo da comparacao, comparacao por fundo (os dois
  lados + diferencas + tolerancia), pendencias relacionadas (com acao de
  resolver), historico append-only e o botao de reconciliar (so auditor).
- `lib/situacoes.js` (nomenclatura dos estados, tomada dos enums do backend),
  `lib/painel.js` (transformacoes puras, testaveis), `lib/api.js` (traducao
  das recusas por papel, sem vazar o erro cru).
- Seletor de competencia no layout (o valor e' o uuid; o rotulo e' `AAAA-MM`).
- **Divisao de codigo** (Etapa G): `manualChunks` (`supabase`, `react`) +
  `React.lazy` por rota → o chunk principal caiu de **508 kB para 27 kB**.

### 6. Resultados reais

**Backend:** `supabase db reset` OK com **34 migrations**;
`run_tests.ps1` => **Total de testes: 419 / BUILD OK** (era 408: +11 do teste
18). **Nenhum teste reprovado.**

**Frontend:** `npm test` **43/43** (era 18); `npm run lint` **0 erros** (1
aviso cosmético); `npm run build` **OK**; `check:ambiente` e `check:segredos`
**OK**; **nenhum segredo no bundle**.

**Execucao local** (Chrome headless via DevTools Protocol, contra o Supabase
local, com as personas reais):

- **Painel do auditor do A**: saldo acumulado R$ 2.803,00; receitas
  R$ 1.080,00; despesas R$ 50,00; resultado do mes R$ 1.030,00; 14
  lancamentos; evolucao, composicao, conciliacoes, alertas e pendencias.
  **Zero erros de console.**
- **Conciliacao**: a reconciliacao executou e devolveu o estado por fundo
  ("0 conciliado(s), 0 divergente(s), 7 sem fonte" — o fixture local nao tem
  fonte `balancete` da competencia, e a tela mostra isso explicitamente); o
  historico passou a mostrar as 7 linhas com `txid` e a tolerancia.
- **Resolucao de pendencia**: justificativa obrigatoria, "Pendencia
  atualizada", e no banco `status=resolvida` + `resolvida_em`/`resolvida_por`
  + a trilha semantica (`antes`/`depois` em `auditoria_log`). A competencia
  **nao** foi promovida.
- **Isolamento**: o leitor do B ve so o condominio B, so os modulos do seu
  papel, **nenhuma** pendencia, **nenhum** historico e **nenhum** botao de
  reconciliar.

**Backend (evidencia direta, por persona):** leitor e sindico recebem
`42501` (`somente auditor reconcilia`); leitor recebe `42501` na transicao;
o auditor do A recebe `42501` ao tentar tocar pendencia do B — **a mesma
mensagem** de uma pendencia inexistente (anti-enumeracao); o `anon` nao le
nenhuma das views novas.

### 7. Defeitos encontrados na execucao local (e corrigidos)

1. O eixo da evolucao mostrava o **uuid** da competencia ("undefined/2b9dfb23").
2. A mensagem da conciliacao nao contava os fundos "sem fonte".
3. O Vitest precisa do runtime JSX automatico (esbuild) enquanto o build usa
   oxc — o bloco ficou restrito ao Vitest.

### 8. Documentacao

- `docs/DIAGNOSTICO_FASE1_3D.md` (novo): o diagnostico de integracao.
- `docs/RELATORIO_FASE1_3D_IMPLEMENTACAO.md` (novo): o relatorio da fase.
- `docs/DEPLOY_REMOTO.md`: as migrations pendentes do `db push` passam de
  **12 para 13** (a `02900` entra na fila) — nas tres ocorrencias.

### 9. Estado do repositorio

HEAD `ad2881cd0e0af1b157f9d059298cac356301a209` (inalterado), branch `main`,
**34 migrations**. Nenhum arquivo descartado, nenhum commit, nenhum push,
nenhum deploy.

### 10. Confirmacoes

**Nenhuma escrita no Supabase hospedado.** Nenhum SQL remoto, nenhum bootstrap
remoto, nenhum `db push` (nem `--dry-run`), nenhum `migration repair`, nenhuma
alteracao de dado/secret/configuracao remota, nenhum deploy no GitHub Pages,
nenhum commit nem push. O unico ambiente alterado foi o **local** (Supabase em
Docker) e a arvore de trabalho.

O **Gate C permanece pendente e independente** desta fase.

Relatorio completo: `docs/RELATORIO_FASE1_3D_IMPLEMENTACAO.md`
(classificacao: **APROVADO COM RESSALVAS**).

---

## Etapa 16 — Auditoria de prontidao do Gate C (14/11/2026)

### 1. Natureza

Auditoria **exclusivamente diagnostica**, executada depois da Fase 1.3D e
**antes** de qualquer operacao remota. Nenhuma correcao foi implementada; a
unica escrita foi o relatorio da auditoria e esta entrada do diario.

### 2. O que foi verificado (e como)

- **Git**: branch `main`, HEAD `ad2881cd0e0af1b157f9d059298cac356301a209`
  (inalterado desde 13/11), 12 modificados + 44 nao rastreados, 34 migrations.
- **Migrations**: ordem e dependencias das 13 pendentes extraidas do proprio
  DDL; owners, grants e revokes medidos no banco local; idempotencia
  confirmada pela bateria ("migrations reaplicadas sem mudar o estado").
- **Compatibilidade com o hospedado**: o historico REAL foi lido no export
  data-only do Gate A (`07_migrations_history_data.sql`) e comparado statement a
  statement com os arquivos locais: **15 identicos**, **5 diferem so em
  comentario**, **1 difere no DDL** (`01600`, a lista de grants). O `db push`
  compara versao, nao conteudo — as 21 nao serao reaplicadas.
- **Seguranca**: RLS/FORCE em **todas** as tabelas (0 sem); **30/30** funcoes
  privileged com owner `app_owner`, `search_path` fixo e **sem** `EXECUTE` para
  `PUBLIC`/`anon`; **18/18** views com `security_barrier`; **1** tabela legivel
  pelo autenticado (`perfis`, o proprio perfil); schema `public` **sem CREATE**
  para ninguem (F-01 efetivo).
- **Isolamento**: medido com o JWT de cada persona — `42501` para condominio
  alheio, 0 linhas para o outro condominio, e **a mesma mensagem** para
  pendencia inexistente e pendencia alheia (anti-enumeracao preservada).
- **Contrato financeiro**: tolerancia (unidade real vs. "centavos"), transferencia
  interna (as duas pontas entram no agregado, o liquido nao e distorcido) e
  conciliacao (comparacao por item, estados, bloqueio de promocao, rebaixamento).
- **Config_visibilidade**: estrutura, consultas, existencia (ou nao) de rotina de
  inicializacao, e o comportamento da ausencia (falha **fechada**).
- **Desempenho**: plano de execucao do corpo de `fn_resumo`, indices
  disponiveis, volume transferido e projecao de crescimento.
- **Frontend**: `base`/`basename`, rotas, fallback 404, service worker, PWA,
  sessao, segredos no bundle, divisao de codigo e comportamento movel.
- **Documentacao do Gate C**: backup (checksums reconferidos: **8/8 integros**),
  limitacoes, restauracao, historico, bootstrap, privilegios temporarios,
  drift, validacao posterior, criterios de interrupcao e plano de recuperacao.

### 3. Resultado

**Nenhum achado P0 e nenhum achado de seguranca.** O parecer e
**APROVADO COM RESSALVAS**.

Achados: **3 P1**, **5 P2**, **5 P3**.

- **G-01 (P1)** — o checklist de aceite (§5.4) e a tabela do drift (§5.1) do
  `DEPLOY_REMOTO.md` estao desatualizados: dizem "21 migrations" e "6
  verificacoes (T41-T46)", quando sao **13 pendentes (34 no total)** e **22
  verificacoes (T41-T59)**. Quem seguir o documento ao pe da letra pode
  "aceitar" o Gate C **sem** o T51 (a regressao do F-01). *Nao bloqueia a
  execucao tecnica; bloqueia a completude do procedimento.*
- **C-01 (P1)** — `tolerancia_centavos` e usada pelo backend como **reais**
  (fator 100). Nenhum dado gravado; o fallback 0,50 = R$ 0,50 (o valor
  pretendido). O risco e no primeiro condominio que configurar `50` pensando em
  centavos. *Decidir antes de expor a configuracao.*
- **D-01 (P1)** — nao ha rotina que crie a `config_visibilidade` junto com o
  condominio: um condominio novo fica sem painel ate o auditor configurar 4
  papeis (a falha e **fechada**: sem politica, sem acesso — mas o produto nao
  funciona). Recomendacao: trigger de `INSERT` em `condominios`.
- **C-02 (P2)** — os totais brutos de receitas/despesas incluem as duas pontas
  da transferencia interna (o liquido nao e afetado).
- **E-01 (P2)** — `fn_resumo` nao tem filtro de periodo (1 chamada por painel,
  sem N+1, mas o volume cresce linearmente com o historico).
- **A-05 (P2)** — local e hospedado divergem em 1 grant (`granularidade_ordem`):
  o hospedado tem o grant **e** a linha na lista; o local nao tem nenhum dos
  dois. Cada ambiente e internamente consistente (o T42 passa nos dois), mas a
  divergencia nao e vista pelo drift.
- **A-06 (P2)** — 6 dos 21 arquivos locais de migrations ja aplicadas
  divergem do texto hospedado (5 so em comentario, 1 no DDL do `01600`).
- **F-01 (P1 para a publicacao do front)** — nao ha `404.html`: link profundo
  recarregado da 404 no GitHub Pages.
- **A-03, A-07, F-02, F-03, F-04, G-02 (P3)** — owner das views novas,
  bloco duplicado na `02450`, ausencia de service worker, `logo.png` de 1,6 MB
  publicado, `RealtimeClient` sem uso no bundle, e o criterio explicito de
  "restaurar o backup" no documento.

### 4. Decisoes

- A auditoria **nao implementou** nenhuma correcao (a fase e diagnostica).
- A contagem de pendentes **nao** foi dada como garantida: o procedimento
  mantem a exigencia de reconferir no dry-run e **parar** se a contagem
  divergir.
- O Gate C **nao** foi iniciado.

### 5. Estado do repositorio

HEAD `ad2881cd0e0af1b157f9d059298cac356301a209` (inalterado), branch `main`,
**34 migrations**, 13 modificados + 45 nao rastreados (o +1 e o relatorio desta
auditoria). Nenhum arquivo de codigo alterado, nenhum commit, nenhum push,
nenhuma operacao remota.

### 6. Confirmacoes

**Nenhuma operacao no Supabase hospedado.** Nenhum SQL remoto, nenhum bootstrap
remoto, nenhum `db push` (nem `--dry-run`), nenhum `migration repair`, nenhuma
alteracao de dado/grant/policy/configuracao remota, nenhuma alteracao de
secret, nenhum deploy, nenhum commit nem push. O unico ambiente consultado foi
o **local**; o estado do hospedado foi lido **do backup do Gate A** (ja
existente), reconferido por SHA-256 (8/8 integros).

Relatorio completo: `docs/AUDITORIA_PRONTIDAO_GATE_C.md`
(parecer: **APROVADO COM RESSALVAS**).

---

## Etapa 17 — Fase 1.4: implementacao das correcoes de prontidao (14/11/2026)

### Abertura (estado inicial conferido, antes de qualquer alteracao)

**Autorizacao**: implementacao local da Fase 1.4 conforme
`~\.opencode\plan\PLANO_EXECUTIVO_FASE1_4.md`.

| Item | Conferido | Confere com o plano? |
|---|---|---|
| Plano | existe, integro, 13 secoes | sim |
| branch | `main` | sim |
| HEAD | `ad2881cd0e0af1b157f9d059298cac356301a209` (2026-11-13 13:31:14 -0300) | sim |
| commits | 3 | sim |
| modificados / nao rastreados | 12 / 46 | sim |
| migrations | **34** (21 aplicadas + **13 pendentes**) | sim |
| `02600` / `02700` no historico do hospedado | **NAO** (export do Gate A) | sim — as emendas sao seguras |
| `03000` (F3) ja existia | nao | sim |
| Arquivos alterados desde o plano | **nenhum** (o mais recente e' o `front/README.md`, 18:07, anterior ao plano das 18:22) | — |

**Sem divergencia relevante**: a Fase 1.4 pode comecar conforme o plano.
### 2. Resultado da implementação

**Backend:** `supabase db reset` OK com **36 migrations**; a bateria
completa => **Total de testes: 448 / BUILD OK** (era 419). **Nenhum teste
reprovado.** Os testes novos passaram: tolerancia (12 asserts) e
inicializacao da politica de visibilidade (17 asserts).

**Frontend:** `npm test` **48/48** (era 43); `npm run lint` **0 erros**;
`npm run build` **OK** com o `404.html` gerado no build; `check:ambiente`
**OK**; **nenhum segredo no bundle**.

**Migrations novas:** `03000` (catalogo de granularidade) e `03010`
(gatilho de inicializacao) — esta ultima exigiu ajustes D5 de owner em
`fn_inicializar_visibilidade_do_condominio`.

**Achado critico:** o catalogo `granularidade_ordem` estava **vazio no
hospedado** (so o seed o popula; o seed nao vai para o remoto). Sem ele a
politica de visibilidade de qualquer condominio do hospedado seria
IMPOSSIVEL de configurar. A `03000` resolve isso ao ser aplicada no push —
o push DEVE confirmar 3 linhas.

**Outros:** `tolerance_centavos` foi renomeada para `tolerancia_reais` em
todas as referencias (atras de um achado de compatibilidade documentado);
 o front passou a ler `tolerancia_reais`.

**Drift entre ambientes:** ferramenta nova (`drift_entre_ambientes.sql` +
`compara_ambientes.py`). Local x local = 0 diferencas; o caso negativo e
**acusado** (5 diferencas inesperadas, exit 1). A comparacao real local x
hospedado e pendente do Gate C.

**404.html:** gerado no build (copia do index.html). Deep links
validados com servidor que imita o Pages (404 + app renderizando a rota
correta).

**Divergencia historica da `01600`:** documentada em
`docs/DIVERGENCIA_HISTORICA_01600.md`; classificada como **documental**;
nenhum `migration repair`.

### 3. Estado do repositorio

HEAD `ad2881cd0e0af1b157f9d059298cac356301a209` (inalterado), branch `main`,
**36 migrations**, **13 modificados + 53 nao rastreados**. Nenhum commit,
nenhum push, nenhuma operacao remota.

### 4. Confirmacao

**Nenhuma operacao no Supabase hospedado.** Nenhum SQL remoto, nenhum
bootstrap remoto, nenhum `db push`, nenhum `migration repair`, nenhuma
alteracao de dado/grant/policy/configuracao remota, nenhum deploy, nenhum
commit nem push.

Relatorio completo: `docs/RELATORIO_FASE1_4_IMPLEMENTACAO.md`
(classificacao: **APROVADO COM RESSALVAS**).
---

## Etapa 18 — ENCERRAMENTO DO DIA (14/11/2026)

### 1. O que foi concluído hoje

| Fase | Status | Numeros |
|---|---|---|
| **1.3B** — documentacao (premissa superada) | concluida | DEPLOY_REMOTO corrigido |
| **1.3A** — saneamento backend (F-01, F-02, F-03, F-06) | concluida | 408 → **448** verificacoes, BUILD OK |
| **1.3C** — fundacao visual (React+Vite) | concluida | build OK, lint 0 erros, 18/18 testes |
| **1.3D** — integracao do painel e modulo de conciliacao | concluida | 419 ver. antes da 1.4; e2e validado |
| **Auditoria de prontidao do Gate C** | concluida | APROVADO COM RESSALVAS (3 P1, 5 P2, 5 P3) |
| **1.4** — correcoes de prontidao | **concluida** | 448 ver. BUILD OK; 48/48 testes frontend; 0 erros lint; 404.html gerado |

### 2. Achados criticos corrigidos hoje

1. `tolerancia_centavos` era comparada com valores em REAIS — renomeada para
   `tolerancia_reais` (Fase 1.4, F2). Unha comum (R$ 0,25) agora e clara.
2. O catalogo tecnico `granularidade_ordem` estava **vazio no hospedado**
   (so o seed o preenche, e o seed nao vai para o remoto). Corrigido com a
   migration `03000`. Sem ele a politica de visibilidade seria IMPOSSIVEL
   de configurar — o painel de qualquer condominio do hospedado ficaria
   recusado para sempre.
3. Todo condominio passa a nascer com a politica de visibilidade (gatilho
   `AFTER INSERT` em `condominios`; migration `03010`). O condominio B
   (fixture local) antes nao tinha painel — agora tem.
4. `tolerancia_reais` exercitada com testes dedicados (dentro, no limite,
   fora, 10x fora, zero, grande, pendencia aberta mantém divergente).

### 3. Validações locais

| | Resultado |
|---|---|
| `supabase db reset` | OK — **36 migrations** do zero |
| Bateria pgTAP | **448 verificações — BUILD OK** (era 419) |
| Front (`npm test`) | **48/48** |
| Front (`npm run lint`) | **0 erros** (1 aviso cosmético) |
| Front (`npm run build`) | OK, com `404.html` gerado |
| Segredos no bundle | **nenhum** (1 JWT `role=anon`) |
| Isolamento de condomínios, permissões, conciliação | verde |
| Divergência histórica da `01600` | documentada; nenhuma `migration repair` |
| Divergência local × hospedado (`granularidade_ordem`) | identificada; ferramenta de comparação criada (F4) |
| Comparação real local × hospedado | **pendente** (Gate C) |

### 4. Estado do repositorio

HEAD `ad2881cd0e0af1b157f9d059298cac356301a209` (13/11/2026), branch `main`,
**13 modificados + 54 nao rastreados**, **36 migrations**. Nenhum arquivo de
dado (xls/xlsx/csv/pdf), nenhum `.env`, nenhum segredo — verificado por
varredura (114 arquivos lidos, 0 achados reais; apenas placeholders e a
senha publica padrao do ambiente local `postgres:postgres@127.0.0.1`).

**NENHUMA OPERACAO REMOTA** — nenhum SQL remoto, nenhum bootstrap remoto,
nenhum `db push`, nenhum `migration repair`, nenhum deploy. O Gate C esta
**bloqueado** ate autorizacao independente.

### 5. Pendencias conscientes e conhecidas

1. **Contagem de migrations:** 36 no repositorio; 21 no hospedado; **14
   pendentes** (`02000`…`02900`, `03000`, `03010`). O dry-run deve confirmar
   exatamente **14** — se listar outra contagem, **parar**.
2. **Condominios preexistentes:** condominio B (fixture local) agora nasce
   com politica. Qualquer condominio ja criado ANTES da aplicacao da
   `03000/03010` no hospedado precisaria de `fn_atualizar_visibilidade`
   manual (ou ser recriado). Verificar se o ambiente de producao ja tem
   condominio antes do push.
3. **Auditoria independente pos-Fase 1.4** — nao executada neste ciclo
   (a autorizacao foi para a implementacao + commit/push; a auditoria e
   uma etapa separada).
4. **Gate C bloqueado** — ate aprovacao explicita. Ordem: bootstrap remoto
   -> dry-run (14 pendentes) -> push -> drift T41-T59 -> confirmacao de
   regras e dados minimos -> e2e -> limpeza.

---

## Etapa 19 — ETAPA A: AMBIENTE E ACESSO DO "RESIDENCIAL QUINTA DA NIAGARA" (15/11/2026)

### 1. O que foi feito

Criado o **ambiente de teste local**: um condominio, dois usuarios (um
auditor e um leitor), 72 unidades e 5 fundos.

| Arquivo | O que e' |
|---|---|
| `supabase/bootstrap_teste.sql` | O bootstrap. **NAO e' migration** (fica em `supabase/`, fora de `supabase/migrations/`), roda como `postgres`, e' **idempotente**. E-mails e papeis entram por `-v` e **nunca ficam no arquivo**. |
| `supabase/bootstrap/rodar_bootstrap_teste.ps1` | Atalho: `docker cp` + `psql -v` (bytes integros, sem passar pelo pipe do PowerShell). |
| `supabase/bootstrap/criar_usuarios_teste.ps1` | Atalho opcional que cria os 2 usuarios de **autenticacao** pela API administrativa do Supabase local (o caminho canonico continua sendo o Studio). |
| `config/unidades.yaml` | A lista canonica das 72 unidades (18 andares x 4), so numeros, sem nome de morador. Copia fiel do `config/unidades.yaml` do app antigo (fonte somente leitura). |
| `docs/AMBIENTE_TESTE_NIAGARA.md` | O passo a passo (curto) e a tabela de isolamento por papel. |

### 2. Decisoes tomadas

1. **O bootstrap REAPROVEITA o condominio do seed** (mesmo id) em vez de
   criar um condominio novo e vazio. Motivo: o seed ja traz o catalogo
   completo (31 rubricas, 55 aliases, 19 contas de origem) e o indice
   unico de `rubrica_aliases` e' por rubrica — duplicar o catalogo seria
   fragil. O bootstrap **transforma** o condominio de configuracao no
   condominio de teste (nome, cidade, UF, rotulos dos fundos). O ambiente
   de teste fica com **um unico condominio**.
2. **Rotulos dos fundos com acento** (`nomes` sao rotulo visivel, nao
   identificador): "Conta Condominio" -> "Conta Condominio" com acento,
   "Conta Benfeitorias", "Fundo de Reserva", "Manutencao de Pintura" e
   "Salao de Festas" (ver o arquivo para a grafia acentuada).
3. **`cnpj` do condominio fica VAZIO**: o CNPJ real nao entra no ambiente
   de teste nem no Git (o repositorio e' publico).
4. **PA (Porta Automatica) e APL (Aplicacao Financeira) ficam INATIVOS**
   (mantidos, nao apagados). PA foi pedido explicitamente; APL foi
   inativado pelo mesmo criterio — o RESUMO FINANCEIRO do balancete tem
   **5 fundos**, entao a aplicacao nao entra no saldo total. **Aviso: se
   a aplicacao financeira precisar voltar, e' um UPDATE** (`fundos.ativo`).
5. **CAIXA_LOCAL (conta 1723) sem fundo proprio** — garantido por CODIGO:
   o bootstrap falha se existir um fundo "CAIXA LOCAL". O caixa local e' o
   rastreio do adiantamento do sindico, nao uma conta.
6. **A coluna `finalidade` dos dois membros foi preenchida** (base da
   minimizacao LGPD): "Auditoria da contabilidade e prestacao de contas do
   condominio" (usuario 1) e "Consulta dos dados financeiros do condominio
   (papel <papel>)" (usuario 2).
7. **Os e-mails de teste NAO foram versionados**: a documentacao usa
   `<e-mail do auditor>` / `<e-mail do leitor>`. O repositorio e' publico.

### 3. Validacoes executadas

| Verificacao | Resultado |
|---|---|
| `supabase db reset` + `reset_local.ps1` + bateria pgTAP | **448 verificacoes — BUILD OK** (nada quebrou) |
| Bootstrap sem os usuarios no Studio | NOTICE claro ("crie no Studio e rode de novo"), exit 0 |
| Bootstrap com os usuarios | 1 condominio, **72 unidades**, **5 fundos ativos**, **2 membros**, **4 politicas** |
| **Idempotencia** (2a execucao) | estado identico (hashes de fundos/unidades/membros/condominio iguais) |
| Entrada no app como **auditor** | OK — ve o condominio, 16 modulos no menu, nenhum erro JS |
| Entrada no app como **leitor** | OK — ve o condominio, **6** modulos no menu, nenhum erro JS |
| `fn_resumo` com granularidade **unidade** (leitor) | **42501** — "granularidade unidade nao permitida (permitida ate fundo)" |
| `fn_resumo` com granularidade **rubrica** (leitor) | **42501** |
| `fn_resumo` com granularidade **unidade** (auditor) | permitido |
| `fn_lancamentos` (leitor) | **42501** — "sem permissao para ler lancamentos deste condominio" |
| `fn_lancamentos` (auditor) | permitido |
| `SELECT` direto em `lancamentos` / `unidades` / `pendencias` | **permission denied** (para os dois papeis: tabela de detalhe nao e' legivel diretamente) |
| `v_serie_historica` (leitor) | 0 linhas (gate de granularidade) |
| Codificacao dos arquivos novos | UTF-8 valido, sem BOM; `.ps1` em ASCII puro |

### 4. Estado do repositorio

HEAD `ddaf8ef385d3be3f7104ffd964d7fe92a6bdf2b3` (14/11/2026), branch `main`.
**Nenhuma migration nova** (continuam 36) — o bootstrap **nao e' migration**.
Arquivos novos: 5 (2 SQL, 2 PS1, 1 YAML) + 1 documento.

**NENHUMA OPERACAO REMOTA** — nenhum SQL remoto, nenhum bootstrap remoto,
nenhum `db push`, nenhum `migration repair`, nenhum deploy, nenhum commit.
O Gate C continua **bloqueado**.

### 5. Pendencias

1. **ETAPA B (dados de apoio ao painel)** — saldo por fundo e competencia,
   caixa local por competencia e fixture ficticia de 3 competencias
   (ago a out/2026). O plano de 10 linhas tem de ser apresentado **antes**
   de qualquer migration.
2. **ETAPA C (telas iniciais)** — Dashboard em 3 linhas, menu enxuto,
   seletor de condominio escondido quando houver so um.
3. **A diferenca visual entre os papeis no app so fica evidente depois da
   fixture da ETAPA B** (hoje o painel mostra "sem movimento no periodo",
   porque ainda nao ha dado financeiro).
4. **Docker Desktop instavel**: um `db reset` falhou com "error running
   container: exit 1"; a segunda tentativa passou. Sem impacto no resultado.
5. **A "finalidade" e o "papel" estao em parametro do script**: o bootstrap
   aceita qualquer `papel_membro` valido (exceto `admin_plataforma`, que e'
   de plataforma). O papel do usuario 2 desta fase e' `leitor`.

### 6. Ajustes apos a revisao da Etapa A (15/11/2026)

1. **Documento renomeado**: `docs/AMBIENTE_TESTE_NIAGARA.md` ->
   `docs/AMBIENTE_TESTE_NIAGARA.md` (sem acento no NOME DO ARQUIVO; o
   conteudo e os rotulos visiveis continuam acentuados). Referencias
   atualizadas.
2. **Rubrica de rendimento da aplicacaofinanceira**: conferida — a rubrica
   `RENDIMENTO_APLICACAO` (receita) tinha como fundo padrao o fundo
   `APLICAO FINANCEIRA`, que ficou **INATIVO** nesta etapa. Isso quebraria a
   classificacao por fundo (o fundo do lancamento e' um dos 5 ativos).
   **Correcao**: a rubrica passa a ter como fundo padrao a **CONTA
   CONDOMINIO** — que e' onde o rendimento e' creditado (a conta de origem
   `1026 REND.APLIC.FINANC` ja apontava para o fundo CC). O bootstrap agora
   faz essa religacao **e FALHA** se sobrar rubrica apontando para fundo
   inativo (guarda de negocio verificada por codigo).
3. **E-mails**: mantidos como **placeholders** na documentacao (o
   repositorio e' publico).

### 7. PENDENCIA NOVA (bloqueia o Gate C)

> **O bootstrap depende do condominio do SEED — e o seed nao roda no
> hospedado.**
>
> O `supabase db push` so aplica **migrations**; o `supabase/seed.sql` e'
> carga de configuracao do ambiente LOCAL e **nao vai para o hospedado**
> (decisao de 12/11/2026, `docs/DEPLOY_REMOTO.md` §4.5). Portanto:
>
> - o catalogo (**31 rubricas**, **55 aliases**, **19 contas de origem**)
>   que hoje vem do seed **nao existe no Supabase hospedado**;
> - o bootstrap de teste (que reaproveita o condominio do seed) **nao e'
>   aplicavel no remoto** como esta;
> - sem um caminho versionado para o catalogo, o condominio de teste
>   nasceria **sem taxonomia** (o painel voltaria vazio, sem erro — falha
>   silenciosa).
>
> **Antes do Gate C** e' preciso um destes caminhos:
> (a) **migration de catalogo** (dado tecnico, versionado, aplicada pelo
> `db push`) — preferivel, porque o catalogo e' configuracao de referencia
> e nao dado de negocio; ou
> (b) **bootstrap remoto** do catalogo, executado como `postgres` no
> hospedado, com a mesma politica de "uma migration, uma finalidade".
>
> Esta pendencia e' do **Gate C** e nao bloqueia a ETAPA B (que roda no
> ambiente local), mas precisa de decisao antes de qualquer operacao remota.

---

## Etapa 20 — ETAPA B: SALDO POR FUNDO, COMPOSICAO DO BALANCETE E CAIXA LOCAL (15/11/2026)

### 1. O que foi feito

| Arquivo | O que e' |
|---|---|
| `supabase/migrations/20261115003100_fase0_saldos_fundos_competencia.sql` | View `v_saldos_fundos_competencia`: saldo por fundo e competencia (balancete) + a linha de TOTAL (soma dos 5 fundos). |
| `supabase/migrations/20261115003200_fase0_caixa_local.sql` | Tabela `caixa_local_competencia` (espelho do PDF) + view `v_caixa_local` (a comprovar + idade do adiantamento). |
| `supabase/migrations/20261115003300_fase0_composicao_balancete.sql` | Tabela `balancete_composicao` + view `v_balancete_composicao` (gate de granularidade: so o auditor). |
| `supabase/fixtures/ambiente_teste.sql` | Fixture 100% ficticia de 3 competencias (ago a out/2026). NAO e' migration. |
| `supabase/tests/21_saldos_caixa_local.test.sql` | 41 assercoes (40 + 1 teste MARCADO). |
| `front/src/lib/painel.js`, `front/src/hooks/usePainel.js`, `front/tests/painel.test.js` | Correcao do risco de dupla contagem da `v_serie_historica` (ver o achado 3). |

### 2. A avaliacao que o plano pedia

- `v_conciliacao`: tem creditos/debitos/diferencas, mas **NAO expoe** o saldo
  anterior nem o final -> nao serve.
- `v_conciliacao_historico`: expoe os saldos, mas e' o HISTORICO append-only
  (varias linhas por fund/competencia) -> nao serve como "saldo atual".
- `v_serie_historica`: expoe os saldos, mas tem GATE DE GRANULARIDADE
  'rubrica' -> o **leitor** recebe ZERO linhas -> nao serve para o painel do
  leitor.
- O balancete ja tinha casa propria: `serie_historica_resumo` (e' de la que a
  RPC `fn_reconciliar_competencia` le o lado balancete). A view nova le a MESMA
  fonte (nenhum dado novo).

### 3. ACHADO CRITICO — a `v_serie_historica` soma o total duas vezes

A `v_serie_historica` expoe **todas** as linhas de `serie_historica_resumo`,
**incluindo a linha 'SALDO FINAL'** do RESUMO FINANCEIRO (que ja e' a soma
dos fundos). O front somava `saldo` de **todas** as linhas do ultimo mes
(`saldoAcumulado`, em `front/src/lib/painel.js`): o saldo acumulado do
condominio apareceria **dobrado**. O bug estava "adormecido" (a serie estava
vazia); com a fixture da Etapa B ele sairia do sono.

**Correcao**: `saldoAcumulado` passa a somar so as linhas **de fundo**
(`fundo_id` presente, bloco 'conta') — a linha 'SALDO FINAL', a linha 'SALDO
CAIXA LOCAL' e o bloco 'aplicacao_btg' ficam de fora. A comparacao com a
linha 'SALDO FINAL' e' feita **a parte**, no banco
(`v_saldos_fundos_competencia`), nunca somando as duas coisas.
**2 testes novos** no front cobrem isso.

### 4. A REGRA DO SALDO TOTAL (decisao do usuario, 15/11/2026)

> *"Nenhuma view pode somar a linha SALDO FINAL do resumo junto com os fundos.
> O saldo total e' a soma dos 5 fundos e e' COMPARADO com a linha SALDO
> FINAL, nunca somado a ela."*

Como ficou:
- a view de saldos so le linhas **com** `fundo_id` (a linha 'SALDO FINAL' do
  resumo, a linha 'SALDO CAIXA LOCAL' e a linha 'SALDO EM CONTAS BANCARIAS'
  do balancete nao tem fundo) e **nunca** soma a linha 'SALDO FINAL';
- o "saldo total" e' uma LINHA propria (`escopo = 'total'`), calculada como a
  soma das linhas `escopo = 'fundo'`;
- o teste `S9` prova que o total nao esta dobrado, e o `S8` que a soma dos 5
  fundos bate com a linha 'SALDO FINAL' da fixture (a COMPARACAO).

### 5. O CAIXA LOCAL (decisoes do usuario, 15/11/2026)

- A tabela **espelha o PDF "Conta Despesas Locais"**: `saldo_anterior`,
  `creditos_remessas` (BRUTO), `debitos_despesas` (ja baixadas com NF) e
  `saldo_final` **como dado de origem** — com CHECK de que as tres colunas
  fecham com o saldo do PDF.
- `saldo_balancete` guarda a linha "SALDO CAIXA LOCAL EM DD/MM/YYYY".
- **O sinal do saldo NAO e' assumido**: a convencao
  `saldo_final = saldo_anterior + creditos_remessas - debitos_despesas` esta
  documentada (na migration e no doc), e a sua confirmacao depende do
  primeiro mes REAL com adiantamento -> existe um **teste MARCADO**
  (`T-PENDENTE-01`, `extensions.skip`): fica registrado como pendente sem
  reprovar o build.
- A idade do adiantamento: campo de resumo em portugues
  `data_adiantamento_aberto_mais_antigo`, **DERIVADO** pelo futuro
  importador (a remessa datada mais antiga nao coberta por despesas, em ordem
  cronologica). **NUNCA digitado a mao**; enquanto o importador nao existir,
  fica NULL e a idade nao e' mostrada. A tabela de adiantamentos fica para
  quando o importador existir.
- Identificadores em ingles corrigidos (`advance` -> portugues).

### 6. A COMPOSICAO DO BALANCETE

`serie_historica_resumo` **nao comporta** a composicao: e' uma serie de SALDOS
por rubrica/alias (a forma do RESUMO FINANCEIRO, por fundo), enquanto a
composicao e' por **secao** (receitas/despesas ordinarias e extraordinarias) e
por **categoria**, sem saldo anterior nem final — e a chave unica da serie
colidiria entre secoes. Por isso: **tabela minima nova**
(`balancete_composicao`), com `secao`, `categoria`, `rubrica_id`,
`natureza`, `valor` e `fundo_id`.

- A composicao por categoria e' lida **so pelo auditor** (o mesmo gate de
  granularidade 'rubrica' da `v_serie_historica`: com a politica atual, quem
  tem granularidade 'rubrica' ou 'unidade' ve; o leitor, granularidade
  'fundo', recebe ZERO linhas).
- O **leitor** ve apenas os **totais**, derivados da view por fundo (creditos
  e debitos da Conta Condominio).

### 7. A FIXTURE (100% ficticia) e as relacoes verificadas

3 competencias (2026-08, 2026-09, 2026-10) com as 5 linhas de fundo do
RESUMO FINANCEIRO + a linha 'SALDO FINAL', a composicao do balancete (4
secoes) e a conta de despesas locais (agosto: a comprovar R$ 500,00 ·
setembro: R$ 300,00 · outubro: R$ 0,00 — "tudo comprovado").

Relacoes verificadas pela bateria:
- soma dos 5 saldos finais = `SALDO FINAL` do resumo (nos 3 meses);
- a linha 'SALDO FINAL' NAO entra na soma;
- o caixa local fica fora do saldo total;
- creditos da Conta Condominio = total de receitas ordinarias;
- debitos da Conta Condominio = total de despesas ordinarias;
- total de receitas extraordinarias = creditos dos 4 fundos que nao sao a CC;
- total de despesas extraordinarias = debitos dos 4 fundos que nao sao a CC;
- a categoria 'CAIXA LOCAL' das despesas ordinarias = os debitos do caixa
  local do mes;
- a cadeia de saldos atravessa as competencias (saldo final = saldo
  anterior seguinte);
- leitor ve os totais e **nao** ve a composicao; o auditor ve;
- o condominio alheio ve **ZERO** linhas; grants e RLS conferidos.

### 8. Validacoes

| Verificacao | Resultado |
|---|---|
| `supabase db reset` (39 migrations) | OK |
| Bateria pgTAP | **489 verificacoes — BUILD OK** (era 448; **+41** do teste 21) |
| Idempotencia das 3 migrations | OK (reaplicadas sem mudar o estado) |
| Front `npm test` | **50/50** (era 48; +2 do risco de dupla contagem) |
| Front `npm run lint` | **0 erros** (1 aviso cosmético) |
| Front `npm run build` | OK (com `404.html`) |
| Codificacao | UTF-8 valido, sem BOM; `.ps1` em ASCII puro |
| Ambiente local | bootstrap + fixture carregados; login do auditor OK, sem erro JS |

### 9. Estado do repositorio e confirmacoes

HEAD `4b4ade03417824d8c381b54a8a56732005e0027c` (Etapa A, commit local,
**sem push**); `origin/main` continua em `ddaf8ef`. **39 migrations**
(36 + 3).

**NENHUMA OPERACAO REMOTA** — nenhum SQL remoto, nenhum bootstrap remoto,
nenhum `db push`, nenhum `migration repair`, nenhum deploy. O Gate C continua
**bloqueado**.

### 10. Pendencias

1. **ETAPA C (telas iniciais)** — o Dashboard passa a ler
   `v_saldos_fundos_competencia` (card por fundo + "Saldo total") e
   `v_caixa_local` (card "A comprovar", com a idade do mais antigo); a
   composicao por categoria entra so para o auditor.
2. **O grafico por rubrica** precisa de dados por rubrica: a fixture da
   Etapa B e' do lado balancete (por fundo e por categoria). A decisao (se
   usa `lancamentos` classificados ou a serie da planilha-resumo) e' da
   Etapa C.
3. **O caminho versionado do catalogo** (rubricas, aliases, contas de
   origem) — pendencia do Gate C, registrada na Etapa 19: o seed nao roda no
   hospedado.
4. **`T-PENDENTE-01`** — validar a convencao de sinal do caixa local com o
   primeiro mes real que tenha adiantamento.

---

## Etapa 21 — ETAPA C: TELAS INICIAIS (DASHBOARD, MENU E COBERTURA) (15/11/2026)

### 1. O que foi feito

| Arquivo | O que e' |
|---|---|
| `supabase/migrations/20261115003400_fase0_fundo_origem_aplicacao.sql` | A coluna `fundos.fundo_origem_id`: a aplicacao financeira passa a ter o FUNDO DE ORIGEM (o Fundo de Reserva). Outras aplicacoes no futuro = outra linha em `fundos` (sem migration). |
| `supabase/migrations/20261115003500_fase0_aplicacao_financeira.sql` | A tabela `aplicacao_financeira_competencia` (espelho do extrato da aplicacao) + a view `v_saldos_aplicacoes` + o filtro de natureza na `v_saldos_fundos_competencia`. |
| `supabase/migrations/20261115003600_fase0_documentos_competencia.sql` | O catalogo `config_documentos_esperados` + a view `v_documentos_competencia` (o checklist dos 4 documentos por mes). |
| `supabase/tests/22_aplicacoes_cobertura.test.sql` | 35 assercoes (aplicacoes, transferencias neutras, cobertura, isolamento, grants). |
| `supabase/fixtures/ambiente_teste.sql` | Reescrita: 4 competencias, as aplicacoes, a transferencia do Fundo de Reserva para a conta de investimento e a entrada que volta dela, o 4o documento por competencia e uma aplicacao que NUNCA recebeu extrato. |
| `supabase/seed.sql` | A ligacao APL -> FR (a configuracao do condominio). |
| `supabase/bootstrap_teste.sql` | A APL volta a ser ATIVA e ligada ao FR; a rubrica de rendimento volta para a APL; o catalogo de documentos esperados entra no bootstrap. |
| `front/src/lib/painel.js` | As regras do painel: saldo total (administradora + aplicacoes), total de um recurso (administradora + aplicacao vinculada), variacao do mes (ordinario + extraordinario + movimentacoes), despesas por categoria, evolucao do saldo. |
| `front/src/features/painel/Dashboard.jsx` | O Dashboard em 3 linhas. |
| `front/src/features/pendencias/PendenciasCobertura.jsx` | A tela nova do checklist dos documentos. |
| `front/src/components/ui/CartaoFundo.jsx` | O cartao de um fundo (saldo final + anterior/creditos/debitos + a aplicacao vinculada). |
| `front/src/lib/rotas.js`, `App.jsx`, `Layout.jsx`, `context/SessaoContexto.jsx` | Menu com 3 modulos; o seletor de condominio some quando ha so um; o seletor de competencia lista so as que tem dado. |
| `front/src/styles/painel.css` | O layout responsivo (os cartoes empilham no celular). |
| `front/tests/painel_etapa_c.test.js`, `front/tests/dashboard_etapa_c.test.jsx` | 23 testes novos (as regras do painel e a tela). |

### 2. A CORRECAO DE ESCOPO — as aplicacoes financeiras

**O fato novo:** o Fundo de Reserva esta dividido em DUAS contas: a conta do
fundo na administradora e uma conta de investimento no BTG, administrada pelo sindico.
O BTG nao aparece no extrato nem no balancete da administradora. A saida de
out/2026 do Fundo de Reserva (conta 3500, "TRANSFERENCIA PARA CONTA
INVESTIMENTO") e' TRANSFERENCIA, nao despesa; e a entrada "TRANSFERENCIA DA
CONTA APLICACAO ..." na Manutencao de Pintura e' o dinheiro que volta da
aplicacao (o balancete a trata como outras receitas). As duas sao
movimentacoes entre contas do condominio: **neutras para o patrimonio**.

**O que mudou no modelo:**
- a APL (que a Etapa A tinha inativado) volta a ser ATIVA e ganha o
  `fundo_origem_id` = Fundo de Reserva; a rubrica de rendimento volta para a
  APL (e' o rendimento DO INVESTIMENTO);
- a nova tabela `aplicacao_financeira_competencia` espelha o EXTRATO da
  aplicacao: `saldo_anterior`, `aportes`, `rendimentos`, `resgates`,
  `impostos_tarifas` (IR, IOF e tarifas) e `saldo_final` — com CHECK de
  fechamento (o banco recusa a linha que nao fecha, espelhando o caixa local);
- **so existe linha da competencia cujo extrato CHEGOU**: competencia sem
  extrato nao tem linha (posicao desconhecida, nunca zero);
- a view `v_saldos_aplicacoes` devolve, para cada competencia, a ULTIMA
  posicao disponivel (com a competencia dela e quantos meses estao em
  atraso) e o indicador `desatualizada`. Uma posicao desatualizada NUNCA
  entra no saldo total como se fosse do mes: aparece separada, com alerta.

**As regras de calculo (novas):**
- "Fundo de Reserva total" = a conta do fundo na administradora + a aplicacao
  vinculada (R$ X.XXX,XX + R$ X.XXX,XX = R$ XX.XXX,XX em out/2026);
- "Saldo total" = as contas na administradora + as aplicacoes, **SEPARADOS** no card
  (R$ XX.XXX,XX + R$ X.XXX,XX = R$ XX.XXX,XX) — porque so as contas da
  administradora conferem com o balancete;
- a invariante se mantem: a soma dos 5 fundos da administradora = a linha 'SALDO
  FINAL' do balancete (comparacao, nunca soma);
- a variacao do mes nas contas da administradora = resultado ordinario + resultado
  extraordinario + movimentacoes entre contas (neutras):
  R$ X.XXX,XX + (-R$ X.XXX,XX) + (-R$ X.XXX,XX) = R$ X.XXX,XX.
  As receitas/despesas extraordinarias sao os valores dos 4 fundos MENOS os
  resgates/aportes da aplicacao (a transferencia nao e' receita nem despesa).

### 3. A COBERTURA DOS DOCUMENTOS

O catalogo `config_documentos_esperados` e' a lista, POR CONDOMINIO, dos
documentos esperados — cada tipo e' uma LINHA (um tipo novo nao exige
migration). A view `v_documentos_competencia` cruza o catalogo com as
competencias e faz LEFT JOIN com `fontes_importacao`: o documento que nao
chegou aparece como "nao recebido" (nenhum status inventado), com tres
estados — `recebido`, `recebido_nao_importado` e `nao_recebido`.

Os 4 documentos: extrato da conta corrente, balancete mensal, conta de
despesas locais e **extrato da conta de investimento** (a falta deste e'
**pendencia de auditoria**: ele nao aparece no extrato nem no balancete da
administradora — so o sindico tem).

O leitor ve SO O STATUS: a data de recebimento e a origem do arquivo ficam
restritas ao papel nominal (auditor, sindico e conselho fiscal). O caminho do
arquivo nunca e' exposto.

### 4. O DASHBOARD EM 3 LINHAS

1. **Saldo**: o "Saldo total" (as contas na administradora + as aplicacoes, com o
   detalhe no proprio card e a composicao ao clicar), um cartao por fundo (o
   saldo final em destaque; saldo anterior, creditos e debitos no detalhe; e
   a aplicacao vinculada, quando existe) e o "A comprovar (caixa local)" —
   **neutro** em zero ("tudo comprovado"), **alerta** acima de zero (com
   ICONE e TEXTO — nunca so cor — e a idade do adiantamento em aberto mais
   antigo).
2. **Mes**: Receitas ordinarias (creditos da Conta Condominio), Despesas
   ordinarias (debitos da Conta Condominio), Despesas locais (os debitos do
   caixa local, com o % das despesas ordinarias) e o Resultado ordinario; ao
   lado, a "Variacao do saldo no mes", detalhada em resultado ordinario,
   resultado extraordinario e movimentacoes entre contas. O selo
   "provisorio" continua.
3. **Graficos**: a evolucao do saldo total (3 meses) e as despesas por
   categoria (da composicao do balancete). Quem nao passa no gate de
   granularidade ve o **aviso de acesso restrito**, sem nenhum dado.

O resto: o seletor de condominio some quando ha so um; o seletor de
competencia lista so as que tem dado (padrao: a mais recente); os rotulos
visiveis passaram a ter acento; os cartoes de "Lancamentos" e "Transferencias
internas" sairam do Dashboard (ficam na Conciliacao); o menu ficou com
Dashboard, Conciliacao e Pendencias e cobertura (sem cadastro nem convites).

### 5. Validacoes

| Verificacao | Resultado |
|---|---|
| Bateria pgTAP (backend) | **524 verificacoes — BUILD OK** (era 489; **+35** do teste 22) |
| Idempotencia das 3 migrations novas | OK (reaplicadas sem mudar o estado) |
| Front `npm test` | **73/73** (era 50; **+23**) |
| Front `npm run lint` | **0 erros** (1 aviso cosmético) |
| Front `npm run build` | OK (com `404.html`) |
| App no navegador — **auditor** | Saldo total R$ XX.XXX,XX (R$ XX.XXX,XX na administradora + R$ X.XXX,XX em aplicacoes); 5 cartoes de fundo (o do FR mostra as DUAS contas: R$ XX.XXX,XX); "A comprovar" neutro ("tudo comprovado"); grafico de categorias VISIVEL; menu com 3 modulos; seletor de condominio ausente (so ha um) |
| App no navegador — **leitor** | Os MESMOS totais (o leitor ve os totais por fundo) e o **aviso de acesso restrito** no lugar do grafico de categorias; no checklist, so o STATUS dos documentos (sem data de recebimento) |
| Responsivo | Validado em **390 px** (os cartoes empilham) e em 1440 px |
| Codificacao | UTF-8 valido, sem BOM; `.ps1` em ASCII puro |

### 6. Estado do repositorio

**42 migrations** (39 + 3). HEAD local `fee0cdf` (Etapa B) + o commit da
Etapa C (pendente). **NENHUMA OPERACAO REMOTA** — nenhum SQL remoto,
nenhum bootstrap remoto, nenhum `db push`, nenhum `migration repair`,
nenhum deploy. O Gate C continua **bloqueado**.

### 7. Pendencias

1. **O caminho versionado do catalogo** (rubricas, aliases, contas de
   origem) — o seed nao roda no hospedado (Etapa 19). Agora inclui tambem o
   vinculo da aplicacao com o fundo de origem e o catalogo de documentos
   esperados.
2. **`T-PENDENTE-01`** — a convencao de sinal do caixa local so pode ser
   confirmada com o primeiro mes real que tenha adiantamento.
3. **A pendencia de auditoria do extrato da conta de investimento** — a view
   entrega o "sem extrato desde AAAA-MM" e os meses em atraso; a criacao da
   linha em `pendencias` depende do importador (que ainda nao existe).
4. **O grafico por categoria usa a composicao do balancete** (decisao da
   Etapa C); os lancamentos ficam para quando o importador do extrato
   existir.

---

## Etapa 22 — ETAPA D1: RECEPCAO E ORGANIZACAO DOS DOCUMENTOS (15/11/2026)

### 1. O que foi feito

O **importador** entrou no repositorio como pacote Python de linha de comando
(`scripts/importador/`, sem interface grafica), com o comando `receber`.

| Arquivo | O que e' |
|---|---|
| `scripts/importador/cli.py` | A linha de comando (`python -m scripts.importador receber ...`). |
| `scripts/importador/identificacao.py` | A identificacao do TIPO pelo **conteudo** (nunca pelo nome) e a competencia pelo periodo. |
| `scripts/importador/competencia.py` | A deteccao do periodo (com e sem o "de:") e a validacao do **mes cheio**. |
| `scripts/importador/organizacao.py` | A organizacao `AAAA-MM/`, o nome padronizado, o SHA-256, a duplicata e a **versao 2**. |
| `scripts/importador/registro.py` | O registro em `fontes_importacao` (e a criacao da competencia, se ela ainda nao existir). |
| `scripts/importador/texto.py` | A normalizacao do texto (sem acento) usada no casamento dos padroes. |
| `scripts/importador/db.py`, `config.py`, `modelos.py` | A conexao, as constantes e os modelos. |
| `scripts/testes/gerar_amostras.py` | O gerador das **amostras sinteticas** (a mesma estrutura dos documentos reais). |
| `scripts/testes/test_*.py` | 21 testes. |
| `scripts/requirements.txt` | As dependencias (pdfplumber, xlrd, openpyxl, psycopg2-binary, pytest, reportlab). |
| `docs/IMPORTADOR.md` | O manual do importador. |

### 2. As decisoes

1. **A identificacao e' pelo CONTEUDO**: o balancete pelo titulo "Balancete
   Mensal", a conta de despesas locais por "Conta Despesas Locais", o extrato
   da aplicacao por "Extrato" + "Aplicacao/Investimento", e o extrato pelo
   cabecalho de conta corrente da planilha. **Nenhum nome de condominio no
   codigo** (o app antigo tinha "QUINTA DE NIAGARA" fixo em dois lugares — foi
   removido).
2. **A competencia vem do periodo escrito no documento**, e so vale um **mes
   cheio** (do dia 1 ao ultimo dia). Um periodo cortado ou com as datas
   trocadas e' recusado **com o motivo**. O balancete escreve "Periodo
   01/10/2026 ate 31/10/2026" (SEM o "de:") — a forma antiga so aceitava o
   "de:"; agora as duas sao aceitas e a busca e' feita no texto inteiro (o
   extrator de PDF pode quebrar a linha).
3. **O texto e' normalizado (sem acento) antes do casamento dos padroes**: o
   PDF real traz acento ("Periodo", "COMPOSICAO"), mas o que decide o tipo e'
   a FORMA do documento. O texto original e' o que vai para o banco.
4. **SHA-256** (o app antigo usava MD5), com o hash gravado em
   `fontes_importacao.hash_sha256`.
5. **Nada e' sobrescrito**: duplicata exata (mesmo hash) e' ignorada; mesmo
   tipo e mesmo mes com conteudo diferente entra como **versao 2**
   (`__v2`), com o documento sinalizado para revisao (a mensagem vai para
   `fontes_importacao.mensagem`).
6. **O status "recebido"**: o enum `fontes_importacao.status` nao tem a
   palavra "recebido" — o estado equivalente e' `detectado` (o arquivo
   chegou, ainda nao foi importado). E' esse que a cobertura mostra como
   "recebido, ainda nao importado".
7. **Os documentos ficam fora do repositorio**: em
   `dados_trabalho/documentos/AAAA-MM/` (ja bloqueado pelo `.gitignore`). O
   `caminho_relativo` gravado no banco e' sempre relativo — o caminho
   absoluto da maquina nao entra no banco.

### 3. AValidated

| Verificacao | Resultado |
|---|---|
| `python -m pytest scripts/testes -q` | **21 passed** |
| Bateria do backend (pgTAP) | **524 — BUILD OK** (intocada) |
| Front (vitest) | **73/73** (intocado) |
| Execucao real da CLI | os 4 documentos identificados pelo conteudo, organizados com o nome padronizado e registrados em `fontes_importacao`; a cobertura passou a mostrar os 4 |
| Codificacao | UTF-8 valido, sem BOM; `.ps1` em ASCII puro |

### 4. Estado do repositorio

**42 migrations** (nenhuma nova nesta etapa). O commit anterior
(`7b7839e`) continua o HEAD ate a inclusao desta etapa.

**NENHUMA OPERACAO REMOTA** — nada no Supabase hospedado, nenhum `db push`,
nenhum deploy. O Gate C continua **bloqueado**.

### 5. Pendencias

1. **ETAPA D2** — o parser do balancete e da conta de despesas locais, as
   validacoes cruzadas e a promocao para as tabelas do painel (com o que
   reprovar ficando em staging, com o motivo).
2. **O aviso do card "Variacao do saldo no mes"** enquanto a ETAPA E nao
   existir: sem as movimentacoes entre contas classificadas, o resultado
   extraordinario tem de vir com o aviso "inclui movimentacoes entre contas
   ainda nao classificadas" (icone e texto).
3. **O caminho versionado do catalogo** (Etapa 19) e a **convencao de sinal
   do caixa local** (`T-PENDENTE-01`) seguem pendentes.
4. **A tabela de staging do balancete**: nesta etapa o que reprova fica em
   arquivo (JSON) na pasta de trabalho, sem migration nova. Se a ETAPA D2
   exigir staging no banco, e' uma migration a mais — e precisa de
   autorizacao.

---

## Etapa 23 - ETAPA D2: PARSER DO BALANCETE, VALIDACOES E PROMOCAO (15/11/2026)

### 1. O que foi feito

A **fatia 2 do importador** (a "D2"): o que o D1 recebia e organizava agora e'
**lido, conferido e promovido** para as tabelas do painel.

**O codigo novo** (`scripts/importador/`):

| Arquivo | O que faz |
|---|---|
| `parsers/balancete.py` | Le o balancete (3 paginas): a composicao de arrecadacao, as receitas e despesas ordinarias, os recebimentos e despesas de contas extraordinarias, o **RESUMO FINANCEIRO** (saldo anterior, creditos, debitos e saldo final de cada fundo), a linha **SALDO FINAL** (o total do documento) e o saldo do caixa local. |
| `parsers/despesas_locais.py` | Le o **resumo** da pagina 1 da conta de despesas locais: saldo anterior, creditos (as remessas), debitos (as despesas) e o saldo final. |
| `validacoes.py` | As **sete validacoes cruzadas** (V1 a V7). |
| `promocao.py` | A gravacao nas tabelas do painel, **em uma transacao**. |
| `processar.py` | O comando `processar`: le, confere e promove (ou manda para o staging, com o motivo). |

**O front** (`front/src/`):

- o card **"Variacao do saldo no mes"** passou a avisar (com icone e texto)
  que **"o resultado extraordinario inclui movimentacoes entre contas ainda nao
  classificadas"** — enquanto a ETAPA E nao existir, a saida para a conta de
  investimento (e a volta) estao dentro do resultado extraordinario;
- o eixo do grafico **"Evolucao do saldo total"** estava com `undefined` (o
  rotulo ja formatado era formatado de novo) e os rotulos do grafico
  **"Despesas por categoria"** se sobrepunham (os nomes das categorias do
  balancete sao longos). Corrigidos os dois.

### 2. A importacao real

A pasta real (`data\renamed` do app antigo, **somente leitura**) tem 18
balancetes, 18 contas de despesas locais, 18 extratos `.xls` e uma
planilha-resumo (2025-05 a 2026-10). A **importacao real** rodou sobre os
**17 meses de 2025-05 a 2026-09** — **outubro de 2026 ficou de fora**, para o
lancamento ser feito direto pelo app novo.

**Todas as 17 competencias passaram nas sete validacoes** e foram promovidas.

⚠️ **Este registro NAO reproduz os valores reais** — citar os saldos de
setembro de 2026 aqui os colocaria de volta no repositorio (a sanitizacao da
Etapa 9). O que foi conferido, sem citar os numeros:

| Verificacao | Resultado |
|---|---|
| As 5 linhas do `RESUMO FINANCEIRO` casaram com os 5 fundos do cadastro | 5 de 5 (o Benfeitorias so casou depois da decisao 4) |
| A soma dos saldos finais dos fundos = a linha `SALDO FINAL` | bateu ao centavo nas 17 competencias |
| O painel mostra os 5 fundos e o total | sim, e o total e' a soma dos 5 (nunca a linha `SALDO FINAL` somada junto) |
| O caixa local da competencia mais recente | fecha em zero ("tudo comprovado") |
| O aviso das movimentacoes entre contas | aparece no card de variacao |

Os numeros reais (e o total de setembro de 2026) ficaram **fora** do
repositorio: foram conferidos no banco local e no app, e sao os que a
administradora imprimiu no balancete.

### 3. Decisoes

1. **A V7 (saldo anterior) e' POR FUNDO**, e nao contra o total: o saldo
   anterior de cada fundo tem de bater com o saldo final do **mesmo** fundo
   na competencia anterior. (Na primeira versao ela comparava cada fundo com o
   total do balancete — reprovava 15 dos 17 meses.)
2. **A V6 compara com os debitos que SAO despesa**: a conta de despesas locais
   tem movimentos que nao sao despesa (a "DEVOLUCAO DO CAIXA" — o dinheiro que
   volta ao caixa local). O balancete tambem os exclui da categoria "CAIXA
   LOCAL", entao a conferencia usa os debitos **sem as devolucoes**. Os
   valores **brutos** continuam gravados (o CHECK de fechamento depende
   deles) e o `debitos_despesas` do banco e' o bruto.
3. **A V4/V5 nao sao "o erro da administradora"**: a saida do Fundo de Reserva
   para a conta de investimento e' um debito do fundo, e o balancete a
   classifica como despesa extraordinaria. A regra confere com o documento, mas
   a transferencia **nao e' despesa do condominio** — e' mudanca de lugar. Por
   isso o painel avisa (e nao o valor).
4. **O `seed.sql` passa a trazer os NOMES DE EXIBICAO dos fundos** ("Conta
   Condominio", "Conta Benfeitorias", "Fundo de Reserva", "Manutencao de
   Pintura", "Salao de Festas", "Porta Automatica", "Aplicacao Financeira").
   O importador casa a linha do balancete pelo **nome normalizado** (sem
   acento, maiusculas): "CONTA BENFEITORIAS" casa com "Conta Benfeitorias".
   Sem isso, a linha do Benfeitorias ficava **sem `fundo_id`** e o fundo
   sumia do painel (foi o que aconteceu na primeira importacao).
5. **O catalogo de documentos esperados foi para o `seed.sql`**: ele e'
   **configuracao** (todo ambiente novo precisa dele), e nao migration. Com ele
   no seed, a bateria roda depois de um `db reset` sem perder o catalogo.
6. **A duplicata exata nao e' movida, mas e' REGISTRADA**: o arquivo ja esta
   no lugar; o que o banco precisa saber e' que o documento **existe** (e' o
   que a cobertura mostra).
7. **A fixture da Etapa B foi de 2026-08..11 para 2024-01..04**: ela ocupava
   exatamente as competencias que os documentos reais iam ocupar. Os testes
   21 e 22 foram ajustados para o novo periodo.
8. **O que reprova fica num arquivo de staging (JSON)**, fora do repositorio,
   com o motivo — nao ha migration nova de staging.

### 4. O que foi validado

| Verificacao | Resultado |
|---|---|
| `python -m pytest scripts/testes -q` | **40 passed** (21 da D1 + 19 da D2) |
| Bateria do backend (pgTAP) | **524 — BUILD OK** |
| Front (vitest) | **73/73** |
| Front (lint) | 0 erros (1 aviso antigo do `react-refresh`) |
| Importacao real | 17/17 competencias promovidas; a soma dos 5 fundos = a linha `SALDO FINAL` em todas |
| App (auditor e leitor, 390 px e desktop) | os 5 fundos, o total, o caixa local e o aviso das movimentacoes; o **leitor nao ve** a composicao por categoria (o gate continua) |

### 5. Estado do repositorio

**Nenhuma migration nova** nesta etapa (o schema da Etapa B ja servia). As
migrations seguem em 42.

**NENHUMA OPERACAO REMOTA** — nada no Supabase hospedado, nenhum `db push`,
nenhum deploy. O Gate C continua **bloqueado**.

### 6. Pendencias

1. **A `planilha_resumo.xlsx`** (planilha-resumo de 2020-05 a 2026-10) e'
   **recusada** pelo D1 ("nao foi possivel ler a planilha"): o parser da
   planilha-resumo e' da **ETAPA E**.
2. **O extrato da conta de investimento (BTG) nao existe** na pasta real: a
   aplicacao fica "sem extrato recebido ate agora" e a posicao NAO entra no
   saldo do mes. E' por isso que o aviso das movimentacoes aparece.
3. **A linha da aplicacao no RESUMO FINANCEIRO**: em junho de 2025 o balancete
   traz "Conta Corrente APLICACAO FUNDO DE RESERVA 31/05/2025 BANCO BTG ...".
   O parser ignora essa linha (ela nao casa com nenhum dos 5 fundos). Ela
   **poderia** ser a fonte da aplicacao — a avaliar na ETAPA E.
4. **A ETAPA E**: o parser do extrato `.xls`, a conciliacao, a classificacao
   das transferencias entre contas (quando existirem, o aviso some), os
   comprovantes e o OCR.

---

## Etapa 24 - PORTA AUTOMATICA ATIVA: REGRA DE EXIBICAO, ALERTA DE SALDO NEGATIVO E NOTA "REGULARIZADO NO MES" (15/11/2026)

### 1. O que foi feito

A decisao da **Porta Automatica** (PA): ela volta a ser fundo ATIVO e o painel
passa a seguir as regras de exibicao e alerta decididas.

**Ambiente de teste:**

| Arquivo | Mudanca |
|---|---|
| `supabase/bootstrap_teste.sql` | A PA deixa de ser desativada no bootstrap (fica ATIVA, como no seed). |
| `supabase/fixtures/ambiente_teste.sql` | A serie ficticia ganha as linhas da PA: 2024-01 com debito de XXX,XX e saldo **negativo**; 2024-02 com credito de XXX,XX e saldo **zero** (o mes da regularizacao); 2024-03 com a linha **toda zerada** (o card oculto). Os SALDO FINAL de 2024-01 e 2024-02 foram ajustados para a soma fechar (a fixture continua 100% ficticia e coerente). A composicao do balancete ganhou as linhas da PA nas secoes extraordinarias de 2024-01 e 2024-02 (2024-03 nao tem linha zerada: documento nao lista valor zero). |

**Testes:**

- O teste 21 teve as contagens atualizadas (a view traz **6 fundos** por
  competencia: 18 linhas de fundo; 7 linhas por competencia com o total; a
  composicao tem **49** linhas) e **4 testes novos** (P1 a P3): o saldo
  negativo da PA, o credito que regulariza, a linha toda zerada presente no
  banco. A invariante S8 passou a dizer o que a regra exige: **a soma dos
  fundos (exibidos e ocultos) = a linha SALDO FINAL em todos os meses** —
  ocultar o card zerado nao pode mudar o total.
- O teste 22 ajustou a contagem de fundos da view (os 5 de negocio + a PA).

**Front:**

- `painel.js`: duas funcoes puras novas. `fundosVisiveis` (card so para o
  fundo com ALGUM campo diferente de zero) e `situacaoDoFundo` (o saldo final
  NEGATIVO e a saida de negativo para zero — a regularizacao).
- `CartaoFundo.jsx`: alerta **"saldo negativo"** (icone + texto, nunca so cor,
  com a borda e o fundo do estado de alerta) e a nota **"regularizado no
  mes"** (icone + texto) na competencia em que o fundo saiu de negativo para
  zero. A correcao fica VISIVEL sem apagar o historico.
- `Dashboard.jsx`: a lista de cards usa `fundosVisiveis`; a composicao do
  modal e as buscas de fundo continuam na lista COMPLETA.
- `painel.css`: as variantes de aviso do card (negativo = erro; regularizado
  = sucesso).

### 2. O ACHADO DE AUDITORIA (sem concluir a causa)

A Porta Automatica aparece nos documentos reais apenas em **abr/2026 e
mai/2026** (ausente nos demais meses): com saldo negativo de **R$ XXX,XX** em
abr/2026 (debito de XXX,XX no balancete), zerado em **mai/2026** (credito de
XXX,XX). **Causa a verificar no extrato de abril e de maio** — a ETAPA E. O
painel nao chama isso de erro de lancamento: mostra o ALERTA no mes do saldo
negativo e a NOTA "regularizado no mes" na competencia da correcao. Este
registro fica como achado em aberto; o diario nao conclui a causa.

### 3. As regras decididas

1. A PA fica **ATIVA** no cadastro (seed e bootstrap); o painel tem de bater
   com o SALDO FINAL em TODOS os meses — a PA entra no total quando tiver valor.
2. O card de um fundo so aparece se **algum** dos quatro campos (saldo
   anterior, creditos, debitos ou saldo final) for diferente de zero; o fundo
   com a linha toda zerada fica **sem card**, mas a linha dele continua no
   banco e na soma do total.
3. Fundo com saldo final **negativo** gera alerta no painel (icone e texto,
   nunca so cor).
4. Na competencia em que o fundo sai de saldo negativo para **zero**, o card
   mostra a nota **"regularizado no mes"**.

### 4. O que foi validado

| Verificacao | Resultado |
|---|---|
| `python -m pytest scripts/testes -q` | 40 passed (sem mudanca no importador) |
| Bateria do backend (pgTAP) | **528 - BUILD OK** (eram 524; +4 da PA) |
| Front (vitest) | **86/86** (eram 73; +9 de visibilidade/situacao, +4 do Dashboard) |
| Front (lint) | 0 erros |
| Reset + reimportacao | 17/17 competencias reais promovidas de novo |
| App (auditor) | abr/2026: saldo total = a linha SALDO FINAL do documento, card da PA em ALERTA com -XXX,XX; mai/2026: card da PA com 0,00 e a nota "regularizado no mes"; set/2026: sem card da PA (mes sem a linha) e saldo total = o documento |

### 5. Estado do repositorio

**Nenhuma migration nova** (as mudancas ficam no bootstrap, na fixture, nos
testes e no front). NENHUMA OPERACAO REMOTA - nada no Supabase hospedado,
nenhum `db push`, nenhum deploy. O Gate C continua **bloqueado**.

### 6. Pendencias

1. **(nova) O `saldo_anterior` da linha SALDO REAL**: o `promocao.py` grava
   nessa linha, como saldo anterior, a SOMA dos saldos finais dos fundos do
   PROPRIO mes (e nao o saldo do mes anterior). O painel nao usa esse campo (a
   linha de total da view so expoe o saldo final), mas vale corrigir na ETAPA E
   para a serie ficar auditavel campo a campo.
2. (mantida) A `planilha_resumo.xlsx` recusada pelo D1 — parser da ETAPA E.
3. (mantida) O extrato da conta de investimento (BTG) nao existe na pasta
   real: a aplicacao fica "sem extrato recebido ate agora".
4. (mantida) A linha da aplicacao no RESUMO FINANCEIRO de jun/2025 — avaliar
   na ETAPA E.
5. (mantida) A ETAPA E: parser do extrato `.xls`, conciliacao, classificacao
   das transferencias, comprovantes e OCR (inclui verificar a causa do saldo
   negativo da PA nos extratos de abril e maio).

---

# Etapa 25 (F1) — Layout do Dashboard

Data: 15/11/2026. Escopo: APENAS o layout do Dashboard (a parte F2, de envio de documentos pelo app, fica para depois da confirmação da proposta de back-end). Nenhuma migration nova; nenhuma operação remota.

## O que mudou

### 1. A FAIXA SUPERIOR (o seletor de competência saiu do `Layout`)

- O seletor de competência vivia na barra comum do app (`app__filtros`) e valia para todas as telas. Agora cada tela renderiza o próprio seletor:
  - **Dashboard** — faixa superior (`.painel__faixa`): seletor à ESQUERDA e o **Saldo total à DIREITA**, no mesmo nível, com o valor em destaque (`.indicador--saldo`). O card do saldo total SAIU da grade de cards (não duplica). Abaixo do valor: a composição resumida (`.saldo__composicao` / `.saldo__linha`) — "R$ X nas contas da administradora" e, quando há posição do mês, "+ R$ Y em aplicações"; clicar mantém o modal de composição. O rótulo da competência NÃO se repete dentro do card. Em tela estreita (<= 640 px) a faixa empilha: seletor (e o futuro botão de envio, F2) em cima, saldo total logo abaixo em largura total.
  - **Conciliação** — a faixa (`.app__filtros`) com o seletor fica acima do conteúdo, incluída tanto no fluxo normal quanto no estado vazio "Selecione uma competencia" (para o usuário trocar o mês mesmo sem dados).
  - **Pendências e cobertura** — idem (a cobertura mostra TODOS os meses; o seletor muda o mês do painel/conciliação, que compartilham o contexto).
  - **Layout** — sobrou apenas o seletor de condomínio (quando há mais de um) e o `<Outlet>`.

### 2. Cards de fundo refeitos

- Valor principal em destaque (mesmo estilo dos demais indicadores), abaixo uma grade FIXA de 3 colunas (`.fundo__detalhe`): **Saldo anterior | Créditos | Débitos** — rótulo pequeno acima (`lowercase`, 11 px), valor abaixo (12 px, `tabular-nums`), as mesmas colunas idênticas em todos os cards. Créditos com prefixo "+" e débitos com "−" (sinal e texto, nunca só cor); valor ausente (célula suprimida) continua "—", sem sinal.
- Em 390 px a grade vira 3 LINHAS: rótulo à esquerda, valor à direita (`justify-content: space-between`).
- Alturas uniformes por linha: `.linha` com `align-items: stretch` e `minmax(280px, 1fr)`; a grade do detalhe fica ancorada ao pé do card (`margin: auto 0 0`). O bloco extra da aplicação do Fundo de Reserva quebrava o alinhamento — agora há um ESPAÇO RESERVADO (`.fundo__rodape`, min-height 34 px) abaixo do detalhe em TODOS os cards; no FR ele é preenchido com o bloco da aplicação (`.fundo__aplicacao`); nos demais fica vazio. Resultado medido: os 3 cards de fundo de uma linha com detalhes com MESMO top/bottom e alturas iguais da linha (202 px). No celular o espaço reservado some (`min-height: 0`), pois cada card ocupa a linha inteira.
- Grade responsiva: `minmax(280px, 1fr)` (auto-fit). O restante do painel (variação do mês, gráficos, a comprovar) foi preservado.

## O que foi validado

| Verificação | Resultado |
|---|---|
| Front (vitest) | **93/93** (eram 86; +7: faixa do saldo total, sinais "+"/"−", "—" sem sinal, composição sem repetir competência, FR com aplicação, sem posição) |
| Front (lint) | 0 erros (o warning antigo do `SessaoContexto.jsx` permanece) |
| App em 1440 px (iframe 1440×1875) | faixa: seletor à esquerda, saldo total à direita; detalhes dos fundos no MESMO top/bottom; linhas de cards com alturas iguais (202/202/202); sinais "+"/"−" |
| App em 390 px (iframe 390×844) | faixa empilha (seletor em cima, saldo total em largura total); detalhe do fundo vira 3 linhas (rótulo à esquerda, valor à direita); bloco Aplicação do FR com rótulo à esquerda e valor à direita; espaço reservado some |
| Dados | set/2026: saldo total R$ XXX.XXX,XX ("nas contas da administradora"); FR com "Aplicação — sem posição"; estado vazio sobrescreve também o saldoTotal (card vazio na faixa, nunca valor inventado) |

Nota: o browser do sandbox trabalha em ~687 px de largura; as larguras 390 e 1440 foram verificadas em iframes de largura fixa carregando o MESMO app (as media queries avaliam a largura do iframe). As capturas ficaram no temp do sistema, FORA do repositório.

## Pendências

1. (nova) A F2 depende da confirmação da proposta de back-end (bucket `documentos`, RPC de registro de envio, `--pendentes` no importador). A F1 foi para commit local; **a F2 ficou na proposta**, como combinado.

---

# Etapa 26 (F2) — Envio de documentos pelo aplicativo

Data: 15/11/2026. Escopo: o envio de documentos pelo app (front + Storage + RPC + importador). Nada no Supabase remoto; commit local, sem push.

## Decisões do usuário (ajustes aprovados antes de codar)

1. `ALTER TYPE ... ADD VALUE ('recebido','recusado')` em migration própria, anterior às que usam os valores.
2. Coluna `versao` explícita, com default 1.
3. Deduplicação por `(condomínio, hash)` — independente de layout (o layout só é conhecido pelo importador); índice parcial único `fontes_hash_unico_envio` garante no banco.
4. Upload ANTES do registro; caminho determinístico → re-envio seguro; objeto existente = sucesso; se o registro falhar, erro e reenvio; no importador, objeto ausente no bucket (404) → `recusado` com mensagem, sem derrubar os demais.
5. Extrato da conta de investimento fica como `recebido` com a mensagem "leitura de conteúdo ainda não implementada" — NUNCA `importado`. Rótulo na tela: "recebido (leitura pendente)".
6. Chave de serviço só em `.env.local` (fora do Git, fora de VITE_*); importador filtra sempre pelo condomínio; checagem automática que falha o build se a chave aparecer no front ou no repositório (`scripts/verificar_chaves.py`, rodada pelo pytest).
7. crypto.subtle só em HTTPS/localhost; fora disso, mensagem "o envio exige conexão segura" em vez de falhar em silêncio.
8. `tipo_envio` restrito aos tipos do catálogo — FK (condominio_id, tipo_envio) → config_documentos_esperados(condominio_id, tipo), não texto livre.

## O que foi construído

### Back-end (5 migrations novas, locais)

- `20261115010000_fase0_enum_status_recebido_recusado.sql` — `status_fonte_arquivo` ganha `recebido` e `recusado` (ALTER TYPE em migration própria).
- `20261115010100_fase0_documentos_bucket.sql` — bucket privado `documentos`, 20 MB, apenas PDF/XLS/XLSX/CSV; policies: select e insert SÓ para auditor do próprio condomínio (caminho prefixo = condomínio do usuário); sem UPDATE nem DELETE (versão 2 = objeto novo; o recusado fica para correção); leitor nada.
- `20261115010200_fase0_fontes_importacao_envio.sql` — colunas `tipo_envio` (FK para o catálogo do condomínio), `caminho_storage`, `versao` (default 1); índice único parcial `fontes_hash_unico_envio` (condominio_id, hash_sha256) onde tipo_envio não é nulo; `config_documentos_esperados.extensoes_aceitas` (o catálogo passa a carregar as extensões por tipo).
- `20261115010300_fase0_rpc_envio_documento.sql` — as três RPCs (SECURITY DEFINER, donas app_owner, search_path fixo, REVOKE triplo + grant a authenticated):
  `fn_listar_tipos_envio`, `fn_consultar_envio_documento` (antes do upload: `nao_enviado` | `duplicata` (com data e situação anterior) | `versao_n`), `fn_registrar_envio_documento` (confere tudo de novo: papel, hash, tamanho 1 B–20 MB, nome original válido, caminho determinístico `{cond}/{AAAA-MM}/{tipo}/{sha256}.{ext}` com a extensão do tipo, competencia localizada ou criada no próprio condomínio (mês livre); dedup atomico — o mesmo arquivo não registra duas vezes; se o envio anterior deste hash ficou `recusado`, o reenvio volta para 'recebido' com `reprocessado: true` — o arquivo volta para a fila).
- `20261115010400_fase0_view_documentos_competencia.sql` — a cobertura passa a casar também por `tipo_envio` (o arquivo enviado pela web com layout provisório `enviado:<tipo>` aparece na cobertura); o `recusado` tem ramo próprio ('recusado').

O `config_grants_permitidos` segue o contrato: só relações (tabelas/views/sequences) — nenhuma função entrou nele (a segurança das RPCs é a tríade REVOKE triplo + T44/T45 + 07/08). O seed ganhou `extensoes_aceitas` para os 4 tipos (extrato: xls,xlsx; balancete: pdf; despesas_locais: pdf; extrato_aplicacao: pdf,xls,xlsx,csv).

### Front

- `lib/envioDocumentos.js` — puros: sha256 via `crypto.subtle` (com fallback `FileReader` para navegadores sem `File.arrayBuffer`), montarCaminho, validação de tipo/tamanho/20 MB, `periodoPadrao` (o mês seguinte ao último com dados).
- `lib/uploadObjeto.js` — XHR com progresso real por arquivo (supabase-js não expõe progresso); `x-upsert: false`; "já existe" = sucesso idempotente (reenvio seguro).
- `components/envio/PainelEnvioDocumentos.jsx` — painel (tela cheia no celular): seletor de competência (qualquer mês, padrão = o mês seguinte ao último com dados); 4 campos sincronizados com o catálogo (`fn_listar_tipos_envio`), drag-and-drop + toque; nome original mantido; SHA-256 antes de qualquer envio; distingue `duplicata` (nada a reenviar, mostra a data), `versao_n` (avisa "será a versão N" e pede confirmação) e recusados; propaga a competência escolhida livremente; "recebido (leitura pendente)" para o extrato de investimento e "recebido, aguardando importação" para os demais (a cobertura e a tela respeitam o rótulo).
- Dashboard: botão "Enviar documentos" visível SÓ para auditor no topo (faixa superior). Pendências: atalho "Enviar" em cada documento faltante (só auditor), que abre o painel com a competência do card e o campo destacado; rótulos atualizados ("recebido, aguardando importação" e "recebido (leitura pendente)").
- `styles/envio.css` — painel responsivo, progresso por arquivo, campo destacado.

### Importador

- Novo modo `pendentes`: baixa de `documentos` os registros `recebido`, verifica pelo conteúdo (hash igual, tipo detectado = tipo do envio, período interno = competência escolhida); divergente (e 404) → `recusado` com motivo, arquivo mantido no bucket; extrato e extrato de investimento nunca são lidos (ficam `recebido`; o extrato diz "leitura do extrato ainda não implementada (ETAPA E)"); balancete + despesas válidos seguem o fluxo existente (validar → promover, com as mesmas travas); nada é apagado do bucket; nenhuma linha de conteúdo vai para log.
- `.env.local` com `SUPABASE_SERVICE_ROLE_KEY` (fora do Git); ambiente filtra sempre pelo condomínio (`--condominio-id` obrigatório). `scripts/verificar_chaves.py` varre o Git todo: se a chave aparecer em arquivo rastreado, no front, ou como JWT de service_role — o build falha. Roda pelo pytest (teste_chaves) e junto da bateria.

## O que foi validado

| Verificação | Resultado |
|---|---|
| pgTAP (novo teste 23) | 25/25 (RPCs: listar, consultar, registrar, duplicata, versão 2, hash inválido, competência alheia, leitor 42501, cobertura mostra "recebido aguardando importação", reenvio de recusado volta para a fila) |
| e2e Storage (`e2e_storage_documentos.py`) | 12/12 (auditor sobe no próprio condomínio; re-envio do mesmo caminho recusado e o objeto intacto; leitor não grava nem cria URL assinada; alheio não escreve; anon nada; sem update/delete) |
| Bateria completa (run_tests.ps1) | **BUILD OK — 571** |
| Front (vitest) | **114/114** (era 93; +19 do envio +2 do atalho em Pendências); lint 0 erros |
| Importador (pytest) | 43 passed (+2 novos) |
| App (auditor, em out/2026 e fora dela) | Dashboard mostra "Enviar documentos" para o auditor; o painel abre na faixa; campos e tipos conferem; Pendências mostra o atalho só nos faltantes; o auditor pode abrir e enviar; a leitura pendente aparece |
| App (leitor) | sem botão de envio em lugar nenhum; as rotas de Pendências/Conciliação nem aparecem no menu do papel |
| Ciclo real | uma tentativa inicial silenciosa registrou as 4 fontes no banco+bucket (a página crashou por um erro de ordem de declaração — corrigido); o `pendentes` recusou as três com "período interno ≠ competência escolhida" e marcou o investimento "recebido; leitura pendente" — nada alterado no painel; os artefatos sintéticos foram removidos do banco e do bucket ao final |
| Checagem de chave | testes verdes; nenhuma chave no repositório (git ls-files) |

## Incidentes e decisões registradas

1. **O clique "Enviar documentos" registrou as 4 fontes silenciosamente** e a tela vazou com `eAuditor is not defined` (erro de ordem de declaração no componente). Corrigido; o envio em si funcionou (upload, hash, RPC, registro — provado em pgTAP e no e2e). As 4 fontes foram apagadas do banco e do bucket ao fim do teste; nenhuma sobra de dado sintético permanece.
2. **`envio.css` falhou no postcss-import do Vite** com o path absoluto resolvendo para a raiz do projeto (ENOENT); troquei para `/src/styles/envio.css` — a resolução por URL funciona.
3. **Storage não permite DELETE direto** de `storage.objects` (a API); a limpeza dos objetos sintéticos foi feita pela Storage API com a chave de serviço, como mandado.
4. **`config_grants_permitidos` só rastreia relações** (nenhuma função até hoje) — minhas inserções de RPCs ali quebrariam o drift; removi e mantive o contrato (REVOKE triplo + T44/T45 protegem as funções).
5. **EOL**: `.gitignore` e `.gitattributes` preservam o EOL misto; nenhum arquivo convertido sem necessidade. O commit preserva a mensagem em UTF-8 sem BOM.

## Pendências

1. (nova) A **F2 não tem E2E de Promoção completa** contra dados reais (injetar um balancete sintético válido em 2026-10 promoveria para o painel; o caminho feliz foi validado por código + testes unitários + os 17 meses promovidos da ETAPA D; não foi executado contra o banco real para não alterar saldos).
2. (nova) O plano para `pendentes` em 2026-11/2026-12 (quando o auditor subir os documentos reais) é: rodar `python -m scripts.importador pendentes --condominio-id …` com a chave no .env.local; extrato corrente continua para a ETAPA E (não promove, só registra).
3. (mantida) `saldo_anterior` da linha SALDO REAL no `promocao.py` (soma do mês, não o saldo do mês anterior) — corrigir na ETAPA E.
4. (mantida) A `planilha_resumo.xlsx` recusada; o extrato da conta de investimento ainda ausente na pasta real.

---

# Etapa 27 (pós-F2) — INCIDENTE: dados importados apagados pela bateria e restaurados

Data: 15/11/2026. Motivo: os dados importados (mai/2025 a set/2026) sumiram na sessão da F2.

## A causa (erro deste agente)

Durante a F2, `supabase\tests\run_tests.ps1` foi executado nesta sessão (para validar o back-end novo). O runner executa `select public.test_limpar_dados();` antes de cada bateria, e essa função apaga TUDO: lançamentos, competências, fontes de importação, balancete, despesas locais, aplicações (não apaga usuários nem o cadastro de fundos/rubricas). O banco local ficou apenas com a fixture fictícia (2026-10). A ordem certa era: bateria primeiro, reimportação depois — exatamente o procedimento documentado na ETAPA 24. Não foi seguido; nada se perdeu de fonte externa (os documentos reais estão fora do repositório, somente leitura), mas o banco local ficou vazio de dados reais por algumas horas.

## Como foi restaurado

1. Verificado que `C:\Users\andre\AppData\Local\Temp\opencode\docs_reais\documentos` (a pasta organizada, 2025-05 a 2026-09) estava intacta.
2. `python -m scripts.importador receber --entrada <entrada2-flat> --documentos dados_trabalho\documentos --condominio-id …` — 51 documentos identificados (52 arquivos; a `planilha_resumo.xlsx` recusada, como de costume).
3. `python -m scripts.importador processar --documentos dados_trabalho\documentos --condominio-id … --ignorar 2026-10` — **17/17 competências promovidas** (2025-05 a 2026-09), mesmo resultado da ETAPA 24.
4. Verificação independente: saldo total de set/2026 = **XXX.XXX,XX** (idêntico ao medido antes do incidente); Porta Automática: abr/2026 −XXX,XX e mai/2026 0,00 (idem); aplicacoes = 0 (o extrato do BTG continua inexistente); cobertura da Pendências visível de novo (18 competências). Não há o que "reimportar" de novo para os dados reais — o processar é idempotente (limpa e regrava por competência).

## Lição registrada

`run_tests.ps1` SÓ pode rodar em banco que pode ser zerado (o padrão de recriação documentado: reset → fixture → importação DEPOIS). Depois de rodar a bateria, a reimportação é OBRIGATÓRIA antes de devolver o ambiente ao usuário. Este registro existe para ninguém repetir.

## Estado depois da restauração

Banco local idêntico ao estado pós-ETAPA 24: 19 competências (17 reais + 2 da fixture), 17 meses promovidos, PA registrada como antes. Nada no remoto. Commit local anterior (F2) permanece válido.

---

## Verificação do motivo da recusa de setembro/2026 (pedido do usuário)

O usuário apontou o arquivo em `~\Desktop\condominio\app condominial\` e pediu para verificar o motivo da recusa. **O arquivo é o mesmo** que está no bucket (sha256 `44be555e…`, 2.084.671 bytes) — a recusa é desse arquivo mesmo.

A comparação página a página com o extrato de outubro (legível) mostra o que o arquivo tem de fato:

| Página | Outubro (legível) | Setembro (o arquivo recusado) |
|---|---|---|
| 0-1 (capa/índice) | 319-429 caracteres (o título, o período, o nome) | **45 caracteres** (só a linha do SAC) + 440/476 **curvas** — os rótulos desenhados |
| 2 (**Sumário**) | rótulos + números como texto | os **números** como texto (fonte Moderat-Mono), os **rótulos** como curvas |
| 3-4 (fundos) | rótulos + números como texto | os **números** como texto, os rótulos como curvas |
| 5 (**Conta corrente — Movimentação**) | 657 caracteres: os créditos, os débitos, os saldos | **ZERO caracteres** (só o SAC) + 700 curvas — **os números também vieram desenhados** |
| 6-8 (perfil/disclaimers) | texto | 3.787/3.792/596 curvas (texto desenhado) |

Ou seja: o arquivo **não está corrompido** — ele é uma emissão "híbrida", em que o BTG desenhou os rótulos (e, na página da conta corrente, os próprios números) como curvas. **O que falta é justamente o que diz o que entrou e o que saiu da conta** — sem isso não há como separar aporte de resgate, e a conta não fecha.

**A prova de que os números que sobraram estão certos:** o Sumário de setembro (lido só pelos números) dá o total líquido de **XX.XXX,XX** e o saldo dos fundos de **XX.XXX,XX** — e o extrato de **outubro** diz, nas próprias linhas legíveis, que o saldo anterior da conta era **XX.XXX,XX** e o dos fundos **XX.XXX,XX**. Bate exatamente. O arquivo está correto; é o **formato de emissão** que impede a leitura.

**Conclusão:** a recusa está correta e a mensagem ficou mais precisa ("os rotulos vieram VETORIZADOS ... e, com eles, os numeros que dizem o que entrou e o que saiu da conta corrente tambem nao da' para ler"). Sem OCR (que o projeto não tem e não pode enviar para serviço externo), a única saída é **uma nova emissão do BTG com texto selecionável** — ou um extrato em outro formato (Excel/HTML), que o parser também leria.

---

# Etapa 36 — a CARGA HISTORICA do BTG (a planilha do app antigo) e a regra do SALDO REPETIDO

Data: 17/11/2026. Contexto: a entrada de dados vira um script mensal
consolidador; a planilha `Planilha controle do condominio.xlsx` (o app
antigo) traz o historico da conta de investimento de 04/2024 a 08/2026,
e a conta precisa de uma regra para os meses sem extrato (a partir de
2026-11).

## O que foi feito

**1. A migration `20261117010000_fase0_btg_historico_saldo_repetido`.**
Em `aplicacao_financeira_competencia`:

- colunas novas: `movimentacao_liquida`, `origem` (check em `extrato`,
  `planilha_historica`, `repetido`) e `data_ultima_atualizacao`;
- `aportes`/`resgates`/`rendimentos` aceitam NULL (celula vazia = dado
  desconhecido, NUNCA zero inventado);
- o check de rendimentos >= 0 foi derrubado (a PERDA do fundo e' fato
  contabil real: -XXX,XX em 04/2025);
- o check `aplicacao_financeira_equacao` virou tres formas: composicao
  (mesmo parcial — componente confirmado e o outro verificado como zero),
  movimentacao liquida e sem movimento;
- `v_saldos_aplicacoes` IGNORA linhas `origem = 'repetido'` (a repeticao
  e' computada POR ELA, nunca contada como dado real) e expoe
  `posicao_origem` e `data_ultima_atualizacao` (as colunas novas entram
  NO FIM do select: `create or replace view` recusa reordenar coluna).

**2. O importador: comando `carga_btg_historico`** (`historico_btg.py`,
DRY-RUN por padrao, `--aplicar` grava):

- le os blocos `APLICACAO BTG` da aba `resumo do saldo`, respeitando as
  EPOCAS: em 04-05/2024 o rendimento esta em C; de 06/2024 em diante, o
  rendimento esta em D e C e' a movimentacao liquida;
- a COMPOSICAO so e' confirmada por fonte: 2025-05 (X.XXX,XX, no extrato
  real) e 2025-07 (XX.XXX,XX = XX.XXX + X.XXX,XX, nas abas
  `extrato M07-25`) viram `aportes`; os demais meses com C preenchido
  ficam `movimentacao_liquida` com aviso na Auditoria (o usuario decide);
- a coluna G (`TOTAL FUNDO RESERVA`) e' IGNORADA como fonte;
- o seed completo (29 competencias) vai para
  `dados_trabalho/btg_historico/seed_btg_historico.csv` FORA do Git; o
  banco recebe SOMENTE 2025-05 a 2026-08 (decisao da Fase 0);
- a pre-verificacao da equacao (o espelho do CHECK) recusa ANTES do banco
  a linha que nao fecha — e o banco segue sendo a ultima palavra
  (savepoint por linha; licao: o psycopg2 NAO tem
  `connection.savepoint()`, tem que ser `savepoint`/`rollback to
  savepoint` em SQL);
- a conferencia final do `--aplicar` espera 18 competencias.

**3. A regra do SALDO REPETIDO** (`linha_repetida_btg`): a partir de
2026-11, mes sem extrato gera linha com o saldo final da ultima
competencia real, movimento todo NULL, `origem='repetido'`,
`competencia_origem` e `data_ultima_atualizacao` — para o consolidador
mensal futuro (aba BTG). NUNCA se aplica a < 2026-11.

**4. O front.** O card `Conta Investimento BTG` usa a origem da posicao
(aviso "saldo do historico — planilha do app antigo" quando a posicao
vem da carga) e a DATA da ultima atualizacao ("Saldo de dd/mm/AAAA,
ultimo extrato BTG recebido" — e `formato.data()` foi corrigido para ler
data pura `AAAA-MM-DD` como LOCAL, senao o fuso atrasava um dia). Quando
a composicao e' desconhecida, o detalhe mostra "Movimento liquido" no
lugar de aportes/resgates (nunca "R$ 0,00" inventado).

**5. Testes.** 34 testes Python novos
(`scripts/testes/test_historico_btg.py`, planilha sintetica), 13 testes
pgTAP novos no teste 22 (R1–R13: rendimento negativo, movimentacao
liquida, origem/data na view e a linha repetida IGNORADA — nunca saldo do
mes, nunca ultima posicao), e 125 testes do front passando.

**6. A bateria completa (`run_tests.ps1`) — BUILD OK, 584 testes.**
Primeira rodada com 3 falhas, todas de ajuste fino desta etapa:

- **O `supabase test db` NAO e' a bateria**: ele nao provisiona as
  fixtures (`/tmp/fixtures`), nao liga `track_functions` e ainda roda
  arquivos que nao sao pgTAP (`05_drift_grants_remoto.sql`, que roda
  contra o REMOTO, e `drift_entre_ambientes.sql`) — as falhas em massa
  ("No such file or directory", exit 3) eram artefato do executor, nao
  regressao. O executor canônico e `supabase\tests\run_tests.ps1`;
- **o `create or replace view` da ETAPA 36 tinha derrubado o
  `security_barrier` da view** — restaurado (e a `03500` ganhou
  `drop view if exists` antes de recriar a view: com as colunas novas no
  fim, o `create or replace` dela recusa — "cannot change name of view
  column" — e as 6 migrations novas ainda NAO estao no remoto, entao
  editar a 03500 e' seguro);
- **a migration nova entrou na lista de idempotencia do runner**
  (depois da 03500);
- **o REVOKE explicito da view** foi acrescido na migration nova (a
  auditoria estatica exige o revoke NA PROPRIA migration);
- **BOM** no `scripts/importador/parsers/extrato.py` (regra do repo:
  UTF-8 sem BOM) e um travessao nao-ASCII no `run_tests.ps1` — os dois
  apontados pela varredura de encoding.

**7. A reimportacao pos-bateria** (a bateria zera os dados reais — o
procedimento da ETAPA 24: reset -> fixture -> importacao DEPOIS): os 2
extratos do BTG voltaram PELO MESMO CAMINHO do app (login do auditor com
token real, upload no bucket `{cond}/AAAA-MM/extrato_aplicacao/{hash}.pdf`
— os objetos ja estavam la, o reset so apaga as linhas — e
`fn_registrar_envio_documento`), `pendentes` promoveu os dois, e a carga
`--aplicar` regravou as 15 do seed. O banco local fechou com **17
competencias** de novo (a conferencia 17/18 segue pendente da decisao
sobre 2026-06). Achado de passagem: os PDFs do BTG NAO passam pelo
`receber` local (o titulo "Extrato da / Conta Investimento" quebra de
linha e o de setembro nem tem texto) — o caminho deles e o envio pelo
app, onde o tipo e' escolhido no formulario.

## A carga no banco LOCAL (o Supabase REMOTO NAO foi tocado)

Dry-run e `--aplicar` rodaram no LOCAL: 15 das 16 competencias do seed
gravadas + as 2 do extrato real = **17 competencias**. A 16ª (2026-06)
foi RECUSADA pelo check da equacao: a planilha traz saldo final
XX.XXX,XX, mas anterior + movimento + rendimento da XX.XXX,XX
(diferenca de XXX,XX) — conforme a regra, NADA corrigido sozinho: a
linha esta no relatorio de recusas e na Auditoria, aguardando decisao.
A conferencia final, portanto, deu 17/18 ate a decisao do usuario sobre
2026-06. A continuidade 08/2026 (XX.XXX,XX) → 09/2026 (extrato real)
fechou.

## A Auditoria (11 ocorrencias, nenhuma corrigida)

CSV em `dados_trabalho/btg_historico/auditoria_btg_historico.csv`:

- **7 meses com movimento sem composicao** (C preenchido, fonte
  inexistente ou nao conferida): 2024-06 (XXX,XX), 2024-09 (X.XXX,XX),
  2024-11 (XX.XXX,XX), 2025-01 (X.XXX,XX), 2025-02 (X.XXX,XX), 2025-04
  (X.XXX,XX) e 2026-02 (-XX.XXX,XX, resgate) — ficam em
  `movimentacao_liquida`, aportes/resgates NULL;
- **2025-07**: o saldo anterior (XXX.XXX,XX) nao e' o saldo final de
  2025-06 (XXX.XXX,XX) — diferenca de -XXX,XX;
- **2025-12**: rendimento vazio e saldo parado (XXX.XXX,XX);
- **2026-04 e 2026-05**: rendimento idêntico (XXX,XX) — provavel erro de
  copia;
- **2026-06**: a equacao nao fecha (XX.XXX,XX contra XX.XXX,XX) — e a
  mesma linha que o banco recusou.

## Pendencias

- Decisao do auditor sobre as 11 ocorrencias (em especial 2026-06, que
  completa as 18 competencias quando decidida);
- Supabase REMOTO: migration + carga pendentes de aprovacao explicita
  (com o relatorio do dry-run em maos);
- `supabase test db` zera os dados: depois de rodar, reimportar (fontes
  dos extratos reais + `pendentes` + esta carga).

## Continuacao da Etapa 36 — a correcao de 2026-06 e o drift remoto (17/11/2026)

**1. A correcao de 2026-06 veio da planilha (o usuario corrigiu a celula de
origem — nada de correcao fixa no codigo).** Releitura + carga refeita:

- 2026-06 agora fecha: B=XX.XXX,XX, D=XXX,XX, E=XX.XXX,XX (a equacao
  fecha; E gravado no banco);
- continuidade: saldo final 2026-06 (XX.XXX,XX) = saldo anterior 2026-07;
- **18 competencias** no banco local (16 do seed 2025-05..2026-08 + as 2
  do extrato real, 09 e 10/2026); CLI: "conferencia fechou: 18
  competencias";
- CSV de Auditoria: **10 ocorrencias** (7 movimentacao_liquida_sem_
  composicao: 2024-06, 2024-09, 2024-11, 2025-01, 2025-02, 2025-04,
  2026-02; saldo_anterior_diverge 2025-07; rendimento_vazio_saldo_parado
  2025-12; rendimento_idenitico_ao_mes_anterior 2026-05);
- **novidade reportada, NAO corrigida**: com a correcao de 2026-06, a
  planilha cascategou e 2026-08 fechou em E=XX.XXX,XX (caiu XXX,XX) — o
  extrato REAL de setembro abre com XX.XXX,XX. Nova ocorrencia
  `continuidade_extrato_real` no JSON da carga (encontrado XX.XXX,XX,
  esperado XX.XXX,XX, celula `resumo do saldo!B680:E680`). E' o mesmo
  delta da discrepancia original — decisao e' do usuario;
- serializacao do relatorio JSON corrigida (`_padrao_json` no `cli.py`:
  Decimal do banco -> float, date -> ISO) — quebrava o registro da
  operacao depois da carga aplicada.

**2. O `05_drift_grants_remoto.sql` estava ESTRUTURALMENTE quebrado.**
Reproduzido no local via `docker cp` + `psql -f`: o primeiro `do $$`
(T42..T50, linha 63) fechava na linha 417 e o bloco T51..T59 (Fase 1.2)
ficava ORFAO no nivel superior ("syntax error at or near 'if'"). O
comentario `-- (o $suffix$literais$ ...)` da linha 71 foi testado
isoladamente e NAO e' a causa (psql nao abre comentario dentro de
dollar-quote; o teste minimo passou). Correcao: reaberto um segundo
`do $$ declare v_falhas/v_qtd/v_lista begin` antes do T51 e fechado
`end; $$;` antes do T50-storage. Validado no local: **21 verificacoes,
0 falhas** (3 informativas). Commit `9da014a` (com o `_padrao_json`),
sem push.

**3. O remoto continua NAO tocado.** `npx supabase migration list`
confirma: remoto so ate `20261112001900` — **28 migrations atras**; a
17010000 NAO pode ir sozinha (depende da tabela + view + CHECK da
03500, e a entrada em `config_grants_permitidos` da view vem da
propria 03500, linha 276). Pre-voo (drift remoto + dry-run + backup)
montado; aplicacao so depois de OK explicito, em duas etapas. A senha
do remoto NAO esta em arquivo nenhum do repo (o `supabase/.temp/
pooler-url` traz so usuario/host) — o usuario executa.

**4. O painel local ficou SEM DADOS e foi reposto (procedimento do app).**
Causa: a bateria (`run_tests.ps1`) zera o banco e a reimportacao
pos-bateria repoe SO os extratos do BTG — os 17 meses de balancetes
(2025-05..2026-09) ficaram de fora (composicao, caixa local,
serie historica e conciliacoes vazios; so sobravam artefatos do e2e).
Reposicao: `receber` da pasta real do app antigo
(`data\renamed`, SOMENTE LEITURA — os 54 documentos sao duplicata exata
e sao REGISTRADOS de novo, linhas 108-112 do `cli.py`) + `processar`
(18 competencias validadas nas sete validacoes e promovidas).

- **LICAO (violacao corrigida na hora): `receber` SEM `--sem-mover`
  MOVE os arquivos que nao sao duplicata** — os 3 de 2026-10
  (balancete, despesas locais, extrato) sairam da pasta real
  (55 -> 52). Restabelecidos com copia (pasta real de volta a 55).
  A regra daqui pra frente: `receber` da pasta real SEMPRE com
  `--sem-mover`;
- **outubro de 2026 foi promovido por engano** (o `processar` le a pasta
  organizada inteira; a decisao anterior era deixar 2026-10 FORA — o
  proprio `--help` usa `--ignorar 2026-10` de exemplo). Revertido:
  `serie_historica_resumo` (6), `balancete_composicao` (31),
  `caixa_local_competencia` (1) e os 2 `status_competencia`
  (balancete/caixa_local) de 2026-10 apagados; as 2 fontes voltaram a
  `detectado`. O outubro do app (14 lancamentos do extrato classificado,
  2 conciliacoes) NAO foi tocado;
- estado final: 17 meses de balancete + caixa local + serie (2025-05 a
  2026-09), 18 posicoes de BTG, outubro so com o extrato do e2e como
  antes.

## Pre-voo do REMOTO aprovado com condicoes (17/11/2026)

O usuario analisou o relatorio de pre-voo e aprovou a sequencia com 7
condicoes (a autorizacao cobre SO diagnostico remoto e preparacao de
backup; qualquer alteracao no banco de producao exige OK explicito):

1. **Corrigir os comandos de backup** — FEITO:
   - versao do CLI verificada: **2.107.0** (`npx supabase --version`);
   - flags conferidas no `--help` desta versao: `--file`, `--data-only`,
     `--role-only`, `--schema`, `--linked` — todas validas;
   - **`--data-file` NAO existe** no 2.107.0 (sugestao anterior da
     sessao estava errada); dump de dados = `--data-only --file`;
   - dump de roles = `--role-only --file` (recriar roles ANTES do
     schema na restauracao);
   - os comandos corretos ja existem: **o procedimento do Gate A**
     (`docs/DEPLOY_REMOTO.md` §4.9, comprovado em 14/11 com ensaio de
     restauracao que reproduziu 21/21) e o canônico — exportacao por
     schema (`public`, `storage`, `supabase_migrations`), roles,
     checksums SHA-256 e container descartavel isolado;
   - `--linked` + prompt interativo de senha: NENHUMA senha/token/DSN
     em relatorio, comando ou arquivo;
   - evidencia via `db dump --local --dry-run`: o dump ESTRUTURAL
     EXCLUI `auth`, `storage` e todos os schemas gerenciados pela
     plataforma (lista `--exclude-schema` do pg_dump; DDL deles e
     gerenciado pela plataforma); o dump de DADOS (`--schema "*"`)
     INCLUI os dados de `auth`/`storage` exceto as tabelas de
     historico de migrations (`auth.schema_migrations`,
     `storage.migrations`, `supabase_functions.migrations`), e usa
     `session_replication_role = replica` + `--column-inserts`;
   - limitacoes ja documentadas em §4.9: auth (usuarios/sessoes) nao
     exportavel com seguranca; ARQUIVOS fisicos dos buckets nao estao
     no PostgreSQL (so metadados); vault/secretas/chaves de API e
     configuracoes do projeto fora do escopo do dump.
2. **A ocorrencia de continuidade de R$ XXX,XX (2026-08 x 09/2026)
   PRESERVADA** — nenhum ajuste automatico: ela segue no JSON da carga
   (`carga_btg_historico.json`, tipo `continuidade_extrato_real`) e no
   CSV de Auditoria; decisao e' do usuario.
3. **Primeira operacao remota autorizada: SO o drift SQL corrigido**
   (`supabase/tests/05_drift_grants_remoto.sql`, somente leitura — cria
   so TEMP table; o teste de storage do T50 roda em transacao propria
   com rollback). Execucao e do usuario (a senha do remoto nao esta no
   repo). Esperado: 21 linhas (1-10 e 12-22) + resumo; o n=11 (T50
   acesso efetivo) sai `informativo` no hospedado (objeto de teste sem
   INSERT direto no storage).
4. Apos o drift, apresentar a saida completa das 21 verificacoes e o
   resumo.
5. Nada aplicado no remoto: sem migrations, sem INSERT/UPDATE/DELETE,
   sem carga historica — mantido (remoto segue so ate 20261112001900).
6. Apos o drift, AGUARDAR autorizacao para o backup remoto (comandos
   do Gate A §4.9).
7. Depois do backup: planejamento individualizado das 28 migrations
   pendentes (dependencias, operacoes destrutivas, dados, riscos,
   verificacoes).

## DRIFT REMOTO executado (17/11/2026) — resultado completo

O usuario redefiniu a senha do banco remoto (o Supabase NAO permite
visualizar a senha apos a criacao — so redefinir) e executou o
`05_drift_grants_remoto.sql` corrigido via `psql -f` no container.
Resultado: **21 verificacoes — 9 ok, 3 informativas, 9 FALHA**
(resumo: "DRIFT FALHOU — 9 de 21 verificacoes com problema").

**Ok (9)**: T42 (lista permitida x real — NENHUM drift nos grants
atuais), T43/T43b, T44/T44b, T45, T46, T49, T41.
**Informativas (3)**: T47/T48 (ACL residual da plataforma em
storage.objects/buckets — esperado no hospedado), T59 (0 de 2 funcoes
novas).
**FALHA (9), em DUAS classes distintas:**

- **CLASSE A — bootstrap NAO rodou (2):**
  - T50 (n10): default privilege do `postgres` no schema `storage`
    concede ALL a anon/authenticated/service_role (a ACL bruta da
    plataforma);
  - T51 (n14): `app_owner` COM CREATE no schema public — o F-01.
  => o `supabase/bootstrap/01-zerar_privilegios_remoto.sql` e
  PREREQUISITO do backlog, antes de qualquer `db push`;
- **CLASSE B — Fase 1.2 ausente (7)**: T52 (3 tabelas), T53 (2
  funcoes), T54 (12 triggers), T55 (`auditoria_log.txid`), T56 (2
  colunas de fonte nas conciliacoes), T57 (constraint do par
  canonico), T58 (`app_owner` sem SELECT em `config_grants_permitidos`
  — o grant vem da `20261113002550`, no backlog). Todas sanadas pelas
  proprias migrations pendentes — nao exigem acao separada.

**Achado de passagem (defeito no arquivo, a corrigir depois):** a
verificacao n11 (T50 acesso EFETIVO do anon ao storage) nunca aparece
nem no local nem no remoto: o `insert` dela esta DENTRO da transacao
que o `rollback` da linha 743 desfaz, e as configs que ela le usam
`set_config(..., true)` (local a transacao) — o teste e codigo morto
na forma atual. Nao afeta o diagnostico (as outras 21 respondem).

Estado do remoto apos o drift: INALTERADO (somente leitura; TEMP table
descartada ao fim da sessao). Aguardando autorizacao do usuario para o
backup (Gate A, §4.9).

## BACKUP REMOTO executado (17/11/2026) — Gate A §4.9, sem alteracoes

O usuario rodou os 7 dumps do procedimento do Gate A com `--linked`
(senha no prompt interativo, NADA em historico/arquivo). Artefatos em
`dados_trabalho\backup_remoto_17_11\` (FORA do Git), com SHA-256:

| Artefato | Bytes | SHA-256 (prefixo) |
|---|---|---|
| 01_public_schema.sql | 182.707 | A78C987E… |
| 02_public_data.sql | 7.243 | 0ED3FA0F… |
| 03_storage_schema.sql | 118.422 | 60C70185… |
| 04_storage_data.sql | 2.218 | F71E5452… |
| 05_migrations_history.sql | 887 | 18B99FBB… |
| 06_roles.sql | 591 | C79A577A… |
| 07_migrations_history_data.sql | 266.001 | 5B635B9B… |

Observacoes: (1) o pg_dump avisou FK CIRCULAR em `lancamentos` no dump
data-only — tratado: o dump do CLI abre com
`SET session_replication_role = replica;` (desliga triggers na
restauracao), que e' exatamente o hint do proprio pg_dump; (2) o dump
de DADOS do public tem 7 KB — o remoto NAO tem dado real (so
configuracao); risco de perda de dado na aplicacao das migrations e'
minimo; (3) restauracao na ordem: roles (06) -> estrutura (01/03/05)
-> dados (02/04/07).

## AJUSTE DA CONTAGEM e PLANEJAMENTO DAS MIGRATIONS PENDENTES

`npx supabase migration list` corrigiu a contagem: o remoto esta
**27 migrations atras** (nao 28 — o listing anterior estava truncado e
nao mostrava a 03600 e as 10000-10400). O bloco pendente e' exatamente
o `20261113002000` ao `20261117010000` (27 arquivos).

**Etapa ZERO (prerequisito, NAO e' migration):** o
`supabase/bootstrap/01-zerar_privilegios_remoto.sql` — sanar a CLASSE
A do drift (T50: defaults do postgres sobre storage; T51/F-01:
app_owner com CREATE). Verificacao: drift de novo; n10/n14 devem virar
ok ANTES de qualquer `db push`.

**O bloco pendente em 5 grupos:**

- **Grupo 1 — endurecimento Fase 1/1.1 (02000-02400):** RLS de
  `pendencias` (A1), coalesce nas agregacoes (A5), policy de update de
  anexos (A2, drop+recreate), privilégios do anon no storage (A7,
  revoke triplo; a 02400 completa e registra grant na lista
  permitida);
- **Grupo 2 — Fase 1.2 (02450-02650):** default privileges de PUBLIC
  (02450), integridade de tenant nas RPCs (02500 — reescreve
  fn_aprovar_staging), regularizacao do app_owner (02550 — e' o que
  mata o T58 do drift; faz `delete from config_grants_permitidos` de
  uma entrada inoperante e purga `acesso_log` antigo), conciliacao com
  estados (02600 — cria tabelas/funcoes; delete cirurgico dentro de
  funcao), auditoria hibrida (02650 — cria a trilha tecnica com 12
  triggers, coluna txid — T54/T55);
- **Grupo 3 — Fase 1.3/1.4 (02700-03010):** estado da competencia
  (02700), v_meus_condominios (02800), leituras da conciliacao (02900),
  catalogo de granularidade COM CONTEUDO (03000 — popula
  `granularidade_ordem`, que no remoto esta VAZIA), inicializacao de
  visibilidade (03010 — drop+recreate de trigger em `condominios`);
- **Grupo 4 — Etapas B/C do painel (03100-03600):** saldos por fundo
  (03100), caixa local (03200), composicao do balancete (03300),
  fundo_origem da aplicacao (03400 — drop/re-add de CHECK),
  **aplicacao_financeira + v_saldos_aplicacoes (03500 — drop view +
  recria; entrada em config_grants_permitidos; dependencia DIRETA da
  17010000)**, cobertura de documentos (03600);
- **Grupo 5 — Etapa F2 e BTG (10000-10400, 17010000):** enum de status
  do envio (10000 — `alter type add value` em migration PROPRIA, que
  e' obrigatorio no Postgres), bucket `documentos` + policies (10100 —
  drop/recreate), colunas/travas do envio (10200 — drop/re-add de FK),
  RPCs do envio pelo app (10300), view da cobertura (10400) e a
  migration do BTG (17010000 — alter table + 3 formas da equacao +
  recria da view com barrier; e' a ULTIMA).

**Operacoes destrutivas do bloco (todas idempotentes e por design):
drop/recreate de policies (02200, 03200, 03300, 03500, 03600, 10100),
drop/recreate de view (03500), drop/re-add de CHECK e FK (03400,
10200), drop/recreate de trigger (03010), deletes cirurgicos dentro de
SECURITY DEFINER (02500/02600/02700), delete de entrada de
config_grants (02550) e purga de acesso_log antigo (02550). NENHUM
drop de tabela de negocio, NENHUM trunc, NENHUM dado real afetado (o
remoto nao tem).**

**Verificacao apos o push (§4.10):** `migration list` = 48/48;
drift de novo — TUDO ok exceto as 3 informativas; `select count(*)`
em `config_grants_permitidos` (o §4.10 antigo falava em 24 linhas —
com as migrations novas o numero exato sai do teste 22 da bateria);
`granularidade_ordem` populada; `db push --dry-run` ANTES listando
27 pendentes. Depois do push: aplicacao da CARGA (16 do seed) e' uma
DECISAO SEPARADA do usuario.

## ETAPA 0 e ETAPA 1 EXECUTADAS no remoto (17/11/2026) — bootstrap + push

**Bootstrap (`01-zerar_privilegios_remoto.sql`) rodou** (psql do
usuario, senha no prompt): defaults de `postgres` sobre `storage`
REVOGADOS (T50 sanada); conferencias finais LIMPAS — nenhuma linha
"CONCEDE ACESSO A ANON/AUTHENTICATED" para postgres/app_owner; so
schemas internos da plataforma e o risco residual aceito do
`supabase_admin` (24 linhas, todas categorizadas). WARNINGs de A7
(revocacao de anon em storage nao aplicavel por propriedade) sao o
desenhado — a protecao efetiva e o RLS (drift T49 = ok). O bootstrap
NAO mexe no CREATE do app_owner (por design): a T51 e sanada pela
`20261113002550` (padrao D5: grant -> alter owner -> revoke na mesma
transacao).

**`supabase db push --linked --yes` aplicou 27/27 migrations** sem
nenhum erro — o remoto esta em 48/48 (igual ao local). O dry-run
previo listou exatamente as 27 esperadas. Os WARNINGs de A7 durante a
02300 sao os de sempre (limitacao de propriedade da plataforma,
registrados como warning).

**Verificacao de referencia (local):** `config_grants_permitidos` = 28,
`granularidade_ordem` = 3, 43 tabelas em `public`. O
`verifica_pos_push.sql` (no container, `/tmp/verifica_pos_push.sql`,
somente leitura) confere os tres valores contra o remoto.

**Pendente da verificacao final (§4.10):** o drift remoto de novo —
esperado TUDO ok exceto as 3 informativas (T47/T48/T59); as 9 falhas
anteriores devem zerar (Classe A pelo bootstrap + 02550; Classe B pelo
push). Depois: a CARGA (16 do seed) aguarda OK explicito do usuario.

## VERIFICACAO FINAL OK — etapa 1 ENCERRADA (17/11/2026)

O drift rodou de novo no remoto: **"DRIFT OK — todas as 21
verificacoes passaram (3 informativa(s))"** — 0 falhas. As 9 falhas
de antes zeraram (Classe A: bootstrap + 02550; Classe B: push) e as
3 informativas sao as de sempre (T47/T48 residual da plataforma,
T59 service_role herdado). A conferencia de referencia bateu com o
local: `config_grants_permitidos` = **28**, `granularidade_ordem` =
**3**, 43 tabelas em `public`. O remoto esta no MESMO estado
estrutural e de seguranca do local (bateria BUILD OK 584).

**Pendencia unica: a CARGA HISTORICA (etapa 2)** — 16 competencias do
seed 2025-05..2026-08, origem `planilha_historica`, `fonte_id = null`,
savepoint por linha. Precisa no remoto: condominio + fundo com
`natureza='aplicacao_financeira'` ativo. A ocorrencia
`continuidade_extrato_real` (XXX,XX) segue PRESERVADA (sem ajuste
automatico). So com OK explicito do usuario.

## CADASTRO NO REMOTO — decisoes e SQL controlado (17/11/2026)

A carga falhou no remoto com `RuntimeError: o condominio nao tem
nenhuma aplicacao financeira cadastrada` — diagnostico pelo
`02_public_data.sql` do backup: **o remoto e' virgem** (so as 16 linhas
de `config_grants_permitidos` do estado pre-push; SEM condominio,
perfis, membros, fundos).

**Decisoes do usuario (17/11/2026):** (1) metodo = SQL controlado
derivado do `seed.sql`, SEM usuarios de teste (o front nao existe
ainda — Fase 2 — entao "via app" seria de qualquer forma SQL a mao no
Studio); (2) identidade IGUAL ao seed (id
`11111111-1111-1111-1111-111111111111`, "Condominio Residencial
Exemplo") — o comando da carga ja montado continua valido e e' o id
testado no local; (3) fundos = os 7 do seed (CC, BENF, FR, PINT, SAL,
PA, APL) — o fluxo mensal vai precisar de todos quando o remoto entrar
em operacao.

**Artefato:** `dados_trabalho\cadastro_remoto_condominio.sql` (FORA do
Git — `dados_trabalho/` ignorado). Conteudo: 2 inserts idempotentes
(`on conflict do nothing`) de condominios + fundos (APL com
`fundo_origem_id` = FR, exigido pela FK; `ativo = true` explicito —
default da tabela, mas escrito para leitura clara) + 4 conferencias de
leitura no fim: condominio = 1, fundos = 7, aplicacao_financeira_ativa
= 1, `config_visibilidade` = 1 (a policy nasce pelo trigger da
`20261114003010` no insert do condominio). O minimo viavel seria FR +
APL (FK), mas o usuario escolheu o conjunto completo do seed.

**Execucao:** psql do usuario, senha no prompt interativo. Depois do
cadastro: carga `carga_btg_historico` no remoto — dry-run primeiro
(`Insercoes: 16`, nada recusado), depois `--aplicar`; `$env:PGPASSWORD`
via `Read-Host -MaskInput` (o psycopg2 nao tem prompt de senha). A
ocorrencia `continuidade_extrato_real` (XXX,XX) segue PRESERVADA.

## ETAPA 2 EXECUTADA — cadastro + carga BTG no remoto (17/11/2026)

**Cadastro OK** (`dados_trabalho\cadastro_remoto_condominio.sql`,
psql do usuario): `INSERT 0 1` (condominio) + `INSERT 0 7` (fundos).
Conferencias: condominio = 1, fundos = 7, aplicacao_financeira_ativa
= 1, `config_visibilidade` = **4** (uma por granularidade — esperado;
o local tem 4 por condominio tambem: 8 no total com os 2 condominios
do seed e do e2e). A conferencia do arquivo dizia "esperado 1" —
numero errado meu; corrigido o comentario no arquivo.

**Carga OK** (dry-run conferido antes, depois `--aplicar`): **16
insercoes** (2025-05 a 2026-08), origem `planilha_historica`,
`linhas_que_o_banco_recusa: []` — as 16 fecham a equacao (o CHECK
`aplicacao_financeira_equacao` e' a ultima palavra). 2026-06 fecha com
a planilha corrigida (XX.XXX,XX + XXX,XX = XX.XXX,XX). Saldo final de
2026-08 = XX.XXX,XX. Registro da operacao em
`dados_trabalho\btg_historico\carga_btg_historico.json`.

**"CONFERENCIA FALHOU: esperadas 18 ... encontradas 16" — artefato do
criterio fixo, NAO e' problema de dado:** o `cli.py:294` hardcodeia
`esperado = 18` (16 do seed + extratos reais de 09 e 10/2026), que e'
o estado do LOCAL (onde esses extratos ja foram promovidos pelo fluxo
mensal). No remoto virgem eles ainda nao existem (entram pelo fluxo
mensal, decisao separada), entao 16 e' o certo. A mensagem pede
"REPORTAR AO AUDITOR" — este paragrafo e' o report. Ajuste do CLI
(esperado calculado ou mensagem condicional) fica como pendencia
PEQUENA a decidir.

**Ocorrencia XXX,XX PRESERVADA:** a conferencia de continuidade do
`historico_btg.py` (L913) procura 09/2026 com `origem='extrato'` no
banco — no remoto ainda nao existe, entao a ocorrencia nao reapareceu
AINDA. Quando o extrato real de 09/2026 for importado/promovido no
remoto, o delta de XXX,XX (XX.XXX,XX vs XX.XXX,XX) sera' acusado de
novo, SEM correcao automatica, como sempre. A ocorrencia segue
documentada no diario (4 pontos) e a decisao continua pendente do
usuario. Nota: o registro JSON e' por execucao (caminho fixo) — a
execucao do remoto SOBRESCREVEU o registro da execucao local; os
numeros da ocorrencia estao preservados aqui no diario.

**Pendencias abertas:** (1) verificacao final da carga no remoto com
`dados_trabalho\verifica_carga_remota.sql` (5 blocos: por origem,
lista das 16, equacao nas 3 formas, continuidade interna — a quebra
conhecida de 2025-07 vem da planilha e ja' esta na Auditoria como
`saldo_anterior_diverge` — e a ausencia de 09/2026 'extrato');
(2) decidir o ajuste do `esperado = 18` do CLI; (3) a ocorrencia
XXX,XX aguarda decisao do usuario; (4) rubricas/aliases/contas_origem
e usuarios reais do remoto: cadastro separado, quando o fluxo mensal
for ligado la'.

## VERIFICACAO FINAL DA CARGA OK — implantacao ENCERRADA (17/11/2026)

`dados_trabalho\verifica_carga_remota.sql` rodou no remoto, os 5
blocos fecharam como esperado:
1. por origem: **16 x planilha_historica** (nada de 'extrato' ou
   'repetido');
2. lista: as 16 com os valores do registro da carga (2026-06 fecha
   com a planilha corrigida: XX.XXX,XX + XXX,XX = XX.XXX,XX);
3. equacao: **0 linhas** fora do CHECK nas 3 formas (segunda palavra —
   o CHECK do banco continua sendo a ultima);
4. continuidade interna: **1 linha** — 2025-07 (XXX.XXX,XX vs
   XXX.XXX,XX), a quebra conhecida que VEM da planilha e ja' esta na
   Auditoria como `saldo_anterior_diverge`;
5. ausencia de 09/2026 'extrato': **0** (a ocorrencia XXX,XX segue
   preservada — nada ajustado sozinho).

**Estado final do remoto:** 48/48 migrations, drift OK (21
verificacoes, 0 falhas), referencia igual ao local (28/3/43),
condominio + 7 fundos cadastrados, 16 competencias BTG carregadas.
**Pendencias restantes:** (1) ajustar o `esperado = 18` do
`cli.py:294` (mensagem condicional ou deixar documentado); (2) a
ocorrencia `continuidade_extrato_real` (XXX,XX) aguarda decisao do
usuario; (3) rubricas/aliases/contas_origem + usuarios reais do
remoto, quando o fluxo mensal for ligado la'; (4) codigo morto da
verificacao n. 11 do `05_drift_grants_remoto.sql` (correcao fora do
caminho critico).

## SANITIZACAO DOS DOCS + INTEGRACAO GITHUB PAGES (17/11/2026)

**Decisao do usuario:** o dado do condominio fica SOMENTE no Supabase;
o GitHub Pages publica o front que le de la' (login + RLS). O
repositorio publico (`andreperez27/anperez_condominios`, Pages ativo
com landing desde 14/11) NAO pode carregar valores reais nos docs.

**Sanitizacao executada** (script fora do Git): varredura completa de
`docs\*.md` com padrao de dinheiro BR (`X.XXX,XX`) e ponto-decimal
(`XXXX.XX`); **366 substituicoes** em 8 arquivos; forma preservada
(`XX.XXX,XX` continua distinguivel por magnitude de casas). Mantidos:
fixture sintetico (1.030,00/1.080,00/2.803,00 e derivados),
tolerancias de teste (0,50/0,51), tamanhos de build, versoes de CLI,
numero da LGPD (falso positivo de dinheiro), numeracao de andar no
QUALIDADE L301. Referencias de documento de inadimplencia
(`RC.ATR.UN.######` e derivados) mascaradas linha a linha
(INVENTARIO e QUALIDADE). Zero sobras reais no inventario final.
Nenhuma linha ganha/perdida (substituicao in-place).

**Regra nova no AGENTS.md (regra 6):** docs versionados NAO citam
valor real do condominio; valor real fica no banco e em
`dados_trabalho\` (fora do Git); fixture pode ser citado. Nota de
sigilo no cabecalho deste diario.

**Limitacao conhecida (historico):** a sanitizacao vale a partir do
novo commit — os commits ANTERIORES ja publicados (ate 14/11)
continuam com valores reais no historico do GitHub. Rewriting de
historico (`git filter-repo` + force push) e' opcao separada a
decidir.

**Plano de integracao (aprovado por partes):** (1) rebase dos 39
commits locais sobre o stub `Create main.yml` do origin e push;
(2) workflow real do Pages substituindo o stub de 1 byte (build do
`front/` com `base '/Anperez_condominios/'` — ja nativo no
`vite.config.js` — e `404.html` de deep link); (3) secrets do repo
`VITE_SUPABASE_URL` e `VITE_SUPABASE_ANON_KEY` gravados via `gh` (a
anon key e publica por design; a protecao e o RLS); (4) primeiro
usuario: Dashboard Auth -> Add user (Auto Confirm) + SQL controlado de
`perfis` + `membros` (papel auditor) com o uid criado; (5) Site URL
do Auth = a URL do Pages.

---

# Etapa 35 — a leitura NUMERICA do extrato do BTG (setembro promovido) e o monitor do app antigo

Data: 17/11/2026. Contexto: na Etapa 33 o PDF vetorizado de set/2026 foi
**recusado** (sem camada de texto). O usuário apontou que o app antigo
(`~\Desktop\condominio\app condominial`) **lê esse PDF** — o
`scripts/monitor_btg.py` dele, com a planilha `Planilhas/monitor_btg_investimentos.xlsx`
e o histórico `output/monitor_btg_dados.json`.

## O que foi feito

**1. O truque do app antigo, portado para o nosso parser.** O
`monitor_btg.py` antigo não faz OCR: ele lê os NÚMEROS (que saem como texto)
pela **identidade contábil** de cada bloco. Portei essa via para
`parsers/extrato_aplicacao.py` (`_parse_layout_numerico`):

- a página do **Sumário** é a que tem percentuais, ≥12 números e nenhuma data;
  nela, a **conta corrente** é o bloco com os 4 valores IGUAIS (o saldo dela
  não se moveu no mês), o **total** é o que fecha bruto = conta + fundos, e
  os **fundos** é o que sobra;
- a linha **"Total em fundos"** é a que fecha bruto − IR = líquido E bate com
  o Sumário;
- a **competência** vem da data mais recente do documento (`RE_DATA_BTG` agora
  casa datas no INÍCIO de linha, porque neste layout a data vem colada aos
  números);
- a leitura é recusada se a conta corrente mudou no mês (as movimentações
  dela não se leem neste layout) ou se a variação dos fundos não bate com a
  variação do patrimônio.

**2. Setembro/2026 PROMOVIDO.** Reprocessado: validado pelas equações E1–E6
(todas OK), cruzado com o JSON do app antigo (patrimônio XX.XXX,XX,
rendimento XXX,XX, sem entradas nem saídas — idêntico) e promovido. A posição
no banco agora encadeia: **set XX.XXX,XX → XX.XXX,XX → out XX.XXX,XX** — o
saldo anterior de outubro é exatamente o saldo final de setembro. O fluxo
(`pendentes.py`) ganhou o caminho do período não escrito: no layout numérico
a competência vem das datas do arquivo e a conferência é a data não ser
posterior ao fim da competência (`periodo_confirmado`/`data_mais_recente` em
`DadosExtratoAplicacao`).

**3. O monitor do app antigo, copiado para cá.** O usuário autorizou a cópia:

- `scripts/monitor_btg.py` — o script, **versionável** (adaptado: lê os PDFs
  de `dados_origem/`, grava em `dados_trabalho/monitor_btg/`, e sem PDF novo
  regenera a planilha do histórico);
- `dados_origem/monitor_btg/monitor_btg_dados.json` e
  `monitor_btg_investimentos.xlsx` — o histórico e a planilha, FORA do Git
  (dado do condomínio; o `.gitignore` já bloqueia a pasta);
- **conferência cruzada**: o monitor regerado na nova casa mostra
  set XX.XXX,XX (rendimento XXX,XX) e out XX.XXX,XX (aporte XX.XXX,XX,
  resgate XX.XXX,XX) — os mesmos números do importador. A fonte de verdade da
  posição no painel segue sendo o **extrato lido pelo importador**; o monitor
  é derivado, serve de teste independente.

## Decisões

- **Não usar o JSON do monitor como fonte do painel**: duplicaria o estado
  (o extrato no bucket já é a verdade). O monitor fica como conferência.
- O `extrato_ilegivel` sintético (que não fecha nenhuma identidade) continua
  **recusado**, agora com a mensagem da leitura numérica — as duas falhas de
  teste viraram correção de mensagem, não de comportamento.

## Estado e pendências

- Python: 57 passed/1 skipped. Banco: `aplicacao_financeira_competencia` com 2
  linhas (set e out), ambas `importado`/`extrato_aplicacao_v1`.
- Fila do importador: só o `.xls` da conta corrente (out/2026), pendência da
  Etapa 34 (classificação → staging → aprovação → conciliação).
- O card do front agora mostra setembro com o movimento dele (rendimento
  XXX,XX, sem aporte nem resgate).

---

# Etapa 34 (pós-E) — ETAPA E (fatia 1): o PARSER do extrato da conta corrente (planilha .xls)

Data: 16/11/2026. Contexto: o `processar_envios.bat` deixava dois documentos na fila — o extrato do BTG de set/2026 (**recusado**, o PDF vetorizado) e o extrato da conta corrente de out/2026 (**.xls**, "leitura ainda não implementada"). O BTG foi resolvido na Etapa 33; esta etapa é a **primeira fatia da leitura do `.xls`**.

## O que foi feito

**O parser do extrato** (`scripts/importador/parsers/extrato.py`, com `LinhaExtrato`/`DadosExtrato` em `modelos.py`), seguindo o desenho já escrito em `docs/IMPORTACAO.md` §4.2:

- **Três layouts, um parser**: `extrato_v3` (6 colunas: Conta | Descrição Conta | Data | Histórico | Débito | Crédito), `extrato_v2` (5 colunas, coluna 0 com "código - DESCRIÇÃO") e `extrato_v1` (5 colunas com o código puro — **fora do escopo**: o app antigo o lia errado, data virava histórico; o arquivo vira **pendência**, nunca é processado às cegas);
- **A regra de ouro**: o parser NÃO decide o que a linha significa — extrai o que está escrito, com o número da linha, e para. Classificar é etapa seguinte;
- **A conversão do valor é pelo TIPO da célula** (o corpo vem numérico — 0.0 / XXXX.XX — e o bloco RESUMO vem em texto BR — 'XXX.XXX,XX'), nunca pela coluna;
- **A normalização do histórico**: a unidade ("RC.UN.000033" → 33), o documento ("RB.53708659") e o vencimento ("V.10/09/26" → 10/09/2026, com a janela de 2 dígitos explícita);
- **O AUTO-TESTE obrigatório por arquivo**: as somas do corpo são comparadas com o bloco RESUMO do próprio extrato (saldo inicial + créditos − débitos = saldo final). Se não bater (R$ 0,01), o arquivo é **bloqueado** com a diferença — é o teste que teria pegado o bug do layout v1.

## A prova (nos arquivos REAIS, fora do repositório)

**Os 18 extratos da pasta real fecham exatamente contra o próprio RESUMO** — nenhum arquivo reprovado:

| Arquivos | Layout | Resultado |
|---|---|---|
| 2025-05, 2025-06, 2026-06 a 2026-10 | `extrato_v3` | fecha |
| 2025-07 a 2026-05 | `extrato_v2` | fecha |
| out/2026 (o enviado pelo app) | `extrato_v3` | 778 linhas · créditos XXX.XXX,XX · débitos XXX.XXX,XX · saldo XXX.XXX,XX = o RESUMO |

## O que falta (a próxima fatia) — a classificação

O extrato tem **92 códigos de conta distintos** e o cadastro (`contas_origem`) mapeia **19** — então **73 códigos ainda não têm destino**. O que muda: o **código** (não a descrição) é que distingue o fundo — "RECEITA PARCELAS ACORDO" aparece em 1006 (conta corrente), 15005 (manutenção de pintura) e 2005/3005 (benfeitorias / fundo de reserva). A regra do prefixo (1xxxx = Conta Condomínio, 15xxx = Manutenção de Pintura, 20xxx = Benfeitorias, 30xxx = Fundo de Reserva) é o caminho, **mas com a ambiguidade 1/10/15/19 que a documentação já registra** — por isso o prefixo é só *fallback*, e a decisão de cada código é do auditor (a tela de conferência).

O caminho que falta (o do `docs/IMPORTACAO.md`): classificação sugerida → `staging_lancamentos` → **conferência no app** → `fn_aprovar_staging` → `lancamentos` → `fn_reconciliar_competencia` (a conciliação extrato × balancete, que **já existe** no banco e hoje fica sem o lado do extrato).

## Validação

- Python: 57 testes passando (50 + 7 novos: layout, RESUMO, o auto-teste, a unidade/documento/vencimento, o v2, a planilha qualquer recusada e o arquivo divergente apontado).
- Amostras sintéticas novas: `gerar_extrato` reescrito no formato real (v3, com o RESUMO em texto BR) e `gerar_extrato_v2` (o layout de 5 colunas).

---

# Etapa 33 (pós-F2) — ETAPA E (parte): a leitura do extrato do BTG alimenta o card da conta

Data: 16/11/2026. Pedido: "a leitura destes extratos devem alimentar o card da conta btg, mes que nao tiver o extrato deve mostrar o ultimo saldo enviado com a data da ultima atualizacao" + "no mes de outubro deve mostrar o saldo anterior e o valor de aporte ou retirada".

## O que foi feito

**1. A LEITURA DO EXTRATO DO BTG (o que faltava da ETAPA E).** Novo parser `scripts/importador/parsers/extrato_aplicacao.py` (com o modelo `DadosExtratoAplicacao` em `modelos.py`). Ele lê o PDF do BTG (que tem DUAS partes: a conta corrente remunerada e os fundos de investimento) e devolve a conta **como uma conta só**:

- o **Sumário** (o saldo líquido total no início e no fim do mês, e a divisão entre conta corrente e fundos);
- a **movimentação da conta corrente** (saldo anterior, créditos, débitos, saldo final);
- a **movimentação dos fundos** (as aplicações e os **resgates internos** — dinheiro que mudou de lugar DENTRO da conta);
- o **"Total em fundos"** (a variação nominal = o rendimento do mês).

**A separação (a regra que faz a conta fechar):**

```
aporte     = créditos da conta corrente − resgates internos
resgate    = débitos da conta corrente − aplicações internas
rendimento = variação nominal dos fundos
impostos   = 0 (os valores do documento são LÍQUIDOS)

saldo_final = saldo_anterior + aportes + rendimento − resgates − impostos
```

Prova com o extrato REAL de out/2026: XX.XXX,XX + XX.XXX,XX + XXX,XX − XX.XXX,XX − 0 = **XX.XXX,XX** (o "Total líquido" do Sumário) — fecha exato.

**2. As validações do documento (E1–E6, todas dentro do próprio PDF):** o Sumário fecha (conta corrente + fundos = total, no início e no fim); a conta corrente fecha (saldo anterior + créditos − débitos = saldo final); a posição da conta corrente = o saldo final da movimentação; os resgates internos vistos na conta corrente = o total dos fundos; o mesmo para as aplicações; e a equação da aplicação. O **banco** ainda confere a equação sozinho (o CHECK `aplicacao_financeira_equacao`).

**3. A promoção:** uma linha em `aplicacao_financeira_competencia` por (competência, aplicação) — a conta do BTG **inteira** na aplicação "Aplicação Financeira" (a vinculada ao Fundo de Reserva, conforme a decisão da sessão anterior). `fontes_importacao` passa a `importado` com o layout `extrato_aplicacao_v1`. **O `status_competencia` NÃO é tocado**: no enum do banco a fonte `extrato` pertence ao extrato da CONTA CORRENTE — marcar ali seria dizer que um documento que não foi lido foi lido.

**4. A integração no `pendentes`** (o fluxo do app): o `extrato_aplicacao` deixou de ser um atalho ("leitura não implementada") e tem leitura própria (o PDF do BTG não passa pelo detector genérico). Também foi preciso o `competencia.py` aceitar o período do BTG: "Período de 01/10/26 a 31/10/26" (ano de **dois dígitos** e "a" no lugar de "até").

## O PDF DE SETEMBRO/2026 — recusado (e por quê)

A emissão de setembro veio com os rótulos **vetorizados** (desenhados, não escritos): só os números saem do texto, sem "Sumário", "Total", "Conta corrente" — sem OCR não dá para saber qual número é qual. Conforme a decisão da sessão anterior ("recusar com mensagem clara"), o documento ficou **`recusado`** com a mensagem: *"o PDF do extrato nao tem camada de texto legivel (os rotulos vieram vetorizados) ... Peca uma NOVA EMISSAO do extrato ao BTG (PDF com texto selecionavel) e envie o arquivo de novo."* O arquivo continua no bucket; basta reenviar a nova emissão.

**Consequência no painel:** setembro/2026 fica sem posição (é verdade: o extrato não pôde ser lido) — e o card agora **diz isso** ("extrato recusado — peça uma nova emissão ao BTG"), em vez de um "—" mudo.

## O CARD "CONTA INVESTIMENTO BTG" (o front)

Três estados, sem inventar número:

- **com extrato do mês** — o saldo em destaque e o **MOVIMENTO** no detalhe: *saldo anterior, aportes, rendimentos e resgates* (o dinheiro que entrou e o que saiu; o pedido do usuário);
- **sem extrato neste mês** — o **último saldo enviado**, com a **data da última atualização** e quantos meses estão em atraso (o valor antigo NUNCA aparece como se fosse o saldo do mês);
- **sem extrato algum** — "—", com o aviso — ou com o **motivo da recusa**, quando o documento foi recusado.

## Validação

- Python: 50 testes passando (43 + 7 novos: o sumário, a separação aporte/resgate, a equação, as validações, a recusa do PDF ilegível e a recusa no comando `pendentes`).
- Front: 121/121 testes (119 + 2 novos: o movimento do mês e o extrato recusado); lint 0 erros.
- No banco (local): `aplicacao_financeira_competencia` com a linha de out/2026 (XX.XXX,XX + XX.XXX,XX + XXX,XX − XX.XXX,XX = XX.XXX,XX); a fonte de out/2026 `importado` (layout `extrato_aplicacao_v1`) e a de set/2026 `recusado` com o motivo.
- A promoção é **repetível**: reprocessar o mesmo arquivo regrava a mesma linha (upsert), sem duplicar.
- Amostra sintética nova: `gerar_extrato_aplicacao` reescrito no formato real do BTG (valores fictícios que fecham as mesmas equações) + `gerar_extrato_aplicacao_ilegivel` (o PDF vetorizado, para o teste da recusa).

## Pendências

1. (nova) **O extrato da conta corrente (.xls) continua sem leitura** — a ETAPA E segue pela planilha (é a outra fonte marcada como `recebido`).
2. (nova) **Setembro/2026 depende de uma nova emissão do BTG** (o PDF enviado tem os rótulos vetorizados). Quando chegar, basta rodar o `processar_envios.bat` de novo — o documento não precisa ser reenviado para o resto do fluxo.
3. (mantida) A "Aplicação Reserva de Pintura" (APL2) segue sem posição: ela precisa de extrato próprio.

---

# Etapa 32 (pós-F2) — o dashboard troca o card do caixa local pelo da Conta Investimento BTG

Data: 16/11/2026. Pedido: "retire o card de caixa local do dashboard e coloque um novo chamado Conta Investimento BTG, com o saldo da conta btg".

## A mudança

- O card "A comprovar (caixa local)" SAIU da linha 1 do saldo (`CartaoAComprovar` removido do `Dashboard.jsx`). O indicador "Despesas locais" da linha 2 (o mês) continua — ele é outro dado (a despesa do mês, não o adiantamento em aberto), e a leitura `v_caixa_local` segue no hook.
- Entrou o card **"Conta Investimento BTG"**, alimentado pela posição consolidada da conta de investimento (a aplicação vinculada ao Fundo de Reserva — a mesma linha que a decisão da sessão anterior consolida: a conta BTG inteira vira UMA linha em `aplicacao_financeira_competencia`). Três estados, sem inventar número: com extrato do mês → saldo em destaque + "extrato do mês no lugar"; extrato desatualizado → "—" + "sem extrato do BTG neste mês — N mes(es) em atraso"; sem extrato algum → "—" + "extrato ainda não enviado". O alerta detalhado continua no aviso coletivo abaixo da linha (`AvisoAplicacoes`).
- Hoje o card mostra "—" para todos os meses: `aplicacao_financeira_competencia` ainda está vazia (a leitura do extrato do BTG é a pendência da ETAPA E, em implementação). Quando o parser existir e o `processar_envios.bat` rodar, o card acende sozinho — nada no front precisa mudar.

## Validação

- `dashboard_etapa_c.test.jsx`: os 2 testes do card antigo deram lugar a 5 novos (saldo visível, card antigo ausente, "—" sem extrato, "—" desatualizado com meses em atraso). Detalhe de teste: o texto de atraso aparece 2x (card + aviso coletivo) — o teste usa `getAllByText`.
- Front: 119/119 testes (eram 116); lint 0 erros (1 warning antigo aceito).

---

# Etapa 31 (pós-F2) — envio validado de ponta a ponta; botão nunca mais fica mudo

## Complemento: trocar a competência limpa os arquivos / atalho .bat do importador

- `processar_envios.bat` na raiz: roda `pendentes` sem precisar de terminal (lê as credenciais do `.env.local`, que agora também alimenta `DATABASE_URL` — ajuste em `pendentes.py`: `_obter(env_local, VARIAVEL_DSN)`, com `--dsn` explícito sempre ganhando). O `.bat` não tem credencial nenhuma dentro.
- Primeira execução de verdade pelo auditor: 5 envios reais processados — balancete e despesas locais de out/2026 **promovidos** (out/2026 ficou com 14 lançamentos e 3 fontes importadas); extratos (conta corrente e BTG) ficam `recebido` com "leitura pendente", como projetado (leitura de extrato é a pendência da ETAPA E).
- E a regra de competência: trocar o mês no painel limpa os arquivos anexados (pedido: "cada mudança de competência deve limpar os arquivos").

## Confirmação: extratos (conta corrente E BTG) NÃO são computados — por design

Verificação pedida pelo usuário ("verificar se os extratos do btg foram computados"): NÃO. Estado de set/out/2026 no banco: balancete e caixa_local `importado`; extrato da conta corrente `detectado` (vindo da pasta) ou `recebido` (envio pelo app, conteúdo conferido); extrato BTG `recebido` (leitura pendente). **A leitura de conteúdo de extrato ainda não existe para NENHUM extrato** — nem planilha (xls), nem PDF (BTG/investimento). É a pendência da ETAPA E: o importador recusa-se a computar números de um documento que não consegue ler; por isso eles ficam parados na fila (`recebido`) até a leitura ser implementada. Quando existir, rodar o `processar_envios.bat` de novo processa os que estão na fila — o documento não precisa ser reenviado.

Sobre a recarga: o usuário precisou de Shift+Ctrl+R para ver as informações novas. Não há service worker no front (verificado); é o comportamento normal do ambiente de desenvolvimento — a página aberta tem o código antigo na memória e os dados do painel só carregam ao recarregar/trocar competência. Depois de rodar o importador, recarregar a página (F5 basta, Ctrl+Shift+R se a aba for antiga).

Pedido do usuário: "cada mudança de competência deve limpar os arquivos, pois se for lançar mais de um mês, não vai funcionar". Correto — o arquivo anexado vale para a competência da vez; manter os arquivos ao trocar o mês registraria o documento no mês errado. Implementado: `trocarCompetencia()` limpa `campos`, sai do resumo/confirmação e volta para a edição. O painel explica a regra numa nota abaixo do seletor: "Os arquivos anexados valem para a competência escolhida — trocar o mês limpa a seleção." Teste de regressão novo (anexar → trocar mês → enviar deve avisar "escolha ao menos um arquivo" e NUNCA chamar a RPC de registro). 21/21 testes do painel; validado ao vivo (anexo → troca → 4 campos vazios).

Para lançar mais de um mês: enviar os documentos de um mês, fechar/reabrir o painel, trocar o mês e enviar de novo — ou trocar o mês dentro do mesmo painel (a troca limpa e o próximo envio já é do novo mês).

Data: 16/11/2026. Motivo: o usuário relatou "continua a mesma coisa" — botão de enviar não faz nada e não consegue trocar a competência (queria enviar, por exemplo, o extrato do BTG de um mês antigo, ou apenas um documento).

## O que ficou provado ao vivo (navegador de sessão, código atual)

- Atalho "Enviar" da pendência "Extrato da conta de investimento" abre o painel.
- Seletor de competência (`<select>`, 84 opções) trocou para **junho de 2025**.
- Envio de **1 documento só** (sem os outros três): "recebido — aguardando importação (versão 1)".
- O RPC `fn_registrar_envio_documento` **cria a competência se ela não existir** — "qualquer mês é um mês válido" (migration 0103). Ou seja: enviar documento de competência faltante é suportado de propósito, não por acaso.
- Clicar em "Enviar documentos" **sem nenhum arquivo** agora mostra o aviso "Escolha ao menos um arquivo acima (toque na zona ou arraste) para enviar." e fica na edição — o botão NUNCA fica mudo (antes ele ficava desabilitado sem arquivo, e o clique não fazia nada, o que confundia).

## A CAUSA RAIZ (descoberta logo depois, na mesma etapa)

O relato do usuário mudou para "ao clicar para selecionar a competência a janela fecha" — e aí o hit-testing real (`document.elementFromPoint`) revelou o verdadeiro bug de TODA a série de relatos: **`.modal__fundo` (`position: absolute; inset: 0`) pintava POR CIMA de `.envio__caixa`**, que não tinha `position: relative`. Resultado: todo clique real do usuário dentro do painel caía no fundo → `aoFechar` → o painel fechava (ou o clique "não fazia nada").

Isso explica, um a um: "o seletor de competência não funciona", "o botão enviar não faz nada" e "clicar na competência fecha a janela". Os testes (vitest/fireEvent) e as validações por `evaluate` (`.click()` programático) NÃO passam pelo hit-testing do navegador — por isso estavam verdes enquanto o usuário não conseguia usar o painel.

Correção: `position: relative` em `.envio__caixa` (o modal antigo `.modal__caixa` já fazia isso — a classe nova do F2 esqueceu). Revalidado com `elementFromPoint`: o clique no seletor agora cai no `select.envio__periodo`; no botão, no `<span>` dele.

## Explicação mais provável do "continua a mesma coisa"

A aba aberta no Chrome do usuário (e possivelmente a janela do OpenCode) estava com o código ANTERIOR às correções (`input type="month"`, erro silencioso). A página precisa de **recarga forçada (Ctrl+F5)** para pegar o novo código — o Vite só empurra atualização para abas com o HMR vivo.

## Manutenção

- Artefato sintético do BTG removido (0 objetos no bucket, 0 fontes com `tipo_envio`).
- Testes do painel atualizados: o sinal de "hash pronto" deixou de ser o botão habilitado e passou ser a ausência do texto "calculando assinatura do arquivo…" no campo.
- Front: 116/116 testes; lint 0 erros (1 warning antigo aceito).

---

# Etapa 30 (pós-F2) — BUG: o campo de arquivo nao abria o seletor

Data: 16/11/2026. Motivo: o usuário relatou "ainda não estou conseguindo enviar documentos" — clicar no campo de arquivo não abria o seletor.

## A causa

A zona de arquivo era um `<button>` cuja `onClick` chamava `inputRef.current.click()` num `<input type="file">` escondido. Em navegadores embarcados/controlados, o clique programático no input escondido NÃO abre o seletor de arquivos (verificado no navegador de sessão: nenhum diálogo aparece). Em Chrome/Edge/Firefox "de verdade" o padrão costuma funcionar — mas não mais confiavelmente nos navegadores embarcados usados no desktop/agent.

## A correção

- A zona virou um `<label htmlFor={inputId}>` envolvendo o próprio `<input type="file">` — o padrão clássico de HTML que funciona em todo navegador real e respeita o gesto direto do usuário (clicar em qualquer ponto do rótulo dispara o seletor).
- O input fica invisível via `clip-path: inset(50%)` + `clip: rect(0 0 0 0)` + opacidade 0 — sem `display: none` (reservado para não voltarem os problemas de navegadores antigos).

## Limite conhecido deste ambiente

O navegador de sessão (o mesmo em que você acompanha meu trabalho) é um Chromium controlado por automação: nenhum seletor de arquivo nativo abre, nem com `<label>` nem com `<button>`. O envio de verdade aqui dentro acontece por injeção direta (o agente envia por injeção de arquivos). Confirmamos que a jornada completa funciona (seleção → SHA-256 → envio ao Storage → RPC → "recebido — aguardando importação (versão 1)"), que o painel não reinicia após o envio, e que o atalho de Pendências pré-seleciona o campo certo.

## Validação

- 115 testes do front (atualizados para o novo padrão de rótulo); lint sem erro; commit `748bce`.

## Os dois problemas (o que o usuário realmente estava vendo)

(Complementa a etapa 30 quando o usuário abre o painel e nada acontece.)

1. **O botão "Enviar documentos" parecia morto**: se a RPC de consulta falhasse (sessão/conexão), o erro ia para a região de resultado — mas `fase` ficava em `'edição'` e ela nunca era renderizada. Sem nada visível, o usuário concluía que o botão não funcionava. Corrigido: erros de consulta (e de validação da competência) sempre colocam a tela em `resumo`, com a mensagem em português no bloco de erro com papel `role="alert"`.

2. **O seletor de competência (`<input type="month">`) não funciona no navegador embarcado** (este, em que você acompanha meu trabalho): o seletor nativo de meses não abre. Substituído por um `<select>` nativo com 84 opções (do ano que vem até 5 anos atrás). Funciona em QUALQUER navegador, inclusive este.

## Detalhe importante sobre o navegador embutido

Este navegador do OpenCode é um Chromium controlado por automação: **nenhum seletor nativo abre** (nem arquivos, nem meses). Dentro desta janela, o caminho para o usuário selecionar arquivos é **arrastar e soltar na zona tracejada**. Em qualquer outro navegador aberto na URL do app, tudo funciona normalmente como pedido.

## Validação (complemento)

- Upload dos 4 arquivos + envio + resumo exibido ao final: funciona em ambiente local (127.0.0.1:3001).
- Duplicata dentro do mesmo envio detectada e informada "já enviado em DD/MM — nada reenviado".
- Artefatos sintéticos dos testes apagados (0 objetos no bucket, 0 registros de envio).

---

# Etapa 28 (pós-F2) — BUG: "sem condominio ativo" ao abrir a tela de envio

Data: 16/11/2026. Motivo: o usuário relatou que "a tela de enviar documentos nao tem funçao, nenhum botao ativo".

## A causa

Ao abrir `/controle/pendencias` diretamente (ou ao recarregar nela), `condominioAtivo` ficava `null`: SOMENTE o `Painel` (Dashboard) fazia a escolha automática do primeiro condomínio; as telas de Conciliação e Pendências esperavam que o contexto já estivesse com a escolha feita. Resultado na tela: barra "sem condominio ativo", corpo "Selecione um condominio" e NENHUM botão (nem o atalho "Enviar" dos faltantes, nem o painel funcional a partir do Dashboard). Nada a ver com o bucket, com a RPC ou com o React: era estado compartilhado faltando.

## A correção

- A escolha do condomínio inicial migrou para o `SessaoContexto` (quando a lista carrega e nenhum condomínio está ativo, ele escolhe o primeiro) — vale para todas as rotas.
- O auto-select do `Painel` foi removido (uma só fonte de verdade).
- O rodapé do painel de envio agora mostra "Escolha ao menos um arquivo acima para ativar o envio." enquanto nenhum arquivo está selecionado (o botão "Enviar documentos" desabilitado sem esse aviso parecia morto).

## Validação

- Teste de regressão novo (o contexto escolhe o primeiro condomínio); 115 testes do front (eram 114); lint sem erro.
- No navegador, entrando direto em /controle/pendencias: barra com o condomínio, 18 competências, atalho "Enviar" em cada faltante e painel de envio com os 4 campos e os avisos certos.

---

# Etapa 29 (pós-F2) — BUG: a tela de envio parecia sem função

Data: 16/11/2026. Motivo: o usuário relatou "tela de enviar documentos nao tem função, nenhum botão ativo".

## Causas (duas, complementares)

1. **"sem condominio ativo"**: `condominioAtivo` só era escolhido pelo Dashboard (Painel); quem abria direto em Pendências (ou recarregava nelas) recebia `null` e nada do papel funcionava — corrigido na etapa 28 (o contexto escolhe o inicial).
2. **A tela reiniciava depois de enviar**: o painel de envio, depois de cada envio, chamava `carregar()`, que dispara `carregando=true`, e tanto o Dashboard quanto Pendências têm retorno de tela cheia para "Carregando..." — o painel desmontava inteiro, e o usuário via tudo voltar ao normal como se nada tivesse acontecido. O envio já havia acontecido no banco (a RPC retornava `registrado`); a tela só reiniciava.

## A correção

- O `depoisDeEnvio` do Dashboard deixa de ser `carregar()` (o painel nunca reinicia; a cobertura é da Pendências).
- Em Pendências, a tela "Carregando a cobertura..." só vale na PRIMEIRA carga; nas recargas o conteúdo antigo permanece visível enquanto a nova leitura acontece por baixo.
- O rodapé do painel mostra "Escolha ao menos um arquivo acima para ativar o envio." enquanto nada foi escolhido, explicando por que o botão "Enviar documentos" está desabilitado.

## Validação

- No app: envio real mostra no campo e no resumo "recebido - aguardando importação (versão 1)"; a nota "Nenhum saldo é alterado agora." aparece; o painel NÃO reinicia mais; a cobertura passa a exibir o documento recebido após o envio.
- Artefatos sintéticos do envio de teste (byte, hash, nome de arquivo) apagados do banco e do bucket logo depois; nada de teste ficou no ambiente.

---

# Auditoria de segurança do Git (17/11/2026)

**Gatilho:** antes de rebasar/push dos 40 commits locais para o repo público,
o usuário pediu auditoria em 3 etapas (revisão da sanitização, auditoria do
histórico, plano de higienização), com regra de **somente leitura** — nada de
filter-repo, rebase, push, migrations, Pages ou usuários. Relatório entregue
e **aguardando autorização explícita**.

## Etapa 1 — revisão do commit de sanitização

- Retrato: 9 arquivos (AGENTS.md + 8 docs), 225 inserções/174 remoções
  (substituições emparelhadas + prosa nova). Todas as trocas são
  dígito→X preservando a forma; nenhuma linha ganha/perdida.
- Verificação independente (script fora do Git): 284 tokens reais na
  versão anterior pontilhados por padrão completo vs 288 máscaras na nova;
  reconciliação por multiconjunto fechou em 360 reais → 356 máscaras fora
  de prosa. Divergências explicadas: +4 máscaras de EXEMPLO da forma
  (`XX.XXX,XX`) na prosa nova do próprio commit; literais de ruído binário
  mascarados com contagem de X levemente diferente da forma exata
  (cosmético, sem vazamento); a numeração de andar da L301 do
  QUALIDADE_DADOS mantida de propósito; falso positivo de fixture no
  diário L1412.
- **Achados remanescentes nos docs atuais** (não cobertos pela sanitização
  de valores): (a) 14 referências de unidade/documento REAIS
  (`RC.UN.######`, `RC.ATR.UN.######`, `RC.DECOB ######`, `RB.#########`,
  `MUL.DECOB UN.######`, `COR.MON.DECOB ######`) — incluem casos reais de
  inadimplência/multa/acordo, dado sensível pela própria classificação
  LGPD do projeto; (b) o nome real do banco das aplicações (53 menções em
  docs; ~130 em docs+código); (c) números de NF/Doc no padrão `NF-2xx`
  (substitutos da Etapa 9); (d) `postgresql://postgres:postgres@` (default
  local, não é segredo). A regra 6 do AGENTS.md está confirmada (L36-41).

## Etapa 2 — auditoria do histórico

**Descoberta estrutural:** o histórico publicado NO É o original. O repo
foi REINICIADO em 13/11 (Etapa 9: "histórico reiniciado com estado
sanitizado", commit raiz `7252e22`) — o histórico pré-sanitização NUNCA foi
ao GitHub (reflog local só a partir de `bbac3c7`; backup original em bundle
fora do repositório, em `~\.opencode\backups\`). O publicado tem 5 commits.

**O que está publicado hoje (no ar desde 14/11):**
- Valores monetários nos docs (~250 tokens): comprovado por cruzamento com
  a fonte real (somente leitura da pasta origem) que são os **SUBSTITUTOS
  plausíveis da Etapa 9** — os totais do RESUMO de 2025-05 e 2026-02 e os
  casos de reposição de caixa de 2026-04 divergem dos valores reais. Ou
  seja: o publicado expõe o **porte** das finanças (magnitudes próximas),
  não os valores exatos.
- **Referências de unidade/documento REAIS** (14 distintas, ver lista da
  Etapa 1) — estas sim são reais e estão públicas.
- **Identidade do condomínio**: MODELO_DADOS L97 traz o nome real do
  condomínio + CNPJ parcial (3 primeiros dígitos); o `seed.sql` traz a
  cidade real. Nome publicado desde 14/11.
- NFs substitutas (`NF-2xx`), e-mails só de teste, nenhum segredo, nenhum
  JWT, nenhum DSN com senha, nenhum arquivo de dado (`.xls`/`.pdf`),
  `seed.sql` sem valores, nome do banco real NÃO publicado.

**Os 40 commits locais (nunca enviados) contêm dado real genuíno:**
- Diário pré-sanitização: ~360 tokens monetários reais (carga BTG,
  extratos promovidos, ocorrência de continuidade, composição do Fundo de
  Reserva). Primeira introdução mapeada por valor (etapas A–36, 15–17/11).
- **Código versionado no HEAD com valores reais** (a sanitização de
  `4455dda` cobriu só `docs\`): `scripts/testes/test_historico_btg.py`
  (14 tokens), `scripts/testes/gerar_amostras.py` (3),
  `scripts/importador/parsers/extrato.py` (1, em comentário),
  `front/tests/painel_etapa_c.test.js` + `dashboard_etapa_c.test.jsx`
  (composição real do Fundo de Reserva em comentários e asserções),
  `supabase/fixtures/ambiente_teste.sql` + `supabase/tests/21` e `22`
  (fixture calibrado com os valores reais do painel). Total ~33 tokens.
- Identidade completa em ~13 arquivos (bootstrap SQL, fixture, docs,
  testes) + CNPJ parcial no MODELO_DADOS; nome do banco em ~25 arquivos.- **Higiene limpa em todo o histórico (45 commits):** nenhum `.env.local`,
  nenhum `dados_trabalho`, nenhum `.xls/.xlsx/.pdf`, nenhum
  `supabase/.temp`, nenhum e-mail real, nenhum JWT, nenhum DSN com senha,
  nenhuma credencial (menções a `service_role`/`SUPABASE_ACCESS_TOKEN` são
  só regras/checklists). Branch único (`main`), sem tags, sem stash,
  `ls-remote` = stub de 1 byte. 35 blobs dangling locais (de amends) —
  contêm só fixture/testes já presentes no HEAD e NÃO vão no push (objetos
  não alcançáveis não são enviados).

## Etapa 3 — plano de higienização (apresentado, aguardando OK)

**Alternativa A — manter histórico como está:** push direto; o histórico
publicado passa a conter os valores exatos reais (diário + código) e a
identidade completa; os riscos ficam documentados. Custo zero de reescrita.

**Alternativa B — reescrever com git-filter-repo:**
- **B1 (escopo mínimo, recomendado):** reescrever APENAS os 40 commits não
  enviados (`--refs` do stub ao `main`) com `--replace-text` +
  `--replace-message`. Como nunca foram publicados: **push normal, sem
  force**, sem cachês do GitHub; os hashes dos 40 mudam; o publicado fica
  intacto. O replace-text trata: valores de docs → máscara de forma;
  valores de código/testes → substitutos sintéticos coerentes (caso a
  caso, para os testes continuarem passando); identidade → nome fictício;
  banco real → "BANCO EXEMPLO" (prosa; identificadores de código a
  decidir); refs de unidade → máscara.
- **B2 (escopo total):** reescrever TODAS as refs (inclui o publicado) +
  force push com `--force-with-lease` — mascara também as refs de unidade
  já públicas. Limitações a documentar: commits antigos podem continuar
  acessíveis por SHA em cachês/API/forks/zips por tempo indeterminado
  (eventual GC); indexadores de busca retêm conteúdo; qualquer clone prévio
  conserva o original; mitigação adicional = contato com o suporte do
  GitHub para purge.
- Em ambas: backup ANTES (bundle `--all` em `~\.opencode\backups\`, padrão
  da Etapa 9), verificação posterior com os mesmos varredores (git grep
  sobre todo o histórico = zero padrões), e atenção: a bateria pgTAP zera o
  banco local — rodar só os testes do front na verificação, ou reimportar.

**Estado:** relatório entregue; NADA executado além de leitura; aguardando
autorização do usuário para escolher A / B1 / B2 e só então tocar no Git.
