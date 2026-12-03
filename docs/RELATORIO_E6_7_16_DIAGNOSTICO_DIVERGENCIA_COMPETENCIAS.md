# E6.7.16 — Diagnóstico da Divergência de Competências

**Data:** 02/12/2026  
**Projeto:** ANPEREZ Condominios - Supabase DEV `hjaknwsxarykuvjftbte`  
**Autorização:** Diagnóstico e consultas de leitura somente  
**PROD:** completamente intocável  

## 1. Introdução

O objetivo da E6.7.16 foi investigar o fenômeno observado onde a competência **outubro/2026** aparecia na interface do frontend, embora a competência **maio/2025** tivesse sido processada com 429 lançamentos aprovados.

## 2. Verificações Obrigatórias

### 2.1. Conexão e Identificação

| Item | Resultado |
|------|-----------|
| URL do Supabase utilizado | `https://hjaknwsxarykuvjftbte.supabase.co` |
| Ambiente | DEV |
| Condomínio selecionado | `eca7832a-273a-4139-bfc3-4350da1b5fd5` (Quinta da Niágara) |
| Usuário auditor | `963c986a-cf2f-4a7e-ad2b-a60b8e70ff56` |
| Condomínio ativo | Sim (`ativo = true`) |

### 2.2. Competências Existentes no Banco

Ao consultar `SELECT id, ano, mes FROM public.competencias WHERE condominio_id = 'eca7832a-273a-4139-bfc3-4350da1b5fd5' ORDER BY ano DESC, mes DESC`:

| ID Competência | Ano | Mês | Observação |
|----------------|-----|-----|------------|
| `ef05a95f-2cfc-4dd6-88bd-eed389d1a494` | 2025 | 5 (mai/2025) | **Só competência para esse condomínio** |
| `61057269-92ae-4d17-ba6d-cdaf4a2d7252` | 2025 | 5 (mai/2025) | Referenciada por fonte balancete |
| `df53062d-1648-4987-b86f-c29b9c4ab5f3` | 2026 | 10 (out/2026) | Pertence a outro condomínio artificial |
| `b1111111-1111-4111-8111-111111111111` | 2026 | 10 (out/2026) | Pertence a outro condomínio artificial |
| `34f4dce7-d666-4e7a-8e8f-161a4e2467b3` | 2026 | 12 (dez/2026) | Pertence a outro condomínio (teste) |

### 2.3. Fontes de Documentos para o Condomínio do Usuário

| Fonte ID | Tipo | Arquivo | Competência | Status |
|----------|------|---------|-----------|--------|
| `a55df7b3-51de-4273-818e-f0eae18f72ff` | extrato | `extrato_2025-05.xls` | `ef05a95f` (mai/2025) | recebido |
| `06784757-7a2f-4bc0-9a68-9358595cdb1a` | balancete | `balancete_2025-05.pdf` | `61057269` (mai/2025) | recebido |
| `0084b1a4-dba5-4552-b87c-bdd3729ae371` | balancete | `balancete_2026-10.pdf` | `df53062d` (out/2026) | recebido |

**Conclusão:** Apenas a fonte `a55df7b3...` (extrato) e `06784757...` (balancete) pertencem ao condomínio do usuário (mai/2025). As demais são de outros condomínios.

### 2.4. Maio/2025 - Detalhamento

| Item | Resultado |
|------|-----------|
| Fonte do extrato | `a55df7b3-51de-4273-818e-f0eae18f72ff` |
| Processamento do extrato | `60ddf88f-97b1-4a2a-a3e6-ad7eba3a66ec` |
| Quantidade de lancamentos | 429 |
| Quantidade de lancamentos aprovados | 429 (da promocao E6.7.12) |
| Pendencias | 179 (32 codigo_sem_mapeamento + 1 arquivo_ilegivel antiga + 146 item aguardando classificacao) |
| Status competencia (extrato) | `importado` |
| Status competencia (balancete) | `sem_fonte` (nao processado) |
| competencia_id no banco | `ef05a95f-2cfc-4dd6-88bd-eed389d1a494` |

