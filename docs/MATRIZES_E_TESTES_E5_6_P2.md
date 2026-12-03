# MATRIZES DE RECONHECIMENTO, ESTADOS E PLANO DE TESTES — E5.6/P2

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.6 / P2 — Especificação (NÃO IMPLEMENTADO)  
**Data:** 23/11/2026  

---

## 1. Matriz de regras de reconhecimento e correspondência

| # | Regra | Entrada | Saída | Confiança | Evidência exigida |
|---|-------|---------|-------|-----------|-------------------|
| R1 | NF com prefixo explícito | `NF00244/25` | tipo=nota_fiscal, número=00244, exercício=2025 | Alta | prefixo NF + número + exercício |
| R2 | NF com espaço | `NF 00244/25` | igual R1 | Alta | normalização remove espaço |
| R3 | NF número curto | `NF 99` | tipo=nota_fiscal, número=99 | Média | exige fornecedor/valor para casar |
| R4 | ISS + NF | `ISS NF 38580 VEDRAGA...` | tipo=nota_fiscal, número=38580 | Alta | ISS é tributação acessória; NF é a referência |
| R5 | NFSE | `NFS-e 123` | tipo=nota_fiscal (NFS-e) | Alta | prefixo NFS-e |
| R6 | Recibo | `REC 123` / `RECIBO 123` | tipo=comprovante | Alta | prefixo |
| R7 | Boleto RB/CB | `RB.53708659` | tipo=boleto | Alta | **já implementado** no parser (`RE_DOCUMENTO`) — reutilizar |
| R8 | Contrato | `CONTRATO 2046`, `CONTRATO 01 ZELADOR` | tipo=contrato | Alta | prefixo |
| R9 | Ordem de serviço | `OS 123` | tipo=outro (OS) | Alta | prefixo, sem evidência no piloto |
| R10 | Doc genérico | `Doc: 1415`, `Num. Doc: 5466` | tipo=indefinido_aceso, número | Média | contexto do fornecedor define tipo |
| R11 | Parcela | `Parcela 1/13` | metadado da referência (não nova referência) | — | associar à referência anterior |
| R12 | Número isolado | `123456` sem prefixo | **nenhuma referência** | — | anti-falso-positivo |
| C1 | Correspondência exata | número normalizado igual + (fornecedor compatível OU valor compatível) | DOCUMENTO_ENCONTRADO | Alta | 2 evidências |
| C2 | Correspondência provável | número igual, fornecedor/valor divergem ou faltam | CORRESPONDENCIA_PROVAVEL | Média | 1 evidência |
| C3 | Múltiplos candidatos | ≥2 documentos com mesmo número | MULTIPLOS_CANDIDATOS | — | listar opções |
| C4 | Sem correspondência | nenhum documento com número compatível | DOCUMENTO_NAO_ENCONTRADO | — | oferecer anexação (P3) |
| C5 | Conflito de tipo | trecho casa com >1 tipo | REFERENCIA_AMBIGUA | — | humano decide |
| C6 | Referência inválida | prefixo sem número / exercício impossível | REFERENCIA_INVALIDA_INSUFICIENTE | — | registrar e seguir |

**Regra de ouro:** C1 exige **pelo menos duas evidências** (número + fornecedor/valor). Número sozinho → C2 (PROVÁVEL), nunca CONFIRMADO.

---

## 2. Matriz de estados e transições

### 2.1 Estados do reconhecimento (resultado P2)

| Estado | Significado | Critério |
|--------|-------------|----------|
| `REFERENCIA_IDENTIFICADA` | prefixo+número extraídos | R1-R11 com confiança |
| `DOCUMENTO_ENCONTRADO` | 1 documento compatível | C1 |
| `CORRESPONDENCIA_PROVAVEL` | sugestão, não confirmada | C2 |
| `MULTIPLOS_CANDIDATOS` | vários documentos possíveis | C3 |
| `DOCUMENTO_NAO_ENCONTRADO` | sem correspondência | C4 |
| `REFERENCIA_AMBIGUA` | múltiplos tipos no trecho | C5 |
| `REFERENCIA_INVALIDA_INSUFICIENTE` | dado incompleto | C6 / R12 |
| `AGUARDANDO_CONFIRMACAO_HUMANA` | dúvida real | PROVAVEL / MULTIPLOS / AMBIGUA |

### 2.2 Transições permitidas

```
[histórico sem referência] ──► REFERENCIA_INVALIDA_INSUFICIENTE (registrada, sem vínculo)

[referência extraída] ──► REFERENCIA_IDENTIFICADA
                            ├─► DOCUMENTO_ENCONTRADO ──► vínculo SUGERIDO (P1)
                            │                              ├─(humano)─► CONFIRMADO
                            │                              └─(humano)─► REJEITADO
                            ├─► CORRESPONDENCIA_PROVAVEL ──► AGUARDANDO_CONFIRMACAO_HUMANA
                            ├─► MULTIPLOS_CANDIDATOS ──────► AGUARDANDO_CONFIRMACAO_HUMANA
                            ├─► DOCUMENTO_NAO_ENCONTRADO ──► (sem vínculo; oferecer ANEXAR na P3)
                            └─► REFERENCIA_AMBIGUA ────────► AGUARDANDO_CONFIRMACAO_HUMANA
```

