"""Evidence-backed findings for the JP MD and Godot parity report."""

from dataclasses import dataclass
from hashlib import sha256
import json
from math import isclose
from pathlib import Path

VISUAL = "画面"
MENU = "菜单"
FLOW = "交互"
STATE = "数值状态"
AXES = (VISUAL, MENU, FLOW, STATE)

OPENING = "opening_view.gd"
GAME = "joao_opening.gd"
TOWN = "port_ui/scripts/port_ui.gd"
INTERIOR = "interior_ui/scripts/interior_view.gd"
MARKET = "interior_ui/scripts/market_panel.gd"
SHIPYARD = "interior_ui/scripts/shipyard_menu_panel.gd"
SEA = "lisbon_sea.gd"
SEA_PANEL = "interior_ui/scripts/sea_commands_panel.gd"
BATTLE = "naval_battle.gd"
BATTLE_VIEW = "naval_battle_view.gd"
MUSIC = "voyage_music.gd"
BRIDGE = "uw2_core/runtime_bridge.gd"
CATALOG = Path(__file__).resolve().parents[2] / "voyage-catalog"
START_TILES = {"CommandSaveTile", "CommandLoadTile", "CommandChartTile", "CommandPortLookupTile", "CommandTitleTile"}


@dataclass(frozen=True)
class Finding:
    rating: str
    axis: str
    name: str
    detail: str
    sources: tuple = ()
    md: tuple = ()
    godot: tuple = ()
    former_p0: int | None = None


def check(axis, name, note, left, right, sources=(), md=(), godot=()):
    """Compare equivalent fields. Fixture setup differences are recorded separately."""
    if left is None or right is None:
        rating = "OPEN"
    else:
        rating = "MATCH" if left == right else "P0"
    return Finding(rating, axis, name, f"MD measured `{left}`. Godot measured `{right}`. {note}", sources, md, godot)


def audit(number, axis, name, detail, conditions, sources, md, godot, resolved="MATCH"):
    failed = [label for label, passed in conditions.items() if not passed]
    rating = "P0" if failed else resolved
    if failed:
        detail += " Checks still failing are " + ", ".join(failed) + "."
    return Finding(rating, axis, name, detail, sources, md, godot, number)


def state(record, shot):
    return record["captures"][shot]["state"]


def onscreen(record, shot):
    return [item for item in record["captures"][shot]["ui"] if item["on_screen"]]


def visible_text(record, shot):
    return " ".join(item.get("text", "") for item in onscreen(record, shot))


def ui_by_name(record, shot):
    return {item["node"].split("/")[-1]: item for item in onscreen(record, shot)}


def action_ids(record, shot):
    return [item["id"] for item in state(record, shot)["actions"]]


def system_restores(gd):
    return (START_TILES <= ui_by_name(gd, "system").keys()
            and gd["captures"]["system_chart"]["extra"]["window_visible"]
            and state(gd, "system_places")["popup"] == "PortLookupPanel"
            and "北纬" in visible_text(gd, "system_places")
            and state(gd, "system_load")["popup"] == "LoadSavePanel"
            and gd["observed"].get("system_save_load") is True)


def native_labels(record, menu):
    return " → ".join(option["jp"] for option in record["menus"][menu]["options"])


def native_checkout_state(record, shot):
    evidence = record["captures"][shot]
    ram_root = Path(__file__).resolve().parent / "md_golden"
    path = (ram_root / evidence["ram"]).resolve()
    if not path.is_relative_to(ram_root):
        raise ValueError(f"RAM path escapes the capture directory: {path}")
    data = path.read_bytes()
    # First cargo quantity byte and ID in the libretro word-swapped dump.
    return evidence["state"]["gold"], data[0x3F3E], data[0x3F49]


def findings(golden, mirror, pixels):
    result = {}
    for function, key in zip(
        (title, street, town_menu, tavern, manor, shipyard, market, pier, facilities, sea, seville, battle),
        sorted(golden),
        strict=True,
    ):
        result[key] = function(golden[key], mirror[key], pixels)
    return result


def title(md, gd, _pixels):
    originals = md["observed"]["grid"]
    remake = gd["observed"]["grid"]
    return [
        Finding("P1", VISUAL, "Portrait presentation",
                "MD uses a sepia ship backdrop with one color portrait and five monochrome portraits. Godot uses six full-color dossiers with age, hometown, prose and scene thumbnails in a framed 3×2 grid. Its title uses a separate artwork and ledger arrangement.",
                md=("select", "title"), godot=("select", "select_s23u", "title")),
        check(MENU, "Captain set", "The same six protagonists are present across the two grids.",
              sorted(sum(originals, [])), sorted(sum(remake, [])), ((OPENING, "func _select_page("),),
              ("select",), ("select",)),
        audit(1, MENU, "Protagonist grid order", f"MD order is {originals}. The mounted Godot grid reads {remake}.",
              {"three-column row order": originals == remake},
              (("captain_profiles.gd", "const ROWS :="), (OPENING, "func _select_page(")),
              ("select",), ("select",)),
        audit(2, FLOW, "Biography, cancel and name confirmation",
              "The MD flow opens a biography and then asks about changing the name. Godot combines biography and editable name in one dialog. All six dossiers were opened and cancelled. The run then started João with his default name and Otto with an edited name after save replacement.",
              {"six real biographies and cancel paths": sorted(gd["observed"]["confirmed_profiles"]) == sorted(sum(originals, [])),
               "default name starts": gd["observed"]["default_start"],
               "edit survives replacement prompt": gd["observed"]["edited_name_retained"],
               "name is rendered in the dialog": "CaptainNameInput" in ui_by_name(gd, "profile_joao")},
              ((OPENING, "func _choose_captain("), (OPENING, "func _confirm_captain(")),
              ("profile_joao", "cancel_profile", "name_entry"),
              ("profile_joao", "cancel_profile", "after_joao", "edited_name", "replace_save", "after_otto"), "P1"),
        Finding("P1", MENU, "Title save and preferences shortcuts",
                "MD Start exposes NEW GAME and CONTINUE. Godot surfaces automatic and manual load as separate controls, includes the catalogue, and puts audio and display preferences in a header.",
                md=("title",), godot=("title",)),
        Finding("OPEN", STATE, "Protagonist stats and title audio",
                "The MD grid contains portraits only. João’s detail displays 18 years, origin and biography. Godot presents them on the card. Gameplay attribute tables and waveform equality remain unverified.",
                md=("profile_joao",), godot=("select",)),
    ]


