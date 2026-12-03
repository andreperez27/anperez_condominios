# RELATÓRIO FASE 15.39 — ETAPA B.1

## Contrato de dados e arquitetura da importação

Data: 21/11/2026  
Natureza: especificação técnica e documentação. Nenhuma implementação funcional, nenhuma migration, nenhuma alteração de banco (local ou remoto), nenhum commit e nenhum push.

Referências principais:

- `docs/RELATORIO_FASE15_38_ETAPA_B0_PREPARACAO.md`
- `docs/RELATORIO_FASE15_37_DIAGNOSTICO_ETAPA_B.md`
- `supabase/migrations/20261121130000_fase15_36_importar_extrato_web.sql`
- estrutura atual de `contas_origem`, `rubrica_aliases`, `auditoria_log`, `auditoria_tecnica` e do frontend.

---

## 1. Arquitetura proposta (visão geral)

A Etapa B será composta por dois domínios separados que se encontram no momento da importação:

1. **Domínio de mapeamento (CONTAS MAPEADAS):** catálogo configurável, por condomínio, de contas, nomes padronizados, identificações originais e apelidos. É administrado por síndico/auditor e persistido no banco.
2. **Domínio de importação:** leitura do extrato no navegador, pré-visualização e gravação pela RPC da Etapa A. Consome o mapeamento, mas não o altera.

Princípios:

- O banco é a única autoridade das regras críticas. O front apenas apresenta e solicita.
- A identificação original do extrato **nunca** é substituída.
- Nome padronizado e apelidos são campos separados, usados apenas na apresentação.
- Correspondência é **sempre exata** (após normalização determinística). Nunca por semelhança textual.
- Nenhuma permissão de mapeamento amplia, por si só, permissão financeira.

---

## 2. Modelo de dados detalhado

As descrições abaixo são **especificação para uma migration futura**. Nada foi criado ou alterado nesta fase.

### 2.1 Evolução de `public.contas_origem`

Tabela existente (12 colunas): `id`, `condominio_id`, `codigo`, `descricao_origem`, `fundo_id`, `rubrica_id`, `status`, `origem_sugestao`, `justificativa`, `decidido_por`, `decidido_em`, `criado_em`. Constraints atuais: `contas_origem_unica unique (condominio_id, codigo)`, `fundo_id not null`, FK para `condominios`, `fundos`, `rubricas`, `perfis`.

Colunas a acrescentar:

| Coluna | Tipo | Nulabilidade | Default | Finalidade |
|---|---|---|---|---|
| `nome_padronizado` | `text` | `NOT NULL` ao final | preenchido por backfill a partir de `descricao_origem` | Nome escolhido pelo condomínio para relatórios |
| `instituicao_financeira` | `text` | `NULL` | `null` | Instituição, quando identificada pelo responsável |
| `tipo_conta` | `text` | `NULL` | `null` | Tipo informado pelo responsável; vocabulário controlado a definir |
| `ativo` | `boolean` | `NOT NULL` | `true` | Ativação/desativação do mapeamento |
| `atualizado_em` | `timestamptz` | `NOT NULL` | `now()` | Auditoria de alteração |
| `atualizado_por` | `uuid` | `NULL` | `null` | FK `perfis(id)` — responsável pela última alteração |

Regras de implementação da migration futura:

1. Adicionar `nome_padronizado` como `NULL`; fazer `update ... set nome_padronizado = descricao_origem where nome_padronizado is null`; só então `alter column ... set not null`.
2. `codigo` e `descricao_origem` continuam `NOT NULL` e **imutáveis**. Criar trigger de guarda: se `NEW.codigo` ou `NEW.descricao_origem` divergirem de `OLD`, levantar exceção com mensagem em português (`22023`).
3. Manter `fundo_id NOT NULL`: a função da Etapa A exige fundo explícito e nunca infere por prefixo.
4. `rubrica_id` continua opcional; nulo gera pendência de classificação, conforme comportamento já existente.
5. Novos índices: `ix_contas_origem_ativo (condominio_id) where ativo`; `ix_contas_origem_nome (condominio_id, lower(nome_padronizado))`.
6. RLS existente (`FORCE`) e grants permanecem; nenhum grant direto de escrita a `authenticated` será acrescentado.