### 2.3 Regras de transição

1. **Nenhuma transição automática para CONFIRMADO.**
2. `DOCUMENTO_ENCONTRADO` → `SUGERIDO` via `fn_vincular_documento(origem='automatico')` (P1).
3. `CONFIRMADO` e `REJEITADO` **somente** por RPC humana (P1).
4. `REJEITADO` é terminal para aquele vínculo; uma nova sugestão cria novo registro (histórico preservado).
5. Reprocessamento atualiza o **reconhecimento** (upsert por chave), nunca ressuscita um vínculo REJEITADO.
6. `DOCUMENTO_NAO_ENCONTRADO` não cria vínculo — evita vínculo "fantasma".

---

## 3. Plano de testes (14 casos obrigatórios)

| # | Caso | Entrada | Resultado esperado |
|---|------|---------|--------------------|
| T1 | Referência exata | `PAGAMENTO NF00244/25 FORNECEDOR ABC` | REFERENCIA_IDENTIFICADA (tipo NF, número 00244, exercício 2025) |
| T2 | Variações de formatação | `NF 00244/25`, `NF00244/25`, `nf 00244 / 25` | mesma chave normalizada |
| T3 | Referência repetida | `NF 38580 ... NF 38580` no mesmo histórico | 2 registros com posições distintas |
| T4 | Documento inexistente | `NF 999999/25` sem cadastro | DOCUMENTO_NAO_ENCONTRADO, sem vínculo |
| T5 | Números semelhantes | `NF 1415` e `NF 14150` cadastrados | apenas o exato casa; similar → PROVÁVEL ou nenhum |
| T6 | Fornecedores iguais, números iguais | 2 docs número 38580, fornecedores A e B | MULTIPLOS_CANDIDATOS |
| T7 | Múltiplos candidatos | 3 docs compatíveis | lista de opções, sem vínculo automático |
| T8 | Documento já vinculado | reprocessar NF 38580 já SUGERIDO/CONFIRMADO | `on conflict` P1 — sem duplicar vínculo |
| T9 | Referência inválida | `NF /25`, `NF ABC`, `NF 99/99` | REFERENCIA_INVALIDA_INSUFICIENTE |
| T10 | Histórico sem referência | `CONDOMINOS EM ATRASO ...` | nenhuma referência extraída |
| T11 | Cross-tenant | documento de outro condomínio com mesmo número | bloqueado (FK composta/RPC P1) — nunca casar |
| T12 | Reprocessamento | rodar extração 2× no mesmo lançamento | mesma quantidade de referências/vínculos (idempotência) |
| T13 | Rejeição | sugestão rejeitada via `fn_rejeitar_vinculo` | status REJEITADO, histórico preservado em auditoria |
| T14 | Confirmação humana | sugestão confirmada via `fn_confirmar_vinculo` | status CONFIRMADO, `confirmado_por/em` preenchidos |

### 3.1 Separação dos testes

- **Funcionais:** T1-T10, T12 (extração/normalização/correspondência/idempotência).
- **Integridade/segurança:** T11, T13, T14 (RLS, cross-tenant, auditoria, transições).
- **Avaliação de qualidade do reconhecimento:** executar sobre os 575 lançamentos do piloto e comparar com as 16 referências NF + 15 Doc: encontradas na auditoria — **diagnóstico descritivo**, não prova independente de precisão.

---

## 4. Critérios de aceite da P2

1. 14 testes aprovados.
2. 100% das referências do piloto (16 NF + 15 Doc: + 502 RB/CB reutilizados) extraídas ou justificadas.
3. Nenhum número isolado sem prefixo considerado referência.
4. Nenhuma sugestão auto-confirmada.
5. Nenhum vínculo criado para DOCUMENTO_NAO_ENCONTRADO / MULTIPLOS / AMBIGUA.
6. Idempotência confirmada (reprocessamento sem duplicação).
7. Históricos originais byte-idênticos.
8. RLS/cross-tenant/auditoria compatíveis com P1.
9. Nenhuma escrita remota.

---

## 5. Dependências e decisões técnicas pendentes

| Item | Tipo | Encaminhamento |
|------|------|----------------|
| Extrator em Python vs front (`leitorExtrato.js`) | Decisão técnica | Python primeiro; front reutiliza regex |
| Onde gravar o resultado do reconhecimento (nova tabela vs JSON) | Decisão de modelo | A decidir na implementação |
| Calibração de `NF 99` (número curto) | Risco | Exigir fornecedor/valor |
| Padrões NFS-e/recibo/OS sem exemplos reais | Risco | Prever, validar com documento futuro |
| Botão ANEXAR (P3) | Fora do escopo | P2 apenas registra "não encontrado" |
| Interface VISUALIZAR/REVISAR (P3) | Fora do escopo | P2 apenas produz resultado |
| DEC-07 e decisões humanas | Pendente | Não afetadas pela P2 |

---

## 6. Confirmação

Especificação produzida sem implementação. Nenhuma migration, SQL, escrita em banco, vínculo (nem local), cadastro, alteração de classificação ou decisão humana foi realizado.