def street(md, gd, pixels):
    ms = md["captures"]["day"]["state"]
    gs = gd["captures"]["day"]["state"]
    schedule = md["observed"]["pedestrian_hours"]["visible_sat_counts_by_half_hour"]
    dark_cases = ("day", "dusk", "night")
    remake_npcs = [gd["captures"][key]["state"]["town"]["pedestrians_visible"] for key in dark_cases]
    day = gs["town"]
    wide = state(gd, "day_s23u")["town"]
    colors = pixels["town"]["colors"]
    edges = pixels["town"]["edges"]
    camera_ok = all(isclose(sample["visible_tiles"][1], md["captures"]["day"]["native_size"][1] / 16, abs_tol=0.001)
                    and isclose(sample["camera_tiles"][1], ms["town_camera_tiles"][1], abs_tol=0.001)
                    and isclose(sum((sample["camera_tiles"][0], sample["visible_tiles"][0])),
                                sample["map_width_tiles"], abs_tol=0.001)
                    and isclose(sample["player_center"][1], sample["frame"][1] + 0.5 * sample["frame"][3], abs_tol=0.001)
                    and isclose(*sample["tile_pitch"], abs_tol=0.001) for sample in (day, wide))
    camera_readout = " and ".join(f"{sample['visible_tiles'][0]:.2f} × {sample['visible_tiles'][1]:.0f} tiles in a "
                                  f"{sample['frame'][2]:.0f}×{sample['frame'][3]:.0f} play area"
                                  for sample in (day, wide))
    return [
        audit(3, VISUAL, "Street camera and scale",
              f"MD shows 16 × 14 tiles at (27,19) with camera origin {ms['town_camera_tiles']}. "
              f"Godot centers the captain vertically and shows {camera_readout} on PC and S23U. "
              "The framed game view keeps its decorative border. Widening adds columns at the same tile pitch, so more buildings remain visible to the west.",
              {"native vertical crop and square cells": camera_ok,
               "wider horizontal crop at the same pitch": wide["visible_tiles"][0] > day["visible_tiles"][0]
               and isclose(wide["tile_pitch"][1], day["tile_pitch"][1], abs_tol=0.001),
               "rendered map reaches the inner frame edges": all(count == 8 for count in edges.values())},
              ((TOWN, "func _update_world_camera("),), ("day",), ("day", "day_s23u"), "P1"),
        audit(4, VISUAL, "Clock-dependent CRAM palettes",
              "The Lisbon ROM-derived CRAM catalog supplies dawn (05:00), day (09:00), dusk (17:00) and night (21:00). "
              "The GPU frames sample the same Lisbon roof, window, sign and street in each mode. The shoreline is sampled in both animation phases. "
              "The separate MD dusk and night golden frames use a different street position. Dawn is compared to the ROM-derived bank.",
              {"four decoded CRAM banks and clock selections": len(colors) == 4 and all(item["cram_decodes"]
                and item["clock_matches"] for item in colors.values()),
               "all sixteen exact surface pixels": all(item["matching_probes"] == 4 for item in colors.values()),
               "two correct water frames per period": all(item["water_frames"] == 2 and item["water_matches"] for item in colors.values())},
              ((TOWN, "func _md_palette_atlas("), (TOWN, "func _refresh_all(")),
              ("controlled_day", "dusk", "night"),
              ("dawn", "dawn_water", "controlled_day", "controlled_day_water", "dusk", "dusk_water", "night", "night_water")),
        Finding("P1", MENU, "Persistent town HUD",
                "MD shows the date in the upper right and local time in the lower right. Godot adds a captain card with purse, stores and crew, a port plaque with trade/industry indicators, a speed button and a menu button. The Godot clock uses the top corner and 24-hour zero padding.",
                md=("day",), godot=("day", "day_s23u")),
        check(FLOW, "Pedestrian visibility at the three sampled times",
              "The values correspond to 08:30, 17:00 and 21:00. Motion is visible in both capture sets. Pedestrian path and animation cadence remain unverified.",
              [bool(schedule[tick]) for tick in (17, 34, 42)], remake_npcs,
              ((TOWN, "func _street_pedestrians_visible("),), ("day", "dusk", "night", "pedestrian_motion"),
              ("day", "dusk", "night", "pedestrian_motion")),
        check(STATE, "Lisbon day cell, RAM clock and purse",
              "The first MD frame still draws 9:00 while RAM is at 08:30. The subsequent MD frame draws 8:30.",
              [ms["town_cell"], ms["clock_half_hours"], ms["gold"]],
              [gs["town"]["cell"], gs["clock_half_hours"], gs["gold"]], ((TOWN, "func _refresh_all("),),
              ("day", "pedestrian_motion"), ("day",)),
        Finding("OPEN", FLOW, "Roof occlusion and free-walk boundary coverage",
                "Both capture sets include the manor roof and street actor layer. Their roof samples show different moments of the scripted path. Priority-mask footprint, collision edges and a matched NPC motion path need paired frames.",
                md=("roof_rocco",), godot=("roof_rocco",)),
    ]


def town_menu(md, gd, _pixels):
    menu = ui_by_name(gd, "icons")
    branches = {"CommandBookTile", "CommandCargoTile", "CommandFleetTile", "CommandOfficersTile", "CommandCrewTile"}
    cargo = ui_by_name(gd, "cargo")
    cargo_buttons = ("CargoInfoButton", "CargoFormationButton", "CargoListButton")
    cargo_entries = sorted((cargo[name] for name in cargo_buttons if name in cargo), key=lambda item: item["rect"][1])
    formation = ui_by_name(gd, "cargo_formation")
    single = state(gd, "cargo_formation_single")
    transfers = [state(gd, name) for name in ("cargo_formation", "cargo_transferred", "cargo_supplies_transferred")]
    commodity_units = [[ship["cargo"].get("0", 0) for ship in row["formation_holds"]] for row in transfers]
    water_tenths = [[ship["supplies"]["water"] for ship in row["formation_holds"]] for row in transfers]
    stock_choices = " ".join(choice["text"] for choice in formation.get("CargoTransferItem", {}).get("options", []))
    return [
        Finding("P1", VISUAL, "Readable touch overlay",
                "MD keeps the live street bright and places five unlabeled icons in a cross. Godot dims the street and mounts a three-column paper grid with labels. The larger touch targets persist in the S23U layout.",
                md=("icons",), godot=("icons", "icons_s23u")),
        audit(5, MENU, "Independent A and Start roots",
              f"MD A shows port information and Start offers {native_labels(md, 'system')}. Godot A opens port identity, economy and facility hours. Controller Start opens its own system root. Chart and port search open in place, and saving and loading restore the scratch voyage.",
              {"mounted A information panel": state(gd, "info")["popup"] == "TownInfoPanel"
               and {"TownIdentity", "TownEconomy"} <= ui_by_name(gd, "info").keys(),
               "Start chart, places and save/load": system_restores(gd)},
              ((OPENING, "func _open_command_overlay("), (OPENING, "func _input(")),
              ("info", "system"), ("info", "system", "system_chart", "system_places", "system_load", "system_loaded")),
        audit(6, MENU, "Book, cargo, fleet, crew and officer hierarchy",
              f"Godot B opens all five branches, including the book, officer wages, and crew ration sheets. The MD town Cargo menu reads {native_labels(md, 'cargo')}. Godot opens information, formation and the cargo list in that order. Formation explains the single-flagship limit and offers ship, stock and quantity controls when an escort is present. The test moved two units of cloves and 1.5 barrels of water to the escort, then returned to the Cargo menu with right-click.",
              {"five branches at B": branches <= menu.keys(),
               "Book's three reachable leaves": state(gd, "discoveries")["popup"] == "DiscoveriesPanel"
               and "EquipmentDrawer" in " ".join(item["node"] for item in onscreen(gd, "equipment"))
               and "VoyageStoryProgress" in ui_by_name(gd, "log"),
               "fleet and two-ship ledgers": all("晨星号" in visible_text(gd, label) for label in ("cargo_info", "cargo_list", "fleet")),
               "wage and ration sheets": state(gd, "wages")["popup"] == "OfficerWagesPanel"
               and state(gd, "crew_rations")["popup"] == "CrewRationsPanel",
               "three ordered Cargo entries with dark focus ink": [item["text"] for item in cargo_entries] == ["积货信息", "积货编成", "积货一览"]
                and all(item["focus_ink"] == "261a12" and not item["disabled"] for item in cargo_entries),
               "single-ship formation guard": single["popup"] == "CargoFormationPanel" and len(single["formation_holds"]) == 1
                and "舰队仅有一艘旗舰，无法跨船调配" in visible_text(gd, "cargo_formation_single")
                and "CargoTransferConfirm" not in ui_by_name(gd, "cargo_formation_single"),
               "two-ship selectors, four supplies and enabled transfer": transfers[0]["popup"] == "CargoFormationPanel"
                and {"CargoTransferSource", "CargoTransferDestination", "CargoTransferQuantity", "CargoTransferConfirm"} <= formation.keys()
                and not formation["CargoTransferConfirm"]["disabled"]
                and all(kind in stock_choices for kind in ("淡水", "粮食", "资材", "炮弹")),
               "live cargo and water transfers preserve the clock and purse": commodity_units == [[3, 0], [1, 2], [1, 2]]
                and water_tenths == [[100, 0], [100, 0], [85, 15]]
                and len({(row["clock_half_hours"], row["gold"]) for row in transfers}) == 1,
               "right-click returns to the cargo branch on the same tile": state(gd, "cargo_formation_cancel")["popup"] == "CargoMenuPanel"
                and gd["observed"]["formation_cancel_preserves_cell"]},
              ((OPENING, "func _open_cargo_menu("), (OPENING, "func _open_cargo_formation("), (GAME, "func transfer_town_cargo(")),
              ("icons", "log", "cargo", "officers", "crew", "fleet"),
              ("icons", "book", "discoveries", "equipment", "log", "cargo", "cargo_info", "cargo_formation_single",
               "cargo_formation", "cargo_transferred", "cargo_supplies_transferred", "cargo_formation_cancel", "cargo_list",
               "officers", "wages", "crew", "crew_rations", "fleet")),
        Finding("P1", FLOW, "Input bindings and options",
                "MD uses the B root with D-pad plus C for the tested icon branches. Godot accepts B as well as Tab and the on-screen menu button. Labeled touch targets and display, speed and music preferences remain available.",
                md=("icons", "log"), godot=("icons",)),
        check(FLOW, "Cancel keeps the town player on the same tile",
              "MD B backs out of the sampled root. Godot Escape closes the overlay.",
              md["observed"]["cancel_preserves_cell"], gd["observed"]["cancel_preserves_cell"],
              ((OPENING, "func _cancel_gameplay_modal("),), ("close_menu",), ("close_menu",)),
        check(STATE, "Opening the command menu preserves street state", "Values are tile, clock tick and gold.",
              [md["captures"]["icons"]["state"][key] for key in ("town_cell", "clock_half_hours", "gold")],
              [gd["captures"]["icons"]["state"]["town"]["cell"], gd["captures"]["icons"]["state"]["clock_half_hours"],
               gd["captures"]["icons"]["state"]["gold"]], ((OPENING, "func _open_command_overlay("),),
              ("icons",), ("icons",)),
    ]


