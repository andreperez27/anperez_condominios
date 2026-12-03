# RELATÓRIO — ETAPA B.2C: INTERFACE CONTAS MAPEADAS

Data: 21/11/2026  
Escopo: somente B.2C. Nenhuma alteração em migrations, RPCs, RLS, grants ou Supabase remoto. Não iniciadas B.2D nem B.2E.

**Classificação: APROVADO COM RESSALVAS.**

---

## 1. Arquivos criados e alterados

```
?? front/src/features/contas/ContasMapeadas.jsx        (novo)
?? front/src/features/contas/useContasMapeadas.js      (novo)
?? front/src/styles/contas.css                         (novo)
?? front/tests/contas_mapeadas.test.jsx                (novo)
 M front/src/App.jsx
 M front/src/lib/rotas.js
 M front/src/lib/api.js
 M front/src/styles/global.css
 M front/src/components/layout/Barra.jsx
 M front/tests/rotas.test.js
 M docs/DIARIO_DE_BORDO.md
?? docs/RELATORIO_ETAPA_B2C_INTERFACE.md               (este relatório)
```

HEAD: `1ef06fc5dcb77c79114264ecea70401450d48f14`. Sem commit e sem push.

---

## 2. Componentes e rotas

- Nova rota `/controle/contas-mapeadas`, declarada em `front/src/lib/rotas.js` no grupo `controle`, com `entrega: 'pronto'`. O menu inclui automaticamente o módulo via `MenuLateral.jsx`.
- `App.jsx`: import lazy de `ContasMapeadas` e wrapper `TelaContasMapeadas`, que reusa `condominioAtivo` e `papeis` da sessão.
- `useContasMapeadas.js`: hook com estado de listas, filtro, carregamento, operação, mensagens e erros; umbrella de chamadas às RPCs da B.2B.
- `ContasMapeadas.jsx`: tela própria com duas áreas (abas), cartões adaptáveis e modais de formulário/confirmação.
- `contas.css`: estilos responsivos (grid `auto-fit minmax(280px,1fr)`, uma coluna abaixo de 720px), sem tabelas largas.

---

## 3. RPCs utilizadas (somente B.2B)

| Operação da tela | RPC |
|---|---|
| Listar contas / pesquisar | `fn_consultar_contas_mapeadas` |
| Listar pendentes | `fn_consultar_identificacoes_pendentes` |
| Criar conta | `fn_criar_conta_mapeada` |
| Editar | `fn_editar_conta_mapeada` |
| Renomear | `fn_renomear_conta_mapeada` |
| Adicionar identificação | `fn_adicionar_identificacao_conta` |
| Adicionar apelido | `fn_adicionar_apelido_conta` |
| Desativar/reativar identificação | `fn_desativar_identificacao_conta` / `fn_reativar_identificacao_conta` |
| Desativar conta | `fn_desativar_conta_mapeada` |
| Associar pendente | `fn_associar_identificacao_pendente` |
| Criar conta a partir de pendente | `fn_criar_conta_mapeada` + `fn_associar_identificacao_pendente` |

As assinaturas e os nomes de parâmetros foram conferidos diretamente em `20261121150000_contas_mapeadas_rpcs.sql`. O front não escreve em tabela de detalhe e não replica autorização: apenas oculta ações quando o papel não é síndico/auditor; o banco continua recusando.

`front/src/lib/api.js` ganhou traduções para as recusas específicas de mapeamento, mantendo a regra de nunca exibir texto cru do Postgres.

---

## 4. Descrição das telas

### Área A — Contas mapeadas
- Cabeçalho com contador total e botão "Nova conta" (apenas síndico/auditor).
- Pesquisa por código, descrição ou nome padronizado, enviada como `p_filtro` à RPC.
- Cartões com: nome padronizado, situação (Ativa/Inativa), código original, descrição original, instituição, tipo de conta e apelidos/identificações.
- Ações: Detalhes, Editar, Renomear, Identificação, Apelido, Desativar ID / Reativar ID, Desativar conta. Desativações passam por modal de confirmação.

### Área B — Identificações pendentes
- Cartões com código original, descrição original, identificação original, frequência de ocorrências e última competência.
- Ações: Detalhes, Associar (conta existente) e Criar conta (pré-preenchida com código/descrição da pendente).
- Nenhuma associação automática por semelhança textual.

### Indicador de ambiente
Não existia identificação visual do ambiente. `Barra.jsx` agora exibe um selo discreto: **LOCAL** (quando `AMBIENTE_LOCAL`) ou **PRODUÇÃO** (Supabase remoto). Nenhuma credencial é exibida.

---

## 5. Testes Vitest

Novo arquivo `front/tests/contas_mapeadas.test.jsx` com 14 testes:

1. listagem de contas e apelidos;
2. listagem de pendentes;
3. pesquisa com `p_filtro`;
4. detalhes da conta;
5. criação com parâmetros exatos da RPC;
6. renomeação;
7. adição de apelido;
8. desativação de identificação;
9. associação de pendente;
10. erro vindo da RPC traduzido;
11. estado de carregamento;
12. cartões em vez de tabela larga (responsividade);
13. leitor sem ações de escrita;
14. selo LOCAL na barra.

Resultados:

- `npx vitest run tests/contas_mapeadas.test.jsx`: **14/14**.
- `npm run test`: **21 arquivos, 216 testes — OK**.
- `npm run build`: **OK** (chunk `ContasMapeadas-*.js` gerado).
- `npm run lint`: **1 erro pré-existente** (`vi` não definido em `front/tests/api.test.js`) e 1 aviso pré-existente em `SessaoContexto.jsx`. Nenhum erro novo introduzido.

`tests/rotas.test.js` foi atualizado para refletir o quarto módulo pronto.

---

## 6. Ressalva técnica importante

A RPC `fn_consultar_contas_mapeadas` devolve os apelidos como **textos**, sem os IDs das identificações ativas. Para atender "desativar/reativar identificação" sem alterar o banco nesta etapa, a tela solicita o **ID da identificação** em um modal, com aviso de que a listagem de IDs ativos dependerá de evolução futura do contrato (nova RPC ou inclusão dos IDs no retorno da consulta). A ação está funcional, porém menos ergonômica do que o desejado.

Também não existe RPC para listar fundos: o seletor de fundo no formulário é derivado dos `fundo_id` já presentes nas contas mapeadas. Em um condomínio sem nenhuma conta mapeada, o primeiro cadastro exigirá uma RPC de listagem de fundos (proposta para etapa futura de banco). Nada foi inventado no front.

---

## 7. Estado do banco

- Local: inalterado nesta etapa (sem SQL de escrita).
- Remoto: inalterado nesta etapa (sem `db push`, sem migration, sem escrita).

---

## Parecer

**APROVADO COM RESSALVAS.** Interface implementada, integrada às RPCs existentes e coberta por testes; restam duas melhorias contratuais (IDs de identificações ativas e listagem de fundos) e o erro de lint pré-existente.

Aguardando avaliação antes de iniciar B.2D.
