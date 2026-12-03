# E6.6.1 — Preparação da importação controlada e automação da compilação e conciliação

**Data:** 29/11/2026  
**Etapa:** auditoria, inventário e especificação. **Nenhuma escrita foi executada.**  
**Classificação da preparação: CONCLUÍDA COM RESSALVAS.**

---

## 1. Escopo e ambiente

Competência-piloto: **Outubro de 2026 (`2026-10`)**, exclusivamente.  
Ambiente de destino: Supabase DEV `hjaknwsxarykuvjftbte` (`anperez_testes`).  
Condomínio: `11111111-1111-1111-1111-111111111111` (`Residencial Quinta da Niágara`).  
Local e PROD foram consultados somente para comparação; nenhuma gravação foi feita em qualquer ambiente. Nenhuma migration, RLS, dado financeiro ou documento original foi alterado. Git permanece sem commit/push/deploy.

---

## 2. Inventário dos arquivos de outubro de 2026

Foram varridas três raízes (`dados_origem`, `dados_trabalho`, `dados_migracao_niagara`): 389 arquivos elegíveis. Destes, 15 possuem `2026-10`/`outubro de 2026` no nome ou caminho, e mais quatro arquivos derivados contêm linhas explicitamente rotuladas `2026-10`. Nenhum arquivo foi renomeado ou modificado.

### 2.1 Fontes originais / candidatas à carga

| Nome | Tipo | Competência | Origem | Conteúdo | Integridade | Situação |
|---|---|---|---|---|---|---|
| `extrato_2026-10.xls` | XLS | 01/10/2026 a 31/10/2026 | Administradora | Cabeçalho "QUINTA DE NIAGARA"; 787 linhas; colunas Conta, Descrição, Data, Histórico, Débito, Crédito | legível; RESUMO presente | disponível — arquivo-piloto principal |
| `balancete_2026-10.pdf` | PDF (3 páginas) | 01/10/2026 a 31/10/2026 | Administradora | Balancete Mensal "1706 - QUINTA DE NIAGARA"; composição de arrecadação e demonstrativo financeiro | legível por extração de texto | disponível |
| `despesas_locais_2026-10.pdf` | PDF (8 páginas) | 01/10/2026 a 31/10/2026 | Administradora | Conta Despesas Locais; histórico, débito, crédito e remessas de numerário | legível; 8 páginas | disponível |
| `Extrato de Conta Investimento_Extrato BTG - Outubro de 2026.pdf` | PDF (10 páginas) | 01/10/2026 a 31/10/2026 | BTG/Administradora | Conta investimento 005345716; RESIDENCIAL QUINTA DA NIAGARA; emitido 04/11/2026 | legível | disponível — aplicação financeira |
| `NF07_GLOBAL_AUGUSTINELLI_epoxi_garagens_2026-10-02.pdf` | PDF NFS-e (18 páginas) | emissão 02/10/2026 | Prestador de serviço | Nota fiscal eletrônica de serviço | legível | disponível — comprovante/documento |
| `relatorio_ata_x_contrato_x_pago_2026-10.pdf` | PDF (1 página) | situação OUT/2026 | Interno | Previsto em assembleia × contrato × executado | legível; texto denso | disponível — apoio à conciliação |
| `leituras_empresas_2026-10.csv` | CSV | leitura 2026-10, cobrança 2026-11 | Administradora | 145 linhas; água/gás por unidade, leitura anterior/atual, consumo, valor | legível | disponível — dado auxiliar |
| `leitura_agua_allianz_2026-10.xlsx` | XLSX | 2026-10 | Allianz | Leituras de água por unidade | legível | disponível — origem do CSV acima |
| `leitura_gas_techem_2026-10.xlsx` | XLSX | 2026-10 | Techem | Leituras de gás por unidade | legível | disponível — origem do CSV acima |

### 2.2 Arquivos derivados já gerados (não são originais)

| Nome | Tipo | Linhas com `2026-10` | Situação |
|---|---|---|---|
| `resumo_mensal.csv` | CSV | 7 | gerado; estrutura por conta/fundo, sem valores citados neste relatório |
| `extrato_consolidado.csv` | CSV | 778 | gerado a partir de extratos; contém categoria, unidade, arquivo de origem |
| `espelho_boleto.csv` | CSV | 590 | gerado; 69 unidades, todas `pago_no_mes` |
| `espelho_boleto_consolidado.csv` | CSV | 69 | gerado; total por unidade |
| `monitor_btg_dados.json` | JSON | chave `2026-10` presente | gerado; monitoramento da aplicação |

