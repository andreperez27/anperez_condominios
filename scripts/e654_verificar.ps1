param([Parameter(Mandatory=$true)][ValidateSet('local','dev','tudo')][string]$Ambiente)

# Verificacao pos-criacao (E6.5.4). Sem gravacoes. Senhas lidas com SecureString,
# sem eco, sem arquivo e limpas no finally. Project Ref confirmado antes do DEV.

$ErrorActionPreference = 'Stop'
$Email = 'andre.270378@gmail.com'
$RefDev = 'hjaknwsxarykuvjftbte'
$RefProd = 'aejuoiwxzzsxmhhizwau'
$Raiz = 'G:\Anperez_Condominios'
$Evid = Join-Path $env:TEMP 'opencode\e654_criacao'
New-Item -ItemType Directory -Force -Path $Evid | Out-Null

function Confirmar-Ref {
  param([string]$Ref)
  $json = (& supabase projects list -o json | Out-String)
  if ($LASTEXITCODE -ne 0) { throw 'Falha ao listar projetos.' }
  $dados = $json | ConvertFrom-Json
  $lista = if ($dados -is [array]) { $dados } else { @($dados.projects) }
  $alvo = @($lista) | Where-Object { $_.ref -eq $Ref } | Select-Object -First 1
  if (-not $alvo) { throw "Ref $Ref nao encontrado." }
  Write-Host "PROJECT REF CONFIRMADO: $($alvo.ref) | $($alvo.name) | $($alvo.status)"
  if ($Ref -eq $RefProd) { throw 'PROD proibida.' }
}
function Senha-Segura {
  param([string]$Rotulo)
  $s = Read-Host -AsSecureString $Rotulo
  $p = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
  try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($p) }
  finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($p); $s.Dispose() }
}
function Testar-Login {
  param([string]$Url, [string]$Chave, [string]$Senha, [string]$Rotulo)
  $body = @{ email = $Email; password = $Senha } | ConvertTo-Json -Compress
  $h = @{ 'apikey' = $Chave; 'Content-Type' = 'application/json' }
  try {
    $r = Invoke-RestMethod -Uri "$Url/auth/v1/token?grant_type=password" -Method Post -Headers $h -Body $body -TimeoutSec 45
    Write-Host "LOGIN ${Rotulo}: OK | uid=$($r.user.id) | email=$($r.user.email)"
    return $r.access_token
  } catch {
    Write-Host "LOGIN ${Rotulo}: FALHOU | $($_.Exception.Message)"
    return $null
  }
}
function Ver-Com-Token {
  param([string]$Url, [string]$Chave, [string]$Token, [string]$Rotulo)
  if (-not $Token) { Write-Host "${Rotulo}: sem token"; return }
  $h = @{ 'apikey' = $Chave; 'Authorization' = "Bearer $Token" }
  try {
    $r = Invoke-RestMethod -Uri "$Url/rest/v1/v_meus_condominios?select=condominio_id,nome&limit=100" -Headers $h -TimeoutSec 45
    Write-Host "$Rotulo v_meus_condominios: $($r | ConvertTo-Json -Compress)"
  } catch { Write-Host "$Rotulo v_meus: ERRO $($_.Exception.Message)" }
}

$senhaLogin = $null; $senhaDbDev = $null; $tokenLocal = $null; $tokenDev = $null
try {
  Set-Location $Raiz
  $senhaLogin = Senha-Segura 'Senha do usuario andre.270378@gmail.com (para teste de login):'

  if ($Ambiente -in @('local','tudo')) {
    $linhas = Get-Content 'front\.env.local' | Where-Object { $_ -match '^\s*VITE_SUPABASE_ANON_KEY\s*=' }
    $anonLocal = ($linhas -split '=', 2)[1].Trim().Trim('"').Trim("'")
    $tokenLocal = Testar-Login -Url 'http://127.0.0.1:54321' -Chave $anonLocal -Senha $senhaLogin -Rotulo 'LOCAL'
    Ver-Com-Token -Url 'http://127.0.0.1:54321' -Chave $anonLocal -Token $tokenLocal -Rotulo 'LOCAL'
  }

  if ($Ambiente -in @('dev','tudo')) {
    Confirmar-Ref -Ref $RefDev
    $senhaDbDev = Senha-Segura 'Senha do Postgres do DEV (somente leitura via CLI):'
    $env:SUPABASE_DB_PASSWORD = $senhaDbDev
    $env:PGPASSWORD = $senhaDbDev
    $sql = Get-Content (Join-Path $Evid 'dev_verify.sql') -Raw -ErrorAction SilentlyContinue
    if (-not $sql) {
      $sql = "select 'AUTH' as item, id::text as a, email as b, (email_confirmed_at is not null)::text as c from auth.users where lower(email)=lower('$Email') union all select 'PERFIL', p.id::text, p.email, p.nome from public.perfis p where lower(p.email)=lower('$Email') union all select 'VINCULO', m.condominio_id::text, m.papel::text, m.ativo::text from public.membros m join public.perfis p on p.id=m.perfil_id where lower(p.email)=lower('$Email') union all select 'DUPL_AUTH', count(*)::text,'','' from auth.users where lower(email)=lower('$Email') union all select 'DUPL_PERFIL', count(*)::text,'','' from public.perfis where lower(email)=lower('$Email') union all select 'COND_A', count(*)::text,'','' from public.condominios where id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1' union all select 'COND_B', count(*)::text,'','' from public.condominios where id='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1' union all select 'COND_C', count(*)::text,'','' from public.condominios where id='cccccccc-cccc-4ccc-8ccc-ccccccccccc1'"
      Set-Content -Path (Join-Path $Evid 'dev_verify.sql') -Value $sql -Encoding ascii
    }
    Confirmar-Ref -Ref $RefDev
    $out = (& supabase db query --linked -o json -f (Join-Path $Evid 'dev_verify.sql') | Out-String)
    Write-Host "=== DEV VERIFICACAO ===`n$($out.Substring(0,[Math]::Min(3000,$out.Length)))"

    $k = (Get-Content 'C:\Users\andre\AppData\Local\Temp\opencode\e653_dev_audit.json' -Raw | ConvertFrom-Json).anon_key
    $tokenDev = Testar-Login -Url "https://$RefDev.supabase.co" -Chave $k -Senha $senhaLogin -Rotulo 'DEV'
    Ver-Com-Token -Url "https://$RefDev.supabase.co" -Chave $k -Token $tokenDev -Rotulo 'DEV'
  }
}
catch { Write-Error $_.Exception.Message; exit 1 }
finally {
  if ($senhaLogin) { $senhaLogin = $null }
  if ($senhaDbDev) { $senhaDbDev = $null }
  if ($tokenLocal) { $tokenLocal = $null }
  if ($tokenDev) { $tokenDev = $null }
  Remove-Item Env:SUPABASE_DB_PASSWORD -ErrorAction SilentlyContinue
  Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
  [GC]::Collect()
}
