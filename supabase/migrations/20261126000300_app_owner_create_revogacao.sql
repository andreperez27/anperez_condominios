-- ============================================================================
-- MIGRATION — MC-01b: REVOGACAO DO CREATE TEMPORARIO DE app_owner
-- ============================================================================
-- FINALIDADE:
--   encerrar o preparo feito por 20261124000500 e devolver app_owner ao
--   estado de menor privilegio (sem CREATE em public).
--
-- CONTEXTO:
--   As migrations 20261125000100 e 20261126000200 trocam o owner da view
--   v_lancamentos_com_documentos para app_owner. O PostgreSQL exige CREATE
--   no schema para essa operacao. O privilegio foi concedido apenas durante
--   a janela entre 20261124000500 e esta migration.
--
-- SEGURANCA:
--   - revoga somente de app_owner no schema public;
--   - verifica explicitamente que o privilegio nao permaneceu;
--   - nao altera privilegios de authenticated, anon, public ou de tabelas.
--
-- IDEMPOTENTE: revoke e repetivel; a verificacao e somente leitura.
-- ============================================================================

revoke create on schema public from app_owner;

do $verificacao$
begin
    if has_schema_privilege('app_owner', 'public', 'CREATE') then
        raise exception 'app_owner ainda possui CREATE em public apos a revogacao'
            using errcode = '42501';
    end if;
end;
$verificacao$;
