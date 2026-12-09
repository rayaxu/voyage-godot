"""Replay provisioning in the original Japanese MD ROM, using existing probe states."""
import argparse
import ctypes
import json
from pathlib import Path
from zlib import crc32

from PIL import Image, ImageDraw

from play import HERE, Player, rom_for
from probe_seville_walk import DIRECTIONS, JP, ROUTE

WATER = 0x3F32
FOOD = 0x3F34
GOLD = 0x67A
CREW = 0x17FE
CLOCK = 0xA95B ^ 1
SEA_START = "rom_first_sea_verified.state"


class ProvisionProbe:
    def __init__(self, player):
        self.player = player
        self.ram = player.lib.retro_get_memory_data(2)

    def word(self, offset):
        return ctypes.c_uint16.from_address(self.ram + offset)

    def clock(self):
        return ctypes.c_uint8.from_address(self.ram + CLOCK).value

    def crew(self):
        return ctypes.c_uint8.from_address(self.ram + CREW)

    def supplies(self):
        return self.word(WATER).value, self.word(FOOD).value

    def set_supplies(self, water, food):
        self.word(WATER).value = water
        self.word(FOOD).value = food

    def press(self, key):
        self.player.run(4, key)
        self.player.run(75)

    def step(self, key):
        self.player.run(8, DIRECTIONS[key][0])
        self.player.run(8)

    def capture(self):
        self.player.capture = True
        self.player.run(1)
        self.player.capture = False
        return self.player.screen.copy()

    def checkpoint(self):
        state = ctypes.create_string_buffer(self.player.lib.retro_serialize_size())
        assert self.player.lib.retro_serialize(state, len(state))
        return state

    def restore(self, state):
        assert self.player.lib.retro_unserialize(state, len(state))

    def open_pier(self):
        self.step("u")
        self.player.run(295)
        self.player.run(120, "up")
        self.player.run(60)

    def open_ship_provisions(self):
        for key in ("down", "md_c", "down", "md_c"):
            self.press(key)

    def route(self):
        self.player.restore(JP / "rom_ready_pier_outside.state")
        assert self.supplies() == (100, 100)
        assert self.clock() == 27
        self.player.restore(JP / SEA_START)
        assert self.supplies() == (79, 79)
        assert self.clock() == 36
        assert self.crew().value == 20
        changes = [(0, self.supplies())]
        for index, step in enumerate(ROUTE, 1):
            self.step(step)
            if self.supplies() != changes[-1][1]:
                changes.append((index, self.supplies()))
        assert changes == [(0, (79, 79)), (7, (58, 58)), (31, (37, 37))]
        self.player.run(20, "up")
        self.player.run(30)
        assert (self.word(0x17D2).value, self.word(0x17D4).value) == (142, 374)
        assert self.clock() == 10
        arrival = self.capture()
        self.press("md_c")
        self.player.run(2021)
        assert self.supplies() == (37, 37)
        assert self.clock() == 11
        print("Pre-departure 100/100 tenths. Route changes:", changes)
        print("Crew 20: daily consumption 21/21. Seville town:", self.supplies())
        for crew in (10, 30):
            self.player.restore(JP / SEA_START)
            self.crew().value = crew
            for step in ROUTE[:9]:
                self.step(step)
            assert self.supplies() == (78 - crew, 78 - crew)
            print(f"Crew {crew}: daily consumption {crew + 1}/{crew + 1}")
        return [("Seville docking prompt", arrival)]

    def seville_pier(self):
        self.player.restore(JP / "seville_walk_from_sea.state")
        self.open_pier()
        for _ in range(13):
            self.press("md_c")
        menu = self.checkpoint()
        departure = []
        cases = [(20, 39, 40), (20, 40, 39), (20, 40, 40), (20, 200, 200),
                 (10, 19, 19), (10, 20, 20), (30, 59, 59), (30, 60, 60),
                 (20, 199, 199), (10, 99, 99), (10, 100, 100), (30, 299, 299), (30, 300, 300)]
        for crew, water, food in cases:
            self.restore(menu)
            self.crew().value = crew
            self.set_supplies(water, food)
            self.press("md_c")
            departure.append((f"{crew} crew, {water}/{food} tenths", self.capture()))
        self.restore(menu)
        self.open_ship_provisions()
        transactions = self.provision_purchases(19)
        return departure, transactions

    def lisbon_pier(self):
        self.player.restore(JP / SEA_START)
        self.player.run(20, "right")
        self.player.run(30)
        self.press("md_c")
        self.player.run(2000)
        assert self.clock() == 37
        town = self.capture()
        self.open_pier()
        for _ in range(3):
            self.press("md_c")
        self.open_ship_provisions()
        return [("Immediate Lisbon redock", town), *self.provision_purchases(20)]

    def provision_purchases(self, food_price):
        self.word(GOLD).value = 5000
        menu = self.checkpoint()
        before = self.supplies()
        evidence = []
        for item, price in (("water", 0), ("food", food_price)):
            self.restore(menu)
            if item == "food":
                self.press("right")
            self.press("md_c")
            evidence.append((item + " price", self.capture()))
            for key in ("right", "up", "md_c"):
                self.press(key)
            expected = (before[0] + 10, before[1]) if item == "water" else (before[0], before[1] + 10)
            assert self.supplies() == expected
            assert self.word(GOLD).value == 5000 - price
            evidence.append((f"1 {item}, gold {5000 - price}", self.capture()))
        print(f"Purchase: water 0, food {food_price}. One whole barrel adds 10 tenths.")
        return evidence

    def depletion(self):
        samples = []
        for water, food, expected in (
            (0, 500, [20, 17, 11, 6, 3, 1, 0]),
            (500, 0, [20, 15, 8, 4, 2, 0]),
            (0, 0, [20, 16, 9, 5, 2, 0]),
        ):
            self.player.restore(JP / SEA_START)
            self.set_supplies(water, food)
            current_crew = 20
            history = [(0, current_crew, water, food)]
            for step in range(1, 322):
                self.step("l" if step <= 5 else "d")
                crew = self.crew().value
                if crew != current_crew:
                    history.append((step, crew, *self.supplies()))
                    current_crew = crew
                    if crew == 0:
                        samples.append((f"{water}/{food} initial, crew 0", self.capture()))
                        break
            assert [entry[1] for entry in history] == expected
            print(f"Depletion starting at {water}/{food} tenths:", history)
        return samples


