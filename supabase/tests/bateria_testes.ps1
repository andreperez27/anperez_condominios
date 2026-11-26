#!/usr/bin/env pwsh
# ============================================================================
# BATERIA PG TAP — SOMENTE NO AMBIENTE DE TESTES
# ============================================================================
# Nunca rode `supabase test db` na raiz do repositorio: isso usaria o banco de
# trabalho. Este wrapper aponta obrigatoriamente para o projeto anperez_testes.
# Uso: pwsh -File supabase\tests\bateria_testes.ps1
# ============================================================================

$ErrorActionPreference = 'Stop'

$ProjetoTestes = if ($env:SUPABASE_TESTES_WORKDIR) {
    $env:SUPABASE_TESTES_WORKDIR
} else {
    'G:\Anperez_Testes'
}

$Config = Join-Path $ProjetoTestes 'supabase\config.toml'
if (-not (Test-Path $Config)) {
    throw "Projeto de testes nao encontrado: $ProjetoTestes"
}
if (-not (Select-String -Path $Config -Pattern '^project_id\s*=\s*"anperez_testes"' -Quiet)) {
    throw "O projeto apontado NAO e anperez_testes: $Config"
}
if (-not (Test-Path (Join-Path $ProjetoTestes 'supabase\tests'))) {
    throw "Pasta de testes do projeto anperez_testes nao encontrada"
}

Write-Host "Bateria pgTAP no projeto anperez_testes ($ProjetoTestes)" -ForegroundColor Cyan

# A trava de ambiente e passa PRIMEIRO, explicitamente: ela so faz SELECT e
# aborta antes de qualquer escrita se o banco nao for o anperez_testes ou se
# houver linha fora dos condominios sinteticos.
$Guarda = Join-Path $ProjetoTestes 'supabase\tests\00_guarda_testes.sql'
$Testes = Join-Path $ProjetoTestes 'supabase\tests'
if (-not (Test-Path $Guarda)) {
    throw "Trava de ambiente nao encontrada: $Guarda"
}
supabase --workdir $ProjetoTestes test db $Guarda $Testes
exit $LASTEXITCODE