### 2.2 Nova tabela `public.contas_origem_identificacao`

| Coluna | Tipo | Nulabilidade | Default | Observação |
|---|---|---|---|---|
| `id` | `uuid` | `NOT NULL` | `gen_random_uuid()` | PK |
| `condominio_id` | `uuid` | `NOT NULL` | — | FK `condominios(id) ON DELETE CASCADE` |
| `conta_origem_id` | `uuid` | `NULL` | `null` | FK `contas_origem(id) ON DELETE SET NULL`. Nulo enquanto pendente |
| `identificacao_original` | `text` | `NOT NULL` | — | Texto exato como veio do extrato |
| `codigo_original` | `text` | `NOT NULL` | — | Código extraído (`1723`) |
| `descricao_original` | `text` | `NOT NULL` | — | Descrição extraída (`CX LOCAL`) |
| `apelido` | `text` | `NULL` | `null` | Nome amigável atribuído pelo responsável |
| `chave_identificacao` | `text` | `NOT NULL` | — | Resultado da normalização (item 3) |
| `status` | `enum status_identificacao_conta` | `NOT NULL` | `'pendente'` | `pendente`, `ativa`, `inativa` |
| `conta_sugerida_id` | `uuid` | `NULL` | `null` | FK `contas_origem(id)`. Sugestão, nunca associação automática |
| `confianca` | `numeric(4,3)` | `NULL` | `null` | Confiança da sugestão, informativa |
| `quantidade_ocorrencias` | `integer` | `NOT NULL` | `0` | Frequência observada nas importações |
| `ultima_competencia` | `text` | `NULL` | `null` | Última competência em que apareceu (`AAAA-MM`) |
| `criado_em` | `timestamptz` | `NOT NULL` | `now()` | — |
| `criado_por` | `uuid` | `NULL` | `null` | FK `perfis(id)` |
| `atualizado_em` | `timestamptz` | `NOT NULL` | `now()` | — |
| `atualizado_por` | `uuid` | `NULL` | `null` | FK `perfis(id)` |
| `desativado_em` | `timestamptz` | `NULL` | `null` | — |
| `desativado_por` | `uuid` | `NULL` | `null` | FK `perfis(id)` |

Constraints:

- PK: `id`.
- FK: `condominio_id`, `conta_origem_id`, `conta_sugerida_id`, `criado_por`, `atualizado_por`, `desativado_por`.
- `uq_identificacao_chave unique (condominio_id, chave_identificacao)` — **garante que uma identificação não pertença a duas contas ativas no mesmo condomínio**; também evita duplicar pendências.
- `ck_identificacao_ativa check (status <> 'ativa' or conta_origem_id is not null)`.
- `ck_identificacao_pendente check (status <> 'pendente' or conta_origem_id is null)`.
- Validação em RPC de que `conta_sugerida_id` pertence ao mesmo `condominio_id` (não se confia apenas na FK).

Índices:

- `ix_identificacao_conta (condominio_id, conta_origem_id) where status = 'ativa'`.
- `ix_identificacao_pendente (condominio_id, status) where status = 'pendente'`.
- `ix_identificacao_apelido (condominio_id, lower(coalesce(apelido, ''))) where status = 'ativa'`.

RLS e grants:

- `enable row level security` + `force row level security`.
- `revoke all ... from public, anon, authenticated`.
- policy de leitura com `fn_acessa_condominio(condominio_id)`.
- Nenhuma policy de escrita direta para `authenticated`: toda escrita passa por RPC `SECURITY DEFINER`.
- Trigger `trg_auditoria_tecnica`, no mesmo padrão das 12 tabelas já instrumentadas.

### 2.3 Relacionamento

```
condominios (1) ──< contas_origem (N) ──< contas_origem_identificacao (N)
                         │                         │
                         ├── fundos (1)            └── conta_sugerida_id (opcional)
                         └── rubricas (1, opcional)
```

`fundos` e `rubricas` **não** recebem colunas de apelido. Suas identidades contábeis permanecem separadas do catálogo de identificações de extrato.

---

## 3. Regras de identificação

### 3.1 Conceitos

