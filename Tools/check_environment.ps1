# Environment check: verify Windows Swift 6.4.3 toolchain and dependencies.
$ErrorActionPreference = 'Continue'
. "$PSScriptRoot\swift_env.ps1"
Initialize-SwiftEnv

$fail = 0
function Check-Path($label, $path) {
    if (Test-Path $path) { "  [OK]   $label : $path" }
    else { "  [FAIL] $label : $path"; $script:fail++ }
}
function Check-Command($label, $cmd) {
    $c = Get-Command $cmd -ErrorAction SilentlyContinue
    if ($c) { "  [OK]   $label : $($c.Source)" }
    else { "  [FAIL] $label : not found in PATH"; $script:fail++ }
}

"=== Environment Check ==="
"Swift target : x86_64-unknown-windows-msvc"
""
"--- Paths ---"
Check-Path "swift.exe"      $script:SwiftExe
Check-Path "Runtime DLL dir" $script:RuntimeDir
Check-Path "Windows SDK"    $script:SDKRoot
Check-Path "MSVC linker dir" $script:MSVCDir
""
"--- Tools ---"
Check-Command "link.exe" "link.exe"

""
"--- Swift version ---"
if (Test-Path $script:SwiftExe) {
    & $script:SwiftExe --version
    if ($LASTEXITCODE -ne 0) { "  [FAIL] swift --version"; $fail++ }
}

""
"--- Duplicate proxy vars (should be cleared) ---"
$names = @('http_proxy','https_proxy','HTTP_PROXY','HTTPS_PROXY')
$left = @()
foreach ($n in $names) {
    $v = [System.Environment]::GetEnvironmentVariable($n, 'Process')
    if ($null -ne $v) { $left += $n }
}
if ($left.Count -gt 0) { "  [WARN] proxy vars still present: $($left -join ', ')" }
else { "  [OK]   no proxy vars in process env" }

""
if ($fail -eq 0) { "=== ENV CHECK PASSED ===" }
else { "=== ENV CHECK FAILED ($fail issue(s)) ===" }
exit $fail