def tavern(md, gd, _pixels):
    first = md["captures"]["lucia_dialogue"]
    mirror = gd["captures"]["lucia_dialogue"]
    base = md["observed"]
    run = gd["observed"]
    music = json.loads((CATALOG / "data/sfx.json").read_text(encoding="utf-8"))["scene_tracks"]["tavern"]
    tavern_path = CATALOG / "music" / music["file"]
    audio_import = tavern_path.with_suffix(".ogg.import")
    ordinary_shots = ("entry_walk", "normal_entry", "proprietor", "post_performance")
    ordinary = [state(gd, name)["audio"] for name in ordinary_shots]
    performance = state(gd, "performance")["audio"]
    imported = audio_import.is_file() and all(
        audio["track"] == "tavern" and audio["resource"] == "res://music/tavern.ogg" for audio in ordinary
    )
    score_verified = (music["table_index"] == "0x13" and music["rom_address"] == "0x1F8684"
                      and tavern_path.is_file() and sha256(tavern_path.read_bytes()).hexdigest() == run["score_sha256"]
                      and all(audio["playing"] and audio["looping"] and not audio["paused"] and not audio["muted"]
                              and isclose(music["duration"], audio["length_seconds"], abs_tol=0.10) for audio in ordinary))
    return [
        Finding("P1", VISUAL, "Red Whale scenery and readable dialogue",
                "The matched beat shows the same bar and table arrangement and a Lucia portrait on both sides. MD places its wide parchment window at the top over the stage. Godot uses a bottom banner, a Continue button and framed widescreen margins. Both show two spoken lines at the sampled beat.",
                md=("lucia_dialogue",), godot=("lucia_dialogue",)),
        audit(7, MENU, "Proprietor and waitress services",
              f"Carlota’s MD choices are {native_labels(md, 'carlotta')}. Godot exposes them in that order. Dismissal selects the flagship and removes one sailor without changing cash. The Lucia quote is a separate 10-gold transaction.",
              {"Carlota root order": action_ids(gd, "proprietor")[:3] == ["tavern_drinks", "hire_sailors", "dismiss_sailors"]
               and "host_visit" not in action_ids(gd, "proprietor"),
               "ship-specific dismissal": "tavern_dismiss_ship_0" in action_ids(gd, "dismiss")
               and [run["dismiss_crew_delta"], run["dismiss_gold_delta"]] == [-1, 0],
               "separate Lucia quote": base["separate_npc_services"] and "host_visit" in action_ids(gd, "waitress_quote")
               and run["waitress_cost"] == 10},
              ((GAME, "func _offer_tavern_services("), (GAME, "func dismiss_sailors(")),
              ("proprietor", "recruit", "dismiss", "lucia_counter"),
              ("proprietor", "recruit", "dismiss", "dismiss_quantity", "dismissed", "waitress_quote", "waitress_paid")),
        Finding("P1", FLOW, "Regular tavern counter approach",
                "MD regular service hands control back near the door before walking to Carlota and pressing C. Godot advances to the counter on entry and also supports moving to Lucia by clicking her. The prologue's authored entry walk is present in both engines.",
                md=("entry_walk", "normal_entry", "carlotta_approach"), godot=("entry_walk", "normal_entry", "proprietor", "lucia_counter")),
        check(FLOW, "João’s tile and message ID at Lucia’s first dialogue",
              "Native SNDT message 62 and Godot beat 0062 are the same event.",
              [first["state"]["town_cell"], first["dialogue_id"]],
              [mirror["state"]["stage"]["actors"]["joao"]["cell"], mirror["extra"]["dialogue_id"]],
              ((OPENING, "func _show_port_dialogue("),), ("lucia_dialogue",), ("lucia_dialogue",)),
        audit(8, STATE, "Three gold per bottle",
              "MD quotes 3 gold per bottle. The Godot bottle selector opens without taking money, offers quantity changes and debits exactly 3 gold when one bottle is confirmed.",
              {"uncommitted bottle selector": state(gd, "treat")["gold"] == state(gd, "proprietor")["gold"]
               and "tavern_quantity_2" in action_ids(gd, "treat"),
               "matching unit debit": run["bottle_cost"] == base["rum_unit_price"] == 3},
              ((GAME, "const TAVERN_BOTTLE_PRICE"), (GAME, "func _offer_tavern_services(")),
              ("treat", "lucia_counter"), ("proprietor", "treat", "treat_paid")),
        audit(9, STATE, "Ordinary Red Whale background score",
              f"MD dispatches score 19 at $1F8684. Godot plays the imported `tavern.ogg` loop on both entries, during the proprietor menu and after Lucia's cue ends. "
              f"The proprietor stream measures {ordinary[2]['length_seconds']:.3f} seconds. The Dummy driver reports the resource, duration and playback state.",
              {"ordinary tavern uses its imported Ogg in every sample": imported,
               "playing stream matches the cataloged asset and duration": score_verified,
               "Lucia cue plays independently": performance["resource"] == "res://music/lucia_song.ogg"
                and performance["playing"] and not performance["looping"] and not performance["paused"]},
              ((MUSIC, "return TAVERN_PATH if ResourceLoader.exists(TAVERN_PATH)"), ("music/tavern.ogg.import", 'importer="oggvorbisstr"')),
              ("entry_walk", "normal_entry", "proprietor", "performance", "post_performance"),
              ("entry_walk", "normal_entry", "proprietor", "performance", "post_performance")),
        check(STATE, "Clock and purse at prologue beat 62", "This comparison excludes the later service fixture.",
              [first["state"]["clock_half_hours"], first["state"]["gold"]],
              [mirror["state"]["clock_half_hours"], mirror["state"]["gold"]],
              ((OPENING, "func _show_port_dialogue("),), ("lucia_dialogue",), ("lucia_dialogue",)),
        Finding("OPEN", FLOW, "Gambling and recruitment settlement",
                "Godot opens gambling and hiring and settles the sampled dismissal. The golden capture includes the native service roots. Native gambling, hiring settlement and dismissal deltas need a paired run.",
                md=("proprietor", "recruit", "dismiss"), godot=("gamble",)),
    ]


