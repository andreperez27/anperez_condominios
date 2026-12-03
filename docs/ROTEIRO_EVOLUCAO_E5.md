# ROTEIRO DE EVOLUÇÃO E5 — SEQUÊNCIA OFICIAL CONSOLIDADA

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.5 — Consolidação do roteiro (documental)  
**Data:** 23/11/2026  
**Status:** sequência oficial aprovada nesta E5.5. Substitui a numeração provisória da seção 5.1 do `PLANO_IMPLEMENTACAO_E5_4_P1.md`.

---

## 1. Sequência oficial

| Fase | Escopo | Status |
|------|--------|--------|
| **P1** | Vínculo N:N entre documentos e lançamentos | ✅ **CONCLUÍDA** (local, 21 pgTAP + 48 Python) |
| **P2** | Identificação automática de referências a documentos nos históricos dos lançamentos | ⏳ Próxima — aguardando autorização |
| **P3** | Central de documentos, histórico de evidências e integração com o Extrato Analítico | ⏳ Planejada |
| **P4** | Extrato Consolidado, classificação analítica e análise de possíveis não conformidades (incluindo estornos e reclassificações) | ⏳ Planejada |
| **P5** | Cadastro de gestões do síndico e documentação vinculada | ⏳ Planejada |
| **P6** | Verificação documental de possíveis isenções do síndico | ⏳ Planejada |
| **P7** | Regras humanas, revisão final, testes de integração e validação geral | ⏳ Planejada |

### 1.1 Conflito de numeração resolvido

A seção 5.1 do `PLANO_IMPLEMENTACAO_E5_4_P1.md` propôs provisoriamente: P2 = interface da coluna Documentação, P3 = relatório de não conformidades, P4 = integração de evidências/classificação. **Essa numeração fica revogada** pela sequência oficial acima. Os escopos não foram perdidos — foram **reorganizados**:

| Escopo antigo (P1 §5.1) | Destino na sequência oficial |
|-------------------------|------------------------------|
| Interface da coluna Documentação + destaque visual | P3 (central + integração com Extrato) e P4 (Extrato Consolidado) |
| Relatório de não conformidades (6 situações) | P4 |
| Evidências documentais → classificação analítica | P3 (histórico de evidências) e P4 (classificação analítica) |

Nenhuma funcionalidade foi duplicada ou descartada.

---

## 2. Escopo e critérios de conclusão por fase

### P1 — Vínculo N:N (CONCLUÍDA)
- **Entregue:** tabela `documento_lancamento`, FKs compostas, RESTRICT, RLS, 6 RPCs, auditoria estendida.
- **Critérios:** 21 pgTAP ok, 48 Python ok, drift limpo, migration idempotente, nenhuma escrita remota. ✅ Todos atendidos.

### P2 — Identificação automática de referências a documentos
- **Escopo:** extrair referências como `NF00244/25` do histórico dos lançamentos. Oferecer VISUALIZAR se o documento já existir; ANEXAR se não existir. Suportar tipos variados (NF, recibo, comprovante, boleto, contrato, OS). Evitar duplicidade física (hash). Preservar confirmação humana quando houver dúvida no vínculo.
- **Linguagem (decisão E5.6.1):** **TypeScript**, integrado à PWA React/Vite existente. Sem Python, sem servidor adicional, sem ferramentas externas para o usuário. Compatível com computadores e celulares.
- **Reutiliza:** `leitorExtrato.js` (`normalizarTexto`), `api.js` (`lerView`/`chamarRpc`), tabela `documento_lancamento` (P1), RPCs de envio, reconhecedor multicamadas (camada 3 — histórico).
- **Persistência própria:** nova tabela `referencia_documento` para referências identificadas (não usar `documento_lancamento` para referências não vinculadas).
- **Critérios de conclusão:** módulo TS compartilhado (sem segunda implementação); regex configurável com testes de falsos positivos; 19 testes (desktop/mobile/não bloqueio/idempotência); sugestões criadas como SUGERIDO via `fn_vincular_documento(origem='automatico')`; nenhuma sugestão auto-confirmada; botões CONDICIONADOS à existência do documento; nenhum arquivo duplicado; históricos byte-idênticos.

