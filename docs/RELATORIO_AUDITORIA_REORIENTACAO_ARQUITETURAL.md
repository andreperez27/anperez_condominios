# RELATÓRIO — AUDITORIA DE REORIENTAÇÃO ARQUITETURAL E DESTRAVAMENTO DO APLICATIVO

**Data:** 22/11/2026
**Modo:** auditoria e planejamento. Nenhum código, configuração, migration, dado, segredo, deploy, commit ou push foi alterado.
**Classificação:** **APROVADA COM RESSALVAS**.

---

## 0. Resumo executivo

1. **O aplicativo local já abre e é utilizável.** Teste real no navegador: `http://localhost:3000/` carregou a tela de login; login com a conta de teste local `auditor@condA.test` funcionou; o Dashboard e a tela "Contas mapeadas" renderizaram; **zero erros no console**. O "problema de acesso local" não é um bloqueio técnico atual — é uma combinação de configuração documental conflitante e ausência de dados carregados na competência selecionada.
2. **O site remoto também já abre.** `https://andreperez27.github.io/anperez_condominios/` serviu o `index.html`, os assets com HTTP 200 e a tela de login renderizou sem erros de JavaScript. Links profundos retornam HTTP 404 do Pages, mas o `404.html` faz o fallback da SPA corretamente. **Não foi possível testar login remoto** porque não há credencial de teste disponível nesta sessão — registro essa limitação.
3. **O problema remoto real é de conteúdo, não de hospedagem:** o build publicado (último commit em 2026-11-21, build `55f5f2c`) é anterior a B.2C/B.2D. No bundle publicado **não existem** "Contas mapeadas", "Importar extrato" nem as RPCs correspondentes. Mesmo que o usuário entre, as novas funcionalidades não estão lá.
4. **Há um bloqueio silencioso de deploy:** `front/vite.config.js` usa `REPO = 'Anperez_condominios'` (A maiúsculo) e `front/src/lib/rotas.js` usa `REPO = 'anperez_condominios'` (minúsculo). O build local gera `/Anperez_condominios/...`; o GitHub Pages é sensível a caixa e o repositório público é minúsculo. `check:ambiente` só verifica a presença de `REPO`, não a igualdade entre os valores — por isso o defeito passa nos checks.
5. **A arquitetura atual não está alinhada à nova filosofia de autonomia.** A importação (B.2D) bloqueia o arquivo inteiro quando há qualquer conta desconhecida, e há teste que exige esse comportamento. O sistema não processa parcialmente, não gera relatório de reconhecimento e não transforma correção humana em regra reutilizável.
6. **O modelo B.2A dá suporte parcial** (`status`, `confianca`, `contas_origem_identificacao` com estado `pendente`), mas o enum `tipo_conta_origem` é rígido e não há campo explícito para classe semântica/origem da evidência na linha.
7. **Não há CI de banco nesta cópia:** `.github/workflows/testes-banco.yml` não existe em `G:\Anperez_Condominios`; só `publicar.yml`. O runner `run_tests.ps1` depende de Docker (`docker exec`) e não há testes para processamento parcial nem preservação de dados desconhecidos.
8. **As duas cópias do projeto divergem:** `G:` está em `dbb4343` com 50 migrations e sem `20261121130000`; o clone de trabalho contém a migration e o workflow de testes de banco. Nenhuma alteração foi descartada — a reconciliação precisa ser decidida antes de qualquer deploy.

---

## 1. Auditoria arquitetural

### 1.1 Estado real do repositório em `G:\Anperez_Condominios`

- HEAD: `dbb4343` ("diario: auditoria de seguranca do git...").
- `git status --porcelain`: **108 entradas** (modificações e arquivos novos das fases anteriores). Nada foi alterado nesta auditoria.
- `front/.env.local`: `VITE_SUPABASE_URL=http://127.0.0.1:54321`, `VITE_AMBIENTE=local` (chave anônima local).
- `iniciar-local.bat`: texto afirma que usa o **Supabase remoto** `aejuoiwxzzsxmhhizwau` e "sem Docker". **Conflito documental** com o `.env.local` atual. O script apenas roda `npm run dev`; não inicia Docker, não faz `db reset`/`db push`.
- Porta 3000 já estava ocupada por um Vite em execução antes desta auditoria; ao tentar subir outro, ele foi para 3001 e foi encerrado pelo timeout. O teste foi feito no servidor pré-existente da porta 3000.
- Containers Supabase locais: `supabase_db_anperez_condominios`, `auth`, `rest`, `storage`, `kong` etc. todos `Up` (somente `vector` reiniciando).
- Banco local: 9 usuários em `auth.users`, 8 membros, 2 competências, 133 contas, 14 lançamentos sintéticos, nenhum dado financeiro real.
- Remoto: projeto `aejuoiwxzzsxmhhizwau`, 1 condomínio, 19 contas `sugerida`, 0 documentos, 0 lançamentos, 48 migrations aplicadas.

### 1.2 Configuração de publicação

- Workflow `.github/workflows/publicar.yml`: valida ambiente e segredos, faz build com `VITE_SUPABASE_URL`/`VITE_SUPABASE_ANON_KEY` vindos de Variables/Secrets, genera `404.html` e publica somente `front/dist/` em `andreperez27/anperez_condominios`.
- URL pública: `https://andreperez27.github.io/anperez_condominios/`.
- Último commit público: `30784e6` (2026-11-21 16:02Z), "Publicar build 55f5f2cfad1b7c15a727970bd38cfd83b96c8d3c".
- O bundle publicado contém `https://aejuoiwxzzsxmhhizwau.supabase.co` e chave publicável — configuração correta.

### 1.3 Divergência base/basename (causa comprovada de risco de deploy)

| Arquivo | Valor | Consequência |
|---|---|---|
| `front/vite.config.js` | `REPO = 'Anperez_condominios'` | `base` de produção = `/Anperez_condominios/` |
| `front/src/lib/rotas.js` | `REPO = 'anperez_condominios'` | `BASENAME` do Router = `/anperez_condominios` |
| `front/dist/index.html` (build local) | `/Anperez_condominios/...` | quebraria no Pages (case-sensitive) |
| Site publicado | `/anperez_condominios/...` | veio de commit diferente, já com minúsculo |

`front/scripts/verifica-front.mjs` só testa `/REPO\s*=\s*'[^']+'/` — ou seja, **a existência**, não a igualdade. Por isso `npm run build` passa com os dois valores diferentes.

---

## 2. Nova filosofia do aplicativo (registro)

O sistema deve analisar documentos sem exigir cadastro prévio: reconhecer automaticamente o que é conhecido, inferir o que tem evidência, registrar o que é desconhecido como pendência, continuar processando, produzir resultados parciais e pedir intervenção humana **depois** da análise. Correções humanas devem ser registradas e reaproveitadas. Classificações inferidas não podem ser tratadas como fatos confirmados. Segurança, RLS, autorização e validações financeiras não podem ser enfraquecidas.

---

## 3. Situação B.2A – B.2E

| Fase | Estado verificado | Alinhamento com a nova filosofia |
|---|---|---|
| **B.2A** | Migration `20261121140000` presente em `G:` como untracked. Cria `nome_padronizado`, `instituicao_financeira`, `tipo_conta`, `ativo` e `contas_origem_identificacao` com `status` e `confianca` | **Parcial.** Há suporte a identificação provisória e confiança, mas o enum é rígido (4 valores), não há classe semântica explícita por linha e a reconciliação com o plano de contas do administradora ainda exige cadastro |
| **B.2B** | Migration `20261121150000` presente (untracked). RPCs `SECURITY DEFINER`, revoke triplo, auditoria, papéis por condomínio | **Parcial.** `fn_registrar_identificacao_pendente` permite registrar o desconhecido com segurança, mas a RPC de importação não usa esse caminho para liberar a linha |
| **B.2C** | Tela "Contas mapeadas" existe e abre localmente (133 contas, 13 identificações pendentes) | **Baixo.** A tela é centrada em "Nova conta", editar, renomear, apelido, desativar. Não há relatório de reconhecimento/inferência, nem fluxo de confirmação que alimente regras futuras |
| **B.2D** | `front/src/features/importacao/useImportacaoExtrato.js` L129–133: se houver qualquer `desconhecidas`, grava erro e não chama a RPC. `confirmar` também exige competência e RESUMO perfeitos | **Incompatível.** Bloqueia 100% do arquivo por 1% desconhecido. Não há processamento parcial nem preservação sinalizada |
| **B.2E** | `front/tests/importacao_extrato.test.jsx` L136 exibe e **exige o bloqueio**. Não há `testes-banco.yml` nesta cópia; `run_tests.ps1` usa `docker exec` e exige `supabase start` | **Incompatível.** A suíte consagra a filosofia antiga; não há testes de processamento parcial, preservação nem classificação provisória |

A migração `20261121130000` (`fn_importar_extrato_web`), existente no clone, **não existe em `G:`** e não está aplicada no remoto. Ela também rejeita o arquivo se qualquer código faltar em `contas_origem`. Portanto o bloqueio está em duas camadas: front e banco.

### 3.1 Conhecimento dos 92 códigos — como reaproveitar

O relatório `docs/RELATORIO_MAPEAMENTO_73_CODIGOS_QUINTA_NIAGARA.md` e o mapa estrutural da B.2E devem ser **preservados**, mas não como pré-requisito de cadastro:

- **Pode virar regra automática imediata:** prefixo → fundo (1/2/3/10/15/19), sufixo → função (001 atraso, 002 cota, 003 receita avulsa, 005 acordo, 998 multa, 999 antecipação, 500 despesa do fundo, 501 reclassificação), direção por código e as 14 regras de linha por histórico normalizado.
- **Pode virar inferência com sinalização:** associação de descrição a rubrica existente quando idêntica; nomes padronizados derivados da descrição original.
- **Continua dependendo de validação humana:** nome real do `1050`, nomes dos códigos sem rubrica, destino da perna de `1041` sem par, rubricas faltantes e nomes de fundos inferidos.

Nenhum desses itens foi cadastrado nesta fase.

---

## 4. Problemas de acesso local — diagnóstico

| Item | Resultado do teste |
|---|---|
| Servidor | Vite pré-existente em `http://localhost:3000/` respondeu |
| Tela de login | Renderizou; nenhum erro no console |
| Autenticação | Login com conta de teste local concluído; sessão criada; barra mostrou `auditor@condA.test` e "Residencial Quinta da Niágara" |
| Navegação | Rotas `/` e `/controle/contas-mapeadas` abriram sem erro; menu mostra Dashboard, Conciliação, Pendências e Contas mapeadas |
| Dashboard | Renderiza; mostra "sem saldo carregado" e "Competência incompleta" porque a competência selecionada (out/2026) tem `extrato` importado, mas `balancete`, `caixa_local` e `planilha_resumo` como `sem_fonte` |
| Backend | Supabase local ativo; chamadas autenticadas funcionaram |
| Console | **Zero erros** |

