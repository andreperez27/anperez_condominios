# Verificacao de isolamento do processamento (E6.6.2). Somente leitura.
# Confirma o Ref DEV, faz login com senha em entrada segura e consulta a view
# de processamento com o token do usuario. Nada e gravado.
$ErrorActionPreference = 'Stop'
$RefDev = 'hjaknwsxarykuvjftbte'
$RefProd = 'aejuoiwxzzsxmhhizwau'
$ArqChave = 'C:\Users\andre\AppData\Local\Temp\opencode\e653_dev_audit.json'

function Confirmar-Ref {
  param([string]$Ref)
  $json = (& supabase projects list -o json | Out-String)
  if ($LASTEXITCODE -ne 0) { throw 'Falha ao listar projetos.' }
  $dados = $json | ConvertFrom-Json
  $lista = if ($dados -is [array]) { $dados } else { @($dados.projects) }
  $alvo = @($lista) | Where-Object { $_.ref -eq $Ref } | Select-Object -First 1
  if (-not $alvo) { throw "Ref $Ref nao encontrado." }
  Write-Host "PROJECT REF CONFIRMADO: $($alvo.ref) | $($alvo.name)"
  if ($Ref -eq $RefProd) { throw 'PROD proibida.' }
}
function Senha-Segura {
  $s = Read-Host -AsSecureString 'Senha do usuario andre.270378@gmail.com (validacao, sem eco):'
  $p = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
  try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($p) }
  finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($p); $s.Dispose() }
}

$senha = $null; $token = $null
try {
  Confirmar-Ref -Ref $RefDev
  $anon = (Get-Content $ArqChave -Raw | ConvertFrom-Json).anon_key
  $senha = Senha-Segura
  $body = @{ email = 'andre.270378@gmail.com'; password = $senha } | ConvertTo-Json -Compress
  $h = @{ 'apikey' = $anon; 'Content-Type' = 'application/json' }
  $login = Invoke-RestMethod -Uri "https://$RefDev.supabase.co/auth/v1/token?grant_type=password" -Method Post -Headers $h -Body $body -TimeoutSec 45
  $token = $login.access_token
  Write-Host "LOGIN DEV: OK | uid=$($login.user.id)"
  $h2 = @{ 'apikey' = $anon; 'Authorization' = "Bearer $token" }
  $proc = Invoke-RestMethod -Uri "https://$RefDev.supabase.co/rest/v1/v_processamento_documentos?select=id,condominio_id,tipo_documento,status,registros_extraidos,pendencias_criadas&limit=100" -Headers $h2 -TimeoutSec 45
  Write-Host "PROCESSAMENTOS_VISIVEIS: $($proc.Count)"
  $proc | ForEach-Object { Write-Host ("  {0} | {1} | {2} | extraidos={3} | pendencias={4}" -f $_.condominio_id, $_.tipo_documento, $_.status, $_.registros_extraidos, $_.pendencias_criadas) }
  $conds = Invoke-RestMethod -Uri "https://$RefDev.supabase.co/rest/v1/v_meus_condominios?select=condominio_id,nome&limit=100" -Headers $h2 -TimeoutSec 45
  Write-Host "CONDOMINIOS_VISIVEIS: $($conds | ConvertTo-Json -Compress)"
  Confirmar-Ref -Ref $RefDev
}
catch { Write-Error $_.Exception.Message; exit 1 }
finally {
  if ($senha) { $senha = $null }
  if ($token) { $token = $null }
  [GC]::Collect()
}
