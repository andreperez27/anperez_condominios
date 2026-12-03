# ESPECIFICAÇÃO ARQUITETURAL — MOTOR DE RECONHECIMENTO TYPESCRIPT (E5.6.1/P2)

**Projeto:** ANPEREZ Condomínios  
**Fase:** E5.6.1 — Especificação (NÃO IMPLEMENTADO)  
**Data:** 23/11/2026  

---

## 1. Objetivo

Especificar o motor de identificação automática de referências documentais em **TypeScript**, integrado à PWA React/Vite existente, executável em navegador de computador e celular sem dependências externas.

---

## 2. Stack atual (verificada)

| Item | Estado |
|------|--------|
| React | 19.2.0 |
| Vite | 8.x |
| Linguagem | **JavaScript** (`.js`/`.jsx`), sem `tsconfig.json` |
| Testes | Vitest 3 + jsdom 25 |
| Supabase | `@supabase/supabase-js` 2.47.10 |
| Planilhas | SheetJS 0.20.3 (`.xls`/`.xlsx`) no navegador |
| PWA | Build estático em subdiretório (`base` no `vite.config.js`) |

**Decisão:** adotar TypeScript **incrementalmente**. Vite 8 transforma TS via esbuild sem configuração adicional; criar `tsconfig.json` com `allowJs: true` permite módulos `.ts` novos conviverem com `.js` existentes. Nenhuma reescrita do app.

---

## 3. Estrutura de módulos (proposta — a criar na implementação)

```
front/src/lib/reconhecimento/
├── tipos.ts              # ReferenciaDocumental, EstadoReconhecimento, Evidencia
├── normalizar.ts         # normalizarReferencia(), chave estável (reusa normalizarTexto)
├── extrair.ts            # extrairReferencias(historico): regex + posição + texto original
├── padroes.ts            # tabela de padrões (NF, NFS-e, REC, RB/CB, contrato, OS, Doc:)
├── corresponder.ts       # comparar com documentos (número + tipo + fornecedor + valor + data)
├── estados.ts            # 8 estados + transições (sem auto-confirmação)
├── reconhecer.ts         # orquestrador: extrair → normalizar → consultar → classificar
├── persistencia.ts       # upsert em referencia_documento via RPC
└── index.ts              # API pública do módulo
```

**Reuso obrigatório:** `normalizarTexto` de `leitorExtrato.js`; `lerView`/`chamarRpc` de `api.js`. Não duplicar essas funções.

---

## 4. Fluxo de execução (navegador)

```
histórico do lançamento (texto original)
   │
   ├─ extrairReferencias()  → referências candidatas (com posição e texto original)
   │
   ├─ normalizarReferencia() → chave normalizada (NF 38580 ≡ NF38580)
   │
   ├─ lerView('documentos', colunas explícitas, {condominioId, filtros})  [respeita RLS]
   │     └─ busca por número normalizado + tipo + fornecedor/valor/date
   │
   ├─ corresponder() → classifica: exato / provável / múltiplos / não encontrado / ambíguo
   │
   ├─ estados.map() → um dos 8 estados (nunca CONFIRMADO automático)
   │
   ├─ persistencia.upsert() → RPC fn_registrar_referencia_documento (a criar)
   │
   └─ (se DOCUMENTO_ENCONTRADO com 2 evidências)
         └─ chamarRpc('fn_vincular_documento', {origem:'automatico'}) [P1] → vínculo SUGERIDO
```

**Não bloquear a interface:** o reconhecimento roda de forma assíncrona. Se a medição com os 575 lançamentos do piloto mostrar bloqueio, extrair para **Web Worker** (`reconhecimento.worker.ts`) — decisão técnica condicional na implementação.

---

## 5. Consulta a documentos e RLS

