# ESPECIFICAÇÃO FUNCIONAL E TÉCNICA — E5.6/P2: IDENTIFICAÇÃO AUTOMÁTICA DE DOCUMENTOS

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.6 / P2 — Especificação (NÃO IMPLEMENTADO)  
**Data:** 23/11/2026  

---

## 1. Objetivo

Extrair referências documentais dos históricos dos lançamentos (ex.: `PAGAMENTO NF00244/25 FORNECEDOR ABC` → `NF00244/25`), localizar correspondências na Central de Documentos e produzir um resultado **rastreável**, sem confirmar vínculos automaticamente.

---

## 2. Princípios

1. **Histórico original intacto** — nada é reescrito; a referência extraída é metadado separado.
2. **Referência ≠ vínculo** — identificar uma referência não cria vínculo confirmado; no máximo sugere.
3. **Evidência combinada** — tipo + número + fornecedor + data + valor; nunca só valor ou só número.
4. **Dúvida = humano** — ambiguidade ou múltiplos candidatos exigem confirmação.
5. **Independência do mapa da administradora** — o reconhecimento usa histórico, documentos e decisões humanas; o mapa é fonte complementar.
6. **Idempotência** — reprocessar o mesmo lançamento não duplica referências nem vínculos.

---

## 3. Componentes a desenvolver

### 3.1 Extrator de referências (Python local, reutilizando `parsers/`)

Novo módulo `scripts/importador/referencias_documentais.py` (somente leitura):

```
extrair_referencias(historico: str) -> list[ReferenciaDocumental]
```

Padrões suportados (a calibrated com os exemplos reais do piloto):

| Tipo | Padrões | Exemplo real |
|------|---------|--------------|
| NF | `NF00244/25`, `NF 00244/25`, `NF 99`, `NF 653`, `ISS NF 38580` | `VEDRAGA SERVICOS LTDA NF 38580` |
| NFS-e | `NFS-e 123`, `NFSE 123` | (prever, sem evidência no piloto) |
| Recibo | `REC 123`, `RECIBO 123` | (prever) |
| Boleto | `RB.53708659`, `CB.00000015` | 502 ocorrências — **já extraído**, reutilizar |
| Contrato | `CONTRATO 2046`, `CONTRATO 01 ZELADOR`, `Num. Doc: 5466` | `VISITA TECNICACONTRATO 2046` |
| Ordem de serviço | `OS 123`, `ORDEM SERVICO 123` | (prever) |
| Doc genérico | `Doc: 1415`, `Num. Doc: 377895` | `Doc: 1415 - NADO AZUL - Parcela 1/13` |

Cada `ReferenciaDocumental` conterá: **texto original do trecho**, posição no histórico, tipo detectado, número, série (quando houver), exercício (ex.: `/25` → 2025), confiança da extração e alertas.

**Regra anti-falso-positivo:** uma sequência numérica só é candidata se casar com prefixo reconhecido (NF/NFS-e/REC/RB/CB/OS/Doc/CONTRATO). Números isolados sem prefixo **não** são referências.

### 3.2 Normalizador de identificadores

`normalizar_referencia(ref) -> str` — remove espaços/pontuação redundante, maiúsculas, preserva número e exercício. `NF 38580` e `NF38580` devem produzir a mesma chave normalizada. `texto_origem` permanece intacto.

### 3.3 Motor de correspondência

Para cada referência extraída, consultar documentos do condomínio (`documentos`: numero, fornecedor, data_documento, valor) e classificar:

| Situação | Critério |
|----------|----------|
| **REFERENCIA_IDENTIFICADA** | prefixo + número + (série/exercício) extraídos com confiança |
| **DOCUMENTO_ENCONTRADO** | 1 documento com número normalizado exato **e** (fornecedor compatível **ou** valor compatível) |
| **CORRESPONDENCIA_PROVAVEL** | número exato, mas fornecedor/valor divergem ou faltam |
| **MULTIPLOS_CANDIDATOS** | ≥2 documentos com o mesmo número (ex.: fornecedores diferentes com número igual) |
| **DOCUMENTO_NAO_ENCONTRADO** | nenhum documento com número compatível |
| **REFERENCIA_AMBIGUA** | mais de um tipo detectado no mesmo trecho, ou número curto sem contexto |
| **REFERENCIA_INVALIDA_INSUFICIENTE** | prefixo sem número, número fora do padrão, data/exercício impossível |
| **AGUARDANDO_CONFIRMACAO_HUMANA** | qualquer situação com dúvida real (PROVAVEL, MULTIPLOS, AMBIGUA) |