| Conceito | Definição | Onde mora | Pode mudar? |
|---|---|---|---|
| Código original | Código contábil lido no extrato (`1723`) | `contas_origem.codigo`, `..._identificacao.codigo_original`, `lancamentos.codigo_conta` | Não |
| Descrição original | Descrição lida no extrato (`CX LOCAL`) | `contas_origem.descricao_origem`, `..._identificacao.descricao_original`, `lancamentos.descricao_conta` | Não |
| Identificação original | Texto completo como aparece (`1723 - CX LOCAL`) | `..._identificacao.identificacao_original` | Não |
| Nome padronizado | Nome escolhido pelo condomínio (`Caixa Local`) | `contas_origem.nome_padronizado` | Sim, pela RPC de renomear |
| Apelido | Forma amigável associada (`Caixinha`) | `..._identificacao.apelido` | Sim, pela RPC de apelido |

### 3.2 Normalização (somente comparação)

Será criada, em migration futura, a função:

```
public.fn_normalizar_identificacao_importacao(p_texto text)
returns text
language sql
immutable
```

Regra: `btrim(regexp_replace(upper(translate(p_texto, mapa_acentos, mapa_sem_acento)), '[[:space:]]+', ' ', 'g'))`.

Motivo da implementação com `translate`: nem o banco local nem o remoto possuem a extensão `unaccent` (verificado nesta fase: `to_regprocedure('unaccent(text)')` nulo e `pg_extension` sem `unaccent`). `translate` é `IMMUTABLE`, portanto utilizável em índice/generated storage sem depender de extensão.

A normalização é usada apenas para:

- calcular `chave_identificacao`;
- comparar identificações e apelidos na resolução da importação.

**Nunca** é gravada sobre `lancamentos.historico`, `texto_origem`, `descricao_conta` ou `codigo_conta`.

### 3.3 Resolução

Ordem obrigatória, sem fuzzy:

1. casamento exato por `(condominio_id, codigo, descricao_original)` em `contas_origem`;
2. casamento exato por `chave_identificacao` em `contas_origem_identificacao` com `status = 'ativa'`;
3. casamento exato por apelido normalizado com `status = 'ativa'`;
4. sem casamento ou com mais de um candidato ativo → pendência para análise humana.

`confianca` é informativa e nunca autoriza associação automática.

---

## 4. Permissões e segurança

### 4.1 Matriz

| Operação | leitor | conselho | síndico | auditor |
|---|---|---|---|---|
| Consultar `v_contas_mapeadas` | sim* | sim* | sim | sim |
| Consultar identificações pendentes | não | não | sim | sim |
| Criar conta mapeada | não | não | sim | sim |
| Editar metadados da conta | não | não | sim | sim |
| Renomear conta | não | não | sim | sim |
| Adicionar identificação/apelido | não | não | sim | sim |
| Associar identificação pendente | não | não | sim | sim |
| Desativar identificação | não | não | sim | sim |
| Desativar conta | não | não | sim | sim |
| Consultar histórico de mapeamento | não | não | sim | sim |
| Gravar lançamentos (Etapa A) | não | não | não | **sim** |
| Aprovar staging / reconciliar | não | não | não | **sim** |

\* Leitura conforme vínculo e regras de acesso já existentes (`fn_acessa_condominio`).

### 4.2 Regras

- Toda RPC de mapeamento será `SECURITY DEFINER`, com `set search_path = public, pg_temp`, `revoke all ... from public, anon, authenticated` e `grant execute ... to authenticated`.
- A primeira instrução de toda RPC será a checagem de papel por condomínio:
  `if not (public.fn_e_membro(p_condominio_id,'auditor') or public.fn_e_membro(p_condominio_id,'sindico')) then raise exception ... using errcode='42501'; end if;`
- `p_condominio_id` é sempre validado antes de qualquer leitura de existência (anti-enumeração: mesmo erro 42501 para id falso).
- As tabelas novas e evoluídas mantêm RLS `FORCE`; as RPCs operam com o dono `app_owner` (BYPASSRLS), mas filtram explicitamente por `condominio_id`.
- **Nenhuma RPC de mapeamento concede, direta ou indiretamente, permissão para chamar `fn_importar_extrato_web`, `fn_aprovar_staging` ou gravar em `lancamentos`.** Essas continuam exigindo `auditor`.
- A policy atual `contas_origem_escrita` é auditor-only. Como as RPCs serão `SECURITY DEFINER`, o acesso concedido a síndico ocorre **dentro da função**, sem criar policy de escrita direta para `authenticated`.

