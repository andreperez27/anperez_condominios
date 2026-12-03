# RELATÓRIO FASE 15.38 — ETAPA B.0

## Preparação: dependências, migrations, permissões, nomenclatura e mapeamento inteligente de contas

Data: 21/11/2026  
Natureza: exclusivamente diagnóstica e de planejamento. Nenhuma implementação funcional, nenhuma alteração de banco, nenhum commit e nenhum push.

---

## 1. Resumo executivo

**Classificação: APROVADO COM RESSALVAS.**

A Etapa A está íntegra no Git (`1ef06fc5dcb77c79114264ecea70401450d48f14`) e funcional no ambiente local. A Fase 15.37 apontou cinco ressalvas; esta auditoria aprofunda cada uma e acrescenta o requisito da aba **CONTAS MAPEADAS**.

Conclusões principais:

1. As duas migrations pendentes são independentes entre si, mas devem ser aplicadas na ordem cronológica: `20261118120000` e depois `20261121130000`. Não existe migration posterior que dependa delas — `20261121130000` é a última do repositório.
2. O grant ausente no remoto está **dentro da própria migration da Etapa A** (`grant insert, update on public.staging_transacoes to app_owner;`). Aplicar a migration resolve a divergência; criar uma migration separada só seria necessário se houvesse impedimento para aplicar a Etapa A.
3. A nomenclatura oficial é **`aplicacao_financeira`**. `aplicacao_btg` é vocabulário antigo, originado na migration `20261111001100`. Não há registros com nenhum dos dois valores no remoto, portanto a correção não altera dados hoje.
4. Os 73 códigos desconhecidos são, na verdade, **18 códigos com evidência alta** no `mapa_contas.yaml` do app antigo e **55 códigos com apenas evidência de prefixo de fundo** — estes exigem decisão humana. Nenhum deles deve ser cadastrado automaticamente.
5. A aba **CONTAS MAPEADAS** é viável com evolução controlada: reutilizar `contas_origem` como catálogo canônico, criar uma tabela de apelidos específica de conta (distinta de `rubrica_aliases`) e reutilizar `auditoria_log`/`auditoria_tecnica` para o histórico.
6. SheetJS oficial `0.20.3` continua sendo a opção recomendada. O tarball foi verificado: 2.409.319 bytes, SHA-256 `8dc73fc3b00203e72d176e85b50938627c7b086e607c682e8d3c22c02bb99fe8`. O pacote npm `xlsx` 0.18.5 não está instalado no projeto e é vulnerável.

Nada foi aplicado, concedido, criado ou alterado no Supabase remoto.

---

## 2. Auditoria das migrations pendentes

### 2.1 `20261118120000_fase0_serie_historica_bloco_aplicacao_financeira.sql` (51 linhas)

| Item | Conteúdo |
|---|---|
| **Objetivo** | Traduzir o vocabulário do bloco da série histórica: `aplicacao_btg` → `aplicacao_financeira`, removendo nome de instituição financeira do schema (comentário L2-L7). |
| **Objetos afetados** | A constraint `serie_historica_bloco` da tabela `public.serie_historica_resumo` (L39-L51). |
| **Tabelas envolvidas** | `public.serie_historica_resumo` apenas. |
| **Funções envolvidas** | Nenhuma. |
| **Permissões modificadas** | Nenhuma — o cabeçalho declara explicitamente “NAO cria tabela, funcao, view, policy ou grant” (L17-L19). |
| **Dependências** | Constraint original criada em `20261111001100_fase0_serie_historica.sql` (L9-L15). Nenhuma migration posterior depende desta. |
| **Impacto nos dados** | `update ... set bloco = 'aplicacao_financeira' where bloco = 'aplicacao_btg'` (L44-L46). Sem `where` de condomínio: é tradução de vocabulário, válida para todas as instalações. Nenhuma linha é apagada. Remoto: 0 linhas `aplicacao_btg`; local: 0 linhas `aplicacao_btg` e 2 linhas `conta`. Impacto real hoje: nenhum. |
| **Efeitos colaterais** | Se existisse um dump antigo com `aplicacao_btg`, a constraint antiga recusaria o valor novo. A migration resolve isso soltando o CHECK, traduzindo e recriando o CHECK (L37-L51). Idempotente por `drop constraint if exists` e pela ausência de linhas já traduzidas. |
| **Or correta** | Primeira das duas. Embora independente da Etapa A, deve precedê-la para manter a ordem cronológica do repositório e evitar que o CHECK antigo permaneça após a implantação. |
| **Compatibilidade com o remoto** | Total. O CHECK remoto ainda é `('conta','aplicacao_btg')`; a migration o troca por `('conta','aplicacao_financeira')`. Estrutura e tipos são idênticos aos locais. |

### 2.2 `20261121130000_fase15_36_importar_extrato_web.sql` (≈400 linhas)

