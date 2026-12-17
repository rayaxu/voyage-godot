param([string]$GodotAppData = 'F:\dsh\tools\godot-appdata-r13')

$ErrorActionPreference = 'Continue'
$env:APPDATA = $GodotAppData
New-Item -ItemType Directory -Path $env:APPDATA -Force -ErrorAction Stop | Out-Null
$godot = 'F:\dsh\tools\Godot_v4.5.2-stable_win64_console.exe'
$root = 'F:\dsh\voyage-godot'
$log = Join-Path $env:APPDATA ("regression-{0}.log" -f (Get-Date -Format 'yyyy-MM-dd-HHmmss'))
"# regression run $(Get-Date -Format o)" | Set-Content -Path $log -Encoding utf8
$failed = 0

Push-Location $root
try {
    $smoke = & $godot --headless --path voyage-catalog --quit-after 120 2>&1
    $code = $LASTEXITCODE
    $smokeFailed = $code -ne 0 -or ($smoke | Select-String -Pattern '^SCRIPT ERROR:' -Quiet)
    "## smoke --quit-after 120" | Add-Content -Path $log -Encoding utf8
    $smoke | Add-Content -Path $log -Encoding utf8
    "exit=$code failed=$smokeFailed" | Add-Content -Path $log -Encoding utf8
    if ($smokeFailed) { $failed++ }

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
        'work/asset-audit/port_walk_touch_qa.gd',
        'work/asset-audit/port_dock_qa.gd',
        'work/asset-audit/port_transition_qa.gd',
        'work/asset-audit/md_port_rules_qa.gd',
        'work/asset-audit/rpg_stage_qa.gd',
        'work/asset-audit/mobile_ux_qa.gd',
        'work/asset-audit/live_rpg_e2e_qa.gd',
        'work/asset-audit/interior_ui_qa.gd',
        'work/asset-audit/officer_shipyard_qa.gd',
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
        'work/asset-audit/sea_battle_polish_qa.gd',
        'work/dos-reference/daily_qa.gd',
        'work/dos-reference/daily_wiring_qa.gd',
        'work/sfx/sfx_qa.gd',
        'work/sfx/sea_hazard_sfx_qa.gd',
        'work/godot-4.5.2/trade_atomicity_qa.gd',
        'work/godot-4.5.2/fleet_tracking_qa.gd',
        'work/asset-audit/uw2_core_m1_qa.gd',
        'work/asset-audit/uw2_m2_facilities_qa.gd',
        'work/asset-audit/uw2_m3_sea_qa.gd',
        'work/asset-audit/uw2_m4_m5_qa.gd',
        'work/asset-audit/uw2_runtime_bridge_qa.gd',
        'work/asset-audit/m6_gameplay_panels_qa.gd',
        'voyage-catalog/tests/r8_rom_fidelity_qa.gd',
        'voyage-catalog/tests/r8_md_audio_qa.gd',
        'voyage-catalog/tests/r8_live_fleets_qa.gd',
        'voyage-catalog/tests/r8_dialogue_provision_icons_qa.gd',
        'voyage-catalog/tests/r8_hud_controls_qa.gd',
        'voyage-catalog/tests/r8_sea_shore_qa.gd',
        'voyage-catalog/tests/r9_missing_rooms_qa.gd',
        'voyage-catalog/tests/r10_menus_rooms_qa.gd',
        'voyage-catalog/tests/gamepad_qa.gd',
        'voyage-catalog/tests/r10_street_camera_palette_qa.gd',
        'voyage-catalog/tests/r10_facilities_clock_qa.gd',
        'voyage-catalog/tests/r10_sea_battle_parity_qa.gd',
        'voyage-catalog/tests/r12_joao_campaign_gates_qa.gd'
    )
    $liveQa = 'work/asset-audit/live_rpg_e2e_qa.gd'
    $renderModes = @{
        'work/asset-audit/port_ui_mount_qa.gd' = '--live-port-mount'
        'work/asset-audit/interior_ui_qa.gd' = '--live-interior-layout'
        'work/asset-audit/rpg_stage_qa.gd' = '--isolated-rpg-stage'
        'work/asset-audit/mobile_ux_qa.gd' = '--isolated-mobile-ux'
        'work/asset-audit/crt_shader_qa.gd' = '--isolated-crt'
    }
    $gpuScripts = @($liveQa, 'work/asset-audit/sea_battle_polish_qa.gd',
        'voyage-catalog/tests/r10_sea_battle_parity_qa.gd')
    foreach ($script in $scripts) {
        $mode = $renderModes[$script]
        $path = Join-Path $root $(if ($mode) { $liveQa } else { $script })
        $displayArgs = @('--headless')
        if (($mode -and $mode -ne '--live-port-mount') -or $script -in $gpuScripts) {
            $displayArgs = @('--rendering-method', 'gl_compatibility', '--audio-driver', 'Dummy')
        }
        if ($script -eq 'work/asset-audit/port_transition_qa.gd') {
            # The transition suite counts process frames, so use a stable headless delta.
            $displayArgs += @('--fixed-fps', '60')
        }
        $userArgs = if ($mode) { @('--', $mode) } else { @() }
        $out = & $godot @displayArgs --path voyage-catalog --script $path @userArgs 2>&1
        $code = $LASTEXITCODE
        $scriptFailed = $code -ne 0 -or ($out | Select-String -Pattern '^SCRIPT ERROR:|^FAIL\s|FAILURES:\s*[1-9]' -Quiet)
        $result = if ($scriptFailed) { 'FAIL' } else { 'PASS' }
        "$result $script exit=$code" | Add-Content -Path $log -Encoding utf8
        if ($scriptFailed) { $failed++ }
        $out | Add-Content -Path $log -Encoding utf8
    }
}
finally {
    Pop-Location
}
$total = $scripts.Count + 1
$summary = "{0}/{1} passed" -f ($total - $failed), $total
$exitCode = if ($failed -gt 0) { 1 } else { 0 }
"$summary (exit=$exitCode) $(Get-Date -Format o)" | Add-Content -Path $log -Encoding utf8
Write-Output "$summary (exit=$exitCode). Log saved to $log"
if ($failed -gt 0) { exit 1 }
exit 0