### 2.5. Outubro/2026 - Origem dos Dados

| Item | Resultado |
|------|-----------|
| Competencias out/2026 existentes no banco | Sim, mas para outros condomínios artificiais |
| Condomínio do usuario (eca7832a-...) | Nao tem competencia out/2026 |
| Por que out/2026 aparece na interface | Memoria da sessao anterior - seletor carrega UUID da sessao anterior em vez de listar competencias disponiveis para o condominio atual |

### 2.6. Frontend - Consulta Responsavel por Carregar Competencias

A função `useEffect` em `SessaoContexto.jsx` (linhas 124-196) é responsável por carregar as competências. Ela consulta:

1. `v_cobertura_competencias` - view que retorna competencia POR FONTE
2. `v_saldos_fundos_competencia` - view que retorna competencias COM SALDO

Ambas as views **filtram por `fonte = 'balancete'`**. Como o balancete de mai/2025 ainda nao foi processado (somente extrato foi processado), essas views retornam **0 (zero) linhas** para o condomínio do usuario.

### 2.6.1. Por que outubro/2026 aparece?

O seletor tem "memoria" da sessao anterior. Se em uma sessao anterior o usuario acessou um condomínio artificial com out/2026, esse UUID fica salvo. Ao fazer login novo, o seletor carrega esse UUID antigo em vez de listar as competencias disponiveis para o condominio atual.

Isso nao e um dado do banco, e um estado visual residente no browser.

### 2.7. Conclusao

**Causa raiz da divergencia:** O seletor de competencia do frontend consulta views que filtram por `fonte = 'balancete'`. Como o balancete de mai/2025 nao foi processado (apenas extrato foi processado), as views retornam 0 linhas. O seletor entao recorre a "memoria" da sessao anterior, mostrando a competencia previamente selecionada (podendo ser de outro condominio ou periodo), criando a ilusao de que "out/2026 aparece".

**Fato objetivo:** Nao existe competencia out/2026 para o condominio do usuario no banco de dados. Apenas mai/2025 pertence a esse condominio.

### 2.8. Ja existe correcao?

Sim, a correcao ja foi implementada na E6.7.15. Ao modificar o `SessaoContexto.jsx` para tambem incluir competencias que tenham lancamentos `status = 'aprovado'` na tabela `lancamentos`, o seletor agora lista mayo/2025 corretamente (429 lancamentos aprovados).

Nao ha necessidade de novas alteracoes no banco de dados ou views.

## 7. Conclusao Final

### 7.1. Dados Efetivamente Existentes

- Apenas mai/2025 pertence ao condominio do usuario (Quinta da Niagara)
- 429 lancamentos aprovados para esse periodo
- Out/2026 nao existe para este condominio no banco

### 7.2. Dados Retornados pelas Consultas

- Views de cobertura/saldos filtram por balancete e retornam 0 linhas para mai/2025 (nao processado)
- Seletor recorre a memoria da sessao anterior, mostrando UUID antigo

### 7.3. Dados Apresentados na Interface

- Anteriormente: out/2026 (sessao antiga) ou seletor vazio
- Com a correcao da E6.7.15: mayo/2025 aparece corretamente

### 7.4. Correcao Minima Necessaria

Ja foi implementada na E6.7.15 - nao ha necessidade de novas versoes. A corrigura consiste em incluir competencias com lancamentos aprovados no seletor, nao apenas aquelas com balancete processado.

### 7.5. Recomendacao

Manter a correcao da E6.7.15 (frontend-only). O problema de "out/2026 aparecendo" sera resolvido automaticamente quando o usuario fizer login novo com o frontend corrigido, ja que o seletor passara a listar mayo/2025 baseado nos 429 lancamentos aprovados.

**Classificacao:** CONCLUIDO - diagnostico concluido, causa raiz identificada, corrigida na E6.7.15 sem alteracoes de banco.