def manor(md, gd, _pixels):
    replay = md["observed"]["choreography"]
    targets = [("foyer", 0, 22, ("joao", "marco")), ("hall", 1, 25, ("joao", "leon")),
               ("hall_rocco", 1, 54, ("joao", "leon", "rocco"))]
    left, right = [], []
    for shot, scene, beat, actors in targets:
        record = next(item for item in replay[scene]["verified_dialogue"] if item["id"] == beat)
        stage = gd["captures"][shot]["state"]["stage"]
        left.append((record["id"], [record["actors"][actor]["cell"] for actor in actors]))
        right.append((int(stage["beat"]), [stage["actors"][actor]["cell"] for actor in actors]))
    return [
        Finding("P1", VISUAL, "Manor room framing and portrait window",
                "The gold tile-and-carpet foyer and separate red-carpet hall are visible across the two sets. MD layers a large portrait window over the room. Godot uses an aspect-fit stage with side margins and a bottom text band, making Marco and the stage legible at the same time.",
                md=("foyer", "hall", "hall_rocco"), godot=("foyer", "hall", "hall_rocco")),
        Finding("P1", MENU, "Continue control during a scripted audience",
                "MD gives the portrait window a small continuation glyph. Godot presents an explicit red Continue button and a global menu affordance during the staged audience.",
                md=("foyer", "hall"), godot=("foyer", "hall")),
        check(FLOW, "Foyer, hall and Rocco handoff",
              "Compare recorded native choreography cells in the crop-adjusted stage coordinate space. Each pair lists the beat and the visible cast’s cells in the same order.",
              left, right, ((OPENING, "func _mount_room_stage("), (OPENING, "func _advance_story_beat(")),
              ("foyer", "hall", "hall_rocco"), ("foyer", "hall", "hall_rocco")),
        check(STATE, "Fixed clock and purse through all three sampled beats",
              "Raw MD hall coordinates can retain the gate placement. The cast check above uses SAT-derived choreography.",
              [[md["captures"][key]["state"][prop] for prop in ("clock_half_hours", "gold")] for key, *_ in targets],
              [[gd["captures"][key]["state"][prop] for prop in ("clock_half_hours", "gold")] for key, *_ in targets],
              ((OPENING, "func _show_port_dialogue("),), ("foyer", "hall", "hall_rocco"), ("foyer", "hall", "hall_rocco")),
    ]


def shipyard(md, gd, _pixels):
    data = gd["observed"]["model_menu"]
    cats = data["categories"]
    md_order = [entry["id"] for entry in md["menus"]["shipyard"]["options"]]
    godot_order = [entry["id"] for entry in cats]
    menu = ui_by_name(gd, "menu")
    order = [name.removeprefix("Category_") for name in menu if name.startswith("Category_")]
    order = ["buy_used" if name == "used" else name for name in order]
    refits = [name for name in ui_by_name(gd, "remodel") if name.startswith("Refit_")]
    picker = ui_by_name(gd, "remodel_vessels").get("RemodelVessel", {})
    specs, model = md["observed"]["balsa_specs"], cats[0]["items"][0]
    return [
        Finding("P1", VISUAL, "Room, price and ship-spec presentation",
                "The native yard keeps a narrow parchment menu over the room and occupies the whole screen with the ship-spec card. Godot crops the same yard into a center stage with a separate quote wing and a touch grid for categories. The hull plate and spec readout stay beside the available choices.",
                md=("menu", "specs"), godot=("menu", "menu_s23u", "specs")),
        audit(10, MENU, "Shipyard category order",
              f"MD, model and rendered Godot orders are {md_order}, {godot_order} and {order}. Repair is third.",
              {"all six in the native order": md_order == godot_order == order},
              ((GAME, "func shipyard_menu_snapshot("), (SHIPYARD, 'grid.name = "ShipyardMainGrid"')),
              ("menu",), ("menu",)),
        audit(11, MENU, "Category-first remodel",
              f"MD offers {native_labels(md, 'remodel')} before ship selection. Godot renders Figurehead, Guns, Layout and Rename first, then adds an optional rig service. Choosing Figurehead opens an unselected two-vessel picker. Selecting the escort opens the quote.",
              {"four native refits before the optional rig": refits == ["Refit_figure", "Refit_arm", "Refit_layout", "Refit_rename", "Refit_sails"],
               "no vessel picker until choosing a refit": "RemodelVessel" not in ui_by_name(gd, "remodel")
               and picker.get("selected") == -1 and len(picker.get("options", ())) == 2,
               "selected escort opens a quote": ui_by_name(gd, "remodel_choices").get("RemodelVessel", {}).get("selected") == 1
               and "ShipyardQuote" in ui_by_name(gd, "remodel_choices")},
              ((GAME, "func _shipyard_refits("), (SHIPYARD, "func _render_refit_menu(")),
              ("remodel", "remodel_choices"), ("remodel", "remodel_vessels", "remodel_choices"), "P1"),
        audit(12, FLOW, "Repair entry on a sound starter ship",
              "Both Repair categories open with a sound Hermes II. Godot lists its condition as 100/100 and disables the charge because the hull needs no work.",
              {"enabled root and visible sound-condition row": menu.get("Category_repair", {}).get("disabled") is False
               and "100/100" in ui_by_name(gd, "repair").get("Vessel_flagship", {}).get("text", ""),
               "no repair charge on a sound hull": ui_by_name(gd, "repair").get("ShipyardConfirm", {}).get("disabled") is True},
              ((GAME, "func shipyard_menu_snapshot("), (SHIPYARD, "func _render_submenu(")),
              ("menu", "repair"), ("menu", "repair")),
        Finding("P1", FLOW, "Disabled choices explain the same restrictions earlier",
                "With only the flagship, MD Sell opens Rocco’s refusal. MD Industrial Investment opens a refusal because Lisbon is a capital. Godot displays the reasons on disabled tiles. Supplemental runs open Used in Lisbon, Sell with an eligible escort, and Invest in Madeira, where industrial investment is allowed.",
                md=("sell", "invest", "buy_level2"), godot=("menu", "buy_level2", "sell", "invest")),
        check(STATE, "Barcha build specifications",
              "Fields are maximum hull, crew, cargo, gunports and the two sailing ratings. The MD material selection follows the specs screen. Godot puts materials alongside the quote.",
              [specs[key] for key in ("durability_max", "crew_max", "cargo_capacity", "gun_capacity", "sailing_values")],
              [model["hull_max"], model["crew_max"], model["hold"], model["gunports"], [model["rudder"], model["propulsion"]]],
              ((GAME, "func _shipyard_hull_card("),), ("specs", "materials"), ("specs", "build_list")),
    ]


