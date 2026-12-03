# ESPECIFICAÇÃO FUNCIONAL — CENTRAL DE DOCUMENTOS E HISTÓRICO DE EVIDÊNCIAS (FASE E5.3)

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.3 — Especificação (NÃO IMPLEMENTADO)  
**Data:** 23/11/2026  

---

## PARTE A — CENTRAL DE DOCUMENTOS E COMPROVANTES

### A.1 Objetivo

Integrar ao Extrato Analítico mensal uma central que permita, a partir de uma movimentação com referência a documento (ex.: `SERVIÇO PRESTADO - NF00244/25`), localizar o documento, anexá-lo, vincular manualmente e revisar vínculos sugeridos.

### A.2 Fluxo principal (exemplo NF00244/25)

1. O sistema extrai a referência `NF00244/25` do histórico (regex configurável: `NF\s*0*(\d+)\/?(\d{2})?` — **não presumir** que números semelhantes são o mesmo documento).
2. Pesquisa documentos cadastrados no condomínio por `numero` similar + fornecedor/valor quando disponíveis.
3. **Se encontrar:** exibe botão **VISUALIZAR DOCUMENTO** (URL assinada via `fn_gerar_url_anexo`).
4. **Se não encontrar:** exibe botão **ANEXAR DOCUMENTO** (reutiliza `PainelEnvioDocumentos` + `fn_registrar_envio_documento`).
5. Permite **VINCULAR MANUALMENTE** documentos existentes (tabela N:N — lacuna L1).
6. Permite **REVISAR/CORRIGIR** vínculos sugeridos (status `sugerido → vinculado/rejeitado`, já existe em `anexos.status`).

### A.3 Tipos suportados

Enum `tipo_documento` existente cobre: `nota_fiscal`, `boleto`, `comprovante` (recibos), `contrato`, `ata`, `anexo`, `outro`. Ordem de serviço: usar `outro` ou adicionar valor `ordem_servico` (decisão pendente L6).

Formatos: PDF e imagens (JPEG/PNG). **Pendência:** bucket `documentos` aceita apenas PDF/XLS/XLSX/CSV — exigiria ALTER para imagens (decisão futura, não executada).

### A.4 Requisitos

| Requisito | Como atender (reuso) |
|-----------|----------------------|
| Preservar arquivo original | Hash SHA-256 no nome do objeto; sem UPDATE/DELETE nas policies |
| Identificação por nome/número/fornecedor/data/valor | Campos já existem em `documentos` |
| Hash para duplicatas | `fontes_importacao.hash_sha256` + `documentos.hash_sha256` |
| Quem anexou e quando | `auditoria_tecnica.usuario_id/criado_em` + `auditoria_log` |
| Histórico de alterações dos vínculos | `auditoria_tecnica` (jsonb antes/depois) + tabela de vínculo com status |
| Controle de acesso por condomínio | RLS + policies de Storage por prefixo (reuso) |
| Um documento comprovar vários lançamentos | **Nova tabela N:N** (L1) |
| Uma movimentação com vários documentos | **Nova tabela N:N** (L1) |
| Não presumir documentos com números semelhantes | Busca exige evidência combinada (número + fornecedor/valor); caso contrário, sugestão `PROVAVEL` com revisão |

### A.5 Modelo de dados proposto (novo, sem duplicar)

```
documento_lancamento (nova tabela N:N)
  id, condominio_id, documento_id → documentos, lancamento_id → lancamentos,
  tipo_vinculo ('automatico'|'manual'), confianca, criado_por, criado_em,
  revisado_por, revisado_em, status ('sugerido'|'vinculado'|'rejeitado')
  UNIQUE (documento_id, lancamento_id)
```

Reaproveita `anexos.status` como inspiração; não cria segunda tabela de documentos.

---

## PARTE B — HISTÓRICO DE EVIDÊNCIAS

### B.1 Objetivo

Para cada classificação, apresentar a origem de cada informação, distinguindo **evidência documental**, **inferência** e **decisão humana**.

### B.2 Exemplo (NF00244/25)

Painel de evidências da movimentação:

| Campo | Valor | Origem | Tipo |
|-------|-------|--------|------|
| Histórico original | `SERVIÇO PRESTADO - NF00244/25` | Extrato, linha 120 | Documental |
| Fornecedor identificado | (extraído do documento vinculado) | Nota fiscal NF00244/25 | Documental |
| Nota fiscal vinculada | NF 00244/25, R$ X, fornecedor Y | Central de Documentos | Documental |
| Código bancário | 1647 | Extrato | Documental |
| Fundo sugerido | CC | Reconhecedor camada 4 (prefixo) | **Inferência** |
| Rubrica sugerida | (a definir) | Reconhecedor camada 2 | **Inferência** |
| Situação | INFERIDO | Reconhecedor E5.2E | Inferência |
| Decisão humana anterior | NENHUMA (AGUARDANDO) | Dossiê E5.2F | Decisão pendente |

### B.3 Regras

- Nenhuma inferência apresentada como fato confirmado.
- Situation usa os 4 estados da E5.2E: RECONHECIDO / INFERIDO / AMBÍGUO / DESCONHECIDO.
- Decisões humanas anteriores vêm de `auditoria_log` + nova tabela de decisões.
- A origem de cada campo é obrigatória (quem/qual camada/qual documento).

### B.4 Modelo de dados proposto (novo)

```
evidencia_classificacao
  id, condominio_id, lancamento_id → lancamentos,
  tipo_evidencia ('documental'|'inferencia'|'decisao_humana'),
  fonte (ex.: 'extrato:linha120', 'camada3:historico', 'decisao:DEC-07'),
  campo (ex.: 'fundo', 'rubrica', 'fornecedor'),
  valor, confianca, criado_em
```

