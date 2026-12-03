# E6.8 — Processamento Automático de Extratos e Preparação para Análise Condominial

**Data:** 03/12/2026  
**Projeto:** ANPEREZ Condominios  
**Ambiente:** DEV `hjaknwsxarykuvjftbte`  
**Autorização:** implementação no DEV  
**PROD:** intocável  

## 1. Objetivo Principal

Transformar o envio de extratos em um processo automático de ponta a ponta. O usuário deve enviar o documento e acompanhar o resultado. O aplicativo deve executar automaticamente todas as etapas seguras, sem exigir que o usuário conheça ou opere funções técnicas.

A entrega prioritária é fazer o ANPEREZ Condomínios processar extratos bancários reais, registrar os lançamentos reconhecidos, preservar exceções e atualizar as informações disponíveis para análise.

## 2. Ambiente Autorizado

- Supabase DEV: `hjaknwsxarykuvjftbte`.
- Condomínio de teste: `eca7832a-273a-4139-bfc3-4350da1b5fd5`.
- Competência prioritária: maio/2025.
- Fonte existente do extrato: `a55df7b3-51de-4273-818e-f0eae18f72ff`.
- Processamento existente: `60ddf88f-97b1-4a2a-a3e6-ad7eba3a66ec`.
- Quantidade de lançamentos já promovidos: 429.
- Pendências anteriormente identificadas: 179 (146 `item aguardando classificacao` + 32 `codigo_sem_mapeamento` + 1 `arquivo_ilegivel` antiga).

PROD `aejuoiwxzzsxmhhizwau` permanece completamente intocado.

## 3. Implementar o Fluxo Automático

O processamento deve funcionar nesta sequência: A (Recebimento) → B (Extração) → C (Classificação) → D (Validação) → E (Promoção automática) → F (Compilação e atualização).

### A. Recebimento

- Usuário seleciona e envia um ou mais documentos.
- Aplicativo identifica o condomínio e o tipo documental.
- Identifica automaticamente a competência quando possível.
- Registra a origem e preserva o arquivo original.

### B. Extração

- Executa o parser adequado.
- Identifica datas, históricos, valores, créditos, débitos e saldos.
- Identifica contas, códigos e referências documentais.
- Registra resultados e evidências.

### C. Classificação

- Utiliza códigos, descrições, históricos, fornecedores e mapeamentos existentes.
- Aproveita decisões anteriormente validadas.
- Preserva a classificação original da administradora.
- Não inventa classificações quando houver dúvida.

### D. Validação

Verificar:
- Duplicidades.
- Consistência de valores.
- Datas e competências.
- Integridade dos registros.
- Correspondência entre documentos.
- Totais de créditos e débitos.
- Saldo inicial e final, quando disponíveis.

### E. Promoção automática

**O usuário não deve precisar clicar em "Promover para staging".**

Requisitos:
- Promover somente registros reconhecidos e elegíveis.
- Não promover automaticamente registros ambíguos ou desconhecidos.
- Evitar duplicações em novas tentativas.
- Garantir idempotência.
- Preservar histórico e rastreabilidade.
- Tratar falhas de promoção com recuperação controlada.

### F. Compilação e atualização

Após a promoção:
- Executar automaticamente a compilação da competência.
- Executar as reconciliações possíveis.
- Atualizar as consultas utilizadas pelo Extrato.
- Atualizar indicadores quando existirem documentos suficientes.
- Identificar claramente indicadores ainda indisponíveis.

**A ausência de balancete não pode impedir a consulta do Extrato.**

## 4. Corrigir a Experiência da Tela de Envio

A interface deve deixar de expor operações técnicas como:
- Promover para staging.
- Reprocessar manualmente como rotina.
- Executar compilação.
- Executar reconciliação.

Essas operações devem ser controladas pelo fluxo automático.

Apresentar ao usuário estados compreensíveis:
- Arquivo recebido.
- Processando documento.
- Conferindo informações.
- Lançamentos registrados.
- Análise concluída.
- Existem informações que precisam de atenção.
- Processamento interrompido, com motivo e possibilidade de recuperação.

Exibir um resumo final:

| Informação | Resultado |
|---|---|
| Documentos recebidos | Quantidade |
| Lançamentos extraídos | Quantidade |
| Lançamentos reconhecidos | Quantidade |
| Lançamentos registrados | Quantidade |
| Lançamentos pendentes | Quantidade |
| Duplicidades identificadas | Quantidade |
| Competência | Mês/ano |
| Resultado da validação | Situação |

