param(
 [Parameter(Mandatory = $true)]
 [ValidateSet('link','audit','dryrun','apply','seed','tests','pgtap','pos','tudo')]
 [string]$Acao
)

# =============================================================================
# E6.5.3 - OPERACOES REMOTAS NO SUPABASE DEV (interativo, sem persistencia)
# -----------------------------------------------------------------------------
# A senha do Postgres e lida do terminal com Read-Host -AsSecureString, fica
# apenas em memoria, e e passada aos processos filho por variavel de ambiente.
# Nao e gravada em arquivo, nao aparece em log, nao entra no historico de
# comandos e e limpa no finally. Nenhuma operacao e direcionada a PROD.
# =============================================================================

$ErrorActionPreference = 'Stop'
$RefDev = 'hjaknwsxarykuvjftbte'
$RefProd = 'aejuoiwxzzsxmhhizwau'
$Raiz = Split-Path -Parent $PSScriptRoot
$Evidencias = Join-Path $env:TEMP 'opencode\e653_dev'
New-Item -ItemType Directory -Force -Path $Evidencias | Out-Null

function Confirmar-Ref {
 param([string]$Ref)
 $json = (& supabase projects list -o json | Out-String)
 if ($LASTEXITCODE -ne 0) { throw 'Falha ao consultar projetos do Supabase.' }
 $projetos = $json | ConvertFrom-Json
 if ($projetos -is [array]) { $alvo = @($projetos) | Where-Object { $_.ref -eq $Ref } | Select-Object -First 1 }
 else { $alvo = @($projetos.projects) | Where-Object { $_.ref -eq $Ref } | Select-Object -First 1 }
 if (-not $alvo) { throw "Project Ref $Ref nao encontrado - operacao abortada." }
 Write-Host "PROJECT REF CONFIRMADO: $($alvo.ref) | $($alvo.name) | $($alvo.region) | $($alvo.status)"
 if ($Ref -eq $RefProd) { throw 'PROJECT REF DE PRODUCAO - operacao proibida nesta etapa.' }
}

function Senha-Dev {
 $segura = Read-Host -AsSecureString 'Senha do Postgres do DEV (nao sera exibida nem gravada)'
 $ponteiro = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($segura)
 try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ponteiro) }
 finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ponteiro); $segura.Dispose() }
}

function Executar-Comando {
 param([string]$Descricao, [scriptblock]$Comando, [string]$ArquivoSaida, [switch]$PermitirFalha)
 Write-Host "`n== $Descricao =="
 # Comandos nativos escrevem avisos no stderr; isso nao e erro de execucao.
 $preferencia = $ErrorActionPreference
 $ErrorActionPreference = 'Continue'
 try {
  if ($ArquivoSaida) {
   & $Comando *>&1 | Tee-Object -FilePath (Join-Path $Evidencias $ArquivoSaida)
  } else {
   & $Comando
  }
  $codigo = $LASTEXITCODE
 } finally {
  $ErrorActionPreference = $preferencia
 }
 if ($codigo -ne 0 -and -not $PermitirFalha) { throw "Falha: $Descricao (exit $codigo)" }
}

$senha = $null
try {
 Set-Location $Raiz
 Confirmar-Ref -Ref $RefDev
 $senha = Senha-Dev
 $env:SUPABASE_DB_PASSWORD = $senha
 $env:PGPASSWORD = $senha
 $env:DEV_PROJECT_REF = $RefDev

 switch ($Acao) {
  'link' {
   Executar-Comando 'Vinculando a CLI ao DEV' { supabase link --project-ref $RefDev } 'link.log'
  }
  'audit' {
   Confirmar-Ref -Ref $RefDev
   Executar-Comando 'Auditoria somente leitura do DEV' { python 'scripts/e653_dev_audit.py' } 'auditoria.log'
  }
  'dryrun' {
   Confirmar-Ref -Ref $RefDev
   Executar-Comando 'DRY-RUN das migrations no DEV' { supabase db push --dry-run --linked } 'dryrun.log' -PermitirFalha
  }
  'apply' {
   Confirmar-Ref -Ref $RefDev
   Executar-Comando 'Aplicando migrations no DEV' { supabase db push --linked --yes } 'apply.log'
  }
  'seed' {
  Confirmar-Ref -Ref $RefDev
  Executar-Comando 'Aplicando seed sintetico no DEV' { python 'scripts/e653_dev_seed.py' } 'seed.log'
 }
 'tests' {
   Confirmar-Ref -Ref $RefDev
   Executar-Comando 'Testes multitenant e de importacao no DEV' { python 'scripts/e653_dev_tests.py' } 'testes.log'
  }
  'pos' {
  Confirmar-Ref -Ref $RefDev
  Executar-Comando 'Aplicando seed sintetico no DEV' { python 'scripts/e653_dev_seed.py' } 'seed.log'
  Confirmar-Ref -Ref $RefDev
  Executar-Comando 'Testes multitenant e de importacao no DEV' { python 'scripts/e653_dev_tests.py' } 'testes.log'
  Confirmar-Ref -Ref $RefDev
  Executar-Comando 'Bateria pgTAP no DEV' { supabase test db --linked } 'pgtap.log' -PermitirFalha
 }
 'pgtap' {
   Confirmar-Ref -Ref $RefDev
   Executar-Comando 'Bateria pgTAP no DEV' { supabase test db --linked } 'pgtap.log'
  }
  'tudo' {
   Executar-Comando 'Vinculando a CLI ao DEV' { supabase link --project-ref $RefDev } 'link.log'
   Confirmar-Ref -Ref $RefDev
   Executar-Comando 'Auditoria somente leitura do DEV' { python 'scripts/e653_dev_audit.py' } 'auditoria.log'
   Confirmar-Ref -Ref $RefDev
   Executar-Comando 'DRY-RUN das migrations no DEV' { supabase db push --dry-run --linked } 'dryrun.log' -PermitirFalha
   Write-Host "`n=== REVISAO DO DRY-RUN ==="
   Get-Content (Join-Path $Evidencias 'dryrun.log') | Select-Object -Last 60
   $resposta = Read-Host 'Apos revisar o dry-run, aplicar as migrations no DEV? [s/N]'
   if ($resposta -match '^[sS]$') {
    Confirmar-Ref -Ref $RefDev
    Executar-Comando 'Aplicando migrations no DEV' { supabase db push --linked --yes } 'apply.log'
    Confirmar-Ref -Ref $RefDev
    Executar-Comando 'Aplicando seed sintetico no DEV' { python 'scripts/e653_dev_seed.py' } 'seed.log'
    Confirmar-Ref -Ref $RefDev
    Executar-Comando 'Testes multitenant e de importacao no DEV' { python 'scripts/e653_dev_tests.py' } 'testes.log'
    Confirmar-Ref -Ref $RefDev
    Executar-Comando 'Bateria pgTAP no DEV' { supabase test db --linked } 'pgtap.log'
   } else {
    Write-Host 'Migrations NAO aplicadas. Nenhuma alteracao remota foi feita.'
   }
  }
 }
 Write-Host "`nConcluido. Evidencias em: $Evidencias"
}
catch {
 Write-Error $_.Exception.Message
 exit 1
}
finally {
 # Limpeza obrigatoria: nada de senha em memoria/ambiente ao terminar.
 if ($senha) { $senha = $null }
 Remove-Item Env:SUPABASE_DB_PASSWORD -ErrorAction SilentlyContinue
 Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
 Remove-Item Env:DEV_PROJECT_REF -ErrorAction SilentlyContinue
 [GC]::Collect()
}
