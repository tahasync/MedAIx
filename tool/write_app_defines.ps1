param(
  [Parameter(Mandatory = $true)][string]$EnvFile,
  [Parameter(Mandatory = $true)][string]$OutputPath
)

$ErrorActionPreference = 'Stop'
$defines = @{ API_BASE_URL = 'http://10.0.2.2:8000' }
if (Test-Path -LiteralPath $EnvFile -PathType Leaf) {
  foreach ($line in Get-Content -LiteralPath $EnvFile) {
    if ($line -match '^\s*API_BASE_URL\s*=\s*(.*?)\s*$') {
      $value = $Matches[1]
      if (($value.StartsWith('"') -and $value.EndsWith('"')) -or
          ($value.StartsWith("'") -and $value.EndsWith("'"))) {
        $value = $value.Substring(1, $value.Length - 2)
      }
      $defines['API_BASE_URL'] = $value
    }
  }
}

$json = ConvertTo-Json -InputObject $defines -Compress
[System.IO.File]::WriteAllText(
  $OutputPath,
  $json,
  [System.Text.UTF8Encoding]::new($false)
)
