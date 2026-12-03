# RELATÓRIO — ETAPA B.2A: MODELO SQL DE CONTAS MAPEADAS

Data: 21/11/2026  
Escopo executado: **auditoria inicial da B.2** e **subetapa B.2A** (modelo SQL e migrations). Não foram executadas as subetapas B.2B (RPCs/RLS/auditoria), B.2C (interface), B.2D (integração) nem B.2E (testes finais).

**Classificação: APROVADO COM RESSALVAS.**

---

## 1. Auditoria inicial

### 1.1 Estado do repositório

- Branch: `main`.
- HEAD: `1ef06fc5dcb77c79114264ecea70401450d48f14` (`feat(db): add fn_importar_extrato_web for browser statement import`).
- Antes da B.2A, `git status --porcelain` continha apenas documentos das fases anteriores: diário modificado e os relatórios 15.37, 15.38, 15.39 e o handoff não rastreado. Nenhuma alteração de código ou migration pendente podia ser sobrescrita.
- Não houve commit nem push.

### 1.2 Dependências de Docker — o que foi removido e o que restou

| Local | Situação constatada |
|---|---|
| `G:\Anperez_Condominios\iniciar-local.bat` (ambiente do usuário) | **Sem Docker**: cabeçalho declara “Sem Docker, sem supabase start” (L8-L10); usa `front\.env.local` apontando para o Supabase remoto e apenas `npm run dev` (L100) + abertura do navegador (L97). É a decisão a preservar. |
| Worktree `fase13_1_sanitizacao\iniciar-local.bat` | **Ainda contém o caminho antigo com Docker** (`docker info`, inicialização do Docker Desktop). Não foi alterado nesta subetapa — melhoria fora do escopo B.2A. Divergência registrada. |
| `front/package.json` | Não há script que inicie Docker. `test` = `vitest run`; `dev` = Vite. Nenhuma dependência de leitor de planilha/PDF. |
| `supabase/tests/run_tests.ps1` | **Ainda depende de Docker**: `docker exec` (L73), `docker cp` (L101), fixtures copiadas (L269-273) e nome de container configurável por `SUPABASE_DB_CONTAINER` (L18). O runner já aceita variável de ambiente — isso facilita CI. |
| `supabase test db` | Não substitui o runner: executa arquivos que dependem de fixtures copiadas e de `track_functions = 'all'`. Já foi verificado na Fase 15.36. |
| `.github/workflows/publicar.yml` | Único workflow. Faz apenas build/publigação do front; **não executa testes de banco**. |

### 1.3 Alternativa para testes de banco sem Docker no computador do usuário

- GitHub Actions em `ubuntu-latest` fornece Docker no runner. É tecnicamente possível: `supabase start` → definir `SUPABASE_DB_CONTAINER` → executar o runner canônico. Isso mantém os testes reais de RLS/permissões sem exigir Docker na máquina do usuário.
- Essa alteração de CI **não foi feita agora** (fora de B.2A). Fica registrada como pendente para B.2E ou workflow específico.
- Nenhum teste de segurança foi removido para eliminar Docker.
- Nesta B.2A, o Docker local já em execução foi usado **apenas de forma opcional** para validar a migration; não foi reintroduzido como dependência obrigatória do desenvolvimento cotidiano.

### 1.4 Vocabulário controlado de `tipo_conta`

Inspecionado o que já existe:

- `natureza_fundo` (`20261111000100:106-110`): `principal`, `fundo`, `aplicacao_financeira`.
- `config_documentos_esperados.tipo`: `extrato`, `balancete`, `despesas_locais`, `extrato_aplicacao`.
- Layouts existentes: `extrato_v3`, `caixa_local_v1`, `extrato_aplicacao_v1`.
- Modelos do importador: conta corrente, conta de investimento e caixa local são conceitos recorrentes.

Proposta adotada nesta migration (enum `public.tipo_conta_origem`):

| Valor | Origem do conceito |
|---|---|
| `conta_corrente` | extrato principal da administradora |
| `aplicacao_financeira` | vocabulário já oficial em `natureza_fundo` e `aplicacao_financeira_competencia` |
| `caixa_local` | layout `caixa_local_v1` e conta `1723` |
| `nao_identificado` | valor padrão, quando o responsável ainda não classificou |

Não foram criadas categorias arbitrárias. A proposta fica sujeita à avaliação do responsável.

---

## 2. Arquivos alterados ou criados

```
?? supabase/migrations/20261121140000_contas_mapeadas_modelo.sql   ← criado na B.2A
 M docs/DIARIO_DE_BORDO.md                                       ← atualizado
?? docs/RELATORIO_ETAPA_B2A_MODELO_SQL.md                         ← este relatório
```

Estado herdado, não alterado nesta subetapa:

```
?? docs/RELATORIO_FASE15_37_DIAGNOSTICO_ETAPA_B.md
?? docs/RELATORIO_FASE15_38_ETAPA_B0_PREPARACAO.md
?? docs/RELATORIO_FASE15_39_ETAPA_B1_CONTRATO_ARQUITETURA.md
?? docs/RELATORIO_HANDOFF_CLAUDE_SEMANA_15.md
```

Nenhum arquivo do frontend foi modificado. Nenhuma migration existente foi editada. Nenhuma alteração remota.

---

## 3. Decisões técnicas aplicadas

