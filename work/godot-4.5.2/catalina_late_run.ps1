param(
    [string[]]$Segments = @('tip', 'lucia', 'perot', 'fame15', 'massawa', 'south', 'fin', 'reload-ending'),
    [string]$TestDirectory,
    [switch]$FromTitle
)
$ErrorActionPreference = 'Stop'
$project = (Resolve-Path (Join-Path $PSScriptRoot '../../voyage-catalog')).Path
if (-not $TestDirectory) {
    $TestDirectory = Join-Path $PSScriptRoot ('catalina-late-qa-' + [guid]::NewGuid())
}
$slotDirectory = Join-Path $TestDirectory 'slots'
if (-not (Test-Path $slotDirectory)) {
    New-Item -ItemType Directory $slotDirectory -Force | Out-Null
    if (-not $FromTitle) {
        $source = Join-Path $PSScriptRoot 'catalina-live-462b957b-1641-4ddf-8081-e2a5a4d50fbf/slots/joao-manual-0.json'
        Copy-Item -LiteralPath $source -Destination $slotDirectory
    }
}
$opening = @('first-warrant', 'chases', 'bordeaux', '8000')
if ($FromTitle) {
    if (Get-ChildItem -LiteralPath $slotDirectory -File -Filter '*.json') {
        throw "FromTitle requires an empty slot directory: $slotDirectory"
    }
    $Segments = $opening + $Segments
}
Write-Output "Catalina test directory $TestDirectory"
$env:APPDATA = $TestDirectory
$env:LOCALAPPDATA = $TestDirectory
$env:VOYAGE_TEST_SLOT_DIR = $slotDirectory
$godot = Join-Path $PSScriptRoot 'Godot_v4.5.2-stable_win64_console.exe'
foreach ($segment in $Segments) {
    $script = if ($segment -in $opening) {
        Join-Path $PSScriptRoot 'catalina_fleet_playthrough.gd'
    } else {
        Join-Path $PSScriptRoot 'catalina_late_playthrough.gd'
    }
    $env:VOYAGE_CATALINA_TEST_SEGMENT = $segment
    $log = Join-Path $TestDirectory "$segment.log"
    & $godot --headless --path $project --script $script --log-file $log
    if ($LASTEXITCODE -ne 0 -or (Select-String -LiteralPath $log -Pattern '^SCRIPT ERROR:' -Quiet)) {
        throw "Segment $segment failed. Read $log."
    }
}
