#!/usr/bin/env python3
"""Compare the completed JP MD and Godot captures without starting either engine."""

import argparse
from base64 import b64decode
from collections import Counter
from hashlib import sha256
from io import BytesIO
import json
from math import ceil, floor
from pathlib import Path
import re
import sys
import zlib

from PIL import Image, ImageDraw, ImageFont

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
CATALOG = HERE.parents[1] / "voyage-catalog"
MD = HERE / "md_golden"
GODOT = HERE / "godot_mirror"
OUTPUT = HERE / "side_by_side"
ARTIFACTS = Path(
    "C:/Users/rayax/.gemini/antigravity/brain/72d0b791-a97c-4ea8-9811-f3f3c389018e/md-diff"
)
CHECKPOINTS = {
    "01_title_select": "Title and six captains",
    "02_lisbon_street": "Lisbon street",
    "03_town_command_menu": "Town command menu",
    "04_tavern_scene": "Red Whale Tavern",
    "05_manor_two_stage": "Ferreiro Manor",
    "06_shipyard_menus": "Shipyard",
    "07_market_flow": "Trading Post",
    "08_port_office_flow": "Port Office",
    "09_inn_bank_guild_shop": "Inn, Bank, Guild and Item Shop",
    "10_sea_chart_and_menu": "Sea chart and commands",
    "11_sea_seville_bump_dock": "Seville river and dock prompt",
    "12_battle_and_duel": "Naval battle and deck duel",
}
SHEETS = [
    ("sheet_1_town_menus.png", "Town and menus", 0, 4),
    ("sheet_2_facilities.png", "Facilities", 4, 9),
    ("sheet_3_sea_combat.png", "Sea and combat", 9, 12),
]
DETAILS = {
    "03_town_command_menu": ("03  Cargo Formation", ("cargo", "MD CARGO MENU"),
                              ("cargo_formation", "GODOT CARGO FORMATION")),
    "08_port_office_flow": ("08  Harbor Mooring", ("mooring", "MD DOCK CAPACITY"),
                            ("mooring_stored", "GODOT ESCORT IN DOCK")),
    "12_battle_and_duel": ("12  Deck encounter", ("deck_confrontation", "MD PRE-BATTLE DIALOGUE"),
                           ("duel", "GODOT PLAYABLE DUEL")),
}
BACKGROUND = "#101924"
CARD = "#182633"
LEFT_ACCENT = "#8ce0d1"
RIGHT_ACCENT = "#ffd795"
LIGHT = "#f1f5fb"
SECONDARY = "#b7c8d8"


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def evidence_path(root, name):
    path = (root / name).resolve()
    if not path.is_relative_to(root.resolve()):
        raise ValueError(f"Evidence path is outside {root.name}: {name}")
    return path


def checked_frame(root, evidence, expected):
    file = evidence_path(root, evidence["png"])
    blob = file.read_bytes()
    if sha256(blob).hexdigest() != evidence["sha256"]:
        raise ValueError(f"Capture SHA-256 failed: {file}")
    with Image.open(BytesIO(blob)) as opened:
        if opened.format != "PNG" or opened.size != expected:
            raise ValueError(f"Expected {expected} PNG, found {opened.size} {opened.format}: {file}")
        frame = opened.convert("RGB")
    if frame.getcolors(2) is not None:
        raise ValueError(f"Blank frame: {file}")
    if "ram" in evidence:
        ram = evidence_path(root, evidence["ram"]).read_bytes()
        if len(ram) != 65536 or sha256(ram).hexdigest() != evidence["state"]["ram_sha256"]:
            raise ValueError(f"Missing or invalid 64 KiB RAM dump: {evidence['ram']}")
    return frame


