# Export real SharedCore frame snapshots for the Phase 7 visual preview.
$ErrorActionPreference = 'Continue'
. "$PSScriptRoot\swift_env.ps1"
Initialize-SwiftEnv

$root = Split-Path $PSScriptRoot -Parent
Set-Location "$root\Tools\FrameExporter"

$log = "$root\Documentation\BuildReports\frame_exporter.log"
& $script:SwiftExe run -j 1 FrameExporter "$root\Data" "$root\Documentation\BuildReports\phase7_frames.json" 2>&1 | Out-File -FilePath $log -Encoding utf8
$code = $LASTEXITCODE
if ($code -eq 0) { "=== EXPORT PASSED ===" }
else { "=== EXPORT FAILED (exit $code) ===" }
exit $code
