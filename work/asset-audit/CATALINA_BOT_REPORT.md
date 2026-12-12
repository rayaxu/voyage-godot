# Catalina Erantzo · Live campaign QA

**PASS** · Godot 4.5.2 · 2026-12-12 · `epilogue=true` · `FAILURES: 0` · `EXIT=0`

A new game from Title reached all 45 Catalina stage IDs in order, from `YARD` (0) through `COMPLETE` (44). The bot observed 52 distinct story dialogue keys. The visible `EpilogueView` identified `catalina`, displayed `epilogue_catalina.png` at phase 0 and showed phase 1 with a visible caption after the bot clicked **跳至下一幕**.

| Verified measure | Result |
|---|---:|
| Elapsed game days | 673 |
| Wall time in seconds | 759.731 |
| Gold | 2,512,975 |
| Piracy fame | 31,238 |
| Adventure fame | 1,275 |
| Trade fame | 0 |
| Distinct ports | 18 |
| Naval wins | 48 |
| Duel wins, including Rudolf | 49 |
| Defeats followed by manual reload | 97 |
| Departure retries | 0 |
| Captured ships sold | 72 |
| Sailors hired | 130 |
| Manual save → Title → reload checks | 4 |
| Visible sea physics samples | 127,478 |
| Land overlaps | 0 |

## Reproduction

Run from PowerShell with the Catalina directory reserved for this process.

```powershell
$env:APPDATA = "F:\dsh\tools\godot-appdata-bot-catalina"
New-Item -ItemType Directory -Force -Path $env:APPDATA | Out-Null
& "F:\dsh\tools\Godot_v4.5.2-stable_win64_console.exe" --headless --fixed-fps 60 --disable-crash-handler --path "F:\dsh\voyage-godot\voyage-catalog" --log-file "F:\dsh\tools\godot-appdata-bot-catalina\catalina-campaign.log" --script "F:\dsh\voyage-godot\work\asset-audit\catalina_full_campaign_bot_qa.gd"
Write-Output "EXIT=$LASTEXITCODE"
exit $LASTEXITCODE
```

The project sets `res://opening.tscn` as the main scene. Its root uses `opening_view.gd`. The script checks `APPDATA` before mounting that scene and refuses a different folder. Use this dedicated directory for Catalina alone. A repeat run starts a new game and confirms the existing save replacement dialog if shown. Random encounters, weather, destinations, and duel results can change the totals.

## Playthrough evidence

- **Days 0–13.** Selected 卡特琳娜·艾兰茨 and confirmed the default name. Walked to the commander, received and equipped the inherited saber, and took command of 反叛号 with 120 crew. Sold its starting cargo for 10,400 gold. Used the provision counter and set water and food rations to 25% through Sea Commands. Won ordinary fleet encounters, triggered the warrant, and won both Spanish pursuits.
- **Days 13–392.** Patrolled the Atlantic entrance to the Mediterranean, sold unstaffed prizes, and hired replacement crew at the tavern. Reached 30,318 piracy fame by day 388 and fitted the dragon figurehead. Completed both sea passages between leads and visited the shipyard on the day of the third lead.
- **Days 395–503.** Followed Perot's lead from Lisbon to Nicosia, completed the six investigation steps, met Lucia in Lisbon, and visited Ceuta and Alexandria. Equipped half plate and defeated Perot on day 469. An ordinary fleet victory triggered the captive's testimony on day 501.
- **Days 571–649.** Cleared the Massawa, port office and city scenes. Won the Ottoman encounter on day 574. Reached Aksum on day 576 and the foreign inn on day 581 after five continuous sea days. Returned around Africa, repaired the flagship at Madeira and visited the Lisbon manor.
- **Days 667–673.** In Cayenne the bot completed `SOUTH_SEARCH`, won the Rudolf duel, and reached `COUNCIL`. At sea it contacted `ALLIES`, defeated Martinez after a manual retry, and advanced `MARTINEZ` to `COMPLETE`. The artwork and skip-button checks then passed.

## Controls and continuity

The bot sends mouse, wheel and keyboard events through the live viewport. It reads state for navigation, strategy, and assertions. It walks via the street directory, chooses visible chart waypoints with a water-route search, and uses the in-game 2× toggle. It does not write game stats, positions, inventory, story state or save data. Sea samples cover visible sailing frames, excluding scenes where the sea is hidden.

This run used ordinary fleet victories to earn piracy fame, real port sightings for adventure fame, and cargo sales, naval settlements and ship sales for funds. The cargo sale awarded no trade fame. No guild commission was needed or completed. The 48 naval victories comprise 43 ordinary fleets and five story battles. The 49 duel victories include those 48 battles and Rudolf. Defeats and manual retries remain in the ledger. The bot can let an ordinary fleet pass after repeated defeats.

Each continuity check clicked manual save, verified the success receipt, returned to Title, and reloaded the manual slot. It compared the captain name, story state, location, clock, balances, fame, roster, ships, cargo, inventory, stores and applicable sea state. The following independent checks were separate from battle retries.

