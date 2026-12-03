# E6.5.5 - EXECUCAO AUTORIZADA: UPDATE pontual no DEV.
# Pre-verificacao -> UPDATE exato -> validacoes. Nenhuma outra escrita.
$ErrorActionPreference = 'Stop'
$RefDev = 'hjaknwsxarykuvjftbte'
$RefProd = 'aejuoiwxzzsxmhhizwau'
$Raiz = 'G:\Anperez_Condominios'

function Confirmar-Ref {
  param([string]$Ref)
  $json = (& supabase projects list -o json | Out-String)
  if ($LASTEXITCODE -ne 0) { throw 'Falha ao listar projetos.' }
  $dados = $json | ConvertFrom-Json
  $lista = if ($dados -is [array]) { $dados } else { @($dados.projects) }
  $alvo = @($lista) | Where-Object { $_.ref -eq $Ref } | Select-Object -First 1
  if (-not $alvo) { throw "Ref $Ref nao encontrado." }
  Write-Host "PROJECT REF CONFIRMADO: $($alvo.ref) | $($alvo.name) | $($alvo.status)"
  if ($Ref -eq $RefProd) { throw 'PROD proibida nesta etapa.' }
}
function Senha-Segura {
  $s = Read-Host -AsSecureString 'Senha do Postgres do DEV (sem eco, sem arquivo):'
  $p = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
  try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($p) }
  finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($p); $s.Dispose() }
}

$senha = $null
try {
  Set-Location $Raiz
  Confirmar-Ref -Ref $RefDev
  $senha = Senha-Segura
  $env:SUPABASE_DB_PASSWORD = $senha
  $env:PGPASSWORD = $senha

  Write-Host "`n== PRE-VERIFICACAO =="
  & python 'scripts/e655_precheck.py'
  if ($LASTEXITCODE -ne 0) { throw 'Pre-verificacao divergente - nada foi escrito.' }
  Confirmar-Ref -Ref $RefDev

  Write-Host "`n== UPDATE AUTORIZADO =="
  & python 'scripts/e655_update.py'
  if ($LASTEXITCODE -ne 0) { throw 'UPDATE interrompido - verificar estado antes de qualquer acao.' }

  Write-Host "`n== VALIDACOES =="
  & python 'scripts/e655_post.py'
  if ($LASTEXITCODE -ne 0) { throw 'Validacao final falhou - verificar estado antes de qualquer acao.' }
  Confirmar-Ref -Ref $RefDev
  Write-Host "`nExecucao concluida. Nenhuma outra ambiente foi alterado."
}
catch { Write-Error $_.Exception.Message; exit 1 }
finally {
  if ($senha) { $senha = $null }
  Remove-Item Env:SUPABASE_DB_PASSWORD -ErrorAction SilentlyContinue
  Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
  [GC]::Collect()
}
