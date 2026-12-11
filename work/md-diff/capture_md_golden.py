#!/usr/bin/env python3
"""Replay the unmodified E040F0DA ROM and record native libretro frames and state."""

from contextlib import closing
from hashlib import sha256
import json
from pathlib import Path
from struct import unpack_from
import sys
from zlib import crc32

from PIL import Image

sys.dont_write_bytecode = True
from md_replay import (CORE, DEFAULT_ROM, DIRECTIONS, Emulator, HERE, JP, ROOM_DOORS, ROUTE,
                       original_opening, play_input_log)
from extract_md_choreography import SELECT, Replay, Sources
from extract_md_rooms import INSIDE, VDPFrame
from extract_md_town_occlusion import ROCCO_FRAME, verify_pedestrian_hours

OUT = HERE / "md_golden"
IDS = (
    "01_title_select", "02_lisbon_street", "03_town_command_menu", "04_tavern_scene",
    "05_manor_two_stage", "06_shipyard_menus", "07_market_flow", "08_port_office_flow",
    "09_inn_bank_guild_shop", "10_sea_chart_and_menu", "11_sea_seville_bump_dock",
    "12_battle_and_duel",
)


def options(*rows):
    return [{"id": key, "jp": label} for key, label in rows]


class Capture:
    def __init__(self, number, player, notes=()):
        self.player = player
        self.id = IDS[number - 1]
        self.record = {"status": "unverified", "captures": {}, "menus": {}, "observed": {},
                       "fixture": list(notes)}

    def screenshot(self, name, *, main=False, **observed):
        player = self.player
        frame = player.frame()
        if frame.getbbox() is None or frame.getcolors(2) is not None:
            raise RuntimeError(f"{self.id}/{name} resolved to a blank or single-color frame")
        filename = self.id + ".png" if main else f"{self.id}/{name}.png"
        path = OUT / filename
        path.parent.mkdir(parents=True, exist_ok=True)
        native = list(frame.size)
        if frame.width != 256:
            frame.save(path.with_stem(path.stem + "_native"))
            frame = frame.resize((256, 224), Image.Resampling.NEAREST)
        frame.save(path)
        path.with_suffix(".ram").write_bytes(player.memory())
        self.record["captures"][name] = {
            "png": filename, "native_size": native, "sha256": sha256(path.read_bytes()).hexdigest(),
            "ram": path.with_suffix(".ram").relative_to(OUT).as_posix(), "state": player.state(),
            **observed,
        }
        if main:
            self.record.update(primary=name, status="captured")

    def menu(self, name, *rows, evidence):
        self.record["menus"][name] = {"options": options(*rows), "evidence": evidence}

    def observe(self, **data):
        self.record["observed"].update(data)


def sequence(player, keys, wait=75):
    for key in keys:
        player.press({"a": "md_a", "b": "md_b", "c": "md_c", "s": "start"}.get(key, key), wait)


def until_check(condition, reason):
    if not condition:
        raise RuntimeError(reason)


def title(player, cap):
    player.run(1301)
    for index in range(11):
        player.press("start", 15, 6)
        if index in (0, 1, 2, 4, 7, 10):
            player.run(1)
    player.press("md_c", 45, 6)
    cap.screenshot("push_start")
    player.press("start", 65)
    cap.screenshot("title")
    player.press("md_c", 195)
    cap.screenshot("select", main=True)
    select = player.checkpoint()
    for captain, group in SELECT.items():
        player.rewind(select)
        for key in group:
            player.press(key, 24, 8)
        player.press("md_c", 42, 8)
        cap.screenshot("profile_" + captain)
        if captain == "joao":
            profile = player.checkpoint()
            player.press("md_b")
            cap.screenshot("cancel_profile")
            player.rewind(profile)
            player.press("md_c", 140, 8)
            cap.screenshot("name_entry")
    cap.menu("title", ("new_game", "NEW GAME"), ("continue", "CONTINUE"), evidence="title")
    cap.observe(grid=[["joao", "catalina", "otto"], ["ernst", "pietro", "ali"]],
                select_stats_visible=False, profile_has_age=True,
                confirm="C opens highlighted biography", cancel="B returns from biography to grid")


