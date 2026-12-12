# Pietro Conti campaign QA

**PASS on 2026-12-12.** The [Pietro bot](pietro_full_campaign_bot_qa.gd) completed one fresh Title-to-ending run in Godot 4.5.2. All 17 stage values appeared in order from `CREDITORS` (0) to `COMPLETE` (16). The visible `epilogue_pietro.png` artwork and the live skip from phase 0 to phase 1 passed. The process returned `epilogue=true`, `FAILURES: 0` and `EXIT=0`.

| Measure | Observed result |
| --- | --- |
| Elapsed time | 1,304 game days and 932.613 wall seconds (15 min 32.613 s) |
| Fame | 40,290 adventure, 7,950 piracy, 50 trade |
| Gold | 472,096 cash and 0 bank balance |
| Navigation | 39 distinct ports, 68 sightings, 202,314 water samples, **0 land overlaps** |
| Exploration | 22 villages explored, 22 findings reported, 745 sectors reported in two visits |
| Economy | 1 letter and 53 debt commissions settled, 228 net profit on 12 boxes of salt |
| Fleet | 60 sailors hired over the voyage, 190 successful provisioning actions, 241 inn nights, 0 departure retries |
| Continuity | 3 manual save → Title → manual load comparisons passed |
| Story | 25 observed scenes including the opening street replay and final diary. Both treasure searches and both Japan flags verified. |

## Reproduction

Run from `F:\dsh\voyage-godot` with PowerShell. The bot checks both `APPDATA` and Godot's resolved user directory before opening the game. It uses the project's main scene `res://opening.tscn`, which attaches `res://opening_view.gd`. The default name on the Pietro card is `皮耶特罗·康迪` in this build.

```powershell
$env:APPDATA = "F:\dsh\tools\godot-appdata-bot-pietro"
New-Item -ItemType Directory -Force -Path $env:APPDATA | Out-Null
& "F:\dsh\tools\Godot_v4.5.2-stable_win64_console.exe" --headless --fixed-fps 60 --disable-crash-handler --path "F:\dsh\voyage-godot\voyage-catalog" --log-file "F:\dsh\tools\godot-appdata-bot-pietro\pietro-campaign.log" --script "F:\dsh\voyage-godot\work\asset-audit\pietro_full_campaign_bot_qa.gd"
"EXIT=$LASTEXITCODE"
```

The run starts a new game. Existing saves in the isolated Pietro profile can be replaced through the game's confirmation dialog. Look for the final `LEDGER`, `FAILURES`, and PowerShell exit code. The live log is `F:\dsh\tools\godot-appdata-bot-pietro\pietro-campaign.log`.

## Controls and verification

The bot sends mouse, keyboard, and wheel events through the viewport. It uses the directory to walk to buildings, approaches the guild clerk on foot, sleeps at the inn for opening hours, and uses the in-game 2× button. It plans routes with the water grid, clicks chart waypoints, steers narrow channels with movement keys and samples the two-by-two hull on visible sea physics frames. It reads the randomized treasure locations from the held maps and checks each map picture before using the shore menu to camp and search.

The manual save checks compare the captain, location, clock, cash, bank, fleet, officers, cargo, inventory, stores, story state, map layout, discoveries, patron, chart and fame before saving and immediately after loading through Title. The ending check requires the visible Pietro picture at phase 0, the live `跳至下一幕` button and a visible caption at phase 1.

## Campaign evidence

Log lines below refer to the passing run. Story destinations and map coordinates can change with each new game. This run took the discount branch. The alternate full-price purchase and optional contract renewal were outside this route.

| Game day | Live milestone | Log lines |
| --- | --- | --- |
| 0–5 | Selected Pietro, confirmed the default name, played the Genoa street scene, visited the creditors, bank, church and inn, and met Camilo. Lisbon sponsorship cleared the 1,000 debt and provided 5,000 gold. | 3–32 |
| 5, 10, 554 | Reloaded after sponsorship, with cargo in Seville, and with the guardian destination and survey payments recorded in Venice. | 32, 44, 507 |
| 285–294 | Learned cartography, signed in Venice and fitted the dragon figurehead. Negotiated the map in Madeira for 1,000 gold. | 276–291 |
| 352–353 | Found the golden medal southeast of the ship at (854, 390). Chang’an port office triggered the medal scene. | 331–335 |
| 418 | Entered Lisbon slot 7 with 12,675 Adventure Fame, accepted the commission and visited the port office. | 378–383 |
| 487–602 | Followed the Aden tavern rumor to Beirut slot 11, then the guardian in Basra slot 1. Entered `FIND_STAFF`. | 448, 479, 541–542 |
| 661–713 | Found the staff at (1946, 590) from Margarita and handed it over at Massawa slot 1. Entered `ZIPANG_MESSAGE`. | 582, 622–623 |
| 554, 990 | Submitted 348 and 397 new chart sectors at the Venice workshop. | 505, 878 |
| 1,146 | Ali delivered the message in Venice slot 3 at 40,090 Adventure Fame. Entered `JAPAN`. | 989 |
| 1,203–1,205 | Nagasaki and Sakai slot 3 triggered `first_japan` and `ernst`. Both Japan flags were set. Entered `RESCUE`. | 1,032, 1,038 |
| 1,280 | The roll led to Caracas (42), slot 3. The rescue opened `HOME`. | 1,087 |
| 1,304 | Lisbon (0), slot 7 played `ending` and `diary`. Verified `COMPLETE`, the visible Pietro epilogue, then phase 1 and its caption. | 1,106–1,112 |