def market(md, gd, _pixels):
    base = md["observed"]
    mirror = gd["observed"]
    # The visible Japanese columns run down the left and then down the right.
    native_ids = (11, 14, 21, 25, 44, 12, 15, 24, 41, 16)
    row_order = [good for row in zip(native_ids[:5], native_ids[5:]) for good in row]
    md_prices = {key: value[1] for key, value in zip(native_ids, base["commodities"], strict=True)}
    godot_prices = {entry["id"]: entry["price"] for entry in mirror["buy_rows"]}
    transaction_fields = ("cargo_id", "quantity", "unit_price", "gold_before", "gold_after", "cargo_delta")
    return [
        Finding("P1", VISUAL, "Trading room and persistent checkout",
                "MD places four lines of parchment over the counter, then changes to full-screen goods and quantity leaves. Godot retains a centered room and portrait greeting with a goods wall and quantity wing. It shows receipts and current stocks while the room stays visible.",
                md=("menu", "goods", "quantity"), godot=("menu", "menu_s23u", "goods", "quantity")),
        audit(13, MENU, "Buy-list ordering and preferred good",
              f"The MD sheet converted to row order is {row_order}. The mounted Godot tiles read {mirror['buy_tile_ids']}, starting with dairy and ending with rock salt on the right.",
              {"all ten tiles in row order": row_order == mirror["buy_tile_ids"]},
              ((MARKET, "func _rebuild_page("),), ("goods",), ("goods",)),
        Finding("P1", MENU, "Four market roles presented as tabs and an investment tile",
                f"Native root reads {native_labels(md, 'market')}. Godot uses Buy, Sell and Market Rates tabs, with investment as a secondary button. Lisbon's native investment attempt explains the capital restriction. The remake shows the restriction with a disabled control. Ship cargo can be sold in one action from the remake’s ledger.",
                md=("menu", "invest", "inspect", "sell"), godot=("menu", "inspect", "sell")),
        audit(14, FLOW, "Ship selection before purchase quantity",
              "MD acknowledges the quote, selects Hermes II and then opens quantity. Godot displays the quote and ship choices together. Quantity and settlement unlock only after a ship is chosen, even with a single flagship. A second purchase goes to the selected escort while preserving the flagship's cargo.",
              {"different quantity and ship stages": mirror["ship_required_before_quantity"]
               and "MarketShip_0" in ui_by_name(gd, "select_ship")
               and "MarketShip_1" in ui_by_name(gd, "quantity_escort"),
               "escort purchase settles in the chosen hold": mirror.get("escort_settled") is True},
              ((MARKET, "func _select_good("), (MARKET, "func _select_buy_ship(")),
              ("goods", "select_ship", "quantity"),
              ("goods", "select_ship", "quantity", "quantity_escort", "bought_escort"), "P1"),
        check(FLOW, "Cancel leaves the dairy trade uncommitted",
              "MD B cancels the native quantity stage. Godot's right-click returns to overview without changing cash or dairy stock.",
              native_checkout_state(md, "quantity") == native_checkout_state(md, "quantity_cancel"),
              mirror["cancel_unchanged"], ((OPENING, "func _cancel_facility("),),
              ("quantity", "quantity_cancel"), ("quantity", "quantity_cancel")),
        check(STATE, "Ten Lisbon buy quotes",
              "Dictionary keys are commodity IDs. The MD full-screen price list and Godot model use the same day and cash basis. Both screens apply the 20% buy-tax context.",
              md_prices, godot_prices, ((GAME, "func market_buy_rows("),), ("goods",), ("goods",)),
        check(STATE, "Dairy quote ceiling",
              "Both reach a limit of 27 for the 1,000-gold fixture.",
              base["quantity_range"][1], next(item["limit"] for item in mirror["buy_rows"] if item["id"] == 11),
              ((GAME, "func market_buy_rows("),), ("quantity",), ("quantity",)),
        check(STATE, "One dairy purchase settles identically",
              "Fields are commodity ID, quantity, unit price, gold before, gold after and cargo delta. The purse moves from 1,000 to 964 and the ship gains one unit.",
              [base["purchase"][key] for key in transaction_fields], [mirror["purchase"][key] for key in transaction_fields],
              ((OPENING, "func _settle_market_trade("),), ("quantity", "bought_one"), ("quantity", "bought_one")),
        Finding("OPEN", STATE, "Sell settlement, multi-ship allocation, haggling and commercial investment",
                "Both sets show the sale and price views. The Godot escort checkout was settled. A paired MD escort transaction, completed sale, haggling, and successful commercial investment remain unverified.",
                md=("sell", "inspect", "invest"), godot=("sell", "inspect")),
    ]


def pier(md, gd, _pixels):
    base, match = md["observed"], gd["observed"]
    mooring_shots = ("mooring_fleet", "mooring_stored", "mooring_retrieved")
    mooring_state = [state(gd, name) for name in mooring_shots]
    occupancy = [(row["mooring_active"], row["mooring_dock"]) for row in mooring_state]
    mooring_ui = [ui_by_name(gd, name) for name in mooring_shots]
    capacity = [screen.get("MooringCapacity", {}).get("text", "") for screen in mooring_ui]
    store = mooring_ui[0].get("MoorShip0", {})
    retrieve = mooring_ui[1].get("UnmoorShip0", {})
    return [
        Finding("P1", VISUAL, "Port Office room and provision layout",
                "MD overlays its limited command sheet on the room, then uses a full-screen fleet provision table. Godot keeps the stage visible with a left departure action and a right supply wing. The 960×540 and 1158×540 captures show the persistent header and facility dock.",
                md=("menu", "supply_fleet", "supply_ship"), godot=("menu", "menu_s23u")),
        audit(15, MENU, "Mooring branch and dock service",
              f"MD root reads {native_labels(md, 'port_office')}. Its Mooring clerk reports an empty dock with five berths. "
              "Godot provides ten berths per port and shows the active fleet cap separately. The live buttons moved the escort into the Lisbon dock and back into the fleet. The autosave restored the stored berth and the flagship stayed active throughout.",
              {"mounted Mooring entry": "MooringTile" in ui_by_name(gd, "menu")
                and all(row["popup"] == "MooringPanel" for row in mooring_state),
               "berth and fleet counters update through both actions": capacity == [
                   f"本港泊位已系留 {dock} / 10 艘　　在役舰队 {fleet} / 10 艘" for dock, fleet in ((0, 2), (1, 1), (0, 2))],
               "flagship protection and both enabled commands": all("旗舰不可系留" in screen.get("MooringFlagship", {}).get("text", "")
                   for screen in mooring_ui) and store.get("text") == "系留入坞" and not store.get("disabled", True)
                and retrieve.get("text") == "取船出坞" and not retrieve.get("disabled", True),
               "escort moves between active fleet and same-port dock": occupancy == [
                   (["flagship", "mirror-escort"], []), (["flagship"], ["mirror-escort"]), (["flagship", "mirror-escort"], [])]
                and all(row["port"] == 0 for row in mooring_state),
               "moored vessel survives autosave reload": match["mooring_persisted"]},
              ((OPENING, "func _open_mooring_panel("), (GAME, "func moor_ship("), (GAME, "func unmoor_ship(")),
              ("menu", "mooring"), ("menu", "mooring", *mooring_shots), resolved="P1"),
        audit(16, FLOW, "Ship information on the Sail confirmation",
              "MD A opens the Hermes II readout at Sail confirmation. Godot A and the touch tile open the fleet sheet with crew, watches, ration rates, water and food. Both paths return to the same pending confirmation.",
              {"both entries return to the prompt": match["ship_info_returns_to_confirmation"],
               "ship, crew, watches and provisions rendered": all(text in visible_text(gd, "ship_info")
                for text in ("赫尔墨斯二号", "船员", "值守", "配给 100%", "淡水", "粮食"))},
              ((OPENING, "func _open_sail_ship_info("), (OPENING, "func _input(")),
              ("sail_prompt", "ship_info"), ("sail_prompt", "ship_info", "ship_info_touch")),
        Finding("P1", FLOW, "Provision shortcuts replace full-screen drill-down",
                "MD drills from Supply to fleet/ship selection, then to water, food, materials and ammo columns and a numeric purchase prompt. Godot exposes those goods as tiles with Load/Unload, presets, MAX and ±1/±10 controls. The capture used a single flagship, so switching between ships was outside the exercised case.",
                md=("supply_fleet", "supply_ship", "water_quote", "food_quote"), godot=("menu", "water_quote", "food_quote")),
        check(STATE, "Four Lisbon provision quotes",
              "Order is water, food, materials and ammunition. Amounts are gold per barrel.",
              [base["supply_quotes"][key] for key in ("water", "food", "materials", "ammo")],
              [match[key + "_quote"] for key in ("water", "food", "materials", "ammo")],
              ((GAME, "func supply_price("),), ("water_quote", "food_quote", "materials_quote", "ammo_quote"), ("menu",)),
        check(STATE, "One-barrel water and food settlement",
              "Each transaction adds 10 tenths. Water costs 0 and food costs 20. The two controllers use distinct UI flows.",
              [base[key + "_purchase"] for key in ("water", "food")],
              [match[key + "_purchase"] for key in ("water", "food")],
              ((GAME, "func resupply("),), ("water_one", "food_one"), ("water_one", "food_one")),
    ]