def capture_opening(player, cap, choreography):
    town, tavern, manor = cap[2], cap[4], cap[5]
    record = choreography["replays"]["joao"]
    scenes = {s["scene_id"]: s for s in choreography["scenes"] if s["captain"] == "joao"}
    states = {}
    callbacks = {
        ROCCO_FRAME: lambda: town.screenshot("roof_rocco"),
        3960: lambda: tavern.screenshot("entry_walk"),
        4120: lambda: tavern.screenshot("lucia_dialogue", main=True, dialogue_id=62),
        4600: lambda: tavern.screenshot("performance"),
        4890: lambda: tavern.screenshot("post_performance", dialogue_id=65),
        6650: lambda: states.update(early=player.checkpoint(), early_frame=player.frames),
        7376: lambda: manor.screenshot("foyer", main=True, dialogue_id=22),
        7950: lambda: manor.screenshot("hall", dialogue_id=25),
        11067: lambda: manor.screenshot("hall_rocco", dialogue_id=54),
        record["last_frame"]: player.frame,
    }
    play_input_log(player, record["inputs"], callbacks)
    player.run(300)
    for captured, names in (
        (tavern, ("joao_red_whale_first_visit", "joao_red_whale_message")),
        (manor, ("joao_ferreiro_vestibule", "joao_ferreiro_audience", "joao_ferreiro_departure")),
    ):
        captured.observe(choreography=[{
            "source": "voyage-catalog/data/md_choreography.json",
            "scene": s["scene_id"], "map": s["map"], "slot": s["stage_slot"],
            "verified_dialogue": [{"id": beat["dialogue_id"], "address": beat["rom_address"],
                                   "vb": beat["rom_frames"], "actors": beat["at"]}
                                  for beat in s["steps"] if beat["op"] == "beat"],
        } for s in (scenes[name] for name in names)])
    return states["early"], player.checkpoint()


def street(player, cap, early):
    player.rewind(early)
    cap.screenshot("day", main=True)
    player.run(100)
    cap.screenshot("pedestrian_motion")
    cap.observe(pedestrian_hours=verify_pedestrian_hours(player))
    # Same native market exit palette reload used by extract_md_streets.verify_lighting.
    player.go_room(early, "market", wait=360)
    player.walk("dddddd")
    until_check(player.word(INSIDE) == 1, "Street palette fixture did not reach market interior")
    inside = player.checkpoint()
    banks = {}
    for key, tick in (("controlled_day", 18), ("dusk", 34), ("night", 42)):
        player.rewind(inside)
        for vblank in range(237):
            player.set_byte(0xA95B, tick)
            player.run(1, *(("down",) if vblank < 8 else ()))
        until_check(player.word(INSIDE) == 0 and player.byte(0xA95B) == tick,
                    f"Clock probe failed for tick {tick}")
        cap.screenshot(key)
        cram = VDPFrame(player.checkpoint()).cram
        banks[key] = [f"{value:03X}" for value in unpack_from("<16H", cram, 64)]
    cap.observe(town_palette_bank_2=banks, date_stamp_corner="top right", clock_corner="bottom right",
                md_frame_native=[256, 224], recorded_clean_frame=True)


