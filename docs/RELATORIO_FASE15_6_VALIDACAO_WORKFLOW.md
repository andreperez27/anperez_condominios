# FASE 15.6 — Proteção do workflow de publicação

**Data:** 19/11/2026
**Classificação:** **APROVADA**
**Escopo:** cópia isolada de desenvolvimento. Nenhuma operação remota.

---

## 1. Problema encontrado (R-01)

A FASE 15.5 identificou que `.github/workflows/publicar.yml` seguia direto da
etapa `npm run check:segredos` para `npm run build`. O script
`verifica-front.mjs` examina apenas o **código-fonte** — ele não lê
`VITE_SUPABASE_URL` nem `VITE_SUPABASE_ANON_KEY`. Consequência: com as variáveis
ausentes ou vazias, o build terminava com `EXIT=0` e o app era publicado com
strings vazias; o cliente Supabase só emitia `console.error` em tempo de
execução. O workflow consideraria a publicação bem-sucedida.

---

## 2. Auditoria prévia

### 2.1 Cliente Supabase

`front/src/lib/supabaseClient.js` usa `import.meta.env.VITE_SUPABASE_URL` e
`import.meta.env.VITE_SUPABASE_ANON_KEY` diretamente em `createClient()`. A
ausência das variáveis gera apenas aviso no console — não há falha de build.

### 2.2 Formato de chave efetivamente suportado

Não foi presumido que "chave não vazia" fosse chave pública válida. A
investigação local apurou:

| Fonte | Constatação |
|---|---|
| Supabase CLI `2.107.0` (`supabase status -o env`, somente tipo e tamanho) | `ANON_KEY` = JWT legado (153 caracteres, `alg=HS256`, `typ=JWT`, `role=anon`, sem claim `ref`); `PUBLISHABLE_KEY` = `sb_publishable_…` (46 caracteres); `SECRET_KEY` = `sb_secret_…`; `SERVICE_ROLE_KEY` = JWT com `role=service_role` |
| `@supabase/supabase-js` `2.119.0` instalado | reconhece `sb_publishable_` como chave nova e `sb_secret_` como chave secreta; ambas são enviadas no cabeçalho `apikey`, nunca como Bearer |

Nenhum valor de chave foi impresso, copiado ou registrado — apenas prefixos,
tipos e comprimentos.

---

## 3. Arquivos modificados

| Arquivo | Alteração |
|---|---|
| `front/scripts/validar-producao.js` | **novo** — validador puro + entry point de CLI |
| `front/tests/validar-producao.test.js` | **novo** — 17 testes dos cenários obrigatórios |
| `front/package.json` | novo script `check:producao` |
| `.github/workflows/publicar.yml` | nova etapa `Validar configuracao de producao` antes do build |

O arquivo foi escrito como `.js` (não `.mjs`) e sem shebang para ser importável
pelo Vitest — o módulo `.mjs` com shebang é justamente o que causa a falha
preexistente PD-05 em `tests/404.test.js`.

---

## 4. Implementação da validação

`validarConfiguracao(ambiente)` retorna `{ ok, erros, projeto }`. Regras:

**URL (`VITE_SUPABASE_URL`):
1. presença (distingue ausente de vazia);
2. não vazia após `trim()`;
3. parseável e com protocolo `https:`;
4. sem credenciais embutidas, query, fragmento, porta explícita ou caminho
   (apenas a raiz do projeto);
5. host no formato `<ref>.supabase.co`, com ref de 20 caracteres
   alfanuméricos minúsculos.

**Chave (`VITE_SUPABASE_ANON_KEY`):
1. presença e não vazia;
2. rejeição explícita de `sb_secret_` e `sb_temp_`;
3. formato novo aceito somente como `sb_publishable_` + ao menos 20 caracteres
   base64url;
4. JWT legado aceito somente com três segmentos, cabeçalho
   `{typ: 'JWT', alg: 'HS256'}`, payload decodificável e `role === 'anon'`;
5. qualquer outro formato é recusado.

**Saída:** mensagens contêm apenas o nome da variável e o motivo — nunca o
valor. O CLI usa `process.exitCode = 1` em qualquer falha.

### 4.1 Ordem no workflow

```yaml
- name: Validar codigo e segredos     # checagem estatica do codigo
  ...
- name: Validar configuracao de producao
  env:
    VITE_SUPABASE_URL: ${{ vars.VITE_SUPABASE_URL }}
    VITE_SUPABASE_ANON_KEY: ${{ secrets.VITE_SUPABASE_ANON_KEY }}
  run: npm run check:producao
- name: Gerar build de producao
  ...
  run: npm run build
```

As mesmas variáveis são passadas às duas etapas. Um teste estático verifica que
`check:producao` aparece **antes** de `npm run build` e que ambas as variáveis
estão no bloco de `env` da etapa de validação.

---

## 5. Testes realizados

`front/tests/validar-producao.test.js` — **17 testes, todos aprovados**:

