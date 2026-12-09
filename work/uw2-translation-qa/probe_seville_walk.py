"""Replay the Japanese MD sailing route and probe Seville's reachable streets and doors."""
from collections import deque
import ctypes as c
import json
from struct import unpack_from
from zlib import compress, decompress

from extract_lisbon_coast import decode
from play import HERE, Player, rom_for
from seville_door_rules import BUILDING, INSIDE, doors as rom_doors


ROUTE = "dddddddudddddddrrrrrrrrrrrrrrrrurrru"
DIRECTIONS = {"u": ("up", 0, -1), "d": ("down", 0, 1),
              "l": ("left", -1, 0), "r": ("right", 1, 0)}
JP = HERE / "jp"
DATA = HERE.parents[1] / "voyage-catalog/data"


def main():
    player = Player(rom_for("jp"))
    try:
        probe(player)
    finally:
        player.close()


def probe(player):
    ram = player.lib.retro_get_memory_data(2)
    rom = player.rom.raw
    base_map = decode(rom, unpack_from(">I", rom, 0x142FF8)[0])

    def live_map():
        raw = c.string_at(ram + 0x9004, 1024)
        return bytes(raw[i ^ 1] for i in range(1024))

    def position():
        cx, cy, px, py = c.string_at(ram + 0x1E, 8)[::2]
        return cx + px, cy + py

    def scene():
        return c.string_at(ram + 0x10, 8)

    def checkpoint():
        state = c.create_string_buffer(player.lib.retro_serialize_size())
        assert player.lib.retro_serialize(state, len(state))
        return compress(state.raw, 1)

    def restore(state):
        raw = decompress(state)
        assert player.lib.retro_unserialize(c.c_char_p(raw), len(raw))

    def step(key):
        player.run(8, DIRECTIONS[key][0])
        player.run(8)

    def capture(path):
        player.capture = True
        player.run(1)
        player.capture = False
        player.screen.save(path)

    player.restore(JP / "rom_first_sea_verified.state")
    for direction in ROUTE:
        step(direction)
    assert unpack_from("<HH", c.string_at(ram + 0x17D2, 4)) == (142, 374)
    player.run(20, "up")
    player.run(30)
    approach = checkpoint()
    capture(JP / "seville_dock_prompt.png")
    restore(approach)
    player.run(1, "md_c")
    # The loader exposes the exact base map before installing the exterior markers.
    player.run(418)
    assert live_map() == base_map
    player.run(2100 - 418)
    initial_map = live_map()
    matches = sum(left == right for left, right in zip(initial_map, base_map))
    print("Initial map:", matches, position(), scene().hex(), flush=True)
    assert matches >= 977 and all(actual == expected or actual == 0xFE
                                  for actual, expected in zip(initial_map, base_map))
    start = position()
    town_scene = scene()
    town = checkpoint()
    player.save(JP / "seville_walk_from_sea.state")
    capture(JP / "seville_walk_from_sea.png")
    controls = {}
    for direction in DIRECTIONS:
        restore(town)
        step(direction)
        controls[direction] = position()
    print("Start, play controls, ROM base matches:", start, controls, matches, flush=True)
    assert any(pt != start for pt in controls.values())

    paths = {start: ""}
    states = {start: town}
    queue = deque([start])
    transitions = {}
    while queue:
        x, y = pt = queue.popleft()
        for direction, (_, dx, dy) in DIRECTIONS.items():
            restore(states[pt])
            step(direction)
            target = x + dx, y + dy
            if scene() != town_scene:
                transitions[(pt, direction)] = scene().hex()
                continue
            if position() == target and target not in paths and all(0 <= axis < 32 for axis in target):
                paths[target] = paths[pt] + direction
                states[target] = checkpoint()
                queue.append(target)

    streets = ["".join("." if (x, y) in paths else "#" for x in range(32)) for y in range(32)]
    (DATA / "seville_streets.json").write_text(json.dumps(streets, indent=2) + "\n", encoding="utf-8")
    print("Reachable cells:", len(paths), "scene transitions:", transitions, flush=True)
    doors = []
    for slot, x, y, tile, sign in rom_doors(rom, 1):
        stand = (x, y + 1)
        assert stand in paths
        restore(states[stand])
        step("u")
        player.run(295)
        destination = position()
        active_map = live_map()
        inside = c.c_uint16.from_address(ram + INSIDE).value
        building = c.c_uint16.from_address(ram + BUILDING).value
        image = f"seville_door_{sign:02x}_{x}_{y}_action.png"
        capture(JP / image)
        print("Door", slot, (x, y), destination, "inside", inside, "building", building,
              "layout changed", active_map != initial_map, flush=True)
        doors.append(dict(slot=slot, door_cell=[x, y], step_from=stand, direction="up",
                          exterior_route=paths[stand], sign=f"{sign:02X}", tile=f"{tile:02X}",
                          inside=inside, building=building, layout_changed=active_map != initial_map,
                          destination=destination, image=image))
    # Lodge at the inn and accept the suggested 08:00 wake time.
    inn = next(door for door in doors if door["slot"] == 4)
    restore(town)
    for direction in inn["exterior_route"] + "u":
        step(direction)
    player.run(300)
    for direction in "ruu":
        step(direction)
    assert position() == (12, 11)
    player.run(1, "md_c")
    player.run(61)
    player.run(1, "md_c")
    player.run(103)
    player.run(1, "down")
    player.run(29)
    player.run(1, "md_c")
    player.run(104)
    player.run(1, "md_c")
    player.run(154)
    player.run(20, "up")
    player.run(3)
    player.run(50, "md_c")
    player.run(23)
    player.run(15, "md_c")
    player.run(504)
    player.run(15, "md_c")
    player.run(803)
    assert position() == tuple(inn["step_from"])
    assert c.c_uint16.from_address(ram + INSIDE).value == 0
    capture(JP / "seville_morning_exterior.png")

    def walk_one(direction):
        _, dx, dy = DIRECTIONS[direction]
        x, y = position()
        target = (x + dx, y + dy)
        for _ in range(4):
            step(direction)
            if position() == target:
                return
            assert position() == (x, y), (direction, (x, y), position())
        raise AssertionError((direction, (x, y), target))

    opposing = {"u": "d", "d": "u", "l": "r", "r": "l"}
    for direction in reversed(inn["exterior_route"]):
        walk_one(opposing[direction])
    assert position() == start
    morning = checkpoint()
    for door in doors:
        if door["inside"]:
            continue
        restore(morning)
        for direction in door["exterior_route"]:
            step(direction)
        assert position() == door["step_from"]
        step("u")
        player.run(295)
        inside = c.c_uint16.from_address(ram + INSIDE).value
        building = c.c_uint16.from_address(ram + BUILDING).value
        destination = position()
        image = f"seville_door_{door['slot']:02d}_morning.png"
        capture(JP / image)
        door["morning_08_00"] = dict(inside=inside, building=building,
                                      destination=destination, image=image)
        print("Morning door", door["slot"], "inside", inside, "building", building, flush=True)
    (JP / "seville_doors.json").write_text(json.dumps(dict(
        route_from_first_sea=ROUTE, exterior_spawn=start, loader_layout_matches=1024,
        live_layout_raw_matches=matches,
        game_replaced_tiles_with_fe=1024-matches, reachable_streets=len(paths), doors=doors,
    ), indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()