def command_menu(player, cap, early, equipped):
    for state, key, name in ((early, "md_a", "info"), (early, "start", "system")):
        player.rewind(state)
        player.press(key)
        cap.screenshot(name)
    player.rewind(equipped)
    player.press("md_b")
    cap.screenshot("icons", main=True)
    base = player.checkpoint()
    for key, name in (("", "log"), ("u", "fleet"), ("r", "officers"),
                      ("d", "cargo"), ("l", "crew")):
        player.rewind(base)
        player.run(12, *([DIRECTIONS[key], "md_c"] if key else ["md_c"]))
        player.run(45)
        cap.screenshot(name)
        if name == "log":
            player.press("md_b")
            cap.screenshot("back_to_icons")
            player.press("md_b")
            cap.screenshot("close_menu")
            cap.observe(cancel_preserves_cell=cap.record["captures"]["icons"]["state"]["town_cell"]
                        == player.town_cell())
    cap.menu("system", ("save", "セーブ"), ("load", "ロード"), ("chart", "航海図"),
             ("place_names", "地名"), ("quit", "終了"), evidence="system")
    cap.menu("book", ("discoveries", "発見物"), ("items", "アイテム"), ("log", "航海日誌"), evidence="log")
    cap.menu("officers", ("character_info", "人物情報"), ("pay", "給与設定"), ("assignment", "人事変更"),
             evidence="officers")
    cap.menu("cargo", ("cargo_info", "積荷情報"), ("rearrange", "積荷編成"), ("cargo_list", "積荷一覧"),
             evidence="cargo")
    cap.menu("crew", ("crew_setup", "水夫編成"), ("crew_assignment", "船内配置"), ("rations", "食糧割当"),
             evidence="crew")
    cap.observe(icons={"up": "fleet", "left": "crew", "center": "book", "right": "officers", "down": "cargo"},
                open_keys={"port_info": "A", "icons": "B", "system": "Start"},
                selector="D-pad direction held with C opens the corresponding icon branch")


def prepare_ship(player, cap, late):
    player.go_room(late, "shipyard")
    cap.screenshot("hermes_handover")
    for _ in range(4):
        player.press("md_c", 90)
        player.run(1)
    player.run(301)
    until_check(player.word(INSIDE) == 0 and player.word(0x17FE) == 20, "Hermes II handover failed")
    return player.checkpoint()


def approach_counter(player, fixture, room):
    player.go_room(fixture, room)
    player.run(120, "up")
    player.run(51)
    for _ in range(2):
        player.press("md_c", 90)
        player.run(1)


def shipyard(player, cap, ready):
    approach_counter(player, ready, "shipyard")
    cap.screenshot("menu", main=True)
    top = player.checkpoint()
    sequence(player, "cc", 90)
    cap.screenshot("build_list")
    sequence(player, "c", 90)
    cap.screenshot("specs")
    sequence(player, "cc", 90)
    cap.screenshot("materials")
    for selection, label in ((1, "buy"), (2, "repair"), (3, "sell"),
                             (4, "remodel"), (5, "invest")):
        player.rewind(top)
        sequence(player, "d" * selection + "c", 90)
        cap.screenshot(label)
        if label in ("buy", "remodel"):
            sequence(player, "c", 90)
            cap.screenshot(label + "_level2")
            if label == "remodel":
                sequence(player, "c", 90)
                cap.screenshot("remodel_choices")
    cap.menu("shipyard", ("build", "艦船新造"), ("buy_used", "中古船購入"), ("repair", "船体修理"),
             ("sell", "売却"), ("remodel", "改造"), ("invest", "工業投資"), evidence="menu")
    cap.menu("remodel", ("figurehead", "船首像"), ("armament", "武装"),
             ("load_split", "積載割合"), ("rename", "船名変更"), evidence="remodel")
    cap.observe(build_page_1=["バルシャ", "軽ガレー", "カラベル・ラティーナ", "ベルガンティン", "フランダース・ガレー"],
                balsa_specs={"sailing_values": [70, 80], "durability_max": 24, "crew_max": 20,
                              "cargo_capacity": 20, "gun_capacity": 10},
                build_materials=["チーク", "スギ", "ブナ", "オーク"])


