# =============================================================================
# E6.7.2-B2.1 - CONFERENCIA SOMENTE LEITURA DOS 5 STAGINGS PREEXISTENTES NO DEV
# -----------------------------------------------------------------------------
# Nao escreve nada: a sessao psycopg2 e aberta em modo read-only e termina com
# rollback. A senha e lida com Read-Host -AsSecureString, fica so em memoria e
# e limpa no finally. O Project Ref e confirmado antes da conexao. PROD nunca e
# usado. Nenhum registro e excluido, alterado ou aprovado.
# =============================================================================

$ErrorActionPreference = 'Stop'
$RefDev = 'hjaknwsxarykuvjftbte'
$RefProd = 'aejuoiwxzzsxmhhizwau'
$Raiz = Split-Path -Parent $PSScriptRoot
$Evidencias = Join-Path $Raiz 'dados_trabalho\e672_b2'
New-Item -ItemType Directory -Force -Path $Evidencias | Out-Null
$Log = Join-Path $Evidencias 'conferencia_staging_dev_b2_1.log'

function Confirmar-Ref {
    $json = (& supabase projects list -o json | Out-String)
    if ($LASTEXITCODE -ne 0) { throw 'Falha ao consultar projetos do Supabase.' }
    $projetos = $json | ConvertFrom-Json
    if ($projetos -is [array]) { $alvo = @($projetos) | Where-Object { $_.ref -eq $RefDev } | Select-Object -First 1 }
    else { $alvo = @($projetos.projects) | Where-Object { $_.ref -eq $RefDev } | Select-Object -First 1 }
    if (-not $alvo) { throw "Project Ref $RefDev nao encontrado - operacao abortada." }
    if ($alvo.ref -eq $RefProd) { throw 'PROJECT REF DE PRODUCAO - operacao proibida.' }
    Write-Host "PROJECT REF CONFIRMADO: $($alvo.ref) | $($alvo.name) | $($alvo.region) | $($alvo.status)"
}

$senha = $null
try {
    Set-Location $Raiz
    Confirmar-Ref

    $segura = Read-Host -AsSecureString 'Senha do Postgres do DEV (nao sera exibida nem gravada)'
    $ponteiro = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($segura)
    try { $senha = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ponteiro) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ponteiro); $segura.Dispose() }
    if ([string]::IsNullOrEmpty($senha)) { throw 'Senha vazia - execucao cancelada.' }

    $env:PGPASSWORD = $senha
    $env:B2_TEST_DB_HOST = 'db.hjaknwsxarykuvjftbte.supabase.co'
    $env:B2_TEST_DB_PORT = '5432'
    $env:B2_TEST_DB_USER = 'postgres'
    $env:B2_TEST_DB_NAME = 'postgres'

    Write-Host "`nConsultando o DEV em modo somente leitura. Log: $Log`n"
    $consulta = @'
import json, os
import psycopg2

cfg = {"host": os.environ["B2_TEST_DB_HOST"], "port": int(os.environ["B2_TEST_DB_PORT"]),
       "user": os.environ["B2_TEST_DB_USER"], "password": os.environ["PGPASSWORD"],
       "dbname": os.environ["B2_TEST_DB_NAME"], "connect_timeout": 15}
c = psycopg2.connect(**cfg)
c.set_session(readonly=True, autocommit=False)
cur = c.cursor()

def linhas(sql):
    cur.execute(sql)
    return [dict(zip([d[0] for d in cur.description], r)) for r in cur.fetchall()]

saida = {}
saida["funcao"] = linhas("""
    select md5(pg_get_functiondef('public.fn_promover_processamento_staging(uuid,jsonb)'::regprocedure)) as md5,
           (select count(*) from supabase_migrations.schema_migrations
             where version='20261130000800') as ledger_000800
""")[0]

saida["staging"] = linhas("""
    select id::text as id, condominio_id::text as condominio_id,
           processamento_id::text as processamento_id,
           processamento_item_id::text as processamento_item_id,
           importacao_id::text as importacao_id, fonte_id::text as fonte_id,
           competencia_ano, competencia_mes, linha_origem, numero_ocorrencia,
           valor::text as valor, tipo_movimento::text as tipo_movimento,
           chave_natural, classificacao_origem, status::text as status,
           criado_em::text as criado_em, aprovado_em::text as aprovado_em,
           aprovado_por::text as aprovado_por,
           dados_origem::text as dados_origem, texto_origem
      from public.staging_lancamentos
     order by criado_em, id
""")

saida["por_condominio"] = linhas("""
    select condominio_id::text as condominio_id, count(*)::text as total
      from public.staging_lancamentos group by condominio_id order by condominio_id
""")

saida["contagens"] = linhas("""
    select 'condominios_sinteticos' as item, count(*)::text as total
      from public.condominios where nome in ('COND B2','COND B2 B','COND ISO')
    union all select 'perfis_sinteticos', count(*)::text
      from public.perfis where email like 'b2-%@example.invalid'
         or email in ('b2b@example.invalid','leitor@example.invalid','iso@example.invalid')
    union all select 'staging_total', count(*)::text from public.staging_lancamentos
    union all select 'staging_processamento_id_nulo', count(*)::text
      from public.staging_lancamentos where processamento_id is null
    union all select 'staging_criado_em_30_11', count(*)::text
      from public.staging_lancamentos where criado_em >= '2026-11-30'
    union all select 'staging_criado_apos_27_11', count(*)::text
      from public.staging_lancamentos where criado_em >= '2026-11-28'
    union all select 'promocao_execucoes', count(*)::text from public.promocao_execucoes
    union all select 'processamento_decisoes', count(*)::text from public.processamento_decisoes
    union all select 'lancamentos', count(*)::text from public.lancamentos
    union all select 'processamento_documentos', count(*)::text from public.processamento_documentos
    union all select 'processamento_itens', count(*)::text from public.processamento_itens
    union all select 'pendencias', count(*)::text from public.pendencias
""")

print(json.dumps(saida, indent=2, ensure_ascii=False))
c.rollback()
c.close()
'@
    $consulta | python - *>&1 | Tee-Object -FilePath $Log
    if ($LASTEXITCODE -ne 0) { throw 'Falha na consulta somente leitura ao DEV.' }
    Write-Host "`nCONFERENCIA CONCLUIDA (nenhuma escrita)."
}
catch {
    Write-Error $_.Exception.Message
    exit 1
}
finally {
    if ($senha) { $senha = $null }
    Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
    Remove-Item Env:B2_TEST_DB_HOST -ErrorAction SilentlyContinue
    Remove-Item Env:B2_TEST_DB_PORT -ErrorAction SilentlyContinue
    Remove-Item Env:B2_TEST_DB_USER -ErrorAction SilentlyContinue
    Remove-Item Env:B2_TEST_DB_NAME -ErrorAction SilentlyContinue
    [GC]::Collect()
}