### P3 — Central de documentos, evidências e integração com Extrato Analítico
- **Escopo:** tela central de documentos; histórico de evidências por classificação (documental / inferência / decisão humana, com origem de cada campo); integração da coluna Documentação no Extrato Analítico com destaque visual e legenda consistente.
- **Reutiliza:** `ContasMapeadas.jsx` e `PainelEnvioDocumentos.jsx` (padrões de tela/upload), `fn_documentos_do_lancamento`, `fn_gerar_url_anexo`, `auditoria_tecnica`.
- **Critérios:** vínculos CONFIRMADO habilitam VISUALIZAR; ausência habilita ANEXAR; SUGERIDO exibe indicador de pendência; legenda visual sem sugerir erro confirmado; acessibilidade e leitura móvel; nenhuma inferência apresentada como fato.

### P4 — Extrato Consolidado, classificação analítica e não conformidades
- **Escopo:** aba EXTRATO consolidada (não reprodução do extrato bancário) com três conceitos separados e imutáveis: A) classificação original da administradora; B) classificação analítica do aplicativo; C) resultado da auditoria. Análise de possíveis não conformidades, incluindo estornos e reclassificações.
- **Reutiliza:** reconhecedor multicamadas E5.2E, pacote derivado E5.2E, dossiê E5.2F.
- **Regras críticas:** divergência ≠ erro; sequência "lançamento na conta Condomínio → estorno → relançamento na conta específica" deve ser reconhecida como **possível reclassificação**, nunca erro automático; usar valor, datas, histórico, fornecedor, contas e documentos como evidências; resultado = hipótese fundamentada com grau **qualitativo**; não ocultar estornos; não reescrever lançamentos; diferenciar 6 situações (POSSÍVEL NÃO CONFORMIDADE · EM ANÁLISE · NÃO CONFIRMADA · CONFIRMADA · REGULARIZADA PELA ADMINISTRADORA · RECLASSIFICAÇÃO IDENTIFICADA), sem confundir regularização da administradora com correção do aplicativo.
- **Critérios:** nenhum campo original sobrescrito; hipóteses com evidências e origem; nenhuma associação definitiva por coincidência de valor.

### P5 — Cadastro de gestões do síndico
- **Escopo:** tabelas `gestao_sindico` e `gestao_documento`; nome, início/fim do mandato, ata de eleição vinculada, documentos complementares, histórico de gestões anteriores.
- **Critérios:** ata comprova **mandato, não isenção**; documentação reutilizada durante a vigência sem novo anexo mensal; RLS por condomínio; nenhuma isenção presumida.

### P6 — Verificação documental de possíveis isenções
- **Escopo:** ao identificar lançamento relacionado ao síndico, consultar gestão vigente na data, documentação vinculada e autorização expressa (regulamento/deliberação de assembleia); apresentar evidências e solicitar confirmação humana.
- **Caso piloto:** DEC-07 (R$ 800,19, 1002↔1702, `VALOR REF.ISENCAO UNID. 000162`) permanece **pendente** — informação "duas últimas gestões sem pedido de isenção" é indício, não prova.
- **Critérios:** nenhuma isenção confirmada sem autorização documental expressa; DEC-07 não resolvida automaticamente.

### P7 — Regras humanas, revisão e validação final
- **Escopo:** tabela `regra_humana` com identificador, origem, critério, evidência, responsável, data, abrangência (lançamento/código/alias/fornecedor/regra contextual/competência/todas), situação e reversão; testes de integração e validação geral.
- **Critérios:** sugestão automática nunca vira regra validada sem confirmação; reversão cria novo registro sem apagar o anterior; `todas` somente com autorização expressa; bateria completa verde.

---

## 3. Dependências entre fases

