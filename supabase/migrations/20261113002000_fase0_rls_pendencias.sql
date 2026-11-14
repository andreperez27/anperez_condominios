-- ============================================================================
-- MIGRATION 020 — FASE 1: RLS DE `pendencias`
-- ============================================================================
-- ACHADO A1 (auditoria de 13/11/2026): `pendencias` era a ÚNICA das 36
-- tabelas do schema public com `relrowsecurity = false`.
--
-- A causa está na migration 01000, linha 236: o comando
-- `alter table public.pendencias enable row level security;` ficou COLADO ao
-- comentário imediatamente acima (`-- ------...`), e virou texto. O `force
-- row level security` da linha seguinte aplicou-se, mas sem o `enable` o RLS
-- nunca é ativado — e as 2 policies da tabela (leitura e escrita) ficam
-- INERTES.
--
-- IMPACTO HOJE: nenhum papel tem GRANT de SELECT/INSERT/UPDATE/DELETE em
-- `pendencias` (o teste de drift T41 confere isso), então nenhuma leitura
-- indevida é observável hoje. O risco é de FRENTE: um `GRANT` acidental
-- (ou uma policy nova) passaria a expor a fila de pendências de TODOS os
-- condomínios — título, descrição e ligações com unidade e lançamento —
-- sem nenhum filtro por papel.
--
-- O que esta migration faz: ativar o RLS (o FORCE já está ligado).
-- O comportamento observável não muda (não há GRANT); o que muda é que a
-- policy passa a valer de fato.
--
-- A escrita por RPC não é afetada: `fn_registrar_pendencia` é SECURITY
-- DEFINER com owner = `app_owner` (BYPASSRLS) e grava dentro da própria
-- função — a policy se aplica ao papel invocante, não ao dono da função.
--
-- Documento de referência: docs/AUDITORIA_TECNICA_ANPEREZ_CONDOMINIOS.md (A1)
-- Idempotente: `enable row level security` é repetível.
-- ============================================================================

alter table public.pendencias enable row level security;

comment on table public.pendencias is
    'Fila de achados e pendencias - o nucleo da auditoria. Toda ligacao e '
    'opcional: a pendencia pode ser de uma competencia sem fonte, de um '
    'codigo de conta sem rubrica, de um anexo ilegivel etc. '
    'RLS ativo: leitura por papel nominal (auditor/sindico/conselho) dentro '
    'do condominio; escrita so pelo auditor. O acesso pela interface usa a '
    'RPC de listagem (fase do frontend).';
