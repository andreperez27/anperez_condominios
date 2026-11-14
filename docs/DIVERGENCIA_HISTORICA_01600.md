# DIVERGÊNCIA HISTÓRICA — MIGRATION `20261111001600`

**ANPEREZ Condomínios · Fase 1.4 / F5 · 14/11/2026**

> Documento **diagnóstico**. Nenhuma migration foi alterada, nenhum
> `migration repair` foi executado, nenhum dado remoto foi tocado.

---

## 1. O que é

A migration `20261111001600_fase0_lista_grants_permitidos.sql` cria a tabela
`config_grants_permitidos` — **a lista do que `anon`/`authenticated` podem
ter** (a fonte única de verdade do drift T42).

A comparação do **histórico real do hospedado** (export data-only do Gate A,
`07_migrations_history_data.sql`) com o **arquivo local** mostra que:

| Versão | Divergência | Tipo |
|---|---|---|
| `20261111001600` | o `statements` registrado no hospedado **difere** do arquivo local | **DDL** (a semente da lista) |
| `00100`, `00700`, `00800`, `00900`, `01100` | o `statements` registrado difere do arquivo local **só em comentários** | **documental** |
| as outras 15 | **idênticos** (ignorando o *split* em statements e os `;`, que é o que o CLI faz ao gravar) | — |

**Causa:** os arquivos locais dessas migrations foram **editados depois** do
push (a lista de grants e os comentários foram revistos nas fases seguintes).
Como o `supabase db push` compara **números de versão**, não conteúdo, essas
edições **nunca serão aplicadas** ao hospedado — o que está lá é o que foi
executado em 12/11/2026.

---

## 2. Classificação: **documental**, não funcional

| Pergunta | Resposta |
|---|---|
| O schema do hospedado diverge do local por causa disso? | **Não.** As migrations já aplicadas criaram os mesmos objetos; o que mudou depois foi só o *conteúdo* da lista de grants e comentários. |
| O push vai reaplicar a `01600`? | **Não** — a versão já está registrada. |
| É preciso `migration repair`? | **Não — e NÃO é permitido** (o Gate C é a etapa autorizada para tocar no histórico remoto; e não há necessidade: o histórico está correto, é o *arquivo local* que é uma foto de outro momento). |
| Há risco de segurança? | **Não.** A lista é verificada pelo drift T42 **contra as ACLs reais** em cada ambiente — e ambos são internamente consistentes (ver §4). |

### A diferença de DDL da `01600`, em detalhe

O `statements` hospedado da `01600` insere a lista **na ordem original**; o
arquivo local foi revisto e a ordem/lista mudou. O efeito prático está
contido em três migrations já aplicadas ou ainda pendentes:

| Migration | Efeito na lista | Estado |
|---|---|---|
| `01900` | apaga a linha de `config_grants_permitidos` (a própria lista é técnica, não se concede) | **aplicada** no hospedado |
| `02400` | insere as 4 linhas de `storage` | pendente |
| `02700`, `02800`, `02900` | inserem as 4 views novas (todas com `on conflict do nothing`) | pendentes |

---

## 3. Estado final equivalente (comprovado)

Simulação do estado da lista **depois** do push das 13 pendentes:

| Ambiente | Linhas na lista |
|---|---|
| Hospedado hoje (Gate A, 14/11/2026 14:18) | **16** |
| Hospedado depois do push (16 + 4 `storage` + 4 views) | **24** |
| Local hoje (após a Fase 1.4) | **23** |

A **única** diferença é a linha

```
public | granularidade_ordem | authenticated | SELECT
```

que o **hospedado tem** e o **local não tem** — porque a `01600` local foi
revista e o grant saiu do arquivo (e, com ele, da lista local).

> ⚠️ Essa diferença é **funcional** (um grant real), não documental — e por
> isso ela **não** pertence a este documento. Ela é o **achado A-05**, tratado
> na **Fase 1.4 / F4** (assinatura de privilégios + comparador entre
> ambientes).
>
> A correção de um grant real é matéria de **migration nova** (nunca de
> reescrita de histórico) — a ser decidida no Gate C, com o procedimento de
> alteração de ACLs documentado.

---

## 4. Por que nenhum ambiente está inconsistente

O drift T42 compara, **dentro** de cada ambiente, a lista permitida com as
**ACLs reais**:

| Ambiente | `granularidade_ordem` tem grant p/`authenticated`? | Lista tem a linha? | T42 |
|---|---|---|---|
| Hospedado | **sim** (comprovado no export do Gate A: `GRANT SELECT ON TABLE "public"."granularidade_ordem" TO "authenticated"`) | **sim** | ✅ |
| Local | **não** (medido agora: `has_table_privilege('authenticated', …) = false`) | **não** | ✅ |

Cada ambiente é internamente **consistente** — por isso o drift atual (que é
autocontido) nunca acusou nada. A divergência **entre** eles só é visível
pela assinatura de privilégios da F4.

---

## 5. Decisões da Fase 1.4 (F5)

| Decisão | Razão |
|---|---|
| **Não** editar a `01600` local | Ela é o registro do que foi executado; editá-la destruiria a rastreabilidade e não traria benefício (ela nunca será reaplicada) |
| **Não** usar `migration repair` | O histórico remoto está **correto**; o que divergiu foi o arquivo local. `repair` seria usada para reescrever o histórico — proibido |
| **Não** tocar no dado remoto | Nenhuma operação remota nesta fase |
| **Não** corrigir o grant do `granularidade_ordem` por migration local silenciosa | Um grant é dado de ACL: mexer nisso é decisão de **Gate C**, com o procedimento documentado (e não um efeito colateral de outra migration) |
| **Documentar** a divergência | Este documento |

---

## 6. Como reproduzir a comparação

```powershell
# 1) a assinatura do ambiente (local, por exemplo)
docker exec supabase_db_anperez_condominios psql -U postgres -d postgres `
    -X -A -t -q -v ON_ERROR_STOP=1 `
    -f /tmp/drift_entre_ambientes.sql > assinatura.txt

# 2) a comparação com o histórico (o que o hospedado registrou)
python supabase\tests\compara_entre_ambientes.py assinatura.txt hosted.txt
```

E a conferência direta entre o **statement hospedado** e o **arquivo local**
(o que a auditoria de prontidão usou):

```python
# normaliza (remove `;` e espaços) e compara os textos
```

O resultado medido em 14/11/2026: **15 idênticos, 5 só em comentário, 1 com
divergência de DDL** (a `01600`).

---

## 7. O que a Fase 1.4 fez pelo ambiente local

A `03000_fase0_catalogo_granularidade.sql` (nova) garante que a tabela
**técnica** `granularidade_ordem` tenha conteúdo em **todo** ambiente —
inclusive no hospedado, que **não recebe o seed** (e onde ela estava
**vazia**, comprovado pelo export do Gate A). Sem isso:

- `fn_atualizar_visibilidade` recusaria **toda** granularidade
  (`granularidade desconhecida`) → a política de visibilidade de qualquer
  condomínio do hospedado seria **impossível** de configurar;
- o gatilho de inicialização (F3) violaria a FK e o condomínio **não poderia
  ser criado**.

---

*Documento gerado na Fase 1.4 (F5). Sem operação remota, sem alteração de
migration aplicada, sem `migration repair`.*
