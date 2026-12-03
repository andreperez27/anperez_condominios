# RELATORIO — E5.6/P2: AUDITORIA DA ARQUITETURA PARA IDENTIFICAÇÃO AUTOMÁTICA DE DOCUMENTOS

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.6 / P2 — Auditoria e especificação (NÃO IMPLEMENTADO)  
**Data:** 23/11/2026  
**Modo:** exclusivamente auditoria e especificação.  

---

## 1. Diagnóstico da arquitetura atual

### 1.1 O que JÁ EXISTE e será reutilizado

| Capacidade | Onde | Estado |
|-----------|------|--------|
| Campo `documento` no registro extraído (RB./CB.) | `scripts/importador/parsers/extrato.py` (`_normalizar_historico`, `RE_DOCUMENTO`) | ✅ Extrai `RB.53708659` / `CB.00000015` — **não cobre NF** |
| Extração equivalente no front | `front/src/lib/leitorExtrato.js` (`extrairHistorico`) | ✅ regex `/\b(?:RB\|CB)\.(\d{5,12})\b/i` — **não cobre NF** |
| Campo `documento` no modelo JSON | `scripts/importador/estrutura_json.py` (`RegistroExtraido.documento`) | ✅ Já existe, preserva o número extraído |
| Parcela no histórico (sinal) | `reconhecimento_multicamadas.py` (`camada3_historico`) | ✅ Detecta "parcela identificada" — **não extrai número de NF** |
| Número de documento (sinal) | `reconhecimento_multicamadas.py` (`camada3_historico`) | ✅ Detecta `\bDOC:?\s*\d+` como sinal — **não normaliza nem busca** |
| Histórico original preservado | `estrutura_json.py` (`texto_origem`, `historico`) | ✅ Integral |
| Tabela N:N e RPCs de vínculo | Migration `20261123000100`, P1 | ✅ `fn_vincular_documento` (origem automático/manual), `fn_confirmar_vinculo`, `fn_rejeitar_vinculo`, `fn_documentos_do_lancamento`, `fn_lancamentos_do_documento`, `fn_documentos_sem_lancamento` |
| Estados do vínculo | P1 | ✅ SUGERIDO / CONFIRMADO / REJEITADO |
| Anti-duplicação de vínculo | P1 | ✅ `UNIQUE (documento_id, lancamento_id)` + `on conflict` |
| Anti-cross-tenant | P1 | ✅ FKs compostas + validação na RPC |
| Auditoria | P1 | ✅ `fn_auditoria_tecnica()` estendida para `documento_lancamento` |
| Catálogo de tipos de documento | `tipo_documento` enum | ✅ nota_fiscal, boleto, comprovante, contrato, ata, anexo, outro |
| Campos de busca em `documentos` | Migration 009 | ✅ `numero`, `fornecedor`, `cnpj`, `data_documento`, `valor`, `hash_sha256`, `caminho` |
| Buckets privados | `documentos`, `anexos` | ✅ policies por prefixo de condomínio; URL assinada via `fn_gerar_url_anexo` |
| RPC de envio/consulta | `fn_consultar_envio_documento`, `fn_registrar_envio_documento` | ✅ Base para ANEXAR (quando não encontrado) |
| RLS e isolamento | Todas as tabelas | ✅ enable+force, revoke triplo, `fn_e_membro` por condomínio |
| Catálogo de competências de documento | `config_documentos_esperados` | ✅ configuração por condomínio/tipo |

### 1.2 O que NÃO EXISTE — a developar na P2