| Checkpoint | Day | Gold | Piracy fame |
|---|---:|---:|---:|
| Seville after seizure | 0 | 0 | 0 |
| Spanish pursuit completed | 13 | 137,825 | 2,313 |
| Strait patrol completed | 388 | 2,217,095 | 30,318 |
| Captive's testimony | 503 | 2,516,065 | 31,238 |

## Runtime changes

No edits to `voyage-catalog/catalina_story.gd` or any shared runtime file. No shared hard-lock was observed.

## Captured output

The ledger and failure count below are copied from the successful log. PowerShell printed the process exit code.

```text
LEDGER {"adventure_fame":1275,"battle_retries":97,"battles_won":["md-05","md-06","md-59","西班牙舰队","西班牙舰队","md-05","md-05","md-28","md-06","md-06","md-05","md-34","md-06","md-56","md-06","md-05","md-06","md-05","md-39","md-06","md-05","md-08","md-08","md-05","md-57","md-58","md-38","md-08","md-06","md-04","md-37","md-26","md-65","md-06","md-04","md-43","md-46","md-06","md-04","md-23","md-53","md-06","md-04","md-25","佩罗的舰队","md-06","锡南的舰队","马丁内斯舰队"],"days_elapsed":673,"departure_retries":0,"duels_lost":["md-59","md-48","md-48","md-48","md-48","西班牙舰队","西班牙舰队","md-05","md-05","md-05","md-05","md-05","md-26","md-26","md-26","md-26","md-05","md-05","md-05","md-65","md-65","md-65","md-65","md-04","md-04","md-04","md-04","md-15","md-15","md-15","md-15","md-06","md-26","md-26","md-26","md-26","md-06","md-06","md-04","md-04","md-04","md-04","md-23","md-23","md-23","md-23","md-06","md-06","md-06","md-65","md-65","md-65","md-65","md-47","md-47","md-47","md-47","md-65","md-65","md-65","md-65","md-04","md-04","md-04","md-04","md-38","md-38","md-25","md-25","md-25","md-25","md-66","md-66","md-66","md-66","md-47","md-47","md-47","md-47","md-65","md-65","md-65","md-66","md-66","md-66","md-66","md-47","md-47","md-47","md-47","md-46","md-04","md-04","md-04","md-04","md-06","马丁内斯舰队"],"duels_won":["md-05","md-06","md-59","西班牙舰队","西班牙舰队","md-05","md-05","md-28","md-06","md-06","md-05","md-34","md-06","md-56","md-06","md-05","md-06","md-05","md-39","md-06","md-05","md-08","md-08","md-05","md-57","md-58","md-38","md-08","md-06","md-04","md-37","md-26","md-65","md-06","md-04","md-43","md-46","md-06","md-04","md-23","md-53","md-06","md-04","md-25","佩罗的舰队","md-06","锡南的舰队","rudolf","马丁内斯舰队"],"epilogue":true,"gold":2512975,"land_overlaps":0,"piracy_fame":31238,"ports":[1,0,5,21,26,22,18,62,65,61,66,68,74,71,59,63,57,56],"prizes_sold":72,"sailors_hired":130,"saves_verified":["Seville after seizure","Spanish pursuit completed","Strait patrol completed","Captive's testimony"],"stages":[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31,32,33,34,35,36,37,38,39,40,41,42,43,44],"storm_oils_used":0,"story_scenes":{"aksum":true,"alexandria":true,"allies":true,"briefing":true,"captive":true,"ceuta":true,"ceuta_tavern":true,"chase_one":true,"chase_two":true,"council":true,"defection":true,"first_intercept":true,"first_lead":true,"foreign_inn":true,"joao_rumor":true,"joao_tavern":true,"lisbon_inn":true,"lisbon_manor":true,"lisbon_tavern":true,"lucia_wait":true,"manor_reward":true,"martinez":true,"martinez_intercept":true,"massawa":true,"massawa_city":true,"massawa_office":true,"orders":true,"ottoman_intercept":true,"perot_after":true,"perot_exchange":true,"perot_fight":true,"perot_found":true,"perot_intercept":true,"perot_intro":true,"perot_office":true,"perot_return":true,"perot_search":true,"perot_tavern":true,"perot_tip":true,"refusal":true,"rudolf":true,"rudolf_won":true,"rumor":true,"saber":true,"second_intercept":true,"second_lead":true,"seizure":true,"shipyard":true,"south_search":true,"third_lead":true,"warrant":true,"yard":true},"trade_fame":0,"trade_proceeds":10400,"wall_seconds":759.731,"water_samples":127478}
FAILURES: 0
EXIT=0
```

Log file `F:\dsh\tools\godot-appdata-bot-catalina\catalina-campaign.log`

Bot SHA-256 `a1f50e08c87aab3821a96efd60d75c49a118745495b5d49696827df6df9e1530`

Log SHA-256 `d8e8c31318c5212b590698deb0ada146415579b90a8d79a077e3c18e8a4d4df3`
