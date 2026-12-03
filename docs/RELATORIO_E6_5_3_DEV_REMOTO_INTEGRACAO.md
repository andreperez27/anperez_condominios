# E6.5.3 — Transição para Supabase DEV remoto, integração da importação e limpeza controlada do Docker

**Data:** 27/11/2026  
**Repositório:** `G:\Anperez_Condominios`, branch `main`, HEAD `3e3b5fe3862e26ede01184bf4c83f1a8e54623c2`  
**DEV:** `hjaknwsxarykuvjftbte` — ANPEREZ CONDOMÍNIOS — DEV  
**PROD:** `aejuoiwxzzsxmhhizwau` — não tocada  
**Classificação final: APROVADA COM RESSALVAS.**

---

## 1. Diagnóstico do Supabase DEV

O projeto foi consultado primeiro por operações somente leitura. `supabase projects list` confirmou:

| Campo | Valor |
|---|---|
| Project Ref | `hjaknwsxarykuvjftbte` (exatamente o informado) |
| Nome | `anperez_testes` |
| Status | `ACTIVE_HEALTHY` |
| Região | `us-east-1` |
| Postgres | 17.12.0.002 (host `db.hjaknwsxarykuvjftbte.supabase.co`) |
| Extensões | 5 |
| Papéis de plataforma | `anon`, `authenticated`, `service_role`, `supabase_auth_admin`, `supabase_storage_admin` |
| Estado inicial | 0 tabelas em `public`, 0 views, 0 funções, 0 versões no histórico de migrations, 0 buckets, 0 usuários de Auth |

Não foi presumido que o projeto estava vazio: a conclusão veio da auditoria (`scripts/e653_dev_audit.py`, evidência `%TEMP%\opencode\e653_dev\auditoria_dev.json`). Nada foi apagado, substituído ou reparado.

Após as migrations: 63 versões no histórico, 71 tabelas, 881 colunas, 24 views, 20 triggers, 65 policies, 284 constraints. As 110 funções em `public` incluem os helpers `test_*` criados pelas tentativas de pgTAP — diferença ambiental de teste, não estrutura de negócio.

---

## 2. Credencial e confirmação de Project Ref

A senha do Postgres **não** foi enviada no chat, gravada em arquivo, exibida em log nem usada como argumento de comando. Foi implementado `scripts/e653_dev.ps1`:

- lê a senha com `Read-Host -AsSecureString`;
- converte para texto apenas em memória;
- exporta `SUPABASE_DB_PASSWORD` e `PGPASSWORD` somente para os processos filho;
- confirma o Project Ref antes de **cada** operação remota;
- aborta se o ref for `aejuoiwxzzsxmhhizwau` (PROD);
- limpa as variáveis e a senha em bloco `finally`.

O helper `scripts/verificar-ref-supabase.ps1` imprime ref, nome, região e status, e bloqueia PROD. Foi executado antes de cada aplicação/dry-run/consulta remota nesta etapa.

---

## 3. Diferenças de schema e migrations aplicadas

O dry-run (`supabase db push --dry-run --linked`) listou as 63 migrations locais como pendentes, sem operações destrutivas (`DROP SCHEMA`, `TRUNCATE`, `RESET`). Foi revisado antes da escrita. Em seguida, `supabase db push --linked --yes` aplicou as 63 versões, de `20261111000100` a `20261128000100`.

Migrations adicionais criadas nesta etapa:

| Arquivo | Finalidade | SHA256 |
|---|---|---|
| `supabase/migrations/20261128000100_fn_importar_extrato_web_retorno_aprovacao.sql` | Acrescenta `staging_ids_mapeados` e `staging_ids_pendentes` ao retorno da RPC de importação, para aprovação seletiva | `1f790cb437c00511cafce06ae4bf3ee79c418cedf58197d4573fac0d0a646dad` |

Dependências: a migration é posterior às cinco corretivas da E6.5.2, preserva a assinatura e as chaves antigas do retorno, mantém `SECURITY DEFINER`, owner `app_owner`, `search_path` fixo e validação de papel no banco. Nenhuma migration histórica foi editada e nenhum `migration repair` foi usado.

O aviso de "failed to cache migrations catalog" do pg-delta é exclusivo de cache local da CLI; as migrations foram aplicadas e confirmadas por consulta ao histórico remoto.

---

## 4. Configuração do frontend

Arquivos criados (nenhum segredo versionado):

- `front/.env.devremoto.local` — `VITE_SUPABASE_URL=https://hjaknwsxarykuvjftbte.supabase.co`, anon key pública e `VITE_AMBIENTE=devremoto` (ignorado pelo Git via `.env.*.local`).
- `front/.env.devremoto.example` — exemplo sem valores secretos.
- `scripts/verificar-ref-supabase.ps1` — trava de ambiente.

O cliente Supabase existente (`front/src/lib/supabaseClient.js`) foi mantido: usa apenas `VITE_SUPABASE_URL` e `VITE_SUPABASE_ANON_KEY`, sem `service_role`.

