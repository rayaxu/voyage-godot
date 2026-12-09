import argparse
import ctypes as c
import os
from pathlib import Path
from uuid import uuid4
from zipfile import ZipFile
from zlib import crc32

from PIL import Image


HERE = Path(__file__).resolve().parent
CORE = HERE / "genesis_plus_gx_libretro.dll"
PICODRIVE = HERE / "picodrive_libretro.dll"
BUTTONS = {"md_b": 0, "md_a": 1, "start": 3, "up": 4, "down": 5,
           "left": 6, "right": 7, "md_c": 8, "x": 9, "l": 10, "r": 11}


class GameInfo(c.Structure):
    _fields_ = [("path", c.c_char_p), ("data", c.c_void_p), ("size", c.c_size_t), ("meta", c.c_char_p)]


class Player:
    def __init__(self, rom_path, core=CORE, rom_override=None):
        if not core.exists():
            with ZipFile(core.with_suffix(".dll.zip")) as bundle:
                core.write_bytes(bundle.read(core.name))
        self.lib = c.CDLL(str(core))
        self.pixel_format = 0
        self.screen = None
        self.capture = False
        self.mask = 0
        self.frames = 0
        self.directory = c.create_string_buffer(os.fsencode(HERE))
        self.callbacks = []
        self.set_callback("retro_set_environment", c.c_bool, [c.c_uint, c.c_void_p], self.environment)
        self.set_callback("retro_set_video_refresh", None, [c.c_void_p, c.c_uint, c.c_uint, c.c_size_t], self.video)
        self.set_callback("retro_set_input_poll", None, [], lambda: None)
        self.set_callback("retro_set_input_state", c.c_int16, [c.c_uint] * 4, self.input)
        self.set_callback("retro_set_audio_sample", None, [c.c_int16, c.c_int16], lambda *_: None)
        self.set_callback("retro_set_audio_sample_batch", c.c_size_t, [c.c_void_p, c.c_size_t], lambda _, count: count)
        self.lib.retro_init()
        self.lib.retro_set_controller_port_device(0, 1)
        with ZipFile(rom_path) as archive:
            rom = archive.read(next(file for file in archive.infolist() if file.file_size in (0x200000, 0x400000)))
        content_path = HERE / f"uw2-{crc32(rom):08x}.md"
        if not content_path.exists():
            content_path.write_bytes(rom)
        active_rom = rom if rom_override is None else rom_override
        self.override_path = None
        if rom_override is not None:
            content_path = HERE / f"rom-audit-{uuid4().hex}.md"
            content_path.write_bytes(active_rom)
            self.override_path = content_path
        self.rom = c.create_string_buffer(active_rom)
        self.game = GameInfo(os.fsencode(content_path), c.addressof(self.rom), len(active_rom), None)
        self.lib.retro_load_game.argtypes = (c.POINTER(GameInfo),)
        self.lib.retro_load_game.restype = c.c_bool
        if not self.lib.retro_load_game(c.byref(self.game)):
            if self.override_path is not None:
                self.override_path.unlink(missing_ok=True)
            raise RuntimeError("could not load ROM")
        self.lib.retro_serialize_size.restype = c.c_size_t
        self.lib.retro_serialize.argtypes = (c.c_void_p, c.c_size_t)
        self.lib.retro_serialize.restype = c.c_bool
        self.lib.retro_unserialize.argtypes = (c.c_void_p, c.c_size_t)
        self.lib.retro_unserialize.restype = c.c_bool
        self.lib.retro_get_memory_data.argtypes = (c.c_uint,)
        self.lib.retro_get_memory_data.restype = c.c_void_p
        self.lib.retro_get_memory_size.argtypes = (c.c_uint,)
        self.lib.retro_get_memory_size.restype = c.c_size_t

    def set_callback(self, setter, result, args, func):
        callback = c.CFUNCTYPE(result, *args)(func)
        self.callbacks.append(callback)
        getattr(self.lib, setter)(callback)

    def environment(self, command, data):
        if command == 10:
            self.pixel_format = c.c_int.from_address(data).value
            return self.pixel_format in (0, 1, 2)
        if command in (9, 30, 31):
            c.c_void_p.from_address(data).value = c.addressof(self.directory)
            return True
        if command in (39, 52):
            c.c_uint.from_address(data).value = 0
            return True
        if command in (17,):
            c.c_bool.from_address(data).value = False
            return True
        return False

    def input(self, port, device, index, button):
        if port == 0 and device & 255 == 1 and index == 0:
            if button == 256:
                return self.mask
            return (self.mask >> button) & 1
        return 0

    def video(self, data, w, h, pitch):
        if not self.capture or not data:
            return
        mode = {0: "BGR;15", 1: "BGRX", 2: "BGR;16"}[self.pixel_format]
        self.screen = Image.frombytes("RGB", (w, h), c.string_at(data, pitch * h), "raw", mode, pitch)

    def run(self, count, *buttons):
        self.mask = sum(1 << BUTTONS[button] for button in buttons)
        for _ in range(count):
            self.lib.retro_run()
        self.frames += count
        self.mask = 0

    def snapshot(self, filename):
        self.capture = True
        self.run(1)
        self.capture = False
        if self.screen is None:
            raise RuntimeError("No emulator picture")
        self.screen.resize((self.screen.width * 2, self.screen.height * 2), Image.Resampling.NEAREST).save(filename)

    def save(self, filename):
        state = c.create_string_buffer(self.lib.retro_serialize_size())
        if not self.lib.retro_serialize(state, len(state)):
            raise RuntimeError("Could not serialize emulator state")
        filename.write_bytes(state.raw)

    def restore(self, filename):
        state = filename.read_bytes()
        if not self.lib.retro_unserialize(c.c_char_p(state), len(state)):
            raise RuntimeError("Could not load emulator state")

    def close(self):
        self.lib.retro_unload_game()
        self.lib.retro_deinit()
        if self.override_path is not None:
            self.override_path.unlink(missing_ok=True)