**Causa da percepção de bloqueio local:** não é falha de inicialização nem RLS. É (a) `.env.local` apontando para o Supabase local enquanto o texto de `iniciar-local.bat` afirma que é remoto, e (b) competências sem dados de balancete/caixa, o que produz cartões "—" e "sem saldo carregado" — interpretados como aplicativo quebrado, mas são estados corretos de ausência de dados.

**Limitação do teste:** não foram exercitados todos os fluxos (envio de documentos, importação real, conciliação escrita). Não houve gravação de dado financeiro.

---

## 5. Problemas de acesso remoto — diagnóstico

| Item | Resultado do teste |
|---|---|
| `index.html` | HTTP 200; assets com `/anperez_condominios/` carregaram |
| Bundle | Aponta para `https://aejuoiwxzzsxmhhizwau.supabase.co` e chave publicável — correto |
| Login | Renderizou e não gerou erro de JavaScript |
| Link profundo `/controle/conciliacao` | HTTP 404 do Pages, mas `404.html` fallback renderizou a SPA e redirecionou para login; o 404 no console é esperado nesse mecanismo |
| Conteúdo do build | **Desatualizado:** sem "Contas mapeadas", sem "Importar extrato", sem RPCs B.2B/B.2D |
| Login remoto de verdade | **Não testado** — nenhuma credencial disponível nesta sessão. Não afirmo que funciona |
| Remote Supabase | 1 condomínio, 19 contas sugeridas, 0 documentos, 0 lançamentos, 48 migrations — estrutura sem dados financeiros |

**Causa raiz do "não conseguimos utilizar o remoto":** o build publicado é antigo e o remoto não recebeu as migrations novas. A hospedagem em si está funcionando.

---

## 6. Causas comprovadas — consolidação

| # | Causa | Tipo | Impacto |
|---|---|---|---|
| C1 | B.2D e `fn_importar_extrato_web` bloqueiam arquivo com código desconhecido | Arquitetural | Impede autonomia e uso inicial com dados reais |
| C2 | Testes exigem o bloqueio; não há testes de processamento parcial | Arquitetural/qualidade | Trava a mudança de filosofia |
| C3 | `REPO` maiúsculo no Vite × minúsculo no Router; check não compara valores | Configuração | Quebra deploy futuro no Pages |
| C4 | Build publicado anterior a B.2C/B.2D | Operacional | Usuário remoto não vê as novas telas |
| C5 | migrations 20261121130000/140000/150000 ausentes no remoto e divergência entre as duas cópias | Operacional | RPCs de importação não existem em produção |
| C6 | `.env.local` local × texto do `.bat` remoto | Documentação | Confusão sobre qual backend está em uso |
| C7 | Competências sem balancete/caixa | Dados | Tela parece vazia; não é erro de acesso |
| C8 | CI de banco depende de Docker e não existe nesta cópia | Infraestrutura | Validação de segurança não acompanha o desenvolvimento local |

---

## 7. Plano de correção (proposto, não executado)

Cada etapa é pequena, independente e verificável. Nenhuma depende de descartar alterações existentes.

### Etapa E0 — Congelar e nomear a cópia canônica
- **Objetivo:** decidir qual working tree será a base de implementação sem perder nada.
- **Problema:** `G:` e o clone divergem (50 vs 52 migrations; workflow de testes só no clone).
- **Arquivos:** inventário git das duas cópias; nada é apagado.
- **Alteração proposta:** copiar explicitamente os arquivos ausentes, com autorização, usando `copy` de arquivo — nunca `git reset`, `restore` ou `checkout`.
- **Riscos:** perda de alteração se feito às cegas.
- **Dependências:** decisão sua.
- **Testes:** comparar listas de arquivos e hashes antes/depois.
- **Critério:** todas as alterações das duas cópias estão presentes na canônica.
- **Rollback:** manter as duas cópias intactas como estão.

### Etapa E1 — Unificar `REPO`/`base`/`basename`
- **Objetivo:** garantir que o build local e o publicado usem `/anperez_condominios/`.
- **Problema:** C3.
- **Arquivos:** `front/vite.config.js`, `front/src/lib/rotas.js`, `front/scripts/verifica-front.mjs`.
- **Alteração proposta:** uma única constante (ou import compartilhado) com valor minúsculo; `check:ambiente` passa a comparar os dois valores e falha se divergirem.
- **Riscos:** neutro se validado antes do deploy.
- **Dependências:** E0.
- **Testes:** `npm run check:ambiente`, `npm run build`, inspecionar `dist/index.html`.
- **Critério:** nenhuma ocorrência de `/Anperez_condominios/` no build.
- **Rollback:** restaure os três arquivos do backup.

### Etapa E2 — Alinhar ambiente local e documentação
- **Objetivo:** uma única verdade sobre qual Supabase o modo local usa.
- **Problema:** C6.
- **Arquivos:** `iniciar-local.bat`, `front/.env.local` (sem versionar), `front/.env.example`, README.
- **Alteração proposta:** escolher "local via Docker" ou "remoto sem Docker" e ajustar texto + arquivo de exemplo; nunca versionar chave real.
- **Riscos:** confusão do usuário se mudado sem aviso.
- **Dependências:** nenhuma.
- **Testes:** subir pelo `.bat` e conferir a faixa de ambiente.
- **Critério:** texto do script, `.env` e faixa coincidem.
- **Rollback:** restaurar os backups nomeados já existentes.

### Etapa E3 — Publicar o build atualizado
- **Objetivo:** fazer o remoto mostrar as telas que já existem no código.
- **Problema:** C4.
- **Arquivos:** E1 + commit/push autorizados.
- **Alteração proposta:** aplicar E1, commitar, deixar o workflow publicar.
- **Riscos:** quebrar o site se E1 falhar; por isso E1 vem antes.
- **Dependências:** E0, E1, autorização de commit/push.
- **Testes:** raiz, `/login`, deep link, assets.
- **Critério:** bundle publicado contém "Contas mapeadas" e usa minúsculo.
- **Rollback:** revert do commit de publicação (com autorização).

### Etapa E4 — Decidir o modelo de classe (enum)
- **Objetivo:** escolher A/B/C da B.2E sem implementar.
- **Problema:** tipo rígido; 11 códigos ficariam "desconhecidos".
- **Arquivos:** `20261121140000` (B.2A), RPCs B.2B, tela B.2C.
- **Alteração proposta:** recomendação B (novos valores no enum), aplicada antes da B.2A no remoto.
- **Riscos:** contrato muda; precisa atualizar testes e drift.
- **Dependências:** decisão sua.
- **Testes:** bateria pgTAP e testes de front.
- **Critério:** decisão registrada no diário.
- **Rollback:** nada aplicado até a decisão.

### Etapa E5 — Aplicar migrations no remoto
- **Objetivo:** disponibilizar RPCs de importação e mapeamento em produção.
- **Problema:** C5.
- **Arquivos:** migrations pendentes.
- **Alteração proposta:** backup lógico, `db push` em janela controlada, somente após E4.
- **Riscos:** alteração de banco; exige autorização explícita.
- **Dependências:** E4, backup.
- **Testes:** contagem de migrations, chamadas de RPC com SELECT.
- **Critério:** 52 migrations e RPCs presentes.
- **Rollback:** restore do backup lógico.

### Etapa E6 — Importação parcial e preservação do desconhecido
- **Objetivo:** destravar a autonomia (C1).
- **Problema:** block de 100% do arquivo.
- **Arquivos:** `useImportacaoExtrato.js`, `fn_importar_extrato_web`, tabela de pendências.
- **Alteração proposta:** código desconhecido vira linha processada + pendência; RESUMO divergente vira alerta com dados preservados; só erro estrutural (layout ilegível, RESUMO incompleto) bloqueia.
- **Riscos:** regressão de integridade se mal feito.
- **Dependências:** E4, E5.
- **Testes:** novos testes de processamento parcial e preservação.
- **Critério:** 18 extratos processados com zero perda de linha e relatório de pendências.
- **Rollback:** feature flag ou revert do commit.

### Etapa E7 — Central de inteligência
- **Objetivo:** transformar "Contas mapeadas" (P4).
- **Problema:** B.2C é manual e não gera aprendizado.
- **Arquivos:** `ContasMapeadas.jsx`, novas RPCs de relatório.
- **Alteração proposta:** abas Reconhecidas / Inferidas / Desconhecidas / Alertas / Decisões; registrar aceite, correção e rejeição com autor e data; decisão confirmada realimenta regra.
- **Riscos:** escopo grande; manter em etapas.
- **Dependências:** E6.
- **Testes:** testes de componente com dados sintéticos.
- **Critério:** usuário consegue ver e decidir sem cadastrar nada antes.
- **Rollback:** revert da tela.

### Etapa E8 — Testes e CI sem Docker local
- **Objetivo:** C8.
- **Arquivos:** `run_tests.ps1`, `testes-banco.yml`, suíte de importação.
- **Alteração proposta:** suíte de unidade/integração sem Docker + job de banco no GitHub Actions; remover teste que exige bloqueio e incluir os novos comportamentos.
- **Riscos:** falso verde se separação for mal feita.
- **Dependências:** E6.
- **Testes:** rodar local e no CI.
- **Critério:** zero dependência de Docker na máquina do usuário para validação cotidiana.
- **Rollback:** manter runner antigo em paralelo.

### Etapa E9 — Carga e análise progressiva
- **Objetivo:** P3/P5.
- **Problema:** remoto sem dados; painéis vazios.
- **Alteração proposta:** piloto de um mês, depois 18 meses, com regras automáticas e pendências; validar conciliação por fonte.
- **Riscos:** dado real em produção — exige autorização.
- **Dependências:** E5–E8.
- **Critério:** painel mostra saldo conciliado com o RESUMO e os balancetes.
- **Rollback:** backup anterior + estorno controlado.

---

## 8. Ordem recomendada das fases

**E0 → E1 → E2 → E3 → E4 → E5 → E6 → E7 → E8 → E9**

Prioridade 1 (acessível) é atendida por E0–E3; Prioridade 2 (funcionamento básico) por E3–E5; Prioridade 3 (autonomia) por E6–E8; Prioridade 4 (central de inteligência) por E7; Prioridade 5 (painéis) por E9. E2 pode ser feita em paralelo, mas antes de qualquer uso prolongado.

---

## 9. Critérios de validação

- Local: login, Dashboard, Contas mapeadas, Conciliação e Pendências abrem sem erro de console.
- Remoto: raiz, `/login` e deep link carregam; bundle tem o mesmo `REPO` minúsculo; funcionalidades B.2C/D visíveis.
- Segurança: RLS, revoke triplo e testes de drift continuam passando.
- Importação: arquivo com conta desconhecida é processado; linha é preservada e sinalizada; RESUMO divergente gera alerta sem perder dado.
- Dados: nenhum valor real em arquivo versionado; varredor de sanitização sem vestígio novo.

---

## 10. Riscos identificados