Validação: `npm run dev -- --mode devremoto` iniciou o Vite em modo `devremoto`, `http://127.0.0.1:3000` respondeu HTTP 200 e o módulo servidoconfirmou `VITE_SUPABASE_URL` apontando para o DEV. `npm run check:segredos` passou. `npm test`: **28 arquivos aprovados**.

### Auth

Leitura de `/auth/v1/settings` no DEV: `disable_signup=false`, confirmação de e-mail obrigatória (`mailer_autoconfirm=false`), `site_url` e `uri_allow_list` não definidos. Nenhuma alteração remota de Auth foi feita. Para o fluxo completo de login/recuperação via `localhost`, é necessário configurar `site_url=http://127.0.0.1:3000` e as redirect URLs no projeto DEV (pendência).

---

## 5. Integração funcional da importação

Correções no frontend:

- `useImportacaoExtrato.js`: removido o bloqueio que impedia `confirmar` quando havia conta desconhecida; a RPC continua gravando **somente staging**; adicionada ação `aprovar` que chama `fn_aprovar_staging` explicitamente com `p_importacao_id`, `p_staging_ids` (preferencialmente `staging_ids_mapeados`) e `p_decisoes={}`.
- `ImportacaoExtrato.jsx`: aviso de que linhas desconhecidas serão preservadas com o código original; result screen mostra linhas lidas/staging, pendências, códigos não mapeados e botão **"Aprovar staging explicitamente"**, disponível somente para auditor.
- `api.js`: traduções para recusas de aprovação (papel, ids de outra importação, fonte com erro).

Fluxo resultante: arquivo → leitura/validação → identificação de contas → importação para staging → pendências de classificação → análise/mapeamento → **aprovação explícita** → lançamentos. Nenhuma inferência é gravada como fato confirmado e nenhuma categoria é criada automaticamente.

---

## 6. Testes no DEV

`scripts/e653_dev_tests.py` criou três condomínios artificiais (A/B/C), usuários com vínculos distintos e dados identificados como testes. Resultado: **51/51 aprovados**, incluindo:

- 18/18 cenários de regressão multitenant da E6.4;
- 11 cenários de precedência de configuração (MC-03);
- 14 cenários da RPC (MC-04), incluindo código mapeado, não mapeado, misto, aprovação separada, aprovação indevida e acesso cruzado;
- 5 cenários da constraint (MC-02) e 3 de permissões (MC-01).

Evidência: `%TEMP%\opencode\e653_dev\testes.log` e `testes_multitenant.json`.

---

## 7. Bateria pgTAP — resultado documentado

**Resultado: FAIL (`Files=34, Tests=0, Result: FAIL`)** — não é uma aprovação.

Causas apuradas e ações:

1. **Trava de ambiente:** o marcador `public.test_marcador_ambiente` não existia. Foi criado pelo script de seed do DEV com `nome='ambiente'`, `valor='anperez_testes'`, RLS + FORCE RLS e revoke triplo. A trava também passou a aceitar os três condomínios artificiais da E6.5.3 (`00_guarda_testes.sql`).
2. **Helpers de fixture:** no Supabase gerenciado, `app_owner` não pode receber `USAGE` em `auth` (schema de `supabase_admin`). Os helpers que leem `auth.users` passaram a ter owner `postgres` (`00_preparacao.test.sql`), com `alter function ... owner to postgres` explícito para funções preexistentes.
3. **Fixture sintético:** `21` e `22` usavam `\i /tmp/fixtures/ambiente_teste.sql`, caminho preparado apenas pelo runner Docker. Alterado para `\i supabase/fixtures/ambiente_teste.sql`, relativo ao workdir montado pela CLI.
4. **Trigger de subtipo (MC-03):** o teste 28 passou a definir a sessão do condomínio antes de inserir documentos com subtipo.
5. **Limite de plataforma (não resolvido):** a CLI remota executa pgTAP como `cli_login_postgres`, sem `BYPASSRLS` e sem `USAGE` em `extensions`/`storage`. O role `postgres` gerenciado não tem `CREATEROLE`/ADMIN para alterar esse papel (`permission denied to alter role`). Mesmo após grants temporários de DML/USAGE, a bateria parou em `_set(unknown, integer) does not exist` e em violações de RLS. **Os grants temporários foram revogados ao final**; nenhum privilégio ampliado permaneceu.
6. **Drift de grants de Storage:** o DEV gerenciado concede a `anon` `INSERT/UPDATE/DELETE` em `storage.objects`/`storage.buckets`, enquanto a referência local não concede. É diferença de plataforma, registrada como ressalva de segurança — **não foi "corrigida" para forçar aprovação**.

Conclusão: a bateria está mais reproduzível, mas **não aprovada no DEV gerenciado**; a causa é de papel/RLS da plataforma, não das correções E6.5.2. Não houve `db reset` remoto.

---

## 8. Inventário e limpeza do Docker

Antes: 35 containers, 18 volumes locais, 3 redes de projeto, nenhuma imagem dangling, build cache **0 B**, volumes ≈ **920,35 MB**. Depois: volumes ≈ **920,56 MB** (variação +0,21 MB por escrita normal dos bancos protegidos), build cache **0 B**. **Espaço recuperado: 0 MB.**