- Usar `lerView('documentos', 'id, numero, fornecedor, data_documento, valor, tipo, hash_sha256, caminho', { condominioId })`.
- `api.js` já aplica `.eq('condominio_id', condominioId)` — isolamento garantido pelo RLS do banco.
- **Nunca** confiar apenas no filtro do cliente: o RLS é a barreira real.
- Colunas explícitas (nunca `select=*`), conforme convenção do `api.js`.
- Nenhuma credencial no bundle; `VITE_` apenas chave publicável.

---

## 6. Persistência do reconhecimento (proposta — SEM migration nesta etapa)

### 6.1 Tabela `public.referencia_documento`

```
id                     uuid PK default gen_random_uuid()
condominio_id          uuid NOT NULL → condominios(id) ON DELETE RESTRICT
lancamento_id          uuid NOT NULL → lancamentos(id) ON DELETE RESTRICT
texto_origem           text NOT NULL          -- trecho exato do histórico
posicao_historico      integer NOT NULL       -- índice no histórico
referencia_normalizada text NOT NULL          -- chave normalizada
tipo_documental        text                   -- NF | NFS-e | REC | BOLETO | CONTRATO | OS | OUTRO
numero                 text                   -- número extraído
serie                  text
exercicio              smallint               -- 2025 de "/25"
estado                 text NOT NULL CHECK IN (8 estados)
documentos_candidatos  jsonb                  -- ids + motivos (sem duplicar documentos)
evidencias             jsonb                  -- origem de cada evidência
processado_em          timestamptz NOT NULL DEFAULT now()
versao_regras          text NOT NULL          -- ex.: '2026-11-23.1'
revisao_situacao       text NOT NULL DEFAULT 'AGUARDANDO'
revisado_por           uuid → perfis(id)
revisado_em            timestamptz

UNIQUE (condominio_id, lancamento_id, referencia_normalizada, posicao_historico)
```

**Relações:** `condominio_id` + `lancamento_id` com FKs compostas `(id, condominio_id)` nas tabelas pai (padrão P1). **Nenhuma FK para `documentos`** — candidatos ficam em `jsonb` (são sugestões, não vínculos).

**Segurança:** `enable` + `force` RLS; `revoke` triplo; policy de leitura auditor/síndico/conselho; escrita somente via RPC `SECURITY DEFINER` com papel por condomínio; trigger `fn_auditoria_tecnica()` estendido (lista positiva: condominio_id, lancamento_id, estado, documentos_candidatos, revisao_situacao, revisado_por, versao_regras).

**Idempotência:** UNIQUE composta + `on conflict` na RPC → reprocessar não duplica.

### 6.2 Separação de responsabilidades

| Tabela | Representa | Não representa |
|--------|-----------|----------------|
| `referencia_documento` (nova) | referência extraída + reconhecimento + revisão | vínculo documental |
| `documento_lancamento` (P1) | vínculo documental (SUGERIDO/CONFIRMADO/REJEITADO) | referência ainda não vinculada |

---

## 7. Reuso de regras e testes

- `padroes.ts` é a **única** fonte de regex; `leitorExtrato.js` passa a importar `extrairReferencias` (ou reexportar), eliminando a duplicação RB/CB.
- Testes Vitest compartilhados cobrem o módulo TS uma única vez; o front consome a mesma API.
- `versao_regras` na tabela permite rastrear qual versão do `padroes.ts` produziu cada reconhecimento.

---

## 8. Compatibilidade PWA

- Nenhum runtime novo no navegador (TypeScript compila para JS no build).
- Funciona em computadores e celulares; sem install prompt, sem servidor.
- Datas e valores normalizados localmente (sem dependência de locale do servidor).
- Processamento assíncrono; fallback Web Worker se medido bloqueio.
- Bundle em chunk próprio via `manualChunks` do `vite.config.js`.

---

## 9. Confirmação

Especificação produzida sem implementação. Nenhuma migration, SQL, escrita em banco, cadastro, vínculo, alteração de classificação ou decisão humana foi realizado.