1. **Mudança de contrato do enum** sem decisão prévia gera retrabalho em RPCs, testes e tela.
2. **Publicar antes de corrigir `REPO`** leva a 404 de todos os assets no Pages.
3. **Processamento parcial mal implementado** pode transformar pendência em dado confirmado — violar a nova filosofia.
4. **Duas cópias divergentes** podem fazer uma correção ser aplicada apenas na cópia errada.
5. **Falta de backup prévio** antes de migrations ou carga real.
6. **Falsa sensação de que o remoto está pronto**: hoje ele só serve um build antigo sem dados.

---

## 11. Pendências

- Decisão sobre a cópia canônica (E0).
- Decisão sobre a opção do enum (E4).
- Autorização para commit/push e deploy (E3).
- Autorização para migrations e carga (E5/E9).
- Credencial de teste para validar login remoto de ponta a ponta.
- Definição de qual modo local usar (Docker vs remoto) para alinhar `.bat` e `.env`.

---

## 12. Classificação e próximo passo

**Classificação: APROVADA COM RESSALVAS.**

A auditoria confirmou que **local e remoto abrem** — não há bloqueio de acesso a ser "destravado" no sentido estrito. Os desvios reais são: build remoto desatualizado, risco de deploy por caixa do `REPO`, ausência das RPCs no remoto e uma filosofia de importação que ainda exige cadastro prévio.

**Próximo passo recomendado (único, sem executar):** autorizar a **Etapa E1** — unificar `REPO`/`base`/`basename` em minúsculo e reforçar `check:ambiente` para comparar os valores — antes de qualquer commit, deploy, migration ou carga.

Não faço alterações. Aguardo avaliação.


---

## 13. Registro da Etapa E1 — correção e padronização dos caminhos

**Confirmação documental da cópia canônica.** Antes de qualquer alteração, foi confirmado que a linha de trabalho oficial é `C:\Users\andre\AppData\Local\Temp\opencode\higienizacao\fase13_1_sanitizacao`. Evidências: `docs/RELATORIO_HANDOFF_CLAUDE_SEMANA_15.md` define expressamente "Linha de trabalho oficial" como essa worktree sanitizada e classifica `G:\Anperez_Condominios` como o repositório público original, preservado/arquivado, "não é mais o destino de deploy"; o `git remote` da worktree aponta para `andreperez27/anperez_condominios_dev.git` (código-fonte e workflow, HEAD `8aaad85` igual a `origin/main`), enquanto o `G:` aponta para `andreperez27/Anperez_condominios.git` (público antigo, HEAD `dbb4343`, à frente 41 e atrás 1). O workflow de publicação vive na worktree. Portanto E1 foi aplicada **somente** na cópia canônica; `G:` não foi alterada nesta etapa.

**Arquivos alterados na cópia canônica:**
- `front/scripts/verifica-front.mjs` — modificado: a verificação superficial de presença foi substituída pela chamada ao validador novo.
- `front/scripts/validar-caminhos.mjs` — novo: função pura `validarCaminhos(textoVite, textoRotas)`.
- `front/tests/validar_caminhos.test.js` — novo: 6 testes do validador.

**Valores anterior e novo:** na cópia canônica `REPO` já era `anperez_condominios` (minúsculo) em `vite.config.js` e `rotas.js`; `base` continua `` `/${REPO}/` `` e `BASENAME` continua `` `/${REPO}` ``. Não houve mudança de valor — a correção foi tornar a igualdade e a caixa **verificáveis e obrigatórias**. Antes: o check só testava a existência de `REPO`, `base` e `BASENAME`, permitindo divergência silenciosa (como a que existe em `G:`). Depois: o check falha se os `REPO` divergirem, se qualquer um não for minúsculo/válido, ou se `base`/`BASENAME` não derivarem de `REPO`.

**Testes e resultados:**
- `npm run check:ambiente`: exit 0, "OK: base, basename, rotas e ausencia de segredos conferidos."
- `npx vitest run tests/validar_caminhos.test.js`: 1 arquivo, **6/6 testes**.
- `npm run test`: **23 arquivos, 239 testes, todos aprovados** (antes: 22 arquivos, 233 testes).
- `npm run build`: exit 0, **820 ms**; `dist/index.html` contém `/anperez_condominios/` e **nenhum** `/Anperez_condominios/`.
- Prova negativa controlada: com `REPO` forçado para maiúsculo apenas em `vite.config.js`, `check:ambiente` retornou **exit 1** com "REPO divergente" e "nao esta em minusculas"; o arquivo foi restaurado byte a byte e o hash conferido (`1bd36e5c…`).

**Impacto esperado no remoto:** nenhum nesta etapa — não houve deploy, commit ou push. Quando E3 for autorizada, o build da cópia canônica já produz caminhos minúsculos e o check impede regressão. O site publicado continua com o build antigo até E3.

**Riscos remanescentes:** a cópia `G:` (arquivada) ainda tem `REPO` maiúsculo no Vite; ela não é destino de deploy e será tratada na E0. A reconciliação das duas cópias (E0) e o deploy (E3) continuam pendentes. E2 não foi executada: `.env.local` não foi tocado.

**Classificação da Etapa E1: APROVADA.**


---

## 14. Registro da Etapa E2 — alinhamento e validação do ambiente local

### A. Ambiente identificado

- **Frontend:** Vite 8.3.8 na cópia canônica, testado em `http://localhost:3001/` (a porta 3000 já estava ocupada por processo pré-existente, não alterado).
- **Backend antes da correção:** `front/.env.local` apontava para `https://aejuoiwxzzsxmhhizwau.supabase.co` (produção) e **não** declarava `VITE_AMBIENTE`. Não era exibida nenhuma faixa de ambiente na interface da cópia canônica.
- **Backend depois da correção:** `front/.env.local` aponta para `http://127.0.0.1:54321` (Supabase local em Docker, dados de teste) e declara `VITE_AMBIENTE=local`. Chaves não são exibidas neste relatório; a anon key local é pública por natureza e foi obtida de `supabase status -o env`.
- **`iniciar-local.bat`:** já previa subir Supabase local via Docker e frontend em `http://127.0.0.1:3000`. Agora também avisa se `.env.local` deixar de apontar para o backend local.
- **`supabase/config.toml`:** `site_url = http://127.0.0.1:3000`, API local na 54321 — coerente com a configuração corrigida.

### B. Problemas encontrados

1. Conflito real entre `.env.local` (produção) e `iniciar-local.bat`/`.env.example` (local), com risco de o usuário acreditar estar em desenvolvimento enquanto usa o banco de produção.
2. Ausência de `VITE_AMBIENTE` e de faixa visual de ambiente na cópia canônica: nada identificava o backend na tela.
3. Ausência de aviso no script caso o `.env.local` voltasse a apontar para produção.
4. Porta 3000 ocupada por outro Vite pré-existente nesta sessão — não foi encerrado; o teste usou 3001.

### C. Alterações realizadas

| Arquivo | Motivo | Impacto |
|---|---|---|
| `front/.env.local` | Alinhar ao backend local de teste e declarar `VITE_AMBIENTE=local` | Frontend local deixa de apontar para produção |
| `iniciar-local.bat` | Avisar quando `.env.local` não apontar para `127.0.0.1` | Evita conexão silenciosa à produção |
| `front/src/App.jsx` | Adicionar faixa "AMBIENTE LOCAL - DADOS DE TESTE" | Identificação visual imediata do ambiente |

Backups byte a byte em `C:\Users\andre\AppData\Local\Temp\opencode\backup_e2\` (com manifesto SHA-256). Nenhuma migration, dado, segredo, RLS, usuário ou configuração remota foi tocada. E1 não foi reaberta.

### D. Testes (resultados reais)

- `npm run check:ambiente` — exit 0.
- `npm run test` — **23 arquivos, 239 testes, todos aprovados**.
- `npm run build` — exit 0, 635 ms.
- Navegador em `http://localhost:3001/`: faixa "AMBIENTE LOCAL - DADOS DE TESTE" visível; tela de login carregou; **zero erros no console**.
- Login com conta de teste local (`auditor@condA.test`) concluído; sessão ativa; condomínio e papel carregados.
- Dashboard, Contas Mapeadas (133 contas, 13 identificações pendentes), Conciliação e Pendências abriram. Navegação entre rotas sem erros de console ou de rede impeditivos.

### E. Acesso local

**Confirmado.** Aplicativo abriu, autenticou com conta de teste local autorizada e navegou pelas telas principais. Não foram exercitadas operações de escrita financeira (importação, conciliação, cadastro) — isso permanece fora do escopo desta etapa.

### F. Segurança

Supabase remoto, migrations, tabelas, RLS, dados financeiros, usuários, convites, secrets, deploy, commit e push: **intactos**. Nenhuma chave, token ou credencial foi exibida neste relatório. Nenhum comando destrutivo do Git foi executado.

### G. Como iniciar

1. No diretório canônico, execute `iniciar-local.bat` (ele inicia o Supabase local via Docker, se necessário, e o Vite na porta 3000).
2. Se preferir iniciar apenas o frontend: `cd <canonico>\front` e `npm run dev`; abra `http://127.0.0.1:3000`.
3. Confira a faixa superior "AMBIENTE LOCAL - DADOS DE TESTE".
4. Entre com uma conta de teste local já documentada no projeto (por exemplo `auditor@condA.test`).

### H. Como encerrar

- Pressione **CTRL+C** no terminal do Vite para encerrar o frontend.
- O servidor de teste desta etapa na porta 3001 foi encerrado ao final da validação.
- O Docker/Supabase local pode permanecer em execução se você for continuar usando; se desejar encerrá-lo, use `supabase stop` — isso **não** apaga dados.

### I. Pendências

- E0: reconciliar definitivamente as duas cópias do repositório (a antiga em `G:` ainda tem configuração divergente).
- E3: publicar o build atualizado; o site remoto continua servindo build antigo.
- Porta 3000 ocupada por processo pré-existente nesta sessão; use 3001 se necessário.
- Validação de escrita financeira e carga de dados reais dependem das etapas seguintes.

### J. Classificação

**APROVADA.** O ambiente foi identificado com segurança, a ambiguidade local/produção foi eliminada e o aplicativo local abriu e foi utilizado até autenticação, Dashboard e navegação, sem erros impeditivos.


---

## 15. Registro da Etapa E3 — publicação controlada do frontend

### Situação anterior

- Código publicado no Pages: commit público `30784e6` ("Publicar build 55f5f2c", 21/11 16:02Z). Esse bundle não contém as telas de Contas Mapeadas nem Importação de extrato.
- Os dois últimos disparos do workflow no repo dev (`44957531550` e `44955858347`) terminaram com sucesso, mas não alteraram o repositório público porque o build era idêntico ao já publicado — as alterações seguintes eram somente de banco (`8aaad85`).
- Estado atual do working tree canônico: HEAD `8aaad85`, branch `main`, remote `andreperez27/anperez_condominios_dev.git`, **48 entradas no `git status --porcelain`** (18 modificadas, 30 novas), incluindo E1, E2, B.2A–B.2D e relatórios.