Não foi executada limpeza global nem remoção de imagem/rede/volume:

- não havia imagem dangling nem cache recuperável;
- as duas imagens sem container (`pg_prove:3.36`, `imgproxy:v3.8.0`) são usadas por pgTAP e pelo stack Supabase — remover seria inseguro;
- os volumes `fase9_pgtap`/`fase11_pgtap` podem conter evidências antigas — preservados;
- nenhum container, volume, rede ou imagem com origem duvidosa foi tocado.

---

## 9. Substituição dos inicializadores

Antes da remoção, as funções dos scripts foram inspecionadas e cópias de segurança foram preservadas **fora do Git** em `%TEMP%\opencode\e653_dev\bat_originais\`: `iniciar-local.bat`, `iniciar-local.bat.bak-20261121`, `iniciar-local.bat.bak-semdocker-20261121`, `usar-local.bat`, `usar-producao.bat`.

Removidos da raiz: `iniciar-local.bat`, `usar-local.bat`, `usar-producao.bat` e os dois `.bak`.

**Preservados:** `processar_envios.bat` (não é inicializador; executa o importador) e os dois `.bat` de `dados_migracao_niagara\` (dados históricos).

**Criado:** `iniciar-dev.bat` — único inicializador cotidiano. Ele:

- confirma o Project Ref DEV antes de iniciar abortando se não conferir;
- exibe "AMBIENTE ATIVO: DEV / hjaknwsxarykuvjftbte";
- usa `front\.env.devremoto.local` e executa `npm run dev -- --mode devremoto` em `G:\Anperez_Condominios\front`;
- abre o navegador em `http://127.0.0.1:3000` apenas quando o Vite responde;
- **não** inicia Docker, **não** inicia Supabase local, **não** executa SQL nem migrations;
- mensagens de erro em pt-BR.

Teste: iniciado via `cmd /c iniciar-dev.bat`; ref confirmado, Vite em modo `devremoto`, HTTP 200. O processo de teste foi encerrado depois.

Funcionalidade `usar-producao.bat` (troca do front para PROD) **não foi substituída**: intencionalmente não faz parte do fluxo cotidiano. Trocas de PROD exigem autorização e procedimento separado.

---

## 10. Estado dos ambientes protegidos

| Ambiente | Estado |
|---|---|
| E6.4 `G:\Anperez_E64_Testes` | Preservado; snapshots `00_inicial.sql` SHA256 `8F45917A…` e `02_final.sql` SHA256 `CF343426…` inalterados; volumes e 82 arquivos intactos |
| E6.5 `G:\Anperez_E65_Testes` | Preservado; 100 arquivos de evidência; nenhuma alteração nesta etapa |
| Supabase local de trabalho | Inalterado: 2 condomínios, 19 competências, 778 lançamentos, 133 contas, 58 fontes, 105 série, 567 composição, 18 caixa, 18 aplicações |
| PROD `aejuoiwxzzsxmhhizwau` | Nenhuma operação de escrita, migration, link ou configuração; permanece com o estado registrado na E6.5.2 |
| DEV `hjaknwsxarykuvjftbte` | Vinculado à CLI; 63 migrations; seed sintético e dados artificiais aplicados; grants temporários de pgTAP revogados |

---

## 11. Estado do Git

Nenhum commit, push, merge, rebase, deploy ou sincronização. HEAD permanece `3e3b5fe`; branch `main` à frente de `origin/main` por 51 e atrás por 1. Modificações preexistentes no working tree foram preservadas. Arquivos desta etapa aparecem como modificados/não rastreados, inclusive os `.bat` removidos.

---

## 12. Ressalvas e pendências

1. pgTAP FAIL no DEV gerenciado por limitação de papel/RLS da CLI remota; detalhes e causas no item 7.
2. `site_url` e redirect URLs do Auth DEV não configurados; fluxo completo de login/recuperação via `localhost` ainda precisa de configuração no projeto DEV.
3. Drift de grants de Storage no DEV gerenciado (`anon` com escrita em `storage.objects`/`buckets`) — diferença de plataforma documentada, não alterada.
4. Nenhum espaço de disco foi recuperado: não havia cache, imagens dangling ou recursos descartáveis com origem comprovada.
5. O marcador de ambiente e os ajustes de fixtures são infraestrutura de teste do DEV; não devem ser promovidos para PROD.

---

## 13. Encerramento

**Classificação: APROVADA COM RESSALVAS.** DEV identificado e isolado, migrations reproduzíveis, frontend conectado ao DEV sem Docker, importação com contas desconhecidas e aprovação explícita integradas, 51/51 testes funcionais aprovados, proteção de ambientes preservada. As ressalvas são pgTAP, Auth/site URL, drift de Storage e espaço de disco não recuperado.

**PARE — aguardando avaliação e autorização expressa antes de qualquer promoção para produção. Nenhuma operação foi executada contra PROD e nenhuma sincronização Git foi iniciada.**
