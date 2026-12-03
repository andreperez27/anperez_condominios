param(
  [Parameter(Mandatory = $true)]
  [ValidateSet('local','dev','tudo')]
  [string]$Ambiente
)

# =============================================================================
# E6.5.4 - CRIACAO CONTROLADA DO USUARIO NOS AMBIENTES LOCAL E DEV
# -----------------------------------------------------------------------------
# A senha do NOVO usuario e lida UMA vez por execucao com Read-Host -AsSecureString,
# mantida em memoria e limpa no finally. Nao e gravada em arquivo, log, historico
# ou argumento de processo. Nenhuma credencial de PROD e utilizada.
# A senha do Postgres DEV e pedida separadamente, tambem sem eco, e exportada
# apenas para o processo da CLI.
# =============================================================================

$ErrorActionPreference = 'Stop'
$Email = 'andre.270378@gmail.com'
$Cond = '11111111-1111-1111-1111-111111111111'
$Papel = 'auditor'
$RefDev = 'hjaknwsxarykuvjftbte'
$RefProd = 'aejuoiwxzzsxmhhizwau'
$Raiz = 'G:\Anperez_Condominios'
$Evid = Join-Path $env:TEMP 'opencode\e654_criacao'
New-Item -ItemType Directory -Force -Path $Evid | Out-Null

function Confirmar-Ref {
  param([string]$Ref)
  $json = (& supabase projects list -o json | Out-String)
  if ($LASTEXITCODE -ne 0) { throw 'Falha ao consultar projetos do Supabase.' }
  $projetos = $json | ConvertFrom-Json
  if ($projetos -is [array]) { $alvo = @($projetos) | Where-Object { $_.ref -eq $Ref } | Select-Object -First 1 }
  else { $alvo = @($projetos.projects) | Where-Object { $_.ref -eq $Ref } | Select-Object -First 1 }
  if (-not $alvo) { throw "Project Ref $Ref nao encontrado - operacao abortada." }
  Write-Host "PROJECT REF CONFIRMADO: $($alvo.ref) | $($alvo.name) | $($alvo.status)"
  if ($Ref -eq $RefProd) { throw 'PROJECT REF DE PRODUCAO - operacao proibida.' }
}

function Senha-Segura {
  param([string]$Rotulo)
  $segura = Read-Host -AsSecureString $Rotulo
  $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($segura)
  try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) }
  finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr); $segura.Dispose() }
}

function Criar-Auth {
  param([string]$Url, [string]$Chave, [string]$Senha, [string]$Rotulo)
  $corpo = @{
    email = $Email
    password = $Senha
    email_confirm = $true
    user_metadata = @{ nome = 'Andre Perez' }
  } | ConvertTo-Json -Depth 5 -Compress
  $headers = @{ 'apikey' = $Chave; 'Authorization' = "Bearer $Chave"; 'Content-Type' = 'application/json' }
  Write-Host "== Criando usuario no Auth: $Rotulo =="
  $resp = Invoke-RestMethod -Uri "$Url/auth/v1/admin/users" -Method Post -Headers $headers -Body $corpo -TimeoutSec 60
  if (-not $resp.id) { throw "Auth nao devolveu id em $Rotulo" }
  Write-Host "USUARIO CRIADO: $($resp.id) | $($resp.email)"
  return $resp.id
}

function Obter-Chave-Dev {
  $json = (& supabase projects api-keys --project-ref $RefDev -o json | Out-String)
  if ($LASTEXITCODE -ne 0) { throw 'Falha ao obter chaves do DEV.' }
  $dados = $json | ConvertFrom-Json
  $lista = if ($dados -is [array]) { $dados } else { @($dados.keys) }
  $chave = @($lista) | Where-Object { $_.name -eq 'service_role' -and $_.api_key } | Select-Object -First 1
  if (-not $chave) { throw 'Chave service_role do DEV nao disponivel.' }
  return $chave.api_key
}

