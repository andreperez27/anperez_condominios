# =============================================================================
# E6.7.2-B2 - EXECUCAO DOS 24 TESTES FUNCIONAIS NO SUPABASE DEV
# -----------------------------------------------------------------------------
# A senha do Postgres do DEV e lida do terminal com Read-Host -AsSecureString,
# fica apenas em memoria, e e passada aos processos filhos por variavel de
# ambiente. Nao e gravada em arquivo, nao aparece em log e e limpa no finally.
# O Project Ref e confirmado antes de qualquer conexao. PROD nunca e usado.
# =============================================================================

$ErrorActionPreference = 'Stop'
$RefDev = 'hjaknwsxarykuvjftbte'
$RefProd = 'aejuoiwxzzsxmhhizwau'
$Raiz = Split-Path -Parent $PSScriptRoot
$Evidencias = Join-Path $Raiz 'dados_trabalho\e672_b2'
New-Item -ItemType Directory -Force -Path $Evidencias | Out-Null
$Log = Join-Path $Evidencias 'testes_dev.log'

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

    Write-Host "`nExecutando 24 cenarios no DEV. Log: $Log`n"
    & python -m pytest 'scripts/importador/tests/test_b2_promocao_staging.py' -v *>&1 |
        Tee-Object -FilePath $Log
    $codigo = $LASTEXITCODE

    $texto = Get-Content $Log -Raw
    $passou = ([regex]::Matches($texto, ' PASSED ')).Count
    $falhou = ([regex]::Matches($texto, ' FAILED ')).Count
    $pulou = ([regex]::Matches($texto, ' SKIPPED ')).Count
    Write-Host "`nRESUMO: passed=$passou failed=$falhou skipped=$pulou"

    # Verificacao de residuos sinteticos (somente leitura) com a mesma conexao.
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
    Write-Host 'EXECUCAO CONCLUIDA: 24/24 aprovados, sem skips.'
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
    [GC]::Collect()
}