**Nunca:** associar apenas por valor; associar apenas por número similar; transformar PROVAVEL em CONFIRMADO sem humano.

### 3.4 Integração com P1

O resultado do reconhecimento é separado do vínculo:

| Conceito | Onde mora | Como é criado |
|----------|-----------|---------------|
| Referência identificada no histórico | Novo registro de reconhecimento (metadado do lançamento) | Extração (P2) |
| Vínculo SUGERIDO | `documento_lancamento.status='SUGERIDO'` | `fn_vincular_documento(origem='automatico')` — **somente quando DOCUMENTO_ENCONTRADO** |
| Vínculo CONFIRMADO | `status='CONFIRMADO'` | `fn_confirmar_vinculo` (humano) |
| Vínculo REJEITADO | `status='REJEITADO'` | `fn_rejeitar_vinculo` (humano) |

Se `DOCUMENTO_NAO_ENCONTRADO` ou `MULTIPLOS_CANDIDATOS`, **não criar vínculo** — registrar o resultado e oferecer ANEXAR/REVISAR na interface (P3).

### 3.5 Idempotência

Chave de reconhecimento: `(condominio_id, lancamento_id, referencia_normalizada, posicao_no_historico)`. Reexecutar o reconhecimento atualiza o mesmo registro (upsert), não duplica. `fn_vincular_documento` já tem `on conflict (documento_id, lancamento_id)`.

---

## 4. Segurança e integridade

| Requisito | Como atender |
|-----------|--------------|
| Isolamento por condomínio | Toda consulta a `documentos` filtra `condominio_id`; RPCs P1 já validam |
| RLS/permissões | Reutiliza RLS existente; nenhuma nova policy de escrita direta |
| Prevenção cross-tenant | FKs compostas P1 + validação na RPC (defesa em profundidade) |
| Auditoria | Reconhecimento registrado em `auditoria_tecnica` via `app.rpc_nome`; vínculos já auditados na P1 |
| Históricos originais | `texto_origem`/`historico` nunca alterados |
| Referências repetidas | Mesma referência em linhas distintas gera registros distintos por `linha_origem`/posição |
| Revisão/rejeição | `fn_rejeitar_vinculo` existente; sugestões nunca auto-confirmadas |
| Duplicação de documentos | Hash SHA-256 no nome do objeto (Storage) + UNIQUE de vínculo; não criar segundo arquivo |
| Sugestão como fato | Proibido — estados explícitos e exibição com rótulo "sugerido" |

---

## 5. Critérios de aceite (P2)

1. `NF00244/25`, `NF 00244/25`, `NF 99`, `ISS NF 38580` extraídos com tipo/número/exercício.
2. `RB.53708659` reutiliza extração existente (sem duplicar lógica).
3. Espaços/variações normalizados para a mesma chave.
4. Referência repetida no mesmo histórico gera registros distintos por posição.
5. Número isolado sem prefixo **não** é referência.
6. Fornecedores diferentes com número igual → MULTIPLOS_CANDIDATOS, sem vínculo automático.
7. Documento encontrado com evidência combinada → vínculo SUGERIDO via P1.
8. Documento não encontrado → resultado registrado, sem vínculo (oferece ANEXAR na P3).
9. Reprocessamento não duplica referências nem vínculos.
10. Rejeição/confirmação humanas preservadas e auditadas.
11. Nenhuma sugestão apresentada como confirmada; nenhuma escrita remota.
12. Histórico original byte-idêntico.

---

## 6. Dependências e decisões pendentes

| Item | Tipo |
|------|------|
| P1 concluída (tabela + RPCs) | Dependência técnica — OK |
| Executar extração no Python local ou no front (`leitorExtrato.js`) | Decisão técnica — recommend Python primeiro, front reutiliza padrão |
| Tabela de reconhecimento: nova tabela ou coluna no pacote JSON | Decisão de modelo — a decidir na implementação |
| Precisão do regex para números curtos (`NF 99`) | Risco — calibrar com fornecedor/valor |
| `NFS-e`, recibo, OS sem evidência no piloto | Prever padrão, validar com documento real futuro |
| ALTER no bucket para imagens | Decisão técnica (E5.3) — não bloqueia P2 |

---

## 7. Confirmação

Especificação produzida sem implementação. Nenhuma migration, SQL, escrita em banco, vínculo (nem local), cadastro de documento, alteração de classificação ou decisão humana foi realizado.
