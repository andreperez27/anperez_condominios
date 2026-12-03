# RELATORIO — SEGREGACAO DAS ALTERACOES PARA PUBLICACAO (E3.1)

**Data:** 22/11/2026
**Escopo:** auditoria e planejamento. Nenhum `git add`, commit, push, deploy,
migration, SQL remoto ou alteracao de codigo foi executado.

## 1. Inventario das 48 alteracoes

As 48 entradas do `git status --porcelain` estao preservadas. Duas sao
diretorios (`front/src/features/contas/` e `front/src/features/importacao/`)
com dois arquivos cada; portanto o numero real de arquivos e maior que 48.

| # | Caminho | Git | Fase | Finalidade | Dependencias | Necessario p/ E1/E2? | Risco de publicacao |
|---|---|---|---|---|---|---|---|
| 01 | `.github/workflows/testes-banco.yml` | M | H — B.2E/CI | job de pgTAP no CI; inclui correcao de imagens | Docker + runner + migrations locais | nao | mixer CI com deploy; testes podem exigir migrations ainda nao aplicadas |
| 02 | `docs/DIARIO_DE_BORDO.md` | M | G | historico do projeto (E1/E2/E3 inclusos) | nenhuma | sim (documentacao) | conflito de edicao se varios agentes escreverem |
| 03 | `docs/RELATORIO_ETAPA_B2E_CI_TESTES_BANCO.md` | M | G/H | relatorio da fase de testes de banco | nenhuma | nao | apenas documento |
| 04 | `front/package-lock.json` | M | F — B.2D | lock da dependencia SheetJS | package.json | nao | se commitado sem package.json, npm ci falha |
| 05 | `front/package.json` | M | F — B.2D | adiciona xlsx oficial por URL | package-lock.json | nao | aumenta bundle; depende de CDN permitida |
| 06 | `front/scripts/verifica-front.mjs` | M | A — E1 | usa o validador de caminhos | validar-caminhos.mjs | sim | quebra check se o modulo novo nao for commitado junto |
| 07 | `front/src/App.jsx` | M | B — E2 + E — B.2C (misturado) | faixa de ambiente E2 + lazy/rota de Contas Mapeadas B.2C | features/contas/, rotas.js | parcial: faixa sim; rota nao | CRITICO: commitar inteiro sem features/contas quebra o build; exige separacao por hunk |
| 08 | `front/src/components/layout/Barra.jsx` | M | B — ambiente | badge LOCAL/PRODUCAO | AMBIENTE_LOCAL (ja existe no HEAD) | sim | nenhum |
| 09 | `front/src/features/painel/Dashboard.jsx` | M | F — B.2D | botao Importar extrato e modal | features/importacao/, xlsx | nao | exibe funcionalidade que falha sem RPCs no remoto |
| 10 | `front/src/lib/api.js` | M | D — B.2B | traducoes de erros das RPCs de mapeamento | nenhuma | nao (so com B.2C/D) | nenhum |
| 11 | `front/src/lib/rotas.js` | M | E — B.2C | registra rota /controle/contas-mapeadas | App.jsx, features/contas/ | nao | E1 le REPO aqui, mas o valor do HEAD ja e minusculo |
| 12 | `front/src/styles/global.css` | M | E + F (compartilhado) | importa contas.css e importacao.css | esses dois arquivos | nao | quebra build se CSSs nao forem commitados juntos |
| 13 | `front/tests/rotas.test.js` | M | E — B.2C | espera 4 modulos | rotas.js | nao | falha se publicar E1/E2 e manter rotas do HEAD |
| 14 | `iniciar-local.bat` | M | B — E2 | aviso se .env.local apontar para producao | nenhuma | sim | nenhum |
| 15 | `supabase/tests/05_drift_grants.test.sql` | M | D — B.2B | ajusta lista de grants | migrations B.2A/B.2B | nao | CI pode acusar drift se migracoes nao existirem |
| 16 | `supabase/tests/08_cobertura_funcoes.test.sql` | M | D — B.2B | cobre novas RPCs | migrations B.2B | nao | depende de RPCs ausentes no remoto |
| 17 | `supabase/tests/13_auditoria_hibrida.test.sql` | M | D — B.2B | trigger de auditoria | migration B.2B | nao | idem |
| 18 | `supabase/tests/run_tests.ps1` | M | H — B.2E | runner pgTAP | Docker + supabase start | nao | dependencia de Docker na maquina local |
| 19 | `docs/RELATORIO_AUDITORIA_REORIENTACAO_ARQUITETURAL.md` | ?? | G — E1/E2/E3 | relatorio principal das auditorias | nenhuma | sim (documentacao) | contem todas as fases; revisar antes de publicar |
| 20 | `docs/RELATORIO_COMMIT_B2E.md` | ?? | G/H | registro do commit B.2E | nenhuma | nao | documento |
| 21 | `docs/RELATORIO_COMMIT_CORRECAO_02200.md` | ?? | G | correcao da migration 02200 | nenhuma | nao | documento |
| 22 | `docs/RELATORIO_CORRECAO_IMAGENS_CI.md` | ?? | G/H | correcao de imagens do CI | nenhuma | nao | documento |
| 23 | `docs/RELATORIO_DIAGNOSTICO_DADOS_LOCAIS.md` | ?? | G | diagnostico de dados locais | nenhuma | nao | documento |
| 24 | `docs/RELATORIO_DIAGNOSTICO_DRIFT_STORAGE_CI.md` | ?? | G/H | diagnostico do drift de Storage | nenhuma | nao | documento |
| 25 | `docs/RELATORIO_ETAPA_B2A_MODELO_SQL.md` | ?? | G/C | relatorio B.2A | nenhuma | nao | documento |
| 26 | `docs/RELATORIO_ETAPA_B2B_RPCS_SEGURANCA.md` | ?? | G/D | relatorio B.2B | nenhuma | nao | documento |
| 27 | `docs/RELATORIO_ETAPA_B2C_INTERFACE.md` | ?? | G/E | relatorio B.2C | nenhuma | nao | documento |
| 28 | `docs/RELATORIO_ETAPA_B2D_INTEGRACAO_IMPORTACAO.md` | ?? | G/F | relatorio B.2D | nenhuma | nao | documento |
| 29 | `docs/RELATORIO_FASE15_37_DIAGNOSTICO_ETAPA_B.md` | ?? | G/H | diagnostico da Etapa B | nenhuma | nao | documento |
| 30 | `docs/RELATORIO_FASE15_38_ETAPA_B0_PREPARACAO.md` | ?? | G/H | preparacao B.0 | nenhuma | nao | documento |
| 31 | `docs/RELATORIO_FASE15_39_ETAPA_B1_CONTRATO_ARQUITETURA.md` | ?? | G/H | contrato B.1 | nenhuma | nao | documento |
| 32 | `docs/RELATORIO_HANDOFF_CLAUDE_SEMANA_15.md` | ?? | G/H | handoff da semana 15 | nenhuma | nao | documento |
| 33 | `docs/RELATORIO_MAPEAMENTO_73_CODIGOS_QUINTA_NIAGARA.md` | ?? | G/H | mapeamento dos 73 codigos | nenhuma | nao | documento |
| 34 | `docs/RELATORIO_PREPARACAO_DADOS_REAIS_QUINTA_NIAGARA.md` | ?? | G/H | preparacao dos dados reais | nenhuma | nao | documento |
| 35 | `docs/RELATORIO_PUBLICACAO_VALIDACAO_CORRECAO_02200.md` | ?? | G/H | publicacao da correcao 02200 | nenhuma | nao | documento |
| 36 | `docs/RELATORIO_RESTAURACAO_AMBIENTE_LOCAL.md` | ?? | G/H | restauracao do ambiente local | nenhuma | nao | documento |
| 37 | `front/scripts/validar-caminhos.mjs` | ?? | A — E1 | validador puro de REPO/base/BASENAME | verifica-front.mjs | sim | se commitado sozinho, inofensivo |
| 38 | `front/src/features/contas/ (2 arquivos)` | ?? | E — B.2C | tela e hook de Contas Mapeadas | api.js, migrations B.2B | nao | RPC fn_consultar_contas_mapeadas ausente no remoto |
| 39 | `front/src/features/importacao/ (2 arquivos)` | ?? | F — B.2D | tela e hook de importacao | xlsx, migrations B.2D | nao | RPCs ausentes; falha na conferencia |
| 40 | `front/src/lib/leitorExtrato.js` | ?? | F — B.2D | parser XLS/XLSX | xlsx | nao | dependencia de pacote externo |
| 41 | `front/src/styles/contas.css` | ?? | E — B.2C | estilos da tela de contas | global.css | nao | se faltar, build quebra |
| 42 | `front/src/styles/importacao.css` | ?? | F — B.2D | estilos da importacao | global.css | nao | se faltar, build quebra |
| 43 | `front/tests/contas_mapeadas.test.jsx` | ?? | E — B.2C | testes da tela | features/contas/ | nao | testes falham sem os componentes |
| 44 | `front/tests/importacao_extrato.test.jsx` | ?? | F — B.2D | testes da importacao | features/importacao/ | nao | idem |
| 45 | `front/tests/validar_caminhos.test.js` | ?? | A — E1 | testes do validador | validar-caminhos.mjs | sim | nenhum |
| 46 | `supabase/migrations/20261121140000_contas_mapeadas_modelo.sql` | ?? | C — B.2A | modelo de contas mapeadas | B.2B | nao | migration pendente; nao aplicar sem autorizacao |
| 47 | `supabase/migrations/20261121150000_contas_mapeadas_rpcs.sql` | ?? | D — B.2B | RPCs de mapeamento | B.2A | nao | migration pendente |
| 48 | `supabase/tests/26_contas_mapeadas.test.sql` | ?? | D — B.2B | pgTAP de contas mapeadas | migrations B.2A/B.2B | nao | depende de migrations |