1. **Enums idempotentes** criados com `do $$ ... if not exists ... $$`: `tipo_conta_origem` e `status_identificacao_conta`.
2. **Normalização determinística**: `fn_normalizar_identificacao_importacao(text)`, `IMMUTABLE`, com `translate` (não existe `unaccent` local nem remoto), `upper`, colapso de espaços e `btrim`. Uso exclusivo em `chave_identificacao` e comparação; nunca grava sobre dados originais.
3. **`contas_origem` evoluída** com `nome_padronizado` (`NOT NULL` após backfill), `instituicao_financeira`, `tipo_conta` (enum, default `nao_identificado`), `ativo`, `atualizado_em`, `atualizado_por`, além dos índices `ix_contas_origem_ativo` e `ix_contas_origem_nome`.
4. **Fallback de nome padronizado**: trigger `BEFORE INSERT` preenche `nome_padronizado` com `descricao_origem` quando vazio. Detectado durante o teste: sem ele, INSERT direto falhava com `not-null constraint`. As RPCs futuras também farão o fallback.
5. **Proteção dos originais**: trigger `BEFORE UPDATE` recusa qualquer mudança em `codigo` ou `descricao_origem` (erro `22023` em português).
6. **Nova tabela** `contas_origem_identificacao` com `chave_identificacao` gerada, `status`, sugestão, frequência, última competência e metadados de criação/alteração/desativação.
7. **Unicidade**: `uq_identificacao_chave (condominio_id, chave_identificacao)`. Como a chave é única por condomínio — inclusive entre registros inativos — a reativação precisará validar conflitos antes de concluir (B.2B).
8. **Checks de coerência**: identificação `ativa` exige `conta_origem_id`; identificação `pendente` exige `conta_origem_id` nulo.
9. **RLS**: `enable` + `force` na tabela nova, `revoke triplo`, policy de leitura por `fn_acessa_condominio(condominio_id)`, nenhuma policy/grant de escrita direta.
10. **Auditoria**: nenhuma estrutura redundante criada. A extensão de `fn_auditoria_tecnica` para a tabela nova fica para B.2B, junto com as RPCs.
11. **`fn_importar_extrato_web` não foi alterada**. Nenhuma dependência técnica incontornável apareceu nesta subetapa.

---

## 4. Testes realizados

- Aplicação da migration no Docker local: **OK**.
- Reaplicação da mesma migration (idempotência): **OK** — apenas NOTICEs de objetos existentes.
- Teste sintético em transação com `ROLLBACK` (nenhum dado persistido):
  - INSERT em `contas_origem` sem `nome_padronizado`: preenchido automaticamente pela trigger → **OK**.
  - INSERT em `contas_origem_identificacao` com `'99998 - CX LOCAL  TESTE'`: chave gerada `'99998 - CX LOCAL TESTE'` (espaço colapsado) → **OK**.
  - INSERT duplicado com variação de espaçamento: recusado por `uq_identificacao_chave` → **OK**.
  - UPDATE em `descricao_origem`: recusado pela trigger de guarda → **OK**.
  - Verificação final: `count(*) where codigo='99998'` = 0 → rollback confirmado.
- `python supabase/tests/audita_migrations.py`: 51 migrations, 133 objetos, todos com REVOKE explícito → **OK**.
- `python supabase/tools/varre_encoding.py`: 214 arquivos, UTF-8 válido, sem BOM/mojibake → **OK**.

Não foram executados: pgTAP, runner canônico, Vitest, lint, build — pertencem a subetapas posteriores.

---

## 5. Testes pendentes

- pgTAP real de RLS/permissões, unicidade, desativação/reativação, proteção de originais e auditoria (B.2B/B.2E).
- Testes de integração das RPCs com fixtures sintéticas (B.2B).
- Testes de interface e responsividade (B.2C/D).
- Bateria completa e drift de grants (B.2E).
- Execução dos testes de banco no GitHub Actions sem Docker na máquina do usuário (B.2E).

---

## 6. Problemas encontrados

1. `nome_padronizado NOT NULL` sem fallback impedia INSERT direto — corrigido com trigger de preenchimento.
2. Worktree ainda possui `iniciar-local.bat` com Docker, enquanto o ambiente do usuário já usa a versão sem Docker — divergência registrada, fora do escopo B.2A.
3. Runner de banco ainda exige Docker local — alternativa via GitHub Actions documentada, sem remoção de testes.

---

## 7. Estado do banco

- **Local (Docker opcional):** migration aplicada e validada; nenhum dado persistido pelos testes sintéticos.
- **Remoto:** nenhuma operação de escrita, nenhuma migration aplicada, nenhum grant alterado, nenhum dado consultado com valor sensível nesta subetapa.

---

## 8. Riscos identificados

| Risco | Impacto | Mitigação / subetapa |
|---|---|---|
| Reativação conflitante de identificação | Alto | validação de conflito nas RPCs (B.2B) |
| `tipo_conta` proposto sem avaliação final | Médio | apresentado neste relatório; ajustar antes de B.2B se necessário |
| Trigger de `fn_auditoria_tecnica` ainda não cobre a tabela nova | Médio | extensão do whitelist em B.2B |
| CI sem testes de banco | Médio | workflow isolado em B.2E |
| Divergência do `iniciar-local.bat` do worktree | Baixo | decisão separada; não reintroduzir Docker no dia a dia |

---

## 9. Critério de conclusão da B.2A

Modelo SQL criado, aplicado localmente com sucesso, idempotente, com auditoria estática e encoding aprovados, sem RPCs/interface integrados e sem alteração remota. **Concluído com ressalvas** pelos pontos de CI e de avaliação do vocabulário.

Aguardando avaliação antes de iniciar B.2B (RPCs, segurança, RLS e auditoria).

---

*Relatório gerado em 21/11/2026. Nenhum commit, push, `db push`, `db reset` ou escrita remota executado.*
