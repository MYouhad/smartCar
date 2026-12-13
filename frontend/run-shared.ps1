# Run from the client PC. Use HTTPS outside an isolated development network.
param(
    [Parameter(Mandatory = $true)]
    [uri]$Server,
    [switch]$CheckOnly
)

$ErrorActionPreference = 'Stop'
if (!$Server.IsAbsoluteUri -or $Server.Scheme -notin @('https', 'http') -or
    $Server.UserInfo -or $Server.Query -or $Server.Fragment -or
    $Server.AbsolutePath.TrimEnd('/') -notin @('', '/api/v1')) {
    throw 'Provide the trusted SmartCar server URL, for example https://api.example.org'
}
$api = $Server.GetLeftPart([System.UriPartial]::Authority) + '/api/v1'
if ($Server.Scheme -eq 'http') {
    Write-Warning 'HTTP is unencrypted. Only use this for testing on a trusted private network.'
}
try {
    $health = Invoke-RestMethod -Uri "$api/health" -TimeoutSec 8 -MaximumRedirection 0
} catch {
    throw "Cannot reach $api/health. Check the host address, network and backend."
}
if ($health.service -ne 'smartcar-api' -or $health.status -ne 'ok') {
    throw "Unexpected health response from $api. Check the server URL."
}
Write-Host "SmartCar API reachable at $api"
if ($CheckOnly) { return }
Push-Location -LiteralPath $PSScriptRoot
try {
    flutter run -d edge "--dart-define=API_BASE_URL=$api"
    if ($LASTEXITCODE -ne 0) { throw 'Flutter failed to launch.' }
} finally {
    Pop-Location
}
