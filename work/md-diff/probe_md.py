"""Local discovery utility for the JP input traces used by the golden capture."""

import argparse
from contextlib import closing
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

from md_replay import Emulator, HERE, JP, ROOM_DOORS, ROUTE, VDPFrame, original_opening, play_input_log
from extract_md_rooms import boot_lisbon, captain_menu

OUT = HERE / "probe"


class Sheet:
    def __init__(self, player, name):
        self.player, self.name = player, name
        self.entries = []

    def cap(self, label):
        picture = self.player.frame()
        image = picture.resize((384, 336), Image.Resampling.NEAREST)
        p = self.player
        title = f"{label} | {p.town_cell()} s{p.word(0x8D7C)} i{p.word(0x8D7A)} t{p.byte(0xA95B)} G{p.word(0x67A)}"
        self.entries.append((title, image))
        print(self.name, len(self.entries) - 1, title, flush=True)

    def save(self, columns=4):
        width, height = 390, 357
        for first in range(0, len(self.entries), columns * 4):
            entries = self.entries[first:first + columns * 4]
            image = Image.new("RGB", (columns * width, ((len(entries) + columns - 1) // columns) * height), "#172638")
            draw = ImageDraw.Draw(image)
            for index, (title, frame) in enumerate(entries):
                x, y = index % columns * width, index // columns * height
                draw.text((x + 4, y + 3), f"{first + index:02}  {title}", fill="white",
                          font=ImageFont.truetype("consola.ttf", 13))
                image.paste(frame, (x + 3, y + 19))
            image.save(OUT / f"{self.name}_{first // (columns * 4)}.png")


def rooms(player, exterior, names, fresh):
    for name in names:
        sheet = Sheet(player, name)
        player.go_room(exterior, name)
        sheet.cap("entry")
        if fresh and name == "guild":
            player.walk("luuu")
        if fresh and name == "tavern":
            player.walk("uuuuluu")
        if not fresh:
            player.run(120, "up")
        player.run(50)
        sheet.cap("up 120")
        before = player.checkpoint()
        for button in ("md_a", "md_b", "md_c", "start"):
            player.rewind(before)
            player.press(button)
            sheet.cap(button)
        player.rewind(before)
        for index in range(8):
            player.press("md_c")
            sheet.cap(f"C #{index + 1}")
        sheet.save()


def town(player, exterior):
    sheet = Sheet(player, "town")
    sheet.cap("Street")
    for button in ("md_a", "md_b", "md_c", "start"):
        player.rewind(exterior)
        player.press(button)
        sheet.cap(button)
        menu = player.checkpoint()
        for index, direction in enumerate(("right", "right", "right", "right", "down", "left")):
            player.press(direction, 20)
            sheet.cap(f"{button} move {index}")
        player.rewind(menu)
        player.press("md_c")
        sheet.cap(f"{button} C")
    sheet.save()


def branches(player, exterior):
    sheet = Sheet(player, "branches")
    player.rewind(exterior)
    player.press("md_b")
    base = player.checkpoint()
    for direction in ("center", "u", "r", "d", "l"):
        player.rewind(base)
        if direction != "center":
            player.press(direction, 20, 24)
        sheet.cap(direction)
        player.press("md_c")
        sheet.cap(direction + " C")
        player.press("md_b")
        sheet.cap(direction + " B")
    for key in ("up", "right", "down", "left"):
        player.rewind(base)
        player.run(12, key, "md_c")
        player.run(35)
        sheet.cap(key + "+C")
    sheet.save()


def chain(player, street):
    for name, count in (("church", 24), ("pier", 25)):
        sheet = Sheet(player, "chain_" + name)
        player.go_room(street, name)
        sheet.cap("entry")
        for index in range(count):
            if name == "pier" and index == 3:
                player.save(OUT / "pier_menu.state")
            player.press("md_c", 90)
            sheet.cap(f"C{index + 1} crew {player.word(0x17fe)}")
            if name == "pier" and index == 7:
                player.save(OUT / "first_sea.state")
        player.run(300)
        sheet.cap("settled")
        if name == "church":
            player.run(175, "down")
            player.run(300)
            sheet.cap("exit")
        if player.word(0x8D7A) == 0 and player.byte(0x17) == 0:
            street = player.checkpoint()
            player.save(OUT / f"after_{name}.state")
        sheet.save()


def explore_ready(player, exterior, names):
    for name in names:
        sheet = Sheet(player, "ready_" + name)
        player.go_room(exterior, name, tick=4 if name == "shop" else 18)
        sheet.cap("entry")
        if name == "guild":
            player.walk("lu")
            sheet.cap("(7,10)")
            player.walk("rrruu")
            sheet.cap("toward clerk")
        if name == "tavern":
            player.walk("uuuuuulu")
            sheet.cap("walk to bar")
        if name in ("market", "shipyard"):
            player.run(120, "up")
            player.run(50)
            sheet.cap("counter")
        for index in range(10):
            player.press("md_c", 90)
            sheet.cap(f"C{index + 1}")
        sheet.save()


def follow(player, actions):
    for item in actions.split():
        parts = item.split(":")
        button = {"a": "md_a", "b": "md_b", "c": "md_c", **{k:k for k in "udlr"}}[parts[0]]
        player.press(button, int(parts[1]) if len(parts) > 1 else 75,
                     int(parts[2]) if len(parts) > 2 else 4)


def more(player, name):
    sheet = Sheet(player, name)
    if name == "sea":
        player.restore(OUT / "first_sea.state")
        sheet.cap("sea start")
        print(player.state(), flush=True)
        base = player.checkpoint()
        for key in ("md_a", "md_b", "md_c", "start"):
            player.rewind(base)
            player.press(key)
            sheet.cap(key)
        player.rewind(base)
        points = [player.state()]
        for step in ROUTE:
            player.walk(step, 8)
            points.append(player.state())
        print("track", [(s["ship_cell"], s["clock_half_hours"], s["flagship_food_tenths"]) for s in points])
        sheet.cap("river route")
        player.press("up", 30, 20)
        sheet.cap("bump")
        player.press("md_c", 2021)
        sheet.cap("confirm")
        if player.byte(0x17) == 1:
            player.save(OUT / "seville.state")
    elif name == "provision":
        player.restore(OUT / "pier_menu.state")
        for keys in ("d c", "d c d c", "d c u c", "d c d c c", "d c d c r c", "c a", "d d c"):
            player.restore(OUT / "pier_menu.state")
            follow(player, keys)
            sheet.cap(keys)
    elif name == "market_buy":
        player.restore(OUT / "after_shipyard.state")
        player.go_room(player.checkpoint(), "market")
        player.run(120, "up")
        player.run(50)
        for _ in range(8):
            player.press("md_c", 90)
            player.run(1)
        sheet.cap("quantity")
        base = player.checkpoint()
        before = player.memory()
        follow(player, "r u c")
        sheet.cap("buy 1")
        after = player.memory()
        print("ram cargo candidates", [(hex(a), before[a], after[a]) for a in range(0x3F00, 0x4600)
                                       if before[a] != after[a]])
        follow(player, "b")
        sheet.cap("sell access")
        player.rewind(base)
        follow(player, "b b b b")
        sheet.cap("cancel chain")
    elif name == "inn_sleep":
        player.restore(OUT / "after_shipyard.state")
        player.go_room(player.checkpoint(), "inn")
        follow(player, "c c d c")
        sheet.cap("sleep")
        follow(player, "c")
        sheet.cap("default?")
        base = player.checkpoint()
        follow(player, "b")
        sheet.cap("B")
        player.rewind(base)
        follow(player, "c:700")
        sheet.cap("C")
    elif name == "sail_more":
        player.restore(OUT / "first_sea.state")
        player.frame()
        base = player.checkpoint()
        for step in ROUTE:
            player.walk(step, 8)
            player.state()
        sheet.cap(f"after route {player.state()['ship_cell']}")
        course = player.checkpoint()
        for keys in ("rrrru", "rrrruu", "urrrru", "rrurru", "urrrruu", "rrrrru", "urrrrru"):
            player.rewind(course)
            for step in keys:
                player.walk(step, 8)
            sheet.cap(f"{keys} {player.state()['ship_cell']}")
        player.run(20, "up")
        player.run(30)
        sheet.cap(f"hold up {player.state()['ship_cell']}")
        player.press("md_c", 2040)
        sheet.cap("confirm")
        if player.byte(0x17) == 1:
            player.save(OUT / "seville.state")
        player.rewind(base)
        player.press("right", 30, 20)
        sheet.cap("Lisbon bump")
        player.press("md_c", 2050)
        sheet.cap("Lisbon dock C")
        if player.byte(0x17) == 0:
            player.save(OUT / "redock.state")
    elif name == "combat":
        player.restore(OUT / "first_sea.state")
        base = player.checkpoint()
        for course in ("", "d", "l", "dl", "ddll", "dll", "ld", "dd"):
            player.rewind(base)
            player.walk(course, 8)
            sheet.cap(f"{course} {player.state()['ship_cell']}")
            player.press("md_c", 14)
            player.run(12, "left", "md_c")
            player.run(60)
            sheet.cap(course + " swords")
    elif name == "sea_branches":
        player.restore(OUT / "first_sea.state")
        base = player.checkpoint()
        player.press("md_c", 75)
        menu = player.checkpoint()
        for key in ("up", "right", "down", "left"):
            for count in (1, 2):
                player.rewind(menu if count == 2 else base)
                player.run(12, key, "md_c")
                player.run(75)
                sheet.cap(f"{key} #{count}")
    elif name == "redock_tavern":
        player.restore(OUT / "redock.state")
        player.go_room(player.checkpoint(), "tavern")
        sheet.cap("tavern")
        player.walk("uuuuuu")
        sheet.cap("walk u")
        player.walk("lu")
        sheet.cap("walk to bar")
        for i in range(8):
            player.press("md_c", 90)
            sheet.cap(f"confirm {i + 1}")
    elif name == "mother":
        player.restore(OUT / "redock.state")
        player.go_room(player.checkpoint(), "manor", tick=44, wait=540)
        sheet.cap("night entry")
        for i in range(31):
            player.press("md_c", 110)
            if i % 3 == 0:
                sheet.cap(f"night C{i+1}")
            if player.word(0x8D7A) == 0 and i > 2:
                break
        player.run(400)
        sheet.cap("after night")
        if player.word(0x8D7A) == 0:
            player.save(OUT / "after_mother.state")
            player.go_room(player.checkpoint(), "tavern", wait=340)
            sheet.cap("tavern entry")
            player.walk("uuuuuu")
            sheet.cap("counter")
            for i in range(6):
                player.press("md_c", 80)
                sheet.cap(f"tavern C{i+1}")
    elif name == "pursue":
        player.restore(OUT / "first_sea.state")
        player.frame()
        start = player.checkpoint()
        for pause in (0, 4, 8):
            player.rewind(start)
            for index in range(25):
                sprites = VDPFrame(player.checkpoint()).sprites()
                if 48 not in sprites:
                    break
                dx, dy = sprites[48].x - 120, sprites[48].y - 101
                print(pause, index, player.state()["ship_cell"], [dx, dy], flush=True)
                if abs(dx) < 18 and abs(dy) < 18:
                    here = player.checkpoint()
                    player.press("md_c", 75)
                    player.run(12, "md_c", "left")
                    player.run(75)
                    sheet.cap(f"contact check {pause} {index}")
                    player.rewind(here)
                keys = []
                if abs(dx) > 5:
                    keys.append("left" if dx < 0 else "right")
                if abs(dy) > 5:
                    keys.append("up" if dy < 0 else "down")
                player.run(8, *keys)
                player.run(pause)
    elif name == "combat_live":
        player.restore(OUT / "first_sea.state")
        player.frame()
        for _ in range(4):
            player.run(8, "left", "down")
        player.press("md_c", 75)
        player.run(12, "md_c", "left")
        player.run(75)
        sheet.cap("target list")
        for i in range(10):
            player.press("md_c", 125)
            sheet.cap(f"C{i+1}")
            player.save(OUT / f"combat_step_{i+1}.state")
    elif name == "combat_options":
        player.restore(OUT / "combat_step_9.state")
        base = player.checkpoint()
        for route in ("", "r", "d", "dr", "dd", "ddr", "l", "u"):
            player.rewind(base)
            sequence = route + "c"
            follow(player, " ".join(sequence))
            sheet.cap(sequence)
            for i in range(3):
                player.press("md_c", 100)
                sheet.cap(f"{sequence} C{i+1}")
            player.save(OUT / f"option_{sequence}.state")
    elif name == "close_battle":
        player.restore(OUT / "combat_step_9.state")
        for index in range(32):
            player.press("md_c", 140)
            sheet.cap(f"battle C{index+1}")
            player.save(OUT / f"battle_close_{index+1}.state")
    elif name == "battle_walk":
        player.restore(OUT / "battle_close_2.state")
        follow(player, "d d d")
        sheet.cap("triangle down three")
        for i in range(4):
            player.press("md_c", 180)
            sheet.cap(f"C after move {i+1}")
            player.save(OUT / f"moving_battle_{i+1}.state")
        if player.word(0x8D7A) == 1:
            for i in range(3):
                follow(player, "c c d d d c c c")
                sheet.cap(f"move loop {i+1}")
                player.save(OUT / f"after_move_{i+1}.state")
    elif name == "check_duel":
        for state in sorted(OUT.glob("after_move_*.state")):
            player.restore(state)
            for key in "ddc":
                player.press({"d": "down", "c": "md_c"}[key], 100)
            sheet.cap(state.stem)
            for i in range(4):
                player.press("md_c", 180)
                sheet.cap(f"confirm {i+1}")
                player.save(OUT / f"duel_{state.stem}_{i+1}.state")
    elif name == "close_actions":
        player.restore(OUT / "moving_battle_3.state")
        base = player.checkpoint()
        for route in ("r", "dr", "dd", "ddr"):
            player.rewind(base)
            follow(player, " ".join(route + "c"))
            sheet.cap(route)
            for i in range(5):
                player.press("md_c", 160)
                sheet.cap(f"{route} confirm {i+1}")
                player.save(OUT / f"adjacent_{route}_{i+1}.state")
    elif name == "boarding":
        player.restore(OUT / "adjacent_r_1.state")
        follow(player, "d c")
        sheet.cap("attack target below")
        select = player.checkpoint()
        for keys in ("c", "d c", "d d c", "b"):
            player.rewind(select)
            follow(player, keys)
            sheet.cap(keys)
            for i in range(4):
                player.press("md_c", 160)
                sheet.cap(f"{keys} confirm {i+1}")
                player.save(OUT / f"boarding_{keys.replace(' ', '')}_{i+1}.state")
    elif name == "facility_more":
        player.restore(OUT / "after_shipyard.state")
        street = player.checkpoint()
        player.go_room(street, "shipyard")
        player.run(120, "up")
        player.run(50)
        follow(player, "c c d d d d c")
        sheet.cap("remodel")
        follow(player, "c")
        sheet.cap("remodel 2")
        follow(player, "c")
        sheet.cap("remodel 3")
        player.go_room(street, "guild")
        player.walk("lurrruuru")
        sheet.cap("at guild counter")
        follow(player, "c")
        sheet.cap("guild C")
        follow(player, "c")
        sheet.cap("guild CC")
        player.go_room(street, "inn")
        follow(player, "c c d c b")
        sheet.cap("inn custom wake")
    sheet.save()


def title(player):
    sheet = Sheet(player, "title")
    player.run(1300)
    sheet.cap("1300")
    for index in range(11):
        player.press("start", 15, 6)
        if index in (0, 1, 2, 4, 7, 10):
            sheet.cap(f"Start {index}")
    player.press("md_c", 45, 6)
    sheet.cap("C")
    player.press("start", 65)
    sheet.cap("Start at title")
    player.press("md_c", 195)
    sheet.cap("C at new game")
    state = player.checkpoint()
    for direction in "rrdll":
        player.press(direction, 24, 8)
        sheet.cap(direction)
    player.rewind(state)
    player.press("md_c", 42, 8)
    sheet.cap("C confirm")
    player.press("md_b")
    sheet.cap("B after confirm")
    sheet.save()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("probes", nargs="+")
    args = parser.parse_args()
    OUT.mkdir(exist_ok=True)
    with closing(Emulator()) as player:
        if args.probes == ["title"]:
            title(player)
            return
        if args.probes[0] in ("sea", "provision", "market_buy", "inn_sleep", "sail_more", "combat", "facility_more",
                             "sea_branches", "redock_tavern", "mother", "pursue", "combat_live", "combat_options",
                             "close_battle", "battle_walk", "check_duel", "close_actions", "boarding"):
            for topic in args.probes:
                more(player, topic)
            return
        if args.probes[0] == "ready":
            player.restore(OUT / "after_shipyard.state")
            if args.probes[1:] == ["chain"]:
                chain(player, player.checkpoint())
            elif args.probes[1:] == ["branches"]:
                branches(player, player.checkpoint())
            else:
                explore_ready(player, player.checkpoint(), args.probes[1:])
            return
        fresh = args.probes[0] == "late"
        if fresh:
            args.probes.pop(0)
            record = original_opening()["replays"]["joao"]
            play_input_log(player, record["inputs"], {record["last_frame"]: player.frame})
            player.run(300)
            print("late", player.state(), flush=True)
        else:
            boot_lisbon(player)
        exterior = player.checkpoint()
        if args.probes == ["chain"]:
            chain(player, exterior)
        elif args.probes == ["branches"]:
            branches(player, exterior)
        elif args.probes == ["town"]:
            town(player, exterior)
        else:
            rooms(player, exterior, args.probes, fresh)


if __name__ == "__main__":
    main()