### Auditoria pré-publicação

- `REPO = 'anperez_condominios'` em `vite.config.js` e `rotas.js`; `base = /${REPO}/` em produção; `BASENAME = /${REPO}`. Valores conferidos pelo `check:ambiente` reforçado na E1.
- Workflow `publicar.yml` íntegro: `check:ambiente` → `check:segredos` → `check:producao` → `vite build` → validação de `dist/` → checkout do repo público → cópia de `front/dist/`. Não foi alterado.
- GitHub Pages do repositório público: `status=built`, `build_type=legacy`, source `main:/`. Variáveis/Secrets necessários existem **por nome** (`VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`, `PAGES_DEPLOY_TOKEN`), sem exibir valores.
- `.env.local` está ignorado pelo Git (`.gitignore:71:*.local`) e não é rastreado; portanto o CI não o recebe. Isso é decisivo para a faixa de ambiente: no CI, `VITE_AMBIENTE` fica indefinido e `FaixaAmbiente` retorna `null`.

### Backend remoto e dependências

- SELECTs somente leitura: 48 migrations (última `20261117010000`), 1 condomínio, 1 membro, 19 contas, 0 documentos, 0 lançamentos, 1 usuário de autenticação.
- RPCs existentes: `fn_aprovar_staging`, `fn_consultar_envio_documento`, `fn_registrar_envio_documento`, `fn_resumo`, `fn_papeis_do_usuario`.
- RPCs ausentes: `fn_consultar_contas_mapeadas`, `fn_importar_extrato_web`, `fn_registrar_identificacao_pendente`. Migrations pendentes: `20261118120000`, `20261121130000`, `20261121140000`, `20261121150000`.
- Telas: Login, Dashboard, Conciliação e Pendências leem.views/RPCs existentes e devem abrir (sem dados financeiros). Contas Mapeadas chamará uma RPC inexistente — o hook `useContasMapeadas` captura o erro e exibe estado de erro, sem derrubar o app, mas sem carregar dados. Importação de extratos chamará `fn_consultar_contas_mapeadas` e falhará na conferência; não há gravação.
- A autenticação remota **não foi validada** por ausência de credencial de teste autorizada. Não foi afirmado que funciona.

### Testes e build

- `npm run check:ambiente`: OK.
- `npm run test`: 23 arquivos, 239 testes, todos aprovados.
- `npm run check:producao` com URL HTTPS e chave pública **fictícia** no formato `sb_publishable_` (somente validação local, nunca publicada): OK, valores não exibidos.
- Build de produção com variáveis simuladas: OK, 538 ms. Segunda execução simulando o CI (sem `.env.local`, restaurado com hash conferido): OK, 1,37 s.
- Verificações de `dist/`: `index.html` e `404.html` idênticos e com `/anperez_condominios/`; sem `/Anperez_condominios/`; `.nojekyll` presente; sem `:54321` no bundle; **sem faixa "AMBIENTE LOCAL" no bundle simulado do CI**; presença de "Contas mapeadas", "Importar extrato", "Conciliação" e "Pendências".
- Observação: no primeiro build local a faixa apareceu porque `.env.local` (ignorado) define `VITE_AMBIENTE=local`. No CI o arquivo não existe — confirmado por `git check-ignore` e pela simulação sem o arquivo.

### Resultado da publicação

**Não executada.** O workflow `publicar.yml` dispara em `push` na branch `main` do repo dev ou em `workflow_dispatch`. Nem o working tree atual nem as alterações de E1/E2 foram commitadas; um `workflow_dispatch` agora publicaria o HEAD `8aaad85`, que não contém as telas atualizadas. Portanto é necessário **autorizar commit e push** das alterações existentes antes de publicar. Nenhum `git add`, commit, push, disparo de workflow ou deploy manual foi executado nesta etapa.

### Funcionalidades after publish (quando autorizado)

- Disponíveis: Login, Dashboard, Conciliação, Pendências, navegação e rotas.
- dependentes de migrations: Contas Mapeadas (carregamento) e Importação de extratos (conferência/gravação).
- Dashboard não depende das migrations pendentes: todas as views que ele lê já existem no remoto, ainda que vazias.

### Pendências, riscos e evidências

- Pendência bloqueante: autorização explícita para commit e push no repo dev.
- Demais pendências: E4 (decisão do enum), E5 (migrations), carga de dados e validação de login remoto com credencial autorizada.
- Riscos: publicar o HEAD atual sem as alterações daria a falsa sensação de que E3 terminou; a tela de Contas Mapeadas exibirá erro até as RPCs existirem; o painel remoto permanecerá sem dados financeiros até a carga.
- Evidências: saídas dos comandos e hashes salvos em `dados_trabalho/` e `C:\Users\andre\AppData\Local\Temp\opencode\` (fora do Git); URLs e nomes de secrets consultados sem valores.

**Classificação da Etapa E3: BLOQUEADO — publicação não executada por exigir commit/push sem autorização específica.**


---

## 16. Registro da Etapa E3.1 — segregacao das alteracoes

Auditoria somente leitura das 48 entradas do `git status`. Classificacao por
fase: A/E1=3, B/E2=3, C/B.2A=1, D/B.2B=6, E/B.2C=6, F/B.2D=7,
G/documentacao=20, H/outros=2. Ponto critico: `App.jsx` mistura faixa E2 e
rota B.2C; `global.css` e compartilhado entre B.2C e B.2D. Publicar somente
E1/E2 exige separacao por hunk (nao executada). As RPCs ausentes no remoto
afetam apenas Contas Mapeadas e Importacao; o front trata o erro sem quebrar
a navegacao. Alternativas e sequencia de 7 commits propostos estao em
`docs/RELATORIO_SEGREGACAO_ALTERACOES_E3_1.md`. Nenhum commit, push, deploy ou
migration foi executado; as 48 alteracoes permanecem preservadas.

**Classificacao da E3.1: APROVADA COM RESSALVAS.**


---

## 17. Registro da Etapa E3.2 — commits C1/C2/C3 (sem push)

Foram executados exatamente tres commits locais na branch `main` do repositorio canonico, sem push:

| Commit | Hash | Mensagem | Arquivos |
|---|---|---|---|
| C1 | `f561c22` | `fix(front): validar REPO/base/basename e falhar em divergencia` | `front/scripts/validar-caminhos.mjs`, `front/scripts/verifica-front.mjs`, `front/tests/validar_caminhos.test.js` |
| C2 | `0fd9c97` | `fix(local): alinhar ambiente local e exibir faixa` | `front/src/App.jsx` (somente faixa E2), `front/src/components/layout/Barra.jsx`, `iniciar-local.bat` |
| C3 | `e7640b2` | `docs: registrar E1 e E2 para publicacao` | `docs/RELATORIO_E1_E2_PUBLICACAO.md` |

**App.jsx:** o staging foi feito por blob montado a partir do HEAD com apenas a faixa de ambiente. Conferencia: indice continha `FaixaAmbiente` e nao continha `ContasMapeadas`; working tree continuou com a rota e o lazy de B.2C intactos. Nenhuma alteracao B.2A-B.2D entrou nos tres commits.

**Testes:** `npm run check:ambiente` OK; `npm run test` 23 arquivos/239 testes OK; `npm run build` OK.

**Estado:** branch `main`, `origin/main..HEAD = 3` commits locais. `git status --porcelain` com 44 entradas pendentes (B.2A-B.2D, CI, documentacao mista). O relatorio principal e o diario foram atualizados no working tree, mas **nao** foram incluidos no C3 porque contem registros de outras fases.

**Nao executado:** push, deploy, workflow dispatch, migrations, SQL remoto, Supabase, usuarios, dados ou secrets.

**Classificacao da Etapa E3.2: APROVADA COM RESSALVAS** — os commits estao prontos, mas a publicacao depende da autorizacao explicita de push.


---

## 18. Registro da Etapa E3.3 — push e validacao da publicacao

### Push

- pre-push: canonico confirmado; branch `main`; remote `anperez_condominios_dev.git`; `origin/main..HEAD` com exatamente os tres commits autorizados; 44 alteracoes pendentes preservadas.
- Comando executado: `git push origin main` (sem force).
- Resultado: `8aaad85..e7640b2  main -> main`.
- `git ls-remote origin refs/heads/main` retornou `e7640b2848548db6c348bc9e963de54bf7a5b970`.
- Hash publicado: `e7640b2` (C3), com C2 `0fd9c97` e C1 `f561c22` na sequencia.

### Workflow

- `publicar.yml`, run `45080685061`, disparado pelo push: **completed / success**.
- Etapes concluidas: validar codigo e segredos, validar configuracao de producao, build, verificar artefato, baixar repo publico, substituir conteudo e publicar.
- Unica annotation: aviso do GitHub sobre actions targeting Node.js 20 forcadas a Node 24 (nao impeditivo).
- Repositorio publico: commit `13d9acf4` ("Publicar build e7640b2848548db6c348bc9e963de54bf7a5b970", 2026-11-22 22:59Z).

### Validacao publica

- URL: `https://andreperez27.github.io/anperez_condominios/`.
- HTML servido com `/anperez_condominios/...` em minusculo; nenhum `/Anperez_condominios/`.
- Assets carregaram (bundle principal `index-CZoG61Xb.js`).
- Ausencia confirmada no bundle publicado: faixa "AMBIENTE LOCAL - DADOS DE TESTE", `:54321` e `127.0.0.1:54321`.
- Badge exibido no topo: "PRODUÇÃO" — identificacao correta do ambiente remoto.
- Rotas basicas `/`, `/controle/conciliacao` e `/controle/pendencias` renderizaram. Em deep links ha um 404 HTTP do Pages, que e o mecanismo esperado de fallback para `404.html`; nao houve erro de JavaScript.
- Console do navegador: sem erros de frontend nos fluxos verificados (exceto o 404 esperado do fallback em deep links).
- O bundle publicado **nao contem** "Contas mapeadas" nem "Importar extrato" — comportamento correto desta publicacao, que incluiu somente E1/E2; B.2A-B.2D continuam fora.
- **Autenticacao remota nao foi validada por login real com credencial autorizada.** O navegador ja mantinha uma sessao e exibiu o Dashboard; isso nao substitui um teste controlado de login.

### Estado final

- 44 alteracoes pendentes continuam no working tree (B.2A-B.2D, CI e documentacao mista).
- Nenhuma migration, SQL remoto, alteracao de Supabase, usuario, convite, dado financeiro, secret ou permissao foi executada nesta etapa.
- Relatorio principal e diario atualizados no working tree, sem novo commit.

**Classificacao da Etapa E3.3: APROVADA COM RESSALVAS** — publicacao concluida e validada; ressalva: login remoto nao testado com credencial autorizada e funcionalidades B.2 permanecem fora do build por decisao da E3.2.

---

## 18. Registro da Etapa E4 — auditoria estrutural do Supabase e plano para o primeiro Dashboard remoto (23/11/2026)