def market(player, cap, ready):
    approach_counter(player, ready, "market")
    cap.screenshot("menu", main=True)
    top = player.checkpoint()
    sequence(player, "cc", 90)
    cap.screenshot("goods")
    sequence(player, "ccc", 90)
    cap.screenshot("select_ship")
    sequence(player, "c", 90)
    cap.screenshot("quantity")
    quantity = player.checkpoint()
    before = player.word(0x67A), player.byte(0x3F3F), player.byte(0x3F48)
    sequence(player, "ruc")
    cap.screenshot("bought_one")
    after = player.word(0x67A), player.byte(0x3F3F), player.byte(0x3F48)
    until_check(before == (1000, 0, 255) and after == (964, 1, 11), f"Unexpected dairy checkout {before} → {after}")
    sequence(player, "bdc", 90)
    cap.screenshot("sell")
    player.rewind(quantity)
    sequence(player, "b")
    cap.screenshot("quantity_cancel")
    for count, label in ((2, "invest"), (3, "inspect")):
        player.rewind(top)
        sequence(player, "d" * count + "c", 90)
        cap.screenshot(label)
    cap.menu("market", ("buy", "商品購入"), ("sell", "積荷売却"), ("invest", "商業投資"),
             ("inspect", "相場・物価"), evidence="menu")
    cap.observe(commodities=[["乳製品", 36], ["オリーブ油", 33], ["綿織物", 79], ["麻布", 56], ["武器", 145],
                             ["魚肉", 24], ["ワイン", 43], ["ベルベット", 91], ["染料", 145], ["岩塩", 45]],
                purchase={"commodity": "dairy", "unit_price": before[0] - after[0], "quantity": after[1],
                          "gold_before": before[0], "gold_after": after[0], "cargo_delta": after[1] - before[1],
                          "cargo_id": after[2]}, quantity_range=[0, 27])


def prepare_pier(player, ready):
    player.go_room(ready, "church")
    player.run(1)
    for _ in range(24):
        player.press("md_c", 90)
        player.run(1)
    player.run(301)
    player.run(175, "down")
    player.run(301)
    until_check(player.word(INSIDE) == 0, "Enrico scene did not return to Lisbon")
    player.go_room(player.checkpoint(), "pier")
    player.run(1)
    for _ in range(3):
        player.press("md_c", 90)
        player.run(1)
    return player.checkpoint()


def pier(player, cap, ready):
    player.rewind(ready)
    cap.screenshot("menu", main=True)
    for keys, title in (("c", "sail_prompt"), ("ca", "ship_info"), ("ddc", "mooring"),
                        ("dc", "supply_fleet"), ("dcdc", "supply_ship")):
        player.rewind(ready)
        sequence(player, keys)
        cap.screenshot(title)
    supply = player.checkpoint()
    for index, label in enumerate(("water", "food", "materials", "ammo")):
        player.rewind(supply)
        sequence(player, "r" * index + "c")
        cap.screenshot(label + "_quote")
        if index < 2:
            address = (0x3F32, 0x3F34)[index]
            before = player.word(0x67A), player.word(address)
            sequence(player, "ruc")
            cap.screenshot(label + "_one")
            after = player.word(0x67A), player.word(address)
            until_check(after[1] - before[1] == 10 and before[0] - after[0] == (0, 20)[index],
                        f"Unexpected {label} provisioning {before} → {after}")
            cap.observe(**{label + "_purchase": {"unit_price": before[0] - after[0],
                                                  "supply_delta_tenths": after[1] - before[1]}})
    cap.menu("port_office", ("sail", "出航"), ("supply", "補給"), ("mooring", "係留"), evidence="menu")
    cap.observe(supply_columns=["water", "food", "materials", "ammo", "remaining"],
                supply_quotes={"water": 0, "food": 20, "materials": 90, "ammo": 122},
                info_key_at_sail_prompt="A", crew=20)


