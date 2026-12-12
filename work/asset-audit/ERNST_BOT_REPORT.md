# Ernst von Bohr campaign QA

**PASS** · `epilogue=true` · `FAILURES: 0` · `EXIT=0`

The zero-cheat run went from Title through all 14 Ernst stages to Chang'an and the ending. It took 1,224 game days and 987.54 seconds of wall time. All 3 manual saves survived a return to Title and reload. The ship stayed on water across 114,544 samples with **zero land overlaps**.

## Reproduction

Run in PowerShell. The script requires both `APPDATA` and Godot’s resolved user directory to be inside the dedicated Ernst profile. Repeating the run starts a new campaign and replaces that profile’s slots through the title menu.

```powershell
$env:APPDATA = "F:\dsh\tools\godot-appdata-bot-ernst"
New-Item -ItemType Directory -Force -Path $env:APPDATA | Out-Null
& "F:\dsh\tools\Godot_v4.5.2-stable_win64_console.exe" --headless --fixed-fps 60 --disable-crash-handler --path "F:\dsh\voyage-godot\voyage-catalog" --log-file "F:\dsh\tools\godot-appdata-bot-ernst\ernst-campaign.log" --script "F:\dsh\voyage-godot\work\asset-audit\ernst_full_campaign_bot_qa.gd"
"EXIT=$LASTEXITCODE"
```

## Coverage

- The [SceneTree bot](ernst_full_campaign_bot_qa.gd) mounts the project's [opening.tscn](../../voyage-catalog/opening.tscn), which uses [opening_view.gd](../../voyage-catalog/opening_view.gd). It selects Ernst, confirms the default name 恩斯特·洛佩斯, and plays the Amsterdam street dialogue.
- The bot sends mouse, wheel, and keyboard events to the live viewport. It never writes gameplay state or edits save files. It reads the model for route planning, market quotes, available commissions, and assertions. It uses the game's 2× toggle. The water route planner suggests chart clicks and helm directions. Each visible sea physics sample tests the actual ship position against the game's water mask.
- Each save check clicks manual save, verifies the receipt, returns to Title, confirms the active game has cleared, and loads the manual slot. The before and after snapshots cover Ernst's story and random state, crew, fleet, supplies, cargo, inventory, funds, clock, location, charts, discoveries, guild state, and fame.
- The game calls the companion whose family Ernst seeks 保拉 (`paula`). The ending check requires Chang'an, `COMPLETE`, a visible Ernst-specific texture in phase 0, and phase 1 with its caption after clicking `跳至下一幕`.

No runtime hard-lock occurred. Both `ernst_story.gd` and all shared runtime files are unchanged.

## Campaign evidence

The game awarded 42,305 adventure fame. The sum below was checked against the final ledger and individual commission receipts.

| Source | Evidence | Adventure fame |
| --- | --- | ---: |
| Mercator | 40 new sectors submitted for 3,200 gold | 200 |
| Sightings | 38 ports and villages spotted while sailing | 2,425 |
| Collector | 巨石阵 | 80 |
| Guild | 132 Venice commissions settled | 39,600 |
| **Total** | | **42,305** |

Ernst visited 40 distinct ports including Amsterdam, hired 4 sailors, and made 77 purchases of water and food. Buying 12 boxes of grain in Bordeaux and selling them in Seville netted 84 gold. His ending balance was 580,270 gold, with 19,800 piracy fame and 0 trade fame.

The run reached 20,000 fame on day 602 and 40,000 on day 1,165. Ernst visited the Madeira pier for publication and the academy, then asked about Zipang in Calicut and Cochin. The northeast clue at Hanoi’s pier unlocked Japan on day 1,214. Ernst sailed via Macau to Nagasaki. After hearing Paula’s memory at the inn, he received the Yellow Sea rumor on the first inquiry. The pier conversation about the Yellow River unlocked Chang’an. He entered the residence there with both companions aboard.

