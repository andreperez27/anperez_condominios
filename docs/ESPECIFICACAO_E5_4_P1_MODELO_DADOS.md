# ESPECIFICAÇÃO — MODELO DE DADOS DO VÍNCULO DOCUMENTO-LANÇAMENTO (E5.4 P1)

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.4 P1 — Planejamento (NÃO IMPLEMENTADO)  
**Data:** 23/11/2026  

---

## 1. Tabela proposta: `public.documento_lancamento`

Tabela **complementar** — não substitui `documentos.lancamento_id` (que permanece para compatibilidade histórica), mas passa a ser a forma canônica de vínculo N:N.

```sql
-- ESPECIFICACAO (NAO EXECUTADA)
create table if not exists public.documento_lancamento (
    id                    uuid primary key default gen_random_uuid(),
    condominio_id         uuid not null references public.condominios(id) on delete cascade,

    documento_id          uuid not null references public.documentos(id) on delete cascade,
    lancamento_id         uuid not null references public.lancamentos(id) on delete cascade,

    origem_vinculo        text not null
        check (origem_vinculo in ('automatico', 'manual')),
    status                text not null
        check (status in ('SUGERIDO', 'CONFIRMADO', 'REJEITADO'))
        default 'SUGERIDO',

    confianca             numeric(4,3),        -- quando sugerido pelo reconhecedor
    evidencia             text,                 -- ex.: 'historico:NF00244/25', linha do extrato

    confirmado_por        uuid references public.perfis(id),
    confirmado_em         timestamptz,
    criado_por            uuid references public.perfis(id),
    criado_em             timestamptz not null default now(),

    constraint documento_lancamento_unico unique (documento_id, lancamento_id)
);
```

### 1.1 Decisões de modelo

| Decisão | Escolha | Justificativa |
|---------|---------|---------------|
| `condominio_id` explícito | **Sim** | Padrão arquitetural do projeto: toda tabela de negócio tem `condominio_id` com RLS. Permite FK composta (seção 1.2) |
| UNIQUE | `(documento_id, lancamento_id)` | Impede duplicar o mesmo vínculo; permite reutilizar o mesmo documento em vários lançamentos e vice-versa |
| Estados | SUGERIDO / CONFIRMADO / REJEITADO | Alinha com `anexos.status` (sugerido/vinculado/rejeitado) |
| Desfazer vínculo | UPDATE para `REJEITADO` (não DELETE) | Preserva histórico; a auditoria registra antes/depois |
| `origem_vinculo` | automático / manual | Distingue sugestão do reconhecedor de decisão humana |
| `confianca` / `evidencia` | Opcionais | Rastreabilidade da sugestão automática (camada 3/4 do reconhecedor) |

### 1.2 Estratégia DEFINITIVA de proteção contra vínculos entre condomínios (ressalva 2)

A FK simples **não impede** vincular documento do condomínio A a lançamento do condomínio B. **Decisão definitiva: FKs compostas**, com precedente já existente no projeto (`fontes_importacao → config_documentos_esperados (condominio_id, tipo)`, migration 20261115010200):

```sql
-- ESPECIFICACAO (NAO EXECUTADA)
-- 1) UNIQUE compostas nas tabelas pai (pre-condicao para FK composta):
alter table public.documentos
    add constraint documentos_id_condominio_unico unique (id, condominio_id);
alter table public.lancamentos
    add constraint lancamentos_id_condominio_unico unique (id, condominio_id);

-- 2) FKs compostas na tabela nova (substituem as FKs simples do modelo acima):
foreign key (documento_id, condominio_id)
    references public.documentos(id, condominio_id) on delete cascade,
foreign key (lancamento_id, condominio_id)
    references public.lancamentos(id, condominio_id) on delete cascade
```

**Por que FK composta e não apenas validação na RPC:** a integridade passa a ser garantida **pelo próprio banco** (ressalva 3), mesmo que uma escrita direta tente bypassar a RPC —虽然 RLS force impeça acesso direto de `authenticated`, um futuro role privilegiado ou uma migration podereria inserir dados inconsistentes. A validação na RPC permanece como **defesa em profundidade** (mensagem 42501 clara), não como única barreira.

**Nota de implementação:** as UNIQUE compostas nas tabelas pai são aditivas e idempotentes (`add constraint if not exists` não existe no Postgres para constraint — usar `do $$ ... exception when duplicate_object` ou verificar `pg_constraint`). Nenhuma linha existente é afetada porque `id` já é PK (logo `(id, condominio_id)` é unicamente determinado).

