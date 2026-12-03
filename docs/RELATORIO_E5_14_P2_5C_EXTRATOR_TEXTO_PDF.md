# RELATÓRIO — E5.14 / P2.5c: EXTRATOR DE CAMADA TEXTUAL DE PDF

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.14 / P2.5c — implementação local autorizada  
**Data:** 24/11/2026  
**Modo:** TypeScript no navegador, sem OCR, sem banco, sem vínculo  
**Classificação final:** **APROVADA**

---

## 1. Classificação final

**APROVADA.** O extrator funciona em PDFs sintéticos com camada textual, preserva a numeração das páginas, identifica páginas sem texto, é cancelável, não altera o original e passa em 16/16 testes novos, typecheck e build. Não houve regressão atribuível à implementação: as 7 falhas da bateria são exatamente as preexistentes em `dashboard_etapa_c.test.jsx`.

---

## 2. Auditoria inicial

| Verificação | Resultado |
|---|---|
| Repositório / branch / HEAD | `G:\Anperez_Condominios` / `main` / `dbb4343` |
| Entradas Git iniciais | 180 |
| Frontend | React 19, Vite 8, TypeScript 5.9, Vitest 3 — todos já presentes |
| `tsconfig.json` | `include` limitado a `reconhecimento` e testes — ampliado para `ingestao` |
| `vite.config.js` | jsdom, `globals`, setup; `?url` suportado pelo Vite |
| Estruturas P2.5b | `documento_extracao` com `estado` em `CONCLUIDA/PARCIAL/FALHA/ILEGIVEL`, `resultado` em `SUCESSO/FALHA`, `metodo`, `versao_extrator`, `pagina`, `texto_extraido`, `metadados_extraidos`, `mensagem_erro` |
| RPCs disponíveis | **Nenhuma** RPC de extração/ingestão (`fn_*extracao*`, `fn_*ingestao*` = 0) |
| Fluxo de envio | `PainelEnvioDocumentos.jsx` → SHA-256 → Storage → `fn_registrar_envio_documento`; inalterado |
| Bibliotecas de PDF | Nenhuma — `package.json` só tinha Supabase, React, XLSX e ferramentas |

**Conclusão da auditoria:** não havia dependência redundante; foi necessário introduzir um leitor de PDF. Como não existe RPC de gravação, **nenhuma escrita em banco foi feita nesta etapa** — o resultado fica em memória e a dependência é registrada para a P2.5e.

---

## 3. Biblioteca escolhida e justificativa

**`pdfjs-dist@4.10.38`** (Mozilla, licença **Apache-2.0**, `engines: node >=20`).

| Critério | Justificativa |
|---|---|
| Necessidade | Nenhum leitor de PDF existia; `xlsx` lê planilhas, não PDF |
| Execução local | Roda no navegador com worker próprio; nenhum servidor, Python, Docker ou serviço externo |
| Camada textual | `getTextContent()` e `getOperatorList()` permitem distinguir texto, gráficos e páginas vazias sem renderizar imagem |
| Compatibilidade | Node 24 no ambiente local; build Vite 8 concluído; `npm audit --omit=dev`: **0 vulnerabilidades** |
| Tamanho | Núcleo minificado ≈ 398 KB; worker minificado ≈ 1,42 MB (medidos em `node_modules`). O módulo ainda **não é importado pela aplicação**, portanto o build atual não inclui esses arquivos; quando integrado, devem entrar por importação dinâmica/worker separado |
| Alternativas | `pdf-lib` não extrai texto; APIs nativas de OCR não são confiáveis entre navegadores; serviço externo é proibido pela D2 |

---

## 4. Arquivos criados e modificados

### Criados
| Arquivo | Finalidade |
|---|---|
| `front/src/lib/ingestao/tipos.ts` | Tipos de página, estados técnicos, opções, resultado e formato de persistência |
| `front/src/lib/ingestao/extrairTextoPdf.ts` | Extrator, classificação de páginas, cancelamento e adaptador para `documento_extracao` |
| `front/src/lib/ingestao/index.ts` | API pública do módulo |
| `front/src/lib/ingestao/ambiente.d.ts` | Declaração do import `*?url` do worker |
| `front/tests/extracao_texto_pdf.test.ts` | 16 testes com PDFs sintéticos gerados em memória |
| `docs/RELATORIO_E5_14_P2_5C_EXTRATOR_TEXTO_PDF.md` | Este relatório |

