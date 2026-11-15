# ============================================================================
# CRIA OS USUARIOS DE TESTE NO SUPABASE LOCAL (autenticacao)
# ----------------------------------------------------------------------------
# Os usuarios de AUTH do ambiente de teste podem ser criados pelo Studio
# local (Authentication > Users > Add user). Este script e' um ATALHO para o
# mesmo resultado, usando a API administrativa do Supabase local.
#
# O bootstrap (`supabase/bootstrap_teste.sql`) so VINCULA o usuario pelo
# e-mail: ele nao cria, nao senha e nao e-mail. Por isso os dois caminhos
# (Studio ou este script) sao equivalentes.
#
# Uso:
#   pwsh -File supabase\bootstrap\criar_usuarios_teste.ps1 `
#       -Email1 <email> -Senha1 <senha> `
#       -Email2 <email> -Senha2 <senha>
#
# Observacoes:
#   - a chave de servico vem do `supabase status` do ambiente LOCAL (ela
#     nunca e gravada em arquivo, nem impressa aqui);
#   - se o usuario ja existir, o script apenas confirma e segue.
# ============================================================================

param(
    [Parameter(Mandatory = $true)]
    [string] $Email1,

    [Parameter(Mandatory = $true)]
    [string] $Senha1,

    [Parameter(Mandatory = $true)]
    [string] $Email2,

    [Parameter(Mandatory = $true)]
    [string] $Senha2
)

$ErrorActionPreference = 'Stop'

$Raiz = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
Set-Location $Raiz

function Get-SupabaseLocal {
    # O `supabase status` imprime JSON (mesmo com exit != 0 por causa de
    # servicos opcionais parados) e escreve "Stopped services" no STDERR.
    # Com `$ErrorActionPreference = 'Stop'`, esse STDERR abortaria o script.
    $ErrorActionPreference = 'Continue'

    $cli = Get-Command supabase -ErrorAction SilentlyContinue
    if ($cli) {
        $saida = & supabase status 2>$null | Out-String
    } else {
        $caminho = Join-Path $env:APPDATA 'npm\node_modules\supabase\dist\supabase.js'
        $saida = & node $caminho status 2>$null | Out-String
    }

    $ErrorActionPreference = 'Stop'

    $inicio = $saida.IndexOf('{')
    $fim = $saida.LastIndexOf('}')
    if ($inicio -lt 0 -or $fim -le $inicio) {
        throw 'nao foi possivel ler o `supabase status` (ambiente local de pe?)'
    }
    return $saida.Substring($inicio, $fim - $inicio + 1) | ConvertFrom-Json
}

function New-UsuarioLocal {
    param(
        [string] $ApiUrl,
        [string] $ServiceRoleKey,
        [string] $Email,
        [string] $Senha,
        [string] $Rotulo
    )

    $cabecalho = @{
        'apikey' = $ServiceRoleKey
        'Authorization' = "Bearer $ServiceRoleKey"
        'Content-Type' = 'application/json'
    }

    $corpo = @{
        email = $Email
        password = $Senha
        email_confirm = $true
        user_metadata = @{ nome = $Rotulo }
    } | ConvertTo-Json -Depth 4

    try {
        Invoke-RestMethod -Method Post -Uri "$ApiUrl/auth/v1/admin/users" `
            -Headers $cabecalho -Body $corpo | Out-Null
        Write-Host "   criado   : $Rotulo ($Email)" -ForegroundColor Green
    } catch {
        $texto = $_.Exception.Message
        if ($texto -match 'already been registered|already exists|422') {
            Write-Host "   ja existe: $Rotulo ($Email)" -ForegroundColor Yellow
        } else {
            throw "falha ao criar $Email : $texto"
        }
    }
}

$local = Get-SupabaseLocal
if (-not $local.API_URL -or -not $local.SERVICE_ROLE_KEY) {
    throw '`supabase status` nao devolveu API_URL/SERVICE_ROLE_KEY (ambiente local de pe?)'
}

Write-Host ''
Write-Host '== usuarios de teste (autenticacao local) ==' -ForegroundColor Cyan
Write-Host ''

New-UsuarioLocal -ApiUrl $local.API_URL -ServiceRoleKey $local.SERVICE_ROLE_KEY `
    -Email $Email1 -Senha $Senha1 -Rotulo 'Usuario de teste 1'

New-UsuarioLocal -ApiUrl $local.API_URL -ServiceRoleKey $local.SERVICE_ROLE_KEY `
    -Email $Email2 -Senha $Senha2 -Rotulo 'Usuario de teste 2'

Write-Host ''
Write-Host 'OK: usuarios de autenticacao prontos.' -ForegroundColor Green
Write-Host 'Agora rode o bootstrap de teste (supabase\bootstrap\rodar_bootstrap_teste.ps1).'
