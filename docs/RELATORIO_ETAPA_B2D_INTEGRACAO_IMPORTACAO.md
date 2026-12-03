# RELATÓRIO — ETAPA B.2D: INTEGRAÇÃO FRONTEND E RPCs DE IMPORTAÇÃO

Data: 21/11/2026  
Escopo: somente B.2D. Nenhuma alteração em migrations, RPCs, RLS, grants, auditoria, Supabase remoto ou B.2E.

**Classificação: APROVADO COM RESSALVAS.**

---

## 1. Arquivos criados e alterados

```
?? front/src/lib/leitorExtrato.js                       (novo)
?? front/src/features/importacao/useImportacaoExtrato.js (novo)
?? front/src/features/importacao/ImportacaoExtrato.jsx   (novo)
?? front/src/styles/importacao.css                       (novo)
?? front/tests/importacao_extrato.test.jsx               (novo)
 M front/package.json
 M front/package-lock.json
 M front/src/features/painel/Dashboard.jsx
 M front/src/styles/global.css
 M docs/DIARIO_DE_BORDO.md
?? docs/RELATORIO_ETAPA_B2D_INTEGRACAO_IMPORTACAO.md     (este relatório)
```

Estado herdado das etapas anteriores permanece não rastreado/modificado conforme git status. HEAD: `1ef06fc5dcb77c79114264ecea70401450d48f14`. Sem commit e sem push.

---

## 2. Fluxo de importação implementado

1. No Dashboard (auditor), botão **Importar extrato** abre a tela de importação.
2. Seleção de arquivo `.xls`/`.xlsx` com validação de extensão/tamanho.
3. Hash SHA-256 calculado no navegador.
4. `fn_consultar_envio_documento`: se `duplicata`, nada é reenviado e a tela avisa.
5. Leitura do arquivo no navegador (SheetJS oficial) → linhas, RESUMO e período.
6. `fn_consultar_contas_mapeadas`: cada linha é classificada como **reconhecida** (código original casa com conta ativa) ou **desconhecida**.
7. Identificações desconhecidas ficam pendentes na conferência; o botão **Registrar pendência** chama `fn_registrar_identificacao_pendente` mediante ação explícita. Nenhuma conta é criada automaticamente.
8. Conferência mostra período, layout, contagem de linhas, créditos/débitos, saldo final, divergências do RESUMO, reconhecidas e desconhecidas.
9. O botão **Confirmar importação** fica desabilitado se houver desconhecidas ou divergência no RESUMO.
10. Após confirmação explícita: upload para o bucket `documentos` (`x-upsert: false`) → `fn_registrar_envio_documento` → `fn_importar_extrato_web`, na ordem.
11. Tela de resultado mostra os contadores devolvidos pela RPC. Cancelar antes da confirmação não grava nada.

O banco continua responsável por papel, tenant, RESUMO, mapeamento, duplicidade, chave natural e auditoria. O front não escreve em tabela de detalhe.

---

## 3. RPCs utilizadas e assinaturas conferidas

| RPC | Parâmetros enviados | Retorno usado |
|---|---|---|
| `fn_consultar_envio_documento` | `p_condominio_id, p_tipo, p_hash_sha256, p_competencia_ano, p_competencia_mes` | `status`, `proxima_versao` |
| `fn_consultar_contas_mapeadas` | `p_condominio_id, p_filtro, p_limite, p_offset` | `linhas[].codigo`, `nome_padronizado`, `ativo` |
| `fn_registrar_identificacao_pendente` | `p_condominio_id, p_codigo_original, p_descricao_original, p_identificacao_original, p_competencia` | `id`, `duplicata` |
| `fn_registrar_envio_documento` | `p_condominio_id, p_tipo, p_nome_original, p_hash_sha256, p_tamanho_bytes, p_caminho, p_competencia_ano, p_competencia_mes` | `status`, `id` |
| `fn_importar_extrato_web` | `p_condominio_id, p_fonte_id, p_competencia_id, p_layout, p_periodo_inicio, p_periodo_fim, p_resumo, p_linhas` | contadores de criação/atualização/duplicatas/pendências |