### Modificados
`front/package.json`, `front/package-lock.json` (dependência), `front/tsconfig.json` (escopo de tipagem), `docs/diario-de-bordo/2026-11-24.md`.

**Não modificados:** migrations, SQL, RPCs, policies, Storage, componentes React, módulos P2.1–P2.4, testes antigos.

---

## 5. Funcionamento da extração

1.Recebe `Blob | ArrayBuffer | Uint8Array` em memória — nunca um caminho de arquivo.
2. Valida tamanho (padrão 20 MB, igual ao bucket) e faz **cópia defensiva** dos bytes antes de entregá-los ao pdf.js (o worker desanexa o buffer original).
3. Abre o PDF com worker local, sem fontes externas (`useSystemFonts`).
4. Processa **uma página por vez**, na ordem original, preservando `pagina` (base 1).
5. Para cada página lê `getTextContent()` e `getOperatorList()`; classifica:
   - `CONCLUIDA` — texto ≥ limiar;
   - `TEXTO_INSUFICIENTE` — texto abaixo do limiar;
   - `SEM_CAMADA_TEXTO` — há operações gráficas e nenhum texto ( **pode precisar de OCR na P2.5d** );
   - `PAGINA_EM_BRANCO` — não há texto nem operações gráficas;
   - `FALHA` / `CANCELADO` — erro técnico ou interrupção.
6. Reporta progresso após cada página e verifica `AbortSignal` antes de cada etapa.
7. Libera página e worker em `finally`.
8. Deriva estado global técnico e fornece `mapearParaRegistroExtracao()` — adaptador puro para as colunas de `documento_extracao`, **sem condomínio, documento, usuário ou chave de execução**.

**Regra conservadora:** ausência de texto **nunca** é interpretada como página em branco sem examinar operações gráficas.

---

## 6. Estados implementados

| Estado | Onde | Significado |
|---|---|---|
| `CONCLUIDA` | página e documento | Texto extraído com sucesso |
| `PARCIAL` | documento | Mistura de páginas com e sem texto |
| `SEM_CAMADA_TEXTO` | página e documento | Conteúdo gráfico sem texto — candidato a OCR na P2.5d |
| `TEXTO_INSUFICIENTE` | página e documento | Texto abaixo do limiar |
| `PAGINA_EM_BRANCO` | página | Sem texto e sem gráficos |
| `INVALIDO` | documento | PDF corrompido/inválido |
| `PROTEGIDO` | documento | PDF com senha |
| `FALHA` | documento/página | Limite excedido ou erro técnico |
| `CANCELADO` | documento/página | Interrupção pelo usuário |

Todos são **técnicos**. Nenhum representa decisão humana, vínculo ou confirmação.

### Mapeamento para `documento_extracao` (P2.5e)

| Estado do extrator | `resultado` | `estado` (CHECK do banco) |
|---|---|---|
| `CONCLUIDA` | `SUCESSO` | `CONCLUIDA` |
| `PARCIAL`, `SEM_CAMADA_TEXTO`, `TEXTO_INSUFICIENTE`, `PAGINA_EM_BRANCO` | `SUCESSO` | `PARCIAL` |
| `FALHA`, `INVALIDO`, `PROTEGIDO`, `CANCELADO` | `FALHA` | `FALHA` + `mensagem_erro` |

---

## 7. Resultado dos testes

| Verificação | Resultado |
|---|---|
| Teste novo (16 cenários obrigatórios) | ✅ **16/16** |
| `npm run check:tipos` | ✅ OK |
| `npm run check:ambiente` | ✅ OK |
| Suíte completa do front | ⚠️ **330 aprovados / 7 falhas preexistentes / 337 total** |
| `npm run build` | ✅ OK (`404.html` gerado) |
| `npm audit --omit=dev` | ✅ 0 vulnerabilidades |

Baseline anterior: 314/321. Com 16 testes novos: 330/337. As 7 falhas são exatamente `dashboard_etapa_c.test.jsx` (`Conta Investimento BTG` e competência sem balancete), **não corrigidas nem alteradas**. Nenhum teste antigo foi modificado.