def load_evidence():
    golden = read_json(MD / "golden.json")
    mirror = read_json(GODOT / "mirror.json")
    if golden["rom_crc32"] != "E040F0DA" or mirror["rendering_method"] != "gl_compatibility":
        raise ValueError("Unexpected MD ROM or Godot renderer")
    if mirror.get("display_server") in (None, "headless") or mirror.get("audio_driver") != "Dummy":
        raise ValueError("Expected GPU viewport and Dummy audio samples")
    if mirror.get("schema") != 2 or not mirror.get("completed") or Path(mirror["project_path"]).resolve() != CATALOG:
        raise ValueError("Expected a complete GPU capture from the live voyage-catalog project")
    for document in (golden, mirror):
        if set(document["checkpoints"]) != set(CHECKPOINTS):
            raise ValueError("The capture document must contain all 12 checkpoints")
    frames = {}
    for checkpoint in CHECKPOINTS:
        pair = []
        for doc, root, expected in ((golden, MD, (256, 224)), (mirror, GODOT, (960, 540))):
            row = doc["checkpoints"][checkpoint]
            primary = row["captures"][row["primary"]]
            if primary["png"] != f"{checkpoint}.png" or row["status"] != "captured":
                raise ValueError(f"Missing primary evidence in {root.name}/{checkpoint}")
            pair.append(checked_frame(root, primary, expected))
        frames[checkpoint] = tuple(pair)
    return golden, mirror, frames


def shot(root, row, name):
    entry = row["captures"][name]
    expected = (256, 224) if root == MD else tuple(entry["size"])
    return checked_frame(root, entry, expected)


def resource_path(resource):
    if not resource.startswith("res://"):
        raise ValueError(f"Expected a project resource, found {resource!r}")
    return evidence_path(CATALOG, resource.removeprefix("res://"))


