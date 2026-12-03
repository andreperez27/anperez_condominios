# ESPECIFICAÇÃO — CADASTRO DE GESTÕES, MODELO DE DADOS, SEGURANÇA E PLANO DE IMPLEMENTAÇÃO (FASE E5.3)

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.3 — Especificação (NÃO IMPLEMENTADO)  
**Data:** 23/11/2026  

---

## 1. Cadastro de gestões do síndico (detalhamento)

### 1.1 Dados cadastrais

| Campo | Tipo | Observação |
|-------|------|------------|
| nome_sindico | text | Nome do síndico da gestão |
| data_inicio | date | Início do mandato |
| data_fim | date | Fim do mandato (pode ser nulo se em curso — a decidir) |
| ata_eleicao | vínculo a `documentos` | Ata de eleição (tipo `ata`) — evidência do mandato |
| documentos_complementares | N:N via `gestao_documento` | Regulamento, assembleias, autorizações |
| ativa | boolean | Gestão vigente |
| condominio_id | uuid | Filtro de tenant obrigatório |

### 1.2 Regra de isenção — informação do responsável

> **"Nas duas últimas gestões não houve pedido de isenção."**

Interpretação para a especificação:
- É uma **informação prestada pelo responsável**, não uma prova documental.
- Não autoriza presumir isenção em nenhuma gestão.
- A ausência de pedido nas duas últimas gestões é um **indício** a favor da hipótese de erro de classificação em DEC-07 — mas não uma confirmação.
- A ata de eleição comprova eleição e período; **não concede benefício**.
- Autorização de isenção exige previsão regulamentar ou deliberação de assembleia (documento específico, vinculado à gestão).

### 1.3 Fluxo de verificação (reforço)

```
Lançamento com histórico "ISENCAO"/"SINDICO"
  → buscar gestão vigente na data do lançamento
  → listar documentos da gestão (ata + complementares)
  → procurar autorização EXPRESSA de isenção
      → se encontrada: apresentar evidência + solicitar confirmação
      → se não encontrada: apresentar "sem autorização documental" + manter pendente
  → NUNCA confirmar automaticamente
```

A documentação da gestão é reutilizada nos lançamentos seguintes enquanto vigente — sem exigir novo anexo mensal (o vínculo é com a gestão, não com o mês).

---

## 2. Modelo de dados completo proposto (novo — sem duplicação)

| Tabela | Finalidade | Relaciona-se com | Substitui algo? |
|--------|-----------|------------------|-----------------|
| `documento_lancamento` | Vínculo N:N documento ↔ lançamento | documentos, lancamentos | Não (L1: `documentos.lancamento_id` é 1:1) |
| `evidencia_classificacao` | Origem de cada informação da classificação | lancamentos | Não (complementa auditoria_tecnica) |
| `gestao_sindico` | Gestões do síndico | condominios, documentos (ata) | Não (nova) |
| `gestao_documento` | Documentos complementares da gestão | gestao_sindico, documentos | Não (nova) |
| `regra_humana` | Decisões validadas com escopo/reversão | condominios, (referências) | Não (nova) |

**Tabelas reutilizadas sem alteração estrutural:** `documentos`, `anexos`, `fontes_importacao`, `lancamentos`, `auditoria_tecnica`, `auditoria_log`, `contas_origem`, `rubrica_aliases`, `fundos`, `unidades`, `perfis`, `membros`.

**Enum reutilizado:** `tipo_documento` (já cobre nota_fiscal/boleto/comprovante/contrato/ata/anexo/outro).

**Storage reutilizado:** buckets `documentos` e `anexos` — eventual ALTER apenas para imagens (decisão futura).

---

## 3. Requisitos de segurança e RLS

Para **todas** as novas tabelas:

1. `alter table ... enable row level security;`
2. `alter table ... force row level security;`
3. `revoke all on table ... from public, anon, authenticated;`
4. Filtro de tenant explícito: `condominio_id = ...` via `fn_condominios_do_usuario()`.
5. Policies de leitura por papel: auditor/síndico/conselho (nominal), leitor (agregado, sem dado sensível).
6. Funções `SECURITY DEFINER`: `set search_path = public, pg_temp`, owner `app_owner`, revoke triplo + grant a `authenticated`, validação de papel **por condomínio** (`fn_e_membro`), sem SQL dinâmico.
7. auditoria: toda escrita nas novas tabelas gera `auditoria_tecnica` (trigger genérico já existente, estendido com lista positiva de campos).
8. Storage: reutilizar policies por prefixo; **nunca** URL publicada; URLs assinadas curtas via `fn_gerar_url_anexo`.
9. Nenhuma credencial/secret em código; nenhuma service_role no front.

---

## 4. Plano de implementação por etapas (proposto — não executar)

| Etapa | Conteúdo | Dependência | Risco |
|-------|----------|-------------|-------|
| **P1** | Tabela `documento_lancamento` + RPCs `vincular`, `desvincular`, `listar_vinculos`; estender `auditoria_tecnica` | Nenhuma (reuso de documentos/lancamentos) | Baixo |
| **P2** | Extração de referência de NF no histórico + botões VISUALIZAR/ANEXAR no Extrato Analítico | P1 + RPCs de envio existentes | Médio (regex) |
| **P3** | Tabela `evidencia_classificacao` + RPC `listar_evidencias`; painel no Extrato Analítico | Motor multicamadas E5.2E | Médio |
| **P4** | Tabelas `gestao_sindico` + `gestao_documento` + RPC `gestao_vigente` | P1 (vínculo com documentos) | Médio |
| **P5** | Verificação de isenção com base em gestão + documentos; integração DEC-07 | P4 + dossiê E5.2F | Alto (decisão humana) |
| **P6** | Tabela `regra_humana` + RPCs aprovar/rejeitar/reverter com escopo | P3 + P5 | Alto (regras) |
| **P7** | Testes pgTAP + e2e; drift de grants; varredura de segurança | Todas | Baixo |

**Regra de ouro do plano:** nenhuma etapa promove classificação ou confirma DEC-07 automaticamente; todas as decisões humanas permanecem pendentes até autorização expressa.

---

## 5. Riscos, dependências e decisões que exigem confirmação humana

| # | Item | Tipo | Encaminhamento |
|---|------|------|----------------|
| 1 | ALTER no bucket `documentos` para imagens | Decisão técnica | Autorização futura |
| 2 | Novo valor `ordem_servico` no enum | Decisão técnica | Autorização futura |
| 3 | Data_fim nula para gestão em curso | Decisão de modelo | Autorização futura |
| 4 | Regex de NF (falsos positivos) | Risco | Evidência combinada + revisão |
| 5 | DEC-07 — isenção R$ 800,19 | **Decisão humana** | Aguardando documento + confirmação |
| 6 | BENFEITORIAS — associação | **Decisão humana** | Aguardando documento + confirmação |
| 7 | 37 decisões E5.2D + 11 E5.2F | **Decisão humana** | Todas pendentes |
| 8 | Migração de dados históricos para novas tabelas | Risco | Planejar separadamente |
| 9 | Preservação dos 44 itens preexistentes | Risco | Verificar antes de cada implementação |

---

## 6. Conclusão da especificação

As duas capacidades foram especificadas apoiando-se integralmente na arquitetura existente: Storage e tabelas de documentos/anexos, auditoria híbrida, reconhecedor multicamadas, RPCs de envio e padrões de tela do frontend. As lacunas identificadas (L1-L7) exigem novas estruturas **complementares**, não duplicadas.

A diretriz de independência do mapa da administradora foi respeitada: o reconhecimento combina código, descrição, histórico, documentos, padrões anteriores e decisões humanas — com o mapa da administradora como fonte complementar.

**NENHUMA decisão humana foi confirmada. NENHUMA implementação foi executada.**

---

*Fim das especificações E5.3. Aguardando autorização para a próxima fase.*