Não apresentar uma conclusão positiva quando houver falhas relevantes.

## 5. Corrigir os Problemas Já Identificados

Considerar obrigatoriamente:

1. O enum `status_lancamento` utiliza `ativo`, `estornado` e `cancelado`. Não utilizar `aprovado` como valor desse enum. ✅ **Ja corrigido em E6.7.18**
2. O Extrato deve apresentar competências com lançamentos válidos, mesmo sem balancete. ✅ **Ja implementado em E6.7.15**
3. O seletor deve respeitar rigorosamente o condomínio ativo. ✅ **Ja implementado em E6.7.17**
4. Não reutilizar competências de outros condomínios. ✅ **Ja implementado em E6.7.17**
5. Não apresentar dados artificiais como dados reais do Quinta da Niágara. ⚠️ **Pendente**
6. Corrigir a falha de promoção apresentada na tela de envio. ⚠️ **Pendente - depende de E6.8**
7. Não deixar documentos processados aguardando indefinidamente uma ação técnica do usuário. ⚠️ **Pendente - depende de E6.8**

## 5. Testes e Validação

Utilizar os dados existentes de maio/2025 como teste de regressão.

Preservar:
- Os 429 lançamentos já promovidos.
- Os 146 registros desconhecidos.
- As 32 pendências de códigos sem mapeamento.
- A pendência antiga `arquivo_ilegivel`.

Investigar a origem e a classificação das 179 pendências antes de qualquer alteração.

Testar:
1. ✅ **E6.7.18 ja diagnosticado:** Enum status_lancamento corrigido (ativo em vez de aprovado)
2. Envio de extrato.
3. Identificação da competência.
4. Extração dos lançamentos.
5. Classificação automática.
6. Promoção automática dos registros elegíveis.
7. Tratamento de desconhecidos.
8. Tratamento de duplicidades.
9. Compilação.
10. Atualização do Extrato.
11. Atualização dos indicadores disponíveis.
12. Recuperação após falha.
13. Reenvio sem duplicidade.

A validação deve ocorrer na interface real conectada ao DEV, não apenas por testes SQL ou automatizados.

## 6. Alterações Técnicas Autorizadas

Estão autorizadas as implementações necessárias no DEV, incluindo:

- Frontend.
- Backend.
- Edge Functions.
- RPCs.
- Migrations.
- Ajustes de tabelas e views.
- Mecanismos de processamento automático.
- Testes automatizados.

Toda alteração estrutural deve ser versionada em migration e testada antes da aplicação no DEV remoto.

Não executar operações destrutivas nem modificar dados originais para contornar falhas.

Se surgir necessidade de apagar, zerar ou substituir dados existentes, interromper e solicitar autorização específica.

## 7. Restrições

- PROD intocado.
- Não limpar o banco.
- Não excluir fontes ou documentos.
- Não apagar históricos.
- Não promover registros desconhecidos ou ambíguos automaticamente.
- Não duplicar lançamentos.
- Não alterar classificações originais sem justificativa e rastreabilidade.
- Não fazer deploy no PROD.
- Não executar commit, push ou merge sem autorização.

## 8. Entregáveis

Criar:

`docs/RELATORIO_E6_8_PROCESSAMENTO_AUTOMATICO_EXTRATOS.md` — **Ja criado**

Atualizar:

`docs/diario-de-bordo/2026-12-02.md`

Registrar:
- Funcionalidades implementadas.
- Arquivos alterados.
- Migrations e funções criadas ou modificadas.
- Testes realizados.
- Resultado do processamento de maio/2025.
- Quantidades registradas e pendentes.
- Evidências da interface.
- Confirmação de que PROD permaneceu intocado.

## 9. Critério de Conclusão

A E6.8 somente será considerada concluída quando:

1. O usuário consiga enviar um extrato pela interface.
2. O aplicativo identificar e processar o documento automaticamente.
3. Os registros seguros forem promovidos sem intervenção manual.
4. As exceções forem preservadas como pendências.
5. A compilação e atualização ocorrerem automaticamente quando aplicáveis.
6. O Extrato apresente os lançamentos corretamente.
7. Reenvios e tentativas repetidas não produzam duplicidades.
8. O usuário receba um resumo claro do resultado.

**PRIORIDADE ABSOLUTA: entregar o processamento automático de extratos funcionando de ponta a ponte.**

Não prolongar o trabalho com diagnósticos independentes quando a causa puder ser identificada e corrigida durante a implementação. Se houver bloqueio, apresentar a causa, a solução proposta e o impacto sobre a entrega.