**Lacunas detectadas:** `conciliacao.csv`, `balancete_resumo_financeiro.csv`, `balancete_status_conciliacao.csv`, `caixa_local_conciliado.csv`, `caixa_local_sem_match.csv` e `contas_nao_mapeadas.csv` **não** contêm linhas `2026-10` — a conciliação dessa competência ainda não foi produzida pelos scripts externos. Não se deve inventar dados para preencher essa lacuna.

### 2.3 Duplicatas e versões

Três grupos de hashes idênticos (cópiasbyte a byte, não versões diferentes):

- `extrato_2026-10.xls` — em `dados_trabalho/documentos/2026-10/`, `dados_trabalho/extratos/` e `dados_migracao_niagara/.../data/renamed/`; SHA256 iniciando `3a70caa8f5d9`.
- `balancete_2026-10.pdf` — em `dados_trabalho/documentos/2026-10/`, `dados_trabalho/reprocessar/2026-10/` e `dados_migracao_niagara/.../data/renamed/`; SHA256 `2583f6b7253c…`.
- `despesas_locais_2026-10.pdf` — nos mesmos três destinos; SHA256 `82474dcd04dc…`.

Não há versões divergentes do mesmo documento detectadas por conteúdo; há apenas cópias. A carga-piloto deve usar **um** arquivo por hash e registrar o hash, nunca duplicar por caminho.

---

## 3. Situação atual do fluxo de upload no DEV

O DEV já contém, para o condomínio canônico e `2026-10`:

- **Competência** `df53062d-1648-4987-b86f-c29b9c4ab5f3` (`2026-10`).
- **4 objetos no bucket `documentos`**, com os mesmos hashes das origens: extrato XLS, balancete PDF, despesas locais PDF e extrato BTG PDF.
- **4 linhas em `fontes_importacao`**, status `recebido`, com layouts `enviado:extrato`, `enviado:balancete`, `enviado:despesas_locais`, `enviado:extrato_aplicacao`.
- **0** em `lancamentos`, `serie_historica_resumo`, `documentos`, `staging_lancamentos`, `pendencias`, `balancete_composicao`, `caixa_local_competencia`, `aplicacao_financeira_competencia` e `transferencias_internas` para a competência.

Conclusão: **o upload pela interface já funcionou e foi registrado**; o processamento/compilação ainda não começou. Isso é evidência de que a etapa de envio está pronta e que a lacuna está na automação do que vem depois.

### 3.1 O que já funciona pelo aplicativo

| Etapa | Implementação existente |
|---|---|
| Seleção de condomínio/competência | `SessaoContexto.jsx` (via `v_meus_condominios`), `SeletorCompetencia` |
| Upload | `PainelEnvioDocumentos.jsx` + `uploadObjeto.js` (Storage), dedup por hash via `fn_consultar_envio_documento` |
| Registro do envio | `fn_registrar_envio_documento` — valida papel, hash, tamanho, extensão, competência e caminho; cria `fontes_importacao` |
| Leitura do extrato XLS/XLSX | `leitorExtrato.js` (SheetJS no navegador; **PDF fora do escopo**) |
| Importação para staging | `fn_importar_extrato_web` — grava `staging_lancamentos`, `staging_transacoes` e pendências de classificação; **não aprova** |
| Contas mapeadas | `fn_consultar_contas_mapeadas`, tela `ContasMapeadas.jsx`; 19 contas ativas no DEV |
| Aprovação explícita | `fn_aprovar_staging` chamada por botão na tela de resultado; valida papel e ids no banco |
| Conciliação | `useConciliacao.js` → `fn_reconciliar_competencia`, `fn_transicionar_pendencia` |
| Painel/relatórios | `usePainel.js` → `fn_resumo` e views (`v_resultado_liquido`, `v_serie_historica`, `v_pendencias_resumo`, `v_conciliacao_detalhe`, `v_cobertura_competencias`, `v_saldos_fundos_competencia`) |
| RLS/isolação | policies e funções `fn_usuario_atual`, `fn_e_membro`, `fn_acessa_condominio` |
| Auditoria | `auditoria_log`, `status_competencia`, `importacoes` |

### 3.2 Dependências de scripts externos (uso cotidiano)

Hoje o processamento completo depende de comandos manuais:

- `python -m scripts.importador.cli receber` — organiza/copia arquivos para a pasta de trabalho.
- `python -m scripts.importador.cli processar` — lê balancete/despesas locais, valida e promove.
- `python -m scripts.importador.cli pendentes` — processa pendências.
- `python -m scripts.importador.cli carga` — carga histórica BTG.
- `scripts/importador/carregar_outubro_2026_10.py` — insere lançamentos de outubro **diretamente** em `lancamentos` no **local**, com gate de zero linhas e constantes fixas (`COMP_ID`, `FONTE_ID`) — incompatível com o DEV.
- `scripts/importador/recuperar_btg_2026_10.py`, `historico_btg.py`, `monitor_btg.py` — BTG.
- `processar_envios.bat` — disparo manual do importador.

