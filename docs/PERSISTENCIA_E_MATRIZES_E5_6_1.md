# PERSISTÊNCIA, MATRIZ DE CORRESPONDÊNCIA E MATRIZ DE ESTADOS — E5.6.1/P2

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.6.1 — Especificação (NÃO IMPLEMENTADO)  
**Data:** 23/11/2026  

---

## 1. Prosta de persistência — `referencia_documento`

(Estrutura detalhada em `ESPECIFICACAO_ARQUITETURAL_TS_E5_6_1.md`, seção 6.)

| Campo | Finalidade |
|-------|------------|
| `condominio_id`, `lancamento_id` | Escopo e origem (FKs compostas, RESTRICT) |
| `texto_origem`, `posicao_historico` | Rastreabilidade integral do trecho extraído |
| `referencia_normalizada`, `numero`, `serie`, `exercicio`, `tipo_documental` | Identificação estruturada |
| `estado` | Um dos 8 estados do reconhecimento |
| `documentos_candidatos` (jsonb) | IDs + motivos — **sugestões**, não vínculos |
| `evidencias` (jsonb) | Origem de cada evidência (número/fornecedor/valor/data/tipo) |
| `processado_em`, `versao_regras` | Data e versão do `padroes.ts` |
| `revisao_situacao`, `revisado_por`, `revisado_em` | Decisão humana (rastreável) |

**UNIQUE:** `(condominio_id, lancamento_id, referencia_normalizada, posicao_historico)` — idempotência.

**RLS:** enable+force, revoke triplo, leitura por papel nominal, escrita somente via RPC `SECURITY DEFINER`. Auditoria via `fn_auditoria_tecnica()`.

**Regras:** não usar `documento_lancamento` para referências não vinculadas; não criar FK para `documentos` (candidatos são sugestões); não apagar histórico de revisão.

---

## 2. Matriz de correspondência revisada (TypeScript)

| Regra | Evidência | Resultado | Confiança |
|-------|-----------|-----------|-----------|
| M1 | número normalizado **exato** + tipo compatível + (fornecedor **ou** valor) | `DOCUMENTO_ENCONTRADO` | Alta (2 evidências) |
| M2 | número exato, mas fornecedor/valor divergem ou faltam | `CORRESPONDENCIA_PROVAVEL` | Média (1 evidência) |
| M3 | ≥2 documentos com mesmo número e tipo | `MULTIPLOS_CANDIDATOS` | — |
| M4 | nenhum documento com número compatível | `DOCUMENTO_NAO_ENCONTRADO` | — |
| M5 | trecho casa com >1 tipo (ex.: `Doc: 1415` sem contexto) | `REFERENCIA_AMBIGUA` | — |
| M6 | prefixo sem número / número curto sem contexto | `REFERENCIA_INVALIDA_INSUFICIENTE` | — |
| M7 | número similar (não exato), mesmo fornecedor | `CORRESPONDENCIA_PROVAVEL` (nunca exata) | Baixa |
| M8 | valor igual, número diferente | **NENHUMA correspondência** (anti-Valor) | — |

### 2.1 Critério reforçado para números curtos (`NF 99`)

| Evidência obrigatória | Por quê |
|-----------------------|---------|
| prefixo NF + número | condição mínima |
| **fornecedor compatível** | desambigua entreMany `NF 99` de fornecedores distintos |
| **valor compatível** (tolerância R$ 0,01) | reforço |
| exercício quando presente (`/25`) | contexto adicional |

Sem fornecedor **e** sem valor → `REFERENCIA_INVALIDA_INSUFICIENTE` ou `CORRESPONDENCIA_PROVAVEL`, **nunca** `DOCUMENTO_ENCONTRADO`.

### 2.2 Componentes extraídos

| Componente | Exemplo | Regra |
|-----------|---------|-------|
| tipo | `NF`, `NFS-e`, `REC`, `RB.`, `CB.`, `Doc:`, `CONTRATO`, `OS` | prefixo reconhecido |
| número | `00244` | dígitos após prefixo |
| série | (quando houver, ex.: `NF 1-00244`) | opcional |
| exercício | `/25` → 2025 | 2 ou 4 dígitos |
| fornecedor | trecho antes/depois da NF | contexto do histórico |
| parcela | `1/13` | metadado, não nova referência |

---

## 3. Matriz de estados e transições (revisada)

### 3.1 Estados do RECONHECIMENTO (referencia_documento)

| Estado | Código | Critério |
|--------|--------|----------|
| referência identificada | `REFERENCIA_IDENTIFICADA` | prefixo+número extraídos |
| documento encontrado | `DOCUMENTO_ENCONTRADO` | M1 (2 evidências) |
| correspondência provável | `CORRESPONDENCIA_PROVAVEL` | M2/M7 |
| múltiplos candidatos | `MULTIPLOS_CANDIDATOS` | M3 |
| documento não encontrado | `DOCUMENTO_NAO_ENCONTRADO` | M4 |
| referência ambígua | `REFERENCIA_AMBIGUA` | M5 |
| referência inválida | `REFERENCIA_INVALIDA_INSUFICIENTE` | M6/M8 |
| aguardando humano | `AGUARDANDO_CONFIRMACAO_HUMANA` | PROVÁVEL/MÚLTIPLOS/AMBÍGUA |

### 3.2 Estados do VÍNCULO (documento_lancamento — P1)

