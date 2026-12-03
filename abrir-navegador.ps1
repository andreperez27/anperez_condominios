param(
    [string]$Url = 'http://127.0.0.1:3000',
    [int]$EsperaMaximaSegundos = 90
)

# Abre o navegador quando o Vite responder. Roda em segundo plano,
# lancado pelo iniciar-local.bat. Nao altera dados nem configuracoes.
$ErrorActionPreference = 'SilentlyContinue'

for ($i = 0; $i -lt $EsperaMaximaSegundos; $i++) {
    try {
        $resposta = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 2
        if ($resposta.StatusCode -eq 200) {
            Start-Process $Url
            exit 0
        }
    } catch {
        # Vite ainda nao subiu; tenta de novo.
    }
    Start-Sleep -Seconds 1
}

exit 1