## 2. Classificacao por fase

| Fase | Quantidade de entradas | Entradas |
|---|---:|---|
| A — E1 | 3 | 06, 37, 45 |
| B — E2 / ambiente | 3 | 07 (parcial), 08, 14 |
| C — B.2A | 1 | 46 |
| D — B.2B | 6 | 10, 15, 16, 17, 47, 48 |
| E — B.2C | 6 | 07 (parcial), 11, 12, 13, 38, 41, 43 |
| F — B.2D | 7 | 04, 05, 09, 12 (compartilhado), 39, 40, 42, 44 |
| G — documentacao/diarios | 20 | 02, 03, 19–36 |
| H — outros | 2 | 01, 18 |

**Ponto critico:** `front/src/App.jsx` mistura a faixa da E2 com a rota da
B.2C no mesmo arquivo. Commita-lo inteiro sem `front/src/features/contas/`
quebra o build; publicar apenas E1/E2 exige separacao por hunk (`git add -p`),
que **nao** foi executada nesta etapa. `front/src/styles/global.css` tambem
e compartilhado entre B.2C e B.2D.

## 3. Dependencias frontend x backend

- `fn_consultar_contas_mapeadas` — usada por `useContasMapeadas.js` e por `useImportacaoExtrato.js`. Ambos capturam erro e exibem mensagem; nao ha navegacao quebrada nem gravacao indevida, mas a funcionalidade nao carrega.
- `fn_importar_extrato_web` — chamada somente apos conferencia explicita; como a etapa anterior ja falha na consulta de contas, nao ha gravacao.
- `fn_registrar_identificacao_pendente` — chamada somente apos acao explicita do usuario na conferencia; inalcancavel sem a etapa anterior.
- Migrations `20261118120000` e `20261121130000` ja estao no HEAD do repo dev, mas **nao** no remoto; `20261121140000` e `20261121150000` sao arquivos novos (B.2A/B.2B).
- Dashboard, Login, Conciliacao e Pendencias nao dependem dessas RPCs.

