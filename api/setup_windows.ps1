$ErrorActionPreference = 'Stop'

$uv = Get-Command uv -ErrorAction SilentlyContinue
if (-not $uv) {
    $userUv = Join-Path $env:USERPROFILE '.local\bin\uv.exe'
    if (Test-Path -LiteralPath $userUv) {
        $uvPath = $userUv
    } else {
        Write-Error @'
uv is not installed or is not on PATH.
Install it from PowerShell with:
  winget install --id astral-sh.uv -e
Then open a new PowerShell window and run this script again.
'@
        exit 1
    }
} else {
    $uvPath = $uv.Source
}

Push-Location $PSScriptRoot
try {
    if (-not $env:UV_CACHE_DIR) {
        $env:UV_CACHE_DIR = Join-Path $PSScriptRoot '.uv-cache'
    }

    & $uvPath python install 3.12
    if ($LASTEXITCODE -ne 0) {
        throw "uv could not install Python 3.12 (exit code $LASTEXITCODE)."
    }

    & $uvPath sync --locked --dev --python 3.12
    if ($LASTEXITCODE -ne 0) {
        throw "uv could not create the API environment (exit code $LASTEXITCODE)."
    }

    Write-Host 'The API Python 3.12 environment is ready.' -ForegroundColor Green
} finally {
    Pop-Location
}
