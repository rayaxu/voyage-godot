$ErrorActionPreference = 'Continue'
$env:APPDATA = 'F:\dsh\tools\godot-appdata'
$godot = 'F:\dsh\tools\Godot_v4.5.2-stable_win64_console.exe'
$root = 'F:\dsh\voyage-godot'
$log = Join-Path $env:APPDATA ("regression-{0}.log" -f (Get-Date -Format 'yyyy-MM-dd-HHmmss'))
"# regression run $(Get-Date -Format o)" | Set-Content -Path $log -Encoding utf8
$failed = 0

Push-Location $root
try {
    $smoke = & $godot --headless --path voyage-catalog --quit-after 120 2>&1
    $code = $LASTEXITCODE
    "## smoke --quit-after 120" | Add-Content -Path $log -Encoding utf8
    $smoke | Add-Content -Path $log -Encoding utf8
    "exit=$code" | Add-Content -Path $log -Encoding utf8
    if ($code -ne 0) { $failed++ }

    $scripts = @(
        'work/voyage-finale-prize/prize_qa.gd',
        'work/asset-audit/six_line_save_qa.gd',
        'work/asset-audit/discovery_qa.gd',
        'work/asset-audit/battle_fx_qa.gd',
        'work/asset-audit/battle_ship_qa.gd',
        'work/asset-audit/hud_wiring_qa.gd',
        'work/asset-audit/portrait_qa.gd',
        'work/asset-audit/port_ui_qa.gd',
        'work/asset-audit/port_ui_bridge_qa.gd',
        'work/asset-audit/port_ui_mount_qa.gd',
        'work/asset-audit/port_ui_touch_qa.gd',
        'work/asset-audit/port_dock_qa.gd',
        'work/asset-audit/port_transition_qa.gd',
        'work/asset-audit/interior_ui_qa.gd',
        'work/asset-audit/crt_shader_qa.gd',
        'work/asset-audit/story_zh_qa.gd',
        'work/asset-audit/story_playthrough_qa.gd',
        'work/asset-audit/otto_opening_qa.gd',
        'work/asset-audit/ernst_dialogue_qa.gd',
        'work/asset-audit/pietro_dialogue_qa.gd',
        'work/asset-audit/catalina_dialogue_qa.gd',
        'work/asset-audit/ali_dialogue_qa.gd',
        'work/asset-audit/joao_dialogue_qa.gd',
        'work/asset-audit/guild_court_dialogue_qa.gd',
        'work/asset-audit/ship_art_qa.gd',
        'work/dos-reference/daily_qa.gd',
        'work/dos-reference/daily_wiring_qa.gd',
        'work/sfx/sfx_qa.gd',
        'work/sfx/sea_hazard_sfx_qa.gd',
        'work/godot-4.5.2/trade_atomicity_qa.gd',
        'work/godot-4.5.2/fleet_tracking_qa.gd'
    )
    $rendered = @('work/asset-audit/interior_ui_qa.gd', 'work/asset-audit/crt_shader_qa.gd')
    foreach ($script in $scripts) {
        $path = Join-Path $root $script
        $displayArgs = if ($script -in $rendered) {
            @('--rendering-method', 'gl_compatibility', '--audio-driver', 'Dummy')
        } else {
            @('--headless')
        }
        $out = & $godot @displayArgs --path voyage-catalog --script $path 2>&1
        $code = $LASTEXITCODE
        "## $script exit=$code" | Add-Content -Path $log -Encoding utf8
        if ($code -ne 0) { $failed++ }
        $out | Add-Content -Path $log -Encoding utf8
    }
}
finally {
    Pop-Location
}
"done $(Get-Date -Format o)" | Add-Content -Path $log -Encoding utf8
Write-Output ("{0}/{1} passed. Log saved to {2}" -f ($scripts.Count + 1 - $failed), ($scripts.Count + 1), $log)
if ($failed -gt 0) { exit 1 }
