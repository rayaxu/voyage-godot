# Ali Vezas campaign QA

**PASS** on 2026-12-12 using Godot 4.5.2. The bot started a new game at Title, confirmed Ali’s default name, played all 25 stages in order and reached the live epilogue in one process. `epilogue=true`, `FAILURES: 0`, `EXIT=0`. No departure retries.

| Final run | Observed |
|---|---:|
| In-game days | 12,628 |
| Wall time | 606.245 s |
| Manual save → Title → reload checks | 8 |
| Visible sea physics samples | 92,457 |
| Land overlaps | 0 |
| Distinct ports including Istanbul | 67 |
| Ottoman allies | 71 |
| Distinct Ali story scenes | 53 |
| Market transactions | 24 |
| Trade / adventure / piracy fame | 41,835 / 4,225 / 0 |
| Gold on hand / bank balance | 9,012,462 / 0 |

Only this report and [the Ali bot](ali_full_campaign_bot_qa.gd) were written in the repository. No changes to `ali_story.gd` or shared runtime files were needed. No shared hard-lock was observed.

The project lists Ali as `ali` (阿里·维赞). The live scene is `res://opening.tscn`, the project's main scene, with `res://opening_view.gd` attached.

## Reproduce in PowerShell

```powershell
$env:APPDATA = "F:\dsh\tools\godot-appdata-bot-ali"
New-Item -ItemType Directory -Force -Path $env:APPDATA | Out-Null
& "F:\dsh\tools\Godot_v4.5.2-stable_win64_console.exe" --headless --fixed-fps 60 --disable-crash-handler --path "F:\dsh\voyage-godot\voyage-catalog" --log-file "F:\dsh\tools\godot-appdata-bot-ali\ali-campaign.log" --script "F:\dsh\voyage-godot\work\asset-audit\ali_full_campaign_bot_qa.gd"
Write-Output "EXIT=$LASTEXITCODE"
```

The bot checks both `APPDATA` and Godot’s resolved `user://` before mounting the scene. Running it replaces the test saves in this dedicated profile.

## Input and evidence

The bot sends mouse, wheel and keyboard events to the running viewport. It reads game state for route planning, quotes and assertions. The town directory starts real walks. Sea travel uses the chart and helm with A* water routes and the in-game 2× toggle. Every visible sea physics frame is checked for hull overlap with land.

Manual checkpoints use the command menu, return to Title, and load the manual slot. The comparison includes the story, economy, market rates, guild, captain, ship, crew, cargo, supplies, inventory, bank, cash, fame, location and clock. It excludes the roster’s transient notification text, which clears on return to Title.

## Campaign evidence

- **Istanbul and the creditors.** Ali declined the inn gift for a cat, collected the three subscriptions and took the starter caravel to sea. He borrowed and repaid 1,000 gold through the bank. He delivered a guild letter from Alexandria to Beirut, claimed 700 gold and gained 50 trade fame. The market paid 94,378 gold in sales, with 19,891 net after purchases.
- **Capital and ocean travel.** Ali paid for, waited for, collected and sold 354 light galleys across two financing periods. The yard’s normal wait action advanced the bank calendar. The 420-gold net cost per galley totaled 148,680. Deposits of 834,281 and withdrawals of 8,131,223 reconcile to 7,296,942 interest. These waits account for most of the elapsed days. The separate ocean flagship was a xebec with 50 hired sailors. Ali also made mosque donations, fitted a dragon figurehead and bought storm oil. The bot used the ration controls at 50% and later 10%.
- **Trade empire and first audience.** The 59 market investments cost 1,319,600 gold and earned 35,285 trade fame. Bristol’s commercial growth unlocked ten units of tin ore (ID 34). Ali repaid the tavern, bank, port office and yard, invested 10,000 in Pietro, delivered the ore and received the first audience. The final story masks are `funding=7` and `debts=15`.
- **Safa and the collection.** The war rumor, João, sea decoy and letter led to Safa in Basra and the 30-port notice. Ali accepted the Venice commission, visited the Duchess in Lisbon, followed the Nagasaki tip and collected 2,100,000 gold in Sakai. He returned 400,000 in Venice, saw the 50-port notice and received the second audience. At 41,835 trade fame he heard the family news in Athens and returned to Basra.
- **House and ending.** After the Istanbul house scene, the Venice bank quoted 890 bars (8,900,000 gold) against 3,903,517 cash. The bot observed `QUOTE`, `RAISE_FUNDS` and `short_funds`, then raised cash to 9,012,462 and agreed to pay. The scripted `gift` scene gives Ali the house for free, explaining why cash remained intact. `HOMECOMING` triggered `ending` at Istanbul port 2, slot 1. `COMPLETE` mounted the visible `epilogue_ali.png` artwork for captain `ali`. Clicking **跳至下一幕** advanced phase 0 to 1 with the caption visible.

