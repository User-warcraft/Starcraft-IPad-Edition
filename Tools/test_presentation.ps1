# Run SharedPresentation XCTest (Windows Swift 6.4.3).
$ErrorActionPreference = 'Continue'
. "$PSScriptRoot\swift_env.ps1"
Initialize-SwiftEnv

$root = Split-Path $PSScriptRoot -Parent
Set-Location "$root\Platforms\SharedPresentation"

"=== swift test (SharedPresentation) ==="
& $script:SwiftExe test -j 1 2>&1 | Out-String
$code = $LASTEXITCODE
if ($code -eq 0) { "=== TEST PASSED ===" }
else { "=== TEST FAILED (exit $code) ===" }
exit $code
