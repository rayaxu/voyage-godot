$ErrorActionPreference = 'Stop'
$harness = $PSScriptRoot
$catalog = Join-Path (Split-Path (Split-Path $harness -Parent) -Parent) 'voyage-catalog'
$golden = Join-Path $harness 'md_golden\golden.json'
if (-not (Test-Path -LiteralPath $golden)) { throw 'Run capture_md_golden.py first.' }

$env:APPDATA = 'F:\dsh\tools\godot-appdata-r11w3'
New-Item -ItemType Directory -Force -Path $env:APPDATA | Out-Null
$godot = 'F:\dsh\tools\Godot_v4.5.2-stable_win64_console.exe'
$mirror = Join-Path $harness 'godot_mirror'
New-Item -ItemType Directory -Force -Path $mirror | Out-Null

if (-not (Test-Path -LiteralPath (Join-Path $catalog 'project.godot'))) {
    throw "Missing project.godot at $catalog."
}

Write-Host "Capturing directly from $catalog"
$harnessScript = Join-Path $harness 'capture_godot_mirror.gd'
$argsList = @('--path', $catalog, '--rendering-method', 'gl_compatibility',
    '--audio-driver', 'Dummy', '--resolution', '960x540', '--fixed-fps', '60',
    '--log-file', (Join-Path $harness 'godot_engine.log'), '--quit-after', '10800',
    '--script', $harnessScript, '--', $mirror)
# PowerShell 5.1 wraps native stderr in ErrorRecord during redirection.
$ErrorActionPreference = 'Continue'
& $godot @argsList *> (Join-Path $harness 'godot_capture.log')
$code = $LASTEXITCODE
$ErrorActionPreference = 'Stop'
Get-Content -LiteralPath (Join-Path $harness 'godot_capture.log') -Tail 28
if ($code -eq 0 -and -not (Select-String -LiteralPath (Join-Path $harness 'godot_capture.log') -SimpleMatch 'R11 captured 12/12 primary checkpoints' -Quiet)) {
    throw 'Capture exited before verifying all primary checkpoints.'
}
exit $code
