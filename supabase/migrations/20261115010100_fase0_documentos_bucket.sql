-- ============================================================================
-- MIGRATION — FASE 0 (ETAPA F2): BUCKET `documentos` E POLICIES DE STORAGE
-- ============================================================================
-- O ENVIADOR WEB (botao "Enviar documentos") grava os documentos do mes no
-- bucket privado `documentos`. NADA e entregue a API publica: o bucket e'
-- privado e o acesso e controlado por policy.
--
-- CAMINHO: {condominio}/{AAAA-MM}/{tipo}/{sha256}.{extensao}
--   O nome do objeto e' o HASH do conteudo — o nome original do arquivo fica
--   em `fontes_importacao.nome_arquivo`. Um mesmo arquivo reenviado para o
--   mesmo condomínio/mês/tipo e o MESMO objeto (o front trata "ja existe"
--   como sucesso; a policy de escrita nao autoriza sobrescrita).
--
-- QUEM PODE O QUE:
--   select : apenas o AUDITOR do proprio condominio (o front usa a policy
--            para criar URL ASSINADA de curta duracao; leitura pela API
--            publica NAO passa pela policy nem retorna o objeto);
--   insert : apenas o AUDITOR do proprio condominio;
--   update : NADA (versao 2 = objeto NOVO com o novo hash, nunca
--            sobrescrita);
--   delete : NADA (o arquivo recusado fica no bucket para correcao);
--   leitor : NADA (nem le, nem grava).
--
-- REGRA DE OURO: bucket privado + politicas por PATH PREFIX = condomínio do
-- usuário; a policy do select existe SO para o auditor (a URL assinada e'
-- criada por um sujeito que passa nela).
-- ============================================================================

-- ----------------------------------------------------------------------------
-- BUCKET — privado, 20 MB, apenas os formatos dos 4 documentos
-- ----------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
    'documentos',
    'documentos',
    false,                        -- NUNCA publico
    20971520,                     -- 20 MB
    array[
        'application/pdf',                                                          -- balancete, despesas locais, extrato de investimento (PDF)
        'application/vnd.ms-excel',                                                 -- extrato .xls / CSV que o sistema identifica como excel
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',        -- extrato .xlsx
        'text/csv',                                                                 -- extrato de investimento (CSV)
        'application/csv'                                                           -- idem, variante comum de navegadores
    ]
)
on conflict (id) do update
    set public = false,
        file_size_limit = excluded.file_size_limit,
        allowed_mime_types = excluded.allowed_mime_types;

-- ----------------------------------------------------------------------------
-- POLICY DE LEITURA — so o auditor do proprio condominio
-- ----------------------------------------------------------------------------
drop policy if exists documentos_leitura on storage.objects;
create policy documentos_leitura on storage.objects
    for select to authenticated
    using (
        bucket_id = 'documentos'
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

-- ----------------------------------------------------------------------------
-- POLICY DE ESCRITA — so o auditor do proprio condominio
-- ----------------------------------------------------------------------------
-- Sem UPDATE nem DELETE: cada arquivo e' um objeto NOVO (o caminho e'
-- deterministico pelo hash — nunca sobrescreve). Quem precise corrigir o
-- arquivo envia OUTRO (novo hash, nova versao) ou o importador recusa
-- registrando o motivo.
-- ----------------------------------------------------------------------------
drop policy if exists documentos_escrita on storage.objects;
create policy documentos_escrita on storage.objects
    for insert to authenticated
    with check (
        bucket_id = 'documentos'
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
