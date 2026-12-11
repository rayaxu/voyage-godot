# João Franco campaign QA

## Reproduction

Run the standalone SceneTree with PowerShell 5.1 from `F:\dsh\voyage-godot`. The bot plays through the live game with click, key, and scroll events, reads state for routing and assertions, and uses the game's `2×` speed button. It writes manual saves, returns to Title, and loads through the game menu.

```powershell
$env:APPDATA = "F:\dsh\tools\godot-appdata-r10bot"
$voyageLog = Join-Path $env:APPDATA "joao-r15-epilogue.log"
& "F:\dsh\tools\Godot_v4.5.2-stable_win64_console.exe" --headless --fixed-fps 60 --path voyage-catalog --log-file $voyageLog --script "F:\dsh\voyage-godot\work\asset-audit\joao_full_campaign_bot_qa.gd"
"EXIT=$LASTEXITCODE"
```

## Ferrero Manor fixes and gate audit

Lisbon slot 7 admits João during `Massawa.PIETRO_REQUEST` and `Finale.RETURN_LISBON`. The focused regression checks all 48 half-hour ticks for each audience, enters both scenes through the normal door action, advances the final audience to completion, and checks the closed door between story visits. [Manor predicate](../../voyage-catalog/joao_opening.gd#L793), [Focused regression](../../voyage-catalog/tests/r12_joao_campaign_gates_qa.gd)

| Chapter or captain | Required entrances checked against the facility map, opening hours, and residence predicate |
| --- | --- |
| Royal Crown | Bordeaux or Madeira shipyard and port office, Lisbon Manor for stages 2 and 4, the Lisbon palace for the trial, and the Lisbon port office for the farewell. [Crown entry dispatch](../../voyage-catalog/joao_crown_story.gd#L25) |
| Catalina pursuit | The first rumor uses Lisbon, Bordeaux, or Madeira taverns. The first ambush can use an open non-pier facility, with Madeira's extra tavern timing rule. The second rumor and ambush use Lisbon, and the reunions and departure use port offices. The remaining stages run at sea or end the pursuit. [Pursuit entry dispatch](../../voyage-catalog/joao_pursuit.gd#L115) |
| Massawa | The leads use taverns and Istanbul lodging. The Massawa temple and residence admit the temple visit, Pietro's plan, the return and defense audiences, and the coronation. The truce, delivery, and farewell can use the Massawa port office. Pietro's request in Lisbon uses the first repaired gate. The two defense waves advance through the live maneuver and retreat orders. [Massawa entry dispatch](../../voyage-catalog/joao_massawa.gd#L348), [Wave completion](../../voyage-catalog/joao_massawa.gd#L433) |
| Nagasaki | A qualifying foreign tavern opens the chapter, and Nagasaki's port office handles Enrico's farewell. The optional Lisbon manor farewell already has a stage exemption. [Nagasaki entry dispatch](../../voyage-catalog/joao_nagasaki.gd#L80) |
| Finale | The Lisbon Guild delivers the letter. Sakai's residence opens for Enrico's reunion. South American market, tavern, and port office entrances cover the chase, rescue, and rendezvous. The fleet encounters run at sea. The final Lisbon audience uses the second repaired gate and advances to `Finale.COMPLETE` through the epilogue dialogue. [Finale entry dispatch](../../voyage-catalog/joao_finale.gd#L288), [Final audience and completion](../../voyage-catalog/joao_finale.gd#L518) |
| Other captains | Otto's Seville appointment, Ali's Lisbon duchess audience, Catalina's Seville orders and Lisbon and Massawa visits, Pietro's Lisbon patronage and ending, and Ernst's Amsterdam workshop and Chang'an finale each have a matching residence rule. [Captain-specific predicates](../../voyage-catalog/joao_opening.gd#L804), [Harbor facility data](../../voyage-catalog/data/md_harbors.json) |

The Martinez surrender lists ships before assigning them a tactical position. The standard fleet validator previously rejected those candidates, so clicking a prize repeated the selection. João's prize intake now supplies the missing fleet position, hull limit, movement, and vessel model. A separate live-menu test commissioned and armed a galleon, defeated Martinez, and claimed both ships. [Prize intake](../../voyage-catalog/joao_opening.gd#L4358)

## Sailing and crew

The earlier voyage at Malacca had six sailors aboard and 9,248 gold. The bot now visits the tavern before departure when its crew drops below 18, hires up to 24 within its budget, and checks both the crew increase and the charge. It repairs significant hull, rudder, and propulsion damage through the shipyard. The finale uses a galleon bought and fitted in Seville with 70 cannons, 70 sailors, and 12 loads of ammunition.

The next run reached day 620 and took 112,055 water samples with zero land overlaps. It stopped when an active route met a natural lull at `(700.0215, 663.0)`. The bot now allows the passage clock to run through calm, storm, and zero-wind periods. It uses collector reports and ordinary Venice guild commissions to reach the chapter Fame requirements.

## Final Start-to-Ending playthrough result (R15)

The full zero-cheat playthrough finished with **PASS** (`epilogue=true`, `FAILURES: 0`, `EXIT=0`).

- The run took `1327.14 s` (~22 min 7 s) headless at `--fixed-fps 60` with the 2× in-game toggle. The in-game clock advanced `1,987` days from 1522-05-17 through the ending.
- Final status was Adventure Fame `40,565`, Piracy Fame `8,400`, Trade Fame `50`, and Gold `469,539` (cumulative receipts `671,474`). The companions were `约翰·法雷尔` and `洛克·阿莱姆克尔`.
- The bot docked at `61` distinct ports and explored `33` villages (`33` findings reported, `92` coastal sightings). It logged `314,945` sea water samples with **`0` land overlaps**, used `4` storm oils, and contacted moving NPC fleet `md-59`. All `3` manual save/title-reload continuity checks passed (`early Lisbon`, `foreign port with Lisbon cargo`, `at sea on the Bordeaux leg`).
- The bot completed `63` distinct story scenes across Opening (Rocco street/manor foyer/Lucia performance), Royal Crown, Catalina Pursuit (`duels_won: catalina`), Massawa (`2` defense waves resolved), Nagasaki, Sakai, Cayenne (`rudolf` duel, Lucia rescue), Martinez Galleon Battle (`battles_won: MartinezBattle`, `2` Venetian Galleasses captured), and Lisbon `EpilogueView` (`phase 0 -> 1` verified).
- The bot settled `47` guild jobs, hired `362` sailors (including `120` hired at Cayenne for each of the two captured Venetian Galleasses), and recruited `1` tavern officer (`md_crew_102`). The final fleet had `3` ships (a 70-gun `盖伦帆船` flagship and 2 × `威尼斯桨帆船`). Domingo joined, and shore camp and sea rations were verified.

Two R15 bot fixes enabled the clean pass. `_sleep()` and `_catalina_pursuit()` handle story collisions on inn entry, and the Cayenne-to-Martinez crossing uses a full-supply departure (`_depart(-1)`).

## Regression results

| Suite | Passes | Failures | Unverified | Exit |
| --- | ---: | ---: | ---: | ---: |
| `r12_joao_campaign_gates_qa.gd` | 8 | 0 | — | 0 |
| `md_port_rules_qa.gd` | 87 | 0 | — | 0 |
| `r10_facilities_clock_qa.gd` | 71 | 0 | 0 | 0 |
| `prize_qa.gd` | 25 | 0 | — | 0 |
| `work/run_regression.ps1` | 57 | 0 | 0 | 0 |