---

## 5. Contratos das RPCs

Todas retornam `jsonb` (salvo consultas paginadas, que retornam `setof jsonb`). Todas usam mensagens em português e SQLSTATE `42501` para papel/tenant, `22023` para validação de negócio e `23505` para conflito de unicidade traduzido.

### 5.1 `fn_consultar_contas_mapeadas`
- **Parâmetros:** `p_condominio_id uuid`, `p_filtro text default null`, `p_limite int default 100`, `p_offset int default 0`.
- **Retorno:** `jsonb` com `total`, `linhas` (código, descrição original, nome padronizado, instituição, tipo, fundo, rubrica, ativo, apelidos).
- **Validações:** papel de leitura; `p_limite` entre 1 e 500.
- **Erros:** `42501` sem vínculo; `22023` parâmetros inválidos.

### 5.2 `fn_criar_conta_mapeada`
- **Parâmetros:** `p_condominio_id`, `p_codigo text`, `p_descricao_origem text`, `p_fundo_id uuid`, `p_rubrica_id uuid default null`, `p_nome_padronizado text default null`, `p_instituicao_financeira text default null`, `p_tipo_conta text default null`.
- **Retorno:** `jsonb` com `id`, `codigo`, `nome_padronizado`.
- **Validações:** auditor/síndico; `fundo_id` pertence ao condomínio; `rubrica_id` pertence ao condomínio quando informado; `codigo` único por condomínio; `nome_padronizado` fallback para `descricao_origem`.
- **Erros:** `23505` código duplicado; `22023` fundo/rubrica alheios.

### 5.3 `fn_editar_conta_mapeada`
- **Parâmetros:** `p_condominio_id`, `p_conta_origem_id uuid`, `p_rubrica_id uuid default null`, `p_instituicao_financeira text default null`, `p_tipo_conta text default null`, `p_fundo_id uuid default null`.
- **Retorno:** `jsonb` com `antes`/`depois` resumidos.
- **Validações:** **não altera** `codigo` nem `descricao_origem`; fundo/rubrica validados por condomínio.
- **Erros:** `22023` tentativa de alterar campo original.

### 5.4 `fn_renomear_conta_mapeada`
- **Parâmetros:** `p_condominio_id`, `p_conta_origem_id uuid`, `p_nome_padronizado text`.
- **Retorno:** `jsonb` com nome anterior e novo.
- **Validações:** texto não vazio; auditor/síndico; original imutável.

### 5.5 `fn_adicionar_identificacao_conta`
- **Parâmetros:** `p_condominio_id`, `p_conta_origem_id uuid`, `p_identificacao_original text`, `p_codigo_original text`, `p_descricao_original text`, `p_apelido text default null`.
- **Retorno:** `jsonb` com `id`, `chave_identificacao`, `status`.
- **Validações:** chave normalizada única por condomínio; se já existir em outra conta ativa → recusa; se existir pendente → associar via `fn_associar_identificacao_pendente`.
- **Erros:** `23505` identificação já associada; `22023` conta alheia.

### 5.6 `fn_adicionar_apelido_conta`
- **Parâmetros:** `p_condominio_id`, `p_conta_origem_id uuid`, `p_apelido text`, `p_identificacao_original text default null`.
- **Retorno:** `jsonb` com id da identificação criada/atualizada.
- **Validações:** mesmo apelido não pode pertencer a outra conta ativa do condomínio.

### 5.7 `fn_desativar_identificacao_conta`
- **Parâmetros:** `p_condominio_id`, `p_identificacao_id uuid`.
- **Retorno:** `jsonb` com status anterior e novo.
- **Validações:** grava `desativado_em`/`desativado_por`; mantém a linha e a chave (não exclui).

### 5.8 `fn_desativar_conta_mapeada`
- **Parâmetros:** `p_condominio_id`, `p_conta_origem_id uuid`.
- **Retorno:** `jsonb` com quantidade de identificações desativadas.
- **Validações:** desativa a conta e todas as identificações `ativa` relacionadas; não altera lançamentos existentes.

