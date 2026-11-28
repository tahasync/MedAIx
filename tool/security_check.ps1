param(
    [switch]$SkipFlutter
)

$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$apiPython = Join-Path $repoRoot 'api\.venv\Scripts\python.exe'

if (-not (Test-Path -LiteralPath $apiPython -PathType Leaf)) {
    throw "API virtual environment not found. Run api\setup_windows.ps1 first."
}

Push-Location (Join-Path $repoRoot 'api')
try {
    & $apiPython -m pytest -q
    if ($LASTEXITCODE -ne 0) { throw 'API test suite failed.' }
}
finally {
    Pop-Location
}

# Scan text in the repository without printing matched secret values. Firebase
# client API keys are public app configuration and are checked through the
# Firebase console restriction checklist, not treated as server credentials.
# Local environment files and binary/key artifacts are deliberately excluded.
$secretPatterns = [ordered]@{
    'database-url-with-password' = '(?i)postgres(?:ql)?://[^\s/:@]+:(?!pw@|password@|<)[^\s@]+@'
    'private-key' = '-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----'
    'render-deploy-hook' = 'https://api\.render\.com/deploy/srv[^\s"'']+'
}
$skipExtensions = @('.png', '.jpg', '.jpeg', '.webp', '.gif', '.pdf', '.jks', '.keystore', '.p12', '.pem', '.db', '.sqlite', '.apk', '.aab')
$tracked = & git -c "safe.directory=$repoRoot" -C $repoRoot ls-files --cached --others --exclude-standard
if ($LASTEXITCODE -ne 0) { throw 'Could not list repository files for the secret scan.' }
$findings = [System.Collections.Generic.List[string]]::new()
foreach ($relativePath in $tracked) {
    if ($relativePath -match '(^|[/\\])\.env(?:\.|$)' -or $relativePath -match '(^|[/\\])(google-services\.json|GoogleService-Info\.plist|[^/\\]*serviceAccount[^/\\]*\.json)$') { continue }
    $extension = [IO.Path]::GetExtension($relativePath).ToLowerInvariant()
    if ($skipExtensions -contains $extension) { continue }
    $path = Join-Path $repoRoot $relativePath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
    $content = Get-Content -LiteralPath $path -Raw -ErrorAction SilentlyContinue
    if ($null -eq $content) { continue }
    foreach ($category in $secretPatterns.Keys) {
        if ([regex]::IsMatch($content, $secretPatterns[$category])) {
            $findings.Add("$category : $relativePath")
        }
    }
}
if ($findings.Count -gt 0) {
    Write-Error ("Potential secret patterns found (values withheld):`n" + ($findings -join "`n"))
}
else {
    Write-Output 'Secret-pattern scan passed; no matched values were printed.'
}

$releaseApk = Join-Path $repoRoot 'app\build\app\outputs\flutter-apk\app-release.apk'
if (Test-Path -LiteralPath $releaseApk -PathType Leaf) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead($releaseApk)
    try {
        $apkFindings = [System.Collections.Generic.List[string]]::new()
        foreach ($entry in $archive.Entries) {
            if ($entry.Length -eq 0) { continue }
            $entryStream = $entry.Open()
            $memoryStream = [IO.MemoryStream]::new()
            try {
                $entryStream.CopyTo($memoryStream)
                $bytes = $memoryStream.ToArray()
            }
            finally {
                $memoryStream.Dispose()
                $entryStream.Dispose()
            }
            $text = [Text.Encoding]::UTF8.GetString($bytes)
            foreach ($category in $secretPatterns.Keys) {
                if ([regex]::IsMatch($text, $secretPatterns[$category])) {
                    $apkFindings.Add($category)
                }
            }
        }
        if ($apkFindings.Count -gt 0) {
            throw ('Release APK contains possible secrets (values withheld): ' + (($apkFindings | Select-Object -Unique) -join ', '))
        }
        Write-Output 'Release APK secret-pattern scan passed.'
    }
    finally {
        $archive.Dispose()
    }
}
else {
    Write-Output 'Release APK scan skipped: no local release APK was found.'
}

if (-not $SkipFlutter) {
    $flutter = Get-Command flutter -ErrorAction SilentlyContinue
    if ($null -eq $flutter) {
        $flutterPath = 'C:\Development\flutter\bin\flutter.bat'
        if (Test-Path -LiteralPath $flutterPath -PathType Leaf) {
            Push-Location (Join-Path $repoRoot 'app')
            try { & $flutterPath pub outdated }
            finally { Pop-Location }
        }
        else {
            Write-Warning 'Flutter pub outdated skipped: Flutter was not found.'
        }
    }
    else {
        Push-Location (Join-Path $repoRoot 'app')
        try { & flutter pub outdated }
        finally { Pop-Location }
    }
}
