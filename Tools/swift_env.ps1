# Shared environment config for build.ps1 / test.ps1 / check_environment.ps1.
# Sets up Swift 6.4.3 on Windows: SDKROOT, PATH, proxy variable cleanup.
# NOTE: PowerShell 5.1 reads UTF-8 (no BOM) as GBK; CJK bytes corrupt parsing.
#       All comments and output here are ASCII on purpose.

$script:SwiftBase    = "C:\Users\System32\AppData\Local\Programs\Swift"
$script:SwiftVersion = "6.4.3"
$script:ToolchainDir = "$script:SwiftBase\Toolchains\$($script:SwiftVersion)+Asserts"
$script:RuntimeDir   = "$script:SwiftBase\Runtimes\$($script:SwiftVersion)\usr\bin"
$script:SDKRoot      = "$script:SwiftBase\Platforms\$($script:SwiftVersion)\Windows.platform\Developer\SDKs\Windows.sdk"
$script:MSVCDir      = "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Tools\MSVC\14.35.32215\bin\Hostx64\x64"
$script:SwiftExe     = "$script:ToolchainDir\usr\bin\swift.exe"

function Initialize-SwiftEnv {
    # Clear case-duplicate proxy vars. Swift on Windows is case-insensitive to
    # env var names; HTTP_PROXY + http_proxy both present causes a fatal crash.
    # Use .NET API: PowerShell 5.1 Remove-Item Env: fails on case-duplicate keys.
    foreach ($n in @('http_proxy','https_proxy','HTTP_PROXY','HTTPS_PROXY','all_proxy','ALL_PROXY')) {
        [System.Environment]::SetEnvironmentVariable($n, $null, 'Process')
    }

    # Critical env vars via .NET API to avoid the Env: provider case issue.
    [System.Environment]::SetEnvironmentVariable('SDKROOT', $script:SDKRoot, 'Process')
    $newPath = "$script:RuntimeDir;$script:MSVCDir;" + [System.Environment]::GetEnvironmentVariable('PATH', 'Process')
    [System.Environment]::SetEnvironmentVariable('PATH', $newPath, 'Process')

    # Sync PowerShell $env: view for later use in this process.
    $env:SDKROOT = $script:SDKRoot
    $env:PATH    = $newPath
}
