# FASE 15.3 — Contenção remota do repositório exposto

**Data:** 19/11/2026
**Natureza:** única operação remota autorizada — alteração de visibilidade e despublicação automática do Pages
**Alvo:** `andreperez27/anperez_condominios`
**Cópia de trabalho:** `%TEMP%\opencode\higienizacao\fase13_1_sanitizacao` (somente relatório e diário, sem push)

---

## 1. Estado anterior

Verificações somente leitura, feitas com `gh` autenticado como `andreperez27` e
com requisições HTTP anônimas. Evidências salvas em
`%TEMP%\opencode\fase15_3_evidencias\`.

| Item | Valor medido |
|---|---|
| Conta autenticada | `andreperez27` (User), escopos `gist`, `read:org`, `repo`, `workflow` |
| Nome exato | `andreperez27/anperez_condominios` |
| Proprietário | `andreperez27` — confere com a conta autenticada |
| Visibilidade | `public` (`private: false`) |
| Último push | `2026-11-14T22:48:36Z` — snapshot antigo, anterior à sanitização |
| Criação | `2026-11-11T21:04:15Z` |
| Branch padrão | `main` |
| Forks | `forks_count = 0`; lista de forks vazia |
| Arquivado | não (`is_archived: null`) |
| Homepage declarada | `https://andreperez27.github.io/anperez_condominios/` |
| Pages | `status = built`, `build_type = workflow`, `source = main:/`, `public = true`, `https_enforced = true` |
| URL do Pages | `https://andreperez27.github.io/anperez_condominios/` |

### 1.1 Confirmação de que é o repositório antigo

- O último push é de **14/11/2026**, data do snapshot anterior à sanitização.
- A cópia sanitizada local tem 50 commits e **nunca foi enviada**; o remoto antigo tem 5 commits.
- O repositório `andreperez27/anperez_condominios_dev` **não existe** (API retornou 404), portanto não havia risco de confundir o destino da operação.

### 1.2 Linha de base de acesso público (antes da alteração)

| URL | HTTP |
|---|---|
| `https://andreperez27.github.io/anperez_condominios/` | 200 |
| `https://andreperez27.github.io/anperez_condominios/docs/DIARIO_DE_BORDO.md` | 200 |
| `https://andreperez27.github.io/anperez_condominios/supabase/seed.sql` | 200 |
| `https://andreperez27.github.io/anperez_condominios/AGENTS.md` | 200 |
| `https://raw.githubusercontent.com/andreperez27/anperez_condominios/main/docs/DIARIO_DE_BORDO.md` | 200 |
| `https://api.github.com/repos/andreperez27/anperez_condominios` | 200 |

Conteúdo baixado? **Não.** As requisições registraram somente códigos de status e cabeçalhos; nenhum arquivo do condomínio foi salvo, lido em cópia ou enviado a outro serviço.

---

## 2. Operação executada

Comando único:

```powershell
gh repo edit andreperez27/anperez_condominios `
  --visibility private `
  --accept-visibility-change-consequences
```

- **Início:** `2026-11-19T15:51:55-03:00`
- **Conclusão:** `2026-11-19T15:51:56-03:00`
- **Resultado:** `EXIT=0`, sem saída de erro
- **`updated_at` remoto após a mudança:** `2026-11-19T18:51:09Z` (equivalente a 15:51:09 -03:00)

**Não foi necessária despublicação explícita do Pages**: a mudança de visibilidade removeu o site automaticamente. Nenhum outro comando de escrita remota foi executado.

---

## 3. Estado posterior

| Item | Valor medido |
|---|---|
| Visibilidade | `private` (`private: true`, `visibility: private`) |
| Proprietário / nome | inalterados |
| Pages | API retorna **404 Not Found** — site removido |
| URL do Pages | **404** após a expiração do cache (ver §4) |
| Repositório no `github.com` | **404** para acesso anônimo |
| API anônima do repositório | **404 Not Found** |
| Forks | `forks_count = 0`, lista vazia |
| Conteúdo Git remoto | inalterado — nenhum push, exclusão ou reescrita |
| `pushed_at` | inalterado: `2026-11-14T22:48:36Z` |

---

## 4. Resultado dos testes de acesso público

### 4.1 Imediatamente após a mudança (15:52 -03:00)

Algumas URLs ainda respondiam **200** por causa do cache da CDN:

| URL | HTTP | Evidência |
|---|---|---|
| `.../anperez_condominios/` | 200 | `X-Cache: HIT`, `Age: 28`, `Cache-Control: max-age=600` |
| `.../docs/DIARIO_DE_BORDO.md` | 200 | `X-Cache: HIT`, `Age: 27`, `max-age=600` |
| `.../supabase/seed.sql` | 200 | cache HIT |
| `.../AGENTS.md` | 200 | cache HIT |
| `raw.githubusercontent.com/.../docs/DIARIO_DE_BORDO.md` | 200 | `X-Cache: HIT`, `max-age=300` |
| `api.github.com/repos/andreperez27/anperez_condominios` | **404** (com cache-buster) |
| `github.com/andreperez27/anperez_condominios` | **404** |

O uso de query string de cache-buster e dos cabeçalhos `Cache-Control: no-cache` /
`Pragma: no-cache` **não** invalidou o cache de borda — as respostas continuavam
`X-Cache: HIT`. Portanto, o 200 imediato **não** indicava que o repositório
continuava público: indicava conteúdo em cache.