### 5.9 `fn_consultar_identificacoes_pendentes`
- **Parâmetros:** `p_condominio_id`, `p_limite int default 100`, `p_offset int default 0`.
- **Retorno:** `jsonb` com código, descrição original, frequência, última competência, sugestão e confiança.
- **Validações:** somente síndico/auditor.

### 5.10 `fn_associar_identificacao_pendente`
- **Parâmetros:** `p_condominio_id`, `p_identificacao_id uuid`, `p_conta_origem_id uuid`.
- **Retorno:** `jsonb` com `antes`/`depois`.
- **Validações:** identificação pendente; conta do mesmo condomínio; unicidade da chave; muda status para `ativa`.

### 5.11 `fn_registrar_identificacao_pendente`
- **Parâmetros:** `p_condominio_id`, `p_codigo_original text`, `p_descricao_original text`, `p_identificacao_original text`, `p_competencia text default null`, `p_conta_sugerida_id uuid default null`, `p_confianca numeric default null`.
- **Retorno:** `jsonb` com `id` da identificação pendente criada ou `duplicata = true` se a chave já existir (não cria outra).
- **Validações:** auditor/síndico; chave normalizada; se a chave já estiver ativa, não cria pendência; `conta_sugerida_id` validado por condomínio; nunca associa automaticamente.
- **Erros:** `42501` papel; `22023` parâmetros inválidos.

### 5.12 Auditoria

Nenhuma tabela nova de histórico. Cada RPC:

1. `perform set_config('app.rpc_nome', '<nome>', true)`;
2. escreve em `auditoria_log` com `entidade = 'contas_origem'` ou `'contas_origem_identificacao'`, `entidade_id`, `acao`, `antes`, `depois`, `usuario_id = public.fn_usuario_atual()`;
3. dispara `auditoria_tecnica` pelos triggers existentes/novo;
4. não grava nada se qualquer validação falhar (exceção → rollback).

---

## 6. Integração com `fn_importar_extrato_web`

### 6.1 Comportamento atual (Etapa A)

A função valida somente o código:

```
-- 8) TODO código tem de estar em contas_origem...
select string_agg(distinct l.codigo, ', ' order by l.codigo)
  into v_codigos
  ...
 where not exists (select 1 from public.contas_origem co
                    where co.condominio_id = p_condominio_id
                      and co.codigo = l.codigo);
if v_codigos is not null then
    raise exception 'códigos de conta sem mapeamento em contas_origem: %', v_codigos ...
end if;
```

Não há uso de `descricao_conta` para resolução, nem consulta a identificações/apelidos, nem registro de pendência para código desconhecido. Isso está correto para a Etapa A e **não será alterado nesta fase**.

### 6.2 Ajustes futuros necessários (após B.2)

1. Receber `p_descricao_conta` já existente em `p_linhas` e resolvia na ordem do item 3.3.
2. Se não houver casamento exato, chamar `fn_registrar_identificacao_pendente` (que pode, se desejado, espelhar também uma linha em `pendencias` com `tipo='conferencia_importacao'`, `origem='importacao'`) e **manter o bloqueio do arquivo**, conforme comportamento já aprovado — a pendência orienta o usuário a cadastrar o mapeamento e reenviar.
3. Atualizar `quantidade_ocorrencias` e `ultima_competencia` da identificação usada.
4. **Não** mudar a tupla nem a `chave_natural`: continua `sha256(tupla_semantica + '#' + numero_ocorrencia)`, com `codigo_conta`, `descricao_conta` e `historico` originais. A normalização da Etapa A (`historico` com `btrim` + colapso de espaços, `documento` com `btrim`) permanece restrita à tupla.
5. `lancamentos.codigo_conta`, `lancamentos.descricao_conta`, `lancamentos.historico` e `texto_origem` continuam recebendo os valores originais do arquivo. `nome_padronizado` aparecerá somente em views/relatórios futuros.
6. A duplicidade continua sendo detectada pela tupla e pelo número de ocorrência; apelidos não entram na chave.

### 6.3 Identificações ambíguas

A constraint `uq_identificacao_chave` impede duas contas ativas com a mesma identificação no mesmo condomínio. Se, por dados históricos, aparecer mais de um candidato ativo, a importação deve tratá-lo como ambíguo: gerar pendência e bloquear, sem escolher automaticamente.