**Modo.** Somente auditoria, analise e planejamento. **Nenhuma** alteracao de codigo, migration, SQL remoto, deploy, commit ou push foi executada.

### Escopo
Auditar o estado atual do Supabase remoto (`aejuoiwxzzsxmhhizwau`), as migrations pendentes, as estruturas existentes, as permissoes e as dependencias do Dashboard, e definir o caminho mais curto e seguro para colocar o primeiro Dashboard financeiro no remoto (inicialmente para o Residencial Quinta da Niágara).

### Principais conclusoes

**1. Ambiente.** Working tree `G:\Anperez_Condominios` (branch `main`, HEAD `dbb4343`, remote publico `Anperez_condominios.git`). Copia canonica da worktree: `fase13_1_sanitizacao` (HEAD `e7640b2`, remote dev). As copias divergem. Projeto Supabase remoto `aejuoiwxzzsxmhhizwau`; project_id local `anperez_condominios` (sao diferentes).

**2. Migrations.** 50 arquivos locais: 48 rastreadas (ate `20261117010000`) + 2 nao rastreadas (`20261121140000` B.2A e `20261121150000` B.2B). O remoto tem 48 aplicadas (ultima `20261117010000`).
- `20261118120000` e `20261121130000`: **nao existem** como arquivo local.
- `20261121140000` e `20261121150000`: existem (untracked), nao aplicadas no remoto.

**3. Tabelas/estrutura.** 35 tabelas, 14 views agregadas, 38 funcoes, 53 policies RLS. Todas as 11 views consumidas pelo Dashboard existem no remoto: `v_resultado_liquido`, `v_serie_historica`, `v_pendencias_resumo`, `v_conciliacao_detalhe`, `v_cobertura_competencias`, `v_saldos_fundos_competencia`, `v_saldos_aplicacoes`, `v_caixa_local`, `v_balancete_composicao`, `v_documentos_competencia`.

**4. RPCs.** `fn_resumo` existe local e remotamente, com a assinatura exata que o Dashboard usa (`fn_resumo(uuid, uuid, text)`). Ausentes no remoto: `fn_consultar_contas_mapeadas`, `fn_importar_extrato_web`, `fn_registrar_identificacao_pendente` (viriam com B.2B). Nenhuma RPC ausente e prerequisito para o primeiro Dashboard.

**5. Seguranca/RLS.** app_owner com BYPASSRLS, FORCE RLS, filtro de tenant explícito, authenticated sem GRANT em detalhe, revoke triplo. Testes locais: 86 verificacoes. Login remoto nao validado (sem credencial). pgaudit nao confirmado.

**6. Dashboard — minimo necessario.** O hook `usePainel` consome `fn_resumo` (2 chamadas: `fundo` e `rubrica` como gate) + 11 views. Todas ja existem no remoto. O Dashboard nao depende de B.2A–B.2D nem de migration pendente. Funciona hoje no remoto (mesmo vazio, com estados corretos).

**7. Dados do Niágara.** Remoto: 1 condominio (ID `11111111-...`, "Residencial Quinta da Niágara" confirmado na FASE 15.30), 1 admin `077c743e-...`, 19 contas de origem, 7 fundos, 31 rubricas, 55 aliases, 72 unidades, 16 competencias BANCO EXEMPLO, **0 lancamentos financeiros, 0 documentos**. Estrategia de carga segura proposta (nao executada). Os 92 codigos nao sao prerequisito.

**8. Caminho mais curto.** Ja esta pronto: estrutura remota, Dashboard publicado, seguranca, condominio cadastrado, staging. Falta: dados reais. Nao precisa corrigir nada antes. Migrations necessarias para o Dashboard: nenhuma. Migrations adiadas: todas as pendentes. Dashboard funciona antes da importacao inteligente: SIM. Amostra controlada: sim, recomendada (um mes -> conferencia de saldos -> expansao). Menor risco: nao aplicar migrations agora; importador local; carga piloto de um mes; B.2A/B.2B somente quando necessarias.

### Classificacao da Etapa E4: APROVADA COM RESSALVAS.

Ressalvas: (a) remoto vazio de dados financeiros reais (precisa de importacao); (b) duas copias do repositorio divergem (precisam ser reconciliadas antes de qualquer deploy/commit); (c) login remoto nao validado com credencial autorizada; (d) pgaudit nao confirmado.

**Proxima fase sugerida:** E5 — importador Python + carga piloto de uma competicao dos dados reais do Quinta da Niágara, com validacao de conferencia de saldos. **Nao iniciar E5 sem autorizacao expressa.**

**Confirmacao:** nenhuma alteracao remota foi realizada nesta etapa.

---

## 19. Registro da Etapa E5.1 — auditoria dos documentos do Quinta da Niágara e preparação do importador (23/11/2026)

**Modo.** Somente auditoria e preparação. **Nenhum** código do importador executado, nenhum SQL, nenhuma migration, nenhuma gravação no Supabase.

### Contexto
O Supabase remoto já foi auditado na E4. A estrutura para o Dashboard existe (`fn_resumo` + 11 views). O remoto está vazio de dados financeiros reais (0 lançamentos, 0 documentos). O caminho para o primeiro Dashboard com dados reais passa por importar os documentos do Quinta da Niágara.

