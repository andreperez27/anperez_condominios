# ============================================================================
# reset_dados_dev.ps1 - ZERA os dados IMPORTADOS do DEV remoto (hjaknwsxarykuvjftbte)
# ----------------------------------------------------------------------------
# O que APAGA: fontes, processamentos, staging, lancamentos, pendencias,
#              compilacoes, series, caixa local, aplicacoes, conciliacoes e
#              as competencias (tudo que nasce de um envio de documento).
# O que MANTEM: condominios, membros, perfis, usuarios, fundos, rubricas,
#               aliases, contas_origem, unidades, catalogos, auditoria_log,
#               schema, migrations e Edge Function.
# Depois recria as competencias pedidas (vazias), para o app ter onde importar.
#
# Uso (a partir da raiz do repositorio):
#   powershell -File supabase\tools\reset_dados_dev.ps1                      # SIMULACAO
#   powershell -File supabase\tools\reset_dados_dev.ps1 -Executar            # executa
#   powershell -File supabase\tools\reset_dados_dev.ps1 -Executar -Competencias 2025-05,2025-06
#
# Nunca roda em producao: aborta se o CLI estiver ligado a outro projeto.
# ============================================================================
param(
  [string[]]$Competencias = @('2025-05'),
  [string]$CondominioId = '11111111-1111-1111-1111-111111111111',
  [switch]$Executar
)
$ErrorActionPreference = 'Stop'
$RefDev  = 'hjaknwsxarykuvjftbte'
$RefProd = 'aejuoiwxzzsxmhhizwau'

$raiz = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
Set-Location $raiz

if ($CondominioId -notmatch '^[0-9a-fA-F-]{36}$') { throw 'CondominioId invalido.' }
$Competencias = @($Competencias | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
foreach ($c in $Competencias) {
  if ($c -notmatch '^\d{4}-(0[1-9]|1[0-2])$') { throw "Competencia invalida: '$c' (use AAAA-MM)." }
}

# --- trava 1: o CLI precisa estar ligado ao DEV ---------------------------
$arqRef = Join-Path $raiz 'supabase\.temp\project-ref'
if (-not (Test-Path $arqRef)) { throw "Sem vinculo com projeto. Rode: supabase link --project-ref $RefDev" }
$ligado = (Get-Content $arqRef -Raw).Trim()
if ($ligado -eq $RefProd) { throw 'O CLI esta ligado a PRODUCAO. Abortado, nada foi alterado.' }
if ($ligado -ne $RefDev)  { throw "O CLI esta ligado a '$ligado', nao ao DEV. Rode: supabase link --project-ref $RefDev" }

# --- trava 2: confirmacao independente do ref ------------------------------
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $raiz 'scripts\verificar-ref-supabase.ps1') -Esperado $RefDev
if ($LASTEXITCODE -ne 0) { throw 'Confirmacao do Project Ref falhou. Nada foi alterado.' }

$sqlContagem = @"
select 'fontes_importacao' as tabela, count(*) as linhas from public.fontes_importacao
union all select 'processamento_documentos', count(*) from public.processamento_documentos
union all select 'staging_lancamentos', count(*) from public.staging_lancamentos
union all select 'lancamentos', count(*) from public.lancamentos
union all select 'pendencias', count(*) from public.pendencias
union all select 'competencias', count(*) from public.competencias
union all select 'MANTIDO: contas_origem', count(*) from public.contas_origem
union all select 'MANTIDO: rubricas', count(*) from public.rubricas
union all select 'MANTIDO: membros', count(*) from public.membros
"@

$inv = [Globalization.CultureInfo]::InvariantCulture
$valores = foreach ($c in $Competencias) {
  $a = [int]$c.Substring(0, 4); $m = [int]$c.Substring(5, 2)
  $ini = [datetime]::new($a, $m, 1); $fim = $ini.AddMonths(1).AddDays(-1)
  "('$CondominioId', $a, $m, '$($ini.ToString('yyyy-MM-dd', $inv))', '$($fim.ToString('yyyy-MM-dd', $inv))')"
}
$sqlReset = "begin;`n" +
  "truncate table public.competencias, public.fontes_importacao restart identity cascade;`n"
if ($valores) {
  $sqlReset += "insert into public.competencias (condominio_id, ano, mes, data_inicio, data_fim) values`n  " +
    ($valores -join ",`n  ") + ";`n"
}
$sqlReset += "commit;`n"

$pasta = Join-Path $raiz 'dados_trabalho'
if (-not (Test-Path $pasta)) { New-Item -ItemType Directory -Path $pasta | Out-Null }
$arqSql = Join-Path $pasta ("reset_dev_{0}.sql" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
Set-Content -Path $arqSql -Value $sqlReset -Encoding UTF8

Write-Host ''
Write-Host "=== DEV ($RefDev) - contagens ANTES ===" -ForegroundColor Cyan
& supabase db query --linked $sqlContagem
Write-Host ''
Write-Host '=== SQL que sera executado (salvo em dados_trabalho) ===' -ForegroundColor Cyan
Write-Host $sqlReset
Write-Host "Arquivo: $arqSql"

if (-not $Executar) {
  Write-Host ''
  Write-Host 'SIMULACAO: nada foi alterado. Para executar, rode de novo com -Executar.' -ForegroundColor Yellow
  exit 0
}

$resp = Read-Host "Digite  ZERAR DEV  para apagar os dados importados do projeto $RefDev"
if ($resp -ne 'ZERAR DEV') { Write-Host 'Cancelado. Nada foi alterado.'; exit 1 }

& supabase db query --linked $sqlReset
if ($LASTEXITCODE -ne 0) {
  Write-Host ''
  Write-Host 'A CLI nao executou o SQL. Nada foi alterado (a transacao nao concluiu).' -ForegroundColor Red
  Write-Host "Alternativa: cole o conteudo de $arqSql no SQL Editor do painel do projeto $RefDev e execute." -ForegroundColor Yellow
  exit 2
}

Write-Host ''
Write-Host '=== DEV - contagens DEPOIS ===' -ForegroundColor Cyan
& supabase db query --linked $sqlContagem
Write-Host ''
Write-Host 'FALTA 1 PASSO MANUAL: esvaziar o bucket "documentos" (Dashboard > Storage > documentos),' -ForegroundColor Yellow
Write-Host 'senao os arquivos antigos ficam orfaos no Storage.' -ForegroundColor Yellow