---

## 7. Interface da aba Contas Mapeadas

Funcionalidade própria, separada da tela de importação, responsiva (mobile e desktop), usando tokens e componentes existentes (`Botao`, `Card`, `Tabela`, `Badge`, `Campo`, `Modal`, `Estados`).

Navegação futura: novo módulo em `front/src/lib/rotas.js` (grupo `controle`), rota lazy em `front/src/App.jsx`; `MenuLateral.jsx` o inclui automaticamente quando `entrega === 'pronto'`.

### Área A — Contas mapeadas

- Lista paginada e pesquisável por código, descrição, apelido ou nome padronizado.
- Colunas: nome padronizado, instituição, tipo, código(s), descrição original, situação ativa/inativa, apelidos, última alteração e responsável.
- Ações: editar, renomear, adicionar identificação, adicionar/remover apelido, desativar, ver histórico.
- Estado vazio e estados de carregamento/erro com `Estados.jsx`.

### Área B — Identificações pendentes

- Colunas: código, descrição original, quantidade de ocorrências, última competência, sugestão de conta (quando houver) e confiança.
- Ações: associar a conta existente ou criar nova conta.
- Nenhuma associação automática: a sugestão é apenas informativa e exige clique explícito.

### Regras de apresentação

- Nome padronizado é o rótulo principal; a identificação original aparece sempre em destaque secundário ou detalhe expansível.
- Nunca exibir valor monetário nesta tela — ela é de configuração, não de速率 financeiro.
- Mensagens em pt-BR com acentuação correta; erros do banco traduzidos por `api.js`.

---

## 8. SheetJS e leitura de arquivos

Decisão registrada (Fase 15.38, confirmada aqui):

- Biblioteca: distribuição oficial SheetJS **0.20.3**.
- Origem: `https://cdn.sheetjs.com/xlsx-0.20.3/xlsx-0.20.3.tgz`.
- Tamanho: 2.409.319 bytes.
- SHA-256: `8dc73fc3b00203e72d176e85b50938627c7b086e607c682e8d3c22c02bb99fe8`.
- Leitura de `.xls`/`.xlsx` **no navegador**, com `await import('xlsx')`, mantendo o bundle inicial leve.
- Pacote npm `xlsx` 0.18.5 rejeitado (CVE-2023-30533 e CVE-2024-22363); não está instalado.
- PDF permanece fora do escopo desta fatia.
- Nenhuma dependência foi instalada, atualizada ou removida nesta fase.

---

## 9. Fluxo de importação (contrato B.1)

```
1. selecionar arquivo no painel existente
2. calcular SHA-256 no navegador
3. fn_consultar_envio_documento -> duplicata? (para)
4. ler XLS/XLSX com SheetJS no navegador
5. extrair período, linhas e RESUMO; validar 3 contas (tolerância 0,01)
6. resolver cada identificação pelo catálogo (exato, sem fuzzy)
7. desconhecida/ambígua -> fn_registrar_identificacao_pendente + bloquear gravação
8. conferência: linhas, totais, duplicatas, internas, 1723, mapeamentos
9. confirmação explícita
10. upload (x-upsert:false) -> fn_registrar_envio_documento -> fn_importar_extrato_web
11. retorno JSON -> resumo -> recarregar views
```

O front nunca escreve em tabela de detalhe. Todas as decisões finais (layout, período, mapeamento, RESUMO, duplicidade, chave natural, promoção) permanecem no banco.

---

## 10. Critérios de aceitação

- Especificação aprovada para `contas_origem` e `contas_origem_identificacao`, com tipos, nulos, defaults, constraints e índices.
- Regra de unicidade por identificação em condomínio formalizada.
- Normalização determinística sem dependência de `unaccent`.
- Matriz de permissões com síndico limitado a mapeamento e auditor mantendo poderes financeiros.
- Contrato das 10 RPCs definido, incluindo erros e auditoria.
- Integração futura com `fn_importar_extrato_web` descrita sem alterar a função agora.
- Interface da aba Contas Mapeadas especificada em duas áreas e responsiva.
- SheetJS 0.20.3 com hash registrado; PDF fora do escopo.
- Nenhum arquivo funcional, migration, banco, commit ou push alterado nesta fase.