`SUGERIDO` · `CONFIRMADO` · `REJEITADO` — **inalterados**.

### 3.3 Separação rigorosa

| Conceito | Tabela | Quem muda |
|----------|--------|-----------|
| referência identificada no histórico | `referencia_documento.estado` | motor TS |
| vínculo sugerido | `documento_lancamento.status = SUGERIDO` | `fn_vincular_documento(origem='automatico')` |
| vínculo confirmado | `documento_lancamento.status = CONFIRMADO` | humano (`fn_confirmar_vinculo`) |
| vínculo rejeitado | `documento_lancamento.status = REJEITADO` | humano (`fn_rejeitar_vinculo`) |

**Uma referência identificada NÃO é um vínculo.** O motor nunca escreve `CONFIRMADO`.

### 3.4 Transições

```
(extração) → REFERENCIA_IDENTIFICADA
   ├─ M1 → DOCUMENTO_ENCONTRADO → vínculo SUGERIDO (P1)
   │                                 ├─ humano → CONFIRMADO
   │                                 └─ humano → REJEITADO
   ├─ M2/M7 → CORRESPONDENCIA_PROVAVEL → AGUARDANDO_CONFIRMACAO_HUMANA (sem vínculo)
   ├─ M3 → MULTIPLOS_CANDIDATOS → AGUARDANDO_CONFIRMACAO_HUMANA (sem vínculo)
   ├─ M4 → DOCUMENTO_NAO_ENCONTRADO (sem vínculo; oferecer ANEXAR na P3)
   ├─ M5 → REFERENCIA_AMBIGUA → AGUARDANDO_CONFIRMACAO_HUMANA (sem vínculo)
   └─ M6/M8 → REFERENCIA_INVALIDA_INSUFICIENTE (sem vínculo)
```

**Reprocessamento:** upsert por UNIQUE; atualiza estado/candidatos/evidências/versao_regras/**processado_em**, mas **preserva `revisao_situacao`/`revisado_por`/`revisado_em`** se já revisado. Nunca ressuscita vínculo REJEITADO.

**Rejeição:** `fn_rejeitar_vinculo` (P1) mantém o registro com status REJEITADO e grava auditoria. A referência continua rastreável em `referencia_documento`.

---

## 4. Plano de testes atualizado (TypeScript / PWA)

| # | Caso | Ambiente | Resultado esperado |
|---|------|----------|--------------------|
| T1 | referência exata | navegador | NF00244/25 → tipo+número+exercício |
| T2 | variações de formatação | navegador | `NF 00244/25` ≡ `NF00244/25` |
| T3 | repetida no histórico | navegador | 2 registros por posição |
| T4 | documento inexistente | navegador | DOCUMENTO_NAO_ENCONTRADO, sem vínculo |
| T5 | números semelhantes | navegador | similar → PROVÁVEL, nunca exato |
| T6 | fornecedores iguais, número igual | navegador | MULTIPLOS_CANDIDATOS |
| T7 | múltiplos candidatos | navegador | lista de opções, sem vínculo |
| T8 | já vinculado | navegador+RPC P1 | `on conflict` — sem duplicar |
| T9 | referência inválida | navegador | INVALIDA_INSUFICIENTE |
| T10 | sem referência | navegador | nenhuma extração |
| T11 | cross-tenant | navegador | RLS + FK composta P1 bloqueiam |
| T12 | reprocessamento | navegador | upsert sem duplicar; revisão preservada |
| T13 | rejeição | RPC P1 | REJEITADO + auditoria |
| T14 | confirmação humana | RPC P1 | CONFIRMADO + responsável/data |
| T15 | **navegador desktop e mobile** | PWA | mesma extração, sem diferença de locale |
| T16 | **não bloqueio da UI** | PWA | processamento assíncrono; Worker se medido bloqueio |
| T17 | **compatibilidade PWA** | build | módulo TS compila; chunk próprio; sem servidor externo |
| T18 | **histórico original** | navegador | byte-idêntico após reconhecimento |
| T19 | **sem confirmação automática** | navegador | nenhum estado vira CONFIRMADO sozinho |

### 4.1 Separação
- **Funcionais:** T1-T10, T12, T15-T19.
- **Integridade/segurança:** T11, T13, T14.
- **Qualidade do reconhecimento:** diagnóstico sobre os 575 lançamentos do piloto (16 NF + 15 Doc: + 502 RB/CB) — não é prova independente de precisão.

---

## 5. Critérios de aceite da P2 (revisados)

1. Motor 100% TypeScript integrado à PWA — nenhum Python/servidor externo.
2. 19 testes aprovados em Vitest + jsdom, desktop e mobile.
3. Nenhum número isolado sem prefixo vira referência.
4. `NF 99` exige fornecedor+valor.
5. Nenhuma sugestão auto-confirmada.
6. Nenhum vínculo criado para PROVÁVEL/MÚLTIPLOS/AMBÍGUO/NÃO ENCONTRADO.
7. Idempotência e revisão humana preservadas.
8. Históricos byte-idênticos.
9. RLS/cross-tenant/auditoria compatíveis com P1.
10. Nenhuma escrita remota (a implementação é local; deploy fica para autorização futura).

---

## 6. Confirmação

Especificação produzida sem implementação. Nenhuma migration, SQL, escrita em banco, cadastro, vínculo, alteração de classificação ou decisão humana realizado.