def facilities(player, cap, ready):
    player.go_room(ready, "inn")
    sequence(player, "cc")
    cap.screenshot("inn_menu", main=True)
    sequence(player, "dc")
    cap.screenshot("inn_wake_prompt")
    wake = player.checkpoint()
    sequence(player, "b")
    cap.screenshot("inn_custom_hour")
    player.rewind(wake)
    sequence(player, "c")
    player.press("md_c", 700)
    cap.screenshot("inn_0800")
    until_check(player.word(INSIDE) == 0 and player.byte(0xA95B) == 16, "MD inn did not wake outside at 08:00")
    player.go_room(ready, "bank")
    sequence(player, "cc")
    cap.screenshot("bank")
    bank = player.checkpoint()
    for i, key in enumerate(("deposit", "withdraw", "loan", "repay")):
        player.rewind(bank)
        sequence(player, "d" * i + "c")
        cap.screenshot("bank_" + key)
    player.go_room(ready, "guild")
    cap.screenshot("guild_entry")
    player.walk("lu")
    cap.screenshot("guild_free_walk")
    until_check(player.town_cell() == [7, 10], "Unexpected native Guild floor coordinates")
    player.walk("rrruuru")
    sequence(player, "cc")
    cap.screenshot("guild_jobs")
    for label, tick in (("day", 18), ("night", 4)):
        player.go_room(ready, "shop", tick=tick)
        sequence(player, "cccccc")
        cap.screenshot("shop_" + label + "_menu")
        sequence(player, "cc")
        cap.screenshot("shop_" + label + "_list")
        sequence(player, "c")
        cap.screenshot("shop_" + label + "_item")
    for tick in (3, 5, 6):
        player.go_room(ready, "shop", tick=tick)
        cap.screenshot(f"shop_tick_{tick}")
    cap.menu("inn", ("port_info", "港の情報"), ("sleep", "宿泊"), evidence="inn_menu")
    cap.menu("bank", ("deposit", "預金"), ("withdraw", "出金"), ("loan", "借入"),
             ("repay", "返済"), evidence="bank")
    cap.menu("guild", ("jobs", "仕事の斡旋"), ("country_info", "国の情報"),
             ("port_location", "港の位置"), evidence="guild_jobs")
    cap.menu("shop", ("buy", "購入"), ("sell", "売却"), evidence="shop_night_menu")
    cap.observe(inn_default_wake_half_hours=16, inn_cancel_opens_hour_select=True, guild_free_walk=[7, 10],
                shop_0200_stock=["四分儀", "望遠鏡", "レイピア"], lisbon_night_shop_half_hours=[4, 5],
                shop_icons="item detail only")


def sail(player, cap, ready):
    existing = JP / "rom_first_sea_verified.state"
    if existing.is_file():
        player.restore(existing)
        cap.record["fixture"].append(f"Existing libretro replay state {existing.relative_to(HERE.parent)}")
    else:
        player.rewind(ready)
        for _ in range(2):
            player.press("md_c", 90)
            player.run(1)
        player.run(285)
        cap.record["fixture"].append("Fresh João opening, native Hermes II and Enrico story flags, sail from the Lisbon counter")
    until_check(player.byte(0x17) == 255 and player.word(0x3F32) == 79, "First sail failed or wrong starter ration")
    start = player.checkpoint()
    cap.screenshot("chart", main=True)
    for button, name in (("md_b", "info_menu"), ("md_c", "sailing_menu"), ("start", "system")):
        player.rewind(start)
        player.press(button)
        cap.screenshot(name)
        if button == "md_c":
            menu = player.checkpoint()
            for direction, branch in (("", "port_travel"), ("up", "lookout"), ("left", "attack"),
                                       ("down", "negotiate"), ("right", "signal")):
                player.rewind(menu)
                player.run(12, *([direction, "md_c"] if direction else ["md_c"]))
                player.run(65)
                cap.screenshot(branch)
    cap.observe(open_keys={"info_icons": "B", "sailing_icons": "C", "system": "Start"},
                chart_hud=["date"], sail_icons={"up": "lookout", "left": "attack",
                                                "center": "port_travel", "right": "signal", "down": "negotiate"},
                starting_provisions_tenths=[79, 79], first_departure_delta_tenths=-21)
    return start


def route_seville(player, cap, start):
    player.rewind(start)
    player.run(1)
    track = []
    for step in ROUTE:
        player.walk(step, 8)
        track.append({"direction": step, "xy": [player.word(0x17D2), player.word(0x17D4)],
                      "clock": player.byte(0xA95B), "water": player.word(0x3F32),
                      "food": player.word(0x3F34)})
    cap.screenshot("approach")
    river = player.checkpoint()
    for suffix in ("rrrruu", "urrrruu", "urrrrru", ""):
        player.rewind(river)
        player.walk(suffix, 8)
        player.run(20, "up")
        player.run(30)
        bump = player.checkpoint()
        player.press("md_c", 2040)
        if player.byte(0x17) == 1:
            landed = player.checkpoint()
            break
    else:
        raise RuntimeError(f"Seville bump did not dock after the river route. Last route steps: {track[-4:]}")
    cap.screenshot("docked_original")
    player.rewind(bump)
    cap.screenshot("dock_prompt", main=True)
    player.press("md_b")
    cap.screenshot("cancel")
    until_check(player.byte(0x17) == 255, "B did not cancel Seville docking")
    player.rewind(landed)
    cap.screenshot("docked")
    cap.observe(route=track, river_suffix=suffix + " + Up 20f", prompt_jp="セビリア港に寄港します / よろしいですか",
                cancel_keeps_at_sea=True, dock_outside_port_office=True)


