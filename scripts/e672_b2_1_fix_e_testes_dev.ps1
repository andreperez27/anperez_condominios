# =============================================================================
# E6.7.2-B2.1 - APLICACAO DA CORRECAO NO DEV E EXECUCAO DOS 24 TESTES
# -----------------------------------------------------------------------------
# A senha do Postgres do DEV e lida do terminal com Read-Host -AsSecureString,
# fica apenas em memoria, e e passada aos processos filhos por variavel de
# ambiente. Nao e gravada em arquivo, nao aparece em log e e limpa no finally.
# O Project Ref e confirmado antes de qualquer conexao. PROD nunca e usado.
#
# 1. Aplica a migration 20261130000800_fix_promocao_decisoes_cast.sql, se ainda
#    nao estiver no ledger do DEV.
# 2. Confere o md5 da funcao (esperado: d6375cdf8062776ecc8b1802a1dc5559).
# 3. Executa os 24 cenarios de scripts/importador/tests/test_b2_promocao_staging.py.
# 4. Verifica residuos sinteticos (somente leitura).
# =============================================================================

$ErrorActionPreference = 'Stop'
$RefDev = 'hjaknwsxarykuvjftbte'
$RefProd = 'aejuoiwxzzsxmhhizwau'
$Raiz = Split-Path -Parent $PSScriptRoot
$Evidencias = Join-Path $Raiz 'dados_trabalho\e672_b2'
New-Item -ItemType Directory -Force -Path $Evidencias | Out-Null
$Log = Join-Path $Evidencias 'fix_e_testes_dev_b2_1.log'
$Versao = '20261130000800'
$Md5Esperado = 'd6375cdf8062776ecc8b1802a1dc5559'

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
    $env:B2_TEST_DB_TIMEOUT = '15'
    $env:B2_TEST_DB_REMOTO = '1'

    Write-Host "`nAplicando a migration $Versao no DEV (se necessario)...`n"
    $aplicacao = @'
import os, psycopg2
from pathlib import Path

cfg = {"host": os.environ["B2_TEST_DB_HOST"], "port": int(os.environ["B2_TEST_DB_PORT"]),
       "user": os.environ["B2_TEST_DB_USER"], "password": os.environ["PGPASSWORD"],
       "dbname": os.environ["B2_TEST_DB_NAME"], "connect_timeout": 15}
versao = os.environ["B2_FIX_VERSAO"]
nome = os.environ["B2_FIX_NOME"]
arquivo = Path(os.environ["B2_FIX_ARQUIVO"])
# Ler bytes e decodificar preserva CRLF e UTF-8. read_text() converte CRLF em
# LF e mudaria o md5 de pg_get_functiondef em relacao ao Local.
sql = arquivo.read_bytes().decode("utf-8")

c = psycopg2.connect(**cfg)
c.autocommit = False
cur = c.cursor()
cur.execute("select version from supabase_migrations.schema_migrations where version=%s", (versao,))
if cur.fetchone():
    c.rollback()
    print("MIGRATION_JA_APLICADA", versao)
else:
    cur.execute(sql)
    cur.execute(
        "insert into supabase_migrations.schema_migrations (version, name, statements)"
        " values (%s, %s, array[]::text[]) on conflict (version) do nothing",
        (versao, nome),
    )
    c.commit()
    print("MIGRATION_APLICADA", versao)
cur.execute("select md5(pg_get_functiondef('public.fn_promover_processamento_staging(uuid,jsonb)'::regprocedure))")
print("MD5_FUNCAO", cur.fetchone()[0])
c.rollback()
c.close()
'@
    $env:B2_FIX_VERSAO = $Versao
    $env:B2_FIX_NOME = 'fix_promocao_decisoes_cast'
    $env:B2_FIX_ARQUIVO = (Join-Path $Raiz "supabase\migrations\${Versao}_fix_promocao_decisoes_cast.sql")
    $aplicacao | python -
    if ($LASTEXITCODE -ne 0) { throw 'Falha ao aplicar a migration no DEV.' }

    $checagemMd5 = @'