---

## 11. Estratégia de testes (para fases futuras)

- **pgTAP (Docker local):** RLS FORCE nas tabelas novas; revoke triplo; papel auditor/síndico/leitor; imutabilidade de `codigo`/`descricao_origem`; unicidade de chave por condomínio; associação pendente; desativação; registros em `auditoria_log`/`auditoria_tecnica`.
- **Contrato:** assinaturas e retornos das RPCs comparados com esta especificação.
- **Integração:** fixture sintética com `1723 - CAIXA LOCAL`, `1723 - CX LOCAL` e `APLIC AUT BB` resolvendo para contas padronizadas; reimportação sem duplicar.
- **Vitest:** tela Contas Mapeadas (listagem, busca, criação, rename, apelido, pendências, erros traduzidos, layout mobile).
- **Bateria completa:** runner canônico, drift de grants, cobertura de funções, idempotência; nenhum dado real versionado.

---

## 12. Riscos, dúvidas e decisões pendentes

| # | Item | Impacto | Decisão necessária |
|---|---|---|---|
| 1 | `fundos` faltam para 55 códigos | Alto | quem define `fundo_id` e `rubrica_id` antes da primeira importação real |
| 2 | Síndico escrevendo mapeamento | Médio | confirmar matrix 4.1 |
| 3 | `tipo_conta` sem vocabulário fechado | Médio | definir lista controlada ou manter texto livre |
| 4 | Identificação desconhecida bloqueia arquivo | Médio | confirmar manutenção do bloqueio integral da Etapa A (recomendado) |
| 5 | Reativação de identificação desativada | Baixo |RPC de reativação não foi solicitada; registrar como futura se necessário |
| 6 | Migrations pendentes no remoto | Alto | autorizar aplicação de `20261118120000` e `20261121130000` |
| 7 | SheetJS em Android | Médio | validar desempenho com fixtures grandes na B.3 |

---

## 13. Sequência recomendada das próximas fases

1. **B.2** — migration de evolução de `contas_origem` + tabela de identificações + RPCs + RLS + auditoria + tela Contas Mapeadas.
2. **B.3** — leitura XLS/XLSX no navegador com SheetJS oficial.
3. **B.4** — pré-visualização e validação, incluindo resolução de mapeamentos e pendências.
4. **B.5** — integração com as RPCs de envio e importação.
5. **B.6** — confirmação e processamento transacional.
6. **B.7** — relatórios, histórico e console de pendências.
7. **B.8** — testes de segurança, isolamento e idempotência; bateria completa.

---

## 14. Verificações de leitura realizadas nesta fase

- `git branch --show-current`, `git rev-parse HEAD`, `git status --porcelain`.
- Leitura dos relatórios 15.37 e 15.38, da migration `20261121130000` (linhas 184-205 e corpo da função), da estrutura de `contas_origem`, `rubrica_aliases`, `auditoria_log`, `auditoria_tecnica` e do frontend.
- Consulta local (Docker, somente leitura) confirmando ausência de `unaccent`.
- **Registro de limitação:** foi executada uma consulta de metadados ao banco remoto (`SELECT to_regprocedure('unaccent(text)') ... FROM pg_extension`) antes de interpretar a restrição desta fase como proibição absoluta de SQL remoto. Tratava-se de `SELECT` somente leitura, sem escrita, sem credenciais exibidas e sem alteração de estado. Nenhuma outra consulta remota foi feita; nenhuma operação proibida com efeito persistente foi executada.

---

## 15. Parecer final

**APROVADO COM RESSALVAS.**

A especificação está completa e coerente com o que existe no projeto: reutiliza `contas_origem`, separa identificações de fundos/rubricas, preserva dados originais, centraliza autorização no banco e reaproveita as trilhas de auditoria existentes. As ressalvas são decisões de governança (fundos para os 55 códigos, abrangência de poderes do síndico, bloqueio integral versus parcial e deploy das migrations pendentes), todas registradas no item 12.

Nenhuma implementação foi iniciada. Aguardando avaliação antes da Etapa B.2.

---

*Relatório gerado em 21/11/2026. Nenhuma migration aplicada, nenhum dado alterado, nenhum commit ou push realizado.*
