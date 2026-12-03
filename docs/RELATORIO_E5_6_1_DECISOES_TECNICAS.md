# RELATORIO — E5.6.1: DECISÕES TÉCNICAS CONSOLIDADAS DA P2

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.6.1 — Consolidação das decisões técnicas da P2  
**Data:** 23/11/2026  
**Modo:** exclusivamente documental. **NENHUMA implementação.**  

---

## 1. Classificação final: APROVADA

A decisão arquitetural do proprietário foi registrada e integrada à especificação da P2: **o motor de reconhecimento será em TypeScript, integrado à PWA**, sem Python, sem servidor adicional e sem ferramentas externas para o usuário. As decisões derivadas foram consolidadas nos documentos desta fase.

---

## 2. Arquivos consultados

| Arquivo | Finalidade |
|---------|------------|
| `docs/ROTEIRO_EVOLUCAO_E5.md` | Sequência oficial P1-P7 |
| `docs/RELATORIO_E5_6_P2_AUDITORIA_ARQUITETURA.md` | Auditoria da P2 (Python) — base revisada |
| `docs/ESPECIFICACAO_E5_6_P2_IDENTIFICACAO_DOCUMENTOS.md` | Especificação anterior — adaptada para TS |
| `docs/MATRIZES_E_TESTES_E5_6_P2.md` | Matrizes e testes — revisadas |
| `front/package.json`, `front/vite.config.js` | Stack real: React 19, Vite 8, JavaScript, sem tsconfig |
| `front/src/lib/leitorExtrato.js` | Leitura no navegador + `normalizarTexto` — reutilizável |
| `front/src/lib/api.js` | `lerView`/`chamarRpc` — consulta com RLS |
| `front/src/lib/envioDocumentos.js`, `uploadObjeto.js` | Upload/hash no navegador |
| Migration `20261123000100_documento_lancamento.sql` | P1 — tabela e RPCs de vínculo |
| Especificações E5.3, relatório E5.5, diário | Contexto e requisitos aprovados |

---

## 3. Decisão arquitetural do proprietário (REGISTRADA)

> **O ANPEREZ Condomínios deve funcionar como aplicativo independente, acessível pelo navegador em computadores e celulares, sem exigir instalação de ferramentas adicionais.**

**Motor de reconhecimento da P2: TYPESCRIPT, integrado à PWA.**

Não deverá exigir: instalação de Python; servidor Python adicional; execução de scripts externos; instalação de ferramentas de processamento; dependência de computador específico.

---

## 4. Decisões consolidadas

| # | Decisão | Justificativa |
|---|---------|---------------|
| D1 | Motor em **TypeScript** no front (não Python) | Decisão do proprietário; elimina dependências externas |
| D2 | Reutilizar `leitorExtrato.js` e `normalizarTexto` | Já rodam no navegador; evita segunda implementação |
| D3 | Consulta de documentos via `lerView`/`chamarRpc` (RLS) | Já respeita isolamento por condomínio |
| D4 | Nova tabela `referencia_documento` para o reconhecimento | **Não** usar `documento_lancamento` para referências não vinculadas (P1 é só vínculo) |
| D5 | Referência ≠ vínculo | Só DOCUMENTO_ENCONTRADO com 2 evidências gera vínculo SUGERIDO via `fn_vincular_documento(origem='automatico')` |
| D6 | 8 estados de reconhecimento, separados dos 3 estados de vínculo da P1 | Evita confusão semântica |
| D7 | Nenhuma correspondência confirmada automaticamente | Regra inviolável |
| D8 | Reprocessamento por upsert (idempotência) | Chave: `(condomínio, lançamento, referência normalizada, posição)` |
| D9 | Processamento assíncrono/não bloqueante | Web Worker se necessário; interface responsiva |
| D10 | Regras e testes compartilhados em um único módulo TS | Evita duplicação entre leitura de extrato e reconhecimento |
| D11 | Adotar TypeScript de forma incremental no Vite 8 | Sem reescrever o app; módulos novos em `.ts`, compatíveis com `.js` existentes |
| D12 | Separação FK/estado: `referencia_documento` referencia `lancamentos`; vínculo permanece em `documento_lancamento` | Integridade e clareza de responsabilidades |

---

## 5. Impacto na arquitetura atual

| Área | Impacto |
|------|---------|
| Stack | Vite 8 já suporta TS via esbuild; aberto `tsconfig.json` + `allowJs` — **a decidir na implementação** (decisão técnica pendente D11) |
| Módulos novos | `front/src/lib/reconhecimento/` (extrator, normalizador, correspondência, estados) em TypeScript |
| Reuso | `leitorExtrato.js`, `api.js`, `envioDocumentos.js` — sem reescrita |
| Banco | Nova tabela `referencia_documento` (proposta na E5.6.1), RLS/force/revoke triplo, RPCs de escrita do reconhecimento |
| P1 | **Nenhuma alteração** em `documento_lancamento` ou suas RPCs |
| Testes | Vitest + jsdom (já configurado); testes de navegador e reprocessamento |
| PWA | Sem novo runtime; bundle cresce com o módulo TS, dividido em chunk próprio |

---

## 6. Riscos e decisões pendentes

| Item | Tipo | Encaminhamento |
|------|------|----------------|
| Configuração TS no Vite (tsconfig, allowJs, vite.config) | Técnica | Decidir na implementação (D11) |
| Web Worker vs processamento síncrono leve | Técnica | Medir com os 575 lançamentos; Worker se bloquear UI |
| `NF 99` (número curto) | Risco | Critérios rigorosos (2 evidências) |
| NFS-e/recibo/OS sem exemplos reais | Risco | Prever padrões, validar futuro |
| `REPO` maiúsculo no vite.config local | Risco conhecido (E3) | Já documentado; não alterar nesta fase |
| DEC-07 e decisões humanas | Pendente | Não afetadas pela P2 |
| Bucket imagens / `ordem_servico` / `data_fim` | Técnica (E5.3) | Não bloqueia P2 |

---

## 7. Confirmação

Nenhuma implementação, migration, SQL, escrita em banco, cadastro, vínculo, alteração de classificação ou decisão humana foi realizada. Nenhum `git add`, commit, push, reset ou clean executado. Todos os arquivos preexistentes preservados.
