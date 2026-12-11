# JP MD vs Godot 双引擎保真核查

**12 / 12 个主检查点 | P0 0 | P1 30 | MATCH 41 | Unverified 10**

Of the original 25 P0 findings, 0 remain P0, 9 are verified adaptations and 16 match the sampled behavior. 10 other findings still need evidence.

原版使用 Genesis Plus GX，ROM CRC32 为 `E040F0DA`。Godot 使用 `4.5.2-stable (official)`、`gl_compatibility` 和 NVIDIA GeForce RTX 3080。主图统一比较 256×224 与 960×540，左图保持最近邻，右图保留原始像素。S23U 旁证为 1158×540 GPU 取样。Phase 2 直接使用 voyage-catalog。音频使用 Dummy 驱动，证据限于 ROM 音序、Godot 播放资源和事件状态。 [MD RAM and menu manifest](md_golden/golden.json) · [Godot UI and state manifest](godot_mirror/mirror.json)

Several paired runs stage the equivalent room or clock directly. The manifests preserve those fixture details. The Seville route and naval battle use different starting conditions, which limit the comparable fields. Checks of absolute state use normalized units where the two engines expose different representations.

## Composites and counts

All 12 comparisons and the three overview sheets were PNG-verified and copied byte for byte to both destinations.
The full-size town and Port Office comparisons include Cargo Formation and the stored escort.

- Workspace `work/md-diff/side_by_side/`
- Visual QA folder `C:\Users\rayax\.gemini\antigravity\brain\72d0b791-a97c-4ea8-9811-f3f3c389018e\md-diff`
- [01–04 Town and menus](side_by_side/sheet_1_town_menus.png) · [05–09 Facilities](side_by_side/sheet_2_facilities.png) · [10–12 Sea and combat](side_by_side/sheet_3_sea_combat.png)

| Checkpoint | P0 | P1 | MATCH | 待验证 |
|---|---:|---:|---:|---:|
| [01  Title and six captains](side_by_side/01_title_select.png) | 0 | 3 | 2 | 1 |
| [02  Lisbon street](side_by_side/02_lisbon_street.png) | 0 | 2 | 3 | 1 |
| [03  Town command menu](side_by_side/03_town_command_menu.png) | 0 | 2 | 4 | 0 |
| [04  Red Whale Tavern](side_by_side/04_tavern_scene.png) | 0 | 2 | 5 | 1 |
| [05  Ferreiro Manor](side_by_side/05_manor_two_stage.png) | 0 | 2 | 2 | 0 |
| [06  Shipyard](side_by_side/06_shipyard_menus.png) | 0 | 3 | 3 | 0 |
| [07  Trading Post](side_by_side/07_market_flow.png) | 0 | 3 | 5 | 1 |
| [08  Port Office](side_by_side/08_port_office_flow.png) | 0 | 3 | 3 | 0 |
| [09  Inn, Bank, Guild and Item Shop](side_by_side/09_inn_bank_guild_shop.png) | 0 | 2 | 7 | 1 |
| [10  Sea chart and commands](side_by_side/10_sea_chart_and_menu.png) | 0 | 4 | 3 | 1 |
| [11  Seville river and dock prompt](side_by_side/11_sea_seville_bump_dock.png) | 0 | 1 | 3 | 2 |
| [12  Naval battle and deck duel](side_by_side/12_battle_and_duel.png) | 0 | 3 | 1 | 2 |
| **Total** | 0 | 30 | 41 | 10 |

## 01  Title and six captains

[Full-size comparison](side_by_side/01_title_select.png)

### 画面

- **P1 · Portrait presentation**. MD uses a sepia ship backdrop with one color portrait and five monochrome portraits. Godot uses six full-color dossiers with age, hometown, prose and scene thumbnails in a framed 3×2 grid. Its title uses a separate artwork and ledger arrangement. [MD select](md_golden/01_title_select.png) · [MD title](md_golden/01_title_select/title.png) · [Godot select](godot_mirror/01_title_select.png) · [Godot select s23u](godot_mirror/01_title_select/select_s23u.png) · [Godot title](godot_mirror/01_title_select/title.png)

### 菜单