def post_sail_tavern(player, cap, start):
    player.rewind(start)
    player.press("right", 30, 20)
    player.press("md_c", 2050)
    until_check(player.byte(0x17) == 0, "Lisbon redock did not load the street")
    street = player.checkpoint()
    player.go_room(street, "tavern")
    cap.screenshot("revisit")
    player.walk("uuuuu")
    if player.word(INSIDE) == 1:
        cap.screenshot("revisit_walk")
    player.go_room(street, "manor", tick=44, wait=540)
    cap.screenshot("rendezvous_prerequisite")
    for turn in range(31):
        player.press("md_c", 110)
        if turn % 3 == 0:
            player.run(1)
        if player.word(INSIDE) == 0 and turn > 2:
            break
    player.run(401)
    until_check(player.word(INSIDE) == 0, "Night manor visit did not unlock ordinary tavern services")
    street = player.checkpoint()
    player.go_room(street, "tavern", wait=340)
    cap.screenshot("normal_entry")
    player.walk("uuuuuu")
    cap.screenshot("carlotta_approach")
    sequence(player, "cc", 80)
    cap.screenshot("proprietor")
    menu = player.checkpoint()
    for count, name in enumerate(("treat", "recruit", "dismiss")):
        player.rewind(menu)
        sequence(player, "d" * count + "c", 80)
        cap.screenshot(name)
    player.rewind(menu)
    sequence(player, "b")
    cap.screenshot("proprietor_cancel")
    player.walk("llu")
    sequence(player, "c")
    cap.screenshot("lucia_counter")
    cap.menu("carlotta", ("treat", "酒をおごる"), ("recruit", "水夫を雇う"),
             ("dismiss", "水夫の解雇"), evidence="proprietor")
    cap.observe(proprietor_room_cell=[5, 6], rum_unit_price=3,
                proprietor_cancel_keeps_room=player.word(INSIDE) == 1,
                separate_npc_services=True)


