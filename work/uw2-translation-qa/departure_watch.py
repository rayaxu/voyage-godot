"""Exercise the ordinary Lisbon departure menu with controlled crew assignments."""
import ctypes

from ration_rom_probe import JP, Player, ProvisionProbe, rom_for


def add_escort(probe):
    for src, dest, size in [(0x17FE, 0x1808, 10), (0x3F32, 0x3F50, 30), (0x4512, 0x451E, 12)]:
        ctypes.memmove(probe.ram + dest, probe.ram + src, size)
    ctypes.c_uint8.from_address(probe.ram + (0x180F ^ 1)).value = 1
    ctypes.c_uint8.from_address(probe.ram + (0x3F6B ^ 1)).value = 79


def try_sailing(probe):
    probe.open_pier()
    location = ctypes.c_uint8.from_address(probe.ram + 0x16)
    for _ in range(8):
        if location.value == 255:
            return True
        probe.press("md_c")
    return location.value == 255


def main():
    player = Player(rom_for("jp"))
    try:
        probe = ProvisionProbe(player)
        for escort in (False, True):
            for crew, percent in [(0, 100), (1, 50), (1, 100), (2, 49), (2, 50), (3, 33), (3, 34)]:
                player.restore(JP / "rom_ready_pier_outside.state")
                if escort:
                    add_escort(probe)
                probe.word(0x1808 if escort else 0x17FE).value = crew
                probe.word(0x3F58 if escort else 0x3F3A).value = percent
                sailed = try_sailing(probe)
                assert sailed == (crew * percent >= 100), (escort, crew, percent, sailed)
                print("escort" if escort else "flagship", crew, percent, "sea" if sailed else "port")
        for water, food, escort_water, escort_food in [
            (59,60,0,0), (60,59,0,0), (60,60,0,0), (0,0,60,60), (60,0,0,60),
            (39,21,21,39), (299,300,0,0), (0,0,300,300), (240,290,90,40),
        ]:
            player.restore(JP / "rom_ready_pier_outside.state")
            add_escort(probe)
            assert probe.crew().value == 20
            probe.word(0x1808).value = 10
            probe.set_supplies(water, food)
            probe.word(0x3F50).value = escort_water
            probe.word(0x3F52).value = escort_food
            sailed = try_sailing(probe)
            assert sailed == (min(water + escort_water, food + escort_food) >= 60)
            print("flagship/escort water and food", (water, food), (escort_water, escort_food), sailed)
    finally:
        player.close()


if __name__ == "__main__":
    main()
