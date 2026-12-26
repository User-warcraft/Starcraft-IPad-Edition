# Build SharedPresentation (Windows Swift 6.4.3).
$ErrorActionPreference = 'Continue'
. "$PSScriptRoot\swift_env.ps1"
Initialize-SwiftEnv

$root = Split-Path $PSScriptRoot -Parent
Set-Location "$root\Platforms\SharedPresentation"

"=== swift build (SharedPresentation) ==="
& $script:SwiftExe build -j 1 2>&1 | Out-String
$code = $LASTEXITCODE
if ($code -eq 0) { "=== BUILD PASSED ===" }
else { "=== BUILD FAILED (exit $code) ===" }
exit $code