Esses scripts podem continuar para auditoria/teste/migration, mas **não podem ser necessários no fluxo cotidiano**.

---

## 4. Arquitetura recomendada

Backend dentro do próprio Supabase DEV, sem scripts manuais:

1. **Gate de upload (já existe):** front calcula hash, consulta duplicata, envia ao Storage e chama `fn_registrar_envio_documento`.
2. **Gatilho de processamento (novo):** após o registro da fonte (`status='recebido'`), um **database webhook / trigger** ou chamada da própria RPC dispara um **Edge Function** `processar-documento` com o `fonte_id`. Usar service_role **apenas dentro da função**, nunca no front.
3. **Worker interno (novo, Edge Function):** baixa o objeto do Storage, identifica tipo pelo `config_documentos_esperados`, executa o parser adequado e grava em tabelas de extração/staging. Deve ser idempotente por `(condominio_id, hash_sha256, layout)` e atualizar `status_competencia`/`importacoes` com progresso por arquivo.
4. **Classificação (reutilizar):** contas mapeadas + `fn_resolver_subtipo_documental` (MC-03) + pendências para códigos desconhecidos (MC-04). Nada é classificado como fato confirmado sem evidência.
5. **Aprovação (já existe, separada):** `fn_aprovar_staging` somente após decisão humana explícita na UI.
6. **Compilação (nova, RPC `fn_compilar_competencia`):** consolida estágio aprovado + balancete + despesas locais + BTG em `serie_historica_resumo`, `balancete_composicao`, `caixa_local_competencia`, `aplicacao_financeira_competencia`. Idempotente e auditável.
7. **Conciliação (já existe, estender):** `fn_reconciliar_competencia` passa a consumir também os novos blocos, mantendo três conceitos separados: classificação da administradora, classificação analítica do aplicativo e resultado da auditoria.
8. **Interface:** tela de status por arquivo com estados (recebido → processando → extraído → pendente → aprovado → compilado → conciliado), progresso, reprocessamento seguro e evidências.

Requisitos atendidos: assíncrono via Edge Function; progresso em tabela; reprocessamento por hash; rastreabilidade arquivo → extração → staging → lançamento → relatório; RLS por condomínio; original preservado no Storage.

---

## 5. Matriz de importação — piloto `2026-10`

| # | Arquivo | Tipo | Destino | Tabelas/funções | Dependências | Ordem | Validações | Critério de conciliação | Resultado esperado |
|---|---|---|---|---|---|---|---|---|---|
| 1 | `extrato_2026-10.xls` | extrato | staging → lançamentos | `staging_lancamentos`, `fn_importar_extrato_web`, `fn_aprovar_staging` | contas mapeadas (19 ativas) | 1 | RESUMO do arquivo; chave natural; duplicata por hash | créditos/débitos do extrato × resumo do balancete | 778 linhas em staging; pendências para códigos não mapeados |
| 2 | `balancete_2026-10.pdf` | balancete | série/composição | `serie_historica_resumo`, `balancete_composicao`, `fn_compilar_competencia` | parser PDF no backend; #1 para comparar saldos | 2 |COMPOSIÇÃO × RESUMO FINAL | saldo final do balancete × soma dos fundos | série compilada; sem duplicar linha "SALDO FINAL" |
| 3 | `despesas_locais_2026-10.pdf` | despesas locais | caixa local | `caixa_local_competencia`, `pendencias` | extração de histórico; #1 (remessas) | 3 | data/valor/histórico por linha; remessas vs débitos | remessas do extrato × créditos do PDF | caixa local compilado; remessas sem contraparte como pendência |
| 4 | `Extrato BTG ... Outubro 2026.pdf` | extrato aplicação | aplicações/transferências | `aplicacao_financeira_competencia`, `transferencias_internas` | fundo de origem (Fundo de Reserva) | 4 | datas, valores e saldo do extrato BTG | transferências entre administradora e BTG | aplicação compilada; transferências sugeridas, nunca confirmadas automaticamente |
| 5 | `leituras_empresas_2026-10.csv` + XLSX de água/gás | leituras | unidades/consumo | tabela de leituras (a especificar) | unidades cadastradas | 5 | leitura anterior ≤ atual; unidade existente | consumo × cobrança | 145 leituras; divergências como pendência |
| 6 | `NF07...pdf`, `relatorio_ata_x_contrato_x_pago_2026-10.pdf`, `espelho_boleto.csv` | documentos de apoio | `documentos`, `anexos`, conciliação | `fn_vincular_documento`, `v_conciliacao_detalhe` | #1–#4 | 6 | vínculo por competência/unidade; NFS-e íntegra | boleto esperado × pago; AGE × contrato × executado | anexos vinculados; divergências com evidência |