## Verified manual reloads

| Checkpoint | Day | Gold | Trade fame |
|---|---:|---:|---:|
| Istanbul before first sail | 0 | 4,370 | 0 |
| Athens with export cargo | 5 | 210 | 0 |
| Alexandria trading capital | 6,195 | 2,048,641 | 50 |
| Tin ore for the Sultan | 6,328 | 1,259,271 | 18,980 |
| Istanbul after first audience | 6,329 | 1,709,271 | 21,480 |
| Safa and thirty allies | 6,432 | 1,688,930 | 23,395 |
| Sakai collection | 6,526 | 3,314,825 | 38,205 |
| Venice house quotation | 6,704 | 3,903,517 | 41,835 |

## Final output

The ledger is copied from `F:\dsh\tools\godot-appdata-bot-ali\ali-campaign.log`. The PowerShell process reported the exit code. Subsequent runs can vary with weather, offers and prices.

<details>
<summary>Full LEDGER with transactions, port IDs, investments and story scenes</summary>

```text
LEDGER {"adventure_fame":4225,"ali":{"bank_receipts":0,"debts":15,"encounter_ticks":4,"errand":false,"funding":7,"heard_sakai_clue":true,"joao_talked":true,"letter_ready":true,"lodging":true,"notice":true,"page":0,"pietro":true,"port":-1,"port_notice":true,"quotation":890,"rank":1,"rumor_flags":3,"safa_found":true,"scene":"","slot":-1,"stage":24},"allies":71,"bank":0,"bank_interest":7296942,"credit":1000,"days_elapsed":12628,"departure_retries":0,"deposited":834281,"epilogue":true,"epilogue_phase":1,"gold":9012462,"guild_jobs_completed":1,"house_quote_gold":8900000,"investments":[{"cost":13500,"fame":340,"port":15,"shares":75},{"cost":48000,"fame":1180,"port":16,"shares":75},{"cost":18000,"fame":460,"port":11,"shares":75},{"cost":47250,"fame":1270,"port":10,"shares":75},{"cost":46500,"fame":1160,"port":9,"shares":75},{"cost":26250,"fame":640,"port":7,"shares":75},{"cost":44250,"fame":1130,"port":3,"shares":75},{"cost":21750,"fame":575,"port":12,"shares":75},{"cost":24000,"fame":620,"port":6,"shares":75},{"cost":8800,"fame":340,"port":4,"shares":75},{"cost":6375,"fame":175,"port":26,"shares":75},{"cost":45000,"fame":1180,"port":27,"shares":75},{"cost":42000,"fame":1130,"port":28,"shares":75},{"cost":24000,"fame":700,"port":30,"shares":75},{"cost":27750,"fame":720,"port":31,"shares":75},{"cost":10875,"fame":295,"port":41,"shares":75},{"cost":14250,"fame":375,"port":36,"shares":75},{"cost":39750,"fame":1040,"port":34,"shares":75},{"cost":36000,"fame":950,"port":37,"shares":75},{"cost":11250,"fame":310,"port":40,"shares":75},{"cost":27750,"fame":650,"port":39,"shares":75},{"cost":24000,"fame":620,"port":38,"shares":75},{"cost":45000,"fame":1220,"port":35,"shares":75},{"cost":49500,"fame":1330,"port":32,"shares":75},{"cost":7800,"fame":290,"port":5,"shares":75},{"cost":8250,"fame":230,"port":17,"shares":75},{"cost":13600,"fame":690,"port":23,"shares":75},{"cost":6050,"fame":225,"port":24,"shares":75},{"cost":11250,"fame":290,"port":14,"shares":75},{"cost":48100,"fame":0,"port":13,"shares":65},{"cost":18000,"fame":470,"port":57,"shares":75},{"cost":6750,"fame":170,"port":58,"shares":75},{"cost":15000,"fame":385,"port":62,"shares":75},{"cost":5625,"fame":135,"port":63,"shares":75},{"cost":6375,"fame":185,"port":60,"shares":75},{"cost":6750,"fame":165,"port":65,"shares":75},{"cost":15750,"fame":400,"port":59,"shares":75},{"cost":6750,"fame":165,"port":61,"shares":75},{"cost":29250,"fame":790,"port":66,"shares":75},{"cost":4500,"fame":120,"port":71,"shares":75},{"cost":13500,"fame":340,"port":70,"shares":75},{"cost":28500,"fame":770,"port":69,"shares":75},{"cost":27750,"fame":730,"port":67,"shares":75},{"cost":6750,"fame":160,"port":68,"shares":75},{"cost":15750,"fame":470,"port":72,"shares":75},{"cost":5625,"fame":155,"port":81,"shares":75},{"cost":40500,"fame":1100,"port":85,"shares":75},{"cost":39750,"fame":1090,"port":92,"shares":75},{"cost":9750,"fame":250,"port":82,"shares":75},{"cost":13500,"fame":390,"port":83,"shares":75},{"cost":2625,"fame":75,"port":90,"shares":75},{"cost":6750,"fame":185,"port":86,"shares":75},{"cost":22500,"fame":640,"port":96,"shares":75},{"cost":36000,"fame":970,"port":95,"shares":75},{"cost":39000,"fame":1090,"port":94,"shares":75},{"cost":43500,"fame":860,"port":97,"shares":75},{"cost":15750,"fame":430,"port":99,"shares":75},{"cost":31500,"fame":830,"port":98,"shares":75},{"cost":9000,"fame":1630,"port":13,"shares":75}],"land_overlaps":0,"piracy_fame":0,"ports":[2,16,18,20,15,21,11,10,9,7,3,12,6,4,26,27,28,30,31,41,36,34,37,40,39,38,35,32,5,17,23,24,62,65,61,66,68,80,76,71,59,63,57,14,13,0,58,60,70,69,67,72,81,85,92,82,83,90,86,93,96,95,94,99,97,98,91],"sailors_hired":64,"saves_verified":["Istanbul before first sail","Athens with export cargo","Alexandria trading capital","Tin ore for the Sultan","Istanbul after first audience","Safa and thirty allies","Sakai collection","Venice house quotation"],"ships":[{"ammo":0,"can_refit":true,"crew":50,"crew_max":300,"figure":7,"gun_kind":"demi_cannon","gunports":40,"guns":0,"hold":260,"hull":56,"hull_max":56,"id":"flagship","installed_gun_kind":"","maximum_crew":300,"maximum_gunports":40,"minimum_crew":25,"name":"谢贝克帆船","occupied":64,"propulsion":70,"rudder":80,"type":"md_ship_11"}],"ships_built":355,"stages":[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24],"storm_oils_used":0,"story_scenes":{"accept_assignment":true,"assignment":true,"bank":true,"basra":true,"decoy":true,"decoy_pier":true,"duchess":true,"ending":true,"fame_notice":true,"family":true,"fifty":true,"first_sail":true,"first_sultan":true,"gift":true,"house":true,"invested_yes":true,"investment":true,"japan_search":true,"joao":true,"letter":true,"lodging":true,"lodging_decline":true,"nagasaki_pier":true,"nagasaki_tip":true,"notice":true,"offer_payment":true,"office":true,"paid_bank":true,"paid_tavern":true,"paid_yard":true,"pietro":true,"quote":true,"quote_firm":true,"rank":true,"repairs":true,"repay_bank":true,"repay_pier":true,"repay_tavern":true,"repay_yard":true,"return_funds":true,"return_reminder":true,"royal_request":true,"safa":true,"safa_home":true,"sakai":true,"second_sultan":true,"ship":true,"short_funds":true,"tavern":true,"thirty":true,"transfer":true,"venice_departure":true,"war_rumor":true},"trade_fame":41835,"trade_net":19891,"trade_proceeds":94378,"trades":[{"gold_delta":-3840,"good":45,"port":2,"side":"buy","units":48},{"gold_delta":118,"good":45,"port":16,"side":"sell","units":1},{"gold_delta":5546,"items":[{"boxes":47,"gross_gold":5546,"id":45,"lots":[{"price":118,"ship":0,"units":47}],"name":"木材","total_gold":5546}],"port":16,"side":"sell_all","units":47},{"gold_delta":-5280,"good":36,"port":16,"side":"buy","units":15},{"gold_delta":6060,"items":[{"boxes":15,"gross_gold":6060,"id":36,"lots":[{"price":404,"ship":0,"units":15}],"name":"美术品","total_gold":6060}],"port":18,"side":"sell_all","units":15},{"gold_delta":-1624,"good":21,"port":18,"side":"buy","units":58},{"gold_delta":3480,"items":[{"boxes":58,"gross_gold":3480,"id":21,"lots":[{"price":60,"ship":0,"units":58}],"name":"棉织品","total_gold":3480}],"port":20,"side":"sell_all","units":58},{"gold_delta":-6844,"good":33,"port":18,"side":"buy","units":58},{"gold_delta":9802,"items":[{"boxes":58,"gross_gold":9802,"id":33,"lots":[{"price":169,"ship":0,"units":58}],"name":"铜矿石","total_gold":9802}],"port":16,"side":"sell_all","units":58},{"gold_delta":-10324,"good":36,"port":16,"side":"buy","units":29},{"gold_delta":11716,"items":[{"boxes":29,"gross_gold":11716,"id":36,"lots":[{"price":404,"ship":0,"units":29}],"name":"美术品","total_gold":11716}],"port":2,"side":"sell_all","units":29},{"gold_delta":-11526,"good":37,"port":2,"side":"buy","units":51},{"gold_delta":15300,"items":[{"boxes":51,"gross_gold":15300,"id":37,"lots":[{"price":300,"ship":0,"units":51}],"name":"地毯","total_gold":15300}],"port":15,"side":"sell_all","units":51},{"gold_delta":-2088,"good":14,"port":15,"side":"buy","units":58},{"gold_delta":2436,"items":[{"boxes":58,"gross_gold":2436,"id":14,"lots":[{"price":42,"ship":0,"units":58}],"name":"橄榄油","total_gold":2436}],"port":18,"side":"sell_all","units":58},{"gold_delta":-4640,"good":45,"port":18,"side":"buy","units":58},{"gold_delta":7076,"items":[{"boxes":58,"gross_gold":7076,"id":45,"lots":[{"price":122,"ship":0,"units":58}],"name":"木材","total_gold":7076}],"port":21,"side":"sell_all","units":58},{"gold_delta":-1914,"good":14,"port":21,"side":"buy","units":58},{"gold_delta":2436,"items":[{"boxes":58,"gross_gold":2436,"id":14,"lots":[{"price":42,"ship":0,"units":58}],"name":"橄榄油","total_gold":2436}],"port":18,"side":"sell_all","units":58},{"gold_delta":-4872,"good":45,"port":18,"side":"buy","units":58},{"gold_delta":7308,"items":[{"boxes":58,"gross_gold":7308,"id":45,"lots":[{"price":126,"ship":0,"units":58}],"name":"木材","total_gold":7308}],"port":16,"side":"sell_all","units":58},{"gold_delta":-20625,"good":36,"port":16,"side":"buy","units":55},{"gold_delta":23100,"items":[{"boxes":55,"gross_gold":23100,"id":36,"lots":[{"price":420,"ship":0,"units":55}],"name":"美术品","total_gold":23100}],"port":18,"side":"sell_all","units":55},{"gold_delta":-910,"good":34,"port":30,"side":"buy","units":10}],"wall_seconds":606.245,"water_samples":92457,"withdrawn":8131223}
FAILURES: 0
EXIT=0
```

</details>