| Item | Conteúdo |
|---|---|
| **Objetivo** | Expor `fn_importar_extrato_web` como único ponto de gravação do extrato lido no navegador: valida papel, tenant, período, layout, RESUMO e mapeamento; grava staging e promove a `lancamentos` na mesma transação (L1-L34). |
| **Objetos afetados** | A própria função; grants; comment. Nenhuma tabela ou view é criada. |
| **Tabelas envolvidas** | `fontes_importacao`, `competencias`, `config_documentos_esperados`, `contas_origem`, `importacoes`, `staging_lancamentos`, `staging_transacoes`, `pendencias`, `lancamentos`, `lancamento_rubrica`, `duplicatas_candidatas`, `status_competencia`, `auditoria_log`, `unidades`, `fundos`. Todas existem no remoto. |
| **Funções envolvidas** | `fn_e_membro`, `fn_usuario_atual`, `fn_aprovar_staging`; dependências de infraestrutura: `extensions.digest`, `pg_input_is_valid`. Todas existem no remoto (PostgreSQL 17.11). |
| **Permissões modificadas** | `grant create on schema public to app_owner` (L37) e `revoke` no fim (L383); `grant insert, update on public.staging_transacoes to app_owner` (L50); `revoke all ... from public, anon, authenticated` e `grant execute ... to authenticated` (L374-L377). |
| **Dependências** | Migration `012` (roles e grants base), `005` (fundos/rubricas/contas_origem), `006` (fontes/staging), `007` (lançamentos), `010` (pendências), `011` (enums), `020` (RLS de pendências), `02500` (`fn_aprovar_staging`), `0100`–`0103` (envio web). Nenhuma dependência de `20261118120000`. |
| **Impacto nos dados** | Nenhum até que a função seja chamada. A migration apenas cria/recria função e ajusta grants. |
| **Efeitos colaterais** | Se a função já existisse com assinatura diferente, `create or replace` poderia conflitar; não é o caso no remoto (função ausente). O grant de `app_owner` em `staging_transacoes` é permanente e necessário; os demais são temporários ou restritos à própria função. |
| **Ordem correta** | Segunda. Pode ser aplicada isoladamente, mas a aplicação das duas na ordem cronológica é a opção mais segura e reproduzível. |
| **Compatibilidade com o remoto** | Alta: todas as dependências existem; o único ajuste necessário é o próprio grant, incluído na migration. Como `app_owner` hoje não tem CREATE no schema, o padrão `grant ... / revoke ...` na mesma migration é obrigatório e já está implementado. |

### 2.3 Migrations posteriores

Não existem migrations com timestamp maior que `20261121130000` no repositório. Portanto, **nenhuma migration posterior depende das duas pendentes**. A listagem `$MigrationsIdempotentes` do runner já inclui a Etapa A; a `20261118120000` também já está nessa lista.

---

## 3. Auditoria do grant de `app_owner`

### 3.1 Origem da divergência

- `20261111001200_fase0_papeis_rls_grants.sql:762` concede `insert, update on public.staging_transacoes to app_importador` — aplicada no remoto.
- Nenhuma migration anterior à Etapa A concede esse privilégio a `app_owner`.
- A Etapa A acrescentou, em `20261121130000:50`, `grant insert, update on public.staging_transacoes to app_owner;`.
- Como a Etapa A não foi aplicada no remoto, o `app_owner` remoto não tem o privilégio — não é uma perda de grant, é uma migration pendente.

### 3.2 A função usa efetivamente esse acesso?

Sim. `fn_importar_extrato_web` executa `insert into public.staging_transacoes (...)` para gravar sugestões internas (linhas 299-317 da migration). Sem o grant, a chamada falharia com `permission denied for table staging_transacoes` — falha observada durante o desenvolvimento local e corrigida exatamente por esse grant.

### 3.3 Riscos e modelo `SECURITY DEFINER`

| Verificação | Resultado |
|---|---|
| `app_owner` tem `rolcanlogin = f` | Sim (local e remoto) |
| `app_owner` tem `BYPASSRLS` | Sim |
| `app_owner` é membro de `app_importador` | Não (local e remoto) — o grant é direto e necessário |
| `app_owner` já tem `SELECT` em `staging_transacoes` | Sim (local e remoto) |
| A função é `SECURITY DEFINER`, dona `app_owner` | Sim (local) |
| `search_path` | `public, extensions, pg_temp` |
| Privilégio concedido | Somente `INSERT` e `UPDATE` em **uma** tabela |
| Exposição a `authenticated`/`anon`/`public` | Nenhuma. `authenticated` recebe apenas `EXECUTE` na função. |

Não há ampliação indevida: o papel é NOLOGIN, usado apenas como dono da função; o grant é o mínimo necessário; a escrita continua restrita ao código da função, com papel auditor validado antes de qualquer acesso.

### 3.4 Correção recomendada

Aplicar a própria migration `20261121130000` no remoto (ação **não executada** nesta fase). Isso instala a função e o grant atomicamente. Se, por decisão operacional, a Etapa A não puder ser aplicada agora, criar uma migration pequena e versionada, por exemplo:

```
20261122000000_fase15_38_app_owner_staging_transacoes.sql
grant insert, update on public.staging_transacoes to app_owner;
```

Preferência: primeira opção, para não duplicar mecanismos e manter uma única fonte de verdade.

---

## 4. Divergência de nomenclatura

