# Otto Baynes (奥托·斯宾诺拉) campaign QA

**PASS** on 2026-12-12. The live campaign ran from Title to Otto’s visible epilogue in 1,534.162 seconds (25 min 34 s). Godot printed `FAILURES: 0` and exited with code `0`. The bot verified all 27 stages in order, including `COMPLETE` in the London palace, and observed 36 distinct story scenes on the accepted-challenge route.

| Check | Verified result |
| --- | --- |
| Ending | `epilogue=true`, captain `otto`, visible `epilogue_otto.png`, phase 0 → 1 via `跳至下一幕` |
| Sailing | 2,052 elapsed days, 1,300 sea days, 22 distinct ports, 277 dockings, 0 departure retries |
| Water mask | 250,844 samples, **0 land overlaps** |
| Save → Title → reload | 4 successful continuity comparisons |
| Combat | 4 story battles won, Matthew duel won |
| Fame | Adventure 50,000 · Piracy 32,052 · Trade 0 |
| Cash | 773,281 gold |
| Guild | 186 of 186 debt commissions returned on time |

No shared runtime defect blocked this run. No changes were made to `voyage-catalog/otto_story.gd` or any other runtime file. Only the Otto bot and this report were created in the project.

## Reproduction

Run in PowerShell from `F:\dsh\voyage-godot`. Use Godot 4.5.2 and keep the Otto directory exclusive to this worker. A new game replaces any earlier run in that directory through the in-game confirmation dialog.

```powershell
$env:APPDATA = "F:\dsh\tools\godot-appdata-bot-otto"
New-Item -ItemType Directory -Force -Path $env:APPDATA | Out-Null
& "F:\dsh\tools\Godot_v4.5.2-stable_win64_console.exe" --headless --fixed-fps 60 --disable-crash-handler --path "F:\dsh\voyage-godot\voyage-catalog" --log-file "F:\dsh\tools\godot-appdata-bot-otto\otto-campaign.log" --script "F:\dsh\voyage-godot\work\asset-audit\otto_full_campaign_bot_qa.gd"
Write-Output "EXIT=$LASTEXITCODE"
```

The [Otto bot](otto_full_campaign_bot_qa.gd) checks both `APPDATA` and Godot’s resolved `user://` before mounting the title. The project’s [main scene](../../voyage-catalog/opening.tscn) mounts [opening_view.gd](../../voyage-catalog/opening_view.gd). There is no separate `opening_view.tscn`.

## Test method