### 4.2 Após a expiração da TTL (16:03:17 -03:00)

Nova rodada com cache-buster, cerca de 11 minutos após a alteração:

| URL | HTTP |
|---|---|
| `https://andreperez27.github.io/anperez_condominios/` | **404** |
| `https://andreperez27.github.io/anperez_condominios/docs/DIARIO_DE_BORDO.md` | **404** |
| `https://andreperez27.github.io/anperez_condominios/supabase/seed.sql` | **404** |
| `https://andreperez27.github.io/anperez_condominios/AGENTS.md` | **404** |
| `https://raw.githubusercontent.com/andreperez27/anperez_condominios/main/docs/DIARIO_DE_BORDO.md` | **404** |
| `https://api.github.com/repos/andreperez27/anperez_condominios` | **404** |
| `https://github.com/andreperez27/anperez_condominios` | **404** |

**Resultado líquido:** nenhum dos endereços anteriormente expostos responde mais publicamente.

---

## 5. Situação do GitHub Pages

- Antes: site ativo, `status = built`, servido do branch `main`, raiz `/`.
- Depois: a API do Pages retorna **404 Not Found**; o site foi despublicado automaticamente pela mudança de visibilidade.
- Não foi executada nenhuma chamada de despublicação explícita, pois não havia mais o que despublicar.

---

## 6. Forks

- `forks_count = 0` antes e depois da alteração.
- A listagem via `GET /repos/andreperez27/anperez_condominios/forks` retornou **nenhum** fork.
- **Nenhuma ação foi executada em forks**, conforme a restrição da FASE 15.3.
- Registro expresso: mesmos sem forks conhecidos, tornar o repositório privado **não** tornaria privados forks de terceiros, caso existam no futuro.

---

## 7. Limitações da contenção

1. **Não é remediação.** A mudança de visibilidade interrompe novos acessos, mas não desfaz downloads, clones, cópias em cache local, indexação por motores de busca nem compartilhamentos já feitos.
2. **Cache de CDN.** Entre 15:52 e 16:03, o conteúdo antigo continuou disponível por cache (`max-age=600` no Pages, `300` no raw). Isso está encerrado, mas reforça que a exposição teve janela residual.
3. **Caches externos e indexadores.** Não é possível controlar caches de terceiros, arquivos em Wayback Machine, resultados de busca indexados, espelhos ou mensagens que tenham anexado o conteúdo.
4. **Forks e clones.** Nenhum fork foi identificado; clones locais já existentes permanecem com o conteúdo antigo e não são afetados.
5. **SHAs em API/raw.** Embora o acesso anônimo agora retorne 404, SHAs específicos podem ter sido copiados anteriormente. O pedido de purge ao suporte do GitHub continua como pendência (PD-13) e **não foi executado nesta fase**.
6. **Sem renomeação.** O nome `anperez_condominios` permanece ocupado pelo repositório agora privado; a liberação do nome para o repositório público de produção depende de autorização futura (FASE 15.4).

---

## 8. Restrições cumpridas

Não foram executados nesta fase: renomeação, arquivamento, exclusão de arquivos, exclusão de repositório, criação de repositórios, push, force push, reescrita de história, alteração de código no repositório sanitizado, alteração no Supabase, criação ou uso de PAT novo e publicação de novo aplicativo. O conteúdo Git do repositório remoto não foi modificado.

As únicas escritas locais são este relatório e a atualização do diário de bordo, **sem commit e sem push**.

---

## 9. Pendências após a contenção

| Item | Situação |
|---|---|
| Renomear o repositório antigo para `anperez_condominios_arquivo` | **não autorizado nesta fase** — aguardando FASE 15.4 |
| Criar repositório privado de desenvolvimento | pendente |
| Criar repositório público de artefato | pendente |
| Publicar o `dist/` | pendente |
| Ajustar Site URL/redirect URLs do Supabase | pendente |
| Pedido de purge dos SHAs antigos (PD-13) | pendente |
| Inspecionar `logo.png` (PD-12), PD-01 a PD-06, PD-08 a PD-11 | pendentes |

---

## 10. Evidências preservadas

Diretório: `%TEMP%\opencode\fase15_3_evidencias\`

- `usuario.json`, `repositorio-antecessor.json`, `pages-antecessor.json`, `forks.json`
- `horario.txt`, `operacao.txt`
- `repositorio-depois.json`, `pages-depois.json`, `forks-depois.txt`
- `estado-final.json`, `pages-final.json`
- `acesso-publico-depois-ttl.txt`, `aguarde.txt`

Nenhum desses arquivos contém dado do condomínio — apenas metadados, URLs e códigos de status HTTP.

---

## 11. Conclusão

A exposição pública do repositório `andreperez27/anperez_condominios` foi **contida**: visibilidade alterada para privada às 19/11/2026 15:51:55–15:51:56 -03:00, Pages despublicado automaticamente e todos os endereços testados retornando HTTP 404 após a expiração do cache de CDN. Nenhum fork foi identificado.

**Execução interrompida conforme determinado. FASE 15.4 não iniciada. Aguardando nova autorização para renomear o repositório antigo e criar o repositório público de produção.**