def facilities(md, gd, pixels):
    original_wake = md["captures"]["inn_0800"]["state"]
    remake_wake = gd["captures"]["inn_0800"]["state"]
    original_slots = {
        str(tick): bool(md["captures"][shot]["state"]["indoors"])
        for tick, shot in ((18, "shop_day_menu"), (3, "shop_tick_3"),
                           (4, "shop_night_menu"), (5, "shop_tick_5"), (6, "shop_tick_6"))
    }
    native_bank = [option["id"] for option in md["menus"]["bank"]["options"]]
    bank_ids = {"存款": "deposit", "取款": "withdraw", "借款": "loan", "还款": "repay"}
    inn = pixels["inn"]
    guild = ui_by_name(gd, "guild_root")
    shop = ui_by_name(gd, "shop_night_menu")
    buy_rows = ui_by_name(gd, "shop_night_list")
    sale_rows = ui_by_name(gd, "shop_sell")
    return [
        audit(17, VISUAL, "Dedicated Inn room",
              f"The native inn has beds, a raised back section and a lodging desk. Godot mounts `art/rooms/inn.png` and places an innkeeper and lodger there. "
              f"{inn['matched']}/{inn['total']} projected artwork samples match within eight RGB levels per channel after the room's display filter and actor overlays.",
              {"dedicated Inn backdrop and cast": state(gd, "inn_menu")["stage"]["backdrop"] == "res://art/rooms/inn.png"
               and {"innkeeper", "lodger"} <= state(gd, "inn_menu")["stage"]["actors"].keys(),
               "room pixels match the dedicated asset": inn["total"] > 500 and inn["matched"] / inn["total"] >= 0.90},
              ((OPENING, "func _start_facility_entry("),), ("inn_menu",), ("inn_menu",)),
        audit(18, MENU, "Guild top-level information branches",
              f"MD offers {native_labels(md, 'guild')}. Godot’s clerk opens Job Brokerage, Nation Info and Port Locations. The captured sheets show live jobs, six country relationships and the coordinates returned for Lisbon.",
              {"three root tiles": {"GuildJobsTile", "GuildNationInfoTile", "GuildPortLocationTile"} <= guild.keys(),
               "jobs and six nations visible": state(gd, "guild_jobs")["popup"] == "GuildJobsPanel"
               and "采购货物" in visible_text(gd, "guild_jobs")
               and all(f"Nation{i}" in ui_by_name(gd, "guild_nations") for i in range(6)),
               "port lookup returns a coordinate": state(gd, "guild_ports")["popup"] == "PortLocationPanel"
               and "北纬 39.6°" in visible_text(gd, "guild_ports")},
              ((OPENING, "func _open_guild_jobs("), (OPENING, "func _open_nation_info("), (OPENING, "func _open_port_lookup(")),
              ("guild_jobs",), ("guild_root", "guild_jobs", "guild_nations", "guild_ports")),
        audit(19, MENU, "Item Shop Buy/Sell root",
              f"MD opens {native_labels(md, 'shop')} before item listings. Godot has distinct Buy and Sell roots. The run opens the stock, opens an item detail and lists a held spyglass for sale. The prologue Rapier award stays at the root.",
              {"root shows Buy and Sell before stock": {"ShopBuyTile", "ShopSellTile"} <= shop.keys()
               and not any(name.startswith("ShopItem_outfit_") for name in shop),
               "Buy opens stock and details": state(gd, "shop_night_list")["popup"] == "ShopBuyPanel"
               and any(name.startswith("ShopItem_outfit_buy_") for name in buy_rows)
               and gd["captures"]["shop_item"]["extra"]["window_visible"],
               "Sell opens held items": state(gd, "shop_sell")["popup"] == "ShopSellPanel"
               and any(name.startswith("ShopItem_outfit_sell_") for name in sale_rows)},
              ((OPENING, "func _open_shop_items("),),
              ("shop_night_menu", "shop_night_list", "shop_night_item"), ("shop_night_menu", "shop_night_list", "shop_item", "shop_sell")),
        Finding("P1", MENU, "Inn lobby and bank counters as direct controls",
                f"MD inn starts with {native_labels(md, 'inn')}, with port information shown disabled in this visit. Godot shows Return to Street and a context-specific Officer Meeting, with lodging in its own wing. The bank displays a live balance and numeric ledger beside operation tiles.",
                md=("inn_menu", "bank"), godot=("inn_menu", "bank")),
        Finding("P1", FLOW, "Wake-hour picker and sleep transition",
                "MD offers 08:00 in a prompt and B opens a 0–23 hour entry. Godot exposes the numeric hour before checkout and visibly accepts 22 as an alternative. The overnight result was exercised with 08:00.",
                md=("inn_wake_prompt", "inn_custom_hour", "inn_0800"), godot=("inn_menu", "inn_custom_hour", "inn_0800")),
        check(MENU, "Bank operations in order", "Deposit, Withdraw, Borrow, Repay.",
              native_bank, [bank_ids[x] for x in gd["observed"]["bank_options"]],
              (("iberian_bank_view.gd", "const OPERATIONS :="),), ("bank",), ("bank",)),
        check(FLOW, "Guild free-walk tile",
              "MD reaches (7,10) after Left then Up from the spawn. Godot hands over free movement at (7,10) before the clerk interaction. Initial placement and movement sequence remain distinct.",
              md["observed"]["guild_free_walk"], gd["observed"]["guild_free_walk"],
              ((OPENING, "func _start_facility_entry("),), ("guild_entry", "guild_free_walk"), ("guild_free_walk", "guild_jobs")),
        check(STATE, "Inn wake and exit",
              "The fields are tick, street cell and purse. Both show May 18 at 08:00 outside the Lisbon inn.",
              [original_wake["clock_half_hours"], original_wake["town_cell"], original_wake["gold"]],
              [remake_wake["clock_half_hours"], remake_wake["town"]["cell"], remake_wake["gold"]],
              ((OPENING, "func _start_inn_sleep("),), ("inn_0800",), ("inn_0800",)),
        check(STATE, "Shop day/night admission",
              "The 09:00, 02:00 and 02:30 entrances open. 01:30 and 03:00 are denied. The corresponding daytime and 02:00 inventory lists show the quadrant, telescope and rapier.",
              original_slots, gd["observed"]["shop_gates"], (("outfitter.gd", "static func is_open("),),
              ("shop_day_menu", "shop_night_list", "shop_tick_3", "shop_tick_5", "shop_tick_6"),
              ("shop_day_menu", "shop_night_list", "shop_tick_3", "shop_tick_5_menu", "shop_tick_6")),
        Finding("OPEN", STATE, "Bank and Guild transaction settlement",
                "Both present a deposit restriction with a purse of exactly 1,000. The captures inspect deposit, withdrawal, borrowing and repayment screens and the clerk’s offers. Successful payouts, loan interest and job acceptance/time limits lack paired transaction traces.",
                md=("bank_deposit", "bank_withdraw", "bank_loan", "bank_repay", "guild_jobs"),
                godot=("bank_option_0", "bank_option_1", "bank_option_2", "bank_option_3", "guild_jobs")),
    ]


