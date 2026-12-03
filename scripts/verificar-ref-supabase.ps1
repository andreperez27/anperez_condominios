param(
  [Parameter(Mandatory = $true)]
  [string]$Esperado,
  [switch]$Listar
)

# Verifica o Project Ref antes de qualquer operacao remota.
# Nao imprime credenciais: apenas ref, nome, regiao e status.

$saida = (& supabase projects list -o json | Out-String)
if ($LASTEXITCODE -ne 0) {
  Write-Error "Nao foi possivel consultar a lista de projetos do Supabase."
  exit 2
}
try {
  $dados = $saida | ConvertFrom-Json
} catch {
  Write-Error "A saida da CLI nao e JSON valido: $($_.Exception.Message)"
  exit 2
}
if ($dados -is [array]) {
  $projetos = @($dados)
} else {
  $projetos = @($dados.projects)
}

if ($Listar) {
  $projetos | Select-Object ref, name, region, status | Format-Table -AutoSize
}

$alvo = $projetos | Where-Object { $_.ref -eq $Esperado }
if (-not $alvo) {
  Write-Error "Project Ref $Esperado NAO encontrado na conta autenticada. Operacao abortada."
  exit 3
}

Write-Host "PROJECT REF CONFIRMADO: $($alvo.ref)"
Write-Host "Nome:    $($alvo.name)"
Write-Host "Regiao:  $($alvo.region)"
Write-Host "Status:  $($alvo.status)"

if ($Esperado -eq 'aejuoiwxzzsxmhhizwau') {
  Write-Warning 'Este e o projeto de PRODUCAO. NUNCA executar desenvolvimento ou migrations aqui.'
  exit 4
}