**Ordem de carregamento:** extrato → balancete → despesas locais → BTG → leituras → documentos de apoio → compilação → conciliação → aprovação → relatórios.

**Estado atual do DEV:** #1–#4 já estão enviados e registrados como fontes; nenhum foi processado. O reprocessamento deve reaproveitar esses `fonte_id`/hashes, sem criar novas fontes.

---

## 6. Classificação de dados

- **Reconhecidos:** linha com código presente em `contas_origem`, layout validado e RESUMO conferido.
- **Inferidos:** sugestões de transferência (ex.: palavras-chave "TRANSFERENCIA", "APLICACAO"), contrapartes por valor/data, fundo sugerido por heurística — sempre com status `sugerida`.
- **Ambiguados:** remessa sem contraparte, divergência de data/valor, boleto com pagamento parcial — exigem decisão humana.
- **Desconhecidos:** código não mapeado; linha preservada em staging com `fundo_sugerido_id` nulo e pendência de classificação — não bloqueia o arquivo.

A conciliação deve preservar separadamente classificação da administradora, classificação analítica e resultado da auditoria. Divergência não é sinônimo de erro; nada é aprovado automaticamente e nada é excluído para "fechar" números.

---

## 7. Riscos e pendências

1. **Parsers PDF no backend:** não existem hoje no app; exigem implementação e testes com os arquivos reais.
2. **Leitor de extrato limitado a XLS/XLSX:** BTG e balancete são PDF.
3. **`carregar_outubro_2026_10.py` é local e hardcoded** — não pode ser reutilizado no DEV sem reescrita; usar apenas como referência de regras.
4. **Fontes já registradas no DEV:** reprocessamento precisa considerar dedup por hash e não duplicar `fontes_importacao`.
5. **Ausência de conciliação 2026-10 nos derivados:** não há baseline pronto; a conciliação deverá ser produzida pelo novo fluxo.
6. **Dados reais:** nenhum valor financeiro deve ser reproduzido em documentação versionada; relatórios devem mascarar valores.
7. **Identidade do usuário:** a conta DEV é vinculada somente ao condomínio canônico; A/B/C devem continuar inacessíveis.
8. **Sem seed/fictícios para preencher lacunas:** se um documento estiver ausente, registrar pendência.

---

## 8. Plano de implementação por fases (após autorização)

- **F1 — Observabilidade do envio:** tabela de estado por arquivo e RPC de progresso; reaproveitar `importacoes` e `status_competencia`.
- **F2 — Worker de processamento:** Edge Function `processar-documento`, disparo por webhook/register, idempotência por hash, parser XLS (reaproveitar regras do `leitorExtrato.js`) e PDFs.
- **F3 — Classificação e pendências:** integrar contas mapeadas, subtipos e códigos desconhecidos; UI de decisão.
- **F4 — Compilação:** `fn_compilar_competencia` idempotente; tabelas de série, composição, caixa local e aplicações.
- **F5 — Conciliação e relatórios:** estender `fn_reconciliar_competencia`; views de divergências com evidência; atualização do painel após aprovação.
- **F6 — Piloto 2026-10:** reprocessar os quatro arquivos já enviados no DEV, validar critérios de aceite, comparar com os documentos originais sem publicar valores.

Cada fase com testes multitenant e verificação de que A/B/C permanecem isolados.

---

## 9. Critérios de aceite do piloto

1. Enviar arquivos pela interface (já demonstrado no DEV).
2. Processar sem execução manual de BAT/Python.
3. Identificar a competência `2026-10`.
4. Compilar os dados.
5. Exibir reconhecidos e pendentes.
6. Executar conciliações.
7. Apresentar divergências com evidências.
8. Permitir decisões humanas.
9. Atualizar relatórios após aprovações.
10. Reprocessar sem duplicar.
11. Preservar originais.
12. Demonstrar isolamento multitenant.

Itens **não executados nesta etapa** não são classificados como aprovados.

---

## 10. Classificação da preparação

**CONCLUÍDA COM RESSALVAS.** Inventário e fluxo atual foram confirmados, incluindo o fato de que os quatro arquivos-piloto já estão no DEV e registrados como fontes, mas não processados. A ressalva é a ausência de parsers PDF no backend e de conciliação pronta para `2026-10`, além da dependência atual de scripts externos.

**PARE — aguardando autorização explícita para iniciar a implementação e a importação. Nenhuma escrita foi executada.**
