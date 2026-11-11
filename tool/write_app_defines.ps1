param(
  [Parameter(Mandatory = $true)][string]$EnvFile,
  [Parameter(Mandatory = $true)][string]$OutputPath
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $EnvFile -PathType Leaf)) {
  throw 'api/.env is missing. Add the Supabase client configuration first.'
}

$defines = @{ API_BASE_URL = 'http://10.0.2.2:8000' }
foreach ($line in Get-Content -LiteralPath $EnvFile) {
  if ($line -match '^\s*(SUPABASE_URL|SUPABASE_ANON_KEY)\s*=\s*(.*?)\s*$') {
    $value = $Matches[2]
    if (($value.StartsWith('"') -and $value.EndsWith('"')) -or
        ($value.StartsWith("'") -and $value.EndsWith("'"))) {
      $value = $value.Substring(1, $value.Length - 2)
    }
    $defines[$Matches[1]] = $value
  }
}

if (-not $defines.ContainsKey('SUPABASE_URL') -or
    -not $defines.ContainsKey('SUPABASE_ANON_KEY') -or
    [string]::IsNullOrWhiteSpace($defines['SUPABASE_URL']) -or
    [string]::IsNullOrWhiteSpace($defines['SUPABASE_ANON_KEY'])) {
  throw 'SUPABASE_URL and SUPABASE_ANON_KEY must be set in api/.env.'
}

$json = ConvertTo-Json -InputObject $defines -Compress
[System.IO.File]::WriteAllText(
  $OutputPath,
  $json,
  [System.Text.UTF8Encoding]::new($false)
)