def write_contact_sheet(images, destination):
    columns = 4
    width, height = images[0][1].size
    rows = (len(images) + columns - 1) // columns
    sheet = Image.new("RGB", (width * columns, (height + 16) * rows))
    draw = ImageDraw.Draw(sheet)
    for index, (label, image) in enumerate(images):
        x, y = (index % columns) * width, (index // columns) * (height + 16)
        sheet.paste(image, (x, y))
        draw.text((x, y + height), label, fill="white")
    sheet.save(destination)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--images", type=Path, help="Write evidence screenshots to this directory.")
    args = parser.parse_args()
    player = Player(rom_for("jp"))
    try:
        assert crc32(player.rom.raw[:-1]) == 0xE040F0DA
        probe = ProvisionProbe(player)
        route = probe.route()
        departure, seville = probe.seville_pier()
        lisbon = probe.lisbon_pier()
        depletion = probe.depletion()
        if args.images:
            args.images.mkdir(parents=True, exist_ok=True)
            for name, images in (
                ("route", route),
                ("seville-departure", departure),
                ("seville-purchases", seville),
                ("lisbon-purchases", lisbon),
                ("depletion", depletion),
            ):
                write_contact_sheet(images, args.images / f"{name}.png")
    finally:
        player.close()


if __name__ == "__main__":
    main()


