"""Replay the Japanese yard's final sale confirmations with three purse balances."""

from pathlib import Path
import ctypes
import json

from ration_rom_probe import Player, ProvisionProbe, rom_for


def flagship_handover(probe, state):
    def byte(address):
        return ctypes.c_uint8.from_address(probe.ram + (address ^ 1))

    for crew in (0, 7):
        for confirm in (False, True):
            probe.player.restore(state)
            probe.word(0x1DA8).value = crew
            for offset, quantity in [(0, 57), (2, 24), (4, 3), (6, 2), (12, 4)]:
                probe.word(0x3F50 + offset).value = quantity
            byte(0x3F66).value = 33
            def inventory(base):
                return tuple(probe.word(base + n).value for n in (0, 2, 4, 6, 12))

            old = inventory(0x3F32)
            assert old == (395, 395, 0, 50, 10)
            for _ in range(7):
                probe.press("md_c")
            probe.press("md_c" if confirm else "md_b")
            assert probe.word(0x67A).value == (38200 if confirm else 8200)
            assert inventory(0x3F32) == ((0,) * 5 if confirm else old)
            assert inventory(0x3F50) == (57, 24, 3, 2, 4) and byte(0x3F66).value == 33
            assert probe.word(0x1D9E).value == (0 if confirm else 120)
            assert probe.word(0x1DA8).value == crew
            assert (byte(0x3F4D).value, byte(0x3F6B).value) == ((255, 1) if confirm else (1, 72))
            print(f"Flagship sale confirm={confirm}, successor crew={crew}: cash, both inventories and captains match", flush=True)


def main():
    states = Path(__file__).resolve().parents[1] / "godot-4.5.2"
    player = Player(rom_for("jp"))
    try:
        probe = ProvisionProbe(player)
        quotes = []
        for model in range(25):
            player.restore(states / "native-shipyard-resale-dhow-1-0.state")
            slot = ctypes.c_uint8.from_address(probe.ram + (0x451E ^ 1))
            assert slot.value == 2
            slot.value = model
            for _ in range(3):
                probe.press("md_c")
            assert slot.value == 255, f"Model {model} was not sold"
            cash = (probe.word(0x678).value << 16) | probe.word(0x67A).value
            quotes.append(cash - 8200)
        (states.parent / "native-resale-quotes.json").write_text(json.dumps(quotes), encoding="utf-8")
        print("Native sales by model:", quotes, flush=True)
        fixtures = {
            "jp/rom_first_sea_verified": 5, "ali-opening-qa/first-sea": 5,
            "ernst-evidence/ernst-first-sea": 5, "pietro-research/first-sea": 5,
            "otto-research/london-first-sea-live": 5, "otto-research/bacchus-sea-live": 10,
            "catalina-opening-qa/first-sea": 10,
        }
        for relative, expected_model in fixtures.items():
            player.restore(Path(__file__).parent / (relative + ".state"))
            flagship = ctypes.c_uint8.from_address(probe.ram + (0x4512 ^ 1)).value
            assert flagship == expected_model, (relative, flagship)
            print(f"{relative}: model {flagship}, verified resale {quotes[flagship]}", flush=True)
        flagship_handover(probe, states / "native-shipyard-resale-1-1.state")
        for name, price, presses in [
            ("native-shipyard-resale-dhow-1-0.state", 900, 3),
            ("native-shipyard-resale-1-1.state", 30000, 8),
        ]:
            baseline_screen = None
            for start in [8200, 599999993, 600000000]:
                player.restore(states / name)
                probe.word(0x678).value = start >> 16
                probe.word(0x67A).value = start & 65535
                for _ in range(presses):
                    probe.press("md_c")
                balance = (probe.word(0x678).value << 16) | probe.word(0x67A).value
                assert balance == min(600000000, start + price), (name, start, balance)
                # Compare the post-sale port official's dialogue, excluding the HUD.
                message = probe.capture().crop((0, 140, 240, 210)).tobytes()
                if baseline_screen is None:
                    baseline_screen = message
                assert baseline_screen == message
                print(f"{name}: {start} -> {balance}, credited {balance-start}", flush=True)
        for button, expected in [("md_b", (8200, 4, 72)), ("md_c", (9100, 0, 255))]:
            player.restore(states / "native-shipyard-resale-dhow-1-0.state")
            probe.word(0x3F5C).value = 4
            ctypes.c_uint8.from_address(probe.ram + (0x3F66 ^ 1)).value = 33
            for key in ("md_c", "md_c", "md_c", button):
                probe.press(key)
            outcome = (probe.word(0x67A).value, probe.word(0x3F5C).value,
                       ctypes.c_uint8.from_address(probe.ram + (0x3F6B ^ 1)).value)
            assert outcome == expected, (button, outcome)
            print(f"Laden escort {button}: cash, cargo units, assigned officer = {outcome}", flush=True)
    finally:
        player.close()


if __name__ == "__main__":
    main()