def combat(player, cap, start):
    states = sorted(path.name for path in JP.glob("*.state"))
    cap.record["fixture"].append(f"Existing JP state inventory: {states}")
    rom = player.raw_rom
    sites = {
        "naval_music_dispatch": 0x020CC2, "naval_gunfire_1": 0x01BAD8,
        "naval_gunfire_2": 0x01BF52, "naval_gunfire_3": 0x01C174,
        "duel_hit_dispatch": 0x024DFC, "duel_evade_dispatch": 0x024E00,
    }
    cap.observe(rom_structure={
        "verified_source": "work/asset-audit/extract_md_audio.py:73-82",
        "rom_bytes": {name: {"address": f"0x{address:06X}", "hex": rom[address:address + 12].hex(" ")}
                      for name, address in sites.items()},
        "scope": "Verified ROM sites for battle and duel audio dispatch.",
    })
    player.rewind(start)
    player.run(1)
    for _ in range(4):
        player.run(8, "left", "down")
    player.press("md_c", 75)
    player.run(12, "md_c", "left")
    player.run(75)
    cap.screenshot("target_list")
    for turn in range(1, 10):
        player.press("md_c", 125)
        if turn in (1, 2, 5, 7, 9):
            cap.screenshot({1: "target_stats", 2: "same_nation_prompt", 5: "deck_confrontation",
                            7: "enemy_reply", 9: "battle"}[turn], main=turn == 9)
        else:
            player.run(1)
    battle = player.checkpoint()
    player.save(OUT / cap.id / "battle_start.state")
    player.press("md_c", 140)
    cap.screenshot("choose_hex")
    player.press("md_c", 140)
    cap.screenshot("move_hexes")
    sequence(player, "ddd")
    cap.screenshot("move_three_hexes")
    for turn in range(3):
        player.press("md_c", 180)
        if turn == 0:
            cap.screenshot("combat_damage")
        elif turn == 2:
            cap.screenshot("after_round")
        else:
            player.run(1)
    player.save(OUT / cap.id / "battle_after_round.state")
    before = cap.record["captures"]["battle"]["state"]["clock_half_hours"]
    after = player.byte(0xA95B)
    until_check((before, after) == (31, 32), f"Unexpected native combat clock transition: {before} → {after}")
    player.rewind(battle)
    sequence(player, "dc")
    cap.screenshot("battle_information")
    cap.observe(opponent="ラファエル・セルラン", tactical_time_before=before, tactical_time_after=after,
                native_move_uses_hex=True, duel_status="ROM cue branches verified. A live duel was not reached in this replay.")
    cap.record["fixture"].append("No combat RAM edits. Pursue the original Portuguese fleet, select it and confirm the friendly-fire prompt.")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    cap = {}
    with closing(Emulator()) as player:
        title_cap = Capture(1, player, ["Power-on controller replay"])
        title(player, title_cap)
        cap[1] = title_cap

    with closing(Emulator()) as player:
        fixtures = {
            2: ("Dusk and night are sampled after the native town palette reload with a controlled clock.",),
            3: ("Early Lisbon for A/Start. B icon branches probed with Hermes II after the handover.",),
            4: ("Opening choreography replay. The revisit uses the native Lisbon redock before door input.",),
            5: ("Native D-pad and confirm replay through both Manor stages.",),
            6: ("Reposition one tile south of the ROM door and set clock to 09:00, then press Up.",),
            7: ("Same Lisbon door fixture with the native Hermes II and 1000-gold tavern award.",),
            8: ("Same door fixture after Enrico joins. Native ship and provisions.",),
            9: ("Native door fixture. Shop opening hours use independent clock seeds.",),
            10: (), 11: ("Replay starts at the Lisbon departure checkpoint.",), 12: (),
        }
        cap.update({number: Capture(number, player, notes) for number, notes in fixtures.items()})
        early, late = capture_opening(player, cap, original_opening())
        street(player, cap[2], early)
        ready = prepare_ship(player, cap[6], late)
        command_menu(player, cap[3], early, ready)
        shipyard(player, cap[6], ready)
        market(player, cap[7], ready)
        ready_pier = prepare_pier(player, ready)
        pier(player, cap[8], ready_pier)
        facilities(player, cap[9], ready)
        sailing = sail(player, cap[10], ready_pier)
        route_seville(player, cap[11], sailing)
        post_sail_tavern(player, cap[4], sailing)
        combat(player, cap[12], sailing)

    document = {
        "schema": 1, "engine": "Genesis Plus GX", "rom": "work/rom-local/" + DEFAULT_ROM.name,
        "rom_crc32": "E040F0DA", "rom_sha256": sha256(DEFAULT_ROM.read_bytes()).hexdigest(),
        "core_sha256": sha256(CORE.read_bytes()).hexdigest(),
        "state_format": {
            "ram_dump": "64 KiB libretro system RAM, byte-swapped within each 68000 word",
            "byte_order": "68000 byte at offset N lives at dump[N XOR 1]; 16-bit words are little-endian in the dump",
            "addresses": {"port": "FF0017", "town_camera_and_player": "FF001E",
                          "clock_half_hours": "FFA95B", "gold": "FF067A", "ship_xy": "FF17D2",
                          "flagship_crew": "FF17FE", "water_tenths": "FF3F32", "food_tenths": "FF3F34",
                          "first_cargo_quantity_low_byte": "FF3F3F", "first_cargo_id": "FF3F48",
                          "inside": "FF8D7A", "building_slot": "FF8D7C", "script_cursor": "FF8FB0"},
            "context": "Town fields can retain the last building at sea; ship fields can retain last voyage in town.",
            "vblank": "Number of retro_run calls in the power-on replay, including calls made across restored branches.",
        },
        "checkpoints": {capture.id: capture.record for capture in cap.values()},
    }
    report = OUT / "golden.json"
    report.write_text(json.dumps(document, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    for name, entry in document["checkpoints"].items():
        print(name, entry["status"], len(entry["captures"]), "frames", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
