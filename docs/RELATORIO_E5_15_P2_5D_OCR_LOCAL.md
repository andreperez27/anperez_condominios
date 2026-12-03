# RELATÓRIO — E5.15 / P2.5d: OCR LOCAL SOB DEMANDA

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.15 / P2.5d — implementação local autorizada (Frente A)  
**Data:** 24/11/2026  
**Classificação:** **APROVADA**

> Valores e documentos reais não são citados neste relatório, conforme `AGENTS.md`.

---

## 1. O que foi implementado

Módulo `front/src/lib/ingestao/reconhecerOcr.ts`, integrado à API em `index.ts`, com:

- OCR **local** via `tesseract.js@7.0.0` e modelo **português** `@tesseract.js-data/por@1.0.0` (variante `4.0.0_best_int`, ≈1,4 MB).
- Caminhos de `langPath`, `corePath` e `workerPath` apontando para arquivos **locais** do próprio app — nenhum serviço externo em tempo de execução.
- Seleção automática das páginas a partir de `resultadoTexto.paginasQuePrecisamOcr`, produzido pela P2.5c.
- Progresso por página, `AbortSignal` para cancelamento antes da primeira e entre páginas, e `worker.terminate()` em `finally`.
- PDF original preservado: o módulo recebe imagens já renderizadas e nunca escreve no arquivo.
- Adaptador puro `mapearOcrParaRegistroExtracao()` compatível com `documento_extracao`, com `tipo_processamento = 'ocr'` e metadados que identificam a origem OCR.
- Nenhuma gravação em banco, nenhuma RPC criada, nenhuma tela de conferência implementada.

## 2. Estados técnicos

| Estado | Significado |
|---|---|
| `CONCLUIDA` | Texto OCR acima do limiar |
| `SEM_TEXTO` | Nenhum texto reconhecido na imagem |
| `TEXTO_INSUFICIENTE` | Texto reconhecido abaixo do limiar |
| `FALHA` | Erro no worker/página |
| `CANCELADO` | Interrupção pelo usuário |
| `PARCIAL` (documento) | Mistura de sucesso e falha/insuficiência |

Nenhum estado é decisão humana ou confirmação de vínculo.

## 3. Testes

| Verificação | Resultado |
|---|---|
| `ocr_local.test.ts` — 16 cenários com worker simulado | ✅ **16/16** |
| `ocr_local_real.test.ts` — OCR real com PNG sintético e modelo local | ✅ **1/1** |
| `npm run check:tipos` | ✅ OK |

Cenários: seleção por `paginasQuePrecisamOcr`, idioma `por`, caminhos locais (sem `http(s)`), progresso, cancelamento (antes e entre páginas), liberação do worker, preservação das imagens, reprocessamento sem sobrescrita, falha, texto vazio/curto, compatibilidade com `documento_extracao`, isolamento (sem tenant) e ausência de metadados humanos.

## 4. Impacto e dependências

- Novas dependências de produção: `tesseract.js`, `@tesseract.js-data/por`; dependência de desenvolvimento: `@types/node`.
- O módulo ainda não é importado pela aplicação, portanto o bundle atual não inclui o modelo/core. Quando integrado, devem ser carregados sob demanda.
- **Pendência para P2.5e:** RPC `SECURITY DEFINER` que resolva condomínio, documento, anexo, usuário e chave de execução no backend. Nenhuma RPC foi criada nesta etapa.

## 5. Confirmações

Nenhum SQL/migration, escrita em Supabase local/remoto, upload, alteração de documento original, classificação, decisão humana ou vínculo. Nenhum `git add`, commit, push, reset, clean ou deploy.

**PARE — não avançar sem nova autorização.**