$senhaUsuario = $null
$senhaBancoDev = $null
$chaveDev = $null
try {
  Set-Location $Raiz

  if ($Ambiente -in @('local','tudo')) {
    $existe = & python 'scripts/e654b_precheck_local.py' 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Pre-check Local falhou: $existe" }
    Write-Host 'PRE-CHECK LOCAL: conta e perfil ausentes.'

    $senhaUsuario = Senha-Segura 'Senha do novo usuario (digitada uma vez, sem eco):'
    $linhas = Get-Content (Join-Path $Raiz '.env.local') | Where-Object { $_ -match '^\s*SUPABASE_SERVICE_ROLE_KEY\s*=' }
    if (-not $linhas) { throw 'service_role local nao encontrada em .env.local' }
    $chaveLocal = ($linhas -split '=', 2)[1].Trim().Trim('"').Trim("'")
    $idLocal = Criar-Auth -Url 'http://127.0.0.1:54321' -Chave $chaveLocal -Senha $senhaUsuario -Rotulo 'LOCAL'
    $grav = & python 'scripts/e654_local_grant.py' $idLocal 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Falha ao gravar perfil/vinculo no Local: $grav" }
    Write-Host $grav
    Write-Host "RESULTADO LOCAL: $idLocal"
  }

  if ($Ambiente -in @('dev','tudo')) {
    Confirmar-Ref -Ref $RefDev
    $senhaBancoDev = Senha-Segura 'Senha do Postgres do DEV (para gravar perfil/vinculo, sem eco):'
    $env:SUPABASE_DB_PASSWORD = $senhaBancoDev
    $env:PGPASSWORD = $senhaBancoDev

    $pre = "select 'AUTH' as item, coalesce(id::text,'ausente') as valor from auth.users where lower(email)=lower('$Email') union all select 'AUTH','ausente' where not exists (select 1 from auth.users where lower(email)=lower('$Email')) union all select 'PERFIL', coalesce(id::text,'ausente') from public.perfis where lower(email)=lower('$Email') union all select 'PERFIL','ausente' where not exists (select 1 from public.perfis where lower(email)=lower('$Email'))"
    $arqPre = Join-Path $Evid 'dev_precheck.sql'
    Set-Content -Path $arqPre -Value $pre -Encoding ascii
    $saida = (& supabase db query --linked -o json -f $arqPre | Out-String)
    Remove-Item $arqPre -Force
    if ($LASTEXITCODE -ne 0 -or $saida -notmatch 'ausente') {
      throw "Pre-check DEV inconclusivo - abortado: $($saida.Substring(0,[Math]::Min(220,$saida.Length)))"
    }
    Write-Host 'PRE-CHECK DEV: conta e perfil ausentes.'

    Confirmar-Ref -Ref $RefDev
    $chaveDev = Obter-Chave-Dev
    if (-not $senhaUsuario) { $senhaUsuario = Senha-Segura 'Senha do novo usuario (digitada uma vez, sem eco):' }
    $idDev = Criar-Auth -Url "https://$RefDev.supabase.co" -Chave $chaveDev -Senha $senhaUsuario -Rotulo 'DEV'

    $sql = "insert into public.perfis (id, nome, email) values ('$idDev'::uuid, 'Andre Perez', '$Email') on conflict (id) do nothing; insert into public.membros (condominio_id, perfil_id, papel, finalidade, ativo) values ('$Cond'::uuid, '$idDev'::uuid, '$Papel'::papel_membro, 'Acesso de desenvolvimento - mesmo usuario de PROD', true) on conflict (condominio_id, perfil_id, papel) do nothing;"
    $arqDev = Join-Path $Evid 'dev_insercao.sql'
    Set-Content -Path $arqDev -Value $sql -Encoding ascii
    Confirmar-Ref -Ref $RefDev
    $out = (& supabase db query --linked -f $arqDev | Out-String)
    Remove-Item $arqDev -Force
    if ($LASTEXITCODE -ne 0) { throw "Falha ao gravar perfil/vinculo no DEV: $($out.Substring(0,[Math]::Min(250,$out.Length)))" }
    Write-Host "RESULTADO DEV: $idDev"
  }

  Write-Host "`nExecucao concluida. Evidencias em: $Evid"
}
catch {
  Write-Error $_.Exception.Message
  Write-Host 'ESTADO PARCIAL: verifique manualmente antes de qualquer correcao.'
  exit 1
}
finally {
  if ($senhaUsuario) { $senhaUsuario = $null }
  if ($senhaBancoDev) { $senhaBancoDev = $null }
  if ($chaveDev) { $chaveDev = $null }
  Remove-Item Env:SUPABASE_DB_PASSWORD -ErrorAction SilentlyContinue
  Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
  [GC]::Collect()
}