def town_pixels(row):
    data = read_json(CATALOG / "data/md_town_palettes.json")
    town = data["towns"]["lisbon"]
    periods = data["families"][str(town["palette_family"])]["periods"]
    indices = zlib.decompress(b64decode(data["index_atlases"][str(town["tileset"])]))
    tiles = b"".join(bytes.fromhex(line) for line in read_json(CATALOG / "data/lisbon_tiles.json"))
    if len(indices) != 256 * 256 or len(tiles) != 32 * 32:
        raise ValueError("Unexpected Lisbon VDP atlas or layout dimensions")

    def palette_index(x, y):
        tile = tiles[(y // 16) * 32 + x // 16]
        atlas_x = tile % 16 * 16 + x % 16
        atlas_y = tile // 16 * 16 + y % 16
        return indices[atlas_y * 256 + atlas_x] or town["backdrop_index"]

    def frame_point(town_state, native):
        return tuple(floor(offset + (2 * coordinate + 1) * scale)
                     for offset, coordinate, scale in zip(town_state["map_origin"], native, town_state["map_scale"]))

    probes = {"roof": (436, 241), "window": (451, 256), "sign": (453, 275), "street": (401, 304)}
    shoreline = ((507, 414), (507, 413))
    color_checks = {}
    edge_checks = {}
    rb = [0, 32, 65, 98, 139, 172, 205, 238]
    green = [0, 32, 68, 101, 137, 170, 206, 238]
    for name, period in (("dawn", "dawn"), ("controlled_day", "day"), ("dusk", "dusk"), ("night", "night"), ("day_s23u", "day")):
        bank = periods[period]
        cram = bytes.fromhex(bank["cram"])
        words = [int.from_bytes(cram[offset:offset + 2], "big") for offset in range(0, len(cram), 2)]
        colors = [(rb[(word >> 1) & 7], green[(word >> 5) & 7], rb[(word >> 9) & 7]) for word in words]
        native_rgb = b"".join(map(bytes, colors))
        capture = row["captures"][name]
        state = capture["state"]["town"]
        frame = shot(GODOT, row, name)
        x0, y0 = state["map_origin"]
        sx, sy = state["map_scale"]
        edges = []
        clip_x, _, clip_width, _ = state["frame"]
        for x in (ceil(clip_x), ceil(clip_x + clip_width) - 1):
            for y in (200, 240, 280, 320):
                u, v = floor((x + 0.5 - x0) / (2 * sx)), floor((y + 0.5 - y0) / (2 * sy))
                if not (0 <= u < 512 and 0 <= v < 512):
                    edges.append(False)
                    continue
                index = palette_index(u, v)
                permitted = (colors[22], colors[23]) if index in (22, 23) else (colors[index],)
                sample = frame.getpixel((x, y))
                edges.append(sample in permitted)
        edge_checks[name] = sum(edges)
        if name == "day_s23u":
            continue
        alternate = shot(GODOT, row, name + "_water")
        water = {
            b"".join(bytes(image.getpixel(frame_point(state, point))) for point in shoreline).hex()
            for image in (frame, alternate)
        }
        color_checks[period] = {
            "cram_decodes": data["source"]["rom_crc32"] == "E040F0DA" and native_rgb.hex() == bank["rgb"]
            and len(words) == 64 and all(word & ~0x0EEE == 0 for word in words),
            "clock_matches": state["lighting_period"] == period and capture["state"]["clock_half_hours"] == bank["tick"],
            "matching_probes": sum(frame.getpixel(frame_point(state, point)) == colors[palette_index(*point)]
                                   for point in probes.values()),
            "water_frames": len(water),
            "water_matches": water == set(bank["water_rgb"]),
        }
    return {"colors": color_checks, "edges": edge_checks}


def inn_pixels(row):
    stage = row["captures"]["inn_menu"]["state"]["stage"]
    if not stage["backdrop"]:
        return {"matched": 0, "total": 0}
    x, y, width, height = stage["backdrop_rect"]
    frame = shot(GODOT, row, "inn_menu")
    with Image.open(resource_path("res://art/rooms/inn.png")) as source:
        room = source.convert("RGB")
    total = matched = 0
    for v in range(4, room.height, 9):
        for u in range(4, room.width, 9):
            screen = floor(x + (u + 0.5) * width / room.width), floor(y + (v + 0.5) * height / room.height)
            if 0 <= screen[0] < frame.width and 0 <= screen[1] < frame.height:
                total += 1
                colors = zip(frame.getpixel(screen), room.getpixel((u, v)))
                matched += max(abs(actual - expected) for actual, expected in colors) <= 8
    return {"matched": matched, "total": total}


def flagship_pixels(row, label):
    sea = row["captures"][label]["state"]["sea"]
    frame = shot(GODOT, row, label)
    x, y, width, height = sea["flagship_sprite"]
    left, top, draw_width, draw_height = sea["flagship_rect"]
    with Image.open(resource_path(sea["flagship_atlas"])) as source:
        sprite = source.convert("RGBA").crop((int(x), int(y), int(x + width), int(y + height)))
    exact = total = 0
    for v in range(sprite.height):
        for u in range(sprite.width):
            *rgb, alpha = sprite.getpixel((u, v))
            if alpha == 255:
                total += 1
                sample = frame.getpixel((floor(left + (u + 0.5) * draw_width / sprite.width),
                                         floor(top + (v + 0.5) * draw_height / sprite.height)))
                exact += sum((a - b) ** 2 for a, b in zip(rgb, sample)) <= 18 ** 2
    return {"matched": exact, "opaque": total}


def region_count(frame, region, rgb):
    x, y, width, height = region
    if width <= 0 or height <= 0:
        return 0
    pixels = frame.crop((floor(x), floor(y), floor(x + width), floor(y + height)))
    return dict((color, count) for count, color in pixels.getcolors(pixels.width * pixels.height)).get(rgb, 0)


def battle_pixels(md, gd):
    original = shot(MD, md, "battle")
    root, move = (shot(GODOT, gd, name) for name in ("battle", "move"))
    state = gd["captures"]["battle"]["state"]["tactical"]
    destinations = gd["captures"]["move"]["state"]["tactical"]["destinations"]
    blue = (0, 68, 172)
    brass = (236, 194, 99)
    badge_color = (255, 244, 201)
    markers = [(round(x) - 3, round(y) - 3, 7, 7) for x, y in destinations]
    return {
        "md_blue": region_count(original, (0, 0, *original.size), (0, 68, 238)),
        "godot_blue": region_count(root, state["map"], blue),
        "numbered_hulls": [region_count(root, rect, badge_color) for rect in state["badges"]],
        "move_markers_at_root": [region_count(root, rect, brass) for rect in markers],
        "move_markers_after_open": [region_count(move, rect, brass) for rect in markers],
    }


def measure_pixels(golden, mirror):
    md, gd = golden["checkpoints"], mirror["checkpoints"]
    return {
        "town": town_pixels(gd["02_lisbon_street"]),
        "inn": inn_pixels(gd["09_inn_bank_guild_shop"]),
        "flagship": {name: flagship_pixels(gd["10_sea_chart_and_menu"], name) for name in ("chart", "chart_s23u")},
        "battle": battle_pixels(md["12_battle_and_duel"], gd["12_battle_and_duel"]),
    }


def font(size, bold=False):
    filename = "segoeuib.ttf" if bold else "segoeui.ttf"
    try:
        return ImageFont.truetype(filename, size)
    except OSError:
        return ImageFont.load_default(size=size)


def heading(checkpoint):
    return checkpoint[:2] + "  " + CHECKPOINTS[checkpoint]


def composite(checkpoint, md, godot, height=540, *, captions=None):
    thumb = height != 540
    margin, gap = (10, 8) if thumb else (18, 14)
    title_height, label_height = (34, 22) if thumb else (56, 35)
    left_width = round(md.width * height / md.height)
    right_width = round(godot.width * height / godot.height)
    width = 2 * margin + left_width + gap + right_width
    top = title_height + label_height
    image = Image.new("RGB", (width, top + height + margin), CARD)
    draw = ImageDraw.Draw(image)
    title, left_label, right_label = captions or (heading(checkpoint), "JP MD ORIGINAL (256x224)", "GODOT REMAKE (960x540)")
    draw.text((margin, margin), title, font=font(17 if thumb else 28, True), fill=LIGHT)
    right = margin + left_width + gap
    draw.text((margin, title_height), left_label, font=font(13 if thumb else 20, True), fill=LEFT_ACCENT)
    draw.text((right, title_height), right_label, font=font(13 if thumb else 20, True), fill=RIGHT_ACCENT)
    draw.rectangle((margin, top - 3, margin + left_width - 1, top - 1), fill=LEFT_ACCENT)
    draw.rectangle((right, top - 3, right + right_width - 1, top - 1), fill=RIGHT_ACCENT)
    image.paste(md.resize((left_width, height), Image.Resampling.NEAREST), (margin, top))
    godot_panel = godot.resize((right_width, height), Image.Resampling.LANCZOS) if thumb else godot
    image.paste(godot_panel, (right, top))
    return image


def sheet(title, tiles):
    padding, gap, header = 22, 16, 72
    columns = 2
    tile_width, tile_height = tiles[0].size
    rows = (len(tiles) + columns - 1) // columns
    width = 2 * padding + columns * tile_width + gap
    height = header + rows * tile_height + (rows - 1) * gap + padding
    image = Image.new("RGB", (width, height), BACKGROUND)
    draw = ImageDraw.Draw(image)
    draw.text((padding, 17), title, font=font(33, True), fill=LIGHT)
    draw.text((width - padding, 29), "JP MD vs Godot  •  visual QA",
              font=font(17), fill=SECONDARY, anchor="ra")
    for index, tile in enumerate(tiles):
        row, column = divmod(index, columns)
        x = padding + column * (tile_width + gap)
        if len(tiles) % columns and index == len(tiles) - 1:
            x = (width - tile_width) // 2
        image.paste(tile, (x, header + row * (tile_height + gap)))
    return image


def publish_png(filename, image):
    encoding = BytesIO()
    image.save(encoding, format="PNG", optimize=True)
    blob = encoding.getvalue()
    for target in (OUTPUT / filename, ARTIFACTS / filename):
        temp = target.with_suffix(".png.tmp")
        temp.write_bytes(blob)
        temp.replace(target)
        with Image.open(target) as verified:
            if verified.size != image.size:
                raise ValueError(f"Unexpected composite size: {target}")
            verified.verify()
        if target.read_bytes() != blob:
            raise ValueError(f"Composite copy failed: {target}")


def create_sheets(frames, details):
    OUTPUT.mkdir(parents=True, exist_ok=True)
    ARTIFACTS.mkdir(parents=True, exist_ok=True)
    for checkpoint, pair in frames.items():
        image = composite(checkpoint, *pair)
        if checkpoint in details:
            pair, captions = details[checkpoint]
            detail = composite(checkpoint, *pair, captions=captions)
            combined = Image.new("RGB", (image.width, image.height + detail.height + 12), BACKGROUND)
            combined.paste(image, (0, 0))
            combined.paste(detail, (0, image.height + 12))
            image = combined
        publish_png(f"{checkpoint}.png", image)
    keys = list(CHECKPOINTS)
    for filename, title, first, stop in SHEETS:
        cards = [composite(checkpoint, *frames[checkpoint], height=300) for checkpoint in keys[first:stop]]
        if stop == len(keys):
            pair, captions = details[keys[-1]]
            cards.append(composite(keys[-1], *pair, height=300, captions=captions))
        publish_png(filename, sheet(title, cards))


def source_link(cache, filename, anchor):
    if filename not in cache:
        cache[filename] = (CATALOG / filename).read_text(encoding="utf-8-sig").splitlines()
    matching = [line for line, text in enumerate(cache[filename], 1) if anchor in text]
    if len(matching) != 1:
        raise ValueError(f"Expected a unique Godot source anchor for {filename!r} / {anchor!r}: {matching}")
    line = matching[0]
    return f"[voyage-catalog/{filename}:{line}](../../voyage-catalog/{filename}#L{line})"


def frame_links(checkpoint, row, shots, root, prefix, checked):
    links = []
    for shot in shots:
        entry = row["captures"][shot]
        path = evidence_path(root, entry["png"])
        if path not in checked:
            expected = (256, 224) if root == MD else tuple(entry["size"])
            if root == GODOT and expected not in ((960, 540), (1158, 540)):
                raise ValueError(f"Unexpected Godot capture size at {checkpoint}/{shot}: {expected}")
            checked_frame(root, entry, expected)
            checked.add(path)
        links.append(f"[{prefix} {shot.replace('_', ' ')}]({root.name}/{entry['png']})")
    return links


def write_text(path, content):
    temp = path.with_suffix(path.suffix + ".tmp")
    temp.write_text(content, encoding="utf-8")
    temp.replace(path)


def artifact_report(content):
    def link(match):
        target, separator, anchor = match[1].partition("#")
        if target.startswith("side_by_side/"):
            return f"]({Path(target).name})"
        return f"]({(HERE / target).resolve().as_posix()}{separator}{anchor})"

    return re.sub(r"\]\(([^)]+)\)", link, content)


def write_report(golden, mirror, findings):
    from parity_findings import AXES

    ratings = ("P0", "P1", "MATCH", "OPEN")
    counts = Counter(finding.rating for group in findings.values() for finding in group)
    for checkpoint in CHECKPOINTS:
        axes = {record.axis for record in findings[checkpoint]}
        if axes != set(AXES):
            raise ValueError(f"Missing reporting dimensions at {checkpoint}: {axes}")
    if set(counts) - set(ratings):
        raise ValueError(f"Unknown finding classes: {set(counts) - set(ratings)}")
    former = [finding for group in findings.values() for finding in group if finding.former_p0 is not None]
    if sorted(finding.former_p0 for finding in former) != list(range(1, 26)):
        raise ValueError("The R11 report must audit each of the original 25 P0s once")
    baseline = Counter(finding.rating for finding in former)
    out = [
        "# JP MD vs Godot 双引擎保真核查",
        "",
        f"**12 / 12 个主检查点 | P0 {counts['P0']} | P1 {counts['P1']} | MATCH {counts['MATCH']} | Unverified {counts['OPEN']}**",
        "",
        f"Of the original 25 P0 findings, {baseline['P0']} remain P0, {baseline['P1']} are verified adaptations and "
        f"{baseline['MATCH']} match the sampled behavior. {counts['OPEN']} other findings still need evidence.",
        "",
        "原版使用 Genesis Plus GX，ROM CRC32 为 `E040F0DA`。Godot 使用 "
        f"`{mirror['version']}`、`{mirror['rendering_method']}` 和 {mirror['gpu']}。"
        "主图统一比较 256×224 与 960×540，左图保持最近邻，右图保留原始像素。"
        "S23U 旁证为 1158×540 GPU 取样。Phase 2 直接使用 voyage-catalog。音频使用 Dummy 驱动，证据限于 ROM 音序、Godot 播放资源和事件状态。"
        " [MD RAM and menu manifest](md_golden/golden.json) · [Godot UI and state manifest](godot_mirror/mirror.json)",
        "",
        "Several paired runs stage the equivalent room or clock directly. The manifests preserve those fixture details. "
        "The Seville route and naval battle use different starting conditions, which limit the comparable fields. "
        "Checks of absolute state use normalized units where the two engines expose different representations.",
        "",
        "## Composites and counts",
        "",
        "All 12 comparisons and the three overview sheets were PNG-verified and copied byte for byte to both destinations.",
        "The full-size town and Port Office comparisons include Cargo Formation and the stored escort.",
        "",
        "- Workspace `work/md-diff/side_by_side/`",
        f"- Visual QA folder `{ARTIFACTS}`",
        "- [01–04 Town and menus](side_by_side/sheet_1_town_menus.png) · [05–09 Facilities](side_by_side/sheet_2_facilities.png) · [10–12 Sea and combat](side_by_side/sheet_3_sea_combat.png)",
        "",
        "| Checkpoint | P0 | P1 | MATCH | 待验证 |",
        "|---|---:|---:|---:|---:|",
    ]
    for checkpoint in CHECKPOINTS:
        total = Counter(finding.rating for finding in findings[checkpoint])
        cells = " | ".join(str(total[rating]) for rating in ratings)
        out.append(f"| [{heading(checkpoint)}](side_by_side/{checkpoint}.png) | {cells} |")
    out.extend(["| **Total** | " + " | ".join(str(counts[rating]) for rating in ratings) + " |", ""])

    new_p0 = 0
    work_items, sources, checked = [], {}, set()
    for checkpoint in CHECKPOINTS:
        out.extend([f"## {heading(checkpoint)}", "",
                    f"[Full-size comparison](side_by_side/{checkpoint}.png)", ""])
        md = golden["checkpoints"][checkpoint]
        gd = mirror["checkpoints"][checkpoint]
        for axis in AXES:
            out.extend([f"### {axis}", ""])
            for finding in (item for item in findings[checkpoint] if item.axis == axis):
                label = "待验证" if finding.rating == "OPEN" else finding.rating
                anchors = []
                if finding.rating == "P0":
                    if finding.former_p0 is None:
                        new_p0 += 1
                        label = f"P0-new-{new_p0:02}"
                    else:
                        label = f"P0-{finding.former_p0:02}"
                    work_items.append((label, checkpoint, finding.name))
                    if not finding.sources:
                        raise ValueError(f"{label} needs an exact Godot source reference")
                elif finding.former_p0 is not None:
                    label += f" (former P0-{finding.former_p0:02})"
                if finding.rating == "P0" or finding.former_p0 is not None:
                    anchors = [source_link(sources, filename, anchor) for filename, anchor in finding.sources]
                links = frame_links(checkpoint, md, finding.md, MD, "MD", checked)
                links += frame_links(checkpoint, gd, finding.godot, GODOT, "Godot", checked)
                links += anchors
                evidence = " " + " · ".join(links) if links else ""
                out.append(f"- **{label} · {finding.name}**. {finding.detail}{evidence}")
            out.append("")

    out.extend([
        "## Combat ROM evidence and capture limits",
        "",
        "The native battle can be replayed from its saved start and post-round states. The second row of comparison 12 pairs "
        "the native pre-battle dialogue with the live Godot deck duel. The Godot run also records a boarding turn and a resolved card exchange. "
        "Deck-duel parity still needs a playable MD capture.",
        " [MD battle start](md_golden/12_battle_and_duel/battle_start.state) · [MD after one round](md_golden/12_battle_and_duel/battle_after_round.state)",
        "",
        "The ROM bytes below were checked against the JP cartridge. The last two rows load effect 4 or 5 and share the "
        "call to `$00862C`. The three naval gunfire sites call `$01D69C`. These addresses describe native audio dispatch. "
        "The saved MD frames leave duel HP, equipment and card rules unverified. "
        "[Native audio probe](../asset-audit/extract_md_audio.py#L73)",
        "",
        "| ROM path | Address | Bytes |",
        "|---|---|---|",
    ])
    rom_sites = golden["checkpoints"]["12_battle_and_duel"]["observed"]["rom_structure"]["rom_bytes"]
    for name, value in rom_sites.items():
        out.append(f"| {name.replace('_', ' ')} | `{value['address']}` | `{value['hex']}` |")
    capture_issues = mirror.get("capture_issues", [])
    out.extend(["", f"The Godot manifest contains {len(capture_issues)} capture issues in supplemental paths.", ""])
    for issue in capture_issues:
        checkpoint, _, detail = issue.partition(": ")
        out.append(f"- `{checkpoint}` — {detail}")
    out.extend([
        "",
        "The supplemental routes now show the Used list, the sound-hull Repair sheet, the escort sale quote, the Madeira investment quote, "
        "and the playable flagship duel with a resolved card exchange. "
        "[Used](godot_mirror/06_shipyard_menus/buy_level2.png) · [Repair](godot_mirror/06_shipyard_menus/repair.png) · "
        "[Sell](godot_mirror/06_shipyard_menus/sell.png) · [Invest](godot_mirror/06_shipyard_menus/invest.png) · "
        "[Duel exchange](godot_mirror/12_battle_and_duel/duel_after_card.png)",
        "",
        "## Reproduction",
        "",
        "From the repository root, capture the live catalog project using Godot 4.5.2, then build the report with Python and Pillow.",
        "",
        "```powershell",
        r'$env:APPDATA = "F:\dsh\tools\godot-appdata-r13"',
        r'$harness = (Resolve-Path work\md-diff).Path',
        r'& "F:\dsh\tools\Godot_v4.5.2-stable_win64_console.exe" --path voyage-catalog --rendering-method gl_compatibility --audio-driver Dummy --resolution 960x540 --fixed-fps 60 --script (Join-Path $harness "capture_godot_mirror.gd") -- (Join-Path $harness "godot_mirror")',
        r"python -B work\md-diff\compare_dual_engine.py",
        "```",
        "",
        f"MD ROM SHA-256 `{golden['rom_sha256']}`",
        "",
        f"Genesis Plus GX DLL SHA-256 `{golden['core_sha256']}`",
        "",
    ])
    report = HERE / "DIFF_REPORT.md"
    content = "\n".join(out)
    write_text(report, content)
    write_text(ARTIFACTS / report.name, artifact_report(content))
    print("P0 %d / P1 %d / MATCH %d / Unverified %d" % tuple(counts[rating] for rating in ratings))
    for label, checkpoint, name in work_items:
        print(f"{label} {checkpoint} {name}")
    print(f"Wrote {report} with {len(checked)} linked PNGs verified.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--images-only", action="store_true", help="Compose the inspection images before writing findings.")
    args = parser.parse_args()
    golden, mirror, frames = load_evidence()
    details = {}
    for checkpoint, (title, (md_shot, md_label), (godot_shot, godot_label)) in DETAILS.items():
        pair = (shot(MD, golden["checkpoints"][checkpoint], md_shot),
                shot(GODOT, mirror["checkpoints"][checkpoint], godot_shot))
        details[checkpoint] = pair, (title, md_label, godot_label)
    create_sheets(frames, details)
    print(f"Verified {len(frames)} paired captures and wrote {len(frames) + len(SHEETS)} PNGs to each output folder.")
    if not args.images_only:
        from parity_findings import findings
        pixels = measure_pixels(golden, mirror)
        write_report(golden, mirror, findings(golden["checkpoints"], mirror["checkpoints"], pixels))


if __name__ == "__main__":
    main()
