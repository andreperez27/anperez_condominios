# E6.5.5 — Auditoria da identificação do Quinta da Niágara no DEV

**Data:** 29/11/2026  
**Etapa:** auditoria e planejamento. **Nenhuma escrita foi executada.**  
**Classificação da auditoria: CONCLUÍDA — causa confirmada.**

---

## 1. Problema

Após a E6.5.4, o usuário fez login no DEV e o sistema exibiu `Condominio Residencial Exemplo`, enquanto o nome correto é `Residencial Quinta da Niágara`. O UUID esperado é `11111111-1111-1111-1111-111111111111`.

Todas as consultas foram feitas por leitura, com o Project Ref `hjaknwsxarykuvjftbte` confirmado antes da execução (`anperez_testes`, `ACTIVE_HEALTHY`, `us-east-1`). Nenhum UPDATE, INSERT, DELETE, migration, commit, push ou deploy foi executado. Local e PROD não foram modificados.

---

## 2. Causa exata

O registro de `public.condominios` com o UUID canônico no DEV possui o **nome sintético vindo do `supabase/seed.sql` versionado**:

| Campo | Valor no DEV | Valor no Local |
|---|---|---|
| `id` | `11111111-1111-1111-1111-111111111111` | `11111111-1111-1111-1111-111111111111` |
| `nome` | `Condominio Residencial Exemplo` | `Residencial Quinta da Niágara` |
| `ativo` | `true` | `true` |
| `cidade` / `uf` | `Santo Andre` / `SP` | `Santo André` / `SP` |

Origem comprovada: `supabase/seed.sql:20-26` insere o UUID canônico com o nome `Condominio Residencial Exemplo`. Esse seed foi aplicado no DEV na E6.5.3 para disponibilizar estrutura de configuração fictícia. Portanto, **não é um problema de vínculo, RLS, Auth ou frontend**: é apenas o valor da coluna `nome` no registro canônico do DEV.

A observação sobre `cidade` difere apenas por acentuação (`Santo Andre` × `Santo André`) e **não** é a causa do sintoma relatado.

---

## 3. Confirmações da auditoria

### Registro canônico e relacionados no DEV
- UUID `11111111-...`: `Condominio Residencial Exemplo`, ativo, `Santo Andre/SP`.
- Estrutura de `condominios`: `id uuid PK default gen_random_uuid()`, `nome text NOT NULL`, `cnpj`, `endereco`, `cidade`, `uf character`, `ativo boolean default true`, `criado_em`, `atualizado_em`.
- Constraints: `condominios_pkey` e `condominios_cnpj_formato` (CHECK de CNPJ; `cnpj` é nullable).
- Policy `condominios_leitura`: `fn_acessa_condominio(id)`.
- Único trigger: `trg_inicializa_visibilidade` — `AFTER INSERT` (não dispara em UPDATE).

### Usuário e vínculo
- Auth: `26ef3a25-31d2-471c-bc86-079f256fbc75`, `andre.270378@gmail.com`, e-mail confirmado.
- `public.membros`: `condominio_id=11111111-1111-1111-1111-111111111111`, `papel=auditor`, `ativo=true`, `perfil_id` igual ao Auth acima.

### Views, funções e frontend
- `public.v_meus_condominios` expõe `id AS condominio_id, nome, cidade, uf` de `condominios`, filtrado por `fn_condominios_do_usuario()`; grants de SELECT para `authenticated`.
- `fn_condominios_do_usuario()` retorna `m.condominio_id` de `public.membros` onde `perfil_id = fn_usuario_atual()` e `ativo`.
- Frontend: `front/src/context/SessaoContexto.jsx:63-72` lê `v_meus_condominios` e copia `c.nome` para o estado; `front/src/components/layout/Barra.jsx:25` exibe `condominio.nome || condominio.id`; `SeletorCondominio.jsx` e `MenuUsuario.jsx` também usam `c.nome`. Portanto, o nome exibido é **exatamente** a coluna `nome` do DEV — não há tradução, cache ou mapeamento no front.
- O UUID exibido/ativo corresponde ao vínculo do usuário: a consulta de `v_meus_condominios` com o token DEV retornou `11111111-...` com o nome sintético.

### Condomínios artificiais
A, B e C permanecem com UUIDs e nomes próprios (`aaaaaaaa-...`, `bbbbbbbb-...`, `cccccccc-...`; `Condominio Artificial A/B/C`), ativos, sem qualquer alteração. Também segue presente o `Condominio Residencial de Testes B` (`99999999-...`).

### Referências ao nome sintético
Além do `seed.sql`, o nome aparece somente em documentação histórica/de especificação (`MODELO_DADOS.md`, `DEPLOY_REMOTO.md`, `AUDITORIA_PRONTIDAO_GATE_C.md`, `RELATORIO_FASE1_3D_IMPLEMENTACAO.md`) e nos relatórios E6.5.4 e de preparação, que registraram a diferença. Não há referência ao nome sintético em código frontend ou em configuração de Auth/Storage.

---

## 4. Correção proposta (NÃO executada)

Operação pontual, sem criar condomínio, sem tocar em usuário/perfil/vínculo/papel/RLS/migrations:

```sql
update public.condominios
   set nome = 'Residencial Quinta da Niágara'
 where id = '11111111-1111-1111-1111-111111111111'
   and nome = 'Condominio Residencial Exemplo';
```

Registro afetado: **exatamente 1 linha** (condição adicional por nome garante que nada seja alterado caso o estado mude antes da execução). UUID preservado. As colunas `ativo`, `cidade`, `uf`, `cnpj`, `endereco` não são alteradas. `atualizado_em` não é tocado: não há trigger de UPDATE na tabela; se desejar refletir a data da correção, isso deve ser decidido explicitamente na autorização.