- The bot inherits the [João QA driver](joao_full_campaign_bot_qa.gd) for viewport events, walking, real-time chart navigation, provisioning, sleeping, trading, hiring, Guild visits, and save controls. The game runs at its own 2× setting.
- Each save check uses the command menu, verifies the manual-save receipt, returns to Title with the game unloaded, loads the manual slot, and compares the captain, story, location, clocks, fame, money, inventory, ships, officers, cargo, provisions, rations, and active Guild job.
- The bot samples the visible ship at every physics frame against the live water mask. It records observed stages and scene names, and checks London slot 5 during the final audience. It requires the visible Otto artwork at phase 0 and a click on `跳至下一幕` that reaches phase 1.
- The route uses the story-provided Bacchus. It earns the first 2,152 piracy fame through Loyola’s battle and victory dialogue. It then takes bank referrals from the Venice Guild. Each on-time return of principal adds 150 piracy fame, 300 adventure fame up to the cap, and 5,000 gold. The bot compares the actual changes with the [Guild terms](../../voyage-catalog/guild_jobs.gd#L5) and [settlement code](../../voyage-catalog/joao_opening.gd#L5076).

## Campaign evidence

| In-game day | Observed event |
| ---: | --- |
| 0 | Confirmed 奥托·斯宾诺拉 in the captain selector. Received the English permit and Simpleton in London. Won the tavern duel and recruited Matthew. First manual reload passed. |
| 7 | Took command of Bacchus in Seville, received 10,000 gold at launch, defeated Loyola and repaired the ship. Second manual reload passed. |
| 27 | Sold the 12 boxes of ceramics bought in Seville for 1,368 gold. Venice paid 1,572 gold, a 204-gold trading profit. The trade awarded no Trade Fame. |
| 123 | Fitted the dragon figurehead through the Venice shipyard. |
| 229 · 980 · 1,332 · 1,905 | Crossed the four piracy thresholds with 5,002, 15,052, 20,002 and 30,052 fame on jobs 19, 86, 119 and 186 respectively. |
| 1,929–1,930 | Heard the ghost story and visited the pier and market in London. Met Catalina at the agreed time and bargained for intelligence at 5,000 gold. Two pier visits advanced `REPORT` and `ROYAL_ORDER`. Received the King’s orders and the Guild briefing. Third manual reload preserved the Nantes target. Hired 10 sailors, bringing the crew to 160, and paid 25,200 gold for the Bacchus refit. |
| 1,935 · 1,963 | Won the Armada encounters off Nantes and Santo Domingo, each worth 1,000 piracy fame. The Caribbean lead was recorded. |
| 1,971–1,975 | Spared the fleet at the Amazon and entered `CHALLENGE` at Cayenne. The saved story shows zero promise warnings and no penalty. |
| 2,015 | Accepted the challenge in Bordeaux. Fourth manual reload preserved the appointment. Triggered deployment at the inn and used its wait action. |
| 2,045 | Defeated the final flagship off Bordeaux on the appointed day and reached `HOMECOMING`. |
| 2,052 | Completed the audience in London and verified both epilogue phases. The final autosave independently recorded `captain_id=otto`, `location=port_29_room`, `seville_slot=5` and `otto.stage=26` (`COMPLETE`). |

The final autosave recorded 283 surveyed cells and 22 sightings. There were no village reports or cartographer payouts. All four story victories used the live tactical menu. The bot took the bargain and accepted-challenge branches and kept the promise at the Amazon. Mutually exclusive alternatives were outside this playthrough.

## Recorded output

The run log is `F:\dsh\tools\godot-appdata-bot-otto\otto-campaign.log`. It contains no Godot warnings, script errors, or failed assertions. The ledger and failure count below are from that log. PowerShell captured the process exit code. Later runs can vary with weather, visits, duel draws and Guild offers.

```text
LEDGER {"adventure_fame":50000,"battles_won":["FIRST_BATTLE / 贝尔纳多·洛约拉的舰队","ARMADA_ONE / 西班牙无敌舰队","ARMADA_TWO / 西班牙无敌舰队","LAST_BATTLE / 埃泽基尔的旗舰"],"captain":"otto","days_elapsed":2052,"departure_retries":0,"duels_lost":[],"duels_won":["matthew"],"ending_at_london_palace":true,"epilogue":true,"gold":773281,"guild_jobs_completed":186,"land_overlaps":0,"on_time":186,"phase":1,"piracy_fame":32052,"ports":[29,1,11,13,9,5,10,16,15,18,14,22,12,0,28,57,63,56,48,45,58,27],"sailors_hired":10,"saves_verified":["London after Matthew joins","Seville after Loyola","London orders and Nantes target","Bordeaux challenge accepted"],"stages":["AUDIENCE","YARD","PIER","MATTHEW","SCOUT","SEVILLE","STEAL","LAUNCH","PURSUER","FIRST_BATTLE","FIVE_THOUSAND","GHOST","MARKET","MEETING","INTELLIGENCE","REPORT","ROYAL_ORDER","GUILD","ARMADA_ONE","ARMADA_TWO","INTERCESSION","THIRTY_THOUSAND","CHALLENGE","APPOINTMENT","LAST_BATTLE","HOMECOMING","COMPLETE"],"story_scenes":{"otto_story.gd/accepted_challenge":true,"otto_story.gd/amazon_reminder":true,"otto_story.gd/armada_one":true,"otto_story.gd/armada_two":true,"otto_story.gd/audience":true,"otto_story.gd/bacchus":true,"otto_story.gd/bargain":true,"otto_story.gd/caribbean_tip":true,"otto_story.gd/challenge":true,"otto_story.gd/commission":true,"otto_story.gd/deployment":true,"otto_story.gd/domingo_reminder":true,"otto_story.gd/ending":true,"otto_story.gd/ghost":true,"otto_story.gd/ghost_story":true,"otto_story.gd/guild":true,"otto_story.gd/last_encounter":true,"otto_story.gd/last_victory":true,"otto_story.gd/launch":true,"otto_story.gd/market":true,"otto_story.gd/matthew":true,"otto_story.gd/matthew_joins":true,"otto_story.gd/matthew_win":true,"otto_story.gd/meeting":true,"otto_story.gd/meeting_early":true,"otto_story.gd/nantes_reminder":true,"otto_story.gd/offer":true,"otto_story.gd/offer_intro":true,"otto_story.gd/pier":true,"otto_story.gd/pursuer":true,"otto_story.gd/royal_order":true,"otto_story.gd/scout":true,"otto_story.gd/seville":true,"otto_story.gd/simpleton":true,"otto_story.gd/spare":true,"otto_story.gd/victory":true},"trade_fame":0,"trades":[{"gold_delta":-1368,"good":42,"port":1,"side":"buy","units":12},{"gold_delta":1572,"items":[{"boxes":12,"gross_gold":1572,"id":42,"lots":[{"price":131,"ship":0,"units":12}],"name":"陶瓷器","total_gold":1572}],"port":13,"side":"sell_all","units":12}],"wall_seconds":1534.162,"water_samples":250844}
FAILURES: 0
EXIT=0
```