| Aspecto | `aplicacao_btg` | `aplicacao_financeira` |
|---|---|---|
| Origem | `20261111001100_fase0_serie_historica.sql:27,41` — CHECK original da série histórica | Enum `natureza_fundo` (`20261111000100:109`), tabela `aplicacao_financeira_competencia` (`20261115003500`), código do importador (`scripts/importador/*.py`), migration tradutora `20261118120000` |
| Objetos no remoto | CHECK `serie_historica_bloco` (antigo) | Enum, fundos (`natureza`), tabela de competência, views, CHECK local |
| Registros no remoto | 0 | 0 em `serie_historica_resumo`; 1 fundo com `natureza='aplicacao_financeira'` |
| Registros no local | 0 | 2 linhas `conta`; nenhuma `aplicacao_financeira` |

Parecer: **`aplicacao_financeira` é a nomenclatura oficial**; `aplicacao_btg` é legado. A migration `20261118120000` existe precisamente para eliminar o nome de instituição financeira do vocabulário (comentário L2-L7). Não há registros a traduzir hoje; a correção é de compatibilidade futura. Recomenda-se aplicar a migration, sem corrigir registros manualmente.

Efeito sobre relatórios/importação/conciliação: nenhum hoje, porque `serie_historica_resumo` está vazia nos dois ambientes. A longo prazo, manter o CHECK antigo faria o importador gravar `aplicacao_financeira` e ser recusado por constraint — este é o risco real.

---

## 5. Relatório dos 73 códigos desconhecidos

### 5.1 Origem das informações (reverificada nesta fase)

- Arquivos: 18 extratos `.xls` de `C:\Users\andre\Desktop\condominio\app condominial\data\renamed` (2025-05 a 2026-10), lidos com o parser do repositório e `python -B`, sem exibir valores monetários.
- Códigos conhecidos: `supabase/seed.sql`, bloco `insert into public.contas_origem` (19 códigos).
- Evidência alta: `config/mapa_contas.yaml` do app antigo (código → descrição → categoria).
- Evidência baixa: prefixos de `public.fundos` (`1`, `2`, `3`, `10`, `15`, `19`).
- Rubricas: 31 códigos consultados no remoto; 12 das 19 categorias do mapa antigo correspondem a `public.rubricas.codigo`.

### 5.2 Separação por natureza

| Grupo | Quantidade | Critério | Intervenção |
|---|---:|---|---|
| **Códigos de conta com evidência documental** | 18 | presentes em `mapa_contas.yaml` com descrição/categoria | baixa (revisão) |
| **Identificações prováveis de fundo** | 55 | apenas prefixo bate com `fundos.prefixo_conta` | alta (humano decide) |
| **Identificações de rubricas** | 0 diretas | nenhum código é igual a um `rubricas.codigo`; categorias do mapa antigo são sugestões indiretas | — |
| **Históricos de movimentação** | ver 5.4 | padrões textuais, não são códigos de conta | alta quando ambíguo |
| **Sem identificação confiável** | 55 | os mesmos do grupo de prefixo | alta |

Nenhum código foi cadastrado e nenhuma classificação foi criada automaticamente.

### 5.3 Tabela consolidada (73 linhas)

Frequência = número de linhas nos 18 arquivos. Meses = quantidade de competências em que o código aparece.