import os, psycopg2
cfg = {"host": os.environ["B2_TEST_DB_HOST"], "port": int(os.environ["B2_TEST_DB_PORT"]),
       "user": os.environ["B2_TEST_DB_USER"], "password": os.environ["PGPASSWORD"],
       "dbname": os.environ["B2_TEST_DB_NAME"], "connect_timeout": 15}
c = psycopg2.connect(**cfg)
cur = c.cursor()
cur.execute("select md5(pg_get_functiondef('public.fn_promover_processamento_staging(uuid,jsonb)'::regprocedure))")
print(cur.fetchone()[0])
c.rollback(); c.close()
'@
    $md5Dev = ($checagemMd5 | python - | Out-String).Trim()
    Write-Host "MD5 no DEV: $md5Dev (esperado: $Md5Esperado)"
    if ($md5Dev -ne $Md5Esperado) { throw 'MD5 da funcao no DEV difere do Local - operacao abortada.' }

    Write-Host "`nExecutando 24 cenarios no DEV. Log: $Log`n"
    & python -m pytest 'scripts/importador/tests/test_b2_promocao_staging.py' -v *>&1 |
        Tee-Object -FilePath $Log
    $codigo = $LASTEXITCODE

    $texto = Get-Content $Log -Raw
    $passou = ([regex]::Matches($texto, ' PASSED ')).Count
    $falhou = ([regex]::Matches($texto, ' FAILED ')).Count
    $pulou = ([regex]::Matches($texto, ' SKIPPED ')).Count
    Write-Host "`nRESUMO: passed=$passou failed=$falhou skipped=$pulou"

    $checagem = @'
import os, psycopg2
cfg = {"host": os.environ["B2_TEST_DB_HOST"], "port": int(os.environ["B2_TEST_DB_PORT"]),
       "user": os.environ["B2_TEST_DB_USER"], "password": os.environ["PGPASSWORD"],
       "dbname": os.environ["B2_TEST_DB_NAME"], "connect_timeout": 15}
c = psycopg2.connect(**cfg)
cur = c.cursor()
cur.execute("select count(*) from public.condominios where nome in ('COND B2','COND B2 B','COND ISO')")
conds = cur.fetchone()[0]
cur.execute("select count(*) from public.perfis where email like 'b2-%@example.invalid' or email in ('b2b@example.invalid','leitor@example.invalid','iso@example.invalid')")
perfis = cur.fetchone()[0]
cur.execute("select count(*) from public.promocao_execucoes")
execs = cur.fetchone()[0]
cur.execute("select count(*) from public.processamento_decisoes")
decis = cur.fetchone()[0]
cur.execute("select count(*) from public.staging_lancamentos")
stag = cur.fetchone()[0]
c.rollback(); c.close()
print("RESIDUOS condominios=%d perfis=%d execucoes=%d decisoes=%d staging=%d" % (conds, perfis, execs, decis, stag))
'@
    $checagem | python -
    $codigoChecagem = $LASTEXITCODE

    if ($codigo -ne 0 -or $falhou -gt 0 -or $pulou -gt 0 -or $codigoChecagem -ne 0) {
        throw "Execucao NAO aprovada (exit=$codigo failed=$falhou skipped=$pulou checagem=$codigoChecagem)."
    }
    Write-Host 'EXECUCAO CONCLUIDA: 24/24 aprovados, sem skips, funcao alinhada ao Local.'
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
    Remove-Item Env:B2_TEST_DB_TIMEOUT -ErrorAction SilentlyContinue
    Remove-Item Env:B2_TEST_DB_REMOTO -ErrorAction SilentlyContinue
    Remove-Item Env:B2_FIX_VERSAO -ErrorAction SilentlyContinue
    Remove-Item Env:B2_FIX_NOME -ErrorAction SilentlyContinue
    Remove-Item Env:B2_FIX_ARQUIVO -ErrorAction SilentlyContinue
    [GC]::Collect()
}