### 1.3 Índices

```sql
-- ESPECIFICACAO (NAO EXECUTADA)
create index if not exists ix_doc_lanc_condominio_status
    on public.documento_lancamento (condominio_id, status);
create index if not exists ix_doc_lanc_lancamento
    on public.documento_lancamento (lancamento_id) where status = 'CONFIRMADO';
create index if not exists ix_doc_lanc_documento
    on public.documento_lancamento (documento_id) where status = 'CONFIRMADO';
```

### 1.4 RLS e grants (padrão obrigatório do projeto)

```sql
-- ESPECIFICACAO (NAO EXECUTADA)
alter table public.documento_lancamento enable row level security;
alter table public.documento_lancamento force  row level security;
revoke all on table public.documento_lancamento from public, anon, authenticated;

-- leitura: papel nominal do proprio condominio
create policy documento_lancamento_leitura on public.documento_lancamento
    for select to authenticated
    using (public.fn_e_membro(condominio_id, 'auditor')
        or public.fn_e_membro(condominio_id, 'sindico')
        or public.fn_e_membro(condominio_id, 'conselho_fiscal'));

-- escrita: somente auditor do proprio condominio (via RPC SECURITY DEFINER)
```

Todas as RPCs novas: `SECURITY DEFINER`, `set search_path = public, pg_temp`, owner `app_owner`, `revoke` triplo + `grant execute to authenticated`, validação de papel **por condomínio**, sem SQL dinâmico.

### 1.5 Histórico de alterações

Reutilizar `auditoria_tecnica` (trigger genérico, `jsonb` antes/depois, `txid`, `origem = 'rpc'` via `set_config('app.rpc_nome', ...)`). A lista positiva de campos da função deve ser estendida com: `status`, `confirmado_por`, `confirmado_em`, `origem_vinculo`, `evidencia`.

---

## 2. RPCs propostas

| RPC | Finalidade | Validação |
|-----|------------|-----------|
| `fn_vincular_documento(p_condominio_id, p_documento_id, p_lancamento_id, p_origem, p_evidencia)` | Cria vínculo SUGERIDO (automático) ou CONFIRMADO (manual) | papel auditor; mesmo condomínio nas 3 tabelas; `on conflict` → atualiza |
| `fn_confirmar_vinculo(p_condominio_id, p_vinculo_id)` | SUGERIDO → CONFIRMADO, preenche confirmado_por/em | auditor |
| `fn_rejeitar_vinculo(p_condominio_id, p_vinculo_id)` | SUGERIDO/CONFIRMADO → REJEITADO (não apaga) | auditor; grava auditoria |
| `fn_desvincular(p_condominio_id, p_vinculo_id)` | Alias de rejeitar com rastreabilidade | auditor |
| `fn_documentos_do_lancamento(p_condominio_id, p_lancamento_id)` | Lista documentos do lançamento | papel nominal; filtro de tenant |
| `fn_lancamentos_do_documento(p_condominio_id, p_documento_id)` | Lista lançamentos do documento | papel nominal; filtro de tenant |
| `fn_documentos_sem_lancamento(p_condominio_id)` | Documentos órfãos (nenhum vínculo ativo) | auditor |

Todas retornam `jsonb` ou `setof` com colunas explícitas, sem `select=*`.

---

## 3. Regras funcionais (seção 4 do enunciado) — cobertura

| # | Regra | Como a estrutura atende |
|---|-------|-------------------------|
| 1 | Consultar documentos de uma movimentação | `fn_documentos_do_lancamento` (índice `ix_doc_lanc_lancamento`) |
| 2 | Consultar movimentações de um documento | `fn_lancamentos_do_documento` (índice `ix_doc_lanc_documento`) |
| 3 | Visualizar documentos anexados | URL assinada via `fn_gerar_url_anexo` (policies inalteradas) |
| 4 | Vincular manualmente | `fn_vincular_documento` com `origem='manual'` → CONFIRMADO |
| 5 | Sugerir vínculos automáticos | `origem='automatico'` → SUGERIDO, com `confianca`/`evidencia` |
| 6 | Rejeitar sugestões | `fn_rejeitar_vinculo` → status REJEITADO |
| 7 | Desfazer com rastreabilidade | UPDATE para REJEITADO + `auditoria_tecnica` |
| 8 | Documentos sem movimentação | `fn_documentos_sem_lancamento` |
| 9 | Impedir vínculo entre condomínios | FK composta (ou validação explícita na RPC) |
| 10 | Reutilizar documento sem duplicar | UNIQUE (documento_id, lancamento_id); arquivo é o mesmo objeto no Storage |

