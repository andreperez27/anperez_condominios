# PLANO DE IMPLEMENTAÇÃO — E5.4 P1: VÍNCULO DOCUMENTO-LANÇAMENTO (NÃO EXECUTADO)

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.4 P1 — Planejamento  
**Data:** 23/11/2026  

---

## 1. Objetivo do plano

Descrever, em etapas pequenas e verificáveis, como implementar a tabela `documento_lancamento` e as RPCs associadas — **somente após autorização expressa**. Nenhuma etapa foi executada nesta fase.

---

## 2. Pré-condições (antes de qualquer escrita)

1. Autorização expressa do usuário para a P1.
2. Backup lógico do remoto (procedimento do Gate A, já documentado).
3. Conferência do working tree: 135 entradas preexistentes preservadas; nenhuma alteração descartada.
4. Conferência de que as migrations atuais (50) estão aplicadas e o drift de grants está limpo.
5. **Decisão já tomada:** FK composta `(id, condominio_id)` nas tabelas pai + validação na RPC como defesa em profundidade (ressalva 2 resolvida). Ainda registrar na migration o tratamento de `on delete cascade` × `restrict` para excluir/substituir documentos (ressalva 3 — decisão a registrar quando autorizada).
6. **Correção registrada:** `documentos.lancamento_id` NÃO tem UNIQUE (ressalva 1) — a tabela N:N justifica-se por rastreabilidade/cardinalidade, não por unicidade.

---

## 3. Etapas

### Etapa 1 — Migration da tabela
- `create table if not exists public.documento_lancamento` (modelo da especificação).
- UNIQUE `(documento_id, lancamento_id)`.
- Índices: `(condominio_id, status)`, `(lancamento_id) where CONFIRMADO`, `(documento_id) where CONFIRMADO`.
- RLS `enable` + `force`, `revoke` triplo, policy de leitura por papel nominal.
- Idempotente: `drop policy if exists` antes de `create policy`.
- **Verificação:** reaplicar a migration sem alterar estado; `supabase test db` (drift de grants) limpo.

### Etapa 2 — Segurança de tenant
- FKs compostas (se decisão 1.2) **ou** validação explícita nas RPCs.
- **Verificação:** teste T8 (vínculo entre condomínios bloqueado com 42501).

### Etapa 3 — RPCs de consulta
- `fn_documentos_do_lancamento`, `fn_lancamentos_do_documento`, `fn_documentos_sem_lancamento`.
- Colunas explícitas; filtro de tenant; `revoke` triplo + grant a `authenticated`.
- **Verificação:** leitor do condomínio A não vê dados do B (vazio/42501 conforme papel).

### Etapa 4 — RPCs de escrita
- `fn_vincular_documento`, `fn_confirmar_vinculo`, `fn_rejeitar_vinculo` / `fn_desvincular`.
- `SECURITY DEFINER`, owner `app_owner`, `set search_path`, papel por condomínio, sem SQL dinâmico, `set_config('app.rpc_nome', ...)`.
- **Verificação:** auditor vincula/confirma/rejeita; leitor recebe 42501; todas as escritas geram `auditoria_tecnica`.

### Etapa 5 — Auditoria
- Estender lista positiva de campos em `fn_auditoria_tecnica()` para a tabela nova.
- **Verificação:** antes/depois registrados em `status`, `confirmado_por`, `confirmado_em`.

### Etapa 6 — Testes pgTAP
- 10 cenários de aceite da especificação (seção 4).
- Incluir: T1-T10 do enunciado, isolamento, grants, idempotência, rejeição sem DELETE.
- **Verificação:** bateria completa verde; drift de grants sem novas entradas.

### Etapa 7 — Integração frontend (fase separada — NÃO ampliar a P1)
- Coluna "Documentação" no **Extrato Consolidado** (não é reprodução do extrato bancário): data, histórico original, conta bancária, código/descrição da conta, débito/crédito, valor, saldo, classificação original da administradora (preservada), classificação analítica do aplicativo, documentos vinculados, evidências, alertas.
- Botões VISUALIZAR (URL assinada via `fn_gerar_url_anexo`), ANEXAR (reusa `PainelEnvioDocumentos`), indicador de vínculos SUGERIDOS.
- Destaques visuais com legenda consistente (sem sugerir erro confirmado quando há apenas suspeita); acessibilidade e leitura móvel.
- Relatório de não conformidades com situações: POSSÍVEL NÃO CONFORMIDADE · EM ANÁLISE · NÃO CONFIRMADA · CONFIRMADA · REGULARIZADA PELA ADMINISTRADORA · RECLASSIFICAÇÃO IDENTIFICADA.
- **Não implementar nesta P1** — a P1 entrega apenas o núcleo de dados; a interface, o relatório e a análise de estornos/relançamentos são fases separadas, a propor após avaliação de impactos (seção 8 da complementação).

---

## 4. Riscos e mitigações

| Risco | Mitigação |
|-------|-----------|
| ALTER em tabelas pai (FK composta) | Decisão explícita na Etapa 2; alternativa sem ALTER documentada |
| Vínculo cross-tenant | FK composta + validação na RPC + testes T8/T9 |
| Exclusão de documento apagando histórico | UPDATE para REJEITADO em vez de DELETE; auditoria |
| Ampliação indevida de Storage | Nenhuma alteração de policies na P1 |
| Duplicação de arquivo | UNIQUE + reutilização do mesmo objeto (hash no nome) |
| Working tree com 135 entradas | Conferência antes/depois; nenhum `git clean/reset/checkout` |

---

## 5. Critérios de conclusão da P1

1. Migration aplicada e idempotente (incluindo UNIQUE compostas nas tabelas pai).
2. RLS/force/revoke triplo e policies presentes.
3. RPCs com revoke triplo e papel por condomínio.
4. 10 cenários de aceite passando (incluindo T8 cross-tenant via FK composta).
5. Drift de grants limpo.
6. Integridade no banco confirmada (FKs compostas, CHECKs, UNIQUE, auditoria).
7. Nenhuma alteração em Storage, importador, classificações ou decisões humanas.
8. DEC-07 e todas as decisões permanecem pendentes.
9. Extrato/relatório de não conformidades **não** implementados nesta P1 (fase separada).

## 5.1 Fases posteriores recomendadas (fora da P1)

| Fase | Escopo |
|------|--------|
| P2 | Interface da coluna Documentação no Extrato Consolidado + destaque visual/legenda |
| P3 | Relatório de não conformidades (6 situações) e análise de estornos/relançamentos como hipóteses fundamentadas |
| P4 | Integração das evidências documentais com a classificação analítica (sem substituir a original) |

Cada fase exige autorização própria e avaliação de impacto — **nenhuma foi iniciada**.

---

## 6. Confirmação

Plano produzido sem implementação. **Aguardando autorização expressa para executar a P1.**