Não duplica `auditoria_tecnica` (que registra escritas) — registra **por que** uma classificação foi sugerida.

---

## PARTE C — CADASTRO DE GESTÕES DO SÍNDICO

### C.1 Modelo proposto (novo)

```
gestao_sindico
  id, condominio_id, nome_sindico, data_inicio, data_fim,
  ata_eleicao_documento_id → documentos (ou caminho_storage),
  ativa boolean, criado_em

gestao_documento
  id, condominio_id, gestao_id → gestao_sindico, documento_id → documentos,
  tipo_documento, valido_ate, criado_em
```

### C.2 Regra da isenção (informação do responsável — não presumir)

> **Nas duas últimas gestões não houve pedido de isenção.**

- Não presumir isenção em nenhuma gestão.
- Ata de eleição **comprova eleição e mandato**, mas **não concede isenção**.
- Para reconhecer isenção, exigir **previsão regulamentar ou deliberação de assembleia** (documento específico vinculado à gestão).

### C.3 Fluxo ao identificar possível lançamento do síndico

1. Consultar gestão vigente na data do lançamento (`data_inicio ≤ data ≤ data_fim`).
2. Consultar documentação vinculada à gestão.
3. Verificar autorização expressa de isenção (regulamento/assembleia).
4. Apresentar evidências encontradas.
5. Solicitar confirmação humana quando necessário.
6. Reutilizar a documentação da gestão nos lançamentos seguintes enquanto válida — **sem exigir novo anexo mensal**.

### C.4 Impacto no dossiê E5.2F (DEC-07)

- DEC-07 (R$ 800,19, 1002↔1702, `VALOR REF.ISENCAO UNID. 000162`) **não é confirmada**.
- A informação "duas últimas gestões sem pedido de isenção" **fortalece** a hipótese de que o lançamento pode ser erro de classificação — mas não basta.
- Nova evidência necessária: regulamento/deliberação que autorize (ou comprove a inexistência).
- DEC-07 permanece **AGUARDANDO DECISÃO** até documentação + confirmação humana.

---

## PARTE D — REGRAS HUMANAS E REVERSIBILIDADE

### D.1 Modelo proposto (novo)

```
regra_humana
  id, condominio_id, tipo ('alias'|'historico'|'contextual'|'codigo_rubrica'|'codigo_fundo'|'fornecedor'),
  criterio (jsonb), evidencia, validado_por, validado_em,
  abrangencia ('lancamento'|'codigo'|'alias'|'fornecedor'|'regra_contextual'|'competencia'|'todas'),
  situacao ('ativa'|'revertida'), criado_em, revertida_por, revertida_em
```

### D.2 Escopo de uma decisão

Aplicar a **um** lançamento, código, alias, fornecedor, regra contextual ou competência. `todas` somente com autorização expressa e comprovada.

### D.3 Reversão

Reverter cria **nova decisão** marcando a anterior como `revertida` — nunca apaga o histórico. Sugestão automática não vira regra validada sem confirmação humana.

---

## PARTE E — FLUXOS DE UTILIZAÇÃO

| Fluxo | Passos |
|-------|--------|
| F1 — Detectar documento no histórico | Extrato → regex NF → busca → VISUALIZAR/ANEXAR |
| F2 — Vincular manualmente | Selecionar documento existente → vínculo manual → status `vinculado` → auditoria |
| F3 — Revisar vínculo sugerido | Lista de vínculos `sugerido` → aceitar/rejeitar → auditoria |
| F4 — Ver evidências | Abrir movimentação → painel com documental/inferência/decisão + origem |
| F5 — Cadastrar gestão | Dados + ata → vigência → documentos complementares |
| F6 — Verificar isenção | Lançamento do síndico → gestão vigente → autorização expressa → evidências → confirmação |
| F7 — Aprovar decisão | Dossiê → escolher alternativa → justificar → responsável/data → regra com escopo |
| F8 — Reverter decisão | Selecionar decisão → marcar revertida → nova decisão → rastreabilidade |

---

## PARTE F — CRITÉRIOS DE ACEITE (para futura implementação)

1. Central detecta `NF00244/25` e oferece VISUALIZAR/ANEXAR corretamente.
2. Nenhum documento com número semelhante é dado como igual sem evidência combinada.
3. Vínculo N:N funciona nos dois sentidos.
4. Histórico de vínculos é auditável (quem/quando/antes/depois).
5. Evidências distinguem documental, inferência e decisão humana.
6. Nenhuma inferência aparece como confirmada.
7. Gestão com ata vinculada; isenção exige autorização expressa.
8. DEC-07 continua pendente.
9. Decisões têm escopo e reversão rastreável.
10. RLS por condomínio em todas as novas tabelas; revoke triplo; funções `SECURITY DEFINER` com `search_path`.
11. Nenhuma duplicação de estrutura existente.

---

## PARTE G — RISCOS E DECISÕES PENDENTES

| Risco/Decisão | Natureza |
|---------------|----------|
| Adicionar imagens ao bucket `documentos` (ALTER) | Decisão técnica futura |
| Novo valor `ordem_servico` no enum | Decisão futura |
| Alterações em 44 itens preexistentes | Risco — preservar |
| Migração de dados históricos para novas tabelas | Risco — planejar separadamente |
| Complexidade do regex de NF (falsos positivos) | Mitigar com evidência combinada |
| Isenção do síndico sem autorização documental | Manter pendente (DEC-07) |

**Todas as decisões acima exigem autorização — nenhuma foi tomada nesta especificação.**