| Cenário obrigatório | Resultado |
|---|---|
| URL ausente | falha, mensagem `VITE_SUPABASE_URL: ausente` ✓ |
| Chave ausente | falha, mensagem `VITE_SUPABASE_ANON_KEY: ausente` ✓ |
| URL vazia | falha ✓ |
| Chave vazia | falha ✓ |
| URL HTTP | falha, mensagem sobre HTTPS ✓ |
| URL inválida | falha ✓ |
| Chave administrativa | falha — `sb_secret_` e JWT `service_role` ✓ |
| Configuração válida | aprovação — `sb_publishable_` e JWT `anon` ✓ |
| Falha de validação → build não executado | CLI retorna não-zero **e** teste estático confirma a ordem do workflow ✓ |

Cobertura adicional: host falso, URL com caminho/credenciais/query, `sb_temp_`,
chave arbitrária, JWT com `alg` inesperado e verificação de que nenhuma mensagem
contém o valor sensível (marcadores sintéticos `SENTINELA_…`).

Teste de integração: o CLI é executado por `spawnSync` com ambiente controlado;
falha com `status !== 0` e a saída combinada não contém o marcador secreto.
Também há teste positivo com valores **sintéticos** (`abcdefghijklmnopqrst`,
`sb_publishable_AAAA…`).

### 5.1 Suíte completa

| Comando | Resultado |
|---|---|
| `npx vitest run tests/validar-producao.test.js` | **17/17 aprovados**, `EXIT=0` |
| `npm test` | **143 testes aprovados** (126 anteriores + 17 novos), `EXIT=1` apenas pela suíte preexistente `tests/404.test.js` (PD-05) |
| `npm run lint` | inalterado: 1 erro preexistente (`'vi' is not defined` em `tests/api.test.js`) e 1 aviso preexistente — **nenhum problema novo** |
| `npm run check:ambiente` | `EXIT=0` |
| `npm run check:producao` sem variáveis | `EXIT=1`, duas mensagens de ausência, nenhum valor exibido |
| Simulação do gate (`valida && build`) sem variáveis | validação falhou; **build não foi executado** |

---

## 6. Resultado do build

`npm run build` executado com sucesso (`EXIT=0`): 108 módulos transformados,
440 ms, 17 arquivos em `dist/`. SHA-256 de `index.html` e `404.html` permanece
`ED4143D36B7739C3374D0D644B7EB53B023424B6D32A5AB34E2C6FFBF4BD690F` — o
artefato da FASE 15.5 não foi alterado.

O build local continua possível sem credenciais porque a exigência era um gate
**do workflow**; a publicação, ela sim, passa a ser impossível sem configuração
válida. Nenhum valor sintético foi gravado no `dist/`.

---

## 7. Confirmação de secrets não expostos

- Nenhum valor de `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`, `service_role`,
  token ou senha foi impresso, registrado ou gravado em arquivo versionado.
- A investigação do formato de chave usou apenas tipo, prefixo e comprimento.
- Os testes usam exclusivamente valores sintéticos e marcadores `SENTINELA_…`.
- As mensagens de erro do validador não interpolam o valor recebido.
- Nenhum arquivo `.env` foi criado.
- Nenhuma alteração no Supabase remoto, RLS, policies ou grants.

---

## 8. Observações não bloqueantes

1. O validador aceita apenas projetos em `*.supabase.co`; domínios customizados
   exigiriam atualização explícita da regex.
2. A assinatura do JWT legado não é verificada criptograficamente — a chave é
   pública por natureza; o que importa é o formato e o `role`.
3. Não foi exigido o claim `ref` no JWT: a chave local legada não o contém, e
   impô-lo rejeitaria uma configuração válida.
4. R-03 permanece: `check:segredos` ainda chama o mesmo script de
   `check:ambiente` e ignora a flag `--segredos`. Fora do escopo desta fase.
5. PD-05 e o erro de lint em `tests/api.test.js` seguem pendentes, conforme
   autorização de não corrigir problemas preexistentes fora do escopo.

---

## 9. Pendências restantes

R-01 está **encerrada**. Seguem pendentes da FASE 15.5: R-02
(`PAGES_DEPLOY_TOKEN`), R-03, R-04, R-05, R-06, R-07, R-08 (Supabase), R-09
(`logo.png`), R-10 (Vitest), R-11 (repo de dev + secrets) e R-12 (Pages).

Nenhuma é pré-condição desta fase.

---

## 10. Estado Git final

```
HEAD:       85f8dd5022c43331f28f45fad116d93d3cae248e
TREE:       d455cf9993c58b84b79ccbdec69b6f18bb3e70eb
Commits:    50
Rastreados: 238
Remotos:    0
Staging:    vazio
fsck:       limpo
```

Arquivos desta fase: `front/package.json` modificado;
`front/scripts/validar-producao.js` e `front/tests/validar-producao.test.js`
novos; `.github/workflows/publicar.yml` alterado dentro do diretório `.github/`
(já não rastreado desde a FASE 15.2). Documentação gravada **sem commit e sem
push**. Evidências em `%TEMP%\opencode\fase15_6_evidencias`.

---

## 11. Encerramento

**Classificação: APROVADA.** Todos os cenários obrigatórios passaram e uma
configuração inválida interrompe o workflow com código diferente de zero antes
de qualquer build. Execução interrompida: nenhuma publicação, ativação do Pages
ou operação remota foi executada.