| Lacuna | Detalhe |
|--------|---------|
| Extração de `NF00244/25` e variantes | Nenhum parser extrai NF, NFS-e, recibo, contrato ou ordem de serviço |
| Normalização de identificadores documentais | `texto.py` normaliza texto para comparação, mas não há normalizador de NF (série/número/exercício) |
| Busca de documento por número/fornecedor/valor | `fn_consultar_envio_documento` busca por **hash+competência+tipo** (fluxo de envio web), não por número de NF |
| Classificação do resultado do reconhecimento | Não há estados para "referência identificada / documento encontrado / provável / múltiplos candidatos / não encontrado / ambíguo / inválido / aguardando confirmação" |
| Criação automática de vínculo SUGERIDO a partir de referência | `fn_vincular_documento` existe, mas ninguém a chama com a referência extraída |
| Distinguir referência de vínculo | Hoje `RegistroExtraido.documento` é só o número extraído; não há estrutura para o *resultado do reconhecimento* |
| Idempotência do reconhecimento | Reexecutar o reconhecimento sobre o mesmo lançamento não está definido |
| Regras de correspondência (exato/provável/conflito) | Não há matriz de regras |

### 1.3 Evidências dos históricos reais (piloto 2025-05)

Foram varridos os 575 lançamentos do extrato de maio/2025:

| Padrão | Ocorrências | Exemplos reais |
|--------|------------:|----------------|
| `NF` no histórico | 16 | `NF 99`, `NF 653`, `NF 164873`, `ISS NF 38580`, `VEDRAGA SERVICOS LTDA NF 38580` |
| `Doc:` / `Num. Doc:` | 15 | `Doc: 1415 - Fornecedor: NADO AZUL PISCINAS LTDA - Parcela 1/13`, `Num. Doc: 5466`, `Num. Doc: 377895` |
| `CONTRATO` | presentes | `VISITA TECNICACONTRATO 2046`, `CONFORME CONTRATO 01 ZELADOR` |
| `RB.`/`CB.` (já extraído) | 502 | `RB.47895370`, `CB.00000015` |

**Observações críticas para as regras:**
- `NF 99` e `NF 51` são números **curtos** — não podem ser tratados como "qualquer sequência numérica"; exigem contexto (fornecedor/valor).
- `ISS NF 38580 VEDRAGA...` e `VEDRAGA SERVICOS LTDA NF 38580` são **o mesmo documento** com formatação differente — normalização obrigatória.
- `Doc: 1415` aparece com parcelas 1/13 e 3/13 — **mesmo número, lançamentos diferentes** (parcelamento), não duplicata.
- `NF 164873` (TECHEM) e `NF 164324` (TECHEM) — fornecedor igual, números diferentes.
- Números semelhantes (`1415` em Doc: e parte de outros números) reforçam: **não associar apenas por coincidência numérica**.

### 1.4 Arquivos consultados

`docs/ROTEIRO_EVOLUCAO_E5.md`, `docs/RELATORIO_E5_5_CONSOLIDACAO_ROTEIRO.md`, especificações e relatórios E5.3, planejamento/implementação E5.4 P1, `docs/RELATORIO_E5_4_P1_IMPLEMENTACAO.md`, migration `20261123000100_documento_lancamento.sql`, tabelas `documentos`/`anexos`/`lancamentos`/`documento_lancamento`, `scripts/importador/parsers/extrato.py`, `scripts/importador/reconhecimento_multicamadas.py`, `scripts/importador/estrutura_json.py`, `front/src/lib/leitorExtrato.js`, testes `27_documento_lancamento.test.sql`, JSON do piloto 2025-05.

---

## 2. Classificação da auditoria: APROVADA

A arquitetura foi integralmente examinada. A P1 fornece a base (vínculo N:N, estados, RPCs, auditoria, segurança); a P2 precisa acrescentar a **camada de extração e correspondência de referências documentais**, sem duplicar o que já existe. Nenhuma funcionalidade implementada na P1 foi considerada ausente.

---

## 3. Confirmação

Nenhuma implementação, migration, SQL, escrita em banco, criação de vínculo (nem local), cadastro de documento, alteração de classificação ou decisão humana foi realizado. Nenhum `git add`, commit, push, reset ou clean executado.