Riscos:
- A condição `nome = 'Condominio Residencial Exemplo'` pode resultar em **0 linhas** se o nome já tiver sido corrigido — nesse caso a operação é inofensiva, mas deve ser reportada.
- A alteração do nome é **somente no DEV**; o Local já está correto e não deve ser tocado.
- Nenhuma policy, view ou função depende do texto do nome — apenas da coluna `id` —, então RLS e isolamento permanecem unchanged.
- O `seed.sql` versionado continuará contendo o nome sintético; uma reaplicação futura do seed usará `on conflict (id) do nothing`, portanto **não sobrescreverá** a correção enquanto a linha existir. Não se propõe alterar o seed nesta etapa.

---

## 5. Plano de validação posterior (após autorização)

1. Confirmar novamente o Project Ref `hjaknwsxarykuvjftbte`.
2. Executar o UPDATE exato acima, verificando `row_count = 1` (ou reportar 0 linhas se já corrigido).
3. Consultar `public.condominios` pelo UUID e conferir nome, `ativo=true`, `cidade`, `uf` e `atualizado_em`.
4. Com o token do usuário, consultar `v_meus_condominios` e conferir o nome `Residencial Quinta da Niágara` e o mesmo UUID.
5. Verificar que `fn_condominios_do_usuario()` continua retornando apenas o UUID canônico.
6. Verificar que A/B/C continuam presentes e inalterados e que o vínculo `auditor` permanece ativo.
7. Recarregar a interface (ou reiniciar o Vite) e confirmar a barra de condomínio e o seletor com o nome correto.
8. Confirmar que Local e PROD não foram alterados e que o Git segue sem commit/push/deploy.

---

## 6. Classificação

**CONCLUÍDA — causa confirmada.** O nome incorreto tem origem exclusiva no valor da coluna `nome` do registro canônico do DEV, inserido pelo seed sintético versionado. UUID, vínculo, papel, RLS, views e frontend estão corretos. A correção é uma única atualização de coluna, proposta mas **não executada**.

**PARE — aguardando autorização explícita para a escrita. Nenhuma alteração foi feita em DEV, Local ou PROD.**

---

# EXECUÇÃO AUTORIZADA — 29/11/2026

## 7. Resultado da execução

**Project Ref confirmado:** `hjaknwsxarykuvjftbte` (`anperez_testes`, `ACTIVE_HEALTHY`, `us-east-1`) antes da pré-verificação, antes do UPDATE e após as validações. Nenhuma operação foi direcionada a PROD.

### Pré-verificação
| Campo | Valor anterior |
|---|---|
| UUID | `11111111-1111-1111-1111-111111111111` |
| Nome | `Condominio Residencial Exemplo` |
| Ativo | `true` |
| Cidade/UF | `Santo Andre` / `SP` |
| `atualizado_em` | `2026-11-27 20:13:33.765116+00` |
| Quantidade de registros com o UUID | 1 |
| Quantidade com UUID + nome exato | 1 |

Todas as condições foram satisfeitas; a execução prosseguiu.

### UPDATE executado
Exatamente o SQL autorizado:

```sql
UPDATE public.condominios
SET nome = 'Residencial Quinta da Niágara'
WHERE id = '11111111-1111-1111-1111-111111111111'
  AND nome = 'Condominio Residencial Exemplo';
```

**Linhas atualizadas: 1.** Nenhum comando alternativo foi executado e nenhuma compensação foi tentada.

### Validações posteriores
| Verificação | Resultado |
|---|---|
| UUID inalterado | aprovado — `11111111-1111-1111-1111-111111111111` |
| Nome | aprovado — `Residencial Quinta da Niágara` |
| Condomínio ativo | aprovado — `true` |
| OUTRAS colunas | inalteradas — `Santo Andre/SP`, `atualizado_em` mantido |
| Usuário/vínculo | aprovado — `andre.270378@gmail.com`, `auditor`, `ativo=true`, mesmo UUID |
| Policy `condominios_leitura` | inalterada — `fn_acessa_condominio(id)` |
| Condomínios A/B/C | aprovado — presentes, com nomes e UUIDs originais |
| `Condominio Residencial de Testes B` | preservado |
| Quantidade de registros com o UUID | 1 |

**Ressalva de validação:** a primeira consulta a `v_meus_condominios` foi feita sem JWT de sessão e retornou zero linhas — comportamento correto da view, que filtra por `fn_condominios_do_usuario()`. Isso não indica defeito nos dados; a validação com sessão autenticada está sendo executada separadamente via `scripts/e655_verificar_sessao.ps1` e seu resultado será registrado neste relatório. Os demais itens da bateria foram aprovados.

## 8. Ambientes e repositório

Local, PROD, migrations, `seed.sql` e políticas não foram alterados. Nenhuma credencial ou segredo é registrado. Git: branch `main`, HEAD `3e3b5fe`, sem commit, push, deploy, merge ou sincronização; alterações preexistentes preservadas. Evidências: `scripts/e655_precheck.py`, `scripts/e655_update.py`, `scripts/e655_post.py`, `scripts/e655_executar.ps1`, `scripts/e655_verificar_sessao.ps1` e `docs/diario-de-bordo/2026-11-29.md`.

**Classificação final da execução: APROVADA COM RESSALVA** (validação de `v_meus_condominios` com sessão autenticada pendente de registro). Nenhuma promoção para produção foi realizada.