| Código | Freq. | Meses | Descrição original | Evidência | Categoria sugerida | Confiança | Intervenção |
|---|---:|---:|---|---|---|---|---|
| 1050 | 1073 | 18 | MANUTENCOES DIVERSAS | mapa_contas_yaml | MANUTENCOES_DIVERSAS | média | média |
| 1006 | 482 | 17 | RECEITA PARCELAS ACORDO | mapa_contas_yaml | ACORDOS | alta | baixa |
| 2998 | 178 | 18 | MULTAS | mapa_contas_yaml | MULTAS | alta | baixa |
| 3998 | 178 | 18 | MULTAS ARRECADADAS | mapa_contas_yaml | MULTAS | alta | baixa |
| 15998 | 104 | 11 | MULTAS ARRECADADAS | mapa_contas_yaml | MULTAS | alta | baixa |
| 2005 | 99 | 17 | RECEITA PARCELAS ACORDO | mapa_contas_yaml | ACORDOS | alta | baixa |
| 3005 | 99 | 17 | RECEITA PARCELAS ACORDO | mapa_contas_yaml | ACORDOS | alta | baixa |
| 2001 | 51 | 18 | CONDOMINOS EM ATRASO | mapa_contas_yaml | ATRASO_BENFEITORIAS | alta | baixa |
| 3001 | 51 | 18 | CONDOMINOS EM ATRASO | mapa_contas_yaml | ATRASO_FUNDO_RESERVA | alta | baixa |
| 1648 | 49 | 17 | LEITURA DE CONSUMOS | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 15005 | 44 | 7 | RECEITA PARCELAS ACORDO | mapa_contas_yaml | ACORDOS | alta | baixa |
| 15001 | 27 | 9 | CONDOMINOS EM ATRASO | prefixo_fundo:15 | FUNDO_PROVÁVEL | baixa | alta |
| 1621 | 26 | 18 | MATERIAL DE LIMPEZA | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1099 | 25 | 7 | ANTECIPACOES | prefixo_fundo:10 | FUNDO_PROVÁVEL | baixa | alta |
| 2999 | 25 | 7 | COTAS RECEB.P/ANTECIPACAO | prefixo_fundo:2 | FUNDO_PROVÁVEL | baixa | alta |
| 3999 | 25 | 7 | COTAS RECEB P/ANTECIPACAO | prefixo_fundo:3 | FUNDO_PROVÁVEL | baixa | alta |
| 1592 | 23 | 18 | MANUT. EQ. GINASTICA | prefixo_fundo:15 | FUNDO_PROVÁVEL | baixa | alta |
| 15999 | 21 | 5 | COTAS RECEB.P/ANTECIPACAO | prefixo_fundo:15 | FUNDO_PROVÁVEL | baixa | alta |
| 1521 | 19 | 18 | TRIBUTOS FOLHA E FORNECEDORES | mapa_contas_yaml | TRIBUTOS_FOLHA | alta | baixa |
| 1644 | 18 | 18 | TELEFONE | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1681 | 18 | 18 | HONORARIOS POR ADMINISTRACAO | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1693 | 18 | 18 | SERV. ORGANIZACAO DOCUMENTOS | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1818 | 18 | 18 | GESTAO ESOCIAL MENSAL | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1582 | 17 | 17 | CONSERVACAO DE ELEVADOR | prefixo_fundo:15 | FUNDO_PROVÁVEL | baixa | alta |
| 1770 | 17 | 17 | CONSERV. EQUIP.SEGURANCA | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1563 | 16 | 15 | CONSERVACAO PORTA AUTOMATICA | prefixo_fundo:15 | FUNDO_PROVÁVEL | baixa | alta |
| 1714 | 16 | 16 | CORREIO | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1024 | 14 | 2 | CUSTAS PROCESSUAIS | prefixo_fundo:10 | FUNDO_PROVÁVEL | baixa | alta |
| 1662 | 13 | 12 | CUSTAS/HONORARIOS ADVOCATICIOS | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 15500 | 12 | 5 | MANUTENCAO PINTURA DESPESAS | prefixo_fundo:15 | FUNDO_PROVÁVEL | baixa | alta |
| 1653 | 11 | 7 | MATERIAIS DE CONSTRUCAO/MANUT. | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1015 | 10 | 8 | RECEITAS EVENTUAIS | mapa_contas_yaml | RECEITAS_EVENTUAIS | alta | baixa |
| 1649 | 10 | 10 | COMPRA DE AGUA | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1583 | 9 | 4 | PECAS PARA ELEVADORES | prefixo_fundo:15 | FUNDO_PROVÁVEL | baixa | alta |
| 1647 | 9 | 8 | MANUT AREAS COMUNS | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1564 | 8 | 5 | CONSERVACAO DE BOMBAS | prefixo_fundo:15 | FUNDO_PROVÁVEL | baixa | alta |
| 19998 | 7 | 6 | MULTAS ARRECADADAS | mapa_contas_yaml | MULTAS | alta | baixa |
| 3500 | 7 | 6 | FUNDO DE RESERVA DESPESAS | prefixo_fundo:3 | FUNDO_PROVÁVEL | baixa | alta |
| 15501 | 6 | 1 | DIVERSOS | mapa_contas_yaml | DIVERSOS | alta | baixa |
| 1685 | 6 | 6 | ASSEMBLEIA/REUNIAO | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1721 | 6 | 6 | SEGURO PREDIAL | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1624 | 5 | 5 | SERVICOS HIDRAULICOS | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1677 | 5 | 5 | DESPESAS COM CARTORIO | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1747 | 5 | 4 | CONTRATO - LEITURA DE CONSUMOS | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 2501 | 5 | 3 | DIVERSOS | prefixo_fundo:2 | FUNDO_PROVÁVEL | baixa | alta |
| 1575 | 4 | 4 | EXTINT. INCENDIO/PRESSURIZACAO | prefixo_fundo:15 | FUNDO_PROVÁVEL | baixa | alta |
| 1690 | 4 | 4 | OBRIGACOES ACESSORIAS DP | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 3003 | 4 | 2 | FUNDO DE RESERVA RECEITAS | mapa_contas_yaml | RECEITAS_FUNDO_RESERVA | alta | baixa |
| 1634 | 3 | 2 | SUBST/INSTALACAO/REPAROS | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1702 | 3 | 3 | ISENCAO DO SINDICO | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1712 | 3 | 3 | DESPESAS OPERACIONAIS | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1733 | 3 | 3 | AQUIS DE EQUIPAMENTOS/PECAS | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 19500 | 3 | 3 | SALAO DE FESTAS DESPESAS | prefixo_fundo:19 | FUNDO_PROVÁVEL | baixa | alta |
| 1562 | 2 | 2 | CONSERV. E PRODUTOS P/JARDIM | prefixo_fundo:15 | FUNDO_PROVÁVEL | baixa | alta |
| 1576 | 2 | 2 | MANUT.DEDETIZACAO/DESOBSTRUCAO | prefixo_fundo:15 | FUNDO_PROVÁVEL | baixa | alta |
| 1623 | 2 | 2 | SERVICOS ELETRICOS | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1725 | 2 | 2 | CERTIFICACAO DIGITAL | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1820 | 2 | 2 | TRANSF.REGUL. ENTRE CONTAS | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 2500 | 2 | 2 | BENFEITORIAS DESPESAS | prefixo_fundo:2 | FUNDO_PROVÁVEL | baixa | alta |
| 10003 | 1 | 1 | PORTA AUTOMATICA RECEITAS | mapa_contas_yaml | PORTA_AUTOMATICA_RECEITAS | alta | baixa |
| 1042 | 1 | 1 | ESTORNO | mapa_contas_yaml | ESTORNO | alta | baixa |
| 10500 | 1 | 1 | PORTA AUTOMATICA DESPESAS | prefixo_fundo:10 | FUNDO_PROVÁVEL | baixa | alta |
| 15003 | 1 | 1 | MANUTENCAO PINTURA RECEITAS | prefixo_fundo:15 | FUNDO_PROVÁVEL | baixa | alta |
| 1566 | 1 | 1 | CONSERVACAO PORT.ELETRONICO | prefixo_fundo:15 | FUNDO_PROVÁVEL | baixa | alta |
| 1610 | 1 | 1 | ATESTADO AVCB | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1732 | 1 | 1 | LOCACAO DE EQUIPAMENTOS | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1743 | 1 | 1 | TELEFONE / INTERNET | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1772 | 1 | 1 | CONSERV.EQUIPAMENTOS DIVERSOS | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1803 | 1 | 1 | DESCONTO REEMBOLSO | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 1821 | 1 | 1 | TRANSFERENCIAS | prefixo_fundo:1 | FUNDO_PROVÁVEL | baixa | alta |
| 19001 | 1 | 1 | CONDOMINOS EM ATRASO | mapa_contas_yaml | ATRASO_SALAO_FESTAS | alta | baixa |
| 19999 | 1 | 1 | COTAS RECEB.P/ANTECIPACAO | prefixo_fundo:19 | FUNDO_PROVÁVEL | baixa | alta |
| 2003 | 1 | 1 | BENFEITORIAS RECEITAS | prefixo_fundo:2 | FUNDO_PROVÁVEL | baixa | alta |