## 4. Alternativas de publicacao

1. **Somente E1/E2 (recomendada, com ressalva).** Publica validador de caminhos, faixa de ambiente, badge e aviso do script. Exige separar os hunk s de `App.jsx` (faixa sim, rota Contas Mapeadas nao) e nao commitar `global.css`, `rotas.js` nem os diretorios B.2C/B.2D. Risco: operacao de staging mais delicada; beneficio: nenhuma funcionalidade incompativel com o remoto exposta.
2. **E1/E2 + B.2C.** Inclui a tela de Contas Mapeadas. Como a RPC nao existe no remoto, a tela abrira com estado de erro. Risco: usuario perceber funcionalidade quebrada, embora o app continue navegavel.
3. **Publicacao de todo o conjunto.** Inclui importacao de extratos; o botao aparecera e falhara na conferencia. Maior risco de confusao operacional; nao recomendado antes das migrations.
4. **Adiar publicacao.** Segura, mas nao entrega as correcoes E1/E2 ja aprovadas.

## 5. Sequencia proposta de commits (NAO executados)

| # | Mensagem sugerida | Arquivos | Finalidade | Testes | Impacto | Dependencias | Riscos |
|---|---|---|---|---|---|---|---|
| C1 | `fix(front): validar REPO/base/basename e falhar em divergencia` | 06, 37, 45 | E1 | `check:ambiente`, teste novo, build | nenhuma mudanca visual | nenhuma | baixo |
| C2 | `fix(local): alinhar ambiente local e exibir faixa` | 07 (apenas faixa), 08, 14 | E2 | build + navegador | faixa no app local | C1; separacao de hunk em 07 | medio (separacao) |
| C3 | `docs: registrar auditorias E1/E2/E3/E3.1` | 02, 19, relatório especifico | documentacao | nenhum | nenhum | C1/C2 | baixo |
| C4 | `feat(db): modelo e RPCs de contas mapeadas` | 15, 16, 17, 46, 47, 48, 18, 01, 03 | B.2A/B.2B/CI | pgTAP (Docker) | nenhuma no bundle | decisao de migration | nao aplicar migration sem autorizacao |
| C5 | `feat(front): tela de contas mapeadas` | 07 (rota), 10, 11, 12, 13, 38, 41, 43 | B.2C | Vitest + build | tela disponivel, mas com erro ate C4 no remoto | C4 | medio |
| C6 | `feat(front): importacao de extratos` | 04, 05, 09, 12, 39, 40, 42, 44 | B.2D | Vitest + build | botao disponivel, mas inoperante ate C4 | C4/C5 | medio |
| C7 | `docs: registrar fases B.2 e analises de dados` | 20–36 | documentacao | nenhum | nenhum | nenhuma | baixo |

Cada commit pode ser revisado e autorizado individualmente. Nenhum foi executado.

## 6. Validacao

- As **48 alteracoes originais** estao preservadas; a unica entrada nova no `git status --porcelain` e este proprio relatorio. Nenhum arquivo de codigo foi alterado nesta etapa.
- Supabase remoto nao foi consultado para escrita nem alterado; nenhuma migration foi aplicada.
- Nao houve publicacao, deploy, commit ou push.

## 7. Classificacao final

**APROVADA COM RESSALVAS.** A auditoria e a proposta de segregacao estao
completas. A publicacao continua bloqueada ate autorizacao explicita de
commit/push e escolha da alternativa (recomenda-se a Alternativa 1).