---

## 4. Critérios de aceite — como serão demonstrados (seção 8)

| Cenário | Demonstração prevista (testes futuros) |
|---------|----------------------------------------|
| 1. NF vinculada a 1 movimentação | INSERT → 1 linha CONFIRMADO; consulta retorna 1 |
| 2. NF vinculada a várias | Mesmo `documento_id`, vários `lancamento_id` → várias linhas, arquivo único |
| 3. Vários documentos em 1 movimentação | Vários `documento_id`, mesmo `lancamento_id` → várias linhas |
| 4. Documento sem movimentação | `fn_documentos_sem_lancamento` retorna o documento |
| 5. Sugestão não confirmada | linha SUGERIDO com `confianca`/`evidencia` |
| 6. Rejeição | status REJEITADO; consulta de confirmados não retorna |
| 7. Desvinculação com histórico | UPDATE → REJEITADO; `auditoria_tecnica` tem antes/depois |
| 8. Vínculo entre condomínios | RPC retorna 42501 antes do INSERT |
| 9. Usuário sem permissão | leitor não executa RPC (42501); Storage inalterado |
| 10. Reutilização sem duplicação | mesmo hash/caminho; UNIQUE evita duplicar vínculo |

---

## 5. Impacto na arquitetura

- **Nenhuma alteração** em `documentos`, `anexos`, `lancamentos`, `fontes_importacao` além das FKs compostas opcionais de segurança (seção 1.2).
- **Nenhuma alteração** em Storage/policies.
- **Nenhuma alteração** no importador ou classificações.
- Tabela nova + 7 RPCs + extensão da lista positiva de `fn_auditoria_tecnica`.
- Frontend: coluna "Documentação" no Extrato Analítico com botões VISUALIZAR/ANEXAR e indicador de sugestões (implementação futura, não nesta fase).

---

## 6. Integridade das novas relações no próprio banco (ressalva 3)

| Mecanismo | Garantia |
|-----------|----------|
| PK `id` | Identificação única do vínculo |
| `UNIQUE (documento_id, lancamento_id)` | Não duplica o mesmo par; permite reutilizar documento em vários lançamentos e vice-versa |
| FK composta `(documento_id, condominio_id)` | Impede documento de outro condomínio; `on delete cascade` |
| FK composta `(lancamento_id, condominio_id)` | Impede lançamento de outro condomínio; `on delete cascade` |
| CHECK em `origem_vinculo`, `status` | Somente valores do domínio (automatico/manual; SUGERIDO/CONFIRMADO/REJEITADO) |
| `condominio_id not null` | Todo vínculo pertence a um condomínio |
| `confirmado_por` / `confirmado_em` | Rastreabilidade da decisão (preenchidos somente ao CONFIRMADO) |
| `enable` + `force` RLS | Filtro de tenant mesmo para owner com BYPASSRLS |
| `fn_auditoria_tecnica()` | Toda escrita gera antes/depois + txid |
| Validação na RPC | Defesa em profundidade (42501 antes do INSERT) |

**Exclusão/substituição de documentos:** com `on delete cascade`, excluir um documento remove seus vínculos — mas a `auditoria_tecnica` preserva o registro do que existia (jsonb `antes`). Alternativa a avaliar na implementação: `on delete restrict` + status `REJEITADO` para manter o vínculo histórico visível. Decisão a registrar quando a P1 for autorizada.

## 7. Integração com o Extrato Consolidado (complementação E5.4 P1)

A tabela `documento_lancamento` é a fonte da coluna "Documentos vinculados" do Extrato Consolidado. Cada vínculo CONFIRMADO habilita **VISUALIZAR DOCUMENTO** (URL assinada via `fn_gerar_url_anexo`); a ausência habilita **ANEXAR DOCUMENTO**; vínculos SUGERIDOS exibem indicador de pendência de confirmação.

O Extrato mantém **separados**: classificação original da administradora (preservada), classificação analítica do aplicativo (reconhecedor multicamadas), resultado da auditoria (decisão humana), evidências e alertas de não conformidade. A interface é **fase separada** — a P1 não a implementa.

As mesmas evidências documentais fundamentam a identificação de documentos **e** a análise de não conformidade (estornos/relançamentos), sempre como **hipótese fundamentada**, sem associação definitiva por coincidência de valores.

## 8. Confirmação

Especificação produzida sem nenhuma implementação. Nenhuma migration, SQL, escrita em banco, alteração de Storage, carga, commit ou deploy foi realizado.