def rom_for(version):
    root = next(p for p in Path("D:/").glob("16*rom") if (p / "Daikoukai Jidai II (Japan).zip").is_file())
    if version == "jp":
        return root / "Daikoukai Jidai II (Japan).zip"
    collection = next(root.glob("*20261201150358*"))
    if version == "f5":
        return next(collection.glob("*v1.9F5*32Mb*.zip"))
    name = "大航海时代2 (简) (模拟天下)(16Mb).zip" if version == "zh" else "大航海时代2 (繁) (v1.9C) (意志之路)(16Mb).zip"
    return collection / name


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("version", choices=["jp", "zh", "yzzl", "f5"])
    parser.add_argument("steps", nargs="+")
    args = parser.parse_args()
    screenshots = HERE / args.version
    screenshots.mkdir(exist_ok=True)
    player = Player(rom_for(args.version), core=PICODRIVE if args.version == "f5" else CORE)
    try:
        for step in args.steps:
            command, _, value = step.partition(":")
            if command == "cap":
                path = screenshots / (value + ".png")
                player.snapshot(path)
                print(path.relative_to(HERE), player.frames)
            elif command == "save":
                player.save(screenshots / (value + ".state"))
            elif command == "load":
                player.restore(screenshots / (value + ".state"))
            elif command == "wait":
                player.run(int(value))
            elif command == "ram":
                address = player.lib.retro_get_memory_data(2)
                count = player.lib.retro_get_memory_size(2)
                (screenshots / (value + ".ram")).write_bytes(c.string_at(address, count))
            elif command == "test_gold":
                cash = player.lib.retro_get_memory_data(2) + 0x67A
                if c.c_uint16.from_address(cash).value not in (0, 1500):
                    raise RuntimeError("Unexpected balance in the audit state")
                c.c_uint16.from_address(cash).value = int(value)
            else:
                player.run(1 if not value else int(value), *command.split("+"))
                player.run(3)
    finally:
        player.close()


if __name__ == "__main__":
    main()
