# Relatorio da FASE 15.33 - Replicacao da Opcao 1, configuracao do remoto e iniciar-local.bat

**Data:** 21/11/2026
**Classificacao:** **APROVADA**
**Objetivo:** concluir a Opcao 1 no repositorio local `G:\Anperez_Condominios`, aplicar a configuracao pendente no Supabase remoto e fazer o `iniciar-local.bat` abrir o navegador automaticamente.

Autorizacao expressa do usuario ("sim, depois altere o arquivo iniciar.bat para entrar direto no navegador"). Nao houve commit, push, publicacao ou alteracao no workflow/Supabase Auth. Nenhum valor de chave/token foi exibido.

---

## 1. Replicacao da Opcao 1 no G:

| Acao | Evidencia |
|---|---|
| Backup do `.env.local` anterior | `G:\Anperez_Condominios\front\.env.local.bak-20261121` (395 bytes) |
| Copia do `.env.local` da worktree | `G:\Anperez_Condominios\front\.env.local` (255 bytes) |
| Conteudo (somente prefixos) | `VITE_SUPABASE_URL=https://aejuoiwxzzsxmhhizwau.supabase.co` / `VITE_SUPABASE_ANON_KEY=sb_publishable_...` |

O arquivo antigo apontava para o Supabase local (`127.0.0.1:54321`) e foi preservado no backup. Reverter e so copiar o `.bak` de volta.

---

## 2. Configuracao pendente aplicada no remoto

Foram executados, via Management API (`POST /v1/projects/{ref}/database/query`), os INSERTs extraidos do `seed.sql` versionado para as tabelas que estavam vazias em producao. Todos usam `on conflict ... do nothing` — nao alteram registros preexistentes.

| Tabela | Antes | Depois |
|---|---|---|
| `public.rubricas` | 0 | **31** |
| `public.rubrica_aliases` | 0 | **55** |
| `public.contas_origem` | 0 | **19** |
| `public.unidades` | 0 | **72** |
| `public.config_retencao_acesso` | 0 | **1** |
| `public.config_documentos_esperados` | 0 | **4** |

Ja existiam e nao foram alterados: `condominios` (1), `fundos` (7), `competencias` (16), `config_visibilidade` (4), `membros` (1).

**Nao foram importados lancamentos** — isso depende do importador (ainda nao implementado). O painel passa a ter a estrutura de classificacao, mas os saldos continuarao sem valores ate a importacao.

---

## 3. `iniciar-local.bat` — navegador automatico e sem Docker

| Arquivo | Situacao |
|---|---|
| `G:\Anperez_Condominios\iniciar-local.bat` | alterado |
| `G:\Anperez_Condominios\iniciar-local.bat.bak-20261121` | backup (6374 bytes) |
| `G:\Anperez_Condominios\abrir-navegador.ps1` | novo (620 bytes, sintaxe validada) |

### 3.1 O que mudou

- **Removido** o bloco que verifica/inicia o Docker Desktop e roda `supabase start`. O backend agora e o remoto configurado no `.env.local`.
- **Adicionada** a verificacao de existencia de `front\.env.local` com mensagem clara se faltar.
- **Adicionado** `start "" /min powershell ... -File "%~dp0abrir-navegador.ps1"` logo antes do `npm run dev`: o script espera ate o Vite responder na porta 3000 (ate 90 s) e entao abre o navegador padrao.
- Mensagens de saida atualizadas: "Backend remoto" e "O navegador sera aberto automaticamente".
- Cabecalho documenta como reverter usando os backups.

### 3.2 Uso

```text
G:\Anperez_Condominios\iniciar-local.bat
```

O navegador abre sozinho em `http://127.0.0.1:3000`. Para reverter ao modo antigo: restaurar `iniciar-local.bat.bak-20261121` e `front\.env.local.bak-20261121`.

---

## 4. Riscos e ressalvas

1. Desenvolvimento e producao compartilham o mesmo banco — alteracoes no `localhost:3000` afetam o condominio real.
2. Os dados inseridos no remoto sao de **configuracao sintetica** do seed (taxonomia, unidades numericas), nao dados financeiros reais.
3. O script `abrir-navegador.ps1` usa `ExecutionPolicy Bypass` apenas para si mesmo, sem alterar a politica do sistema.
4. Os backups ficam no proprio `G:\Anperez_Condominios` — nao sao versionados? O `.bat.bak` e o `.env.local.bak` devem ser conferidos quanto ao `.gitignore` (o `.env.local` e ignorado; `.bak` pode nao ser). Recomenda-se nao commitar esses arquivos.

---

## 5. Conclusao

**APROVADA.**

A Opcao 1 foi concluida no ambiente que o usuario realmente usa: `.env.local` replicado com backup, configuracao do seed aplicada no remoto (31 rubricas, 55 aliases, 19 contas, 72 unidades, retencao e 4 documentos esperados) e `iniciar-local.bat` ajustado para abrir o navegador automaticamente sem Docker, com backups e caminho de reversao documentados.

**Pendencia restante:** importacao dos lancamentos financeiros reais (importador ainda a implementar) para que os saldos e graficos do painel tenham dados. Nada disso foi executado nesta fase.
