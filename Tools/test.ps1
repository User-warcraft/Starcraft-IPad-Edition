# Run SharedCore XCTest (Windows Swift 6.4.3).
$ErrorActionPreference = 'Continue'
. "$PSScriptRoot\swift_env.ps1"
Initialize-SwiftEnv

$root = Split-Path $PSScriptRoot -Parent
Set-Location "$root\SharedCore"

"=== swift test (SharedCore) ==="
$first = & $script:SwiftExe test 2>&1 | Out-String
$first
$code = $LASTEXITCODE

# Windows fallback: if a stale test-runner process still holds SharedCoreTests.dll,
# retry once in an isolated scratch path so verification can complete.
if ($code -ne 0) {
    $scratch = "$root\SharedCore\.build_verify"
    "=== retry with isolated scratch path: $scratch ==="
    $second = & $script:SwiftExe test --scratch-path "$scratch" -j 1 2>&1 | Out-String
    $second
    $code = $LASTEXITCODE
}
if ($code -eq 0) { "=== TEST PASSED ===" }
else { "=== TEST FAILED (exit $code) ===" }
exit $code
