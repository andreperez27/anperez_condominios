
### E6.7.18 — Diagnóstico da Divergência Real entre Interface e Banco

**Data:** 03/12/2026
**Projeto:** ANPEREZ Condominios
**Ambiente:** DEV `hjaknwsxarykuvjftbte`
**Classificação:** BLOQUEADA — bug crítico encontrado
**Motivo:** Classe de enumeração `status_lancamento` não contém valor `'aprovado'`

#### 1. Diagnóstico da Causa Raiz

A query no `SessaoContexto.jsx` estava filtrando por `.eq('status', 'aprovado')`, mas o enum `status_lancamento` tem apenas `{ativo, estornado, cancelado}`. Todos os 429 lancamentos têm `status = 'ativo'`. A query 'aprovado' retornava 0 resultados, fazendo o seletor ficar sem opções.

#### 2. Correção Aplicada

Arquivo modificado: `front/src/context/SessaoContexto.jsx` - alterado `.eq('status', 'aprovado')` para `.eq('status', 'ativo')`

#### 3. Próximos Passos

Reiniciar frontend, limpar localStorage, validar visualmente que maio/2025 aparece e 429 lancamentos são visiveis.

#### 4. Impacto

Esse bug explica exatamente por que a interface não mostrava maio/2025 mesmo após E6.7.17. O relatório detalhado está em `docs/RELATORIO_E6_7_18_DIAGNOSTICO_REAL_INTERFACE_DADOS.md`.

---