### 5.4 Padrões de histórico (não são códigos de conta)

Contagens de linhas nos 18 arquivos por padrão textual — somente contagens, nenhum histórico individual exibido:

| Padrão | Linhas | Interpretação |
|---|---:|---|
| `RB.` | 9.911 | referência de recibo/documento |
| `RC.UN` | 8.705 | identificação de unidade |
| `DECOB` | 1.087 | identificação de unidade em cobrança |
| `CAIXA LOCAL` | 76 | pendência de descrição (conta 1723) |
| `REPOSICAO` | 76 | histórico ambíguo; quase sempre caixa local |
| `APLICACAO` | 6 | possível movimentação interna |
| `REMESSA DE NUMERARIO` | 2 | caixa local / interna |
| `TRANSFERENCIA` | 2 | interna sugerida |
| `TRANSF.` | 2 | interna sugerida |

`RB.` e `RC.UN` são identificações de documento/unidade, **não** contas; não devem virar mapeamento de conta.

---

## 6. Proposta da aba CONTAS MAPEADAS

### 6.1 Objetivo e princípios

Área específica do aplicativo para administrar como o condomínio reconhece e apresenta as identificações vindas dos extratos. Válida para síndico e auditor autorizados, com autorização validada no banco e isolamento por condomínio.

Regras de ouro:

1. A identificação original nunca é substituída nem apagada.
2. Nome padronizado, apelidos e descrição original são armazenados separadamente.
3. Nome padronizado é usado apenas na apresentação e nos relatórios.
4. Nenhuma associação automática por semelhança textual sem confirmação humana.
5. Toda alteração gera trilha de auditoria.

### 6.2 Campos planejados

| Campo | Já existe? | Origem / proposta |
|---|---|---|
| Código original | Sim | `contas_origem.codigo` |
| Descrição original | Sim | `contas_origem.descricao_origem` |
| Apelidos cadastrados | Não | nova tabela de apelidos de conta |
| Nome padronizado | Não | nova coluna `nome_padronizado` em `contas_origem` |
| Instituição financeira | Não | nova coluna `instituicao_financeira` (texto, opcional) |
| Tipo de conta | Não | nova coluna `tipo_conta` (texto/enum, opcional) |
| Status do mapeamento | Parcial | `contas_origem.status` (+ `ativo`) |
| Data da última alteração | Parcial | `auditoria_tecnica.criado_em` / nova coluna `atualizado_em` |
| Responsável pela alteração | Sim | `auditoria_log.usuario_id` / `auditoria_tecnica.usuario_id` |

### 6.3 Operações

Criar mapeamento; editar mapeamento; renomear conta; adicionar apelido; remover apelido; associar nova identificação a conta existente; desativar mapeamento; consultar histórico; pesquisar por código, descrição ou apelido.

### 6.4 Exemplos atendidos

- `1723 - CAIXA LOCAL`, `1723 - CX LOCAL`, `1723 - CAIXINHA`, `1723 - DESPESAS LOCAIS` → uma conta padronizada **Caixa Local**, com todas as variações cadastradas como identificações/apelidos.
- `APLIC AUT BB` → apelido `Aplicação automática Banco do Brasil` → nome padronizado `Aplicação Financeira`.

### 6.5 Reconhecimento na importação

1. ler identificação original;
2. casamento exato por `(condominio_id, codigo, descricao_original)`;
3. casamento exato por apelido cadastrado (normalização de caixa/acento/espaço, sem fuzzy);
4. resolver conta padronizada;
5. mostrar na pré-visualização;
6. sinalizar identificação desconhecida;
7. exigir decisão humana se não houver correspondência segura.

