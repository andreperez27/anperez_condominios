-- ============================================================================
-- MIGRATION — FASE 0 (ETAPA F2): ENVIO PELA WEB — COLUNAS E TRAVAS
-- ============================================================================
-- O envio pela web grava em `fontes_importacao` o que a cobertura (a view
-- `v_documentos_competencia`) precisa para mostrar o documento como
-- recebido. O fluxo tradicional (importador com pasta de origem) nao usa
-- nada disto — as colunas novas ficam NULL nele (exceto `versao`, que e'
-- NOT NULL com default 1).
--
-- CAMPOS NOVOS em public.fontes_importacao:
--   tipo_envio      : o `tipo` do catalogo (`config_documentos_esperados`)
--                     para o qual o arquivo foi enviado. RELACAO com o
--                     CATALOGO (FK composta com o condominio): so pode ser
--                     um tipo ativo e existente do proprio condominio —
--                     nao e' texto livre. NULL no fluxo tradicional.
--   caminho_storage : o caminho completo no bucket `documentos`
--                     ({condominio}/{AAAA-MM}/{tipo}/{sha256}.{ext}).
--                     NULL no fluxo tradicional.
--   versao          : 1 para o primeiro envio do (comp e) campo; 2, 3...
--                     quando o reenvio com OUTRO arquivo foi confirmado
--                     pelo usuario. Informativa (a confirmacao acontece no
--                     front antes do envio).
--
-- CAMPO NOVO em public.config_documentos_esperados:
--   extensoes_aceitas : as extensoes por tipo (balancete: {pdf}; extrato:
--                     {xls,xlsx}); o front usa para filtrar o seletor e a RPC
--                     valida no registro. Os VALORES ficam no seed.sql (dado
--                     de CONFIGURACAO, nunca aqui).
--
-- TRAVA DE DEDUPLICACAO (ajuste 3 do usuario):
--   o mesmo arquivo (mesmo condominio, mesmo hash) NUNCA e registrado duas
--   vezes pelo envio da web — independente do layout provisorio. O indice
--   unico parcial `fontes_hash_unico_envio` garante no BANCO o que a RPC
--   tambem confere: dedup por (condominio, hash), nao por layout.
--   (O `unique (condominio_id, hash_sha256, layout)` existente permanece
--   para o fluxo tradicional, que distingue os layouts.)
-- ============================================================================

alter table public.fontes_importacao
    add column if not exists tipo_envio      text,
    add column if not exists caminho_storage text,
    add column if not exists versao          integer not null default 1;

-- O tipo de envio e' um TIPO DO CATALOGO do proprio condominio: a FK
-- composta amarra as DUAS colunas.
alter table public.fontes_importacao
    drop constraint if exists fontes_tipo_envio_fk;
alter table public.fontes_importacao
    add constraint fontes_tipo_envio_fk
    foreign key (condominio_id, tipo_envio)
    references public.config_documentos_esperados (condominio_id, tipo)
    on update cascade;

-- Dedup por (condominio, hash) para envios da web — layout fora da chave.
create unique index if not exists fontes_hash_unico_envio
    on public.fontes_importacao (condominio_id, hash_sha256)
    where tipo_envio is not null;

-- As extensoes aceitas por tipo (definidas no seed.sql).
alter table public.config_documentos_esperados
    add column if not exists extensoes_aceitas text[] not null default '{}';

comment on column public.fontes_importacao.tipo_envio is
    'O tipo (config_documentos_esperados) para o qual o arquivo foi enviado pela web; NULL no fluxo tradicional. FK para o catalogo do proprio condominio.';
comment on column public.fontes_importacao.caminho_storage is
    'Caminho completo no bucket documentos ({condominio}/{AAAA-MM}/{tipo}/{sha256}.{ext}); NULL no fluxo tradicional.';
comment on column public.fontes_importacao.versao is
    '1 = primeiro envio do campo/competencia; 2,3... = reenvio com OUTRO arquivo confirmado pelo usuario (a confirmacao e no front). Informativa.';
comment on column public.config_documentos_esperados.extensoes_aceitas is
    'Extensoes aceitas para este tipo (ex.: {pdf}); usadas pelo front (seletor de arquivo) e validadas pela RPC no registro.';
