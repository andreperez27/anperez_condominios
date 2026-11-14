-- ============================================================================
-- MIGRATION 022 — FASE 1: POLICY DE UPDATE DOS ANEXOS
-- ============================================================================
-- ACHADO A2 (auditoria de 13/11/2026): a policy `anexos_atualizacao` do
-- bucket `anexos` (schema `storage`) exigia apenas que o primeiro segmento
-- do caminho fosse um condominio do usuario — sem exigir PAPEL.
--
-- COMO O `USING` SEM `WITH CHECK` SE COMPORTA
-- --------------------------------------------
-- No PostgreSQL, uma policy de UPDATE sem `WITH CHECK` usa a propria
-- expressao do `USING` como `WITH CHECK` (a linha nova tambem precisa
-- satisfaze-la). Logo:
--
--   • mover um objeto para o path de OUTRO condominio -> BLOQUEADO
--     (o novo path nao esta entre os condominios do usuario);
--   • mover um objeto dentro do MESMO condominio -> permitido.
--
-- Ou seja: o cruzamento entre condominios NAO e possivel (o defeito
-- relatado na auditoria como "mover para outro condominio" foi um falso
-- positivo de understanding). O defeito real e outro:
--
--   1. INTEGRIDADE DE EVIDENCIA — o leitor (e o sindico/conselho, que
--      tambem nao tem papel nominal exigido aqui) podem SOBRESCREVER qualquer
--      objeto do bucket do proprio condominio, inclusive comprovantes que
--      NAO podem ler (a `fn_anexo_acessivel` so e consultada na `SELECT`);
--   2. INCOERENCIA DE REGRAS — `INSERT` e `DELETE` exigem auditor; `UPDATE`
--      nao exigia papel nenhum;
--   3. SEM RASTRO — nao ha trigger de log (achado A3, fora do escopo desta
--      fase), entao a sobrescrita nao deixa registro.
--
-- O QUE MUDA: `UPDATE` passa a exigir papel nominal (auditor), espelhando
-- `anexos_escrita` (INSERT) e `anexos_remocao` (DELETE).
--
-- O `WITH CHECK` e escrito EXPLICITO (redundante, porque o PostgreSQL ja
-- aplicaria o `USING` implicitamente): deixa o comportamento no codigo, e
-- nao dependendo de um detalhe do motor.
--
-- O QUE NAO MUDA: `SELECT` (leitura) continua regida por `fn_anexo_acessivel`
-- (papel nominal OU anexo individualmente liberado) — a liberacao
-- individual permanece sendo do auditor; e o bucket continua privado.
--
-- Documento de referencia: docs/AUDITORIA_TECNICA_ANPEREZ_CONDOMINIOS.md (A2)
-- Idempotente: `drop policy if exists` + `create policy`.
-- ============================================================================

drop policy if exists anexos_atualizacao on storage.objects;

create policy anexos_atualizacao on storage.objects
    for update to authenticated
    using (
        bucket_id = 'anexos'
        and (storage.foldername(name))[1]
            in (select condominio_id::text from public.fn_condominios_do_usuario())
        and exists (
            select 1
            from public.fn_papeis_do_usuario(
                ((storage.foldername(name))[1])::uuid
            ) p
            where p = 'auditor'
        )
    )
    with check (
        bucket_id = 'anexos'
        and (storage.foldername(name))[1]
            in (select condominio_id::text from public.fn_condominios_do_usuario())
        and exists (
            select 1
            from public.fn_papeis_do_usuario(
                ((storage.foldername(name))[1])::uuid
            ) p
            where p = 'auditor'
        )
    );

comment on policy anexos_atualizacao on storage.objects is
    'Substituicao de comprovante: exige papel de auditor no condominio do '
    'path (como INSERT e DELETE). O WITH CHECK e explicito: sem ele o '
    'Postgres usaria o USING implicitamente — o que ja bloqueia mover o '
    'objeto para o path de outro condominio. Mantido explicito para que a '
    'regra nao dependa de um detalhe do motor.';