def sea(md, gd, pixels):
    native = md["captures"]["chart"]["state"]
    remake = gd["captures"]["chart"]["state"]
    ship = remake["sea"]["ship"]
    wide = state(gd, "chart_s23u")["sea"]
    hulls = pixels["flagship"]
    chart_span = [sample["visible_chart"][2:] for sample in (remake["sea"], wide)]
    def centered_hull(sample):
        x, y, w, h = sample["chart_rect"]
        left, top, width, height = sample["flagship_rect"]
        return isclose(left + width / 2, x + w / 2, abs_tol=0.01) and isclose(top + height / 2, y + h / 2, abs_tol=0.01)

    chart_day = ui_by_name(gd, "chart").get("SailingStatus", {}).get("text", "")
    command_day = ui_by_name(gd, "sailing_menu").get("SeaVoyageDay", {}).get("text", "")
    run = gd["observed"]
    return [
        audit(20, VISUAL, "Coast camera and flagship proportions",
              f"The MD departure frame centers a 16×16 flagship. Godot renders {chart_span[0][0]:.2f} × 24 chart cells on PC and "
              f"{chart_span[1][0]:.2f} × 24 on S23U. The centered 16×16 atlas sprite draws at {wide['flagship_rect'][3]:.2f} pixels high in both. "
              f"The GPU matches {hulls['chart']['matched']}/{hulls['chart']['opaque']} opaque sprite centers on PC and "
              f"{hulls['chart_s23u']['matched']}/{hulls['chart_s23u']['opaque']} on S23U within 18 RGB distance. Wider viewports keep more longitude in view.",
              {"24 rows, square cells and centered flagship": all(isclose(sample["visible_chart"][3], 24, abs_tol=0.01)
               and isclose(sample["visible_chart"][2] / sample["visible_chart"][3], sample["chart_rect"][2] / sample["chart_rect"][3], abs_tol=0.001)
               and sample["flagship_sprite"][2:] == [16, 16] and centered_hull(sample) for sample in (remake["sea"], wide)),
               "same flagship scale at both widths": wide["flagship_rect"][3] >= 39
               and isclose(remake["sea"]["flagship_rect"][3], wide["flagship_rect"][3], abs_tol=0.01)
               and chart_span[1][0] > chart_span[0][0],
               "live flagship pixels": all(item["opaque"] > 0 and item["matched"] / item["opaque"] >= 0.94 for item in hulls.values())},
              ((SEA, "func _visible_chart("), (SEA, "func _ship_draw_rect(")), ("chart",), ("chart", "chart_s23u"), "P1"),
        Finding("P1", VISUAL, "Desktop sea HUD and shortcuts",
                "MD's sampled base chart shows the year/date stamp. Godot overlays journey days, provisions, crew and input hints, with chart, observe, shore and dock buttons. Wind readout appears in the survey and under some other helm states. The screenshots at PC and phone-shaped viewport sizes both use the desktop profile. Native current/coordinate/minimap rendering and the remake's separate touch HUD lack a paired sample.",
                md=("chart",), godot=("chart", "chart_s23u", "sea_survey")),
        audit(21, MENU, "Sea B, C and Start command roots",
              "MD uses B for information, C for sailing orders and Start for system commands. Godot opens all three independently. "
              "The labeled C console includes lookout, port travel, signal, attack and negotiation alongside fleet-management shortcuts. "
              "The run opens Lisbon’s dock prompt, hails a staged live contact, starts combat from Attack, and restores the stored helm via Start.",
              {"distinct B and C roots": state(gd, "info_menu")["popup"] == "CommandOverlay"
               and "CommandFleetTile" in ui_by_name(gd, "info_menu") and state(gd, "sailing_menu")["sea"]["paused"]
               and {"lookout", "port_travel", "signal", "attack", "fleets"} <= run["sea_command_pages"].keys(),
               "direct travel and fleet actions": state(gd, "travel_dock_prompt")["popup"] == "PortDockConfirm"
               and "交谈，得知舰队正驶往" in visible_text(gd, "signal_reply") and run["attack_started_battle"],
               "Start chart, places and save/load": system_restores(gd)},
              ((OPENING, "func _input("), (OPENING, "func _open_sea_commands("), (SEA_PANEL, "const PAGES :=")),
              ("sailing_menu", "info_menu", "system", "lookout", "signal", "port_travel", "attack", "negotiate"),
              ("info_menu", "sailing_menu", "sea_fleets", "system", "system_chart", "system_places", "system_loaded",
               "travel_dock_prompt", "signal_reply", "attack_target", "attack_engaged"), "P1"),
        Finding("P1", FLOW, "Helm console and chart access",
                "MD selects a branch with its controller and closes back to the chart. Godot uses the separate Observe/Chart buttons or sea console, with Escape resuming the helm. The panel keeps resource and endurance readouts while selecting a service.",
                md=("sailing_menu", "lookout"), godot=("chart", "sailing_menu", "sea_rations", "sea_formation")),
        check(STATE, "First sailing cell and starting ration debit",
              "Both use (118,358), with 79 tenths each of water and food after the first 21-tenth debit for 20 crew.",
              [native["ship_cell"], md["observed"]["starting_provisions_tenths"],
               md["observed"]["first_departure_delta_tenths"], native["flagship_crew"]],
              [[ship["x"], ship["y"]], gd["observed"]["starting_provisions_tenths"],
               gd["observed"]["first_departure_delta_tenths"], remake["crew"]],
              ((SEA, "func ship_position("), (GAME, "func _depart(")), ("chart",), ("chart",)),
        audit(22, STATE, "Clock at first free sail",
              f"The 09:00 office fixtures each reach first free sail at half-hour tick {native['clock_half_hours']} (MD) and "
              f"{remake['clock_half_hours']} (Godot). The normal Sail and Confirm buttons drive the Godot transition.",
              {"both reach tick 28": native["clock_half_hours"] == remake["clock_half_hours"] == 28},
              ((GAME, "func _depart("),), ("chart",), ("chart",)),
        audit(23, STATE, "Consistent voyage-day readout",
              f"The Godot chart displays `{chart_day.split('　')[0]}`. Sea Commands displays `{command_day}` for the same first-sail state. "
              "The MD base chart displays the calendar date. This verification covers consistency between Godot's two added day readouts.",
              {"both day-one UI labels": chart_day.startswith("航海 1 天") and "航海 1 天" in command_day
               and remake["sea_days"] == state(gd, "sailing_menu")["sea_days"] == 1},
              ((OPENING, "func _voyage_day("), (SEA_PANEL, "func _render_page(")),
              ("chart",), ("chart", "sailing_menu")),
        Finding("OPEN", STATE, "Fleet AI, sail settings, weather and music waveform",
                "The MD opening shows a nearby sail and battle replay later identifies Rafael Serrão. The Godot first chart has its own fleet seed and the sampled contact panel has no fleet in range. Matching fleet schedule, current/wind, advance while idle, sail settings, and waveform need common seed/coordinates and playback intervals.",
                md=("chart", "lookout", "attack"), godot=("chart", "sea_fleets", "sea_survey")),
    ]


