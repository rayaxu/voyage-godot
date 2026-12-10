$ErrorActionPreference = 'Continue'
$env:APPDATA = 'F:\dsh\tools\godot-appdata'
$godot = 'F:\dsh\tools\Godot_v4.5.2-stable_win64_console.exe'
$root = 'F:\dsh\voyage-godot'
$log = Join-Path $root 'work\regression-2026-12-09.log'
"# regression run $(Get-Date -Format o)" | Set-Content -Path $log -Encoding utf8

Push-Location $root
try {
    $smoke = & $godot --headless --path voyage-catalog --quit-after 120 2>&1
    "## smoke --quit-after 120" | Add-Content -Path $log -Encoding utf8
    ($smoke | Select-Object -Last 25) | Add-Content -Path $log -Encoding utf8
    "exit=$LASTEXITCODE" | Add-Content -Path $log -Encoding utf8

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
        'work/asset-audit/story_zh_qa.gd',
        'work/asset-audit/story_playthrough_qa.gd',
        'work/asset-audit/otto_opening_qa.gd',
        'work/asset-audit/ernst_dialogue_qa.gd',
        'work/asset-audit/ship_art_qa.gd',
        'work/dos-reference/daily_qa.gd',
        'work/dos-reference/daily_wiring_qa.gd',
        'work/sfx/sfx_qa.gd',
        'work/sfx/sea_hazard_sfx_qa.gd',
        'work/godot-4.5.2/trade_atomicity_qa.gd',
        'work/godot-4.5.2/fleet_tracking_qa.gd'
    )
    foreach ($script in $scripts) {
        $path = Join-Path $root $script
        $out = & $godot --headless --path voyage-catalog --script $path 2>&1
        "## $script exit=$LASTEXITCODE" | Add-Content -Path $log -Encoding utf8
        ($out | Select-Object -Last 12) | Add-Content -Path $log -Encoding utf8
    }
}
finally {
    Pop-Location
}
"done $(Get-Date -Format o)" | Add-Content -Path $log -Encoding utf8