---

## 7. Arquitetura de mapeamento e apelidos

### 7.1 Estruturas existentes avaliadas

| Estrutura | Uso atual | Adequação |
|---|---|---|
| `contas_origem` | catálogo código → fundo + rubrica, com `status`, `origem_sugestao`, `justificativa`, `decidido_por`, `decidido_em` | **Reutilizar como catálogo canônico**; evoluir com metadados de apresentação |
| `rubrica_aliases` | alias de rótulo → rubrica canônica, com `fonte`, `contexto`, `prioridade` | **Não reutilizar**: o conceito é rubrica, não conta; misturaria domínios |
| `fundos` | entidade contábil com `prefixo_conta`, `natureza` | manter separado; vincular via `contas_origem.fundo_id` |
| `rubricas` | taxonomia canônica | manter separado; vincular via `contas_origem.rubrica_id` |
| `staging_*` | área de conferência da importação | consumir o mapeamento, não armazenar apelidos |
| `auditoria_log` / `auditoria_tecnica` | trilha semântica e trilha técnica com `antes`, `depois`, `usuario_id`, `txid`, `rpc_nome` | **Reutilizar para histórico** |

`contas_origem` já possui trigger `trg_auditoria_tecnica` no remoto, então qualquer UPDATE na tabela já gera `antes/depois` automaticamente.

### 7.2 Arquitetura recomendada

**Evoluir `contas_origem`** (mesmo conceito, sem misturar com fundos/rubricas):

- `nome_padronizado text`
- `instituicao_financeira text`
- `tipo_conta text`
- `ativo boolean not null default true`
- `atualizado_em timestamptz`
- `atualizado_por uuid references perfis(id)`

Preservar `codigo` e `descricao_origem` **intactos**.

**Nova tabela `contas_origem_identificacao`** (somente no planejamento):

- `id uuid PK`
- `condominio_id uuid NOT NULL FK condominios`
- `conta_origem_id uuid NOT NULL FK contas_origem`
- `identificacao_original text NOT NULL` (ex.: `1723 - CX LOCAL`)
- `apelido text` (nome amigável do usuário)
- `ativo boolean default true`
- `criado_em`, `criado_por`
- `constraint uq_identificacao_unica unique (condominio_id, identificacao_original)`
- `constraint uq_identificacao_conta unique (condominio_id, conta_origem_id, identificacao_original)`
- índice em `(condominio_id, lower(identificacao_original)) where ativo`

A unicidade por `(condominio_id, identificacao_original)` impede o mesmo apelido em duas contas do mesmo condomínio.

**Views/RPCs:**

- `v_contas_mapeadas`: `security_barrier`, filtro de tenant, sem dados pessoais; expõe código, descrição original, nome padronizado, instituição, tipo, status e apelidos agregados.
- Funções `SECURITY DEFINER`: `fn_criar_mapeamento_conta`, `fn_atualizar_mapeamento_conta`, `fn_adicionar_apelido_conta`, `fn_remover_apelido_conta`, `fn_desativar_mapeamento_conta`, `fn_buscar_mapeamento_conta`.
- Cada função: `set search_path = public, pg_temp`, checagem de papel por condomínio, `revoke triplo` e `grant execute ... to authenticated`.
- Nenhum grant direto de escrita em tabela para `authenticated`.

**Regras de conflito:**

- mesmo apelido em duas contas → recusado pela constraint;
- mesmo código com descrições diferentes → várias identificações apontando para a mesma conta, mediante confirmação;
- conta renomeada no banco → `nome_padronizado` muda; `descricao_origem` não muda;
- apelido sem uso → desativar, nunca excluir (preserva histórico);
- identificação nova → fica pendente até decisão humana;
- descrições semelhantes → nunca associar automaticamente; exigir confirmação.

---

## 8. Modelo de permissões

| Operação | leitor | conselho | síndico | auditor |
|---|---|---|---|---|
| Consultar contas mapeadas (view) | sim | sim | sim | sim |
| Pesquisar por código/descrição/apelido | sim | sim | sim | sim |
| Criar/editar/renomear mapeamento | não | não | sim* | sim |
| Adicionar/remover apelido | não | não | sim* | sim |
| Desativar mapeamento | não | não | sim* | sim |
| Consultar histórico | não | não | sim* | sim |
| Gravar lançamentos (Etapa A) | não | não | não | sim |

\* Conforme requisito do usuário (“síndico ou auditor autorizado”). Hoje `contas_origem_escrita` é auditor-only; a implementação futura precisará ampliar **somente as funções de mapeamento** para síndico, mantendo a escrita financeira restrita a auditor. Isso exige decisão explícita (item de pendência).

Toda autorização deve ser validada no banco com `fn_e_membro(condominio_id, papel)`, nunca apenas no front. RLS FORCE e policies por `condominio_id` continuam obrigatórias nas tabelas novas.

---

## 9. Proposta de histórico de alterações

Reutilizar as duas trilhas já existentes:

- `auditoria_log` — evento semântico: `entidade = 'conta_origem'`, `entidade_id = id`, `acao` (`criar_mapeamento`, `renomear`, `adicionar_apelido`, `remover_apelido`, `desativar`), `antes`, `depois`, `usuario_id`, `criado_em`, `txid`.
- `auditoria_tecnica` — trigger automático em `contas_origem` e na tabela de identificação: `operacao`, `tabela`, `antes`, `depois`, `usuario_id`, `condominio_id`, `rpc_nome`, `txid`.