```
P1 (concluída)
 ├── P2 (detecção de referências) ──► P3 (central + evidências + interface)
 │                                      │
 │                                      └──► P4 (Extrato + conformidades)
 └── P5 (gestões) ──► P6 (isenções) ──────┘
                                           │
                                           └──► P7 (regras humanas + validação)
```

| Fase | Depende de | Bloqueia |
|------|-----------|----------|
| P2 | P1 (vínculo N:N) | P3 |
| P3 | P2, P1 | P4 |
| P4 | P3 (evidências), reconhecedor E5.2E | P7 |
| P5 | P1 (documentos) | P6 |
| P6 | P5, P4 (dossiê DEC-07) | P7 |
| P7 | Todas | — |

---

## 4. Funcionalidades já implementadas (não duplicar)

| Funcionalidade | Onde |
|----------------|------|
| Vínculo N:N com status/origem/confiância/auditoria | P1 (migration + 6 RPCs) |
| FKs compostas anti-cross-tenant e RESTRICT | P1 |
| RLS enable+force+revoke triplo na nova tabela | P1 |
| Auditoria técnica integrada (`fn_auditoria_tecnica`) | P1 (estendida) |
| Reconhecimento 5 camadas e duas confianças separadas | E5.2E |
| Pacote derivado de carga com rastreabilidade | E5.2E |
| Dossiê com 11 decisões + proposta com 37 | E5.2F / E5.2D |
| Especificações de central, evidências, gestões e isenção | E5.3 |
| Tabelas `documentos`/`anexos`, buckets privados, RPCs de envio | Fase 0 / E3 |

---

## 5. Lacunas ainda existentes

| # | Lacuna | Fase que resolve |
|---|--------|------------------|
| 1 | Extração de `NF00244/25` nos históricos | P2 |
| 2 | Botões VISUALIZAR/ANEXAR e central de documentos | P3 |
| 3 | Histórico de evidências por classificação | P3 |
| 4 | Extrato Consolidado com 3 conceitos separados | P4 |
| 5 | Análise de não conformidades e estornos/reclassificações | P4 |
| 6 | Gestões do síndico e atas | P5 |
| 7 | Verificação documental de isenção (DEC-07) | P6 |
| 8 | Regras humanas com escopo e reversão | P7 |
| 9 | Decisões humanas (37 + 11) aguardando confirmação | P6/P7 (dependem do usuário) |
| 10 | ALTER no bucket para imagens / valor `ordem_servico` / `data_fim` nula | Decisões técnicas pendentes |

---

## 6. Riscos e pontos que exigem decisão humana

| Risco/Decisão | Natureza |
|---------------|----------|
| Regex de NF com falsos positivos | Mitigar com evidência combinada + revisão (P2) |
| Destaque visual sugerir erro confirmado quando há suspeita | Legenda cuidadosa (P3/P4) |
| Confundir regularização da administradora com correção do app | Regras explícitas (P4) |
| Presumir isenção ou ausência dela sem evidência | Nunca presumir (P5/P6) |
| Sugestão automática virar regra validada | Exigir confirmação (P7) |
| DEC-07 (R$ 800,19) e associação BENFEITORIAS | Decisões humanas pendentes |
| Preservação das 145 entradas preexistentes | Verificar antes de cada fase |
| Migração de dados históricos para novas tabelas | Planejar separadamente |

---

## 7. Próxima fase recomendada

**P2 — Identificação automática de referências a documentos nos históricos dos lançamentos.**

Motivo: é a dependência direta da P3 (central e interface) e a forma mais rápida de entregar valor sobre a estrutura recém-concluída da P1, sem exigir decisões humanas pendentes. Requer autorização expressa.

---

## 8. Confirmação

Este roteiro é exclusivamente documental. Nenhuma implementação, migration, SQL, escrita em banco, classificação ou decisão humana foi alterada. Nenhum commit, push ou deploy foi executado.

**PARE — aguardando avaliação e autorização para iniciar P2.**