| Stage observed | Day | Location | Adventure fame | Gold |
| --- | ---: | --- | ---: | ---: |
| SEEK_MERCATOR | 0 | port_33 | 0 | 0 |
| AT_FIRST_PIER | 0 | port_33 | 0 | 5,000 |
| SURVEYING | 0 | port_33_room | 0 | 5,000 |
| WITH_PAULA | 208 | port_33_room | 5,280 | 39,174 |
| ATLAS_REPUTATION | 215 | madeira_room | 5,280 | 39,094 |
| ROYAL_ACADEMY | 1173 | madeira_room | 40,080 | 580,849 |
| ZIPANG_READY | 1173 | madeira_room | 40,080 | 580,849 |
| SEEK_ZIPANG | 1173 | madeira | 40,080 | 580,849 |
| VISIT_ZIPANG | 1214 | port_96_room | 41,505 | 580,270 |
| ASK_PAULA | 1220 | nagasaki | 42,030 | 580,270 |
| ASK_YELLOW_SEA | 1220 | nagasaki_room | 42,030 | 580,270 |
| TRACE_YELLOW_RIVER | 1220 | nagasaki_room | 42,030 | 580,270 |
| FIND_HOME | 1220 | nagasaki_room | 42,030 | 580,270 |
| COMPLETE | 1224 | port_97_room | 42,305 | 580,270 |

| Verified manual reload | Day | Location | Adventure fame | Gold |
| --- | ---: | --- | ---: | ---: |
| First pier and Mercator contract | 0 | port_33 | 0 | 5,000 |
| Amsterdam with Paula and Staten | 208 | port_33 | 5,280 | 39,174 |
| Venice after 40,000 Adventure Fame | 1165 | port_13 | 40,080 | 613,249 |

## Run record

The ledger uses port and village IDs. Each value in `story_scenes` is the highest one-based page seen in that scene. All 19 recorded scene page counts matched [Ernst's dialogue data](../../voyage-catalog/data/ernst_dialogue.json). Two optional branches did not occur. Ernst kept Mercator’s contract throughout, so no renewal was needed. The rumor succeeded immediately, so the unsuccessful inquiry did not play. Encounters and active villages can vary on a new game.

```text
LEDGER {"adventure_fame":42305,"chapters":["SEEK_MERCATOR","AT_FIRST_PIER","SURVEYING","WITH_PAULA","ATLAS_REPUTATION","ROYAL_ACADEMY","ZIPANG_READY","SEEK_ZIPANG","VISIT_ZIPANG","ASK_PAULA","ASK_YELLOW_SEA","TRACE_YELLOW_RIVER","FIND_HOME","COMPLETE"],"chart_reports":[{"cells":3,"fame":15,"gold":240},{"cells":37,"fame":185,"gold":2960}],"companions":["恩斯特·洛佩斯","斯塔滕","保拉"],"days_elapsed":1224,"departure_retries":0,"discoveries":{"findings":[130],"hospitality":0,"layout":"ernst","reports":[130],"sightings":[4,5,11,12,14,15,17,22,26,41,57,58,59,60,61,62,63,65,66,68,70,71,72,82,86,92,94,95,96,97,99,102,106,130,145,147,148,163],"village":-1},"epilogue":true,"epilogue_phase":1,"gold":580270,"guild_jobs_completed":132,"inn_nights":621,"land_overlaps":0,"piracy_fame":19800,"ports":[33,41,29,27,1,57,58,62,26,14,13,9,8,22,16,2,4,10,15,18,12,0,6,7,5,11,17,63,59,61,66,68,72,92,82,86,96,95,99,97],"provision_purchases":77,"sailors_hired":4,"saves_verified":["First pier and Mercator contract","Amsterdam with Paula and Staten","Venice after 40,000 Adventure Fame"],"storm_oils_used":0,"story_scenes":{"academy":3,"atlas_publication":3,"atlas_reputation":3,"chang_an":13,"contract":26,"departure_reminder":2,"epilogue":6,"first_pier":13,"paula":17,"paula_memory":12,"report":1,"report_with_paula":5,"workshop_hint":4,"yellow_river":6,"yellow_sea_rumor":4,"zipang_arrival":4,"zipang_dream":7,"zipang_northeast":3,"zipang_unknown":2},"street_dialogue":["到阿姆斯特丹了。","先去拜访墨卡托先生吧。"],"surveyed":419,"trade_fame":0,"trades":[{"gold_delta":-288,"good":13,"port":27,"side":"buy","units":12},{"gold_delta":372,"items":[{"boxes":12,"gross_gold":372,"id":13,"lots":[{"price":31,"ship":0,"units":12}],"name":"谷物","total_gold":372}],"port":1,"side":"sell_all","units":12}],"villages_visited":[130],"wall_seconds":987.54,"water_samples":114544}
FAILURES: 0
EXIT=0
```

The log is `F:\dsh\tools\godot-appdata-bot-ernst\ernst-campaign.log`. Its SHA-256 for this run is `d96b2538eef4bafbd42f8f4cf84c37aaff8622271cc846ad9603ff463538d9be`. The script SHA-256 is `b4b13f0e76aeca76659d04f0e9f729fef8c6a439c95409d08982771b72a3283f`.