## Changes and scope

Only the bot and this report were created. **No changes to `voyage-catalog/pietro_story.gd` or any shared runtime file.** No shared hard-lock was observed on the completed route. The bot uses the normal Tab and Enter focus sequence for shore actions because the lower part of an expanded map can be clipped. A separate diagnostic confirmed that control path before the fresh passing run. All gameplay state changes came from the live UI. The log and ledger below cover only the final run.

## Recorded output

Godot wrote the following two lines at the end of its log. PowerShell printed `EXIT=0` after Godot returned.

```text
LEDGER {"adventure_fame":40290,"bank":0,"captain":"pietro","chart_reports":2,"companions":["皮耶特罗·康迪","卡米洛"],"days_elapsed":1304,"departure_retries":0,"discoveries":{"findings":[132,139,140,142,147,151,158,160,162,166,167,175,182,184,202,204,205,210,211,214,215,223],"hospitality":0,"layout":"pietro","reports":[132,139,140,142,147,151,158,160,162,166,167,175,182,184,202,204,205,210,211,214,215,223],"sightings":[12,14,20,26,42,45,52,53,55,56,57,58,59,61,62,63,64,66,67,68,70,71,72,73,74,76,77,79,80,83,84,86,87,88,89,90,91,93,94,95,97,98,99,102,128,131,132,139,140,142,147,151,158,160,162,166,167,175,182,184,202,204,205,210,211,214,215,223],"village":-1},"epilogue":true,"epilogue_phase":1,"gold":472096,"guild_jobs_completed":54,"inn_nights":241,"land_overlaps":0,"patron_reports":22,"pietro":{"fortune":20,"guardian":76,"japan":3,"page":0,"port":-1,"rescue":42,"scene":"","seed":3718050389,"slot":-1,"stage":16,"tavern":72},"piracy_fame":7950,"ports":[8,0,1,3,13,9,16,10,26,57,63,59,61,66,67,83,90,95,97,64,72,20,18,76,56,45,74,77,93,91,89,88,87,99,55,52,53,98,42],"provisions":190,"sailors_hired":60,"saves_verified":["Lisbon sponsorship","cargo at Seville","guardian destination and survey receipts"],"sea_rations_checked":true,"ships":[{"ammo":0,"can_refit":false,"crew":24,"crew_max":30,"figure":7,"gun_kind":"demi_cannon","gunports":20,"guns":0,"hold":80,"hull":96,"hull_max":96,"id":"flagship","installed_gun_kind":"","maximum_crew":30,"maximum_gunports":20,"minimum_crew":30,"name":"猎鹰号","occupied":76,"propulsion":75,"rudder":90,"type":""}],"stages":[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16],"storm_oils_used":0,"story_scenes":{"ali":true,"camilo":true,"commission":true,"debt":true,"debt_bank":true,"debt_church":true,"debt_inn":true,"delivery":true,"diary":true,"discount":true,"discount_origin":true,"ending":true,"ernst":true,"first_departure":true,"first_japan":true,"fortune":true,"guardian":true,"medal":true,"pietro_genoa_opening_street":true,"price":true,"rescue":true,"rumor":true,"sale":true,"sponsor":true,"staff_departure":true},"trade_fame":50,"trade_net":228,"trade_proceeds":768,"trades":[{"gold_delta":-540,"good":16,"port":0,"side":"buy","units":12},{"gold_delta":768,"items":[{"boxes":12,"gross_gold":768,"id":16,"lots":[{"price":64,"ship":0,"units":12}],"name":"岩盐","total_gold":768}],"port":1,"side":"sell_all","units":12}],"treasure":[{"base":97,"direction":"东南","item":"黄金徽章","site":[854,390]},{"base":45,"direction":"东南","item":"圣者之杖","site":[1946,590]}],"villages_visited":[140,139,142,147,132,151,158,202,204,205,210,211,214,215,223,166,160,162,175,182,167,184],"wall_seconds":932.613,"water_samples":202314}
FAILURES: 0
```

SHA-256 of the passing bot is `50F78979A70E6245116ECB489587A237621FDC1F8EB95E752909553CF6743631`. SHA-256 of the passing log is `74C36907022F8FD27A407C3DEEE5D0443AA99344A09C2AB6B153802DE03D917B`.