def seville(md, gd, _pixels):
    original = md["captures"]
    remake = gd["captures"]
    gain = (original["docked"]["state"]["clock_half_hours"] - original["dock_prompt"]["state"]["clock_half_hours"]) % 48
    remake_gain = (remake["docked"]["state"]["clock_half_hours"] - remake["dock_prompt"]["state"]["clock_half_hours"]) % 48
    return [
        Finding("P1", VISUAL, "Harbor prompt layout",
                "The MD room-sized chart stays bright and displays Rocco in a bottom dialogue scroll with two illustrated icons. Godot darkens the surrounding chart, moves the notice to a centered panel and uses explicit text buttons. The wider chart changes the visible approach and apparent ship size.",
                md=("dock_prompt",), godot=("dock_prompt", "dock_prompt_s23u")),
        Finding("MATCH", MENU, "Two docking choices and correct port",
                "The observed prompts refer to Seville and provide a confirm/cancel choice. MD uses セビリア港に寄港します / よろしいですか. Godot shows 要停靠 塞维利亚 吗？, 继续航行 and 停靠.",
                md=("dock_prompt",), godot=("dock_prompt",)),
        check(FLOW, "Cancel stays at sea and confirm loads the street",
              "An Up bump creates the prompt. MD B cancels and C docks. Godot Continue Sailing cancels and Enter activates the focused Dock button. Both land outside the Port Office.",
              [md["observed"]["cancel_keeps_at_sea"], md["observed"]["dock_outside_port_office"]],
              [gd["observed"]["cancel_keeps_at_sea"], gd["observed"]["docked_outside_port_office"]],
              ((SEA, "func _prompt_bump_dock("), (OPENING, "func _prompt_port_dock(")),
              ("dock_prompt", "cancel", "docked"), ("dock_prompt", "cancel", "docked")),
        check(STATE, "Seville arrival tile, port, gold, and docking cost",
              "Both settle at (13,23) in port ID 1, retain 1,000 gold and add one half-hour on confirm. Godot crosses midnight.",
              [original["docked"]["state"]["town_cell"], original["docked"]["state"]["port"], original["docked"]["state"]["gold"], gain],
              [remake["docked"]["state"]["town"]["cell"], remake["docked"]["state"]["port"], remake["docked"]["state"]["gold"], remake_gain],
              ((GAME, "func _enter_harbor("),), ("dock_prompt", "docked"), ("dock_prompt", "docked")),
        Finding("OPEN", FLOW, "Full river route and approach position",
                "MD sailed from Lisbon and reached the prompt at (143,374) via controller input. Godot started at (130,376), recorded its independent river passage to about (142.03125,374), then used a berth reset to (142,374) before the successful Up bump. That reset limits the evidence to the sampled river steering and local docking behavior.",
                md=("approach", "dock_prompt"), godot=("approach", "dock_prompt")),
        Finding("OPEN", STATE, "End-to-end route calendar and ration usage",
                f"The original is at 06:30 on May 19 with 37/37 tenths at the prompt. The remake is at {remake['dock_prompt']['state']['clock']} on May 17 with 79/79. The separate routes, elapsed times and berth setup leave full-voyage timing and ration usage unverified. The docking step consumes no supplies in either trace.",
                md=("approach", "dock_prompt", "docked"), godot=("approach", "dock_prompt", "docked")),
    ]


def battle(md, gd, pixels):
    original = md["observed"]
    capture = gd["observed"]
    frame = pixels["battle"]
    root = ui_by_name(gd, "battle")
    model = state(gd, "battle")["battle"]
    before = state(gd, "duel")["battle"]["duel"]
    after = state(gd, "duel_after_card")["battle"]["duel"]
    def fleet_values(label, fleet):
        rows = ui_by_name(gd, label)
        for index, ship in enumerate(model[fleet], 1):
            values = [f"{index:02d}  {ship['name']}", f"{ship['hull']}/{ship['hull_max']}", str(ship["crew"]),
                      str(ship["guns"]), str(ship["ammo"]), ship["commander"]]
            if any(rows.get(f"Vessel{index}_{col}", {}).get("text") != value for col, value in enumerate(values)):
                return False
        return bool(model[fleet])

    exchange = after["last_exchange"]
    move = state(gd, "heading")["battle"]
    turn_clock = ui_by_name(gd, "after_round").get("BattleClock", {}).get("text", "")
    expected_tabs = {"MoveTab": "移动", "AttackTab": "攻击", "InformationTab": "情报", "TacticsTab": "作战"}
    return [
        audit(24, VISUAL, "Tactical water, numbered hulls and instruments",
              f"The MD base water is #0044EE ({frame['md_blue']:,} pixels). The Godot battlefield uses its specified #0044AC "
              f"({frame['godot_blue']:,} board pixels), shows a compass and starts at 15:30. All seven staged hulls have visible digit pixels. "
              "Legal destination markers appear after opening Move. The water shade and widescreen board framing differ.",
              {"saturated water in both captures": frame["md_blue"] > 20_000 and frame["godot_blue"] > 100_000,
               "seven numbered hulls": len(frame["numbered_hulls"]) == 7 and min(frame["numbered_hulls"]) >= 2,
               "clock and visible wind compass": root.get("BattleClock", {}).get("text") == "15:30"
               and root.get("WindReading", {}).get("text") == "吹向东南　风力 5"
               and state(gd, "battle")["tactical"]["compass_visible"],
               "movement marks only in Move": bool(frame["move_markers_after_open"])
               and not any(frame["move_markers_at_root"]) and min(frame["move_markers_after_open"]) >= 4},
              ((BATTLE_VIEW, "func _draw_chart("), (BATTLE_VIEW, "func _badge_rect(")),
              ("battle", "move_hexes"), ("battle", "battle_s23u", "move"), "P1"),
        audit(25, MENU, "Tactical category and targeting hierarchy",
              "Godot has Move, Attack, Information and Tactics at the root. Move opens destination and heading selection. Attack offers gunfire, boarding and a duel in range. "
              "Information switches between the own and opposing fleets without spending a turn. The single sheet combines ship and commander readouts that MD splits into separate leaves.",
              {"four mounted root categories": all(root.get(name, {}).get("text") == caption for name, caption in expected_tabs.items()),
               "move and heading and in-range attack choices": move["choose_heading"] and {"fire_0", "board_0", "challenge_flagship"}
               <= ui_by_name(gd, "attack").keys() and "hold" in ui_by_name(gd, "tactics"),
               "every vessel inspected on both sides": fleet_values("fleet_own", "player_fleet")
               and fleet_values("fleet_enemy", "enemy_fleet") and capture["inspection_preserves_battle"]},
              ((BATTLE, "func _fleet_actions("), (BATTLE_VIEW, "func _show_battle_state(")),
              ("battle", "battle_information", "choose_hex"), ("battle", "move", "heading", "attack", "tactics", "fleet_own", "fleet_enemy"), "P1"),
        Finding("P1", FLOW, "Direct tactical input affordances",
                f"The original Move choice asks for a hex and highlights the allowed cells. After opening Move, Godot accepts a click on a legal destination and provides directional buttons. The captured heading choice completes a turn and advances the Godot battle clock to {turn_clock}.",
                md=("choose_hex", "move_hexes", "move_three_hexes"), godot=("move", "heading", "after_round")),
        Finding("MATCH", STATE, "Battle cue selection",
                "The MD battle gets score index 16 at $1F706C. Godot’s mounted battle selects `res://music/battle.ogg`. This verifies the scene-to-track selection at the battle checkpoint. Waveform and timing comparisons remain open.",
                md=("battle",), godot=("battle",)),
        Finding("OPEN", FLOW, "Attack entry and deck duel",
                f"The ROM replay pursues Rafael Serrão, confirms the same-nation warning and shows both captain decks before combat. "
                f"Godot settles the adjacent boarding order (turn advanced or battle resolved: {capture['boarding_committed']}) and independently opens its {before['opponent_name']} deck duel from the flagship challenge. "
                f"The live card exchange was `{exchange}` with the Rapier equipped. The MD golden set has no playable duel. Deck combat rules and equipment parity remain open.",
                md=("target_list", "same_nation_prompt", "deck_confrontation", "battle"),
                godot=("attack", "boarded", "duel", "duel_s23u", "duel_after_card")),
        Finding("OPEN", STATE, "Like-for-like battle elapsed time, damage and AI",
                f"MD moves one half-hour from {original['tactical_time_before']} to {original['tactical_time_after']} in ticks after a three-hex maneuver. "
                f"Godot reaches {turn_clock} after its move and heading command. Different fleet placements and loadouts leave damage, enemy AI and duel scores unpaired.",
                md=("battle", "move_three_hexes", "combat_damage", "after_round"), godot=("battle", "after_round", "boarded", "duel_after_card")),
    ]