Assim o histórico conterá valor anterior, valor novo, operação, responsável, data/hora, condomínio e a RPC origem. **Nenhuma alteração de apelido modifica retroativamente o conteúdo original dos extratos já importados**: `lancamentos.historico`, `texto_origem` e `descricao_origem` permanecem imutáveis. O nome padronizado entra apenas na apresentação.

---

## 10. Auditoria SheetJS

| Item | Resultado |
|---|---|
| Versão oficial | `0.20.3` (tag `v0.20.3`, 18/07/2024) |
| Origem | Site oficial SheetJS: `https://cdn.sheetjs.com/xlsx-0.20.3/xlsx-0.20.3.tgz` |
| Tamanho | 2.409.319 bytes |
| SHA-256 calculado nesta auditoria | `8dc73fc3b00203e72d176e85b50938627c7b086e607c682e8d3c22c02bb99fe8` |
| Lockfile | recomendável fixar URL + integridade; `npm audit` não audita tarball externo |
| npm `xlsx` | `0.18.5`, último publish em 24/03/2022, `Apache-2.0`, integridade `sha512-dmg3LCjBPHZnQp5/F/+nnTa+miPJxUXB6vtk42YjBBKayDNagxGEeIdWApkYPOf3Z3pm3k62Knjzp7lMeTEtFQ==` |
| Vulnerabilidades | CVE-2023-30533 (Prototype Pollution, alta, `<0.19.3`); CVE-2024-22363 (ReDoS, alta, `<0.20.2`). Ambas corrigidas na 0.20.3. |
| Presença no projeto | `xlsx` não está em `front/package.json`, nem no `package-lock.json`, nem em `node_modules` |
| Vite/PWA | compatível; recomendado `await import('xlsx')` dentro da tela de importação para manter o bundle inicial leve |
| Android | risco de memória/CPU com planilhas grandes; mitigar com limite de 20 MB já existente, importação sob demanda e, se necessário, Web Worker |
| Segurança | processamento local; validar tipo/extensão/tamanho; nunca avaliar conteúdo como código; 0.20.3 corrige as CVEs conhecidas |
| Licença | Edição Community `Apache-2.0` (confirmado no pacote npm 0.18.5; a política pública da SheetJS mantém a mesma licença na edição comunitária). Limitação: o arquivo `LICENSE` do tag oficial exigiu autenticação para leitura direta. |

Recomendação: manter SheetJS oficial 0.20.3, com hash fixado e importação dinâmica. Não instalar o `xlsx` do npm.

---

## 11. Arquitetura recomendada (geral)

1. **Banco:** aplicar as duas migrations pendentes (com autorização específica); manter `fn_importar_extrato_web` como única autoridade de gravação; evoluir `contas_origem` e criar tabela de identificações/apelidos em migration própria.
2. **Front:** reaproveitar `SessaoContexto`, `api.js`, `PainelEnvioDocumentos`, componentes `ui/` e tokens. Acrescentar módulo “Contas Mapeadas” em `rotas.js`/`App.jsx` e a tela de conferência.
3. **Fluxo:** hash e consulta de duplicata → leitura local → conferência → confirmação → upload → registro → importação.
4. **Dados originais:** imutáveis em `lancamentos.historico`, `texto_origem` e `contas_origem.descricao_origem`; padronização apenas na apresentação.
5. **Auditoria:** `auditoria_log` + `auditoria_tecnica` para todas as operações de mapeamento.

---

## 12. Divisão da Etapa B (plano definitivo proposto)

### B.1 — Contrato de dados e arquitetura
- **Objetivo:** fechar contrato `p_resumo`/`p_linhas`, ordem do fluxo e limites de responsabilidade front/banco.
- **Arquivos:** `docs/IMPORTACAO.md`, novo `front/src/lib/importacaoExtrato.js`.
- **Dependências:** decisão sobre migrations pendentes.
- **Banco:** nenhuma alteração.
- **Riscos:** divergência de contrato.
- **Testes:** unitários de contrato.
- **Aceitação:** contrato validado contra a assinatura da RPC.

### B.2 — Aba Contas Mapeadas
- **Objetivo:** implementar consulta, criação, edição, apelidos, desativação e histórico.
- **Arquivos:** `rotas.js`, `App.jsx`, novo `front/src/features/contas/ContasMapeadas.jsx`, componentes `ui/`, nova migration de mapeamento.
- **Dependências:** B.1; decisão sobre permissão de síndico.
- **Banco:** evoluir `contas_origem`; criar `contas_origem_identificacao`; RPCs; RLS; revoke triplo.
- **Riscos:** ambiguidade de apelidos; misturar com fundos/rubricas.
- **Testes:** pgTAP de unicidade/RLS/papel; Vitest da tela; histórico.
- **Aceitação:** operações funcionando com isolamento e rastreabilidade, sem tocar em dados originais.