Os 16 cenários cobrem: texto em todas as páginas, misto, digitalizado, página em branco, texto insuficiente, múltiplas páginas, numeração, PDF inválido, protegido, cancelamento (antes e entre páginas), falha por limite, reprocessamento sem sobrescrita, preservação dos bytes, compatibilidade com `documento_extracao`, isolamento (resultado sem tenant) e ausência de metadados humanos.

---

## 8. Banco e integração

- **Nenhuma gravação:** não existe RPC de extração; o módulo não importa `supabase-js` e não recebe `condominio_id` nem `usuario_id`.
- O adaptador `mapearParaRegistroExtracao()` produz linhas compatíveis com os CHECKs da P2.5b; a futura RPC deve acrescentar tenant, documento, anexo, `chave_execucao` e resolvedor de usuário no backend.
- **P2.2/P2.3:** o texto extraído poderá alimentar futuramente identificação de NF/NFE/NFSE, número, fornecedor, data e valor — **nenhuma correspondência foi executada** nesta etapa.
- **P1:** nenhum vínculo criado; `documento_lancamento` intacto.

---

## 9. Limites de desempenho propostos

| Limite | Valor padrão | Justificativa |
|---|---:|---|
| Tamanho do arquivo | 20 MB | Mesmo limite do bucket `documentos` |
| Páginas por extração | 200 | Evita loop longo em celulares; páginas além disso não são processadas e o resultado vira `PARCIAL` |
| Texto mínimo por página | 20 caracteres | Abaixo disso, classificar como insuficiente em vez de concluído |
| Texto máximo por página | 200.000 caracteres | Evita estouro de memória; marca `textoTruncado` |
| Concorrência | 1 página por vez | Reduz pico de memória e mantém a interface responsiva |

Esses valores são **propostas técnicas**, não medições em dispositivos de referência. A medição em PC/celular está pendente para a P2.5g.

---

## 10. Pendências

### P2.5d — OCR
- Implementar OCR local sob demanda (D1), por página, usando `paginasQuePrecisamOcr`.
- Nenhuma página digitalizada foi convertida nesta etapa.
- Medir tempo/memória em dispositivos de referência (D8).

### P2.5e — persistência e RPCs
- Criar RPC `SECURITY DEFINER` que resolva `condominio_id`, `documento_id`, `anexo_id`, `registrado_por` e `chave_execucao` no backend (**nunca** recebidos do frontend).
- Confirmar a política de estados: hoje `PROTEGIDO`, `INVALIDO`, `CANCELADO` e `SEM_CAMADA_TEXTO` não são valores diretos do CHECK de `documento_extracao`; o adaptador propõe o mapeamento acima. Se for desejada fidelidade total, será necessária ampliação de enum/CHECK em migration autorizada.
- Integrar progresso/cancelamento à tela de conferência.

---

## 11. Estado do Git e confirmações

| Momento | Entradas |
|---|---|
| Inicial | 180 |
| Final | 183 (+3 entradas: 1 diretório novo `front/src/lib/ingestao/`, 1 teste e 1 relatório; `package.json`, `package-lock.json` e `tsconfig.json` já eram entradas modificadas antes desta etapa) |

Branch `main`, HEAD `dbb4343`. Nenhum `git add`, commit, push, reset, clean ou deploy.

Confirmo expressamente que nesta P2.5c:

- ❌ nenhuma migration foi criada ou executada; nenhum SQL de escrita foi rodado;
- ❌ nenhum acesso de escrita ao Supabase local ou remoto;
- ❌ nenhuma policy, RPC, função ou tabela do banco foi alterada;
- ❌ nenhum upload foi feito e nenhum documento original foi alterado;
- ❌ nenhum OCR, tela de conferência ou vínculo com lançamento foi implementado;
- ❌ nenhum lançamento, classificação ou decisão humana foi modificado;
- ✅ o Supabase **remoto** permaneceu intacto;
- ✅ `docs/DIARIO_DE_BORDO.md` foi preservado integralmente.

---

## 12. Encerramento

**P2.5c CONCLUÍDA — APROVADA.** O extrator textual está disponível como módulo puro e testado, pronto para a P2.5d (OCR local) e para a P2.5e (RPC de persistência com resolvedor de tenant no backend).

**PARE — aguardando autorização expressa. Não implementar OCR, não avançar para a P2.5d.**