### Inventario documental (somente leitura)
Fonte: `C:\Users\andre\Desktop\condominio\app condominial\data\renamed\` (pasta de origem, nunca modificada).
- **18 extratos .xls** (conta corrente, 2025-05 a 2026-10): dois layouts (v3 de 6 colunas e v2 de 5 colunas). Cada linha: código|descrição|data|histórico|débito|crédito. Última linha = SALDO FINAL.
- **18 balancetes PDF**: todos legíveis (camada de texto). Contêm RESUMO FINANCEIRO por fundo + saldo caixa local + saldos bancários.
- **18 despesas_locais PDF** (caixa local, 2025-05 a 2026-10).
- **1 planilha_resumo.xlsx**: 78 blocos mensais (05/2020 a 10/2026), agregada por fundo.
- **Extrato BTG investimento**: apenas setembro e outubro 2026 (setembro vetorizado/não legível). Não há para 2025-05.

### Competencia piloto recomendada: 2025-05
Justificativa: completa (extrato+balancete+caixa local+planilha resumo), simples (caixa local fecha em zero), saldo confere (extrato 61.171,90 = balancete 61.171,90), primeira competência do período (marco D7), sem extrato BTG (simplifica), layout v3 (mais estruturado). Não escolhida a mais recente (2026-10) por complexidade.

### Mapeamento estrutural
- Extrato: código|descrição|data|histórico|débito|crédito. Prefixo do código → fundo (1=CC,2=BENF,3=FR,10=PA,15=PINT,19=SAL).
- Balancete RESUMO FINANCEIRO por fundo. Caixa local: saldo anterior+débito/crédito→saldo final.
- Supabase (E4): 7 fundos, 31 rubricas, 55 aliases, 19 contas de origem, 72 unidades. 92 códigos distintos mapeados por prefixo→fundo (diagnóstico B.2E). 73 códigos sem rubrica confirmada = pendência, não bloqueio.

### Regras de reconhecimento automático
Níveis: CONFIRMADO / PROVÁVEL / DESCONHECIDO / AMBÍGUO. Nunca transformar PROVÁVEL/DESCONHECIDO/AMBÍGUO em CONFIRMADO automaticamente. Regras: prefixo→fundo, código exato→contas_origem, alias exato→rubrica, palavra-chave no histórico, direção por débito/crédito. Importação não depende do reconhecimento de todos os 92 códigos.

### Proposta do importador (não implementado)
Python local, somente leitura. Formato intermediário recomendado: JSON (metadados de rastreabilidade, nível de confiança). Rastreabilidade obrigatória: arquivo_origem, hash_arquivo, linha_origem, texto_origem, número_ocorrência. Fluxo: ler→parser por layout→normalizar→reconhecer→detectar duplicidades/transferências→registros JSON→relatório de validação→conferência humana→fn_aprovar_staging. Idempotência via chave_natural.

### Conferencia financeira
Fontes primárias: extrato (saldo final, créditos, débitos), balancete (RESUMO FINANCEIRO por fundo), caixa local (saldo final), planilha-resumo. Regras: saldo final extrato = balancete; créditos/débitos por fundo conferem; caixa local fecha; não forçar diferenças a zero. 2025-05 já verificado: SALDO FINAL confere (61.171,90), caixa local fecha em zero.

### Compatibilidade com Supabase existente
fn_aprovar_staging, staging_lancamentos, lancamentos (chave_natural), contas_origem, rubricas/aliases, fundos, unidades, competencias/status_competencia, pendencias — todos existem no remoto. RLS FORCE, app_owner BYPASSRLS, revoke triplo, idempotência, auditoria_log. Não enviar documentos ao banco (só metadados).

### Classificacao da Etapa E5.1: APROVADA.
**Proxima fase sugerida:** E5.2 — desenvolver importador Python local + carga piloto de 2025-05 com conferencia de saldos. **Nao iniciar E5.2 sem autorizacao expressa.**
**Confirmacao:** nenhuma alteracao remota foi realizada nesta etapa.

---

## 20. Registro da Etapa E5.2A — desenvolvimento do importador financeiro local (23/11/2026)

**Modo.** Desenvolvimento e testes locais do importador. **Nenhuma** escrita no Supabase remoto, nenhuma migration, nenhum SQL de escrita, nenhum INSERT/UPDATE/DELETE, nenhuma carga em staging, nenhuma chamada a `fn_aprovar_staging`. Nenhum documento original modificado. Nenhum commit/push/deploy. Nenhuma credencial nos arquivos gerados.

### Contexto
O Supabase remoto já foi auditado na E4. A estrutura para o Dashboard existe. O remoto está vazio de dados financeiros reais. O caminho para o primeiro Dashboard com dados reais passa por importar os documentos do Quinta da Niágara.

### O que foi desenvolvido (somente leitura + geração de JSON)

Novos módulos em `scripts/importador/` (preservando o importador existente da etapa D anterior):

| Módulo | Finalidade |
|--------|------------|
| `estrutura_json.py` | Modelo JSON com rastreabilidade completa (`RegistroExtraido`, `ResultadoProcessamento`, `calcular_hash_sha256`, `status_para_confianca`). |
| `reconhecimento.py` | Motor de reconhecimento com níveis de confiança (CONFIRMADO/PROVAVEL/DESCONHECIDO/AMBIGUO), regras de prefixo→fundo, código exato→contas_origem, alias exato→rubrica, teste obrigatório de ambiguidade CONSUMO DE AGUA. |
| `gerar_json.py` | Orquestrador: lê extrato .xls (v2/v3), balancete PDF, caixa local PDF; gera JSON com rastreabilidade completa (arquivo_origem, hash_sha256, linha_origem, texto_origem, numero_ocorrencia). |

### Regras de reconhecimento implementadas
- Código exato cadastrado (`confirmada`) → CONFIRMADO (1.0).
- Código exato cadastrado (`sugerida`) → PROVAVEL (0.8).
- Alias exato da descrição → CONFIRMADO (0.95).
- Prefixo do código → fundo (heurística) → PROVAVEL (0.6).
- Código não encontrado → DESCONHECIDO (0.0), não bloqueia.
- CONSUMO DE AGUA sem contexto → AMBIGUO (0.4); com código cadastrado → CONFIRMADO (1.0).
- Nunca converter PROVAVEL/DESCONHECIDO/AMBIGUO em CONFIRMADO automaticamente.

### Testes automatizados (18, todos verdes)
- `test_estrutura_json.py` (6): modelo JSON, rastreabilidade, hash SHA-256, serialização, não há id do Supabase.
- `test_reconhecimento.py` (9): código confirmado/sugerido, prefixo→fundo, código desconhecido não bloqueia, ambiguidade CONSUMO DE AGUA, alias exato.
- `test_integracao_json_2025_05.py` (3): leitura do documento real de 2025-05 (somente leitura), rastreabilidade completa, preservação dos originais (hashes estáveis), idempotência.

### Compatibilidade com Supabase existente (E4)
Os módulos novos NÃO se conectam ao Supabase para escrita. Estruturas existentes (fn_aprovar_staging, staging_lancamentos, lancamentos com chave_natural, contas_origem, rubricas/aliases, fundos, unidades, competencias/status_competencia, pendencias) estão prontas para receber o JSON na etapa posterior (E5.2B). RLS FORCE, app_owner BYPASSRLS, revoke triplo, idempotência.

### Classificacao da Etapa E5.2A: APROVADA.
**Proxima fase sugerida:** E5.2B — executar importador piloto de 2025-05 com conferencia de saldos (extrato × balancete × caixa local) e carregar via staging + `fn_aprovar_staging` no Supabase local. **Nao iniciar E5.2B sem autorizacao expressa.**
**Confirmacao:** nenhuma alteracao remota foi realizada nesta etapa.

---

## 21. Registro da Etapa E5.2B — execucao da importacao piloto de 2025-05 (23/11/2026)

**Modo.** Execucao exclusivamente local. **Nenhuma** escrita no Supabase remoto ou local, nenhum SQL, nenhuma migration, nenhum INSERT/UPDATE/DELETE, nenhuma carga em staging, nenhuma chamada a `fn_aprovar_staging`. Nenhum documento original modificado. Nenhum commit/push/deploy.

### Documentos de entrada (hashes medidos antes e depois — intactos)
- extrato_condominio_2025-05.xls (XLS_BIFF, 78.848 B, `06fe023f...`)
- balancete_2025-05.pdf (21.237 B, `ed4e7659...`)
- despesas_locais_2025-05.pdf (1.563.579 B, `29c01dcc...`)
- planilha_resumo.xlsx (31.033 B, `eb4dce53...`)

### Parsers executados
- **Extrato:** layout `extrato_v3`, 575 lancamentos, 2 cabecalhos e 4 totais ignorados, debitos 97.651,34, creditos 101.952,90, saldo inicial 56.870,34, saldo final 61.171,90 — **fecha contra o proprio RESUMO**.
- **Balancete:** 4 fundos, SALDO FINAL 61.171,90 extraido, saldo caixa local 0,00 (pág. 3).
- **Caixa local:** debito 773,18, credito 773,18, saldo final 0,00 — equacao fecha.
- **Planilha-resumo:** bloco 05/2025 identificado; saldos anterior/final sao formulas sem cache (limitacao registrada, nao inventados); creditos por fundo extraidos.

### Reconhecimento
Referencias do seed local (7 fundos, 31 rubricas, 51 aliases, 19 contas, 72 unidades), sem banco: 65 CONFIRMADO, 510 PROVAVEL, 0 DESCONHECIDO, 0 AMBIGUO. CONSUMO DE AGUA (1052 AGUA / 1642 DESPESA_AGUA) ambos PROVAVEL (status `sugerida`). Teste explicito sem codigo → AMBIGUO (0.4). Nenhuma hipotese promovida a confirmacao.

### Duplicidades e transferencias
Comparador de tuplas nao implementado (limitacao registrada). 0 ocorrencias repetidas, 575 registros preservados, 0 excluidos. 3 candidatos a transferencia por valor+data apenas sinalizados.

### Conciliacao (valores extraidos, nao constantes)
4 verificacoes com diferenca 0,00: saldo final bancario 61.171,90; caixa debito/credito 773,18/773,18; saldo final 0,00. Por fundo: CONTA CONDOMINIO, FUNDO DE RESERVA e SALAO bateram; BENFEITORIAS divergiu apenas no nome (`CONTA BENFEITORIAS` × `BENFEITORIAS`), registrado como pendencia. Nenhuma diferenca forçada a zero.

### JSON gerados e integridade
5 arquivos em `dados_trabalho/json/2025-05/` (ignorado pelo Git): extrato, balancete, caixa_local, planilha_resumo, consolidado (586 registros) + relatorio de execucao. Rastreabilidade 100% nos 575 registros do extrato. Nenhum ID do Supabase inventado. Reexecucao produziu hash identico — idempotencia confirmada.

### Testes
25 passed (18 da E5.2A + 7 novos do piloto). Bug real corrigido em `reconhecimento.py` (variavel `fundo` no ramo AMBIGUO).

### Classificacao da Etapa E5.2B: APROVADA.
**Proxima fase sugerida:** E5.2C — carregar JSON validado no Supabase local via staging + `fn_aprovar_staging`, com conferencia de saldos e auditoria. **Nao iniciar E5.2C sem autorizacao expressa.**
**Confirmacao:** nenhuma escrita no Supabase foi realizada nesta etapa.

---

## 22. Registro da Etapa E5.2C — auditoria detalhada do pacote 2025-05 (23/11/2026)

**Modo.** Exclusivamente leitura e auditoria. **Nenhuma** escrita no Supabase local ou remoto, nenhuma carga em staging, nenhuma chamada a `fn_aprovar_staging`, nenhum SQL de escrita, nenhuma migration. `processar.py`/`promocao.py` nao executados. Nenhum commit/push/deploy.

### 575 lancamentos auditados
0 campos obrigatorios faltando, 0 valores invalidos, 0 datas fora da competencia, 0 IDs do Supabase inventados. 533 creditos / 42 debitos; debitos 97.651,34, creditos 101.952,90; 50 codigos distintos. Por fundo: CC 371, PA 66, BENF 66, FR 67, PINT 4, SAL 1. Status: 65 CONFIRMADO, 510 PROVAVEL.

### 510 PROVAVEL auditados
429 por codigo exato com status `sugerida` no seed; 81 por prefixo (heuristica). 0 casos que poderiam ser CONFIRMADO automaticamente; 33 codigos devem continuar PROVAVEL. Nenhuma promocao automatica.

### Consolidado (575 -> 586 = +11)
Os 11 adicionais: balancete 4 + caixa local 1 + planilha-resumo 6 — resumos de outros documentos, nao duplicacoes. O pacote NAO replica o extrato.

### Duplicidades e transferencias
Comparador local de tuplas implementado (data, valor, historico, codigo_conta, documento): 0 duplicados, 0 excluidos. 3 candidatos a transferencia analisados — todos com HISTORICO EXATAMENTE IGUAL nas duas pernas: (1) 800,19 em 15/05, isencao UNID. 000162 (1002↔1702); (2)(3) 2.915,67 em 13/05 e 27/05, NADO AZUL parcelas 2/13 e 1/13 (1041↔2501, provavel reclassificacao CC↔BENF, totais 5.831,34 casando). Nenhum confirmado automaticamente.

### BENFEITORIAS
`CONTA BENFEITORIAS` (balancete) x `BENFEITORIAS` (planilha-resumo): creditos 3.437,58 identicos nos 3 documentos (balancete, planilha, extrato prefixo 2); debitos 5.831,34 casando com os pares 1041↔2501. Associacao definitiva NAO criada por coincidencia de valor — hipotese documental pendente.

### Conciliacao e integridade
4 verificacoes basicas com diferenca 0,00; 3 fundos comparaveis, todos 0,00; nenhuma divergencia numerica. Hashes dos originais intactos; 6 JSON com hashes registrados; consistencia individual x consolidado (586); reprodutibilidade confirmada; 0 registros artificiais. Testes: 32 passed (25 anteriores + 7 novos).

### Classificacao da Etapa E5.2C: APROVADA COM RESSALVAS.
Ressalvas: 510 PROVAVEL (33 codigos) exigem revisao humana; 3 transferencias candidatas exigem confirmacao da natureza; associacao BENFEITORIAS pendente; saldos da planilha-resumo nao lidos (formulas sem cache).
**Proxima fase sugerida:** E5.2D — revisao humana das classificacoes e transferencias, depois carga controlada. **Nao iniciar E5.2D sem autorizacao expressa.**
**Confirmacao:** nenhuma escrita no Supabase foi realizada nesta etapa.

---

## 23. Registro da Etapa E5.2D — revisao humana orientada por evidencias (23/11/2026)

**Modo.** Revisao, analise e documentacao. **Nenhuma** escrita no Supabase local ou remoto, nenhuma carga em staging, nenhuma chamada a `fn_aprovar_staging`, nenhum SQL de escrita, nenhuma migration. `processar.py`/`promocao.py` nao executados. Nenhum commit/push/deploy.

### Auditoria inicial (ETAPA ZERO)
Branch `main`, HEAD `dbb4343`, 123 entradas no Git. Relatorios E5.2A/B/C e modulos presentes. **Divergencia registrada:** diagnostico B.2E classifica 1050/1561/1562/1564/1592 como PINT/PA; seed cadastra 1561 como CC. Reconhecimento seguiu o seed para 1561; os demais receberam PA/PINT por heuristica, possivelmente incorreto.

### 33 codigos PROVAVEIS revisados
18 com status `sugerida` no seed; 15 por prefixo (heuristica); 19 sem rubrica; 3 com descricao ambigua (1052/1642/consumo de gas); 11 exigem analise documental. Nenhum promovido a CONFIRMADO. Riscos altos: 1050, 1562, 1564, 1592 (fundo provavelmente errado), 1642/1643 (valores elevados), 1041/1702 (pares).

### 3 candidatos a transferencia
Caso 1 (800,19, 1002↔1702): provavel reclassificacao de isencao. Casos 2/3 (2.915,67, 1041↔2501, NADO AZUL): provavel reclassificacao CC↔BENF (totais 5.831,34 casando). Todos com historico identico nas duas pernas, mas nenhum confirmado — falta documento comprobatorio.

### BENFEITORIAS
Evidencia forte (creditos 3.437,58 identicos nos 3 documentos; debitos 5.831,34 casando com os pares 1041↔2501), mas nao conclusiva. Parecer: manter HIPOTESE DOCUMENTAL, sem associacao definitiva.

### Decisoes humanas e inteligencia
Proposta com 37 registros em `dados_trabalho/json/2025-05/proposta_decisoes_e5_2d.json`: campos `decisao_humana=AGUARDANDO DECISAO`, `responsavel=NAO INFORMADO`, `data_decisao=NAO INFORMADO`. Nenhuma recomendacao do OpenCode aprovada como decisao humana. Diferenciadas regras deterministicas de heuristicas; recomendada correcao da heuristica de prefixo (1xxx vs 10xxx); arquitetura de aprendizado proposta, NAO implementada.

### Validacoes
32 testes aprovados; 575 lancamentos integros; 586 registros do consolidado preservados; 0 duplicacoes; 4 originais com hashes intactos; rastreabilidade preservada; conciliacoes OK; 0 promocoes automaticas. Working tree 123 -> 126.

### Classificacao da Etapa E5.2D: APROVADA.
Lista de decisoes que dependem do usuario: 33 codigos PROVAVEIS (prioridade 1050/1562/1564/1592/1561), 3 transferencias candidatas, associacao BENFEITORIAS.
Pendencias documentais: nota fiscal Doc 1415, recibo parcela 2/13, regulamento da isencao, documento de equivalencia BENFEITORIAS, cache dos saldos da planilha.
**PARE: nao iniciar E5.2E sem autorizacao expressa.**
**Confirmacao:** nenhuma escrita no Supabase foi realizada nesta etapa.

---

## 24. Registro da Etapa E5.2E — reconhecimento multicamadas e pacote de carga (23/11/2026)

**Modo.** Implementacao local e testes. **Nenhuma** escrita no Supabase local ou remoto, nenhuma carga em staging, nenhuma chamada a `fn_aprovar_staging`, nenhum SQL de escrita, nenhuma migration. `processar.py`/`promocao.py` nao executados. Nenhum commit/push/deploy.

### Auditoria inicial (ETAPA ZERO)
Branch `main`, HEAD `dbb4343`, 126 entradas no Git. Relatorios E5.2A-D presentes. 24 modulos do importador, 7 JSON originais, proposta E5.2D com 37 registros AGUARDANDO DECISAO. Divergencias registradas: B.2E x seed (1050/1561/1562/1564/1592) e natureza derivada do novo reconhecimento.

### Arquitetura implementada (reutiliza componentes existentes, sem paralelismo)
`reconhecimento_multicamadas.py` com 5 camadas: codigo exato (status sugerida nao da confianca plena), descricao (alias exato; multiplos = conflito), historico (natureza, nunca fundo sozinho), contexto (prefixo corrigido 1xxx vs 10xxx), resultado (RECONHECIDO/INFERIDO/AMBIGUO/DESCONHECIDO).

### Duas confiancas separadas
A) confiabilidade_codigo: VALIDADO_SEM_CONFLITO / SUGERIDO / PREFIXO / DIVERGENTE / DESCONHECIDO. B) confiabilidade_classificacao: FUNDAMENTADA / PARCIAL / CONFLITANTE / AUSENTE. Categorias auditaveis com explicacao textual, sem escores heuristicos de precisao. Nenhuma promocao automatica para RECONHECIDO.

### Conflitos
Caso obrigatorio B.2E x seed implementado (5 codigos -> AMBIGUO). No piloto: 73 divergencias seed x B.2E, 67 CONSUMO DE AGUA (2 aliases), 66 CONSUMO DE GAS (2 aliases), 3 CAIXA LOCAL (2 aliases). Todos preservados, sem escolha silenciosa.

### Pacote derivado e elegibilidade
`dados_trabalho/json/2025-05/pacote_carga/` com 575 itens rastreaveis, id_local estavel, dados originais preservados e duas confiancas. Situacoes (mutuamente exclusivas): RECONHECIDO 0, INFERIDO 366 (138.679,87), AMBIGUO 209 (60.924,37), DESCONHECIDO 0. Elegiveis 0 / nao elegiveis 575 (necessita revisao humana 575; situacao nao segura 209). Bug de elegibilidade corrigido (campo hash). Nenhum dado enviado ao banco.

### Aprendizado e testes
Estrutura de regras humanas projetada, NAO implementada; 37 decisoes E5.2D continuam pendentes. Testes: 48 passed (32 anteriores + 16 novos: 12 cenarios + integridade). Conciliacao revalidada: 575/586, debitos 97.651,34, creditos 101.952,90, saldo 56.870,34 -> 61.171,90, caixa 773,18/773,18/0,00, originais e JSON intactos. Working tree 126 -> 129 (teste novo em diretorio ja existente).

### Classificacao da Etapa E5.2E: APROVADA.
**PARE: nao iniciar E5.3 sem autorizacao expressa.**
**Confirmacao:** nenhuma escrita no Supabase foi realizada nesta etapa.

---

## 25. Registro da Etapa E5.2F — validacao das classificacoes e decisoes humanas (23/11/2026)

**Modo.** Auditoria, analise e simulacao local. **Nenhuma** escrita no Supabase local ou remoto, nenhuma carga em staging, nenhuma chamada a `fn_aprovar_staging`, nenhum SQL de escrita, nenhuma migration, nenhum commit/push/deploy.

### Auditoria inicial (ETAPA ZERO)
Branch `main`, HEAD `dbb4343`, 129 entradas no Git. Relatorios E5.2A-E (5/5), 8 JSON originais, pacote derivado E5.2E, proposta E5.2D com 37 registros pendentes. Divergencias registradas: B.2E x seed (5 codigos), descricoes identicas com naturezas distintas (AGUA/GAS), aliases duplicados de CAIXA LOCAL, fundo divergente de 2501.

### Analises realizadas
5 codigos divergentes individualmente (1050 pendente; 1561/1562/1564/1592 -> CC com confirmacao). AGUA: 66 receitas 1052 (10.587,61, RC.UN.) + 1 despesa 1642 (15.683,45, SABESP). GAS: 65 receitas 1010 (10.596,98) + 1 despesa 1643 (11.512,84, COMGAS). CAIXA LOCAL: 3 reposicoes 773,18 (fecham com o PDF). 3 transferencias candidatas avaliadas, nenhuma confirmada. BENFEITORIAS: hipotese documental mantida. 33 codigos PROVAVEIS revisados, consolidados em 11 decisoes no dossie.

### Dossie e simulacao
`docs/DOSSIÊ_DECISOES_HUMANAS_E5_2F_2025_05.md` com 11 decisoes (DEC-01 a DEC-11), todas AGUARDANDO DECISAO / NAO INFORMADO. Simulacao de impacto separada: nenhum cenario altera totais (97.651,34/101.952,90/61.171,90), apenas distribuicao por fundo/rubrica; mesmo aprovando tudo, 18 codigos `sugerida` exigem confirmacao para RECONHECIDO.

### Validacoes
48 testes aprovados; hashes originais/JSON/pacote intactos; rastreabilidade preservada; 0 promocoes; 37+11 decisoes pendentes. Working tree 129 -> 132.

### Classificacao da Etapa E5.2F: APROVADA.
**PARE: nao iniciar E5.2G sem autorizacao expressa.**
**Confirmacao:** nenhuma escrita no Supabase foi realizada nesta etapa.

---

## 26. Registro da Fase E5.3 — especificacao da Central de Documentos e Inteligencia Autonoma (23/11/2026)

**Modo.** Exclusivamente analise e planejamento. **NENHUMA** implementacao, migration, SQL, escrita em banco, envio de documentos ao Storage, carga, commit ou deploy. 132 entradas preexistentes preservadas.

### Auditoria da arquitetura atual
Reutilizaveis: tabelas `documentos`, `anexos`, `fontes_importacao`, auditoria hibrida (`auditoria_tecnica` + `auditoria_log` com txid), enum `tipo_documento` (7 valores), buckets privados `documentos`/`anexos` com policies por prefixo, RPCs de envio (`fn_listar_tipos_envio`, `fn_consultar_envio_documento`, `fn_registrar_envio_documento`, `fn_gerar_url_anexo`), frontend (`ContasMapeadas.jsx`, `PainelEnvioDocumentos.jsx`, `leitorExtrato.js`, `uploadObjeto.js`, `api.js`), reconhecedor multicamadas E5.2E e importador.

### Lacunas mapeadas (L1-L7)
L1: `documentos.lancamento_id` 1:1 → falta N:N; L2: sem gestoes do sindico; L3: sem extracao de NF no historico; L4: sem evidencias por classificacao; L5: sem regras humanas com escopo/reversao; L6: sem `ordem_servico` no enum; L7: sem vinculo gestao-vigencia.

### Especificacoes entregues
3 documentos: `RELATORIO_E5_3_AUDITORIA_ARQUITETURA.md`, `ESPECIFICACAO_E5_3_CENTRAL_DOCUMENTOS_EVIDENCIAS.md` (fluxo NF00244/25 → VISUALIZAR/ANEXAR, historico de evidencias documental/inferencia/decisao, modelo N:N), `ESPECIFICACAO_E5_3_GESTOES_E_IMPLEMENTACAO.md` (gestoes, regra da isencao, modelo de dados, RLS, plano P1-P7, riscos).

### Regra da isencao e dossie
Informacao do responsável: "nas duas ultimas gestoes nao houve pedido de isencao" — registrada como INDICIO, nunca presuncao. Ata comprova eleicao/mandato, NAO concede isencao (exige autorizacao expressa). DEC-07 (R$ 800,19) permanece pendente. 37+11 decisoes humanas continuam AGUARDANDO DECISAO.

### Classificacao da Fase E5.3: APROVADA.
**PARE: aguardando autorizacao para proxima fase.**
**Confirmacao:** nenhuma implementacao ou escrita remota foi realizada nesta etapa.

---

## 27. Registro da Fase E5.4 P1 — planejamento do vinculo documento-lancamento (23/11/2026)

**Modo.** Exclusivamente auditoria e planejamento. **NENHUMA** alteracao de codigo, migration, SQL, escrita em banco, Storage, carga, commit ou deploy. 135 entradas preexistentes preservadas.

### Auditoria das estruturas
`documentos`: lancamento_id UNICO (limite 1:1 — lacuna L1), sem UNIQUE alem da PK, RLS enable+force, revoke triplo, policies. `anexos`: status sugerido/vinculado/rejeitado, liberado_para_leitor. `lancamentos`: 2 UNIQUE (chave_natural, posicao), 6 indices, sem coluna de documento. Buckets privados inalterados. RPCs de documento reutilizaveis. Confirmado: NAO existe documento_lancamento.

### Esclarecimento das decisoes humanas
E5.2D = 37 (33 DEC-COD-* + 3 DEC-TRF-* + 1 DEC-FUNDO-BENF). E5.2F = 11 DEC-01..DEC-11 = AGRUPAMENTOS dos 37, nao novas decisoes. **DEC-07 (E5.2F) = DEC-TRF-01 (E5.2D)**: mesma isencao R$ 800,19, pendente. Nenhuma duplicacao.

### Modelo e plano propostos
Tabela documento_lancamento (condominio_id, documento_id, lancamento_id, origem_vinculo, status SUGERIDO/CONFIRMADO/REJEITADO, confianca, evidencia, confirmado_por/em, criado_por/em), UNIQUE(documento_id,lancamento_id), FK composta anti-cross-tenant, RLS enable+force+revoke triplo, 7 RPCs, auditoria via fn_auditoria_tecnica. Desfazer = UPDATE para REJEITADO (sem DELETE). Plano em 7 etapas + pre-condicoes (autorizacao, backup Gate A, conferencia 135 entradas).

### Classificacao da Fase E5.4 P1 (planejamento): APROVADA.
**PARE: aguardando autorizacao expressa para implementar a P1.**
**Confirmacao:** nenhuma implementacao ou escrita remota foi realizada nesta etapa.

### Implementacao da E5.4 P1 (autorizada) — 23/11/2026
Migration local `20261123000100_documento_lancamento.sql`: tabela N:N (condominio_id, documento_id, lancamento_id, origem_vinculo, status SUGERIDO/CONFIRMADO/REJEITADO, confianca, evidencia, auditoria), UNIQUE(documento_id,lancamento_id), FKs COMPOSTAS com ON DELETE RESTRICT (preservacao — nunca cascata), RLS enable+force+revoke triplo, fn_auditoria_tecnica estendida (lista positiva preservada), 6 RPCs com revoke triplo/owner app_owner/validacao por condominio. Testes: 21 pgTAP ok / 0 not ok (14 cenarios), 48 Python OK, drift de grants OK (ACLs sem PUBLIC), matriz de funcoes OK, migration idempotente (3x). Runner via psycopg2 na porta 54322 (Docker travou). NENHUMA escrita remota, nenhum commit/push/deploy; 138 entradas preexistentes preservadas. Relatorio: `RELATORIO_E5_4_P1_IMPLEMENTACAO.md`.
**Classificacao da IMPLEMENTACAO E5.4 P1: APROVADA.**
**PARE: aguardando autorizacao para P2.**

---

## 28. Registro da Fase E5.5 — consolidacao do roteiro de evolucao (23/11/2026)

**Modo.** Exclusivamente documental e de planejamento. **NENHUMA** alteracao de codigo, migration, SQL, Supabase, dados financeiros, classificacoes ou decisoes humanas. Nenhum git add/commit/push/reset/clean. 145 entradas preexistentes preservadas.

### Auditoria e conflito resolvido
Consultados 10 documentos de planejamento E5.3/E5.4/E5.2F. Conflito identificado: sequencia provisoria do P1 (secao 5.1: P2=interface, P3=nao conformidades, P4=evidencias) x sequencia oficial E5.5. Adotada a oficial: P1 concluida; P2 deteccao de referencias a documentos nos historicos; P3 central+evidencias+Extrato Analitico; P4 Extrato Consolidado+classificacao analitica+nao conformidades (estornos/reclassificacoes); P5 gestoes; P6 isencoes; P7 regras humanas+testes. Escopos reorganizados sem perda/duplicacao; numeracao provisoria revogada.

### Roteiro consolidado
`docs/ROTEIRO_EVOLUCAO_E5.md`: escopo/criterios das 7 fases, dependencias (P1->P2->P3->P4->P7; P1->P5->P6->P7), funcionalidades ja implementadas, 10 lacunas, riscos/decisoes humanas. Requisitos preservados: 3 conceitos do Extrato imutaveis; divergencia != erro; estorno/relancamento como possivel reclassificacao (6 situacoes); mapa da administradora como fonte complementar; ata = mandato, NAO isencao; isencao exige autorizacao documental; nao presumir isencao nem ausencia. Relatorio: `RELATORIO_E5_5_CONSOLIDACAO_ROTEIRO.md`.

### Classificacao da Fase E5.5: APROVADA.
**Proxima fase recomendada: P2 (autorizacao expressa necessaria).**
**Confirmacao:** nenhuma implementacao ou escrita remota realizada nesta etapa.

---

## 29. Registro da Fase E5.6/P2 — auditoria e especificacao da identificacao de documentos (23/11/2026)

**Modo.** Exclusivamente auditoria e especificacao. **NENHUMA** alteracao de codigo, migration, SQL, banco, vinculo (nem local), cadastro, classificacao ou decisao humana. Nenhum git add/commit/push/reset/clean. 147 entradas preexistentes preservadas.

### Auditoria
Reutilizaveis confirmados: extracao RB./CB. (parser + leitorExtrato.js, 502 ocorrencias), campo `documento` no RegistroExtraido, sinais de parcela/DOC na camada 3, historico original preservado, tabela N:N e 6 RPCs da P1, estados/UNIQUE/FKs/auditoria da P1, enum tipo_documento, campos de busca em documentos, buckets e RPCs de envio, RLS. Lacunas: NF/NFS-e/recibo/contrato/OS, normalizador, busca por numero/fornecedor/valor, estados de reconhecimento, integracao P1, idempotencia. Evidencias reais: 16 NF + 15 Doc: + 502 RB/CB no piloto; numeros curtos, formatacoes diferentes, parcelas e mesmo numero em fornecedores distintos reforcam "nao associar so por coincidencia".

### Especificacao
3 documentos: `RELATORIO_E5_6_P2_AUDITORIA_ARQUITETURA.md`, `ESPECIFICACAO_E5_6_P2_IDENTIFICACAO_DOCUMENTOS.md` (extrator/normalizador/motor/8 estados/integracao P1/idempotencia/seguranca), `MATRIZES_E_TESTES_E5_6_P2.md` (12 regras extracao + 6 correspondencia com C1=2 evidencias, 8 estados e transicoes sem auto-confirmacao, 14 testes, criterios de aceite, dependencias). DEC-07 e decisoes humanas permanecem pendentes.

### Classificacao da Fase E5.6/P2: APROVADA.
**PARE: aguardando autorizacao expressa para implementar a P2.**
**Confirmacao:** nenhuma implementacao ou escrita remota realizada nesta etapa.

---

## 30. Registro da Fase E5.6.1 — decisoes tecnicas da P2 (23/11/2026)

**Modo.** Exclusivamente documental. **NENHUMA** alteracao de codigo, migration, SQL, banco, cadastro, vinculo, classificacao ou decisao humana. Nenhum git add/commit/push/reset/clean. 150 entradas preexistentes preservadas.

### Decisao do proprietario
Aplicativo independente no navegador (computador e celular), sem ferramentas adicionais. Motor de reconhecimento da P2 em **TYPESCRIPT**, integrado a PWA React/Vite — sem Python, servidor Python, scripts externos ou computador especifico.

### Auditoria da stack
React 19.2, Vite 8, JavaScript (sem tsconfig), Vitest 3+jsdom, Supabase-js, SheetJS no navegador, leitorExtrato.js (normalizarTexto), api.js (lerView/chamarRpc). Vite 8 suporta TS via esbuild — adocao incremental sem reescrita. Risco known: REPO maiusculo no vite.config local (E3).

### Decisoes e entregaveis
12 decisoes consolidadas (`RELATORIO_E5_6_1_DECISOES_TECNICAS.md`); especificacao arquitetural TS (`ESPECIFICACAO_ARQUITETURAL_TS_E5_6_1.md`) com modulos em front/src/lib/reconhecimento/, fluxo no navegador, consulta via lerView/RLS, nova tabela `referencia_documento` (NAO usar documento_lancamento para referencias nao vinculadas), UNIQUE por (condominio, lancamento, referencia_normalizada, posicao), RLS enable+force+revoke triplo; persistencia e matrizes revisadas (`PERSISTENCIA_E_MATRIZES_E5_6_1.md`) com 8 regras de correspondencia (2 evidencias para exato; numeros curtos exigem fornecedor+valor), 8 estados separados dos 3 da P1, transicoes sem auto-confirmacao, 19 testes (desktop/mobile/nao bloqueio/PWA/historico byte-identico). Roteiro E5 atualizado com a decisao TS. DEC-07 e decisoes humanas permanecem pendentes.

### Classificacao da Fase E5.6.1: APROVADA.
**PARE: aguardando autorizacao expressa para implementar a P2 em TypeScript.**
**Confirmacao:** nenhuma implementacao ou escrita remota realizada nesta etapa.

### Complementacao E5.4 P1 — Extrato Consolidado e auditoria de classificacoes
Ressalvas resolvidas: (1) `documentos.lancamento_id` NAO tem UNIQUE — apenas indice; tabela N:N justificada por rastreabilidade/cardinalidade, nao por unicidade; (2) FK composta `(id, condominio_id)` definitiva (precedente: fontes_importacao); (3) integridade no banco via UNIQUE/FKs/CHECKs/RLS force/auditoria. Novos requisitos: Extrato Consolidado com classificacao original preservada + classificacao analitica separada + resultado de auditoria; divergencia != erro (estorno/relancamento = possivel reclassificacao, hipotese fundamentada); relatorio de nao conformidades com 6 situacoes; destaque visual com legenda e acessibilidade; preservacao de historicos. Interface/relatorio/analise de estornos ficam nas fases P2-P4, fora da P1. Documentos E5.4 P1 atualizados. Nenhuma implementacao realizada.

---

## 31. Registro da Fase E5.7/P2.1 — estrutura TypeScript e normalizacao documental (23/11/2026)

**Modo.** Implementacao LOCAL autorizada. **NENHUMA** migration, SQL, acesso/escrita em Supabase, vínculo, cadastro, alteracao de historico, classificacao ou decisao humana. Nenhum git add/commit/push/reset/clean. 153 entradas preexistentes preservadas.

### Implementacao
TypeScript incremental: typescript@5.9.3 instalado, `front/tsconfig.json` (strict, allowJs, noEmit) e script `check:tipos`. Modulo `front/src/lib/reconhecimento/` com `tipos.ts` (TipoDocumental, EstadoReconhecimento, MotivoInvalido, ReferenciaDocumentalOriginal, ReferenciaNormalizada, EvidenciaCorrespondencia, ResultadoNormalizacao — sem any), `normalizar.ts` (funcoes puras, texto original preservado, zeros a esquerda, prefixo em qualquer posicao) e `index.ts`. 14 testes em `front/tests/normalizacao_documental.test.ts` (ambiente node). `vite.config.js`: include ampliado para {js,jsx,ts,tsx}.

### Verificacoes e correcoes
Typecheck OK; 14/14 testes novos OK; build OK (duas execucoes, 404.html gerado). Oito problemas corrigidos durante a execucao (identificador com espaco, tipos null/undefined, regex NFS-e/Num.Doc, prefixo no meio do historico, NF sem espaco, captura de contexto como numero, jsdom lento, workers tinypool orfaos). Suite completa: 42 falhas em `.jsx` de UI por timeout do jsdom — confirmado como ambiente (auth_login.test.jsx passou 5/5 isolado); nenhum `.jsx` importa os modulos TS, sem regressao.

### Classificacao da Fase E5.7/P2.1: APROVADA.
**PARE: aguardando autorizacao expressa para a P2.2.**
**Confirmacao:** nenhuma operacao remota ou escrita em banco realizada nesta etapa.


