# ============================================================================
# RODA O BOOTSTRAP DE TESTE NO BANCO LOCAL
# ----------------------------------------------------------------------------
# O bootstrap (`supabase/bootstrap_teste.sql`) NAO e migration: e um passo
# manual do ambiente LOCAL. Este script e' so um atalho que:
#   1. copia o arquivo .sql para dentro do container (bytes integros);
#   2. roda o psql com os parametros (`-v`), que NUNCA ficam no arquivo.
#
# Uso:
#   pwsh -File supabase\bootstrap\rodar_bootstrap_teste.ps1 `
#       -EmailUsuario1 <email> -PapelUsuario1 <papel> `
#       -EmailUsuario2 <email> -PapelUsuario2 <papel>
#
# Requisitos: o Supabase local de pe (`iniciar-local.bat`) e o banco local
# com as migrations + seed aplicados (`supabase db reset`).
# ============================================================================

param(
    [Parameter(Mandatory = $true)]
    [string] $EmailUsuario1,

    [Parameter(Mandatory = $true)]
    [string] $PapelUsuario1,

    [Parameter(Mandatory = $true)]
    [string] $EmailUsuario2,

    [Parameter(Mandatory = $true)]
    [string] $PapelUsuario2,

    [string] $Container = $(if ($env:SUPABASE_DB_CONTAINER) { $env:SUPABASE_DB_CONTAINER } else { 'supabase_db_anperez_condominios' })
)

$ErrorActionPreference = 'Stop'

$Raiz = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
Set-Location $Raiz

$Arquivo = Join-Path $Raiz 'supabase\bootstrap_teste.sql'

if (-not (Test-Path $Arquivo)) {
    throw "bootstrap de teste nao encontrado: $Arquivo"
}

foreach ($par in @(
        @{ Nome = 'EmailUsuario1'; Valor = $EmailUsuario1 },
        @{ Nome = 'PapelUsuario1'; Valor = $PapelUsuario1 },
        @{ Nome = 'EmailUsuario2'; Valor = $EmailUsuario2 },
        @{ Nome = 'PapelUsuario2'; Valor = $PapelUsuario2 })) {
    if ([string]::IsNullOrWhiteSpace($par.Valor)) {
        throw "parametro obrigatorio vazio: $($par.Nome)"
    }
}

# O container precisa estar de pe.
$containers = docker ps --format '{{.Names}}' 2>&1
if ($containers -notcontains $Container) {
    throw "container do banco local nao esta de pe: $Container (rode iniciar-local.bat)"
}

Write-Host ''
Write-Host '== bootstrap de teste (ambiente LOCAL) ==' -ForegroundColor Cyan
Write-Host "   container : $Container"
Write-Host "   arquivo   : supabase\bootstrap_teste.sql"
Write-Host ''

# 1) copia o SQL para dentro do container (bytes integros: sem passar pelo
#    pipe do PowerShell, que quebraria o UTF-8 dos acentos).
docker cp $Arquivo "${Container}:/tmp/bootstrap_teste.sql" | Out-Null
if ($LASTEXITCODE -ne 0) {
    throw 'falha ao copiar o bootstrap para o container'
}

# 2) roda o psql com os parametros.
#
# O `NOTICE` do psql (por exemplo "usuario ainda nao existe em auth.users")
# vai para o STDERR. Com `$ErrorActionPreference = 'Stop'`, o PowerShell
# transforma isso em ErrorRecord e ABORTA o script mesmo com o psql tendo
# saido com 0. Por isso o erro e' desligado aqui e o codigo de saida do psql
# e' que decide.
$ErrorActionPreference = 'Continue'

$saida = docker exec $Container psql -U postgres -d postgres `
    -v ON_ERROR_STOP=1 `
    -v "email_usuario_1=$EmailUsuario1" `
    -v "papel_usuario_1=$PapelUsuario1" `
    -v "email_usuario_2=$EmailUsuario2" `
    -v "papel_usuario_2=$PapelUsuario2" `
    -f /tmp/bootstrap_teste.sql 2>&1 |
    ForEach-Object { $_.ToString() }

$codigo = $LASTEXITCODE
$ErrorActionPreference = 'Stop'

$saida | ForEach-Object { Write-Host $_ }
Write-Host ''

if ($codigo -ne 0) {
    throw "bootstrap de teste falhou (exit $codigo)"
}

Write-Host 'OK: bootstrap de teste aplicado.' -ForegroundColor Green