`p_linhas` segue exatamente as chaves lidas na migration: `linha_origem`, `texto_origem`, `data_lancamento`, `data_vencimento`, `codigo_conta`, `descricao_conta`, `historico`, `documento`, `unidade_numero`, `valor`, `tipo_movimento`. `p_resumo` usa `saldo_inicial`, `debito_total`, `credito_total`, `saldo_final`.

---

## 4. Regras de reconhecimento de contas

- Casamento **exato** por `codigo_conta` contra `contas_origem` ativas do condomínio, via `fn_consultar_contas_mapeadas`.
- Nenhuma correspondência por semelhança textual.
- Nenhuma conta ou mapeamento é criado silenciosamente.
- Identificação desconhecida permanece sinalizada e bloqueia a gravação; somente registro explícito de pendência é permitido.
- Códigos e descrições originais são preservados em `p_linhas`; a normalização do parser afeta apenas leitura/comparação local, nunca os dados enviados.

---

## 5. Leitura de planilhas

Instalada a distribuição **oficial** SheetJS 0.20.3:

```
"xlsx": "https://cdn.sheetjs.com/xlsx-0.20.3/xlsx-0.20.3.tgz"
```

Lockfile: `integrity: sha512-oLDq3jw7AcLqKWH2AhCpVTZl8mf6X2YReP+Neh0SJUzV/BdZYjth94tG5toiMB1PPrYtxOCfaoUCkvtuH+3AJA==`.

O SHA-256 do tarball registrado na Fase 15.38 permanece `8dc73fc3b00203e72d176e85b50938627c7b086e607c682e8d3c22c02bb99fe8`. O bundle de planilha sai em chunk separado (`xlsx-*.js`, 492 kB) carregado sob demanda. `npm audit --omit=dev`: **0 vulnerabilidades em dependências de produção**; os avisos do `npm install` são de dependências de desenvolvimento pré-existentes.

O parser cobre layouts `extrato_v2` e `extrato_v3`, com detecção por cabeçalho, leitura de período, bloco RESUMO, totais em texto BR e as três validações com tolerância de 0,01. PDF continua fora do escopo.

---

## 6. Testes executados

- Novo `front/tests/importacao_extrato.test.jsx`: **17 testes** — parser puro (normalização, conversão BR, layout v3, RESUMO divergente, arquivo vazio/desconhecido), reconhecimento, desconhecidas, registro de pendência, ordem das RPCs, retorno, duplicata, erro de RPC, tenant, leitor, divergência, cancelamento e linhas idênticas.
- `npm run test`: **22 arquivos, 233 testes — OK**.
- `npm run build`: **OK**.
- Bateria canônica `run_tests.ps1`: **679 verificações, BUILD OK**; idempotência aprovada.
- `npm run lint`: **1 erro pré-existente** (`vi` não definido em `tests/api.test.js`) e 1 aviso pré-existente em `SessaoContexto.jsx`. Nenhum erro novo.

---

## 7. Problemas e limitações

| Item | Situação |
|---|---|
| Reconhecimento por apelido na importação | A RPC de consulta devolve apelidos como textos, sem a identificação original correspondente. Por isso o reconhecimento usa apenas o código exato. Evolução futura: devolver pares (identificação, apelido, conta). |
| IDs de identificações ativas (B.2C) | Continua sem solução contratual; fora do escopo B.2D. |
| Listagem de fundos (B.2C) | Continua sem RPC própria; fora do escopo B.2D. |
| Lint pré-existente | Não corrigido para evitar alteração fora desta etapa. |
| Migrations pendentes no remoto | B.2A/B.2B ainda não aplicadas em produção; a interface dependerá delas. |

Nenhuma correção estrutural foi implementada sem autorização.

---

## 8. Estado dos bancos

- **Local:** migrations B.2A/B.2B aplicadas e validadas; nenhum dado financeiro alterado pela B.2D (somente testes com mocks e a bateria canônica, que usa dados sintéticos).
- **Remoto:** nenhuma alteração, nenhuma consulta de escrita, nenhuma migration aplicada, nenhuma credencial lida ou exibida.

---

## Parecer

**APROVADO COM RESSALVAS.** A importação está integrada ao fluxo de contas mapeadas, usa exclusivamente as RPCs autorizadas e passou nos testes locais e na bateria canônica. Restam melhorias contratuais já registradas e o deploy das migrations no remoto.

Aguardando avaliação antes de qualquer próxima fase.