- **MATCH · Captain set**. MD measured `['ali', 'catalina', 'ernst', 'joao', 'otto', 'pietro']`. Godot measured `['ali', 'catalina', 'ernst', 'joao', 'otto', 'pietro']`. The same six protagonists are present across the two grids. [MD select](md_golden/01_title_select.png) · [Godot select](godot_mirror/01_title_select.png)
- **MATCH (former P0-01) · Protagonist grid order**. MD order is [['joao', 'catalina', 'otto'], ['ernst', 'pietro', 'ali']]. The mounted Godot grid reads [['joao', 'catalina', 'otto'], ['ernst', 'pietro', 'ali']]. [MD select](md_golden/01_title_select.png) · [Godot select](godot_mirror/01_title_select.png) · [voyage-catalog/captain_profiles.gd:3](../../voyage-catalog/captain_profiles.gd#L3) · [voyage-catalog/opening_view.gd:702](../../voyage-catalog/opening_view.gd#L702)
- **P1 · Title save and preferences shortcuts**. MD Start exposes NEW GAME and CONTINUE. Godot surfaces automatic and manual load as separate controls, includes the catalogue, and puts audio and display preferences in a header. [MD title](md_golden/01_title_select/title.png) · [Godot title](godot_mirror/01_title_select/title.png)

### 交互

- **P1 (former P0-02) · Biography, cancel and name confirmation**. The MD flow opens a biography and then asks about changing the name. Godot combines biography and editable name in one dialog. All six dossiers were opened and cancelled. The run then started João with his default name and Otto with an edited name after save replacement. [MD profile joao](md_golden/01_title_select/profile_joao.png) · [MD cancel profile](md_golden/01_title_select/cancel_profile.png) · [MD name entry](md_golden/01_title_select/name_entry.png) · [Godot profile joao](godot_mirror/01_title_select/profile_joao.png) · [Godot cancel profile](godot_mirror/01_title_select/cancel_profile.png) · [Godot after joao](godot_mirror/01_title_select/after_joao.png) · [Godot edited name](godot_mirror/01_title_select/edited_name.png) · [Godot replace save](godot_mirror/01_title_select/replace_save.png) · [Godot after otto](godot_mirror/01_title_select/after_otto.png) · [voyage-catalog/opening_view.gd:771](../../voyage-catalog/opening_view.gd#L771) · [voyage-catalog/opening_view.gd:810](../../voyage-catalog/opening_view.gd#L810)

### 数值状态

- **待验证 · Protagonist stats and title audio**. The MD grid contains portraits only. João’s detail displays 18 years, origin and biography. Godot presents them on the card. Gameplay attribute tables and waveform equality remain unverified. [MD profile joao](md_golden/01_title_select/profile_joao.png) · [Godot select](godot_mirror/01_title_select.png)

## 02  Lisbon street

[Full-size comparison](side_by_side/02_lisbon_street.png)

### 画面

- **P1 (former P0-03) · Street camera and scale**. MD shows 16 × 14 tiles at (27,19) with camera origin [17, 12]. Godot centers the captain vertically and shows 26.05 × 14 tiles in a 908×488 play area and 30.93 × 14 tiles in a 1078×488 play area on PC and S23U. The framed game view keeps its decorative border. Widening adds columns at the same tile pitch, so more buildings remain visible to the west. [MD day](md_golden/02_lisbon_street.png) · [Godot day](godot_mirror/02_lisbon_street.png) · [Godot day s23u](godot_mirror/02_lisbon_street/day_s23u.png) · [voyage-catalog/port_ui/scripts/port_ui.gd:2408](../../voyage-catalog/port_ui/scripts/port_ui.gd#L2408)
- **MATCH (former P0-04) · Clock-dependent CRAM palettes**. The Lisbon ROM-derived CRAM catalog supplies dawn (05:00), day (09:00), dusk (17:00) and night (21:00). The GPU frames sample the same Lisbon roof, window, sign and street in each mode. The shoreline is sampled in both animation phases. The separate MD dusk and night golden frames use a different street position. Dawn is compared to the ROM-derived bank. [MD controlled day](md_golden/02_lisbon_street/controlled_day.png) · [MD dusk](md_golden/02_lisbon_street/dusk.png) · [MD night](md_golden/02_lisbon_street/night.png) · [Godot dawn](godot_mirror/02_lisbon_street/dawn.png) · [Godot dawn water](godot_mirror/02_lisbon_street/dawn_water.png) · [Godot controlled day](godot_mirror/02_lisbon_street/controlled_day.png) · [Godot controlled day water](godot_mirror/02_lisbon_street/controlled_day_water.png) · [Godot dusk](godot_mirror/02_lisbon_street/dusk.png) · [Godot dusk water](godot_mirror/02_lisbon_street/dusk_water.png) · [Godot night](godot_mirror/02_lisbon_street/night.png) · [Godot night water](godot_mirror/02_lisbon_street/night_water.png) · [voyage-catalog/port_ui/scripts/port_ui.gd:300](../../voyage-catalog/port_ui/scripts/port_ui.gd#L300) · [voyage-catalog/port_ui/scripts/port_ui.gd:2652](../../voyage-catalog/port_ui/scripts/port_ui.gd#L2652)

### 菜单

- **P1 · Persistent town HUD**. MD shows the date in the upper right and local time in the lower right. Godot adds a captain card with purse, stores and crew, a port plaque with trade/industry indicators, a speed button and a menu button. The Godot clock uses the top corner and 24-hour zero padding. [MD day](md_golden/02_lisbon_street.png) · [Godot day](godot_mirror/02_lisbon_street.png) · [Godot day s23u](godot_mirror/02_lisbon_street/day_s23u.png)

### 交互

- **MATCH · Pedestrian visibility at the three sampled times**. MD measured `[True, True, False]`. Godot measured `[True, True, False]`. The values correspond to 08:30, 17:00 and 21:00. Motion is visible in both capture sets. Pedestrian path and animation cadence remain unverified. [MD day](md_golden/02_lisbon_street.png) · [MD dusk](md_golden/02_lisbon_street/dusk.png) · [MD night](md_golden/02_lisbon_street/night.png) · [MD pedestrian motion](md_golden/02_lisbon_street/pedestrian_motion.png) · [Godot day](godot_mirror/02_lisbon_street.png) · [Godot dusk](godot_mirror/02_lisbon_street/dusk.png) · [Godot night](godot_mirror/02_lisbon_street/night.png) · [Godot pedestrian motion](godot_mirror/02_lisbon_street/pedestrian_motion.png)
- **待验证 · Roof occlusion and free-walk boundary coverage**. Both capture sets include the manor roof and street actor layer. Their roof samples show different moments of the scripted path. Priority-mask footprint, collision edges and a matched NPC motion path need paired frames. [MD roof rocco](md_golden/02_lisbon_street/roof_rocco.png) · [Godot roof rocco](godot_mirror/02_lisbon_street/roof_rocco.png)

### 数值状态

- **MATCH · Lisbon day cell, RAM clock and purse**. MD measured `[[27, 19], 17, 0]`. Godot measured `[[27, 19], 17, 0]`. The first MD frame still draws 9:00 while RAM is at 08:30. The subsequent MD frame draws 8:30. [MD day](md_golden/02_lisbon_street.png) · [MD pedestrian motion](md_golden/02_lisbon_street/pedestrian_motion.png) · [Godot day](godot_mirror/02_lisbon_street.png)

## 03  Town command menu

[Full-size comparison](side_by_side/03_town_command_menu.png)

### 画面

- **P1 · Readable touch overlay**. MD keeps the live street bright and places five unlabeled icons in a cross. Godot dims the street and mounts a three-column paper grid with labels. The larger touch targets persist in the S23U layout. [MD icons](md_golden/03_town_command_menu.png) · [Godot icons](godot_mirror/03_town_command_menu.png) · [Godot icons s23u](godot_mirror/03_town_command_menu/icons_s23u.png)

### 菜单

- **MATCH (former P0-05) · Independent A and Start roots**. MD A shows port information and Start offers セーブ → ロード → 航海図 → 地名 → 終了. Godot A opens port identity, economy and facility hours. Controller Start opens its own system root. Chart and port search open in place, and saving and loading restore the scratch voyage. [MD info](md_golden/03_town_command_menu/info.png) · [MD system](md_golden/03_town_command_menu/system.png) · [Godot info](godot_mirror/03_town_command_menu/info.png) · [Godot system](godot_mirror/03_town_command_menu/system.png) · [Godot system chart](godot_mirror/03_town_command_menu/system_chart.png) · [Godot system places](godot_mirror/03_town_command_menu/system_places.png) · [Godot system load](godot_mirror/03_town_command_menu/system_load.png) · [Godot system loaded](godot_mirror/03_town_command_menu/system_loaded.png) · [voyage-catalog/opening_view.gd:1989](../../voyage-catalog/opening_view.gd#L1989) · [voyage-catalog/opening_view.gd:2196](../../voyage-catalog/opening_view.gd#L2196)
- **MATCH (former P0-06) · Book, cargo, fleet, crew and officer hierarchy**. Godot B opens all five branches, including the book, officer wages, and crew ration sheets. The MD town Cargo menu reads 積荷情報 → 積荷編成 → 積荷一覧. Godot opens information, formation and the cargo list in that order. Formation explains the single-flagship limit and offers ship, stock and quantity controls when an escort is present. The test moved two units of cloves and 1.5 barrels of water to the escort, then returned to the Cargo menu with right-click. [MD icons](md_golden/03_town_command_menu.png) · [MD log](md_golden/03_town_command_menu/log.png) · [MD cargo](md_golden/03_town_command_menu/cargo.png) · [MD officers](md_golden/03_town_command_menu/officers.png) · [MD crew](md_golden/03_town_command_menu/crew.png) · [MD fleet](md_golden/03_town_command_menu/fleet.png) · [Godot icons](godot_mirror/03_town_command_menu.png) · [Godot book](godot_mirror/03_town_command_menu/book.png) · [Godot discoveries](godot_mirror/03_town_command_menu/discoveries.png) · [Godot equipment](godot_mirror/03_town_command_menu/equipment.png) · [Godot log](godot_mirror/03_town_command_menu/log.png) · [Godot cargo](godot_mirror/03_town_command_menu/cargo.png) · [Godot cargo info](godot_mirror/03_town_command_menu/cargo_info.png) · [Godot cargo formation single](godot_mirror/03_town_command_menu/cargo_formation_single.png) · [Godot cargo formation](godot_mirror/03_town_command_menu/cargo_formation.png) · [Godot cargo transferred](godot_mirror/03_town_command_menu/cargo_transferred.png) · [Godot cargo supplies transferred](godot_mirror/03_town_command_menu/cargo_supplies_transferred.png) · [Godot cargo formation cancel](godot_mirror/03_town_command_menu/cargo_formation_cancel.png) · [Godot cargo list](godot_mirror/03_town_command_menu/cargo_list.png) · [Godot officers](godot_mirror/03_town_command_menu/officers.png) · [Godot wages](godot_mirror/03_town_command_menu/wages.png) · [Godot crew](godot_mirror/03_town_command_menu/crew.png) · [Godot crew rations](godot_mirror/03_town_command_menu/crew_rations.png) · [Godot fleet](godot_mirror/03_town_command_menu/fleet.png) · [voyage-catalog/opening_view.gd:2310](../../voyage-catalog/opening_view.gd#L2310) · [voyage-catalog/opening_view.gd:2320](../../voyage-catalog/opening_view.gd#L2320) · [voyage-catalog/joao_opening.gd:2704](../../voyage-catalog/joao_opening.gd#L2704)

### 交互

- **P1 · Input bindings and options**. MD uses the B root with D-pad plus C for the tested icon branches. Godot accepts B as well as Tab and the on-screen menu button. Labeled touch targets and display, speed and music preferences remain available. [MD icons](md_golden/03_town_command_menu.png) · [MD log](md_golden/03_town_command_menu/log.png) · [Godot icons](godot_mirror/03_town_command_menu.png)
- **MATCH · Cancel keeps the town player on the same tile**. MD measured `True`. Godot measured `True`. MD B backs out of the sampled root. Godot Escape closes the overlay. [MD close menu](md_golden/03_town_command_menu/close_menu.png) · [Godot close menu](godot_mirror/03_town_command_menu/close_menu.png)

### 数值状态

- **MATCH · Opening the command menu preserves street state**. MD measured `[[27, 25], 21, 1000]`. Godot measured `[[27, 25], 21, 1000]`. Values are tile, clock tick and gold. [MD icons](md_golden/03_town_command_menu.png) · [Godot icons](godot_mirror/03_town_command_menu.png)

## 04  Red Whale Tavern

[Full-size comparison](side_by_side/04_tavern_scene.png)

### 画面

- **P1 · Red Whale scenery and readable dialogue**. The matched beat shows the same bar and table arrangement and a Lucia portrait on both sides. MD places its wide parchment window at the top over the stage. Godot uses a bottom banner, a Continue button and framed widescreen margins. Both show two spoken lines at the sampled beat. [MD lucia dialogue](md_golden/04_tavern_scene.png) · [Godot lucia dialogue](godot_mirror/04_tavern_scene.png)

### 菜单

- **MATCH (former P0-07) · Proprietor and waitress services**. Carlota’s MD choices are 酒をおごる → 水夫を雇う → 水夫の解雇. Godot exposes them in that order. Dismissal selects the flagship and removes one sailor without changing cash. The Lucia quote is a separate 10-gold transaction. [MD proprietor](md_golden/04_tavern_scene/proprietor.png) · [MD recruit](md_golden/04_tavern_scene/recruit.png) · [MD dismiss](md_golden/04_tavern_scene/dismiss.png) · [MD lucia counter](md_golden/04_tavern_scene/lucia_counter.png) · [Godot proprietor](godot_mirror/04_tavern_scene/proprietor.png) · [Godot recruit](godot_mirror/04_tavern_scene/recruit.png) · [Godot dismiss](godot_mirror/04_tavern_scene/dismiss.png) · [Godot dismiss quantity](godot_mirror/04_tavern_scene/dismiss_quantity.png) · [Godot dismissed](godot_mirror/04_tavern_scene/dismissed.png) · [Godot waitress quote](godot_mirror/04_tavern_scene/waitress_quote.png) · [Godot waitress paid](godot_mirror/04_tavern_scene/waitress_paid.png) · [voyage-catalog/joao_opening.gd:2994](../../voyage-catalog/joao_opening.gd#L2994) · [voyage-catalog/joao_opening.gd:3133](../../voyage-catalog/joao_opening.gd#L3133)

### 交互

- **P1 · Regular tavern counter approach**. MD regular service hands control back near the door before walking to Carlota and pressing C. Godot advances to the counter on entry and also supports moving to Lucia by clicking her. The prologue's authored entry walk is present in both engines. [MD entry walk](md_golden/04_tavern_scene/entry_walk.png) · [MD normal entry](md_golden/04_tavern_scene/normal_entry.png) · [MD carlotta approach](md_golden/04_tavern_scene/carlotta_approach.png) · [Godot entry walk](godot_mirror/04_tavern_scene/entry_walk.png) · [Godot normal entry](godot_mirror/04_tavern_scene/normal_entry.png) · [Godot proprietor](godot_mirror/04_tavern_scene/proprietor.png) · [Godot lucia counter](godot_mirror/04_tavern_scene/lucia_counter.png)
- **MATCH · João’s tile and message ID at Lucia’s first dialogue**. MD measured `[[5, 6], 62]`. Godot measured `[[5.0, 6.0], 62]`. Native SNDT message 62 and Godot beat 0062 are the same event. [MD lucia dialogue](md_golden/04_tavern_scene.png) · [Godot lucia dialogue](godot_mirror/04_tavern_scene.png)
- **待验证 · Gambling and recruitment settlement**. Godot opens gambling and hiring and settles the sampled dismissal. The golden capture includes the native service roots. Native gambling, hiring settlement and dismissal deltas need a paired run. [MD proprietor](md_golden/04_tavern_scene/proprietor.png) · [MD recruit](md_golden/04_tavern_scene/recruit.png) · [MD dismiss](md_golden/04_tavern_scene/dismiss.png) · [Godot gamble](godot_mirror/04_tavern_scene/gamble.png)

### 数值状态

- **MATCH (former P0-08) · Three gold per bottle**. MD quotes 3 gold per bottle. The Godot bottle selector opens without taking money, offers quantity changes and debits exactly 3 gold when one bottle is confirmed. [MD treat](md_golden/04_tavern_scene/treat.png) · [MD lucia counter](md_golden/04_tavern_scene/lucia_counter.png) · [Godot proprietor](godot_mirror/04_tavern_scene/proprietor.png) · [Godot treat](godot_mirror/04_tavern_scene/treat.png) · [Godot treat paid](godot_mirror/04_tavern_scene/treat_paid.png) · [voyage-catalog/joao_opening.gd:84](../../voyage-catalog/joao_opening.gd#L84) · [voyage-catalog/joao_opening.gd:2994](../../voyage-catalog/joao_opening.gd#L2994)
- **MATCH (former P0-09) · Ordinary Red Whale background score**. MD dispatches score 19 at $1F8684. Godot plays the imported `tavern.ogg` loop on both entries, during the proprietor menu and after Lucia's cue ends. The proprietor stream measures 30.322 seconds. The Dummy driver reports the resource, duration and playback state. [MD entry walk](md_golden/04_tavern_scene/entry_walk.png) · [MD normal entry](md_golden/04_tavern_scene/normal_entry.png) · [MD proprietor](md_golden/04_tavern_scene/proprietor.png) · [MD performance](md_golden/04_tavern_scene/performance.png) · [MD post performance](md_golden/04_tavern_scene/post_performance.png) · [Godot entry walk](godot_mirror/04_tavern_scene/entry_walk.png) · [Godot normal entry](godot_mirror/04_tavern_scene/normal_entry.png) · [Godot proprietor](godot_mirror/04_tavern_scene/proprietor.png) · [Godot performance](godot_mirror/04_tavern_scene/performance.png) · [Godot post performance](godot_mirror/04_tavern_scene/post_performance.png) · [voyage-catalog/voyage_music.gd:126](../../voyage-catalog/voyage_music.gd#L126) · [voyage-catalog/music/tavern.ogg.import:3](../../voyage-catalog/music/tavern.ogg.import#L3)
- **MATCH · Clock and purse at prologue beat 62**. MD measured `[16, 0]`. Godot measured `[16, 0]`. This comparison excludes the later service fixture. [MD lucia dialogue](md_golden/04_tavern_scene.png) · [Godot lucia dialogue](godot_mirror/04_tavern_scene.png)

## 05  Ferreiro Manor

[Full-size comparison](side_by_side/05_manor_two_stage.png)

### 画面

- **P1 · Manor room framing and portrait window**. The gold tile-and-carpet foyer and separate red-carpet hall are visible across the two sets. MD layers a large portrait window over the room. Godot uses an aspect-fit stage with side margins and a bottom text band, making Marco and the stage legible at the same time. [MD foyer](md_golden/05_manor_two_stage.png) · [MD hall](md_golden/05_manor_two_stage/hall.png) · [MD hall rocco](md_golden/05_manor_two_stage/hall_rocco.png) · [Godot foyer](godot_mirror/05_manor_two_stage.png) · [Godot hall](godot_mirror/05_manor_two_stage/hall.png) · [Godot hall rocco](godot_mirror/05_manor_two_stage/hall_rocco.png)

### 菜单

- **P1 · Continue control during a scripted audience**. MD gives the portrait window a small continuation glyph. Godot presents an explicit red Continue button and a global menu affordance during the staged audience. [MD foyer](md_golden/05_manor_two_stage.png) · [MD hall](md_golden/05_manor_two_stage/hall.png) · [Godot foyer](godot_mirror/05_manor_two_stage.png) · [Godot hall](godot_mirror/05_manor_two_stage/hall.png)

### 交互

- **MATCH · Foyer, hall and Rocco handoff**. MD measured `[(22, [[6, 3], [6, 2]]), (25, [[5, 8], [5, 3]]), (54, [[4, 8], [5, 3], [5, 4]])]`. Godot measured `[(22, [[6.0, 3.0], [6.0, 2.0]]), (25, [[5.0, 8.0], [5.0, 3.0]]), (54, [[4.0, 8.0], [5.0, 3.0], [5.0, 4.0]])]`. Compare recorded native choreography cells in the crop-adjusted stage coordinate space. Each pair lists the beat and the visible cast’s cells in the same order. [MD foyer](md_golden/05_manor_two_stage.png) · [MD hall](md_golden/05_manor_two_stage/hall.png) · [MD hall rocco](md_golden/05_manor_two_stage/hall_rocco.png) · [Godot foyer](godot_mirror/05_manor_two_stage.png) · [Godot hall](godot_mirror/05_manor_two_stage/hall.png) · [Godot hall rocco](godot_mirror/05_manor_two_stage/hall_rocco.png)

### 数值状态

- **MATCH · Fixed clock and purse through all three sampled beats**. MD measured `[[17, 0], [17, 0], [17, 0]]`. Godot measured `[[17, 0], [17, 0], [17, 0]]`. Raw MD hall coordinates can retain the gate placement. The cast check above uses SAT-derived choreography. [MD foyer](md_golden/05_manor_two_stage.png) · [MD hall](md_golden/05_manor_two_stage/hall.png) · [MD hall rocco](md_golden/05_manor_two_stage/hall_rocco.png) · [Godot foyer](godot_mirror/05_manor_two_stage.png) · [Godot hall](godot_mirror/05_manor_two_stage/hall.png) · [Godot hall rocco](godot_mirror/05_manor_two_stage/hall_rocco.png)

## 06  Shipyard

[Full-size comparison](side_by_side/06_shipyard_menus.png)

### 画面

- **P1 · Room, price and ship-spec presentation**. The native yard keeps a narrow parchment menu over the room and occupies the whole screen with the ship-spec card. Godot crops the same yard into a center stage with a separate quote wing and a touch grid for categories. The hull plate and spec readout stay beside the available choices. [MD menu](md_golden/06_shipyard_menus.png) · [MD specs](md_golden/06_shipyard_menus/specs.png) · [Godot menu](godot_mirror/06_shipyard_menus.png) · [Godot menu s23u](godot_mirror/06_shipyard_menus/menu_s23u.png) · [Godot specs](godot_mirror/06_shipyard_menus/specs.png)

### 菜单

- **MATCH (former P0-10) · Shipyard category order**. MD, model and rendered Godot orders are ['build', 'buy_used', 'repair', 'sell', 'remodel', 'invest'], ['build', 'buy_used', 'repair', 'sell', 'remodel', 'invest'] and ['build', 'buy_used', 'repair', 'sell', 'remodel', 'invest']. Repair is third. [MD menu](md_golden/06_shipyard_menus.png) · [Godot menu](godot_mirror/06_shipyard_menus.png) · [voyage-catalog/joao_opening.gd:3862](../../voyage-catalog/joao_opening.gd#L3862) · [voyage-catalog/interior_ui/scripts/shipyard_menu_panel.gd:122](../../voyage-catalog/interior_ui/scripts/shipyard_menu_panel.gd#L122)
- **P1 (former P0-11) · Category-first remodel**. MD offers 船首像 → 武装 → 積載割合 → 船名変更 before ship selection. Godot renders Figurehead, Guns, Layout and Rename first, then adds an optional rig service. Choosing Figurehead opens an unselected two-vessel picker. Selecting the escort opens the quote. [MD remodel](md_golden/06_shipyard_menus/remodel.png) · [MD remodel choices](md_golden/06_shipyard_menus/remodel_choices.png) · [Godot remodel](godot_mirror/06_shipyard_menus/remodel.png) · [Godot remodel vessels](godot_mirror/06_shipyard_menus/remodel_vessels.png) · [Godot remodel choices](godot_mirror/06_shipyard_menus/remodel_choices.png) · [voyage-catalog/joao_opening.gd:3989](../../voyage-catalog/joao_opening.gd#L3989) · [voyage-catalog/interior_ui/scripts/shipyard_menu_panel.gd:221](../../voyage-catalog/interior_ui/scripts/shipyard_menu_panel.gd#L221)

### 交互

- **MATCH (former P0-12) · Repair entry on a sound starter ship**. Both Repair categories open with a sound Hermes II. Godot lists its condition as 100/100 and disables the charge because the hull needs no work. [MD menu](md_golden/06_shipyard_menus.png) · [MD repair](md_golden/06_shipyard_menus/repair.png) · [Godot menu](godot_mirror/06_shipyard_menus.png) · [Godot repair](godot_mirror/06_shipyard_menus/repair.png) · [voyage-catalog/joao_opening.gd:3862](../../voyage-catalog/joao_opening.gd#L3862) · [voyage-catalog/interior_ui/scripts/shipyard_menu_panel.gd:180](../../voyage-catalog/interior_ui/scripts/shipyard_menu_panel.gd#L180)
- **P1 · Disabled choices explain the same restrictions earlier**. With only the flagship, MD Sell opens Rocco’s refusal. MD Industrial Investment opens a refusal because Lisbon is a capital. Godot displays the reasons on disabled tiles. Supplemental runs open Used in Lisbon, Sell with an eligible escort, and Invest in Madeira, where industrial investment is allowed. [MD sell](md_golden/06_shipyard_menus/sell.png) · [MD invest](md_golden/06_shipyard_menus/invest.png) · [MD buy level2](md_golden/06_shipyard_menus/buy_level2.png) · [Godot menu](godot_mirror/06_shipyard_menus.png) · [Godot buy level2](godot_mirror/06_shipyard_menus/buy_level2.png) · [Godot sell](godot_mirror/06_shipyard_menus/sell.png) · [Godot invest](godot_mirror/06_shipyard_menus/invest.png)

### 数值状态

- **MATCH · Barcha build specifications**. MD measured `[24, 20, 20, 10, [70, 80]]`. Godot measured `[24, 20, 20, 10, [70.0, 80.0]]`. Fields are maximum hull, crew, cargo, gunports and the two sailing ratings. The MD material selection follows the specs screen. Godot puts materials alongside the quote. [MD specs](md_golden/06_shipyard_menus/specs.png) · [MD materials](md_golden/06_shipyard_menus/materials.png) · [Godot specs](godot_mirror/06_shipyard_menus/specs.png) · [Godot build list](godot_mirror/06_shipyard_menus/build_list.png)

## 07  Trading Post

[Full-size comparison](side_by_side/07_market_flow.png)

### 画面

- **P1 · Trading room and persistent checkout**. MD places four lines of parchment over the counter, then changes to full-screen goods and quantity leaves. Godot retains a centered room and portrait greeting with a goods wall and quantity wing. It shows receipts and current stocks while the room stays visible. [MD menu](md_golden/07_market_flow.png) · [MD goods](md_golden/07_market_flow/goods.png) · [MD quantity](md_golden/07_market_flow/quantity.png) · [Godot menu](godot_mirror/07_market_flow.png) · [Godot menu s23u](godot_mirror/07_market_flow/menu_s23u.png) · [Godot goods](godot_mirror/07_market_flow/goods.png) · [Godot quantity](godot_mirror/07_market_flow/quantity.png)

### 菜单

- **MATCH (former P0-13) · Buy-list ordering and preferred good**. The MD sheet converted to row order is [11, 12, 14, 15, 21, 24, 25, 41, 44, 16]. The mounted Godot tiles read [11, 12, 14, 15, 21, 24, 25, 41, 44, 16], starting with dairy and ending with rock salt on the right. [MD goods](md_golden/07_market_flow/goods.png) · [Godot goods](godot_mirror/07_market_flow/goods.png) · [voyage-catalog/interior_ui/scripts/market_panel.gd:413](../../voyage-catalog/interior_ui/scripts/market_panel.gd#L413)
- **P1 · Four market roles presented as tabs and an investment tile**. Native root reads 商品購入 → 積荷売却 → 商業投資 → 相場・物価. Godot uses Buy, Sell and Market Rates tabs, with investment as a secondary button. Lisbon's native investment attempt explains the capital restriction. The remake shows the restriction with a disabled control. Ship cargo can be sold in one action from the remake’s ledger. [MD menu](md_golden/07_market_flow.png) · [MD invest](md_golden/07_market_flow/invest.png) · [MD inspect](md_golden/07_market_flow/inspect.png) · [MD sell](md_golden/07_market_flow/sell.png) · [Godot menu](godot_mirror/07_market_flow.png) · [Godot inspect](godot_mirror/07_market_flow/inspect.png) · [Godot sell](godot_mirror/07_market_flow/sell.png)

### 交互

- **P1 (former P0-14) · Ship selection before purchase quantity**. MD acknowledges the quote, selects Hermes II and then opens quantity. Godot displays the quote and ship choices together. Quantity and settlement unlock only after a ship is chosen, even with a single flagship. A second purchase goes to the selected escort while preserving the flagship's cargo. [MD goods](md_golden/07_market_flow/goods.png) · [MD select ship](md_golden/07_market_flow/select_ship.png) · [MD quantity](md_golden/07_market_flow/quantity.png) · [Godot goods](godot_mirror/07_market_flow/goods.png) · [Godot select ship](godot_mirror/07_market_flow/select_ship.png) · [Godot quantity](godot_mirror/07_market_flow/quantity.png) · [Godot quantity escort](godot_mirror/07_market_flow/quantity_escort.png) · [Godot bought escort](godot_mirror/07_market_flow/bought_escort.png) · [voyage-catalog/interior_ui/scripts/market_panel.gd:662](../../voyage-catalog/interior_ui/scripts/market_panel.gd#L662) · [voyage-catalog/interior_ui/scripts/market_panel.gd:704](../../voyage-catalog/interior_ui/scripts/market_panel.gd#L704)
- **MATCH · Cancel leaves the dairy trade uncommitted**. MD measured `True`. Godot measured `True`. MD B cancels the native quantity stage. Godot's right-click returns to overview without changing cash or dairy stock. [MD quantity](md_golden/07_market_flow/quantity.png) · [MD quantity cancel](md_golden/07_market_flow/quantity_cancel.png) · [Godot quantity](godot_mirror/07_market_flow/quantity.png) · [Godot quantity cancel](godot_mirror/07_market_flow/quantity_cancel.png)

### 数值状态

- **MATCH · Ten Lisbon buy quotes**. MD measured `{11: 36, 14: 33, 21: 79, 25: 56, 44: 145, 12: 24, 15: 43, 24: 91, 41: 145, 16: 45}`. Godot measured `{11: 36, 12: 24, 14: 33, 15: 43, 16: 45, 21: 79, 24: 91, 25: 56, 41: 145, 44: 145}`. Dictionary keys are commodity IDs. The MD full-screen price list and Godot model use the same day and cash basis. Both screens apply the 20% buy-tax context. [MD goods](md_golden/07_market_flow/goods.png) · [Godot goods](godot_mirror/07_market_flow/goods.png)
- **MATCH · Dairy quote ceiling**. MD measured `27`. Godot measured `27`. Both reach a limit of 27 for the 1,000-gold fixture. [MD quantity](md_golden/07_market_flow/quantity.png) · [Godot quantity](godot_mirror/07_market_flow/quantity.png)
- **MATCH · One dairy purchase settles identically**. MD measured `[11, 1, 36, 1000, 964, 1]`. Godot measured `[11, 1, 36, 1000, 964, 1]`. Fields are commodity ID, quantity, unit price, gold before, gold after and cargo delta. The purse moves from 1,000 to 964 and the ship gains one unit. [MD quantity](md_golden/07_market_flow/quantity.png) · [MD bought one](md_golden/07_market_flow/bought_one.png) · [Godot quantity](godot_mirror/07_market_flow/quantity.png) · [Godot bought one](godot_mirror/07_market_flow/bought_one.png)
- **待验证 · Sell settlement, multi-ship allocation, haggling and commercial investment**. Both sets show the sale and price views. The Godot escort checkout was settled. A paired MD escort transaction, completed sale, haggling, and successful commercial investment remain unverified. [MD sell](md_golden/07_market_flow/sell.png) · [MD inspect](md_golden/07_market_flow/inspect.png) · [MD invest](md_golden/07_market_flow/invest.png) · [Godot sell](godot_mirror/07_market_flow/sell.png) · [Godot inspect](godot_mirror/07_market_flow/inspect.png)

## 08  Port Office

[Full-size comparison](side_by_side/08_port_office_flow.png)

### 画面

- **P1 · Port Office room and provision layout**. MD overlays its limited command sheet on the room, then uses a full-screen fleet provision table. Godot keeps the stage visible with a left departure action and a right supply wing. The 960×540 and 1158×540 captures show the persistent header and facility dock. [MD menu](md_golden/08_port_office_flow.png) · [MD supply fleet](md_golden/08_port_office_flow/supply_fleet.png) · [MD supply ship](md_golden/08_port_office_flow/supply_ship.png) · [Godot menu](godot_mirror/08_port_office_flow.png) · [Godot menu s23u](godot_mirror/08_port_office_flow/menu_s23u.png)

### 菜单

- **P1 (former P0-15) · Mooring branch and dock service**. MD root reads 出航 → 補給 → 係留. Its Mooring clerk reports an empty dock with five berths. Godot provides ten berths per port and shows the active fleet cap separately. The live buttons moved the escort into the Lisbon dock and back into the fleet. The autosave restored the stored berth and the flagship stayed active throughout. [MD menu](md_golden/08_port_office_flow.png) · [MD mooring](md_golden/08_port_office_flow/mooring.png) · [Godot menu](godot_mirror/08_port_office_flow.png) · [Godot mooring](godot_mirror/08_port_office_flow/mooring.png) · [Godot mooring fleet](godot_mirror/08_port_office_flow/mooring_fleet.png) · [Godot mooring stored](godot_mirror/08_port_office_flow/mooring_stored.png) · [Godot mooring retrieved](godot_mirror/08_port_office_flow/mooring_retrieved.png) · [voyage-catalog/opening_view.gd:1672](../../voyage-catalog/opening_view.gd#L1672) · [voyage-catalog/joao_opening.gd:4282](../../voyage-catalog/joao_opening.gd#L4282) · [voyage-catalog/joao_opening.gd:4299](../../voyage-catalog/joao_opening.gd#L4299)

### 交互

- **MATCH (former P0-16) · Ship information on the Sail confirmation**. MD A opens the Hermes II readout at Sail confirmation. Godot A and the touch tile open the fleet sheet with crew, watches, ration rates, water and food. Both paths return to the same pending confirmation. [MD sail prompt](md_golden/08_port_office_flow/sail_prompt.png) · [MD ship info](md_golden/08_port_office_flow/ship_info.png) · [Godot sail prompt](godot_mirror/08_port_office_flow/sail_prompt.png) · [Godot ship info](godot_mirror/08_port_office_flow/ship_info.png) · [Godot ship info touch](godot_mirror/08_port_office_flow/ship_info_touch.png) · [voyage-catalog/opening_view.gd:1735](../../voyage-catalog/opening_view.gd#L1735) · [voyage-catalog/opening_view.gd:2196](../../voyage-catalog/opening_view.gd#L2196)
- **P1 · Provision shortcuts replace full-screen drill-down**. MD drills from Supply to fleet/ship selection, then to water, food, materials and ammo columns and a numeric purchase prompt. Godot exposes those goods as tiles with Load/Unload, presets, MAX and ±1/±10 controls. The capture used a single flagship, so switching between ships was outside the exercised case. [MD supply fleet](md_golden/08_port_office_flow/supply_fleet.png) · [MD supply ship](md_golden/08_port_office_flow/supply_ship.png) · [MD water quote](md_golden/08_port_office_flow/water_quote.png) · [MD food quote](md_golden/08_port_office_flow/food_quote.png) · [Godot menu](godot_mirror/08_port_office_flow.png) · [Godot water quote](godot_mirror/08_port_office_flow/water_quote.png) · [Godot food quote](godot_mirror/08_port_office_flow/food_quote.png)

### 数值状态

- **MATCH · Four Lisbon provision quotes**. MD measured `[0, 20, 90, 122]`. Godot measured `[0, 20, 90, 122]`. Order is water, food, materials and ammunition. Amounts are gold per barrel. [MD water quote](md_golden/08_port_office_flow/water_quote.png) · [MD food quote](md_golden/08_port_office_flow/food_quote.png) · [MD materials quote](md_golden/08_port_office_flow/materials_quote.png) · [MD ammo quote](md_golden/08_port_office_flow/ammo_quote.png) · [Godot menu](godot_mirror/08_port_office_flow.png)
- **MATCH · One-barrel water and food settlement**. MD measured `[{'unit_price': 0, 'supply_delta_tenths': 10}, {'unit_price': 20, 'supply_delta_tenths': 10}]`. Godot measured `[{'supply_delta_tenths': 10, 'unit_price': 0}, {'supply_delta_tenths': 10, 'unit_price': 20}]`. Each transaction adds 10 tenths. Water costs 0 and food costs 20. The two controllers use distinct UI flows. [MD water one](md_golden/08_port_office_flow/water_one.png) · [MD food one](md_golden/08_port_office_flow/food_one.png) · [Godot water one](godot_mirror/08_port_office_flow/water_one.png) · [Godot food one](godot_mirror/08_port_office_flow/food_one.png)

## 09  Inn, Bank, Guild and Item Shop

[Full-size comparison](side_by_side/09_inn_bank_guild_shop.png)

### 画面

- **MATCH (former P0-17) · Dedicated Inn room**. The native inn has beds, a raised back section and a lodging desk. Godot mounts `art/rooms/inn.png` and places an innkeeper and lodger there. 598/621 projected artwork samples match within eight RGB levels per channel after the room's display filter and actor overlays. [MD inn menu](md_golden/09_inn_bank_guild_shop.png) · [Godot inn menu](godot_mirror/09_inn_bank_guild_shop.png) · [voyage-catalog/opening_view.gd:2840](../../voyage-catalog/opening_view.gd#L2840)

### 菜单

- **MATCH (former P0-18) · Guild top-level information branches**. MD offers 仕事の斡旋 → 国の情報 → 港の位置. Godot’s clerk opens Job Brokerage, Nation Info and Port Locations. The captured sheets show live jobs, six country relationships and the coordinates returned for Lisbon. [MD guild jobs](md_golden/09_inn_bank_guild_shop/guild_jobs.png) · [Godot guild root](godot_mirror/09_inn_bank_guild_shop/guild_root.png) · [Godot guild jobs](godot_mirror/09_inn_bank_guild_shop/guild_jobs.png) · [Godot guild nations](godot_mirror/09_inn_bank_guild_shop/guild_nations.png) · [Godot guild ports](godot_mirror/09_inn_bank_guild_shop/guild_ports.png) · [voyage-catalog/opening_view.gd:1741](../../voyage-catalog/opening_view.gd#L1741) · [voyage-catalog/opening_view.gd:2463](../../voyage-catalog/opening_view.gd#L2463) · [voyage-catalog/opening_view.gd:2478](../../voyage-catalog/opening_view.gd#L2478)
- **MATCH (former P0-19) · Item Shop Buy/Sell root**. MD opens 購入 → 売却 before item listings. Godot has distinct Buy and Sell roots. The run opens the stock, opens an item detail and lists a held spyglass for sale. The prologue Rapier award stays at the root. [MD shop night menu](md_golden/09_inn_bank_guild_shop/shop_night_menu.png) · [MD shop night list](md_golden/09_inn_bank_guild_shop/shop_night_list.png) · [MD shop night item](md_golden/09_inn_bank_guild_shop/shop_night_item.png) · [Godot shop night menu](godot_mirror/09_inn_bank_guild_shop/shop_night_menu.png) · [Godot shop night list](godot_mirror/09_inn_bank_guild_shop/shop_night_list.png) · [Godot shop item](godot_mirror/09_inn_bank_guild_shop/shop_item.png) · [Godot shop sell](godot_mirror/09_inn_bank_guild_shop/shop_sell.png) · [voyage-catalog/opening_view.gd:1755](../../voyage-catalog/opening_view.gd#L1755)
- **P1 · Inn lobby and bank counters as direct controls**. MD inn starts with 港の情報 → 宿泊, with port information shown disabled in this visit. Godot shows Return to Street and a context-specific Officer Meeting, with lodging in its own wing. The bank displays a live balance and numeric ledger beside operation tiles. [MD inn menu](md_golden/09_inn_bank_guild_shop.png) · [MD bank](md_golden/09_inn_bank_guild_shop/bank.png) · [Godot inn menu](godot_mirror/09_inn_bank_guild_shop.png) · [Godot bank](godot_mirror/09_inn_bank_guild_shop/bank.png)
- **MATCH · Bank operations in order**. MD measured `['deposit', 'withdraw', 'loan', 'repay']`. Godot measured `['deposit', 'withdraw', 'loan', 'repay']`. Deposit, Withdraw, Borrow, Repay. [MD bank](md_golden/09_inn_bank_guild_shop/bank.png) · [Godot bank](godot_mirror/09_inn_bank_guild_shop/bank.png)

### 交互

- **P1 · Wake-hour picker and sleep transition**. MD offers 08:00 in a prompt and B opens a 0–23 hour entry. Godot exposes the numeric hour before checkout and visibly accepts 22 as an alternative. The overnight result was exercised with 08:00. [MD inn wake prompt](md_golden/09_inn_bank_guild_shop/inn_wake_prompt.png) · [MD inn custom hour](md_golden/09_inn_bank_guild_shop/inn_custom_hour.png) · [MD inn 0800](md_golden/09_inn_bank_guild_shop/inn_0800.png) · [Godot inn menu](godot_mirror/09_inn_bank_guild_shop.png) · [Godot inn custom hour](godot_mirror/09_inn_bank_guild_shop/inn_custom_hour.png) · [Godot inn 0800](godot_mirror/09_inn_bank_guild_shop/inn_0800.png)
- **MATCH · Guild free-walk tile**. MD measured `[7, 10]`. Godot measured `[7.0, 10.0]`. MD reaches (7,10) after Left then Up from the spawn. Godot hands over free movement at (7,10) before the clerk interaction. Initial placement and movement sequence remain distinct. [MD guild entry](md_golden/09_inn_bank_guild_shop/guild_entry.png) · [MD guild free walk](md_golden/09_inn_bank_guild_shop/guild_free_walk.png) · [Godot guild free walk](godot_mirror/09_inn_bank_guild_shop/guild_free_walk.png) · [Godot guild jobs](godot_mirror/09_inn_bank_guild_shop/guild_jobs.png)

### 数值状态

- **MATCH · Inn wake and exit**. MD measured `[16, [11, 16], 1000]`. Godot measured `[16, [11, 16], 1000]`. The fields are tick, street cell and purse. Both show May 18 at 08:00 outside the Lisbon inn. [MD inn 0800](md_golden/09_inn_bank_guild_shop/inn_0800.png) · [Godot inn 0800](godot_mirror/09_inn_bank_guild_shop/inn_0800.png)
- **MATCH · Shop day/night admission**. MD measured `{'18': True, '3': False, '4': True, '5': True, '6': False}`. Godot measured `{'18': True, '3': False, '4': True, '5': True, '6': False}`. The 09:00, 02:00 and 02:30 entrances open. 01:30 and 03:00 are denied. The corresponding daytime and 02:00 inventory lists show the quadrant, telescope and rapier. [MD shop day menu](md_golden/09_inn_bank_guild_shop/shop_day_menu.png) · [MD shop night list](md_golden/09_inn_bank_guild_shop/shop_night_list.png) · [MD shop tick 3](md_golden/09_inn_bank_guild_shop/shop_tick_3.png) · [MD shop tick 5](md_golden/09_inn_bank_guild_shop/shop_tick_5.png) · [MD shop tick 6](md_golden/09_inn_bank_guild_shop/shop_tick_6.png) · [Godot shop day menu](godot_mirror/09_inn_bank_guild_shop/shop_day_menu.png) · [Godot shop night list](godot_mirror/09_inn_bank_guild_shop/shop_night_list.png) · [Godot shop tick 3](godot_mirror/09_inn_bank_guild_shop/shop_tick_3.png) · [Godot shop tick 5 menu](godot_mirror/09_inn_bank_guild_shop/shop_tick_5_menu.png) · [Godot shop tick 6](godot_mirror/09_inn_bank_guild_shop/shop_tick_6.png)
- **待验证 · Bank and Guild transaction settlement**. Both present a deposit restriction with a purse of exactly 1,000. The captures inspect deposit, withdrawal, borrowing and repayment screens and the clerk’s offers. Successful payouts, loan interest and job acceptance/time limits lack paired transaction traces. [MD bank deposit](md_golden/09_inn_bank_guild_shop/bank_deposit.png) · [MD bank withdraw](md_golden/09_inn_bank_guild_shop/bank_withdraw.png) · [MD bank loan](md_golden/09_inn_bank_guild_shop/bank_loan.png) · [MD bank repay](md_golden/09_inn_bank_guild_shop/bank_repay.png) · [MD guild jobs](md_golden/09_inn_bank_guild_shop/guild_jobs.png) · [Godot bank option 0](godot_mirror/09_inn_bank_guild_shop/bank_option_0.png) · [Godot bank option 1](godot_mirror/09_inn_bank_guild_shop/bank_option_1.png) · [Godot bank option 2](godot_mirror/09_inn_bank_guild_shop/bank_option_2.png) · [Godot bank option 3](godot_mirror/09_inn_bank_guild_shop/bank_option_3.png) · [Godot guild jobs](godot_mirror/09_inn_bank_guild_shop/guild_jobs.png)

## 10  Sea chart and commands

[Full-size comparison](side_by_side/10_sea_chart_and_menu.png)

### 画面

- **P1 (former P0-20) · Coast camera and flagship proportions**. The MD departure frame centers a 16×16 flagship. Godot renders 44.66 × 24 chart cells on PC and 53.02 × 24 on S23U. The centered 16×16 atlas sprite draws at 40.67 pixels high in both. The GPU matches 162/162 opaque sprite centers on PC and 162/162 on S23U within 18 RGB distance. Wider viewports keep more longitude in view. [MD chart](md_golden/10_sea_chart_and_menu.png) · [Godot chart](godot_mirror/10_sea_chart_and_menu.png) · [Godot chart s23u](godot_mirror/10_sea_chart_and_menu/chart_s23u.png) · [voyage-catalog/lisbon_sea.gd:1020](../../voyage-catalog/lisbon_sea.gd#L1020) · [voyage-catalog/lisbon_sea.gd:1064](../../voyage-catalog/lisbon_sea.gd#L1064)
- **P1 · Desktop sea HUD and shortcuts**. MD's sampled base chart shows the year/date stamp. Godot overlays journey days, provisions, crew and input hints, with chart, observe, shore and dock buttons. Wind readout appears in the survey and under some other helm states. The screenshots at PC and phone-shaped viewport sizes both use the desktop profile. Native current/coordinate/minimap rendering and the remake's separate touch HUD lack a paired sample. [MD chart](md_golden/10_sea_chart_and_menu.png) · [Godot chart](godot_mirror/10_sea_chart_and_menu.png) · [Godot chart s23u](godot_mirror/10_sea_chart_and_menu/chart_s23u.png) · [Godot sea survey](godot_mirror/10_sea_chart_and_menu/sea_survey.png)

### 菜单

- **P1 (former P0-21) · Sea B, C and Start command roots**. MD uses B for information, C for sailing orders and Start for system commands. Godot opens all three independently. The labeled C console includes lookout, port travel, signal, attack and negotiation alongside fleet-management shortcuts. The run opens Lisbon’s dock prompt, hails a staged live contact, starts combat from Attack, and restores the stored helm via Start. [MD sailing menu](md_golden/10_sea_chart_and_menu/sailing_menu.png) · [MD info menu](md_golden/10_sea_chart_and_menu/info_menu.png) · [MD system](md_golden/10_sea_chart_and_menu/system.png) · [MD lookout](md_golden/10_sea_chart_and_menu/lookout.png) · [MD signal](md_golden/10_sea_chart_and_menu/signal.png) · [MD port travel](md_golden/10_sea_chart_and_menu/port_travel.png) · [MD attack](md_golden/10_sea_chart_and_menu/attack.png) · [MD negotiate](md_golden/10_sea_chart_and_menu/negotiate.png) · [Godot info menu](godot_mirror/10_sea_chart_and_menu/info_menu.png) · [Godot sailing menu](godot_mirror/10_sea_chart_and_menu/sailing_menu.png) · [Godot sea fleets](godot_mirror/10_sea_chart_and_menu/sea_fleets.png) · [Godot system](godot_mirror/10_sea_chart_and_menu/system.png) · [Godot system chart](godot_mirror/10_sea_chart_and_menu/system_chart.png) · [Godot system places](godot_mirror/10_sea_chart_and_menu/system_places.png) · [Godot system loaded](godot_mirror/10_sea_chart_and_menu/system_loaded.png) · [Godot travel dock prompt](godot_mirror/10_sea_chart_and_menu/travel_dock_prompt.png) · [Godot signal reply](godot_mirror/10_sea_chart_and_menu/signal_reply.png) · [Godot attack target](godot_mirror/10_sea_chart_and_menu/attack_target.png) · [Godot attack engaged](godot_mirror/10_sea_chart_and_menu/attack_engaged.png) · [voyage-catalog/opening_view.gd:2196](../../voyage-catalog/opening_view.gd#L2196) · [voyage-catalog/opening_view.gd:3363](../../voyage-catalog/opening_view.gd#L3363) · [voyage-catalog/interior_ui/scripts/sea_commands_panel.gd:14](../../voyage-catalog/interior_ui/scripts/sea_commands_panel.gd#L14)

### 交互

- **P1 · Helm console and chart access**. MD selects a branch with its controller and closes back to the chart. Godot uses the separate Observe/Chart buttons or sea console, with Escape resuming the helm. The panel keeps resource and endurance readouts while selecting a service. [MD sailing menu](md_golden/10_sea_chart_and_menu/sailing_menu.png) · [MD lookout](md_golden/10_sea_chart_and_menu/lookout.png) · [Godot chart](godot_mirror/10_sea_chart_and_menu.png) · [Godot sailing menu](godot_mirror/10_sea_chart_and_menu/sailing_menu.png) · [Godot sea rations](godot_mirror/10_sea_chart_and_menu/sea_rations.png) · [Godot sea formation](godot_mirror/10_sea_chart_and_menu/sea_formation.png)

### 数值状态

- **MATCH · First sailing cell and starting ration debit**. MD measured `[[118, 358], [79, 79], -21, 20]`. Godot measured `[[118.0, 358.0], [79, 79], -21, 20]`. Both use (118,358), with 79 tenths each of water and food after the first 21-tenth debit for 20 crew. [MD chart](md_golden/10_sea_chart_and_menu.png) · [Godot chart](godot_mirror/10_sea_chart_and_menu.png)
- **MATCH (former P0-22) · Clock at first free sail**. The 09:00 office fixtures each reach first free sail at half-hour tick 28 (MD) and 28 (Godot). The normal Sail and Confirm buttons drive the Godot transition. [MD chart](md_golden/10_sea_chart_and_menu.png) · [Godot chart](godot_mirror/10_sea_chart_and_menu.png) · [voyage-catalog/joao_opening.gd:2335](../../voyage-catalog/joao_opening.gd#L2335)
- **MATCH (former P0-23) · Consistent voyage-day readout**. The Godot chart displays `航海 1 天`. Sea Commands displays `赫尔墨斯二号   ·   航海 1 天   ·   13.5 节` for the same first-sail state. The MD base chart displays the calendar date. This verification covers consistency between Godot's two added day readouts. [MD chart](md_golden/10_sea_chart_and_menu.png) · [Godot chart](godot_mirror/10_sea_chart_and_menu.png) · [Godot sailing menu](godot_mirror/10_sea_chart_and_menu/sailing_menu.png) · [voyage-catalog/opening_view.gd:4058](../../voyage-catalog/opening_view.gd#L4058) · [voyage-catalog/interior_ui/scripts/sea_commands_panel.gd:233](../../voyage-catalog/interior_ui/scripts/sea_commands_panel.gd#L233)
- **待验证 · Fleet AI, sail settings, weather and music waveform**. The MD opening shows a nearby sail and battle replay later identifies Rafael Serrão. The Godot first chart has its own fleet seed and the sampled contact panel has no fleet in range. Matching fleet schedule, current/wind, advance while idle, sail settings, and waveform need common seed/coordinates and playback intervals. [MD chart](md_golden/10_sea_chart_and_menu.png) · [MD lookout](md_golden/10_sea_chart_and_menu/lookout.png) · [MD attack](md_golden/10_sea_chart_and_menu/attack.png) · [Godot chart](godot_mirror/10_sea_chart_and_menu.png) · [Godot sea fleets](godot_mirror/10_sea_chart_and_menu/sea_fleets.png) · [Godot sea survey](godot_mirror/10_sea_chart_and_menu/sea_survey.png)

## 11  Seville river and dock prompt

[Full-size comparison](side_by_side/11_sea_seville_bump_dock.png)

### 画面

- **P1 · Harbor prompt layout**. The MD room-sized chart stays bright and displays Rocco in a bottom dialogue scroll with two illustrated icons. Godot darkens the surrounding chart, moves the notice to a centered panel and uses explicit text buttons. The wider chart changes the visible approach and apparent ship size. [MD dock prompt](md_golden/11_sea_seville_bump_dock.png) · [Godot dock prompt](godot_mirror/11_sea_seville_bump_dock.png) · [Godot dock prompt s23u](godot_mirror/11_sea_seville_bump_dock/dock_prompt_s23u.png)

### 菜单

- **MATCH · Two docking choices and correct port**. The observed prompts refer to Seville and provide a confirm/cancel choice. MD uses セビリア港に寄港します / よろしいですか. Godot shows 要停靠 塞维利亚 吗？, 继续航行 and 停靠. [MD dock prompt](md_golden/11_sea_seville_bump_dock.png) · [Godot dock prompt](godot_mirror/11_sea_seville_bump_dock.png)

### 交互

- **MATCH · Cancel stays at sea and confirm loads the street**. MD measured `[True, True]`. Godot measured `[True, True]`. An Up bump creates the prompt. MD B cancels and C docks. Godot Continue Sailing cancels and Enter activates the focused Dock button. Both land outside the Port Office. [MD dock prompt](md_golden/11_sea_seville_bump_dock.png) · [MD cancel](md_golden/11_sea_seville_bump_dock/cancel.png) · [MD docked](md_golden/11_sea_seville_bump_dock/docked.png) · [Godot dock prompt](godot_mirror/11_sea_seville_bump_dock.png) · [Godot cancel](godot_mirror/11_sea_seville_bump_dock/cancel.png) · [Godot docked](godot_mirror/11_sea_seville_bump_dock/docked.png)
- **待验证 · Full river route and approach position**. MD sailed from Lisbon and reached the prompt at (143,374) via controller input. Godot started at (130,376), recorded its independent river passage to about (142.03125,374), then used a berth reset to (142,374) before the successful Up bump. That reset limits the evidence to the sampled river steering and local docking behavior. [MD approach](md_golden/11_sea_seville_bump_dock/approach.png) · [MD dock prompt](md_golden/11_sea_seville_bump_dock.png) · [Godot approach](godot_mirror/11_sea_seville_bump_dock/approach.png) · [Godot dock prompt](godot_mirror/11_sea_seville_bump_dock.png)

### 数值状态

- **MATCH · Seville arrival tile, port, gold, and docking cost**. MD measured `[[13, 23], 1, 1000, 1]`. Godot measured `[[13, 23], 1, 1000, 1]`. Both settle at (13,23) in port ID 1, retain 1,000 gold and add one half-hour on confirm. Godot crosses midnight. [MD dock prompt](md_golden/11_sea_seville_bump_dock.png) · [MD docked](md_golden/11_sea_seville_bump_dock/docked.png) · [Godot dock prompt](godot_mirror/11_sea_seville_bump_dock.png) · [Godot docked](godot_mirror/11_sea_seville_bump_dock/docked.png)
- **待验证 · End-to-end route calendar and ration usage**. The original is at 06:30 on May 19 with 37/37 tenths at the prompt. The remake is at 23:30 on May 17 with 79/79. The separate routes, elapsed times and berth setup leave full-voyage timing and ration usage unverified. The docking step consumes no supplies in either trace. [MD approach](md_golden/11_sea_seville_bump_dock/approach.png) · [MD dock prompt](md_golden/11_sea_seville_bump_dock.png) · [MD docked](md_golden/11_sea_seville_bump_dock/docked.png) · [Godot approach](godot_mirror/11_sea_seville_bump_dock/approach.png) · [Godot dock prompt](godot_mirror/11_sea_seville_bump_dock.png) · [Godot docked](godot_mirror/11_sea_seville_bump_dock/docked.png)

## 12  Naval battle and deck duel

[Full-size comparison](side_by_side/12_battle_and_duel.png)

### 画面

- **P1 (former P0-24) · Tactical water, numbered hulls and instruments**. The MD base water is #0044EE (28,114 pixels). The Godot battlefield uses its specified #0044AC (202,494 board pixels), shows a compass and starts at 15:30. All seven staged hulls have visible digit pixels. Legal destination markers appear after opening Move. The water shade and widescreen board framing differ. [MD battle](md_golden/12_battle_and_duel.png) · [MD move hexes](md_golden/12_battle_and_duel/move_hexes.png) · [Godot battle](godot_mirror/12_battle_and_duel.png) · [Godot battle s23u](godot_mirror/12_battle_and_duel/battle_s23u.png) · [Godot move](godot_mirror/12_battle_and_duel/move.png) · [voyage-catalog/naval_battle_view.gd:707](../../voyage-catalog/naval_battle_view.gd#L707) · [voyage-catalog/naval_battle_view.gd:870](../../voyage-catalog/naval_battle_view.gd#L870)

### 菜单

- **P1 (former P0-25) · Tactical category and targeting hierarchy**. Godot has Move, Attack, Information and Tactics at the root. Move opens destination and heading selection. Attack offers gunfire, boarding and a duel in range. Information switches between the own and opposing fleets without spending a turn. The single sheet combines ship and commander readouts that MD splits into separate leaves. [MD battle](md_golden/12_battle_and_duel.png) · [MD battle information](md_golden/12_battle_and_duel/battle_information.png) · [MD choose hex](md_golden/12_battle_and_duel/choose_hex.png) · [Godot battle](godot_mirror/12_battle_and_duel.png) · [Godot move](godot_mirror/12_battle_and_duel/move.png) · [Godot heading](godot_mirror/12_battle_and_duel/heading.png) · [Godot attack](godot_mirror/12_battle_and_duel/attack.png) · [Godot tactics](godot_mirror/12_battle_and_duel/tactics.png) · [Godot fleet own](godot_mirror/12_battle_and_duel/fleet_own.png) · [Godot fleet enemy](godot_mirror/12_battle_and_duel/fleet_enemy.png) · [voyage-catalog/naval_battle.gd:238](../../voyage-catalog/naval_battle.gd#L238) · [voyage-catalog/naval_battle_view.gd:126](../../voyage-catalog/naval_battle_view.gd#L126)

### 交互

- **P1 · Direct tactical input affordances**. The original Move choice asks for a hex and highlights the allowed cells. After opening Move, Godot accepts a click on a legal destination and provides directional buttons. The captured heading choice completes a turn and advances the Godot battle clock to 16:00. [MD choose hex](md_golden/12_battle_and_duel/choose_hex.png) · [MD move hexes](md_golden/12_battle_and_duel/move_hexes.png) · [MD move three hexes](md_golden/12_battle_and_duel/move_three_hexes.png) · [Godot move](godot_mirror/12_battle_and_duel/move.png) · [Godot heading](godot_mirror/12_battle_and_duel/heading.png) · [Godot after round](godot_mirror/12_battle_and_duel/after_round.png)
- **待验证 · Attack entry and deck duel**. The ROM replay pursues Rafael Serrão, confirms the same-nation warning and shows both captain decks before combat. Godot settles the adjacent boarding order (turn advanced or battle resolved: True) and independently opens its generic deck duel from the flagship challenge. The live card exchange was `{'opponent_card': {'action': '招架', 'value': 3}, 'player_card': {'action': '突刺', 'value': 6}, 'score_change': 0}` with the Rapier equipped. The MD golden set has no playable duel. Deck combat rules and equipment parity remain open. [MD target list](md_golden/12_battle_and_duel/target_list.png) · [MD same nation prompt](md_golden/12_battle_and_duel/same_nation_prompt.png) · [MD deck confrontation](md_golden/12_battle_and_duel/deck_confrontation.png) · [MD battle](md_golden/12_battle_and_duel.png) · [Godot attack](godot_mirror/12_battle_and_duel/attack.png) · [Godot boarded](godot_mirror/12_battle_and_duel/boarded.png) · [Godot duel](godot_mirror/12_battle_and_duel/duel.png) · [Godot duel s23u](godot_mirror/12_battle_and_duel/duel_s23u.png) · [Godot duel after card](godot_mirror/12_battle_and_duel/duel_after_card.png)

### 数值状态

- **MATCH · Battle cue selection**. The MD battle gets score index 16 at $1F706C. Godot’s mounted battle selects `res://music/battle.ogg`. This verifies the scene-to-track selection at the battle checkpoint. Waveform and timing comparisons remain open. [MD battle](md_golden/12_battle_and_duel.png) · [Godot battle](godot_mirror/12_battle_and_duel.png)
- **待验证 · Like-for-like battle elapsed time, damage and AI**. MD moves one half-hour from 31 to 32 in ticks after a three-hex maneuver. Godot reaches 16:00 after its move and heading command. Different fleet placements and loadouts leave damage, enemy AI and duel scores unpaired. [MD battle](md_golden/12_battle_and_duel.png) · [MD move three hexes](md_golden/12_battle_and_duel/move_three_hexes.png) · [MD combat damage](md_golden/12_battle_and_duel/combat_damage.png) · [MD after round](md_golden/12_battle_and_duel/after_round.png) · [Godot battle](godot_mirror/12_battle_and_duel.png) · [Godot after round](godot_mirror/12_battle_and_duel/after_round.png) · [Godot boarded](godot_mirror/12_battle_and_duel/boarded.png) · [Godot duel after card](godot_mirror/12_battle_and_duel/duel_after_card.png)

## Combat ROM evidence and capture limits

The native battle can be replayed from its saved start and post-round states. The second row of comparison 12 pairs the native pre-battle dialogue with the live Godot deck duel. The Godot run also records a boarding turn and a resolved card exchange. Deck-duel parity still needs a playable MD capture.
 [MD battle start](md_golden/12_battle_and_duel/battle_start.state) · [MD after one round](md_golden/12_battle_and_duel/battle_after_round.state)

The ROM bytes below were checked against the JP cartridge. The last two rows load effect 4 or 5 and share the call to `$00862C`. The three naval gunfire sites call `$01D69C`. These addresses describe native audio dispatch. The saved MD frames leave duel HP, equipment and card rules unverified. [Native audio probe](../asset-audit/extract_md_audio.py#L73)

| ROM path | Address | Bytes |
|---|---|---|
| naval music dispatch | `0x020CC2` | `4e b9 00 00 85 c6 10 04 2f 00 10 05` |
| naval gunfire 1 | `0x01BAD8` | `4e b9 00 01 d6 9c 4f ef 00 10 42 6e` |
| naval gunfire 2 | `0x01BF52` | `4e b9 00 01 d6 9c 58 8f 70 00 10 39` |
| naval gunfire 3 | `0x01C174` | `4e b9 00 01 d6 9c 4f ef 00 30 42 42` |
| duel hit dispatch | `0x024DFC` | `70 04 60 02 70 05 2f 00 4e b9 00 00` |
| duel evade dispatch | `0x024E00` | `70 05 2f 00 4e b9 00 00 86 2c 50 8b` |

The Godot manifest contains 0 capture issues in supplemental paths.


The supplemental routes now show the Used list, the sound-hull Repair sheet, the escort sale quote, the Madeira investment quote, and the playable flagship duel with a resolved card exchange. [Used](godot_mirror/06_shipyard_menus/buy_level2.png) · [Repair](godot_mirror/06_shipyard_menus/repair.png) · [Sell](godot_mirror/06_shipyard_menus/sell.png) · [Invest](godot_mirror/06_shipyard_menus/invest.png) · [Duel exchange](godot_mirror/12_battle_and_duel/duel_after_card.png)

## Reproduction

From the repository root, capture the live catalog project using Godot 4.5.2, then build the report with Python and Pillow.

```powershell
$env:APPDATA = "F:\dsh\tools\godot-appdata-r13"
$harness = (Resolve-Path work\md-diff).Path
& "F:\dsh\tools\Godot_v4.5.2-stable_win64_console.exe" --path voyage-catalog --rendering-method gl_compatibility --audio-driver Dummy --resolution 960x540 --fixed-fps 60 --script (Join-Path $harness "capture_godot_mirror.gd") -- (Join-Path $harness "godot_mirror")
python -B work\md-diff\compare_dual_engine.py
```

MD ROM SHA-256 `278c5b2800e92f30c1fcb4fa4cbbf34217b17e59f272831b123b017753523a7d`

Genesis Plus GX DLL SHA-256 `1c0a007bdd181a2ac76530f8103cdaf83ebe59c5e349fba4fef2a7b5472ec382`