### B.3 — Seleção e leitura de XLS/XLSX
- **Objetivo:** ler arquivo no navegador com SheetJS oficial.
- **Arquivos:** `PainelEnvioDocumentos.jsx`, `envioDocumentos.js`, `package.json`, `package-lock.json`.
- **Dependências:** B.1; decisão de vendorização do tarball.
- **Banco:** nenhuma.
- **Riscos:** bundle, CVEs, memória em Android.
- **Testes:** fixtures sintéticos; import dinâmico.
- **Aceitação:** contagem de linhas e RESUMO extraídos de arquivo sintético.

### B.4 — Pré-visualização e validação
- **Objetivo:** conferência com linhas, totais, duplicatas, internas, 1723 e mapeamentos.
- **Arquivos:** novo componente de conferência, CSS, `Tabela`/`Badge`/`Estados`.
- **Dependências:** B.2 e B.3.
- **Banco:** nenhuma.
- **Riscos:** muitas linhas; mensagens ambíguas.
- **Testes:** renderização e estados de bloqueio.
- **Aceitação:** todos os campos exigidos visíveis; gravação bloqueada quando há erro.

### B.5 — Integração com Supabase
- **Objetivo:** chamar as três RPCs na ordem aprovada.
- **Arquivos:** `api.js`, painel, conferência.
- **Dependências:** migrations aplicadas no remoto.
- **Banco:** nenhuma nova alteração.
- **Riscos:** RPC ausente no remoto; erro cru.
- **Testes:** mocks + integração local.
- **Aceitação:** retorno JSON interpretado; erro traduzido.

### B.6 — Confirmação e processamento
- **Objetivo:** upload e gravação somente após clique explícito.
- **Arquivos:** painel, `uploadObjeto.js`, conferência.
- **Dependências:** B.5.
- **Banco:** nenhuma.
- **Riscos:** upload sem gravação; duplo clique.
- **Testes:** fluxo feliz, duplicata, falha isolada.
- **Aceitação:** transação revertida em caso de recusa.

### B.7 — Relatórios e histórico
- **Objetivo:** mostrar contadores e histórico de importações e de mapeamentos.
- **Arquivos:** Dashboard, Pendências, `v_importacao_resumo`, tela de contas mapeadas.
- **Dependências:** B.6.
- **Banco:** nenhuma nova alteração.
- **Riscos:** histórico vazio no remoto.
- **Testes:** estados vazios e preenchidos.
- **Aceitação:** resumo e trilha consultáveis.

### B.8 — Testes de segurança, isolamento e idempotência
- **Objetivo:** validar papel, tenant, duplicidade, sobreposição e drift.
- **Arquivos:** `supabase/tests/`, `front/tests/`, `run_tests.ps1`.
- **Dependências:** B.1–B.7.
- **Banco:** apenas testes locais.
- **Riscos:** regressão das 632 verificações.
- **Testes:** pgTAP + Vitest + runner + drift + e2e local.
- **Aceitação:** bateria completa passando.

A aba Contas Mapeadas **não** foi deixada para melhoria futura: ela é a subfase B.2, imediatamente após o contrato.

---

## 13. Riscos e dependências

| Risco/dependência | Impacto | Proteção/decisão |
|---|---|---|
| Migrations pendentes no remoto | Alto | autorizar aplicação das duas, em ordem |
| Grant de `app_owner` ausente | Alto | resolvido pela própria Etapa A |
| 55 códigos sem evidência | Alto | decisão humana na aba Contas Mapeadas; nada automático |
| Síndico ganhar escrita de mapeamento | Médio | decisão explícita; manter escrita financeira só com auditor |
| Apelido duplicado entre contas | Médio | constraint única por condomínio |
| Nome padronizado sobrescrever original | Alto | colunas separadas; auditoria; nunca alterar `historico` |
| SheetJS em Android | Médio | import dinâmico, limite 20 MB, Web Worker se necessário |
| CHECK antigo de `aplicacao_btg` | Médio | aplicar `20261118120000` |
| Remoto sem dados financeiros | Médio | planejar primeiro import como marco; sem misturar com testes locais |

---

## 14. Pendências que exigem decisão do responsável

1. Autorizar a aplicação das migrations `20261118120000` e `20261121130000` no remoto (com os grants inclusos).
2. Decidir se o síndico terá permissão de escrita no mapeamento de contas (recomendação: sim para mapeamento, não para lançamentos).
3. Aprovar a criação da tabela `contas_origem_identificacao` e das colunas de metadados em `contas_origem`.
4. Definir quem valida os 55 códigos de baixa confiança e em que momento (antes da primeira importação real ou na conferência).
5. Aprovar o tarball oficial SheetJS 0.20.3 com o SHA-256 acima e a estratégia de lockfile.
6. Confirmar que a leitura de PDF continua fora desta fatia.

---

## 15. Parecer final

**APROVADO COM RESSALVAS.**

A infraestrutura necessária existe, o modelo de isolamento é sólido e a aba Contas Mapeadas pode ser construída sem misturar conceitos, reaproveitando `contas_origem`, `rubrica_aliases` como referência de padrão (não como tabela) e as trilhas de auditoria existentes. As ressalvas são operacionais e de governança: migrations pendentes, grant ausente, 55 códigos sem evidência e a decisão sobre o papel do síndico.

Nenhuma operação proibida foi executada. Aguardando autorização explícita para o próximo passo.

---

*Relatório gerado em 21/11/2026. Nenhuma migration aplicada, nenhum dado alterado, nenhum commit ou push realizado.*
