# Swift SharedCore build + test verifier (Windows PowerShell 5.1 compatible)
# Verified OK: Swift 6.4.3 + VS 2022 Community, 2026-12-13
# NOTE: All output text is ASCII on purpose (PowerShell 5.1 misreads UTF-8 CJK).
# Key: Swift 6.4 on Windows splits Toolchain/SDK; SDKROOT must be set and the
#      runtime DLL dir + MSVC linker dir must be on PATH.

$ErrorActionPreference = 'Continue'

# 1) Remove case-duplicate proxy vars (Swift on Windows is case-insensitive -> crash)
Remove-Item Env:http_proxy  -ErrorAction SilentlyContinue
Remove-Item Env:https_proxy -ErrorAction SilentlyContinue

# 2) Adjust these if install path/version differs
$base    = "C:\Users\System32\AppData\Local\Programs\Swift"
$msvcBin = "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Tools\MSVC\14.35.32215\bin\Hostx64\x64"
$sdk     = "$base\Platforms\6.4.3\Windows.platform\Developer\SDKs\Windows.sdk"
$swift   = "$base\Toolchains\6.4.3+Asserts\usr\bin\swift.exe"

# 3) Critical environment
$env:SDKROOT = $sdk
$env:PATH    = "$base\Runtimes\6.4.3\usr\bin;$msvcBin;" + $env:PATH

Set-Location "C:\WorkBuddy\Starcraft IPad Edition\Verification\SwiftSharedCoreProbe"

"=== Swift version ==="
& $swift --version
if ($LASTEXITCODE -ne 0) { "FAIL: Swift not runnable"; exit 1 }

"=== [1/2] swift build ==="
& $swift build 2>&1 | Out-String
if ($LASTEXITCODE -ne 0) { "RESULT: BUILD FAILED"; exit 1 }

"=== [2/2] swift test ==="
& $swift test 2>&1 | Out-String
if ($LASTEXITCODE -ne 0) { "RESULT: TEST FAILED"; exit 1 }

"============================================================"
" [RESULT] BUILD + TEST PASSED on Windows"
" Swift SharedCore is compilable and testable on Windows."
"============================================================"
